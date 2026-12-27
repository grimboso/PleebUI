local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local OptionsUI = ns.OptionsUI
local PUI_OPTIONS_APP = OptionsUI.OPTIONS_APP
local _PUI_RefreshRootRegistryNav = OptionsUI.RefreshRootRegistryNav

local PUI_OPTIONS_WINDOW_DEFAULT_WIDTH = 1024
local PUI_OPTIONS_WINDOW_DEFAULT_HEIGHT = 768
local PUI_OPTIONS_WINDOW_MIN_WIDTH = 800
local PUI_OPTIONS_WINDOW_MIN_HEIGHT = 600
local PUI_OPTIONS_WINDOW_SCREEN_MARGIN = 50

local function _PUI_GetOptionsWindowDB()
  local globalPUI = Addon.db.global.pui
  globalPUI.optionsWindow = globalPUI.optionsWindow or {}
  return globalPUI.optionsWindow
end
_PUI_GetOptionsWindowDB = PUI_OptionsProfiler:Def("_PUI_GetOptionsWindowDB", _PUI_GetOptionsWindowDB)

local function _PUI_GetOptionsWindowSize()
  local db = _PUI_GetOptionsWindowDB()
  return tonumber(db.optionsWindowWidth) or PUI_OPTIONS_WINDOW_DEFAULT_WIDTH,
    tonumber(db.optionsWindowHeight) or PUI_OPTIONS_WINDOW_DEFAULT_HEIGHT
end
_PUI_GetOptionsWindowSize = PUI_OptionsProfiler:Def("_PUI_GetOptionsWindowSize", _PUI_GetOptionsWindowSize)

local function _PUI_GetOptionsWindowScreenSize(frame)
  frame = frame or Addon._OptionsWindow
  local parentScale = UIParent:GetEffectiveScale()
  local scale = frame and frame:GetEffectiveScale() or parentScale * ns.Theme.GetOptionsUIScale()
  local ratio = parentScale / scale
  return GetScreenWidth() * ratio, GetScreenHeight() * ratio, ratio
end
_PUI_GetOptionsWindowScreenSize = PUI_OptionsProfiler:Def("_PUI_GetOptionsWindowScreenSize", _PUI_GetOptionsWindowScreenSize)

function Addon:GetOptionsWindowResizeBounds(frame)
  local screenWidth, screenHeight, ratio = _PUI_GetOptionsWindowScreenSize(frame or self._OptionsWindow)
  local maxWidth = math.max(1, screenWidth - PUI_OPTIONS_WINDOW_SCREEN_MARGIN * ratio)
  local maxHeight = math.max(1, screenHeight - PUI_OPTIONS_WINDOW_SCREEN_MARGIN * ratio)
  local minWidth = math.min(PUI_OPTIONS_WINDOW_MIN_WIDTH, maxWidth)
  local minHeight = math.min(PUI_OPTIONS_WINDOW_MIN_HEIGHT, maxHeight)

  return minWidth, minHeight, maxWidth, maxHeight
end
Addon.GetOptionsWindowResizeBounds = PUI_OptionsProfiler:Def("Addon.GetOptionsWindowResizeBounds", Addon.GetOptionsWindowResizeBounds)

local function _PUI_GetDefaultOptionsWindowSize(frame)
  local width, height = _PUI_GetOptionsWindowSize()
  local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)

  width = math.max(minWidth, math.min(maxWidth, width))
  height = math.max(minHeight, math.min(maxHeight, height))

  return width, height
end
_PUI_GetDefaultOptionsWindowSize = PUI_OptionsProfiler:Def("_PUI_GetDefaultOptionsWindowSize", _PUI_GetDefaultOptionsWindowSize)

local function _PUI_ClampOptionsWindowBounds(width, height, frame)
  local defaultWidth, defaultHeight = _PUI_GetDefaultOptionsWindowSize(frame)
  local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)

  width = math.max(minWidth, math.min(maxWidth, tonumber(width) or defaultWidth))
  height = math.max(minHeight, math.min(maxHeight, tonumber(height) or defaultHeight))

  return width, height
end
_PUI_ClampOptionsWindowBounds = PUI_OptionsProfiler:Def("_PUI_ClampOptionsWindowBounds", _PUI_ClampOptionsWindowBounds)

local function _PUI_UpdateOptionsWindowSize(frame, appName)
  local minWidth, minHeight, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)

  if frame then
    frame:SetResizeBounds(minWidth, minHeight, maxWidth, maxHeight)
  end

  LibStub("AceConfigDialog-3.0"):SetDefaultSize(appName, _PUI_GetDefaultOptionsWindowSize(frame))
end
_PUI_UpdateOptionsWindowSize = PUI_OptionsProfiler:Def("_PUI_UpdateOptionsWindowSize", _PUI_UpdateOptionsWindowSize)

local function _PUI_SaveOptionsWindowState(frame)
  local db = _PUI_GetOptionsWindowDB()
  local width, height = _PUI_ClampOptionsWindowBounds(frame:GetWidth(), frame:GetHeight(), frame)

  db.optionsWindowWidth = width
  db.optionsWindowHeight = height
  local x, y = frame:GetCenter()
  if x and y then
    local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
    db.offsetX = x - screenWidth * 0.5
    db.offsetY = y - screenHeight * 0.5
  end
end
_PUI_SaveOptionsWindowState = PUI_OptionsProfiler:Def("_PUI_SaveOptionsWindowState", _PUI_SaveOptionsWindowState)

function Addon:GetOptionsWindowGeometry()
  local frame = self._OptionsWindow
  local db = _PUI_GetOptionsWindowDB()
  local width, height = _PUI_ClampOptionsWindowBounds(
    frame and frame:GetWidth() or db.optionsWindowWidth,
    frame and frame:GetHeight() or db.optionsWindowHeight, frame
  )
  local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
  local maxX = math.max(0, (screenWidth - width) * 0.5)
  local maxY = math.max(0, (screenHeight - height) * 0.5)
  local x, y = tonumber(db.offsetX) or 0, tonumber(db.offsetY) or 0
  if frame then
    local centerX, centerY = frame:GetCenter()
    if centerX and centerY then
      x = centerX - screenWidth * 0.5
      y = centerY - screenHeight * 0.5
    end
  end
  return width, height, math.max(-maxX, math.min(maxX, x)), math.max(-maxY, math.min(maxY, y)), maxX, maxY
end
Addon.GetOptionsWindowGeometry = PUI_OptionsProfiler:Def("Addon.GetOptionsWindowGeometry", Addon.GetOptionsWindowGeometry)

function Addon:PreviewOptionsWindowSize(width, height)
  local frame = self._OptionsWindow
  if not frame then
    return
  end

  width, height = _PUI_ClampOptionsWindowBounds(width or frame:GetWidth(), height or frame:GetHeight(), frame)
  frame:SetSize(width, height)

  local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
  local centerX, centerY = frame:GetCenter()
  if centerX < width * 0.5 or centerX > screenWidth - width * 0.5
    or centerY < height * 0.5 or centerY > screenHeight - height * 0.5
  then
    local _, _, x, y = self:GetOptionsWindowGeometry()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
  end
end
Addon.PreviewOptionsWindowSize = PUI_OptionsProfiler:Def("Addon.PreviewOptionsWindowSize", Addon.PreviewOptionsWindowSize)

function Addon:SetOptionsWindowGeometry(width, height, x, y)
  local currentWidth, currentHeight, currentX, currentY = self:GetOptionsWindowGeometry()
  local frame = self._OptionsWindow
  width, height = _PUI_ClampOptionsWindowBounds(width or currentWidth, height or currentHeight, frame)
  local screenWidth, screenHeight = _PUI_GetOptionsWindowScreenSize(frame)
  local maxX = math.max(0, (screenWidth - width) * 0.5)
  local maxY = math.max(0, (screenHeight - height) * 0.5)
  x = math.max(-maxX, math.min(maxX, x or currentX))
  y = math.max(-maxY, math.min(maxY, y or currentY))
  local db = _PUI_GetOptionsWindowDB()
  db.optionsWindowWidth, db.optionsWindowHeight, db.offsetX, db.offsetY = width, height, x, y
  if frame then
    frame:StopMovingOrSizing()
    frame:SetSize(width, height)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    _PUI_UpdateOptionsWindowSize(frame, PUI_OPTIONS_APP)
  end
  -- AceConfig refreshes the controls after committing; only their geometry bounds changed.
  self:InvalidateOptionsRender("UITheme")
end
Addon.SetOptionsWindowGeometry = PUI_OptionsProfiler:Def("Addon.SetOptionsWindowGeometry", Addon.SetOptionsWindowGeometry)

local function _PUI_RestoreOptionsWindowState(frame)
  local db = _PUI_GetOptionsWindowDB()
  local width, height = _PUI_ClampOptionsWindowBounds(db.optionsWindowWidth, db.optionsWindowHeight, frame)

  frame:SetSize(width, height)

  local _, _, x, y, maxX, maxY = Addon:GetOptionsWindowGeometry()
  x = math.max(-maxX, math.min(maxX, tonumber(db.offsetX) or 0))
  y = math.max(-maxY, math.min(maxY, tonumber(db.offsetY) or 0))
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end
_PUI_RestoreOptionsWindowState = PUI_OptionsProfiler:Def("_PUI_RestoreOptionsWindowState", _PUI_RestoreOptionsWindowState)

local function _PUI_FitOptionsWindowToScreen(frame)
  local _, _, maxWidth, maxHeight = Addon:GetOptionsWindowResizeBounds(frame)
  local width = frame:GetWidth()
  local height = frame:GetHeight()

  if width <= maxWidth and height <= maxHeight then
    return false
  end

  frame:SetSize(math.min(width, maxWidth), math.min(height, maxHeight))
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

  return true
end
_PUI_FitOptionsWindowToScreen = PUI_OptionsProfiler:Def("_PUI_FitOptionsWindowToScreen", _PUI_FitOptionsWindowToScreen)

local function _PUI_StopOptionsWindowDrag(frame)
  frame:StopMovingOrSizing()
  _PUI_SaveOptionsWindowState(frame)
end
_PUI_StopOptionsWindowDrag = PUI_OptionsProfiler:Def("_PUI_StopOptionsWindowDrag", _PUI_StopOptionsWindowDrag)

local function _PUI_StyleHeaderActionButton(btn)
  ns.Theme.WidgetSkins.UIButton(btn)

  local fs = btn:GetFontString()
  fs.__puiOptionsFontOwned = true
  ns.Theme.ApplyFont(fs, "body", 10)
  fs:ClearAllPoints()
  fs:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -1)
  fs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -8, 1)
  fs:SetJustifyH("CENTER")
  fs:SetJustifyV("MIDDLE")
end
_PUI_StyleHeaderActionButton = PUI_OptionsProfiler:Def("_PUI_StyleHeaderActionButton", _PUI_StyleHeaderActionButton)

local function _PUI_CreateHeaderButton(parent, width, text, onClick)
  local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  btn:SetSize(width, 30)
  btn:SetText(text)

  if onClick then
    btn:SetScript("OnClick", onClick)
  end

  _PUI_StyleHeaderActionButton(btn)

  return btn
end
_PUI_CreateHeaderButton = PUI_OptionsProfiler:Def("_PUI_CreateHeaderButton", _PUI_CreateHeaderButton)

local function _PUI_ApplyShellBackdrop(target, bgColor, borderColor, edge)
  ns.Theme.SetSquareBackdrop(target, {
    bg = bgColor,
    border = borderColor,
  }, edge)
end
_PUI_ApplyShellBackdrop = PUI_OptionsProfiler:Def("_PUI_ApplyShellBackdrop", _PUI_ApplyShellBackdrop)

local function _PUI_EnsurePleebUIOptionsChrome(frame, skipNavigationRefresh)
  local baseLevel = frame:GetFrameLevel()
  local colors = ns.Theme.GetColors()
  local edge = ns.Theme.GetEdgeSize()
  local chromeLevel = baseLevel + 40

  if not frame.__puiHeaderShell then
    frame.__puiHeaderShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiBodyShell then
    frame.__puiBodyShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiNavShell then
    frame.__puiNavShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiContentShell then
    frame.__puiContentShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiFooterShell then
    frame.__puiFooterShell = CreateFrame("Frame", nil, frame)
  end

  if not frame.__puiAccentLine then
    frame.__puiAccentLine = frame:CreateTexture(nil, "BORDER")
  end

  if not frame.__puiHeaderGlow then
    frame.__puiHeaderGlow = frame:CreateTexture(nil, "ARTWORK")
  end

  if not frame.__puiDragHeader then
    local drag = CreateFrame("Frame", nil, frame)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnDragStart", function()
      frame:StartMoving()
    end))
    drag:SetScript("OnDragStop", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnDragStop", function()
      _PUI_StopOptionsWindowDrag(frame)
    end))
    drag:SetScript("OnMouseDown", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnMouseDown", function(_, button)
      if button == "LeftButton" then
        frame:StartMoving()
      end
    end))
    drag:SetScript("OnMouseUp", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > drag.SetScript OnMouseUp", function(_, button)
      if button == "LeftButton" then
        _PUI_StopOptionsWindowDrag(frame)
      end
    end))
    frame.__puiDragHeader = drag
  end

  if not frame.__puiResizeGrip then
    local grip = CreateFrame("Frame", nil, controlsParent or frame)

    grip:EnableMouse(true)
    grip.tex = grip:CreateTexture(nil, "OVERLAY")
    grip.tex:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", 0, 0)
    grip.tex:SetSize(16, 16)
    grip.tex:SetTexture("Interface\\Buttons\\WHITE8x8")

    grip:SetScript("OnEnter", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnEnter", function(self)
      local accent = ns.Theme.GetColors().accent
      self.tex:SetVertexColor(accent[1], accent[2], accent[3], 0.75)
    end))

    grip:SetScript("OnLeave", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnLeave", function(self)
      local accent = ns.Theme.GetColors().accent
      self.tex:SetVertexColor(accent[1], accent[2], accent[3], 0.35)
    end))

    grip:SetScript("OnMouseDown", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnMouseDown", function(_, button)
      if button ~= "LeftButton" then
        return
      end

      frame:StartSizing("BOTTOMRIGHT")
    end))

    grip:SetScript("OnMouseUp", PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > grip.SetScript OnMouseUp", function()
      frame:StopMovingOrSizing()
      _PUI_SaveOptionsWindowState(frame)

      local path = ns._PUIActiveOptionsPath
      if frame:IsShown() and type(path) == "table" then
        Addon:NotifyOptionsTreeChanged(path[1], path)
      end
    end))

    frame.__puiResizeGrip = grip
  end

  if not frame.__puiSubtitle then
    local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle.__puiOptionsFontOwned = true
    subtitle:SetJustifyH("LEFT")
    subtitle:SetJustifyV("MIDDLE")
    frame.__puiSubtitle = subtitle
  end

  if not frame.__puiTopHeaderTitle then
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title.__puiOptionsFontOwned = true
    title:SetJustifyH("LEFT")
    title:SetJustifyV("MIDDLE")
    frame.__puiTopHeaderTitle = title
  end

  if not frame.__puiTopHeaderSubtitle then
    local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle.__puiOptionsFontOwned = true
    subtitle:SetJustifyH("LEFT")
    subtitle:SetJustifyV("MIDDLE")
    frame.__puiTopHeaderSubtitle = subtitle
  end

  local headerBg = colors.background
  local navBg = colors.background
  local bodyBg = colors.background
  local borderColor = colors.border

  local outerPad = 8
  local topHeaderHeight = 78
  local footerHeight = 62 + ns.KeyboardNavigation.GetGuideHeight(frame)
  local navWidth = 282
  local gutter = 12

  frame.__puiFooterShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiFooterShell:SetFrameLevel(baseLevel + 12)
  frame.__puiFooterShell:ClearAllPoints()
  frame.__puiFooterShell:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", outerPad, outerPad)
  frame.__puiFooterShell:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -outerPad, outerPad)
  frame.__puiFooterShell:SetHeight(footerHeight)
  _PUI_ApplyShellBackdrop(frame.__puiFooterShell, headerBg, borderColor, edge)
  frame.__puiFooterShell:Show()

  frame.__puiBodyShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiBodyShell:SetFrameLevel(baseLevel + 4)
  frame.__puiBodyShell:ClearAllPoints()
  frame.__puiBodyShell:SetPoint("TOPLEFT", frame, "TOPLEFT", outerPad, -outerPad)
  frame.__puiBodyShell:SetPoint("BOTTOMRIGHT", frame.__puiFooterShell, "TOPRIGHT", 0, gutter)
  _PUI_ApplyShellBackdrop(frame.__puiBodyShell, bodyBg, { 0, 0, 0, 0 }, edge)
  frame.__puiBodyShell:Show()

  frame.__puiHeaderShell:SetParent(frame)
  frame.__puiHeaderShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiHeaderShell:SetFrameLevel(baseLevel + 12)
  frame.__puiHeaderShell:ClearAllPoints()
  frame.__puiHeaderShell:SetPoint("TOPLEFT", frame.__puiBodyShell, "TOPLEFT", 0, 0)
  frame.__puiHeaderShell:SetSize(navWidth, topHeaderHeight)
  _PUI_ApplyShellBackdrop(frame.__puiHeaderShell, headerBg, borderColor, edge)
  frame.__puiHeaderShell:Show()

  frame.__puiTopHeaderTitle:SetParent(frame.__puiHeaderShell)
  frame.__puiTopHeaderTitle:ClearAllPoints()
  frame.__puiTopHeaderTitle:SetPoint("TOPLEFT", frame.__puiHeaderShell, "TOPLEFT", 18, -16)
  frame.__puiTopHeaderTitle:SetText("PleebUI")
  frame.__puiTopHeaderTitle:Show()

  frame.__puiTopHeaderSubtitle:SetParent(frame.__puiHeaderShell)
  frame.__puiTopHeaderSubtitle:ClearAllPoints()
  frame.__puiTopHeaderSubtitle:SetPoint("TOPLEFT", frame.__puiTopHeaderTitle, "BOTTOMLEFT", 0, -6)
  frame.__puiTopHeaderSubtitle:SetPoint("RIGHT", frame.__puiHeaderShell, "RIGHT", -14, 0)
  frame.__puiTopHeaderSubtitle:SetText("Set up PleebUI and its modules.")
  frame.__puiTopHeaderSubtitle:Show()

  ns.Theme.ApplyFont(frame.__puiTopHeaderTitle, "title", 20, "OUTLINE")
  ns.Theme.ApplyFont(frame.__puiTopHeaderSubtitle, "body", 11)
  frame.__puiTopHeaderTitle:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])
  frame.__puiTopHeaderSubtitle:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4] * 0.68)

  frame.__puiNavShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiNavShell:SetFrameLevel(baseLevel + 35)
  frame.__puiNavShell:ClearAllPoints()
  frame.__puiNavShell:SetPoint("TOPLEFT", frame.__puiHeaderShell, "BOTTOMLEFT", 0, -gutter)
  frame.__puiNavShell:SetPoint("BOTTOMLEFT", frame.__puiBodyShell, "BOTTOMLEFT", 0, 0)
  frame.__puiNavShell:SetWidth(navWidth)
  _PUI_ApplyShellBackdrop(frame.__puiNavShell, navBg, borderColor, edge)
  frame.__puiNavShell:Show()

  frame.__puiContentShell:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiContentShell:SetFrameLevel(baseLevel + 10)
  frame.__puiContentShell:ClearAllPoints()
  frame.__puiContentShell:SetPoint("TOPLEFT", frame.__puiHeaderShell, "TOPRIGHT", gutter, 0)
  frame.__puiContentShell:SetPoint("BOTTOMRIGHT", frame.__puiBodyShell, "BOTTOMRIGHT", 0, 0)
  _PUI_ApplyShellBackdrop(frame.__puiContentShell, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, edge)
  frame.__puiContentShell:Show()

  frame.__puiHeaderGlow:SetParent(frame)
  frame.__puiHeaderGlow:ClearAllPoints()
  frame.__puiHeaderGlow:Hide()

  frame.__puiAccentLine:SetParent(frame)
  frame.__puiAccentLine:ClearAllPoints()
  frame.__puiAccentLine:Hide()

  frame.__puiDragHeader:SetParent(frame)
  frame.__puiDragHeader:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiDragHeader:SetFrameLevel(frame.__puiHeaderShell:GetFrameLevel() + 20)
  frame.__puiDragHeader:ClearAllPoints()
  frame.__puiDragHeader:SetPoint("TOPLEFT", frame.__puiHeaderShell, "TOPLEFT", 0, 0)
  frame.__puiDragHeader:SetPoint("TOPRIGHT", frame.__puiBodyShell, "TOPRIGHT", 0, 0)
  frame.__puiDragHeader:SetHeight(topHeaderHeight)
  frame.__puiDragHeader:Show()
  frame.__puiDragHeader:EnableMouse(true)

  frame.__puiSubtitle:SetParent(frame)
  frame.__puiSubtitle:ClearAllPoints()
  frame.__puiSubtitle:Hide()

  if not frame.__puiHeaderButtons then
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetFrameStrata(frame:GetFrameStrata())
    holder:SetFrameLevel(chromeLevel)
    frame.__puiHeaderButtons = holder
  end

  frame.__puiHeaderButtons:SetParent(frame.__puiFooterShell)
  frame.__puiHeaderButtons:ClearAllPoints()
  frame.__puiHeaderButtons:SetPoint("BOTTOMLEFT", frame.__puiFooterShell, "BOTTOMLEFT", 14, 14)
  local gripSize = ns.Theme.GetOptionsPointerTargetSize(16)
  local footerRightInset = gripSize > 16 and math.max(14, gripSize + 8) or 14
  frame.__puiHeaderButtons:SetPoint("BOTTOMRIGHT", frame.__puiFooterShell, "BOTTOMRIGHT", -footerRightInset, 14)
  frame.__puiHeaderButtons:SetHeight(34)
  frame.__puiHeaderButtons:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiHeaderButtons:SetFrameLevel(chromeLevel)
  frame.__puiHeaderButtons:Show()

  local buttons = {
    {
      key = "__puiBtnDebug",
      width = 70,
      text = "Close",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick", function()
        frame:Hide()
      end),
    },
    {
      key = "__puiBtnPCM",
      width = 108,
      text = "Blizzard cooldowns",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #2", function()
        _G.CooldownViewerSettings:ShowUIPanel(false)
      end),
    },
    {
      key = "__puiBtnEditMode",
      width = 120,
      text = "Move and test",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #3", function()
        Addon:SetEditMode(not Addon:IsEditMode())
      end),
    },
    {
      key = "__puiBtnSetup",
      width = 70,
      text = "Setup",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #4", function()
        Addon:ShowInstallWizard(true)
      end),
    },
    {
      key = "__puiBtnWhatsNew",
      width = 92,
      text = "What's new",
      onClick = PUI_OptionsProfiler:DefCallback("_PUI_EnsurePleebUIOptionsChrome > onClick #5", function()
        Addon:ShowWhatsNew(true)
      end),
    },
  }

  local previous = nil

  for i = 1, #buttons do
    local info = buttons[i]
    local btn = frame[info.key]

    if not btn then
      btn = _PUI_CreateHeaderButton(frame.__puiHeaderButtons, info.width, info.text, info.onClick)
      frame[info.key] = btn
    end

    btn:SetParent(frame.__puiHeaderButtons)
    btn:SetFrameStrata(frame.__puiHeaderButtons:GetFrameStrata())
    btn:SetFrameLevel(frame.__puiHeaderButtons:GetFrameLevel() + 1)

    local buttonWidth = info.width
    local measured = math.ceil(btn:GetFontString():GetUnboundedStringWidth() + 22)
    if measured > buttonWidth then
      buttonWidth = measured
    end

    btn:SetSize(buttonWidth, ns.Theme.GetOptionsPointerTargetSize(30))
    btn:ClearAllPoints()
    _PUI_StyleHeaderActionButton(btn)

    btn:SetScript("OnClick", info.onClick)
    if previous then
      btn:SetPoint("RIGHT", previous, "LEFT", -4, 0)
    else
      btn:SetPoint("RIGHT", frame.__puiHeaderButtons, "RIGHT", 0, 0)
    end
    btn:Show()
    previous = btn
  end

  if not skipNavigationRefresh then
    _PUI_RefreshRootRegistryNav(frame)
  end

  local resizeAccent = colors.accent
  local resizeAlpha = frame.__puiResizeGrip:IsMouseOver() and 0.75 or 0.35
  frame.__puiResizeGrip.tex:SetVertexColor(resizeAccent[1], resizeAccent[2], resizeAccent[3], resizeAlpha)

  frame.__puiResizeGrip:ClearAllPoints()
  frame.__puiResizeGrip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
  frame.__puiResizeGrip:SetSize(gripSize, gripSize)
  frame.__puiResizeGrip:SetFrameStrata(frame:GetFrameStrata())
  frame.__puiResizeGrip:SetFrameLevel(baseLevel + 60)
  frame.__puiResizeGrip:Show()
  frame.__puiResizeGrip:EnableMouse(true)
end
_PUI_EnsurePleebUIOptionsChrome = PUI_OptionsProfiler:Def("_PUI_EnsurePleebUIOptionsChrome", _PUI_EnsurePleebUIOptionsChrome)

function Addon:ApplyOptionsUIScale()
  local frame = self._OptionsWindow
  if not frame then
    return
  end

  frame:SetScale(ns.Theme.GetOptionsUIScale())

  local resized = _PUI_FitOptionsWindowToScreen(frame)
  _PUI_UpdateOptionsWindowSize(frame, PUI_OPTIONS_APP)

  if resized then
    _PUI_SaveOptionsWindowState(frame)
  end
end
Addon.ApplyOptionsUIScale = PUI_OptionsProfiler:Def("Addon.ApplyOptionsUIScale", Addon.ApplyOptionsUIScale)

function Addon:RefreshOptionsTheme()
  ns.OptionsMotion.Reset()
  local frame = self._OptionsWindow
  if not frame then
    ns.AceHooks.RefreshOwnedWidgets()
    ns.KeyboardNavigation.RefreshWindows()
    return
  end

  local colors = ns.Theme.GetColors()

  _PUI_ApplyShellBackdrop(frame, colors.background, colors.border, ns.Theme.GetEdgeSize())
  _PUI_EnsurePleebUIOptionsChrome(frame)

  local shell = frame.__puiPageShell
  if shell then
    shell:RefreshTheme()
  end

  local previewToggle = frame.__puiPreviewToggleButton
  if previewToggle then
    local bg = colors.control
    local border = colors.controlBorder

    ns.Theme.ApplyFont(previewToggle.text, "button", 11)
    previewToggle.text:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])
    ns.Theme.SetSquareBackdrop(previewToggle, {
      bg = { bg[1], bg[2], bg[3], 0.92 },
      border = { border[1], border[2], border[3], border[4] * 0.72 },
    }, ns.Theme.GetEdgeSize())
  end

  ns.AceHooks.RefreshOwnedWidgets()
  ns.TestMode:RefreshToolbarTheme()

  frame.__puiRootNavSignature = nil
  _PUI_RefreshRootRegistryNav(frame)

  if ns.PCMPreview then
    ns.PCMPreview.Refresh()
    ns.PCMCustomTrackerInstaller:RefreshTheme()
  end
  if ns.UFPreview then
    ns.UFPreview.RefreshAuraManagerPreview()
  end
  ns.KeyboardNavigation.RefreshWindows()
end
Addon.RefreshOptionsTheme = PUI_OptionsProfiler:Def("Addon.RefreshOptionsTheme", Addon.RefreshOptionsTheme)

OptionsUI.UpdateOptionsWindowSize = _PUI_UpdateOptionsWindowSize
OptionsUI.SaveOptionsWindowState = _PUI_SaveOptionsWindowState
OptionsUI.RestoreOptionsWindowState = _PUI_RestoreOptionsWindowState
OptionsUI.ApplyShellBackdrop = _PUI_ApplyShellBackdrop
OptionsUI.EnsurePleebUIOptionsChrome = _PUI_EnsurePleebUIOptionsChrome
