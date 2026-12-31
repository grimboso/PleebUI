local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local CreateFrame = _G.CreateFrame
local C_Spell = _G.C_Spell
local issecretvalue = _G.issecretvalue
local ipairs = _G.ipairs
local pairs = _G.pairs
local tostring = _G.tostring
local type = _G.type
local Cooldowns = ns.Modules.CooldownManager
local PCMRuntime = ns.PCMRuntime
local BarWidget = ns.BarWidget
local Presentation = ns.Presentation
local PCMPresentation = ns.PCMPresentation
local CustomBars = ns.PCMCustomBars
local CustomIcons = ns.PCMCustomIcons
local Round = ns.Pixel.Round
local Clamp = ns.Util.Clamp

local INTERPOLATION = Enum.StatusBarInterpolation.Immediate
local ELAPSED_TIME = Enum.StatusBarTimerDirection.ElapsedTime
local REMAINING_TIME = Enum.StatusBarTimerDirection.RemainingTime

local P = ns.Pleebug:DropIn(Cooldowns, { name = "PCM", bucket = "CustomChargeCooldownBars" })

local host = {
  bars = {},
  keys = {},
  enabled = false,
  eventsRegistered = false,
  pendingAvailability = false,
}
local eventFrame = CreateFrame("Frame")
local updateQueue

local function _CSB_GetMaxCharges(chargeInfo)
  return Clamp(chargeInfo.maxCharges, 1, 60)
end

local function _CSB_GetTrackedCharges(cfg)
  local spellID, known = PCMRuntime:ResolveTrackedSpell(Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg))
  if known then
    return C_Spell.GetSpellCharges(spellID)
  end
end

local function _CSB_IsLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  return _CSB_GetTrackedCharges(cfg) ~= nil
end

local function _CSB_SetFillDesaturated(bar, desaturated)
  for _, slot in ipairs(bar.chargeSlots) do
    slot.rechargeBar:GetStatusBarTexture():SetDesaturated(desaturated)
    slot.fullBar:GetStatusBarTexture():SetDesaturated(desaturated)
  end
end

local function _CSB_EnsureBar(id)
  local bar = host.bars[id]
  if bar then
    return bar
  end

  local idText = tostring(id)
  bar = Presentation.Create("PCMBar", UIParent, {
    name = "PleebUI_PCM_CooldownStackBar_" .. idText:gsub("[^%w]", "_"),
    template = "charge",
  })
  host.bars[id] = bar

  bar.id = id
  bar.trackerKey = "charge:" .. idText
  bar.stateGlowKey = "charge-state:" .. idText
  bar.SetFillDesaturated = _CSB_SetFillDesaturated
  bar.timerBinding = BarWidget.CreateDurationBinding(bar.timerText)
  return bar
end

local function _CSB_ApplyAnchor(bar, cfg)
  bar.frame:ClearAllPoints()
  if cfg.posX then
    bar.frame:SetPoint("CENTER", UIParent, "CENTER", Round(cfg.posX), Round(cfg.posY))
  else
    bar.frame:SetPoint("CENTER", UIParent, "CENTER", 0, Round(180 - ((bar.order - 1) * 44)))
  end
end

local moverAdapter = {
  moverPrefix = "PCMChargeCooldownBar:",
  optionsPrefix = "chargeSpell:",
  groupKey = "chargeBars",
  groupLabel = "Custom Charge Bars",
  quickSettingsDescription = "Live charge bar settings.",
  textureKeys = { "texture" },
  borderColorKey = "slotBorderColor",
  backgroundColorKey = "slotBackgroundColor",
  widthMin = 80,
  heightMin = 6,
  heightMax = 80,
  borderMax = 5,
  fontMin = 8,
  fontMax = 28,
}

function moverAdapter.GetFontSizeKey()
  return "fontSize"
end

function moverAdapter.GetBorderSize(cfg)
  return cfg.showSlotBorder and cfg.slotBorderThickness or 0
end

function moverAdapter.SetBorderSize(cfg, size)
  cfg.slotBorderThickness = size
  cfg.showSlotBorder = size > 0
end

function moverAdapter.GetFrame(id)
  return host.bars[id] and host.bars[id].frame
end

function moverAdapter.IsShown(id)
  local bar = host.bars[id]
  return bar ~= nil and bar.enabled == true and bar.cfg.presentation == "BAR"
end

function moverAdapter.SavePosition(id, cfg, x, y)
  cfg.posX = x
  cfg.posY = y
  _CSB_ApplyAnchor(host.bars[id], cfg)
end

function moverAdapter.ResetPosition(id, cfg)
  cfg.posX = nil
  cfg.posY = nil
  _CSB_ApplyAnchor(host.bars[id], cfg)
end

function moverAdapter.Refresh(id, flags)
  Cooldowns:CooldownStackBars_RefreshBar(id, flags)
end

local function _CSB_ApplyPresentation(bar, cfg)
  Presentation.Apply("PCMBar", bar, {
    config = cfg,
    skipVisibility = true,
    width = cfg.width,
    height = cfg.height,
    showIcon = cfg.showIcon,
    iconSize = cfg.height,
    maxCharges = bar.maxCharges,
    color = CustomBars.GetBarColor(cfg),
    font = {
      font = cfg.font,
      size = cfg.fontSize,
      flags = cfg.fontOutline,
      color = cfg.fontColor,
    },
  })

  PCMPresentation.ConfigureCustomBarBuffGlow(bar.trackerKey, bar.frame, cfg)
  bar.iconSpellID = nil
  bar.rechargeShown = nil
  bar.chargesAtMaximum = nil
  CustomBars.InvalidateState(bar)
end

local function _CSB_ClearRecharge(bar)
  if bar.rechargeShown == false then
    return
  end

  bar.rechargeShown = false
  bar.timerBinding:Disable()
  bar.timerText:SetText("")
  bar.timerTextContainer:Hide()
  for _, slot in ipairs(bar.chargeSlots) do
    BarWidget.StopTimerBar(slot.rechargeBar)
    slot.rechargeBar:Hide()
  end
end

local function _CSB_ApplyRecharge(bar, cfg, duration)
  local showChanged = bar.rechargeShown ~= true
  local direction = cfg.durationBarFillMode == "drain" and REMAINING_TIME or ELAPSED_TIME
  for _, slot in ipairs(bar.chargeSlots) do
    slot.rechargeBar:SetTimerDuration(duration, INTERPOLATION, direction)
    if showChanged then
      slot.rechargeBar:Show()
    end
  end

  if cfg.showText then
    bar.timerBinding:SetDuration(duration)
  end
  if showChanged then
    bar.rechargeShown = true
    bar.timerTextContainer:SetShown(cfg.showText)
    if cfg.showText then
      bar.timerBinding:Enable()
      bar.timerText:Show()
    else
      bar.timerBinding:Disable()
      bar.timerText:SetText("")
    end
  end
end

local function _CSB_UpdateBar(bar, cfg)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  if not spellID then
    return
  end

  local isBar = cfg.presentation == "BAR"
  local spellChanged = bar.runtimeSpellID ~= spellID
  if spellChanged then
    bar.previousSpellID = bar.runtimeSpellID
    bar.runtimeSpellID = spellID
    bar.iconSpellID = nil
    host.spellIndex = nil
  end

  local chargeInfo = C_Spell.GetSpellCharges(spellID)
  if not chargeInfo then
    _CSB_ClearRecharge(bar)
    CustomBars.ReleaseState(bar)
    bar.chargesAtMaximum = nil
    bar.frame:Hide()
    if not isBar then
      CustomIcons:UpdateCharge(bar.trackerKey, nil, nil, bar.maxCharges, false)
    end
    return
  end

  local maxCharges = _CSB_GetMaxCharges(chargeInfo)
  if maxCharges ~= bar.maxCharges then
    bar.maxCharges = maxCharges
    if isBar then
      _CSB_ApplyPresentation(bar, cfg)
      PCMPresentation.SetCustomBarBuffGlowContextAlpha(bar.trackerKey, bar.visibilityAlpha)
    end
  end

  local iconChanged = bar.iconSpellID ~= spellID
  if iconChanged then
    bar.iconSpellID = spellID
    if isBar then
      bar.icon:SetTexture(PCMRuntime.GetDisplayedSpellTexture(spellID))
    else
      CustomIcons:UpdateSpellIdentity(bar.trackerKey, spellID)
    end
  end

  local active = chargeInfo.isActive == true
  local currentCharges = chargeInfo.currentCharges
  local atMaximum = not active
    and not issecretvalue(currentCharges)
    and currentCharges == maxCharges
  if atMaximum and bar.chargesAtMaximum and not iconChanged then
    return
  end
  bar.chargesAtMaximum = atMaximum

  local duration
  if active then
    duration = C_Spell.GetSpellChargeDuration(spellID)
  end

  if not isBar then
    CustomIcons:UpdateCharge(bar.trackerKey, duration, currentCharges, maxCharges, active)
    return
  end

  bar.frame:Show()
  PCMPresentation.ApplyChargeCount(bar, currentCharges)
  if duration then
    _CSB_ApplyRecharge(bar, cfg, duration)
  else
    _CSB_ClearRecharge(bar)
  end
  CustomBars.ApplyState(bar, cfg, active, bar.visibilityAlpha)
end

_CSB_UpdateBar = P:Def("_CSB_UpdateBar", _CSB_UpdateBar)
updateQueue = CustomBars.CreateUpdateQueue(host, _CSB_UpdateBar)

local function _CSB_ApplyVisibility(bar, cfg)
  local alpha = CustomBars.GetVisibilityAlpha(cfg)
  bar.visibilityAlpha = alpha
  if cfg.presentation == "BAR" then
    PCMPresentation.SetCustomBarBuffGlowContextAlpha(bar.trackerKey, alpha)
    CustomBars.ApplyState(bar, cfg, nil, alpha)
  else
    CustomIcons:RefreshVisibility(bar.trackerKey, CustomBars.inCombat)
  end
end

local function _CSB_ReleaseSpell(bar)
  bar.runtimeSpellID = nil
  bar.previousSpellID = nil
  bar.chargesAtMaximum = nil
  CustomBars.ReleaseState(bar)
  _CSB_ClearRecharge(bar)
end

local function _CSB_DisableBar(bar)
  bar.enabled = false
  updateQueue:Remove(bar)
  PCMPresentation.DisableCustomBarBuffGlow(bar.trackerKey)
  CustomIcons:Release(bar.trackerKey)
  _CSB_ReleaseSpell(bar)
  bar.frame:Hide()
end

local function _CSB_ConfigureIcon(bar, cfg, index)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  CustomIcons:Configure(bar.trackerKey, cfg, {
    kind = "charge",
    label = Cooldowns.GetCustomBarDisplayName(cfg) .. " icon",
    optionsString = "CooldownManager,customTrackers,chargeSpell:" .. tostring(bar.id),
    moverKey = "PCM_CustomChargeIcon_" .. tostring(bar.id),
    defaultY = 60 - ((index - 1) * 50),
    spellID = spellID,
    texture = PCMRuntime.GetDisplayedSpellTexture(spellID),
    inCombat = CustomBars.inCombat,
  })
end

local function _CSB_ApplyBar(bar, cfg, index)
  bar.visibilityAlpha = CustomBars.GetVisibilityAlpha(cfg)
  bar.chargesAtMaximum = nil
  if cfg.presentation == "BAR" then
    CustomIcons:Release(bar.trackerKey)
    _CSB_ApplyPresentation(bar, cfg)
    _CSB_ApplyAnchor(bar, cfg)
    CustomBars.RegisterMover(moverAdapter, bar.id, cfg)
  else
    CustomBars.UnregisterMover(moverAdapter, bar.id)
    PCMPresentation.DisableCustomBarBuffGlow(bar.trackerKey)
    _CSB_ReleaseSpell(bar)
    bar.frame:Hide()
    _CSB_ConfigureIcon(bar, cfg, index)
  end

  _CSB_UpdateBar(bar, cfg)
  _CSB_ApplyVisibility(bar, cfg)
end

local function _CSB_SetEventsRegistered(enabled)
  if host.eventsRegistered == enabled then
    return
  end

  host.eventsRegistered = enabled
  if enabled then
    eventFrame:RegisterEvent("SPELL_UPDATE_CHARGES")
    eventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    eventFrame:RegisterEvent("SPELL_UPDATE_USES")
  else
    eventFrame:UnregisterAllEvents()
  end
end

-- Without force, only bars whose settings table, spell, view or position in the list changed
-- are built again.
local function _CSB_BuildBars(force)
  if InCombatLockdown() then
    host.pendingAvailability = true
  end

  local root = Cooldowns.GetCooldownStackBarsDB()
  for key, cfg in pairs(root) do
    Cooldowns.NormalizeCooldownStackBarEntry(cfg, key)
  end

  local keys, active = {}, {}
  local anyChange = false
  local order = 1
  for index, key in ipairs(CustomBars.GetSortedKeys(root)) do
    local cfg = root[key]
    local chargeInfo = cfg.enabled ~= false and _CSB_GetTrackedCharges(cfg)
    if chargeInfo then
      local bar = _CSB_EnsureBar(key)
      local changed = force
        or bar.enabled ~= true
        or bar.cfg ~= cfg
        or bar.builtSpellID ~= cfg.trackedSpellID
        or bar.builtPresentation ~= cfg.presentation
        or bar.builtIndex ~= index
        or bar.order ~= order

      bar.cfg = cfg
      bar.enabled = true
      bar.order = order
      bar.builtSpellID = cfg.trackedSpellID
      bar.builtPresentation = cfg.presentation
      bar.builtIndex = index
      active[key] = true
      keys[#keys + 1] = key

      if changed then
        anyChange = true
        bar.maxCharges = _CSB_GetMaxCharges(chargeInfo)
        _CSB_ApplyBar(bar, cfg, index)
      end
      if cfg.presentation == "BAR" then
        order = order + 1
      end
    end
  end

  host.keys = keys
  host.spellIndex = nil

  for key, bar in pairs(host.bars) do
    if not active[key] and bar.enabled then
      anyChange = true
      _CSB_DisableBar(bar)
      CustomBars.RefreshMover(moverAdapter, bar.id)
    end
  end

  updateQueue:AddAll()
  _CSB_SetEventsRegistered(host.enabled and #keys > 0)
  CustomBars.UpdateRuleEvents()
  if anyChange or force then
    ns.Modules.PCM_BB:QueueViewerHiddenState()
  end
end

local function _CSB_HasBarChange()
  local root = Cooldowns.GetCooldownStackBarsDB()
  for _, key in ipairs(host.keys) do
    if not root[key] then
      return true
    end
  end
  for key, cfg in pairs(root) do
    local bar = host.bars[key]
    local built = bar ~= nil
      and bar.enabled == true
      and bar.cfg == cfg
      and bar.builtSpellID == Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
    if built ~= _CSB_IsLoaded(cfg) then
      return true
    end
  end
  return false
end

local function _CSB_QueueSpell(spellID)
  if issecretvalue(spellID) or type(spellID) ~= "number" then
    return
  end

  local bars = CustomBars.GetBarsForSpell(host, spellID)
  if bars then
    for bar in pairs(bars) do
      updateQueue:Add(bar)
    end
  end
end

eventFrame:SetScript("OnEvent", function(_, event, spellID, baseSpellID)
  if event == "SPELL_UPDATE_CHARGES" then
    -- This event names no spell, so every bar is checked.
    updateQueue:AddAll()
  else
    _CSB_QueueSpell(spellID)
    _CSB_QueueSpell(baseSpellID)
  end
end)

function Cooldowns:CooldownStackBars_Rebuild()
  if host.enabled then
    _CSB_BuildBars(true)
  end
end

function Cooldowns:CooldownStackBars_ReconcileAvailability()
  if not host.enabled then
    return
  end

  if InCombatLockdown() or ns.PCM_IsTransitionPending() then
    host.pendingAvailability = true
    updateQueue:AddAll()
    return
  end

  host.pendingAvailability = false
  if _CSB_HasBarChange() then
    _CSB_BuildBars(false)
  else
    updateQueue:AddAll()
  end
end

function Cooldowns:CooldownStackBars_RefreshBar(id, flags)
  local bar = host.bars[id]
  if not host.enabled or not bar or not bar.enabled then
    return
  end

  local cfg = bar.cfg
  if cfg.presentation == "BAR" and (flags.layout or flags.presentation) then
    _CSB_ApplyPresentation(bar, cfg)
    if flags.layout then
      _CSB_ApplyAnchor(bar, cfg)
      CustomBars.RegisterMover(moverAdapter, id, cfg)
    end
    _CSB_UpdateBar(bar, cfg)
  end
  _CSB_ApplyVisibility(bar, cfg)
end

function Cooldowns:CooldownStackBars_DeleteBar(id)
  Cooldowns.GetCooldownStackBarsDB()[id] = nil

  local bar = host.bars[id]
  if bar then
    if bar.enabled then
      _CSB_DisableBar(bar)
    end
    PCMPresentation.ReleaseCustomBarBuffGlow(bar.trackerKey)
    host.bars[id] = nil
  end
  CustomIcons:Delete("charge:" .. tostring(id))
  CustomBars.DeleteMover(moverAdapter, id)

  if host.enabled then
    _CSB_BuildBars(false)
  end
  ns.Modules.PCM_BB:QueueViewerHiddenState()
end

local function _CSB_RefreshSpellIcon(baseSpellID)
  if issecretvalue(baseSpellID) or type(baseSpellID) ~= "number" then
    for _, key in ipairs(host.keys) do
      host.bars[key].iconSpellID = nil
    end
    updateQueue:AddAll()
    return
  end

  local bars = CustomBars.GetBarsForSpell(host, baseSpellID)
  if bars then
    for bar in pairs(bars) do
      bar.iconSpellID = nil
      updateQueue:Add(bar)
    end
  end
end

CustomBars.RegisterRuleHost(function(callback)
  for _, key in ipairs(host.keys) do
    local bar = host.bars[key]
    if bar and bar.enabled then
      callback(bar, bar.cfg)
    end
  end
end, _CSB_ApplyVisibility)

PCMRuntime:RegisterSubscriber("CooldownStackBars", {
  OnLifecycleEvent = function(event, ...)
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
      CustomBars.UpdateCombatState(event)
      for _, key in ipairs(host.keys) do
        local bar = host.bars[key]
        _CSB_ApplyVisibility(bar, bar.cfg)
      end
      if event == "PLAYER_REGEN_ENABLED" and host.pendingAvailability then
        Cooldowns:CooldownStackBars_ReconcileAvailability()
      end
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
      if ns.Client.IsRetail122 then
        updateQueue:AddAll()
      end
    elseif event == "SPELL_UPDATE_ICON" then
      _CSB_RefreshSpellIcon(...)
    elseif event == "SPELLS_CHANGED" then
      for _, key in ipairs(host.keys) do
        host.bars[key].iconSpellID = nil
      end
      Cooldowns:CooldownStackBars_ReconcileAvailability()
    elseif event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
      for _, key in ipairs(host.keys) do
        host.bars[key].iconSpellID = nil
      end
      updateQueue:AddAll()
    end
  end,
})

function Cooldowns:CooldownStackBars_Enable()
  host.enabled = true
  CustomBars.inCombat = InCombatLockdown()
  PCMRuntime:SetSubscriberEnabled("CooldownStackBars", true)
  _CSB_BuildBars(true)
end

function Cooldowns:CooldownStackBars_Disable()
  host.enabled = false
  host.pendingAvailability = false
  PCMRuntime:SetSubscriberEnabled("CooldownStackBars", false)
  _CSB_SetEventsRegistered(false)
  updateQueue:Clear()

  for _, bar in pairs(host.bars) do
    if bar.enabled then
      _CSB_DisableBar(bar)
      CustomBars.RefreshMover(moverAdapter, bar.id)
    end
  end
  CustomBars.UpdateRuleEvents()
end

_CSB_ApplyPresentation = P:Def("_CSB_ApplyPresentation", _CSB_ApplyPresentation)
_CSB_ApplyBar = P:Def("_CSB_ApplyBar", _CSB_ApplyBar)
_CSB_ApplyVisibility = P:Def("_CSB_ApplyVisibility", _CSB_ApplyVisibility)
_CSB_ApplyRecharge = P:Def("_CSB_ApplyRecharge", _CSB_ApplyRecharge)
_CSB_BuildBars = P:Def("_CSB_BuildBars", _CSB_BuildBars)
_CSB_HasBarChange = P:Def("_CSB_HasBarChange", _CSB_HasBarChange)
_CSB_QueueSpell = P:Def("_CSB_QueueSpell", _CSB_QueueSpell)
_CSB_RefreshSpellIcon = P:Def("_CSB_RefreshSpellIcon", _CSB_RefreshSpellIcon)
Cooldowns.IsChargeCooldownBarLoaded = _CSB_IsLoaded
Cooldowns.CooldownStackBars_Rebuild = P:Def("Cooldowns:CooldownStackBars_Rebuild", Cooldowns.CooldownStackBars_Rebuild)
Cooldowns.CooldownStackBars_ReconcileAvailability = P:Def("Cooldowns:CooldownStackBars_ReconcileAvailability", Cooldowns.CooldownStackBars_ReconcileAvailability)
Cooldowns.CooldownStackBars_RefreshBar = P:Def("Cooldowns:CooldownStackBars_RefreshBar", Cooldowns.CooldownStackBars_RefreshBar)
Cooldowns.CooldownStackBars_DeleteBar = P:Def("Cooldowns:CooldownStackBars_DeleteBar", Cooldowns.CooldownStackBars_DeleteBar)
