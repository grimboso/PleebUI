local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local P = ns.Pleebug:DropIn({})
local _G = _G
local CreateFrame = _G.CreateFrame
local GetCursorPosition = _G.GetCursorPosition
local IsMouseButtonDown = _G.IsMouseButtonDown
local ipairs = _G.ipairs
local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local pairs = _G.pairs
local tostring = _G.tostring
local Theme = ns.Theme
local Shared = ns.UFPreviewShared
local INLINE_DENSITY_CONTROL_WIDTH = Shared.INLINE_DENSITY_CONTROL_WIDTH
local INLINE_DENSITY_CONTROL_HEIGHT = Shared.INLINE_DENSITY_CONTROL_HEIGHT
local INLINE_DENSITY_CONTROL_GAP = Shared.INLINE_DENSITY_CONTROL_GAP
local GetInlineGroupedPreviewDensity = Shared.GetInlineGroupedPreviewDensity
local ShowAuraPreviewTooltip = Shared.ShowAuraPreviewTooltip
local HideAuraPreviewTooltip = Shared.HideAuraPreviewTooltip
local DismissAuraPreviewHint = Shared.DismissAuraPreviewHint
local Preview = ns.UFPreview

local PREVIEW_PAN_VISIBLE_EDGE = 24
-- The zoom slider and its margin.
local HINT_BOTTOM_SPACE = 30

local UpdateAuraPreviewSelectionUI
local UpdateAuraPreviewHint
local SyncAuraPreviewControls

-- Keeps an edge of the frames inside the canvas, so they can always be grabbed again.
local function GetPreviewPanPosition(box, x, y)
  local canvas = box:GetCanvas()
  local limitX = math_max(0, (canvas:GetWidth() + box.__puiPreviewContentWidth) * 0.5 - PREVIEW_PAN_VISIBLE_EDGE)
  local limitY = math_max(0, (canvas:GetHeight() + box.__puiPreviewContentHeight) * 0.5 - PREVIEW_PAN_VISIBLE_EDGE)

  return ns.Pixel.Round(math_max(-limitX, math_min(limitX, x))),
    ns.Pixel.Round(math_max(-limitY, math_min(limitY, y)))
end

local function PositionPreviewStage(box, x, y)
  local stage = box.__puiPreviewStage
  local canvas = box:GetCanvas()

  stage:ClearAllPoints()
  stage:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, y)
  stage:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", x, y)
  box.__puiPreviewCenterButton:SetShown(x ~= 0 or y ~= 0)
end

local function DisablePreviewPan(box)
  box.__puiPreviewPanOffset = nil
  box.__puiPreviewPanDriver:Hide()
  box.__puiPreviewCenterButton:Hide()
end

local function SyncPreviewPan(box, context)
  local offsets = box.__puiPreviewPanOffsets
  local key = context.partyPetPreview and "partypet" or context.unitKey
  local offset = offsets[key]

  if not offset then
    offset = { x = 0, y = 0 }
    offsets[key] = offset
  end

  if box.__puiPreviewPanOffset ~= offset then
    box.__puiPreviewPanDriver:Hide()
    box.__puiPreviewPanOffset = offset
  end

  PositionPreviewStage(box, GetPreviewPanPosition(box, offset.x, offset.y))
end

local function UpdatePreviewPan(box)
  local driver = box.__puiPreviewPanDriver

  -- A redraw can hide the dragged region before it reports the release.
  if not IsMouseButtonDown("LeftButton") then
    driver:Hide()
    return
  end

  local cursorX, cursorY = GetCursorPosition()
  local scale = box:GetCanvas():GetEffectiveScale()
  local offset = box.__puiPreviewPanOffset

  offset.x, offset.y = GetPreviewPanPosition(
    box,
    driver.startX + (cursorX - driver.startCursorX) / scale,
    driver.startY + (cursorY - driver.startCursorY) / scale
  )
  PositionPreviewStage(box, offset.x, offset.y)
end

local function StartPreviewPan(box)
  local offset = box.__puiPreviewPanOffset
  if not offset then
    return
  end

  local driver = box.__puiPreviewPanDriver

  driver.startCursorX, driver.startCursorY = GetCursorPosition()
  driver.startX, driver.startY = GetPreviewPanPosition(box, offset.x, offset.y)
  driver:Show()
end

local function StyleAuraPreviewButton(button)
  Theme.WidgetSkins.UIButton(button)
  button:GetFontString().__puiOptionsFontOwned = true
  Theme.ApplyFont(button:GetFontString(), "body", 11)
end

local function SetAuraPreviewButtonTooltip(button, title, description)
  button.__puiAuraPreviewTooltipTitle = title
  button.__puiAuraPreviewTooltipDescription = description
  button:SetScript("OnEnter", function(self)
    ShowAuraPreviewTooltip(
      self,
      self.__puiAuraPreviewTooltipTitle,
      self.__puiAuraPreviewTooltipDescription
    )
  end)
  button:SetScript("OnLeave", HideAuraPreviewTooltip)
end

local function LayoutAuraPreviewCreateButtons(box)
  local toolbar = box.__puiAuraCreateToolbar
  local buttons = box.__puiAuraCreateButtons
  local availableWidth = math_max(80, box:GetCanvas():GetWidth() - 16)

  local offsetX = 0
  local offsetY = 0
  local rowHeight = 0

  for _, button in ipairs(buttons) do
    local text = button:GetFontString()
    local width = math_min(availableWidth, math_max(66, math_ceil(text:GetStringWidth()) + 20))
    local height = math_max(22, math_ceil(text:GetStringHeight()) + 8)

    button:ClearAllPoints()
    if offsetX > 0 and offsetX + width > availableWidth then
      offsetX = 0
      offsetY = offsetY + rowHeight + 4
      rowHeight = 0
    end

    button:SetPoint("TOPLEFT", toolbar, "TOPLEFT", offsetX, -offsetY)
    button:SetSize(width, height)
    offsetX = offsetX + width + 4
    rowHeight = math_max(rowHeight, height)
  end

  toolbar:SetHeight(toolbar:IsShown() and offsetY + rowHeight or 0)
end

local function CreateAuraPreviewEyeLine(button, width, height, xOffset, yOffset, rotation)
  local line = button:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 1)
  line:SetSize(width, height)
  line:SetPoint("CENTER", button, "CENTER", xOffset, yOffset)
  line:SetRotation(rotation)
  return line
end

local function UpdateAuraPreviewVisibilityIcon(button, enabled)
  local color = Theme.GetColors().text

  for _, line in ipairs(button.__puiEyeLines) do
    line:SetColorTexture(color[1], color[2], color[3], enabled and 0.95 or 0.45)
  end

  button.__puiEyePupil:SetColorTexture(color[1], color[2], color[3], enabled and 0.95 or 0.35)
  button.__puiEyeSlash:SetColorTexture(1, 0.25, 0.25, 0.95)
  button.__puiEyeSlash:SetShown(not enabled)
end

local function UpdateAuraPreviewVisibilityButton(box, context, display)
  local button = box.__puiAuraVisibilityButton
  local show = context.supportsAuraManager
    and display
    and display.protected ~= true

  button:SetShown(show == true)

  if not show then
    return
  end

  local enabled = display.enabled ~= false
  button.__puiAuraDisplayID = display.id
  button.__puiAuraDisplayEnabled = enabled
  button.__puiAuraPreviewTooltipTitle = enabled and "Hide aura display" or "Show aura display"
  button.__puiAuraPreviewTooltipDescription = enabled
    and "Disable the selected display without deleting its settings."
    or "Enable the selected display and restore it to the preview."
  UpdateAuraPreviewVisibilityIcon(button, enabled)
end

UpdateAuraPreviewHint = function(box, context, dragDisplay)
  local hint = box.__puiAuraInteractionHint
  local label = box.__puiAuraSelectionLabel
  local hasGroupSliders = context.grouped and not context.partyPetPreview

  hint:ClearAllPoints()
  hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
  hint:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", hasGroupSliders and 22 - INLINE_DENSITY_CONTROL_WIDTH or 30, -3)
  hint:SetHeight(0)

  if dragDisplay then
    hint:SetText(
      "Dragging "
        .. dragDisplay.name
        .. ": release near an anchor point to snap."
    )
    hint:SetTextColor(1, 1, 1, 0.85)
    hint:Show()
  elseif context.supportsAuraManager and not context.previewHintSeen then
    hint:SetText("Click an aura, its duration, stacks, or border to edit it. Drag to move it.")
    hint:SetTextColor(1, 1, 1, 0.90)
    hint:Show()
  else
    hint:Hide()
  end

  if not hint:IsShown() then
    return
  end

  local top = box.__puiAuraCreateToolbar:GetHeight() + label:GetStringHeight() + 17
  local available = box:GetCanvas():GetHeight() - top - HINT_BOTTOM_SPACE

  if available < hint:GetLineHeight() then
    hint:Hide()
  else
    hint:SetHeight(math_min(available, math_ceil(hint:GetStringHeight()) + 2))
  end
end

UpdateAuraPreviewSelectionUI = function(box, context)
  local selectedID = box.__puiAuraPreviewSelectedID
  local display = selectedID and context.displays[selectedID]
  local label = box.__puiAuraSelectionLabel

  if display then
    local typeLabel = display.displayType == "slot" and "Aura Slot" or "Aura Group"
    label:SetText("Editing: " .. display.name .. "  -  " .. typeLabel)
  elseif context.supportsAuraManager then
    label:SetText("Select an aura display in the preview.")
  else
    label:SetText("Preview follows the selected unit-frame settings.")
  end

  label:SetShown(context.supportsAuraManager)
  UpdateAuraPreviewVisibilityButton(box, context, display)
  UpdateAuraPreviewHint(box, context)
end

local function CreateInlineDensityControl(
  parent,
  labelText,
  minimum,
  maximum,
  onValueChanged,
  onValueCommitted
)
  local colors = Theme.GetColors()
  local control = CreateFrame("Frame", nil, parent)
  local label = control:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  local slider = CreateFrame("Slider", nil, control)
  local valueText = control:CreateFontString(nil, "OVERLAY", "GameFontNormal")

  control:SetSize(INLINE_DENSITY_CONTROL_WIDTH, INLINE_DENSITY_CONTROL_HEIGHT)
  control:SetFrameLevel(parent:GetFrameLevel() + 105)

  label:SetPoint("LEFT", control, "LEFT", 0, 0)
  label:SetWidth(86)
  label:SetJustifyH("RIGHT")
  label:SetText(labelText)
  Theme.ApplyFont(label, "tiny", 9)

  slider:SetPoint("LEFT", label, "RIGHT", 8, 0)
  slider:SetSize(68, INLINE_DENSITY_CONTROL_HEIGHT)
  slider:SetOrientation("HORIZONTAL")
  slider:SetHitRectInsets(0, 0, -8, -8)
  slider:SetMinMaxValues(minimum, maximum)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)

  local track = slider:CreateTexture(nil, "ARTWORK")
  track:SetPoint("LEFT", slider, "LEFT", 0, 0)
  track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
  track:SetHeight(4)
  track:SetColorTexture(
    colors.border[1],
    colors.border[2],
    colors.border[3],
    colors.border[4]
  )

  local thumb = slider:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(10, INLINE_DENSITY_CONTROL_HEIGHT)
  thumb:SetColorTexture(
    colors.accent[1],
    colors.accent[2],
    colors.accent[3],
    colors.accent[4]
  )
  slider:SetThumbTexture(thumb)

  valueText:SetPoint("LEFT", slider, "RIGHT", 8, 0)
  valueText:SetWidth(18)
  valueText:SetJustifyH("LEFT")
  Theme.ApplyFont(valueText, "tiny", 9)

  function control:SetValue(value)
    value = math_max(
      minimum,
      math_min(
        maximum,
        math_floor(value + 0.5)
      )
    )
    slider.__puiSyncingValue = true
    slider:SetValue(value)
    slider.__puiSyncingValue = nil
    valueText:SetText(tostring(value))
  end

  slider:SetScript("OnValueChanged", function(self, value)
    value = math_max(minimum, math_min(maximum, math_floor(value + 0.5)))
    valueText:SetText(tostring(value))

    if self.__puiSyncingValue then
      return
    end

    onValueChanged(value)
  end)

  slider:SetScript("OnMouseUp", function(self, mouseButton)
    if mouseButton ~= "LeftButton" or self.__puiSyncingValue then
      return
    end

    onValueCommitted()
  end)

  control.slider = slider
  control.label = label
  control.valueText = valueText
  control:Hide()
  return control
end

local function RefreshInlineGroupedPreview(box)
  if not box.__puiAuraPreviewContext then
    return
  end

  Shared.RenderAuraManagerPreview(
    box,
    box.__puiAuraPreviewAddon,
    box.__puiAuraPreviewPath
  )
end

local function EnsureInlineGroupedPreviewControls(box)
  if box.__puiInlineDensityControls then
    return
  end

  local canvas = box:GetCanvas()
  local density = GetInlineGroupedPreviewDensity(box)
  local controls = {}

  controls.partyMembers = CreateInlineDensityControl(
    canvas,
    "Party members",
    1,
    5,
    function(value)
      density.partyMembers = value
    end,
    function()
      RefreshInlineGroupedPreview(box)
    end
  )

  controls.raidGroups = CreateInlineDensityControl(
    canvas,
    "Raid groups",
    1,
    8,
    function(value)
      density.raidGroups = value
    end,
    function()
      RefreshInlineGroupedPreview(box)
    end
  )

  controls.raidMembers = CreateInlineDensityControl(
    canvas,
    "Members/group",
    1,
    5,
    function(value)
      density.raidMembersPerGroup = value
    end,
    function()
      RefreshInlineGroupedPreview(box)
    end
  )

  box.__puiInlineDensityControls = controls
end

local function SyncInlineGroupedPreviewControls(box, context)
  EnsureInlineGroupedPreviewControls(box)

  local controls = box.__puiInlineDensityControls
  local density = GetInlineGroupedPreviewDensity(box)

  for _, control in pairs(controls) do
    control:Hide()
    control:ClearAllPoints()
  end

  if not context.grouped or context.partyPetPreview then
    return
  end

  if context.unitKey == "raid" then
    controls.raidMembers:SetValue(density.raidMembersPerGroup)
    controls.raidMembers:SetPoint("BOTTOMRIGHT", box:GetCanvas(), "BOTTOMRIGHT", -8, 36)
    controls.raidMembers:Show()

    controls.raidGroups:SetValue(density.raidGroups)
    controls.raidGroups:SetPoint(
      "BOTTOMRIGHT",
      controls.raidMembers,
      "TOPRIGHT",
      0,
      INLINE_DENSITY_CONTROL_GAP
    )
    controls.raidGroups:Show()
  else
    controls.partyMembers:SetValue(density.partyMembers)
    controls.partyMembers:SetPoint("BOTTOMRIGHT", box:GetCanvas(), "BOTTOMRIGHT", -8, 36)
    controls.partyMembers:Show()
  end
end

local function EnsureAuraManagerPreviewControls(box)
  local canvas = box:GetCanvas()

  if not box.__puiAuraCreateToolbar then
    local toolbar = CreateFrame("Frame", nil, canvas)
    toolbar:SetPoint("TOPLEFT", canvas, "TOPLEFT", 8, -8)
    toolbar:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -8, -8)
    toolbar:SetFrameLevel(canvas:GetFrameLevel() + 100)

    local definitions = {
      {
        label = "Buff Slot",
        displayType = "slot",
        auraType = "HELPFUL",
        tooltip = "Create one fixed icon that tracks one helpful spell ID.",
      },
      {
        label = "Buff Group",
        displayType = "group",
        auraType = "HELPFUL",
        tooltip = "Create a flowing row or grid of matching Helpful auras.",
      },
      {
        label = "Debuff Slot",
        displayType = "slot",
        auraType = "HARMFUL",
        tooltip = "Create one fixed Harmful icon. Midnight secret aura identity can limit exact live verification.",
      },
      {
        label = "Debuff Group",
        displayType = "group",
        auraType = "HARMFUL",
        tooltip = "Create a flowing row or grid of matching Harmful auras.",
      },
    }

    box.__puiAuraCreateToolbar = toolbar
    box.__puiAuraCreateButtons = {}

    for _, definition in ipairs(definitions) do
      local displayType = definition.displayType
      local auraType = definition.auraType
      local button = CreateFrame("Button", nil, toolbar, "UIPanelButtonTemplate")

      button:SetText("+ " .. definition.label)
      button:SetFrameLevel(toolbar:GetFrameLevel() + 1)
      button:SetScript("OnClick", function()
        local context = box.__puiAuraPreviewContext
        DismissAuraPreviewHint(context)
        Preview.AuraManagerDisplayCreator(context.unitKey, displayType, auraType)
      end)
      StyleAuraPreviewButton(button)
      SetAuraPreviewButtonTooltip(button, "Add " .. definition.label, definition.tooltip)
      box.__puiAuraCreateButtons[#box.__puiAuraCreateButtons + 1] = button
    end

    local selectionLabel = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    selectionLabel:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -6)
    selectionLabel:SetPoint("RIGHT", canvas, "RIGHT", -38, 0)
    selectionLabel:SetJustifyH("LEFT")
    selectionLabel:SetWordWrap(false)
    selectionLabel.__puiOptionsFontOwned = true
    Theme.ApplyFont(selectionLabel, "body", 11)
    box.__puiAuraSelectionLabel = selectionLabel

    local visibilityButton = CreateFrame("Button", nil, canvas)
    visibilityButton:SetPoint("CENTER", selectionLabel, "RIGHT", 14, 0)
    visibilityButton:SetSize(22, 18)
    visibilityButton:SetFrameLevel(canvas:GetFrameLevel() + 110)
    visibilityButton.__puiEyeLines = {
      CreateAuraPreviewEyeLine(visibilityButton, 8, 1, -3, 2, 0.45),
      CreateAuraPreviewEyeLine(visibilityButton, 8, 1, 3, 2, -0.45),
      CreateAuraPreviewEyeLine(visibilityButton, 8, 1, -3, -2, -0.45),
      CreateAuraPreviewEyeLine(visibilityButton, 8, 1, 3, -2, 0.45),
    }
    visibilityButton.__puiEyePupil = visibilityButton:CreateTexture(nil, "ARTWORK")
    visibilityButton.__puiEyePupil:SetPoint("CENTER")
    visibilityButton.__puiEyePupil:SetSize(3, 3)
    visibilityButton.__puiEyeSlash = CreateAuraPreviewEyeLine(visibilityButton, 18, 2, 0, 0, -0.65)
    visibilityButton:SetScript("OnClick", function(self)
      local context = box.__puiAuraPreviewContext
      DismissAuraPreviewHint(context)
      Preview.AuraManagerVisibilityCommitter(
        context.unitKey,
        self.__puiAuraDisplayID,
        self.__puiAuraDisplayEnabled == false
      )
    end)
    SetAuraPreviewButtonTooltip(visibilityButton, "Aura display visibility", "Show or hide the selected aura display.")
    visibilityButton:Hide()
    box.__puiAuraVisibilityButton = visibilityButton

    local interactionHint = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    interactionHint:SetJustifyH("LEFT")
    interactionHint:SetWordWrap(true)
    interactionHint.__puiOptionsFontOwned = true
    Theme.ApplyFont(interactionHint, "body", 11)
    interactionHint:Hide()
    box.__puiAuraInteractionHint = interactionHint

    canvas:HookScript("OnSizeChanged", function()
      LayoutAuraPreviewCreateButtons(box)
      Preview.RefreshAuraManagerPreview()
    end)
  end

  LayoutAuraPreviewCreateButtons(box)
  EnsureInlineGroupedPreviewControls(box)

  if not box.__puiAuraPreviewZoomControl then
    local zoomControl = ns.PreviewBox.CreateZoomControl(canvas, {
      sliderWidth = 110,
      sliderHeight = 14,
      frameLevel = canvas:GetFrameLevel() + 100,
      onValueChanged = function(_, zoom)
        local context = box.__puiAuraPreviewContext

        context.selectionDB.auraPreviewZoom = zoom
        context.previewZoom = zoom
        box.__puiAuraPreviewZoom = zoom
      end,
      onValueCommitted = function()
        Shared.RenderAuraManagerPreview(
          box,
          box.__puiAuraPreviewAddon,
          box.__puiAuraPreviewPath
        )
      end,
    })

    zoomControl:SetPoint("BOTTOM", canvas, "BOTTOM", 0, 10)
    box.__puiAuraPreviewZoomControl = zoomControl

    local centerButton = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    centerButton:SetText("Center")
    centerButton:SetSize(66, 22)
    centerButton:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -8, 8)
    centerButton:SetFrameLevel(canvas:GetFrameLevel() + 105)
    centerButton:SetScript("OnClick", function()
      local offset = box.__puiPreviewPanOffset
      offset.x, offset.y = 0, 0
      PositionPreviewStage(box, 0, 0)
    end)
    StyleAuraPreviewButton(centerButton)
    SetAuraPreviewButtonTooltip(centerButton, "Center preview", "Move the preview back to the middle.")
    centerButton:Hide()
    box.__puiPreviewCenterButton = centerButton

    local panDriver = CreateFrame("Frame", nil, canvas)
    panDriver:Hide()
    panDriver:SetScript("OnUpdate", function()
      UpdatePreviewPan(box)
    end)
    box.__puiPreviewPanDriver = panDriver
    box.__puiPreviewPanOffsets = {}

    canvas:EnableMouse(true)
    canvas:RegisterForDrag("LeftButton")
    canvas:SetScript("OnDragStart", function()
      StartPreviewPan(box)
    end)
  end
end

SyncAuraPreviewControls = function(box, context)
  local toolbar = box.__puiAuraCreateToolbar
  local path = context.optionsPath
  local auraPageIndex = path[2] == "player" and path[3] == "pet" and 4 or 3
  local showCreateButtons = context.supportsAuraManager and path[auraPageIndex] == "auras"

  toolbar:SetShown(showCreateButtons)

  for _, button in ipairs(box.__puiAuraCreateButtons) do
    button:SetShown(showCreateButtons)
  end

  LayoutAuraPreviewCreateButtons(box)

  box.__puiAuraPreviewZoomControl:Show()
  box.__puiAuraPreviewZoomControl:SetZoom(context.previewZoom)
  box.__puiAuraPreviewZoom = context.previewZoom

  SyncInlineGroupedPreviewControls(box, context)
  UpdateAuraPreviewSelectionUI(box, context)
end
GetPreviewPanPosition = P:Def("GetPreviewPanPosition", GetPreviewPanPosition)
PositionPreviewStage = P:Def("PositionPreviewStage", PositionPreviewStage)
DisablePreviewPan = P:Def("DisablePreviewPan", DisablePreviewPan)
SyncPreviewPan = P:Def("SyncPreviewPan", SyncPreviewPan)
UpdatePreviewPan = P:Def("UpdatePreviewPan", UpdatePreviewPan)
StartPreviewPan = P:Def("StartPreviewPan", StartPreviewPan)
StyleAuraPreviewButton = P:Def("StyleAuraPreviewButton", StyleAuraPreviewButton)
SetAuraPreviewButtonTooltip = P:Def("SetAuraPreviewButtonTooltip", SetAuraPreviewButtonTooltip)
LayoutAuraPreviewCreateButtons = P:Def("LayoutAuraPreviewCreateButtons", LayoutAuraPreviewCreateButtons)
CreateAuraPreviewEyeLine = P:Def("CreateAuraPreviewEyeLine", CreateAuraPreviewEyeLine)
UpdateAuraPreviewVisibilityIcon = P:Def("UpdateAuraPreviewVisibilityIcon", UpdateAuraPreviewVisibilityIcon)
UpdateAuraPreviewVisibilityButton = P:Def("UpdateAuraPreviewVisibilityButton", UpdateAuraPreviewVisibilityButton)
UpdateAuraPreviewHint = P:Def("UpdateAuraPreviewHint", UpdateAuraPreviewHint)
UpdateAuraPreviewSelectionUI = P:Def("UpdateAuraPreviewSelectionUI", UpdateAuraPreviewSelectionUI)
CreateInlineDensityControl = P:Def("CreateInlineDensityControl", CreateInlineDensityControl)
RefreshInlineGroupedPreview = P:Def("RefreshInlineGroupedPreview", RefreshInlineGroupedPreview)
EnsureInlineGroupedPreviewControls = P:Def("EnsureInlineGroupedPreviewControls", EnsureInlineGroupedPreviewControls)
SyncInlineGroupedPreviewControls = P:Def("SyncInlineGroupedPreviewControls", SyncInlineGroupedPreviewControls)
EnsureAuraManagerPreviewControls = P:Def("EnsureAuraManagerPreviewControls", EnsureAuraManagerPreviewControls)
SyncAuraPreviewControls = P:Def("SyncAuraPreviewControls", SyncAuraPreviewControls)

Shared.UpdateAuraPreviewSelectionUI = UpdateAuraPreviewSelectionUI
Shared.UpdateAuraPreviewHint = UpdateAuraPreviewHint
Shared.SyncAuraPreviewControls = SyncAuraPreviewControls
Shared.DisablePreviewPan = DisablePreviewPan
Shared.SyncPreviewPan = SyncPreviewPan
Shared.StartPreviewPan = StartPreviewPan
Shared.EnsureAuraManagerPreviewControls = EnsureAuraManagerPreviewControls
