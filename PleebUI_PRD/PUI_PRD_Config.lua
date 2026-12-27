local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon

local OptionsUtil = ns.OptionsUtil
local Presentation = ns.Presentation
local Theme = ns.Theme
local FrameUtil = ns.FrameUtil
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow

local P = ns.Pleebug:DropIn({}, { name = "PRD_Config" })
local PLAYER_CLASS_NAME, PLAYER_CLASS = UnitClass("player")

local PRD_SETTINGS_SECTIONS = {
  { key = "general", name = "General", order = 10,
    groups = { "feature", "layoutGroup", "layout", "bar", "border", "ticksGroup", "outerBorderGroup", "appearanceCopyGroup" } },
  { key = "text", name = "Text", order = 20,
    groups = { "textGroup", "textAppearance" } },
}
local PRD_SETTINGS_SECTION_BY_GROUP = {}
for _, section in ipairs(PRD_SETTINGS_SECTIONS) do
  for _, key in ipairs(section.groups) do
    PRD_SETTINGS_SECTION_BY_GROUP[key] = section.key
  end
end

local PRDPreview = {}
ns.PRDPreview = PRDPreview

function PRDPreview.MarkDirty()
  local box = PRDPreview.box
  if box then
    box.__puiPRDPreviewDirty = true
  end
end

local CreateFrame = CreateFrame
local UnitPowerType = UnitPowerType
local RAID_CLASS_COLORS = RAID_CLASS_COLORS
local PowerBarColor = PowerBarColor
local AbbreviateLargeNumbers = AbbreviateLargeNumbers
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local tonumber = tonumber
local tostring = tostring
local type = type
local ipairs = ipairs
local pairs = pairs
local unpack = unpack

local PRD_PREVIEW_DETACHED_GAP = 12
local PRD_PREVIEW_SEGMENT_GAP = 0

local Clamp = ns.Util.Clamp
local CopyValue = ns.Util.CopyValue
local UnpackColor = ns.Util.UnpackColor
local InlineGroup = OptionsUtil.InlineGroup

local function PRDPreview_SetTexture(statusBar, textureKey)
  statusBar:SetStatusBarTexture(ns.BarWidget.ResolveStatusBarTexture(textureKey))

  local texture = statusBar:GetStatusBarTexture()
  texture:SetHorizTile(false)
  texture:SetVertTile(false)
  texture:SetTexCoord(0, 1, 0, 1)
end

local function PRDPreview_ResolveClassColor()
  local color = RAID_CLASS_COLORS[PLAYER_CLASS]
  return color.r, color.g, color.b, color.a
end

local function PRDPreview_ResolveNativeColor(role, config)
  local mode = config.colorMode

  if mode == "CUSTOM" then
    return UnpackColor(config.customColor)
  elseif mode == "CLASS" then
    return PRDPreview_ResolveClassColor()
  elseif mode == "TEXTURE" then
    return 1, 1, 1, 1
  end

  local PRD = ns.Modules.PRD
  local liveBar = role == "health" and PRD.healthBar or PRD.primaryBar

  if liveBar then
    return liveBar:GetStatusBarColor()
  end

  if role == "health" then
    return 0.15, 0.85, 0.22, 1
  end

  local _, token = UnitPowerType("player")
  return UnpackColor(PowerBarColor[token])
end

local function PRDPreview_ResolveResourceColor(config, definition)
  if config.useCustomColor == true then
    return UnpackColor(config.customColor)
  elseif config.useClassColor == true then
    return PRDPreview_ResolveClassColor()
  elseif config.useBlizzardPowerColor == true and definition.defaultColorBySpec then
    return unpack(config.defaultColor)
  elseif config.useBlizzardPowerColor == true then
    return UnpackColor(PowerBarColor[definition.colorToken or definition.token] or config.defaultColor)
  end

  return 1, 1, 1, 1
end

local function PRDPreview_ConfigureStackColorSegments(bar, maximum, config)
  local parts = bar.__puiStackColorParts
  if not parts then
    parts = {
      applicationBar = bar.status,
      applicationThresholds = {},
    }
    bar.__puiStackColorParts = parts
  end

  AuraWidget.ConfigureApplicationThresholds(
    parts,
    config and config.stackColorThresholds,
    ns.BarWidget.ResolveStatusBarTexture(config and config.texture),
    "HORIZONTAL",
    false,
    RAID_CLASS_COLORS[PLAYER_CLASS],
    maximum
  )
end

local function PRDPreview_Navigate(box, path, sectionKey, optionKey)
  local settingsPath = {}
  for index, key in ipairs(path) do
    settingsPath[index] = key
  end
  settingsPath[#settingsPath + 1] = PRD_SETTINGS_SECTION_BY_GROUP[sectionKey] or sectionKey

  ns.PreviewBox.NavigateToOption(
    box.__puiPRDPreviewAddon or Addon,
    settingsPath,
    nil,
    optionKey
  )
end

local function PRDPreview_SetBarHovered(bar, hovered)
  bar.frame.__puiPRDPreviewHovered = hovered == true or nil
end

local function PRDPreview_CreateInteraction(parent, anchor, frameLevel)
  return ns.PreviewBox.CreateInteraction(parent, anchor, {
    frameLevel = frameLevel,
  })
end

local function PRDPreview_CreateEdgeInteractions(bar)
  local frame = bar.frame
  local frameLevel = frame:GetFrameLevel() + 60
  local top = PRDPreview_CreateInteraction(frame, frame, frameLevel)
  local bottom = PRDPreview_CreateInteraction(frame, frame, frameLevel + 1)
  local left = PRDPreview_CreateInteraction(frame, frame, frameLevel + 2)
  local right = PRDPreview_CreateInteraction(frame, frame, frameLevel + 3)

  top:ClearAllPoints()
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 4)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 4)
  top:SetHeight(8)

  bottom:ClearAllPoints()
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, -4)
  bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, -4)
  bottom:SetHeight(8)

  left:ClearAllPoints()
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 0)
  left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -4, 0)
  left:SetWidth(8)

  right:ClearAllPoints()
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 4, 0)
  right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, 0)
  right:SetWidth(8)

  return {
    top,
    bottom,
    left,
    right,
  }
end

local function PRDPreview_CreateBarInteractions(bar)
  local frame = bar.frame
  local body = PRDPreview_CreateInteraction(
    frame,
    frame,
    frame:GetFrameLevel() + 40
  )

  local leftText = PRDPreview_CreateInteraction(
    frame,
    frame,
    frame:GetFrameLevel() + 50
  )
  leftText:ClearAllPoints()
  leftText:SetPoint("TOPLEFT", bar.leftText, "TOPLEFT", -3, 3)
  leftText:SetPoint("BOTTOMRIGHT", bar.leftText, "BOTTOMRIGHT", 3, -3)

  local rightText = PRDPreview_CreateInteraction(
    frame,
    frame,
    frame:GetFrameLevel() + 51
  )
  rightText:ClearAllPoints()
  rightText:SetPoint("TOPLEFT", bar.rightText, "TOPLEFT", -3, 3)
  rightText:SetPoint("BOTTOMRIGHT", bar.rightText, "BOTTOMRIGHT", 3, -3)

  local centerText = PRDPreview_CreateInteraction(
    frame,
    frame,
    frame:GetFrameLevel() + 52
  )
  centerText:ClearAllPoints()
  centerText:SetPoint("TOPLEFT", bar.centerText, "TOPLEFT", -3, 3)
  centerText:SetPoint("BOTTOMRIGHT", bar.centerText, "BOTTOMRIGHT", 3, -3)

  return {
    body = body,
    leftText = leftText,
    rightText = rightText,
    centerText = centerText,
    borders = PRDPreview_CreateEdgeInteractions(bar),
  }
end

local function PRDPreview_OrderButtonOnClick(button)
  local targetKey = button.__puiPRDOrderTargetKey
  local box = button.__puiPRDOrderBox
  if not targetKey or not box then
    return
  end
  if box.__puiPRDPreviewState.allowReorder == false then
    return
  end

  local PRD = ns.Modules.PRD
  PRD:SwapStackItems(button.__puiPRDOrderKey, targetKey)
  ns.OptionsLifecycle.RefreshModel()
end

local function PRDPreview_CreateOrderButton(bar, text, point, relativePoint, xOffset)
  local button = CreateFrame("Button", nil, bar.frame, "UIPanelButtonTemplate")
  button:SetSize(44, 24)
  button:SetPoint(point, bar.frame, relativePoint, xOffset, 0)
  button:SetFrameLevel(bar.frame:GetFrameLevel() + 80)
  button:SetText(text)
  Theme.WidgetSkins.UIButton(button)
  Theme.ApplyFont(button:GetFontString(), "button", 12, "OUTLINE")
  button:SetScript("OnClick", PRDPreview_OrderButtonOnClick)
  button:Hide()
  return button
end

local function PRDPreview_ConfigureOrderButtons(box, entries)
  local bars = box.__puiPRDPreviewBars

  for _, bar in pairs(bars) do
    bar.orderDown:Hide()
    bar.orderUp:Hide()
  end

  if box.__puiPRDPreviewState.allowReorder == false then
    return
  end

  for index = 1, #entries do
    local entry = entries[index]
    local bar = entry.bar
    local previousEntry = entries[index - 1]
    local nextEntry = entries[index + 1]

    bar.orderDown.__puiPRDOrderBox = box
    bar.orderDown.__puiPRDOrderKey = entry.key
    bar.orderDown.__puiPRDOrderTargetKey = nextEntry and nextEntry.key or nil
    bar.orderDown:SetEnabled(nextEntry ~= nil)
    bar.orderDown:Show()

    bar.orderUp.__puiPRDOrderBox = box
    bar.orderUp.__puiPRDOrderKey = entry.key
    bar.orderUp.__puiPRDOrderTargetKey = previousEntry and previousEntry.key or nil
    bar.orderUp:SetEnabled(previousEntry ~= nil)
    bar.orderUp:Show()
  end
end

local function PRDPreview_SetTextInteractionVisibility(bar)
  local interactions = bar.interactions

  interactions.leftText:SetShown(
    bar.leftText:IsShown() and (bar.leftText:GetText() or "") ~= ""
  )
  interactions.rightText:SetShown(
    bar.rightText:IsShown() and (bar.rightText:GetText() or "") ~= ""
  )
  interactions.centerText:SetShown(
    bar.centerText:IsShown() and (bar.centerText:GetText() or "") ~= ""
  )
end

local function PRDPreview_GetResourcePath(definition)
  if definition.isAlternatePower == true then
    return { "PRD", "primary" }
  end
  return { "PRD", "resources", definition.resourceKey }
end

local function PRDPreview_ConfigureBarInteractions(
  box,
  bar,
  role,
  profile,
  definition,
  config
)
  local interactions = bar.interactions
  local title
  local bodyPath
  local bodySection
  local bodyOption
  local textPath
  local textSection
  local textOption
  local borderPath
  local borderSection
  local borderOption

  if role == "health" then
    title = "Health"
    bodyPath = { "PRD", "health" }
    bodySection = "layoutGroup"
    bodyOption = "height"
    textPath = { "PRD", role }
    textSection = "textGroup"
    textOption = "percentVisibility"

    borderPath = bodyPath
    borderSection = "border"
    borderOption = "borderSize"
  elseif role == "primary" then
    title = "Primary power"
    bodyPath = { "PRD", "primary" }
    bodySection = "layoutGroup"
    bodyOption = "height"
    textPath = { "PRD", role }
    textSection = "textGroup"
    textOption = "percentVisibility"

    borderPath = bodyPath
    borderSection = "border"
    borderOption = "borderSize"
  else
    title = config and config.resourceName
      or definition and definition.resourceKey
      or "Secondary resource"

    bodyPath = PRDPreview_GetResourcePath(definition)
    bodySection = definition.isAlternatePower == true and "feature" or "layout"
    bodyOption = definition.isAlternatePower == true and "hideAlternateMana" or "detached"
    textPath = PRDPreview_GetResourcePath(definition)
    textSection = "textGroup"
    textOption = "textMode"
    borderPath = bodyPath
    borderSection = "border"
    borderOption = "borderSize"
    if definition.isAlternatePower == true then
      textPath = bodyPath
      bodySection = "feature"
      textSection = "feature"
      textOption = "hideAlternateMana"
      borderSection = textSection
      borderOption = textOption
    end
  end

  interactions.body:SetPreviewInteractionOptions({
    title = title,
    description = "Click to configure " .. title .. ".",
    onEnter = function()
      PRDPreview_SetBarHovered(bar, true)
    end,
    onLeave = function()
      PRDPreview_SetBarHovered(bar, false)
    end,
    onClick = function()
      PRDPreview_Navigate(
        box,
        bodyPath,
        bodySection,
        bodyOption
      )
    end,
  })

  local textOptions = {
    title = title .. " text",
    description = "Click to configure the text shown on " .. title .. ".",
    onEnter = function()
      PRDPreview_SetBarHovered(bar, true)
    end,
    onLeave = function()
      PRDPreview_SetBarHovered(bar, false)
    end,
    onClick = function()
      PRDPreview_Navigate(
        box,
        textPath,
        textSection,
        textOption
      )
    end,
  }

  interactions.leftText:SetPreviewInteractionOptions(textOptions)
  interactions.rightText:SetPreviewInteractionOptions(textOptions)
  interactions.centerText:SetPreviewInteractionOptions(textOptions)

  local borderOptions = {
    title = title .. " appearance",
    description = "Click to configure this element's border and background.",
    onClick = function()
      PRDPreview_Navigate(
        box,
        borderPath,
        borderSection,
        borderOption
      )
    end,
  }

  for index = 1, #interactions.borders do
    interactions.borders[index]:SetPreviewInteractionOptions(borderOptions)
  end
end

local function PRDPreview_CreateBar(parent)
  local bar = Presentation.Create("PRDBar", parent)
  bar.interactions = PRDPreview_CreateBarInteractions(bar)
  bar.orderDown = PRDPreview_CreateOrderButton(bar, "Down", "RIGHT", "LEFT", -6)
  bar.orderUp = PRDPreview_CreateOrderButton(bar, "Up", "LEFT", "RIGHT", 6)
  return bar
end

local function PRDPreview_EnsurePrimaryTick(bar, index)
  bar.__puiPrimaryTickTextures = bar.__puiPrimaryTickTextures or {}

  local tick = bar.__puiPrimaryTickTextures[index]
  if not tick then
    tick = bar.status:CreateTexture(nil, "ARTWORK", nil, 7)
    bar.__puiPrimaryTickTextures[index] = tick
  end

  return tick
end

local function PRDPreview_HidePrimaryTicks(bar, keepCount)
  local ticks = bar.__puiPrimaryTickTextures
  if not ticks then
    return
  end

  for index = keepCount + 1, #ticks do
    ticks[index]:Hide()
  end
end

local function PRDPreview_LayoutPrimaryTicks(bar, config, maximum)
  if not config or config.enabled ~= true or not maximum or maximum <= 0 then
    PRDPreview_HidePrimaryTicks(bar, 0)
    return
  end

  local width = bar.status:GetWidth()
  local autoHeight = math_max(1, bar.status:GetHeight())
  if width <= 0 then
    PRDPreview_HidePrimaryTicks(bar, 0)
    return
  end

  local shown = 0
  for index = 1, #config.entries do
    local entry = config.entries[index]
    local value = entry.value

    if value and value >= 0 and value <= maximum then
      shown = shown + 1

      local tick = PRDPreview_EnsurePrimaryTick(bar, shown)
      local tickWidth = Clamp(entry.width or 2, 1, 50)
      local configuredHeight = entry.height or 0
      local tickHeight = configuredHeight <= 0
        and autoHeight
        or Clamp(configuredHeight, 1, 50)

      tick:ClearAllPoints()
      tick:SetSize(tickWidth, tickHeight)
      tick:SetPoint(
        "CENTER",
        bar.status,
        "LEFT",
        width * (value / maximum),
        0
      )
      tick:SetColorTexture(UnpackColor(entry.color))
      tick:Show()
    end
  end

  PRDPreview_HidePrimaryTicks(bar, shown)
end

local function PRDPreview_EnsureSegment(bar, index)
  local segment = bar.segments[index]
  if segment then
    return segment
  end

  local frame = CreateFrame("Frame", nil, bar.frame)
  frame:SetFrameLevel(bar.frame:GetFrameLevel() + 3)

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(frame)

  local fill = CreateFrame("StatusBar", nil, frame)
  fill:SetAllPoints(frame)
  fill:SetMinMaxValues(0, 1)
  fill:SetValue(0)
  fill:SetFrameLevel(frame:GetFrameLevel() + 1)

  local text = fill:CreateFontString(nil, "OVERLAY")
  text:SetPoint("CENTER")
  text:SetJustifyH("CENTER")
  text:Hide()

  local glow = fill:CreateTexture(nil, "OVERLAY")
  glow:SetAllPoints(fill)
  glow:SetBlendMode("ADD")
  glow:SetAlpha(0)

  segment = {
    glow = glow,
    frame = frame,
    background = background,
    fill = fill,
    text = text,
  }

  bar.segments[index] = segment

  return segment
end

local function PRDPreview_HideSegments(bar, keepCount)
  for index = keepCount + 1, #bar.segments do
    bar.segments[index].frame:Hide()
  end
end

local function PRDPreview_EnsureDivider(bar, index)
  local divider = bar.dividers[index]
  if divider then
    return divider
  end

  divider = bar.frame:CreateTexture(nil, "OVERLAY", nil, 7)
  bar.dividers[index] = divider

  return divider
end

local function PRDPreview_HideDividers(bar, keepCount)
  for index = keepCount + 1, #bar.dividers do
    bar.dividers[index]:Hide()
  end
end

local function PRDPreview_ApplyBarStyle(
  bar,
  appearance,
  color,
  textConfig,
  iconSpellID,
  iconGap
)
  Presentation.Apply("PRDBar", bar, {
    appearance = appearance,
    color = color,
    textConfig = textConfig,
    iconSpellID = iconSpellID,
    iconGap = iconGap,
    width = bar.frame:GetWidth(),
    height = bar.frame:GetHeight(),
    visible = true,
  })
end

local function PRDPreview_LayoutDividers(bar, maximum, config)
  if config.showDividers == false or maximum <= 1 then
    PRDPreview_HideDividers(bar, 0)
    return
  end

  local dividerSize = Clamp(
    config.dividerSize,
    1,
    6
  )
  local width = bar.status:GetWidth()

  if width <= 0 then
    return
  end

  local tickValues = ns.PRDSecondary.GetResourceTickValues(config, maximum)
  if not tickValues then
    PRDPreview_HideDividers(bar, 0)
    return
  end
  local count = #tickValues

  for index = 1, count do
    local divider = PRDPreview_EnsureDivider(bar, index)
    local x = width * tickValues[index] / maximum - dividerSize * 0.5

    divider:ClearAllPoints()
    divider:SetPoint(
      "TOPLEFT",
      bar.status,
      "TOPLEFT",
      x,
      0
    )
    divider:SetPoint(
      "BOTTOMLEFT",
      bar.status,
      "BOTTOMLEFT",
      x,
      0
    )
    divider:SetWidth(dividerSize)
    divider:SetColorTexture(unpack(config.dividerColor))
    divider:Show()
  end

  PRDPreview_HideDividers(bar, count)
end

local function PRDPreview_LayoutSegments(
  bar,
  maximum,
  config,
  textureKey,
  color
)
  if maximum <= 0 then
    PRDPreview_HideSegments(bar, 0)
    return
  end

  local gap = maximum > 1 and (config.resourceKey == "RUNES" and 2
    or config.behavior.fiveBarStyle and config.showDividers and ns.PRDSecondary.GetSecondaryDividerSize(config)
    or PRD_PREVIEW_SEGMENT_GAP) or 0
  local width = bar.status:GetWidth()
  local height = bar.status:GetHeight()

  if width <= 0 or height <= 0 then
    return
  end

  local segmentWidth = (
    width - gap * (maximum - 1)
  ) / maximum

  local inactiveAlpha = Clamp(
    config.inactiveAlpha,
    0,
    1
  )

  for index = 1, maximum do
    local segment = PRDPreview_EnsureSegment(bar, index)

    segment.frame:ClearAllPoints()
    segment.frame:SetPoint(
      "TOPLEFT",
      bar.status,
      "TOPLEFT",
      (index - 1) * (segmentWidth + gap),
      0
    )
    segment.frame:SetSize(segmentWidth, height)

    if config.resourceKey == "RUNES" then
      segment.background:SetColorTexture(unpack(config.style.bgColor))
    else
      segment.background:SetTexture(ns.BarWidget.ResolveStatusBarTexture(textureKey))
      segment.background:SetVertexColor(color[1], color[2], color[3], color[4])
    end
    segment.background:SetAlpha(inactiveAlpha)
    segment.background:SetShown(config.resourceKey ~= "ESSENCE")

    PRDPreview_SetTexture(segment.fill, textureKey)
    segment.fill:SetStatusBarColor(
      color[1],
      color[2],
      color[3],
      color[4]
    )

    segment.glow:SetTexture(ns.BarWidget.ResolveStatusBarTexture(textureKey))
    segment.__puiWasFull = nil
    segment.__puiReadyTime = nil
    ns.PRDSecondary.ApplyResourceFont(segment.text, config)

    segment.frame:Show()
  end

  PRDPreview_HideSegments(bar, maximum)
  bar.status:SetAlpha(0)
end

local function PRDPreview_SetContinuousMode(bar)
  bar.status:SetAlpha(1)
  PRDPreview_HideSegments(bar, 0)
end

local function PRDPreview_FormatPercent(fraction)
  return tostring(
    math_floor(
      Clamp(fraction, 0, 1) * 100 + 0.5
    )
  ) .. "%"
end

local function PRDPreview_FormatWhole(value)
  return tostring(
    math_floor(value + 0.5)
  )
end

local function PRDPreview_ShouldShowText(mode, hovered)
  if mode == "ALWAYS" then
    return true
  elseif mode == "MOUSEOVER" then
    return hovered == true
  end

  return false
end

local function PRDPreview_UpdateNativeText(
  bar,
  role,
  fraction,
  config
)
  local hovered = bar.frame.__puiPRDPreviewHovered == true
  local leftShown = PRDPreview_ShouldShowText(
    config.leftVisibility,
    hovered
  )
  local rightShown = PRDPreview_ShouldShowText(
    config.rightVisibility,
    hovered
  )

  local maximum = role == "health" and 785000
    or ns.Modules.PRD:GetPrimaryResourceMaximum() or 100
  local current = math_floor(maximum * fraction + 0.5)

  local leftValue = PRDPreview_FormatPercent(fraction)
  local rightValue

  if role == "health" then
    rightValue = AbbreviateLargeNumbers(current)
  else
    rightValue = PRDPreview_FormatWhole(current)
  end

  bar.leftText:SetText(leftValue)
  bar.rightText:SetText(rightValue)
  bar.centerText:SetText("")

  if config.centerText ~= false
    and leftShown ~= rightShown
  then
    bar.centerText:SetText(
      leftShown and leftValue or rightValue
    )
    bar.centerText:Show()
    bar.leftText:Hide()
    bar.rightText:Hide()
  else
    bar.centerText:Hide()
    bar.leftText:SetShown(leftShown)
    bar.rightText:SetShown(rightShown)
    local centered = config.centerText == true and leftShown and rightShown
    if bar.__puiPreviewTextsCentered ~= centered then
      bar.__puiPreviewTextsCentered = centered
      bar.leftText:ClearAllPoints()
      bar.rightText:ClearAllPoints()
      if centered then
        bar.leftText:SetPoint("RIGHT", bar.status, "CENTER", -2, 0)
        bar.rightText:SetPoint("LEFT", bar.status, "CENTER", 2, 0)
      else
        bar.leftText:SetPoint("LEFT", bar.status, "LEFT", 2, 0)
        bar.rightText:SetPoint("RIGHT", bar.status, "RIGHT", -2, 0)
      end
    end
  end

  PRDPreview_SetTextInteractionVisibility(bar)
end

local function PRDPreview_UpdateSecondaryText(
  bar,
  current,
  maximum,
  config
)
  local text = config.text
  local mode = text.mode
  if config.resourceKey ~= "IGNORE_PAIN" and bar.__puiPreviewDefinition.adapter == "AURA_STACKS" and (mode == "PCT" or mode == "CURP") then
    mode = "CUR"
  end
  local show = text.showNumber ~= false and mode ~= "HIDE"
  local value = ""
  local percentage = maximum > 0
    and current / maximum
    or 0

  if ns.PRDSecondary.ShouldShowApplicationCountdown(config) then
    local applications = math_floor(current + 0.5)
    local remaining

    if bar.__puiApplicationCountdownReady == true then
      remaining = 0
    else
      remaining = math_max(
        0,
        config.applicationCountdownMax - applications
      )
    end

    value = ns.PRDSecondary.FormatApplicationCountdown(config, remaining)
  elseif mode == "BOTH" then
    value =
      PRDPreview_FormatWhole(current)
      .. " / "
      .. PRDPreview_FormatWhole(maximum)
  elseif mode == "CURP" then
    value =
      PRDPreview_FormatWhole(current)
      .. " / "
      .. PRDPreview_FormatPercent(percentage)
  elseif mode == "PCT" then
    value = PRDPreview_FormatPercent(percentage)
  else
    value = PRDPreview_FormatWhole(current)
  end

  bar.leftText:Hide()
  bar.rightText:Hide()
  if bar.__puiPreviewDefinition.adapter == "STAGGER" and config.behavior.showSeverityLabel == true then
    local behavior = config.behavior
    local percentage = current / maximum * 100
    local label = percentage >= behavior.redThreshold and "HIGH"
      or percentage >= behavior.yellowThreshold and "MED" or "LOW"
    value = label .. "  " .. value
  end
  if bar.__puiPreviewDefinition.adapter == "POWER_SECRET"
    or bar.__puiPreviewDefinition.adapter == "RUNES" and config.behavior.simpleRunes ~= true
    or bar.__puiPreviewDefinition.adapter == "SPELL_COUNT"
  then
    show = false
  end
  bar.centerText:SetText(value)
  bar.centerText:SetShown(show)
  PRDPreview_SetTextInteractionVisibility(bar)
end

local function PRDPreview_ApplySegmentValues(
  bar,
  values,
  maximum,
  config,
  color,
  now
)
  local current = 0

  for index = 1, maximum do
    local segment = bar.segments[index]
    local value = Clamp(
      values[index] or 0,
      0,
      1
    )

    local behavior = config.behavior
    local timed = config.resourceKey == "RUNES" or config.resourceKey == "ESSENCE"
    if config.resourceKey == "RUNES" and behavior.simpleRunes then
      value = value >= 1 and 1 or 0
    end
    current = current + (timed and (value >= 1 and 1 or 0) or value)

    segment.fill:SetMinMaxValues(0, 1)
    segment.fill:SetValue(value)
    segment.fill:SetAlpha(1)
    local inactiveAlpha = Clamp(config.inactiveAlpha, 0, 1)
    local fullAlpha = config.resourceKey == "RUNES"
      or config.resourceKey == "ESSENCE" and behavior.completionAnimation == "FADE"
      or value > 0
    segment.frame:SetAlpha(fullAlpha and 1 or inactiveAlpha)
    local direction = timed and behavior.rechargeDirection or "LTR"
    segment.fill:SetOrientation((direction == "TTB" or direction == "BTT") and "VERTICAL" or "HORIZONTAL")
    local reverse = direction == "RTL" or direction == "BTT"
    if config.resourceKey == "RUNES" then
      reverse = direction == "RTL" or direction == "TTB"
    end
    segment.fill:SetReverseFill(reverse)
    local full = value >= 1
    local readyGlow = timed and behavior.showReadyGlow ~= false and behavior.simpleRunes ~= true
    local completionGlow = timed and (config.resourceKey == "ESSENCE" or readyGlow)
    local pulse = completionGlow and full and segment.__puiWasFull == false
    if pulse then
      segment.__puiReadyTime = now
    end
    segment.__puiWasFull = full
    local duration = config.resourceKey == "ESSENCE" and 0.25
      or behavior.completionAnimation == "PULSE" and 0.25 or 0.45
    local strength = behavior.completionAnimation == "PULSE" and 0.80 or 0.45
    local base = readyGlow and full and config.resourceKey == "ESSENCE" and 0.25 or 0
    local age = now - (segment.__puiReadyTime or -10)
    segment.glow:SetAlpha(math_min(1, base + (completionGlow and full and age < duration and strength * (1 - age / duration) or 0)))

    if timed
      and behavior.simpleRunes ~= true
      and behavior.showRechargeTime ~= false
      and (value > 0
        or config.resourceKey == "RUNES"
          and behavior.showQueuedRuneTime == true
          and (values[index] or 0) < 0)
      and value < 1
    then
      segment.text:SetText(
        tostring(
          math_max(
            1,
            math_floor((1 - (values[index] or 0)) * (config.resourceKey == "RUNES" and 3.2 or 4) + 0.5)
          )
        )
      )
      segment.text:Show()
    else
      segment.text:SetText("")
      segment.text:Hide()
    end
  end

  ns.PRDSecondary.UpdateResourceThresholdCue(bar.frame, config, current)
  local r, g, b, a = ns.PRDSecondary.ResolveResourceCueColor(config, current, unpack(color))
  for index = 1, maximum do
    local sr, sg, sb, sa = r, g, b, a
    local value = values[index] or 0
    if config.resourceKey == "RUNES" and value < 1 and config.behavior.customRechargeColor then
      sr, sg, sb, sa = unpack(config.behavior.rechargeColor)
    elseif config.behavior.darkenPartial and value > 0 and value < 1 then
      sr, sg, sb = r * 0.75, g * 0.75, b * 0.75
    end
    if config.behavior.colorChargedPoints and index == math_min(3, maximum) then
      sr, sg, sb, sa = unpack(config.behavior.chargedColor)
      bar.segments[index].fill:SetValue(1)
      bar.segments[index].frame:SetAlpha(value > 0 and 1 or 0.5)
    end
    bar.segments[index].fill:SetStatusBarColor(sr, sg, sb, sa)
    bar.segments[index].glow:SetVertexColor(r, g, b, 1)
  end

  return current
end

local function PRDPreview_BuildRuneValues(
  now,
  maximum,
  values
)
  local cycle = now % 10

  for index = 1, maximum do
    local spendAt = 1 + (index - 1) * 0.45
    local rechargeStart = index <= 3 and spendAt
      or 1 + (index - 4) * 0.45 + 3.2
    local value

    if cycle < spendAt then
      value = 1
    elseif cycle < rechargeStart then
      value = (cycle - rechargeStart) / 3.2
    else
      value = Clamp(
        (cycle - rechargeStart) / 3.2,
        0,
        1
      )
    end

    values[index] = value
  end
end

local function PRDPreview_BuildEssenceValues(
  now,
  maximum,
  values
)
  local cycle = now % 9
  local spent = cycle < 1.2
    and 0
    or cycle < 2.0
      and 1
      or 2

  local rechargeElapsed = math_max(0, cycle - 2.0)

  for index = 1, maximum do
    values[index] = 1
  end

  for index = maximum - spent + 1, maximum do
    if index >= 1 then
      values[index] = 0
    end
  end

  if spent > 0 then
    local firstSpent = maximum - spent + 1
    local rechargeUnits = rechargeElapsed / 2.8

    for offset = 0, spent - 1 do
      local index = firstSpent + offset

      values[index] = Clamp(
        rechargeUnits - offset,
        0,
        1
      )
    end
  end
end

local function PRDPreview_Triangle(now, period)
  local phase = (now % period) / period

  if phase < 0.5 then
    return phase * 2
  end

  return (1 - phase) * 2
end

local function PRDPreview_GetBarExtent(bar)
  local config = bar.__puiPreviewConfig
  local timerHeight = config and config.timerHeight or 0
  local topOffset = timerHeight > 0 and config.behavior.timerPosition == "ABOVE" and timerHeight or 0
  return bar.frame:GetHeight() + timerHeight, topOffset
end

local function PRDPreview_LayoutTimer(bar, config)
  local timer = bar.__puiTimer
  if config.timerHeight <= 0 then
    if timer then
      timer:Hide()
    end
    return
  end

  if not timer then
    timer = CreateFrame("Frame", nil, bar.frame)
    timer.background = timer:CreateTexture(nil, "BACKGROUND")
    timer.background:SetAllPoints(timer)
    timer.base = timer:CreateTexture(nil, "BORDER")
    timer.fill = timer:CreateTexture(nil, "ARTWORK")
    timer.textHolder = CreateFrame("Frame", nil, timer)
    timer.textHolder:SetAllPoints(timer)
    timer.text = timer.textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    bar.__puiTimer = timer
  end

  local behavior = config.behavior
  local above = behavior.timerPosition == "ABOVE"
  local point, relativePoint = above and "BOTTOM" or "TOP", above and "TOP" or "BOTTOM"
  timer:ClearAllPoints()
  timer:SetPoint(point .. "LEFT", bar.frame, relativePoint .. "LEFT", 0, 0)
  timer:SetPoint(point .. "RIGHT", bar.frame, relativePoint .. "RIGHT", 0, 0)
  timer:SetHeight(config.timerHeight)
  timer.background:SetColorTexture(unpack(config.style.bgColor))

  local inset = ns.PRDSecondary.GetBorderThicknessForHeight(behavior.timerBorderSize, config.timerHeight)
  timer.inset = inset
  timer.fill:ClearAllPoints()
  timer.fill:SetPoint("TOPLEFT", timer, "TOPLEFT", inset, -inset)
  timer.fill:SetPoint("BOTTOMLEFT", timer, "BOTTOMLEFT", inset, inset)
  local texture = ns.BarWidget.ResolveStatusBarTexture(config.texture)
  local r, g, b, a = unpack(behavior.timerColor)
  timer.fill:SetTexture(texture)
  timer.fill:SetVertexColor(r, g, b, a)
  timer.base:ClearAllPoints()
  timer.base:SetPoint("TOPLEFT", timer, "TOPLEFT", inset, -inset)
  timer.base:SetPoint("BOTTOMRIGHT", timer, "BOTTOMRIGHT", -inset, inset)
  timer.base:SetTexture(texture)
  timer.base:SetVertexColor(r, g, b, a * 0.25)
  timer.textHolder:SetFrameLevel(bar.frame:GetFrameLevel() + 30)
  ns.PRDSecondary.AnchorTimerText(timer.text, timer, behavior.timerTextPosition)
  ns.PRDSecondary.ApplyResourceFont(timer.text, config.timerText)
  timer.text:SetShown(behavior.showTimerText)
  ns.Modules.PRD:ApplyBarBorder(timer, inset, behavior.timerBorderColor)
  timer:Show()
end

local function PRDPreview_IsBuffGlowActive(now, sample)
  return sample ~= nil and sample == 1 or sample == nil and now % 9 < 1
end

local function PRDPreview_ShowGlow(bar, key, shown)
  if bar[key] then
    bar[key].root:SetShown(shown)
  end
end

local function PRDPreview_ConfigureGlow(bar, key, width, height, style, color, design)
  if style == "NONE" then
    if bar[key] then
      Glow.Configure(bar[key], width, height, style)
    end
    return
  end
  if bar[key] then
    Glow.Configure(bar[key], width, height, style, color, design)
  else
    bar[key] = Glow.Create(bar.frame, width, height, style, color, design)
  end
  bar[key].root:Hide()
end

local function PRDPreview_ConfigureNativeBuffGlow(bar, width, height, config)
  local enabled = config.buffGlowEnabled == true and (config.buffGlowSpellID or 0) > 0
  PRDPreview_ConfigureGlow(
    bar,
    "__puiBuffGlow",
    width,
    height,
    enabled and (config.buffGlowStyle or "PROC") or "NONE",
    config.buffGlowColor or Glow.PROC_COLOR,
    config.buffGlowDesign
  )
end

local function PRDPreview_UpdateSecondaryBar(
  bar,
  definition,
  maximum,
  config,
  now,
  sample
)
  local adapter = definition.adapter
  local color = {
    PRDPreview_ResolveResourceColor(
      config,
      definition
    ),
  }
  local values = bar.__puiPreviewValues or {}

  bar.__puiPreviewValues = values
  bar.__puiApplicationCountdownReady = nil

  local current

  if config.behavior.fiveBarStyle then
    current = math_floor((sample or PRDPreview_Triangle(now, 7)) * maximum)
    for index = 1, 5 do values[index] = index <= current and 1 or 0 end
    PRDPreview_ApplySegmentValues(bar, values, 5, config, color, now)
    for index = 1, math_min(5, math_max(0, current - 5)) do
      bar.segments[index].fill:SetStatusBarColor(unpack(config.behavior.overflowColor))
    end
  elseif adapter == "RUNES" then
    PRDPreview_BuildRuneValues(
      now,
      maximum,
      values
    )

    if sample ~= nil then
      for index = 1, maximum do
        values[index] = index <= math_floor(sample * maximum) and 1 or 0
      end
    end
    current = PRDPreview_ApplySegmentValues(
      bar,
      values,
      maximum,
      config,
      color,
      now
    )
  elseif adapter == "ESSENCE" then
    PRDPreview_BuildEssenceValues(
      now,
      maximum,
      values
    )

    if sample ~= nil then
      for index = 1, maximum do
        values[index] = index <= math_floor(sample * maximum) and 1 or 0
      end
    end
    current = PRDPreview_ApplySegmentValues(
      bar,
      values,
      maximum,
      config,
      color,
      now
    )
  elseif config.perSegment == true
    and definition.forceContinuous ~= true
    and adapter ~= "AURA_STACKS"
  then
    local fraction = sample or PRDPreview_Triangle(now, 7)
    local exact = fraction * maximum

    for index = 1, maximum do
      values[index] = Clamp(
        exact - (index - 1),
        0,
        1
      )
    end

    if sample ~= nil then
      for index = 1, maximum do
        values[index] = index <= math_floor(sample * maximum) and 1 or 0
      end
    end
    current = PRDPreview_ApplySegmentValues(
      bar,
      values,
      maximum,
      config,
      color,
      now
    )
  else
    if adapter == "AURA_STACKS" then
      local cycle = now % 9
      local countdownReady = ns.PRDSecondary.ShouldShowApplicationCountdown(config)
        and cycle < 1

      bar.__puiApplicationCountdownReady = countdownReady

      if cycle < 1 then
        current = countdownReady and 0 or maximum
      else
        local fraction = 1 - Clamp(
          (cycle - 1) / 7,
          0,
          1
        )

        current = math_floor(fraction * maximum + 0.5)
      end
    else
      local fraction

      if adapter == "STAGGER" then
        fraction =
          0.15
          + PRDPreview_Triangle(now, 8) * 0.75
      else
        fraction = PRDPreview_Triangle(now, 7)
      end

      current = fraction * maximum
    end

    if sample ~= nil then
      current = adapter == "AURA_STACKS" and math_floor(sample * maximum) or sample * maximum
      bar.__puiApplicationCountdownReady = adapter == "AURA_STACKS" and sample == 1
        and ns.PRDSecondary.ShouldShowApplicationCountdown(config)
    end
    ns.PRDSecondary.UpdateResourceThresholdCue(bar.frame, config, current)
    local r, g, b, a = ns.PRDSecondary.ResolveResourceCueColor(config, current, unpack(color))
    if adapter == "STAGGER" and config.behavior.useSeverityColors ~= false then
      local percentage = current / maximum * 100
      if percentage >= config.behavior.redThreshold then
        r, g, b, a = 1, 0, 0, 1
      elseif percentage >= config.behavior.yellowThreshold then
        r, g, b, a = 1, 1, 0, 1
      else
        r, g, b, a = 0, 1, 0, 1
      end
    end
    bar.status:SetStatusBarColor(r, g, b, a)
    local barMaximum = adapter == "STAGGER" and maximum * config.behavior.fillCeiling / 100 or maximum
    bar.status:SetMinMaxValues(0, barMaximum)
    if config.behavior.fillMode == "DURATION" then
      bar.status:SetMinMaxValues(0, 1)
      bar.status:SetValue(sample or 1 - (now % 7) / 7)
    else
      bar.status:SetValue(current)
    end

  end

  local buffActive = config.cues.buffGlowSpellID > 0
    and PRDPreview_IsBuffGlowActive(now, sample)
  PRDPreview_ShowGlow(bar, "__puiBuffGlow", buffActive)
  PRDPreview_ShowGlow(bar, "__puiRefreshGlow", sample == nil and now % 9 > 6)
  if config.timerHeight > 0 then
    local timer = bar.__puiTimer
    local remaining = sample or 1 - (now % 9) / 9
    timer.fill:SetShown(remaining > 0)
    timer.fill:SetWidth(math_max(1, (timer:GetWidth() - timer.inset * 2) * remaining))
    timer.text:SetFormattedText("%.0f", remaining * 20)
  end
  if buffActive and ns.PRDSecondary.ShouldShowApplicationCountdown(config) then
    bar.__puiApplicationCountdownReady = true
  end
  PRDPreview_UpdateSecondaryText(
    bar,
    current,
    maximum,
    config
  )
end

local function PRDPreview_ConfigureSecondaryMode(
  bar,
  definition,
  maximum,
  config
)
  local adapter = definition.adapter
  local color = {
    PRDPreview_ResolveResourceColor(
      config,
      definition
    ),
  }

  PRDPreview_LayoutTimer(bar, config)

  local segmented =
    config.behavior.fiveBarStyle
    or adapter == "RUNES"
    or adapter == "ESSENCE"
    or (
      config.perSegment == true
      and definition.forceContinuous ~= true
      and adapter ~= "AURA_STACKS"
    )

  if segmented then
    PRDPreview_LayoutSegments(
      bar,
      config.behavior.fiveBarStyle and 5 or maximum,
      config,
      config.texture,
      color
    )
    if adapter == "RUNES" or config.behavior.fiveBarStyle then
      PRDPreview_HideDividers(bar, 0)
    else
      PRDPreview_LayoutDividers(bar, maximum, config)
    end

    if bar.__puiStackColorParts then
      PRDPreview_ConfigureStackColorSegments(bar, maximum, nil)
    end
  else
    PRDPreview_SetContinuousMode(bar)
    if config.behavior.fillMode == "DURATION" then
      PRDPreview_HideDividers(bar, 0)
    else
      PRDPreview_LayoutDividers(bar, maximum, config)
    end

    if adapter == "AURA_STACKS" and config.behavior.fillMode ~= "DURATION" then
      PRDPreview_ConfigureStackColorSegments(bar, maximum, config)
    elseif bar.__puiStackColorParts then
      PRDPreview_ConfigureStackColorSegments(bar, maximum, nil)
    end
  end
end

local function PRDPreview_GetEffectivePrimaryColorConfig(
  profile
)
  local primary = profile.primary
  local config = {
    colorMode = primary.colorMode,
    customColor = primary.customColor,
  }

  local PRD = ns.Modules.PRD
  local formKey = PRD:GetDruidFormKey()
  local formPrimary = formKey and profile.class.DRUID.forms[formKey].primary

  if formPrimary
    and formPrimary.colorMode ~= nil
  then
    config.colorMode = formPrimary.colorMode

    if formPrimary.customColor then
      config.customColor = formPrimary.customColor
    end
  end

  return config
end

local function PRDPreview_GetNativeText(
  profile,
  role
)
  if role == "primary" then
    local settings = ns.Modules.PRD:GetPrimaryResourceSettings()
    local text = settings and settings.text or profile.appearance.text
    return text, text
  end

  return profile.text[role], profile[role].text
end

local function PRDPreview_ConfigureBar(
  box,
  key,
  width,
  height,
  appearance,
  color,
  textConfig,
  iconSpellID,
  iconGap
)
  local bar = box.__puiPRDPreviewBars[key]
  if not bar then
    bar = PRDPreview_CreateBar(box.__puiPRDPreviewAttachedRoot)
    box.__puiPRDPreviewBars[key] = bar
  end

  bar.frame:SetSize(width, height)

  PRDPreview_ApplyBarStyle(
    bar,
    appearance,
    color,
    textConfig,
    iconSpellID,
    iconGap
  )

  bar.frame:Show()

  return bar
end

local function PRDPreview_HideAllBars(box)
  for _, bar in pairs(box.__puiPRDPreviewBars) do
    bar.frame:Hide()
    local config = bar.__puiPreviewConfig
    if config then
      ns.PRDSecondary.UpdateResourceThresholdCue(bar.frame, config, nil)
    end
  end
end

local function PRDPreview_RefreshLayout(box)
  box.__puiPRDPreviewDirty = nil
  local PRD = ns.Modules.PRD
  local profile = PRD.db.profile
  PRD:GetSecondaryDefinition()
  local resources = PRD.secondaryResources
  local resourceByKey = PRD.secondaryResourceByKey
  local stackWidth = Clamp(profile.size.width, 120, 600)

  local healthAppearance = profile.health
  local primaryAppearance = profile.primary
  local healthText, healthFont = PRDPreview_GetNativeText(profile, "health")
  local primaryText, primaryFont = PRDPreview_GetNativeText(profile, "primary")
  local healthHeight = Clamp(healthAppearance.height, 6, 40)
  local primaryHeight = Clamp(primaryAppearance.height, 6, 40)
  local healthWidth = profile.detachHealth == true
    and Clamp(profile.health.width or stackWidth, 120, 600)
    or stackWidth
  local primaryWidth = profile.primary.detached == true
    and Clamp(profile.primary.width or stackWidth, 120, 600)
    or stackWidth
  local healthColor = {
    PRDPreview_ResolveNativeColor("health", profile.health),
  }
  local primaryColorConfig = PRDPreview_GetEffectivePrimaryColorConfig(profile)
  local primaryColor = {
    PRDPreview_ResolveNativeColor("primary", primaryColorConfig),
  }

  PRDPreview_HideAllBars(box)
  box.__puiPRDPreviewActiveResources = {}

  local healthBar
  if profile.hideHealth ~= true and not PRD:IsPlayerHealthReplacementActive() then
    healthBar = PRDPreview_ConfigureBar(
      box,
      "health",
      healthWidth,
      healthHeight,
      healthAppearance,
      healthColor,
      healthFont
    )
    healthBar.__puiPreviewTextConfig = healthText
    PRDPreview_ConfigureNativeBuffGlow(healthBar, healthWidth, healthHeight, profile.health)
    PRDPreview_ConfigureBarInteractions(box, healthBar, "health", profile)
  end

  local primaryBar
  if profile.hidePrimary ~= true then
    primaryBar = PRDPreview_ConfigureBar(
      box,
      "primary",
      primaryWidth,
      primaryHeight,
      primaryAppearance,
      primaryColor,
      primaryFont
    )
    primaryBar.__puiPreviewTextConfig = primaryText
    PRDPreview_ConfigureNativeBuffGlow(primaryBar, primaryWidth, primaryHeight, profile.primary)
    PRDPreview_ConfigureBarInteractions(box, primaryBar, "primary", profile)
    local primarySettings = PRD:GetPrimaryResourceSettings()
    local primaryTicks = primarySettings and primarySettings.ticks
    PRDPreview_LayoutPrimaryTicks(
      primaryBar,
      primaryTicks,
      primaryTicks and PRD:GetPrimaryTickMaximum(primaryTicks)
    )
  end

  for index = 1, #resources do
    local resource = resources[index]
    local definition = resource.definition
    local config = resource.config
    local maximum = math_floor(resource.maximum)

    if maximum > 0 then
      local width = config.detached == true
        and Clamp(config.width, 120, 600)
        or stackWidth
      local height = Clamp(config.height, 6, 40)
      local color = {
        PRDPreview_ResolveResourceColor(config, definition),
      }
      local iconSpellID = config.showSpellIcon and config.iconSpellID or nil
      local resourceKey = definition.resourceKey
      local bar = PRDPreview_ConfigureBar(
        box,
        resourceKey,
        width,
        height,
        config,
        color,
        config.font,
        iconSpellID,
        config.iconGap
      )

      bar.__puiPreviewDefinition = definition
      bar.__puiPreviewMaximum = maximum
      bar.__puiPreviewConfig = config
      local cues = config.cues
      PRDPreview_ConfigureGlow(
        bar,
        "__puiBuffGlow",
        width,
        height,
        cues.buffGlowSpellID > 0 and cues.buffGlowStyle or "NONE",
        cues.buffGlowColor,
        cues.buffGlowDesign
      )
      PRDPreview_ConfigureGlow(
        bar,
        "__puiRefreshGlow",
        width,
        height,
        definition.adapter == "AURA_STACKS" and cues.refreshGlowStyle or "NONE",
        cues.refreshGlowColor,
        cues.refreshGlowDesign
      )
      PRDPreview_ConfigureBarInteractions(
        box,
        bar,
        "secondary",
        profile,
        definition,
        config
      )

      box.__puiPRDPreviewActiveResources[#box.__puiPRDPreviewActiveResources + 1] = {
        key = resourceKey,
        bar = bar,
        resource = resource,
      }
    end
  end

  local attached = {}
  local detached = {}
  local order = PRD:GetStackOrder()

  local function AddBar(list, bar, key)
    list[#list + 1] = {
      bar = bar,
      key = key,
      gapBefore = 0,
    }
  end

  for _, key in ipairs(order) do
    if key == "health" and healthBar then
      local list = profile.detachHealth == true and detached or attached
      AddBar(list, healthBar, key)
    elseif key == "primary" and primaryBar then
      local list = profile.primary.detached == true and detached or attached
      AddBar(list, primaryBar, key)
    else
      local resource = resourceByKey[key]
      local bar = resource and box.__puiPRDPreviewBars[key]
      if bar and bar.frame:IsShown() then
        local list = resource.config.detached == true and detached or attached
        AddBar(
          list,
          bar,
          key
        )
      end
    end
  end

  for index = 2, #attached do
    attached[index].gapBefore = PRD:GetStackGap(attached[index - 1].key, attached[index].key)
  end
  PRDPreview_ConfigureOrderButtons(box, attached)

  local attachedHeight = 0
  for index, entry in ipairs(attached) do
    if index > 1 then
      attachedHeight = attachedHeight + entry.gapBefore
    end
    attachedHeight = attachedHeight + PRDPreview_GetBarExtent(entry.bar)
  end
  local attachedRoot = box.__puiPRDPreviewAttachedRoot
  attachedHeight = attachedHeight + ns.PRDForeverExtras.LayoutPreview(box, attachedRoot, profile, attachedHeight)
  local swingTimer = ns.PRDSwingTimer
  if swingTimer.available and not profile.swingTimer.detached then
    attachedHeight = attachedHeight + swingTimer.LayoutPreview(
      box,
      attachedRoot,
      profile.showSwingTimer == true,
      profile.swingTimer,
      attachedHeight
    )
  end

  local maxWidth = stackWidth
  local totalHeight = attachedHeight
  local cursorY = 0

  if attachedHeight > 0 then
    attachedRoot:SetSize(stackWidth, math_max(1, attachedHeight))
    attachedRoot:Show()

    for index, entry in ipairs(attached) do
      if index > 1 then
        cursorY = cursorY + entry.gapBefore
      end

      local frame = entry.bar.frame
      local height, topOffset = PRDPreview_GetBarExtent(entry.bar)
      frame:SetParent(attachedRoot)
      frame:ClearAllPoints()
      frame:SetPoint("TOP", attachedRoot, "TOP", 0, -cursorY - topOffset)
      frame:SetWidth(stackWidth)
      cursorY = cursorY + height
    end
  else
    attachedRoot:Hide()
  end

  local outerBorder = profile.outerBorder
  local showOuterBorderInteraction = attachedHeight > 0 and outerBorder.enabled == true

  if showOuterBorderInteraction then
    PRD:ApplyBarBorder(
      attachedRoot,
      PRD:GetBarBorderThickness({ borderSize = outerBorder.size }, attachedRoot),
      outerBorder.color
    )
  else
    PRD:ApplyBarBorder(attachedRoot, 0)
  end

  for index = 1, #box.__puiPRDPreviewOuterBorderInteractions do
    box.__puiPRDPreviewOuterBorderInteractions[index]:SetShown(showOuterBorderInteraction)
  end

  local layout = box.__puiPRDPreviewLayout
  attachedRoot:ClearAllPoints()
  attachedRoot:SetPoint("TOP", layout, "TOP", 0, 0)
  cursorY = attachedHeight

  for _, entry in ipairs(detached) do
    local frame = entry.bar.frame
    local height, topOffset = PRDPreview_GetBarExtent(entry.bar)
    cursorY = cursorY + PRD_PREVIEW_DETACHED_GAP
    frame:SetParent(layout)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", layout, "TOP", 0, -cursorY - topOffset)
    cursorY = cursorY + height
    maxWidth = math_max(maxWidth, frame:GetWidth())
  end

  if swingTimer.available and profile.swingTimer.detached and profile.showSwingTimer then
    cursorY = cursorY + swingTimer.LayoutPreview(box, layout, true, profile.swingTimer, cursorY)
    maxWidth = math_max(maxWidth, profile.swingTimer.width)
  elseif swingTimer.available and profile.swingTimer.detached and box.swingTimerPreview then
    box.swingTimerPreview:Hide()
  end

  totalHeight = cursorY
  if totalHeight <= 0 then
    totalHeight = 1
  end

  layout:SetSize(maxWidth, totalHeight)
  layout:ClearAllPoints()
  layout:SetPoint("CENTER", box:GetCanvas(), "CENTER", 0, 12)

  local previewZoom = Clamp(box.__puiPRDPreviewZoom or 1, 0.25, 2)
  layout:SetScale(previewZoom)

  local resourceLabels = {}
  for index = 1, #box.__puiPRDPreviewActiveResources do
    local entry = box.__puiPRDPreviewActiveResources[index]
    local resource = entry.resource
    PRDPreview_ConfigureSecondaryMode(
      entry.bar,
      resource.definition,
      resource.maximum,
      resource.config
    )
    resourceLabels[#resourceLabels + 1] = resource.config.resourceName
      or resource.definition.resourceKey
  end

  box.__puiPRDPreviewResourceLabel:SetText(
    #resourceLabels > 0
      and table.concat(resourceLabels, " + ")
      or "No secondary resource for the current specialization"
  )
  box.__puiPRDPreviewResourceLabel:SetShown(#resourceLabels > 0)
  box.__puiPRDPreviewConfigured = true
end

local function PRDPreview_UpdateAnimation(
  box,
  elapsed
)
  if not box.__puiPRDPreviewConfigured then
    return
  end

  local now =
    (box.__puiPRDPreviewTime or 0)
    + (box.__puiPRDPreviewPaused and 0 or elapsed)

  box.__puiPRDPreviewTime = now
  local sample = box.__puiPRDPreviewSample

  local healthBar =
    box.__puiPRDPreviewBars.health

  if healthBar.frame:IsShown() then
    local healthFraction =
      sample or (0.35 + PRDPreview_Triangle(now, 8) * 0.60)

    healthBar.status:SetMinMaxValues(0, 1)
    healthBar.status:SetValue(healthFraction)
    PRDPreview_ShowGlow(healthBar, "__puiBuffGlow", PRDPreview_IsBuffGlowActive(now, sample))

    PRDPreview_UpdateNativeText(
      healthBar,
      "health",
      healthFraction,
      healthBar.__puiPreviewTextConfig
    )
  end

  local primaryBar =
    box.__puiPRDPreviewBars.primary

  if primaryBar.frame:IsShown() then
    local primaryFraction =
      sample or PRDPreview_Triangle(now + 1.5, 6)

    primaryBar.status:SetMinMaxValues(0, 1)
    primaryBar.status:SetValue(primaryFraction)
    PRDPreview_ShowGlow(primaryBar, "__puiBuffGlow", PRDPreview_IsBuffGlowActive(now, sample))

    PRDPreview_UpdateNativeText(
      primaryBar,
      "primary",
      primaryFraction,
      primaryBar.__puiPreviewTextConfig
    )
  end

  local activeResources = box.__puiPRDPreviewActiveResources
  for index = 1, #activeResources do
    local entry = activeResources[index]
    local resourceBar = entry.bar

    if resourceBar.frame:IsShown() then
      PRDPreview_UpdateSecondaryBar(
        resourceBar,
        resourceBar.__puiPreviewDefinition,
        resourceBar.__puiPreviewMaximum,
        resourceBar.__puiPreviewConfig,
        now + ((index - 1) * 2.25),
        sample
      )
    end
  end
end

local function PRDPreview_EnsureContents(box)
  if box.__puiPRDPreviewLayout then
    return
  end

  local canvas = box:GetCanvas()

  local layout = CreateFrame(
    "Frame",
    nil,
    canvas
  )
  layout:SetFrameLevel(
    canvas:GetFrameLevel() + 2
  )
  box.__puiPRDPreviewLayout = layout

  local attachedRoot = CreateFrame(
    "Frame",
    nil,
    layout
  )
  attachedRoot:SetFrameLevel(
    layout:GetFrameLevel() + 1
  )
  box.__puiPRDPreviewAttachedRoot =
    attachedRoot

  local outerBorderInteractions = PRDPreview_CreateEdgeInteractions({
    frame = attachedRoot,
  })
  local outerBorderOptions = {
    title = "Resource Display border",
    description = "Click to configure the border around the attached Resource Display stack.",
    onClick = function()
      PRDPreview_Navigate(
        box,
        { "PRD", "health" },
        "outerBorderGroup",
        "size"
      )
    end,
  }

  for index = 1, #outerBorderInteractions do
    outerBorderInteractions[index]:SetFrameLevel(
      attachedRoot:GetFrameLevel() + 90 + index
    )
    outerBorderInteractions[index]:SetPreviewInteractionOptions(
      outerBorderOptions
    )
    outerBorderInteractions[index]:Hide()
  end

  box.__puiPRDPreviewOuterBorderInteractions =
    outerBorderInteractions

  box.__puiPRDPreviewBars = {
    health = PRDPreview_CreateBar(attachedRoot),
    primary = PRDPreview_CreateBar(attachedRoot),
  }
  box.__puiPRDPreviewActiveResources = {}

  local resourceLabel =
    canvas:CreateFontString(nil, "OVERLAY")

  resourceLabel:SetPoint(
    "BOTTOMLEFT",
    canvas,
    "BOTTOMLEFT",
    8,
    36
  )
  resourceLabel:SetPoint(
    "BOTTOMRIGHT",
    canvas,
    "BOTTOMRIGHT",
    -8,
    36
  )
  resourceLabel:SetJustifyH("CENTER")
  resourceLabel:SetWordWrap(true)

  ns.Theme.ApplyFont(
    resourceLabel,
    "body",
    12
  )

  box.__puiPRDPreviewResourceLabel =
    resourceLabel

  local zoomControl = ns.PreviewBox.CreateZoomControl(canvas, {
    width = 136,
    sliderWidth = 75,
    sliderHeight = 14,
    sliderOffsetX = -20,
    showLabel = true,
    fontSize = 11,
    frameLevel = canvas:GetFrameLevel() + 100,
    onValueChanged = function(_, zoom)
      box.__puiPRDPreviewZoom = zoom
      box.__puiPRDPreviewState.zoom = zoom
      PRDPreview_RefreshLayout(box)
    end,
  })
  zoomControl:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -8, 8)
  box.__puiPRDPreviewZoomControl = zoomControl

  local pause = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
  pause:SetSize(62, 24)
  pause:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", 8, 5)
  pause:SetFrameLevel(canvas:GetFrameLevel() + 100)
  Theme.WidgetSkins.UIButton(pause)
  pause:SetScript("OnClick", function()
    box.__puiPRDPreviewPaused = not box.__puiPRDPreviewPaused
    box.__puiPRDPreviewSample = nil
    box.__puiPRDPreviewState.paused = box.__puiPRDPreviewPaused
    box.__puiPRDPreviewState.sample = nil
    pause:SetText(box.__puiPRDPreviewPaused and "Play" or "Pause")
    box.__puiPRDPreviewSampleButton:SetText("Sample")
  end)
  box.__puiPRDPreviewPauseButton = pause

  Theme.ApplyFont(pause:GetFontString(), "button", 12)
  local sampleButton = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
  sampleButton:SetSize(100, 24)
  sampleButton:SetPoint("LEFT", pause, "RIGHT", 4, 0)
  sampleButton:SetFrameLevel(canvas:GetFrameLevel() + 100)
  sampleButton:SetText("Sample")
  Theme.WidgetSkins.UIButton(sampleButton)
  Theme.ApplyFont(sampleButton:GetFontString(), "button", 12)
  sampleButton:SetScript("OnClick", function()
    local sample = box.__puiPRDPreviewSample
    sample = sample == 0.5 and 1 or sample == 1 and 0 or 0.5
    box.__puiPRDPreviewSample = sample
    box.__puiPRDPreviewPaused = true
    box.__puiPRDPreviewState.sample = sample
    box.__puiPRDPreviewState.paused = true
    sampleButton:SetText("Sample: " .. tostring(sample * 100) .. "%")
    pause:SetText("Play")
  end)
  box.__puiPRDPreviewSampleButton = sampleButton

  box:HookScript("OnHide", function()
    for _, bar in pairs(box.__puiPRDPreviewBars) do
      local config = bar.__puiPreviewConfig
      if config then
        ns.PRDSecondary.UpdateResourceThresholdCue(bar.frame, config, nil)
      end
    end
  end)

  local driver = CreateFrame(
    "Frame",
    nil,
    box
  )

  driver:SetScript("OnUpdate", function(_, elapsed)
    if box.__puiPRDPreviewDirty == true then
      PRDPreview_RefreshLayout(box)
    end

    PRDPreview_UpdateAnimation(box, elapsed)
  end)

  driver:SetScript("OnEvent", function(_, event, unit)
    if unit == nil or unit == "player" then
      ns.Modules.PRD:RefreshPrimaryResourceMaximum()
      box.__puiPRDPreviewDirty = true
    end
  end)

  local function RegisterPreviewEvents()
    driver:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    driver:RegisterEvent("PLAYER_TALENT_UPDATE")
    driver:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    driver:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    driver:RegisterUnitEvent("UNIT_MAXPOWER", "player")
  end

  box:HookScript("OnShow", RegisterPreviewEvents)
  box:HookScript("OnHide", function()
    driver:UnregisterAllEvents()
  end)

  if box:IsShown() then
    RegisterPreviewEvents()
  end

  canvas:HookScript("OnSizeChanged", function()
    box.__puiPRDPreviewDirty = true
  end)
end

function PRDPreview.Build(
  addon,
  optionsFrame,
  shell
)
  local previewHost = shell.previewHost
  local box = shell.__puiPRDPreviewBox
  local previewState = shell:GetPreviewState()

  if box then
    if box:GetParent() ~= previewHost then
      box:SetParent(previewHost)
    end
  else
    box = ns.PreviewBox.Create(previewHost)
    shell.__puiPRDPreviewBox = box
  end

  PRDPreview.box = box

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
  box:SetTitle(
    "Resource Display preview"
  )
  box:SetDescription(
    previewState.allowReorder == false
      and "Sample values. Click a bar, text, or border to open its settings. Open Resource Display settings to change stack order. Pause or Sample holds a value."
      or "Sample display. Click a bar, text, or border to edit it. Use Up and Down to reorder; Pause or Sample to inspect a fixed value."
  )

  canvas:SetFrameStrata(box:GetFrameStrata())
  canvas:SetFrameLevel(boxLevel + 1)

  if canvas._puiBg then
    canvas._puiBg:SetFrameStrata(canvas:GetFrameStrata())
    canvas._puiBg:SetFrameLevel(boxLevel)
  end

  canvas:SetClipsChildren(true)
  box:Show()

  PRDPreview_EnsureContents(box)

  local previewZoom = Clamp(previewState.zoom or 1, 0.25, 2)

  box.__puiPRDPreviewAddon = addon
  box.__puiPRDPreviewState = previewState
  box.__puiPRDPreviewPaused = previewState.paused == true
  box.__puiPRDPreviewSample = previewState.sample
  box.__puiPRDPreviewPauseButton:SetText(box.__puiPRDPreviewPaused and "Play" or "Pause")
  box.__puiPRDPreviewSampleButton:SetText(previewState.sample ~= nil
    and ("Sample: " .. tostring(previewState.sample * 100) .. "%") or "Sample")
  box.__puiPRDPreviewZoom = previewZoom
  box.__puiPRDPreviewZoomControl:SetZoom(previewZoom)
  box.__puiPRDPreviewTime = 0
  box.__puiPRDPreviewDirty = true

  PRDPreview_RefreshLayout(box)
  PRDPreview_UpdateAnimation(box, 0)

  return true
end



local function PRD_UseGlobalFont(text)
  if text.useGlobalFont ~= nil then
    return text.useGlobalFont == true
  end

  local standardKey = ns.FontDropdown.STANDARD_FONT_KEY
  return not (type(text.font) == "string" and text.font ~= "" and text.font ~= standardKey)
end



do
  local RESOURCE_COLOR_VALUES = {
    DEFAULT = "Resource color (Default)",
    CLASS = "Class color",
    CUSTOM = "Custom color",
    TEXTURE = "Texture color",
  }

  local STACK_THRESHOLD_COLOR_VALUES = {
    CLASS = "Class color",
    CUSTOM = "Custom color",
  }

  local function PRD_GetResourceColorMode(config)
    if config.useCustomColor == true then
      return "CUSTOM"
    elseif config.useClassColor == true then
      return "CLASS"
    elseif config.useBlizzardPowerColor ~= false then
      return "DEFAULT"
    end
    return "TEXTURE"
  end

  local function PRD_SetResourceColorMode(config, mode)
    config.useCustomColor = mode == "CUSTOM"
    config.useClassColor = mode == "CLASS"
    config.useBlizzardPowerColor = mode == "DEFAULT"
  end



  local function PRD_NormalizeBarColorConfig(cfg, role)
    if cfg.colorMode ~= "DEFAULT" and cfg.colorMode ~= "CLASS" and cfg.colorMode ~= "CUSTOM" and cfg.colorMode ~= "TEXTURE" then
      cfg.colorMode = "DEFAULT"
    end

    cfg.useCustomColor = cfg.colorMode == "CUSTOM"
    cfg.useClassColor = cfg.colorMode == "CLASS"

    if role == "health" then
      cfg.useBlizzardHealthColor = cfg.colorMode == "DEFAULT"
    elseif role == "primary" then
      cfg.useBlizzardPowerColor = cfg.colorMode == "DEFAULT"
    end
  end

  local function PRD_NormalizeNativeTextConfig(text, defaultMode)
    text.left = text.left or {}
    text.right = text.right or {}

    if text.leftVisibility == nil then
      if text.showLeft ~= nil then
        text.leftVisibility = text.showLeft and "ALWAYS" or "HIDE"
      elseif defaultMode == "PCT" then
        text.leftVisibility = "ALWAYS"
      elseif defaultMode == "BOTH" or defaultMode == "CURP" then
        text.leftVisibility = "ALWAYS"
      else
        text.leftVisibility = "HIDE"
      end
    end

    if text.rightVisibility == nil then
      if text.showRight ~= nil then
        text.rightVisibility = text.showRight and "ALWAYS" or "HIDE"
      elseif defaultMode == "PCT" then
        text.rightVisibility = "HIDE"
      else
        text.rightVisibility = "ALWAYS"
      end
    end

    if text.leftVisibility ~= "ALWAYS" and text.leftVisibility ~= "MOUSEOVER" and text.leftVisibility ~= "HIDE" then
      text.leftVisibility = defaultMode == "PCT" and "ALWAYS" or "HIDE"
    end

    if text.rightVisibility ~= "ALWAYS" and text.rightVisibility ~= "MOUSEOVER" and text.rightVisibility ~= "HIDE" then
      text.rightVisibility = defaultMode == "PCT" and "HIDE" or "ALWAYS"
    end

    text.showLeft = nil
    text.showRight = nil

    if text.centerText == nil then
      text.centerText = true
    end

    if text.left.size == nil then text.left.size = text.size or 14 end
    if text.right.size == nil then text.right.size = text.size or 14 end

    if text.left.flags == nil then text.left.flags = text.flags or "" end
    if text.right.flags == nil then text.right.flags = text.flags or "" end

    if text.left.font == nil then text.left.font = text.font end
    if text.right.font == nil then text.right.font = text.font end

    if text.left.useGlobalFont == nil then text.left.useGlobalFont = PRD_UseGlobalFont(text) end
    if text.right.useGlobalFont == nil then text.right.useGlobalFont = PRD_UseGlobalFont(text) end
  end

  local PRIMARY_RESOURCE_KEYS = {
    "MANA",
    "RAGE",
    "FOCUS",
    "ENERGY",
    "RUNIC_POWER",
    "LUNAR_POWER",
    "MAELSTROM",
    "INSANITY",
    "FURY",
    "PAIN",
  }

  local function PRD_NormalizePrimaryResourceSettings(
    settings,
    legacyText,
    legacyAppearanceText
  )
    settings.text = settings.text or CopyValue(legacyText) or {}

    if legacyAppearanceText then
      if settings.text.size == nil then settings.text.size = legacyAppearanceText.size end
      if settings.text.font == nil then settings.text.font = legacyAppearanceText.font end
      if settings.text.flags == nil then settings.text.flags = legacyAppearanceText.flags end
      if settings.text.useGlobalFont == nil then
        settings.text.useGlobalFont = legacyAppearanceText.useGlobalFont
      end
    end

    if settings.text.size == nil then settings.text.size = 14 end
    if settings.text.flags == nil then settings.text.flags = "" end
    if settings.text.useGlobalFont == nil then settings.text.useGlobalFont = true end
    PRD_NormalizeNativeTextConfig(settings.text, "CUR")

    settings.ticks = settings.ticks or {}
    if settings.ticks.enabled == nil then settings.ticks.enabled = false end
    if settings.ticks.maxValue == nil then settings.ticks.maxValue = 0 end
    if settings.ticks.automaticMax == nil then
      settings.ticks.automaticMax = (tonumber(settings.ticks.maxValue) or 0) <= 0
    end
    if type(settings.ticks.entries) ~= "table" then settings.ticks.entries = {} end

    return settings
  end

  local function PRD_ResourceSettingsEqual(first, second)
    if type(first) ~= type(second) then return false end
    if type(first) ~= "table" then return first == second end

    for key, value in pairs(first) do
      if not PRD_ResourceSettingsEqual(value, second[key]) then return false end
    end
    for key in pairs(second) do
      if first[key] == nil then return false end
    end
    return true
  end

  local function PRD_MigratePrimaryTickBindings(primary)
    if primary.__puiTicksResourceBound == true then return end

    -- The previous migration copied profile-wide ticks to all ten resources,
    -- losing their original owner. Keep the values, but require an explicit enable.
    local first = primary.resourceSettings[PRIMARY_RESOURCE_KEYS[1]]
    local ticks = first and first.ticks
    local copiedToEveryResource = type(ticks) == "table"
      and ticks.enabled == true
      and type(ticks.entries) == "table"
      and #ticks.entries > 0

    if copiedToEveryResource then
      for index = 2, #PRIMARY_RESOURCE_KEYS do
        local settings = primary.resourceSettings[PRIMARY_RESOURCE_KEYS[index]]
        if not settings or not PRD_ResourceSettingsEqual(ticks, settings.ticks) then
          copiedToEveryResource = false
          break
        end
      end
    end

    if copiedToEveryResource then
      for index = 1, #PRIMARY_RESOURCE_KEYS do
        primary.resourceSettings[PRIMARY_RESOURCE_KEYS[index]].ticks.enabled = false
      end
    end

    primary.__puiTicksResourceBound = true
  end

  local function PRD_ValidateDB(db)
    db.appearance.style.borderSize = Clamp(db.appearance.style.borderSize, 0, 12)
    db.health.style.borderSize = Clamp(db.health.style.borderSize, 0, 12)
    db.primary.style.borderSize = Clamp(db.primary.style.borderSize, 0, 12)
    db.secondary.style.borderSize = Clamp(db.secondary.style.borderSize, 0, 12)
    db.outerBorder.size = Clamp(db.outerBorder.size, 0, 12)
  end

  local function PRD_EnsureDefaults(db)
    db.health.anchor = db.health.anchor or { point = "CENTER", x = 0, y = -180 }
    PRD_NormalizeNativeTextConfig(db.text.health, "PCT")

    if db.primary.__puiResourceSettingsMigrated ~= true then
      local legacyText = db.text.primary
      local legacyAppearanceText = db.primary.text
      db.primary.unassignedTicks = db.primary.unassignedTicks or db.primary.ticks

      for index = 1, #PRIMARY_RESOURCE_KEYS do
        local resourceKey = PRIMARY_RESOURCE_KEYS[index]
        local settings = db.primary.resourceSettings[resourceKey]
        if not settings then
          settings = {}
          db.primary.resourceSettings[resourceKey] = settings
        end

        PRD_NormalizePrimaryResourceSettings(
          settings,
          legacyText,
          legacyAppearanceText
        )
      end

      db.primary.__puiResourceSettingsMigrated = true
      db.text.primary = nil
      db.primary.text = nil
      db.primary.ticks = nil
    end

    PRD_MigratePrimaryTickBindings(db.primary)

    for _, settings in pairs(db.primary.resourceSettings) do
      PRD_NormalizePrimaryResourceSettings(settings)
    end

    db.appearance.unified = nil

    local sharedFont = db.appearance.text.font
    db.health.text.font = db.health.text.font or sharedFont
    db.text.secondary.font = db.text.secondary.font or sharedFont
  end

  local function PRD_PrepareProfileDB(db)
    PRD_EnsureDefaults(db)
    if db.secondary.__puiSpecResourcesMigrated ~= true then
      ns.PRDSecondary:NormalizeProfile(db)
    end
    db.syncCVar = nil
    PRD_NormalizeBarColorConfig(db.health, "health")
    PRD_NormalizeBarColorConfig(db.primary, "primary")
    PRD_ValidateDB(db)
  end

  local function GetPRDState()
    local M = ns.Modules.PRD
    local db = M.db.profile
    PRD_PrepareProfileDB(db)
    local primaryResourceCfg = M:GetPrimaryResourceSettings()

    return {
      M = M,
      db = db,
      size = db.size,
      outerBorder = db.outerBorder,
      healthCfg = db.health,
      primaryCfg = db.primary,
      primaryResourceCfg = primaryResourceCfg,
      healthTextCfg = db.text.health,
    }
  end


  local PRD = ns.Modules.PRD

  function PRD:EnsurePrimaryResourceSettings(resourceKey)
    local db = self.db.profile
    local settings = db.primary.resourceSettings[resourceKey]
    if not settings then
      settings = {}
      db.primary.resourceSettings[resourceKey] = settings
    end

    return PRD_NormalizePrimaryResourceSettings(settings)
  end

  function PRD:NormalizeProfile()
    local db = self.db.profile
    PRD_EnsureDefaults(db)
    PRD_NormalizeBarColorConfig(db.health, "health")
    PRD_NormalizeBarColorConfig(db.primary, "primary")
    PRD_ValidateDB(db)
    self:NormalizeDruidFormSettings()
    ns.PRDSecondary:NormalizeProfile(db)
    self:NormalizeStackOrder()
    self:InvalidateRuntimeConfig()
  end

  local function PRD_GetMainStackAppearanceTargets(s)
    local targets = {}
    local db = s.db

    if db.detachHealth ~= true then
      targets[#targets + 1] = s.healthCfg
    end

    if s.primaryCfg.detached ~= true then
      targets[#targets + 1] = s.primaryCfg
    end

    local resourceOptions = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
    for i = 1, #resourceOptions do
      local settings = ns.PRDSecondary:GetResourceSettings(db, resourceOptions[i].key)
      if settings and settings.detached ~= true then
        targets[#targets + 1] = settings
      end
    end

    if #targets == 0 then
      targets[1] = s.healthCfg
    end

    return targets
  end

  function PRD:GetStackBorderSize()
    return PRD_GetMainStackAppearanceTargets(GetPRDState())[1].style.borderSize
  end

  function PRD:SetStackBorderSize(value)
    local borderSize = Clamp(value, 0, 12)
    for _, target in ipairs(PRD_GetMainStackAppearanceTargets(GetPRDState())) do
      target.style.borderSize = borderSize
    end
    Addon:ApplyOptionsChange("PRD", { health = true, primary = true, secondaryAppearance = true, layout = true })
  end

  -- An option's refresh holds the resource display refresh flags, or a function for any other refresh.
  local function PRD_NewBuilder(settings, defaultRefresh)
    return OptionsUtil.NewBuilder({
      Get = function() return settings end,
      Changed = function(refresh)
        refresh = refresh or defaultRefresh
        if type(refresh) == "function" then
          refresh()
        else
          Addon:ApplyOptionsChange("PRD", refresh)
        end
      end,
    })
  end

  local function PRD_Reason(text)
    return { puiDisabledReason = text }
  end

  -- A group that keeps the names and order given here. width is the share of a row each option takes.
  local function PRD_BuildFixedGroup(name, order, args, width)
    local group = InlineGroup(name, order, args)
    group.arg = { puiExplicit = true }
    for _, option in pairs(args) do
      if width and option.type ~= "description" then
        option.width, option.relWidth = "relative", width
      end
    end
    return group
  end

  local function PRD_BuildFontValues()
    return OptionsUtil.BuildFontValues(false)
  end

  local function PRD_BuildOutlineValues()
    return OptionsUtil.BuildOutlineValues(true, "Use global outline", Theme.STANDARD_OUTLINE_KEY)
  end

  local function PRD_BuildFontArgs(options, barLabel)
    return {
      useGlobalFont = options:Toggle("useGlobalFont", { read = PRD_UseGlobalFont }),
      font = options:Select("font", {
        dialogControl = "LSM30_Font",
        values = PRD_BuildFontValues,
        arg = PRD_Reason("Turn off Use global font to choose a font for this " .. barLabel .. "."),
        disabled = PRD_UseGlobalFont,
        read = function(text) return OptionsUtil.ResolveFontKey(text.font, text.useGlobalFont) end,
        write = function(text, value)
          text.font = value
          text.useGlobalFont = false
        end,
      }),
      fontSize = options:Range("size", { min = 8, max = 32, default = 14 }),
      fontFlags = options:Select("flags", {
        name = "Outline", order = 60, values = PRD_BuildOutlineValues,
        read = function(text) return OptionsUtil.GetStoredOutlineValue(text.flags) end,
        write = function(text, value) text.flags = OptionsUtil.SetStoredOutlineValue(value) end,
      }),
    }
  end

  local TEXT_VISIBILITY_VALUES = {
    ALWAYS = "Always",
    MOUSEOVER = "On mouseover",
    HIDE = "Hide",
  }

  -- fontText holds the font settings, which can be another table than the text settings.
  local function PRD_AddNativeTextGroups(args, role, text, fontText, flags)
    local options = PRD_NewBuilder(text, flags)

    local function Visibility(key, name, order, example)
      return options:Select(key, {
        name = name, desc = "Example: " .. example .. ". Choose when this text is visible.",
        order = order, values = TEXT_VISIBILITY_VALUES,
      })
    end

    args.textGroup = PRD_BuildFixedGroup("Text", 40, {
      percentVisibility = Visibility("leftVisibility", "Percent visibility", 10, "60%"),
      valueVisibility = Visibility("rightVisibility", "Value visibility", 20, role == "health" and "785k" or "60"),
      centerText = options:Toggle("centerText", {
        name = "Center text",
        desc = "Centers a single visible value. When both are visible, places percent and value together around the center.",
        order = 30,
      }),
    }, 0.333)

    local fontArgs = PRD_BuildFontArgs(PRD_NewBuilder(fontText, flags), "bar")
    for _, option in pairs(fontArgs) do option.width, option.relWidth = "relative", 0.5 end
    args.textAppearance = ns.OptionsSchema.BuildTextGroup("Text appearance", 50, fontArgs)
  end

  -- bar: key, config, and
  --   IsDetached(), SetDetached(value), detachedDesc, detachFlags: how the bar leaves the shared stack
  --   heightFlags, widthFlags, snapKey: refreshes for the size
  local function PRD_BuildLayoutGroup(state, bar)
    local config, key = bar.config, bar.key
    local options = PRD_NewBuilder(config)

    local function GetWidthOwner()
      return bar.IsDetached() and config.width and config or state.size
    end

    local function Spacing(order, direction, position)
      local function GetNeighbor()
        return PRD:GetStackNeighbor(key, direction)
      end

      return {
        type = "range", order = order,
        min = 0, max = 20, step = 1, width = "relative", relWidth = 0.5,
        name = function()
          local _, name = GetNeighbor()
          return name and ("Spacing to " .. name) or ("Spacing " .. position)
        end,
        disabled = function() return bar.IsDetached() or GetNeighbor() == nil end,
        arg = PRD_Reason(function()
          return bar.IsDetached() and "Available while attached." or ("No attached bar " .. position .. ".")
        end),
        get = function()
          local neighbor = GetNeighbor()
          return neighbor and PRD:GetStackGap(key, neighbor) or 0
        end,
        set = function(_, value)
          local neighbor = GetNeighbor()
          if neighbor then PRD:SetStackGap(key, neighbor, value) end
        end,
      }
    end

    local group = PRD_BuildFixedGroup("Size and placement", 10, {
      height = options:Range("height", { name = "Height", order = 10, min = 6, max = 40, default = 15, refresh = bar.heightFlags }),
      width = options:Range("width", {
        name = function() return bar.IsDetached() and "Detached width" or "Width" end,
        desc = "Sets the shared stack width while attached, or this bar's width while detached.",
        order = 20, min = 120, max = 600,
        read = function() return GetWidthOwner().width end,
        write = function(_, value) (bar.IsDetached() and config or state.size).width = value end,
        refresh = function()
          if bar.IsDetached() then
            Addon:ApplyOptionsChange("PRD", bar.widthFlags)
            FrameUtil.RefreshSmartSnapState(bar.snapKey)
          else
            Addon:ApplyOptionsChange("PRD", { layout = true, mover = true })
            FrameUtil.RefreshSmartSnapState("PRD")
          end
        end,
      }),
      detached = options:Toggle("detached", {
        name = "Detach", desc = bar.detachedDesc, order = 30, read = bar.IsDetached, refresh = bar.detachFlags,
        write = function(_, value) bar.SetDetached(value) end,
      }),
    }, 0.333)
    group.args.spacingAbove = Spacing(40, -1, "above")
    group.args.spacingBelow = Spacing(50, 1, "below")
    return group
  end

  -- flags and borderFlags are the refreshes for the look and the border thickness.
  -- color: values, Get(config), Set(config, mode) and flags.
  local function PRD_AddBarStyleGroups(args, config, flags, borderFlags, color)
    local options = PRD_NewBuilder(config, flags)
    local style = PRD_NewBuilder(config.style, flags)

    args.bar = PRD_BuildFixedGroup("Bar", 20, {
      texture = options:Texture("texture", { dialogControl = "LSM30_Statusbar", name = "Texture", order = 10 }),
      colorMode = options:Select("colorMode", {
        name = "Color mode", order = 20, values = color.values, refresh = color.flags, read = color.Get, write = color.Set,
      }),
      customColor = options:Color("customColor", {
        name = "Custom color", order = 30, refresh = color.flags,
        arg = PRD_Reason("Choose Custom color in Color mode first."),
        disabled = function() return color.Get(config) ~= "CUSTOM" end,
        write = function(_, value)
          config.customColor = value
          color.Set(config, "CUSTOM")
        end,
      }),
      bgColor = style:Color("bgColor", { name = "Background color", order = 40 }),
    }, 0.25)
    args.border = PRD_BuildFixedGroup("Individual border", 30, {
      borderSize = style:Range("borderSize", { name = "Thickness", order = 10, min = 0, max = 12, default = 1, refresh = borderFlags }),
      borderColor = style:Color("borderColor", { name = "Color", order = 20 }),
    }, 0.5)
  end

  local function PRD_AddNativeStyleGroups(args, config, role, flags)
    PRD_AddBarStyleGroups(args, config, flags, { [role] = true, layout = true }, {
      values = {
        DEFAULT = role == "health" and "Health color" or "Power color",
        CLASS = "Class color",
        CUSTOM = "Custom color",
        TEXTURE = "Texture color",
      },
      flags = flags,
      Get = function(cfg) return cfg.colorMode end,
      Set = function(cfg, mode)
        cfg.colorMode = mode
        PRD_NormalizeBarColorConfig(cfg, role)
      end,
    })

    local bar = args.bar.args
    bar.squareTexture = PRD_NewBuilder(config, flags):Toggle("squareTexture", {
      name = "Square texture", order = 50, default = true, width = "relative",
    })
    for _, key in ipairs({ "texture", "colorMode", "customColor" }) do bar[key].relWidth = 0.333 end
    bar.bgColor.relWidth, bar.squareTexture.relWidth = 0.5, 0.5
  end

  local function PRD_BuildAppearanceCopyGroup(state, sourceKey)
    local targetKey = "ALL"
    local labels = { health = "Health", primary = "Primary power" }
    local targets = {
      health = { config = state.healthCfg, font = state.healthCfg.text },
      primary = { config = state.primaryCfg, font = state.primaryResourceCfg.text },
    }
    for _, resource in ipairs(ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)) do
      local config = ns.PRDSecondary:GetResourceSettings(state.db, resource.key)
      targets[resource.key] = { config = config, font = config.text }
      labels[resource.key] = resource.name
    end
    if ns.PRDSecondary.PlayerClassHasAlternatePower and ns.PRDSecondary.GetPlayerSpecialization() then
      local config = ns.PRDSecondary:GetResourceSettings(state.db, "ALTERNATE_MANA")
      targets.ALTERNATE_MANA = { config = config, font = config.text }
      labels.ALTERNATE_MANA = "Alternate Mana"
    end
    local targetLabels = { ALL = "All other Resource Display bars" }
    for key, label in pairs(labels) do targetLabels[key] = label end
    return PRD_BuildFixedGroup("Copy appearance", 100, {
      description = {
        type = "description",
        name = "Copy height, texture, border, background, and font. Each bar keeps its colors, text format, position, and behavior.",
        order = 0,
      },
      source = {
        type = "select", name = "Copy from", order = 1, values = labels,
        get = function() return sourceKey end,
        set = function(_, value) sourceKey = value end,
      },
      target = {
        type = "select", name = "Copy to", order = 2, values = targetLabels,
        get = function() return targetKey end,
        set = function(_, value) targetKey = value end,
      },
      copy = {
        type = "execute", name = "Copy appearance", order = 3,
        arg = PRD_Reason("Choose a different destination bar."),
        disabled = function() return sourceKey == targetKey end,
        func = function()
          local source = targets[sourceKey]
          for key, target in pairs(targets) do
            if key ~= sourceKey and (targetKey == "ALL" or key == targetKey) then
              local config = target.config
              config.height = source.config.height
              config.texture = source.config.texture
              if (key == "health" or key == "primary") and source.config.squareTexture ~= nil then
                config.squareTexture = source.config.squareTexture
              end
              local copiedStyle = CopyValue(source.config.style)
              wipe(config.style)
              for field, value in pairs(copiedStyle) do
                config.style[field] = value
              end
              for _, field in ipairs({ "font", "size", "flags", "useGlobalFont" }) do
                target.font[field] = source.font[field]
              end
            end
          end
          Addon:ApplyOptionsChange("PRD", {
            health = true, primary = true, healthText = true, primaryText = true,
            secondaryAppearance = true, secondaryText = true, layout = true,
          })
        end,
      },
    }, 0.333)
  end

  local function PRD_BuildCommonBarArgs(state, sourceKey)
    local outerBorder = PRD_NewBuilder(state.outerBorder, { outerBorder = true })
    local function IsOff(border)
      return border.enabled ~= true
    end

    return {
      outerBorderGroup = PRD_BuildFixedGroup("Shared outer border", 60, {
        enabled = outerBorder:Toggle("enabled", {
          name = "Show outer border", order = 1,
          desc = "Draws one box around all visible bars attached to the main Resource Display stack.",
        }),
        size = outerBorder:Range("size", {
          name = "Outer border size", order = 2, min = 0, max = 12, default = 1,
          arg = PRD_Reason("Enable Show outer border first."), disabled = IsOff,
        }),
        color = outerBorder:Color("color", {
          name = "Outer border color", order = 3,
          arg = PRD_Reason("Enable Show outer border first."), disabled = IsOff,
        }),
      }, 0.333),
      appearanceCopyGroup = PRD_BuildAppearanceCopyGroup(state, sourceKey),
    }
  end

  local function PRD_ArrangeSettingsSections(args)
    for _, section in ipairs(PRD_SETTINGS_SECTIONS) do
      local groups = {}
      for _, key in ipairs(section.groups) do
        local group = args[key]
        if group then
          group.inline = true
          groups[key], args[key] = group, nil
        end
      end
      if next(groups) then
        args[section.key] = {
          type = "group", name = section.name, order = section.order, args = groups,
        }
      end
    end
    for _, group in pairs(args) do
      if group.type == "group" then
        group.inline = false
      end
    end
    return args
  end

  -- config holds the buffGlow settings, and flags name the refresh they need.
  local function PRD_AddBuffPickerOptions(args, config, flags)
    local options = PRD_NewBuilder(config, flags)

    args.buffGlowEnabled = options:Toggle("buffGlowEnabled", { name = "Glow while a buff is active", order = 9 })
    args.buffGlowSpellID = options:Input("buffGlowSpellID", {
      name = "Buff spell ID",
      desc = "Enter the spell ID of a player buff. The selected spell is shown below; switching the glow off keeps your selection.",
      order = 10,
      arg = PRD_Reason("Enable Glow while a buff is active first."),
      disabled = function() return config.buffGlowEnabled ~= true end,
      validate = function(_, value)
        local spellID = tonumber(value)
        if not spellID or spellID <= 0 or spellID ~= math_floor(spellID) then
          return "Enter a whole spell ID greater than 0."
        end
        if not C_Spell.GetSpellName(spellID) then
          return "Spell not found. Check the spell ID."
        end
        return true
      end,
      read = function() return config.buffGlowSpellID or 0 end,
      write = function(_, value) config.buffGlowSpellID = math_floor(Clamp(value, 0, 99999999)) end,
    })
    args.buffGlowSpell = {
      type = "description", order = 10.5,
      name = function()
        local spellID = config.buffGlowSpellID or 0
        if spellID <= 0 then return "Enter a player buff spell ID." end
        local name = C_Spell.GetSpellName(spellID)
        if not name then return "Unknown spell ID: " .. tostring(spellID) end
        local icon = C_Spell.GetSpellTexture(spellID)
        return (icon and ("|T" .. icon .. ":20:20|t ") or "") .. name .. " (" .. tostring(spellID) .. ")"
      end,
    }
  end

  local function PRD_BuildNativeCueGroup(config)
    local flags = { buffGlow = true }
    local group = InlineGroup("Cues", 60, {})
    PRD_AddBuffPickerOptions(group.args, config, flags)
    Glow.AddOptions(group.args, "buffGlow", 11, {
      name = "Buff glow style",
      colorName = "Buff glow color",
      defaultStyle = "PROC",
      defaultColor = Glow.PROC_COLOR,
      Get = function(key) return config[key] end,
      Set = function(key, value) config[key] = value end,
      Refresh = function() Addon:ApplyOptionsChange("PRD", flags) end,
      IsHidden = function()
        return config.buffGlowEnabled ~= true or (config.buffGlowSpellID or 0) <= 0
      end,
    })
    return group
  end

  -- Also covers options that have their own disabled state, because those do not follow the group.
  local function PRD_DisableWhile(option, condition)
    local disabled = option.disabled
    if type(disabled) == "function" then
      option.disabled = function() return condition() or disabled() end
    else
      option.disabled = disabled or condition
    end
    for _, child in pairs(option.args or {}) do
      if child.disabled ~= nil or child.type == "group" then
        PRD_DisableWhile(child, condition)
      end
    end
  end

  local function PRD_BuildHealthArgs()
    local s = GetPRDState()
    local db, cfg = s.db, s.healthCfg
    local flags = { health = true }

    local args = {
      feature = PRD_BuildFixedGroup("Feature", 0, {
        display = PRD_NewBuilder(db):Select("hideHealth", {
          name = "Health display", order = 5, width = "full",
          values = { DISABLED = "Disabled", PRD = "Resource Display health bar", PLAYER = "Player health bar" },
          sorting = { "DISABLED", "PRD", "PLAYER" },
          arg = PRD_Reason("Available outside combat."),
          disabled = InCombatLockdown,
          read = function()
            if db.hideHealth == true then return "DISABLED" end
            return db.usePlayerHealth == true and "PLAYER" or "PRD"
          end,
          write = function(_, value)
            db.hideHealth = value == "DISABLED"
            local usePlayerHealth = value == "PLAYER"
            if (db.usePlayerHealth == true) ~= usePlayerHealth then
              PRD:SetUsePlayerHealth(usePlayerHealth)
            end
          end,
          refresh = { layout = true },
        }),
        playerSettingsDescription = {
          type = "description", order = 10,
          name = "Player health bar appearance, including height, texture, border, and text, is configured under Unit Frames > Player.",
        },
        playerSettings = {
          type = "execute", name = "Open Player settings", order = 15,
          func = function() Addon:OpenOptions({ "unitframes", "player" }, false, true) end,
        },
      }),
      layoutGroup = PRD_BuildLayoutGroup(s, {
        key = "health",
        config = cfg,
        IsDetached = function() return db.usePlayerHealth ~= true and db.detachHealth == true end,
        SetDetached = function(value) db.detachHealth = value end,
        detachedDesc = "Gives this bar its own mover and width.",
        detachFlags = { layout = true, mover = true },
        heightFlags = { health = true, layout = true },
        widthFlags = { layout = true },
        snapKey = "PRD_HEALTH",
      }),
      cueGroup = PRD_BuildNativeCueGroup(cfg),
    }
    PRD_AddNativeStyleGroups(args, cfg, "health", flags)
    PRD_AddNativeTextGroups(args, "health", s.healthTextCfg, cfg.text, { healthText = true })
    for key, group in pairs(PRD_BuildCommonBarArgs(s, "health")) do args[key] = group end

    local function IsAppearanceDisabled()
      return db.hideHealth == true or db.usePlayerHealth == true
    end
    for _, key in ipairs({ "bar", "border", "textGroup", "textAppearance", "appearanceCopyGroup", "cueGroup" }) do
      PRD_DisableWhile(args[key], IsAppearanceDisabled)
    end
    args.layoutGroup.args.height.disabled = IsAppearanceDisabled
    args.layoutGroup.args.detached.disabled = IsAppearanceDisabled
    args.layoutGroup.args.width.disabled = function() return db.hideHealth == true end

    local sections = PRD_ArrangeSettingsSections(args)
    sections.general.args.addon = Addon:GetChildAddonControl("PleebUI_PRD")
    return sections
  end

  local DRUID_FORM_COLOR_VALUES = {
    INHERIT = "Use Primary setting",
    DEFAULT = "Primary resource (Default)",
    CLASS = "Class color",
    CUSTOM = "Custom color",
    TEXTURE = "Texture color",
  }

  local DRUID_FORM_OPTIONS = {
    { key = "CASTER", name = "Caster" },
    { key = "MOONKIN", name = "Moonkin" },
    { key = "CAT", name = "Cat" },
    { key = "BEAR", name = "Bear" },
  }

  local function PRD_AddDruidFormGroups(args, state)
    local flags = { primary = true }

    for index, form in ipairs(DRUID_FORM_OPTIONS) do
      local config = PRD:NormalizeDruidFormPrimary(state.db.class.DRUID.forms[form.key].primary)
      local options = PRD_NewBuilder(config, flags)

      args["form" .. form.key] = PRD_BuildFixedGroup(form.name .. " color override", 71 + index, {
        description = {
          type = "description",
          name = "Overrides only this form's color. All other settings remain shared with Primary.",
          order = 1,
        },
        colorMode = options:Select("colorMode", {
          name = "Status bar color", order = 2, values = DRUID_FORM_COLOR_VALUES, default = "INHERIT",
          write = function(_, value) config.colorMode = value ~= "INHERIT" and value or nil end,
        }),
        customColor = options:Color("customColor", {
          name = "Custom color", order = 3,
          arg = PRD_Reason("Choose Custom color in Color mode first."),
          disabled = function() return config.colorMode ~= "CUSTOM" end,
          write = function(_, value)
            config.customColor = value
            config.colorMode = "CUSTOM"
          end,
        }),
        reset = {
          type = "execute",
          name = "Reset form color to Primary",
          confirm = true,
          confirmText = "Clear this form's color override and use Primary's color settings?",
          order = 10,
          func = function()
            config.colorMode = nil
            config.customColor = nil
            Addon:ApplyOptionsChange("PRD", flags)
          end,
        },
      })
    end
  end

  local function PRD_BuildPrimaryTicksGroup(tickConfig)
    local entries = tickConfig.entries
    local flags = { primaryTicks = true }
    local options = PRD_NewBuilder(tickConfig, flags)

    local function RefreshTickList()
      Addon:ApplyOptionsChange("PRD", flags)
      Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "primary" })
    end

    local function IsOff()
      return tickConfig.enabled ~= true
    end

    local function GetMaximum()
      return PRD:GetPrimaryTickMaximum(tickConfig)
    end

    local args = {
      enabled = options:Toggle("enabled", {
        name = "Enable ticks",
        desc = "Applies only to the current resource. Saved tick markers are kept when disabled.",
        order = 1,
        refresh = RefreshTickList,
        write = function(_, value)
          local primary = PRD.db.profile.primary
          if value and primary.unassignedTicks and #entries == 0 then
            for key, savedValue in pairs(primary.unassignedTicks) do
              tickConfig[key] = CopyValue(savedValue)
            end
            PRD_NormalizePrimaryResourceSettings({ ticks = tickConfig })
            entries = tickConfig.entries
            primary.unassignedTicks = nil
          end
          tickConfig.enabled = value
        end,
      }),
      automaticMax = options:Toggle("automaticMax", {
        name = "Use detected maximum",
        desc = "Uses your current resource maximum. Updates when the resource maximum is available outside combat.",
        order = 2, default = true, hidden = IsOff,
        write = function(_, value)
          tickConfig.automaticMax = value
          if value then
            PRD:RefreshPrimaryResourceMaximum()
          end
        end,
      }),
      detectedMax = {
        type = "description",
        name = function()
          local maximum = PRD:GetPrimaryResourceMaximum()
          if maximum then
            return "Detected maximum: " .. tostring(maximum)
          end
          return "Waiting for the resource maximum to become available outside combat."
        end,
        order = 3,
        hidden = function() return IsOff() or tickConfig.automaticMax == false end,
      },
      maxValue = options:Input("maxValue", {
        name = "Manual maximum", desc = "Sets the scale used for tick positions.", order = 4,
        hidden = function() return IsOff() or tickConfig.automaticMax ~= false end,
        validate = function(_, value)
          local maximum = tonumber(value)
          if maximum and maximum > 0 then
            return true
          end
          return "Enter a number greater than 0."
        end,
        write = function(_, value) tickConfig.maxValue = tonumber(value) or 0 end,
      }),
      add = {
        type = "execute",
        name = "Add tick",
        order = 5,
        hidden = IsOff,
        arg = PRD_Reason("Set a manual maximum or wait for the detected maximum outside combat."),
        disabled = function() return GetMaximum() == nil end,
        func = function()
          entries[#entries + 1] = {
            value = 0,
            width = 2,
            height = 0,
            color = { 1, 1, 1, 1 },
          }
          RefreshTickList()
        end,
      },
    }

    for index, tick in ipairs(entries) do
      local tickOptions = PRD_NewBuilder(tick, flags)

      args["tick" .. index] = InlineGroup("Tick " .. index, 10 + index, {
        value = tickOptions:Input("value", {
          name = "Value", order = 1,
          validate = function(_, value)
            local number = tonumber(value)
            local maximum = GetMaximum() or 0
            if number and number >= 0 and number <= maximum then
              return true
            end
            return "Enter a value from 0 to " .. tostring(maximum) .. "."
          end,
          read = function() return tick.value or 0 end,
          write = function(_, value) tick.value = tonumber(value) or 0 end,
        }),
        width = tickOptions:Range("width", { name = "Tick width", order = 2, min = 1, max = 50, default = 2 }),
        height = tickOptions:Range("height", {
          name = "Tick height", desc = "0 matches the bar height.", order = 3, min = 0, max = 50,
        }),
        color = tickOptions:Color("color", { name = "Tick color", order = 4 }),
        delete = {
          type = "execute",
          name = "Delete tick",
          confirm = true,
          confirmText = "Delete this tick marker?",
          order = 5,
          func = function()
            table.remove(entries, index)
            RefreshTickList()
          end,
        },
      }, IsOff)
    end

    return InlineGroup("Tick markers", 90, args)
  end

  local function PRD_BuildPrimaryArgs()
    local s = GetPRDState()
    local db, cfg = s.db, s.primaryCfg
    local text = s.primaryResourceCfg.text
    local options = PRD_NewBuilder(db)

    local args = {
      feature = PRD_BuildFixedGroup("Feature", 0, {
        enabled = options:Toggle("hidePrimary", {
          name = "Enable", order = 0, refresh = { visibility = true, layout = true },
          read = function() return db.hidePrimary ~= true end,
          write = function(_, value)
            db.hidePrimary = not value
            db.__puiHidePrimaryUserSet = true
          end,
        }),
        hideAlternateMana = PRD_NewBuilder(cfg):Toggle("hideAlternateMana", {
          name = "Show alternate Mana",
          desc = "Shows Mana when your specialization or form uses another primary power.",
          order = 10,
          hidden = not (ns.PRDSecondary.PlayerClassHasAlternatePower or ns.PRDForeverExtras.hasFormMana),
          refresh = ns.PRDForeverExtras.hasFormMana and { formManaVisibility = true }
            or { secondaryRebuild = true, secondaryText = true, layout = true },
          read = function() return cfg.hideAlternateMana ~= true end,
          write = function(_, value) cfg.hideAlternateMana = not value end,
        }),
      }, 0.5),
      layoutGroup = PRD_BuildLayoutGroup(s, {
        key = "primary",
        config = cfg,
        IsDetached = function() return cfg.detached == true end,
        SetDetached = function(value) cfg.detached = value end,
        detachedDesc = "Gives this bar its own mover and width.",
        detachFlags = { layout = true, mover = true },
        heightFlags = { primary = true, layout = true },
        widthFlags = { layout = true },
        snapKey = "PRD_PRIMARY",
      }),
      ticksGroup = PRD_BuildPrimaryTicksGroup(s.primaryResourceCfg.ticks),
      cueGroup = PRD_BuildNativeCueGroup(cfg),
    }
    PRD_AddNativeStyleGroups(args, cfg, "primary", { primary = true })
    PRD_AddNativeTextGroups(args, "primary", text, text, { primaryText = true })
    if PLAYER_CLASS == "DRUID" then
      PRD_AddDruidFormGroups(args, s)
    end
    for key, group in pairs(PRD_BuildCommonBarArgs(s, "primary")) do args[key] = group end
    return PRD_ArrangeSettingsSections(args)
  end

  local RESOURCE_ANCHOR_VALUES = {
    TOPLEFT = "Top left",
    TOP = "Top",
    TOPRIGHT = "Top right",
    LEFT = "Left",
    CENTER = "Center",
    RIGHT = "Right",
    BOTTOMLEFT = "Bottom left",
    BOTTOM = "Bottom",
    BOTTOMRIGHT = "Bottom right",
  }

  local RESOURCE_THRESHOLD_VALUES = {
    NONE = "Disabled",
    BELOW = "Below threshold",
    AT_OR_ABOVE = "At or above threshold",
  }

  local RESOURCE_COMPLETION_ANIMATION_VALUES = {
    FADE = "Fade",
    PULSE = "Pulse",
  }

  local RESOURCE_RECHARGE_DIRECTION_VALUES = {
    LTR = "Left to right",
    RTL = "Right to left",
    TTB = "Top down",
    BTT = "Bottom up",
  }

  -- Adds the options that only one resource has. Its behavior settings hold the values.
  local RESOURCE_BEHAVIOR_OPTIONS = {}

  local function PRD_AddRechargeOptions(options, args, simpleRunes)
    local update = { secondaryUpdate = true }

    args.showRechargeTime = options:Toggle("showRechargeTime", {
      name = "Show recharge time", order = 1, default = true, refresh = update, disabled = simpleRunes,
    })
    args.showReadyGlow = options:Toggle("showReadyGlow", {
      name = "Show ready glow", order = 2, default = true, refresh = update, disabled = simpleRunes,
    })
    args.completionAnimation = options:Select("completionAnimation", {
      name = "Completion animation", desc = "Changes the effect shown when a segment finishes recharging.",
      order = 3, default = "FADE", refresh = update, values = RESOURCE_COMPLETION_ANIMATION_VALUES,
      arg = PRD_Reason("Enable Show ready glow first."),
      disabled = simpleRunes and function(behavior)
        return simpleRunes(behavior) or behavior.showReadyGlow == false
      end,
    })
    args.rechargeDirection = options:Select("rechargeDirection", {
      name = "Recharge direction", order = 5, default = "LTR", refresh = update,
      values = RESOURCE_RECHARGE_DIRECTION_VALUES, disabled = simpleRunes,
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.ESSENCE(options, args)
    PRD_AddRechargeOptions(options, args)
    args.darkenPartial = options:Toggle("darkenPartial", {
      name = "Darken recharging Essence", order = 6, refresh = { secondaryUpdate = true },
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.RUNES(options, args)
    local update = { secondaryUpdate = true }
    local function IsSimple(behavior)
      return behavior.simpleRunes == true
    end

    PRD_AddRechargeOptions(options, args, IsSimple)
    args.simpleRunes = options:Toggle("simpleRunes", {
      name = "Simple runes", order = 0,
      desc = "Shows the ready rune count in the center, without recharge fill, timers or ready effects.",
    })
    args.showQueuedRuneTime = options:Toggle("showQueuedRuneTime", {
      name = "Show queued rune timers",
      desc = "Also show the estimated time until ready for runes waiting to recharge. When disabled, timers appear only on runes actively recharging.",
      order = 1.5, refresh = update,
      arg = PRD_Reason("Enable Show recharge time first."),
      disabled = function(behavior) return IsSimple(behavior) or behavior.showRechargeTime == false end,
    })
    args.customRechargeColor = options:Toggle("customRechargeColor", {
      name = "Custom recharge color", order = 6, refresh = update, disabled = IsSimple,
    })
    args.rechargeColor = options:Color("rechargeColor", {
      name = "Recharge color", order = 7, refresh = update,
      disabled = function(behavior) return IsSimple(behavior) or behavior.customRechargeColor ~= true end,
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.STAGGER(options, args)
    local update = { secondaryUpdate = true }

    -- Saved as whole percentages.
    local function Percent(key, option, write)
      option.step, option.isPercent, option.refresh = 0.01, true, update
      option.read = function(behavior) return behavior[key] / 100 end
      option.write = function(behavior, value)
        value = math_floor(value * 100 + 0.5)
        behavior[key] = value
        if write then write(behavior, value) end
      end
      return options:Range(key, option)
    end

    args.useSeverityColors = options:Toggle("useSeverityColors", {
      name = "Use severity colors", desc = "Colors Stagger green, yellow, or red based on the thresholds below.",
      order = 1, default = true, refresh = update,
    })
    args.showSeverityLabel = options:Toggle("showSeverityLabel", {
      name = "Show severity label", desc = "Adds LOW, MED, or HIGH to the Stagger text.", order = 2, refresh = update,
    })
    args.yellowThreshold = Percent("yellowThreshold", { name = "Yellow threshold", order = 3, min = 0, max = 0.99 },
      function(behavior, value) behavior.redThreshold = math_max(behavior.redThreshold, value) end)
    args.redThreshold = Percent("redThreshold", { name = "Red threshold", order = 4, min = 0.01, max = 1 },
      function(behavior, value) behavior.yellowThreshold = math_min(behavior.yellowThreshold, value) end)
    args.fillCeiling = Percent("fillCeiling", {
      name = "Fill ceiling", order = 5, min = 0.01, max = 5,
      desc = "Stagger fills the bar at this percentage of maximum health. Severity colors still use the actual health percentage.",
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.COMBO_POINTS(options, args, settings)
    if PLAYER_CLASS ~= "ROGUE" or ns.Client.IsForever then return end

    args.colorChargedPoints = options:Toggle("colorChargedPoints", {
      name = "Color charged combo points", order = 1,
      desc = "Highlights charged points in the segmented display, including points that are not filled yet.",
      disabled = function() return settings.perSegment ~= true end,
    })
    args.chargedColor = options:Color("chargedColor", {
      name = "Charged point color", order = 2,
      disabled = function(behavior) return settings.perSegment ~= true or behavior.colorChargedPoints ~= true end,
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.SOUL_SHARDS(options, args, settings)
    args.darkenPartial = options:Toggle("darkenPartial", {
      name = "Darken partial shards", order = 1,
      desc = "Dims incomplete Soul Shards in the segmented display for Destruction.",
      disabled = function() return settings.perSegment ~= true end,
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.MAELSTROM_WEAPON(options, args)
    args.fiveBarStyle = options:Toggle("fiveBarStyle", {
      name = "Five-bar display", order = 1,
      desc = "Stacks 1 to 5 fill five segments. Stacks 6 to 10 recolor them from left to right.",
    })
    args.overflowColor = options:Color("overflowColor", {
      name = "Overflow color", order = 2, disabled = function(behavior) return behavior.fiveBarStyle ~= true end,
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.IRONFUR(options, args)
    args.fillMode = options:Select("fillMode", {
      name = "Bar fill", order = 1, values = { DURATION = "Remaining duration", STACKS = "Stack count" },
    })
    args.stackCeiling = options:Range("stackCeiling", {
      name = "Stack ceiling", order = 2, min = 1, max = 50, refresh = { secondaryRebuild = true },
      desc = "The stack count that fills the bar in Stack count mode.",
      disabled = function(behavior) return behavior.fillMode ~= "STACKS" end,
    })
  end

  function RESOURCE_BEHAVIOR_OPTIONS.VOID_VOLLEY(options, args)
    local rebuild = { secondaryRebuild = true }

    local function IsTimerOff(behavior)
      return not behavior.showTimer
    end

    local function IsCountdownOff(behavior)
      return not (behavior.showTimer and behavior.showTimerText)
    end

    args.autoMaximum = options:Toggle("autoMaximum", {
      name = "Set maximum from talents", desc = "Matches the number of segments to your talents.", order = 1, refresh = rebuild,
    })
    args.stackCeiling = options:Range("stackCeiling", {
      name = "Maximum charges", desc = "The number of Void Volley charges that fills the bar.",
      order = 2, min = 1, max = 10, refresh = rebuild,
      arg = PRD_Reason("Turn off Set maximum from talents first."),
      disabled = function(behavior) return behavior.autoMaximum end,
    })
    args.showTimer = options:Toggle("showTimer", {
      name = "Show Voidform timer", desc = "Adds a separate bar with the remaining Voidform time.", order = 3,
    })
    args.timerPosition = options:Select("timerPosition", {
      name = "Timer position", order = 4, disabled = IsTimerOff,
      values = { ABOVE = "Above the charges", BELOW = "Below the charges" },
    })
    args.timerHeight = options:Range("timerHeight", { name = "Timer height", order = 5, min = 1, max = 20, disabled = IsTimerOff })
    args.timerColor = options:Color("timerColor", { name = "Timer color", order = 6, disabled = IsTimerOff })
    args.timerBorderSize = options:Range("timerBorderSize", {
      name = "Timer border thickness", order = 7, min = 0, max = 12, disabled = IsTimerOff,
    })
    args.timerBorderColor = options:Color("timerBorderColor", { name = "Timer border color", order = 8, disabled = IsTimerOff })
    args.showTimerText = options:Toggle("showTimerText", {
      name = "Show countdown", desc = "Shows the seconds left of Voidform on the timer.", order = 9, disabled = IsTimerOff,
    })
    args.timerTextSize = options:Range("timerTextSize", {
      name = "Countdown size", order = 10, min = 6, max = 32, disabled = IsCountdownOff,
    })
    args.timerTextPosition = options:Select("timerTextPosition", {
      name = "Countdown position", order = 11, disabled = IsCountdownOff,
      values = { LEFT = "Left", CENTER = "Center", RIGHT = "Right" },
    })
  end

  local function PRD_BuildResourceBehaviorGroup(settings, resourceKey)
    local AddOptions = RESOURCE_BEHAVIOR_OPTIONS[resourceKey]
    local args = {}
    if AddOptions then
      AddOptions(PRD_NewBuilder(settings.behavior, { secondaryAppearance = true }), args, settings)
    end
    return next(args) and InlineGroup("Resource behaviour", 50, args) or nil
  end

  local function PRD_BuildStackColorGroup(settings, resource, definition)
    local maximum = math_max(50, definition.max or 0)
    local thresholds = AuraWidget.EnsureStackColorThresholds(settings)
    local unit = resource.key == "IGNORE_PAIN" and "percent" or "stack"
    local label = resource.key == "IGNORE_PAIN" and "Percent" or "Stack"
    local flags = { secondaryAppearance = true }

    local function RefreshList()
      Addon:ApplyOptionsChange("PRD", flags)
      Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "resources", resource.key })
    end

    local function IsOff(threshold)
      return threshold.enabled ~= true
    end

    local args = {
      add = {
        type = "execute",
        name = "Add " .. unit .. " color shift",
        order = #thresholds + 1,
        arg = PRD_Reason("The limit is 30 color shifts. Delete a shift to add another."),
        disabled = #thresholds >= 30,
        func = function()
          if AuraWidget.AddStackColorThreshold(settings, maximum) then
            RefreshList()
          end
        end,
      },
    }

    for index, threshold in ipairs(thresholds) do
      local options = PRD_NewBuilder(threshold, flags)

      args["shift" .. index] = InlineGroup(label .. " color shift " .. index, index, {
        enabled = options:Toggle("enabled", { name = "Enable", order = 1 }),
        value = options:Input("value", {
          name = "Start at " .. unit, order = 2, refresh = RefreshList,
          arg = PRD_Reason("Enable this color shift first."),
          disabled = IsOff,
          validate = function(_, value)
            local stack = tonumber(value)
            if stack and stack >= 1 and stack <= maximum and stack == math_floor(stack) then
              return true
            end
            return "Enter a whole stack value from 1 to " .. maximum .. "."
          end,
          write = function(_, value)
            threshold.value = tonumber(value)
            AuraWidget.EnsureStackColorThresholds(settings)
          end,
        }),
        colorMode = options:Select("colorMode", {
          name = "Color", order = 3, values = STACK_THRESHOLD_COLOR_VALUES,
          arg = PRD_Reason("Enable this color shift first."),
          disabled = IsOff,
        }),
        customColor = options:Color("color", {
          name = "Custom color", order = 4,
          arg = PRD_Reason(function()
            return IsOff(threshold) and "Enable this color shift first." or "Choose Custom color first."
          end),
          disabled = function() return IsOff(threshold) or threshold.colorMode ~= "CUSTOM" end,
          write = function(_, value)
            threshold.color = value
            threshold.colorMode = "CUSTOM"
          end,
        }),
        delete = {
          type = "execute",
          name = "Delete color shift",
          confirm = true,
          confirmText = "Delete this color shift?",
          order = 5,
          func = function()
            if AuraWidget.RemoveStackColorThreshold(settings, index) then
              RefreshList()
            end
          end,
        },
      })
    end

    return InlineGroup(label .. " color shifts", 45, args)
  end

  local function PRD_BuildResourceTextGroup(text, resource, simpleOnly)
    local options = PRD_NewBuilder(text, { secondaryText = true })
    local isTrackedEffect = resource.category == "TRACKED_EFFECT"
    local values
    if resource.key == "IGNORE_PAIN" then
      values = { PCT = "Percent of cap (60%)", HIDE = "Hide" }
    else
      values = { CUR = "Current (3)", BOTH = "Current / Maximum (3 / 5)", HIDE = "Hide" }
      if not isTrackedEffect then
        values.CURP, values.PCT = "Current / Percent (3 / 60%)", "Percent (60%)"
      end
    end

    local args = PRD_BuildFontArgs(options, "resource")
    for _, option in pairs(args) do option.width, option.relWidth = "relative", 0.333 end
    args.textMode = options:Select("mode", {
      name = "Format", order = 10, width = "relative", relWidth = 0.5, values = values, disabled = simpleOnly,
      read = function() return values[text.mode] and text.mode or isTrackedEffect and resource.key ~= "IGNORE_PAIN" and "CUR" or text.mode end,
      write = function(_, value)
        text.mode = value
        text.showNumber = value ~= "HIDE"
      end,
    })

    local group = ns.OptionsSchema.BuildTextGroup(simpleOnly and "Rune text" or "Text", 40, args)
    args.useGlobalFont.order, args.useGlobalFont.relWidth = 20, 0.5
    args.font.order, args.fontSize.order, args.fontFlags.order = 30, 40, 50
    return group
  end

  local function PRD_BuildResourceDisplayGroup(settings, resource, definition)
    local options = PRD_NewBuilder(settings, { secondaryAppearance = true })
    local behavior = settings.behavior
    local isTrackedEffect = resource.category == "TRACKED_EFFECT"
    local isRunes, isStagger = resource.key == "RUNES", resource.key == "STAGGER"
    local args = {}

    if definition.adapter == "POWER" and definition.forceContinuous ~= true then
      args.segmentedMode = options:Toggle("perSegment", {
        name = "Use segmented mode", order = 1, refresh = { secondaryRebuild = true, secondaryText = true, layout = true },
      })
    end

    if ns.PRDSecondary:GetApplicationCountdownMax(resource.key) then
      args.showApplicationsRemaining = options:Toggle("showApplicationsRemaining", {
        name = "Show casts remaining", desc = "Shows 3, 2, 1, then 0 while Shining Light is ready.", order = 1.5,
      })
    end

    if not isRunes and not isStagger then
      local reason = PRD_Reason("Enable Show tick separators first.")
      local function IsOff()
        return settings.showDividers == false
      end
      local function IsDurationFill()
        return behavior.fillMode == "DURATION"
      end

      args.showDividers = options:Toggle("showDividers", {
        name = "Show tick separators", desc = "Draws separators for each possible stack or resource point.",
        order = 2, default = true, disabled = resource.key == "IRONFUR" and IsDurationFill or nil,
      })
      args.dividerSize = options:Range("dividerSize", {
        name = "Tick thickness", order = 3, min = 1, max = 6, default = 1, arg = reason, disabled = IsOff,
      })
      args.dividerColor = options:Color("dividerColor", { name = "Tick color", order = 4, arg = reason, disabled = IsOff })

      if isTrackedEffect then
        args.stackTickValues = options:Input("stackTickValues", {
          name = resource.key == "IGNORE_PAIN" and "Percent ticks" or "Stack ticks",
          desc = "Use All for every stack, or enter specific stack values separated by commas.",
          order = 2.5,
          arg = reason,
          disabled = resource.key == "IRONFUR" and IsDurationFill
            or resource.key == "MAELSTROM_WEAPON" and function() return behavior.fiveBarStyle == true end
            or IsOff,
          read = function() return settings.stackTickValues or "ALL" end,
          write = function(_, value) settings.stackTickValues = value ~= "" and value or "ALL" end,
        })
      end
    end

    if not isTrackedEffect and not isStagger then
      args.inactiveAlpha = options:Range("inactiveAlpha", {
        name = "Inactive segment opacity", order = 5, min = 0, max = 1, step = 0.05, isPercent = true, default = 0.15,
        hidden = function()
          return not (settings.perSegment == true or isRunes
            or resource.key == "ESSENCE" and behavior.completionAnimation == "PULSE")
        end,
      })
    end

    if definition.auraSpellIDs then
      args.showSpellIcon = options:Toggle("showSpellIcon", { name = "Show spell icon", order = 6, refresh = { secondaryLayout = true } })
      args.iconGap = options:Range("iconGap", {
        name = "Spacing between icon and bar", order = 7, min = 0, max = 20, default = 2, refresh = { secondaryLayout = true },
        arg = PRD_Reason("Enable Show spell icon first."),
        disabled = function() return settings.showSpellIcon ~= true end,
      })
    end

    if definition.cooldownCountSpellIDs then
      args.showIconCount = {
        type = "toggle", name = "Show count on spell icons", order = 8,
        get = function() return ns.ResourceCounts:GetEnabled(resource.key) end,
        set = function(_, value) ns.ResourceCounts:SetEnabled(resource.key, value) end,
      }
    end

    return next(args) and InlineGroup("Display", 40, args) or nil
  end

  local function PRD_AddThresholdCues(args, cues)
    local flags = { secondaryUpdate = true }
    local options = PRD_NewBuilder(cues, flags)
    local glowReason = "Choose a Threshold glow mode first."

    local function IsGlowOff()
      return cues.glowMode == "NONE"
    end

    args.desaturateMode = options:Select("desaturateMode", {
      name = "Grayscale", desc = "Turns the resource bar gray when its value meets the selected threshold.",
      order = 2, default = "NONE", values = RESOURCE_THRESHOLD_VALUES,
    })
    args.desaturateThreshold = options:Range("desaturateThreshold", {
      name = "Grayscale threshold", order = 3, min = 0, max = 50,
      arg = PRD_Reason("Choose a Grayscale threshold mode first."),
      disabled = function() return cues.desaturateMode == "NONE" end,
    })
    args.glowMode = options:Select("glowMode", {
      name = "Threshold glow", order = 4, default = "NONE", values = RESOURCE_THRESHOLD_VALUES,
    })
    args.glowThreshold = options:Range("glowThreshold", {
      name = "Glow threshold", order = 5, min = 0, max = 50, arg = PRD_Reason(glowReason), disabled = IsGlowOff,
    })
    args.glowType = options:Select("glowType", {
      name = "Threshold glow style", order = 6, values = Glow.GetStyleValues(), arg = PRD_Reason(glowReason), disabled = IsGlowOff,
      read = function() return Glow.ResolveStyle(cues.glowType, cues.glowDesign) end,
      write = function(_, value) cues.glowType, cues.glowDesign = Glow.StoreStyle(value, cues.glowDesign) end,
    })
    args.glowColor = options:Color("glowColor", {
      name = "Threshold glow color", order = 7,
      arg = PRD_Reason(function()
        return IsGlowOff() and glowReason or "Turn off Use Blizzard's glow color first."
      end),
      disabled = function() return IsGlowOff() or Glow.UsesBlizzardColor(cues.glowType, cues.glowDesign) end,
    })
    Glow.AddDesignOptions(args, "glow", 7.1, {
      GetStyle = function() return IsGlowOff() and "NONE" or cues.glowType end,
      GetDesign = function() return cues.glowDesign end,
      SetDesign = function(design) options:SetValue("glowDesign", design) end,
      GetColor = function() return cues.glowColor end,
      SetColor = function(color) options:SetValue("glowColor", color) end,
    })
  end

  local function PRD_AddResourceBuffCues(args, cues, isAuraStack)
    local flags = { secondaryCues = true }
    local options = PRD_NewBuilder(cues, flags)

    local function IsOff()
      return cues.buffGlowEnabled ~= true or cues.buffGlowSpellID <= 0
    end

    local function GetReason()
      if cues.buffGlowEnabled ~= true then return "Enable Glow while a buff is active first." end
      return IsOff() and "Enter a buff spell ID first." or "Turn off Use Blizzard's glow color first."
    end

    PRD_AddBuffPickerOptions(args, cues, flags)
    args.buffGlowStyle = options:Select("buffGlowStyle", {
      name = "Buff glow style", order = 10.7, values = Glow.GetStyleValues(), arg = PRD_Reason(GetReason), disabled = IsOff,
    })
    args.buffGlowColor = options:Color("buffGlowColor", {
      name = "Buff glow color", order = 11, arg = PRD_Reason(GetReason),
      disabled = function() return IsOff() or Glow.UsesBlizzardColor(cues.buffGlowStyle, cues.buffGlowDesign) end,
    })
    Glow.AddDesignOptions(args, "buffGlow", 11.1, {
      GetStyle = function() return IsOff() and "NONE" or cues.buffGlowStyle end,
      GetDesign = function() return cues.buffGlowDesign end,
      SetDesign = function(design) options:SetValue("buffGlowDesign", design) end,
      GetColor = function() return cues.buffGlowColor end,
      SetColor = function(color) options:SetValue("buffGlowColor", color) end,
    })
    if isAuraStack then
      Glow.AddOptions(args, "refreshGlow", 12, {
        name = "Refresh window glow",
        desc = "Glow when the buff can be refreshed without losing time. Not every buff has a refresh window.",
        colorName = "Refresh glow color",
        defaultStyle = "NONE",
        defaultColor = Glow.REFRESH_COLOR,
        Get = function(key) return cues[key] end,
        Set = function(key, value) cues[key] = value end,
        Refresh = function() Addon:ApplyOptionsChange("PRD", flags) end,
        IsHidden = function() return false end,
      })
    end
  end

  local function PRD_BuildResourceLayoutArgs(state, resource)
    local definition = ns.PRDSecondary:GetResourceDefinition(resource.key)
    local settings = ns.PRDSecondary:GetResourceSettings(state.db, resource.key, PLAYER_CLASS, resource.specID)
    local behavior = settings.behavior
    local isTrackedEffect = resource.category == "TRACKED_EFFECT"
    local layoutFlags = { secondaryLayout = true }
    local appearanceFlags = { secondaryAppearance = true }

    local args = {
      feature = PRD_BuildFixedGroup("Visibility", 0, {
        enabled = {
          type = "toggle", name = "Enable", order = 1,
          get = function() return settings.enabled ~= false end,
          set = function(_, value) PRD:SetSecondaryResourceEnabled(resource.key, value, resource.specID) end,
        },
        visibility = PRD_NewBuilder(settings, { secondaryVisibility = true }):Select("visibilityMode", {
          name = "Show bar", order = 2,
          desc = definition.activeOverride and "While " .. resource.name
            .. " is up hides the bar without the buff. With the Voidform timer on, the bar also stays for all of Voidform." or nil,
          values = {
            ALWAYS = "Always", COMBAT = "In combat", TARGET = "With a target", COMBAT_OR_TARGET = "In combat or with a target",
            ACTIVE = definition.activeOverride and "While " .. resource.name .. " is up" or nil,
          },
        }),
      }, 0.5),
      behaviorGroup = PRD_BuildResourceBehaviorGroup(settings, resource.key),
      layout = PRD_BuildLayoutGroup(state, {
        key = resource.key,
        config = settings,
        IsDetached = function() return settings.detached == true end,
        SetDetached = function(value) settings.detached = value end,
        detachedDesc = "Gives this resource its own position and width.",
        detachFlags = layoutFlags,
        heightFlags = layoutFlags,
        widthFlags = layoutFlags,
        snapKey = "PRD_SECONDARY_" .. resource.specID .. "_" .. resource.key,
      }),
      display = PRD_BuildResourceDisplayGroup(settings, resource, definition),
      cueGroup = InlineGroup("Cues", 60, {}),
    }

    local anchor = PRD_NewBuilder(settings.anchor, layoutFlags)
    local function AnchorOption(optionType, key, option)
      option.width, option.relWidth = "relative", 0.333
      option.arg = PRD_Reason("Available when detached.")
      option.disabled = function() return settings.detached ~= true end
      args.layout.args[key] = anchor[optionType](anchor, key, option)
    end
    AnchorOption("Select", "point", { name = "Anchor point", order = 4, default = "CENTER", values = RESOURCE_ANCHOR_VALUES })
    AnchorOption("Range", "x", { name = "X position", order = 5, min = -2000, max = 2000, default = 0 })
    AnchorOption("Range", "y", { name = "Y position", order = 6, min = -2000, max = 2000, default = 0 })

    PRD_AddBarStyleGroups(args, settings, appearanceFlags, appearanceFlags, {
      values = RESOURCE_COLOR_VALUES,
      flags = isTrackedEffect and appearanceFlags or { secondaryUpdate = true },
      Get = PRD_GetResourceColorMode,
      Set = PRD_SetResourceColorMode,
    })

    if isTrackedEffect and ns.PRDSecondary:ResourceSupportsStackColorShifts(resource.key) then
      args.stackColorsGroup = PRD_BuildStackColorGroup(settings, resource, definition)
      if resource.key == "IRONFUR" then
        args.stackColorsGroup.disabled = function() return behavior.fillMode == "DURATION" end
      elseif resource.key == "MAELSTROM_WEAPON" then
        args.stackColorsGroup.disabled = function() return behavior.fiveBarStyle == true end
      end
    end

    -- Spell counts have no text settings. Runes only show text in the simple style.
    if definition.adapter ~= "SPELL_COUNT" then
      args.textGroup = PRD_BuildResourceTextGroup(settings.text, resource,
        resource.key == "RUNES" and function() return behavior.simpleRunes ~= true end or nil)
    end

    if ns.PRDSecondary:ResourceSupportsNumericCues(resource.key) then
      PRD_AddThresholdCues(args.cueGroup.args, settings.cues)
    end
    PRD_AddResourceBuffCues(args.cueGroup.args, settings.cues, definition.adapter == "AURA_STACKS")

    for key, group in pairs(PRD_BuildCommonBarArgs(state, resource.key)) do args[key] = group end
    return PRD_ArrangeSettingsSections(args)
  end

  local function PRD_BuildSpecResourceArgs(activeResource, buildAll)
    local state = GetPRDState()
    local resourceArgs = {}
    local resources = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
    for index, resource in ipairs(resources) do
      resourceArgs[resource.key] = {
        type = "group", name = resource.name, order = index,
        desc = resource.category == "TRACKED_EFFECT" and "Tracked effect" or "Class resource",
        childGroups = "tab",
        args = (buildAll or activeResource == resource.key or not activeResource and index == 1)
          and PRD_BuildResourceLayoutArgs(state, resource) or {},
      }
    end
    if #resources == 0 then
      resourceArgs.unavailable = {
        type = "description", order = 1,
        name = "There are no class resources or tracked effects for this specialization.",
      }
    end
    return resourceArgs
  end

  local function PRD_GetOptionsCacheKey(path)
    local specID = tostring(ns.PRDSecondary.GetPlayerSpecialization() or 0)
    if not path or path[1] ~= "PRD" then
      return specID .. "\031all"
    end
    local activeTab = path[2] or "health"
    local resourceKey = ""
    if activeTab == "resources" then
      local resources = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
      resourceKey = path[3] or resources[1] and resources[1].key or ""
    end
    return table.concat({
      specID, activeTab, resourceKey,
    }, "\031")
  end

  local function PRD_BuildSwingTimerArgs()
    local options = OptionsUtil.NewBuilder({
      Get = function() return PRD.db.profile.swingTimer end,
      Changed = function(_, _, key)
        Addon:ApplyOptionsChange("PRD", { layout = true, mover = key == "detached" })
      end,
    })

    local function IsCountdownOff(config)
      return not config.showCountdown
    end

    return {
      enabled = {
        type = "toggle", name = "Show swing timer", order = 1, width = "full",
        desc = "Shows melee swings, Auto Shot, and wand attacks.",
        get = function() return PRD.db.profile.showSwingTimer == true end,
        set = function(_, value)
          PRD.db.profile.showSwingTimer = value
          Addon:ApplyOptionsChange("PRD", { layout = true, mover = true })
        end,
      },
      height = options:Range("height", { name = "Bar height", order = 2, min = 4, max = 40 }),
      detached = options:Toggle("detached", {
        name = "Detach swing timer", desc = "Gives the swing timer its own mover and width.", order = 3,
      }),
      width = options:Range("width", {
        name = "Detached width", order = 4, min = 120, max = 600, disabled = function(config) return not config.detached end,
      }),
      texture = options:Texture("texture", { dialogControl = "LSM30_Statusbar", name = "Texture", order = 5 }),
      mainHandColor = options:Color("mainHandColor", { name = "Main hand color", order = 6 }),
      offHandColor = options:Color("offHandColor", { name = "Off hand color", order = 7 }),
      rangedColor = options:Color("rangedColor", { name = "Ranged color", order = 8 }),
      borderSize = options:Range("borderSize", { name = "Border size", order = 9, min = 0, max = 12 }),
      borderColor = options:Color("borderColor", { name = "Border color", order = 10 }),
      showCountdown = options:Toggle("showCountdown", { name = "Show countdown", order = 11 }),
      font = options:Font("font", { name = "Countdown font", order = 12, disabled = IsCountdownOff }),
      fontSize = options:Range("fontSize", {
        name = "Countdown font size", order = 13, min = 6, max = 32, disabled = IsCountdownOff,
      }),
      showWindup = options:Toggle("showWindup", {
        name = "Show ranged wind-up zone", desc = "Marks when to stop moving for Auto Shot or wand Shoot.", order = 14,
      }),
      windupLead = options:Range("windupLead", {
        name = "Wind-up lead time (sec)", order = 15, min = 0.1, max = 1, step = 0.05,
        disabled = function(config) return not config.showWindup end,
      }),
      highlightQueuedAttack = ns.PRDSwingTimer.hasQueuedAttack
        and options:Toggle("highlightQueuedAttack", { name = "Highlight queued melee attacks", order = 16 }) or nil,
    }
  end

  local function PRDRootProvider()
    local provider = {}

    function provider:GetOptions()
      local activePath = ns._PUIActiveOptionsPath
      local activeTab = type(activePath) == "table" and activePath[1] == "PRD"
        and (activePath[2] or "health") or nil
      local buildAll = activeTab == nil
      local options = {
        type = "group",
        name = "Resource Display",
        childGroups = "tab",
        args = {
          health = {
            type = "group",
            name = "Health",
            order = 1,
            childGroups = "tree",
            args = (buildAll or activeTab == "health") and PRD_BuildHealthArgs() or {},
          },
          primary = {
            type = "group",
            name = "Primary power",
            order = 2,
            childGroups = "tree",
            args = (buildAll or activeTab == "primary") and PRD_BuildPrimaryArgs() or {},
          },
          resources = {
            type = "group",
            name = select(2, ns.PRDSecondary.GetPlayerSpecialization()) or PLAYER_CLASS_NAME,
            order = 3,
            childGroups = "tree",
            args = (buildAll or activeTab == "resources")
              and PRD_BuildSpecResourceArgs(activeTab and activePath[3], buildAll) or {},
          },
        },
      }

      if ns.PRDForeverExtras.hasTotems then
        options.args.totems = {
          type = "group", name = "Totems", order = 5,
          args = (buildAll or activeTab == "totems") and {
            enabled = {
              type = "toggle", name = "Show active totems", order = 1,
              desc = "Shows your elemental totems and their remaining time.",
              get = function() return PRD.db.profile.showTotems == true end,
              set = function(_, value)
                PRD.db.profile.showTotems = value
                Addon:ApplyOptionsChange("PRD", { layout = true })
              end,
            },
          } or {},
        }
      end

      if ns.PRDSwingTimer.available then
        options.args.swingTimer = {
          type = "group",
          name = "Swing Timer",
          order = 4,
          args = (buildAll or activeTab == "swingTimer") and PRD_BuildSwingTimerArgs() or {},
        }
      end

      return options
    end

    return provider
  end

  ns.PRDPreview.Build = P:Def("Preview.Build", ns.PRDPreview.Build)
  Addon:RegisterOptionsSection("PRD", function()
    return PRDRootProvider()
  end, 40, "Resource Display", nil, {
    navDescription = "Health, power, class resources, and text.",
    pageTitle = "Resource Display",
    pageDescription = "Configure health, primary power, class resources, and tracked effects.",
    pageHelp = "Tune the layout first, then refine resource behavior and text.",
    page = {
      previewWidth = 360,
      previewHeight = 280,
      previewAlwaysShown = true,
      buildPreview = ns.PRDPreview.Build,
    },
  })
  ns.Registry.Options.PRD.dynamicOptions = true
  ns.Registry.Options.PRD.optionsCacheKey = PRD_GetOptionsCacheKey
end

  ns.Modules.PRD.EnsurePrimaryResourceSettings = P:Def(
    "EnsurePrimaryResourceSettings",
    ns.Modules.PRD.EnsurePrimaryResourceSettings
  )
  ns.Modules.PRD.NormalizeProfile = P:Def(
    "NormalizeProfile",
    ns.Modules.PRD.NormalizeProfile
  )
  ns.PRDPreview.MarkDirty = P:Def("Preview.MarkDirty", ns.PRDPreview.MarkDirty)
