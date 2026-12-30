local _, ns = ...

local AuraSlotDriver = {}
ns.AuraSlotDriver = AuraSlotDriver

local CreateFrame = CreateFrame
local UIParent = UIParent

local unitRuntimes = {}
local hostRuntimes = setmetatable({}, { __mode = "k" })
local runtimes = {}
local sequence = 0
local refreshFrame = CreateFrame("Frame")

local function EnsureUnitRuntime(unit, host)
  local owned = unitRuntimes
  if host then
    owned = hostRuntimes[host]
    if not owned then
      owned = {}
      hostRuntimes[host] = owned
    end
  end

  local runtime = owned[unit]
  if runtime then
    return runtime
  end

  local container = CreateFrame("AuraContainer", nil, host or UIParent, "CustomAuraContainerTemplate")
  container:SetSize(1, 1)
  container:SetUnit(unit)
  container:SetEnabled(false)
  container:Hide()

  runtime = {
    unit = unit,
    container = container,
    activeSlots = 0,
  }
  owned[unit] = runtime
  runtimes[#runtimes + 1] = runtime
  return runtime
end

local function UpdateRefreshEvents()
  local activeUnits = {}
  for _, runtime in ipairs(runtimes) do
    local unit = runtime.unit
    if runtime.activeSlots > 0 and not activeUnits[unit] then
      activeUnits[unit] = true
      activeUnits[#activeUnits + 1] = unit
    end
  end

  if activeUnits.player or activeUnits.pet then
    refreshFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  else
    refreshFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
  end

  if activeUnits.target then
    refreshFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
  else
    refreshFrame:UnregisterEvent("PLAYER_TARGET_CHANGED")
  end

  if activeUnits.pet then
    refreshFrame:RegisterUnitEvent("UNIT_PET", "player")
  else
    refreshFrame:UnregisterEvent("UNIT_PET")
  end

  if activeUnits[1] then
    refreshFrame:RegisterUnitEvent("UNIT_TARGETABLE_CHANGED", unpack(activeUnits))
  else
    refreshFrame:UnregisterEvent("UNIT_TARGETABLE_CHANGED")
  end
end

local function UpdateUnitRuntime(runtime)
  local active = runtime.activeSlots > 0
  runtime.container:SetEnabled(active)
  runtime.container:SetShown(active)
end

-- Slots share one container per unit. With a host they get their own container inside that frame, so
-- the host can still fade them while auras are restricted.
function AuraSlotDriver:CreateSlot(unit, filter, options, host)
  local runtime = EnsureUnitRuntime(unit, host)
  sequence = sequence + 1

  local key = "pui_shared_aura_slot_" .. tostring(sequence)
  local slot = runtime.container:AddAuraSlot(key, filter, options)
  runtime.container:SetAuraSlotEnabled(key, false)

  return {
    runtime = runtime,
    container = runtime.container,
    unit = unit,
    host = host,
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
    ns.AuraWidget.SetApplicationThresholdActive(handle.applicationThresholdParts, active)
  end
  UpdateUnitRuntime(runtime)
  if wasActive ~= (runtime.activeSlots > 0) then
    UpdateRefreshEvents()
  end
end

function AuraSlotDriver:RefreshUnit(unit)
  for _, runtime in ipairs(runtimes) do
    if runtime.unit == unit and runtime.activeSlots > 0 then
      runtime.container:UpdateAllAuras()
    end
  end
end

local P = select(1, ns.Pleebug:DropIn(AuraSlotDriver, { name = "Core.AuraSlotDriver" }))
refreshFrame:SetScript("OnEvent", P:Def("AuraSlotDriver.OnEvent", function(_, event, unit)
  if event == "UNIT_TARGETABLE_CHANGED" then
    AuraSlotDriver:RefreshUnit(unit)
  elseif event == "PLAYER_ENTERING_WORLD" then
    AuraSlotDriver:RefreshUnit("player")
    AuraSlotDriver:RefreshUnit("pet")
  elseif event == "UNIT_PET" then
    AuraSlotDriver:RefreshUnit("pet")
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
