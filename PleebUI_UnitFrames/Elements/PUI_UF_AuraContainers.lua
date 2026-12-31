local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local AuraContainers = {}
ns.UFAuraContainers = AuraContainers

local P = select(1, ns.Pleebug:DropIn(AuraContainers, { name = "UnitFrames.AuraContainers" }))

local AnchorUtil = _G.AnchorUtil
local AuraContainerSortDirection = _G.AuraContainerSortDirection
local AuraContainerSortMethod = _G.AuraContainerSortMethod
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local UnitExists = _G.UnitExists
local UnitIsConnected = _G.UnitIsConnected
local UnitIsVisible = _G.UnitIsVisible
local UnitPhaseReason = _G.UnitPhaseReason
local issecretvalue = _G.issecretvalue
local ipairs = _G.ipairs
local pairs = _G.pairs
local setmetatable = _G.setmetatable
local table_concat = _G.table.concat
local tonumber = _G.tonumber
local tostring = _G.tostring

local AuraButtons = ns.UFAuraButtons
local AuraFilters = ns.UFAuraFilters
local AuraHighlight = ns.UFAuraHighlight
local AuraLayout = ns.UFAuraLayout

local SORT_METHODS = {
  BIG_DEFENSIVE = AuraContainerSortMethod.BigDefensive,
  INDEX = AuraContainerSortMethod.AuraInstanceIDOnly,
  NAME = AuraContainerSortMethod.NameOnly,
  PLAYER = AuraContainerSortMethod.Default,
  TIME_REMAINING = AuraContainerSortMethod.ExpirationOnly,
}

local SORT_DIRECTIONS = {
  ASCENDING = AuraContainerSortDirection.Normal,
  DESCENDING = AuraContainerSortDirection.Reverse,
}

local PendingFrameRequests = setmetatable({}, { __mode = "k" })
local RefreshDriver = CreateFrame("Frame")
RefreshDriver:RegisterEvent("PLAYER_ENTERING_WORLD")

local function Round(value)
  return ns.Pixel.Round(tonumber(value) or 0)
end

local function BuildDisplayLayout(frame, display, look)
  local target = AuraLayout.ResolveAttachTarget(frame, display.attachTo)
  local health = frame.Health or frame
  local metrics = AuraLayout.ResolveDisplayMetrics(
    frame:GetWidth(),
    health:GetHeight(),
    1,
    frame.__puiGroupKind == "party" or frame.__puiGroupKind == "raid",
    display
  )
  local initialAnchor = display.anchorPoint
  local buttonWidth, buttonHeight = AuraLayout.ResolveButtonSize(
    look,
    metrics.size,
    frame:GetWidth(),
    frame:GetHeight(),
    1
  )

  if display.specialType == "DEFENSIVES_EXTERNALS" and display.anchorPoint == "CENTER" then
    initialAnchor = metrics.growthX == "LEFT" and "RIGHT" or "LEFT"
  end

  return {
    attachTarget = target,
    anchorPoint = display.anchorPoint,
    relativePoint = display.relativePoint or display.anchorPoint,
    initialAnchor = initialAnchor,
    growthX = metrics.growthX,
    growthY = metrics.growthY,
    xOffset = Round(display.xOffset),
    yOffset = Round(display.yOffset),
    size = metrics.size,
    spacing = metrics.spacing,
    width = metrics.maximumLineSize,
    maxIcons = metrics.maxIcons,
    showAs = look.showAs,
    buttonWidth = buttonWidth,
    buttonHeight = buttonHeight,
  }
end

local function BuildDisplayLayoutSignature(layout)
  return table_concat({
    tostring(layout.attachTarget),
    tostring(layout.anchorPoint),
    tostring(layout.relativePoint),
    tostring(layout.initialAnchor),
    tostring(layout.growthX),
    tostring(layout.growthY),
    tostring(layout.xOffset),
    tostring(layout.yOffset),
    tostring(layout.size),
    tostring(layout.spacing),
    tostring(layout.width),
    tostring(layout.maxIcons),
  }, "\31")
end

local function BuildSlotLayoutSignature(frame, layout)
  -- The position settings have no effect on a slot that covers the frame.
  if layout.showAs == "GLOW" then
    return table_concat({ tostring(layout.buttonWidth), tostring(layout.buttonHeight) }, "\31")
  elseif layout.showAs == "HEALTH" then
    local health = frame.Health
    return table_concat({
      tostring(health:GetStatusBarTexture()),
      tostring(health:GetFrameStrata()),
      tostring(health:GetFrameLevel()),
    }, "\31")
  end

  return table_concat({
    BuildDisplayLayoutSignature(layout),
    tostring(layout.buttonWidth),
    tostring(layout.buttonHeight),
  }, "\31")
end

local function BuildAuraGroupLayout(layout, layoutIndex)
  return {
    elementSpacing = layout.spacing,
    lineSpacing = layout.spacing,
    groupSpacing = 0,
    groupLineSpacing = layout.spacing,
    forceNewLine = false,
    elementWidth = layout.size,
    elementHeight = layout.size,
    layoutIndex = layoutIndex,
  }
end

local function BuildAuraGroupLayoutSignature(layout, layoutIndex)
  return table_concat({
    tostring(layout.spacing),
    tostring(layout.size),
    tostring(layoutIndex),
  }, "\31")
end

local function BuildAuraButtonAppearanceSignature(appearance, layout)
  -- Button styling must be part of runtime identity because Blizzard restricts
  -- the button subtree after initializeFrame returns.
  return table_concat({
    AuraButtons.BuildAppearanceSignature(appearance),
    tostring(layout.size),
  }, "\31")
end

local function RefreshNativeAuraContainers(frame, refreshBoundContainers)
  local unit = frame.__unit or frame.__puiConfigUnit
  local containers = frame.__puiAuraContainers
  if unit == nil or containers == nil then
    return
  end

  for index = 1, #containers do
    local container = containers[index]
    if container:IsEnabled() then
      if container:GetUnit() ~= unit then
        container:SetUnit(unit)
      elseif refreshBoundContainers ~= false then
        container:UpdateAllAuras()
      end
    end
  end
end

local function CreateAuraElement(frame, layout)
  local parent = frame.RaisedElementParent
  local container = frame:CreateAurasElement({
    initialAnchor = layout.initialAnchor,
    layout = AnchorUtil.FlowLayoutAxis.Horizontal,
    layoutLimit = layout.width,
    growthX = layout.growthX,
    growthY = layout.growthY,
  })

  P:SecDef("BlizzardAuraContainer.UpdateAllAuras", container, "UpdateAllAuras", nil, nil, false)

  frame.__puiAuraContainers = frame.__puiAuraContainers or {}
  frame.__puiAuraContainers[#frame.__puiAuraContainers + 1] = container

  container:SetParent(parent)
  container:SetSize(Round(1), Round(1))
  container:SetRoundLayoutToNearestPixel(true)
  container:SetFrameStrata(frame:GetFrameStrata())
  container:SetFlowLayoutPadding(0, 0, 0, 0)
  container:SetFrameLevel(parent.AuraLevel)

  return container
end

local function ApplyDisplayLayout(container, layout)
  container:ClearAllPoints()
  container:SetPoint(
    layout.anchorPoint,
    layout.attachTarget,
    layout.relativePoint,
    layout.xOffset,
    layout.yOffset
  )
  container:SetFlowLayoutAnchorPoint(layout.initialAnchor)
  container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
  container:SetFlowLayoutMaximumLineSize(layout.width)
  container:SetFlowLayoutGrowthDirection(
    layout.growthX == "LEFT" and AnchorUtil.FlowDirection.Left
      or AnchorUtil.FlowDirection.Right,
    layout.growthY == "DOWN" and AnchorUtil.FlowDirection.Down
      or AnchorUtil.FlowDirection.Up
  )
  container:SetFlowLayoutPadding(0, 0, 0, 0)
end

local function InitializeAuraButton(container, options, button)
  button:SetFrameLevel(container.__owner.RaisedElementParent.AuraLevel)
  AuraButtons.CreateButton(container, options, button)
end

local function ApplySlotButtonLayout(frame, button, layout)
  button:ClearAllPoints()

  if layout.showAs == "HEALTH" then
    -- Above the health color and below the absorb bars and the texts.
    local health = frame.Health
    button:SetAllPoints(health:GetStatusBarTexture())
    button:SetFrameStrata(health:GetFrameStrata())
    button:SetFrameLevel(health:GetFrameLevel())
    return
  end

  button:SetFrameLevel(frame.RaisedElementParent.AuraLevel)

  if layout.showAs == "GLOW" then
    button:SetAllPoints(frame)
    return
  end

  button:SetSize(layout.buttonWidth, layout.buttonHeight)
  button:SetPoint(
    layout.anchorPoint,
    layout.attachTarget,
    layout.relativePoint,
    layout.xOffset,
    layout.yOffset
  )
end

local function BuildDisplayOptions(container, display, layout, layoutIndex, candidateFilters, appearance, look)
  local options = {
    __puiAuraKind = display.auraType == "HARMFUL" and "debuffs" or "buffs",
    __puiAuraAppearance = appearance,
    __puiAuraLook = look,
    width = layout.buttonWidth,
    height = layout.buttonHeight,
    candidateFilters = candidateFilters,
    sortMethod = SORT_METHODS[display.sortMethod] or AuraContainerSortMethod.ExpirationOnly,
    sortDirection = SORT_DIRECTIONS[display.sortDirection] or AuraContainerSortDirection.Normal,
    maxFrameCount = layout.maxIcons,
    layout = BuildAuraGroupLayout(layout, layoutIndex),
  }

  options.initializeFrame = function(button)
    InitializeAuraButton(container, options, button)
  end

  return options
end

local function IsDisplayEnabled(aDB, display)
  if aDB.enabled == false or display.enabled == false or not AuraFilters.IsShownForPlayer(display) then
    return false
  end

  if display.specialType == "DEFENSIVES_EXTERNALS" then
    return display.showDefensives ~= false or display.showExternals ~= false
  end

  return true
end

local function UsesSharedAuraHost(aDB, display)
  if aDB.kind ~= "party" and aDB.kind ~= "raid" then
    return false
  end

  return display.displayType == "slot"
    or display.builtInKey == "DEFAULT_BUFF"
    or display.builtInKey == "DEFAULT_DEBUFF"
end

local function AcquireSharedAuraHost(frame, auraType, layout)
  frame.__puiSharedAuraHosts = frame.__puiSharedAuraHosts or {}
  local host = frame.__puiSharedAuraHosts[auraType]
  if host then
    return host
  end

  host = {
    auraType = auraType,
    container = CreateAuraElement(frame, layout),
    runtimes = setmetatable({}, { __mode = "k" }),
    enabled = nil,
    shown = nil,
  }
  frame.__puiSharedAuraHosts[auraType] = host
  return host
end

local function UpdateSharedAuraHost(host)
  local enabled = false
  local shown = false

  for runtime in pairs(host.runtimes) do
    enabled = enabled or runtime.enabled == true
    shown = shown or runtime.shown == true
  end

  if host.enabled ~= enabled then
    host.enabled = enabled
    host.container:SetEnabled(enabled)
  end

  if host.shown ~= shown then
    host.shown = shown
    host.container:SetShown(shown)
  end
end

local function RegisterSharedRuntime(host, runtime)
  runtime.sharedHost = host
  host.runtimes[runtime] = true
end

local function SetSlotRuntimeTracking(runtime, enabled)
  if runtime.displayType ~= "slot" then
    return
  end

  if runtime.nativeTrackingEnabled ~= enabled then
    runtime.nativeTrackingEnabled = enabled
    runtime.container:SetAuraSlotEnabled(runtime.key, enabled)
  end
end

local function SetGroupRuntimeTracking(runtime, enabled)
  if runtime.displayType ~= "group" or not runtime.groupKey then
    return
  end

  local trackingEnabled = enabled and runtime.configuredEnabled == true
  if runtime.nativeTrackingEnabled ~= trackingEnabled then
    runtime.nativeTrackingEnabled = trackingEnabled
    runtime.container:SetAuraGroupEnabled(runtime.groupKey, trackingEnabled)

    if runtime.encounterGroupKey then
      runtime.container:SetAuraGroupEnabled(runtime.encounterGroupKey, trackingEnabled)
    end
  end
end

local function SetRuntimeEnabled(runtime, enabled)
  enabled = enabled == true

  if runtime.auraHighlight then
    AuraHighlight.SetRuntimeEnabled(
      runtime.auraHighlight,
      enabled and AuraHighlight.IsEnabled(runtime.auraHighlight.frame)
    )
  end

  SetSlotRuntimeTracking(runtime, enabled)
  SetGroupRuntimeTracking(runtime, enabled)

  if runtime.enabled == enabled then
    return
  end

  runtime.enabled = enabled

  if runtime.sharedHost then
    UpdateSharedAuraHost(runtime.sharedHost)
  else
    runtime.container:SetEnabled(enabled)
  end
end

local function SetRuntimeShown(runtime, shown)
  shown = shown == true
  if runtime.shown == shown then
    return
  end

  runtime.shown = shown

  if runtime.sharedHost then
    UpdateSharedAuraHost(runtime.sharedHost)
  else
    runtime.container:SetShown(shown)
  end
end

local function DisableDisplayRuntime(runtime)
  runtime.configuredEnabled = false
  SetRuntimeEnabled(runtime, false)
  SetRuntimeShown(runtime, false)
end

local function BuildRuntimeCreationKey(frame, aDB, display)
  local usesEncounterGroup = display.builtInKey == "DEFAULT_DEBUFF"
    and display.includeBossAuras == true
    and display.onlyPlayer == true

  local parts = {
    tostring(display.displayType),
    tostring(display.auraType),
    tostring(display.specialType or "DEFAULT"),
    tostring(display.builtInKey or "CUSTOM"),
    usesEncounterGroup and "ENCOUNTER" or "STANDARD",
  }

  local look = AuraFilters.BuildLook(display)
  local layout = BuildDisplayLayout(frame, display, look)
  local appearance = AuraFilters.BuildEffectiveAppearance(aDB, display)
  parts[#parts + 1] = BuildAuraButtonAppearanceSignature(appearance, layout)

  if display.displayType == "slot" then
    parts[#parts + 1] = AuraButtons.BuildLookSignature(look)
    parts[#parts + 1] = BuildSlotLayoutSignature(frame, layout)
  elseif display.builtInKey == "DEFAULT_DEBUFF" then
    local highlightRuntimeKey = AuraHighlight.BuildRuntimeKey(frame)
    if highlightRuntimeKey then
      parts[#parts + 1] = highlightRuntimeKey
    end
  end

  return table_concat(parts, "\30")
end

local function CreateDisplayRuntime(frame, aDB, display)
  local look = AuraFilters.BuildLook(display)
  local layout = BuildDisplayLayout(frame, display, look)
  local sharedHost = UsesSharedAuraHost(aDB, display)
    and AcquireSharedAuraHost(frame, display.auraType, layout)
    or nil

  if display.displayType == "slot" then
    return ns.UFAuraTrackers.CreateRuntime(frame, aDB, display, sharedHost)
  end

  local appearance = AuraFilters.BuildEffectiveAppearance(aDB, display)
  local candidateFilters = AuraFilters.BuildCandidateFilters(display)
  local candidateSignature = AuraFilters.BuildCandidateFilterSignature(display)
  local container = sharedHost and sharedHost.container or CreateAuraElement(frame, layout)
  local usesEncounterGroup = display.builtInKey == "DEFAULT_DEBUFF"
    and display.includeBossAuras == true
    and display.onlyPlayer == true
  local primaryLayoutIndex = usesEncounterGroup and 2 or 1
  local options = BuildDisplayOptions(
    container,
    display,
    layout,
    primaryLayoutIndex,
    candidateFilters,
    appearance,
    look
  )
  local filterString = AuraFilters.BuildFilterString(display)
  local runtime = {
    container = container,
    displayType = "group",
    enabled = nil,
    shown = nil,
    layoutSignature = BuildDisplayLayoutSignature(layout),
    configuredEnabled = nil,
    options = options,
    groupState = {
      filterString = filterString,
      maxFrameCount = options.maxFrameCount,
      candidateSignature = candidateSignature,
      sortMethod = options.sortMethod,
      sortDirection = options.sortDirection,
      layoutSignature = BuildAuraGroupLayoutSignature(layout, primaryLayoutIndex),
    },
  }

  if sharedHost then
    RegisterSharedRuntime(sharedHost, runtime)
  end

  ApplyDisplayLayout(container, layout)

  if usesEncounterGroup then
    local encounterCandidateFilters = AuraFilters.BuildEncounterCandidateFilters(display)
    local encounterOptions = BuildDisplayOptions(
      container,
      display,
      layout,
      1,
      encounterCandidateFilters,
      appearance,
      look
    )

    runtime.encounterOptions = encounterOptions
    runtime.encounterGroupState = {
      filterString = "HARMFUL",
      maxFrameCount = encounterOptions.maxFrameCount,
      candidateSignature = candidateSignature .. "\31encounter:1",
      sortMethod = encounterOptions.sortMethod,
      sortDirection = encounterOptions.sortDirection,
      layoutSignature = BuildAuraGroupLayoutSignature(layout, 1),
    }
    runtime.encounterGroupKey = container:AddGroup("HARMFUL", encounterOptions)
  end

  runtime.groupKey = container:AddGroup(filterString, options)

  runtime.auraHighlight = display.builtInKey == "DEFAULT_DEBUFF"
    and AuraHighlight.AttachContainer(frame, container)
    or nil

  return runtime
end

local function ConfigureAuraGroup(
  runtime,
  groupKey,
  options,
  state,
  display,
  layout,
  filterString,
  candidateFilters,
  candidateSignature,
  layoutIndex
)
  local container = runtime.container
  local sortMethod = SORT_METHODS[display.sortMethod] or AuraContainerSortMethod.ExpirationOnly
  local sortDirection = SORT_DIRECTIONS[display.sortDirection] or AuraContainerSortDirection.Normal
  local layoutSignature = BuildAuraGroupLayoutSignature(layout, layoutIndex)
  local maxFrameCount = layout.maxIcons

  options.__puiAuraKind = display.auraType == "HARMFUL" and "debuffs" or "buffs"
  options.maxFrameCount = maxFrameCount

  if state.filterString ~= filterString then
    state.filterString = filterString
    container:SetAuraGroupFilterString(groupKey, filterString)
  end

  if state.maxFrameCount ~= maxFrameCount then
    state.maxFrameCount = maxFrameCount
    container:SetAuraGroupMaxFrameCount(groupKey, maxFrameCount)
  end

  if state.candidateSignature ~= candidateSignature then
    state.candidateSignature = candidateSignature
    options.candidateFilters = candidateFilters
    container:SetAuraGroupCandidateFilters(groupKey, candidateFilters)
  end

  if state.sortMethod ~= sortMethod or state.sortDirection ~= sortDirection then
    state.sortMethod = sortMethod
    state.sortDirection = sortDirection
    options.sortMethod = sortMethod
    options.sortDirection = sortDirection
    container:SetAuraGroupSortMethod(groupKey, sortMethod, sortDirection)
  end

  if state.layoutSignature ~= layoutSignature then
    state.layoutSignature = layoutSignature
    local groupLayout = BuildAuraGroupLayout(layout, layoutIndex)
    options.layout = groupLayout
    container:SetAuraGroupLayout(groupKey, groupLayout)
  end
end

local function ConfigureDisplayRuntime(frame, aDB, display, runtime)
  if display.displayType == "slot" then
    ns.UFAuraTrackers.ConfigureRuntime(aDB, display, runtime)
    return
  end

  local layout = BuildDisplayLayout(frame, display, AuraFilters.BuildLook(display))
  local layoutSignature = BuildDisplayLayoutSignature(layout)
  local candidateSignature = AuraFilters.BuildCandidateFilterSignature(display)

  if runtime.layoutSignature ~= layoutSignature then
    runtime.layoutSignature = layoutSignature
    ApplyDisplayLayout(runtime.container, layout)
  end

  runtime.configuredEnabled = IsDisplayEnabled(aDB, display)
  if runtime.encounterGroupKey then
    ConfigureAuraGroup(
      runtime,
      runtime.encounterGroupKey,
      runtime.encounterOptions,
      runtime.encounterGroupState,
      display,
      layout,
      "HARMFUL",
      AuraFilters.BuildEncounterCandidateFilters(display),
      candidateSignature .. "\31encounter:1",
      1
    )
  end

  ConfigureAuraGroup(
    runtime,
    runtime.groupKey,
    runtime.options,
    runtime.groupState,
    display,
    layout,
    AuraFilters.BuildFilterString(display),
    AuraFilters.BuildCandidateFilters(display),
    candidateSignature,
    runtime.encounterGroupKey and 2 or 1
  )

end

local function SetAllRuntimeElementState(frame, enabled)
  for _, record in pairs(frame.__puiCustomAuraDisplays or {}) do
    for _, runtime in pairs(record.runtimes) do
      SetRuntimeEnabled(runtime, enabled)
      SetRuntimeShown(runtime, enabled)
    end
  end
end

local function SyncUnknownRuntimeElementState(frame, enabled)
  for _, record in pairs(frame.__puiCustomAuraDisplays or {}) do
    for _, runtime in pairs(record.runtimes) do
      if runtime.enabled == nil then
        SetRuntimeEnabled(runtime, enabled)
      end
      if runtime.shown == nil then
        SetRuntimeShown(runtime, enabled)
      end
    end
  end
end

local function IsGroupAuraUnitAvailable(frame)
  if frame.__puiGroupKind ~= "party" and frame.__puiGroupKind ~= "raid" then
    return true
  end

  if frame.isForced == true then
    return true
  end

  local unit = frame.__unit or frame.__puiConfigUnit
  if unit == nil then
    return false
  end

  local exists = UnitExists(unit)
  if issecretvalue(exists) or exists ~= true then
    return false
  end

  local connected = UnitIsConnected(unit)
  if issecretvalue(connected) or connected ~= true then
    return false
  end

  local phaseReason = UnitPhaseReason(unit)
  if issecretvalue(phaseReason) or phaseReason ~= nil then
    return false
  end

  local visible = UnitIsVisible(unit)
  if issecretvalue(visible) or visible ~= true then
    return false
  end

  return true
end

local function ReconcileDisplayState(frame, unitAvailable)
  local elementActive = frame:IsElementEnabled("Auras") == true
    and not frame:IsElementPaused("Auras")
  if unitAvailable == nil then
    unitAvailable = IsGroupAuraUnitAvailable(frame)
  end
  frame.__puiAuraUnitAvailable = unitAvailable

  for _, record in pairs(frame.__puiCustomAuraDisplays or {}) do
    for _, runtime in pairs(record.runtimes) do
      local highlightActive = runtime.auraHighlight and AuraHighlight.IsEnabled(frame)
      local active = unitAvailable
        and runtime == record.activeRuntime
        and (runtime.configuredEnabled == true or highlightActive)
      SetRuntimeEnabled(runtime, elementActive and active)
      SetRuntimeShown(runtime, elementActive and active)
    end
  end
end

local function AuditAvailabilityFrame(frame, refreshAvailable)
  -- Render visibility can change without a unit event, so active group frames
  -- need a bounded audit that also repairs a stale native container binding.
  local unitAvailable = IsGroupAuraUnitAvailable(frame)
  local availabilityChanged = frame.__puiAuraUnitAvailable ~= unitAvailable

  if availabilityChanged then
    ReconcileDisplayState(frame, unitAvailable)
  end

  if unitAvailable then
    RefreshNativeAuraContainers(frame, availabilityChanged or refreshAvailable == true)
  end
end

local function AvailabilityFrame_OnShow(frame)
  AuditAvailabilityFrame(frame, true)
end

local function RegisterAvailabilityFrame(frame)
  if frame.__puiAuraAvailabilityRegistered == true
    or (frame.__puiGroupKind ~= "party" and frame.__puiGroupKind ~= "raid")
  then
    return
  end

  frame.__puiAuraAvailabilityRegistered = true
  frame:HookScript("OnShow", AvailabilityFrame_OnShow)

  if frame:IsVisible() then
    AvailabilityFrame_OnShow(frame)
  end
end

local function RefreshAurasElementLifecycle(frame, enabled)
  if frame.__puiUF_oUFInitialized ~= true then
    return
  end

  local elementEnabled = frame:IsElementEnabled("Auras") == true
  local elementPaused = frame:IsElementPaused("Auras")

  if elementPaused then
    SetAllRuntimeElementState(frame, false)
    return
  end

  if not enabled then
    if elementEnabled then
      frame:DisableElement("Auras")
      SetAllRuntimeElementState(frame, false)
    end
    return
  end

  if not elementEnabled then
    frame:EnableElement("Auras")
    SetAllRuntimeElementState(frame, true)
  else
    SyncUnknownRuntimeElementState(frame, true)
  end
end

local function ConfigureDisplayRecord(frame, aDB, display, records)
  local id = display.id
  local runtimeKey = BuildRuntimeCreationKey(frame, aDB, display)
  local record = records[id]

  if not record then
    record = { runtimes = {} }
    records[id] = record
  end

  for key, runtime in pairs(record.runtimes) do
    if key ~= runtimeKey then
      DisableDisplayRuntime(runtime)
    end
  end

  local runtime = record.runtimes[runtimeKey]
  local createdRuntime = false
  local needsHighlightHost = display.builtInKey == "DEFAULT_DEBUFF"
    and AuraHighlight.IsEnabled(frame)

  if not runtime and (IsDisplayEnabled(aDB, display) or needsHighlightHost) then
    runtime = CreateDisplayRuntime(frame, aDB, display)
    record.runtimes[runtimeKey] = runtime
    createdRuntime = true
  end

  record.activeRuntime = runtime

  if runtime then
    ConfigureDisplayRuntime(frame, aDB, display, runtime)

    if createdRuntime and frame.__puiUF_oUFInitialized == true then
      local unit = frame.__unit or frame.__puiConfigUnit
      local elementActive = frame:IsElementEnabled("Auras") == true
        and not frame:IsElementPaused("Auras")

      if unit and runtime.container:GetUnit() ~= unit then
        runtime.container:SetUnit(unit)
      end

      SetRuntimeEnabled(runtime, elementActive)
      SetRuntimeShown(runtime, elementActive)
    end

    if display.builtInKey == "DEFAULT_BUFF" then
      frame.AuraBuffs = runtime.container
    elseif display.builtInKey == "DEFAULT_DEBUFF" then
      frame.AuraDebuffs = runtime.container
    end
  end

  return runtime, createdRuntime
end

local function ConfigureDisplays(frame, aDB)
  local records = frame.__puiCustomAuraDisplays
  if not records then
    records = {}
    frame.__puiCustomAuraDisplays = records
  end

  local displays = AuraFilters.GetSortedDisplays(aDB.customDisplays)
  local active = {}

  frame.AuraBuffs = nil
  frame.AuraDebuffs = nil

  for _, display in ipairs(displays) do
    local id = display.id
    active[id] = true
    ConfigureDisplayRecord(frame, aDB, display, records)
  end

  for id, record in pairs(records) do
    if not active[id] then
      record.activeRuntime = nil

      for _, runtime in pairs(record.runtimes) do
        DisableDisplayRuntime(runtime)
      end
    end
  end

end

local function QueueFrameConfigure(frame)
  PendingFrameRequests[frame] = true
  RefreshDriver:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function FlushPendingFrameRequests(_, event)
  if event == "PLAYER_ENTERING_WORLD" then
    RefreshDriver:UnregisterEvent("PLAYER_ENTERING_WORLD")
  end

  RefreshDriver:UnregisterEvent("PLAYER_REGEN_ENABLED")

  for frame in pairs(PendingFrameRequests) do
    PendingFrameRequests[frame] = nil
    AuraContainers.Configure(frame)
  end
end

FlushPendingFrameRequests = P:Def("FlushPendingFrameRequests", FlushPendingFrameRequests)
RefreshDriver:SetScript("OnEvent", FlushPendingFrameRequests)

AuraContainers.BuildDisplayLayout = BuildDisplayLayout
AuraContainers.CreateAuraElement = CreateAuraElement
AuraContainers.IsDisplayEnabled = IsDisplayEnabled
AuraContainers.SetRuntimeEnabled = SetRuntimeEnabled
AuraContainers.SetRuntimeShown = SetRuntimeShown
AuraContainers.ApplySlotButtonLayout = ApplySlotButtonLayout
AuraContainers.RegisterSharedRuntime = RegisterSharedRuntime

function AuraContainers.GetSortMethod(display)
  return SORT_METHODS[display.sortMethod] or AuraContainerSortMethod.ExpirationOnly
end

function AuraContainers.GetSortDirection(display)
  return SORT_DIRECTIONS[display.sortDirection] or AuraContainerSortDirection.Normal
end

function AuraContainers.Configure(frame)
  if InCombatLockdown() then
    QueueFrameConfigure(frame)
    return
  end

  local aDB = AuraFilters.BuildFrameAuraDB(frame, frame.__unit or frame.__puiConfigUnit)
  frame.__puiAuraContainerDB = aDB

  local highlightEnabled = AuraHighlight.IsEnabled(frame)
  ConfigureDisplays(frame, aDB)
  RefreshAurasElementLifecycle(frame, aDB.enabled ~= false or highlightEnabled)
  ReconcileDisplayState(frame)
  RegisterAvailabilityFrame(frame)
end

local function RefreshFrameDisplay(frame, request)
  if InCombatLockdown() then
    QueueFrameConfigure(frame)
    return
  end

  local aDB = AuraFilters.BuildFrameAuraDB(frame, frame.__unit or frame.__puiConfigUnit)
  local displays = aDB.customDisplays
  local records = frame.__puiCustomAuraDisplays

  if not records then
    AuraContainers.Configure(frame)
    return
  end

  frame.__puiAuraContainerDB = aDB

  local displayID = tonumber(request.displayID)
  local display = displayID and displays[displayID]

  if request.auraChange == "sharedAppearance" then
    local auraType = request.auraType or (display and display.auraType)

    for _, candidate in pairs(displays) do
      if candidate.auraType == auraType then
        ConfigureDisplayRecord(frame, aDB, candidate, records)
      end
    end
  elseif display then
    ConfigureDisplayRecord(frame, aDB, display, records)
  else
    AuraContainers.Configure(frame)
    return
  end

  local highlightEnabled = AuraHighlight.IsEnabled(frame)
  RefreshAurasElementLifecycle(frame, aDB.enabled ~= false or highlightEnabled)
  ReconcileDisplayState(frame)
end

function AuraContainers.RefreshFrame(frame, request)
  if request
    and request.auraChange ~= "topology"
    and (
      tonumber(request.displayID) ~= nil
      or (request.auraChange == "sharedAppearance" and request.auraType ~= nil)
    )
  then
    RefreshFrameDisplay(frame, request)
    return
  end

  AuraContainers.Configure(frame)
end

-- After a specialization change, for the displays that only show for chosen specializations.
function AuraContainers.RefreshSpecializationDisplays(auraDB, RefreshDisplay)
  local refreshed = false

  for displayID, display in pairs(auraDB.customDisplays or {}) do
    if display.showFor then
      RefreshDisplay({ rebuildDB = true, auras = true, displayID = displayID, auraChange = "state" })
      refreshed = true
    end
  end

  if refreshed then
    ns.UFPreview.RefreshAuraManagerPreview()
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end
end

function AuraContainers.RefreshHighlight(frame)
  RefreshFrameDisplay(frame, {
    displayID = AuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_DEBUFF,
    auraChange = "state",
  })
end

function AuraContainers.RefreshAvailability(frame, event)
  if event and frame.__puiGroupKind and ns.Pleebug:IsEnabled() then
    ns.Pleebug:TrackEvent("PUI_UF_AuraContainers", frame.__puiGroupKind .. ":" .. event)
  end

  local refreshNativeAuras = event == "UNIT_AREA_CHANGED"
    or event == "UNIT_CONNECTION"
    or event == "UNIT_OTHER_PARTY_CHANGED"
    or event == "UNIT_PHASE"

  AuditAvailabilityFrame(frame, refreshNativeAuras)
end

local function RefreshGroupedAuraFrame(frame, request)
  local fullRefresh = request.display or request.filters or request.highlight
  local highlightCovered = false

  if fullRefresh then
    AuraContainers.RefreshFrame(frame)
  elseif request.displayRequests then
    for _, displayRequest in pairs(request.displayRequests) do
      AuraContainers.RefreshFrame(frame, displayRequest)

      if displayRequest.displayID == ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_DEBUFF then
        highlightCovered = true
      end
    end
  end

  if (request.highlightState or request.highlightPresentation)
    and not fullRefresh
    and not highlightCovered
  then
    AuraContainers.RefreshHighlight(frame)
  end
end

function AuraContainers.QueueGroupedRefresh(owner, flags, invalidateAuraDB, iterateFrames)
  if not flags
    or (
      flags.highlight ~= true
      and flags.highlightState ~= true
      and flags.highlightPresentation ~= true
    )
  then
    invalidateAuraDB()
  end

  local request = owner._pendingAuraRefresh
  if not request then
    request = {}
    owner._pendingAuraRefresh = request
  end

  if flags and flags.highlight then
    request.highlight = true
  end

  if flags and flags.highlightState then
    request.highlightState = true
  end

  if flags and flags.highlightPresentation then
    request.highlightPresentation = true
  end

  if flags and tonumber(flags.displayID) and flags.auraChange ~= "topology" then
    request.displayRequests = request.displayRequests or {}
    local displayID = tonumber(flags.displayID)
    local previousRequest = request.displayRequests[displayID]
    local auraChange = flags.auraChange or "display"

    if previousRequest
      and (previousRequest.auraChange == "sharedAppearance" or auraChange == "sharedAppearance")
    then
      auraChange = "sharedAppearance"
    elseif previousRequest and previousRequest.auraChange ~= auraChange then
      auraChange = "display"
    end

    request.displayRequests[displayID] = {
      displayID = displayID,
      auraChange = auraChange,
      auraType = flags.auraType or (previousRequest and previousRequest.auraType),
    }
  elseif flags and flags.rebuildDB then
    request.filters = true
  elseif not flags
    or (
      flags.highlight ~= true
      and flags.highlightState ~= true
      and flags.highlightPresentation ~= true
    )
  then
    request.display = true
  end

  if owner._auraRefreshScheduled then
    return
  end

  owner._auraRefreshScheduled = true
  C_Timer.After(0, function()
    owner._auraRefreshScheduled = nil

    if not owner:IsEnabled() then
      owner._pendingAuraRefresh = nil
      return
    end

    local pending = owner._pendingAuraRefresh
    owner._pendingAuraRefresh = nil
    if not pending then
      return
    end

    iterateFrames(owner, function(frame)
      RefreshGroupedAuraFrame(frame, pending)
    end)
  end)
end

function AuraContainers.RestoreConfiguredState(frame)
  if not frame or not frame.__puiCustomAuraDisplays then
    return
  end

  SetAllRuntimeElementState(
    frame,
    frame:IsElementEnabled("Auras") == true and not frame:IsElementPaused("Auras")
  )
  ReconcileDisplayState(frame)
end

QueueFrameConfigure = P:Def("QueueFrameConfigure", QueueFrameConfigure)
ConfigureDisplayRecord = P:Def("ConfigureDisplayRecord", ConfigureDisplayRecord)
RefreshFrameDisplay = P:Def("RefreshFrameDisplay", RefreshFrameDisplay)
BuildDisplayOptions = P:Def("BuildDisplayOptions", BuildDisplayOptions)
UsesSharedAuraHost = P:Def("UsesSharedAuraHost", UsesSharedAuraHost)
BuildDisplayLayout = P:Def("BuildDisplayLayout", BuildDisplayLayout)
BuildDisplayLayoutSignature = P:Def("BuildDisplayLayoutSignature", BuildDisplayLayoutSignature)
BuildSlotLayoutSignature = P:Def("BuildSlotLayoutSignature", BuildSlotLayoutSignature)
BuildAuraGroupLayout = P:Def("BuildAuraGroupLayout", BuildAuraGroupLayout)
BuildAuraGroupLayoutSignature = P:Def("BuildAuraGroupLayoutSignature", BuildAuraGroupLayoutSignature)
BuildAuraButtonAppearanceSignature = P:Def(
  "BuildAuraButtonAppearanceSignature",
  BuildAuraButtonAppearanceSignature
)
RefreshNativeAuraContainers = P:Def("RefreshNativeAuraContainers", RefreshNativeAuraContainers, nil, nil, false)
CreateAuraElement = P:Def("CreateAuraElement", CreateAuraElement)
ApplyDisplayLayout = P:Def("ApplyDisplayLayout", ApplyDisplayLayout)
InitializeAuraButton = P:Def("InitializeAuraButton", InitializeAuraButton)
ApplySlotButtonLayout = P:Def("ApplySlotButtonLayout", ApplySlotButtonLayout)
AcquireSharedAuraHost = P:Def("AcquireSharedAuraHost", AcquireSharedAuraHost)
UpdateSharedAuraHost = P:Def("UpdateSharedAuraHost", UpdateSharedAuraHost)
RegisterSharedRuntime = P:Def("RegisterSharedRuntime", RegisterSharedRuntime)
SetSlotRuntimeTracking = P:Def("SetSlotRuntimeTracking", SetSlotRuntimeTracking)
SetGroupRuntimeTracking = P:Def("SetGroupRuntimeTracking", SetGroupRuntimeTracking)
IsDisplayEnabled = P:Def("IsDisplayEnabled", IsDisplayEnabled)
SetRuntimeEnabled = P:Def("SetRuntimeEnabled", SetRuntimeEnabled)
SetRuntimeShown = P:Def("SetRuntimeShown", SetRuntimeShown)
DisableDisplayRuntime = P:Def("DisableDisplayRuntime", DisableDisplayRuntime)
BuildRuntimeCreationKey = P:Def("BuildRuntimeCreationKey", BuildRuntimeCreationKey)
CreateDisplayRuntime = P:Def("CreateDisplayRuntime", CreateDisplayRuntime)
ConfigureAuraGroup = P:Def("ConfigureAuraGroup", ConfigureAuraGroup)
ConfigureDisplayRuntime = P:Def("ConfigureDisplayRuntime", ConfigureDisplayRuntime)
SetAllRuntimeElementState = P:Def("SetAllRuntimeElementState", SetAllRuntimeElementState)
SyncUnknownRuntimeElementState = P:Def("SyncUnknownRuntimeElementState", SyncUnknownRuntimeElementState)
IsGroupAuraUnitAvailable = P:Def("IsGroupAuraUnitAvailable", IsGroupAuraUnitAvailable, nil, nil, false)
ReconcileDisplayState = P:Def("ReconcileDisplayState", ReconcileDisplayState, nil, nil, false)
AuditAvailabilityFrame = P:Def("AuditAvailabilityFrame", AuditAvailabilityFrame, nil, nil, false)
AvailabilityFrame_OnShow = P:Def("AvailabilityFrame_OnShow", AvailabilityFrame_OnShow)
RegisterAvailabilityFrame = P:Def("RegisterAvailabilityFrame", RegisterAvailabilityFrame)
RefreshAurasElementLifecycle = P:Def("RefreshAurasElementLifecycle", RefreshAurasElementLifecycle)
ConfigureDisplays = P:Def("ConfigureDisplays", ConfigureDisplays)
Round = P:Def("Round", Round)
AuraContainers.GetSortMethod = P:Def("AuraContainers.GetSortMethod", AuraContainers.GetSortMethod)
AuraContainers.GetSortDirection = P:Def("AuraContainers.GetSortDirection", AuraContainers.GetSortDirection)
AuraContainers.Configure = P:Def("AuraContainers.Configure", AuraContainers.Configure)
AuraContainers.QueueGroupedRefresh = P:Def("AuraContainers.QueueGroupedRefresh", AuraContainers.QueueGroupedRefresh)
AuraContainers.RefreshFrame = P:Def("AuraContainers.RefreshFrame", AuraContainers.RefreshFrame)
AuraContainers.RefreshHighlight = P:Def("AuraContainers.RefreshHighlight", AuraContainers.RefreshHighlight)
AuraContainers.RefreshAvailability = P:Def("AuraContainers.RefreshAvailability", AuraContainers.RefreshAvailability)
AuraContainers.RestoreConfiguredState = P:Def("AuraContainers.RestoreConfiguredState", AuraContainers.RestoreConfiguredState)

local AuraTrackers = {}
ns.UFAuraTrackers = AuraTrackers

local function BuildSlotOptions(
  container,
  display,
  layout,
  candidateFilters,
  appearance,
  look
)
  local options = {
    __puiAuraKind = display.auraType == "HARMFUL" and "debuffs" or "buffs",
    __puiAuraAppearance = appearance,
    __puiAuraLook = look,
    width = layout.buttonWidth,
    height = layout.buttonHeight,
    candidateFilters = candidateFilters,
    sortMethod = AuraContainers.GetSortMethod(display),
    sortDirection = AuraContainers.GetSortDirection(display),
  }

  options.initializeFrame = function(button)
    AuraContainers.ApplySlotButtonLayout(container.__owner, button, layout)
    AuraButtons.CreateButton(container, options, button)
  end

  return options
end

function AuraTrackers.CreateRuntime(frame, auraDB, display, sharedHost)
  local look = AuraFilters.BuildLook(display)
  local layout = AuraContainers.BuildDisplayLayout(frame, display, look)
  local appearance = AuraFilters.BuildEffectiveAppearance(auraDB, display)
  local candidateFilters = AuraFilters.BuildCandidateFilters(display)
  local filterString = AuraFilters.BuildFilterString(display)
  local container = sharedHost
    and sharedHost.container
    or AuraContainers.CreateAuraElement(frame, layout)
  local runtime = {
    container = container,
    displayType = "slot",
    enabled = nil,
    shown = nil,
    filterString = filterString,
    candidateSignature = AuraFilters.BuildCandidateFilterSignature(display),
    sortMethod = AuraContainers.GetSortMethod(display),
    sortDirection = AuraContainers.GetSortDirection(display),
    configuredEnabled = nil,
  }

  if sharedHost then
    AuraContainers.RegisterSharedRuntime(sharedHost, runtime)
  end

  runtime.options = BuildSlotOptions(
    container,
    display,
    layout,
    candidateFilters,
    appearance,
    look
  )
  runtime.key = container:AddSlot(filterString, runtime.options)

  return runtime
end

function AuraTrackers.ConfigureRuntime(auraDB, display, runtime)
  local candidateSignature = AuraFilters.BuildCandidateFilterSignature(display)
  local filterString = AuraFilters.BuildFilterString(display)
  local sortMethod = AuraContainers.GetSortMethod(display)
  local sortDirection = AuraContainers.GetSortDirection(display)
  local container = runtime.container

  runtime.configuredEnabled = AuraContainers.IsDisplayEnabled(auraDB, display)

  if runtime.filterString ~= filterString then
    runtime.filterString = filterString
    container:SetAuraSlotFilterString(runtime.key, filterString)
  end

  if runtime.candidateSignature ~= candidateSignature then
    runtime.candidateSignature = candidateSignature
    runtime.options.candidateFilters = AuraFilters.BuildCandidateFilters(display)

    container:SetAuraSlotCandidateFilters(runtime.key, runtime.options.candidateFilters)
  end

  if runtime.sortMethod ~= sortMethod or runtime.sortDirection ~= sortDirection then
    runtime.sortMethod = sortMethod
    runtime.sortDirection = sortDirection
    runtime.options.sortMethod = sortMethod
    runtime.options.sortDirection = sortDirection
    container:SetAuraSlotSortMethod(runtime.key, sortMethod, sortDirection)
  end
end

P = ns.Pleebug:DropIn(AuraTrackers, { name = "UnitFrames.AuraTrackers" })
BuildSlotOptions = P:Def("BuildSlotOptions", BuildSlotOptions)
AuraTrackers.CreateRuntime = P:Def("AuraTrackers.CreateRuntime", AuraTrackers.CreateRuntime)
AuraTrackers.ConfigureRuntime = P:Def("AuraTrackers.ConfigureRuntime", AuraTrackers.ConfigureRuntime)
