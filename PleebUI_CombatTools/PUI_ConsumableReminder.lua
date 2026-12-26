local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local ConsumableReminder = {}
ns.ConsumableReminder = ConsumableReminder

local buffTypes = {
  { key = "flask", name = "Flask" },
  { key = "food", name = "Food" },
  { key = "dragonbreathChili", name = "Dragonbreath Chili" },
  { key = "alcohol", name = "Alcohol" },
  { key = "strength", name = "Strength" },
  { key = "agility", name = "Agility" },
  { key = "stamina", name = "Stamina" },
  { key = "intellect", name = "Intellect" },
  { key = "spirit", name = "Spirit" },
  { key = "crit", name = "Crit" },
  { key = "attackPower", name = "Attack power" },
  { key = "physicalDamage", name = "Physical damage" },
  { key = "spellPower", name = "Spell power" },
  { key = "firePower", name = "Fire power" },
  { key = "frostPower", name = "Frost power" },
  { key = "shadowPower", name = "Shadow power" },
  { key = "naturePower", name = "Nature power" },
  { key = "holyPower", name = "Holy power" },
  { key = "healingPower", name = "Healing power" },
  { key = "manaRegen", name = "Mana regen" },
  { key = "healthRegen", name = "Health regen" },
  { key = "health", name = "Health" },
  { key = "armor", name = "Armor" },
  { key = "fireResistance", name = "Fire resistance" },
  { key = "frostResistance", name = "Frost resistance" },
  { key = "shadowResistance", name = "Shadow resistance" },
  { key = "fireProtection", name = "Fire protection" },
  { key = "crystalSpire", name = "Crystal Spire" },
  { key = "blastedLands", name = "Blasted Lands" },
  { key = "zanza", name = "Zanza" },
}

local consumables = {
  {
    types = { "flask" },
    spells = { 17626, 17627, 17628, 17629, 1293740, 1293741, 1293742, 1293743 },
    items = { 13510, 13511, 13512, 13513, 274273, 274274, 274275, 274276 },
  },
  {
    types = { "food" },
    spells = {
      18125, 18141, 18191, 19705, 19706, 19708, 19709, 19710, 19711, 23697, 24799, 24870, 25661,
      25694, 25941, 1225778, 1225779, 1225780, 1225782, 1248406, 1248420, 1248421, 1248422, 1249519,
      1249520, 1249523, 1249926, 1249927, 1302064, 1319310,
    },
    items = {
      724, 787, 1017, 1082, 2680, 2681, 2682, 2683, 2684, 2685, 2687, 2888, 3220, 3662, 3663,
      3664, 3665, 3666, 3726, 3727, 3728, 3729, 4457, 4592, 5095, 5472, 5474, 5477, 5479, 5480,
      5525, 5526, 5527, 6038, 6290, 6887, 6888, 6890, 7806, 7807, 7808, 8364, 11584, 11950,
      12209, 12210, 12212, 12213, 12214, 12215, 12216, 12218, 12224, 13810, 13813, 13851, 13927,
      13928, 13929, 13931, 13932, 13933, 13934, 13935, 16766, 16971, 17197, 17198, 17222, 18045,
      18254, 19318, 20074, 20452, 20516, 21023, 21072, 21217, 21254, 206177, 238637, 238638,
      238639, 249865, 249866, 249867, 249868, 249869, 249870, 249871, 249872, 249873, 249874,
      249875, 249876, 250065, 250066, 250067, 250068, 250069, 250070, 250071, 250072, 250073,
      250074, 250075, 250076, 250077, 250078, 250079, 250080, 250081, 263509, 263512, 268912,
      268913, 274971, 274976, 286152, 287973, 287974,
    },
  },
  { types = { "dragonbreathChili" }, spells = { 15852 }, items = { 12217 } },
  {
    types = { "alcohol" },
    spells = { 5909, 20875, 22789, 22790, 25037, 25722, 25804 },
    items = { 5265, 17048, 18269, 18284, 20709, 21114, 21151, 287972 },
  },
  {
    types = { "strength" },
    spells = { 2367, 3164, 8118, 8119, 8120, 11405, 12179, 16323, 1250984 },
    items = { 954, 2289, 2454, 3391, 4426, 9206, 10310, 12451, 250349 },
  },
  { types = { "strength", "stamina" }, spells = { 17537 }, items = { 13453 } },
  { types = { "strength", "agility" }, spells = { 1250985 }, items = { 250350 } },
  { types = { "strength", "crit" }, spells = { 1250986 }, items = { 250351 } },
  {
    types = { "agility" },
    spells = { 2374, 3160, 8115, 8116, 8117, 11328, 11334, 12174 },
    items = { 1477, 2457, 3012, 3390, 4425, 8949, 9187, 10309 },
  },
  { types = { "agility", "crit" }, spells = { 17538 }, items = { 13452 } },
  { types = { "agility", "intellect" }, spells = { 1250918 }, items = { 250328 } },
  {
    types = { "stamina" },
    spells = { 8099, 8100, 8101, 12178 },
    items = { 1180, 1711, 4422, 10307 },
  },
  {
    types = { "intellect" },
    spells = {
      3166, 8096, 8097, 8098, 11396, 12176, 16327, 1250988, 1250989, 1296202, 1302285, 1302303,
    },
    items = {
      955, 2290, 3383, 4419, 9179, 10308, 12458, 250353, 250354, 275069, 277483, 277493,
    },
  },
  { types = { "intellect", "spirit" }, spells = { 17535 }, items = { 13447 } },
  { types = { "intellect", "crit" }, spells = { 1250940 }, items = { 250337 } },
  {
    types = { "spirit" },
    spells = { 8112, 8113, 8114, 12177, 15231, 1250974, 1250976, 1250978, 1250979 },
    items = { 1181, 1712, 4424, 10306, 11563, 250344, 250345, 250346, 250347 },
  },
  { types = { "spirit", "crit" }, spells = { 1250941, 1250981 }, items = { 250338, 250348 } },
  { types = { "attackPower" }, spells = { 16329, 17038 }, items = { 12460, 12820, 246948 } },
  { types = { "physicalDamage" }, spells = { 1245249 }, items = { 247755 } },
  {
    types = { "spellPower" },
    spells = { 11390, 17539, 439959, 1245244, 1250971 },
    items = { 9155, 13454, 217398, 247754, 250342 },
  },
  { types = { "firePower" }, spells = { 7844 }, items = { 6373 } },
  { types = { "frostPower" }, spells = { 21920 }, items = { 17708 } },
  { types = { "shadowPower" }, spells = { 11474 }, items = { 9264 } },
  { types = { "naturePower" }, spells = { 1250972 }, items = { 250343 } },
  { types = { "holyPower" }, spells = { 1310077 }, items = { 21546 } },
  {
    types = { "healingPower" },
    spells = { 1250922, 1250924, 1250925, 1250926 },
    items = { 250330, 250331, 250332, 250333 },
  },
  {
    types = { "manaRegen" },
    spells = { 24363, 1250942, 1250944, 1250948 },
    items = { 20007, 250339, 250340, 250341 },
  },
  { types = { "manaRegen", "healthRegen" }, spells = { 1250932 }, items = { 250336 } },
  {
    types = { "healthRegen" },
    spells = { 3219, 3222, 3223, 24361 },
    items = { 3382, 3388, 3826, 20004 },
  },
  {
    types = { "health" },
    spells = { 2378, 3593, 1250928, 1250931 },
    items = { 2458, 3825, 250334, 250335 },
  },
  { types = { "health", "armor" }, spells = { 1250920 }, items = { 250329 } },
  {
    types = { "armor" },
    spells = { 673, 3220, 8091, 8094, 8095, 11348, 11349, 12175, 15233 },
    items = { 1177, 1478, 3013, 3389, 4421, 5997, 8951, 10305, 11564, 13445 },
  },
  { types = { "fireResistance" }, spells = { 16326 }, items = { 12455 } },
  { types = { "frostResistance" }, spells = { 16325 }, items = { 12457 } },
  { types = { "shadowResistance" }, spells = { 11371 }, items = { 9088 } },
  { types = { "fireProtection" }, spells = { 29432 }, items = { 22682 } },
  { types = { "crystalSpire" }, spells = { 15279 }, items = { 11567 } },
  {
    types = { "blastedLands" },
    spells = { 10667, 10668, 10669, 10692, 10693 },
    items = { 8410, 8411, 8412, 8423, 8424 },
  },
  {
    types = { "zanza" },
    spells = { 24382, 24383, 24417, 30003 },
    items = { 20079, 20080, 20081 },
  },
}

local typesByKey = {}
local typeNames = {}
local typesByItem = {}
local expiringSeconds = 300
local iconSize = 40
local iconSpacing = 6
-- Blizzard centers its 112-high ready check popup 10 below the middle of the screen.
-- The row uses that position instead of an anchor, which would make the popup protected too.
local rowOffset = 56
local events = CreateFrame("Frame")
local carriedItems = {}
local buttons = {}
local shownCount = 0
local row
local rowPlaced
local profile
local active
local bagsChanged
local pendingUpdate
local refreshTimer

ConsumableReminder.TypeNames = typeNames

for _, buffType in ipairs(buffTypes) do
  buffType.spells = {}
  typesByKey[buffType.key] = buffType
  typeNames[buffType.key] = buffType.name
end
for _, consumable in ipairs(consumables) do
  local types = {}
  for index, key in ipairs(consumable.types) do
    local buffType = typesByKey[key]
    types[index] = buffType
    buffType.sampleItem = buffType.sampleItem or consumable.items[1]
    tAppendAll(buffType.spells, consumable.spells)
  end
  for _, itemID in ipairs(consumable.items) do
    typesByItem[itemID] = types
  end
end

local function CreateIcon(frameType, parent, template)
  local icon = CreateFrame(frameType, nil, parent, template)
  icon:SetSize(iconSize, iconSize)
  icon.icon = icon:CreateTexture(nil, "ARTWORK")
  icon.icon:SetAllPoints(icon)
  ns.IconSkin.MakeIconSquare(icon, { crop = 0.08 })
  ns.IconSkin.ApplyBorder(icon, { enabled = true, thickness = 2 })
  icon.time = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  icon.time:SetPoint("CENTER")
  ns.Theme.ApplyFont(icon.time, "body", nil, nil, "qualityOfLife")
  icon.time:SetTextColor(1, 0.1, 0.1, 1)
  icon.count = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
  ns.Theme.ApplyFont(icon.count, "body", nil, nil, "qualityOfLife")
  return icon
end

local function SetIconState(icon, count, remaining)
  icon.count:SetText(count > 1 and count or "")
  icon.time:SetText(remaining and SecondsToClock(math.ceil(remaining)) or "")
end

local function GetLastUsedItems()
  local char = ns.Addon.db.char
  char.lastUsedConsumables = char.lastUsedConsumables or {}
  return char.lastUsedConsumables
end

local function RememberItem(itemID)
  local lastUsed = GetLastUsedItems()
  for _, buffType in ipairs(typesByItem[itemID]) do lastUsed[buffType.key] = itemID end
end

local function OnIconClick(self)
  RememberItem(self.itemID)
  local _, spellID = C_Item.GetItemSpell(self.itemID)
  for _, buffType in ipairs(typesByItem[self.itemID]) do buffType.usedSpell = spellID end
end

local function OnIconEnter(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(self.itemID)
  GameTooltip:Show()
end

local function CreateButton(index)
  local button = CreateIcon("Button", row, "SecureActionButtonTemplate")
  button:SetPoint("LEFT", row, "LEFT", (index - 1) * (iconSize + iconSpacing), 0)
  button:RegisterForClicks("AnyUp", "AnyDown")
  button:SetAttribute("type", "item")
  button:SetAttribute("unit", "player")
  button:SetHighlightTexture([[Interface\Buttons\ButtonHilight-Square]], "ADD")
  button:SetScript("PostClick", OnIconClick)
  button:SetScript("OnEnter", OnIconEnter)
  button:SetScript("OnLeave", GameTooltip_Hide)
  buttons[index] = button
  return button
end

local function FindShownButton(itemID)
  for index = 1, shownCount do
    if buttons[index].itemID == itemID then return buttons[index] end
  end
end

-- Icons keep their place until the ready check ends, so a click never lands on an icon that just moved.
local function AddButton(itemID)
  shownCount = shownCount + 1
  local button = buttons[shownCount] or CreateButton(shownCount)
  button.itemID = itemID
  button:SetAttribute("item", "item:" .. itemID)
  button.icon:SetTexture(C_Item.GetItemIconByID(itemID))
  return button
end

local function ScanBags()
  bagsChanged = false
  wipe(carriedItems)
  local level = UnitLevel("player")
  for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local itemID = C_Container.GetContainerItemID(bag, slot)
      if itemID and typesByItem[itemID] and not carriedItems[itemID] then
        local _, _, _, _, requiredLevel = C_Item.GetItemInfo(itemID)
        if requiredLevel and requiredLevel <= level and C_PlayerInfo.CanUseItem(itemID) then
          carriedItems[itemID] = requiredLevel
        end
      end
    end
  end
end

local function GetBuffExpiration(spellID)
  local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
  if aura then return aura.expirationTime > 0 and aura.expirationTime or math.huge end
end

local function RememberActiveItems()
  local expirations = {}
  local lastUsed = GetLastUsedItems()
  for itemID in pairs(carriedItems) do
    local _, spellID = C_Item.GetItemSpell(itemID)
    local expiration = spellID and GetBuffExpiration(spellID)
    if expiration then
      for _, buffType in ipairs(typesByItem[itemID]) do
        if expiration > (expirations[buffType.key] or 0) then
          expirations[buffType.key] = expiration
          lastUsed[buffType.key] = itemID
        end
      end
    end
  end
end

local function ScanBuffs()
  for _, buffType in ipairs(buffTypes) do
    buffType.expiration = nil
    if ConsumableReminder.IsTypeEnabled(profile, buffType.key) then
      for _, spellID in ipairs(buffType.spells) do
        local expiration = GetBuffExpiration(spellID)
        if expiration then
          buffType.expiration = math.max(buffType.expiration or 0, expiration)
        end
      end
      -- Eating puts its own aura on the player before the food buff appears.
      buffType.inUse = buffType.usedSpell and GetBuffExpiration(buffType.usedSpell) ~= nil
        and (not buffType.expiration or buffType.expiration - GetTime() <= expiringSeconds)
        and not tContains(buffType.spells, buffType.usedSpell)
    end
  end
end

local function PickItem(buffType, lastUsed)
  local bestItem, bestScore
  for itemID, requiredLevel in pairs(carriedItems) do
    local matches, needed = false, 0
    for _, itemType in ipairs(typesByItem[itemID]) do
      if itemType == buffType then matches = true end
      if itemType.needed then needed = needed + 1 end
    end
    if matches then
      local score = needed * 1000 + requiredLevel
      if FindShownButton(itemID) then score = score + 100000 end
      if lastUsed[buffType.key] == itemID then score = score + 1000000 end
      if not bestScore or score > bestScore or score == bestScore and itemID > bestItem then
        bestItem, bestScore = itemID, score
      end
    end
  end
  return bestItem
end

local function CancelTimers()
  if refreshTimer then
    refreshTimer:Cancel()
    refreshTimer = nil
  end
  if pendingUpdate then
    pendingUpdate:Cancel()
    pendingUpdate = nil
  end
end

local function HideIcons()
  for index = 1, shownCount do buttons[index]:Hide() end
end

local function RenderIcons()
  if refreshTimer then
    refreshTimer:Cancel()
    refreshTimer = nil
  end

  local now = GetTime()
  local delay
  for _, buffType in ipairs(buffTypes) do
    local remaining = buffType.expiration and math.max(buffType.expiration - now, 0)
    buffType.remaining = remaining
    buffType.covered = false
    buffType.needed = ConsumableReminder.IsTypeEnabled(profile, buffType.key) and not buffType.inUse
      and (not remaining or remaining <= expiringSeconds)
    if remaining and remaining > 0 and remaining < math.huge then
      local nextChange = remaining - expiringSeconds
      if nextChange <= 0 then nextChange = remaining - math.ceil(remaining) + 1 end
      delay = delay and math.min(delay, nextChange) or nextChange
    end
  end

  for index = 1, shownCount do buttons[index].wanted = false end
  local lastUsed = GetLastUsedItems()
  for _, buffType in ipairs(buffTypes) do
    if buffType.needed and not buffType.covered then
      local itemID = PickItem(buffType, lastUsed)
      if itemID then
        local missing, remaining = false, math.huge
        for _, itemType in ipairs(typesByItem[itemID]) do
          itemType.covered = true
          if itemType.needed then
            if itemType.remaining then
              remaining = math.min(remaining, itemType.remaining)
            else
              missing = true
            end
          end
        end
        local button = FindShownButton(itemID) or AddButton(itemID)
        SetIconState(button, C_Item.GetItemCount(itemID), not missing and remaining or nil)
        button.wanted = true
      end
    end
  end

  for index = 1, shownCount do buttons[index]:SetShown(buttons[index].wanted) end

  if not rowPlaced and shownCount > 0 then
    rowPlaced = true
    row:SetWidth(shownCount * (iconSize + iconSpacing) - iconSpacing)
  end
  if delay then refreshTimer = C_Timer.NewTimer(delay, RenderIcons) end
end

local function UpdateReminder()
  CancelTimers()
  local dead = UnitIsDeadOrGhost("player")
  if C_Secrets.ShouldAurasBeSecret() or issecretvalue(dead) or dead then
    HideIcons()
    return
  end
  if bagsChanged then ScanBags() end
  ScanBuffs()
  RenderIcons()
end

local function StopReminder()
  CancelTimers()
  events:UnregisterAllEvents()
  if ConsumableReminder.IsEnabled(profile) then events:RegisterEvent("READY_CHECK") end
  if active then
    active = false
    HideIcons()
    row:Hide()
  end
end

local function StartReminder()
  -- Raid only by design: party ready checks do not show the reminder.
  if InCombatLockdown() or not IsInRaid() then return end
  if not row then
    row = CreateFrame("Frame", nil, UIParent)
    row:SetSize(iconSize, iconSize)
    row:SetPoint("BOTTOM", UIParent, "CENTER", 0, rowOffset)
    row:SetFrameStrata("DIALOG")
  end
  HideIcons()
  active, bagsChanged, rowPlaced, shownCount = true, true, false, 0
  for _, buffType in ipairs(buffTypes) do buffType.usedSpell = nil end
  row:Show()

  events:RegisterEvent("READY_CHECK_FINISHED")
  events:RegisterEvent("GROUP_LEFT")
  events:RegisterEvent("PLAYER_REGEN_DISABLED")
  events:RegisterEvent("BAG_UPDATE_DELAYED")
  events:RegisterUnitEvent("UNIT_AURA", "player")
  events:RegisterEvent("PLAYER_DEAD")
  events:RegisterEvent("PLAYER_ALIVE")
  events:RegisterEvent("PLAYER_UNGHOST")
  if not C_Secrets.ShouldAurasBeSecret() then
    ScanBags()
    RememberActiveItems()
  end
  UpdateReminder()
end

events:SetScript("OnEvent", function(_, event)
  if event == "READY_CHECK" then
    StartReminder()
  elseif event == "READY_CHECK_FINISHED" or event == "GROUP_LEFT" or event == "PLAYER_REGEN_DISABLED" then
    -- Combat lockdown starts after PLAYER_REGEN_DISABLED, so the secure icons can still be hidden here.
    StopReminder()
  else
    if event == "BAG_UPDATE_DELAYED" then bagsChanged = true end
    if not pendingUpdate then pendingUpdate = C_Timer.NewTimer(0, UpdateReminder) end
  end
end)

function ConsumableReminder.IsEnabled(db)
  return db.consumableReminder == true
end

function ConsumableReminder.IsTypeEnabled(db, key)
  local disabledTypes = db.consumableReminderDisabledTypes
  return not (disabledTypes and disabledTypes[key])
end

function ConsumableReminder.SetTypeEnabled(db, key, enabled)
  db.consumableReminderDisabledTypes = db.consumableReminderDisabledTypes or {}
  db.consumableReminderDisabledTypes[key] = not enabled or nil
end

function ConsumableReminder.CreatePreview(parent)
  local preview = CreateFrame("Frame", nil, parent)
  preview:SetSize(iconSize, iconSize)
  preview.icons = {}
  for index = 1, 4 do
    local icon = CreateIcon("Frame", preview)
    icon:SetPoint("LEFT", preview, "LEFT", (index - 1) * (iconSize + iconSpacing), 0)
    SetIconState(icon, index == 2 and 1 or 5, index == 4 and 222 or nil)
    preview.icons[index] = icon
  end
  return preview
end

function ConsumableReminder.RefreshPreview(preview, db)
  local count = 0
  for _, buffType in ipairs(buffTypes) do
    if count < #preview.icons and ConsumableReminder.IsTypeEnabled(db, buffType.key) then
      count = count + 1
      preview.icons[count].icon:SetTexture(C_Item.GetItemIconByID(buffType.sampleItem))
    end
  end
  for index, icon in ipairs(preview.icons) do icon:SetShown(index <= count) end
  preview:SetWidth(math.max(1, count * (iconSize + iconSpacing) - iconSpacing))
  preview:SetAlpha(ConsumableReminder.IsEnabled(db) and 1 or 0.35)
end

function ConsumableReminder.Apply(db)
  profile = db
  if not ConsumableReminder.IsEnabled(profile) then
    StopReminder()
  elseif active then
    UpdateReminder()
  else
    events:RegisterEvent("READY_CHECK")
  end
end
