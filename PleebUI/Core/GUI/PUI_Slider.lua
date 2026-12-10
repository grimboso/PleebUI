local _, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local Theme = ns.Theme
local Pixel = ns.Pixel
local AceGUI = LibStub("AceGUI-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")

local TYPE = "PUI_Slider"
local VERSION = 8
local WHITE8 = "Interface\\Buttons\\WHITE8x8"

local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local tonumber = tonumber
local type = type

local function TintTexture(texture, color, alphaMultiplier)
  Pixel.SetVertexColor(texture,
    color[1],
    color[2],
    color[3],
    (color[4] or 1) * (alphaMultiplier or 1)
  )
end
TintTexture = PUI_OptionsProfiler:Def("TintTexture", TintTexture)


local function CreateControlChrome(parent)
  local background = parent:CreateTexture(nil, "BACKGROUND")
  Pixel.SetTexture(background, WHITE8)

  local border = {
    top = parent:CreateTexture(nil, "BORDER"),
    bottom = parent:CreateTexture(nil, "BORDER"),
    left = parent:CreateTexture(nil, "BORDER"),
    right = parent:CreateTexture(nil, "BORDER"),
  }

  for _, texture in pairs(border) do
    Pixel.SetTexture(texture, WHITE8)
  end

  return {
    background = background,
    border = border,
  }
end
CreateControlChrome = PUI_OptionsProfiler:Def("CreateControlChrome", CreateControlChrome)


local function LayoutControlChrome(parent, chrome)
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
LayoutControlChrome = PUI_OptionsProfiler:Def("LayoutControlChrome", LayoutControlChrome)


local function SetControlChromeColors(chrome, backgroundColor, borderColor, alphaMultiplier)
  TintTexture(chrome.background, backgroundColor, alphaMultiplier)

  for _, texture in pairs(chrome.border) do
    TintTexture(texture, borderColor, alphaMultiplier)
  end
end
SetControlChromeColors = PUI_OptionsProfiler:Def("SetControlChromeColors", SetControlChromeColors)


local function FormatValue(self, value)
  local text = ("%.2f"):format(self.ispercent and value * 100 or value)
  text = text:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
  return self.ispercent and text .. "%" or text
end
FormatValue = PUI_OptionsProfiler:Def("FormatValue", FormatValue)


local function RefreshValidationMessage(self)
  local geom = Theme.GetWidgetRowGeometry(self)
  local message = self.inputErrorText
  Theme.ApplyFont(message, "body")
  local colors = Theme.GetColors()
  local color = self.disabled and colors.disabledText or colors.text
  message:SetTextColor(color[1], color[2], color[3], color[4])
  message:ClearAllPoints()
  Pixel.Point(message, "TOPLEFT", self.frame, "TOPLEFT", geom.controlLeft, -geom.rowHeight)
  Pixel.Point(message, "TOPRIGHT", self.frame, "TOPRIGHT", -geom.controlRight, -geom.rowHeight)
  message:SetText(self.inputError or "")
  message:SetShown(self.inputError ~= nil)
  local height = geom.rowHeight + (self.inputError and message:GetStringHeight() + 4 or 0)
  if self.frame.height ~= height then
    self:SetHeight(height)
    if self.parent then self.parent:DoLayout() end
  end
end
RefreshValidationMessage = PUI_OptionsProfiler:Def("RefreshValidationMessage", RefreshValidationMessage)


local function UpdateText(self)
  self.inputError = nil
  self.editbox:SetText(FormatValue(self, self.value or 0))
  RefreshValidationMessage(self)
end
UpdateText = PUI_OptionsProfiler:Def("UpdateText", UpdateText)


local function GetAdjustmentStep(self)
  if self.step and self.step > 0 then return self.step end
  return self.ispercent and 0.01 or 1
end
GetAdjustmentStep = PUI_OptionsProfiler:Def("GetAdjustmentStep", GetAdjustmentStep)


local function HideSliderTooltip(self)
  local tooltip = self.hintTooltip
  if tooltip and tooltip:GetOwner() == self.frame then tooltip:Hide() end
  self.hintTooltip = nil
end
HideSliderTooltip = PUI_OptionsProfiler:Def("HideSliderTooltip", HideSliderTooltip)


local function ShowSliderTooltip(self)
  HideSliderTooltip(self)
  self:Fire("OnEnter")
  local tooltip = AceConfigDialog.tooltip
  if not tooltip:IsShown() or tooltip:GetOwner() ~= self.frame then
    tooltip:SetOwner(self.frame, "ANCHOR_RIGHT")
    tooltip:SetText(self.label:GetText() or "")
  end
  local colors = Theme.GetColors()
  tooltip:AddLine("Range: " .. FormatValue(self, self.min or 0) .. " - " .. FormatValue(self, self.max or 100),
    colors.text[1], colors.text[2], colors.text[3], true)
  local step = GetAdjustmentStep(self)
  tooltip:AddLine("Step: " .. FormatValue(self, step), colors.mutedText[1], colors.mutedText[2], colors.mutedText[3], true)
  tooltip:AddLine("Shift + mouse wheel to adjust.", colors.mutedText[1], colors.mutedText[2], colors.mutedText[3], true)
  if self.inputError then tooltip:AddLine(self.inputError, colors.accent[1], colors.accent[2], colors.accent[3], true) end
  tooltip:Show()
  self.hintTooltip = tooltip
end
ShowSliderTooltip = PUI_OptionsProfiler:Def("ShowSliderTooltip", ShowSliderTooltip)


local function RefreshStepButtonVisualState(button)
  local background, border, text = Theme.GetControlStateColors(
    not button:IsEnabled(), button.__puiHovered == true, button.__puiPressed == true
  )
  SetControlChromeColors(button.chrome, background, border, 1)
  button.text:SetTextColor(text[1], text[2], text[3], text[4])
end
RefreshStepButtonVisualState = PUI_OptionsProfiler:Def("RefreshStepButtonVisualState", RefreshStepButtonVisualState)


local function RefreshVisualState(self)
  local colors = Theme.GetColors()
  local disabled = self.disabled == true
  local textColor = disabled and colors.disabledText or colors.text
  local controlColor = disabled and colors.disabledControl or colors.control
  local borderColor = disabled and colors.disabledControlBorder or colors.controlBorder
  local editControl, editBorder = Theme.GetControlStateColors(
    disabled, self.editbox.__puiHovered == true, false, self.editbox:HasFocus()
  )
  local thumbColor = disabled and colors.disabledText or colors.accent

  self.label:SetTextColor(
    textColor[1],
    textColor[2],
    textColor[3],
    textColor[4]
  )

  SetControlChromeColors(self.sliderChrome, controlColor, borderColor, 1)
  SetControlChromeColors(self.editboxChrome, editControl, editBorder, 1)

  TintTexture(self.thumb, thumbColor, 1)
  local fillColor = disabled and colors.disabledControlBorder or colors.accent
  TintTexture(self.sliderFill, fillColor, 0.32)
  self.sliderFill:SetShown(self.value ~= nil and self.value ~= self.min)
  for _, button in ipairs({ self.minusButton, self.plusButton }) do
    local atLimit = button == self.minusButton
      and (self.value or 0) <= (self.min or 0)
      or button == self.plusButton and (self.value or 0) >= (self.max or 100)
    local buttonDisabled = disabled or atLimit
    if buttonDisabled then button:Disable() else button:Enable() end
    RefreshStepButtonVisualState(button)
  end
  self.editbox:SetTextColor(
    textColor[1],
    textColor[2],
    textColor[3],
    textColor[4]
  )
end
RefreshVisualState = PUI_OptionsProfiler:Def("RefreshVisualState", RefreshVisualState)


local function GetValueGeometry(frameWidth, geom)
  local availableWidth = math_max(4, frameWidth - geom.controlLeft - geom.controlRight)
  local gap = math_min(geom.valueGap, math_max(0, (availableWidth - 4) / 3))
  local buttonWidth = math_min(geom.controlHeight, math_max(1, math_floor((availableWidth - gap * 3 - 2) / 4)))
  local pointerSize = Theme.GetOptionsPointerTargetSize(0)
  if availableWidth >= pointerSize * 2 + gap * 3 + geom.valueWidth + 36 then
    buttonWidth = math_max(buttonWidth, pointerSize)
  end
  local remainingWidth = math_max(2, availableWidth - buttonWidth * 2 - gap * 3)
  local valueWidth = math_min(geom.valueWidth, math_max(1, remainingWidth - math_min(36, remainingWidth * 0.4)))
  return valueWidth, gap, buttonWidth
end
GetValueGeometry = PUI_OptionsProfiler:Def("GetValueGeometry", GetValueGeometry)


local function LayoutWidget(self, width)
  local geom = Theme.GetWidgetRowGeometry(self)
  local frameWidth = tonumber(width) or self.frame:GetWidth() or 200
  local valueWidth, valueGap, buttonWidth = GetValueGeometry(frameWidth, geom)

  self.label:ClearAllPoints()
  Pixel.Point(self.label, "TOPLEFT", self.frame, "TOPLEFT", geom.labelLeft, -geom.labelTop)
  Pixel.Point(self.label, "TOPRIGHT", self.frame, "TOPRIGHT", -geom.labelRight, -geom.labelTop)
  Pixel.Height(self.label, geom.labelHeight)

  if not self.slider.__puiDragGeometry then
    self.slider:ClearAllPoints()
    Pixel.Point(self.slider, "TOPLEFT", self.frame, "TOPLEFT", geom.controlLeft, -geom.controlTop)
    Pixel.Point(self.slider,
      "TOPRIGHT",
      self.frame,
      "TOPRIGHT",
      -(geom.controlRight + valueWidth + buttonWidth * 2 + valueGap * 3),
      -geom.controlTop
    )
    Pixel.Height(self.slider, geom.controlHeight)
  end

  self.plusButton:ClearAllPoints()
  Pixel.Point(self.plusButton, "TOPRIGHT", self.frame, "TOPRIGHT", -geom.controlRight, -geom.controlTop)
  Pixel.Size(self.plusButton, buttonWidth, geom.controlHeight)
  self.editbox:ClearAllPoints()
  Pixel.Point(self.editbox, "TOPRIGHT", self.plusButton, "TOPLEFT", -valueGap, 0)
  Pixel.Size(self.editbox, valueWidth, geom.controlHeight)

  self.minusButton:ClearAllPoints()
  Pixel.Point(self.minusButton, "TOPRIGHT", self.editbox, "TOPLEFT", -valueGap, 0)
  Pixel.Size(self.minusButton, buttonWidth, geom.controlHeight)
  LayoutControlChrome(self.minusButton, self.minusButton.chrome)
  LayoutControlChrome(self.plusButton, self.plusButton.chrome)

  local thumbSize = geom.controlHeight - 4
  Pixel.Size(self.thumb, thumbSize, thumbSize)
  LayoutControlChrome(self.slider, self.sliderChrome)
  local edge = Theme.ControlBorderSize
  self.sliderFill:ClearAllPoints()
  Pixel.Point(self.sliderFill, "TOPLEFT", self.slider, "TOPLEFT", edge, -edge)
  Pixel.Point(self.sliderFill, "BOTTOMLEFT", self.slider, "BOTTOMLEFT", edge, edge)
  Pixel.Point(self.sliderFill, "RIGHT", self.thumb, "CENTER", 0, 0)
  LayoutControlChrome(self.editbox, self.editboxChrome)
  RefreshValidationMessage(self)
end
LayoutWidget = PUI_OptionsProfiler:Def("LayoutWidget", LayoutWidget)


local function SliderModifierChanged(frame)
  frame:EnableMouseWheel(not frame.obj.disabled and frame.__puiHovered == true and IsShiftKeyDown())
end
SliderModifierChanged = PUI_OptionsProfiler:Def("SliderModifierChanged", SliderModifierChanged)


local function ControlOnEnter(frame)
  frame.__puiHovered = true
  frame:RegisterEvent("MODIFIER_STATE_CHANGED")
  SliderModifierChanged(frame)
  ShowSliderTooltip(frame.obj)
end
ControlOnEnter = PUI_OptionsProfiler:Def("ControlOnEnter", ControlOnEnter)


local function ControlOnLeave(frame)
  frame.__puiHovered = nil
  frame:UnregisterEvent("MODIFIER_STATE_CHANGED")
  frame:EnableMouseWheel(false)
  HideSliderTooltip(frame.obj)
  frame.obj:Fire("OnLeave")
end
ControlOnLeave = PUI_OptionsProfiler:Def("ControlOnLeave", ControlOnLeave)


local function FrameOnMouseDown()
  AceGUI:ClearFocus()
end
FrameOnMouseDown = PUI_OptionsProfiler:Def("FrameOnMouseDown", FrameOnMouseDown)


local function ShouldCommitOnRelease(self)
  if self.commitOnRelease == true then
    return true
  end

  local option = self:GetUserData("option")
  local optionArg = option and option.arg

  return self:GetUserData("appName") == "PleebUI"
    and type(optionArg) == "table"
    and optionArg.puiRefreshOnRelease == true
end
ShouldCommitOnRelease = PUI_OptionsProfiler:Def("ShouldCommitOnRelease", ShouldCommitOnRelease)


local function SliderOnValueChanged(frame, newValue)
  local self = frame.obj

  if frame.setup then
    return
  end

  if self.step and self.step > 0 and newValue ~= self.min and newValue ~= self.max then
    local minValue = self.min or 0
    newValue = math_floor((newValue - minValue) / self.step + 0.5) * self.step + minValue
  end
  newValue = math_max(self.min or 0, math_min(self.max or 100, newValue))
  if frame:GetValue() ~= newValue then
    frame.setup = true
    frame:SetValue(newValue)
    frame.setup = nil
  end

  if newValue ~= self.value and not self.disabled then
    self.value = newValue

    if ShouldCommitOnRelease(self) then
      local option = self:GetUserData("option")
      local optionArg = option and option.arg
      local preview = type(optionArg) == "table" and optionArg.puiLivePreview
      if type(preview) == "function" then
        self.livePreview = preview
        preview(newValue)
      end
      self:Fire("OnValueChanging", newValue)
    else
      self:Fire("OnValueChanged", newValue)
    end
  end

  UpdateText(self)
  RefreshVisualState(self)
end
SliderOnValueChanged = PUI_OptionsProfiler:Def("SliderOnValueChanged", SliderOnValueChanged)


local function FireSliderCommit(self)
  if self:GetUserData("appName") == "PleebUI"
    and not ShouldCommitOnRelease(self)
  then
    return
  end

  self:Fire("OnMouseUp", self.value)
end
FireSliderCommit = PUI_OptionsProfiler:Def("FireSliderCommit", FireSliderCommit)


local function SliderOnMouseDown(frame, button)
  if button ~= "LeftButton" or frame.obj.disabled then return end
  local option = frame.obj:GetUserData("option")
  local optionArg = option and option.arg
  if type(optionArg) ~= "table" or optionArg.puiStableDrag ~= true then return end

  -- Native slider input needs a stationary track while its value resizes the window.
  local left, bottom = frame:GetLeft(), frame:GetBottom()
  local width, height = frame:GetSize()
  frame.__puiDragGeometry = true
  frame:ClearAllPoints()
  frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
  frame:SetSize(width, height)
end
SliderOnMouseDown = PUI_OptionsProfiler:Def("SliderOnMouseDown", SliderOnMouseDown)


local function RestoreSliderDragLayout(frame)
  if not frame.__puiDragGeometry then return end
  frame.__puiDragGeometry = nil
  frame.setup = true
  LayoutWidget(frame.obj, frame.obj.frame:GetWidth())
  frame:SetValue(frame.obj.value)
  frame.setup = nil
end
RestoreSliderDragLayout = PUI_OptionsProfiler:Def("RestoreSliderDragLayout", RestoreSliderDragLayout)


local function SliderOnMouseUp(frame, button)
  if button ~= "LeftButton" then return end
  RestoreSliderDragLayout(frame)
  FireSliderCommit(frame.obj)
end
SliderOnMouseUp = PUI_OptionsProfiler:Def("SliderOnMouseUp", SliderOnMouseUp)


local function AdjustValue(self, direction)
  if self.disabled then return end
  AceGUI:ClearFocus()
  local step = GetAdjustmentStep(self)
  local value = math_max(self.min, math_min(self.max, self.value + direction * step))
  if value == self.value then return end
  self.slider:SetValue(value)
  FireSliderCommit(self)
end
AdjustValue = PUI_OptionsProfiler:Def("AdjustValue", AdjustValue)


local function SliderOnMouseWheel(frame, delta)
  if not IsShiftKeyDown() or frame.__puiHovered ~= true then return end
  AdjustValue(frame.obj, delta > 0 and 1 or -1)
end
SliderOnMouseWheel = PUI_OptionsProfiler:Def("SliderOnMouseWheel", SliderOnMouseWheel)


local function StepButtonOnClick(button)
  AdjustValue(button.obj, button.direction)
end
StepButtonOnClick = PUI_OptionsProfiler:Def("StepButtonOnClick", StepButtonOnClick)


local function StepButtonOnEnter(button)
  button.__puiHovered = true
  RefreshStepButtonVisualState(button)
  ShowSliderTooltip(button.obj)
end
StepButtonOnEnter = PUI_OptionsProfiler:Def("StepButtonOnEnter", StepButtonOnEnter)


local function StepButtonOnLeave(button)
  button.__puiHovered = nil
  button.__puiPressed = nil
  RefreshStepButtonVisualState(button)
  HideSliderTooltip(button.obj)
  button.obj:Fire("OnLeave")
end
StepButtonOnLeave = PUI_OptionsProfiler:Def("StepButtonOnLeave", StepButtonOnLeave)


local function StepButtonOnMouseDown(button, mouseButton)
  if mouseButton ~= "LeftButton" then return end
  button.__puiPressed = true
  RefreshStepButtonVisualState(button)
end
StepButtonOnMouseDown = PUI_OptionsProfiler:Def("StepButtonOnMouseDown", StepButtonOnMouseDown)


local function StepButtonOnMouseUp(button, mouseButton)
  if mouseButton ~= "LeftButton" then return end
  button.__puiPressed = nil
  RefreshStepButtonVisualState(button)
end
StepButtonOnMouseUp = PUI_OptionsProfiler:Def("StepButtonOnMouseUp", StepButtonOnMouseUp)


local function SliderOnHide(frame)
  local self = frame.obj
  RestoreSliderDragLayout(self.slider)
  self.slider:UnregisterEvent("MODIFIER_STATE_CHANGED")
  self.slider:EnableMouseWheel(false)
  self.slider.__puiHovered = nil
  self.editbox:ClearFocus()
  self.editbox.__puiHovered = nil
  for _, button in ipairs({ self.minusButton, self.plusButton }) do
    button.__puiHovered = nil
    button.__puiPressed = nil
  end
  HideSliderTooltip(self)
end
SliderOnHide = PUI_OptionsProfiler:Def("SliderOnHide", SliderOnHide)


local function EditBoxOnEscapePressed(editbox)
  UpdateText(editbox.obj)
  editbox:ClearFocus()
end
EditBoxOnEscapePressed = PUI_OptionsProfiler:Def("EditBoxOnEscapePressed", EditBoxOnEscapePressed)


local function EditBoxOnEnterPressed(editbox)
  local self = editbox.obj
  local text = editbox:GetText()
  local value

  if self.ispercent then
    value = tonumber((text:gsub("%%", "")))
    if value then
      value = value / 100
    end
  else
    value = tonumber(text)
  end

  if not value or value ~= value or value == math.huge or value == -math.huge then
    self.inputError = "Enter a number."
  elseif value < self.min or value > self.max then
    self.inputError = "Enter a value between " .. FormatValue(self, self.min) .. " and " .. FormatValue(self, self.max) .. "."
  else
    self.inputError = nil
  end
  if self.inputError then
    RefreshValidationMessage(self)
    editbox:HighlightText()
    ShowSliderTooltip(self)
    return
  end

  PlaySound(856)
  self.slider:SetValue(value)
  FireSliderCommit(self)
  editbox:ClearFocus()
end
EditBoxOnEnterPressed = PUI_OptionsProfiler:Def("EditBoxOnEnterPressed", EditBoxOnEnterPressed)


local function EditBoxOnEnter(editbox)
  editbox.__puiHovered = true
  RefreshVisualState(editbox.obj)
  ShowSliderTooltip(editbox.obj)
end
EditBoxOnEnter = PUI_OptionsProfiler:Def("EditBoxOnEnter", EditBoxOnEnter)


local function EditBoxOnLeave(editbox)
  editbox.__puiHovered = nil
  RefreshVisualState(editbox.obj)
  HideSliderTooltip(editbox.obj)
  editbox.obj:Fire("OnLeave")
end
EditBoxOnLeave = PUI_OptionsProfiler:Def("EditBoxOnLeave", EditBoxOnLeave)


local function EditBoxOnFocusGained(editbox)
  AceGUI:SetFocus(editbox.obj)
  RefreshVisualState(editbox.obj)
end
EditBoxOnFocusGained = PUI_OptionsProfiler:Def("EditBoxOnFocusGained", EditBoxOnFocusGained)


local function EditBoxOnFocusLost(editbox)
  if not editbox.obj.inputError then UpdateText(editbox.obj) end
  HideSliderTooltip(editbox.obj)
  RefreshVisualState(editbox.obj)
end
EditBoxOnFocusLost = PUI_OptionsProfiler:Def("EditBoxOnFocusLost", EditBoxOnFocusLost)


local methods = {
  OnAcquire = PUI_OptionsProfiler:Def("OnAcquire", function(self)
    local metrics = Theme.GetControlMetrics()

    self:SetWidth(200)
    self:SetHeight(metrics.widgetBoxHeight)
    self:SetDisabled(false)
    self:SetCommitOnRelease(false)
    self:SetIsPercent(nil)
    self:SetSliderValues(0, 100, 1)
    self:SetValue(0)
    self.slider:EnableMouseWheel(false)
    self.inputError = nil
    self.slider.__puiHovered = nil
    LayoutWidget(self, self.frame:GetWidth())
    RefreshVisualState(self)
  end),

  OnRelease = PUI_OptionsProfiler:Def("OnRelease", function(self)
    if self.livePreview then
      self.livePreview(nil)
      self.livePreview = nil
    end
    SliderOnHide(self.frame)
    self.inputError = nil
    self.inputErrorText:Hide()
    self.commitOnRelease = nil
  end),

  ClearFocus = PUI_OptionsProfiler:Def("ClearFocus", function(self)
    self.editbox:ClearFocus()
  end),

  OnWidthSet = PUI_OptionsProfiler:Def("OnWidthSet", function(self, width)
    LayoutWidget(self, width)
  end),

  SetCommitOnRelease = PUI_OptionsProfiler:Def("SetCommitOnRelease", function(self, enabled)
    self.commitOnRelease = enabled == true
  end),

  SetDisabled = PUI_OptionsProfiler:Def("SetDisabled", function(self, disabled)
    disabled = disabled == true
    self.disabled = disabled
    self.slider:EnableMouse(not disabled)
    self.editbox:EnableMouse(not disabled)

    if disabled then
      SliderOnHide(self.frame)
    elseif self.slider.__puiHovered == true then
      SliderModifierChanged(self.slider)
    end

    RefreshValidationMessage(self)
    RefreshVisualState(self)
  end),

  SetValue = PUI_OptionsProfiler:Def("SetValue", function(self, value)
    value = tonumber(value) or 0
    self.slider.setup = true
    self.slider:SetValue(value)
    self.value = self.slider:GetValue()
    UpdateText(self)
    self.slider.setup = nil
    RefreshVisualState(self)
  end),

  GetValue = PUI_OptionsProfiler:Def("GetValue", function(self)
    return self.value
  end),

  SetLabel = PUI_OptionsProfiler:Def("SetLabel", function(self, text)
    self.label:SetText(text)
  end),

  SetSliderValues = PUI_OptionsProfiler:Def("SetSliderValues", function(self, minValue, maxValue, step)
    local slider = self.slider

    minValue = tonumber(minValue) or 0
    maxValue = tonumber(maxValue) or 100
    step = tonumber(step) or 0

    slider.setup = true
    self.min = minValue
    self.max = maxValue
    self.step = step
    slider:SetMinMaxValues(minValue, maxValue)
    slider:SetValueStep(step)

    if self.value then
      slider:SetValue(self.value)
      self.value = slider:GetValue()
    end

    slider.setup = nil
    RefreshVisualState(self)
  end),

  SetIsPercent = PUI_OptionsProfiler:Def("SetIsPercent", function(self, isPercent)
    self.ispercent = isPercent == true
    UpdateText(self)
  end),

  RefreshTheme = PUI_OptionsProfiler:Def("RefreshTheme", function(self)
    Theme.ApplyFont(self.label, "body")
    Theme.ApplyFont(self.minusButton.text, "body")
    Theme.ApplyFont(self.plusButton.text, "body")
    Theme.ApplyFont(self.editbox, "body")
    LayoutWidget(self, self.frame:GetWidth())
    RefreshVisualState(self)
  end),
}

local function Constructor()
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:EnableMouse(true)
  frame:SetScript("OnMouseDown", FrameOnMouseDown)
  frame:SetScript("OnHide", SliderOnHide)

  local label = frame:CreateFontString(nil, "OVERLAY")
  label.__puiOptionsFontOwned = true
  label:SetJustifyH("CENTER")
  Theme.ApplyFont(label, "body")

  local slider = CreateFrame("Slider", nil, frame)
  slider:SetOrientation("HORIZONTAL")
  slider:SetHitRectInsets(0, 0, -6, -6)

  local thumb = slider:CreateTexture(nil, "OVERLAY")
  Pixel.SetTexture(thumb, WHITE8)
  slider:SetThumbTexture(thumb)
  slider:SetValue(0)
  slider:SetScript("OnValueChanged", SliderOnValueChanged)
  slider:SetScript("OnEnter", ControlOnEnter)
  slider:SetScript("OnLeave", ControlOnLeave)
  slider:SetScript("OnMouseDown", SliderOnMouseDown)
  slider:SetScript("OnMouseUp", SliderOnMouseUp)
  slider:SetScript("OnMouseWheel", SliderOnMouseWheel)
  slider:SetScript("OnEvent", SliderModifierChanged)

  local sliderFill = slider:CreateTexture(nil, "ARTWORK")
  Pixel.SetTexture(sliderFill, WHITE8)

  local editbox = CreateFrame("EditBox", nil, frame)
  editbox.__puiOptionsFontOwned = true
  editbox:SetAutoFocus(false)
  editbox:SetJustifyH("CENTER")
  editbox:SetTextInsets(4, 4, 0, 0)
  editbox:EnableMouse(true)
  Theme.ApplyFont(editbox, "body")
  editbox:SetScript("OnEnter", EditBoxOnEnter)
  editbox:SetScript("OnLeave", EditBoxOnLeave)
  editbox:SetScript("OnEnterPressed", EditBoxOnEnterPressed)
  editbox:SetScript("OnEscapePressed", EditBoxOnEscapePressed)
  editbox:SetScript("OnEditFocusGained", EditBoxOnFocusGained)
  editbox:SetScript("OnEditFocusLost", EditBoxOnFocusLost)

  local minusButton = CreateFrame("Button", nil, frame)
  local plusButton = CreateFrame("Button", nil, frame)
  for index, button in ipairs({ minusButton, plusButton }) do
    button.direction = index == 1 and -1 or 1
    button:RegisterForClicks("LeftButtonUp")
    button.chrome = CreateControlChrome(button)
    button.text = button:CreateFontString(nil, "OVERLAY")
    button.text.__puiOptionsFontOwned = true
    Pixel.AllPoints(button.text, button)
    button.text:SetJustifyH("CENTER")
    button.text:SetJustifyV("MIDDLE")
    Theme.ApplyFont(button.text, "body")
    button.text:SetText(index == 1 and "-" or "+")
    button:SetScript("OnClick", StepButtonOnClick)
    button:SetScript("OnEnter", StepButtonOnEnter)
    button:SetScript("OnLeave", StepButtonOnLeave)
    button:SetScript("OnMouseDown", StepButtonOnMouseDown)
    button:SetScript("OnMouseUp", StepButtonOnMouseUp)
  end

  local inputErrorText = frame:CreateFontString(nil, "OVERLAY")
  inputErrorText.__puiOptionsFontOwned = true
  inputErrorText:SetJustifyH("LEFT")
  inputErrorText:SetJustifyV("TOP")
  inputErrorText:SetWordWrap(true)
  inputErrorText:Hide()

  local widget = {
    inputErrorText = inputErrorText,
    label = label,
    slider = slider,
    thumb = thumb,
    sliderFill = sliderFill,
    sliderChrome = CreateControlChrome(slider),
    editbox = editbox,
    editboxChrome = CreateControlChrome(editbox),
    minusButton = minusButton,
    plusButton = plusButton,
    alignoffset = 0,
    frame = frame,
    type = TYPE,
  }

  for method, func in pairs(methods) do
    widget[method] = func
  end

  frame.obj = widget
  slider.obj = widget
  editbox.obj = widget
  minusButton.obj = widget
  plusButton.obj = widget

  widget = AceGUI:RegisterAsWidget(widget)
  LayoutWidget(widget, 200)
  RefreshVisualState(widget)

  return widget
end
Constructor = PUI_OptionsProfiler:Def("Constructor", Constructor)


AceGUI:RegisterWidgetType(TYPE, Constructor, VERSION)
