local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local Pixel = ns.Pixel
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Core" })

local eventFrame = CreateFrame("Frame")
local barsByEvent = {}

local function StopBar(bar)
  if not bar.running then
    return
  end
  bar.running = nil
  bar.cueKey = nil
  if bar.adapter.Deactivate then
    bar.adapter.Deactivate(bar)
  end
  Secondary.StopCues(bar)
  bar.host:Hide()
end

-- Returns true when the bar needs a new place in the layout.
local function AttachResource(bar, resource, forceBuild)
  local config, definition = resource.config, resource.definition
  local buildKey = resource.maximum .. "|" .. config.stateKey
  if forceBuild then
    bar.layoutKey = nil
    bar.textKey = nil
    if bar.cue then
      bar.cue.styleKey = nil
    end
  end
  if forceBuild or bar.buildKey ~= buildKey then
    bar.built = nil
  end
  local moved = bar.placementKey ~= config.placementKey

  bar.buildKey = buildKey
  bar.placementKey = config.placementKey
  bar.definition = definition
  bar.adapter = resource.adapter
  bar.maximum = resource.maximum
  bar.maximumPending = resource.maximumPending
  bar.powerDivisor = resource.powerDivisor
  bar.config = config
  bar.r, bar.g, bar.b, bar.a = Secondary.ResolveResourceColor(config, definition)
  return moved
end

local function UpdateBar(bar)
  -- Adapters skip values they have already drawn.
  bar.drawnValue = nil
  bar.adapter.Update(bar)
end

local function StartBar(bar)
  local config = bar.config
  if bar.built then
    if bar.adapter.Activate then
      bar.adapter.Activate(bar)
    end
    if bar.textKey ~= config.textKey then
      Secondary.RefreshBarText(bar)
      bar.cueKey = nil
    end
  else
    if bar.textKey ~= config.textKey then
      Secondary.RefreshBarText(bar)
    end
    Secondary.BuildBar(bar)
    bar.cueKey = nil
  end

  if not bar.active then
    Secondary.StopCues(bar)
    bar.cueKey = nil
  elseif bar.cueKey ~= config.cueKey then
    bar.cueKey = config.cueKey
    Secondary.ConfigureBuffCue(bar)
  end
  UpdateBar(bar)
end

-- Aura buttons cannot be restyled in combat, so a hidden bar is finished before it has to appear.
local function PrepareHiddenBar(bar)
  if C_Secrets.ShouldAurasBeSecret() then
    return
  end

  local config = bar.config
  if not config.detached then
    bar.host:SetSize(M:GetResourceDisplayWidth(), Pixel.Round(config.height) + config.timerHeight)
  end
  Secondary.LayoutBar(bar)

  local pending = bar.track and bar.track.pending
  local cueReady = Secondary.IsBuffCueReady(bar)
  if bar.built and bar.textKey == config.textKey and cueReady and not pending then
    return
  end

  if bar.textKey ~= config.textKey then
    Secondary.RefreshBarText(bar)
  end
  if not bar.built or pending then
    Secondary.BuildBar(bar)
  end
  if not cueReady then
    Secondary.ConfigureBuffCue(bar)
  end
  if bar.adapter.Deactivate then
    bar.adapter.Deactivate(bar)
  end
  Secondary.StopCues(bar)
end

function M:PrepareHiddenBars()
  local resources = self.secondaryResources
  for index = 1, #resources do
    -- A resource has no bar yet while its settings change is waiting for the next refresh.
    local bar = resources[index].bar
    if bar and not bar.running then
      PrepareHiddenBar(bar)
    end
  end
end

-- For resources that only show while a buff is up. The bar keeps its place in the layout.
function Secondary.SetBarActive(bar, active)
  if bar.active == active then
    return
  end
  bar.active = active
  bar.host:SetShown(active)
  M:LayoutAttachedBars()
  if active then
    bar.cueKey = bar.config.cueKey
    Secondary.ConfigureBuffCue(bar)
  else
    bar.cueKey = nil
    Secondary.StopCues(bar)
  end
end

local function GetAdapterEvents(bar)
  return bar.adapter.GetEvents and bar.adapter.GetEvents(bar) or bar.adapter.events
end

-- Changes when other events or another set of bars is needed.
local function BuildEventKey(resources)
  local parts = {}
  for index = 1, #resources do
    local bar = resources[index].bar
    parts[#parts + 1] = bar.key
    parts[#parts + 1] = bar.config.visibilityMode
    parts[#parts + 1] = bar.running and tostring(GetAdapterEvents(bar)) or "stopped"
    parts[#parts + 1] = bar.config.cues.buffGlowSpellID
  end
  return table.concat(parts, "|")
end

-- Returns true when the layout was applied.
function M:RebuildSecondary(forceBuild)
  self:ResolveSecondaryResources()

  local bars = Secondary.bars
  local resources = self.secondaryResources
  local resourceByKey = self.secondaryResourceByKey
  local layoutChanged = forceBuild == true
  local usesCustom = false

  for key, bar in pairs(bars) do
    local resource = resourceByKey[key]
    if bar.running and not (resource and Secondary.IsResourceVisible(resource)) then
      StopBar(bar)
      layoutChanged = true
    end
  end

  for index = 1, #resources do
    local resource = resources[index]
    local bar = Secondary.GetBar(resource.key)
    resource.bar = bar
    if AttachResource(bar, resource, forceBuild) then
      layoutChanged = true
    end

    local active = Secondary.IsResourceActive(resource)
    local running = Secondary.IsResourceVisible(resource)
    if bar.active ~= active or not bar.running and running then
      layoutChanged = true
    end
    bar.active = active
    bar.running = running or nil
    usesCustom = usesCustom or running
  end

  self.secondaryCustomEnabled = #resources > 0
  self.secondaryUsesCustom = usesCustom

  local hideAlternateMana = self.db.profile.primary.hideAlternateMana == true
  if self._puiBlizzardSecondaryState ~= hideAlternateMana then
    self._puiBlizzardSecondaryState = hideAlternateMana
    self:SetBlizzardSecondaryShown(false)
  end

  -- Leave native bars visible while their first reparent has to wait for combat to end.
  if self._puiBlizzardRootGhosted ~= true and not self._puiNativeGeometryRefresh then
    self._puiBlizzardRootGhosted = true
    self:SetBlizzardRootGhosted(true)
  end

  if layoutChanged then
    self:ApplyLayout()
  end
  for index = 1, #resources do
    local bar = resources[index].bar
    if bar.running then
      if not layoutChanged then
        Secondary.LayoutBar(bar)
      end
      StartBar(bar)
    end
  end
  self:PrepareHiddenBars()

  local eventKey = BuildEventKey(resources)
  if self._puiSecondaryEventKey ~= eventKey then
    self._puiSecondaryEventKey = eventKey
    self:RegisterSecondaryEvents()
  end

  local moverKey = self:GetSecondaryMoverKey()
  if self._puiSecondaryMoverKey ~= moverKey then
    self:AttachMover()
  end
  return layoutChanged
end

function M:RefreshSecondaryVisibility()
  local resources = self.secondaryResources
  for index = 1, #resources do
    local resource = resources[index]
    -- A resource has no bar yet while its settings change is waiting for the next refresh.
    local running = resource.bar and resource.bar.running or false
    if Secondary.IsResourceVisible(resource) ~= running then
      self:RebuildSecondary()
      return
    end
  end
end

function M:RefreshSecondaryFonts()
  for _, bar in pairs(Secondary.bars) do
    if bar.cue then
      bar.cue.styleKey = nil
    end
    if bar.running then
      Secondary.RefreshBarText(bar)
      Secondary.RefreshBuffCue(bar)
      UpdateBar(bar)
    else
      -- The next start applies the current font.
      bar.textKey = nil
    end
  end
end

local function RegisterBarEvent(bar, event, unit)
  local bars = barsByEvent[event]
  if not bars then
    bars = {}
    barsByEvent[event] = bars
    if unit == true then
      eventFrame:RegisterEvent(event)
    else
      eventFrame:RegisterUnitEvent(event, unit)
    end
  end
  bars[#bars + 1] = bar
end

function M:RegisterSecondaryEvents()
  eventFrame:UnregisterAllEvents()
  barsByEvent = {}

  local tracksCombat, tracksTarget, tracksRestrictions
  local resources = self.secondaryResources
  for index = 1, #resources do
    local bar = resources[index].bar
    if not bar.definition.isAlternatePower then
      local mode = bar.config.visibilityMode
      tracksCombat = tracksCombat or mode == "COMBAT" or mode == "COMBAT_OR_TARGET"
      tracksTarget = tracksTarget or mode == "TARGET" or mode == "COMBAT_OR_TARGET"
    end
    if bar.running then
      tracksRestrictions = tracksRestrictions or bar.config.cues.buffGlowSpellID > 0
      for event, unit in pairs(GetAdapterEvents(bar)) do
        RegisterBarEvent(bar, event, unit)
      end
    end
  end

  eventFrame.tracksCombat = tracksCombat
  eventFrame.tracksTarget = tracksTarget
  if tracksCombat then
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
  if tracksTarget then
    eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
  end
  if tracksRestrictions or tracksCombat or tracksTarget then
    eventFrame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
  end
end

eventFrame:SetScript("OnEvent", P:Def("SecondaryEvent.OnEvent", function(frame, event, ...)
  if frame.tracksCombat and (event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED")
    or frame.tracksTarget and event == "PLAYER_TARGET_CHANGED"
  then
    M:RefreshSecondaryVisibility()
  elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
    for _, bar in pairs(Secondary.bars) do
      if bar.running and bar.cue and bar.cue.stylePending then
        Secondary.RefreshBuffCue(bar)
      end
    end
    if frame.tracksCombat or frame.tracksTarget then
      M:PrepareHiddenBars()
    end
  end

  local bars = barsByEvent[event]
  if bars then
    for index = 1, #bars do
      if bars[index].running then
        bars[index].adapter.OnEvent(bars[index], event, ...)
      end
    end
  end
end, nil, nil, false))

function M:UnregisterSecondaryEvents()
  eventFrame:UnregisterAllEvents()
  barsByEvent = {}
  self.secondaryUsesCustom = false
  self._puiSecondaryEventKey = nil
  self._puiBlizzardSecondaryState = nil
  self._puiBlizzardRootGhosted = nil
end

function M:StopSecondaryBars()
  for _, bar in pairs(Secondary.bars) do
    StopBar(bar)
  end
end

StopBar = P:Def("StopBar", StopBar)
AttachResource = P:Def("AttachResource", AttachResource)
StartBar = P:Def("StartBar", StartBar)
UpdateBar = P:Def("UpdateBar", UpdateBar)
PrepareHiddenBar = P:Def("PrepareHiddenBar", PrepareHiddenBar)
BuildEventKey = P:Def("BuildEventKey", BuildEventKey)
Secondary.SetBarActive = P:Def("SetBarActive", Secondary.SetBarActive)
M.PrepareHiddenBars = P:Def("PrepareHiddenBars", M.PrepareHiddenBars)
M.RebuildSecondary = P:Def("RebuildSecondary", M.RebuildSecondary)
M.RefreshSecondaryVisibility = P:Def("RefreshSecondaryVisibility", M.RefreshSecondaryVisibility)
M.RefreshSecondaryFonts = P:Def("RefreshSecondaryFonts", M.RefreshSecondaryFonts)
M.RegisterSecondaryEvents = P:Def("RegisterSecondaryEvents", M.RegisterSecondaryEvents)
M.UnregisterSecondaryEvents = P:Def("UnregisterSecondaryEvents", M.UnregisterSecondaryEvents)
M.StopSecondaryBars = P:Def("StopSecondaryBars", M.StopSecondaryBars)
