local ADDON_NAME, ns = ...
local Addon = ns.Addon
local Theme     = ns.Theme
local IconSkin  = ns.IconSkin
local EnsureBackdropFrame = Theme.EnsureBackdropFrame
local _G              = _G
local CreateFrame     = _G.CreateFrame
local C_Timer         = _G.C_Timer
local hooksecurefunc  = _G.hooksecurefunc
local Menu            = _G.Menu
local MenuUtil        = _G.MenuUtil
local GetAverageItemLevel = _G.GetAverageItemLevel
local InCombatLockdown = _G.InCombatLockdown
local issecretvalue = _G.issecretvalue
local GetInspectSpecialization = _G.GetInspectSpecialization
local GetMaxLevelForPlayerExpansion = _G.GetMaxLevelForPlayerExpansion
local UnitGUID        = _G.UnitGUID
local UnitLevel       = _G.UnitLevel
local pairs           = _G.pairs
local ipairs          = _G.ipairs
local tonumber        = _G.tonumber
local tostring        = _G.tostring
local format          = _G.string.format
local type            = _G.type
local unpack          = _G.unpack
local GetInventoryItemLink       = _G.GetInventoryItemLink
local GetInventoryItemQuality    = _G.GetInventoryItemQuality
local GetInventoryItemDurability = _G.GetInventoryItemDurability
local CharacterSheet = {}
ns.Registry.CharacterSheet = CharacterSheet


local P = ns.Pleebug:DropIn(CharacterSheet, { name = "Modules.CharacterSheet" })


-- Internal state
CharacterSheet._shellExtended   = true
CharacterSheet._shellHost       = nil
CharacterSheet._initialized     = false
CharacterSheet._inspectHost     = nil
CharacterSheet._inspectInit     = false
CharacterSheet._inspectSlotHook = false
CharacterSheet._inspectReadyGUID = nil
CharacterSheet._activeItemStatHighlight = false
CharacterSheet._hoveredStatFrame = nil
CharacterSheet._statFontFrames = {}
CharacterSheet._groupedStatFrames = {}
CharacterSheet._attributeStatFrames = {}
CharacterSheet._statTextWidgets = {}

local CS_SHELL_BOTTOM_EXTENSION = 40
local CS_CONFIG_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\Config.png]]

local CS_FormatItemLevel
local CS_GetPlayerEquippedItemLevel
local CS_CalculateUnitAverageItemLevel
local UpdateItemSlotOverlay
local CS_RefreshPlayerItemStatPresence
local CS_EventDriver
local CS_ShowGroupedStatTooltip
local CS_SLOT_INFO_CACHE = {}
local CS_INSPECT_ITEM_REQUEST_GUIDS = {}
local CS_INSPECT_PENDING_ITEM_IDS = {}
local CS_InspectRefreshInProgress = false
local CS_InspectItemDataRefreshGUID = nil
local CS_SLOT_CACHE_VERSION = 0
local CS_STAT_HIGHLIGHT_COLOR = { 1.00, 0.86, 0.55, 1.00 }
local CS_STAT_HIGHLIGHT_FADE_IN_SECONDS = 0.50
local CS_STAT_HIGHLIGHT_FADE_OUT_SECONDS = 1.00

local function CS_ClearSlotInfoCache()
  for guid in pairs(CS_SLOT_INFO_CACHE) do
    CS_SLOT_INFO_CACHE[guid] = nil
  end

  CS_SLOT_CACHE_VERSION = CS_SLOT_CACHE_VERSION + 1
end

local function CS_GetReadableUnitGUID(unit)
  local guid = unit and UnitGUID(unit)
  if not issecretvalue(guid) then
    return guid
  end
end

local function CS_ClearSlotInfoCacheForGUID(guid)
  if issecretvalue(guid) or not guid then
    return
  end

  CS_SLOT_INFO_CACHE[guid] = nil
  CS_SLOT_CACHE_VERSION = CS_SLOT_CACHE_VERSION + 1
end

local function CS_ResetInspectItemDataRequests()
  for itemID in pairs(CS_INSPECT_ITEM_REQUEST_GUIDS) do
    CS_INSPECT_ITEM_REQUEST_GUIDS[itemID] = nil
  end

  for itemID in pairs(CS_INSPECT_PENDING_ITEM_IDS) do
    CS_INSPECT_PENDING_ITEM_IDS[itemID] = nil
  end

  CS_InspectItemDataRefreshGUID = nil

  CS_EventDriver:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
end

local function CS_GetCachedSlotInfo(unit, slotId)
  local itemLink = GetInventoryItemLink(unit, slotId)
  if issecretvalue(itemLink) or not itemLink then
    return nil, nil
  end

  local guid = CS_GetReadableUnitGUID(unit)
  if not guid then
    return nil, itemLink
  end
  local slotCache = CS_SLOT_INFO_CACHE[guid]
  if not slotCache then
    slotCache = {}
    CS_SLOT_INFO_CACHE[guid] = slotCache
  end

  local cache = slotCache[slotId]
  if not cache or cache.itemLink ~= itemLink then
    cache = { itemLink = itemLink }
    slotCache[slotId] = cache
  end

  return cache, itemLink
end

local function CS_GetCachedInventoryTooltipData(cache, unit, slotId)
  if cache and cache.tooltipData then
    return cache.tooltipData
  end

  local tooltipData = C_TooltipInfo.GetInventoryItem(unit, slotId)
  if issecretvalue(tooltipData) or not tooltipData then return nil end
  local lines = tooltipData.lines
  if issecretvalue(lines) or not lines then return nil end
  if cache and next(lines) then cache.tooltipData = tooltipData end
  return tooltipData
end

local _CSSubDB

local function _CS_GetDB()
  if not _CSSubDB then
    _CSSubDB = Addon.db:RegisterNamespace("CharacterSheet", {
      profile = {
        showEnchants = true,
        showSocketIcons = true,
        showSocketStrip = true,
        showBagItemLevel = false,
        showStatRatings = false,
        highlightStatGear = true,
        showMaxHealth = true,
        usePleebUIFont = false,
      },
    })
  end

  return _CSSubDB.profile
end

local function CS_GetShowEnchants()
  return _CS_GetDB().showEnchants
end

local function CS_SetShowEnchants(v)
  _CS_GetDB().showEnchants = v
end

local function CS_GetShowSocketIcons()
  return _CS_GetDB().showSocketIcons
end

local function CS_SetShowSocketIcons(v)
  _CS_GetDB().showSocketIcons = v
end

function CharacterSheet:GetShowSocketStrip()
  return _CS_GetDB().showSocketStrip
end

local function GetTextColor()
  return unpack(Theme.GetColors().text)
end

local function CS_BG()
  return unpack(Theme.GetColors().background)
end

local function CS_CONTROL()
  return unpack(Theme.GetColors().control)
end

local function CS_B()
  return unpack(Theme.GetColors().border)
end

local function CS_ACCENT()
  return unpack(Theme.GetColors().accent)
end

local ENCHANTABLE_SLOTS = ns.Client.IsForever and {
  [INVSLOT_NECK] = true,
  [INVSLOT_BACK] = true,
  [INVSLOT_CHEST] = true,
  [INVSLOT_WRIST] = true,
  [INVSLOT_HAND] = true,
  [INVSLOT_LEGS] = true,
  [INVSLOT_FEET] = true,
  [INVSLOT_MAINHAND] = true,
  [INVSLOT_OFFHAND] = true,
} or {
  [INVSLOT_HEAD] = true,
  [INVSLOT_SHOULDER] = true,
  [INVSLOT_CHEST] = true,
  [INVSLOT_LEGS] = true,
  [INVSLOT_FEET] = true,
  [INVSLOT_FINGER1] = true,
  [INVSLOT_FINGER2] = true,
  [INVSLOT_MAINHAND] = true,
  [INVSLOT_OFFHAND] = true,
}

local function HasPermanentEnchant(itemLink)
  local enchantID = itemLink:match("item:%d+:([^:|]*)")
  return enchantID ~= nil and enchantID ~= "" and enchantID ~= "0"
end

local function IsEnchantMissing(unit, slotId, itemLink)
  if not ENCHANTABLE_SLOTS[slotId] or HasPermanentEnchant(itemLink) then
    return false
  end

  -- Shields and held off-hands can only be enchanted on Forever.
  if slotId == INVSLOT_OFFHAND and not ns.Client.IsForever
    and select(6, C_Item.GetItemInfoInstant(itemLink)) == Enum.ItemClass.Armor
  then
    return false
  end

  return UnitLevel(unit) >= GetMaxLevelForPlayerExpansion()
end

local function StripTextures(frame)
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:IsObjectType("Texture") then
      region:SetTexture(nil)
    end
  end
end

-- Item slots carry their inventory slot as ID. Other children have ID 0.
local function CS_ForEachSlotButton(itemsFrame, callback)
  for _, button in ipairs({ itemsFrame:GetChildren() }) do
    if button:GetID() > 0 then
      callback(button)
    end
  end
end

local function SkinItemSlotButton(button)
  button.IconBorder:SetAlpha(0)
  if ns.Client.IsForever then button.BorderFrame:SetAlpha(0) end
  button:GetNormalTexture():SetAlpha(0)
  button:GetHighlightTexture():SetAlpha(0)
  button:GetPushedTexture():SetAlpha(0)

  if not button._puiCharBlizzardTextures then
    local textures = {}
    for _, region in ipairs({ button:GetRegions() }) do
      if region:IsObjectType("Texture") and region ~= button.icon and region ~= button.ignoreTexture then
        textures[#textures + 1] = region
      end
    end
    button._puiCharBlizzardTextures = textures
  end

  for _, texture in ipairs(button._puiCharBlizzardTextures) do
    texture:SetAlpha(0)
  end

  -- Blizzard can restore slot masks during its own refresh paths.
  IconSkin.StripIconMasks(button)
end


-- CharacterFrame shell background

local function EnsureShellHost()
  local host = CharacterSheet._shellHost

  if not host then
    host = CreateFrame("Frame", "PUI_CharacterShellHost", CharacterFrame)
    CharacterSheet._shellHost = host

    -- Never eat mouse input (let Blizzard frame handle all clicks).
    host:EnableMouse(false)
  end

  host:ClearAllPoints()

  if CharacterSheet._shellExtended then
    host:SetPoint("TOPLEFT",     CharacterFrame, "TOPLEFT",     0,           0)
    -- Extend down to cover Character/Reputation/Currency tabs.
    host:SetPoint("BOTTOMRIGHT", CharacterFrame, "BOTTOMRIGHT", 0,          -CS_SHELL_BOTTOM_EXTENSION)
  else
    host:SetAllPoints(CharacterFrame)
  end

  ns.Theme.WidgetSkins.Frame(host)
end

function CharacterSheet:SetShellExtended(extended)
  extended = not not extended

  if CharacterSheet._shellHost and CharacterSheet._shellExtended == extended then
    return
  end

  CharacterSheet._shellExtended = extended
  EnsureShellHost()
end

local function EnsureCharacterAverageItemLevelText()
  local fs = CharacterFrame._puiAvgItemLevelText
  if not fs then
    fs = CharacterStatsPane.ItemLevelFrame:CreateFontString(nil, "ARTWORK")
    CharacterFrame._puiAvgItemLevelText = fs
    fs:SetPoint("CENTER", CharacterStatsPane.ItemLevelFrame.Value, "CENTER", 0, -1)
    ns.Theme.ApplyFont(fs, "body")
  end

  return fs
end

local function CS_GetShowBagItemLevel()
  return _CS_GetDB().showBagItemLevel
end

local function CS_GetShowStatRatings()
  return _CS_GetDB().showStatRatings
end

local function CS_GetHighlightStatGear()
  return _CS_GetDB().highlightStatGear
end

local function CS_GetShowMaxHealth()
  return _CS_GetDB().showMaxHealth
end

local function CS_RefreshMaxHealthEvents()
  local visible = PaperDollFrame:IsVisible()
  if issecretvalue(visible) then return end
  if CS_GetShowMaxHealth() and visible then
    CS_EventDriver:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
  else
    CS_EventDriver:UnregisterEvent("UNIT_MAXHEALTH")
  end
end

local function CS_GetUsePleebUIFont()
  return _CS_GetDB().usePleebUIFont
end

function CharacterSheet:StyleStatRow(statFrame)
  if statFrame.Background then
    statFrame.Background:SetAlpha(0)
  end
  local _, labelSize = statFrame.Label:GetFont()
  local _, valueSize = statFrame.Value:GetFont()
  statFrame:SetHeight(math.max(15, labelSize, valueSize) + 4)
  local tr, tg, tb, ta = GetTextColor()
  statFrame.Label:SetTextColor(tr * 0.70, tg * 0.70, tb * 0.70, ta)
end

local function CS_TrackCharacterStatFrame(statFrame)
  if not statFrame._puiCharacterStatFontTracked then
    CharacterSheet._statFontFrames[#CharacterSheet._statFontFrames + 1] = statFrame
    statFrame._puiCharacterStatFontTracked = true
  end
end

local function CS_RestoreCharacterStatFont(statFrame)
  local labelR, labelG, labelB, labelA = statFrame.Label:GetTextColor()
  local valueR, valueG, valueB, valueA = statFrame.Value:GetTextColor()
  local secondaryValue = statFrame._puiSecondaryStatValue

  Theme._AppliedFonts[statFrame.Label] = nil
  Theme._AppliedFonts[statFrame.Value] = nil
  if secondaryValue then
    Theme._AppliedFonts[secondaryValue] = nil
  end

  statFrame.Label:SetFontObject(_G.GameFontNormalSmall)
  statFrame.Value:SetFontObject(_G.STATFRAME_STATTEXT_FONT_OVERRIDE or _G.GameFontHighlightSmall)
  if secondaryValue then
    secondaryValue:SetFontObject(_G.STATFRAME_STATTEXT_FONT_OVERRIDE or _G.GameFontHighlightSmall)
  end

  statFrame.Label:SetTextColor(labelR, labelG, labelB, labelA)
  statFrame.Value:SetTextColor(valueR, valueG, valueB, valueA)
  if secondaryValue then
    secondaryValue:SetTextColor(valueR, valueG, valueB, valueA)
  end
end

local function CS_ApplyCharacterStatFont(statFrame)
  -- The item level row has no label.
  if not statFrame.Label then
    return
  end

  CS_TrackCharacterStatFrame(statFrame)

  if CS_GetUsePleebUIFont() then
    Theme.ApplyFont(statFrame.Label, "body")
    Theme.ApplyFont(statFrame.Value, "body")
    if statFrame._puiSecondaryStatValue then
      Theme.ApplyFont(statFrame._puiSecondaryStatValue, "body")
    end
  else
    CS_RestoreCharacterStatFont(statFrame)
  end
  CharacterSheet:StyleStatRow(statFrame)
end

local function CS_RefreshCharacterStatFonts()
  for _, statFrame in ipairs(CharacterSheet._statFontFrames) do
    CS_ApplyCharacterStatFont(statFrame)
  end
end

local function UpdateCharacterAverageItemLevelText()
  local fs = EnsureCharacterAverageItemLevelText()

  CharacterStatsPane.ItemLevelFrame.Value:Hide()

  local itemLevel = CS_GetPlayerEquippedItemLevel()
  if not itemLevel then
    fs:SetText("")
    fs:Hide()
    return
  end

  local itemLevelText = CS_FormatItemLevel(itemLevel)
  if CS_GetShowBagItemLevel() then
    local availableItemLevel = GetAverageItemLevel()
    local availableItemLevelText = CS_FormatItemLevel(availableItemLevel)
    if availableItemLevelText ~= "" then
      itemLevelText = format("%s (%s)", itemLevelText, availableItemLevelText)
    end
  end

  fs:SetTextColor(CharacterStatsPane.ItemLevelFrame.Value:GetTextColor())
  fs:SetText(itemLevelText)
  fs:Show()
end

local ITEM_STAT_CRIT = "ITEM_MOD_CRIT_RATING_SHORT"
local ITEM_STAT_HASTE = "ITEM_MOD_HASTE_RATING_SHORT"
local ITEM_STAT_MASTERY = "ITEM_MOD_MASTERY_RATING_SHORT"
local ITEM_STAT_VERSATILITY = "ITEM_MOD_VERSATILITY"
local ITEM_STAT_LIFESTEAL = "ITEM_MOD_CR_LIFESTEAL_SHORT"
local ITEM_STAT_AVOIDANCE = "ITEM_MOD_CR_AVOIDANCE_SHORT"
local ITEM_STAT_SPEED = "ITEM_MOD_CR_SPEED_SHORT"

local ITEM_STAT_DISPLAY_NAMES = {
  [ITEM_STAT_CRIT] = _G.STAT_CRITICAL_STRIKE,
  [ITEM_STAT_HASTE] = _G.STAT_HASTE,
  [ITEM_STAT_MASTERY] = _G.STAT_MASTERY,
  [ITEM_STAT_VERSATILITY] = _G.STAT_VERSATILITY,
  [ITEM_STAT_LIFESTEAL] = _G.STAT_LIFESTEAL,
  [ITEM_STAT_AVOIDANCE] = _G.STAT_AVOIDANCE,
  [ITEM_STAT_SPEED] = _G.STAT_SPEED,
}

local SECONDARY_STAT_RATING_IDS = {
  [ITEM_STAT_CRIT] = _G.CR_CRIT_MELEE,
  [ITEM_STAT_HASTE] = _G.CR_HASTE_MELEE,
  [ITEM_STAT_MASTERY] = _G.CR_MASTERY,
  [ITEM_STAT_VERSATILITY] = _G.CR_VERSATILITY_DAMAGE_DONE,
}

local CS_STAT_GROUPS = {
  {
    title = "Secondary",
    stats = {
      ITEM_STAT_CRIT,
      ITEM_STAT_HASTE,
      ITEM_STAT_MASTERY,
      ITEM_STAT_VERSATILITY,
    },
  },
  {
    title = "Tertiary",
    stats = {
      ITEM_STAT_LIFESTEAL,
      ITEM_STAT_AVOIDANCE,
      ITEM_STAT_SPEED,
    },
  },
}

local CS_DEFENSE_STATS = { "DODGE", "PARRY", "BLOCK" }

local function CS_ClearSecondaryStatRatingText(statFrame)
  local secondaryValue = statFrame._puiSecondaryStatValue
  if secondaryValue then
    secondaryValue:SetText("")
    secondaryValue:Hide()
  end

  statFrame.Value:Show()
end

local function CS_ForwardSecondaryStatRatingText(statFrame, ratingID)
  if not CS_GetShowStatRatings() then
    CS_ClearSecondaryStatRatingText(statFrame)
    return
  end

  local secondaryValue = statFrame._puiSecondaryStatValue
  if not secondaryValue then
    secondaryValue = statFrame:CreateFontString(nil, "ARTWORK")
    secondaryValue:SetPoint("RIGHT", statFrame, "RIGHT", -8, 0)
    statFrame._puiSecondaryStatValue = secondaryValue
    CS_ApplyCharacterStatFont(statFrame)
  end

  local rating = _G.GetCombatRating(ratingID)
  if not issecretvalue(rating) and rating == nil then
    rating = 0
  end
  secondaryValue:SetFormattedText("%s (%s)", statFrame.Value:GetText(), rating)
  statFrame.Value:Hide()
  secondaryValue:Show()
end

local function CS_EnsureStatTextWidgets(statKey)
  local texts = CharacterSheet._statTextWidgets[statKey]
  if not texts then
    texts = {
      value = CharacterStatsPane:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"),
      tooltip = CharacterStatsPane:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"),
      tooltip2 = CharacterStatsPane:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall"),
    }
    texts.value:Hide()
    texts.tooltip:Hide()
    texts.tooltip2:Hide()
    CharacterSheet._statTextWidgets[statKey] = texts
    texts.value:SetText("0%")
    texts.tooltip:SetText(ITEM_STAT_DISPLAY_NAMES[statKey])
    texts.tooltip2:SetText("")
  end
  return texts
end

local function CS_ForwardStatTexts(statFrame, statKey)
  local texts = CS_EnsureStatTextWidgets(statKey)

  -- Retain Blizzard's rendered text in widgets, never secret numbers in Lua state.
  texts.value:SetText(statFrame.Value:GetText())
  if statKey == ITEM_STAT_MASTERY then
    texts.tooltip:SetFormattedText("%s: %s", ITEM_STAT_DISPLAY_NAMES[statKey], statFrame.Value:GetText())
    texts.tooltip2:SetFormattedText("Rating: %s", _G.GetCombatRating(_G.CR_MASTERY))
  else
    texts.tooltip:SetText(statFrame.tooltip)
    texts.tooltip2:SetText(statFrame.tooltip2)
  end
end

local function CS_RefreshSecondaryStatRatingTexts()
  for _, statFrame in ipairs(CharacterSheet._statFontFrames) do
    local statKey = statFrame._puiItemStatKey
    local ratingID = statKey and SECONDARY_STAT_RATING_IDS[statKey]

    if ratingID then
      CS_ForwardSecondaryStatRatingText(statFrame, ratingID)
    else
      CS_ClearSecondaryStatRatingText(statFrame)
    end
  end
end

local function CS_EnsureMaxHealthRow()
  local row = CharacterSheet._maxHealthRow
  if row then
    return row
  end

  row = CreateFrame("Frame", nil, CharacterStatsPane)
  row:SetSize(187, 15)

  row.Label = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  row.Label:SetPoint("LEFT", row, "LEFT", 11, 0)
  row.Label:SetText("Max Health")

  row.Value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  row.Value:SetPoint("RIGHT", row, "RIGHT", -8, 0)

  CharacterSheet._maxHealthRow = row
  CS_ApplyCharacterStatFont(row)
  return row
end

local function CS_UpdateMaxHealthValue()
  if not CS_GetShowMaxHealth() then
    return
  end

  local row = CS_EnsureMaxHealthRow()
  local maxHealth = _G.UnitHealthMax("player")
  if issecretvalue(maxHealth) then
    row.Value:SetText(maxHealth)
    return
  end

  row.Value:SetText(_G.BreakUpLargeNumbers(maxHealth))
end

local function CS_LayoutMaxHealthRow()
  local row = CS_EnsureMaxHealthRow()
  local staminaFrame
  local armorFrame

  for _, statFrame in ipairs(CharacterSheet._statFontFrames) do
    if statFrame:IsShown() then
      if statFrame._puiAttributeStat == "STAMINA" then
        staminaFrame = statFrame
      elseif statFrame._puiAttributeStat == "ARMOR" then
        armorFrame = statFrame
      end
    end
  end

  if not (staminaFrame and armorFrame) then
    row:Hide()
    return
  end

  armorFrame:ClearAllPoints()

  if not CS_GetShowMaxHealth() then
    row:Hide()
    armorFrame:SetPoint("TOP", staminaFrame, "BOTTOM", 0, 0)
    return
  end

  row:ClearAllPoints()
  row:SetPoint("TOP", staminaFrame, "BOTTOM", 0, 0)
  armorFrame:SetPoint("TOP", row, "BOTTOM", 0, 0)

  CS_UpdateMaxHealthValue()
  row:Show()
end

local function CS_RefreshStatCategory(category, title)
  category:SetSize(187, 16)
  local text = category.Title

  if not category._puiStatHeaderStyled then
    StripTextures(category)
    category._puiHeaderLeft = category:CreateTexture(nil, "ARTWORK")
    category._puiHeaderRight = category:CreateTexture(nil, "ARTWORK")
    category._puiHeaderLeft:SetHeight(1)
    category._puiHeaderRight:SetHeight(1)
    category._puiHeaderLeft:SetPoint("LEFT", category, "LEFT", 9, 0)
    category._puiHeaderLeft:SetPoint("RIGHT", text, "LEFT", -6, 0)
    category._puiHeaderRight:SetPoint("LEFT", text, "RIGHT", 6, 0)
    category._puiHeaderRight:SetPoint("RIGHT", category, "RIGHT", -9, 0)
    text:ClearAllPoints()
    text:SetPoint("CENTER", category, "CENTER", 0, 0)
    category._puiStatHeaderStyled = true
  end

  if title then
    text:SetText(title)
  end
  Theme.ApplyFont(text, "nav")
  local r, g, b = CS_ACCENT()
  text:SetTextColor(r, g, b)
  category._puiHeaderLeft:SetColorTexture(r, g, b, 0.35)
  category._puiHeaderRight:SetColorTexture(r, g, b, 0.35)
end

local function CS_LayoutStatGroups()
  local pane = CharacterStatsPane
  local rows = CharacterSheet._groupedStatFrames
  local attributes = CharacterSheet._attributeStatFrames
  for key in pairs(rows) do
    rows[key] = nil
  end
  for frame in pairs(attributes) do
    attributes[frame] = nil
  end

  for frame in pane.statsFramePool:EnumerateActive() do
    CharacterSheet:StyleStatRow(frame)
    local key = frame._puiItemStatKey or frame._puiDefenseStat
    if key then
      rows[key] = frame
    else
      attributes[frame] = true
    end
  end
  for frame in pane.statsFramePool:EnumerateActive() do
    if not frame._puiItemStatKey and not frame._puiDefenseStat then
      local _, anchor = frame:GetPoint(1)
      if anchor == CharacterSheet._maxHealthRow then
        _, anchor = anchor:GetPoint(1)
      end
      attributes[anchor] = nil
    end
  end

  local lastAnchor = next(attributes) or pane.AttributesCategory
  local categoryOffset, rowOffset = 0, 0
  if UnitLevel("player") < _G.MIN_PLAYER_LEVEL_FOR_ITEM_LEVEL_DISPLAY then
    categoryOffset, rowOffset = -11, -5
  end

  for groupIndex, group in ipairs(CS_STAT_GROUPS) do
    local category = groupIndex == 1 and pane.EnhancementsCategory or CharacterSheet._tertiaryStatCategory
    if not category then
      category = CreateFrame("Frame", nil, pane)
      category.Title = category:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
      category.Title:SetPoint("CENTER", category, "CENTER", 0, 1)
      CharacterSheet._tertiaryStatCategory = category
    end
    CS_RefreshStatCategory(category, group.title)
    category:ClearAllPoints()
    category:SetPoint("TOP", lastAnchor, "BOTTOM", 0, categoryOffset)
    category:Show()
    lastAnchor = category

    for index, statKey in ipairs(group.stats) do
      local row = rows[statKey]
      if not row then
        row = pane.statsFramePool:Acquire()
        row._puiItemStatKey = statKey
        row._puiAttributeStat = nil
        row._puiDefenseStat = nil
        row.onEnterFunc = CS_ShowGroupedStatTooltip
        row.UpdateTooltip = nil
        row.tooltip = nil
        row.tooltip2 = nil
        row.tooltip3 = nil
        row.Label:SetFormattedText(_G.STAT_FORMAT, ITEM_STAT_DISPLAY_NAMES[statKey])
        row.Value:SetText(CS_EnsureStatTextWidgets(statKey).value:GetText())
        CS_ApplyCharacterStatFont(row)
        CS_ClearSecondaryStatRatingText(row)
        local ratingID = SECONDARY_STAT_RATING_IDS[statKey]
        if ratingID then
          CS_ForwardSecondaryStatRatingText(row, ratingID)
        end
        rows[statKey] = row
      end
      local text = row.Value:GetText()
      if not issecretvalue(text) and (text == nil or text == "") then
        row.Value:SetText("0%")
        local ratingID = SECONDARY_STAT_RATING_IDS[statKey]
        if ratingID then
          CS_ForwardSecondaryStatRatingText(row, ratingID)
        end
      end
      row:ClearAllPoints()
      row:SetPoint("TOP", lastAnchor, "BOTTOM", 0, index == 1 and -2 or rowOffset)
      row:Show()
      lastAnchor = row
    end
  end

  local defenseCategory = CharacterSheet._defenseStatCategory
  local defenseCount = 0
  for _, key in ipairs(CS_DEFENSE_STATS) do
    local row = rows[key]
    if row then
      if defenseCount == 0 then
        if not defenseCategory then
          defenseCategory = CreateFrame("Frame", nil, pane)
          defenseCategory.Title = defenseCategory:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
          defenseCategory.Title:SetPoint("CENTER", defenseCategory, "CENTER", 0, 1)
          CharacterSheet._defenseStatCategory = defenseCategory
        end
        CS_RefreshStatCategory(defenseCategory, "Defense")
        defenseCategory:ClearAllPoints()
        defenseCategory:SetPoint("TOP", lastAnchor, "BOTTOM", 0, categoryOffset)
        lastAnchor = defenseCategory
      end
      row:ClearAllPoints()
      row:SetPoint("TOP", lastAnchor, "BOTTOM", 0, defenseCount == 0 and -2 or rowOffset)
      defenseCount = defenseCount + 1
      lastAnchor = row
    end
  end
  if defenseCategory then
    defenseCategory:SetShown(defenseCount > 0)
  end
end

local function CS_SetItemStatHighlightVisible(highlight, visible, immediate)
  if not highlight then
    return
  end

  local fadeIn = highlight._puiFadeIn
  local fadeOut = highlight._puiFadeOut

  if immediate then
    fadeIn:Stop()
    fadeOut:Stop()

    highlight._puiStatVisible = visible
    highlight:SetAlpha(visible and 1 or 0)
    highlight:SetShown(visible)
    return
  end

  if visible then
    if fadeOut:IsPlaying() then
      fadeOut:Stop()
    end

    highlight:SetAlpha(1)
    highlight:Show()

    if highlight._puiStatVisible then
      return
    end

    highlight._puiStatVisible = true
    fadeIn:Play()
    return
  end

  if not highlight._puiStatVisible then
    return
  end

  if not fadeOut:IsPlaying() then
    fadeOut:Play()
  end
end

local function CS_ClearItemStatHighlights(immediate)
  if not CharacterSheet._activeItemStatHighlight and not immediate then
    return
  end

  CharacterSheet._activeItemStatHighlight = false

  CS_ForEachSlotButton(PaperDollItemsFrame, function(button)
    CS_SetItemStatHighlightVisible(button._puiCharStatHighlight, false, immediate)
  end)
end

local function CS_RequestItemStatHighlightClear()
  local hovered = CharacterSheet._hoveredStatFrame
  if hovered and hovered:IsMouseOver() then
    return
  end

  CharacterSheet._hoveredStatFrame = nil
  CS_ClearItemStatHighlights(false)
end

local function CS_ShowItemStatHighlights(statFrame)
  if InCombatLockdown() or not CS_GetHighlightStatGear() then
    return
  end

  local statKey = statFrame._puiItemStatKey
  if not statKey then
    return
  end

  CharacterSheet._hoveredStatFrame = statFrame

  if CharacterSheet._activeItemStatHighlight == statKey then
    return
  end

  CS_ClearItemStatHighlights()
  CharacterSheet._activeItemStatHighlight = statKey

  CS_ForEachSlotButton(PaperDollItemsFrame, function(button)
    local presence = button._puiCharItemStatPresence
    if presence and presence[statKey] then
      CS_SetItemStatHighlightVisible(button._puiCharStatHighlight, true, false)
    end
  end)
end

CS_ShowGroupedStatTooltip = function(statFrame)
  local texts = CharacterSheet._statTextWidgets[statFrame._puiItemStatKey]
  _G.GameTooltip:SetOwner(statFrame, "ANCHOR_RIGHT")
  _G.GameTooltip:AddLine(texts.tooltip:GetText())
  _G.GameTooltip:AddLine(texts.tooltip2:GetText(), 1, 1, 1, true)
  _G.GameTooltip:Show()
  CS_ShowItemStatHighlights(statFrame)
end

local function CS_SetupPaperDollValueHooks()
  hooksecurefunc("PaperDollFrame_UpdateStats", function()
    UpdateCharacterAverageItemLevelText()
    CS_LayoutMaxHealthRow()
    CS_LayoutStatGroups()
  end)
  hooksecurefunc("PaperDollFrame_SetLabelAndText", function(statFrame)
    statFrame._puiItemStatKey = nil
    statFrame._puiAttributeStat = nil
    statFrame._puiDefenseStat = nil
    CS_ClearSecondaryStatRatingText(statFrame)
    CS_ApplyCharacterStatFont(statFrame)
  end)
  hooksecurefunc("PaperDollFrame_SetStat", function(statFrame, _, statIndex)
    if statIndex == _G.LE_UNIT_STAT_STAMINA then
      statFrame._puiAttributeStat = "STAMINA"
    end
  end)
  hooksecurefunc("PaperDollFrame_SetArmor", function(statFrame)
    statFrame._puiAttributeStat = "ARMOR"
  end)
  for _, stat in ipairs({
    { "PaperDollFrame_SetCritChance", ITEM_STAT_CRIT },
    { "PaperDollFrame_SetHaste", ITEM_STAT_HASTE },
    { "PaperDollFrame_SetMastery", ITEM_STAT_MASTERY },
    { "PaperDollFrame_SetVersatility", ITEM_STAT_VERSATILITY },
    { "PaperDollFrame_SetLifesteal", ITEM_STAT_LIFESTEAL },
    { "PaperDollFrame_SetAvoidance", ITEM_STAT_AVOIDANCE },
    { "PaperDollFrame_SetSpeed", ITEM_STAT_SPEED },
  }) do
    local statKey = stat[2]
    hooksecurefunc(stat[1], function(statFrame)
      statFrame._puiItemStatKey = statKey
      CS_ForwardStatTexts(statFrame, statKey)
      local ratingID = SECONDARY_STAT_RATING_IDS[statKey]
      if ratingID then CS_ForwardSecondaryStatRatingText(statFrame, ratingID) end
    end)
  end
  hooksecurefunc("PaperDollFrame_SetDodge", function(statFrame)
    statFrame._puiDefenseStat = "DODGE"
  end)
  hooksecurefunc("PaperDollFrame_SetParry", function(statFrame)
    statFrame._puiDefenseStat = "PARRY"
  end)
  hooksecurefunc("PaperDollFrame_SetBlock", function(statFrame)
    statFrame._puiDefenseStat = "BLOCK"
  end)
  hooksecurefunc("PaperDollStatTooltip", CS_ShowItemStatHighlights)
  hooksecurefunc("Mastery_OnEnter", CS_ShowItemStatHighlights)
  hooksecurefunc("GameTooltip_Hide", CS_RequestItemStatHighlightClear)
end

local function CS_SetShowBagItemLevel(v)
  _CS_GetDB().showBagItemLevel = v

  UpdateCharacterAverageItemLevelText()
end

local function CS_SetShowStatRatings(v)
  _CS_GetDB().showStatRatings = v

  if CharacterStatsPane:IsShown() then
    CS_RefreshSecondaryStatRatingTexts()
  end
end

local function CS_SetHighlightStatGear(v)
  _CS_GetDB().highlightStatGear = v

  CS_ClearItemStatHighlights()
  if v then
    CS_RefreshPlayerItemStatPresence()
  end
end

local function CS_SetShowMaxHealth(v)
  _CS_GetDB().showMaxHealth = v

  CS_LayoutMaxHealthRow()
  CS_RefreshMaxHealthEvents()
end

local function CS_SetUsePleebUIFont(v)
  _CS_GetDB().usePleebUIFont = v

  CS_RefreshCharacterStatFonts()
end

local function EnsureInspectAverageItemLevelText()
  local fs = InspectFrame._puiAvgItemLevelText
  if not fs then
    fs = InspectPaperDollItemsFrame:CreateFontString(nil, "ARTWORK")
    InspectFrame._puiAvgItemLevelText = fs
    fs:SetPoint("BOTTOMLEFT", InspectPaperDollItemsFrame, "BOTTOMLEFT", 6, 6)
  end

  ns.Theme.ApplyFont(fs, "body")
  return fs
end

local function UpdateInspectAverageItemLevelText(expectedGUID)
  local fs = EnsureInspectAverageItemLevelText()

  if not InspectPaperDollFrame:IsShown() then
    fs:SetText("")
    fs:Hide()
    return
  end

  local unit = InspectFrame.unit
  local guid = CS_GetReadableUnitGUID(unit)
  if not guid then
    fs:SetText("")
    fs:Hide()
    return
  end

  if issecretvalue(expectedGUID) or (expectedGUID and guid ~= expectedGUID) then
    return
  end

  local itemLevel = CS_CalculateUnitAverageItemLevel(unit)
  if not itemLevel then
    fs:SetText("")
    fs:Hide()
    return
  end

  local tr, tg, tb, ta = GetTextColor()
  fs:SetTextColor(tr, tg, tb, ta)
  fs:SetText(CS_FormatItemLevel(itemLevel))
  fs:Show()
end

local function CS_ClearInspectAverageItemLevelText()
  if InspectFrame and InspectFrame._puiAvgItemLevelText then
    InspectFrame._puiAvgItemLevelText:SetText("")
    InspectFrame._puiAvgItemLevelText:Hide()
  end
end

local function CS_HideInspectSlotOverlay(button)
  button._puiCharOverlaySignature = nil

  local overlay = button._puiCharOverlay
  if not overlay then
    return
  end

  overlay.ilvl:SetText("")
  overlay.ilvl:Hide()
  overlay.enchant:SetTexture(nil)
  overlay.enchant:Hide()
  overlay.gems:Hide()
end

local function CS_ForEachInspectSlotButton(callback)
  if InspectPaperDollItemsFrame then
    CS_ForEachSlotButton(InspectPaperDollItemsFrame, callback)
  end
end

local function CS_ClearInspectSlotOverlays()
  CS_ForEachInspectSlotButton(CS_HideInspectSlotOverlay)
end

local function CS_IsInspectReady(unit)
  local guid = CS_GetReadableUnitGUID(unit)
  return guid and CharacterSheet._inspectReadyGUID and guid == CharacterSheet._inspectReadyGUID
end

local function CS_RefreshInspectSlotButtons(unit)
  if not unit then
    CS_ClearInspectSlotOverlays()
    return
  end

  local ready = CS_IsInspectReady(unit)
  CS_ForEachInspectSlotButton(function(button)
    SkinItemSlotButton(button)

    if ready then
      UpdateItemSlotOverlay(button, unit, false)
    else
      CS_HideInspectSlotOverlay(button)
    end
  end)
end

local function CS_RefreshInspectData(expectedGUID)
  if CS_InspectRefreshInProgress then
    return
  end

  if not (InspectFrame and InspectFrame:IsShown()) then
    return
  end

  local unit = InspectFrame.unit
  local guid = CS_GetReadableUnitGUID(unit)
  if not guid or guid ~= CharacterSheet._inspectReadyGUID
      or issecretvalue(expectedGUID) or (expectedGUID and guid ~= expectedGUID) then
    return
  end

  CS_InspectRefreshInProgress = true
  CS_RefreshInspectSlotButtons(unit)
  UpdateInspectAverageItemLevelText(guid)
  CS_InspectRefreshInProgress = false

  if CS_InspectItemDataRefreshGUID == guid and not next(CS_INSPECT_PENDING_ITEM_IDS) then
    CS_InspectItemDataRefreshGUID = nil
    CS_ClearSlotInfoCacheForGUID(guid)

    CS_InspectRefreshInProgress = true
    CS_RefreshInspectSlotButtons(unit)
    UpdateInspectAverageItemLevelText(guid)
    CS_InspectRefreshInProgress = false
  end
end

-- Supplemental character / inspect parity skinning
local function CS_ApplyBackdrop(frame, colorFunc)
  local bg = EnsureBackdropFrame(frame)
  bg:SetBackdrop({
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = Theme.GetEdgeSize(),
  })
  bg:SetBackdropColor(colorFunc())
  bg:SetBackdropBorderColor(CS_B())

  return bg
end

local function CS_SkinButton(button)
  if not button._puiCharButtonSkinned then
    StripTextures(button)
    button._puiCharButtonSkinned = true
  end

  ns.Theme.WidgetSkins.Button(button)

  if button.Text then
    ns.Theme.ApplyFont(button.Text, "body")
    local tr, tg, tb, ta = GetTextColor()
    button.Text:SetTextColor(tr, tg, tb, ta)
  end
end

local function CS_SkinCloseButton(button)
  if not button._puiCharCloseSkinned then
    StripTextures(button)
    button._puiCharCloseSkinned = true
  end

  ns.Theme.WidgetSkins.CloseButton(button)
end

local function CS_SkinTextureIcon(icon)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  local host = icon._puiCharIconBackdrop
  if not host then
    host = CreateFrame("Frame", nil, icon:GetParent(), "BackdropTemplate")
    icon._puiCharIconBackdrop = host
  end

  host:ClearAllPoints()
  host:SetPoint("TOPLEFT", icon, -1, 1)
  host:SetPoint("BOTTOMRIGHT", icon, 1, -1)
  CS_ApplyBackdrop(host, CS_CONTROL)
end

local function CS_SkinModelControlButtons(controlFrame)
  for _, key in ipairs({
    "zoomInButton",
    "zoomOutButton",
    "rotateLeftButton",
    "rotateRightButton",
    "resetButton",
  }) do
    local button = controlFrame[key]
    CS_SkinButton(button)
    button:Init()
    button.Icon:SetAlpha(1)
    button.Icon:Show()
  end
end

local function CS_SkinSidebarTabs()
  for index = 1, 3 do
    local tab = _G["PaperDollSidebarTab" .. index]
    local selected = _G.GetPaperDollSideBarFrame(index):IsShown()
    local r, g, b = CS_ACCENT()
    local background = CS_ApplyBackdrop(tab, CS_CONTROL)
    if selected then
      background:SetBackdropBorderColor(r, g, b, 0.85)
    end

    if not tab._puiCharUnderline then
      tab.TabBg:SetAlpha(0)
      tab.Hider:SetAlpha(0)
      tab.Highlight:SetAlpha(0)

      tab._puiCharUnderline = tab:CreateTexture(nil, "OVERLAY")
      tab._puiCharUnderline:SetHeight(2)
      tab._puiCharUnderline:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 2, 1)
      tab._puiCharUnderline:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 1)
    end

    if index == 1 then
      tab.Icon:SetTexCoord(0, 1, 0, 1)
    else
      local coords = _G.PAPERDOLL_SIDEBARS[index].texCoords
      tab.Icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    end
    tab.Icon:ClearAllPoints()
    tab.Icon:SetPoint("CENTER", tab, "CENTER", 0, 0)
    tab.Icon:SetSize(29, 29)
    if selected then
      tab.Icon:SetVertexColor(1, 1, 1, 1)
    else
      tab.Icon:SetVertexColor(0.78, 0.78, 0.78, tab:IsEnabled() and 0.85 or 0.35)
    end

    tab._puiCharUnderline:SetColorTexture(r, g, b, 1)
    tab._puiCharUnderline:SetShown(selected)
  end
end

local gearIconTooltips = setmetatable({}, { __mode = "k" })
local gearPopupSearch = setmetatable({}, { __mode = "k" })

function CharacterSheet:InstallGearManagerIconTooltip(button)
  if gearIconTooltips[button] then return end
  button:HookScript("OnEnter", function(self)
    local icon = self:GetIconTexture()
    if issecretvalue(icon) or icon == nil then
      return
    end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local popup = _G.GearManagerPopupFrame
    local name = popup._puiCharSearchNames and popup._puiCharSearchNames[icon]
    if name then
      GameTooltip:SetText(name)
    elseif type(icon) == "string" then
      GameTooltip:SetText(icon:match("[^/\\]+$") or icon)
    else
      GameTooltip:SetText("Icon")
    end
    if type(icon) == "number" then
      GameTooltip:AddLine("Icon ID: " .. tostring(icon), 0.75, 0.75, 0.75)
    elseif type(icon) == "string" then
      GameTooltip:AddLine(icon, 0.75, 0.75, 0.75)
    end
    GameTooltip:Show()
  end)
  button:HookScript("OnLeave", function(self)
    if GameTooltip:IsOwned(self) then
      GameTooltip:Hide()
    end
  end)
  gearIconTooltips[button] = true
end

function CharacterSheet:FilterGearManagerIcons()
  local popup = _G.GearManagerPopupFrame
  if not (popup:IsShown() and popup.iconDataProvider) then
    return
  end

  local query = popup._puiCharIconSearch:GetText():match("^%s*(.-)%s*$"):lower()
  local selector = popup.IconSelector
  local selectedIcon = popup.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
  if issecretvalue(selectedIcon) then
    selectedIcon = nil
  end

  popup._puiCharSearchNames = {}
  if query == "" then
    selector:SetSelectionsDataProvider(
      function(index) return popup:GetIconByIndex(index) end,
      function() return popup:GetNumIcons() end
    )
    selector:SetSelectedIndex(selectedIcon and popup:GetIndexOfIcon(selectedIcon) or nil)
    popup._puiCharNoIcons:Hide()
    popup:SetSelectedIconText()
    return
  end

  local results = {}
  local seen = {}
  local function AddIcon(icon, name)
    if issecretvalue(icon) or (type(icon) ~= "number" and type(icon) ~= "string") or seen[icon] then
      return
    end
    seen[icon] = true
    results[#results + 1] = icon
    if name and not issecretvalue(name) then
      popup._puiCharSearchNames[icon] = name
    end
  end

  local spellID = tonumber(query:match("^spell:(%d+)$"))
  local iconID = tonumber(query:match("^icon:(%d+)$"))
  if spellID then
    local icon = C_Spell.GetSpellTexture(spellID)
    if not issecretvalue(icon) and icon then
      local name = C_Spell.GetSpellName(spellID)
      AddIcon(icon, name)
    end
  elseif iconID then
    AddIcon(iconID)
  elseif query:match("^%d+$") then
    local count = popup:GetNumIcons()
    if not issecretvalue(count) and type(count) == "number" then
      for index = 1, count do
        local icon = popup:GetIconByIndex(index)
        if not issecretvalue(icon) and type(icon) == "number"
          and tostring(icon):find(query, 1, true) then
          AddIcon(icon)
        end
      end
    end
  else
    local exactIcon = C_Spell.GetSpellTexture(query)
    if not issecretvalue(exactIcon) and exactIcon then
      local exactName = C_Spell.GetSpellName(query)
      AddIcon(exactIcon, exactName)
    end

    if popup:GetIconFilter() ~= IconSelectorPopupFrameIconFilterTypes.Item then
      local skillLineCount = C_SpellBook.GetNumSpellBookSkillLines()
      if not issecretvalue(skillLineCount) and type(skillLineCount) == "number" then
        for line = 1, skillLineCount do
          local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(line)
          if lineInfo and not issecretvalue(lineInfo) then
            local offset = lineInfo.itemIndexOffset
            local count = lineInfo.numSpellBookItems
            if not issecretvalue(offset) and not issecretvalue(count)
              and type(offset) == "number" and type(count) == "number" then
              for slot = offset + 1, offset + count do
                local spell = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
                if spell and not issecretvalue(spell) then
                  local name = spell.name
                  local icon = spell.iconID
                  local kind = spell.itemType
                  if not issecretvalue(name) and not issecretvalue(icon) and not issecretvalue(kind)
                    and kind == Enum.SpellBookItemType.Spell and type(name) == "string"
                    and name:lower():find(query, 1, true) then
                    AddIcon(icon, name)
                  end
                end
              end
            end
          end
        end
      end
    end

    local numIcons = popup:GetNumIcons()
    if not issecretvalue(numIcons) and type(numIcons) == "number" then
      for index = 1, numIcons do
        local icon = popup:GetIconByIndex(index)
        if not issecretvalue(icon) and type(icon) == "string"
          and icon:lower():find(query, 1, true) then
          AddIcon(icon, icon:match("[^/\\]+$") or icon)
        end
      end
    end
  end

  selector:SetSelectionsArray(results)
  local selectedIndex
  for index, icon in ipairs(results) do
    if icon == selectedIcon then
      selectedIndex = index
      break
    end
  end
  selector:SetSelectedIndex(selectedIndex)
  popup._puiCharNoIcons:SetShown(#results == 0)
  popup:SetSelectedIconText()
end

function CharacterSheet:ConfigureGearManagerPopup()
  local popup = _G.GearManagerPopupFrame

  if not gearPopupSearch[popup] then
    local search = CreateFrame("EditBox", nil, popup.BorderBox, "SearchBoxTemplate")
    search:SetSize(148, 22)
    search:SetPoint("TOPLEFT", popup.BorderBox, "TOPLEFT", 165, -65)
    search:SetAutoFocus(false)
    search.instructionText = "Search name or ID"
    search.Instructions:SetText(search.instructionText)
    search:HookScript("OnEnterPressed", function(self)
      self:ClearFocus()
      CharacterSheet:FilterGearManagerIcons()
    end)
    search:HookScript("OnTextChanged", function(self)
      if self:GetText() == "" then
        CharacterSheet:FilterGearManagerIcons()
      end
    end)
    search:HookScript("OnEscapePressed", function(self)
      self:SetText("")
      self:ClearFocus()
    end)
    popup._puiCharIconSearch = search
    ns.BlizzardSkins.EditBox(search)

    popup._puiCharNoIcons = popup.IconSelector:CreateFontString(nil, "OVERLAY")
    ns.BlizzardSkins.Font(popup._puiCharNoIcons)
    popup._puiCharNoIcons:SetPoint("CENTER", popup.IconSelector, "CENTER", 0, 0)
    popup._puiCharNoIcons:SetWidth(390)
    popup._puiCharNoIcons:SetText("No matching icons or known spells")
    popup._puiCharNoIcons:Hide()

    hooksecurefunc(popup.IconSelector, "RunSetup", function(_, button)
      CharacterSheet:InstallGearManagerIconTooltip(button)
    end)
    hooksecurefunc(popup, "SetIconFilterInternal", function(frame)
      CharacterSheet:FilterGearManagerIcons()
    end)
    popup:HookScript("OnShow", function(frame)
      CharacterSheet:ConfigureGearManagerPopup()
      frame._puiCharIconSearch:SetText("")
      CharacterSheet:FilterGearManagerIcons()
    end)
    gearPopupSearch[popup] = true
  end

  popup:SetFrameStrata("FULLSCREEN_DIALOG")
  popup.IconSelector:SetFrameStrata("FULLSCREEN_DIALOG")
  popup.IconSelector:SetFrameLevel(popup.BorderBox:GetFrameLevel() + 1)

  local host = CharacterSheet._shellHost
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, 0)
  popup:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 0, 0)
  popup.IconSelector:ClearAllPoints()
  popup.IconSelector:SetPoint("TOPLEFT", popup, "TOPLEFT", 21, -97)
  popup.IconSelector:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -10, 37)
  if popup.IconSelector.initialized then
    for button in popup.IconSelector:EnumerateButtons() do
      self:InstallGearManagerIconTooltip(button)
    end
  end
  self:InstallGearManagerIconTooltip(popup.BorderBox.SelectedIconArea.SelectedIconButton)
end

local function CS_SkinEquipmentManagerPane()
  local pane = PaperDollFrame.EquipmentManagerPane

  local function UpdateChild(child)
    child.BgTop:SetAlpha(0)
    child.BgMiddle:SetAlpha(0)
    child.BgBottom:SetAlpha(0)

    child.HighlightBar:SetColorTexture(1, 1, 1, 0.25)
    child.HighlightBar:SetDrawLayer("BACKGROUND")

    local ar, ag, ab = CS_ACCENT()
    child.SelectedBar:SetColorTexture(ar, ag, ab, 0.18)
    child.SelectedBar:SetDrawLayer("BACKGROUND")

    CS_SkinTextureIcon(child.icon)
  end

  ns.BlizzardSkins.ScrollBar(pane.ScrollBar)

  if not pane.ScrollBox._puiCharHooked then
    hooksecurefunc(pane.ScrollBox, "Update", function(scrollBox)
      scrollBox:ForEachFrame(UpdateChild)
    end)
    pane.ScrollBox._puiCharHooked = true
  end

  pane.ScrollBox:ForEachFrame(UpdateChild)

  CS_SkinButton(pane.EquipSet)
  CS_SkinButton(pane.SaveSet)

  CharacterSheet:ConfigureGearManagerPopup()
end

local function CS_EnsureEquipmentFlyoutPagingControls()
  -- 12.1.7 updates four paging controls that its stock flyout XML does not create.
  if select(4, GetBuildInfo()) ~= 120107 then return end
  local nav = EquipmentFlyoutFrame.NavigationFrame

  for _, key in ipairs({ "PageTurnIndicatorLeft", "PrevPagePrompt", "PageTurnIndicatorRight", "NextPagePrompt" }) do
    if not nav[key] then
      local button = CreateFrame("Button", nil, nav)
      button:Hide()
      nav[key] = button
    end
  end
end

local function CS_UpdateEquipmentFlyoutItems()
  local flyout = EquipmentFlyoutFrame
  flyout:SetFrameStrata("FULLSCREEN_DIALOG")
  flyout.buttonFrame:SetFrameStrata("FULLSCREEN_DIALOG")
  flyout.NavigationFrame:SetFrameStrata("FULLSCREEN_DIALOG")
  StripTextures(flyout.buttonFrame)
  CS_ApplyBackdrop(flyout.buttonFrame, CS_BG)

  for _, button in ipairs(flyout.buttons) do
    for _, region in ipairs({ button:GetRegions() }) do
      if region:IsObjectType("Texture") and region ~= button.icon then
        region:SetAlpha(0)
      end
    end

    CS_ApplyBackdrop(button, CS_CONTROL)
    button.icon:ClearAllPoints()
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    CS_SkinTextureIcon(button.icon)
  end
end

local function CS_UpdateEquipmentFlyoutNavigation()
  local flyout = EquipmentFlyoutFrame
  local nav = flyout.NavigationFrame
  nav:ClearAllPoints()
  nav:SetPoint("TOPLEFT", flyout.buttonFrame, "BOTTOMLEFT", 0, -2)
  nav:SetPoint("TOPRIGHT", flyout.buttonFrame, "BOTTOMRIGHT", 0, -2)

  StripTextures(nav)
  CS_ApplyBackdrop(nav, CS_BG)
  ns.BlizzardSkins.Arrow(nav.PrevButton, "<")
  ns.BlizzardSkins.Arrow(nav.NextButton, ">")
end

local function CS_SkinEquipmentFlyout()
  EquipmentFlyoutFrame.buttonFrame.bg1:SetAlpha(0)
  EquipmentFlyoutFrame.buttonFrame:DisableDrawLayer("ARTWORK")
  CS_UpdateEquipmentFlyoutItems()
  CS_UpdateEquipmentFlyoutNavigation()

  if not CharacterSheet._equipmentFlyoutHooked then
    hooksecurefunc("EquipmentFlyout_UpdateItems", CS_UpdateEquipmentFlyoutItems)
    hooksecurefunc("EquipmentFlyout_SetBackgroundTexture", CS_UpdateEquipmentFlyoutNavigation)
    CharacterSheet._equipmentFlyoutHooked = true
  end
end

-- Item slot helpers (ilvl / enchant / gems + icon skin)
local function GetSlotItemLevel(unit, slotId)
  local cache, itemLink = CS_GetCachedSlotInfo(unit, slotId)
  if not itemLink then
    return nil
  end

  if cache and cache.itemLevel ~= nil then
    return cache.itemLevel or nil
  end

  local itemID = tonumber(itemLink:match("item:(%d+)"))
  if itemID and not C_Item.IsItemDataCachedByID(itemID) then
    local inspectGUID
    if InspectFrame and unit == InspectFrame.unit then
      inspectGUID = CS_GetReadableUnitGUID(unit)
    end

    if inspectGUID then
      if CS_INSPECT_ITEM_REQUEST_GUIDS[itemID] ~= inspectGUID then
        CS_INSPECT_ITEM_REQUEST_GUIDS[itemID] = inspectGUID
        CS_INSPECT_PENDING_ITEM_IDS[itemID] = inspectGUID
        CS_EventDriver:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        C_Item.RequestLoadItemDataByID(itemID)
      end
    else
      C_Item.RequestLoadItemDataByID(itemID)
    end
  end

  local itemLevel = C_Item.GetDetailedItemLevelInfo(itemLink)
  if issecretvalue(itemLevel) then return nil end
  if not itemLevel then
    local _, _, _, cachedLevel = C_Item.GetItemInfo(itemLink)
    if issecretvalue(cachedLevel) then return nil end
    itemLevel = cachedLevel
  end

  if cache and itemLevel then cache.itemLevel = itemLevel end

  return itemLevel
end

local AVERAGE_ITEM_LEVEL_SLOT_COUNT = 16
local ARTIFACT_ITEM_QUALITY = 6
local WAND_WEAPON_SUBCLASS = 19
local FURY_WARRIOR_SPEC = 72

local function CS_GetEquippedItemState(unit, slotId)
  local itemLink = GetInventoryItemLink(unit, slotId)
  if itemLink then
    return itemLink, false
  end

  return nil, GetInventoryItemTexture(unit, slotId) ~= nil
end

local function CS_GetWeaponItemLevelTotal(unit, specializationID)
  local mainLink, mainPending = CS_GetEquippedItemState(unit, INVSLOT_MAINHAND)
  if mainPending then
    return nil
  end

  local offLink, offPending = CS_GetEquippedItemState(unit, INVSLOT_OFFHAND)
  if offPending then
    return nil
  end

  local mainLevel = mainLink and (GetSlotItemLevel(unit, INVSLOT_MAINHAND) or 0) or 0
  local offLevel = offLink and (GetSlotItemLevel(unit, INVSLOT_OFFHAND) or 0) or 0
  local mainQuality = mainLink and GetInventoryItemQuality(unit, INVSLOT_MAINHAND) or nil

  if mainQuality == ARTIFACT_ITEM_QUALITY then
    local artifactLevel = (mainLevel > offLevel) and mainLevel or offLevel
    return artifactLevel * 2
  end

  if mainLink and not offLink and specializationID ~= FURY_WARRIOR_SPEC then
    local _, _, _, equipLocation, _, classID, subClassID = C_Item.GetItemInfoInstant(mainLink)

    if equipLocation == "INVTYPE_2HWEAPON"
      or equipLocation == "INVTYPE_RANGED"
      or (
        equipLocation == "INVTYPE_RANGEDRIGHT"
        and not (classID == Enum.ItemClass.Weapon and subClassID == WAND_WEAPON_SUBCLASS)
      )
    then
      return mainLevel * 2
    end
  end

  return mainLevel + offLevel
end

CS_FormatItemLevel = function(value)
  if issecretvalue(value) then
    return ""
  end
  if value == nil then
    return ""
  end

  return format("%.2f", value)
end

CS_GetPlayerEquippedItemLevel = function()
  local _, equipped = GetAverageItemLevel()
  if issecretvalue(equipped) then
    return nil
  end
  if not equipped or equipped <= 0 then
    return nil
  end

  return equipped
end

CS_CalculateUnitAverageItemLevel = function(unit)
  if not unit or not UnitExists(unit) then
    return nil
  end

  if UnitIsUnit(unit, "player") then
    return CS_GetPlayerEquippedItemLevel()
  end

  local specializationID = GetInspectSpecialization(unit) or 0
  local total = 0

  for slotId = INVSLOT_HEAD, INVSLOT_BACK do
    if slotId ~= INVSLOT_BODY then
      local itemLink, itemPending = CS_GetEquippedItemState(unit, slotId)
      if itemPending then
        return nil
      end

      if itemLink then
        local itemLevel = GetSlotItemLevel(unit, slotId)
        if itemLevel and itemLevel > 0 then
          total = total + itemLevel
        end
      end
    end
  end

  local weaponTotal = CS_GetWeaponItemLevelTotal(unit, specializationID)
  if weaponTotal == nil then
    return nil
  end

  total = total + weaponTotal
  if total == 0 then
    return nil
  end

  return total / AVERAGE_ITEM_LEVEL_SLOT_COUNT
end

function CharacterSheet.GetPermanentEnchantText(tooltipData)
  if issecretvalue(tooltipData) or not tooltipData then return end
  local lines = tooltipData.lines
  if issecretvalue(lines) or not lines then return end
  for _, line in ipairs(lines) do
    if not issecretvalue(line) then
      local lineType = line.type
      if not issecretvalue(lineType) and lineType == Enum.TooltipDataLineType.ItemEnchantmentPermanent then
        local text = line.leftText
        if not issecretvalue(text) and text then return text end
      end
    end
  end
end

local function GetSlotEnchantInfo(unit, slotId)
  local cache, itemLink = CS_GetCachedSlotInfo(unit, slotId)
  if not itemLink then
    return nil, false
  end

  if IsEnchantMissing(unit, slotId, itemLink) then
    return nil, true
  end

  if cache and cache.enchantChecked then
    return cache.enchantAtlas, false
  end

  if HasPermanentEnchant(itemLink) then
    local text = CharacterSheet.GetPermanentEnchantText(CS_GetCachedInventoryTooltipData(cache, unit, slotId))
    if not text then return nil, false end

    local enchantAtlas = text:match("|A:([^:|]+)") or "Professions-ChatIcon-Quality-Tier5"
    if cache then
      cache.enchantChecked = true
      cache.enchantAtlas = enchantAtlas
    end
    return enchantAtlas, false
  end

  if cache then
    cache.enchantChecked = true
    cache.enchantAtlas = nil
  end

  return nil, false
end

local function GetGemInfo(unit, slotId)
  local cache, itemLink = CS_GetCachedSlotInfo(unit, slotId)
  if issecretvalue(itemLink) or not itemLink then
    return {}, 0
  end

  if cache and cache.sockets then
    return cache.sockets, cache.totalSockets
  end

  local socketCount = C_Item.GetItemNumSockets(itemLink)
  if issecretvalue(socketCount) then
    return {}, 0
  end
  socketCount = socketCount or 0

  local sockets = {}
  local itemString = itemLink:match("item:([%-%d:]+)")
  for i = 1, socketCount do
    local _, gemLink = C_Item.GetItemGem(itemLink, i)
    if issecretvalue(gemLink) then
      gemLink = nil
    end
    local pendingID
    if not gemLink and itemString then
      local gemID = tonumber((select(i + 2, _G.strsplit(":", itemString))))
      if gemID and gemID > 0 then
        gemLink = "item:" .. gemID
        pendingID = gemID
      end
    end
    sockets[i] = { link = gemLink, pendingID = pendingID }
  end

  if cache then
    cache.sockets = sockets
    cache.totalSockets = socketCount
  end
  return sockets, socketCount
end

local function CS_RefreshItemStatHighlightColor(button)
  local highlight = button._puiCharStatHighlight
  if not highlight then
    return
  end

  local color = CS_STAT_HIGHLIGHT_COLOR
  for _, texture in ipairs(highlight._puiLines) do
    texture:SetColorTexture(color[1], color[2], color[3], color[4])
  end
end

local function CS_EnsureItemStatHighlight(button)
  local highlight = button._puiCharStatHighlight
  if highlight then
    return highlight
  end

  highlight = CreateFrame("Frame", nil, button)
  highlight:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
  highlight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
  highlight:SetFrameLevel(button:GetFrameLevel() + 20)
  highlight:EnableMouse(false)
  highlight:SetAlpha(0)
  highlight._puiLines = {}

  local top = highlight:CreateTexture(nil, "OVERLAY")
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(2)
  highlight._puiLines[#highlight._puiLines + 1] = top

  local bottom = highlight:CreateTexture(nil, "OVERLAY")
  bottom:SetPoint("BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT")
  bottom:SetHeight(2)
  highlight._puiLines[#highlight._puiLines + 1] = bottom

  local left = highlight:CreateTexture(nil, "OVERLAY")
  left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
  left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
  left:SetWidth(2)
  highlight._puiLines[#highlight._puiLines + 1] = left

  local right = highlight:CreateTexture(nil, "OVERLAY")
  right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
  right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
  right:SetWidth(2)
  highlight._puiLines[#highlight._puiLines + 1] = right

  local fadeIn = highlight:CreateAnimationGroup()
  fadeIn:SetToFinalAlpha(true)
  local fadeInAlpha = fadeIn:CreateAnimation("Alpha")
  fadeInAlpha:SetFromAlpha(0)
  fadeInAlpha:SetToAlpha(1)
  fadeInAlpha:SetDuration(CS_STAT_HIGHLIGHT_FADE_IN_SECONDS)
  fadeInAlpha:SetSmoothing("OUT")
  highlight._puiFadeIn = fadeIn
  highlight._puiFadeInAlpha = fadeInAlpha

  local fadeOut = highlight:CreateAnimationGroup()
  fadeOut:SetToFinalAlpha(true)
  local fadeOutAlpha = fadeOut:CreateAnimation("Alpha")
  fadeOutAlpha:SetFromAlpha(1)
  fadeOutAlpha:SetToAlpha(0)
  fadeOutAlpha:SetDuration(CS_STAT_HIGHLIGHT_FADE_OUT_SECONDS)
  fadeOutAlpha:SetSmoothing("OUT")
  fadeOut:SetScript("OnFinished", function()
    highlight._puiStatVisible = false
    highlight:SetAlpha(0)
    highlight:Hide()
  end)
  highlight._puiFadeOut = fadeOut
  highlight._puiFadeOutAlpha = fadeOutAlpha
  highlight._puiStatVisible = false

  button._puiCharStatHighlight = highlight
  CS_RefreshItemStatHighlightColor(button)
  highlight:Hide()
  return highlight
end

local function CS_AddPermanentEnchantStatPresence(cache, unit, slotId, presence)
  local tooltipData = CS_GetCachedInventoryTooltipData(cache, unit, slotId)
  if not (tooltipData and tooltipData.lines) then
    return
  end

  local enchantLineType = Enum.TooltipDataLineType.ItemEnchantmentPermanent

  for _, line in ipairs(tooltipData.lines) do
    if line.type == enchantLineType then
      local text = line.leftText
      if text and not issecretvalue(text) then
        for statKey, statName in pairs(ITEM_STAT_DISPLAY_NAMES) do
          if text:find(statName, 1, true) then
            presence[statKey] = true
          end
        end
      end
    end
  end
end

local function CS_UpdatePlayerItemStatPresence(button)
  button._puiCharItemStatPresence = nil

  if InCombatLockdown() or not CS_GetHighlightStatGear() then
    return
  end

  local slotId = button:GetID()
  local cache, itemLink = CS_GetCachedSlotInfo("player", slotId)
  if not itemLink then
    return
  end

  local presence = cache and cache.itemStatPresence
  if not presence then
    local stats = C_Item.GetItemStats(itemLink)
    if not stats then
      return
    end

    presence = {}
    if stats[ITEM_STAT_CRIT] ~= nil then presence[ITEM_STAT_CRIT] = true end
    if stats[ITEM_STAT_HASTE] ~= nil then presence[ITEM_STAT_HASTE] = true end
    if stats[ITEM_STAT_MASTERY] ~= nil then presence[ITEM_STAT_MASTERY] = true end
    if stats[ITEM_STAT_VERSATILITY] ~= nil then presence[ITEM_STAT_VERSATILITY] = true end
    if stats[ITEM_STAT_LIFESTEAL] ~= nil then presence[ITEM_STAT_LIFESTEAL] = true end
    if stats[ITEM_STAT_AVOIDANCE] ~= nil then presence[ITEM_STAT_AVOIDANCE] = true end
    if stats[ITEM_STAT_SPEED] ~= nil then presence[ITEM_STAT_SPEED] = true end

    CS_AddPermanentEnchantStatPresence(cache, "player", slotId, presence)

    if cache then
      cache.itemStatPresence = presence
    end
  end

  button._puiCharItemStatPresence = presence
  CS_EnsureItemStatHighlight(button)
end

CS_RefreshPlayerItemStatPresence = function()
  CS_ClearItemStatHighlights()

  if InCombatLockdown() or not CS_GetHighlightStatGear() then
    return
  end

  if CharacterFrame:IsShown() then
    CS_ForEachSlotButton(PaperDollItemsFrame, CS_UpdatePlayerItemStatPresence)
  end
end

UpdateItemSlotOverlay = function(button, unit, allowDurability)
  local slotId = button:GetID()
  local durabilityCur, durabilityMax
  if allowDurability then
    durabilityCur, durabilityMax = GetInventoryItemDurability(slotId)
  end

  local signature = tostring(CS_SLOT_CACHE_VERSION)
    .. "|" .. unit
    .. "|" .. (CS_GetReadableUnitGUID(unit) or "")
    .. "|" .. tostring(slotId)
    .. "|" .. tostring(GetInventoryItemLink(unit, slotId) or "")
    .. "|" .. tostring(GetInventoryItemQuality(unit, slotId) or "")
    .. "|" .. tostring(durabilityCur or "")
    .. "|" .. tostring(durabilityMax or "")
    .. "|" .. tostring(CS_GetShowEnchants())
    .. "|" .. tostring(CS_GetShowSocketIcons())
    .. "|" .. tostring(button:GetWidth())
    .. "x" .. tostring(button:GetHeight())

  if button._puiCharOverlaySignature == signature then
    return
  end

  local overlay = button._puiCharOverlay

  if not overlay then
    overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints(button)
    button._puiCharOverlay = overlay

    local tr, tg, tb, ta = GetTextColor()

    overlay.ilvl = overlay:CreateFontString(nil, "OVERLAY")
    ns.Theme.ApplyFont(overlay.ilvl, "tiny")
    overlay.ilvl:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    overlay.ilvl:SetTextColor(tr, tg, tb, ta)

    overlay.enchant = overlay:CreateTexture(nil, "OVERLAY")
    overlay.enchant:SetSize(18, 18)
    overlay.enchant:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 1)
    overlay.enchant:SetAlpha(0.9)

    overlay.gems = CreateFrame("Frame", nil, overlay)
    overlay.gems:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
    overlay.gems:SetSize(button:GetWidth(), 12)
    overlay.gems.icons = {}
  end

  local ilvl = GetSlotItemLevel(unit, slotId)
  if ilvl then
    overlay.ilvl:SetFormattedText("%d", ilvl)
    overlay.ilvl:Show()
  else
    overlay.ilvl:SetText("")
    overlay.ilvl:Hide()
  end

  local enchantAtlas, missingEnchant = GetSlotEnchantInfo(unit, slotId)

  local showEnchants = CS_GetShowEnchants()

  if showEnchants and enchantAtlas then
    overlay.enchant:SetAtlas(enchantAtlas)
    overlay.enchant:SetAlpha(0.9)
    overlay.enchant:Show()
  else
    overlay.enchant:SetTexture(nil)
    overlay.enchant:Hide()
  end

  local gemContainer = overlay.gems

  local icons = gemContainer.icons

  for i = 1, #icons do
    icons[i]:Hide()
  end

  local gems, totalSockets = nil, 0
  if CS_GetShowSocketIcons() then
    gems, totalSockets = GetGemInfo(unit, slotId)
  end

  local size = 12
  local spacing = 1

  for i = 1, math.min(totalSockets, 4) do
    local tex = icons[i]
    if not tex then
      tex = gemContainer:CreateTexture(nil, "OVERLAY")
      icons[i] = tex
    end

    tex:SetSize(size, size)
    tex:ClearAllPoints()
    if i == 1 then
      tex:SetPoint("BOTTOMLEFT", gemContainer, "BOTTOMLEFT", 0, 0)
    else
      tex:SetPoint("LEFT", icons[i - 1], "RIGHT", spacing, 0)
    end

    local gemLink = gems[i].link
    local iconTexture = gemLink and C_Item.GetItemIconByID(gemLink)
    if iconTexture then
      tex:SetTexture(iconTexture)
    else
      tex:SetColorTexture(0, 0, 0, 0.7)
    end

    tex:Show()
  end

  gemContainer:SetShown(totalSockets > 0)

  -- Border color rules (CharacterSheet only, player unit):
  -- 1) RED if durability is 0
  -- 2) YELLOW if durability < 25%
  -- else 3) RED if enchantable + missing enchant
  -- else 4) item quality color
  do
    local r, g, b, a

    -- Durability override (only applies to equipped items that report durability).
    if allowDurability then
      if durabilityCur and durabilityMax > 0 then
        if durabilityCur <= 0 then
          r, g, b, a = 1.00, 0.20, 0.20, 1.00
        elseif (durabilityCur / durabilityMax) < 0.25 then
          r, g, b, a = 1.00, 0.90, 0.20, 1.00
        end
      end
    end

    -- Missing enchant override (only if no durability warning active).
    if not r then
      if missingEnchant then
        r, g, b, a = 1.00, 0.20, 0.20, 1.00
      end
    end

    -- Quality color fallback.
    if not r then
      local q = GetInventoryItemQuality(unit, slotId)
      if q ~= nil then
        r, g, b = C_Item.GetItemQualityColor(q)
        a = 1.00
      else
        r, g, b, a = 0.20, 0.20, 0.24, 1.00
      end
    end

    local borderConfig = button._puiCharBorderConfig
    if not borderConfig then
      borderConfig = {
        thickness = 2,
        color = { 0, 0, 0, 1 },
      }
      button._puiCharBorderConfig = borderConfig
    end

    local color = borderConfig.color
    color[1], color[2], color[3], color[4] = r, g, b, a
    IconSkin.ApplyBorder(button, borderConfig)
  end

  button._puiCharOverlaySignature = signature
end

local function RefreshItemSlotOverlayTheme(button)
  local overlay = button._puiCharOverlay
  if not overlay then
    return
  end

  ns.Theme.ApplyFont(overlay.ilvl, "tiny")
  overlay.ilvl:SetTextColor(GetTextColor())

  CS_RefreshItemStatHighlightColor(button)
end



local function CS_RefreshPlayerSlots(force)
  if not force and not CharacterFrame:IsShown() then
    return
  end

  CS_ForEachSlotButton(PaperDollItemsFrame, function(button)
    SkinItemSlotButton(button)
    UpdateItemSlotOverlay(button, "player", true)
    CS_UpdatePlayerItemStatPresence(button)
  end)
end

CharacterSheet._socketSlots = {
  INVSLOT_HEAD, INVSLOT_NECK, INVSLOT_SHOULDER, INVSLOT_BACK,
  INVSLOT_CHEST, INVSLOT_WRIST, INVSLOT_HAND, INVSLOT_WAIST,
  INVSLOT_LEGS, INVSLOT_FEET, INVSLOT_FINGER1, INVSLOT_FINGER2,
  INVSLOT_TRINKET1, INVSLOT_TRINKET2, INVSLOT_MAINHAND, INVSLOT_OFFHAND,
}
CharacterSheet._socketPageSize = 7

function CharacterSheet:EnsureSocketStrip()
  local strip = CharacterSheet._socketStrip
  if strip then
    return strip
  end

  strip = CreateFrame("Frame", nil, CharacterFrame)
  strip:SetSize(190, 22)
  strip:SetPoint("BOTTOMRIGHT", CharacterFrame, "BOTTOMRIGHT", -34, -34)
  strip:SetFrameLevel(CharacterFrame:GetFrameLevel() + 10)
  strip.page = 1
  strip.sockets = {}
  strip.icons = {}
  strip.pendingItemIDs = {}
  strip.requestedItemIDs = {}
  strip:Hide()
  CharacterSheet._socketStrip = strip

  local function ChangePage(delta)
    strip.page = strip.page + delta
    CharacterSheet:RefreshSocketStrip()
  end

  for i = 1, CharacterSheet._socketPageSize do
    local button = CreateFrame("Button", nil, strip)
    button:SetSize(22, 22)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetAllPoints(button)
    button.border:SetTexture("Interface\\Buttons\\WHITE8x8")
    button.border:SetDrawLayer("BACKGROUND")
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(1, 1, 1, 0.12)
    button:SetScript("OnEnter", function(self)
      local socket = self.socket
      if not socket then
        return
      end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if socket.link then
        GameTooltip:SetHyperlink(socket.link)
      else
        GameTooltip:SetInventoryItem("player", socket.slot)
        GameTooltip:AddLine("Empty socket", 1, 0.82, 0.30)
      end
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function(self)
      local socket = self.socket
      if not socket or InCombatLockdown() then
        return
      end
      _G.SocketInventoryItem(socket.slot)
    end)
    strip.icons[i] = button
  end

  local function CreatePageButton(text, delta)
    local button = CreateFrame("Button", nil, strip)
    button:SetSize(16, 22)
    button.text = button:CreateFontString(nil, "ARTWORK")
    Theme.ApplyFont(button.text, "body")
    button.text:SetPoint("CENTER")
    button.text:SetText(text)
    button:SetScript("OnClick", function() ChangePage(delta) end)
    return button
  end
  strip.previous = CreatePageButton("<", -1)
  strip.next = CreatePageButton(">", 1)

  strip.events = CreateFrame("Frame")
  strip.events:SetScript("OnEvent", function(_, event, itemID)
    if event == "ITEM_DATA_LOAD_RESULT" then
      if issecretvalue(itemID) or not strip.pendingItemIDs[itemID] then
        return
      end
      strip.pendingItemIDs[itemID] = nil
    end
    CS_ClearSlotInfoCacheForGUID(UnitGUID("player"))
    CharacterSheet:RefreshSocketStrip()
    if event ~= "ITEM_DATA_LOAD_RESULT" then
      CS_RefreshPlayerSlots()
    end
  end)
  return strip
end

function CharacterSheet:RefreshSocketStrip()
  local strip = CharacterSheet._socketStrip
  if not strip or not strip.active then
    return
  end

  local sockets = strip.sockets
  for i = #sockets, 1, -1 do
    sockets[i] = nil
  end

  for _, slot in ipairs(CharacterSheet._socketSlots) do
    local gems, count = GetGemInfo("player", slot)
    for index = 1, count do
      local gem = gems[index]
      sockets[#sockets + 1] = {
        slot = slot,
        index = index,
        link = gem.link,
      }
      if gem.pendingID and not strip.requestedItemIDs[gem.pendingID] then
        strip.requestedItemIDs[gem.pendingID] = true
        strip.pendingItemIDs[gem.pendingID] = true
        C_Item.RequestLoadItemDataByID(gem.pendingID)
      end
    end
  end

  local total = #sockets
  if total == 0 then
    strip:Hide()
    return
  end

  local pages = math.ceil(total / CharacterSheet._socketPageSize)
  strip.page = math.max(1, math.min(strip.page, pages))
  local paged = pages > 1
  local first = (strip.page - 1) * CharacterSheet._socketPageSize + 1
  local visible = math.min(CharacterSheet._socketPageSize, total - first + 1)
  local width = visible * 25 - 3 + (paged and 40 or 0)
  strip:SetWidth(width)

  local br, bg, bb = CS_B()
  for i, button in ipairs(strip.icons) do
    local socket = i <= visible and sockets[first + i - 1] or nil
    button.socket = socket
    if socket then
      button:ClearAllPoints()
      button:SetPoint("LEFT", strip, "LEFT", (paged and 20 or 0) + (i - 1) * 25, 0)
      if socket.link then
        button.icon:SetTexture(C_Item.GetItemIconByID(socket.link))
      else
        button.icon:SetTexture("Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic")
      end
      button.border:SetColorTexture(br, bg, bb, 0.75)
      button:Show()
    else
      button:Hide()
    end
  end

  strip.previous:SetShown(paged)
  strip.next:SetShown(paged)
  if paged then
    strip.previous:ClearAllPoints()
    strip.previous:SetPoint("LEFT", strip, "LEFT", 0, 0)
    strip.next:ClearAllPoints()
    strip.next:SetPoint("RIGHT", strip, "RIGHT", 0, 0)
    strip.previous:SetEnabled(strip.page > 1)
    strip.next:SetEnabled(strip.page < pages)
    strip.previous:SetAlpha(strip.page > 1 and 1 or 0.3)
    strip.next:SetAlpha(strip.page < pages and 1 or 0.3)
    local ar, ag, ab = CS_ACCENT()
    strip.previous.text:SetTextColor(ar, ag, ab)
    strip.next.text:SetTextColor(ar, ag, ab)
  end
  strip:Show()
end

function CharacterSheet:SetSocketStripActive(active)
  local strip = CharacterSheet._socketStrip
  active = active and CharacterSheet:GetShowSocketStrip() and PaperDollFrame:IsShown()
  if not active then
    if strip then
      strip.active = false
      strip.events:UnregisterAllEvents()
      strip:Hide()
    end
    return
  end

  strip = CharacterSheet:EnsureSocketStrip()
  if strip.active then
    return
  end
  strip.active = true
  for id in pairs(strip.requestedItemIDs) do
    strip.requestedItemIDs[id] = nil
  end
  for id in pairs(strip.pendingItemIDs) do
    strip.pendingItemIDs[id] = nil
  end
  strip.events:RegisterEvent("SOCKET_INFO_SUCCESS")
  strip.events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
  CharacterSheet:RefreshSocketStrip()
end

function CharacterSheet:SetShowSocketStrip(v)
  _CS_GetDB().showSocketStrip = v
  self:SetSocketStripActive(v)
end

local function CS_RefreshSlotDisplaySettings()
  CS_RefreshPlayerSlots()

  if not (InspectFrame and InspectFrame:IsShown()) then
    return
  end

  local unit = InspectFrame.unit
  if unit and CS_IsInspectReady(unit) then
    CS_RefreshInspectData()
  else
    CS_ClearInspectSlotOverlays()
    CS_ClearInspectAverageItemLevelText()
  end
end

local function CS_SettingsButtonHandlesGlobalMouseEvent(button, buttonName, event)
  if event ~= "GLOBAL_MOUSE_DOWN" or buttonName ~= "LeftButton" then
    return false
  end

  local openMenu = Menu.GetManager():GetOpenMenu()
  return openMenu ~= nil and openMenu.ownerRegion == button
end

local function CS_ToggleCharacterSettingsMenu()
  local button = CharacterFrame._puiSettingsButton
  local menuManager = Menu.GetManager()
  local openMenu = menuManager:GetOpenMenu()
  if openMenu and openMenu.ownerRegion == button then
    menuManager:CloseMenu(openMenu)
    return
  end

  MenuUtil.CreateContextMenu(button, function(_, rootDescription)
    rootDescription:CreateCheckbox(
      "Show Enchant Icons",
      CS_GetShowEnchants,
      function()
        CS_SetShowEnchants(not CS_GetShowEnchants())
        CS_RefreshSlotDisplaySettings()
      end
    )
    rootDescription:CreateCheckbox(
      "Show Socket Icons",
      CS_GetShowSocketIcons,
      function()
        CS_SetShowSocketIcons(not CS_GetShowSocketIcons())
        CS_RefreshSlotDisplaySettings()
      end
    )
    rootDescription:CreateCheckbox(
      "Show socket strip",
      function() return CharacterSheet:GetShowSocketStrip() end,
      function()
        CharacterSheet:SetShowSocketStrip(not CharacterSheet:GetShowSocketStrip())
      end
    )
    rootDescription:CreateCheckbox(
      "Show Bag Item Level",
      CS_GetShowBagItemLevel,
      function()
        CS_SetShowBagItemLevel(not CS_GetShowBagItemLevel())
      end
    )
    rootDescription:CreateCheckbox(
      "Show Stat Values",
      CS_GetShowStatRatings,
      function()
        CS_SetShowStatRatings(not CS_GetShowStatRatings())
      end
    )
    rootDescription:CreateCheckbox(
      "Show Max Health",
      CS_GetShowMaxHealth,
      function()
        CS_SetShowMaxHealth(not CS_GetShowMaxHealth())
      end
    )
    rootDescription:CreateCheckbox(
      "Highlight gear on stat hover",
      CS_GetHighlightStatGear,
      function()
        CS_SetHighlightStatGear(not CS_GetHighlightStatGear())
      end
    )
    rootDescription:CreateCheckbox(
      "Use PleebUI font",
      CS_GetUsePleebUIFont,
      function()
        CS_SetUsePleebUIFont(not CS_GetUsePleebUIFont())
      end
    )
  end)
end

local function CS_UpdateCharacterSettingsButtonVisibility()
  CharacterFrame._puiSettingsButton:SetShown(PaperDollFrame:IsShown())
end

local function CS_AfterCharacterSubFrameShown(_, frameName)
  CharacterSheet:SetShellExtended(true)
  CS_UpdateCharacterSettingsButtonVisibility()
  CharacterSheet:SetSocketStripActive(frameName == "PaperDollFrame")

  if frameName == "PaperDollFrame" then
    UpdateCharacterAverageItemLevelText()
    CS_LayoutMaxHealthRow()
    CS_RefreshPlayerSlots(true)
  end
end

-- Title manager pane
local function SkinTitleEntry(button)
  if not button._puiCharSkinned then
    StripTextures(button)
    button._puiCharSkinned = true
  end

  CS_ApplyBackdrop(button, CS_CONTROL)

  local ar, ag, ab, aa = CS_ACCENT()
  button.Check:SetVertexColor(ar, ag, ab, aa)
  button.SelectedBar:SetColorTexture(ar, ag, ab, aa * 0.3)
end

local function SkinTitleManagerPane()
  local pane = PaperDollFrame.TitleManagerPane
  CS_ApplyBackdrop(pane, CS_BG)

  if not pane.ScrollBox._puiCharHooked then
    hooksecurefunc(pane.ScrollBox, "Update", function(scrollBox)
      scrollBox:ForEachFrame(SkinTitleEntry)
    end)
    pane.ScrollBox._puiCharHooked = true
  end

  pane.ScrollBox:ForEachFrame(SkinTitleEntry)

  ns.BlizzardSkins.ScrollBar(pane.ScrollBar)
end

local function CS_SuppressCoreBlizzardArt()
  CharacterFrame.NineSlice:Hide()
  CharacterFrame.Background:SetAlpha(0)
  CharacterFrameBg:SetAlpha(0)
  CharacterFramePortrait:SetAlpha(0)

  for _, inset in ipairs({ CharacterFrame.Inset, CharacterFrame.InsetRight }) do
    inset.NineSlice:Hide()
    inset.Bg:SetAlpha(0)
  end
end

-- Core CharacterFrame skin setup
local function SetupCharacterFrameSkinning(frame)
  frame:SetFrameStrata("DIALOG")

  CharacterSheet._initialized = true
  CharacterSheet._shellExtended = true
  EnsureShellHost()
  CS_SetupPaperDollValueHooks()

  CS_SuppressCoreBlizzardArt()
  ns.BlizzardSkins.WindowTitle(CharacterFrame, nil, CharacterSheet._shellHost._puiBg)

  for _, artFrame in ipairs({
    CharacterModelScene,
    CharacterStatsPane,
    CharacterStatsPane.ItemLevelFrame,
    PaperDollFrame,
    PaperDollItemsFrame,
    CharacterFrame.Inset,
    CharacterFrame.InsetRight,
    PaperDollSidebarTabs,
  }) do
    StripTextures(artFrame)
  end

  ns.BlizzardSkins.Panel(CharacterStatsPane)
  CharacterStatsPane.ItemLevelFrame:SetHeight(15)
  CS_RefreshStatCategory(CharacterStatsPane.ItemLevelCategory)
  CS_RefreshStatCategory(CharacterStatsPane.AttributesCategory)
  CS_RefreshStatCategory(CharacterStatsPane.EnhancementsCategory)

  ns.Theme.WidgetSkins.CloseButton(CharacterFrameCloseButton)

  -- Blizzard can show these regions again in both paths.
  if not CharacterFrame._puiCharCoreDecorHooked then
    hooksecurefunc(CharacterFrame, "RefreshDisplay", CS_SuppressCoreBlizzardArt)
    hooksecurefunc(CharacterFrame, "UpdateSize", CS_SuppressCoreBlizzardArt)
    CharacterFrame._puiCharCoreDecorHooked = true
  end

  ns.BlizzardSkins.WindowTabs(CharacterFrame, {
    CharacterFrameTab1,
    CharacterFrameTab2,
    CharacterFrameTab3,
  })



  UpdateCharacterAverageItemLevelText()
  CS_LayoutMaxHealthRow()

  if not CharacterFrame._puiSettingsButton then
    local button = CreateFrame("Button", "PUI_CharacterFrameSettings", CharacterFrame)
    CharacterFrame._puiSettingsButton = button

    button:SetParent(CharacterFrame)
    button:SetFrameStrata("DIALOG")
    button:SetFrameLevel(CharacterFrame:GetFrameLevel() + 100)
    button:RegisterForClicks("LeftButtonUp")
    button:SetSize(22, 22)
    button:ClearAllPoints()
    button:SetPoint("BOTTOMRIGHT", CharacterFrame, "BOTTOMRIGHT", -12, 12)
    button.HandlesGlobalMouseEvent = CS_SettingsButtonHandlesGlobalMouseEvent

    button.__puiIconAlpha = 0.78
    button.__puiIconInsetX = 3
    button.__puiIconInsetY = 1

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", button.__puiIconInsetX, -button.__puiIconInsetY)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -button.__puiIconInsetX, button.__puiIconInsetY)
    icon:SetTexture(CS_CONFIG_TEXTURE)
    icon:SetTexCoord(0.30, 0.70, 0.20, 0.80)
    icon:SetAlpha(button.__puiIconAlpha)
    button.icon = icon

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(1, 1, 1, 0.10)

    button:SetScript("OnEnter", function(self)
      self.icon:SetAlpha(1)
    end)
    button:SetScript("OnLeave", function(self)
      self.icon:SetAlpha(self.__puiIconAlpha)
    end)
    button:SetScript("OnClick", CS_ToggleCharacterSettingsMenu)
  end

  CS_UpdateCharacterSettingsButtonVisibility()

  PaperDollFrame:HookScript("OnShow", function()
    CS_RefreshMaxHealthEvents()
    CharacterSheet:SetSocketStripActive(true)
  end)
  PaperDollFrame:HookScript("OnHide", function()
    CS_EventDriver:UnregisterEvent("UNIT_MAXHEALTH")
    CharacterSheet:SetSocketStripActive(false)
  end)
  CS_RefreshMaxHealthEvents()
  CharacterFrame:HookScript("OnHide", function()
    CharacterSheet:SetSocketStripActive(false)
  end)

  if not CharacterFrame._puiSubFrameHooked then
    hooksecurefunc(CharacterFrame, "ShowSubFrame", CS_AfterCharacterSubFrameShown)
    CharacterFrame._puiSubFrameHooked = true
  end

  if CharacterFrame.activeSubframe then
    CS_AfterCharacterSubFrameShown(CharacterFrame, CharacterFrame.activeSubframe)
  end

  CS_SkinModelControlButtons(CharacterModelScene.ControlFrame)
  CS_SkinSidebarTabs()
  CS_SkinEquipmentFlyout()

  for pane, skin in pairs({
    [PaperDollFrame.TitleManagerPane] = SkinTitleManagerPane,
    [PaperDollFrame.EquipmentManagerPane] = CS_SkinEquipmentManagerPane,
  }) do
    if not pane._puiCharShowHooked then
      pane:HookScript("OnShow", skin)
      pane._puiCharShowHooked = true
    end

    if pane:IsShown() then
      skin()
    end
  end

  if not CharacterSheet._sidebarTabsHooked then
    hooksecurefunc("PaperDollFrame_UpdateSidebarTabs", CS_SkinSidebarTabs)
    CharacterSheet._sidebarTabsHooked = true
  end

end

function CharacterSheet:RefreshTheme()
  if self._initialized then
    EnsureShellHost()
    ns.BlizzardWindowControls.Install(CharacterFrame, CharacterSheet._shellHost)
    UpdateCharacterAverageItemLevelText()
    CS_LayoutMaxHealthRow()
    CS_RefreshMaxHealthEvents()
    CS_RefreshCharacterStatFonts()
    CS_LayoutStatGroups()
    CS_RefreshSlotDisplaySettings()

    ns.BlizzardSkins.WindowTitle(CharacterFrame, nil, CharacterSheet._shellHost._puiBg)

    ns.BlizzardSkins.Panel(CharacterStatsPane)

    CS_RefreshStatCategory(CharacterStatsPane.ItemLevelCategory)
    CS_RefreshStatCategory(CharacterStatsPane.AttributesCategory)
    CS_RefreshStatCategory(CharacterStatsPane.EnhancementsCategory)
    CharacterSheet:RefreshSocketStrip()

    CS_SkinCloseButton(CharacterFrameCloseButton)
    CS_SkinModelControlButtons(CharacterModelScene.ControlFrame)
    CS_SkinSidebarTabs()
    SkinTitleManagerPane()
    CS_SkinEquipmentManagerPane()
    CS_SkinEquipmentFlyout()
    CS_ForEachSlotButton(PaperDollItemsFrame, RefreshItemSlotOverlayTheme)
  end

end


local ApplyCharacterSkin

-- Module lifecycle
do
  -- Standalone event driver; independent of Ace module state.
  local driver = CreateFrame("Frame")
  CS_EventDriver = driver
  driver:RegisterEvent("PLAYER_LOGIN")

  driver:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_LOGIN" then
      if not ns.Client.IsForever then CS_EnsureEquipmentFlyoutPagingControls() end
      local character = not ns.Client.IsForever and ns.BlizzardSkinOptions.IsEnabled("CharacterFrame")
      local inspect = ns.BlizzardSkinOptions.IsEnabled("InspectFrame")
      if character then
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        C_Timer.After(0.1, function() ApplyCharacterSkin(CharacterFrame) end)
      end
      if inspect then self:RegisterEvent("INSPECT_READY") end
      if character or inspect then self:RegisterEvent("PLAYER_REGEN_ENABLED") end
      self:UnregisterEvent("PLAYER_LOGIN")
      return
    end

    if event == "PLAYER_EQUIPMENT_CHANGED" then
      CS_ClearSlotInfoCache()
      CS_RefreshPlayerSlots()
      CharacterSheet:RefreshSocketStrip()
      return
    end

    if event == "PLAYER_LEVEL_UP" then
      CS_ClearSlotInfoCache()
      CS_RefreshPlayerSlots()
      return
    end

    if event == "UPDATE_INVENTORY_DURABILITY" then
      CS_RefreshPlayerSlots()
      return
    end

    if event == "PLAYER_REGEN_DISABLED" then
      CS_ClearItemStatHighlights(true)
      return
    end

    if event == "PLAYER_REGEN_ENABLED" then
      if not ns.Client.IsForever and ns.BlizzardSkinOptions.IsEnabled("CharacterFrame") then
        CS_RefreshPlayerItemStatPresence()
        CS_RefreshSecondaryStatRatingTexts()
        if _G.GearManagerPopupFrame:IsVisible() then
          CharacterSheet:ConfigureGearManagerPopup()
        end
      end
      return
    end

    if event == "UNIT_MAXHEALTH" then
      CS_UpdateMaxHealthValue()
      return
    end

    if event == "INSPECT_READY" then
      CS_ResetInspectItemDataRequests()
      if issecretvalue(arg1) then
        CharacterSheet._inspectReadyGUID = nil
        CS_ClearInspectSlotOverlays()
        CS_ClearInspectAverageItemLevelText()
        return
      end
      CS_ClearSlotInfoCacheForGUID(arg1)
      CharacterSheet._inspectReadyGUID = arg1
      CS_RefreshInspectData(arg1)
      return
    end

    if event == "ITEM_DATA_LOAD_RESULT" then
      local inspectGUID = CS_INSPECT_PENDING_ITEM_IDS[arg1]
      if not inspectGUID then
        return
      end

      CS_INSPECT_PENDING_ITEM_IDS[arg1] = nil

      if next(CS_INSPECT_PENDING_ITEM_IDS) then
        return
      end

      self:UnregisterEvent("ITEM_DATA_LOAD_RESULT")

      if CS_InspectRefreshInProgress then
        CS_InspectItemDataRefreshGUID = inspectGUID
        return
      end

      CS_InspectItemDataRefreshGUID = nil
      CS_ClearSlotInfoCacheForGUID(inspectGUID)
      CS_RefreshInspectData(inspectGUID)
      return
    end
  end)
end



  CS_ClearSlotInfoCache = P:Def("CS_ClearSlotInfoCache", CS_ClearSlotInfoCache)
  CS_ClearSlotInfoCacheForGUID = P:Def("CS_ClearSlotInfoCacheForGUID", CS_ClearSlotInfoCacheForGUID)
  CS_ResetInspectItemDataRequests = P:Def("CS_ResetInspectItemDataRequests", CS_ResetInspectItemDataRequests)
  CS_GetCachedSlotInfo = P:Def("CS_GetCachedSlotInfo", CS_GetCachedSlotInfo)
  CS_GetCachedInventoryTooltipData = P:Def("CS_GetCachedInventoryTooltipData", CS_GetCachedInventoryTooltipData)
  _CS_GetDB = P:Def("_CS_GetDB", _CS_GetDB)
  CS_GetShowEnchants = P:Def("CS_GetShowEnchants", CS_GetShowEnchants)
  CS_SetShowEnchants = P:Def("CS_SetShowEnchants", CS_SetShowEnchants)
  CS_GetShowSocketIcons = P:Def("CS_GetShowSocketIcons", CS_GetShowSocketIcons)
  CS_SetShowSocketIcons = P:Def("CS_SetShowSocketIcons", CS_SetShowSocketIcons)
  CharacterSheet.GetShowSocketStrip = P:Def("CharacterSheet.GetShowSocketStrip", CharacterSheet.GetShowSocketStrip)
  CharacterSheet.SetShowSocketStrip = P:Def("CharacterSheet.SetShowSocketStrip", CharacterSheet.SetShowSocketStrip)
  CharacterSheet.EnsureSocketStrip = P:Def("CharacterSheet.EnsureSocketStrip", CharacterSheet.EnsureSocketStrip)
  CharacterSheet.RefreshSocketStrip = P:Def("CharacterSheet.RefreshSocketStrip", CharacterSheet.RefreshSocketStrip)
  CharacterSheet.SetSocketStripActive = P:Def("CharacterSheet.SetSocketStripActive", CharacterSheet.SetSocketStripActive)
  CS_GetShowBagItemLevel = P:Def("CS_GetShowBagItemLevel", CS_GetShowBagItemLevel)
  CS_SetShowBagItemLevel = P:Def("CS_SetShowBagItemLevel", CS_SetShowBagItemLevel)
  CS_GetShowStatRatings = P:Def("CS_GetShowStatRatings", CS_GetShowStatRatings)
  CS_SetShowStatRatings = P:Def("CS_SetShowStatRatings", CS_SetShowStatRatings)
  CS_GetHighlightStatGear = P:Def("CS_GetHighlightStatGear", CS_GetHighlightStatGear)
  CS_SetHighlightStatGear = P:Def("CS_SetHighlightStatGear", CS_SetHighlightStatGear)
  CS_GetShowMaxHealth = P:Def("CS_GetShowMaxHealth", CS_GetShowMaxHealth)
  CS_RefreshMaxHealthEvents = P:Def("CS_RefreshMaxHealthEvents", CS_RefreshMaxHealthEvents)
  CS_SetShowMaxHealth = P:Def("CS_SetShowMaxHealth", CS_SetShowMaxHealth)
  CS_GetUsePleebUIFont = P:Def("CS_GetUsePleebUIFont", CS_GetUsePleebUIFont)
  CS_SetUsePleebUIFont = P:Def("CS_SetUsePleebUIFont", CS_SetUsePleebUIFont)
  CharacterSheet.StyleStatRow = P:Def("CharacterSheet.StyleStatRow", CharacterSheet.StyleStatRow)
  CS_RestoreCharacterStatFont = P:Def("CS_RestoreCharacterStatFont", CS_RestoreCharacterStatFont)
  CS_TrackCharacterStatFrame = P:Def("CS_TrackCharacterStatFrame", CS_TrackCharacterStatFrame)
  CS_ApplyCharacterStatFont = P:Def("CS_ApplyCharacterStatFont", CS_ApplyCharacterStatFont)
  CS_RefreshCharacterStatFonts = P:Def("CS_RefreshCharacterStatFonts", CS_RefreshCharacterStatFonts)
  CS_ClearSecondaryStatRatingText = P:Def("CS_ClearSecondaryStatRatingText", CS_ClearSecondaryStatRatingText)
  CS_ForwardSecondaryStatRatingText = P:Def("CS_ForwardSecondaryStatRatingText", CS_ForwardSecondaryStatRatingText)
  CS_RefreshSecondaryStatRatingTexts = P:Def("CS_RefreshSecondaryStatRatingTexts", CS_RefreshSecondaryStatRatingTexts)
  CS_EnsureMaxHealthRow = P:Def("CS_EnsureMaxHealthRow", CS_EnsureMaxHealthRow)
  CS_UpdateMaxHealthValue = P:Def("CS_UpdateMaxHealthValue", CS_UpdateMaxHealthValue)
  CS_LayoutMaxHealthRow = P:Def("CS_LayoutMaxHealthRow", CS_LayoutMaxHealthRow)
  CS_RefreshStatCategory = P:Def("CS_RefreshStatCategory", CS_RefreshStatCategory)
  CS_LayoutStatGroups = P:Def("CS_LayoutStatGroups", CS_LayoutStatGroups)
  CS_EnsureStatTextWidgets = P:Def("CS_EnsureStatTextWidgets", CS_EnsureStatTextWidgets)
  CS_ForwardStatTexts = P:Def("CS_ForwardStatTexts", CS_ForwardStatTexts)
  CS_ShowGroupedStatTooltip = P:Def("CS_ShowGroupedStatTooltip", CS_ShowGroupedStatTooltip)
  CS_ClearItemStatHighlights = P:Def("CS_ClearItemStatHighlights", CS_ClearItemStatHighlights)
  CS_ShowItemStatHighlights = P:Def("CS_ShowItemStatHighlights", CS_ShowItemStatHighlights)
  CS_SetupPaperDollValueHooks = P:Def("CS_SetupPaperDollValueHooks", CS_SetupPaperDollValueHooks)
  GetTextColor = P:Def("GetTextColor", GetTextColor)
  CS_BG = P:Def("CS_BG", CS_BG)
  CS_CONTROL = P:Def("CS_CONTROL", CS_CONTROL)
  CS_B = P:Def("CS_B", CS_B)
  CS_ACCENT = P:Def("CS_ACCENT", CS_ACCENT)
  IsEnchantMissing = P:Def("IsEnchantMissing", IsEnchantMissing)
  StripTextures = P:Def("StripTextures", StripTextures)
  SkinItemSlotButton = P:Def("SkinItemSlotButton", SkinItemSlotButton)
  EnsureShellHost = P:Def("EnsureShellHost", EnsureShellHost)
  CharacterSheet.SetShellExtended = P:Def("CharacterSheet.SetShellExtended", CharacterSheet.SetShellExtended)
  EnsureCharacterAverageItemLevelText = P:Def("EnsureCharacterAverageItemLevelText", EnsureCharacterAverageItemLevelText)
  UpdateCharacterAverageItemLevelText = P:Def("UpdateCharacterAverageItemLevelText", UpdateCharacterAverageItemLevelText)
  EnsureInspectAverageItemLevelText = P:Def("EnsureInspectAverageItemLevelText", EnsureInspectAverageItemLevelText)
  UpdateInspectAverageItemLevelText = P:Def("UpdateInspectAverageItemLevelText", UpdateInspectAverageItemLevelText)
  CS_ClearInspectAverageItemLevelText = P:Def("CS_ClearInspectAverageItemLevelText", CS_ClearInspectAverageItemLevelText)
  CS_HideInspectSlotOverlay = P:Def("CS_HideInspectSlotOverlay", CS_HideInspectSlotOverlay)
  CS_ForEachInspectSlotButton = P:Def("CS_ForEachInspectSlotButton", CS_ForEachInspectSlotButton)
  CS_ClearInspectSlotOverlays = P:Def("CS_ClearInspectSlotOverlays", CS_ClearInspectSlotOverlays)
  CS_IsInspectReady = P:Def("CS_IsInspectReady", CS_IsInspectReady)
  CS_RefreshInspectSlotButtons = P:Def("CS_RefreshInspectSlotButtons", CS_RefreshInspectSlotButtons)
  CS_RefreshInspectData = P:Def("CS_RefreshInspectData", CS_RefreshInspectData)
  CS_ApplyBackdrop = P:Def("CS_ApplyBackdrop", CS_ApplyBackdrop)
  CS_SkinButton = P:Def("CS_SkinButton", CS_SkinButton)
  CS_SkinCloseButton = P:Def("CS_SkinCloseButton", CS_SkinCloseButton)
  CS_SkinTextureIcon = P:Def("CS_SkinTextureIcon", CS_SkinTextureIcon)
  CS_SkinModelControlButtons = P:Def("CS_SkinModelControlButtons", CS_SkinModelControlButtons)
  CS_SkinSidebarTabs = P:Def("CS_SkinSidebarTabs", CS_SkinSidebarTabs)
  CharacterSheet.InstallGearManagerIconTooltip = P:Def("CharacterSheet.InstallGearManagerIconTooltip", CharacterSheet.InstallGearManagerIconTooltip)
  CharacterSheet.FilterGearManagerIcons = P:Def("CharacterSheet.FilterGearManagerIcons", CharacterSheet.FilterGearManagerIcons)
  CharacterSheet.ConfigureGearManagerPopup = P:Def("CharacterSheet.ConfigureGearManagerPopup", CharacterSheet.ConfigureGearManagerPopup)
  CS_SkinEquipmentManagerPane = P:Def("CS_SkinEquipmentManagerPane", CS_SkinEquipmentManagerPane)
  CS_SkinEquipmentFlyout = P:Def("CS_SkinEquipmentFlyout", CS_SkinEquipmentFlyout)
  GetSlotItemLevel = P:Def("GetSlotItemLevel", GetSlotItemLevel)
  CS_GetEquippedItemState = P:Def("CS_GetEquippedItemState", CS_GetEquippedItemState)
  CS_GetWeaponItemLevelTotal = P:Def("CS_GetWeaponItemLevelTotal", CS_GetWeaponItemLevelTotal)
  CS_FormatItemLevel = P:Def("CS_FormatItemLevel", CS_FormatItemLevel)
  CS_GetPlayerEquippedItemLevel = P:Def("CS_GetPlayerEquippedItemLevel", CS_GetPlayerEquippedItemLevel)
  CS_CalculateUnitAverageItemLevel = P:Def("CS_CalculateUnitAverageItemLevel", CS_CalculateUnitAverageItemLevel)
  GetSlotEnchantInfo = P:Def("GetSlotEnchantInfo", GetSlotEnchantInfo)
  GetGemInfo = P:Def("GetGemInfo", GetGemInfo)
  CS_AddPermanentEnchantStatPresence = P:Def("CS_AddPermanentEnchantStatPresence", CS_AddPermanentEnchantStatPresence)
  UpdateItemSlotOverlay = P:Def("UpdateItemSlotOverlay", UpdateItemSlotOverlay)
  CS_RefreshPlayerSlots = P:Def("CS_RefreshPlayerSlots", CS_RefreshPlayerSlots)
  CS_RefreshSlotDisplaySettings = P:Def("CS_RefreshSlotDisplaySettings", CS_RefreshSlotDisplaySettings)
  CS_SettingsButtonHandlesGlobalMouseEvent = P:Def("CS_SettingsButtonHandlesGlobalMouseEvent", CS_SettingsButtonHandlesGlobalMouseEvent)
  CS_ToggleCharacterSettingsMenu = P:Def("CS_ToggleCharacterSettingsMenu", CS_ToggleCharacterSettingsMenu)
  CS_UpdateCharacterSettingsButtonVisibility = P:Def("CS_UpdateCharacterSettingsButtonVisibility", CS_UpdateCharacterSettingsButtonVisibility)
  CS_AfterCharacterSubFrameShown = P:Def("CS_AfterCharacterSubFrameShown", CS_AfterCharacterSubFrameShown)
  RefreshItemSlotOverlayTheme = P:Def("RefreshItemSlotOverlayTheme", RefreshItemSlotOverlayTheme)
  SkinTitleEntry = P:Def("SkinTitleEntry", SkinTitleEntry)
  SkinTitleManagerPane = P:Def("SkinTitleManagerPane", SkinTitleManagerPane)
  CS_SuppressCoreBlizzardArt = P:Def("CS_SuppressCoreBlizzardArt", CS_SuppressCoreBlizzardArt)
  SetupCharacterFrameSkinning = P:Def("SetupCharacterFrameSkinning", SetupCharacterFrameSkinning)
  CharacterSheet.RefreshTheme = P:Def("CharacterSheet.RefreshTheme", CharacterSheet.RefreshTheme)

CharacterSheet.GetShowEnchants = CS_GetShowEnchants
CharacterSheet.IsEnchantMissing = IsEnchantMissing

CharacterSheet.InspectSkinHelpers = {
  GetTextColor = GetTextColor,
  StripTextures = StripTextures,
  CS_BG = CS_BG,
  CS_CONTROL = CS_CONTROL,
  CS_ApplyBackdrop = CS_ApplyBackdrop,
  CS_SkinButton = CS_SkinButton,
  CS_SkinCloseButton = CS_SkinCloseButton,
  CS_SkinTextureIcon = CS_SkinTextureIcon,
  CS_IsInspectReady = CS_IsInspectReady,
  CS_RefreshInspectData = CS_RefreshInspectData,
  CS_ClearInspectSlotOverlays = CS_ClearInspectSlotOverlays,
  CS_ClearInspectAverageItemLevelText = CS_ClearInspectAverageItemLevelText,
  CS_RefreshInspectSlotButtons = CS_RefreshInspectSlotButtons,
  CS_ResetInspectItemDataRequests = CS_ResetInspectItemDataRequests,
  CS_ForEachInspectSlotButton = CS_ForEachInspectSlotButton,
  RefreshItemSlotOverlayTheme = RefreshItemSlotOverlayTheme,
}

if not ns.Client.IsForever then
  ApplyCharacterSkin = ns.BlizzardSkins.Register(nil, "CharacterFrame", {
    manual = true,
    install = SetupCharacterFrameSkinning,
    controlsRoot = function() return CharacterSheet._shellHost end,
  })
end
