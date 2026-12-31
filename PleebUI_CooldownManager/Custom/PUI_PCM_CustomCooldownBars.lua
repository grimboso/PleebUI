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
local PCMRuntime = ns.PCMRuntime
local BarWidget = ns.BarWidget
local Presentation = ns.Presentation
local PCMPresentation = ns.PCMPresentation
local CustomBars = ns.PCMCustomBars
local CustomIcons = ns.PCMCustomIcons
local Pixel = ns.Pixel
local Round = Pixel.Round
local UnpackColor = ns.Util.UnpackColor

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8x8"
local DEFAULT_BAR_COLOR = { 0.28, 0.67, 0.95, 1 }
local INTERPOLATION = Enum.StatusBarInterpolation.Immediate
local REMAINING_TIME = Enum.StatusBarTimerDirection.RemainingTime
local BAR_GAP = 6

local Cooldowns = ns.Modules.CooldownManager
local P = select(1, ns.Pleebug:DropIn(Cooldowns, { name = "PCM", bucket = "CustomCooldownBars" }))

local host = {
  bars = {},
  keys = {},
  enabled = false,
  eventRegistered = false,
  pendingAvailability = false,
}
local updateQueue

local function _SB_IsLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  local spellID, known = PCMRuntime:ResolveTrackedSpell(Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg))
  return spellID ~= nil and (cfg.forceShow == true or known)
end

local function _SB_ClearText(bar)
  if bar.textShown == false then
    return
  end

  bar.textShown = false
  bar.durationBinding:Disable()
  bar.text:SetText("")
  bar.text:Hide()
end

local function _SB_ApplyText(bar, duration)
  bar.durationBinding:SetDuration(duration)
  if bar.textShown ~= true then
    bar.textShown = true
    bar.durationBinding:Enable()
    bar.text:Show()
  end
  bar.durationBinding:UpdateFontString()
end

local function _SB_SetFillDesaturated(bar, desaturated)
  bar.cooldownBar:GetStatusBarTexture():SetDesaturated(desaturated)
  bar.readyBar:GetStatusBarTexture():SetDesaturated(desaturated)
end

-- The spell can become ready without a cooldown event, so a hidden timer reports the end.
local function _SB_OnCooldownDone(cooldown)
  local bar = cooldown.customBar
  if bar.enabled and bar.lastActive == true and bar.eventActive ~= true then
    bar.eventActive = false
    updateQueue:Add(bar, true)
  end
end

local function _SB_EnsureBar(id)
  local bar = host.bars[id]
  if bar then
    return bar
  end

  local idText = tostring(id)
  bar = Presentation.Create("PCMBar", UIParent, {
    name = "PleebUI_PCM_SpellBar_" .. idText:gsub("[^%w]", "_"),
    kind = "cooldown",
  })
  host.bars[id] = bar

  bar.id = id
  bar.trackerKey = "cooldown:" .. idText
  bar.stateGlowKey = "cooldown-state:" .. idText
  bar.SetFillDesaturated = _SB_SetFillDesaturated
  bar.durationBinding = BarWidget.CreateDurationBinding(bar.valueText)

  local fillClip = CreateFrame("Frame", nil, bar.barFrame)
  fillClip:SetAllPoints(bar.cooldownBar)
  -- A clipping frame on the level of the bar can end up behind the bar background.
  fillClip:SetFrameLevel(bar.barFrame:GetFrameLevel() + 1)
  fillClip:SetClipsChildren(true)
  bar.fillClip = fillClip

  bar.readyBar = CreateFrame("StatusBar", nil, fillClip)
  bar.readyBar:SetFrameLevel(fillClip:GetFrameLevel() + 1)
  Pixel.SetStatusBarTexture(bar.readyBar, WHITE_TEXTURE)
  bar.readyBar:SetMinMaxValues(0, 1)
  bar.readyBar:SetValue(1)

  if ns.Client.IsRetail122 then
    bar.readyMask = fillClip:CreateMaskTexture()
    Pixel.SetTexture(bar.readyMask, WHITE_TEXTURE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    bar.readyMask:SetAllPoints(fillClip)
  end

  -- Parented to UIParent because a hidden timer does not run, and the bar can be hidden.
  local expiry = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
  expiry:SetSize(1, 1)
  expiry:SetPoint("CENTER")
  expiry:SetDrawSwipe(false)
  expiry:SetDrawEdge(false)
  expiry:SetDrawBling(false)
  expiry:SetHideCountdownNumbers(true)
  expiry:EnableMouse(false)
  expiry.customBar = bar
  expiry:SetScript("OnCooldownDone", _SB_OnCooldownDone)
  bar.expiry = expiry

  return bar
end

local function _SB_ApplyAnchor(bar, cfg)
  local pos = cfg.pos
  bar.frame:ClearAllPoints()
  if pos then
    bar.frame:SetPoint(pos.point, UIParent, pos.relPoint, Round(pos.x), Round(pos.y))
  else
    bar.frame:SetPoint("CENTER", UIParent, "CENTER", 0, Round(bar.defaultY))
  end
end

local moverAdapter = {
  moverPrefix = "PCM_SpellBar_",
  optionsPrefix = "spell:",
  groupKey = "cooldownBars",
  groupLabel = "Custom Cooldown Bars",
  quickSettingsDescription = "Live cooldown bar settings.",
  textureKeys = { "texture" },
  borderColorKey = "borderColor",
  backgroundColorKey = "backgroundColor",
  widthMin = 80,
  heightMin = 6,
  heightMax = 40,
  borderMax = 6,
  fontMin = 8,
  fontMax = 28,
}

function moverAdapter.GetFontSizeKey()
  return "fontSize"
end

function moverAdapter.GetBorderSize(cfg)
  return cfg.borderSize
end

function moverAdapter.SetBorderSize(cfg, size)
  cfg.borderSize = size
end

function moverAdapter.GetFrame(id)
  return host.bars[id] and host.bars[id].frame
end

function moverAdapter.IsShown(id)
  local bar = host.bars[id]
  return bar ~= nil and bar.enabled == true and bar.cfg.presentation == "BAR"
end

function moverAdapter.SavePosition(id, cfg, x, y)
  cfg.pos = cfg.pos or {}
  cfg.pos.point = "CENTER"
  cfg.pos.rel = "UIParent"
  cfg.pos.relPoint = "CENTER"
  cfg.pos.x = x
  cfg.pos.y = y
  _SB_ApplyAnchor(host.bars[id], cfg)
end

function moverAdapter.ResetPosition(id, cfg)
  cfg.pos = nil
  Cooldowns:SpellBars_RefreshBar(id, { layout = true })
end

function moverAdapter.Refresh(id, flags)
  Cooldowns:SpellBars_RefreshBar(id, flags)
end

-- In fill mode the timer bar is invisible. Its edge pulls the full-size colored bar into view,
-- so the background keeps its own opacity.
local function _SB_LayoutFill(bar, cfg, color)
  local timerBar = bar.cooldownBar
  local readyBar = bar.readyBar
  local texture = BarWidget.ResolveStatusBarTexture(cfg.texture)
  local r, g, b, a = UnpackColor(color, DEFAULT_BAR_COLOR)
  local vertical = cfg.orientation == "vertical"
  local reverseFill = timerBar:GetReverseFill()

  if cfg.direction == "drain" then
    bar.fillClip:Hide()
    Pixel.SetStatusBarTexture(timerBar, texture)
    timerBar:SetStatusBarColor(r, g, b, a)
    return
  end

  Pixel.SetStatusBarTexture(timerBar, WHITE_TEXTURE)
  timerBar:SetStatusBarColor(1, 1, 1, 0)
  timerBar:SetReverseFill(not reverseFill)

  if bar.maskedTexture then
    bar.maskedTexture:RemoveMaskTexture(bar.readyMask)
  end
  Pixel.SetStatusBarTexture(readyBar, texture)
  if bar.readyMask then
    bar.maskedTexture = readyBar:GetStatusBarTexture()
    bar.maskedTexture:AddMaskTexture(bar.readyMask)
  end
  readyBar:SetStatusBarColor(r, g, b, a)
  readyBar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
  readyBar:SetSize(bar.contentWidth, bar.contentHeight)

  local edge = timerBar:GetStatusBarTexture()
  readyBar:ClearAllPoints()
  if vertical then
    if reverseFill then
      readyBar:SetPoint("BOTTOMLEFT", edge, "TOPLEFT", 0, 0)
    else
      readyBar:SetPoint("TOPLEFT", edge, "BOTTOMLEFT", 0, 0)
    end
  elseif reverseFill then
    readyBar:SetPoint("TOPLEFT", edge, "TOPRIGHT", 0, 0)
  else
    readyBar:SetPoint("TOPRIGHT", edge, "TOPLEFT", 0, 0)
  end
  bar.fillClip:Show()
end

local function _SB_ApplyPresentation(bar, cfg)
  local color = CustomBars.GetBarColor(cfg)
  Presentation.Apply("PCMBar", bar, {
    config = cfg,
    skipVisibility = true,
    width = cfg.width,
    height = cfg.height,
    showIcon = cfg.showIcon,
    iconSize = cfg.height,
    texture = cfg.texture,
    font = {
      font = cfg.font,
      size = cfg.fontSize,
      flags = cfg.fontOutline,
      color = cfg.fontColor,
    },
    color = color,
  })
  _SB_LayoutFill(bar, cfg, color)

  PCMPresentation.ConfigureCustomBarBuffGlow(bar.trackerKey, bar.frame, cfg)
  bar.iconSpellID = nil
  CustomBars.InvalidateState(bar)
end

local function _SB_GetFrameHeight(cfg)
  return cfg.orientation == "vertical" and cfg.width or cfg.height
end

local function _SB_ApplyVisibility(bar, cfg)
  local alpha = CustomBars.GetVisibilityAlpha(cfg)
  bar.visibilityAlpha = alpha
  if cfg.presentation == "BAR" then
    PCMPresentation.SetCustomBarBuffGlowContextAlpha(bar.trackerKey, alpha)
    CustomBars.ApplyState(bar, cfg, nil, alpha)
  else
    CustomIcons:RefreshVisibility(bar.trackerKey, CustomBars.inCombat)
  end
end

local function _SB_ReleaseSpell(bar)
  bar.runtimeSpellID = nil
  bar.previousSpellID = nil
  bar.eventActive = nil
  bar.lastActive = nil
  bar.expiry:Clear()
  CustomBars.ReleaseState(bar)
  BarWidget.StopTimerBar(bar.cooldownBar)
  _SB_ClearText(bar)
end

local function _SB_UpdateBar(bar, cfg)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  if not spellID then
    return
  end

  if bar.runtimeSpellID ~= spellID then
    local previousSpellID = bar.runtimeSpellID
    if previousSpellID then
      _SB_ReleaseSpell(bar)
    end
    bar.previousSpellID = previousSpellID
    bar.runtimeSpellID = spellID
    bar.iconSpellID = nil
    host.spellIndex = nil
  end

  local isBar = cfg.presentation == "BAR"
  if bar.iconSpellID ~= spellID then
    bar.iconSpellID = spellID
    if isBar then
      bar.icon:SetTexture(PCMRuntime.GetDisplayedSpellTexture(spellID))
    else
      CustomIcons:UpdateSpellIdentity(bar.trackerKey, spellID)
    end
  end

  local duration = C_Spell.GetSpellCooldownDuration(spellID, true)
  if not duration then
    return
  end

  local active = PCMRuntime:GetReadableCooldownActivity(duration)
  if active == nil then
    active = bar.eventActive
  end
  bar.eventActive = nil
  if active ~= nil then
    bar.lastActive = active
  end
  bar.expiry:SetCooldownFromDurationObject(duration, true)

  if not isBar then
    CustomIcons:UpdateCooldown(bar.trackerKey, duration, active)
    return
  end

  bar.cooldownBar:SetTimerDuration(duration, INTERPOLATION, REMAINING_TIME)
  if cfg.showText then
    _SB_ApplyText(bar, duration)
  else
    _SB_ClearText(bar)
  end
  CustomBars.ApplyState(bar, cfg, active, bar.visibilityAlpha)
end

_SB_UpdateBar = P:Def("_SB_UpdateBar", _SB_UpdateBar)
updateQueue = CustomBars.CreateUpdateQueue(host, _SB_UpdateBar)

local function _SB_DisableBar(bar)
  bar.enabled = false
  updateQueue:Remove(bar)
  PCMPresentation.DisableCustomBarBuffGlow(bar.trackerKey)
  CustomIcons:Release(bar.trackerKey)
  _SB_ReleaseSpell(bar)
  bar.frame:Hide()
end

local function _SB_ConfigureIcon(bar, cfg, index)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  CustomIcons:Configure(bar.trackerKey, cfg, {
    kind = "cooldown",
    label = Cooldowns.GetCustomBarDisplayName(cfg) .. " icon",
    optionsString = "CooldownManager,customTrackers,spell:" .. tostring(bar.id),
    moverKey = "PCM_CustomCooldownIcon_" .. tostring(bar.id),
    defaultY = 120 - ((index - 1) * 50),
    spellID = spellID,
    texture = PCMRuntime.GetDisplayedSpellTexture(spellID),
    inCombat = CustomBars.inCombat,
  })
end

local function _SB_ApplyBar(bar, cfg, index)
  local isBar = cfg.presentation == "BAR"
  if isBar then
    CustomIcons:Release(bar.trackerKey)
    bar.visibilityAlpha = CustomBars.GetVisibilityAlpha(cfg)
    _SB_ApplyPresentation(bar, cfg)
    _SB_ApplyAnchor(bar, cfg)
    CustomBars.RegisterMover(moverAdapter, bar.id, cfg)
  else
    CustomBars.UnregisterMover(moverAdapter, bar.id)
    PCMPresentation.DisableCustomBarBuffGlow(bar.trackerKey)
    _SB_ReleaseSpell(bar)
    _SB_ConfigureIcon(bar, cfg, index)
  end

  bar.frame:SetShown(isBar)
  _SB_UpdateBar(bar, cfg)
  _SB_ApplyVisibility(bar, cfg)
end

-- Bars without a saved position stack up below the screen center.
local function _SB_UpdateDefaultPositions()
  local y = 0
  for _, key in ipairs(host.keys) do
    local bar = host.bars[key]
    local cfg = bar.cfg
    if cfg.presentation == "BAR" then
      local height = _SB_GetFrameHeight(cfg)
      local defaultY = y - height * 0.5
      y = y - (height + BAR_GAP)
      if bar.defaultY ~= defaultY then
        bar.defaultY = defaultY
        if not cfg.pos and bar.frame:IsShown() then
          _SB_ApplyAnchor(bar, cfg)
          CustomBars.RefreshMover(moverAdapter, bar.id)
        end
      end
    end
  end
end

local function _SB_SetCooldownEventRegistered(enabled)
  if host.eventRegistered == enabled then
    return
  end

  host.eventRegistered = enabled
  if enabled then
    Cooldowns:RegisterEvent("SPELL_UPDATE_COOLDOWN", "_SpellBars_OnSpellUpdate")
  else
    Cooldowns:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
  end
end

-- Without force, only bars whose settings table, spell, view or position in the list changed
-- are built again.
local function _SB_BuildBars(force)
  if InCombatLockdown() then
    host.pendingAvailability = true
  end

  local root = Cooldowns.GetSpellBarsDB()
  for key, cfg in pairs(root) do
    Cooldowns.NormalizeSpellBarEntry(cfg, key)
  end

  local keys, active, changed = {}, {}, {}
  for index, key in ipairs(CustomBars.GetSortedKeys(root)) do
    local cfg = root[key]
    if _SB_IsLoaded(cfg) then
      local bar = _SB_EnsureBar(key)
      if force
        or bar.enabled ~= true
        or bar.cfg ~= cfg
        or bar.builtSpellID ~= cfg.trackedSpellID
        or bar.builtPresentation ~= cfg.presentation
        or bar.builtIndex ~= index
      then
        changed[key] = index
      end

      bar.cfg = cfg
      bar.enabled = true
      bar.builtSpellID = cfg.trackedSpellID
      bar.builtPresentation = cfg.presentation
      bar.builtIndex = index
      active[key] = true
      keys[#keys + 1] = key
    end
  end

  host.keys = keys
  host.spellIndex = nil

  local anyChange = false
  for key, bar in pairs(host.bars) do
    if not active[key] and bar.enabled then
      anyChange = true
      _SB_DisableBar(bar)
      CustomBars.RefreshMover(moverAdapter, bar.id)
    end
  end

  _SB_UpdateDefaultPositions()
  for _, key in ipairs(keys) do
    local index = changed[key]
    if index then
      anyChange = true
      _SB_ApplyBar(host.bars[key], root[key], index)
    end
  end

  updateQueue:AddAll()
  _SB_SetCooldownEventRegistered(host.enabled and #keys > 0)
  CustomBars.UpdateRuleEvents()
  if anyChange or force then
    ns.Modules.PCM_BB:QueueViewerHiddenState()
  end
end

local function _SB_CaptureActivity(bar)
  -- isOnGCD is only reliable during SPELL_UPDATE_COOLDOWN, so the state is stored for the next update.
  local info = C_Spell.GetSpellCooldown(bar.runtimeSpellID)
  if info and info.isOnGCD ~= nil then
    bar.eventActive = info.isActive and not info.isOnGCD
  else
    bar.eventActive = nil
  end
end

local function _SB_CaptureAndQueue(bars)
  for bar in pairs(bars) do
    _SB_CaptureActivity(bar)
    updateQueue:Add(bar, true)
  end
end

function Cooldowns:_SpellBars_OnSpellUpdate(_, spellID, baseSpellID)
  if issecretvalue(spellID) or type(spellID) ~= "number" then
    for _, key in ipairs(host.keys) do
      _SB_CaptureActivity(host.bars[key])
    end
    updateQueue:AddAll()
    return
  end

  local bars = CustomBars.GetBarsForSpell(host, spellID)
  if bars then
    _SB_CaptureAndQueue(bars)
  end
  if not issecretvalue(baseSpellID) and type(baseSpellID) == "number" and baseSpellID ~= spellID then
    bars = CustomBars.GetBarsForSpell(host, baseSpellID)
    if bars then
      _SB_CaptureAndQueue(bars)
    end
  end
end

function Cooldowns:SpellBars_Rebuild()
  if host.enabled then
    _SB_BuildBars(true)
  end
end

local function _SB_HasBarChange()
  local root = Cooldowns.GetSpellBarsDB()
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
    if built ~= _SB_IsLoaded(cfg) then
      return true
    end
  end
  return false
end

function Cooldowns:SpellBars_ReconcileAvailability()
  if not host.enabled then
    return
  end

  if InCombatLockdown() or ns.PCM_IsTransitionPending() then
    host.pendingAvailability = true
    updateQueue:AddAll()
    return
  end

  host.pendingAvailability = false
  if _SB_HasBarChange() then
    _SB_BuildBars(false)
  else
    updateQueue:AddAll()
  end
end

function Cooldowns:SpellBars_RefreshBar(id, flags)
  local bar = host.bars[id]
  if not host.enabled or not bar or not bar.enabled then
    return
  end

  local cfg = bar.cfg
  if cfg.presentation ~= "BAR" then
    _SB_ApplyVisibility(bar, cfg)
    return
  end

  if flags.layout then
    _SB_UpdateDefaultPositions()
  end
  if flags.layout or flags.presentation then
    _SB_ApplyPresentation(bar, cfg)
    if flags.layout then
      _SB_ApplyAnchor(bar, cfg)
      CustomBars.RegisterMover(moverAdapter, id, cfg)
    end
    _SB_UpdateBar(bar, cfg)
  end
  _SB_ApplyVisibility(bar, cfg)
end

function Cooldowns:SpellBars_DeleteBar(id)
  Cooldowns.GetSpellBarsDB()[id] = nil

  local bar = host.bars[id]
  if bar then
    if bar.enabled then
      _SB_DisableBar(bar)
    end
    PCMPresentation.ReleaseCustomBarBuffGlow(bar.trackerKey)
    host.bars[id] = nil
  end
  CustomIcons:Delete("cooldown:" .. tostring(id))
  CustomBars.DeleteMover(moverAdapter, id)

  if host.enabled then
    _SB_BuildBars(false)
  end
  ns.Modules.PCM_BB:QueueViewerHiddenState()
end

local function _SB_RefreshSpellIcon(baseSpellID)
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
end, _SB_ApplyVisibility)

PCMRuntime:RegisterSubscriber("SpellBars", {
  OnLifecycleEvent = function(event, ...)
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
      CustomBars.UpdateCombatState(event)
      for _, key in ipairs(host.keys) do
        local bar = host.bars[key]
        _SB_ApplyVisibility(bar, bar.cfg)
      end
      if event == "PLAYER_REGEN_ENABLED" and host.pendingAvailability then
        Cooldowns:SpellBars_ReconcileAvailability()
      end
    elseif event == "SPELL_UPDATE_ICON" then
      _SB_RefreshSpellIcon(...)
    elseif event == "SPELLS_CHANGED" then
      for _, key in ipairs(host.keys) do
        host.bars[key].iconSpellID = nil
      end
      Cooldowns:SpellBars_ReconcileAvailability()
    elseif event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
      for _, key in ipairs(host.keys) do
        host.bars[key].iconSpellID = nil
      end
      updateQueue:AddAll()
    end
  end,
})

function Cooldowns:SpellBars_Enable()
  host.enabled = true
  CustomBars.inCombat = InCombatLockdown()
  PCMRuntime:SetSubscriberEnabled("SpellBars", true)
  _SB_BuildBars(true)
end

function Cooldowns:SpellBars_Disable()
  host.enabled = false
  host.pendingAvailability = false
  PCMRuntime:SetSubscriberEnabled("SpellBars", false)
  _SB_SetCooldownEventRegistered(false)
  updateQueue:Clear()

  for _, bar in pairs(host.bars) do
    if bar.enabled then
      _SB_DisableBar(bar)
      CustomBars.RefreshMover(moverAdapter, bar.id)
    end
  end
  CustomBars.UpdateRuleEvents()
end

_SB_ApplyPresentation = P:Def("_SB_ApplyPresentation", _SB_ApplyPresentation)
_SB_LayoutFill = P:Def("_SB_LayoutFill", _SB_LayoutFill)
_SB_ApplyBar = P:Def("_SB_ApplyBar", _SB_ApplyBar)
_SB_ApplyVisibility = P:Def("_SB_ApplyVisibility", _SB_ApplyVisibility)
_SB_BuildBars = P:Def("_SB_BuildBars", _SB_BuildBars)
_SB_RefreshSpellIcon = P:Def("_SB_RefreshSpellIcon", _SB_RefreshSpellIcon)
Cooldowns.IsSpellBarLoaded = _SB_IsLoaded
Cooldowns._SpellBars_OnSpellUpdate = P:Def("Cooldowns:_SpellBars_OnSpellUpdate", Cooldowns._SpellBars_OnSpellUpdate)
Cooldowns.SpellBars_Rebuild = P:Def("Cooldowns:SpellBars_Rebuild", Cooldowns.SpellBars_Rebuild)
Cooldowns.SpellBars_ReconcileAvailability = P:Def("Cooldowns:SpellBars_ReconcileAvailability", Cooldowns.SpellBars_ReconcileAvailability)
Cooldowns.SpellBars_RefreshBar = P:Def("Cooldowns:SpellBars_RefreshBar", Cooldowns.SpellBars_RefreshBar)
Cooldowns.SpellBars_DeleteBar = P:Def("Cooldowns:SpellBars_DeleteBar", Cooldowns.SpellBars_DeleteBar)
