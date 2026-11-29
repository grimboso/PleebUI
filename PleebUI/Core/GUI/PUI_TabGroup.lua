local _, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local Addon = ns.Addon
local Theme = ns.Theme
local Pixel = ns.Pixel
local WidgetSkins = Theme.WidgetSkins
local AceGUI = LibStub("AceGUI-3.0")
local OptionsTooltip = LibStub("AceConfigDialog-3.0").tooltip

local _PUI_StyleCustomTabButton
local _PUI_UpdateTabGroupSelection

local function _PUI_GetSelectedTabValue(widget)
  return (widget.status or widget.localstatus).selected
end
_PUI_GetSelectedTabValue = PUI_OptionsProfiler:Def("_PUI_GetSelectedTabValue", _PUI_GetSelectedTabValue)


local function _PUI_SetNativeTabTextureAlpha(tab, alpha)
  for _, texture in ipairs({
    tab.LeftDisabled,
    tab.MiddleDisabled,
    tab.RightDisabled,
    tab.Left,
    tab.Middle,
    tab.Right,
    tab.HighlightTexture,
  }) do
    if texture then
      texture:SetAlpha(alpha)
    end
  end
end
_PUI_SetNativeTabTextureAlpha = PUI_OptionsProfiler:Def("_PUI_SetNativeTabTextureAlpha", _PUI_SetNativeTabTextureAlpha)


local function _PUI_HideNativeTab(tab)
  tab.__puiNativeTabHidden = true
  _PUI_SetNativeTabTextureAlpha(tab, 0)
  tab:SetAlpha(0)
  tab:EnableMouse(false)
  Pixel.Size(tab, 1, 1)
  tab:Hide()
end
_PUI_HideNativeTab = PUI_OptionsProfiler:Def("_PUI_HideNativeTab", _PUI_HideNativeTab)


local function _PUI_EnsureCustomTabHost(widget)
  local host = widget.__puiCustomTabHost
  if host then
    return host
  end

  host = CreateFrame("Frame", nil, widget.frame, "BackdropTemplate")
  Theme.MarkCreatedWidgetChrome(host)
  host.__puiButtons = {}
  host.__puiWidget = widget
  host:EnableMouse(false)

  widget.__puiCustomTabHost = host
  return host
end
_PUI_EnsureCustomTabHost = PUI_OptionsProfiler:Def("_PUI_EnsureCustomTabHost", _PUI_EnsureCustomTabHost)


local function RevealTab(button)
  local viewport = button:GetParent():GetParent()
  local offset = viewport:GetHorizontalScroll()
  local width = viewport:GetWidth()
  local left = button.__puiTabOffset
  local right = left + button:GetWidth()
  if left < offset or button:GetWidth() >= width then
    offset = left
  elseif right > offset + width then
    offset = right - width
  end
  viewport:SetHorizontalScroll(math.max(0, math.min(viewport:GetHorizontalScrollRange(), offset)))
end

local TAB_SCROLL_FOCUS = { focus = RevealTab }

local function EnsureTabScroll(host)
  if host.__puiTabScroll then
    return host.__puiTabScroll
  end

  local viewport = CreateFrame("ScrollFrame", nil, host)
  local content = CreateFrame("Frame", nil, viewport)
  content:SetSize(1, 1)
  viewport:SetScrollChild(content)
  viewport:EnableMouseWheel(true)

  local function Scroll(direction)
    local offset = viewport:GetHorizontalScroll() + direction * math.max(32, viewport:GetWidth() * 0.75)
    viewport:SetHorizontalScroll(math.max(0, math.min(viewport:GetHorizontalScrollRange(), offset)))
  end

  viewport:SetScript("OnMouseWheel", function(_, delta)
    Scroll(-delta)
  end)

  local function CreateArrow(label, point, direction)
    local button = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    button:SetPoint(point, host, point)
    button:SetText(label)
    button:SetScript("OnClick", function()
      Scroll(direction)
    end)
    return button
  end

  local left = CreateArrow("<", "TOPLEFT", -1)
  local right = CreateArrow(">", "TOPRIGHT", 1)
  viewport:SetPoint("TOPLEFT", left, "TOPRIGHT", 2, 0)
  viewport:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -2, 0)
  host.__puiTabScroll = { viewport = viewport, content = content, left = left, right = right }
  return host.__puiTabScroll
end

local function _PUI_EnsureCustomTabButton(host, index)
  local btn = host.__puiButtons[index]
  if btn then
    return btn
  end

  btn = CreateFrame("Button", nil, host, "BackdropTemplate")
  btn.__puiTabStripOwned = true
  Pixel.Height(btn, math.max(30, Theme.GetOptionsFontHeight("tab", 12) + 12, Theme.GetOptionsPointerTargetSize(0)))
  btn:EnableMouse(true)

  btn.__puiHover = btn:CreateTexture(nil, "BORDER")
  Pixel.AllPoints(btn.__puiHover, btn)
  Pixel.SetTexture(btn.__puiHover, "Interface\\Buttons\\WHITE8x8")
  btn.__puiHover:SetAlpha(0)

  btn.__puiSelection = btn:CreateTexture(nil, "ARTWORK")
  Theme.MarkCreatedWidgetChrome(btn.__puiSelection)
  Pixel.SetTexture(btn.__puiSelection, "Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
  btn.__puiSelection:SetBlendMode("ADD")
  Pixel.SetVertexColor(btn.__puiSelection, 0.196, 0.388, 0.8, 1)
  btn.__puiSelection:Hide()

  btn.__puiLabel = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  btn.__puiLabel.__puiOptionsFontOwned = true
  Pixel.Point(btn.__puiLabel, "LEFT", btn, "LEFT", 12, 0)
  Pixel.Point(btn.__puiLabel, "RIGHT", btn, "RIGHT", -12, 0)
  btn.__puiLabel:SetJustifyH("CENTER")
  btn.__puiLabel:SetJustifyV("MIDDLE")
  btn.__puiLabel:SetWordWrap(false)
  Theme.ApplyFont(btn.__puiLabel, "tab", 12)

  btn:SetScript("OnEnter", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomTabButton > btn.SetScript OnEnter", function(self)
    self.__puiHovered = true
    _PUI_StyleCustomTabButton(self, self.__puiValue == _PUI_GetSelectedTabValue(self.__puiWidget))
    if self.__puiLabel:GetUnboundedStringWidth() > math.max(1, self:GetWidth() - 24) then
      OptionsTooltip:SetOwner(self, "ANCHOR_RIGHT")
      OptionsTooltip:SetText(self.__puiLabel:GetText(), 1, 1, 1, 1, true)
      OptionsTooltip:Show()
    end
  end))

  btn:SetScript("OnLeave", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomTabButton > btn.SetScript OnLeave", function(self)
    self.__puiHovered = false
    if OptionsTooltip:IsOwned(self) then OptionsTooltip:Hide() end
    _PUI_StyleCustomTabButton(self, self.__puiValue == _PUI_GetSelectedTabValue(self.__puiWidget))
  end))

  btn:SetScript("OnHide", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomTabButton > btn.SetScript OnHide", function(self)
    self.__puiHovered = nil
    if OptionsTooltip:IsOwned(self) then OptionsTooltip:Hide() end
  end))

  btn:SetScript("OnClick", PUI_OptionsProfiler:DefCallback("_PUI_EnsureCustomTabButton > btn.SetScript OnClick", function(self)
    if self.__puiDisabled then
      return
    end

    local owner = self.__puiWidget
    local value = self.__puiValue

    if value == _PUI_GetSelectedTabValue(owner) then
      return
    end

    local user = owner:GetUserDataTable()
    if user.appName == "PleebUI"
      and not Addon:HandleOptionsGroupSelection(owner, value)
    then
      return
    end

    owner:SelectTab(value)
    _PUI_UpdateTabGroupSelection(owner)
  end))

  host.__puiButtons[index] = btn
  return btn
end
_PUI_EnsureCustomTabButton = PUI_OptionsProfiler:Def("_PUI_EnsureCustomTabButton", _PUI_EnsureCustomTabButton)


_PUI_StyleCustomTabButton = PUI_OptionsProfiler:Def("_PUI_StyleCustomTabButton", function(btn, isSelected)
  local colors = Theme.GetColors()
  local hovered = btn.__puiHovered == true
  local bg = colors.control
  local bgAlpha = isSelected and 0.82 or 0.42
  local border = isSelected and colors.accent or colors.controlBorder
  local borderAlpha = border[4] * (isSelected and 0.72 or 0.55)
  local edge = Pixel.GetOnePixel() * UIParent:GetEffectiveScale() / btn:GetEffectiveScale()

  Theme.SetSquareBackdrop(btn, {
    bg = { bg[1], bg[2], bg[3], bgAlpha },
    border = { border[1], border[2], border[3], borderAlpha },
  }, edge)

  ns.OptionsMotion.SetHoverColor(btn.__puiHover, colors.accent)
  ns.OptionsMotion.Hover(btn, btn.__puiHover, hovered and not btn.__puiDisabled)

  -- These insets are one physical pixel at the tab's scale, not UIParent's scale.
  btn.__puiSelection:ClearAllPoints()
  btn.__puiSelection:SetPoint("TOPLEFT", btn, "TOPLEFT", edge, -edge)
  btn.__puiSelection:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -edge, edge)
  btn.__puiSelection:SetShown(isSelected)

  btn.__puiLabel:SetTextColor(
    colors.text[1],
    colors.text[2],
    colors.text[3],
    isSelected and colors.text[4] or colors.text[4] * 0.86
  )
end)

_PUI_UpdateTabGroupSelection = PUI_OptionsProfiler:Def("_PUI_UpdateTabGroupSelection", function(widget)
  local host = widget.__puiCustomTabHost
  local tablist = widget.tablist or widget.tabs

  if not host or type(tablist) ~= "table" then
    return
  end

  local selectedValue = _PUI_GetSelectedTabValue(widget)
  local revealSelected = host.__puiSelectedTabValue ~= selectedValue or host.__puiRevealSelectedTab
  host.__puiSelectedTabValue = selectedValue
  host.__puiRevealSelectedTab = nil

  for i = 1, #tablist do
    local btn = host.__puiButtons[i]
    if btn then
      local selected = btn.__puiValue == selectedValue
      _PUI_StyleCustomTabButton(btn, selected)
      if selected and revealSelected and btn.__puiTabFocusActions then
        RevealTab(btn)
      end
    end
  end
end)

local function _PUI_LayoutCustomTabStrip(widget, geometryOnly)
  if widget.__puiAceGUIOwnedByPleebUI ~= true
    or AceGUI:IsReleasing(widget)
    or widget.__puiTabLayoutInProgress
  then
    return
  end

  widget.__puiTabLayoutInProgress = true

  local host = _PUI_EnsureCustomTabHost(widget)
  local tablist = widget.tablist

  if not tablist or #tablist == 0 then
    host:Hide()
    widget.__puiTabLayoutInProgress = nil
    return
  end

  local tabs = widget.tabs
  local tabHeight = math.max(30, Theme.GetOptionsFontHeight("tab", 12) + 12, Theme.GetOptionsPointerTargetSize(0))
  local gap = 6
  local available = tonumber(widget.frame:GetWidth()) or 0

  if available <= 1 then
    available = tonumber(widget.frame.width) or 0
  end

  if available <= 1 then
    host:Hide()
    widget.__puiTabLayoutInProgress = nil
    return
  end

  available = math.floor(available + 0.5)
  widget.__puiLastTabLayoutWidth = available

  local sizingOnly = geometryOnly
    and widget.__puiTabDesiredWidths ~= nil
    and widget.__puiTabTotalDesiredWidth ~= nil
    and widget.__puiTabDesiredCount == #tablist

  if not sizingOnly then
    host:SetParent(widget.frame)
    host:SetFrameStrata(widget.frame:GetFrameStrata())
    host:SetFrameLevel(widget.frame:GetFrameLevel() + 20)
    host:ClearAllPoints()
    Pixel.Point(host, "TOPLEFT", widget.frame, "TOPLEFT", 0, -2)
    Pixel.Point(host, "TOPRIGHT", widget.frame, "TOPRIGHT", 0, -2)
  end

  local desiredWidths = widget.__puiTabDesiredWidths
  local totalDesiredWidth = widget.__puiTabTotalDesiredWidth

  if not sizingOnly then
    desiredWidths = {}
    totalDesiredWidth = 0

    for i = 1, #tablist do
      local entry = tablist[i]
      local tab = tabs[i]

      Theme.CaptureCreatedWidgetFrameTree(widget, tab)
      _PUI_HideNativeTab(tab)

      local btn = _PUI_EnsureCustomTabButton(host, i)
      btn.__puiWidget = widget
      btn.__puiNativeTab = tab
      btn.__puiValue = entry.value
      btn.__puiDisabled = entry.disabled == true
      Theme.ApplyFont(btn.__puiLabel, "tab", 12)
      btn.__puiLabel:SetText(entry.text)

      local desiredWidth = math.ceil(btn.__puiLabel:GetUnboundedStringWidth() + 24)
      desiredWidths[i] = desiredWidth
      totalDesiredWidth = totalDesiredWidth + desiredWidth
    end

    widget.__puiTabDesiredWidths = desiredWidths
    widget.__puiTabTotalDesiredWidth = totalDesiredWidth
    widget.__puiTabDesiredCount = #tablist
  end

  local tabCount = #tablist
  local usableWidth = math.max(tabCount, available - ((tabCount - 1) * gap))
  local extraWidth = usableWidth - totalDesiredWidth
  local extraPerTab = extraWidth > 0 and math.floor(extraWidth / tabCount) or 0
  local extraRemainder = extraWidth > 0 and (extraWidth - (extraPerTab * tabCount)) or 0
  local assignedWidth = 0
  local x = 0
  local y = 0
  local user = widget:GetUserDataTable()
  local arg = user.option and user.option.arg
  local singleRow = user.appName == "PleebUI" and type(arg) == "table" and arg.puiSingleRowTabs == true
  local needsMoreWidth = totalDesiredWidth + (tabCount - 1) * gap > available
  local wrapTabs = needsMoreWidth and not singleRow
  local scrollTabs = needsMoreWidth and singleRow
  local scroll = scrollTabs and EnsureTabScroll(host) or host.__puiTabScroll
  local tabParent = scrollTabs and scroll.content or host

  if scroll then
    local arrowWidth = math.min(tabHeight, math.floor(available / 4))
    Pixel.Size(scroll.left, arrowWidth, tabHeight)
    Pixel.Size(scroll.right, arrowWidth, tabHeight)
    scroll.left:SetShown(scrollTabs)
    scroll.right:SetShown(scrollTabs)
    scroll.viewport:SetShown(scrollTabs)
    if scrollTabs then
      Pixel.Size(scroll.content, totalDesiredWidth + (tabCount - 1) * gap, tabHeight)
    end
  end

  for i = 1, tabCount do
    local btn = host.__puiButtons[i]
    local tabWidth

    if scrollTabs then
      tabWidth = desiredWidths[i]
    elseif wrapTabs then
      tabWidth = math.min(available, desiredWidths[i])
      if x > 0 and x + tabWidth > available then
        x = 0
        y = y + tabHeight + gap
      end
    elseif i == tabCount then
      tabWidth = usableWidth - assignedWidth
    elseif extraWidth >= 0 then
      tabWidth = desiredWidths[i] + extraPerTab + (i <= extraRemainder and 1 or 0)
    end

    assignedWidth = assignedWidth + tabWidth

    if not sizingOnly or btn:GetParent() ~= tabParent then
      btn:SetParent(tabParent)
      btn:SetFrameStrata(host:GetFrameStrata())
      btn:SetFrameLevel(tabParent:GetFrameLevel() + 1)
    end
    btn.__puiTabOffset = x
    btn.__puiTabFocusActions = scrollTabs and TAB_SCROLL_FOCUS or nil
    Pixel.Size(btn, tabWidth, tabHeight)
    btn:ClearAllPoints()
    Pixel.Point(btn, "TOPLEFT", tabParent, "TOPLEFT", x, -y)
    if not sizingOnly then
      btn:SetAlpha(btn.__puiDisabled and 0.45 or 1)
      btn:EnableMouse(not btn.__puiDisabled)
      btn:Show()
    end

    x = x + tabWidth + gap
  end

  if not sizingOnly then
    for i = tabCount + 1, #host.__puiButtons do
      local btn = host.__puiButtons[i]
      btn:Hide()
      btn:ClearAllPoints()
      btn.__puiNativeTab = nil
      btn.__puiValue = nil
      btn.__puiWidget = nil
      btn.__puiDisabled = nil
      btn.__puiTabFocusActions = nil
    end
  end

  local hostHeight = y + tabHeight + 4
  if not sizingOnly or widget.__puiTabHostHeight ~= hostHeight then
    widget.__puiTabHostHeight = hostHeight
    Pixel.Height(host, hostHeight)
    widget.borderoffset = hostHeight + 8
    widget.border:SetBackdrop(nil)
    widget.border:SetBackdropColor(0, 0, 0, 0)
    widget.border:SetBackdropBorderColor(0, 0, 0, 0)
    widget.border:ClearAllPoints()
    Pixel.Point(widget.border, "TOPLEFT", widget.frame, "TOPLEFT", 0, -widget.borderoffset)
    Pixel.Point(widget.border, "BOTTOMRIGHT", widget.frame, "BOTTOMRIGHT", 0, 0)
    widget:OnHeightSet(widget.frame:GetHeight())
  end
  if not sizingOnly then
    host:Show()
  end

  if scrollTabs then
    scroll.viewport:UpdateScrollChildRect()
    host.__puiRevealSelectedTab = true
  end
  if not geometryOnly or scrollTabs then
    _PUI_UpdateTabGroupSelection(widget)
  end
  widget.__puiTabLayoutInProgress = nil
end
_PUI_LayoutCustomTabStrip = PUI_OptionsProfiler:Def("_PUI_LayoutCustomTabStrip", _PUI_LayoutCustomTabStrip)


function WidgetSkins.TabGroup(widget, forceLayout)
  if widget.__puiAceGUIOwnedByPleebUI ~= true or AceGUI:IsReleasing(widget) then
    return
  end

  if not widget.__puiTabLayoutHooksInstalled then
    widget.__puiTabLayoutHooksInstalled = true

    local nativeOnWidthSet = widget.OnWidthSet
    widget.OnWidthSet = PUI_OptionsProfiler:DefCallback("WidgetSkins.TabGroup > widget.OnWidthSet", function(self, width)
      local user = self:GetUserDataTable()
      if self.__puiAceGUIOwnedByPleebUI == true
        and user.appName == "PleebUI"
        and user.path
        and user.path[1] == "CooldownManager"
      then
        local contentWidth = math.max(0, width - 60)
        self.content:SetWidth(contentWidth)
        self.content.width = contentWidth
      else
        nativeOnWidthSet(self, width)
      end
    end)

    hooksecurefunc(widget, "BuildTabs", PUI_OptionsProfiler:DefCallback("WidgetSkins.TabGroup > hooksecurefunc BuildTabs", function(self)
      if not self.__puiTabLayoutInProgress then
        _PUI_LayoutCustomTabStrip(self)
      end
    end))

    widget.frame:HookScript("OnSizeChanged", PUI_OptionsProfiler:DefCallback("WidgetSkins.TabGroup > widget.frame.HookScript OnSizeChanged", function(_, width)
      if widget.__puiAceGUIOwnedByPleebUI ~= true
        or AceGUI:IsReleasing(widget)
        or widget.__puiTabLayoutInProgress
      then
        return
      end

      local roundedWidth = math.floor((tonumber(width) or 0) + 0.5)
      if widget.__puiLastTabLayoutWidth == roundedWidth then
        return
      end

      widget.__puiLastTabLayoutWidth = roundedWidth
      _PUI_LayoutCustomTabStrip(widget, true)
    end))
  end

  widget.border:SetBackdrop(nil)
  widget.border:SetBackdropColor(0, 0, 0, 0)
  widget.border:SetBackdropBorderColor(0, 0, 0, 0)

  local fontSignature = Theme.GetOptionsFontSignature("tab", 12)
  if forceLayout or not widget.__puiTabChromeHooked or widget.__puiTabFontSignature ~= fontSignature then
    widget.__puiTabFontSignature = fontSignature
    widget.__puiTabChromeHooked = true
    _PUI_LayoutCustomTabStrip(widget)
    return
  end

  _PUI_UpdateTabGroupSelection(widget)
  widget.__puiTabLayoutInProgress = nil
end
WidgetSkins.TabGroup = PUI_OptionsProfiler:Def("WidgetSkins.TabGroup", WidgetSkins.TabGroup)
