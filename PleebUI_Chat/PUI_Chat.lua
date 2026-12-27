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

local function _PUI_IsChattynatorLoaded()
  return C_AddOns.IsAddOnLoaded("Chattynator") == true
end

local function _PUI_IsPratLoaded()
  return C_AddOns.IsAddOnLoaded("Prat-3.0") == true
end

local function _PUI_GetChatConflictDB()
  local global = Addon.db.global
  global.chatConflicts = global.chatConflicts or {}
  local g = global.chatConflicts

  if g.chattynator ~= "ask" and g.chattynator ~= "pui" and g.chattynator ~= "chattynator" then
    g.chattynator = "ask"
  end
  if g.prat ~= "ask" and g.prat ~= "pui" and g.prat ~= "prat" then
    g.prat = "ask"
  end

  return g
end

local function _PUI_ConfirmDisablePUIChatAndReload(self)
  local onYes = function()
    local dbp = self.db.profile
    dbp.enabled = false
    dbp.manualDisabled = true

    _PUI_GetChatConflictDB().chattynator = "chattynator"
  end

  Addon:PUI_ConfirmAction({
    title   = "Use Chattynator?",
    text    = "This will disable PleebUI Chat and reload the UI.\n\nYou can re-enable PleebUI Chat later by disabling Chattynator (or resetting Chat settings).",
    yesText = "Disable + Reload",
    noText  = CANCEL,
    reloadUI = true,
    onYes   = onYes,
  })
end

local function _PUI_ConfirmDisablePUIChatAndReload_PrAt(self)
  local onYes = function()
    local dbp = self.db.profile
    dbp.enabled = false
    dbp.manualDisabled = true

    _PUI_GetChatConflictDB().prat = "prat"
  end

  Addon:PUI_ConfirmAction({
    title   = "Use Prat?",
    text    = "This will disable PleebUI Chat and reload the UI.\n\nYou can re-enable PleebUI Chat later by disabling Prat (or resetting Chat settings).",
    yesText = "Disable + Reload",
    noText  = CANCEL,
    reloadUI = true,
    onYes   = onYes,
  })
end

local function _PUI_ShowChattynatorChoicePopup(self)
  if not StaticPopupDialogs["PUI_CHAT_CHATTYNATOR_CHOICE"] then
    StaticPopupDialogs["PUI_CHAT_CHATTYNATOR_CHOICE"] = {
      text = "We see that you have Chattynator installed.\n\nPlease choose if you want to use PleebUI Chat or Chattynator.",
      button1 = "PleebUI",
      button2 = "Chattynator",
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      preferredIndex = 3,
      OnAccept = function(_, data)
        local mod = data

        local dbp = mod.db.profile
        dbp.manualDisabled = false
        dbp.enabled = true

        _PUI_GetChatConflictDB().chattynator = "pui"
        mod:OnEnable()
        Addon:Print("|cffffcc00[PUI]|r PleebUI Chat selected. Please disable Chattynator in the AddOns list and /reload for best results.")
      end,
      OnCancel = function(_, data)
        local mod = data
        _PUI_ConfirmDisablePUIChatAndReload(mod)
      end,
    }
  end

  StaticPopup_Show("PUI_CHAT_CHATTYNATOR_CHOICE", nil, nil, self)
end

local function _PUI_ShowPratChoicePopup(self)
  if not StaticPopupDialogs["PUI_CHAT_PRAT_CHOICE"] then
    StaticPopupDialogs["PUI_CHAT_PRAT_CHOICE"] = {
      text = "We see that you have Prat installed.\n\nPlease choose if you want to use PleebUI Chat or Prat.",
      button1 = "PleebUI",
      button2 = "Prat",
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      preferredIndex = 3,
      OnAccept = function(_, data)
        local mod = data

        local dbp = mod.db.profile
        dbp.manualDisabled = false
        dbp.enabled = true

        _PUI_GetChatConflictDB().prat = "pui"
        mod:OnEnable()
        Addon:Print("|cffffcc00[PUI]|r PleebUI Chat selected. Please disable Prat in the AddOns list and /reload for best results.")
      end,
      OnCancel = function(_, data)
        local mod = data
        _PUI_ConfirmDisablePUIChatAndReload_PrAt(mod)
      end,
    }
  end

  StaticPopup_Show("PUI_CHAT_PRAT_CHOICE", nil, nil, self)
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

local function _PUI_IsChatRuntimeEnabled()
  local db = ChatLinks.db.profile

  if db.manualDisabled or db.enabled == false then
    return false
  end

  local cdb = _PUI_GetChatConflictDB()
  if _PUI_IsChattynatorLoaded() and cdb.chattynator == "chattynator" then
    return false
  end

  if _PUI_IsPratLoaded() and cdb.prat == "prat" then
    return false
  end

  return true
end

local function _PUI_RefreshChatRuntimeState()
  ChatLinks._puiRuntimeEnabled = _PUI_IsChatRuntimeEnabled()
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
  if not _PUI_RefreshChatRuntimeState() then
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
  local db  = self.db.profile
  local cdb = _PUI_GetChatConflictDB()

  local chattyLoaded = _PUI_IsChattynatorLoaded()
  local pratLoaded = _PUI_IsPratLoaded()
  _PUI_RefreshChatRuntimeState()
  self._puiRuntimeEnabled = false

  -- 1) Respect explicit manual disable from options
  if db.manualDisabled then
    db.enabled = false
    self:OnDisable()
    return
  end

  local chattyChoice = cdb.chattynator
  local pratChoice   = cdb.prat

  if chattyLoaded then
    if chattyChoice == "chattynator" then
      db.manualDisabled = true
      db.enabled = false
      self:OnDisable()
      return
    end

    if chattyChoice == "ask" then
      self:OnDisable()
      if db.enabled ~= false and not self.__puiChattynatorPrompted then
        self.__puiChattynatorPrompted = true
        _PUI_ShowChattynatorChoicePopup(self)
      end
      return
    end
  end

  if pratLoaded then
    if pratChoice == "prat" then
      db.manualDisabled = true
      db.enabled = false
      self:OnDisable()
      return
    end

    if pratChoice == "ask" then
      self:OnDisable()
      if db.enabled ~= false and not self.__puiPratPrompted then
        self.__puiPratPrompted = true
        _PUI_ShowPratChoicePopup(self)
      end
      return
    end
  end

  if not self.__puiChatConflictAddonHook then
    self.__puiChatConflictAddonHook = true
    self:RegisterEvent("ADDON_LOADED", function(_, event, addonName)
      if addonName ~= "Chattynator" and addonName ~= "Prat-3.0" then
        return
      end

      local dbp = self.db.profile
      _PUI_RefreshChatRuntimeState()

      if dbp.manualDisabled then
        return
      end

      local cdb = _PUI_GetChatConflictDB()

      if addonName == "Chattynator" then
        local choice = cdb.chattynator
        if choice == "chattynator" then
          dbp.manualDisabled = true
          dbp.enabled = false
          self:OnDisable()
          return
        end
        if dbp.enabled == false or choice ~= "ask" then
          return
        end
        if not self.__puiChattynatorPrompted then
          self.__puiChattynatorPrompted = true
          _PUI_ShowChattynatorChoicePopup(self)
        end
        return
      end

      if addonName == "Prat-3.0" then
        local choice = cdb.prat
        if choice == "prat" then
          dbp.manualDisabled = true
          dbp.enabled = false
          self:OnDisable()
          return
        end
        if dbp.enabled == false or choice ~= "ask" then
          return
        end
        if not self.__puiPratPrompted then
          self.__puiPratPrompted = true
          _PUI_ShowPratChoicePopup(self)
        end
        return
      end
    end)
  end

  -- If PleebUI Chat is disabled for any other reason, stop here.
  if db.enabled == false then
    self:OnDisable()
    return
  end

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
  self.__puiChatConflictAddonHook = nil
  self:StopChatHistory()
  self:StopChatTabs()
  self:StopChatFocusFading()
  self:SetUrlFiltersEnabled(false)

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

_PUI_IsChattynatorLoaded = P:Def("_PUI_IsChattynatorLoaded", _PUI_IsChattynatorLoaded)
_PUI_IsPratLoaded = P:Def("_PUI_IsPratLoaded", _PUI_IsPratLoaded)
_PUI_GetChatConflictDB = P:Def("_PUI_GetChatConflictDB", _PUI_GetChatConflictDB)
_PUI_ConfirmDisablePUIChatAndReload = P:Def("_PUI_ConfirmDisablePUIChatAndReload", _PUI_ConfirmDisablePUIChatAndReload)
_PUI_ConfirmDisablePUIChatAndReload_PrAt = P:Def("_PUI_ConfirmDisablePUIChatAndReload_PrAt", _PUI_ConfirmDisablePUIChatAndReload_PrAt)
_PUI_ShowChattynatorChoicePopup = P:Def("_PUI_ShowChattynatorChoicePopup", _PUI_ShowChattynatorChoicePopup)
_PUI_ShowPratChoicePopup = P:Def("_PUI_ShowPratChoicePopup", _PUI_ShowPratChoicePopup)
ChatLinks.OnInitialize = P:Def("ChatLinks.OnInitialize", ChatLinks.OnInitialize)
ForEachBlizzardChatFrame = P:Def("ForEachBlizzardChatFrame", ForEachBlizzardChatFrame)
_PUI_IsChatRuntimeEnabled = P:Def("_PUI_IsChatRuntimeEnabled", _PUI_IsChatRuntimeEnabled)
_PUI_RefreshChatRuntimeState = P:Def("_PUI_RefreshChatRuntimeState", _PUI_RefreshChatRuntimeState)
ChatLinks.RefreshTheme = P:Def("ChatLinks.RefreshTheme", ChatLinks.RefreshTheme)
ChatLinks.OnProfileChanged = P:Def("ChatLinks.OnProfileChanged", ChatLinks.OnProfileChanged)
ChatLinks.StartRuntime = P:Def("ChatLinks.StartRuntime", ChatLinks.StartRuntime)
ChatLinks.OnEnable = P:Def("ChatLinks.OnEnable", ChatLinks.OnEnable)
ChatLinks.OnDisable = P:Def("ChatLinks.OnDisable", ChatLinks.OnDisable)

Shared.ClampInt = ClampInt
Shared.ForEachBlizzardChatFrame = ForEachBlizzardChatFrame
Shared.IsTemporaryChatFrame = _PUI_IsTemporaryChatFrame
Shared.IsChatFrameOpen = _PUI_IsChatFrameOpen
Shared.IsChattynatorLoaded = _PUI_IsChattynatorLoaded
Shared.IsPratLoaded = _PUI_IsPratLoaded
Shared.GetChatConflictDB = _PUI_GetChatConflictDB
Shared.ShowChattynatorChoicePopup = _PUI_ShowChattynatorChoicePopup
Shared.ShowPratChoicePopup = _PUI_ShowPratChoicePopup
Shared.ChatFrameState = ChatFrameState
Shared.NativeVisuals = NativeVisuals
Shared.CanChangeChatLayout = CanChangeChatLayout
Shared.SaveNativeVisual = SaveNativeVisual
Shared.GetChatFrameState = GetChatFrameState
Shared.GetChatTabState = GetChatTabState
Shared.GetChatEditBoxState = GetChatEditBoxState
Shared.RefreshChatRuntimeState = _PUI_RefreshChatRuntimeState
