local _, ns = ...
local Theme     = ns.Theme
local IconSkin  = ns.IconSkin
local _G              = _G
local CreateFrame     = _G.CreateFrame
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
local GetInventoryItemLink       = _G.GetInventoryItemLink
local GetInventoryItemQuality    = _G.GetInventoryItemQuality
local GetInventoryItemDurability = _G.GetInventoryItemDurability
local P = ns.Pleebug:DropIn({})
local Shared = ns.CharacterSheetShared
local _CS_GetDB = Shared.GetDB
local CS_GetShowEnchants = Shared.GetShowEnchants
local CS_GetShowSocketIcons = Shared.GetShowSocketIcons
local GetTextColor = Shared.GetTextColor
local CS_B = Shared.B
local CS_ACCENT = Shared.ACCENT
local CharacterSheet = ns.Registry.CharacterSheet

local CS_FormatItemLevel
local CS_GetPlayerEquippedItemLevel
local CS_CalculateUnitAverageItemLevel
local UpdateItemSlotOverlay
local CS_SLOT_INFO_CACHE = {}
local CS_INSPECT_ITEM_REQUEST_GUIDS = {}
local CS_INSPECT_PENDING_ITEM_IDS = {}
Shared.InspectRefreshInProgress = false
Shared.InspectItemDataRefreshGUID = nil
local CS_SLOT_CACHE_VERSION = 0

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

  Shared.InspectItemDataRefreshGUID = nil

  Shared.EventDriver:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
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
  if Shared.InspectRefreshInProgress then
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

  Shared.InspectRefreshInProgress = true
  CS_RefreshInspectSlotButtons(unit)
  UpdateInspectAverageItemLevelText(guid)
  Shared.InspectRefreshInProgress = false

  if Shared.InspectItemDataRefreshGUID == guid and not next(CS_INSPECT_PENDING_ITEM_IDS) then
    Shared.InspectItemDataRefreshGUID = nil
    CS_ClearSlotInfoCacheForGUID(guid)

    Shared.InspectRefreshInProgress = true
    CS_RefreshInspectSlotButtons(unit)
    UpdateInspectAverageItemLevelText(guid)
    Shared.InspectRefreshInProgress = false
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
        Shared.EventDriver:RegisterEvent("ITEM_DATA_LOAD_RESULT")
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

  Shared.RefreshItemStatHighlightColor(button)
end

local function CS_RefreshPlayerSlots(force)
  if not force and not CharacterFrame:IsShown() then
    return
  end

  CS_ForEachSlotButton(PaperDollItemsFrame, function(button)
    SkinItemSlotButton(button)
    UpdateItemSlotOverlay(button, "player", true)
    Shared.UpdatePlayerItemStatPresence(button)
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

CS_ClearSlotInfoCache = P:Def("CS_ClearSlotInfoCache", CS_ClearSlotInfoCache)
CS_ClearSlotInfoCacheForGUID = P:Def("CS_ClearSlotInfoCacheForGUID", CS_ClearSlotInfoCacheForGUID)
CS_ResetInspectItemDataRequests = P:Def("CS_ResetInspectItemDataRequests", CS_ResetInspectItemDataRequests)
CS_GetCachedSlotInfo = P:Def("CS_GetCachedSlotInfo", CS_GetCachedSlotInfo)
CS_GetCachedInventoryTooltipData = P:Def("CS_GetCachedInventoryTooltipData", CS_GetCachedInventoryTooltipData)
CharacterSheet.SetShowSocketStrip = P:Def("CharacterSheet.SetShowSocketStrip", CharacterSheet.SetShowSocketStrip)
CharacterSheet.EnsureSocketStrip = P:Def("CharacterSheet.EnsureSocketStrip", CharacterSheet.EnsureSocketStrip)
CharacterSheet.RefreshSocketStrip = P:Def("CharacterSheet.RefreshSocketStrip", CharacterSheet.RefreshSocketStrip)
CharacterSheet.SetSocketStripActive = P:Def("CharacterSheet.SetSocketStripActive", CharacterSheet.SetSocketStripActive)
IsEnchantMissing = P:Def("IsEnchantMissing", IsEnchantMissing)
SkinItemSlotButton = P:Def("SkinItemSlotButton", SkinItemSlotButton)
EnsureInspectAverageItemLevelText = P:Def("EnsureInspectAverageItemLevelText", EnsureInspectAverageItemLevelText)
UpdateInspectAverageItemLevelText = P:Def("UpdateInspectAverageItemLevelText", UpdateInspectAverageItemLevelText)
CS_ClearInspectAverageItemLevelText = P:Def("CS_ClearInspectAverageItemLevelText", CS_ClearInspectAverageItemLevelText)
CS_HideInspectSlotOverlay = P:Def("CS_HideInspectSlotOverlay", CS_HideInspectSlotOverlay)
CS_ForEachInspectSlotButton = P:Def("CS_ForEachInspectSlotButton", CS_ForEachInspectSlotButton)
CS_ClearInspectSlotOverlays = P:Def("CS_ClearInspectSlotOverlays", CS_ClearInspectSlotOverlays)
CS_IsInspectReady = P:Def("CS_IsInspectReady", CS_IsInspectReady)
CS_RefreshInspectSlotButtons = P:Def("CS_RefreshInspectSlotButtons", CS_RefreshInspectSlotButtons)
CS_RefreshInspectData = P:Def("CS_RefreshInspectData", CS_RefreshInspectData)
GetSlotItemLevel = P:Def("GetSlotItemLevel", GetSlotItemLevel)
CS_GetEquippedItemState = P:Def("CS_GetEquippedItemState", CS_GetEquippedItemState)
CS_GetWeaponItemLevelTotal = P:Def("CS_GetWeaponItemLevelTotal", CS_GetWeaponItemLevelTotal)
CS_FormatItemLevel = P:Def("CS_FormatItemLevel", CS_FormatItemLevel)
CS_GetPlayerEquippedItemLevel = P:Def("CS_GetPlayerEquippedItemLevel", CS_GetPlayerEquippedItemLevel)
CS_CalculateUnitAverageItemLevel = P:Def("CS_CalculateUnitAverageItemLevel", CS_CalculateUnitAverageItemLevel)
GetSlotEnchantInfo = P:Def("GetSlotEnchantInfo", GetSlotEnchantInfo)
GetGemInfo = P:Def("GetGemInfo", GetGemInfo)
UpdateItemSlotOverlay = P:Def("UpdateItemSlotOverlay", UpdateItemSlotOverlay)
CS_RefreshPlayerSlots = P:Def("CS_RefreshPlayerSlots", CS_RefreshPlayerSlots)
RefreshItemSlotOverlayTheme = P:Def("RefreshItemSlotOverlayTheme", RefreshItemSlotOverlayTheme)
CharacterSheet.IsEnchantMissing = IsEnchantMissing

Shared.FormatItemLevel = CS_FormatItemLevel
Shared.GetPlayerEquippedItemLevel = CS_GetPlayerEquippedItemLevel
Shared.INSPECT_PENDING_ITEM_IDS = CS_INSPECT_PENDING_ITEM_IDS
Shared.ClearSlotInfoCache = CS_ClearSlotInfoCache
Shared.ClearSlotInfoCacheForGUID = CS_ClearSlotInfoCacheForGUID
Shared.ResetInspectItemDataRequests = CS_ResetInspectItemDataRequests
Shared.GetCachedSlotInfo = CS_GetCachedSlotInfo
Shared.GetCachedInventoryTooltipData = CS_GetCachedInventoryTooltipData
Shared.ForEachSlotButton = CS_ForEachSlotButton
Shared.ClearInspectAverageItemLevelText = CS_ClearInspectAverageItemLevelText
Shared.ForEachInspectSlotButton = CS_ForEachInspectSlotButton
Shared.ClearInspectSlotOverlays = CS_ClearInspectSlotOverlays
Shared.IsInspectReady = CS_IsInspectReady
Shared.RefreshInspectSlotButtons = CS_RefreshInspectSlotButtons
Shared.RefreshInspectData = CS_RefreshInspectData
Shared.RefreshItemSlotOverlayTheme = RefreshItemSlotOverlayTheme
Shared.RefreshPlayerSlots = CS_RefreshPlayerSlots
