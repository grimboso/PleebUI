local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local Pixel = ns.Pixel
local AuraSlotDriver = ns.AuraSlotDriver
local BarWidget = ns.BarWidget
local Glow = ns.Glow
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary" })

local function CaptureBlizzardDisplayState(self, root)
  if self._puiOriginalRootDisplay then
    return
  end

  self._puiOriginalRootDisplay = {
    alpha = root:GetAlpha(),
    mouseEnabled = root:IsMouseEnabled(),
    shown = root:IsShown(),
    hideClassInfo = root.hideClassInfo,
    hideAltPower = root.hideAltPower,
  }
end

function M:SetBlizzardRootGhosted(ghost)
  local root = self:AcquireBlizzardFrames()
  CaptureBlizzardDisplayState(self, root)

  if ghost then
    root:SetAlpha(0)
    -- The root is a secure button on Retail 12.2; PLAYER_REGEN_ENABLED runs this again.
    if InCombatLockdown() and root:IsProtected() then return end
    root:EnableMouse(false)
    root:Show() -- keep scripts running
  else
    root:SetAlpha(1)
    root:EnableMouse(true)
  end
end

function M:SetBlizzardSecondaryShown(show)
  if ns.Client.IsRetail122 then
    -- Blizzard resizes the protected resource display when updating alternate power.
    if InCombatLockdown() then
      self._puiBlizzardSecondaryShownPending = show
      return
    end
    self._puiBlizzardSecondaryShownPending = nil
  end

  local root = self:AcquireBlizzardFrames()
  CaptureBlizzardDisplayState(self, root)

  local hideAlternateMana = self.db.profile.primary.hideAlternateMana == true

  root:SetHideClassInfo(not show)
  root:SetHideAltPower(not show or hideAlternateMana)
end

function M:RestoreBlizzardDisplayState()
  if InCombatLockdown() then
    return false
  end

  local root = self:AcquireBlizzardFrames()
  local original = self._puiOriginalRootDisplay
  if not original then
    return true
  end

  root:SetAlpha(original.alpha)
  root:EnableMouse(original.mouseEnabled)
  root:SetShown(original.shown and GetCVar("nameplateShowSelf") == "1")
  root:SetHideClassInfo(original.hideClassInfo)
  root:SetHideAltPower(original.hideAltPower)
  self._puiOriginalRootDisplay = nil
  return true
end

-- Every resource has one bar for the whole session. The host is positioned by the layout, the body
-- leaves room for the spell icon and the timer strip, and the content sits inside the border.
Secondary.bars = {}

function Secondary.GetBar(key)
  local bar = Secondary.bars[key]
  if bar then
    return bar
  end

  local host = CreateFrame("Frame", nil, M.frame)
  host:Hide()
  local body = CreateFrame("Frame", nil, host)
  local content = CreateFrame("Frame", nil, body)
  content:SetClipsChildren(true)

  local box = body:CreateTexture(nil, "BACKGROUND")
  box:SetAllPoints(body)
  local border = CreateFrame("Frame", nil, body)
  border:SetAllPoints(body)
  border:SetFrameLevel(body:GetFrameLevel() + 20)

  local overlay = CreateFrame("Frame", nil, content)
  overlay:SetAllPoints(content)
  overlay:SetFrameLevel(content:GetFrameLevel() + 50)
  local text = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("CENTER", content, "CENTER", 0, 0)
  text:Hide()

  bar = {
    key = key,
    host = host,
    body = body,
    content = content,
    box = box,
    border = border,
    text = text,
    segments = {},
    segmentCount = 0,
  }
  Secondary.bars[key] = bar
  return bar
end

function Secondary.SetText(bar, value)
  local text = bar.text
  if bar.textValue == value then
    return
  end
  bar.textValue = value
  text:SetText(value or "")
  text:SetShown(value ~= nil)
end

-- One status bar for the whole resource. dividerMaximum is nil for bars without separate points.
function Secondary.BuildStatus(bar, maximum, dividerMaximum)
  local config = bar.config
  local status = bar.status
  if not status then
    status = CreateFrame("StatusBar", nil, bar.content)
    status:SetAllPoints(bar.content)
    status.background = status:CreateTexture(nil, "BACKGROUND")
    status.background:SetAllPoints(status)
    bar.status = status
  end

  local texture = BarWidget.ResolveStatusBarTexture(config.texture)
  status:SetStatusBarTexture(texture)
  status.background:SetTexture(texture)
  status.background:SetAlpha(config.inactiveAlpha)
  status:SetMinMaxValues(0, maximum)
  status:SetValue(0)
  status.colorR = nil
  status:Show()

  Secondary.HideSegments(bar.segments, 0)
  bar.segmentCount = 0
  bar.dividerMaximum = dividerMaximum
end

function Secondary.BuildSegments(bar, count)
  if bar.status then
    bar.status:Hide()
  end
  Secondary.PrepareSegments(bar.segments, count, bar.content, bar.config)
  bar.segmentCount = count
  bar.dividerMaximum = count
end

local function ReflowBar(bar)
  local config = bar.config
  local content = bar.content
  local segments = bar.segmentCount > 0 and bar.segments or nil
  if segments then
    Secondary.LayoutSegments(segments, bar.segmentCount, content, Secondary.GetSegmentGap(config))
  end
  if bar.adapter.Reflow then
    bar.adapter.Reflow(bar)
  end
  if bar.dividerMaximum then
    Secondary.LayoutDividers(
      bar,
      content,
      config,
      bar.dividerMaximum,
      bar.dividerLevel or content:GetFrameLevel() + 30,
      segments
    )
  else
    Secondary.HideDividers(bar)
  end
end

local function LayoutSpellIcon(bar, size, top, inset)
  local config = bar.config
  local frame = bar.icon
  if not config.showSpellIcon then
    if frame then
      frame:Hide()
    end
    return
  end

  if not frame then
    frame = CreateFrame("Frame", nil, bar.host)
    frame:SetFrameLevel(bar.host:GetFrameLevel() + 30)
    frame.background = frame:CreateTexture(nil, "BACKGROUND")
    frame.background:SetAllPoints(frame)
    frame.texture = frame:CreateTexture(nil, "ARTWORK")
    frame.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    bar.icon = frame
  end

  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", bar.host, "TOPLEFT", 0, -top)
  frame:SetSize(size, size)
  frame.background:SetColorTexture(unpack(config.style.bgColor))
  frame.texture:ClearAllPoints()
  frame.texture:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
  frame.texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
  frame.texture:SetTexture(C_Spell.GetSpellTexture(config.iconSpellID))
  M:ApplyBarBorder(frame, inset, config.style.borderColor)
  frame:Show()
end

-- Nothing happens while the size and the look are unchanged.
function Secondary.LayoutBar(bar)
  local config = bar.config
  local width = Pixel.Round(bar.host:GetWidth())
  local layoutKey = width .. "|" .. config.placementKey .. "|" .. config.stateKey
  if bar.layoutKey == layoutKey then
    return
  end
  bar.layoutKey = layoutKey

  local height = Pixel.Round(config.height)
  local timerHeight = config.timerHeight
  local top = timerHeight > 0 and config.behavior.timerPosition == "ABOVE" and timerHeight or 0
  local left = config.showSpellIcon and height + Pixel.Round(config.iconGap) or 0
  local inset = Secondary.GetBorderThickness(config.style.borderSize, height)
  local body, content = bar.body, bar.content

  body:ClearAllPoints()
  body:SetPoint("TOPLEFT", bar.host, "TOPLEFT", left, -top)
  body:SetPoint("BOTTOMRIGHT", bar.host, "BOTTOMRIGHT", 0, timerHeight - top)
  content:ClearAllPoints()
  content:SetPoint("TOPLEFT", body, "TOPLEFT", inset, -inset)
  content:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -inset, inset)
  bar.box:SetColorTexture(unpack(config.style.bgColor))
  M:ApplyBarBorder(bar.border, inset, config.style.borderColor)
  LayoutSpellIcon(bar, height, top, inset)

  if bar.built then
    ReflowBar(bar)
    Secondary.RefreshBuffCue(bar)
  end
end

function Secondary.BuildBar(bar)
  bar.dividerLevel = nil
  bar.adapter.Build(bar)
  bar.built = true
  ReflowBar(bar)
end

-- The aura button shows the count while the tracked buff is active, on top of the resource bar.
local function ConfigureCueCountdown(cue)
  local bar = cue.bar
  local config = bar.config
  if not Secondary.ShouldShowApplicationCountdown(config) then
    if cue.countdownCover then
      cue.countdownCover:Hide()
      cue.countdownText:Hide()
    end
    return
  end

  local button = cue.button
  if not cue.countdownCover then
    cue.countdownCover = button:CreateTexture(nil, "BACKGROUND", nil, 7)
    cue.countdownText = button:CreateFontString(nil, "OVERLAY")
    cue.countdownText:SetPoint("CENTER", button, "CENTER", 0, 0)
  end

  local cover, text = cue.countdownCover, cue.countdownText
  local inset = Secondary.GetBorderThickness(config.style.borderSize, Pixel.Round(config.height))
  local r, g, b = unpack(config.style.bgColor)
  cover:ClearAllPoints()
  cover:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
  cover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
  cover:SetColorTexture(r, g, b, 1)
  cover:Show()
  Secondary.StyleResourceText(text, config)
  text:SetText(Secondary.FormatApplicationCountdown(config, 0))
  text:Show()
end

local function GetCueStyleKey(bar)
  local config = bar.config
  return config.cueKey .. "|" .. config.textKey .. "|" .. tostring(bar.layoutKey)
end

local function StyleCueButton(cue)
  local cues = cue.bar.config.cues
  local width, height = cue.bar.body:GetSize()
  cue.styleKey = GetCueStyleKey(cue.bar)
  ConfigureCueCountdown(cue)
  if cue.glow then
    Glow.Configure(cue.glow, width, height, cues.buffGlowStyle, cues.buffGlowColor, cues.buffGlowDesign)
  else
    cue.glow = Glow.Create(cue.button, width, height, cues.buffGlowStyle, cues.buffGlowColor, cues.buffGlowDesign)
  end
end

-- Aura buttons can only be restyled while auras are readable; the bar's events try again later.
function Secondary.RefreshBuffCue(bar)
  local cue = bar.cue
  if not cue or not cue.auraSlot.active or cue.styleKey == GetCueStyleKey(bar) then
    return
  end
  if C_Secrets.ShouldAurasBeSecret() then
    cue.stylePending = true
    return
  end
  cue.stylePending = nil
  StyleCueButton(cue)
end

function Secondary.ConfigureBuffCue(bar)
  local spellID = bar.config.cues.buffGlowSpellID
  local cue = bar.cue
  if spellID <= 0 then
    if cue then
      AuraSlotDriver:SetSlotActive(cue.auraSlot, false)
    end
    return
  end

  if not cue then
    cue = { bar = bar, spellID = spellID }
    cue.auraSlot = AuraSlotDriver:CreateSlot("player", "HELPFUL|PLAYER", {
      candidateFilters = { includeSpellIDs = { [spellID] = true } },
      initializeFrame = function(button)
        cue.button = button
        button:ClearAllPoints()
        button:SetAllPoints(bar.body)
        button:SetFrameStrata(bar.body:GetFrameStrata())
        button:SetFrameLevel(bar.body:GetFrameLevel() + 6)
        button:SetAlpha(1)
        button:SetMouseMotionEnabled(false)
        StyleCueButton(cue)
      end,
    })
    bar.cue = cue
    AuraSlotDriver:SetSlotActive(cue.auraSlot, true)
    return
  end

  if cue.spellID ~= spellID or not cue.auraSlot.active then
    cue.spellID = spellID
    AuraSlotDriver:SetSlotCandidates(cue.auraSlot, { includeSpellIDs = { [spellID] = true } })
  end
  AuraSlotDriver:SetSlotActive(cue.auraSlot, true)
  Secondary.RefreshBuffCue(bar)
end

function Secondary.IsBuffCueReady(bar)
  local spellID = bar.config.cues.buffGlowSpellID
  local cue = bar.cue
  return spellID <= 0 or cue ~= nil and cue.spellID == spellID and cue.styleKey == GetCueStyleKey(bar)
end

function Secondary.StopCues(bar)
  Secondary.HideThresholdGlow(bar.host)
  if bar.cue then
    AuraSlotDriver:SetSlotActive(bar.cue.auraSlot, false)
  end
end

function Secondary.RefreshBarText(bar)
  bar.textKey = bar.config.textKey
  bar.textValue = false
  Secondary.StyleResourceText(bar.text, bar.config)
  if bar.config.timedSegments then
    for index = 1, #bar.segments do
      Secondary.ApplyResourceFont(bar.segments[index].timeText, bar.config)
    end
  end
  if bar.adapter.RefreshText then
    bar.adapter.RefreshText(bar)
  end
end

CaptureBlizzardDisplayState = P:Def("CaptureBlizzardDisplayState", CaptureBlizzardDisplayState)
M.SetBlizzardRootGhosted = P:Def("SetBlizzardRootGhosted", M.SetBlizzardRootGhosted)
M.SetBlizzardSecondaryShown = P:Def("SetBlizzardSecondaryShown", M.SetBlizzardSecondaryShown)
M.RestoreBlizzardDisplayState = P:Def("RestoreBlizzardDisplayState", M.RestoreBlizzardDisplayState)
ReflowBar = P:Def("ReflowBar", ReflowBar)
LayoutSpellIcon = P:Def("LayoutSpellIcon", LayoutSpellIcon)
ConfigureCueCountdown = P:Def("ConfigureCueCountdown", ConfigureCueCountdown)
StyleCueButton = P:Def("StyleCueButton", StyleCueButton)
for _, name in ipairs({
  "GetBar",
  "SetText",
  "BuildStatus",
  "BuildSegments",
  "LayoutBar",
  "BuildBar",
  "RefreshBuffCue",
  "ConfigureBuffCue",
  "IsBuffCueReady",
  "StopCues",
  "RefreshBarText",
}) do
  Secondary[name] = P:Def(name, Secondary[name])
end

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
