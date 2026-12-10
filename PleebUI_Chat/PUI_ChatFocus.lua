local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local ChatLinks = ns.Modules.ChatLinks
local FocusFade = {}
local P = ns.Pleebug:DropIn(FocusFade, { name = "Modules.Chat.Focus" })
local Driver = CreateFrame("Frame")
Driver:Hide()
local MessageEvents = CreateFrame("Frame")
local PlayerMessageEvents = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL",
  "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER",
  "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
  "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
}
local Windows = {}
local PendingPanels = {}
local Widgets = {}
local Inputs = {}
local Panels = {}
local Animating = {}
local Enabled = false
local Editing = false
local DockPanel
local RefreshTimer
local RefreshPanel

local function CancelPanelTimer(panel)
  if panel.timer then panel.timer:Cancel(); panel.timer = nil end
end

local function ApplyPanelAlpha(panel)
  for owner in pairs(panel.windows) do
    for region, opacity in pairs(owner.regions) do region:SetAlpha(panel.alpha * opacity) end
  end
end

local function AnimatePanels(_, elapsed)
  for panel in pairs(Animating) do
    panel.elapsed = math.min(panel.duration, panel.elapsed + elapsed)
    panel.alpha = panel.startAlpha + (panel.targetAlpha - panel.startAlpha) * (panel.elapsed / panel.duration)
    ApplyPanelAlpha(panel)
    if panel.elapsed == panel.duration then Animating[panel] = nil end
  end
  if not next(Animating) then Driver:SetScript("OnUpdate", nil) end
end

local function FadePanel(panel, alpha, duration)
  if panel.targetAlpha == alpha and (not Animating[panel] or panel.duration == duration) then return end
  panel.startAlpha, panel.targetAlpha, panel.duration, panel.elapsed = panel.alpha, alpha, duration, 0
  if duration == 0 or panel.alpha == alpha then
    Animating[panel] = nil
    panel.alpha = alpha
    ApplyPanelAlpha(panel)
    if not next(Animating) then Driver:SetScript("OnUpdate", nil) end
    return
  end
  Animating[panel] = true
  Driver:SetScript("OnUpdate", AnimatePanels)
end

local function PanelHasVisibleWindow(panel)
  for owner in pairs(panel.windows) do
    if owner.visible then return true end
  end
  return false
end

local function GetPanelState(panel)
  local visible = false
  for owner in pairs(panel.windows) do
    if owner.visible then
      visible = true
      if owner.inputFocused or owner.dragging then return true, true end
      for _, hovered in pairs(owner.widgets) do
        if hovered then return true, true end
      end
    end
  end
  return visible, false
end

RefreshPanel = function(panel)
  if not Enabled then return end
  local fade = ChatLinks.db.profile.chatFade
  local visible, focused = GetPanelState(panel)
  if not visible or Editing or not fade.fadeWindow then
    CancelPanelTimer(panel)
    panel.idle = false
    FadePanel(panel, 1, 0)
  elseif focused then
    CancelPanelTimer(panel)
    panel.idle = false
    FadePanel(panel, fade.windowFadeInAlpha, fade.windowFadeInDuration)
  elseif panel.idle then
    FadePanel(panel, fade.windowFadeOutAlpha, fade.windowFadeOutDuration)
  else
    FadePanel(panel, fade.windowFadeInAlpha, fade.windowFadeInDuration)
    if not panel.timer then
      panel.timer = C_Timer.NewTimer(fade.windowDelay, function()
        panel.timer = nil
        if not Enabled or Editing then return end
        local visible, focused = GetPanelState(panel)
        if visible and not focused then
          panel.idle = true
          RefreshPanel(panel)
        end
      end)
    end
  end
  local peek = visible and panel.idle and fade.windowFadeOutAlpha < fade.windowFadeInAlpha
  for owner in pairs(panel.windows) do
    local show = peek and owner.visible
    if owner.hover and owner.peekShown ~= show then
      owner.peekShown = show
      owner.hover:SetShown(show)
    end
  end
end

local function QueuePanelRefresh(panel, message)
  if message and (PendingPanels[panel] == true or (not panel.idle
    and GetTime() - panel.lastMessageWake < math.min(1, ChatLinks.db.profile.chatFade.windowDelay))) then
    return
  end
  PendingPanels[panel] = PendingPanels[panel] == true or message
  if RefreshTimer then return end

  RefreshTimer = C_Timer.NewTimer(0, function()
    RefreshTimer = nil
    local now = GetTime()
    for pending, wake in pairs(PendingPanels) do
      PendingPanels[pending] = nil
      if wake and PanelHasVisibleWindow(pending) then
        pending.lastMessageWake = now
        CancelPanelTimer(pending)
        pending.idle = false
      end
      if pending.applyAlpha then
        pending.applyAlpha = nil
        ApplyPanelAlpha(pending)
      end
      RefreshPanel(pending)
    end
  end)
end

MessageEvents:SetScript("OnEvent", function()
  if Editing then return end
  -- Standalone events wake chat without hooking Blizzard's message copy path or reading the payload.
  for panel in pairs(Panels) do
    if PanelHasVisibleWindow(panel) then QueuePanelRefresh(panel, true) end
  end
end)

local function CreatePanel()
  local panel = { windows = {}, alpha = 1, targetAlpha = 1, idle = false, lastMessageWake = -math.huge }
  Panels[panel] = true
  return panel
end

local function WidgetEnter(widget)
  if not Enabled then return end
  local owner = Widgets[widget]
  owner.widgets[widget] = true
  if owner.panel then QueuePanelRefresh(owner.panel, false) end
end

local function WidgetLeave(widget)
  if not Enabled then return end
  local owner = Widgets[widget]
  owner.widgets[widget] = false
  if owner.dragging == widget then owner.dragging = nil end
  if owner.panel then QueuePanelRefresh(owner.panel, false) end
end

local function AttachFocusWidget(owner, widget)
  if not canaccessvalue(widget) or not widget then return end
  if not Widgets[widget] then
    Widgets[widget] = owner
    widget:HookScript("OnEnter", WidgetEnter)
    widget:HookScript("OnLeave", WidgetLeave)
    widget:HookScript("OnHide", WidgetLeave)
  end
  local hovered = widget:IsMouseMotionFocus()
  if canaccessvalue(hovered) then owner.widgets[widget] = hovered end
end

local function DragStarted(widget)
  if not Enabled then return end
  local owner = Widgets[widget]
  owner.dragging = widget
  if owner.panel then QueuePanelRefresh(owner.panel, false) end
end

local function DragStopped(widget)
  if not Enabled then return end
  local owner = Widgets[widget]
  if owner.dragging == widget then owner.dragging = nil end
  if owner.panel then QueuePanelRefresh(owner.panel, false) end
end

local function InputFocusChanged(_, editBox, focused)
  if not Enabled or not canaccessvalue(editBox) then return end
  local owner = Inputs[editBox]
  if not owner then return end
  owner.inputFocused = focused
  if owner.panel then QueuePanelRefresh(owner.panel, false) end
end

local function InputFocusGained(self, editBox)
  InputFocusChanged(self, editBox, true)
end

local function InputFocusLost(self, editBox)
  InputFocusChanged(self, editBox, false)
end

local function TrackChatRegion(owner, region)
  if canaccessvalue(region) and region then owner.regions[region] = 1 end
end

function ChatLinks:AttachChatFocusFading(frame, state)
  if not Enabled then return end
  local temporary = frame.isTemporary
  -- Temporary whisper frames are reused by Blizzard while it copies private chat history.
  if not canaccessvalue(temporary) or temporary then return end
  local docked, name = frame.isDocked, frame:GetName()
  if not canaccessallvalues(docked, name) then return end
  local tab = _G[name .. "Tab"]
  if not canaccessvalue(tab) or not tab then return end
  local owner = Windows[frame]
  if not owner then
    owner = { widgets = {}, regions = {}, inputFocused = false, visible = false }
    Windows[frame] = owner
    frame:HookScript("OnShow", function()
      if not Enabled then return end
      owner.visible = true
      if owner.panel then QueuePanelRefresh(owner.panel, false) end
    end)
    frame:HookScript("OnHide", function()
      owner.visible, owner.inputFocused, owner.dragging = false, false, nil
      wipe(owner.widgets)
      if Enabled and owner.panel then QueuePanelRefresh(owner.panel, false) end
    end)
  end
  if not owner.hover then
    local hover = CreateFrame("Frame", nil, UIParent)
    hover:Hide()
    hover:SetFrameStrata("BACKGROUND")
    hover:SetMouseClickEnabled(false)
    hover:SetMouseMotionEnabled(true)
    hover:SetPropagateMouseMotion(true)
    hover:SetPoint("TOPLEFT", state.shell, "TOPLEFT")
    hover:SetPoint("BOTTOMRIGHT", state.shell, "BOTTOMRIGHT")
    hover:SetScript("OnEnter", function()
      local panel = owner.panel
      if not Enabled or not owner.visible or not panel or not panel.idle then return end
      panel.idle = false
      QueuePanelRefresh(panel, false)
    end)
    owner.hover = hover
    owner.peekShown = false
  end
  local panel
  if docked then
    DockPanel = DockPanel or CreatePanel()
    panel = DockPanel
  else
    owner.undockedPanel = owner.undockedPanel or CreatePanel()
    panel = owner.undockedPanel
  end
  local previous = owner.panel
  if previous ~= panel then
    if previous then previous.windows[owner] = nil end
    owner.panel = panel
    panel.windows[owner] = true
    if previous then QueuePanelRefresh(previous, false) end
  end

  -- Fade rendering children; never set native frame/tab/dock alpha or parents.
  TrackChatRegion(owner, frame.FontStringContainer)
  owner.regions[state.shell] = 1
  TrackChatRegion(owner, tab.Text)
  TrackChatRegion(owner, tab.conversationIcon)
  for _, region in pairs(tab._puiTextureBackdrop) do owner.regions[region] = 1 end
  TrackChatRegion(owner, tab.ActiveMiddle)
  TrackChatRegion(owner, tab.HighlightMiddle)
  if state.copyButton then owner.regions[state.copyButton] = 0.35 end
  if state.toolsButton then owner.regions[state.toolsButton] = 1 end
  if not owner.dragHooks then
    owner.dragHooks = true
    tab:HookScript("OnDragStart", DragStarted)
    tab:HookScript("OnDragStop", DragStopped)
  end
  local shown = frame:IsVisible()
  if canaccessvalue(shown) then owner.visible = shown end
  local input = frame.editBox
  if canaccessvalue(input) and input then
    Inputs[input] = owner
    local focused = input:HasFocus()
    if canaccessvalue(focused) then owner.inputFocused = focused end
  end
  AttachFocusWidget(owner, frame)
  AttachFocusWidget(owner, tab)
  AttachFocusWidget(owner, state.copyButton)
  AttachFocusWidget(owner, state.toolsButton)
  if state.toolsButton then AttachFocusWidget(owner, state.toolsButton._puiPanel) end
  panel.applyAlpha = true
  QueuePanelRefresh(panel, false)
end

function ChatLinks:RefreshChatDockFocusFading()
  if not Enabled or not DockPanel then return end
  local primary = GeneralDockManager.primary
  if not canaccessvalue(primary) then return end
  local owner = Windows[primary]
  if not owner then return end
  AttachFocusWidget(owner, GeneralDockManager.overflowButton)
  AttachFocusWidget(owner, GeneralDockManager.overflowButton.list)
  local handle = self._primaryChatResizeHandle
  if handle then
    AttachFocusWidget(owner, handle)
    if not owner.resizeHooks then
      owner.resizeHooks = true
      handle:HookScript("OnDragStart", DragStarted)
      handle:HookScript("OnDragStop", DragStopped)
    end
  end
end

function ChatLinks:UpdateChatFocusFading(editing)
  if self._puiRuntimeEnabled ~= true then return end
  if not self.db.profile.chatFade.fadeWindow then self:StopChatFocusFading(); return end
  if not Enabled then
    self:StartChatFocusFading()
    self:RefreshChatFrames()
  end
  Editing = editing == true
  for panel in pairs(Panels) do CancelPanelTimer(panel); RefreshPanel(panel) end
end

function ChatLinks:StartChatFocusFading()
  if not self.db.profile.chatFade.fadeWindow then self:StopChatFocusFading(); return end
  if Enabled then return end
  Enabled = true
  Driver:Show()
  Editing = ns.Flags.IsEditing == true
  EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", InputFocusGained, FocusFade)
  EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusLost", InputFocusLost, FocusFade)
  EventRegistry:RegisterCallback("ChatFrame.OnEditBoxHide", InputFocusLost, FocusFade)
  for _, event in ipairs(PlayerMessageEvents) do MessageEvents:RegisterEvent(event) end
end

function ChatLinks:StopChatFocusFading()
  if not Enabled then return end
  Enabled = false
  EventRegistry:UnregisterCallback("ChatFrame.OnEditBoxFocusGained", FocusFade)
  EventRegistry:UnregisterCallback("ChatFrame.OnEditBoxFocusLost", FocusFade)
  EventRegistry:UnregisterCallback("ChatFrame.OnEditBoxHide", FocusFade)
  MessageEvents:UnregisterAllEvents()
  wipe(PendingPanels)
  wipe(Inputs)
  if RefreshTimer then RefreshTimer:Cancel(); RefreshTimer = nil end
  Driver:SetScript("OnUpdate", nil)
  Driver:Hide()
  wipe(Animating)
  for panel in pairs(Panels) do
    CancelPanelTimer(panel)
    panel.applyAlpha = nil
    panel.alpha, panel.targetAlpha, panel.idle, panel.lastMessageWake = 1, 1, false, -math.huge
    ApplyPanelAlpha(panel)
    wipe(panel.windows)
  end
  for _, owner in pairs(Windows) do
    if owner.hover then owner.hover:Hide() end
    owner.peekShown = false
    wipe(owner.widgets)
    owner.inputFocused, owner.dragging, owner.panel = false, nil, nil
  end
end

AnimatePanels = P:Def("AnimatePanels", AnimatePanels)
RefreshPanel = P:Def("RefreshPanel", RefreshPanel)
