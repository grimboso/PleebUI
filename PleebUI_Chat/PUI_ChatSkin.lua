local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local P = ns.Pleebug:DropIn({})
local Shared = ns.ChatShared
local ClampInt = Shared.ClampInt
local ForEachBlizzardChatFrame = Shared.ForEachBlizzardChatFrame
local _PUI_IsTemporaryChatFrame = Shared.IsTemporaryChatFrame
local _PUI_IsChatFrameOpen = Shared.IsChatFrameOpen
local ChatFrameState = Shared.ChatFrameState
local NativeVisuals = Shared.NativeVisuals
local CanChangeChatLayout = Shared.CanChangeChatLayout
local SaveNativeVisual = Shared.SaveNativeVisual
local GetChatFrameState = Shared.GetChatFrameState
local GetChatTabState = Shared.GetChatTabState
local GetChatEditBoxState = Shared.GetChatEditBoxState
local ApplyPrimaryChatLayout = Shared.ApplyPrimaryChatLayout
local _PUI_ApplyTextureBackdrop = Shared.ApplyTextureBackdrop
local PositionAddonPointFromFrame = Shared.PositionAddonPointFromFrame
local RegisterPrimaryChatMover = Shared.RegisterPrimaryChatMover
local ChatLinks = ns.Modules.ChatLinks

local HideChatSideButtons

local function _PUI_GetTypographyFont(area)
  local fontPath = OptionsUtil.FetchFontPath(area.font, area.useGlobalFont)
  local outline = area.outline
  if outline == nil then
    outline = ns.Theme.GetGlobalUIOutline()
  end

  return fontPath, ns.Theme.NormalizeOutlineFlags(outline) or ""
end

local function _PUI_SkinTypographyFont(fontObject, area)
  local _, currentSize = fontObject:GetFont()
  if not canaccessvalue(currentSize) then
    return
  end

  if not currentSize or currentSize <= 0 then
    return
  end

  SaveNativeVisual(fontObject)
  local fontPath, outline = _PUI_GetTypographyFont(area)
  ns.Theme.SetRuntimeFont(fontObject, fontPath, currentSize, outline)
end

local function _PUI_ApplyTypographyToChatFrame(chatFrame)
  local typography = ChatLinks.db.profile.chatTypography

  _PUI_SkinTypographyFont(chatFrame, typography.message)

  if canaccessvalue(chatFrame.isDocked) and not chatFrame.isDocked and not _PUI_IsTemporaryChatFrame(chatFrame) then
    _PUI_SkinTypographyFont(_G[chatFrame:GetName() .. "Tab"].Text, typography.tab)
  end

  local editBox = chatFrame.editBox
  for _, fontString in ipairs({ editBox, editBox.header, editBox.headerSuffix, editBox.languageHeader, editBox.prompt }) do
    _PUI_SkinTypographyFont(fontString, typography.input)
  end
end

function ChatLinks:ApplyChatTypography()
  if self._puiRuntimeEnabled ~= true then return end
  if self:IsChatLockedDown() then
    self:QueueChatVisualRefresh()
    return
  end
  ForEachBlizzardChatFrame(_PUI_ApplyTypographyToChatFrame)
end

function ChatLinks:RefreshFonts()
  if self._puiRuntimeEnabled ~= true then
    return
  end

  self:QueueChatVisualRefresh()
end

-- Chat frame shell, tabs, side buttons and copy button wiring.

-- Skin the chat edit box (bottom input)
local function SkinChatEditBox(chatFrame)
  local name = chatFrame:GetName()
  local editBox = chatFrame.editBox
  local shell = GetChatFrameState(chatFrame).shell
  SaveNativeVisual(editBox, true)
  editBox:ClearAllPoints()
  editBox:SetPoint("TOPLEFT", shell, "BOTTOMLEFT", 0, 0)
  editBox:SetPoint("TOPRIGHT", shell, "BOTTOMRIGHT", 0, 0)
  editBox:SetHeight(30)

  local style = ChatLinks.db.profile.chatWindowStyle
  _PUI_ApplyTextureBackdrop(editBox, style.bg, style.border, style.borderSize)
  editBox._puiTextureBackdrop.top:Hide()

  local state = GetChatEditBoxState(editBox)
  if state.skinned then
    return
  end

  local Theme = ns.Theme

  -- Hide Blizzard textures
  for _, suffix in ipairs({ "EditBoxLeft", "EditBoxRight", "EditBoxMid" }) do
    local tex = _G[name .. suffix]
    SaveNativeVisual(tex)
    tex:SetAlpha(0)
  end

  for _, texture in ipairs({ editBox.focusLeft, editBox.focusRight, editBox.focusMid }) do
    SaveNativeVisual(texture)
    texture:SetAlpha(0)
  end

  for _, region in ipairs({ editBox:GetRegions() }) do
    if region:IsObjectType("FontString") then
      SaveNativeVisual(region)
      Theme.ApplyFont(region, "body", 12, "OUTLINE")
    end
  end

  state.skinned = true
end

local function SkinChatTab(chatFrame)
  local tab = _G[chatFrame:GetName() .. "Tab"]
  local state = GetChatTabState(tab)
  local Theme = ns.Theme
  local style = ChatLinks.db.profile.chatWindowStyle
  _PUI_ApplyTextureBackdrop(tab, style.bg, style.border, style.borderSize)
  local fill = tab._puiTextureBackdrop.fill
  ChatLinks:PositionChatTabArtwork(tab, fill)

  if not state.skinned then
    for _, key in ipairs({ "Left", "Middle", "Right", "ActiveLeft", "ActiveRight", "HighlightLeft", "HighlightRight" }) do
      local texture = tab[key]
      SaveNativeVisual(texture)
      texture:SetTexture(nil)
    end
    SaveNativeVisual(tab.ActiveMiddle, true)
    SaveNativeVisual(tab.HighlightMiddle, true)
    SaveNativeVisual(tab.glow, true)
    tab.ActiveMiddle:SetTexture("Interface\\Buttons\\WHITE8x8")
    tab.ActiveMiddle:SetAllPoints(fill)
    tab.HighlightMiddle:SetTexture("Interface\\Buttons\\WHITE8x8")
    tab.HighlightMiddle:SetAllPoints(fill)
    tab.glow:SetTexture("Interface\\Buttons\\WHITE8x8")
    tab.glow:ClearAllPoints()
    tab.glow:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 4, 1)
    tab.glow:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -4, 1)
    tab.glow:SetHeight(2)
    state.skinned = true
  end
  local colors = Theme.GetColors()
  local accent = colors.accent
  tab.ActiveMiddle:SetVertexColor(accent[1], accent[2], accent[3], 0.32)
  tab.HighlightMiddle:SetVertexColor(accent[1], accent[2], accent[3], 0.18)

  local text = tab.Text
  local icon = tab.conversationIcon
  local labelOffset = (_PUI_IsTemporaryChatFrame(chatFrame) and icon) and 9 or 0
  -- Reserve half the icon-and-gap width so the whole label stays centered.
  SaveNativeVisual(text, true)
  text:ClearAllPoints()
  text:SetPoint("CENTER", fill, "CENTER", labelOffset, -1)
  text:SetJustifyH("CENTER")
  text:SetJustifyV("MIDDLE")
  if icon then
    SaveNativeVisual(icon, true)
    icon:SetSize(16, 16)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", text, "LEFT", -2, 0)
  end
  local fontPath, outline = _PUI_GetTypographyFont(ChatLinks.db.profile.chatTypography.tab)
  ns.Theme.SetRuntimeFont(text, fontPath, 12, outline)
  text:SetWordWrap(false)
  if _PUI_IsTemporaryChatFrame(chatFrame) and canaccessvalue(chatFrame.chatType) then
    local info = ChatTypeInfo[chatFrame.chatType]
    if info then
      text:SetTextColor(info.r, info.g, info.b, 1)
      tab.glow:SetVertexColor(info.r, info.g, info.b, 1)
    end
  else
    text:SetTextColor(1, 1, 1, 1)
  end
  ChatLinks:AttachChatTabVisuals(chatFrame)
end

local function SkinChatFrame(chatFrame)
  local state = GetChatFrameState(chatFrame)
  local name = chatFrame:GetName()

  if not state.skinned then
    chatFrame:SetClampRectInsets(0, 0, 0, 0)
    chatFrame:SetClampedToScreen(false)
    for _, region in ipairs({ chatFrame:GetRegions() }) do
      if region:IsObjectType("Texture") then SaveNativeVisual(region); region:Hide() end
    end
    local shell = CreateFrame("Frame", nil, chatFrame)
    shell:EnableMouse(false)
    local level = chatFrame:GetFrameLevel()
    if canaccessvalue(level) then shell:SetFrameLevel(math.max(0, level - 1)) end
    shell:SetIgnoreParentAlpha(true)
    shell:SetPoint("TOPLEFT", chatFrame, "TOPLEFT", -2, 3)
    shell:SetPoint("BOTTOMRIGHT", chatFrame, "BOTTOMRIGHT", 23, -6)
    state.shell = shell
    state.skinned = true
  end

  for _, suffix in pairs(CHAT_FRAME_TEXTURES) do
    local texture = _G[name .. suffix]
    SaveNativeVisual(texture)
    texture:Hide()
  end
  local style = ChatLinks.db.profile.chatWindowStyle
  _PUI_ApplyTextureBackdrop(state.shell, style.bg, style.border, style.borderSize)
  state.shell:Show()
  SkinChatEditBox(chatFrame)
  SkinChatTab(chatFrame)

  if not state.wheelHooked then
    state.wheelHooked = true
    chatFrame:HookScript("OnMouseWheel", function(_, delta)
      if ChatLinks._puiRuntimeEnabled ~= true then return end
      local lines = ClampInt(ChatLinks.db.profile.chatTweaks.scrollMessages, 1, 12)
      for _ = 2, lines do
        if delta > 0 then chatFrame:ScrollUp() else chatFrame:ScrollDown() end
      end
    end)
  end
end

HideChatSideButtons = function()
  local sideButtons = {
    "ChatFrameChannelButton",
    "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton",
    "ChatFrameMenuButton",
    "QuickJoinToastButton",
    "TextToSpeechButton",
    "TextToSpeechButtonFrame",
  }

  for _, name in ipairs(sideButtons) do
    local button = _G[name]
    SaveNativeVisual(button)
    NativeVisuals[button].opacityReset = true
    button:Hide()
    button:SetAlpha(0)
    button:EnableMouse(false)
  end
end

local function _PUI_ClickBlizzardChatTool(buttonName)
  local button = _G[buttonName]
  if not CanChangeChatLayout(button) then
    Addon:Print("That Blizzard chat tool is blocked in combat.")
    return
  end

  button:Click("LeftButton")
end

local function EnsureChatToolsButton(chatFrame)
  local state = GetChatFrameState(chatFrame)
  local button = state.toolsButton
  if button then
    PositionAddonPointFromFrame(button, chatFrame, "TOPRIGHT", -27, -3)
    local colors = ns.Theme.GetColors()
    _PUI_ApplyTextureBackdrop(button._puiPanel, colors.background, colors.border, ns.Theme.GetEdgeSize())
    return button
  end

  button = CreateFrame("Button", nil, chatFrame, "UIPanelButtonTemplate")
  button:SetSize(20, 20)
  PositionAddonPointFromFrame(button, chatFrame, "TOPRIGHT", -27, -3)
  button:SetText("...")
  ns.Theme.WidgetSkins.UIButton(button)

  local panel = CreateFrame("Frame", nil, button, "BackdropTemplate")
  panel:SetSize(166, 132)
  panel:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 4)
  panel:SetFrameStrata("DIALOG")
  panel:EnableMouse(true)

  local colors = ns.Theme.GetColors()
  _PUI_ApplyTextureBackdrop(panel, colors.background, colors.border, ns.Theme.GetEdgeSize())

  local entries = {
    { "Voice channels", "ChatFrameChannelButton" },
    { "Text to speech", "TextToSpeechButton" },
    { "Quick Join", "QuickJoinToastButton" },
    { "Mute microphone", "ChatFrameToggleVoiceMuteButton" },
    { "Deafen voice", "ChatFrameToggleVoiceDeafenButton" },
  }

  for index, entry in ipairs(entries) do
    local buttonName = entry[2]
    local tool = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    tool:SetPoint("TOPLEFT", 6, -6 - ((index - 1) * 24))
    tool:SetPoint("TOPRIGHT", -6, -6 - ((index - 1) * 24))
    tool:SetHeight(22)
    tool:SetText(entry[1])
    tool:SetScript("OnClick", function()
      panel:Hide()
      _PUI_ClickBlizzardChatTool(buttonName)
    end)
    ns.Theme.WidgetSkins.UIButton(tool)
  end

  button:SetScript("OnClick", function()
    panel:SetShown(not panel:IsShown())
  end)
  panel:Hide()

  button._puiPanel = panel
  state.toolsButton = button
  return button
end

local function CreateCopyButton(chatFrame)
  local state = GetChatFrameState(chatFrame)
  if state.copyButton then
    PositionAddonPointFromFrame(state.copyButton, chatFrame, "TOPRIGHT", -4, -4)
    return state.copyButton
  end

  local btn = CreateFrame("Button", nil, chatFrame)
  btn:SetSize(18, 18)
  PositionAddonPointFromFrame(btn, chatFrame, "TOPRIGHT", -4, -4)

  -- Simple texture so we see it; you can replace this with a custom icon later
  local tex = btn:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
  btn:SetNormalTexture(tex)

  btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")

  btn:SetScript("OnClick", function()
    ChatLinks:OpenCopyWindow(chatFrame)
  end)

  -- Always visible so it is obvious
  btn:Show()

  state.copyButton = btn
  return btn
end

local function HideChatFrameVisuals(chatFrame)
  local state = ChatFrameState[chatFrame]
  if state then
    for _, key in ipairs({"shell", "copyButton", "toolsButton"}) do
      local visual = state[key]
      if visual then
        visual:Hide()
      end
    end
    if state.toolsButton then
      state.toolsButton._puiPanel:Hide()
    end
  end
end

function ChatLinks:RefreshChatFrameVisuals(chatFrame, refreshStyle)
  if self._puiRuntimeEnabled ~= true then
    return
  end

  local state = ChatFrameState[chatFrame]
  if not _PUI_IsChatFrameOpen(chatFrame) then
    if state then
      if state.open then
        HideChatFrameVisuals(chatFrame)
      end
      state.open = nil
    end
    return
  end

  state = state or GetChatFrameState(chatFrame)
  if state.open and refreshStyle ~= true then
    return
  end

  self:ApplyChatWindowFading(chatFrame)
  self:ApplyChatHistoryCapacity(chatFrame)

  SkinChatFrame(chatFrame)
  _PUI_ApplyTypographyToChatFrame(chatFrame)

  local copyButton = state.copyButton
  local enableCopyFrame = self.db.profile.enableCopyFrame == true
  if enableCopyFrame and not _PUI_IsTemporaryChatFrame(chatFrame) then
    if not copyButton then
      copyButton = CreateCopyButton(chatFrame)
      copyButton:SetAlpha(0.35)
    end
  end
  if copyButton then
    copyButton:SetShown(enableCopyFrame)
  end

  self:AttachChatFocusFading(chatFrame, state)

  state.open = true

  if not state.visibilityHooked then
    state.visibilityHooked = true
    chatFrame:HookScript("OnShow", function()
      if ChatLinks._puiRuntimeEnabled == true and not state.open then
        -- Blizzard can show a whisper window while copying private history into it.
        ChatLinks:QueueChatFrameDiscovery()
      end
    end)
  end
end

function ChatLinks:RefreshChatTabs()
  if self._puiRuntimeEnabled ~= true then
    return
  end
  if self:IsChatLockedDown() then
    self:QueueChatVisualRefresh()
    return
  end
  ForEachBlizzardChatFrame(function(chatFrame)
    local state = ChatFrameState[chatFrame]
    if state and state.skinned and _PUI_IsChatFrameOpen(chatFrame) then
      SkinChatTab(chatFrame)
      self:AttachChatFocusFading(chatFrame, state)
    end
  end)
  self:RefreshChatDockFocusFading()
end

local function ApplyChatDockLayout()
  if not ChatLinks:IsChatLayoutReady() then
    return
  end

  local dock = GeneralDockManager
  local primary = dock.primary
  if not canaccessvalue(primary) or not primary then
    return
  end

  SaveNativeVisual(dock, true)

  dock:ClearAllPoints()
  dock:SetPoint("BOTTOMLEFT", primary, "TOPLEFT", 0, 3)
  dock:SetPoint("BOTTOMRIGHT", primary, "TOPRIGHT", 0, 3)
end

function ChatLinks:DiscoverChatFrames()
  if self._puiRuntimeEnabled ~= true then
    return
  end

  ForEachBlizzardChatFrame(function(chatFrame)
    local state = ChatFrameState[chatFrame]
    local open = _PUI_IsChatFrameOpen(chatFrame)

    if open then
      if not state or not state.open then
        self:RefreshChatFrameVisuals(chatFrame)
      end
    elseif state and state.open then
      self:RefreshChatFrameVisuals(chatFrame)
    end
  end)
end

function ChatLinks:RefreshChatFrames()
  if self._puiRuntimeEnabled ~= true then
    return
  end
  if self:IsChatLockedDown() then
    self:QueueChatVisualRefresh()
    return
  end

  ForEachBlizzardChatFrame(function(chatFrame)
    self:RefreshChatFrameVisuals(chatFrame, true)
  end)

  if Shared.PrimaryChatMoverPending then RegisterPrimaryChatMover() end
  ApplyChatDockLayout()
  ApplyPrimaryChatLayout()

  local primaryChat = _G.ChatFrame1
  local primaryState = GetChatFrameState(primaryChat)
  local toolsButton = primaryState.toolsButton
  if self.db.profile.enableChatTools == true then
    toolsButton = toolsButton or EnsureChatToolsButton(primaryChat)
  end
  if toolsButton then
    toolsButton:SetShown(self.db.profile.enableChatTools == true)
    if self.db.profile.enableChatTools ~= true then
      toolsButton._puiPanel:Hide()
    end
  end

  if primaryState.skinned then
    self:AttachChatFocusFading(primaryChat, primaryState)
  end

  self:RefreshChatDockFocusFading()
  HideChatSideButtons()
end
_PUI_GetTypographyFont = P:Def("_PUI_GetTypographyFont", _PUI_GetTypographyFont)
_PUI_SkinTypographyFont = P:Def("_PUI_SkinTypographyFont", _PUI_SkinTypographyFont)
_PUI_ApplyTypographyToChatFrame = P:Def("_PUI_ApplyTypographyToChatFrame", _PUI_ApplyTypographyToChatFrame)
ChatLinks.ApplyChatTypography = P:Def("ChatLinks.ApplyChatTypography", ChatLinks.ApplyChatTypography)
ChatLinks.RefreshFonts = P:Def("ChatLinks.RefreshFonts", ChatLinks.RefreshFonts)
SkinChatEditBox = P:Def("SkinChatEditBox", SkinChatEditBox)
SkinChatTab = P:Def("SkinChatTab", SkinChatTab)
SkinChatFrame = P:Def("SkinChatFrame", SkinChatFrame)
HideChatSideButtons = P:Def("HideChatSideButtons", HideChatSideButtons)
_PUI_ClickBlizzardChatTool = P:Def("_PUI_ClickBlizzardChatTool", _PUI_ClickBlizzardChatTool)
EnsureChatToolsButton = P:Def("EnsureChatToolsButton", EnsureChatToolsButton)
CreateCopyButton = P:Def("CreateCopyButton", CreateCopyButton)
ChatLinks.RefreshChatFrameVisuals = P:Def("ChatLinks.RefreshChatFrameVisuals", ChatLinks.RefreshChatFrameVisuals)
ChatLinks.RefreshChatTabs = P:Def("ChatLinks.RefreshChatTabs", ChatLinks.RefreshChatTabs)
ApplyChatDockLayout = P:Def("ApplyChatDockLayout", ApplyChatDockLayout)
ChatLinks.DiscoverChatFrames = P:Def("ChatLinks.DiscoverChatFrames", ChatLinks.DiscoverChatFrames)
ChatLinks.RefreshChatFrames = P:Def("ChatLinks.RefreshChatFrames", ChatLinks.RefreshChatFrames)

Shared.HideChatFrameVisuals = HideChatFrameVisuals
