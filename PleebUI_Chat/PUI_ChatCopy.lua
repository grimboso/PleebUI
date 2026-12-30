local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local P = ns.Pleebug:DropIn({})
local Shared = ns.ChatShared
local ChatLinks = ns.Modules.ChatLinks

local CopyEditBox
local CopySearchBox
local CopyCountText
local CopyTextButton
local CopySourceLines = {}

local function GetChatFrameLines(chatFrame)
  local out = {}
  local num = chatFrame:GetNumMessages()
  if not canaccessvalue(num) then
    return out
  end

  for i = 1, num do
    local msg, r, g, b = chatFrame:GetMessageInfo(i)
    if canaccessallvalues(msg, r, g, b) and type(msg) == "string" and not msg:find("|K", 1, true) then
      out[#out + 1] = { text = msg, r = r, g = g, b = b }
    end
  end

  return out
end

local function _PUI_CleanCopyText(text)
  text = text:gsub("|H.-|h(.-)|h", "%1")
  text = text:gsub("|T.-|t", "")
  text = text:gsub("|A.-|a", "")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
  text = text:gsub("|cn[%w_]+:", "")
  text = text:gsub("|r", "")
  return text
end

function ChatLinks:RefreshCopyWindow()
  if not CopyEditBox then
    return
  end

  local query = CopySearchBox:GetText():lower()
  local copied = {}
  for i = 1, #CopySourceLines do
    local cleanText = _PUI_CleanCopyText(CopySourceLines[i].text)
    if query == "" or cleanText:lower():find(query, 1, true) then
      copied[#copied + 1] = cleanText
    end
  end

  CopyEditBox:SetText(table.concat(copied, "\n"))
  CopyEditBox:HighlightText()
  CopyCountText:SetFormattedText("%d of %d lines", #copied, #CopySourceLines)
  CopyTextButton:SetEnabled(#copied > 0)
end

function ChatLinks:ApplyChatWindowStyle()
  if self._puiRuntimeEnabled ~= true then
    return
  end

  self:RefreshChatFrames()
end

local function _ApplyBorderSize(frame, edgeSize)
  -- Cache a stable "base" backdrop table once, then only mutate edgeSize.
  -- This avoids flicker/white flash from swapping backdrop tables repeatedly.
  frame.__puiBackdropBase = frame.__puiBackdropBase or frame:GetBackdrop()
  local bd = frame.__puiBackdropBase
  if not bd then
    return
  end

  if frame.__puiBackdropEdgeSize == edgeSize then
    return
  end
  frame.__puiBackdropEdgeSize = edgeSize

  bd.edgeSize = edgeSize
  frame:SetBackdrop(bd)
end

local function _ApplyBackdropStyle(frame, style)
  frame = frame._puiBg or frame

  -- Changing the backdrop resets its colors, so they come last.
  _ApplyBorderSize(frame, style.borderSize)
  frame:SetBackdropColor(unpack(style.bg))
  frame:SetBackdropBorderColor(unpack(style.border))
end

local function _PUI_EnsureTextureBackdrop(frame)
  local visual = frame._puiTextureBackdrop
  if visual then
    return visual
  end

  local fill = frame:CreateTexture(nil, "BACKGROUND")
  fill:SetTexture("Interface\\Buttons\\WHITE8x8")
  fill:SetAllPoints(frame)

  local top = frame:CreateTexture(nil, "BORDER")
  top:SetTexture("Interface\\Buttons\\WHITE8x8")
  top:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)

  local bottom = frame:CreateTexture(nil, "BORDER")
  bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
  bottom:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)

  local left = frame:CreateTexture(nil, "BORDER")
  left:SetTexture("Interface\\Buttons\\WHITE8x8")
  left:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)

  local right = frame:CreateTexture(nil, "BORDER")
  right:SetTexture("Interface\\Buttons\\WHITE8x8")
  right:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)

  visual = {
    fill = fill,
    top = top,
    bottom = bottom,
    left = left,
    right = right,
  }
  frame._puiTextureBackdrop = visual
  return visual
end

local function _PUI_ApplyTextureBackdrop(frame, bg, br, edgeSize)
  local visual = _PUI_EnsureTextureBackdrop(frame)

  visual.fill:SetVertexColor(bg[1], bg[2], bg[3], bg[4])

  local showBorder = edgeSize > 0
  visual.top:SetVertexColor(br[1], br[2], br[3], br[4])
  visual.bottom:SetVertexColor(br[1], br[2], br[3], br[4])
  visual.left:SetVertexColor(br[1], br[2], br[3], br[4])
  visual.right:SetVertexColor(br[1], br[2], br[3], br[4])
  visual.top:SetShown(showBorder)
  visual.bottom:SetShown(showBorder)
  visual.left:SetShown(showBorder)
  visual.right:SetShown(showBorder)

  if showBorder then
    visual.top:SetHeight(edgeSize)
    visual.bottom:SetHeight(edgeSize)
    visual.left:SetWidth(edgeSize)
    visual.right:SetWidth(edgeSize)
  end
end

function ChatLinks:ApplyCopyWindowStyle()
  if not Shared.CopyFrame then
    return
  end

  local style = self.db.profile.copyWindowStyle
  _ApplyBackdropStyle(Shared.CopyFrame, style)
  _ApplyBackdropStyle(CopyEditBox, style)
  _ApplyBackdropStyle(CopySearchBox, style)
end

local function SaveCopyFramePosition(f)
  local cfg = ChatLinks.db.profile.copyFrame
  local point, relativeTo, relativePoint, x, y = f:GetPoint(1)

  cfg.point = point
  cfg.relativeTo = relativeTo and relativeTo:GetName() or "UIParent"
  cfg.relativePoint = relativePoint
  cfg.x = x
  cfg.y = y
  cfg.w = math.floor(f:GetWidth())
  cfg.h = math.floor(f:GetHeight())
end

local function ApplyCopyFramePosition(f)
  local cfg = ChatLinks.db.profile.copyFrame
  local point, relativePoint, x, y = cfg.point, cfg.relativePoint, cfg.x, cfg.y
  local relativeTo = _G[cfg.relativeTo] or UIParent

  -- Resizing saves the current position, so the stored values are read first.
  f:SetSize(math.max(320, cfg.w), math.max(180, cfg.h))
  f:ClearAllPoints()
  f:SetPoint(point, relativeTo, relativePoint, x, y)
end

local function EnsureCopyFrame()
  if Shared.CopyFrame then
    return
  end

  local Theme = ns.Theme

  Shared.CopyFrame = CreateFrame("Frame", "PleebUIChatCopyFrame", UIParent, "BackdropTemplate")

  Shared.CopyFrame:SetClampedToScreen(true)
  Shared.CopyFrame:EnableMouse(true)
  Shared.CopyFrame:SetMovable(true)
  Shared.CopyFrame:RegisterForDrag("LeftButton")

  -- Resizable + resize grip
  Shared.CopyFrame:SetResizable(true)
  Shared.CopyFrame:SetResizeBounds(320, 180)

  -- Resize grip (no XML template dependency)
  local sizer = CreateFrame("Button", nil, Shared.CopyFrame)
  sizer:SetSize(16, 16)
  sizer:SetPoint("BOTTOMRIGHT", -2, 2)

  -- Classic size-grabber textures exist in all modern clients
  sizer:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  sizer:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  sizer:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")

  sizer:SetScript("OnMouseDown", function()
    Shared.CopyFrame:StartSizing("BOTTOMRIGHT")
  end)

  sizer:SetScript("OnMouseUp", function()
    Shared.CopyFrame:StopMovingOrSizing()
  end)

  Shared.CopyFrame:SetFrameStrata("FULLSCREEN_DIALOG")
  Shared.CopyFrame:SetFrameLevel(9999)
  Shared.CopyFrame:SetToplevel(true)

  -- Esc closes via UISpecialFrames
  UISpecialFrames[#UISpecialFrames + 1] = "PleebUIChatCopyFrame"

  Shared.CopyFrame:SetScript("OnDragStart", function(f)
    f:StartMoving()
  end)

  Shared.CopyFrame:SetScript("OnDragStop", function(f)
    f:StopMovingOrSizing()
    SaveCopyFramePosition(f)
  end)

  ns.Theme.WidgetSkins.Frame(Shared.CopyFrame)

  -- Title
  local title = Shared.CopyFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -10)
  title:SetText("PleebUI - Copy Chat")
  Theme.ApplyFont(title, "header", 14, "OUTLINE")

  -- Close button (top right)
  local close = CreateFrame("Button", nil, Shared.CopyFrame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -5, -5)
  close:SetSize(24, 24)
  close:SetFrameLevel(Shared.CopyFrame:GetFrameLevel() + 50)
  Theme.WidgetSkins.CloseButton(close)

  CopySearchBox = CreateFrame("EditBox", "PleebUIChatCopySearchBox", Shared.CopyFrame, "BackdropTemplate")
  CopySearchBox:SetHeight(24)
  CopySearchBox:SetPoint("TOPLEFT", 16, -34)
  CopySearchBox:SetPoint("TOPRIGHT", -260, -34)
  CopySearchBox:SetAutoFocus(false)
  CopySearchBox:SetFontObject(GameFontHighlightSmall)
  Theme.SetRuntimeFont(CopySearchBox, CopySearchBox:GetFont())
  CopySearchBox:SetTextInsets(6, 6, 0, 0)

  local searchHint = CopySearchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  searchHint:SetPoint("LEFT", 7, 0)
  Theme.SetRuntimeFont(searchHint, searchHint:GetFont())
  searchHint:SetText("Search chat...")
  CopySearchBox:SetScript("OnTextChanged", function(self)
    searchHint:SetShown(self:GetText() == "")
    ChatLinks:RefreshCopyWindow()
  end)
  CopySearchBox:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
  end)

  CopyTextButton = CreateFrame("Button", nil, Shared.CopyFrame, "UIPanelButtonTemplate")
  CopyTextButton:SetSize(100, 24)
  CopyTextButton:SetPoint("TOPRIGHT", -140, -34)
  CopyTextButton:SetText("Select all")
  CopyTextButton:SetScript("OnClick", function()
    CopySearchBox:ClearFocus()
    CopyEditBox:SetFocus()
    CopyEditBox:HighlightText()
  end)
  ns.Theme.WidgetSkins.UIButton(CopyTextButton)

  local clearHistory = CreateFrame("Button", nil, Shared.CopyFrame, "UIPanelButtonTemplate")
  clearHistory:SetSize(116, 24)
  clearHistory:SetPoint("TOPRIGHT", -16, -34)
  clearHistory:SetText("Clear history")
  clearHistory:SetScript("OnClick", function()
    Addon:PUI_ConfirmAction({
      title = "Clear saved chat history?",
      text = "This permanently removes PleebUI's saved chat history.",
      yesText = "Clear",
      noText = CANCEL,
      onYes = function()
        ChatLinks:ClearChatHistory()
      end,
    })
  end)
  ns.Theme.WidgetSkins.UIButton(clearHistory)

  CopyCountText = Shared.CopyFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  CopyCountText:SetPoint("TOPLEFT", 16, -63)
  CopyCountText:SetText("0 of 0 lines")
  Theme.ApplyFont(CopyCountText, "body", 11)

  local copyHint = Shared.CopyFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  copyHint:SetPoint("BOTTOMLEFT", 16, 12)
  Theme.SetRuntimeFont(copyHint, copyHint:GetFont())
  copyHint:SetText("Press Ctrl+C to copy the selected text.")

  local scroll = CreateFrame("ScrollFrame", "PleebUIChatCopyScrollFrame", Shared.CopyFrame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 16, -84)
  scroll:SetPoint("BOTTOMRIGHT", -34, 34)
  ns.Theme.WidgetSkins.Scrollbar(scroll)

  CopyEditBox = CreateFrame("EditBox", "PleebUIChatCopyEditBox", scroll, "BackdropTemplate")
  CopyEditBox:SetMultiLine(true)
  CopyEditBox:SetMaxLetters(0)
  CopyEditBox:EnableMouse(true)
  CopyEditBox:SetAutoFocus(false)
  CopyEditBox:SetFontObject(ChatFontNormal)
  Theme.SetRuntimeFont(CopyEditBox, CopyEditBox:GetFont())
  CopyEditBox:SetTextColor(1, 1, 1)
  CopyEditBox:SetWidth(540)

  scroll:HookScript("OnSizeChanged", function(self)
    CopyEditBox:SetWidth(math.max(1, self:GetWidth() - 4))
  end)
  CopyEditBox:SetScript("OnEscapePressed", function()
    Shared.CopyFrame:Hide()
  end)
  Shared.CopyFrame:SetScript("OnHide", function()
    CopyEditBox:ClearFocus()
  end)
  scroll:SetScrollChild(CopyEditBox)

  -- Apply custom Copy window style (bg/border/borderSize)
  ChatLinks:ApplyCopyWindowStyle()

  -- Position from DB (and allow normal dragging outside Edit Mode without any mover)
  ApplyCopyFramePosition(Shared.CopyFrame)
  Shared.CopyFrame:HookScript("OnSizeChanged", function(f)
    SaveCopyFramePosition(f)
    ChatLinks:ApplyCopyWindowStyle()
  end)
end

function ChatLinks:OpenCopyWindow(chatFrame)
  if self._puiRuntimeEnabled ~= true or self.db.profile.enableCopyFrame ~= true then
    return
  end

  EnsureCopyFrame()

  CopySourceLines = GetChatFrameLines(chatFrame)
  local font, size, flags = ns.Theme.GetRuntimeFont(chatFrame)
  if canaccessallvalues(font, size, flags) and font and size then
    ns.Theme.SetRuntimeFont(CopyEditBox, font, size, flags)
  end
  CopySearchBox:SetText("")
  ChatLinks:RefreshCopyWindow()
  Shared.CopyFrame:Show()
  CopySearchBox:ClearFocus()
  CopyEditBox:SetFocus()
  CopyEditBox:HighlightText()
end
GetChatFrameLines = P:Def("GetChatFrameLines", GetChatFrameLines)
_PUI_CleanCopyText = P:Def("_PUI_CleanCopyText", _PUI_CleanCopyText)
ChatLinks.RefreshCopyWindow = P:Def("ChatLinks.RefreshCopyWindow", ChatLinks.RefreshCopyWindow)
ChatLinks.ApplyChatWindowStyle = P:Def("ChatLinks.ApplyChatWindowStyle", ChatLinks.ApplyChatWindowStyle)
_ApplyBorderSize = P:Def("_ApplyBorderSize", _ApplyBorderSize)
_ApplyBackdropStyle = P:Def("_ApplyBackdropStyle", _ApplyBackdropStyle)
_PUI_EnsureTextureBackdrop = P:Def("_PUI_EnsureTextureBackdrop", _PUI_EnsureTextureBackdrop)
_PUI_ApplyTextureBackdrop = P:Def("_PUI_ApplyTextureBackdrop", _PUI_ApplyTextureBackdrop)
ChatLinks.ApplyCopyWindowStyle = P:Def("ChatLinks.ApplyCopyWindowStyle", ChatLinks.ApplyCopyWindowStyle)
SaveCopyFramePosition = P:Def("SaveCopyFramePosition", SaveCopyFramePosition)
ApplyCopyFramePosition = P:Def("ApplyCopyFramePosition", ApplyCopyFramePosition)
EnsureCopyFrame = P:Def("EnsureCopyFrame", EnsureCopyFrame)
ChatLinks.OpenCopyWindow = P:Def("ChatLinks.OpenCopyWindow", ChatLinks.OpenCopyWindow)

Shared.ApplyTextureBackdrop = _PUI_ApplyTextureBackdrop
Shared.ApplyCopyFramePosition = ApplyCopyFramePosition
