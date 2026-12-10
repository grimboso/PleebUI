local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local ChatLinks = ns.Modules.ChatLinks
local Lifecycle = {}
local P = ns.Pleebug:DropIn(Lifecycle, { name = "Modules.Chat.Lifecycle" })
local Events = CreateFrame("Frame")
local LoadingBoundary = CreateFrame("Frame")
local Enabled = false
local LayoutReady = false
local RefreshTimer
local RefreshPending
local DiscoveryPending
local RestorePending
local WindowEvents = {
  "UPDATE_CHAT_WINDOWS", "UPDATE_FLOATING_CHAT_WINDOWS", "UPDATE_CHAT_COLOR",
  "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED", "CVAR_UPDATE",
  "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET",
  "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
  "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
}

local function RefreshVisuals()
  RefreshTimer = nil
  if ChatLinks:IsChatLockedDown() then return end

  if RestorePending then
    local restore = RestorePending
    RestorePending = nil
    Events:UnregisterAllEvents()
    restore()
    return
  end
  if not Enabled then return end

  local refresh = RefreshPending
  RefreshPending, DiscoveryPending = nil, nil
  if refresh then
    ChatLinks:RefreshChatFrames()
  else
    ChatLinks:DiscoverChatFrames()
  end
end

local function ScheduleVisualRefresh()
  if RefreshTimer or not (RefreshPending or DiscoveryPending or RestorePending) then return end
  RefreshTimer = C_Timer.NewTimer(0, RefreshVisuals)
end

function ChatLinks:QueueChatVisualRefresh()
  if not Enabled then return end
  RefreshPending = true
  if not self:IsChatLockedDown() then ScheduleVisualRefresh() end
end

function ChatLinks:QueueChatFrameDiscovery()
  if not Enabled then return end
  DiscoveryPending = true
  if not self:IsChatLockedDown() then ScheduleVisualRefresh() end
end

function ChatLinks:IsChatLayoutReady()
  return LayoutReady
end

LoadingBoundary:RegisterEvent("LOADING_SCREEN_DISABLED")
LoadingBoundary:SetScript("OnEvent", function(self)
  LayoutReady = true
  self:UnregisterAllEvents()
  if Enabled then ChatLinks:QueueChatVisualRefresh() end
end)

Events:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_REGEN_ENABLED" then
    ScheduleVisualRefresh()
    return
  end

  if event == "ADDON_RESTRICTION_STATE_CHANGED" then
    local _, state = ...
    if canaccessvalue(state) and state == Enum.AddOnRestrictionState.Inactive then
      ScheduleVisualRefresh()
    end
    return
  end

  if event == "CHAT_MSG_WHISPER"
    or event == "CHAT_MSG_WHISPER_INFORM"
    or event == "CHAT_MSG_BN_WHISPER"
    or event == "CHAT_MSG_BN_WHISPER_INFORM"
  then
    ChatLinks:QueueChatFrameDiscovery()
    return
  end

  if event == "CVAR_UPDATE" then
    local cvar = ...
    if not canaccessvalue(cvar) or (cvar ~= "chatStyle" and cvar ~= "textToSpeech") then return end
  end

  ChatLinks:QueueChatVisualRefresh()
end)

function ChatLinks:StartChatVisualLifecycle()
  if Enabled then
    self:QueueChatVisualRefresh()
    return
  end

  Enabled = true
  RestorePending = nil
  EventRegistry:RegisterCallback("EditMode.Exit", function() ChatLinks:QueueChatVisualRefresh() end, Lifecycle)
  for _, event in ipairs(WindowEvents) do Events:RegisterEvent(event) end
  self:QueueChatVisualRefresh()
end

function ChatLinks:StopChatVisualLifecycle(restoreNativeVisuals)
  Enabled = false
  Events:UnregisterAllEvents()
  EventRegistry:UnregisterCallback("EditMode.Exit", Lifecycle)

  if RefreshTimer then
    RefreshTimer:Cancel()
    RefreshTimer = nil
  end

  RefreshPending, DiscoveryPending = nil, nil

  if self:IsChatLockedDown() then
    RestorePending = restoreNativeVisuals
    Events:RegisterEvent("PLAYER_REGEN_ENABLED")
    Events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
  else
    RestorePending = nil
    restoreNativeVisuals()
  end
end

RefreshVisuals = P:Def("RefreshVisuals", RefreshVisuals)
