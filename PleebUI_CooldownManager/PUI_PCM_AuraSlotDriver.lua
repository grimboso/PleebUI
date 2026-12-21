local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local AuraSlotDriver = {}
ns.PCMAuraSlotDriver = AuraSlotDriver

local CreateFrame = CreateFrame
local UIParent = UIParent

local unitRuntimes = {}
local sequence = 0
local refreshFrame = CreateFrame("Frame")

local function EnsureUnitRuntime(unit)
  local runtime = unitRuntimes[unit]
  if runtime then
    return runtime
  end

  local container = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
  container:SetSize(1, 1)
  container:SetUnit(unit)
  container:SetEnabled(false)
  container:Hide()

  runtime = {
    container = container,
    activeSlots = 0,
  }
  unitRuntimes[unit] = runtime
  return runtime
end

local function UpdateRefreshEvents()
  local player = unitRuntimes.player
  local target = unitRuntimes.target
  local playerActive = player and player.activeSlots > 0
  local targetActive = target and target.activeSlots > 0

  if playerActive then
    refreshFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  else
    refreshFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
  end

  if targetActive then
    refreshFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
  else
    refreshFrame:UnregisterEvent("PLAYER_TARGET_CHANGED")
  end

  if playerActive and targetActive then
    refreshFrame:RegisterUnitEvent("UNIT_TARGETABLE_CHANGED", "player", "target")
  elseif playerActive then
    refreshFrame:RegisterUnitEvent("UNIT_TARGETABLE_CHANGED", "player")
  elseif targetActive then
    refreshFrame:RegisterUnitEvent("UNIT_TARGETABLE_CHANGED", "target")
  else
    refreshFrame:UnregisterEvent("UNIT_TARGETABLE_CHANGED")
  end
end

local function UpdateUnitRuntime(runtime)
  local active = runtime.activeSlots > 0
  runtime.container:SetEnabled(active)
  runtime.container:SetShown(active)
end

function AuraSlotDriver:CreateSlot(unit, filter, options)
  local runtime = EnsureUnitRuntime(unit)
  sequence = sequence + 1

  local key = "pui_shared_aura_slot_" .. tostring(sequence)
  local slot = runtime.container:AddAuraSlot(key, filter, options)
  runtime.container:SetAuraSlotEnabled(key, false)

  return {
    runtime = runtime,
    container = runtime.container,
    unit = unit,
    key = key,
    slot = slot,
    filter = filter,
    active = false,
  }
end

function AuraSlotDriver:SetSlotFilter(handle, filter)
  if handle.filter == filter then
    return
  end

  handle.filter = filter
  handle.container:SetAuraSlotFilterString(handle.key, filter)
end

function AuraSlotDriver:SetSlotCandidates(handle, candidateFilters)
  handle.container:SetAuraSlotCandidateFilters(handle.key, candidateFilters)
end

function AuraSlotDriver:SetSlotActive(handle, active)
  active = active == true
  if handle.active == active then
    return
  end

  local runtime = handle.runtime
  local wasActive = runtime.activeSlots > 0
  if active then
    runtime.activeSlots = runtime.activeSlots + 1
  else
    runtime.activeSlots = math.max(0, runtime.activeSlots - 1)
  end

  handle.container:SetAuraSlotEnabled(handle.key, active)

  handle.active = active
  if handle.applicationThresholdParts then
    ns.PCMAuraWidget.SetApplicationThresholdActive(handle.applicationThresholdParts, active)
  end
  UpdateUnitRuntime(runtime)
  if wasActive ~= (runtime.activeSlots > 0) then
    UpdateRefreshEvents()
  end
end

function AuraSlotDriver:RefreshUnit(unit)
  local runtime = unitRuntimes[unit]
  if runtime and runtime.activeSlots > 0 then
    runtime.container:UpdateAllAuras()
  end
end

local P = select(1, ns.Pleebug:DropIn(AuraSlotDriver, { name = "PCM.AuraSlotDriver" }))
refreshFrame:SetScript("OnEvent", P:Def("AuraSlotDriver.OnEvent", function(_, event, unit)
  if event == "UNIT_TARGETABLE_CHANGED" then
    AuraSlotDriver:RefreshUnit(unit)
  elseif event == "PLAYER_ENTERING_WORLD" then
    AuraSlotDriver:RefreshUnit("player")
  else
    AuraSlotDriver:RefreshUnit("target")
  end
end))
EnsureUnitRuntime = P:Def("AuraSlotDriver.EnsureUnitRuntime", EnsureUnitRuntime)
UpdateRefreshEvents = P:Def("AuraSlotDriver.UpdateRefreshEvents", UpdateRefreshEvents)
UpdateUnitRuntime = P:Def("AuraSlotDriver.UpdateUnitRuntime", UpdateUnitRuntime)
AuraSlotDriver.CreateSlot = P:Def("AuraSlotDriver:CreateSlot", AuraSlotDriver.CreateSlot)
AuraSlotDriver.SetSlotFilter = P:Def("AuraSlotDriver:SetSlotFilter", AuraSlotDriver.SetSlotFilter)
AuraSlotDriver.SetSlotCandidates = P:Def("AuraSlotDriver:SetSlotCandidates", AuraSlotDriver.SetSlotCandidates)
AuraSlotDriver.SetSlotActive = P:Def("AuraSlotDriver:SetSlotActive", AuraSlotDriver.SetSlotActive)
AuraSlotDriver.RefreshUnit = P:Def("AuraSlotDriver:RefreshUnit", AuraSlotDriver.RefreshUnit)
