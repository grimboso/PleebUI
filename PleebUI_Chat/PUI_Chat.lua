local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Shared = {}
ns.ChatShared = Shared

local Addon    = ns.Addon

local FrameUtil = ns.FrameUtil

local ChatLinks = Addon:NewModule("ChatLinks", "NumyAceEvent-3.0")
ns.Modules.ChatLinks = ChatLinks

local P = ns.Pleebug:DropIn(ChatLinks, { name = "Modules.Chat" })

local ChatRuntimeHost = CreateFrame("Frame")
ChatRuntimeHost:Hide()
local ChatStartPending = false
local ChatThemePending = false
Shared.PrimaryChatMoverPending = false

local function ClampInt(value, minimum, maximum)
  value = math.floor(tonumber(value) or minimum)
  if value < minimum then value = minimum end
  if value > maximum then value = maximum end
  return value
end

local function ForEachBlizzardChatFrame(callback)
  for _, chatFrameName in pairs(_G.CHAT_FRAMES) do
    local chatFrame = _G[chatFrameName]
    if canaccessvalue(chatFrame) then
      callback(chatFrame)
    end
  end
end

local function _PUI_IsTemporaryChatFrame(chatFrame)
  return canaccessvalue(chatFrame.isTemporary) and chatFrame.isTemporary == true
end

local function _PUI_IsChatFrameOpen(chatFrame)
  if not canaccessallvalues(chatFrame.isTemporary, chatFrame.inUse) then return false end
  if chatFrame.isTemporary == true then
    return chatFrame.inUse == true
  end

  local id = chatFrame:GetID()
  return canaccessvalue(id) and id > 0 and FCF_IsChatWindowIndexActive(id)
end

-- Chat addons that take over the same windows. choice is "ask", "pui" or the key of the other addon.
local CONFLICTS = {
  { key = "chattynator", addon = "Chattynator", name = "Chattynator" },
  { key = "prat", addon = "Prat-3.0", name = "Prat" },
}
local PromptedConflicts = {}

local function GetConflictChoices()
  local global = Addon.db.global
  global.chatConflicts = global.chatConflicts or {}
  local choices = global.chatConflicts
  for _, conflict in ipairs(CONFLICTS) do
    local choice = choices[conflict.key]
    if choice ~= "pui" and choice ~= conflict.key then choices[conflict.key] = "ask" end
  end
  return choices
end

-- Returns the name of the loaded chat addon the player picked instead of PleebUI Chat.
local function GetLockingAddon()
  local choices = GetConflictChoices()
  for _, conflict in ipairs(CONFLICTS) do
    if choices[conflict.key] == conflict.key and C_AddOns.IsAddOnLoaded(conflict.addon) then
      return conflict.name
    end
  end
end

local function ConfirmConflictAddon(conflict)
  Addon:PUI_ConfirmAction({
    title = "Use " .. conflict.name .. "?",
    text = "This will disable PleebUI Chat and reload the UI.\n\nYou can re-enable PleebUI Chat later by disabling "
      .. conflict.name .. " (or resetting Chat settings).",
    yesText = "Disable + Reload",
    noText = CANCEL,
    reloadUI = true,
    onYes = function()
      local db = ChatLinks.db.profile
      db.enabled, db.manualDisabled = false, true
      GetConflictChoices()[conflict.key] = conflict.key
    end,
  })
end

local function ShowConflictChoice(conflict)
  local name = "PUI_CHAT_" .. conflict.key:upper() .. "_CHOICE"
  StaticPopupDialogs[name] = StaticPopupDialogs[name] or {
    text = "We see that you have " .. conflict.name .. " installed.\n\nPlease choose if you want to use PleebUI Chat or "
      .. conflict.name .. ".",
    button1 = "PleebUI",
    button2 = conflict.name,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
    preferredIndex = 3,
    OnAccept = function()
      local db = ChatLinks.db.profile
      db.enabled, db.manualDisabled = true, false
      GetConflictChoices()[conflict.key] = "pui"
      ChatLinks:OnEnable()
      Addon:Print("|cffffcc00[PUI]|r PleebUI Chat selected. Please disable " .. conflict.name
        .. " in the AddOns list and /reload for best results.")
    end,
    OnCancel = function() ConfirmConflictAddon(conflict) end,
  }
  StaticPopup_Show(name)
end

-- Asks again which chat to use. Returns true when another chat addon is loaded.
local function AskAboutConflict()
  for _, conflict in ipairs(CONFLICTS) do
    if C_AddOns.IsAddOnLoaded(conflict.addon) then
      GetConflictChoices()[conflict.key] = "ask"
      ShowConflictChoice(conflict)
      return true
    end
  end
  return false
end

-- Returns true when PleebUI Chat has to stay off because of this addon.
local function IsBlockedByConflict(conflict)
  local db = ChatLinks.db.profile
  local choice = GetConflictChoices()[conflict.key]
  if choice == "pui" then return false end
  if choice == conflict.key then
    db.enabled, db.manualDisabled = false, true
  elseif db.enabled ~= false and not PromptedConflicts[conflict.key] then
    PromptedConflicts[conflict.key] = true
    ShowConflictChoice(conflict)
  end
  return true
end

function ChatLinks:OnInitialize()
  self.db = Addon.ChatLinksDB
  self.historyDB = ns.ChatHistoryStore.Open()
  self.db.profile.chatTweaks.maxLines = nil
  self.db.profile.copyClean = nil
  local typography = self.db.profile.chatTypography
  typography.message.useWindowSize = nil
  typography.message.fontSize = nil
  typography.tab.fontSize = nil
  typography.input.fontSize = nil

  _G.PleebUIAPI:RegisterPlugin("PleebUI_Chat", {
    name = "Chat",
  }):RegisterEditModeParticipant("runtime", {
    order = 20,
    onChanged = function(enable)
      self:OnEditModeChanged(enable)
    end,
  })
end

local ChatFrameState = setmetatable({}, { __mode = "k" })
local ChatTabState = setmetatable({}, { __mode = "k" })
local ChatEditBoxState = setmetatable({}, { __mode = "k" })
local NativeVisuals = setmetatable({}, { __mode = "k" })

local ChatRestriction = Enum.AddOnRestrictionType.Chat
local RestrictionInactive = Enum.AddOnRestrictionState.Inactive

function ChatLinks:IsChatLockedDown()
  return InCombatLockdown()
    or C_ChatInfo.InChatMessagingLockdown()
    or C_RestrictedActions.GetAddOnRestrictionState(ChatRestriction) ~= RestrictionInactive
end

local function CanChangeChatLayout(region)
  if not InCombatLockdown() then return true end
  local protected = region:IsProtected()
  return canaccessvalue(protected) and not protected
end

local function SaveNativeVisual(region, geometry)
  local state = NativeVisuals[region]
  if not state then
    state = {}
    NativeVisuals[region] = state
    local shown = region:IsShown()
    if region.IsMouseEnabled then
      local mouse = region:IsMouseEnabled()
      if canaccessvalue(mouse) then state.mouse = mouse end
    end
    if canaccessvalue(shown) then state.shown = shown end
    if region:IsObjectType("Texture") then
      local texture, atlas = region:GetTexture(), region:GetAtlas()
      local r, g, b, a = region:GetVertexColor()
      if canaccessallvalues(texture, atlas, r, g, b, a) then
        state.texture = { path = texture, atlas = atlas, r = r, g = g, b = b, a = a }
      end
    elseif region.GetFont then
      if region:IsObjectType("FontString") then
        local r, g, b, a = region:GetTextColor()
        local horizontal, vertical, wrap = region:GetJustifyH(), region:GetJustifyV(), region:CanWordWrap()
        if canaccessallvalues(r, g, b, a, horizontal, vertical, wrap) then
          state.textStyle = {r, g, b, a, horizontal, vertical, wrap}
        end
      end
      local font, size, flags = region:GetFont()
      if canaccessallvalues(font, size, flags) and font and size then state.font = {font, size, flags} end
    end
  end
  if geometry and not state.points then
    local count = region:GetNumPoints()
    if not canaccessvalue(count) then return end
    local points = {}
    for i = 1, count do
      local point, relativeTo, relativePoint, x, y = region:GetPoint(i)
      if not canaccessallvalues(point, relativeTo, relativePoint, x, y) then return end
      points[i] = {point, relativeTo, relativePoint, x, y}
    end
    state.points = points
    local width, height = region:GetSize()
    if canaccessallvalues(width, height) then state.size = {width, height} end
  end
end

local function RestoreNativeVisuals()
  for region, state in pairs(NativeVisuals) do
    if state.opacityReset then region:SetAlpha(1) end
    if state.texture then
      local texture = state.texture
      if texture.atlas then region:SetAtlas(texture.atlas) else region:SetTexture(texture.path) end
      region:SetVertexColor(texture.r, texture.g, texture.b, texture.a)
    end
    if state.mouse ~= nil and CanChangeChatLayout(region) then region:EnableMouse(state.mouse) end
    if state.font then ns.Theme.RestoreRuntimeFont(region, unpack(state.font)) end
    if state.textStyle then
      local style = state.textStyle
      region:SetTextColor(style[1], style[2], style[3], style[4])
      region:SetJustifyH(style[5])
      region:SetJustifyV(style[6])
      region:SetWordWrap(style[7])
    end
    if state.points and CanChangeChatLayout(region) then
      if state.size then region:SetSize(unpack(state.size)) end
      region:ClearAllPoints()
      for _, point in ipairs(state.points) do region:SetPoint(unpack(point)) end
    end
    if state.shown ~= nil and CanChangeChatLayout(region) then region:SetShown(state.shown) end
  end
end

local function GetChatFrameState(chatFrame)
  local state = ChatFrameState[chatFrame]
  if not state then
    state = {}
    ChatFrameState[chatFrame] = state
  end
  return state
end

local function GetChatTabState(tab)
  local state = ChatTabState[tab]
  if not state then
    state = {}
    ChatTabState[tab] = state
  end
  return state
end

local function GetChatEditBoxState(editBox)
  local state = ChatEditBoxState[editBox]
  if not state then
    state = {}
    ChatEditBoxState[editBox] = state
  end
  return state
end

local function RefreshChatRuntimeState()
  local db = ChatLinks.db.profile
  ChatLinks._puiRuntimeEnabled = not db.manualDisabled and db.enabled ~= false and not GetLockingAddon()
  return ChatLinks._puiRuntimeEnabled
end

function ChatLinks:RefreshTheme()
  if self._puiRuntimeEnabled ~= true then
    return
  end

  ChatThemePending = true
  ChatRuntimeHost:Show()
end

function ChatLinks:OnProfileChanged()
  if not RefreshChatRuntimeState() then
    self:OnDisable()
    return
  end

  self:OnEnable()
  if Shared.CopyFrame then
    Shared.ApplyCopyFramePosition(Shared.CopyFrame)
    self:ApplyCopyWindowStyle()
  end
end

function ChatLinks:StartRuntime()
  local db = self.db.profile
  self._puiRuntimeEnabled = false

  if db.manualDisabled then
    db.enabled = false
    self:OnDisable()
    return
  end

  for _, conflict in ipairs(CONFLICTS) do
    if C_AddOns.IsAddOnLoaded(conflict.addon) and IsBlockedByConflict(conflict) then
      self:OnDisable()
      return
    end
  end

  if db.enabled == false then
    self:OnDisable()
    return
  end

  self:RegisterEvent("ADDON_LOADED", function(_, _, addonName)
    for _, conflict in ipairs(CONFLICTS) do
      if conflict.addon == addonName and IsBlockedByConflict(conflict) and self.db.profile.manualDisabled then
        self:OnDisable()
      end
    end
  end)

  self._puiRuntimeEnabled = true
  self:StartChatTabs()
  self:StartChatFocusFading()
  self:StartChatVisualLifecycle()
  Shared.RegisterPrimaryChatMover()
  self:UpdateChatFocusFading(ns.Flags.IsEditing)
  self:ApplyChatFormatting()
  self:UpdateChatFading()
  self:SetUrlFiltersEnabled(self.db.profile.enableUrlCopy == true)
  self:StartChatHistory()
end

function ChatLinks:OnEnable()
  ChatStartPending = true
  ChatRuntimeHost:RegisterEvent("PLAYER_ENTERING_WORLD")
  ChatRuntimeHost:Show()
end

local function FlushChatStartup()
  ChatRuntimeHost:Hide()
  ChatRuntimeHost:UnregisterAllEvents()
  if ChatStartPending then
    ChatStartPending = false
    ChatLinks:StartRuntime()
  end
  if ChatThemePending then
    ChatThemePending = false
    if ChatLinks._puiRuntimeEnabled == true then
      ChatLinks:RefreshChatFrames()
      ChatLinks:ApplyCopyWindowStyle()
    end
  end
end
ChatRuntimeHost:SetScript("OnUpdate", FlushChatStartup)
ChatRuntimeHost:SetScript("OnEvent", FlushChatStartup)

function ChatLinks:OnDisable()
  ChatStartPending = false
  ChatThemePending = false
  Shared.PrimaryChatMoverPending = false
  ChatRuntimeHost:Hide()
  ChatRuntimeHost:UnregisterAllEvents()
  self._puiRuntimeEnabled = false
  self:UnregisterEvent("ADDON_LOADED")
  self:StopChatHistory()
  self:StopChatTabs()
  self:StopChatFocusFading()
  self:SetUrlFiltersEnabled(false)
  self:ApplyChatFormatting()

  ForEachBlizzardChatFrame(function(chatFrame)
    Shared.HideChatFrameVisuals(chatFrame)

    local editBox = chatFrame.editBox
    if ChatEditBoxState[editBox] then
      for _, texture in pairs(editBox._puiTextureBackdrop) do texture:Hide() end
    end

    local tab = _G[chatFrame:GetName() .. "Tab"]
    if tab._puiTextureBackdrop then
      for _, texture in pairs(tab._puiTextureBackdrop) do texture:Hide() end
    end
  end)

  self:StopChatVisualLifecycle(RestoreNativeVisuals)
  for _, chatFrameName in ipairs(CHAT_FRAMES) do
    local editBox = _G[chatFrameName .. "EditBox"]
    if ChatEditBoxState[editBox] then
      for _, suffix in ipairs({"EditBoxLeft", "EditBoxRight", "EditBoxMid"}) do
        _G[chatFrameName .. suffix]:SetAlpha(1)
      end
      for _, key in ipairs({"focusLeft", "focusRight", "focusMid"}) do
        editBox[key]:SetAlpha(1)
      end
      ChatEditBoxState[editBox].skinned = nil
    end
    local tab = _G[chatFrameName .. "Tab"]
    if ChatTabState[tab] then ChatTabState[tab].skinned = nil end
  end
  if Shared.CopyFrame then
    Shared.CopyFrame:Hide()
  end
  if Shared.UrlPopupFrame then
    Shared.UrlPopupFrame:Hide()
  end

  Shared.SetPrimaryChatResizeHandleShown(false)
  FrameUtil:UnregisterMover("Chat_Primary")
end

ChatLinks.OnInitialize = P:Def("ChatLinks.OnInitialize", ChatLinks.OnInitialize)
ForEachBlizzardChatFrame = P:Def("ForEachBlizzardChatFrame", ForEachBlizzardChatFrame)
RefreshChatRuntimeState = P:Def("RefreshChatRuntimeState", RefreshChatRuntimeState)
ChatLinks.RefreshTheme = P:Def("ChatLinks.RefreshTheme", ChatLinks.RefreshTheme)
ChatLinks.OnProfileChanged = P:Def("ChatLinks.OnProfileChanged", ChatLinks.OnProfileChanged)
ChatLinks.StartRuntime = P:Def("ChatLinks.StartRuntime", ChatLinks.StartRuntime)
ChatLinks.OnEnable = P:Def("ChatLinks.OnEnable", ChatLinks.OnEnable)
ChatLinks.OnDisable = P:Def("ChatLinks.OnDisable", ChatLinks.OnDisable)

Shared.ClampInt = ClampInt
Shared.ForEachBlizzardChatFrame = ForEachBlizzardChatFrame
Shared.IsTemporaryChatFrame = _PUI_IsTemporaryChatFrame
Shared.IsChatFrameOpen = _PUI_IsChatFrameOpen
Shared.GetLockingAddon = GetLockingAddon
Shared.AskAboutConflict = AskAboutConflict
Shared.ChatFrameState = ChatFrameState
Shared.NativeVisuals = NativeVisuals
Shared.CanChangeChatLayout = CanChangeChatLayout
Shared.SaveNativeVisual = SaveNativeVisual
Shared.GetChatFrameState = GetChatFrameState
Shared.GetChatTabState = GetChatTabState
Shared.GetChatEditBoxState = GetChatEditBoxState
