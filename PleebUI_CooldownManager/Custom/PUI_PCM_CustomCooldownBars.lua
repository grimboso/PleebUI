local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local CreateFrame = _G.CreateFrame
local C_Spell = _G.C_Spell
local issecretvalue = _G.issecretvalue
local ipairs = _G.ipairs
local pairs = _G.pairs
local setmetatable = _G.setmetatable
local tostring = _G.tostring
local type = _G.type
local Cooldowns = ns.Modules.CooldownManager
local PCMRuntime = ns.PCMRuntime
local BarWidget = ns.BarWidget
local Presentation = ns.Presentation
local PCMPresentation = ns.PCMPresentation
local CustomBars = ns.PCMCustomBars
local CustomIcons = ns.PCMCustomIcons
local Pixel = ns.Pixel
local Round = Pixel.Round
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8x8"
local DEFAULT_BAR_COLOR = { 0.28, 0.67, 0.95, 1 }
local INTERPOLATION = Enum.StatusBarInterpolation.Immediate
local ELAPSED_TIME = Enum.StatusBarTimerDirection.ElapsedTime
local REMAINING_TIME = Enum.StatusBarTimerDirection.RemainingTime
local BAR_GAP = 6

-- What cooldown bars and charge bars have in common. Each of the two adds its own drawing.
local SpellBars = {}
SpellBars.__index = SpellBars

local P = ns.Pleebug:DropIn(SpellBars, { name = "PCM", bucket = "CustomCooldownBars" })

local function CreateSpellBars(list)
  list.bars = {}
  list.keys = {}
  list.enabled = false
  list.eventsRegistered = false
  list.pendingAvailability = false
  list.eventFrame = CreateFrame("Frame")
  setmetatable(list, SpellBars)

  local mover = list.mover
  mover.textureKeys = { "texture" }

  function mover.GetFontSizeKey()
    return "fontSize"
  end

  function mover.GetFrame(id)
    return list.bars[id] and list.bars[id].frame
  end

  function mover.IsShown(id)
    local bar = list.bars[id]
    return bar ~= nil and bar.enabled == true and bar.cfg.presentation == "BAR"
  end

  function mover.Refresh(id, flags)
    list:RefreshBar(id, flags)
  end

  return list
end

function SpellBars:EnsureBar(id)
  local bar = self.bars[id]
  if bar then
    return bar
  end

  local idText = tostring(id)
  bar = Presentation.Create("PCMBar", UIParent, {
    name = self.framePrefix .. idText:gsub("[^%w]", "_"),
    kind = self.widgetKind,
    template = self.widgetTemplate,
  })
  self.bars[id] = bar

  bar.id = id
  bar.trackerKey = self.kind .. ":" .. idText
  bar.stateGlowKey = self.kind .. "-state:" .. idText
  self:SetUpBar(bar)
  return bar
end

function SpellBars:InvalidateIcons()
  for _, key in ipairs(self.keys) do
    self.bars[key].iconSpellID = nil
  end
end

function SpellBars:ShowSpellIcon(bar, spellID)
  bar.iconSpellID = spellID
  if bar.cfg.presentation == "BAR" then
    bar.icon:SetTexture(PCMRuntime.GetDisplayedSpellTexture(spellID))
  else
    CustomIcons:UpdateSpellIdentity(bar.trackerKey, spellID)
  end
end

function SpellBars:ApplyVisibility(bar, cfg)
  local alpha = CustomBars.GetVisibilityAlpha(cfg)
  bar.visibilityAlpha = alpha
  if cfg.presentation == "BAR" then
    PCMPresentation.SetCustomBarBuffGlowContextAlpha(bar.trackerKey, alpha)
    CustomBars.ApplyState(bar, cfg, nil, alpha)
  else
    CustomIcons:RefreshVisibility(bar.trackerKey, CustomBars.inCombat)
  end
end

function SpellBars:DisableBar(bar)
  bar.enabled = false
  self.updateQueue:Remove(bar)
  PCMPresentation.DisableCustomBarBuffGlow(bar.trackerKey)
  CustomIcons:Release(bar.trackerKey)
  self:ReleaseSpell(bar)
  bar.frame:Hide()
end

function SpellBars:ConfigureIcon(bar, cfg, index)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  CustomIcons:Configure(bar.trackerKey, cfg, {
    kind = self.kind,
    label = Cooldowns.GetCustomBarDisplayName(cfg) .. " icon",
    optionsString = "CooldownManager,customTrackers," .. self.mover.optionsPrefix .. tostring(bar.id),
    moverKey = self.iconMoverPrefix .. tostring(bar.id),
    defaultY = self.iconDefaultY - ((index - 1) * 50),
    spellID = spellID,
    texture = PCMRuntime.GetDisplayedSpellTexture(spellID),
    inCombat = CustomBars.inCombat,
  })
end

function SpellBars:ApplyBar(bar, cfg, index)
  local isBar = cfg.presentation == "BAR"
  bar.visibilityAlpha = CustomBars.GetVisibilityAlpha(cfg)
  if isBar then
    CustomIcons:Release(bar.trackerKey)
    self:ApplyPresentation(bar, cfg)
    self:ApplyAnchor(bar, cfg)
    CustomBars.RegisterMover(self.mover, bar.id, cfg)
  else
    CustomBars.UnregisterMover(self.mover, bar.id)
    PCMPresentation.DisableCustomBarBuffGlow(bar.trackerKey)
    self:ReleaseSpell(bar)
    self:ConfigureIcon(bar, cfg, index)
  end

  bar.frame:SetShown(isBar)
  self:UpdateBar(bar, cfg)
  self:ApplyVisibility(bar, cfg)
end

function SpellBars:SetEventsRegistered(enabled)
  if self.eventsRegistered == enabled then
    return
  end

  self.eventsRegistered = enabled
  if enabled then
    for _, event in ipairs(self.events) do
      self.eventFrame:RegisterEvent(event)
    end
  else
    self.eventFrame:UnregisterAllEvents()
  end
end

-- Without force, only bars whose settings table, spell, view or position in the list changed
-- are built again.
function SpellBars:BuildBars(force)
  if InCombatLockdown() then
    self.pendingAvailability = true
  end

  local root = self.GetDB()
  for key, cfg in pairs(root) do
    self.NormalizeEntry(cfg, key)
  end

  local keys, active, changed = {}, {}, {}
  for index, key in ipairs(CustomBars.GetSortedKeys(root)) do
    local cfg = root[key]
    if self.IsLoaded(cfg) then
      local bar = self:EnsureBar(key)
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

  self.keys = keys
  self.spellIndex = nil

  local anyChange = false
  for key, bar in pairs(self.bars) do
    if not active[key] and bar.enabled then
      anyChange = true
      self:DisableBar(bar)
      CustomBars.RefreshMover(self.mover, bar.id)
    end
  end

  self:UpdateDefaultPositions()
  for _, key in ipairs(keys) do
    local index = changed[key]
    if index then
      anyChange = true
      self:ApplyBar(self.bars[key], root[key], index)
    end
  end

  self.updateQueue:AddAll()
  self:SetEventsRegistered(self.enabled and #keys > 0)
  CustomBars.UpdateRuleEvents()
  if anyChange or force then
    ns.Modules.PCM_BB:QueueViewerHiddenState()
  end
end

-- Bars without a saved position stack up below each other.
function SpellBars:UpdateDefaultPositions()
  local position = self.stackTop
  for _, key in ipairs(self.keys) do
    local bar = self.bars[key]
    local cfg = bar.cfg
    if cfg.presentation == "BAR" then
      local defaultY
      defaultY, position = self:GetNextDefaultPosition(cfg, position)
      if bar.defaultY ~= defaultY then
        bar.defaultY = defaultY
        if not self:HasSavedPosition(cfg) then
          self:ApplyAnchor(bar, cfg)
          CustomBars.RefreshMover(self.mover, bar.id)
        end
      end
    end
  end
end

function SpellBars:HasBarChange()
  local root = self.GetDB()
  for _, key in ipairs(self.keys) do
    if not root[key] then
      return true
    end
  end
  for key, cfg in pairs(root) do
    local bar = self.bars[key]
    local built = bar ~= nil
      and bar.enabled == true
      and bar.cfg == cfg
      and bar.builtSpellID == Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
    if built ~= self.IsLoaded(cfg) then
      return true
    end
  end
  return false
end

function SpellBars:Rebuild()
  if self.enabled then
    self:BuildBars(true)
  end
end

function SpellBars:ReconcileAvailability()
  if not self.enabled then
    return
  end

  if InCombatLockdown() or ns.PCM_IsTransitionPending() then
    self.pendingAvailability = true
    self.updateQueue:AddAll()
    return
  end

  self.pendingAvailability = false
  if self:HasBarChange() then
    self:BuildBars(false)
  else
    self.updateQueue:AddAll()
  end
end

function SpellBars:RefreshBar(id, flags)
  local bar = self.bars[id]
  if not self.enabled or not bar or not bar.enabled then
    return
  end

  local cfg = bar.cfg
  if cfg.presentation == "BAR" and (flags.layout or flags.presentation) then
    if flags.layout then
      self:UpdateDefaultPositions()
    end
    self:ApplyPresentation(bar, cfg)
    if flags.layout then
      self:ApplyAnchor(bar, cfg)
      CustomBars.RegisterMover(self.mover, id, cfg)
    end
    self:UpdateBar(bar, cfg)
  end
  self:ApplyVisibility(bar, cfg)
end

function SpellBars:RefreshFonts()
  for id in pairs(self.bars) do
    self:RefreshBar(id, { presentation = true })
  end
end

function SpellBars:DeleteBar(id)
  self.GetDB()[id] = nil

  local bar = self.bars[id]
  if bar then
    if bar.enabled then
      self:DisableBar(bar)
    end
    PCMPresentation.ReleaseCustomBarBuffGlow(bar.trackerKey)
    self.bars[id] = nil
  end
  CustomIcons:Delete(self.kind .. ":" .. tostring(id))
  CustomBars.DeleteMover(self.mover, id)

  if self.enabled then
    self:BuildBars(false)
  end
  ns.Modules.PCM_BB:QueueViewerHiddenState()
end

function SpellBars:RefreshSpellIcon(baseSpellID)
  if issecretvalue(baseSpellID) or type(baseSpellID) ~= "number" then
    self:InvalidateIcons()
    self.updateQueue:AddAll()
    return
  end

  local bars = CustomBars.GetBarsForSpell(self, baseSpellID)
  if bars then
    for bar in pairs(bars) do
      bar.iconSpellID = nil
      self.updateQueue:Add(bar)
    end
  end
end

function SpellBars:OnLifecycleEvent(event, ...)
  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    CustomBars.UpdateCombatState(event)
    for _, key in ipairs(self.keys) do
      local bar = self.bars[key]
      self:ApplyVisibility(bar, bar.cfg)
    end
    if event == "PLAYER_REGEN_ENABLED" and self.pendingAvailability then
      self:ReconcileAvailability()
    end
  elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
    if self.updatesOnRestriction then
      self.updateQueue:AddAll()
    end
  elseif event == "SPELL_UPDATE_ICON" then
    self:RefreshSpellIcon(...)
  elseif event == "SPELLS_CHANGED" then
    self:InvalidateIcons()
    self:ReconcileAvailability()
  elseif event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
    self:InvalidateIcons()
    self.updateQueue:AddAll()
  end
end

function SpellBars:Enable()
  self.enabled = true
  CustomBars.inCombat = InCombatLockdown()
  PCMRuntime:SetSubscriberEnabled(self.subscriber, true)
  self:BuildBars(true)
end

function SpellBars:Disable()
  self.enabled = false
  self.pendingAvailability = false
  PCMRuntime:SetSubscriberEnabled(self.subscriber, false)
  self:SetEventsRegistered(false)
  self.updateQueue:Clear()

  for _, bar in pairs(self.bars) do
    if bar.enabled then
      self:DisableBar(bar)
      CustomBars.RefreshMover(self.mover, bar.id)
    end
  end
  CustomBars.UpdateRuleEvents()
end

function SpellBars:Connect()
  self.updateQueue = CustomBars.CreateUpdateQueue(self, function(bar, cfg)
    self:UpdateBar(bar, cfg)
  end)

  self.eventFrame:SetScript("OnEvent", function(_, event, spellID, baseSpellID)
    self:OnSpellEvent(event, spellID, baseSpellID)
  end)

  CustomBars.RegisterRuleHost(function(callback)
    for _, key in ipairs(self.keys) do
      local bar = self.bars[key]
      if bar and bar.enabled then
        callback(bar, bar.cfg)
      end
    end
  end, function(bar, cfg)
    self:ApplyVisibility(bar, cfg)
  end)

  PCMRuntime:RegisterSubscriber(self.subscriber, {
    OnLifecycleEvent = function(event, ...)
      self:OnLifecycleEvent(event, ...)
    end,
  })
end

SpellBars.ApplyBar = P:Def("SpellBars:ApplyBar", SpellBars.ApplyBar)
SpellBars.ApplyVisibility = P:Def("SpellBars:ApplyVisibility", SpellBars.ApplyVisibility)
SpellBars.BuildBars = P:Def("SpellBars:BuildBars", SpellBars.BuildBars)
SpellBars.HasBarChange = P:Def("SpellBars:HasBarChange", SpellBars.HasBarChange)
SpellBars.RefreshSpellIcon = P:Def("SpellBars:RefreshSpellIcon", SpellBars.RefreshSpellIcon)
SpellBars.Rebuild = P:Def("SpellBars:Rebuild", SpellBars.Rebuild)
SpellBars.ReconcileAvailability = P:Def("SpellBars:ReconcileAvailability", SpellBars.ReconcileAvailability)
SpellBars.RefreshBar = P:Def("SpellBars:RefreshBar", SpellBars.RefreshBar)
SpellBars.RefreshFonts = P:Def("SpellBars:RefreshFonts", SpellBars.RefreshFonts)
SpellBars.DeleteBar = P:Def("SpellBars:DeleteBar", SpellBars.DeleteBar)

local CooldownBars = CreateSpellBars({
  kind = "cooldown",
  widgetKind = "cooldown",
  framePrefix = "PleebUI_PCM_SpellBar_",
  subscriber = "SpellBars",
  events = { "SPELL_UPDATE_COOLDOWN" },
  iconMoverPrefix = "PCM_CustomCooldownIcon_",
  iconDefaultY = 120,
  stackTop = 0,
  GetDB = function()
    return Cooldowns.GetSpellBarsDB()
  end,
  NormalizeEntry = function(cfg, id)
    Cooldowns.NormalizeSpellBarEntry(cfg, id)
  end,
  mover = {
    moverPrefix = "PCM_SpellBar_",
    optionsPrefix = "spell:",
    groupKey = "cooldownBars",
    groupLabel = "Custom Cooldown Bars",
    quickSettingsDescription = "Live cooldown bar settings.",
    borderColorKey = "borderColor",
    backgroundColorKey = "backgroundColor",
    fields = ns.PCMFields.customBars.cooldown,
  },
})
CustomBars.CooldownBars = CooldownBars

function CooldownBars.IsLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  local spellID, known = PCMRuntime:ResolveTrackedSpell(Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg))
  return spellID ~= nil and (cfg.forceShow == true or known)
end

local function ClearCooldownText(bar)
  if bar.textShown == false then
    return
  end

  bar.textShown = false
  bar.durationBinding:Disable()
  bar.text:SetText("")
  bar.text:Hide()
end

local function ApplyCooldownText(bar, duration)
  bar.durationBinding:SetDuration(duration)
  if bar.textShown ~= true then
    bar.textShown = true
    bar.durationBinding:Enable()
    bar.text:Show()
  end
  bar.durationBinding:UpdateFontString()
end

local function SetCooldownFillDesaturated(bar, desaturated)
  bar.cooldownBar:GetStatusBarTexture():SetDesaturated(desaturated)
  bar.readyBar:GetStatusBarTexture():SetDesaturated(desaturated)
end

-- The spell can become ready without a cooldown event, so a hidden timer reports the end.
local function OnCooldownDone(cooldown)
  local bar = cooldown.customBar
  if bar.enabled and bar.lastActive == true and bar.eventActive ~= true then
    bar.eventActive = false
    CooldownBars.updateQueue:Add(bar, true)
  end
end

function CooldownBars:SetUpBar(bar)
  bar.SetFillDesaturated = SetCooldownFillDesaturated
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
  expiry:SetScript("OnCooldownDone", OnCooldownDone)
  bar.expiry = expiry
end

function CooldownBars:ApplyAnchor(bar, cfg)
  local pos = cfg.pos
  bar.frame:ClearAllPoints()
  if pos then
    bar.frame:SetPoint(pos.point, UIParent, pos.relPoint, Round(pos.x), Round(pos.y))
  else
    bar.frame:SetPoint("CENTER", UIParent, "CENTER", 0, Round(bar.defaultY))
  end
end

function CooldownBars:HasSavedPosition(cfg)
  return cfg.pos ~= nil
end

function CooldownBars:GetNextDefaultPosition(cfg, top)
  local height = cfg.orientation == "vertical" and cfg.width or cfg.height
  return top - height * 0.5, top - (height + BAR_GAP)
end

function CooldownBars.mover.GetBorderSize(cfg)
  return cfg.borderSize
end

function CooldownBars.mover.SetBorderSize(cfg, size)
  cfg.borderSize = size
end

function CooldownBars.mover.SavePosition(id, cfg, x, y)
  cfg.pos = cfg.pos or {}
  cfg.pos.point = "CENTER"
  cfg.pos.rel = "UIParent"
  cfg.pos.relPoint = "CENTER"
  cfg.pos.x = x
  cfg.pos.y = y
  CooldownBars:ApplyAnchor(CooldownBars.bars[id], cfg)
end

function CooldownBars.mover.ResetPosition(id, cfg)
  cfg.pos = nil
  CooldownBars:RefreshBar(id, { layout = true })
end

-- In fill mode the timer bar is invisible. Its edge pulls the full-size colored bar into view,
-- so the background keeps its own opacity.
local function LayoutCooldownFill(bar, cfg, color)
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

function CooldownBars:ApplyPresentation(bar, cfg)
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
      flags = ns.Theme.GetOutlineFlags(cfg, "fontOutline"),
      color = cfg.fontColor,
    },
    color = color,
  })
  LayoutCooldownFill(bar, cfg, color)

  PCMPresentation.ConfigureCustomBarBuffGlow(bar.trackerKey, bar.frame, cfg)
  bar.iconSpellID = nil
  CustomBars.InvalidateState(bar)
end

function CooldownBars:ReleaseSpell(bar)
  bar.runtimeSpellID = nil
  bar.previousSpellID = nil
  bar.eventActive = nil
  bar.lastActive = nil
  bar.expiry:Clear()
  CustomBars.ReleaseState(bar)
  BarWidget.StopTimerBar(bar.cooldownBar)
  ClearCooldownText(bar)
end

function CooldownBars:UpdateBar(bar, cfg)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  if not spellID then
    return
  end

  if bar.runtimeSpellID ~= spellID then
    local previousSpellID = bar.runtimeSpellID
    if previousSpellID then
      self:ReleaseSpell(bar)
    end
    bar.previousSpellID = previousSpellID
    bar.runtimeSpellID = spellID
    bar.iconSpellID = nil
    self.spellIndex = nil
  end

  local isBar = cfg.presentation == "BAR"
  if bar.iconSpellID ~= spellID then
    self:ShowSpellIcon(bar, spellID)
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
    ApplyCooldownText(bar, duration)
  else
    ClearCooldownText(bar)
  end
  CustomBars.ApplyState(bar, cfg, active, bar.visibilityAlpha)
end

local function CaptureCooldownActivity(bar)
  -- isOnGCD is only reliable during SPELL_UPDATE_COOLDOWN, so the state is stored for the next update.
  local info = C_Spell.GetSpellCooldown(bar.runtimeSpellID)
  if info and info.isOnGCD ~= nil then
    bar.eventActive = info.isActive and not info.isOnGCD
  else
    bar.eventActive = nil
  end
end

local function CaptureAndQueueCooldowns(bars)
  for bar in pairs(bars) do
    CaptureCooldownActivity(bar)
    CooldownBars.updateQueue:Add(bar, true)
  end
end

function CooldownBars:OnSpellEvent(_, spellID, baseSpellID)
  if issecretvalue(spellID) or type(spellID) ~= "number" then
    for _, key in ipairs(self.keys) do
      CaptureCooldownActivity(self.bars[key])
    end
    self.updateQueue:AddAll()
    return
  end

  local bars = CustomBars.GetBarsForSpell(self, spellID)
  if bars then
    CaptureAndQueueCooldowns(bars)
  end
  if not issecretvalue(baseSpellID) and type(baseSpellID) == "number" and baseSpellID ~= spellID then
    bars = CustomBars.GetBarsForSpell(self, baseSpellID)
    if bars then
      CaptureAndQueueCooldowns(bars)
    end
  end
end

LayoutCooldownFill = P:Def("LayoutCooldownFill", LayoutCooldownFill)
CooldownBars.ApplyPresentation = P:Def("CooldownBars:ApplyPresentation", CooldownBars.ApplyPresentation)
CooldownBars.UpdateBar = P:Def("CooldownBars:UpdateBar", CooldownBars.UpdateBar)
CooldownBars.OnSpellEvent = P:Def("CooldownBars:OnSpellEvent", CooldownBars.OnSpellEvent)
CooldownBars:Connect()

local ChargeBars = CreateSpellBars({
  kind = "charge",
  widgetTemplate = "charge",
  framePrefix = "PleebUI_PCM_CooldownStackBar_",
  subscriber = "CooldownStackBars",
  events = { "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USES" },
  updatesOnRestriction = ns.Client.IsRetail122,
  iconMoverPrefix = "PCM_CustomChargeIcon_",
  iconDefaultY = 60,
  stackTop = 180,
  GetDB = function()
    return Cooldowns.GetCooldownStackBarsDB()
  end,
  NormalizeEntry = function(cfg, id)
    Cooldowns.NormalizeCooldownStackBarEntry(cfg, id)
  end,
  mover = {
    moverPrefix = "PCMChargeCooldownBar:",
    optionsPrefix = "chargeSpell:",
    groupKey = "chargeBars",
    groupLabel = "Custom Charge Bars",
    quickSettingsDescription = "Live charge bar settings.",
    borderColorKey = "slotBorderColor",
    backgroundColorKey = "slotBackgroundColor",
    fields = ns.PCMFields.customBars.charge,
  },
})
CustomBars.ChargeBars = ChargeBars

local function GetTrackedCharges(cfg)
  local spellID, known = PCMRuntime:ResolveTrackedSpell(Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg))
  if known then
    return C_Spell.GetSpellCharges(spellID)
  end
end

local function GetMaxCharges(chargeInfo)
  return Clamp(chargeInfo.maxCharges, 1, 60)
end

local function SetChargeFillDesaturated(bar, desaturated)
  for _, slot in ipairs(bar.chargeSlots) do
    slot.rechargeBar:GetStatusBarTexture():SetDesaturated(desaturated)
    slot.fullBar:GetStatusBarTexture():SetDesaturated(desaturated)
  end
end

function ChargeBars.IsLoaded(cfg)
  return cfg.enabled ~= false and GetTrackedCharges(cfg) ~= nil
end

function ChargeBars:SetUpBar(bar)
  bar.SetFillDesaturated = SetChargeFillDesaturated
  bar.timerBinding = BarWidget.CreateDurationBinding(bar.timerText)
end

function ChargeBars:ApplyAnchor(bar, cfg)
  bar.frame:ClearAllPoints()
  if cfg.posX then
    bar.frame:SetPoint("CENTER", UIParent, "CENTER", Round(cfg.posX), Round(cfg.posY))
  else
    bar.frame:SetPoint("CENTER", UIParent, "CENTER", 0, Round(bar.defaultY))
  end
end

function ChargeBars:HasSavedPosition(cfg)
  return cfg.posX ~= nil
end

function ChargeBars:GetNextDefaultPosition(_, top)
  return top, top - 44
end

function ChargeBars.mover.GetBorderSize(cfg)
  return cfg.showSlotBorder and cfg.slotBorderThickness or 0
end

function ChargeBars.mover.SetBorderSize(cfg, size)
  cfg.slotBorderThickness = size
  cfg.showSlotBorder = size > 0
end

function ChargeBars.mover.SavePosition(id, cfg, x, y)
  cfg.posX = x
  cfg.posY = y
  ChargeBars:ApplyAnchor(ChargeBars.bars[id], cfg)
end

function ChargeBars.mover.ResetPosition(id, cfg)
  cfg.posX = nil
  cfg.posY = nil
  ChargeBars:ApplyAnchor(ChargeBars.bars[id], cfg)
end

function ChargeBars:ApplyPresentation(bar, cfg)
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
      flags = ns.Theme.GetOutlineFlags(cfg, "fontOutline"),
      color = cfg.fontColor,
    },
  })

  PCMPresentation.ConfigureCustomBarBuffGlow(bar.trackerKey, bar.frame, cfg)
  bar.iconSpellID = nil
  bar.rechargeShown = nil
  bar.chargesAtMaximum = nil
  CustomBars.InvalidateState(bar)
end

local function ClearRecharge(bar)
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

local function ApplyRecharge(bar, cfg, duration)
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

function ChargeBars:ReleaseSpell(bar)
  bar.runtimeSpellID = nil
  bar.previousSpellID = nil
  bar.chargesAtMaximum = nil
  CustomBars.ReleaseState(bar)
  ClearRecharge(bar)
end

-- The number of slots has to be known before the bar is drawn.
function ChargeBars:ApplyBar(bar, cfg, index)
  bar.maxCharges = GetMaxCharges(GetTrackedCharges(cfg))
  SpellBars.ApplyBar(self, bar, cfg, index)
end

function ChargeBars:UpdateBar(bar, cfg)
  local spellID = PCMRuntime:ResolveTrackedSpell(cfg.trackedSpellID)
  if not spellID then
    return
  end

  local isBar = cfg.presentation == "BAR"
  if bar.runtimeSpellID ~= spellID then
    bar.previousSpellID = bar.runtimeSpellID
    bar.runtimeSpellID = spellID
    bar.iconSpellID = nil
    self.spellIndex = nil
  end

  local chargeInfo = C_Spell.GetSpellCharges(spellID)
  if not chargeInfo then
    ClearRecharge(bar)
    CustomBars.ReleaseState(bar)
    bar.chargesAtMaximum = nil
    bar.frame:Hide()
    if not isBar then
      CustomIcons:UpdateCharge(bar.trackerKey, nil, nil, bar.maxCharges, false)
    end
    return
  end

  local maxCharges = GetMaxCharges(chargeInfo)
  if maxCharges ~= bar.maxCharges then
    bar.maxCharges = maxCharges
    if isBar then
      self:ApplyPresentation(bar, cfg)
      PCMPresentation.SetCustomBarBuffGlowContextAlpha(bar.trackerKey, bar.visibilityAlpha)
    end
  end

  local iconChanged = bar.iconSpellID ~= spellID
  if iconChanged then
    self:ShowSpellIcon(bar, spellID)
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
    ApplyRecharge(bar, cfg, duration)
  else
    ClearRecharge(bar)
  end
  CustomBars.ApplyState(bar, cfg, active, bar.visibilityAlpha)
end

function ChargeBars:QueueSpell(spellID)
  if issecretvalue(spellID) or type(spellID) ~= "number" then
    return
  end

  local bars = CustomBars.GetBarsForSpell(self, spellID)
  if bars then
    for bar in pairs(bars) do
      self.updateQueue:Add(bar)
    end
  end
end

function ChargeBars:OnSpellEvent(event, spellID, baseSpellID)
  if event == "SPELL_UPDATE_CHARGES" then
    -- This event names no spell, so every bar is checked.
    self.updateQueue:AddAll()
  else
    self:QueueSpell(spellID)
    self:QueueSpell(baseSpellID)
  end
end

ApplyRecharge = P:Def("ApplyRecharge", ApplyRecharge)
ChargeBars.ApplyPresentation = P:Def("ChargeBars:ApplyPresentation", ChargeBars.ApplyPresentation)
ChargeBars.UpdateBar = P:Def("ChargeBars:UpdateBar", ChargeBars.UpdateBar)
ChargeBars.QueueSpell = P:Def("ChargeBars:QueueSpell", ChargeBars.QueueSpell)
ChargeBars:Connect()
