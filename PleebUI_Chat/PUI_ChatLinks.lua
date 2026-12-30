local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local P = ns.Pleebug:DropIn({})
local Shared = ns.ChatShared
local ChatLinks = ns.Modules.ChatLinks

local _PUI_OnSetItemRef

local function LinkifyChatURLs(message)
  local linked = message:gsub("%S+", function(word)
    if word:find("|", 1, true) then
      return word
    end
    local url
    if word:match("^[%a][%w+.-]*://") then
      url = word
    elseif word:match("^www%.") then
      url = "http://" .. word
    elseif word:match("^discord%.gg/") then
      url = "https://" .. word
    elseif word:match("^[%w%._%%%-]+@[%w%._%%%-]+%.%a+$") then
      url = "mailto:" .. word
    elseif word:match("^[-%w_%%]+%.%a+/") then
      url = "http://" .. word
    end
    if url then
      return "|cff00ccff|Haddon:pleebuiurl:" .. url .. "|h[" .. word .. "]|h|r"
    end
    return word
  end)
  return linked
end

local function _PUI_UrlMessageFilter(chatFrame, _, msg, ...)
  if ChatLinks._puiRuntimeEnabled ~= true
    or ChatLinks.db.profile.enableUrlCopy ~= true
    or not canaccessallvalues(chatFrame, _G.ChatFrame2)
    or chatFrame == _G.ChatFrame2
  then
    return
  end

  if C_ChatInfo.InChatMessagingLockdown() or not canaccessvalue(msg) or type(msg) ~= "string" then
    return
  end

  local hasProtocol = msg:find("://", 1, true) ~= nil
  local hasWWW = msg:find("www.", 1, true) ~= nil
  local hasDiscord = msg:find("discord.gg/", 1, true) ~= nil
  local hasEmail = msg:find("@", 1, true) ~= nil
  local hasBareDomain = false

  if msg:find(".", 1, true) and msg:find("/", 1, true) then
    hasBareDomain = msg:find("%f[%w][-%w_%%]+%.%a+/%S+") ~= nil
  end

  if (hasProtocol or hasWWW or hasDiscord or hasEmail or hasBareDomain)
    and not msg:find("|Haddon:pleebuiurl:", 1, true)
  then
    return false, LinkifyChatURLs(msg), ...
  end
end

function ChatLinks:SetUrlFiltersEnabled(enabled)
  enabled = enabled == true

  if enabled == (self.__puiUrlFiltersEnabled == true) then
    return
  end

  self.__puiUrlFiltersEnabled = enabled

  for event in pairs(_G.ChatTypeGroupInverted) do
    if event ~= "CHAT_MSG_SYSTEM" and event:sub(1, 8) == "CHAT_MSG" then
      if enabled then
        ChatFrameUtil.AddMessageEventFilter(event, _PUI_UrlMessageFilter)
      else
        ChatFrameUtil.RemoveMessageEventFilter(event, _PUI_UrlMessageFilter)
      end
    end
  end

  if enabled then
    EventRegistry:RegisterCallback("SetItemRef", _PUI_OnSetItemRef, self)
  else
    EventRegistry:UnregisterCallback("SetItemRef", self)
  end
end

-- The trailing space keeps the timestamp apart from the text that follows it.
local TIMESTAMP_FORMATS = {
  HM24 = "[%H:%M] ",
  HMS24 = "[%H:%M:%S] ",
  HM12 = "[%I:%M %p] ",
  HMS12 = "[%I:%M:%S %p] ",
}
local IsOwnTimestamp = {}
for _, value in pairs(TIMESTAMP_FORMATS) do IsOwnTimestamp[value] = true end

-- Blizzard's own timestamp setting comes back when PleebUI timestamps are turned off.
function ChatLinks:ApplyChatFormatting()
  local global = Addon.db.global
  local current = C_CVar.GetCVar("showTimestamps")
  local isOurs = IsOwnTimestamp[current]
  local format = self.db.profile.chatFormat

  if self._puiRuntimeEnabled and format.timestamps then
    if not isOurs then global.originalChatTimestamps = current end
    C_CVar.SetCVar("showTimestamps", TIMESTAMP_FORMATS[format.tsPreset] or TIMESTAMP_FORMATS.HM24)
  elseif isOurs then
    C_CVar.SetCVar("showTimestamps", global.originalChatTimestamps or "none")
    global.originalChatTimestamps = nil
  end
end

local UrlPopupEditBox

local function EnsureUrlPopupFrame()
  if Shared.UrlPopupFrame then
    return Shared.UrlPopupFrame
  end

  local f = CreateFrame("Frame", "PleebUI_UrlCopyFrame", UIParent, "BackdropTemplate")
  Shared.UrlPopupFrame = f

  f:SetSize(460, 120)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(9999)
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop",  f.StopMovingOrSizing)

  ns.Theme.WidgetSkins.Frame(f)

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetPoint("RIGHT", -16, 0)
  title:SetJustifyH("LEFT")
  title:SetText("Copy URL (Ctrl+C)")
  f._title = title

  local edit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  edit:SetAutoFocus(true)
  edit:SetMultiLine(false)
  edit:SetSize(410, 20)
  edit:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -14)
  edit:SetPoint("RIGHT", f, "RIGHT", -16, 0)
  edit:SetScript("OnEscapePressed", function()
    f:Hide()
  end)
  UrlPopupEditBox = edit

  local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  btn:SetSize(120, 24)
  btn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
  btn:SetText(OKAY)

  ns.Theme.WidgetSkins.UIButton(btn)

  btn:SetScript("OnClick", function()
    f:Hide()
  end)

  f:Hide()
  return f
end

local function ShowUrlPopup(url)
  local f = EnsureUrlPopupFrame()
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:Show()

  UrlPopupEditBox:SetText(url)
  UrlPopupEditBox:SetFocus()
  UrlPopupEditBox:HighlightText()
end

_PUI_OnSetItemRef = function(_, link)
  if ChatLinks._puiRuntimeEnabled ~= true
    or ChatLinks.db.profile.enableUrlCopy ~= true
  then
    return
  end

  if not canaccessvalue(link) or type(link) ~= "string" then
    return
  end

  local url = link:match("^addon:pleebuiurl:(.*)")
  if url then
    ShowUrlPopup(url)
  end
end
LinkifyChatURLs = P:Def("LinkifyChatURLs", LinkifyChatURLs)
ChatLinks.SetUrlFiltersEnabled = P:Def("ChatLinks.SetUrlFiltersEnabled", ChatLinks.SetUrlFiltersEnabled)
ChatLinks.ApplyChatFormatting = P:Def("ChatLinks.ApplyChatFormatting", ChatLinks.ApplyChatFormatting)
EnsureUrlPopupFrame = P:Def("EnsureUrlPopupFrame", EnsureUrlPopupFrame)
ShowUrlPopup = P:Def("ShowUrlPopup", ShowUrlPopup)
