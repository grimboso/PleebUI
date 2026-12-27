local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local P = ns.Pleebug:DropIn({})
local _G = _G
local CreateFrame = _G.CreateFrame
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

local UpdateAuraPreviewSelectionUI
local UpdateAuraPreviewHint
local SyncAuraPreviewControls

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

  local offsetY = 0

  for _, button in ipairs(buttons) do
    local text = button:GetFontString()
    local width = math_min(availableWidth, math_max(66, math_ceil(text:GetStringWidth()) + 20))
    local height = math_max(22, math_ceil(text:GetStringHeight()) + 8)

    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", toolbar, "TOPLEFT", 0, -offsetY)
    button:SetSize(width, height)
    offsetY = offsetY + height + 4
  end

  local height = toolbar:IsShown() and math_max(0, offsetY - 4) or 0
  toolbar:SetHeight(height)
  box.__puiAuraCreateToolbarHeight = height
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

  if dragDisplay then
    hint:SetText(
      "Dragging "
        .. dragDisplay.name
        .. ": release near an anchor point to snap."
    )
    hint:SetTextColor(1, 1, 1, 0.85)
    hint:Show()
  elseif context.supportsAuraManager and not context.previewHintSeen then
    hint:SetText("Click an aura to edit it. Click duration, stacks, or a border for exact settings. Drag to reposition.")
    hint:SetTextColor(1, 1, 1, 0.90)
    hint:Show()
  else
    hint:Hide()
  end

  local height = hint:IsShown() and math_max(16, math_ceil(hint:GetStringHeight()) + 2) or 0
  hint:SetHeight(math_max(1, height))
  box.__puiAuraInteractionHintHeight = height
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
        label = "Add Buff Slot",
        displayType = "slot",
        auraType = "HELPFUL",
        tooltip = "Create one fixed icon that tracks one helpful spell ID.",
      },
      {
        label = "Add Buff Group",
        displayType = "group",
        auraType = "HELPFUL",
        tooltip = "Create a flowing row or grid of matching Helpful auras.",
      },
      {
        label = "Add Debuff Slot",
        displayType = "slot",
        auraType = "HARMFUL",
        tooltip = "Create one fixed Harmful icon. Midnight secret aura identity can limit exact live verification.",
      },
      {
        label = "Add Debuff Group",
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

      button:SetText(definition.label)
      button:SetFrameLevel(toolbar:GetFrameLevel() + 1)
      button:SetScript("OnClick", function()
        local context = box.__puiAuraPreviewContext
        DismissAuraPreviewHint(context)
        Preview.AuraManagerDisplayCreator(context.unitKey, displayType, auraType)
      end)
      StyleAuraPreviewButton(button)
      SetAuraPreviewButtonTooltip(button, definition.label, definition.tooltip)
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
    interactionHint:SetPoint("TOPLEFT", selectionLabel, "BOTTOMLEFT", 0, -3)
    interactionHint:SetPoint("TOPRIGHT", selectionLabel, "BOTTOMRIGHT", 30, -3)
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
Shared.EnsureAuraManagerPreviewControls = EnsureAuraManagerPreviewControls
