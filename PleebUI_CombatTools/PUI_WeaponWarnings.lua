local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local WeaponWarnings = {}
ns.WeaponWarnings = WeaponWarnings

local _, class = UnitClass("player")
local hands = {
  { inventorySlot = INVSLOT_MAINHAND, weaponSlot = Enum.WeaponSlot.MainHand, name = "MAIN-HAND" },
  { inventorySlot = INVSLOT_OFFHAND, weaponSlot = Enum.WeaponSlot.OffHand, name = "OFF-HAND" },
}
local trackers = {}
for _, hand in ipairs(hands) do
  trackers[#trackers + 1] = { hand = hand, enchantType = Enum.ItemEnchantType.Imbue }
  trackers[#trackers + 1] = { hand = hand, enchantType = Enum.ItemEnchantType.Temporary }
end
local poisonsSpellID = 2842
local imbueSpells = {
  SHAMAN = { 8017, 8024, 8033, 8232 },
  WARLOCK = { 6366, 2362 },
}
local expiringSeconds = 300
local readyCheckSeconds = 10
local events = CreateFrame("Frame")
local P = ns.Pleebug:DropIn(WeaponWarnings)
local warning
local profile
local pendingUpdate
local refreshTimer
local readyCheckEnd = 0

local function GetClassWeaponBuff()
  if class == "ROGUE" then
    if C_SpellBook.IsSpellKnown(poisonsSpellID) then return "POISON" end
    return
  end

  local spells = imbueSpells[class]
  if spells then
    for _, spellID in ipairs(spells) do
      if C_SpellBook.IsSpellKnown(spellID) then return "IMBUE" end
    end
  end
end

function WeaponWarnings.IsEnabled(db)
  if db.weaponBuffWarnings ~= nil then return db.weaponBuffWarnings == true end
  return class == "ROGUE" or imbueSpells[class] ~= nil
end

local function GetCoatingLabel()
  if class == "ROGUE" then
    if profile.weaponStoneWarnings then return "STONE" end
  elseif not imbueSpells[class] then
    return "WEAPON COATING"
  end
end

local function ScanWeaponBuff(tracker)
  tracker.missing, tracker.expiration = false, nil
  if not tracker.label then return end

  local hand = tracker.hand
  local itemID = GetInventoryItemID("player", hand.inventorySlot)
  if issecretvalue(itemID) or not itemID then return end

  local _, _, _, _, _, itemClass = C_Item.GetItemInfoInstant(itemID)
  if itemClass ~= Enum.ItemClass.Weapon then return end

  local enchants = C_Item.GetWeaponEnchantInfo(hand.weaponSlot)
  if issecretvalue(enchants) then return end
  for _, enchant in pairs(enchants) do
    if issecretvalue(enchant) then return end
    local active, kind = enchant.hasEnchant, enchant.enchantType
    if issecretvalue(active) or issecretvalue(kind) then return end
    if active and kind == tracker.enchantType then
      local timeLeft = enchant.timeLeft
      if not issecretvalue(timeLeft) and timeLeft > 0 then
        tracker.expiration = GetTime() + timeLeft / 1000
      end
      return
    end
  end
  tracker.missing = true
end

local function FormatMinutes(minutes)
  return (minutes > 0 and minutes or "<1") .. " MIN"
end

function WeaponWarnings.CreatePreview(parent)
  local preview = CreateFrame("Frame", nil, parent)
  preview:SetSize(1, 1)
  preview.text = ns.CombatText.AddLine(preview)
  preview.text:SetTextColor(1, 0.1, 0.1, 1)
  return preview
end

function WeaponWarnings.RefreshPreview(preview, db, width)
  local buff = class == "ROGUE" and "POISON" or imbueSpells[class] and "IMBUE" or "WEAPON COATING"
  local message = "MAIN-HAND " .. buff .. " MISSING"
  if class == "ROGUE" and db.weaponStoneWarnings then
    message = message .. "\nMAIN-HAND STONE " .. FormatMinutes(4)
  end
  ns.CombatText.SetFont(preview.text, db.weaponWarningFontSize)
  preview.text:SetText(message)
  preview:SetScale(math.min(1, width / preview.text:GetStringWidth()))
  preview:SetAlpha(WeaponWarnings.IsEnabled(db) and 1 or 0.35)
end

local function CreateWarning()
  warning = ns.CombatText.Create({
    width = 460,
    height = 70,
    moverKey = "quality_weapon_warning",
    label = "Weapon Buff Warning",
    description = "Missing or expiring weapon buffs.",
    optionsTab = "buffTab",
    anchorKey = "weaponWarningAnchor",
    defaults = ns.QualityAPI.PositionDefaults.weaponWarning,
    sizeKey = "weaponWarningFontSize",
    minSize = 16,
    maxSize = 72,
    isAvailable = function() return WeaponWarnings.IsEnabled(profile) end,
  })
  warning.text:SetTextColor(1, 0.1, 0.1, 1)
  warning:Hide()
end

local function CancelRefresh()
  if refreshTimer then
    refreshTimer:Cancel()
    refreshTimer = nil
  end
end

local function HideWarning()
  CancelRefresh()
  if warning then warning:Hide() end
end

local function RenderWarning()
  CancelRefresh()
  local now = GetTime()
  local readyCheck = now < readyCheckEnd
  local message, delay
  for _, tracker in ipairs(trackers) do
    local line, nextChange
    if tracker.missing then
      line = tracker.hand.name .. " " .. tracker.label .. " MISSING"
    elseif tracker.expiration then
      local remaining = math.max(tracker.expiration - now, 0)
      local expiring = remaining <= expiringSeconds
      if expiring or readyCheck then
        local minutes = math.floor(remaining / 60)
        line = tracker.hand.name .. " " .. tracker.label .. " " .. FormatMinutes(minutes)
        if not expiring then line = "|cffffffff" .. line .. "|r" end
        if minutes > 0 then nextChange = remaining - minutes * 60 end
      else
        nextChange = remaining - expiringSeconds
      end
    end
    if line then message = message and (message .. "\n" .. line) or line end
    if nextChange then delay = delay and math.min(delay, nextChange) or nextChange end
  end

  if message then warning.text:SetText(message) end
  warning:SetShown(message ~= nil)
  if delay then
    if readyCheck then delay = math.min(delay, readyCheckEnd - now) end
    refreshTimer = C_Timer.NewTimer(delay, RenderWarning)
  end
end

local function UpdateWarning()
  if InCombatLockdown() then
    HideWarning()
    return
  end

  local dead = UnitIsDeadOrGhost("player")
  if not issecretvalue(dead) and not dead then
    local classLabel, coatingLabel = GetClassWeaponBuff(), GetCoatingLabel()
    for _, tracker in ipairs(trackers) do
      if tracker.enchantType == Enum.ItemEnchantType.Imbue then
        tracker.label = classLabel
      else
        tracker.label = coatingLabel
      end
      ScanWeaponBuff(tracker)
    end
    RenderWarning()
    return
  end
  HideWarning()
end
UpdateWarning = P:Def("UpdateWarning", UpdateWarning)

local function FlushUpdate()
  pendingUpdate = nil
  UpdateWarning()
end

local function UpdateEvents(enteringCombat)
  if pendingUpdate then
    pendingUpdate:Cancel()
    pendingUpdate = nil
  end
  events:UnregisterAllEvents()
  if not WeaponWarnings.IsEnabled(profile) then
    HideWarning()
    return
  end

  if enteringCombat or InCombatLockdown() then
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    HideWarning()
    return
  end

  events:RegisterEvent("PLAYER_REGEN_DISABLED")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  events:RegisterEvent("WEAPON_ENCHANT_CHANGED")
  events:RegisterEvent("WEAPON_SLOT_CHANGED")
  events:RegisterEvent("PLAYER_DEAD")
  events:RegisterEvent("PLAYER_ALIVE")
  events:RegisterEvent("PLAYER_UNGHOST")
  events:RegisterEvent("READY_CHECK")
  if class == "ROGUE" or imbueSpells[class] then
    events:RegisterEvent("SPELLS_CHANGED")
  end
  UpdateWarning()
end

events:SetScript("OnEvent", function(_, event, slot)
  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    UpdateEvents(event == "PLAYER_REGEN_DISABLED")
  elseif event == "READY_CHECK" then
    readyCheckEnd = GetTime() + readyCheckSeconds
    UpdateWarning()
  elseif event == "PLAYER_DEAD" then
    HideWarning()
  elseif not pendingUpdate and (event ~= "PLAYER_EQUIPMENT_CHANGED"
    or slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND)
  then
    pendingUpdate = C_Timer.NewTimer(0, FlushUpdate)
  end
end)

function WeaponWarnings.Apply(db)
  profile = db
  if WeaponWarnings.IsEnabled(db) then
    if not warning then CreateWarning() end
    warning:ApplyAnchor()
    warning:SetFontSize(db.weaponWarningFontSize)
  end
  UpdateEvents()
end
