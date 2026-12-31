local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local FrameUtil = ns.FrameUtil
local Round = ns.Pixel.Round
local P = ns.Pleebug:DropIn({})
local Shared = ns.ChatShared
local ClampInt = Shared.ClampInt
local ChatLinks = ns.Modules.ChatLinks

local PrimaryChatResizeHost = CreateFrame("Button", "PleebUI_PrimaryChatResizeHandle", UIParent)
PrimaryChatResizeHost:Hide()

local ApplyPrimaryChatLayout

local PRIMARY_CHAT_MOVER_LEFT_INSET = 5
local PRIMARY_CHAT_MOVER_RIGHT_INSET = 23
local PRIMARY_CHAT_MOVER_TOP_INSET = 27
local PRIMARY_CHAT_MOVER_BOTTOM_INSET = 34
local PRIMARY_CHAT_RESIZE_IDLE_ALPHA = 0.18
local WIDTH_FIELD = { name = "Width", min = 220, max = 1000, step = 5 }
local HEIGHT_FIELD = { name = "Height", min = 100, max = 700, step = 5 }

local BindPrimaryChatFrame

local function PositionAddonPointFromFrame(visual, target, point, xOffset, yOffset)
  visual:ClearAllPoints()
  visual:SetPoint(point, target, point, xOffset, yOffset)
end

local function EnsurePrimaryChatHolder()
  local holder = ChatLinks._primaryChatHolder
  if holder then
    return holder
  end

  holder = CreateFrame("Frame", "PleebUI_PrimaryChatHolder", UIParent)
  holder:SetSize(Round(430), Round(180))
  holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Round(32), Round(32))
  holder:SetClampRectInsets(0, 0, 0, 0)
  holder:SetClampedToScreen(false)
  holder:SetMovable(true)
  holder:EnableMouse(false)
  ChatLinks._primaryChatHolder = holder
  return holder
end

local function ApplyPrimaryChatHolderLayout(db)
  local cfg = db.chatFrame1
  local holder = EnsurePrimaryChatHolder()

  if ChatLinks:IsChatLockedDown() then
    ChatLinks:QueueChatVisualRefresh()
    return
  end

  local point      = cfg.point
  local relName    = cfg.relativeTo
  local relFrame   = _G[relName] or UIParent
  local relPoint   = cfg.relativePoint
  local x          = Round(cfg.x)
  local y          = Round(cfg.y)

  -- Normalize the removed DataBar anchor without reading its runtime geometry.
  if relName == "PleebUI_DataBar" then
    relName = "UIParent"
    relFrame = UIParent
    relPoint = point
    cfg.relativeTo = relName
    cfg.relativePoint = relPoint
  end

  holder:ClearAllPoints()
  holder:SetPoint(point, relFrame, relPoint, x, y)
  holder:SetSize(Round(cfg.width), Round(cfg.height))
  BindPrimaryChatFrame(holder, _G.ChatFrame1)
end

BindPrimaryChatFrame = function(holder, chatFrame)
  if ChatLinks._puiRuntimeEnabled ~= true or not ChatLinks:IsChatLayoutReady() then
    return
  end

  chatFrame:ClearAllPoints()
  chatFrame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
  chatFrame:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
  chatFrame:SetClampRectInsets(0, 0, 0, 0)
  chatFrame:SetClampedToScreen(false)
end

-- This is the only lifecycle path that writes Blizzard chat-frame anchors.
ApplyPrimaryChatLayout = function()
  if ChatLinks._puiRuntimeEnabled ~= true then
    return
  end

  ApplyPrimaryChatHolderLayout(ChatLinks.db.profile)
end

local function GetPrimaryChatMoverInsets()
  return
    PRIMARY_CHAT_MOVER_LEFT_INSET,
    PRIMARY_CHAT_MOVER_RIGHT_INSET,
    PRIMARY_CHAT_MOVER_TOP_INSET,
    PRIMARY_CHAT_MOVER_BOTTOM_INSET
end

local function SavePrimaryChatLayout(holder)
  local cfg = ChatLinks.db.profile.chatFrame1

  local point, relativeTo, relativePoint, x, y = holder:GetPoint(1)
  local width, height = holder:GetSize()
  if not canaccessallvalues(point, relativeTo, relativePoint, x, y, width, height) then return end
  local relativeName = relativeTo and relativeTo:GetName()
  if not canaccessvalue(relativeName) then return end

  cfg.point = point
  cfg.relativeTo = relativeName or "UIParent"
  cfg.relativePoint = relativePoint
  cfg.x = Round(x)
  cfg.y = Round(y)
  cfg.width = ClampInt(width, WIDTH_FIELD.min, WIDTH_FIELD.max)
  cfg.height = ClampInt(height, HEIGHT_FIELD.min, HEIGHT_FIELD.max)
end

local function StopPrimaryChatResize()
  local handle = ChatLinks._primaryChatResizeHandle
  if not handle or not handle._resizeState then
    return
  end

  handle._resizeState = nil
  handle:SetScript("OnUpdate", nil)
  handle:SetAlpha(PRIMARY_CHAT_RESIZE_IDLE_ALPHA)
  if ChatLinks:IsChatLockedDown() then
    ChatLinks:QueueChatVisualRefresh()
    return
  end

  SavePrimaryChatLayout(ChatLinks._primaryChatHolder)
  ApplyPrimaryChatHolderLayout(ChatLinks.db.profile)
  ChatLinks:ApplyChatWindowStyle()
end

local function UpdatePrimaryChatResize(handle)
  local state = handle._resizeState
  if ChatLinks:IsChatLockedDown() then
    StopPrimaryChatResize()
    return
  end

  local cursorX, cursorY = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  cursorX = cursorX / scale
  cursorY = cursorY / scale

  local width = Round(ClampInt(state.width + cursorX - state.cursorX, WIDTH_FIELD.min, WIDTH_FIELD.max))
  local height = Round(ClampInt(state.height - cursorY + state.cursorY, HEIGHT_FIELD.min, HEIGHT_FIELD.max))

  state.holder:ClearAllPoints()
  state.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", Round(state.left), Round(state.top))
  state.holder:SetSize(width, height)
end

local function StartPrimaryChatResize(handle)
  if ChatLinks._puiRuntimeEnabled ~= true or ChatLinks:IsChatLockedDown() then
    return
  end

  local holder = ChatLinks._primaryChatHolder
  local left = holder:GetLeft()
  local top = holder:GetTop()
  if not canaccessallvalues(left, top) or not left or not top then
    return
  end
  local width, height = holder:GetSize()
  if not canaccessallvalues(width, height) then return end

  local cursorX, cursorY = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()

  handle._resizeState = {
    holder = holder,
    cursorX = cursorX / scale,
    cursorY = cursorY / scale,
    left = Round(left),
    top = Round(top),
    width = width,
    height = height,
  }
  handle:SetScript("OnUpdate", UpdatePrimaryChatResize)
end

local function EnsurePrimaryChatResizeHandle(holder)
  local handle = ChatLinks._primaryChatResizeHandle
  if handle then
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -2, 2)
    return handle
  end

  handle = PrimaryChatResizeHost
  ChatLinks._primaryChatResizeHandle = handle

  handle:SetSize(22, 22)
  handle:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -2, 2)
  handle:SetFrameStrata("TOOLTIP")
  handle:SetFrameLevel(1000)
  handle:RegisterForDrag("LeftButton")
  handle:EnableMouse(true)

  local texture = handle:CreateTexture(nil, "ARTWORK")
  texture:SetAllPoints(handle)
  texture:SetAtlas("damagemeters-scalehandle")

  local highlight = handle:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints(handle)
  highlight:SetAtlas("damagemeters-scalehandle-hover")

  handle:SetAlpha(PRIMARY_CHAT_RESIZE_IDLE_ALPHA)
  handle:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText("Resize chat")
    GameTooltip:AddLine("Drag to change the chat width and height.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  handle:SetScript("OnLeave", function(self)
    if not self._resizeState then
      self:SetAlpha(PRIMARY_CHAT_RESIZE_IDLE_ALPHA)
    end
    GameTooltip:Hide()
  end)
  handle:SetScript("OnDragStart", StartPrimaryChatResize)
  handle:SetScript("OnDragStop", StopPrimaryChatResize)
  handle:SetScript("OnHide", StopPrimaryChatResize)
  handle:Hide()

  return handle
end

local function SetPrimaryChatResizeHandleShown(show)
  if not show then
    StopPrimaryChatResize()
    if ChatLinks._primaryChatResizeHandle then
      ChatLinks._primaryChatResizeHandle:Hide()
    end
    return
  end

  local holder = ChatLinks._primaryChatHolder
  if holder then
    EnsurePrimaryChatResizeHandle(holder):Show()
  end
end

local function RegisterPrimaryChatMover()
  if ChatLinks._puiRuntimeEnabled ~= true then
    SetPrimaryChatResizeHandleShown(false)
    return
  end

  if ChatLinks:IsChatLockedDown() then
    Shared.PrimaryChatMoverPending = true
    ChatLinks:QueueChatVisualRefresh()
    return
  end
  Shared.PrimaryChatMoverPending = false

  local holder = EnsurePrimaryChatHolder()

  FrameUtil:RegisterMover("Chat_Primary", holder, {
    label = "Chat - Primary",
    moduleKey = "chat",
    moduleLabel = "Chat",
    overlayInsets = GetPrimaryChatMoverInsets,

    savePosition = SavePrimaryChatLayout,

    resetPosition = function()
      local db = ChatLinks.db.profile
      db.chatFrame1 = {
        point         = "BOTTOMLEFT",
        relativeTo    = "UIParent",
        relativePoint = "BOTTOMLEFT",
        x             = 32,
        y             = 32,
        width         = 430,
        height        = 180,
      }

      ApplyPrimaryChatHolderLayout(db)
    end,

    optionsString = "Chat",
    quickSettings = function()
      local cfg = ChatLinks.db.profile.chatFrame1
      return {
        ownerKey = "Chat_Primary",
        title = "Chat - Primary",
        description = "Live chat window settings.",
        controls = {
          {
            type = "slider",
            field = WIDTH_FIELD,
            get = function() return cfg.width end,
            set = function(value)
              cfg.width = ClampInt(value, WIDTH_FIELD.min, WIDTH_FIELD.max)
              ApplyPrimaryChatHolderLayout(ChatLinks.db.profile)
            end,
          },
          {
            type = "slider",
            field = HEIGHT_FIELD,
            get = function() return cfg.height end,
            set = function(value)
              cfg.height = ClampInt(value, HEIGHT_FIELD.min, HEIGHT_FIELD.max)
              ApplyPrimaryChatHolderLayout(ChatLinks.db.profile)
            end,
          },
          {
            type = "slider",
            field = ns.OptionsUtil.BORDER_SIZE,
            get = function()
              return ChatLinks.db.profile.chatWindowStyle.borderSize
            end,
            set = function(value)
              ChatLinks.db.profile.chatWindowStyle.borderSize = ns.Util.ClampField(value, ns.OptionsUtil.BORDER_SIZE)
              ChatLinks:ApplyChatWindowStyle()
            end,
          },
        },
      }
    end,

  })

  -- The shared mover clamps targets by default; chat may sit flush with the screen edge.
  holder:SetClampRectInsets(0, 0, 0, 0)
  holder:SetClampedToScreen(false)

  SetPrimaryChatResizeHandleShown(true)
end

function ChatLinks:OnEditModeChanged(enable)
  self:UpdateChatFocusFading(enable)
  if enable then
    RegisterPrimaryChatMover()
  elseif not self:IsChatLockedDown() then
    SetPrimaryChatResizeHandleShown(self._puiRuntimeEnabled == true)
  end
end
ApplyPrimaryChatHolderLayout = P:Def("ApplyPrimaryChatHolderLayout", ApplyPrimaryChatHolderLayout)
BindPrimaryChatFrame = P:Def("BindPrimaryChatFrame", BindPrimaryChatFrame)
ApplyPrimaryChatLayout = P:Def("ApplyPrimaryChatLayout", ApplyPrimaryChatLayout)
GetPrimaryChatMoverInsets = P:Def("GetPrimaryChatMoverInsets", GetPrimaryChatMoverInsets)
SavePrimaryChatLayout = P:Def("SavePrimaryChatLayout", SavePrimaryChatLayout)
StopPrimaryChatResize = P:Def("StopPrimaryChatResize", StopPrimaryChatResize)
UpdatePrimaryChatResize = P:Def("UpdatePrimaryChatResize", UpdatePrimaryChatResize)
StartPrimaryChatResize = P:Def("StartPrimaryChatResize", StartPrimaryChatResize)
EnsurePrimaryChatResizeHandle = P:Def("EnsurePrimaryChatResizeHandle", EnsurePrimaryChatResizeHandle)
SetPrimaryChatResizeHandleShown = P:Def("SetPrimaryChatResizeHandleShown", SetPrimaryChatResizeHandleShown)
RegisterPrimaryChatMover = P:Def("RegisterPrimaryChatMover", RegisterPrimaryChatMover)
ChatLinks.OnEditModeChanged = P:Def("ChatLinks.OnEditModeChanged", ChatLinks.OnEditModeChanged)

Shared.ApplyPrimaryChatLayout = ApplyPrimaryChatLayout
Shared.PositionAddonPointFromFrame = PositionAddonPointFromFrame
Shared.SetPrimaryChatResizeHandleShown = SetPrimaryChatResizeHandleShown
Shared.RegisterPrimaryChatMover = RegisterPrimaryChatMover
