local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon

local DamageMeters = Addon:NewModule("DamageMeters", "NumyAceEvent-3.0")
ns.Modules.DamageMeters = DamageMeters

local P = select(1, ns.Pleebug:DropIn(DamageMeters, { name = "Modules.DamageMeters" }))

local History = {}
local Sessions = {}
local Config = {}
local Windows = {}
local Breakdown = {}
local SegmentPicker = {}
local Util = {}

ns.DamageMeterHistory = History
ns.DamageMeterSessions = Sessions
ns.DamageMeterConfig = Config
ns.DamageMeterWindows = Windows
ns.DamageMeterBreakdown = Breakdown
ns.DamageMeterSegmentPicker = SegmentPicker
ns.DamageMeterUtil = Util
ns.DamageMeterProfiler = P

local _G = _G
local C_DamageMeter = _G.C_DamageMeter
local C_Timer = _G.C_Timer
local CreateFrame = _G.CreateFrame
local Enum = _G.Enum
local GetNumGroupMembers = _G.GetNumGroupMembers
local IsInGroup = _G.IsInGroup
local IsInRaid = _G.IsInRaid
local LibStub = _G.LibStub
local MenuUtil = _G.MenuUtil
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local UIParent = _G.UIParent
local UnitAffectingCombat = _G.UnitAffectingCombat
local issecretvalue = _G.issecretvalue
local math_floor = _G.math.floor
local math_max = _G.math.max
local next = _G.next
local tonumber = _G.tonumber
local type = _G.type

local LDB = LibStub("LibDataBroker-1.1")
local LDBIcon = LibStub("LibDBIcon-1.0")

local DamageMetersRuntimeHost = CreateFrame("Frame")
DamageMetersRuntimeHost:Hide()

local Constants = {
  MAX_WINDOWS = 10,
  ROW_POOL_SIZE = 40,
  BREAKDOWN_ROW_POOL_SIZE = 40,
  MOVER_PREFIX = "DamageMeter",
  LAUNCHER_NAME = "PleebUI Damage Meters",
  LAUNCHER_FALLBACK_ICON = [[Interface\AddOns\PleebUI\Media\logo.tga]],
  LIST_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\List.png]],
  PAD_LOCKED_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\PadLock.png]],
  PAD_UNLOCKED_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\PadUnlock.png]],
  TRASH_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\Trash.png]],
  MINIMIZE_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\Minimize.png]],
  CONFIG_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\Config.png]],
  CLOSE_TEXTURE = [[Interface\AddOns\PleebUI\Media\Textures\Close.png]],
}
ns.DamageMeterConstants = Constants

-- Settings pages, Edit Mode and the resize handles use the same names and limits.
Constants.FIELDS = {
  width = { name = "Width", min = 220, max = 700, step = 5 },
  height = { name = "Height", min = 90, max = 600, step = 5 },
  fontSize = { name = "Font size", min = 8, max = 18 },
  breakdownWidth = { name = "Width", min = 260, max = 700 },
  breakdownHeight = { name = "Height", min = 120, max = 600 },
  breakdownTargetHeight = { name = "Target list height", min = 90, max = 400 },
}

Constants.RUNTIME_EVENTS = {
  "ADDON_RESTRICTION_STATE_CHANGED",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
  "PLAYER_ENTERING_WORLD",
  "UNIT_FLAGS",
  "GROUP_ROSTER_UPDATE",
  "ENCOUNTER_START",
  "ENCOUNTER_END",
  "CHALLENGE_MODE_START",
  "CHALLENGE_MODE_COMPLETED",
  "CHALLENGE_MODE_RESET",
  "DAMAGE_METER_COMBAT_SESSION_UPDATED",
  "DAMAGE_METER_CURRENT_SESSION_UPDATED",
  "DAMAGE_METER_RESET",
}



Constants.METER_NAMES = {
  DAMAGE_DONE = "Damage Done",
  DPS = "DPS",
  HEALING_DONE = "Healing Done",
  HPS = "HPS",
  ABSORBS = "Absorbs",
  INTERRUPTS = "Interrupts",
  DISPELS = "Dispels",
  DAMAGE_TAKEN = "Damage Taken",
  AVOIDABLE_DAMAGE_TAKEN = "Avoidable Damage Taken",
  DEATHS = "Deaths",
  ENEMY_DAMAGE_TAKEN = "Enemy Damage Taken",
}

Constants.METER_CATEGORIES = {
  {
    name = "Damage",
    keys = {
      "DAMAGE_DONE",
      "DPS",
      "DAMAGE_TAKEN",
      "AVOIDABLE_DAMAGE_TAKEN",
      "ENEMY_DAMAGE_TAKEN",
    },
  },
  {
    name = "Healing",
    keys = {
      "HEALING_DONE",
      "HPS",
      "ABSORBS",
    },
  },
  {
    name = "Actions",
    keys = {
      "INTERRUPTS",
      "DISPELS",
      "DEATHS",
    },
  },
}

if ns.Client.IsForever then
  Constants.METER_NAMES.THREAT = "Threat"
  table.insert(Constants.METER_CATEGORIES[3].keys, 1, "THREAT")
end

Constants.METER_TYPES = {
  DAMAGE_DONE = Enum.DamageMeterType.DamageDone,
  DPS = Enum.DamageMeterType.Dps,
  HEALING_DONE = Enum.DamageMeterType.HealingDone,
  HPS = Enum.DamageMeterType.Hps,
  ABSORBS = Enum.DamageMeterType.Absorbs,
  INTERRUPTS = Enum.DamageMeterType.Interrupts,
  DISPELS = Enum.DamageMeterType.Dispels,
  DAMAGE_TAKEN = Enum.DamageMeterType.DamageTaken,
  AVOIDABLE_DAMAGE_TAKEN = Enum.DamageMeterType.AvoidableDamageTaken,
  DEATHS = Enum.DamageMeterType.Deaths,
  ENEMY_DAMAGE_TAKEN = Enum.DamageMeterType.EnemyDamageTaken,
}

Constants.SESSION_NAMES = {
  CURRENT = "Current",
  OVERALL = "Overall",
}

Constants.SESSION_TYPES = {
  CURRENT = Enum.DamageMeterSessionType.Current,
  OVERALL = Enum.DamageMeterSessionType.Overall,
}

function Util.GetViewportRowCount(viewport, rowHeight, rowSpacing, maximum)
  local rowStride = rowHeight + rowSpacing
  local height = viewport:GetHeight()
  local visible = math_floor((height + rowSpacing) / rowStride)
  return ns.Util.Clamp(visible, 1, maximum)
end

function Util.IsSecret(value)
  return issecretvalue(value) == true
end

function Util.IsCountMeter(meterKey)
  return meterKey == "INTERRUPTS" or meterKey == "DISPELS"
end

function Util.IsDeathMeter(meterKey)
  return meterKey == "DEATHS"
end

function Util.IsRatePrimaryMeter(meterKey)
  return meterKey == "DPS" or meterKey == "HPS"
end

-- The bar, icon and text of one row in a meter window or the breakdown.
function Util.CreateRow(parent, amountWidth, showsPercent)
  local row = CreateFrame("Button", nil, parent)
  row:EnableMouse(true)
  row:Hide()

  local background = row:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(row)
  row.background = background

  local fill = CreateFrame("StatusBar", nil, row)
  fill:SetAllPoints(row)
  fill:SetMinMaxValues(0, 1)
  fill:SetValue(0)
  row.fill = fill

  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints(row)
  highlight:SetColorTexture(1, 1, 1, 0.08)

  local textLayer = CreateFrame("Frame", nil, row)
  textLayer:SetAllPoints(row)
  textLayer:SetFrameLevel(fill:GetFrameLevel() + 2)

  local rank = textLayer:CreateFontString(nil, "OVERLAY")
  rank:SetPoint("LEFT", textLayer, "LEFT", 5, 0)
  rank:SetWidth(24)
  rank:SetJustifyH("LEFT")
  row.rank = rank

  local icon = textLayer:CreateTexture(nil, "ARTWORK")
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon:Hide()
  row.icon = icon

  local name = textLayer:CreateFontString(nil, "OVERLAY")
  name:SetJustifyH("LEFT")
  name:SetWordWrap(false)
  row.name = name

  local amountHost = CreateFrame("Frame", nil, textLayer)
  amountHost:SetPoint("TOPRIGHT", textLayer, "TOPRIGHT", -5, 0)
  amountHost:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -5, 0)
  amountHost:SetWidth(amountWidth)
  row.amountHost = amountHost

  local percent
  if showsPercent then
    percent = amountHost:CreateFontString(nil, "OVERLAY")
    percent:SetPoint("RIGHT", amountHost, "RIGHT", 0, 0)
    percent:SetJustifyH("RIGHT")
    row.percent = percent
  end

  local secondarySuffix = amountHost:CreateFontString(nil, "OVERLAY")
  if percent then
    secondarySuffix:SetPoint("RIGHT", percent, "LEFT", -6, 0)
  else
    secondarySuffix:SetPoint("RIGHT", amountHost, "RIGHT", 0, 0)
  end
  secondarySuffix:SetJustifyH("RIGHT")
  row.secondarySuffix = secondarySuffix

  local secondaryAmount = amountHost:CreateFontString(nil, "OVERLAY")
  secondaryAmount:SetPoint("RIGHT", secondarySuffix, "LEFT", 0, 0)
  secondaryAmount:SetJustifyH("RIGHT")
  row.secondaryAmount = secondaryAmount

  local amountSeparator = amountHost:CreateFontString(nil, "OVERLAY")
  amountSeparator:SetPoint("RIGHT", secondaryAmount, "LEFT", -3, 0)
  amountSeparator:SetJustifyH("RIGHT")
  row.amountSeparator = amountSeparator

  local primarySuffix = amountHost:CreateFontString(nil, "OVERLAY")
  primarySuffix:SetPoint("RIGHT", amountSeparator, "LEFT", -3, 0)
  primarySuffix:SetJustifyH("RIGHT")
  row.primarySuffix = primarySuffix

  local primaryAmount = amountHost:CreateFontString(nil, "OVERLAY")
  primaryAmount:SetPoint("RIGHT", primarySuffix, "LEFT", 0, 0)
  primaryAmount:SetJustifyH("RIGHT")
  row.primaryAmount = primaryAmount

  return row
end

Util.GetViewportRowCount = P:Def("GetViewportRowCount", Util.GetViewportRowCount)
Util.IsSecret = P:Def("IsSecret", Util.IsSecret)
Util.IsCountMeter = P:Def("IsCountMeter", Util.IsCountMeter)
Util.IsDeathMeter = P:Def("IsDeathMeter", Util.IsDeathMeter)
Util.IsRatePrimaryMeter = P:Def("IsRatePrimaryMeter", Util.IsRatePrimaryMeter)

local MAX_WINDOWS = Constants.MAX_WINDOWS
local LAUNCHER_NAME = Constants.LAUNCHER_NAME
local LAUNCHER_FALLBACK_ICON = Constants.LAUNCHER_FALLBACK_ICON
local RUNTIME_EVENTS = Constants.RUNTIME_EVENTS
local METER_TYPES = Constants.METER_TYPES
local IsSecret = Util.IsSecret
local HISTORY_CAPTURE_RETRY_DELAYS = { 0.5, 1, 2 }

SegmentPicker.rowCount = 12
SegmentPicker.rowHeight = 26
SegmentPicker.rowGap = 1
SegmentPicker.recentRowCount = 20
SegmentPicker.recentRowHeight = 16
SegmentPicker.recentRowGap = 1
SegmentPicker.panelWidth = 232
SegmentPicker.panelGap = 8
SegmentPicker.horizontalPadding = 8

local function IsPlainUnitInCombat(unit)
  local inCombat = UnitAffectingCombat(unit)
  if IsSecret(inCombat) then
    return false
  end
  return inCombat == true
end

local function IsGroupInCombat()
  if IsPlainUnitInCombat("player") then
    return true
  end

  if IsInRaid() then
    local memberCount = GetNumGroupMembers()
    for index = 1, memberCount do
      if IsPlainUnitInCombat("raid" .. index) then
        return true
      end
    end
    return false
  end

  if IsInGroup() then
    local memberCount = GetNumGroupMembers() - 1
    for index = 1, memberCount do
      if IsPlainUnitInCombat("party" .. index) then
        return true
      end
    end
  end

  return false
end

function DamageMeters:CancelCombatRefresh()
  self.combatRefreshGroup:Stop()
  self.combatRefreshPending = nil
  self.combatRefreshWindowIndex = nil
  self.combatRefreshSlotsRemaining = nil

  if self.combatWindowPaintTimer then
    self.combatWindowPaintTimer:Cancel()
    self.combatWindowPaintTimer = nil
    self.combatWindowPaintWindow.pendingCombatSession = nil
    self.combatWindowPaintWindow = nil
    self.combatWindowPaintGeneration = nil
  end

  self.sessionReconcilePending = nil
  self.breakdownNeedsCombatRefresh = nil
  for _, window in ipairs(self.windows) do
    window.needsCombatRefresh = nil
  end
end

local function GetFirstDirtyCombatRefreshWindowIndex()
  local windows = DamageMeters.combatRefreshWindows
  local selection = DamageMeters.breakdownSelection
  local breakdownOwner = DamageMeters.breakdownNeedsCombatRefresh
    and selection
    and selection.ownerWindow
    or nil

  for index = 1, #windows do
    local window = windows[index]
    if window.needsCombatRefresh or window == breakdownOwner then
      return index
    end
  end

  return nil
end

local function StartCombatRefreshCycle()
  local windowCount = #DamageMeters.combatRefreshWindows

  if DamageMeters.breakdownNeedsCombatRefresh
    and not DamageMeters.breakdownSelection
  then
    DamageMeters.breakdownNeedsCombatRefresh = nil
  end

  local dirtyIndex = GetFirstDirtyCombatRefreshWindowIndex()

  if not dirtyIndex and not DamageMeters.sessionReconcilePending then
    DamageMeters.combatRefreshPending = nil
    DamageMeters.combatRefreshWindowIndex = nil
    DamageMeters.combatRefreshSlotsRemaining = nil
    return false
  end

  DamageMeters.combatRefreshWindowIndex = dirtyIndex
  DamageMeters.combatRefreshSlotsRemaining = windowCount
  DamageMeters.combatRefreshAnimation:SetDuration(
    DamageMeters.runtimeRefreshRate / math_max(1, windowCount)
  )
  DamageMeters.combatRefreshPending = true
  DamageMeters.combatRefreshGroup:Play()
  return true
end

local function AdvanceCombatRefreshCycle()
  local windows = DamageMeters.combatRefreshWindows
  local windowCount = #windows
  if windowCount == 0 then
    StartCombatRefreshCycle()
    return
  end

  local index = DamageMeters.combatRefreshWindowIndex or 1
  if index > windowCount then
    index = 1
  end

  local slotsRemaining = DamageMeters.combatRefreshSlotsRemaining or windowCount
  if slotsRemaining > windowCount then
    slotsRemaining = windowCount
  end
  slotsRemaining = slotsRemaining - 1

  if slotsRemaining <= 0 then
    DamageMeters.combatRefreshWindowIndex = nil
    DamageMeters.combatRefreshSlotsRemaining = nil
    StartCombatRefreshCycle()
    return
  end

  local selection = DamageMeters.breakdownSelection
  local breakdownOwner = DamageMeters.breakdownNeedsCombatRefresh
    and selection
    and selection.ownerWindow
    or nil

  local nextIndex
  local slotDistance = slotsRemaining
  for distance = 1, slotsRemaining do
    local candidateIndex = index + distance
    if candidateIndex > windowCount then
      candidateIndex = candidateIndex - windowCount
    end

    local candidate = windows[candidateIndex]
    if candidate.needsCombatRefresh or candidate == breakdownOwner then
      nextIndex = candidateIndex
      slotDistance = distance
      break
    end
  end

  if not nextIndex then
    nextIndex = index + slotsRemaining
    if nextIndex > windowCount then
      nextIndex = nextIndex - windowCount
    end
  end

  DamageMeters.combatRefreshWindowIndex = nextIndex
  DamageMeters.combatRefreshSlotsRemaining = slotsRemaining - slotDistance + 1
  DamageMeters.combatRefreshAnimation:SetDuration(
    DamageMeters.runtimeRefreshRate * slotDistance / windowCount
  )
  DamageMeters.combatRefreshGroup:Play()
end

local function FinishScheduledCombatRefresh()
  DamageMeters.combatWindowPaintTimer = nil
  local window = DamageMeters.combatWindowPaintWindow
  DamageMeters.combatWindowPaintWindow = nil

  local session = window.pendingCombatSession
  window.pendingCombatSession = nil
  local generation = DamageMeters.combatWindowPaintGeneration
  DamageMeters.combatWindowPaintGeneration = nil
  if not DamageMeters.runtimeEnabled or not DamageMeters.runtimeVisible
    or DamageMeters.runtimeApplyPending or not UIParent:IsVisible()
  then
    DamageMeters:CancelCombatRefresh()
    return
  end

  if generation ~= DamageMeters.combatGeneration then
    window.needsCombatRefresh = true
    session = nil
  end

  DamageMeters:RefreshCombatWindowSlot(window, session)
  AdvanceCombatRefreshCycle()
end

local function RunScheduledCombatRefresh()
  if not DamageMeters.runtimeEnabled or not DamageMeters.runtimeVisible or not UIParent:IsVisible() then
    DamageMeters:CancelCombatRefresh()
    return
  end

  local windows = DamageMeters.combatRefreshWindows
  local windowCount = #windows
  if DamageMeters.sessionReconcilePending
    and (windowCount == 0 or DamageMeters.combatRefreshSlotsRemaining >= windowCount)
  then
    DamageMeters.sessionReconcilePending = nil
    local currentSessionID = DamageMeters.currentDisplaySessionID
    DamageMeters:ReconcileAvailableSessionSelections()
    DamageMeters:RefreshSelectionWindows()
    if currentSessionID and not DamageMeters.currentDisplaySessionID then
      DamageMeters:InvalidateScrollSessions()
      DamageMeters:MarkCurrentWindowsDirty()
    end
  end

  if windowCount == 0 then
    DamageMeters.combatRefreshPending = nil
    DamageMeters.combatRefreshWindowIndex = nil
    DamageMeters.combatRefreshSlotsRemaining = nil
    return
  end

  local index = DamageMeters.combatRefreshWindowIndex or 1
  if index > windowCount then
    index = 1
  end

  local window = windows[index]
  local session = DamageMeters:ReadCombatWindowSlot(window)
  if session then
    -- Keep the API snapshot only until the next frame's paint.
    window.pendingCombatSession = session
    DamageMeters.combatWindowPaintWindow = window
    DamageMeters.combatWindowPaintGeneration = DamageMeters.combatGeneration
    DamageMeters.combatWindowPaintTimer = C_Timer.NewTimer(0, FinishScheduledCombatRefresh)
    return
  end

  DamageMeters:RefreshCombatWindowSlot(window)
  AdvanceCombatRefreshCycle()
end

function DamageMeters:CompileRuntimeConfig()
  local db = self.db.profile
  self.runtimeVisible = db.visible ~= false
  self.runtimeRefreshRate = db.refreshRate
  self.runtimeWindowCount = db.windowCount
  self.runtimeShowSpecIcons = db.showSpecIcons ~= false
end

function DamageMeters:ScheduleCombatRefresh()
  if not self.runtimeEnabled
    or not self.runtimeVisible
    or self.combatRefreshPending
  then
    return
  end

  StartCombatRefreshCycle()
end

function DamageMeters:CancelTargetAnalysisRefresh()
  if self.targetAnalysisRefreshTimer then
    self.targetAnalysisRefreshTimer:Cancel()
    self.targetAnalysisRefreshTimer = nil
  end
end

local function RunScheduledTargetAnalysisRefresh()
  DamageMeters.targetAnalysisRefreshTimer = nil

  local breakdown = DamageMeters.breakdown
  local selection = DamageMeters.breakdownSelection
  if not DamageMeters.runtimeEnabled
    or not DamageMeters.runtimeVisible
    or not breakdown
    or not breakdown.frame:IsVisible()
    or not selection
    or selection.mode ~= "SPELLS"
    or (selection.meterKey ~= "DAMAGE_DONE" and selection.meterKey ~= "DPS")
    or Breakdown.IsSourceBlocked()
  then
    return
  end

  Breakdown.Refresh()
end

function DamageMeters:ScheduleTargetAnalysisRefresh()
  if self.targetAnalysisRefreshTimer then
    return
  end

  self.targetAnalysisRefreshTimer = C_Timer.NewTimer(0.1, RunScheduledTargetAnalysisRefresh)
end

function DamageMeters:CancelHistoryCaptureWork()
  if self.historyCaptureWorkTimer then
    self.historyCaptureWorkTimer:Cancel()
    self.historyCaptureWorkTimer = nil
  end
  self.historyCaptureRetryIndex = 0
  History:CancelCaptureWork()
end

local function RunHistoryCaptureWork()
  DamageMeters.historyCaptureWorkTimer = nil
  DamageMeters:ProcessHistoryCaptures()
end

function DamageMeters:ScheduleHistoryCaptureWork(delay, preserveRetryIndex)
  if preserveRetryIndex ~= true then
    self.historyCaptureRetryIndex = 0
  end

  if self.historyCaptureWorkTimer
    or not self.runtimeEnabled
    or self.playerInCombat
    or self.waitingForGroupCombatEnd
    or not History:HasPendingCaptures()
  then
    return
  end

  self.historyCaptureWorkTimer = C_Timer.NewTimer(
    delay,
    RunHistoryCaptureWork
  )
end

function DamageMeters:ProcessHistoryCaptures()
  if not self.runtimeEnabled or not History:HasPendingCaptures() then
    return
  end

  local changed, workRemaining, retryNeeded = History:ProcessCaptureWork()

  if changed then
    self:RefreshSelectionWindows()
    local picker = self.segmentPicker
    if picker and picker:IsShown() then
      SegmentPicker.ReloadData(picker)
    end
  end

  if workRemaining then
    self:ScheduleHistoryCaptureWork(0, true)
  elseif retryNeeded then
    local retryIndex = self.historyCaptureRetryIndex + 1
    local retryDelay = HISTORY_CAPTURE_RETRY_DELAYS[retryIndex]
    if retryDelay then
      self.historyCaptureRetryIndex = retryIndex
      self:ScheduleHistoryCaptureWork(retryDelay, true)
    end
  else
    self.historyCaptureRetryIndex = 0
  end
end

function DamageMeters:CancelEncounterEndRefresh()
  if self.encounterEndTimer then
    self.encounterEndTimer:Cancel()
    self.encounterEndTimer = nil
  end
  self.pendingEncounterGeneration = nil
  self.pendingEncounterSuccess = nil
end

local function CloseLiveEnemyBreakdown()
  local selection = DamageMeters.breakdownSelection
  if selection and selection.mode == "LIVE_ENEMY_PLAYERS" then Breakdown.Close() end
end

-- isPlayer is false when only group members are fighting.
local function StartCombat(isPlayer)
  DamageMeters:CancelEncounterEndRefresh()
  Breakdown.InvalidateTargetAnalysisCache()
  DamageMeters.combatGeneration = DamageMeters.combatGeneration + 1
  DamageMeters.playerInCombat = isPlayer
  DamageMeters.waitingForGroupCombatEnd = not isPlayer
  DamageMeters:CancelHistoryCaptureWork()
  DamageMeters:SelectCurrentSessionsOnCombat()

  local selection = DamageMeters.breakdownSelection
  if selection and (selection.sessionID ~= nil or selection.isLocalPlayer ~= true) then
    Breakdown.Close()
  end
  if DamageMeters:MarkCurrentWindowsDirty() then
    DamageMeters:ScheduleCombatRefresh()
  end
end
StartCombat = P:Def("StartCombat", StartCombat)

local function EndCombat()
  CloseLiveEnemyBreakdown()
  DamageMeters.playerInCombat = false
  DamageMeters.waitingForGroupCombatEnd = false
  DamageMeters.currentDisplaySessionID = History:OnCombatEnded()
  DamageMeters:CancelCombatRefresh()
  DamageMeters:QueueWindowRefreshes()
  DamageMeters:ScheduleHistoryCaptureWork(0.3)
end
EndCombat = P:Def("EndCombat", EndCombat)

local function WaitForGroupCombatEnd()
  DamageMeters.playerInCombat = false
  DamageMeters.waitingForGroupCombatEnd = true
end

local function RunScheduledEncounterEndRefresh()
  DamageMeters.encounterEndTimer = nil
  local combatGeneration = DamageMeters.pendingEncounterGeneration
  local success = DamageMeters.pendingEncounterSuccess
  DamageMeters.pendingEncounterGeneration = nil
  DamageMeters.pendingEncounterSuccess = nil

  if not DamageMeters.runtimeEnabled
    or not DamageMeters.runtimeEventsRegistered
    or DamageMeters.combatGeneration ~= combatGeneration
  then
    return
  end

  if success ~= 1 and IsGroupInCombat() then
    WaitForGroupCombatEnd()
  else
    EndCombat()
  end
end

function DamageMeters:ScheduleEncounterEndRefresh(success)
  self:CancelEncounterEndRefresh()
  self.pendingEncounterGeneration = self.combatGeneration
  self.pendingEncounterSuccess = success
  self.encounterEndTimer = C_Timer.NewTimer(0.5, RunScheduledEncounterEndRefresh)
end

function DamageMeters:RegisterRuntimeEvents()
  if self.runtimeEventsRegistered
    or not self.runtimeEnabled
  then
    return
  end

  self:ReconcileRuntimeState()
  History:Resume()
  if self.playerInCombat or self.waitingForGroupCombatEnd then
    self:SelectCurrentSessionsOnCombat()
  end
  self.runtimeEventsRegistered = true
  for index = 1, #RUNTIME_EVENTS do
    local event = RUNTIME_EVENTS[index]
    if event ~= "UNIT_FLAGS" or not self.playerInCombat then
      self:RegisterEvent(event)
    end
  end
end

function DamageMeters:UnregisterRuntimeEvents()
  if not self.runtimeEventsRegistered then
    return
  end

  for index = 1, #RUNTIME_EVENTS do
    self:UnregisterEvent(RUNTIME_EVENTS[index])
  end
  self.runtimeEventsRegistered = false
  History:Pause()
end

function DamageMeters:ReconcileRuntimeState()
  Breakdown.InvalidateTargetAnalysisCache()
  Breakdown.InvalidateDeathRecapCache()
  self.combatGeneration = self.combatGeneration + 1
  self.playerInCombat = IsPlainUnitInCombat("player")
  self.waitingForGroupCombatEnd = not self.playerInCombat and IsGroupInCombat()
end

function DamageMeters:SetRuntimeEnabled(enabled)
  enabled = enabled == true
  if enabled and self.runtimeEnabled then
    return true
  end

  if not enabled then
    self.runtimeEnabled = false
    if ns.Client.IsForever then
      ns.DamageMeterThreat.SetActive(false)
      ns.DamageMeterCastHistory:SetEnabled(false)
    end
    Breakdown.InvalidateTargetAnalysisCache()
    Breakdown.InvalidateDeathRecapCache()
    self.playerInCombat = false
    self.waitingForGroupCombatEnd = false
    self:CancelCombatRefresh()
    self:CancelHistoryCaptureWork()
    self:CancelTargetAnalysisRefresh()
    self:CancelEncounterEndRefresh()
    self:UnregisterRuntimeEvents()
    self:UnregisterWindowMovers()

    Breakdown.Close()
    SegmentPicker.Hide()

    for _, window in ipairs(self.windows) do
      window.dragState = nil
      window.resizeState = nil
      window.dragDriver:Hide()
      window.resizeDriver:Hide()
      window.frame:Hide()
    end

    return false
  end

  local available, failureReason = C_DamageMeter.IsDamageMeterAvailable()
  if not available then
    if failureReason ~= "" and self.lastFailureReason ~= failureReason then
      self.lastFailureReason = failureReason
      Addon:Print("Damage Meters unavailable: " .. failureReason)
    end
    return false
  end

  self.lastFailureReason = nil
  self.runtimeEnabled = true
  return true
end

function DamageMeters:ApplySettings()
  Config.SanitizeProfile()
  self:CompileRuntimeConfig()
  if ns.Client.IsForever then
    ns.DamageMeterCastHistory:SetEnabled(self:IsEnabled() and self.db.profile.enabled ~= false and self.db.profile.castHistory == true)
  end

  if self.db.profile.enabled == false then
    self.runtimeApplyPending = nil
    self:SetRuntimeEnabled(false)
    if self.launcher and not self.launcherRefreshPending then
      DamageMetersRuntimeHost:Hide()
    end
    return
  end

  self.runtimeApplyPending = true
  DamageMetersRuntimeHost:Show()
end

function DamageMeters:ClearUnsavedCombatHistory()
  self:ClearAllWindowSelections()
  self.currentDisplaySessionID = nil
  History:ClearUnsaved()
  C_DamageMeter.ResetAllCombatSessions()
end

function DamageMeters:PLAYER_REGEN_DISABLED()
  self:UnregisterEvent("UNIT_FLAGS")
  StartCombat(true)
end

function DamageMeters:ADDON_RESTRICTION_STATE_CHANGED(_, restrictionType, state)
  self:InvalidateScrollSessions()
  local window = self.combatWindowPaintWindow
  if window and window.pendingCombatSession then
    window.pendingCombatSession = nil
    window.needsCombatRefresh = true
  end

  if restrictionType ~= Enum.AddOnRestrictionType.Combat
    or state ~= 0
    or self.playerInCombat
    or self.waitingForGroupCombatEnd
  then
    return
  end

  self:ScheduleHistoryCaptureWork(0.3)
end

function DamageMeters:PLAYER_REGEN_ENABLED()
  self:CancelEncounterEndRefresh()
  self:RegisterEvent("UNIT_FLAGS")
  if IsGroupInCombat() then
    WaitForGroupCombatEnd()
  else
    EndCombat()
  end
end

function DamageMeters:UNIT_FLAGS(_, unit)
  if self.playerInCombat or not unit then
    return
  end
  if unit ~= "player" and not unit:match("^party%d+$") and not unit:match("^raid%d+$") then
    return
  end

  local unitInCombat = IsPlainUnitInCombat(unit)
  if self.waitingForGroupCombatEnd then
    if not unitInCombat and not IsGroupInCombat() then EndCombat() end
  elseif unitInCombat then
    StartCombat(false)
  end
end

-- Members who leave the group send no combat update.
function DamageMeters:GROUP_ROSTER_UPDATE()
  if self.waitingForGroupCombatEnd and not IsGroupInCombat() then EndCombat() end
end

function DamageMeters:ENCOUNTER_START(_, encounterID, encounterName, difficultyID, groupSize)
  History:OnEncounterStart(encounterID, encounterName, difficultyID, groupSize)
  StartCombat(true)
end

function DamageMeters:ENCOUNTER_END(
  _,
  encounterID,
  encounterName,
  difficultyID,
  groupSize,
  success
)
  History:OnEncounterEnd(
    encounterID,
    encounterName,
    difficultyID,
    groupSize,
    success
  )
  self:ScheduleEncounterEndRefresh(success)
end

function DamageMeters:CHALLENGE_MODE_START(_, mapID)
  C_DamageMeter.ResetAllCombatSessions()

  if History:StartDungeon(mapID, true) then
    Breakdown.InvalidateTargetAnalysisCache()
    Breakdown.InvalidateDeathRecapCache()
  end
end

function DamageMeters:CHALLENGE_MODE_COMPLETED()
  History:MarkDungeonCompleted()
  self:ScheduleHistoryCaptureWork(0.3)
end

function DamageMeters:CHALLENGE_MODE_RESET()
  History:ResetDungeon()
  local picker = self.segmentPicker
  if picker and picker:IsShown() then
    SegmentPicker.ReloadData(picker)
  end
end

function DamageMeters:PLAYER_ENTERING_WORLD()
  self:CancelEncounterEndRefresh()
  self:ReconcileRuntimeState()
  if self.playerInCombat or self.waitingForGroupCombatEnd then
    self:SelectCurrentSessionsOnCombat()
  end
  History:ReconcileDungeonState()

  CloseLiveEnemyBreakdown()
  if self.breakdownSelection
    and self.breakdownSelection.isLocalPlayer ~= true
    and (self.playerInCombat or self.waitingForGroupCombatEnd)
  then
    Breakdown.Close()
  end

  self:CancelCombatRefresh()
  self:ReconcileAvailableSessionSelections()
  self:ScheduleHistoryCaptureWork(0.3)
  self:RefreshWindows()
end

function DamageMeters:DAMAGE_METER_COMBAT_SESSION_UPDATED(_, meterType, sessionID)
  if meterType == METER_TYPES.DAMAGE_DONE then
    History:OnCombatSessionUpdated(meterType, sessionID)
  end

  local inCombat = self.playerInCombat or self.waitingForGroupCombatEnd
  if self.runtimeVisible and UIParent:IsVisible() then
    if not inCombat then
      if meterType == METER_TYPES.DAMAGE_DONE
        and not self.sessionReconcilePending
        and (self.currentDisplaySessionID or next(self.windowSelections))
        and not IsSecret(sessionID)
        and type(sessionID) == "number"
        and sessionID > 0
      then
        self.sessionReconcilePending = true
      end

      if meterType == METER_TYPES.DAMAGE_DONE or meterType == METER_TYPES.ENEMY_DAMAGE_TAKEN then
        Breakdown.MarkTargetAnalysisDirty(sessionID)
      end
      if self.breakdownSelection then
        self:RefreshBreakdownForMeterType(meterType, sessionID)
      end
    end

    local marked = self:MarkWindowsDirtyForMeterEvent(meterType, sessionID, inCombat)
    if not self.combatRefreshPending and (marked or self.sessionReconcilePending) then
      self:ScheduleCombatRefresh()
    end
  end

  if not inCombat then
    self:ScheduleHistoryCaptureWork(0.3)
  end
end

function DamageMeters:DAMAGE_METER_CURRENT_SESSION_UPDATED()
  if not self.runtimeVisible or not UIParent:IsVisible() then
    return
  end

  if not self.playerInCombat and not self.waitingForGroupCombatEnd then
    Breakdown.MarkTargetAnalysisDirty(0)
  end
  if self:MarkCurrentWindowsDirty() then
    self:ScheduleCombatRefresh()
  end
end

function DamageMeters:DAMAGE_METER_RESET()
  self:CancelCombatRefresh()
  self:CancelHistoryCaptureWork()
  self.currentDisplaySessionID = nil
  History:OnBlizzardReset()
  Breakdown.Close()
  Breakdown.InvalidateTargetAnalysisCache()
  Breakdown.InvalidateDeathRecapCache()

  self:ExpireAvailableSessionSelections()

  for _, window in ipairs(self.windows) do
    window.firstSource = 1
  end
  self:RefreshWindows()
end

function DamageMeters:OnDatabaseShutdown()
  History:PrepareForLogout()
end

local function CreateLauncherIcon(button)
  button.icon:SetAlpha(0)

  local icon = CreateFrame("Frame", nil, button)
  icon:SetPoint("TOPLEFT", button, "TOPLEFT", 6, -5)
  icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -6, 5)
  icon:SetFrameLevel(button:GetFrameLevel() + 2)

  local classKeys = { "MAGE", "ROGUE", "DRUID" }
  local heights = { 0.45, 0.70, 1.00 }

  for index = 1, 3 do
    local bar = icon:CreateTexture(nil, "ARTWORK")
    bar:SetAtlas("UI-HUD-CoolDownManager-Bar")
    bar:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", (index - 1) * 6, 0)
    bar:SetSize(5, 15 * heights[index])

    local color = RAID_CLASS_COLORS[classKeys[index]]
    bar:SetVertexColor(color.r, color.g, color.b, 1)
  end
end

local function BuildLauncherMenu(_, rootDescription)
  local db = DamageMeters.db.profile

  rootDescription:CreateTitle("PleebUI Damage Meters")
  rootDescription:CreateButton(db.enabled and db.visible and DamageMeters:HasShownWindow() and "Hide windows" or "Show windows", function()
    DamageMeters:ToggleWindows()
  end)
  for index = 1, db.windowCount do
    local windowIndex = index
    if Config.GetWindowDB(windowIndex).shown == false then
      rootDescription:CreateButton("Reopen window " .. windowIndex, function()
        DamageMeters:ReopenWindow(windowIndex)
      end)
    end
  end
  rootDescription:CreateButton("New window", function()
    DamageMeters:AddWindow()
  end)
  rootDescription:CreateButton("Close last shown window", function()
    DamageMeters:CloseLastWindow()
  end)
  rootDescription:CreateButton("Delete last window", function()
    DamageMeters:DeleteWindow(db.windowCount)
  end)
  rootDescription:CreateButton("Clear unsaved segments", function()
    SegmentPicker.ConfirmClearUnsavedSegments()
  end)
  rootDescription:CreateButton("Open settings", function()
    Addon:OpenOptionsSection("DamageMeters")
  end)
  rootDescription:CreateButton(db.enabled and "Disable damage meters" or "Enable damage meters", function()
    db.enabled = not db.enabled
    if db.enabled then
      db.visible = true
      if db.windowCount == 0 then
        db.windowCount = 1
        Config.GetWindowDB(1).shown = true
      elseif not DamageMeters:HasShownWindow() then
        Config.GetWindowDB(1).shown = true
      end
    end
    DamageMeters:ApplySettings()
  end)
end

function DamageMeters:InitializeLauncher()
  if self.launcher then
    return
  end

  self.launcher = LDB:NewDataObject(LAUNCHER_NAME, {
    type = "launcher",
    text = "Damage Meters",
    icon = LAUNCHER_FALLBACK_ICON,
    OnClick = function(frame, button)
      if button == "LeftButton" then
        DamageMeters:ToggleWindows()
      elseif button == "MiddleButton" then
        DamageMeters:AddWindow()
      elseif button == "RightButton" then
        MenuUtil.CreateContextMenu(frame, BuildLauncherMenu)
      end
    end,
    OnTooltipShow = function(tooltip)
      local db = DamageMeters.db.profile
      tooltip:AddLine("PleebUI Damage Meters", 1, 1, 1)

      if db.enabled == false then
        tooltip:AddLine("Disabled", 0.75, 0.75, 0.75)
      elseif db.visible and DamageMeters:HasShownWindow() then
        tooltip:AddLine("Enabled · windows shown", 0.75, 0.75, 0.75)
      else
        tooltip:AddLine("Enabled · windows hidden", 0.75, 0.75, 0.75)
      end

      tooltip:AddLine("Left-click: Show or hide", 0.65, 0.65, 0.65)
      tooltip:AddLine("Middle-click: New window", 0.65, 0.65, 0.65)
      tooltip:AddLine("Right-click: Menu", 0.65, 0.65, 0.65)
    end,
  })

  LDBIcon:Register(LAUNCHER_NAME, self.launcher, self.db.profile.minimap)
  CreateLauncherIcon(LDBIcon:GetMinimapButton(LAUNCHER_NAME))
end

function DamageMeters:HandleSlashCommand(message)
  local command, argument = message:match("^%s*(%S*)%s*(%S*)")
  command = (command or ""):lower()

  if command == "" or command == "show" or command == "open" then
    self:SetWindowsVisible(true)
  elseif command == "hide" then
    self:SetWindowsVisible(false)
  elseif command == "toggle" then
    self:ToggleWindows()
  elseif command == "enable" then
    self.db.profile.enabled = true
    self.db.profile.visible = true
    if self.db.profile.windowCount == 0 then
      self.db.profile.windowCount = 1
      Config.GetWindowDB(1).shown = true
    elseif not self:HasShownWindow() then
      Config.GetWindowDB(1).shown = true
    end
    self:ApplySettings()
  elseif command == "disable" then
    self.db.profile.enabled = false
    self:ApplySettings()
  elseif command == "new" then
    self:AddWindow()
  elseif command == "reopen" then
    local index = tonumber(argument)
    if not index then
      Addon:Print("Damage Meters: use /dmg reopen 1-" .. MAX_WINDOWS)
      return
    end
    self:ReopenWindow(index)
  elseif command == "close" then
    self:CloseLastWindow()
  elseif command == "delete" then
    self:DeleteWindow(self.db.profile.windowCount)
  elseif command == "reset" then
    SegmentPicker.ConfirmClearUnsavedSegments()
  elseif command == "config" or command == "settings" then
    Addon:OpenOptionsSection("DamageMeters")
  else
    Addon:Print("Damage Meters: /dmg show, hide, toggle, enable, disable, new, reopen, close, delete, reset, or config")
  end
end

SLASH_PUI_DAMAGEMETERS1 = "/dmg"
SLASH_PUI_DAMAGEMETERS2 = "/dps"
function SlashCmdList.PUI_DAMAGEMETERS(message)
  DamageMeters:HandleSlashCommand(message)
end

function DamageMeters:ApplyProfile()
  self:InvalidateScrollSessions()
  Breakdown.InvalidateTargetAnalysisCache()
  Breakdown.InvalidateDeathRecapCache()
  Config.SanitizeProfile()
  self:ClearAllWindowSelections()
  History:ApplyTrackingOptions()
  self.launcherRefreshPending = true
  self:ApplySettings()
  DamageMetersRuntimeHost:Show()
end

function DamageMeters:OnInitialize()
  self.db = Addon.DamageMetersDB
  self.db.RegisterCallback(self, "OnDatabaseShutdown", "OnDatabaseShutdown")
  Config.SanitizeProfile()
  self.windows = {}
  self.windowSelections = {}
  self.combatRefreshWindows = {}
  self.combatEventWindowsByMeterType = {}
  self.historyCaptureRetryIndex = 0
  History:Initialize(self, METER_TYPES)
  self.runtimeEnabled = false
  self.runtimeEventsRegistered = false
  self.combatGeneration = 0

  DamageMetersRuntimeHost:Show()

  Addon:RegisterOptionsSection("DamageMeters", function()
    return DamageMeters
  end, 55, "Damage Meters", nil, {
    preview = false,
  })
end

function DamageMeters:OnEnable()
  self:ApplySettings()
end

function DamageMeters:OnDisable()
  self.runtimeApplyPending = nil
  self:SetRuntimeEnabled(false)
  if self.launcher and not self.launcherRefreshPending then
    DamageMetersRuntimeHost:Hide()
  end
end

IsPlainUnitInCombat = P:Def("IsPlainUnitInCombat", IsPlainUnitInCombat)
IsGroupInCombat = P:Def("IsGroupInCombat", IsGroupInCombat)
GetFirstDirtyCombatRefreshWindowIndex = P:Def("GetFirstDirtyCombatRefreshWindowIndex", GetFirstDirtyCombatRefreshWindowIndex)
StartCombatRefreshCycle = P:Def("StartCombatRefreshCycle", StartCombatRefreshCycle)
RunScheduledCombatRefresh = P:Def("RunScheduledCombatRefresh", RunScheduledCombatRefresh)
RunScheduledTargetAnalysisRefresh = P:Def("RunScheduledTargetAnalysisRefresh", RunScheduledTargetAnalysisRefresh)
RunHistoryCaptureWork = P:Def("RunHistoryCaptureWork", RunHistoryCaptureWork)
RunScheduledEncounterEndRefresh = P:Def("RunScheduledEncounterEndRefresh", RunScheduledEncounterEndRefresh)
CreateLauncherIcon = P:Def("CreateLauncherIcon", CreateLauncherIcon)
BuildLauncherMenu = P:Def("BuildLauncherMenu", BuildLauncherMenu)

DamageMeters.CancelCombatRefresh = P:Def("DamageMeters.CancelCombatRefresh", DamageMeters.CancelCombatRefresh)
DamageMeters.CompileRuntimeConfig = P:Def("DamageMeters.CompileRuntimeConfig", DamageMeters.CompileRuntimeConfig)
DamageMeters.ScheduleCombatRefresh = P:Def("DamageMeters.ScheduleCombatRefresh", DamageMeters.ScheduleCombatRefresh)
DamageMeters.CancelTargetAnalysisRefresh = P:Def("DamageMeters.CancelTargetAnalysisRefresh", DamageMeters.CancelTargetAnalysisRefresh)
DamageMeters.ScheduleTargetAnalysisRefresh = P:Def("DamageMeters.ScheduleTargetAnalysisRefresh", DamageMeters.ScheduleTargetAnalysisRefresh)
DamageMeters.CancelHistoryCaptureWork = P:Def("DamageMeters.CancelHistoryCaptureWork", DamageMeters.CancelHistoryCaptureWork)
DamageMeters.ScheduleHistoryCaptureWork = P:Def("DamageMeters.ScheduleHistoryCaptureWork", DamageMeters.ScheduleHistoryCaptureWork)
DamageMeters.ProcessHistoryCaptures = P:Def("DamageMeters.ProcessHistoryCaptures", DamageMeters.ProcessHistoryCaptures)
DamageMeters.CancelEncounterEndRefresh = P:Def("DamageMeters.CancelEncounterEndRefresh", DamageMeters.CancelEncounterEndRefresh)
DamageMeters.ScheduleEncounterEndRefresh = P:Def("DamageMeters.ScheduleEncounterEndRefresh", DamageMeters.ScheduleEncounterEndRefresh)
DamageMeters.RegisterRuntimeEvents = P:Def("DamageMeters.RegisterRuntimeEvents", DamageMeters.RegisterRuntimeEvents)
DamageMeters.UnregisterRuntimeEvents = P:Def("DamageMeters.UnregisterRuntimeEvents", DamageMeters.UnregisterRuntimeEvents)
DamageMeters.ReconcileRuntimeState = P:Def("DamageMeters.ReconcileRuntimeState", DamageMeters.ReconcileRuntimeState)
DamageMeters.SetRuntimeEnabled = P:Def("DamageMeters.SetRuntimeEnabled", DamageMeters.SetRuntimeEnabled)
DamageMeters.ApplySettings = P:Def("DamageMeters.ApplySettings", DamageMeters.ApplySettings)
DamageMeters.ClearUnsavedCombatHistory = P:Def("DamageMeters.ClearUnsavedCombatHistory", DamageMeters.ClearUnsavedCombatHistory)
DamageMeters.InitializeLauncher = P:Def("DamageMeters.InitializeLauncher", DamageMeters.InitializeLauncher)
DamageMeters.HandleSlashCommand = P:Def("DamageMeters.HandleSlashCommand", DamageMeters.HandleSlashCommand)
DamageMeters.ApplyProfile = P:Def("DamageMeters.ApplyProfile", DamageMeters.ApplyProfile)
DamageMeters.CHALLENGE_MODE_START = P:Def("DamageMeters.CHALLENGE_MODE_START", DamageMeters.CHALLENGE_MODE_START)
DamageMeters.CHALLENGE_MODE_COMPLETED = P:Def("DamageMeters.CHALLENGE_MODE_COMPLETED", DamageMeters.CHALLENGE_MODE_COMPLETED)
DamageMeters.CHALLENGE_MODE_RESET = P:Def("DamageMeters.CHALLENGE_MODE_RESET", DamageMeters.CHALLENGE_MODE_RESET)
DamageMeters.OnInitialize = P:Def("DamageMeters.OnInitialize", DamageMeters.OnInitialize)
DamageMeters.OnEnable = P:Def("DamageMeters.OnEnable", DamageMeters.OnEnable)
DamageMeters.OnDisable = P:Def("DamageMeters.OnDisable", DamageMeters.OnDisable)

local function FlushDamageMetersRuntime(self)
  self:Hide()

  if not DamageMeters.launcher then
    DamageMeters:InitializeLauncher()
  end
  if DamageMeters.launcherRefreshPending then
    DamageMeters.launcherRefreshPending = nil
    LDBIcon:Refresh(LAUNCHER_NAME, DamageMeters.db.profile.minimap)
  end

  if not DamageMeters.runtimeApplyPending then
    return
  end
  DamageMeters.runtimeApplyPending = nil
  if not DamageMeters:IsEnabled() or DamageMeters.db.profile.enabled == false then
    return
  end
  if not DamageMeters:SetRuntimeEnabled(true) then
    return
  end

  DamageMeters:ApplyWindowConfiguration()
  DamageMeters:CancelCombatRefresh()
  DamageMeters:CancelHistoryCaptureWork()
  if DamageMeters.runtimeVisible and DamageMeters:HasShownWindow() then
    DamageMeters:RegisterRuntimeEvents()
    DamageMeters:ScheduleHistoryCaptureWork(0.3)
    DamageMeters:RefreshWindows()
  else
    DamageMeters:CancelTargetAnalysisRefresh()
    DamageMeters:CancelEncounterEndRefresh()
    DamageMeters:UnregisterRuntimeEvents()
    SegmentPicker.Hide()
  end
end
DamageMetersRuntimeHost:SetScript("OnUpdate", FlushDamageMetersRuntime)

local combatRefreshDriver = CreateFrame("Frame")
local combatRefreshGroup = combatRefreshDriver:CreateAnimationGroup()
local combatRefreshAnimation = combatRefreshGroup:CreateAnimation("Animation")
combatRefreshAnimation:SetDuration(1)
combatRefreshGroup:SetScript("OnFinished", RunScheduledCombatRefresh)
DamageMeters.combatRefreshGroup = combatRefreshGroup
DamageMeters.combatRefreshAnimation = combatRefreshAnimation
