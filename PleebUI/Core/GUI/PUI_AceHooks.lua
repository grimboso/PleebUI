local _, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local AceHooks = {}
ns.AceHooks = AceHooks

local PUI_SELF_OWNED_WIDGET_TYPES = {
  PUI_Button = true,
  PUI_Checkbox = true,
  PUI_Dropdown = true,
  PUI_FontDropdown = true,
  PUI_EditBox = true,
  PUI_Heading = true,
  PUI_Label = true,
  PUI_MultiLineEditBox = true,
  PUI_Slider = true,
}

local PUI_OWNED_WIDGETS = setmetatable({}, { __mode = "k" })
local optionsFeedDepth = 0
local optionsFeedLayouts = {}

local function PauseOptionsFeedLayout(widget)
  if widget.children and not widget.LayoutPaused then
    optionsFeedLayouts[widget] = true
    widget:PauseLayout()
  end
end
PauseOptionsFeedLayout = PUI_OptionsProfiler:Def("PauseOptionsFeedLayout", PauseOptionsFeedLayout)


function AceHooks.HideDisabledTooltip(widget)
  local tooltip = widget.__puiDisabledTooltip
  if tooltip and tooltip:GetOwner() == widget.frame then tooltip:Hide() end
  widget.__puiDisabledTooltip = nil
end
AceHooks.HideDisabledTooltip = PUI_OptionsProfiler:Def("AceHooks.HideDisabledTooltip", AceHooks.HideDisabledTooltip)


function AceHooks.ShowDisabledTooltip(widget)
  AceHooks.HideDisabledTooltip(widget)
  widget:Fire("OnEnter")
  local reason = ns.OptionsSchema.GetDisabledReason(widget:GetUserDataTable())
  local tooltip = LibStub("AceConfigDialog-3.0").tooltip
  if not tooltip:IsShown() or tooltip:GetOwner() ~= widget.frame then
    if not reason and widget.type ~= "ColorPicker" then return end
    tooltip:SetOwner(widget.frame, "ANCHOR_RIGHT")
    local option = widget:GetUserData("option")
    tooltip:SetText(widget.type == "ColorPicker" and widget.text:GetText()
      or (type(option.name) == "string" and option.name or "Unavailable setting"))
  end
  if reason and reason ~= "" then
    local colors = ns.Theme.GetColors()
    tooltip:AddLine(reason, colors.text[1], colors.text[2], colors.text[3], true)
  end
  if widget.type == "ColorPicker" then ns.ColorControls.AppendTooltip(widget, tooltip) end
  tooltip:Show()
  widget.__puiDisabledTooltip = tooltip
end
AceHooks.ShowDisabledTooltip = PUI_OptionsProfiler:Def("AceHooks.ShowDisabledTooltip", AceHooks.ShowDisabledTooltip)


local function RefreshDisabledHover(widget)
  local hover = widget.__puiDisabledHover
  if not widget.__puiAceGUIOwnedByPleebUI or not widget.disabled then
    if hover then hover:Hide() end
    return
  end
  if not hover then
    -- A separate hover surface keeps disabled inputs and buttons non-interactive.
    hover = CreateFrame("Frame", nil, widget.frame)
    hover:SetAllPoints(widget.frame)
    hover:EnableMouse(true)
    hover:EnableMouseWheel(false)
    hover:SetScript("OnEnter", PUI_OptionsProfiler:DefCallback("RefreshDisabledHover > hover.SetScript OnEnter", function() AceHooks.ShowDisabledTooltip(widget) end))
    hover:SetScript("OnLeave", PUI_OptionsProfiler:DefCallback("RefreshDisabledHover > hover.SetScript OnLeave", function()
      AceHooks.HideDisabledTooltip(widget)
      widget:Fire("OnLeave")
    end))
    hover:SetScript("OnHide", PUI_OptionsProfiler:DefCallback("RefreshDisabledHover > hover.SetScript OnHide", function() AceHooks.HideDisabledTooltip(widget) end))
    widget.__puiDisabledHover = hover
  end
  hover:SetFrameLevel(widget.frame:GetFrameLevel() + 20)
  hover:Show()
end
RefreshDisabledHover = PUI_OptionsProfiler:Def("RefreshDisabledHover", RefreshDisabledHover)


local function InstallDisabledHover(widget)
  if not widget.SetDisabled then return end
  if not widget.__puiDisabledHoverHooked then
    widget.__puiDisabledHoverHooked = true
    hooksecurefunc(widget, "SetDisabled", PUI_OptionsProfiler:DefCallback("InstallDisabledHover > hooksecurefunc SetDisabled", function(self)
      if self.__puiAceGUIOwnedByPleebUI then
        RefreshDisabledHover(self)
      end
    end))
  end
  RefreshDisabledHover(widget)
end
InstallDisabledHover = PUI_OptionsProfiler:Def("InstallDisabledHover", InstallDisabledHover)


local function _PUI_IsPleebUIOptionsTooltipOwner(owner)
  while owner and not owner:IsForbidden() do
    if owner == ns.Addon._OptionsWindow
      or owner.__puiOptionsTooltipOwner == true
      or owner.__puiAceGUIOwnedByPleebUI == true
    then
      return true
    end

    local widget = owner.obj
    if widget and widget.__puiAceGUIOwnedByPleebUI == true then
      return true
    end
    owner = owner:GetParent()
  end
  return false
end
_PUI_IsPleebUIOptionsTooltipOwner = PUI_OptionsProfiler:Def("_PUI_IsPleebUIOptionsTooltipOwner", _PUI_IsPleebUIOptionsTooltipOwner)


local function _PUI_RefreshOptionsTooltip(tooltip)
  if tooltip:IsForbidden() then return end
  ns.Theme.SetOptionsTooltipSkin(
    tooltip,
    _PUI_IsPleebUIOptionsTooltipOwner(tooltip:GetOwner())
  )
end
_PUI_RefreshOptionsTooltip = PUI_OptionsProfiler:Def("_PUI_RefreshOptionsTooltip", _PUI_RefreshOptionsTooltip)


local function _PUI_RestoreOptionsTooltip(tooltip)
  ns.Theme.SetOptionsTooltipSkin(tooltip, false)
end
_PUI_RestoreOptionsTooltip = PUI_OptionsProfiler:Def("_PUI_RestoreOptionsTooltip", _PUI_RestoreOptionsTooltip)


local function _PUI_InstallOptionsTooltipHook(tooltip)
  if tooltip.__puiOptionsTooltipHooked == true then
    return
  end

  tooltip.__puiOptionsTooltipHooked = true
  hooksecurefunc(tooltip, "SetOwner", _PUI_RefreshOptionsTooltip)
  tooltip:HookScript("OnShow", _PUI_RefreshOptionsTooltip)
  tooltip:HookScript("OnHide", _PUI_RestoreOptionsTooltip)
end
_PUI_InstallOptionsTooltipHook = PUI_OptionsProfiler:Def("_PUI_InstallOptionsTooltipHook", _PUI_InstallOptionsTooltipHook)


local function _PUI_InstallAceGUIHooks()
  local AceGUI = LibStub("AceGUI-3.0")
  _PUI_InstallOptionsTooltipHook(AceGUI.tooltip)

  local function ClearOwnership(widget)
    if not widget then
      return
    end

    ns.KeyboardNavigation.ReleaseWidget(widget)
    ns.OptionsMotion.ReleaseWidget(widget)
    ns.OptionsLifecycle.ReleaseWidget(widget)
    PUI_OWNED_WIDGETS[widget] = nil
    optionsFeedLayouts[widget] = nil
    if widget.type == "ColorPicker" then ns.ColorControls.Release(widget) end
    if widget.__puiDisabledHover then widget.__puiDisabledHover:Hide() end
    AceHooks.HideDisabledTooltip(widget)

    widget.__puiAceGUIOwnershipSerial = (widget.__puiAceGUIOwnershipSerial or 0) + 1
    widget.__puiAceGUIOwnedByPleebUI = nil
    widget.__puiCreatedWidgetInitialized = nil
    widget.__puiACDHostContainer = nil

    if widget.frame then
      widget.frame.__puiAceGUIOwnedByPleebUI = nil
      widget.frame.__puiACDHostContainer = nil
    end

    if widget.content then
      widget.content.__puiAceGUIOwnedByPleebUI = nil
      widget.content.__puiACDHostContainer = nil
    end

    ns.Theme.ReleaseCreatedWidget(widget)
    ns.Theme.ReleaseWidgetRowBackground(widget)

    widget.__puiWrapLabel = nil
    widget.__puiWidgetRowIndex = nil
    widget.__puiWidgetRowStamp = nil
    widget.__puiWidgetBoxHeight = nil
    widget.__puiResolvedLSMFontList = nil
    widget.__puiDropdownValueText = nil
    widget.__puiDropdownRefreshStatusbar = nil
    widget.__puiDropdownLayoutStateApplied = nil
    widget.__puiDropdownGeometryApplied = nil
    widget.__puiRegularDropdownGeometryApplied = nil
    widget.__puiLSMDropdownGeometryApplied = nil
    widget.__puiCheckboxControlType = nil
    widget.__puiGroupHeaderOffset = nil
    widget.__puiScrollTargetMargin = nil
    widget.__puiLastTreeResizeWidth = nil
    widget.__puiLastTreeNativeRows = nil
    widget.__puiLastTreePCMRows = nil
    if widget.__puiTreePixelScroll and widget.__puiTreeViewport then
      for index, button in ipairs(widget.buttons) do
        if button:GetParent() == widget.__puiTreeViewport then
          button:SetParent(widget.treeframe)
          button:SetHeight(18)
          button:ClearAllPoints()
          if index == 1 then
            button:SetPoint("TOPLEFT", widget.treeframe, "TOPLEFT", 0, -10)
            button:SetPoint("TOPRIGHT", widget.treeframe, "TOPRIGHT", widget.showscroll and -22 or 0, -10)
          else
            button:SetPoint("TOPLEFT", widget.buttons[index - 1], "BOTTOMLEFT", 0, 0)
            button:SetPoint("RIGHT", widget.buttons[1], "RIGHT", 0, 0)
          end
          button.__puiTreeButtonLayoutKey = nil
        end
      end
      widget.__puiTreeViewport:Hide()
    end
    widget.__puiBlizzardTree = nil
    widget.__puiTreePixelScroll = nil
    widget.__puiTreeSmoothScroll = nil
    widget.__puiTreeRenderedRow = nil
    widget.__puiTreeNativeScroll = nil
    widget.__puiTreeSliderUpdating = nil
    if widget.__puiTreeSmoothInputHooked then
      widget.scrollbar:SetValueStep(1)
      widget.scrollbar.scrollStep = nil
      widget.scrollbar:GetThumbTexture():SetHeight(ns.Theme.GetOptionsPointerTargetSize(24))
    end
  end
  ClearOwnership = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > ClearOwnership", ClearOwnership)


  local function IsPleebUIOwner(owner)
    if not owner then
      return false
    end

    return owner:GetUserData("appName") == "PleebUI"
      or owner.__puiACDHostContainer == true
      or owner.__puiAceGUIOwnedByPleebUI == true
      or owner.frame.__puiACDHostContainer == true
      or owner.frame.__puiAceGUIOwnedByPleebUI == true
      or (owner.content and owner.content.__puiAceGUIOwnedByPleebUI == true)
  end
  IsPleebUIOwner = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > IsPleebUIOwner", IsPleebUIOwner)


  local function InitializeCreatedWidget(widget)
    if not widget.__puiCreatedWidgetLease then
      widget.__puiAceGUIOwnershipSerial = (widget.__puiAceGUIOwnershipSerial or 0) + 1
    end

    widget.__puiAceGUIOwnedByPleebUI = true
    widget.frame.__puiAceGUIOwnedByPleebUI = true
    PUI_OWNED_WIDGETS[widget] = true
    InstallDisabledHover(widget)
    ns.KeyboardNavigation.RegisterWidget(widget)
    ns.KeyboardNavigation.QueueRestore()

    if PUI_SELF_OWNED_WIDGET_TYPES[widget.type] then
      widget.__puiCreatedWidgetInitialized = true
      ns.Theme.ApplyCreatedWidgetSizing(widget)
      widget:RefreshTheme()
      ns.Theme.ApplyWidgetRowBackground(widget)
      return
    end

    if widget.type == "TreeGroup" then
      ns.Theme.LinkTreeRows(widget)
    end
    ns.Theme.BeginCreatedWidgetLease(widget)
    ns.Theme.InitializeCreatedWidget(widget)
    ns.OptionsMotion.BindGroup(widget)
    if widget.type == "DropdownGroup" and not widget.__puiGroupSelectionHooked then
      widget.__puiGroupSelectionHooked = true
      local originalOnWidthSet = widget.OnWidthSet
      local originalOnHeightSet = widget.OnHeightSet
      local originalLayoutFinished = widget.LayoutFinished
      local originalSetTitle = widget.SetTitle
      widget.OnWidthSet = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > InitializeCreatedWidget > widget.OnWidthSet", function(self, width)
        originalOnWidthSet(self, width)
        local user = self:GetUserDataTable()
        local headerHeight = 26
        if self.__puiAceGUIOwnedByPleebUI == true and user.appName == "PleebUI"
          and user.path and user.path[1] == "CooldownManager" and user.path[4] == "entries"
        then
          self.titletext:SetText("")
          self.dropdown:SetLabel("Spell or item")
          ns.Theme.WidgetSkins.Dropdown(self.dropdown)
          self.dropdown.frame:ClearAllPoints()
          self.dropdown.frame:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, 0)
          self:SetDropdownWidth(math.min(420, math.max(1, (width - 26) * 0.65)))
          headerHeight = self.dropdown.frame:GetHeight() + 8
        end
        self.__puiGroupHeaderOffset = headerHeight - 26
        self.border:ClearAllPoints()
        self.border:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -headerHeight)
        self.border:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", 0, 3)
        self:OnHeightSet(self.frame:GetHeight())
      end)
      widget.OnHeightSet = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > InitializeCreatedWidget > widget.OnHeightSet", function(self, height)
        originalOnHeightSet(self, height - (self.__puiGroupHeaderOffset or 0))
      end)
      widget.LayoutFinished = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > InitializeCreatedWidget > widget.LayoutFinished", function(self, width, height)
        originalLayoutFinished(self, width, (height or 0) + (self.__puiGroupHeaderOffset or 0))
      end)
      widget.SetTitle = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > InitializeCreatedWidget > widget.SetTitle", function(self, title)
        originalSetTitle(self, title)
        self:OnWidthSet(self.frame:GetWidth())
      end)
      local dropdown = widget.dropdown
      local selectedGroup = dropdown.events.OnValueChanged
      dropdown:SetCallback("OnValueChanged", PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > InitializeCreatedWidget > dropdown.SetCallback OnValueChanged", function(control, event, value)
        local owner = control.parentgroup
        local user = owner:GetUserDataTable()
        if owner.__puiAceGUIOwnedByPleebUI == true
          and user.appName == "PleebUI" and user.path and user.path[1] == "CooldownManager"
          and not ns.Addon:HandleOptionsGroupSelection(owner, value)
        then
          return
        end
        selectedGroup(control, event, value)
      end))
    end
  end
  InitializeCreatedWidget = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > InitializeCreatedWidget", InitializeCreatedWidget)


  function AceHooks.TakeOwnership(widget)
    if not widget then
      return false
    end

    InitializeCreatedWidget(widget)
    return true
  end
  AceHooks.TakeOwnership = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > AceHooks.TakeOwnership", AceHooks.TakeOwnership)


  local originalRelease = AceGUI.Release
  AceGUI.Release = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > AceGUI.Release", function(gui, widget)
    local wasQueuedForRelease = widget and widget.isQueuedForRelease

    if widget
      and not widget.isQueuedForRelease
      and (
        widget.__puiAceGUIOwnedByPleebUI == true
        or widget.__puiCreatedWidgetInitialized == true
        or widget.__puiACDHostContainer == true
      )
    then
      if widget.children then
        widget:PauseLayout()
      end
      ClearOwnership(widget)
    end

    local result = originalRelease(gui, widget)
    if widget and not wasQueuedForRelease then
      widget.parent = nil
    end
    return result
  end)

  local function PrepareChildOwnership(parent, child)
    local ownedByPleebUI = IsPleebUIOwner(parent)

    if ownedByPleebUI then
      if optionsFeedDepth > 0 then
        PauseOptionsFeedLayout(parent)
        PauseOptionsFeedLayout(child)
      end
      AceHooks.TakeOwnership(child)
    elseif child.__puiAceGUIOwnedByPleebUI == true
      or child.__puiCreatedWidgetInitialized == true
    then
      ClearOwnership(child)
    end
  end
  PrepareChildOwnership = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > PrepareChildOwnership", PrepareChildOwnership)


  local widgetContainerBase = AceGUI.WidgetContainerBase
  local originalReleaseChildren = widgetContainerBase.ReleaseChildren
  widgetContainerBase.ReleaseChildren = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > widgetContainerBase.ReleaseChildren", function(self)
    local ownedByPleebUI = IsPleebUIOwner(self)
    if ownedByPleebUI then ns.OptionsLifecycle.ReleaseWidget(self) end
    if not ownedByPleebUI or self.LayoutPaused then
      return originalReleaseChildren(self)
    end

    -- Parent restoration can resize content while the child list is being cleared.
    self:PauseLayout()
    originalReleaseChildren(self)
    self:ResumeLayout()
  end)
  local originalPerformLayout = widgetContainerBase.PerformLayout
  widgetContainerBase.PerformLayout = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > widgetContainerBase.PerformLayout", function(self)
    if self.__puiAceGUIOwnedByPleebUI == true and not self.LayoutPaused then
      ns.OptionsUI.ApplyColumnWidths(self)
    end
    return originalPerformLayout(self)
  end)
  local originalAddChild = widgetContainerBase.AddChild
  widgetContainerBase.AddChild = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > widgetContainerBase.AddChild", function(self, child, beforeWidget)
    PrepareChildOwnership(self, child)
    return originalAddChild(self, child, beforeWidget)
  end)

  local originalAddChildren = widgetContainerBase.AddChildren
  widgetContainerBase.AddChildren = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceGUIHooks > widgetContainerBase.AddChildren", function(self, ...)
    for i = 1, select("#", ...) do
      PrepareChildOwnership(self, select(i, ...))
    end

    return originalAddChildren(self, ...)
  end)
end
_PUI_InstallAceGUIHooks = PUI_OptionsProfiler:Def("_PUI_InstallAceGUIHooks", _PUI_InstallAceGUIHooks)


local aceConfigDialogHookedMinor

local function _PUI_InstallAceConfigDialogHooks()
  local AceConfigDialog, minor = LibStub("AceConfigDialog-3.0")
  if aceConfigDialogHookedMinor == minor then return end

  _PUI_InstallOptionsTooltipHook(AceConfigDialog.tooltip)

  local originalFeedGroup = AceConfigDialog.FeedGroup
  AceConfigDialog.FeedGroup = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceConfigDialogHooks > AceConfigDialog.FeedGroup", function(dialog, appName, options, container, rootframe, path, ...)
    if appName ~= "PleebUI" then
      return originalFeedGroup(dialog, appName, options, container, rootframe, path, ...)
    end

    options = ns.OptionsLifecycle.PrepareFeed(options, rootframe, path)
    optionsFeedDepth = optionsFeedDepth + 1
    PauseOptionsFeedLayout(container)
    local result = originalFeedGroup(dialog, appName, options, container, rootframe, path, ...)
    ns.OptionsLifecycle.RecordGroup(rootframe, container, path, ...)
    optionsFeedDepth = optionsFeedDepth - 1

    if optionsFeedDepth == 0 then
      for widget in pairs(optionsFeedLayouts) do
        optionsFeedLayouts[widget] = nil
        -- FeedOptions resumes populated groups; outer hosts still need a final layout.
        if widget.LayoutPaused then
          widget:ResumeLayout()
          widget:DoLayout()
        end
      end
      ns.OptionsLifecycle.Bind(rootframe)
    end
    return result
  end)

  hooksecurefunc(AceConfigDialog, "ConfigTableChanged", PUI_OptionsProfiler:DefCallback("_PUI_InstallAceConfigDialogHooks > hooksecurefunc ConfigTableChanged", function(_, _, appName)
    if appName == "PleebUI" then ns.OptionsLifecycle.RefreshModel() end
  end))

  local originalOpen = AceConfigDialog.Open
  AceConfigDialog.Open = PUI_OptionsProfiler:DefCallback("_PUI_InstallAceConfigDialogHooks > AceConfigDialog.Open", function(dialog, appName, container, ...)
    if ns.OptionsLifecycle.RequestRefresh(dialog, appName, container, ...) then
      return
    end
    if appName == "PleebUI" then
      ns.Theme.ResetWidgetRowBackgrounds()
    end

    return originalOpen(dialog, appName, container, ...)
  end)
  aceConfigDialogHookedMinor = minor
end
_PUI_InstallAceConfigDialogHooks = PUI_OptionsProfiler:Def("_PUI_InstallAceConfigDialogHooks", _PUI_InstallAceConfigDialogHooks)


function AceHooks.RefreshOwnedWidgets()
  ns.KeyboardNavigation.QueueRestore()
  for _, tooltip in ipairs({ LibStub("AceGUI-3.0").tooltip, LibStub("AceConfigDialog-3.0").tooltip }) do
    if not tooltip:IsForbidden() and tooltip:IsShown() then
      _PUI_RefreshOptionsTooltip(tooltip)
    end
  end
  for widget in pairs(PUI_OWNED_WIDGETS) do
    if widget.__puiAceGUIOwnedByPleebUI == true and widget.isQueuedForRelease ~= true then
      ns.Theme.ApplyCreatedWidgetSizing(widget)
      if PUI_SELF_OWNED_WIDGET_TYPES[widget.type] then
        widget:RefreshTheme()
      else
        ns.Theme.ApplyAce3Skin(widget)
        ns.Theme.ApplyCreatedWidgetFonts(widget)
      end

      ns.Theme.ApplyWidgetRowBackground(widget)
    end
  end
end
AceHooks.RefreshOwnedWidgets = PUI_OptionsProfiler:Def("AceHooks.RefreshOwnedWidgets", AceHooks.RefreshOwnedWidgets)


function AceHooks.Install()
  _PUI_InstallAceGUIHooks()
  _PUI_InstallAceConfigDialogHooks()

  -- A library upgrade replaces the dialog methods on the existing library table.
  local addonLoadFrame = CreateFrame("Frame")
  addonLoadFrame:SetScript("OnEvent", _PUI_InstallAceConfigDialogHooks)
  addonLoadFrame:RegisterEvent("ADDON_LOADED")
end
AceHooks.Install = PUI_OptionsProfiler:Def("AceHooks.Install", AceHooks.Install)
