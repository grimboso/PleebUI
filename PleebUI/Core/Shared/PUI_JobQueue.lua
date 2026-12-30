local _, ns = ...

local JobQueue = {}
ns.JobQueue = JobQueue
local host = CreateFrame("Frame")
host:Hide()
local starts = {}
local jobs = {}
local requests = {}
local ownerGenerations = {}
local moduleOrder = { "UnitFrames", "PartyFrames", "RaidFrames", "CastBar" }

local combatHost = CreateFrame("Frame")
local combatOrder = {}
local combatCallbacks = {}

local function UpdateHost()
  if next(starts) or #jobs > 0 then
    host:RegisterEvent("PLAYER_LOGIN")
    host:RegisterEvent("PLAYER_ENTERING_WORLD")
    host:Show()
  else
    host:UnregisterAllEvents()
    host:Hide()
  end
end

function JobQueue:ScheduleStart(owner)
  starts[owner] = true
  UpdateHost()
end

function JobQueue:Request(owner, method, argument)
  local pending = requests[owner]
  if not pending then
    pending = {}
    requests[owner] = pending
  end
  local job = pending[method]
  if not job then
    job = { owner = owner, method = method, generation = ownerGenerations[owner] }
    pending[method] = job
    jobs[#jobs + 1] = job
  end
  if type(argument) == "table" then
    if type(job.argument) ~= "table" then job.argument = {} end
    for key, value in pairs(argument) do job.argument[key] = value end
  else
    job.argument = argument
  end
  UpdateHost()
end

function JobQueue:Cancel(owner)
  ownerGenerations[owner] = (ownerGenerations[owner] or 0) + 1
  starts[owner] = nil
  requests[owner] = nil
  for index = #jobs, 1, -1 do
    if jobs[index].owner == owner then table.remove(jobs, index) end
  end
  UpdateHost()
end

local function Flush()
  host:Hide()
  for index = 1, #moduleOrder do
    local owner = ns.Modules[moduleOrder[index]]
    if owner and starts[owner] then
      starts[owner] = nil
      if owner:IsEnabled() then owner:StartRuntime() end
    end
  end
  local pending = jobs
  jobs = {}
  requests = {}
  for index = 1, #pending do
    local job = pending[index]
    if job.generation == ownerGenerations[job.owner] and job.owner:IsEnabled() then
      job.owner[job.method](job.owner, job.argument)
    end
  end
  UpdateHost()
end

host:SetScript("OnEvent", Flush)
host:SetScript("OnUpdate", Flush)

-- Runs callback now, or once when combat ends. A later call with the same key replaces the waiting one.
function JobQueue:AfterCombat(key, callback)
  if not InCombatLockdown() then
    self:CancelAfterCombat(key)
    callback()
    return
  end
  if not combatCallbacks[key] then combatOrder[#combatOrder + 1] = key end
  combatCallbacks[key] = callback
  combatHost:RegisterEvent("PLAYER_REGEN_ENABLED")
end

function JobQueue:CancelAfterCombat(key)
  if not combatCallbacks[key] then return end
  combatCallbacks[key] = nil
  for index = #combatOrder, 1, -1 do
    if combatOrder[index] == key then table.remove(combatOrder, index) end
  end
end

combatHost:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  while combatOrder[1] do
    local key = table.remove(combatOrder, 1)
    local callback = combatCallbacks[key]
    combatCallbacks[key] = nil
    securecallfunction(callback)
  end
end)
