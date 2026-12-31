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
local CopyPreviewPath = Shared.CopyPreviewPath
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

local function LayoutAuraPreviewAddButton(box)
  local toolbar = box.__puiAuraCreateToolbar
  local button = box.__puiAuraAddButton
  local text = button:GetFontString()
  local height = math_max(22, math_ceil(text:GetStringHeight()) + 8)

  button:ClearAllPoints()
  button:SetPoint("TOPLEFT", toolbar, "TOPLEFT", 0, 0)
  button:SetSize(math_max(66, math_ceil(text:GetStringWidth()) + 20), height)
  toolbar:SetHeight(toolbar:IsShown() and height or 0)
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
  local show = context.supportsAuraManager and display ~= nil

  button:SetShown(show == true)

  if not show then
    return
  end

  local enabled = display.enabled ~= false
  button.__puiAuraDisplayID = display.id
  button.__puiAuraDisplayEnabled = enabled
  button.__puiAuraPreviewTooltipTitle = enabled and "Hide these auras" or "Show these auras"
  button.__puiAuraPreviewTooltipDescription = enabled
    and "Turns the selected auras off and keeps their settings."
    or "Turns the selected auras on again."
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
    label:SetText("Editing: " .. display.name .. (
      display.enabled == false and " (off)"
      or not ns.UFAuraFilters.IsShownForPlayer(display)
        and (ns.Client.IsForever and " (not for your class)" or " (not for your spec)")
      or ""
    ))
  elseif context.supportsAuraManager then
    label:SetText("Click an aura in the preview to edit it.")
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

    local addButton = CreateFrame("Button", nil, toolbar, "UIPanelButtonTemplate")
    addButton:SetText("+ Add aura")
    addButton:SetFrameLevel(toolbar:GetFrameLevel() + 1)
    addButton:SetScript("OnClick", function()
      local context = box.__puiAuraPreviewContext
      local path = CopyPreviewPath(context.managerPath)
      path[#path + 1] = "add"
      DismissAuraPreviewHint(context)
      context.addon:SelectOptionsPath(path)
    end)
    StyleAuraPreviewButton(addButton)
    SetAuraPreviewButtonTooltip(addButton, "Add aura", "Show one buff or debuff, or a group of them.")

    box.__puiAuraCreateToolbar = toolbar
    box.__puiAuraAddButton = addButton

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

    canvas:HookScript("OnSizeChanged", Preview.RefreshAuraManagerPreview)
  end

  LayoutAuraPreviewAddButton(box)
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
  LayoutAuraPreviewAddButton(box)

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
LayoutAuraPreviewAddButton = P:Def("LayoutAuraPreviewAddButton", LayoutAuraPreviewAddButton)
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

P = ns.Pleebug:DropIn({})
local C_Timer = _G.C_Timer
local AURA_MANAGER_UNITS = Shared.AURA_MANAGER_UNITS
local UNIT_FRAME_PREVIEW_CLASS_TOKENS = Shared.UNIT_FRAME_PREVIEW_CLASS_TOKENS
local StopAuraPreviewDrag = Shared.StopAuraPreviewDrag
local BuildAuraPreviewDisplay = Shared.BuildAuraPreviewDisplay
local BuildPartyAuraPreviewPositions = Shared.BuildPartyAuraPreviewPositions
local BuildRaidAuraPreviewPositions = Shared.BuildRaidAuraPreviewPositions
local BeginAuraPreviewIconPool = Shared.BeginAuraPreviewIconPool
local GetAuraManagerPathSelection = Shared.GetAuraManagerPathSelection
local GetAuraManagerPreviewContext = Shared.GetAuraManagerPreviewContext
local BeginAuraPreviewFramePool = Shared.BeginAuraPreviewFramePool
local GetPreviewScale = Shared.GetPreviewScale
local BuildAuraPreviewFrame = Shared.BuildAuraPreviewFrame
local CopyAuraPreviewContext = Shared.CopyAuraPreviewContext
local RenderInlineGroupedPreview = Shared.RenderInlineGroupedPreview
local BeginUnitFrameOverviewCardPool = Shared.BeginUnitFrameOverviewCardPool
local HideAuraManagerPreviewControls = Shared.HideAuraManagerPreviewControls
local RenderUnitFrameOverviewGallery = Shared.RenderUnitFrameOverviewGallery
local BeginAuraPreviewDisplayPool = Shared.BeginAuraPreviewDisplayPool
local ApplyAuraManagerPreviewSelection = Shared.ApplyAuraManagerPreviewSelection
local UpdateUnitFramePreviewMode = Shared.UpdateUnitFramePreviewMode
local StopDispelPreviewCycle = Shared.StopDispelPreviewCycle
local StartDispelPreviewCycle = Shared.StartDispelPreviewCycle
local RenderCastbarSettingsPreview = Shared.RenderCastbarSettingsPreview

local RenderAuraManagerPreview

RenderAuraManagerPreview = function(box, addon, path)
  StopDispelPreviewCycle(box)
  box.__puiDispelPreviewEntries = nil

  local samples = box.__puiSettingsCastbarSamples
  if samples then
    for _, bar in pairs(samples) do
      bar:Hide()
    end
  end

  BeginAuraPreviewFramePool(box)
  BeginAuraPreviewIconPool(box)
  BeginAuraPreviewDisplayPool(box)
  BeginUnitFrameOverviewCardPool(box)

  box.__puiAuraPreviewAddon = addon
  box.__puiAuraPreviewPath = CopyPreviewPath(path)
  box.__puiAuraPreviewDisplays = {}

  if UpdateUnitFramePreviewMode(box, path) then
    box.__puiAuraPreviewContext = nil
    box.__puiAuraPreviewSelectedID = nil
    HideAuraManagerPreviewControls(box)
    RenderUnitFrameOverviewGallery(box, addon)
    return
  end

  local context = GetAuraManagerPreviewContext(path)

  context.box = box
  context.addon = addon
  context.supportsAuraManager = AURA_MANAGER_UNITS[context.unitKey] == true
    and not context.dispelPreview
  context.allowDrag = context.supportsAuraManager

  box.__puiAuraPreviewContext = context
  box.__puiAuraPreviewSelectedID = context.selectedID

  if RenderCastbarSettingsPreview(box, context) then
    box:SetTitle("Cast-bar preview")
    box:SetDescription("A static cast sample with a long spell name and target. Enable the cast bar to see it here.")
    HideAuraManagerPreviewControls(box)
    return
  end

  SyncAuraPreviewControls(box, context)

  local renderContext = context

  if context.grouped and not context.partyPetPreview then
    renderContext = RenderInlineGroupedPreview(box, addon, context)
  else
    BuildAuraPreviewFrame(box, box.__puiPreviewStage, context)
    box.__puiPreviewContentWidth = context.rawWidth * context.scale
    box.__puiPreviewContentHeight = context.rawHeight * context.scale

    for index, display in ipairs(ns.UFAuraFilters.GetSortedDisplays(context.displays)) do
      local previewDisplay = BuildAuraPreviewDisplay(box, context, display, index)
      if previewDisplay then
        box.__puiAuraPreviewDisplays[#box.__puiAuraPreviewDisplays + 1] = previewDisplay
      end
    end
  end

  box.__puiAuraPreviewContext = renderContext
  SyncPreviewPan(box, context)

  ApplyAuraManagerPreviewSelection(box, renderContext.selectedID)

  if context.dispelPreview then
    StartDispelPreviewCycle(box)
  end
end

function Preview.HandleUnitFrameOptionsPathChanged(addon, _optionsFrame, shell, path)
  if not Preview.IsUnitFramesOptionsPath(path) then
    return
  end

  local context = GetAuraManagerPreviewContext(path)
  local selectedID = GetAuraManagerPathSelection(path)

  if selectedID and context.displays[selectedID] then
    context.selectionDB.selectedCustomDisplayID = selectedID
  end

  local box = shell and shell.__puiAuraManagerPreviewBox
  if not (box and box:GetParent() == shell.previewHost) then
    return
  end

  RenderAuraManagerPreview(box, addon, path)
end

function Preview.RefreshAuraManagerPreview()
  if Preview.__puiAuraManagerRefreshQueued then
    return
  end

  Preview.__puiAuraManagerRefreshQueued = true

  C_Timer.After(0, function()
    Preview.__puiAuraManagerRefreshQueued = nil

    local optionsFrame = ns.Addon._OptionsWindow
    local shell = optionsFrame and optionsFrame.__puiPageShell
    local box = shell and shell.__puiAuraManagerPreviewBox

    if not (optionsFrame and optionsFrame:IsShown()
      and box
      and box:GetParent() == shell.previewHost
      and shell.previewDock:IsShown())
    then
      return
    end

    local path = ns._PUIActiveOptionsPath
    if not Preview.IsUnitFramesOptionsPath(path) then
      path = box.__puiAuraPreviewPath
    end

    if Preview.IsUnitFramesOptionsPath(path) then
      RenderAuraManagerPreview(box, box.__puiAuraPreviewAddon, path)
    end
  end)
end

function Preview.RegisterAuraManagerVisibilityCommitter(callback)
  Preview.AuraManagerVisibilityCommitter = callback
end

function Preview.RegisterAuraManagerPositionCommitter(callback)
  Preview.AuraManagerPositionCommitter = callback
end

function Preview.BuildUnitFramePreview(addon, optionsFrame, shell, path)
  local previewHost = shell.previewHost
  local box = shell.__puiAuraManagerPreviewBox

  if box then
    if box:GetParent() ~= previewHost then
      box:SetParent(previewHost)
    end
  else
    box = ns.PreviewBox.Create(previewHost)
    box.description:SetMaxLines(2)
    box.__puiPreviewStage = CreateFrame("Frame", nil, box:GetCanvas())
    box.__puiPreviewStage:SetAllPoints(box:GetCanvas())
    shell.__puiAuraManagerPreviewBox = box
  end

  local boxLevel = previewHost:GetFrameLevel() + 1
  local canvas = box:GetCanvas()

  box:SetFrameStrata(previewHost:GetFrameStrata())
  box:SetFrameLevel(boxLevel)

  if box._puiBg then
    box._puiBg:SetFrameStrata(box:GetFrameStrata())
    box._puiBg:SetFrameLevel(math_max(0, boxLevel - 1))
  end

  box:ClearAllPoints()
  box:SetAllPoints(previewHost)
  UpdateUnitFramePreviewMode(box, path)

  canvas:SetFrameStrata(box:GetFrameStrata())
  canvas:SetFrameLevel(boxLevel + 1)
  box.__puiPreviewStage:SetFrameLevel(boxLevel + 1)

  if canvas._puiBg then
    canvas._puiBg:SetFrameStrata(canvas:GetFrameStrata())
    canvas._puiBg:SetFrameLevel(boxLevel)
  end

  canvas:SetClipsChildren(true)
  box:Show()

  EnsureAuraManagerPreviewControls(box)

  box.__puiAuraPreviewOptionsFrame = optionsFrame
  RenderAuraManagerPreview(box, addon, path)

  return true
end

function Preview.BuildInstallerPreview(host, owner, path)
  local box = owner.installerBox
  if not box then
    box = CreateFrame("Frame", nil, host)
    box.canvas = CreateFrame("Frame", nil, box)
    box.canvas:SetAllPoints(box)
    box.canvas:SetClipsChildren(true)
    function box:GetCanvas() return self.canvas end
    box.__puiPreviewStage = box.canvas
    owner.installerBox = box
  end
  box:SetParent(host)
  box:ClearAllPoints()
  box:SetAllPoints(host)
  box:SetFrameStrata(host:GetFrameStrata())
  box:SetFrameLevel(host:GetFrameLevel() + 1)
  box.canvas:SetFrameLevel(box:GetFrameLevel() + 1)
  box:Show()
  BeginAuraPreviewFramePool(box)
  BeginAuraPreviewIconPool(box)

  local context = GetAuraManagerPreviewContext(path)
  context.installer = true
  context.selectedID = GetAuraManagerPathSelection(path)
  if context.selectedID then
    context.auraDB = CopyTable(context.auraDB)
    context.auraDB.enabled = true
    context.displays = context.auraDB.customDisplays
    context.displays[context.selectedID].enabled = true
  end
  context.supportsAuraManager = false
  context.allowDrag = false
  local width, height = ns.UFStyle.ResolveFrameSize(context.frameDB)
  local canvas = box:GetCanvas()
  local availableWidth = math_max(1, canvas:GetWidth() - 32)
  local availableHeight = math_max(1, canvas:GetHeight() - 80)
  local scale = math_min(GetPreviewScale(1), availableWidth / math_max(40, width), availableHeight / math_max(12, height))
  local positions
  if context.grouped then
    local dimensions
    if context.unitKey == "raid" then
      dimensions = { BuildRaidAuraPreviewPositions(box, context.frameDB, 2, 3, scale) }
    else
      dimensions = { BuildPartyAuraPreviewPositions(box, context.frameDB, 3, scale) }
    end
    scale = scale * math_min(1, availableWidth / dimensions[4], availableHeight / dimensions[5])
    if context.unitKey == "raid" then
      positions = BuildRaidAuraPreviewPositions(box, context.frameDB, 2, 3, scale)
    else
      positions = BuildPartyAuraPreviewPositions(box, context.frameDB, 3, scale)
    end
  else
    positions = { {} }
  end
  context.previewZoom = scale * Theme.GetOptionsUIScale()
  for index, position in ipairs(positions) do
    local sample = CopyAuraPreviewContext(context)
    sample.previewX, sample.previewY = position.x, position.y
    sample.previewName = context.grouped and ("Member " .. index) or "Sample unit"
    sample.previewHealth = 73 - (index - 1) * 7
    if context.grouped then sample.previewClassToken = UNIT_FRAME_PREVIEW_CLASS_TOKENS[index] end
    BuildAuraPreviewFrame(box, canvas, sample)
    if context.selectedID then
      local display = context.displays[context.selectedID]
      if display then BuildAuraPreviewDisplay(box, sample, display, index) end
    end
  end
  return box
end

function Preview.PLAYER_REGEN_DISABLED()
  local optionsFrame = ns.Addon._OptionsWindow
  local shell = optionsFrame and optionsFrame.__puiPageShell
  local box = shell and shell.__puiAuraManagerPreviewBox

  if box and box.__puiAuraPreviewDragState then
    StopAuraPreviewDrag(box.__puiAuraPreviewDragState.previewDisplay.control, false)
  end
end
RenderAuraManagerPreview = P:Def("RenderAuraManagerPreview", RenderAuraManagerPreview)
Preview.HandleUnitFrameOptionsPathChanged = P:Def("Preview:HandleUnitFrameOptionsPathChanged", Preview.HandleUnitFrameOptionsPathChanged)
Preview.RefreshAuraManagerPreview = P:Def("Preview:RefreshAuraManagerPreview", Preview.RefreshAuraManagerPreview)
Preview.RegisterAuraManagerVisibilityCommitter = P:Def("Preview:RegisterAuraManagerVisibilityCommitter", Preview.RegisterAuraManagerVisibilityCommitter)
Preview.RegisterAuraManagerPositionCommitter = P:Def("Preview:RegisterAuraManagerPositionCommitter", Preview.RegisterAuraManagerPositionCommitter)
Preview.BuildUnitFramePreview = P:Def("Preview:BuildUnitFramePreview", Preview.BuildUnitFramePreview)
Preview.BuildInstallerPreview = P:Def("Preview:BuildInstallerPreview", Preview.BuildInstallerPreview)
Preview.PLAYER_REGEN_DISABLED = P:Def("Preview:PLAYER_REGEN_DISABLED", Preview.PLAYER_REGEN_DISABLED)

local EventFrame = CreateFrame("Frame")
EventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
EventFrame:SetScript("OnEvent", function()
  Preview.PLAYER_REGEN_DISABLED()
end)

Shared.RenderAuraManagerPreview = RenderAuraManagerPreview
