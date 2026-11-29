local _, ns = ...
local Skins = ns.BlizzardSkins
local Notifications = {}
ns.NotificationSkins = Notifications
local registrations = {}
local installed = setmetatable({}, { __mode = "k" })
local scales = setmetatable({}, { __mode = "k" })
local baseScales = setmetatable({}, { __mode = "k" })
local containers = setmetatable({}, { __mode = "k" })
local pendingAlerts = {}
local alertRefreshQueued = false
local driver = CreateFrame("Frame")

local function ApplyScale(frame, container)
  local scale = scales[container]
  local base = baseScales[frame]
  if not scale and not base then return end
  if frame:IsForbidden() then return end
  if InCombatLockdown() then
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  if not base then
    base = frame:GetScale()
    if issecretvalue(base) then return end
    baseScales[frame] = base
  end
  ns.BlizzardWindowControls.SetScale(frame, base * (scale or 1))
end

function Notifications.SetScale(container, factor)
  scales[container] = factor ~= 1 and factor or nil
  for frame, owner in pairs(containers) do
    if owner == container then ApplyScale(frame, owner) end
  end
end

function Notifications.RegisterFrame(frame, container)
  containers[frame] = container
  ApplyScale(frame, container)
end

local function StyleAlert(entry, frame, container)
  if frame:IsForbidden() then return end
  if not installed[frame] then
    entry.install(frame)
    installed[frame] = true
  end
  entry.repaint(frame)
  Notifications.RegisterFrame(frame, container)
end

local function RefreshQueuedAlerts()
  alertRefreshQueued = false
  for frame, alert in pairs(pendingAlerts) do
    pendingAlerts[frame] = nil
    if not frame:IsForbidden() then
      local shown = frame:IsShown()
      if not issecretvalue(shown) and shown then StyleAlert(alert.entry, frame, alert.container) end
    end
  end
end

function Notifications.Register(name, label, systemName, install, repaint)
  ns.BlizzardSkinOptions.Register(name, label, "Notifications")
  registrations[#registrations + 1] = {
    name = name, system = systemName, install = install, repaint = repaint,
  }
end

local function InstallSystems()
  for _, entry in ipairs(registrations) do
    local system = _G[entry.system]
    if system and ns.BlizzardSkinOptions.IsEnabled(entry.name) then
      local alert = { entry = entry, container = system:GetAlertContainer() }
      local function QueueAlert(frame)
        pendingAlerts[frame] = alert
        if alertRefreshQueued then return end
        alertRefreshQueued = true
        C_Timer.After(0, RefreshQueuedAlerts)
      end
      Skins.Hook(system, "setUpFunction", QueueAlert)
      for frame in system.alertFramePool:EnumerateActive() do QueueAlert(frame) end
    end
  end
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self, event)
  self:UnregisterEvent(event)
  if event == "PLAYER_LOGIN" then
    InstallSystems()
  else
    for frame, container in pairs(containers) do ApplyScale(frame, container) end
  end
end)
