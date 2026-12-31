local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon
local Pixel = ns.Pixel
local Theme = ns.Theme

local PUI_EXPAND_ATLAS = "ui-questtrackerbutton-secondary-expand"
local PUI_EXPAND_PRESSED_ATLAS = "ui-questtrackerbutton-secondary-expand-pressed"
local PUI_COLLAPSE_ATLAS = "ui-questtrackerbutton-secondary-collapse"
local PUI_COLLAPSE_PRESSED_ATLAS = "ui-questtrackerbutton-secondary-collapse-pressed"
Theme._ExpandCollapseButtons = setmetatable({}, { __mode = "k" })
Theme._ExpandCollapseTextures = setmetatable({}, { __mode = "k" })

local function _PUI_StyleExpandCollapseTexture(texture)
  local color = Theme.GetColors().text
  texture:SetDesaturated(true)
  texture:SetVertexColor(color[1], color[2], color[3], color[4])
end
_PUI_StyleExpandCollapseTexture = PUI_OptionsProfiler:Def("_PUI_StyleExpandCollapseTexture", _PUI_StyleExpandCollapseTexture)

function Theme.ApplyExpandCollapseTexture(texture, expanded)
  expanded = expanded == true
  Theme._ExpandCollapseTextures[texture] = expanded
  texture:SetAtlas(expanded and PUI_COLLAPSE_ATLAS or PUI_EXPAND_ATLAS, true)
  _PUI_StyleExpandCollapseTexture(texture)
end
Theme.ApplyExpandCollapseTexture = PUI_OptionsProfiler:Def("Theme.ApplyExpandCollapseTexture", Theme.ApplyExpandCollapseTexture)

function Theme.ApplyExpandCollapseButton(button, expanded)
  expanded = expanded == true
  Theme._ExpandCollapseButtons[button] = expanded
  button:SetNormalAtlas(expanded and PUI_COLLAPSE_ATLAS or PUI_EXPAND_ATLAS, true)
  button:SetPushedAtlas(expanded and PUI_COLLAPSE_PRESSED_ATLAS or PUI_EXPAND_PRESSED_ATLAS, true)
  button:SetHighlightTexture("")
  local normal = button:GetNormalTexture()
  normal:SetAlpha(1)
  _PUI_StyleExpandCollapseTexture(normal)
  local pushed = button:GetPushedTexture()
  pushed:SetAlpha(1)
  _PUI_StyleExpandCollapseTexture(pushed)
  if button.__puiExpandIconSize then
    normal:ClearAllPoints()
    normal:SetPoint("CENTER", button, "CENTER", 0, 0)
    normal:SetSize(button.__puiExpandIconSize, button.__puiExpandIconSize)
    pushed:ClearAllPoints()
    pushed:SetPoint("CENTER", button, "CENTER", 0, 0)
    pushed:SetSize(button.__puiExpandIconSize, button.__puiExpandIconSize)
  end
end
Theme.ApplyExpandCollapseButton = PUI_OptionsProfiler:Def("Theme.ApplyExpandCollapseButton", Theme.ApplyExpandCollapseButton)

function Theme.RefreshExpandCollapseControls()
  for button, expanded in pairs(Theme._ExpandCollapseButtons) do
    Theme.ApplyExpandCollapseButton(button, expanded)
  end
  for texture, expanded in pairs(Theme._ExpandCollapseTextures) do
    Theme.ApplyExpandCollapseTexture(texture, expanded)
  end
end
Theme.RefreshExpandCollapseControls = PUI_OptionsProfiler:Def("Theme.RefreshExpandCollapseControls", Theme.RefreshExpandCollapseControls)

local PUI_CREATED_WIDGET_ROOT_FIELDS = {
  "frame",
  "content",
  "button",
  "button_cover",
  "dropdown",
  "slider",
  "scrollbar",
  "scrollBar",
  "treeframe",
  "border",
  "editbox",
  "editBox",
  "scrollBG",
  "colorSwatch",
  "check",
  "checkbg",
  "highlight",
  "text",
  "label",
  "titletext",
  "lowtext",
  "hightext",
  "bar",
  "soundbutton",
  "msgframe",
  "closebutton",
}

local function _PUI_CopyBackdrop(backdrop)
  if not backdrop then
    return nil
  end

  local copy = {}
  for key, value in pairs(backdrop) do
    if type(value) == "table" then
      local nested = {}
      for nestedKey, nestedValue in pairs(value) do
        nested[nestedKey] = nestedValue
      end
      copy[key] = nested
    else
      copy[key] = value
    end
  end
  return copy
end
_PUI_CopyBackdrop = PUI_OptionsProfiler:Def("_PUI_CopyBackdrop", _PUI_CopyBackdrop)

local function _PUI_CaptureCreatedWidgetObject(lease, object)
  local state = {
    parent = object:GetParent(),
    width = object:GetWidth(),
    height = object:GetHeight(),
    alpha = object:GetAlpha(),
    shown = object:IsShown(),
    points = {},
  }

  for i = 1, object:GetNumPoints() do
    state.points[i] = { object:GetPoint(i) }
  end

  if object.GetDrawLayer then
    state.drawLayer, state.drawSubLevel = object:GetDrawLayer()
  end

  if object:IsObjectType("Frame") then
    state.frameStrata = object:GetFrameStrata()
    state.frameLevel = object:GetFrameLevel()
    state.mouseEnabled = object:IsMouseEnabled()
    state.hitRectInsets = { object:GetHitRectInsets() }

    state.clampedToScreen = object:IsClampedToScreen()
    state.toplevel = object:IsToplevel()

    if object.GetBackdrop then
      state.backdrop = _PUI_CopyBackdrop(object:GetBackdrop())
      state.backdropColor = { object:GetBackdropColor() }
      state.backdropBorderColor = { object:GetBackdropBorderColor() }
    end
  end

  if object:IsObjectType("Texture") then
    state.atlas = object:GetAtlas()
    state.texture = object:GetTexture()
    state.texCoord = { object:GetTexCoord() }
    state.vertexColor = { object:GetVertexColor() }
    state.blendMode = object:GetBlendMode()
    state.horizTile = object:GetHorizTile()
    state.vertTile = object:GetVertTile()
  end

  if object.GetFont then
    state.font = { object:GetFont() }
  end

  if object.GetTextColor then
    state.textColor = { object:GetTextColor() }
  end

  if object.GetJustifyH then
    state.justifyH = object:GetJustifyH()
  end

  if object.GetJustifyV then
    state.justifyV = object:GetJustifyV()
  end

  if object.CanWordWrap then
    state.wordWrap = object:CanWordWrap()
  end

  if object.CanNonSpaceWrap then
    state.nonSpaceWrap = object:CanNonSpaceWrap()
  end

  if object.GetShadowColor then
    state.shadowColor = { object:GetShadowColor() }
  end

  if object.GetShadowOffset then
    state.shadowOffset = { object:GetShadowOffset() }
  end

  if object.GetTextInsets then
    state.textInsets = { object:GetTextInsets() }
  end

  if object:IsObjectType("FontString") then
    state.isFontString = true
    state.text = object:GetText()
  end

  lease.states[object] = state
  lease.objects[#lease.objects + 1] = object
end
_PUI_CaptureCreatedWidgetObject = PUI_OptionsProfiler:Def("_PUI_CaptureCreatedWidgetObject", _PUI_CaptureCreatedWidgetObject)

local function _PUI_IsOtherAceGUIWidgetFrame(widget, object)
  if not object:IsObjectType("Frame") then
    return false
  end

  local owner = object.obj
  return owner
    and owner ~= widget
    and owner.AceGUIWidgetVersion ~= nil
end
_PUI_IsOtherAceGUIWidgetFrame = PUI_OptionsProfiler:Def("_PUI_IsOtherAceGUIWidgetFrame", _PUI_IsOtherAceGUIWidgetFrame)

local function _PUI_CaptureCreatedWidgetTree(lease, object)
  if object.__puiCreatedWidgetChrome == true
    or lease.treeSeen[object]
    or _PUI_IsOtherAceGUIWidgetFrame(lease.widget, object)
  then
    return
  end

  lease.treeSeen[object] = true
  _PUI_CaptureCreatedWidgetObject(lease, object)

  if not object:IsObjectType("Frame") then
    return
  end

  for _, region in ipairs({ object:GetRegions() }) do
    _PUI_CaptureCreatedWidgetTree(lease, region)
  end

  for _, child in ipairs({ object:GetChildren() }) do
    _PUI_CaptureCreatedWidgetTree(lease, child)
  end
end
_PUI_CaptureCreatedWidgetTree = PUI_OptionsProfiler:Def("_PUI_CaptureCreatedWidgetTree", _PUI_CaptureCreatedWidgetTree)

function Theme.MarkCreatedWidgetChrome(object)
  object.__puiCreatedWidgetChrome = true
  return object
end
Theme.MarkCreatedWidgetChrome = PUI_OptionsProfiler:Def("Theme.MarkCreatedWidgetChrome", Theme.MarkCreatedWidgetChrome)

function Theme.CaptureCreatedWidgetFrameTree(widget, object)
  local lease = widget and widget.__puiCreatedWidgetLease
  if not lease or not object or not object.GetObjectType then
    return
  end

  if not lease.rootSeen[object] then
    lease.rootSeen[object] = true
    lease.roots[#lease.roots + 1] = object
  end

  _PUI_CaptureCreatedWidgetTree(lease, object)
end
Theme.CaptureCreatedWidgetFrameTree = PUI_OptionsProfiler:Def("Theme.CaptureCreatedWidgetFrameTree", Theme.CaptureCreatedWidgetFrameTree)

function Theme.BeginCreatedWidgetLease(widget)
  if widget.__puiCreatedWidgetLease then
    return
  end

  local lease = {
    widget = widget,
    objects = {},
    states = {},
    treeSeen = {},
    roots = {},
    rootSeen = {},
    widgetFields = {
      alignoffset = widget.alignoffset,
      height = widget.height,
      width = widget.width,
    },
  }
  widget.__puiCreatedWidgetLease = lease

  for i = 1, #PUI_CREATED_WIDGET_ROOT_FIELDS do
    Theme.CaptureCreatedWidgetFrameTree(widget, widget[PUI_CREATED_WIDGET_ROOT_FIELDS[i]])
  end
end
Theme.BeginCreatedWidgetLease = PUI_OptionsProfiler:Def("Theme.BeginCreatedWidgetLease", Theme.BeginCreatedWidgetLease)

local function _PUI_HideCreatedWidgetChrome(widget, object, seen)
  if not object
    or not object.GetObjectType
    or seen[object]
    or _PUI_IsOtherAceGUIWidgetFrame(widget, object)
  then
    return
  end

  seen[object] = true

  if object.__puiCreatedWidgetChrome == true then
    object:Hide()
    return
  end

  if not object:IsObjectType("Frame") then
    return
  end

  for _, region in ipairs({ object:GetRegions() }) do
    _PUI_HideCreatedWidgetChrome(widget, region, seen)
  end

  for _, child in ipairs({ object:GetChildren() }) do
    _PUI_HideCreatedWidgetChrome(widget, child, seen)
  end
end
_PUI_HideCreatedWidgetChrome = PUI_OptionsProfiler:Def("_PUI_HideCreatedWidgetChrome", _PUI_HideCreatedWidgetChrome)

local function _PUI_RestoreCreatedWidgetObject(object, state)
  if object:GetParent() ~= state.parent then
    object:SetParent(state.parent)
  end
  object:ClearAllPoints()

  for i = 1, #state.points do
    local point = state.points[i]
    Pixel.Point(object, point[1], point[2], point[3], point[4], point[5])
  end

  Pixel.Width(object, state.width)
  Pixel.Height(object, state.height)
  object:SetAlpha(state.alpha)

  if state.drawLayer then
    object:SetDrawLayer(state.drawLayer, state.drawSubLevel)
  end

  if object:IsObjectType("Frame") then
    object:SetFrameStrata(state.frameStrata)
    object:SetFrameLevel(state.frameLevel)
    object:EnableMouse(state.mouseEnabled)
    object:SetHitRectInsets(
      state.hitRectInsets[1],
      state.hitRectInsets[2],
      state.hitRectInsets[3],
      state.hitRectInsets[4]
    )

    object:SetClampedToScreen(state.clampedToScreen)
    object:SetToplevel(state.toplevel)

    if object.GetBackdrop then
      object:SetBackdrop(_PUI_CopyBackdrop(state.backdrop))

      if state.backdrop then
        object:SetBackdropColor(
          state.backdropColor[1],
          state.backdropColor[2],
          state.backdropColor[3],
          state.backdropColor[4]
        )
        object:SetBackdropBorderColor(
          state.backdropBorderColor[1],
          state.backdropBorderColor[2],
          state.backdropBorderColor[3],
          state.backdropBorderColor[4]
        )
      end
    end
  end

  if object:IsObjectType("Texture") then
    if state.atlas then
      object:SetAtlas(state.atlas)
      Pixel.DisableSnap(object)
    else
      Pixel.SetTexture(object, state.texture)
    end

    Pixel.SetTexCoord(object, unpack(state.texCoord))
    if state.vertexColor[1] ~= nil then
      Pixel.SetVertexColor(object, unpack(state.vertexColor))
    end
    object:SetBlendMode(state.blendMode)
    object:SetHorizTile(state.horizTile)
    object:SetVertTile(state.vertTile)
  end

  if state.font and state.font[1] then
    object:SetFont(state.font[1], state.font[2], state.font[3])
  end

  if state.textColor then
    object:SetTextColor(unpack(state.textColor))
  end

  if state.justifyH then
    object:SetJustifyH(state.justifyH)
  end

  if state.justifyV then
    object:SetJustifyV(state.justifyV)
  end

  if state.wordWrap ~= nil then
    object:SetWordWrap(state.wordWrap)
  end

  if state.nonSpaceWrap ~= nil then
    object:SetNonSpaceWrap(state.nonSpaceWrap)
  end

  if state.shadowColor then
    object:SetShadowColor(unpack(state.shadowColor))
  end

  if state.shadowOffset then
    object:SetShadowOffset(unpack(state.shadowOffset))
  end

  if state.textInsets then
    object:SetTextInsets(unpack(state.textInsets))
  end

  if state.isFontString then
    object:SetText(state.text)
  end

  object:SetShown(state.shown)
end
_PUI_RestoreCreatedWidgetObject = PUI_OptionsProfiler:Def("_PUI_RestoreCreatedWidgetObject", _PUI_RestoreCreatedWidgetObject)

function Theme.ReleaseCreatedWidget(widget)
  local lease = widget and widget.__puiCreatedWidgetLease
  if not lease then
    return
  end

  if widget.type == "TabGroup" then
    local host = widget.__puiCustomTabHost
    if host then
      host:Hide()

      for i = 1, #host.__puiButtons do
        local button = host.__puiButtons[i]
        button:Hide()
        button:ClearAllPoints()
        button.__puiNativeTab = nil
        button.__puiValue = nil
        button.__puiWidget = nil
        button.__puiDisabled = nil
      end
    end

    widget.__puiTabChromeHooked = nil
    widget.__puiTabLayoutInProgress = nil
    widget.__puiTabRefreshQueued = nil
  end

  local chromeSeen = {}
  for i = 1, #PUI_CREATED_WIDGET_ROOT_FIELDS do
    _PUI_HideCreatedWidgetChrome(widget, widget[PUI_CREATED_WIDGET_ROOT_FIELDS[i]], chromeSeen)
  end

  for i = 1, #lease.roots do
    _PUI_HideCreatedWidgetChrome(widget, lease.roots[i], chromeSeen)
  end

  for i = 1, #lease.objects do
    local object = lease.objects[i]
    local parent = lease.states[object].parent
    if object:GetParent() ~= parent then
      object:SetParent(parent)
    end
  end

  for i = 1, #lease.objects do
    local object = lease.objects[i]
    _PUI_RestoreCreatedWidgetObject(object, lease.states[object])
    Theme._AppliedFonts[object] = nil
    object.__puiOptionsFontOwned = nil
    object.__puiSkipOptionsGlobalFont = nil
    object.__puiUseTextureBackdrop = nil
    object.__puiUseTreeCards = nil
    object.__puiTreeCardShadowApplied = nil
    object.__puiTreeCardHitRectSet = nil
    object.__puiTreeCardLayoutKey = nil
    object.__puiTreeButtonLayoutKey = nil
    object.__puiExpandIconSize = nil
    object.__puiNativeTabHidden = nil
  end

  widget.alignoffset = lease.widgetFields.alignoffset
  widget.height = lease.widgetFields.height
  widget.width = lease.widgetFields.width
  widget.__puiCreatedWidgetLease = nil
end
Theme.ReleaseCreatedWidget = PUI_OptionsProfiler:Def("Theme.ReleaseCreatedWidget", Theme.ReleaseCreatedWidget)

local function _PUI_ApplyOwnedWidgetFontString(fs, role)
  if not fs or fs.__puiSkipOptionsGlobalFont == true then
    return
  end

  fs.__puiOptionsFontOwned = true

  local meta = Theme._AppliedFonts[fs]
  Theme.ApplyFont(fs, meta and meta.role or role, meta and meta.size, meta and meta.outline)
end
_PUI_ApplyOwnedWidgetFontString = PUI_OptionsProfiler:Def("_PUI_ApplyOwnedWidgetFontString", _PUI_ApplyOwnedWidgetFontString)

local function _PUI_ApplyCreatedWidgetFonts(widget)
  local widgetType = widget.type
  local frame = widget.frame
  local defaultRole = "body"

  if widgetType == "Button" or widgetType == "Keybinding" then
    defaultRole = "button"
  elseif widgetType == "CheckBox" then
    defaultRole = "checkbox"
  elseif widgetType == "Heading" then
    defaultRole = "header"
  end

  if widgetType == "CheckBox" then
    _PUI_ApplyOwnedWidgetFontString(widget.text, "checkbox")
  elseif widgetType == "Heading" then
    _PUI_ApplyOwnedWidgetFontString(widget.label, "header")
  else
    _PUI_ApplyOwnedWidgetFontString(widget.label, defaultRole)
    _PUI_ApplyOwnedWidgetFontString(widget.text, defaultRole)
  end

  _PUI_ApplyOwnedWidgetFontString(frame.label, defaultRole)
  _PUI_ApplyOwnedWidgetFontString(frame.text, defaultRole)
  _PUI_ApplyOwnedWidgetFontString(widget.editbox, "body")

  if widget.button then
    _PUI_ApplyOwnedWidgetFontString(widget.button:GetFontString(), "button")
  end

  _PUI_ApplyOwnedWidgetFontString(widget.lowtext, "body")
  _PUI_ApplyOwnedWidgetFontString(widget.hightext, "body")
  _PUI_ApplyOwnedWidgetFontString(widget.__puiDropdownValueText, "body")
end
_PUI_ApplyCreatedWidgetFonts = PUI_OptionsProfiler:Def("_PUI_ApplyCreatedWidgetFonts", _PUI_ApplyCreatedWidgetFonts)

Theme.ApplyCreatedWidgetFonts = _PUI_ApplyCreatedWidgetFonts

local function SyncBackdropFrame(target, bg)
  if bg:GetParent() ~= target then
    bg:SetParent(target)
    bg:ClearAllPoints()
    Pixel.AllPoints(bg, target)
  end

  bg.__puiIsBackdropFrame = true
  bg:EnableMouse(false)
  bg:SetFrameStrata(target:GetFrameStrata())

  local targetLevel = target:GetFrameLevel() - 1
  if targetLevel < 0 then
    targetLevel = 0
  end

  bg:SetFrameLevel(targetLevel)
  bg:Lower()
  bg:Show()
end
SyncBackdropFrame = PUI_OptionsProfiler:Def("SyncBackdropFrame", SyncBackdropFrame)

local function EnsureBackdropFrame(target)
  local bg = target._puiBg

  if not bg then
    bg = CreateFrame("Frame", nil, target, "BackdropTemplate")
    Pixel.AllPoints(bg, target)
    bg.__puiIsBackdropFrame = true
    Theme.MarkCreatedWidgetChrome(bg)
    target._puiBg = bg
  end

  if target.__puiBackdropLayerHooked ~= true then
    target.__puiBackdropLayerHooked = true
    target:HookScript("OnShow", PUI_OptionsProfiler:DefCallback("EnsureBackdropFrame > target.HookScript OnShow", function(self)
      SyncBackdropFrame(self, self._puiBg)
    end))
  end

  SyncBackdropFrame(target, bg)
  return bg
end
EnsureBackdropFrame = PUI_OptionsProfiler:Def("EnsureBackdropFrame", EnsureBackdropFrame)

Theme.SyncBackdropFrame = SyncBackdropFrame
ns.Theme.EnsureBackdropFrame = EnsureBackdropFrame

local PUI_WIDGET_ROW_TYPES = {
  Button = true,
  CheckBox = true,
  PUI_Button = true,
  PUI_Checkbox = true,
  PUI_Dropdown = true,
  PUI_FontDropdown = true,
  PUI_EditBox = true,
  PUI_MultiLineEditBox = true,
  PUI_Slider = true,
  EditBox = true,
  MultiLineEditBox = true,
  ColorPicker = true,
  Dropdown = true,
  LQDropdown = true,
  LSM30_Font = true,
  LSM30_Sound = true,
  LSM30_Border = true,
  LSM30_Background = true,
  LSM30_Statusbar = true,
  Keybinding = true,
}

Theme._WidgetRowWidgets = setmetatable({}, { __mode = "k" })

function Theme.GetWidgetRowBackgroundsEnabled()
  return Addon:GetOptionsDB().skin.widgetRowBackgrounds ~= false
end
Theme.GetWidgetRowBackgroundsEnabled = PUI_OptionsProfiler:Def("Theme.GetWidgetRowBackgroundsEnabled", Theme.GetWidgetRowBackgroundsEnabled)

function Theme.ResetWidgetRowBackgrounds()
  Theme.__puiWidgetRowSerial = 0
  Theme.__puiWidgetRowStamp = (Theme.__puiWidgetRowStamp or 0) + 1
end
Theme.ResetWidgetRowBackgrounds = PUI_OptionsProfiler:Def("Theme.ResetWidgetRowBackgrounds", Theme.ResetWidgetRowBackgrounds)

function Theme.SetWidgetRowBackgroundIndex(widget, index)
  if PUI_WIDGET_ROW_TYPES[widget.type] ~= true then
    return
  end

  local frame = widget.frame
  Theme._WidgetRowWidgets[widget] = true
  widget.__puiWidgetRowIndex = index
  widget.__puiWidgetRowStamp = Theme.__puiWidgetRowStamp

  local bg = frame.__puiWidgetRowBackground

  if not Theme.GetWidgetRowBackgroundsEnabled() then
    if bg then
      bg:Hide()
    end
    return
  end

  local colors = Theme.GetColors()
  local color = colors.control
  local alpha = color[4] * (index % 2 == 0 and 0.20 or 0.10)

  if not bg then
    bg = frame:CreateTexture(nil, "BACKGROUND")
    Pixel.SetTexture(bg, "Interface\\Buttons\\WHITE8x8")
    bg:SetIgnoreParentAlpha(true)
    Theme.MarkCreatedWidgetChrome(bg)
    frame.__puiWidgetRowBackground = bg
  end

  bg:ClearAllPoints()
  Pixel.AllPoints(bg, frame)
  Pixel.SetColorTexture(bg, color[1], color[2], color[3], alpha)
  bg:Show()
end
Theme.SetWidgetRowBackgroundIndex = PUI_OptionsProfiler:Def("Theme.SetWidgetRowBackgroundIndex", Theme.SetWidgetRowBackgroundIndex)

function Theme.ReleaseWidgetRowBackground(widget)
  Theme._WidgetRowWidgets[widget] = nil

  local bg = widget.frame.__puiWidgetRowBackground
  if bg then
    bg:Hide()
  end
end
Theme.ReleaseWidgetRowBackground = PUI_OptionsProfiler:Def("Theme.ReleaseWidgetRowBackground", Theme.ReleaseWidgetRowBackground)

function Theme.ApplyWidgetRowBackground(widget)
  local index = widget.__puiWidgetRowIndex

  if widget.__puiWidgetRowStamp ~= Theme.__puiWidgetRowStamp then
    Theme.__puiWidgetRowSerial = (Theme.__puiWidgetRowSerial or 0) + 1
    index = Theme.__puiWidgetRowSerial
  end

  Theme.SetWidgetRowBackgroundIndex(widget, index or 1)
end
Theme.ApplyWidgetRowBackground = PUI_OptionsProfiler:Def("Theme.ApplyWidgetRowBackground", Theme.ApplyWidgetRowBackground)

function Theme.RefreshWidgetRowBackgrounds()
  for widget in pairs(Theme._WidgetRowWidgets) do
    Theme.SetWidgetRowBackgroundIndex(widget, widget.__puiWidgetRowIndex or 1)
  end
end
Theme.RefreshWidgetRowBackgrounds = PUI_OptionsProfiler:Def("Theme.RefreshWidgetRowBackgrounds", Theme.RefreshWidgetRowBackgrounds)

function Theme.SetWidgetRowBackgroundsEnabled(enabled)
  Addon:GetOptionsDB().skin.widgetRowBackgrounds = enabled == true
  Theme.RefreshWidgetRowBackgrounds()
end
Theme.SetWidgetRowBackgroundsEnabled = PUI_OptionsProfiler:Def("Theme.SetWidgetRowBackgroundsEnabled", Theme.SetWidgetRowBackgroundsEnabled)

local function _PUI_ApplyCreatedWidgetSizing(widget)
  if PUI_WIDGET_ROW_TYPES[widget.type] ~= true then
    return
  end

  local height = Theme.GetControlMetrics(widget).widgetBoxHeight

  if widget.__puiWrapLabel == true then
    height = math.max(height, widget.frame:GetHeight())
  end

  if widget.type == "MultiLineEditBox" or widget.type == "PUI_MultiLineEditBox" then
    height = math.max(height, widget.frame:GetHeight(), 140)
  end

  if widget.stacked then
    height = widget:GetRowHeight()
  end

  widget.alignoffset = 0
  widget.__puiWidgetBoxHeight = height
  widget.height = height
  widget.frame.__puiWidgetBoxHeight = height
  widget.frame.height = height

  widget:SetHeight(height)
  Pixel.Height(widget.frame, height)
end
_PUI_ApplyCreatedWidgetSizing = PUI_OptionsProfiler:Def("_PUI_ApplyCreatedWidgetSizing", _PUI_ApplyCreatedWidgetSizing)

function Theme:ApplyButton(button, kind)
  button.__puiKind = kind
  return ns.Theme.WidgetSkins.UIButton(button)
end
Theme.ApplyButton = PUI_OptionsProfiler:Def("Theme.ApplyButton", Theme.ApplyButton)

local WHITE8 = "Interface\\Buttons\\WHITE8x8"

local PUI_CONTROL_METRICS = {
  controlHeight = 20,
  sliderInputWidth = 58,
  widgetBoxHeight = 56,
  treeGroupWidth = 240,
  inlineGroupPaddingX = 8,
  inlineGroupPaddingY = 8,
  treeButtonGap = 6,
  treeGroupTopInset = 10,
}

local PUI_SLIDER_MIN_TRACK_WIDTH = 120

local PUI_COMPACT_CONTROL_METRICS = {
  controlHeight = 18,
  sliderInputWidth = 58,
  widgetBoxHeight = 38,
  treeGroupWidth = 240,
  inlineGroupPaddingX = 8,
  inlineGroupPaddingY = 8,
  treeButtonGap = 6,
  treeGroupTopInset = 10,
}

local PUI_COMPACT_INLINE_CONTROL_METRICS = {
  controlHeight = 14,
  sliderInputWidth = 58,
  widgetBoxHeight = 24,
  treeGroupWidth = 240,
  inlineGroupPaddingX = 8,
  inlineGroupPaddingY = 8,
  treeButtonGap = 6,
  treeGroupTopInset = 10,
}

local function IsCompactWidget(widget)
  return widget
    and widget.GetUserData
    and widget:GetUserData("puiDensity") == "compact"
end
IsCompactWidget = PUI_OptionsProfiler:Def("IsCompactWidget", IsCompactWidget)

local function IsCompactInlineWidget(widget)
  local widgetType = widget and widget.type
  return widgetType == "CheckBox"
    or widgetType == "PUI_Checkbox"
    or widgetType == "ColorPicker"
end
IsCompactInlineWidget = PUI_OptionsProfiler:Def("IsCompactInlineWidget", IsCompactInlineWidget)

local PUI_WIDGET_ROW_GEOMETRY = {
  rowHeight = PUI_CONTROL_METRICS.widgetBoxHeight,
  labelLeft = 8,
  labelRight = 8,
  labelTop = 4,
  labelHeight = 16,
  controlLeft = 12,
  controlRight = 12,
  controlTop = 24,
  controlBottom = 12,
  controlHeight = PUI_CONTROL_METRICS.controlHeight,
  controlYOffset = 0,
  valueWidth = PUI_CONTROL_METRICS.sliderInputWidth,
  valueGap = 4,
  controlGap = 4,
  buttonWidth = 40,
}

local PUI_COMPACT_WIDGET_ROW_GEOMETRY = {
  rowHeight = PUI_COMPACT_CONTROL_METRICS.widgetBoxHeight,
  labelLeft = 4,
  labelRight = 4,
  labelTop = 1,
  labelHeight = 14,
  controlLeft = 6,
  controlRight = 6,
  controlTop = 18,
  controlBottom = 2,
  controlHeight = PUI_COMPACT_CONTROL_METRICS.controlHeight,
  controlYOffset = 0,
  valueWidth = PUI_COMPACT_CONTROL_METRICS.sliderInputWidth,
  valueGap = 4,
  controlGap = 4,
  buttonWidth = 32,
}

local PUI_COMPACT_INLINE_WIDGET_ROW_GEOMETRY = {
  rowHeight = PUI_COMPACT_INLINE_CONTROL_METRICS.widgetBoxHeight,
  labelLeft = 4,
  labelRight = 4,
  labelTop = 0,
  labelHeight = 14,
  controlLeft = 6,
  controlRight = 6,
  controlTop = 5,
  controlBottom = 5,
  controlHeight = PUI_COMPACT_INLINE_CONTROL_METRICS.controlHeight,
  controlYOffset = 0,
  valueWidth = PUI_COMPACT_INLINE_CONTROL_METRICS.sliderInputWidth,
  valueGap = 4,
  controlGap = 4,
  buttonWidth = 32,
}

function Theme.GetOptionsPointerTargetSize(baseSize)
  if Addon:GetOptionsDB().largerPointerTargets ~= true then return baseSize end
  return math.max(baseSize, math.ceil(32 / Theme.GetOptionsUIScale()))
end
Theme.GetOptionsPointerTargetSize = PUI_OptionsProfiler:Def("Theme.GetOptionsPointerTargetSize", Theme.GetOptionsPointerTargetSize)

local optionsWidgetGeometryFontHeight
local optionsWidgetGeometryPointerSize
local optionsWidgetGeometry = {}

local function GetOptionsWidgetGeometry(widget)
  local fontHeight = math.max(Theme.GetOptionsFontHeight("body"), Theme.GetOptionsFontHeight("button"))
  local pointerSize = Theme.GetOptionsPointerTargetSize(0)
  if optionsWidgetGeometryFontHeight ~= fontHeight or optionsWidgetGeometryPointerSize ~= pointerSize then
    optionsWidgetGeometryFontHeight = fontHeight
    optionsWidgetGeometryPointerSize = pointerSize
    wipe(optionsWidgetGeometry)
  end

  local density = IsCompactWidget(widget)
    and (IsCompactInlineWidget(widget) and "inline" or "compact") or "normal"
  local cached = optionsWidgetGeometry[density]
  if cached then
    return cached.metrics, cached.geometry
  end

  local baseMetrics = density == "inline" and PUI_COMPACT_INLINE_CONTROL_METRICS
    or density == "compact" and PUI_COMPACT_CONTROL_METRICS or PUI_CONTROL_METRICS
  local baseGeometry = density == "inline" and PUI_COMPACT_INLINE_WIDGET_ROW_GEOMETRY
    or density == "compact" and PUI_COMPACT_WIDGET_ROW_GEOMETRY or PUI_WIDGET_ROW_GEOMETRY
  local metrics, geometry = {}, {}
  for key, value in pairs(baseMetrics) do metrics[key] = value end
  for key, value in pairs(baseGeometry) do geometry[key] = value end

  geometry.labelHeight = math.max(geometry.labelHeight, fontHeight)
  geometry.controlHeight = math.max(geometry.controlHeight, fontHeight + (density == "inline" and 0 or 4), pointerSize)
  if density ~= "inline" then
    geometry.controlTop = geometry.controlTop + geometry.labelHeight - baseGeometry.labelHeight
  end
  geometry.rowHeight = geometry.controlTop + geometry.controlHeight + geometry.controlBottom
  geometry.valueWidth = math.max(geometry.valueWidth, math.ceil(fontHeight * 3.25) + 6)
  geometry.buttonWidth = math.max(geometry.buttonWidth, fontHeight * 2 + 8, pointerSize)

  metrics.controlHeight = geometry.controlHeight
  metrics.widgetBoxHeight = geometry.rowHeight
  metrics.sliderInputWidth = geometry.valueWidth
  optionsWidgetGeometry[density] = { metrics = metrics, geometry = geometry }
  return metrics, geometry
end
GetOptionsWidgetGeometry = PUI_OptionsProfiler:Def("GetOptionsWidgetGeometry", GetOptionsWidgetGeometry)

function Theme.GetControlMetrics(widget)
  local metrics = GetOptionsWidgetGeometry(widget)
  return metrics
end
Theme.GetControlMetrics = PUI_OptionsProfiler:Def("Theme.GetControlMetrics", Theme.GetControlMetrics)

function Theme.GetWidgetRowGeometry(widget)
  local _, geometry = GetOptionsWidgetGeometry(widget)
  return geometry
end
Theme.GetWidgetRowGeometry = PUI_OptionsProfiler:Def("Theme.GetWidgetRowGeometry", Theme.GetWidgetRowGeometry)

function Theme.GetConfiguredOptionsWidgetColumns()
  local columns = Addon:GetOptionsDB().optionsWidgetColumns
  return columns == nil and "auto" or columns
end
Theme.GetConfiguredOptionsWidgetColumns = PUI_OptionsProfiler:Def("Theme.GetConfiguredOptionsWidgetColumns", Theme.GetConfiguredOptionsWidgetColumns)

-- The narrowest row that still leaves the slider a usable track beside its buttons and number box.
function Theme.GetOptionsRowMinimumWidth()
  local geometry = Theme.GetWidgetRowGeometry()
  return geometry.controlLeft + geometry.controlRight + geometry.controlHeight * 2
    + geometry.valueWidth + geometry.valueGap * 3 + PUI_SLIDER_MIN_TRACK_WIDTH
end
Theme.GetOptionsRowMinimumWidth = PUI_OptionsProfiler:Def("Theme.GetOptionsRowMinimumWidth", Theme.GetOptionsRowMinimumWidth)

function Theme.GetFittingOptionsColumns(availableWidth)
  return math.max(1, math.floor(availableWidth / Theme.GetOptionsRowMinimumWidth()))
end
Theme.GetFittingOptionsColumns = PUI_OptionsProfiler:Def("Theme.GetFittingOptionsColumns", Theme.GetFittingOptionsColumns)

function Theme.GetOptionsWidgetColumns(availableWidth)
  local configured = Theme.GetConfiguredOptionsWidgetColumns()
  local maxColumns = configured == "auto" and 4 or tonumber(configured) or 4
  maxColumns = math.max(1, math.min(5, maxColumns))

  if not availableWidth or availableWidth <= 0 then
    return maxColumns
  end

  return math.min(maxColumns, Theme.GetFittingOptionsColumns(availableWidth))
end
Theme.GetOptionsWidgetColumns = PUI_OptionsProfiler:Def("Theme.GetOptionsWidgetColumns", Theme.GetOptionsWidgetColumns)

-- arrangedShare is the part of a row that a page gives a control itself. Automatic keeps it while it fits.
function Theme.GetOptionsRowShare(availableWidth, arrangedShare)
  local columns = Theme.GetOptionsWidgetColumns(availableWidth)
  -- Five times 1/5 can round to more than the full width, which would wrap the last control.
  local share = columns > 1 and (1 - 1e-6) / columns or 1
  if arrangedShare and Theme.GetConfiguredOptionsWidgetColumns() == "auto" then
    return math.max(arrangedShare, share)
  end
  return share
end
Theme.GetOptionsRowShare = PUI_OptionsProfiler:Def("Theme.GetOptionsRowShare", Theme.GetOptionsRowShare)

function Theme.SetOptionsWidgetColumns(columns)
  local optionsDB = Addon:GetOptionsDB()

  if columns == "auto" then
    optionsDB.optionsWidgetColumns = nil
    return
  end

  columns = math.floor(tonumber(columns) or 4)
  optionsDB.optionsWidgetColumns = math.max(1, math.min(5, columns))
end
Theme.SetOptionsWidgetColumns = PUI_OptionsProfiler:Def("Theme.SetOptionsWidgetColumns", Theme.SetOptionsWidgetColumns)

local function IsKeptRegion(region, ...)
  for index = 1, select("#", ...) do
    if region == select(index, ...) then return true end
  end
  return false
end

-- Removes a frame's own artwork. Regions passed after the frame are left alone.
-- The texture is cleared as well, because Blizzard animations can restore alpha.
function Theme.StripTextures(frame, ...)
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:GetObjectType() == "Texture" and not IsKeptRegion(region, ...) then
      region:SetTexture(nil)
      region:SetAlpha(0)
    end
  end
end
Theme.StripTextures = PUI_OptionsProfiler:Def("Theme.StripTextures", Theme.StripTextures)

local function StripStatusBarMasks(bar)
  if bar.Mask then
    bar.Mask:Hide()
  end

  for _, region in ipairs({ bar:GetRegions() }) do
    if region:IsObjectType("MaskTexture") then
      region:Hide()
    end
  end
end
StripStatusBarMasks = PUI_OptionsProfiler:Def("StripStatusBarMasks", StripStatusBarMasks)

Theme.statusBarRoles = {
  health = {
    border = { enabled = true, thickness = 1, color = {0, 0, 0, 1} },
  },
  primary = {
    border = { enabled = true, thickness = 1, color = {0, 0, 0, 1} },
  },
  secondary = {
    border = { enabled = true, thickness = 1, color = {0, 0, 0, 1} },
  },
  secondaryRune = {
    border = { enabled = true, thickness = 1, color = {0, 0, 0, 1} },
  },
  class = {
    border = { enabled = true, thickness = 1, color = {0, 0, 0, 1} },
  },
}

local function EnsureStatusBarBorder(bar)
  if bar._puiStatusBorder then
    return bar._puiStatusBorder
  end

  local function NewEdge()
    local t = bar:CreateTexture(nil, "OVERLAY")
    Pixel.SetTexture(t, WHITE8)
    t:Hide()
    return t
  end
  NewEdge = PUI_OptionsProfiler:DefCallback("EnsureStatusBarBorder > NewEdge", NewEdge)

  bar._puiStatusBorder = {
    top    = NewEdge(),
    bottom = NewEdge(),
    left   = NewEdge(),
    right  = NewEdge(),
  }
  return bar._puiStatusBorder
end
EnsureStatusBarBorder = PUI_OptionsProfiler:Def("EnsureStatusBarBorder", EnsureStatusBarBorder)

function Theme.ApplyStatusBarBorder(bar, opts)
  local enabled   = (opts.enabled ~= false)
  local thickness = opts.thickness
  if thickness < 0 then thickness = 0 end
  if thickness > 12 then thickness = 12 end

  local r, g, b, a = unpack(opts.color)
  local border = EnsureStatusBarBorder(bar)

  if not enabled or thickness == 0 then
    border.top:Hide()
    border.bottom:Hide()
    border.left:Hide()
    border.right:Hide()
    return
  end

  -- Top
  border.top:ClearAllPoints()
  Pixel.Point(border.top, "TOPLEFT", bar, "TOPLEFT", -thickness, thickness)
  Pixel.Point(border.top, "TOPRIGHT", bar, "TOPRIGHT", thickness, thickness)
  Pixel.Height(border.top, thickness)

  -- Bottom
  border.bottom:ClearAllPoints()
  Pixel.Point(border.bottom, "BOTTOMLEFT", bar, "BOTTOMLEFT", -thickness, -thickness)
  Pixel.Point(border.bottom, "BOTTOMRIGHT", bar, "BOTTOMRIGHT", thickness, -thickness)
  Pixel.Height(border.bottom, thickness)

  -- Left
  border.left:ClearAllPoints()
  Pixel.Point(border.left, "TOPLEFT", bar, "TOPLEFT", -thickness, thickness)
  Pixel.Point(border.left, "BOTTOMLEFT", bar, "BOTTOMLEFT", -thickness, -thickness)
  Pixel.Width(border.left, thickness)

  -- Right
  border.right:ClearAllPoints()
  Pixel.Point(border.right, "TOPRIGHT", bar, "TOPRIGHT", thickness, thickness)
  Pixel.Point(border.right, "BOTTOMRIGHT", bar, "BOTTOMRIGHT", thickness, -thickness)
  Pixel.Width(border.right, thickness)

  Pixel.SetVertexColor(border.top, r, g, b, a)
  Pixel.SetVertexColor(border.bottom, r, g, b, a)
  Pixel.SetVertexColor(border.left, r, g, b, a)
  Pixel.SetVertexColor(border.right, r, g, b, a)

  border.top:Show()
  border.bottom:Show()
  border.left:Show()
  border.right:Show()
end
Theme.ApplyStatusBarBorder = PUI_OptionsProfiler:Def("Theme.ApplyStatusBarBorder", Theme.ApplyStatusBarBorder)

function Theme.SkinStatusBar(bar, role)
  local texPath = ns.Theme.GetBarTexture()

  StripStatusBarMasks(bar)

  Pixel.SetStatusBarTexture(bar, texPath)
  bar:GetStatusBarTexture():SetHorizTile(false)

  if bar.bg then
    Pixel.SetTexture(bar.bg, texPath)
    Pixel.SetVertexColor(bar.bg, 0, 0, 0, 0.6)
  end

  Theme.ApplyStatusBarBorder(bar, Theme.statusBarRoles[role].border)
end
Theme.SkinStatusBar = PUI_OptionsProfiler:Def("Theme.SkinStatusBar", Theme.SkinStatusBar)

function Theme.TintTexture(texture, color, alphaMultiplier)
  Pixel.SetVertexColor(texture, color[1], color[2], color[3], (color[4] or 1) * (alphaMultiplier or 1))
end
Theme.TintTexture = PUI_OptionsProfiler:Def("TintTexture", Theme.TintTexture)

-- The background and border of sliders, edit boxes and their buttons.
function Theme.CreateControlChrome(parent)
  local background = parent:CreateTexture(nil, "BACKGROUND")
  Pixel.SetTexture(background, WHITE8)

  local border = Pixel.CreateEdges(parent, "BORDER")

  for _, texture in pairs(border) do
    Pixel.SetTexture(texture, WHITE8)
  end

  return {
    background = background,
    border = border,
  }
end
Theme.CreateControlChrome = PUI_OptionsProfiler:Def("CreateControlChrome", Theme.CreateControlChrome)

function Theme.LayoutControlChrome(parent, chrome)
  local edge = Theme.ControlBorderSize
  local border = chrome.border

  chrome.background:ClearAllPoints()
  Pixel.Point(chrome.background, "TOPLEFT", parent, "TOPLEFT", edge, -edge)
  Pixel.Point(chrome.background, "BOTTOMRIGHT", parent, "BOTTOMRIGHT", -edge, edge)

  border.top:ClearAllPoints()
  Pixel.Point(border.top, "TOPLEFT", parent, "TOPLEFT", 0, 0)
  Pixel.Point(border.top, "TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  Pixel.Height(border.top, edge)

  border.bottom:ClearAllPoints()
  Pixel.Point(border.bottom, "BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
  Pixel.Point(border.bottom, "BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
  Pixel.Height(border.bottom, edge)

  border.left:ClearAllPoints()
  Pixel.Point(border.left, "TOPLEFT", parent, "TOPLEFT", 0, -edge)
  Pixel.Point(border.left, "BOTTOMLEFT", parent, "BOTTOMLEFT", 0, edge)
  Pixel.Width(border.left, edge)

  border.right:ClearAllPoints()
  Pixel.Point(border.right, "TOPRIGHT", parent, "TOPRIGHT", 0, -edge)
  Pixel.Point(border.right, "BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, edge)
  Pixel.Width(border.right, edge)
end
Theme.LayoutControlChrome = PUI_OptionsProfiler:Def("LayoutControlChrome", Theme.LayoutControlChrome)

function Theme.SetControlChromeColors(chrome, backgroundColor, borderColor, alphaMultiplier)
  Theme.TintTexture(chrome.background, backgroundColor, alphaMultiplier)

  for _, texture in pairs(chrome.border) do
    Theme.TintTexture(texture, borderColor, alphaMultiplier)
  end
end
Theme.SetControlChromeColors = PUI_OptionsProfiler:Def("SetControlChromeColors", Theme.SetControlChromeColors)

local textureBackdrops = setmetatable({}, { __mode = "k" })

local function _PUI_EnsureTextureBackdrop(frame)
  local backdrop = textureBackdrops[frame]
  if backdrop then
    return backdrop
  end

  local function CreateTexture(subLevel)
    local texture = frame:CreateTexture(nil, "BACKGROUND", nil, subLevel)
    Pixel.SetTexture(texture, "Interface\\Buttons\\WHITE8x8")
    Theme.MarkCreatedWidgetChrome(texture)
    return texture
  end
  CreateTexture = PUI_OptionsProfiler:DefCallback("_PUI_EnsureTextureBackdrop > CreateTexture", CreateTexture)

  backdrop = {
    textures = {
      background = CreateTexture(-8),
      top = CreateTexture(-7),
      bottom = CreateTexture(-7),
      left = CreateTexture(-7),
      right = CreateTexture(-7),
    },
  }
  textureBackdrops[frame] = backdrop
  return backdrop
end
_PUI_EnsureTextureBackdrop = PUI_OptionsProfiler:Def("_PUI_EnsureTextureBackdrop", _PUI_EnsureTextureBackdrop)

function Theme.SetTextureBackdrop(frame, preset, edgeSize)
  local state = _PUI_EnsureTextureBackdrop(frame)
  local backdrop = state.textures

  if state.edgeSize ~= edgeSize then
    state.edgeSize = edgeSize

    backdrop.background:ClearAllPoints()
    Pixel.Point(backdrop.background, "TOPLEFT", frame, "TOPLEFT", 1, -1)
    Pixel.Point(backdrop.background, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)

    backdrop.top:ClearAllPoints()
    Pixel.Point(backdrop.top, "TOPLEFT", frame, "TOPLEFT", 0, 0)
    Pixel.Point(backdrop.top, "TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    Pixel.Height(backdrop.top, edgeSize)

    backdrop.bottom:ClearAllPoints()
    Pixel.Point(backdrop.bottom, "BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    Pixel.Point(backdrop.bottom, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    Pixel.Height(backdrop.bottom, edgeSize)

    backdrop.left:ClearAllPoints()
    Pixel.Point(backdrop.left, "TOPLEFT", frame, "TOPLEFT", 0, 0)
    Pixel.Point(backdrop.left, "BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    Pixel.Width(backdrop.left, edgeSize)

    backdrop.right:ClearAllPoints()
    Pixel.Point(backdrop.right, "TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    Pixel.Point(backdrop.right, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    Pixel.Width(backdrop.right, edgeSize)

    local showBorder = edgeSize > 0
    backdrop.top:SetShown(showBorder)
    backdrop.bottom:SetShown(showBorder)
    backdrop.left:SetShown(showBorder)
    backdrop.right:SetShown(showBorder)
  end

  local bg = preset.bg
  local border = preset.border

  backdrop.background:Show()
  local showBorder = edgeSize > 0
  backdrop.top:SetShown(showBorder)
  backdrop.bottom:SetShown(showBorder)
  backdrop.left:SetShown(showBorder)
  backdrop.right:SetShown(showBorder)
  Pixel.SetVertexColor(backdrop.background, bg[1], bg[2], bg[3], bg[4])
  Pixel.SetVertexColor(backdrop.top, border[1], border[2], border[3], border[4])
  Pixel.SetVertexColor(backdrop.bottom, border[1], border[2], border[3], border[4])
  Pixel.SetVertexColor(backdrop.left, border[1], border[2], border[3], border[4])
  Pixel.SetVertexColor(backdrop.right, border[1], border[2], border[3], border[4])
end
Theme.SetTextureBackdrop = PUI_OptionsProfiler:Def("Theme.SetTextureBackdrop", Theme.SetTextureBackdrop)

function Theme.SetSquareBackdrop(frame, preset, edgeSize)
  if not preset then
    local colors = Theme.GetColors()
    preset = {
      bg = colors.background,
      border = colors.border,
    }
  end

  edgeSize = edgeSize or Theme.GetEdgeSize()
  local showBorder = edgeSize > 0

  if frame.__puiUseTextureBackdrop == true then
    Theme.SetTextureBackdrop(frame, preset, edgeSize)
    return
  end

  local bgFrame = frame.__puiIsBackdropFrame and frame or EnsureBackdropFrame(frame)

  -- Include the owner and skinning path in backdrop error locals.
  if not ns.Client.IsForever and bgFrame.__puiCreatedWidgetChrome
    and bgFrame.__puiSquareBackdropEdgeSize == nil
  then
    local owner = frame:GetDebugName(true)
    if canaccessvalue(owner) then
      bgFrame.__puiBackdropOwner = owner
    end

    local stack = debugstack(2, 10, 0)
    if canaccessvalue(stack) then
      local sites = {}
      for site in stack:gmatch("Interface/AddOns/(PleebUI[%w_]*/[^:\r\n]+%.lua:%d+)") do
        if not site:find("/Libs/", 1, true) then
          sites[#sites + 1] = site
        end
      end
      bgFrame.__puiBackdropSites = table.concat(sites, " <- ")
    end
  end

  if bgFrame.__puiSquareBackdropEdgeSize ~= edgeSize or not bgFrame:GetBackdrop() then
    bgFrame.__puiSquareBackdropEdgeSize = edgeSize

    local inset = showBorder and 1 or 0
    bgFrame:SetBackdrop({
      bgFile   = "Interface\\Buttons\\WHITE8x8",
      edgeFile = showBorder and "Interface\\Buttons\\WHITE8x8" or nil,
      tile     = false,
      edgeSize = showBorder and edgeSize or nil,
      insets   = { left = inset, right = inset, top = inset, bottom = inset },
    })
  end

  local bg = preset.bg
  local border = preset.border

  bgFrame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])

  if showBorder then
    bgFrame:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
  end
end
Theme.SetSquareBackdrop = PUI_OptionsProfiler:Def("Theme.SetSquareBackdrop", Theme.SetSquareBackdrop)

function Theme.SetOptionsTooltipSkin(tooltip, enabled)
  if tooltip:IsForbidden() then return end

  if enabled ~= true then
    local backdrop = textureBackdrops[tooltip]
    if backdrop then
      for _, texture in pairs(backdrop.textures) do texture:Hide() end
    end
    if tooltip.__puiOptionsTooltipNineSliceAlpha ~= nil then
      tooltip.NineSlice:SetAlpha(tooltip.__puiOptionsTooltipNineSliceAlpha)
      tooltip.__puiOptionsTooltipNineSliceAlpha = nil
    end
    return
  end

  if tooltip.__puiOptionsTooltipNineSliceAlpha == nil then
    tooltip.__puiOptionsTooltipNineSliceAlpha = tooltip.NineSlice:GetAlpha()
  end
  -- Blizzard reapplies its NineSlice layout when tooltip content changes.
  tooltip.NineSlice:SetAlpha(0)

  local colors = Theme.GetColors()
  local color = colors.background
  Theme.SetTextureBackdrop(tooltip, {
    bg = { color[1], color[2], color[3], 1 },
    border = colors.border,
  }, Theme.GetEdgeSize())
end
Theme.SetOptionsTooltipSkin = PUI_OptionsProfiler:Def("Theme.SetOptionsTooltipSkin", Theme.SetOptionsTooltipSkin)

local PUI_SELF_SKINNING_WIDGET_TYPES = {
  PUI_Button = true,
  PUI_Dropdown = true,
  PUI_FontDropdown = true,
  PUI_EditBox = true,
  PUI_MultiLineEditBox = true,
  PUI_Slider = true,
  PUI_PalettePreview = true,
}

local PUI_ACE3_SKIN_METHODS = {
  Button = "Button",
  CheckBox = "Checkbox",
  EditBox = "EditBox",
  MultiLineEditBox = "EditBox",
  ColorPicker = "ColorPicker",
  Dropdown = "Dropdown",
  LQDropdown = "Dropdown",
  LSM30_Font = "Dropdown",
  LSM30_Sound = "Dropdown",
  LSM30_Border = "Dropdown",
  LSM30_Background = "Dropdown",
  LSM30_Statusbar = "Dropdown",
  Keybinding = "Keybinding",
  ["Dropdown-Pullout"] = "DropdownPullout",
  ["Dropdown-Item-Toggle"] = "DropdownItem",
  ["Dropdown-Item-Execute"] = "DropdownItem",
  Label = "Label",
  InteractiveLabel = "Label",
  Heading = "Heading",
  InlineGroup = "InlineGroup",
  TreeGroup = "TreeGroup",
  TabGroup = "TabGroup",
}

local function _PUI_ApplyAce3Skin(widget)
  if PUI_SELF_SKINNING_WIDGET_TYPES[widget.type] then
    widget:RefreshTheme()
    return
  end

  local skins = Theme.WidgetSkins
  local skinMethod = PUI_ACE3_SKIN_METHODS[widget.type]

  if skinMethod then
    return skins[skinMethod](widget)
  end

  if widget.type == "ScrollFrame" then
    skins.ScrollFrame(widget)
    return
  end

  if widget.type == "Window" then
    skins.Frame(widget.content:GetParent())
    skins.CloseButton(widget.closebutton)

    if widget.scrollbar then
      skins.Scrollbar(widget.scrollbar)
    end
    return
  end

  if widget.type == "DropdownGroup" then
    skins.Frame(widget.content:GetParent())

    if widget.dropdown then
      ns.AceHooks.TakeOwnership(widget.dropdown)
    end

    return
  end

  if widget.type == "Frame" then
    skins.Frame(widget.content:GetParent())

    if widget.scrollbar then
      skins.Scrollbar(widget.scrollbar)
    end
  end
end
_PUI_ApplyAce3Skin = PUI_OptionsProfiler:Def("_PUI_ApplyAce3Skin", _PUI_ApplyAce3Skin)

  Theme.ApplyCreatedWidgetSizing = _PUI_ApplyCreatedWidgetSizing
  Theme.ApplyAce3Skin = _PUI_ApplyAce3Skin

  local function _PUI_InitializeCreatedWidget(widget)
    Theme.ApplyCreatedWidgetSizing(widget)
    widget.__puiCreatedWidgetInitialized = true
    Theme.ApplyAce3Skin(widget)
    Theme.ApplyCreatedWidgetFonts(widget)
    Theme.ApplyWidgetRowBackground(widget)
  end
_PUI_InitializeCreatedWidget = PUI_OptionsProfiler:Def("_PUI_InitializeCreatedWidget", _PUI_InitializeCreatedWidget)

Theme.InitializeCreatedWidget = _PUI_InitializeCreatedWidget
