local _, ns = ...
local Theme     = ns.Theme
local _G              = _G
local CreateFrame     = _G.CreateFrame
local hooksecurefunc  = _G.hooksecurefunc
local GetAverageItemLevel = _G.GetAverageItemLevel
local InCombatLockdown = _G.InCombatLockdown
local issecretvalue = _G.issecretvalue
local UnitLevel       = _G.UnitLevel
local pairs           = _G.pairs
local ipairs          = _G.ipairs
local format          = _G.string.format
local P = ns.Pleebug:DropIn({})
local Shared = ns.CharacterSheetShared
local CS_FormatItemLevel = Shared.FormatItemLevel
local CS_GetPlayerEquippedItemLevel = Shared.GetPlayerEquippedItemLevel
local CS_GetCachedSlotInfo = Shared.GetCachedSlotInfo
local CS_GetCachedInventoryTooltipData = Shared.GetCachedInventoryTooltipData
local _CS_GetDB = Shared.GetDB
local GetTextColor = Shared.GetTextColor
local CS_ACCENT = Shared.ACCENT
local CS_ForEachSlotButton = Shared.ForEachSlotButton
local CharacterSheet = ns.Registry.CharacterSheet

local CS_RefreshPlayerItemStatPresence
local CS_ShowGroupedStatTooltip
local CS_STAT_HIGHLIGHT_COLOR = { 1.00, 0.86, 0.55, 1.00 }
local CS_STAT_HIGHLIGHT_FADE_IN_SECONDS = 0.50
local CS_STAT_HIGHLIGHT_FADE_OUT_SECONDS = 1.00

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
    Shared.EventDriver:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
  else
    Shared.EventDriver:UnregisterEvent("UNIT_MAXHEALTH")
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
    ns.Theme.StripTextures(category)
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
EnsureCharacterAverageItemLevelText = P:Def("EnsureCharacterAverageItemLevelText", EnsureCharacterAverageItemLevelText)
UpdateCharacterAverageItemLevelText = P:Def("UpdateCharacterAverageItemLevelText", UpdateCharacterAverageItemLevelText)
CS_AddPermanentEnchantStatPresence = P:Def("CS_AddPermanentEnchantStatPresence", CS_AddPermanentEnchantStatPresence)

Shared.RefreshPlayerItemStatPresence = CS_RefreshPlayerItemStatPresence
Shared.GetShowBagItemLevel = CS_GetShowBagItemLevel
Shared.GetShowStatRatings = CS_GetShowStatRatings
Shared.GetHighlightStatGear = CS_GetHighlightStatGear
Shared.GetShowMaxHealth = CS_GetShowMaxHealth
Shared.RefreshMaxHealthEvents = CS_RefreshMaxHealthEvents
Shared.GetUsePleebUIFont = CS_GetUsePleebUIFont
Shared.RefreshCharacterStatFonts = CS_RefreshCharacterStatFonts
Shared.UpdateCharacterAverageItemLevelText = UpdateCharacterAverageItemLevelText
Shared.RefreshSecondaryStatRatingTexts = CS_RefreshSecondaryStatRatingTexts
Shared.UpdateMaxHealthValue = CS_UpdateMaxHealthValue
Shared.LayoutMaxHealthRow = CS_LayoutMaxHealthRow
Shared.RefreshStatCategory = CS_RefreshStatCategory
Shared.LayoutStatGroups = CS_LayoutStatGroups
Shared.ClearItemStatHighlights = CS_ClearItemStatHighlights
Shared.SetupPaperDollValueHooks = CS_SetupPaperDollValueHooks
Shared.SetShowBagItemLevel = CS_SetShowBagItemLevel
Shared.SetShowStatRatings = CS_SetShowStatRatings
Shared.SetHighlightStatGear = CS_SetHighlightStatGear
Shared.SetShowMaxHealth = CS_SetShowMaxHealth
Shared.SetUsePleebUIFont = CS_SetUsePleebUIFont
Shared.RefreshItemStatHighlightColor = CS_RefreshItemStatHighlightColor
Shared.UpdatePlayerItemStatPresence = CS_UpdatePlayerItemStatPresence
