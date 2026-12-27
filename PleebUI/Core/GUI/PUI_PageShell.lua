local _, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local PageShell = {}
ns.PageShell = PageShell

local CreateFrame = CreateFrame
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local tonumber = tonumber
local type = type

local Theme = ns.Theme
local Pixel = ns.Pixel
local AceGUI = LibStub("AceGUI-3.0")

local PUI_PAGE_HEADER_HEIGHT = 78
local PUI_PAGE_GAP = 10
local PUI_PREVIEW_MIN_HEIGHT = 140
local PUI_PREVIEW_CONTENT_MIN_HEIGHT = 120

local function CreateOptionsGroup()
  local frame = CreateFrame("Frame", nil, UIParent)
  local content = CreateFrame("Frame", nil, frame)
  content:SetAllPoints(frame)

  local widget = {
    type = "PUI_OptionsGroup",
    frame = frame,
    content = content,
  }

  function widget:OnAcquire()
    self:SetWidth(300)
    self:SetHeight(100)
  end
  widget.OnAcquire = PUI_OptionsProfiler:DefCallback("CreateOptionsGroup > widget.OnAcquire", widget.OnAcquire)


  function widget:OnWidthSet(width)
    self.content.width = width
  end
  widget.OnWidthSet = PUI_OptionsProfiler:DefCallback("CreateOptionsGroup > widget.OnWidthSet", widget.OnWidthSet)


  function widget:OnHeightSet(height)
    self.content.height = height
  end
  widget.OnHeightSet = PUI_OptionsProfiler:DefCallback("CreateOptionsGroup > widget.OnHeightSet", widget.OnHeightSet)


  return AceGUI:RegisterAsContainer(widget)
end
CreateOptionsGroup = PUI_OptionsProfiler:Def("CreateOptionsGroup", CreateOptionsGroup)


-- SimpleGroup deliberately opts out of AceConfig's automatic scroll container.
AceGUI:RegisterWidgetType("PUI_OptionsGroup", CreateOptionsGroup, 1)

local function PUI_PageShell_ApplyBackdrop(frame, bgColor, borderColor, edge)
  Theme.SetSquareBackdrop(frame, {
    bg = bgColor,
    border = borderColor,
  }, edge)
end
PUI_PageShell_ApplyBackdrop = PUI_OptionsProfiler:Def("PUI_PageShell_ApplyBackdrop", PUI_PageShell_ApplyBackdrop)


local function PUI_PageShell_ClearHostChildren(host, preserve)
  for _, child in ipairs({ host:GetChildren() }) do
    if child ~= preserve then
      child:Hide()
      child:ClearAllPoints()
      child:SetParent(nil)
    end
  end

  for _, region in ipairs({ host:GetRegions() }) do
    if region ~= preserve then
      region:Hide()
      region:ClearAllPoints()
      region:SetParent(nil)
    end
  end
end
PUI_PageShell_ClearHostChildren = PUI_OptionsProfiler:Def("PUI_PageShell_ClearHostChildren", PUI_PageShell_ClearHostChildren)


local function PUI_PageShell_GetBodyHeight(self)
  local height = tonumber(self.body:GetHeight()) or 0

  if height <= 2 then
    height = tonumber(self:GetHeight()) or 0
  end

  if height <= 2 then
    height = 520
  end

  return height
end
PUI_PageShell_GetBodyHeight = PUI_OptionsProfiler:Def("PUI_PageShell_GetBodyHeight", PUI_PageShell_GetBodyHeight)


local function PUI_PageShell_GetPreviewHeightBounds(self)
  local reservedHeight = PUI_PREVIEW_CONTENT_MIN_HEIGHT

  if self.__puiTitleText ~= ""
    or self.__puiDescriptionText ~= ""
    or self.__puiHelpText ~= ""
    or self.headerActions:IsShown()
  then
    reservedHeight = reservedHeight + math_max(PUI_PAGE_HEADER_HEIGHT, self.header:GetHeight()) + PUI_PAGE_GAP
  end

  if self.stickyStrip:IsShown() then
    reservedHeight = reservedHeight
      + (tonumber(self.stickyStrip.__puiDesiredHeight) or 36)
      + PUI_PAGE_GAP
  end

  reservedHeight = reservedHeight + PUI_PAGE_GAP

  return PUI_PREVIEW_MIN_HEIGHT,
    math_max(
      PUI_PREVIEW_MIN_HEIGHT,
      math_floor(PUI_PageShell_GetBodyHeight(self) - reservedHeight + 0.5)
    )
end
PUI_PageShell_GetPreviewHeightBounds = PUI_OptionsProfiler:Def("PUI_PageShell_GetPreviewHeightBounds", PUI_PageShell_GetPreviewHeightBounds)


local function PUI_PageShell_UpdatePreviewHeight(self)
  local minimumHeight, maximumHeight = PUI_PageShell_GetPreviewHeightBounds(self)
  local height = math_floor(math_min(maximumHeight, math_max(minimumHeight, self.__puiPreviewRequestedHeight)) + 0.5)
  local changed = self.__puiPreviewHeight ~= height

  self.__puiPreviewHeight = height
  return changed
end
PUI_PageShell_UpdatePreviewHeight = PUI_OptionsProfiler:Def("PUI_PageShell_UpdatePreviewHeight", PUI_PageShell_UpdatePreviewHeight)


local function PUI_PageShell_SyncACDContainer(self)
  local parent = self.acdHost
  local container = self.acdContainer

  if not container then
    return
  end

  if container.frame.__puiACDAnchorParent ~= parent then
    container.frame:ClearAllPoints()
    Pixel.Point(container.frame, "TOPLEFT", parent, "TOPLEFT", 0, 0)
    Pixel.Point(container.frame, "BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    container.frame.__puiACDAnchorParent = parent
  end

  container.frame:SetClipsChildren(true)
end
PUI_PageShell_SyncACDContainer = PUI_OptionsProfiler:Def("PUI_PageShell_SyncACDContainer", PUI_PageShell_SyncACDContainer)


local function PUI_PageShell_RebuildLayout(self)
  if self.__puiLayoutBuilding then
    return
  end

  self.__puiLayoutBuilding = true

  local hasTitle = self.__puiTitleText ~= ""
  local hasDescription = self.__puiDescriptionText ~= ""
  local hasHelp = self.__puiHelpText ~= ""
  local hasHeaderActions = self.headerActions:IsShown()
  local hasSticky = self.stickyStrip:IsShown()
  local showPreview = self.previewDock:IsShown()
  local gap = PUI_PAGE_GAP
  local shellLevel = self:GetFrameLevel()

  self.body:SetFrameLevel(shellLevel + 2)
  self.header:SetFrameLevel(shellLevel + 10)
  self.stickyStrip:SetFrameLevel(shellLevel + 12)
  self.contentHost:SetFrameLevel(shellLevel + 14)
  self.nativeHost:SetFrameLevel(shellLevel + 15)
  self.previewDock:SetFrameLevel(shellLevel + 60)
  self.previewHost:SetFrameLevel(shellLevel + 61)
  self.headerActions:SetFrameLevel(shellLevel + 80)

  self.body:SetParent(self)
  self.body:ClearAllPoints()
  Pixel.Point(self.body, "TOPLEFT", self, "TOPLEFT", 0, 0)
  Pixel.Point(self.body, "BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
  self.body:Show()

  self.contentHost:ClearAllPoints()
  self.header:ClearAllPoints()
  self.stickyStrip:ClearAllPoints()

  local stickyHeight = tonumber(self.stickyStrip.__puiDesiredHeight) or 36
  local tabsBeforeHeader = hasSticky and self.__puiTabsBeforeHeader == true
  local headerOffset = tabsBeforeHeader and (stickyHeight + gap) or 0
  Pixel.Point(self.header, "TOPLEFT", self.body, "TOPLEFT", 0, -headerOffset)
  Pixel.Point(self.header, "TOPRIGHT", self.body, "TOPRIGHT", 0, -headerOffset)

  local textRightInset = hasHeaderActions and 190 or 16

  self.title:ClearAllPoints()
  Pixel.Point(self.title, "TOPLEFT", self.header, "TOPLEFT", 16, -9)
  Pixel.Point(self.title, "TOPRIGHT", self.header, "TOPRIGHT", -textRightInset, -9)
  Pixel.Height(self.title, math_max(20, self.title:GetStringHeight() + 2))

  self.description:ClearAllPoints()
  if hasTitle then
    Pixel.Point(self.description, "TOPLEFT", self.title, "BOTTOMLEFT", 0, -1)
    Pixel.Point(self.description, "TOPRIGHT", self.title, "BOTTOMRIGHT", 0, -1)
  else
    Pixel.Point(self.description, "TOPLEFT", self.header, "TOPLEFT", 16, -9)
    Pixel.Point(self.description, "TOPRIGHT", self.header, "TOPRIGHT", -textRightInset, -9)
  end
  Pixel.Height(self.description, math_max(16, self.description:GetStringHeight() + 2))

  self.helpLine:ClearAllPoints()
  if hasDescription then
    Pixel.Point(self.helpLine, "TOPLEFT", self.description, "BOTTOMLEFT", 0, -1)
    Pixel.Point(self.helpLine, "TOPRIGHT", self.description, "BOTTOMRIGHT", 0, -1)
  elseif hasTitle then
    Pixel.Point(self.helpLine, "TOPLEFT", self.title, "BOTTOMLEFT", 0, -1)
    Pixel.Point(self.helpLine, "TOPRIGHT", self.title, "BOTTOMRIGHT", 0, -1)
  else
    Pixel.Point(self.helpLine, "TOPLEFT", self.header, "TOPLEFT", 16, -9)
    Pixel.Point(self.helpLine, "TOPRIGHT", self.header, "TOPRIGHT", -textRightInset, -9)
  end
  Pixel.Height(self.helpLine, math_max(14, self.helpLine:GetStringHeight() + 2))

  self.headerActions:ClearAllPoints()
  Pixel.Point(self.headerActions, "TOPRIGHT", self.header, "TOPRIGHT", -16, -10)
  Pixel.Size(self.headerActions, 160, 22)

  local headerHeight = 0

  if hasTitle or hasDescription or hasHelp or hasHeaderActions then
    local textHeight = 0

    if hasTitle then
      textHeight = textHeight + self.title:GetHeight() + 1
    end

    if hasDescription then
      textHeight = textHeight + self.description:GetHeight() + 1
    end

    if hasHelp then
      textHeight = textHeight + self.helpLine:GetHeight() + 1
    end

    headerHeight = math_max(PUI_PAGE_HEADER_HEIGHT, textHeight + 18)
  end

  if headerHeight > 0 then
    Pixel.Height(self.header, headerHeight)
    self.header:Show()
  else
    Pixel.Height(self.header, 1)
    self.header:Hide()
  end

  local contentTopOffset = headerOffset
  if self.header:IsShown() then
    contentTopOffset = contentTopOffset + headerHeight + gap
  end

  Pixel.Height(self.stickyStrip, stickyHeight)

  if hasSticky then
    local stickyOffset = tabsBeforeHeader and 0 or contentTopOffset
    Pixel.Point(self.stickyStrip, "TOPLEFT", self.body, "TOPLEFT", 0, -stickyOffset)
    Pixel.Point(self.stickyStrip, "TOPRIGHT", self.body, "TOPRIGHT", 0, -stickyOffset)
    self.stickyStrip:Show()
    if not tabsBeforeHeader then contentTopOffset = contentTopOffset + stickyHeight + gap end
  else
    self.stickyStrip:Hide()
  end

  local previewHeight = self.__puiPreviewHeight
  Pixel.Height(self.previewDock, previewHeight)

  if showPreview then
    local previewAnchorOffsetY = -contentTopOffset

    if self.__puiPreviewAnchorOffsetY ~= previewAnchorOffsetY then
      self.previewDock:ClearAllPoints()
      Pixel.Point(self.previewDock, "TOPLEFT", self.body, "TOPLEFT", 0, previewAnchorOffsetY)
      Pixel.Point(self.previewDock, "TOPRIGHT", self.body, "TOPRIGHT", 0, previewAnchorOffsetY)
      self.__puiPreviewAnchorOffsetY = previewAnchorOffsetY
    end

    self.previewDock:Show()
    contentTopOffset = contentTopOffset + previewHeight + gap
  else
    self.previewDock:Hide()
  end

  Pixel.Point(self.contentHost, "TOPLEFT", self.body, "TOPLEFT", 0, -contentTopOffset)
  Pixel.Point(self.contentHost, "TOPRIGHT", self.body, "TOPRIGHT", 0, -contentTopOffset)
  Pixel.Point(self.contentHost, "BOTTOMRIGHT", self.body, "BOTTOMRIGHT", 0, 0)
  self.contentHost:Show()

  self.acdHost:ClearAllPoints()
  Pixel.Point(self.acdHost, "TOPLEFT", self.contentHost, "TOPLEFT", 10, -10)
  Pixel.Point(self.acdHost, "BOTTOMRIGHT", self.contentHost, "BOTTOMRIGHT", -10, 10)
  self.acdHost:SetClipsChildren(true)

  self.nativeHost:ClearAllPoints()
  Pixel.Point(self.nativeHost, "TOPLEFT", self.contentHost, "TOPLEFT", 10, -10)
  Pixel.Point(self.nativeHost, "BOTTOMRIGHT", self.contentHost, "BOTTOMRIGHT", -10, 10)
  self.nativeHost:SetClipsChildren(true)

  PUI_PageShell_SyncACDContainer(self)

  self.__puiLayoutDirty = nil
  self.__puiACDContainerLayoutReady = true
  self.__puiLayoutBuilding = nil
end
PUI_PageShell_RebuildLayout = PUI_OptionsProfiler:Def("PUI_PageShell_RebuildLayout", PUI_PageShell_RebuildLayout)


local function PUI_PageShell_RequestLayout(self)
  if self.__puiLayoutSuspended then
    self.__puiLayoutDirty = true
    return
  end

  self.__puiLayoutDirty = nil
  PUI_PageShell_RebuildLayout(self)
end
PUI_PageShell_RequestLayout = PUI_OptionsProfiler:Def("PUI_PageShell_RequestLayout", PUI_PageShell_RequestLayout)



local function PUI_PageShell_RefreshTheme(self)
  local colors = Theme.GetColors()
  local edge = Theme.GetEdgeSize()
  local textColor = colors.text

  PUI_PageShell_ApplyBackdrop(self.header, colors.background, colors.border, edge)
  PUI_PageShell_ApplyBackdrop(self.stickyStrip, colors.background, colors.border, edge)
  PUI_PageShell_ApplyBackdrop(self.previewDock, colors.background, colors.border, edge)
  PUI_PageShell_ApplyBackdrop(self.contentHost, colors.background, colors.border, edge)


  Theme.ApplyFont(self.title, "title", 16)
  Theme.ApplyFont(self.description, "body", 12)
  Theme.ApplyFont(self.helpLine, "body", 11)

  self.title:SetTextColor(textColor[1], textColor[2], textColor[3], textColor[4])
  self.description:SetTextColor(textColor[1], textColor[2], textColor[3], textColor[4] * 0.90)
  self.helpLine:SetTextColor(textColor[1], textColor[2], textColor[3], textColor[4] * 0.85)
end
PUI_PageShell_RefreshTheme = PUI_OptionsProfiler:Def("PUI_PageShell_RefreshTheme", PUI_PageShell_RefreshTheme)


function PageShell.Create(parent)
  local shell = CreateFrame("Frame", nil, parent)
  Pixel.AllPoints(shell, parent)

  shell.body = CreateFrame("Frame", nil, shell)

  shell.contentHeader = CreateFrame("Frame", nil, shell.body)
  shell.topTabBar = CreateFrame("Frame", nil, shell.body)
  shell.previewDock = CreateFrame("Frame", nil, shell.body)
  shell.scrollContent = CreateFrame("Frame", nil, shell.body)
  shell.acdHost = CreateFrame("Frame", nil, shell.scrollContent)
  shell.nativeHost = CreateFrame("Frame", nil, shell.scrollContent)

  shell.scrollContent.__puiACDHostContainer = true
  shell.scrollContent.__puiAceGUIOwnedByPleebUI = true
  shell.acdHost.__puiACDHostContainer = true
  shell.acdHost.__puiAceGUIOwnedByPleebUI = true

  shell.header = shell.contentHeader
  shell.stickyStrip = shell.topTabBar
  shell.contentHost = shell.scrollContent

  shell.title = shell.header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  shell.title.__puiOptionsFontOwned = true
  shell.title:SetJustifyH("LEFT")
  shell.title:SetJustifyV("MIDDLE")

  shell.description = shell.header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  shell.description.__puiOptionsFontOwned = true
  shell.description:SetJustifyH("LEFT")
  shell.description:SetJustifyV("MIDDLE")
  shell.description:SetWordWrap(false)

  shell.helpLine = shell.header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  shell.helpLine.__puiOptionsFontOwned = true
  shell.helpLine:SetJustifyH("LEFT")
  shell.helpLine:SetJustifyV("MIDDLE")
  shell.helpLine:SetWordWrap(false)

  shell.headerActions = CreateFrame("Frame", nil, shell.header)
  shell.headerActions:Hide()
  shell.header:SetClipsChildren(true)

  Pixel.Point(shell.contentHost, "TOPLEFT", shell.body, "TOPLEFT", 0, 0)
  Pixel.Point(shell.contentHost, "TOPRIGHT", shell.body, "TOPRIGHT", 0, 0)
  Pixel.Height(shell.contentHost, 1)
  shell.contentHost:SetClipsChildren(true)
  shell.contentHost:Show()

  Pixel.Point(shell.acdHost, "TOPLEFT", shell.contentHost, "TOPLEFT", 10, -10)
  Pixel.Point(shell.acdHost, "TOPRIGHT", shell.contentHost, "TOPRIGHT", -10, -10)
  Pixel.Height(shell.acdHost, 1)
  shell.acdHost:SetClipsChildren(true)
  shell.acdHost:Show()

  Pixel.Point(shell.nativeHost, "TOPLEFT", shell.contentHost, "TOPLEFT", 10, -10)
  Pixel.Point(shell.nativeHost, "TOPRIGHT", shell.contentHost, "TOPRIGHT", -10, -10)
  Pixel.Height(shell.nativeHost, 1)
  shell.nativeHost:SetClipsChildren(true)
  shell.nativeHost:Hide()

  shell.previewHost = CreateFrame("Frame", nil, shell.previewDock)
  Pixel.Point(shell.previewHost, "TOPLEFT", shell.previewDock, "TOPLEFT", 0, 0)
  Pixel.Point(shell.previewHost, "BOTTOMRIGHT", shell.previewDock, "BOTTOMRIGHT", 0, 0)



  shell.__puiTitleText = ""
  shell.__puiDescriptionText = ""
  shell.__puiHelpText = ""
  shell.__puiPreviewWidth = 280
  shell.__puiPreviewHeight = 168
  shell.__puiPreviewRequestedHeight = 168

  shell.body:SetScript("OnSizeChanged", PUI_OptionsProfiler:DefCallback("PageShell.Create > body.SetScript OnSizeChanged", function()
    if shell.__puiLayoutBuilding or not shell.previewDock:IsShown() then
      return
    end

    if PUI_PageShell_UpdatePreviewHeight(shell) then
      PUI_PageShell_RequestLayout(shell)
    end
  end))

  PUI_PageShell_RefreshTheme(shell)

  function shell:RefreshTheme()
    PUI_PageShell_RefreshTheme(self)
    PUI_PageShell_RequestLayout(self)
  end
  shell.RefreshTheme = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.RefreshTheme", shell.RefreshTheme)


  function shell:SetTitle(text)
    local shown = text ~= ""
    if self.__puiTitleText == text and self.title:IsShown() == shown then
      return
    end

    self.__puiTitleText = text
    self.title:SetText(text)
    self.title:SetShown(shown)
    PUI_PageShell_RequestLayout(self)
  end
  shell.SetTitle = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetTitle", shell.SetTitle)


  function shell:SetDescription(text)
    local shown = text ~= ""
    if self.__puiDescriptionText == text and self.description:IsShown() == shown then
      return
    end

    self.__puiDescriptionText = text
    self.description:SetText(text)
    self.description:SetShown(shown)
    PUI_PageShell_RequestLayout(self)
  end
  shell.SetDescription = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetDescription", shell.SetDescription)


  function shell:SetHelpText(text)
    local shown = text ~= ""
    if self.__puiHelpText == text and self.helpLine:IsShown() == shown then
      return
    end

    self.__puiHelpText = text
    self.helpLine:SetText(text)
    self.helpLine:SetShown(shown)
    PUI_PageShell_RequestLayout(self)
  end
  shell.SetHelpText = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetHelpText", shell.SetHelpText)



  function shell:BeginLayoutBatch()
    self.__puiLayoutBatchDepth = (self.__puiLayoutBatchDepth or 0) + 1
    self.__puiLayoutSuspended = true
  end
  shell.BeginLayoutBatch = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.BeginLayoutBatch", shell.BeginLayoutBatch)


  function shell:EndLayoutBatch()
    local depth = (self.__puiLayoutBatchDepth or 1) - 1
    self.__puiLayoutBatchDepth = depth > 0 and depth or nil

    if self.__puiLayoutBatchDepth then
      return
    end

    self.__puiLayoutSuspended = nil

    if self.__puiLayoutDirty then
      self.__puiLayoutDirty = nil
      PUI_PageShell_RebuildLayout(self)
    end
  end
  shell.EndLayoutBatch = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.EndLayoutBatch", shell.EndLayoutBatch)


  function shell:GetACDContainer()
    if self.__puiLayoutDirty == true or self.__puiACDContainerLayoutReady ~= true then
      self.__puiLayoutDirty = nil
      PUI_PageShell_RebuildLayout(self)
    end

    local parent = self.acdHost
    local container = self.acdContainer

    self.nativeHost:Hide()
    self.acdHost:Show()

    if not container then
      container = AceGUI:Create("PUI_OptionsGroup")
      container.parent = nil
      container.__puiACDHostContainer = true
      container.__puiAceGUIOwnedByPleebUI = true
      container.frame.__puiACDHostContainer = true
      container.frame.__puiAceGUIOwnedByPleebUI = true
      container.content.__puiACDHostContainer = true
      container.content.__puiAceGUIOwnedByPleebUI = true
      container:SetLayout("Fill")
      container:SetAutoAdjustHeight(false)
      container:SetFullWidth(true)
      container:SetFullHeight(true)

      parent:SetClipsChildren(true)
      container.frame:SetParent(parent)
      container.frame.__puiACDAnchorParent = nil

      self.acdContainer = container
    end

    container.frame:SetFrameStrata(parent:GetFrameStrata())
    container.frame:SetFrameLevel(parent:GetFrameLevel() + 1)

    PUI_PageShell_SyncACDContainer(self)
    container.frame:Show()

    return container
  end
  shell.GetACDContainer = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.GetACDContainer", shell.GetACDContainer)


  function shell:GetNativeContentHost()
    if self.__puiLayoutDirty == true or self.__puiACDContainerLayoutReady ~= true then
      self.__puiLayoutDirty = nil
      PUI_PageShell_RebuildLayout(self)
    end

    if self.acdContainer then
      self.acdContainer:ReleaseChildren()
      self.acdContainer.frame:Hide()
    end

    self.acdHost:Hide()
    self.nativeHost:Show()
    return self.nativeHost
  end
  shell.GetNativeContentHost = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.GetNativeContentHost", shell.GetNativeContentHost)


  function shell:SetHeaderActionsShown(enabled)
    enabled = enabled == true

    if self.headerActions:IsShown() == enabled then
      return
    end

    self.headerActions:SetShown(enabled)
    PUI_PageShell_RequestLayout(self)
  end
  shell.SetHeaderActionsShown = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetHeaderActionsShown", shell.SetHeaderActionsShown)


  function shell:SetStickyShown(enabled)
    enabled = enabled == true

    if self.stickyStrip:IsShown() == enabled then
      return
    end

    self.stickyStrip:SetShown(enabled)
    PUI_PageShell_RequestLayout(self)
  end
  shell.SetStickyShown = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetStickyShown", shell.SetStickyShown)


  function shell:SetPreviewState(state)
    self.__puiPreviewState = type(state) == "table" and state or nil
  end
  shell.SetPreviewState = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetPreviewState", shell.SetPreviewState)


  function shell:GetPreviewState()
    return self.__puiPreviewState
  end
  shell.GetPreviewState = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.GetPreviewState", shell.GetPreviewState)


  function shell:SetPreviewShown(enabled, width, height)
    enabled = enabled == true

    local changed = self.previewDock:IsShown() ~= enabled
    if width ~= nil then
      changed = changed or self.__puiPreviewWidth ~= width
      self.__puiPreviewWidth = width
    end

    if height ~= nil then
      self.__puiPreviewRequestedHeight = height
      changed = PUI_PageShell_UpdatePreviewHeight(self) or changed
    end

    if not changed then
      return
    end

    self.previewDock:SetShown(enabled)
    PUI_PageShell_RequestLayout(self)
  end
  shell.SetPreviewShown = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.SetPreviewShown", shell.SetPreviewShown)


  function shell:Reset()
    local wasSuspended = self.__puiLayoutSuspended

    self.__puiLayoutSuspended = true
    self.__puiLayoutDirty = nil

    self:SetTitle("")
    self:SetDescription("")
    self:SetHelpText("")
    self:SetHeaderActionsShown(false)
    self:SetStickyShown(false)
    self:SetPreviewShown(false, self.__puiPreviewWidth)
    PUI_PageShell_ClearHostChildren(self.headerActions)
    PUI_PageShell_ClearHostChildren(self.stickyStrip)
    PUI_PageShell_ClearHostChildren(self.previewHost)
    PUI_PageShell_ClearHostChildren(self.acdHost, self.acdContainer and self.acdContainer.frame or nil)
    PUI_PageShell_ClearHostChildren(self.nativeHost)

    self.__puiLayoutSuspended = wasSuspended or nil
    PUI_PageShell_RequestLayout(self)
  end
  shell.Reset = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.Reset", shell.Reset)


  function shell:ResetPageContent(preserveSticky)
    local wasSuspended = self.__puiLayoutSuspended

    self.__puiLayoutSuspended = true
    self.__puiLayoutDirty = nil

    self:SetHeaderActionsShown(false)
    self:SetPreviewShown(false, self.__puiPreviewWidth)
    PUI_PageShell_ClearHostChildren(self.headerActions)
    PUI_PageShell_ClearHostChildren(self.previewHost)
    PUI_PageShell_ClearHostChildren(self.acdHost, self.acdContainer and self.acdContainer.frame or nil)
    PUI_PageShell_ClearHostChildren(self.nativeHost)

    if preserveSticky ~= true then
      self:SetStickyShown(false)
      PUI_PageShell_ClearHostChildren(self.stickyStrip)
    end

    self.__puiLayoutSuspended = wasSuspended or nil
    PUI_PageShell_RequestLayout(self)
  end
  shell.ResetPageContent = PUI_OptionsProfiler:DefCallback("PageShell.Create > shell.ResetPageContent", shell.ResetPageContent)



  shell.headerActions:Hide()
  shell.stickyStrip:Hide()
  shell.previewDock:Hide()
  shell.title:Hide()
  shell.description:Hide()
  shell.helpLine:Hide()

  PUI_PageShell_RebuildLayout(shell)

  return shell
end
PageShell.Create = PUI_OptionsProfiler:Def("PageShell.Create", PageShell.Create)


function PageShell.Ensure(parent)
  local shell = parent.__puiPageShell
  if shell then
    shell:SetParent(parent)
    shell:ClearAllPoints()
    Pixel.AllPoints(shell, parent)
    return shell
  end

  shell = PageShell.Create(parent)
  parent.__puiPageShell = shell
  return shell
end
PageShell.Ensure = PUI_OptionsProfiler:Def("PageShell.Ensure", PageShell.Ensure)
