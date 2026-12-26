local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon

local OptionsUtil = ns.OptionsUtil
local Presentation = ns.Presentation
local Theme = ns.Theme
local FrameUtil = ns.FrameUtil
local AuraWidget = ns.PRDAuraWidget
local Glow = ns.Glow
local LSM = ns.LSM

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

local PRD_PREVIEW_STATUSBAR_FALLBACK = Theme.GetBarTexture()
local PRD_PREVIEW_DETACHED_GAP = 12
local PRD_PREVIEW_SEGMENT_GAP = 0

local function PRDPreview_Clamp(value, minimum, maximum)
  value = tonumber(value) or minimum
  if value < minimum then
    return minimum
  elseif value > maximum then
    return maximum
  end
  return value
end

local function PRDPreview_CopyColor(color, r, g, b, a)
  color = color or {}
  return {
    tonumber(color[1] or color.r) or r,
    tonumber(color[2] or color.g) or g,
    tonumber(color[3] or color.b) or b,
    tonumber(color[4] or color.a) or a,
  }
end

local function PRDPreview_FetchStatusbar(key)
  return LSM:Fetch("statusbar", key or "Pleebar", true) or PRD_PREVIEW_STATUSBAR_FALLBACK
end

local function PRDPreview_SetTexture(statusBar, textureKey)
  statusBar:SetStatusBarTexture(PRDPreview_FetchStatusbar(textureKey))

  local texture = statusBar:GetStatusBarTexture()
  if texture then
    texture:SetHorizTile(false)
    texture:SetVertTile(false)
    texture:SetTexCoord(0, 1, 0, 1)
  end
end

local function PRDPreview_ResolveClassColor()
  local color = RAID_CLASS_COLORS[PLAYER_CLASS]
  return color.r, color.g, color.b, color.a or 1
end

local function PRDPreview_ResolveNativeColor(role, config)
  config = config or {}

  local mode = config.colorMode or "DEFAULT"

  if mode == "CUSTOM" then
    local color = config.customColor or { 1, 1, 1, 1 }
    return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
  elseif mode == "CLASS" then
    return PRDPreview_ResolveClassColor()
  elseif mode == "TEXTURE" then
    return 1, 1, 1, 1
  end

  local PRD = ns.Modules.PRD
  local liveBar = role == "health" and PRD.healthBar or PRD.primaryBar

  if liveBar then
    local r, g, b, a = liveBar:GetStatusBarColor()
    if r ~= nil then
      return r, g or 1, b or 1, a or 1
    end
  end

  if role == "health" then
    return 0.15, 0.85, 0.22, 1
  end

  local _, token = UnitPowerType("player")
  local color = token and PowerBarColor[token]

  if color then
    return color.r or 0.15, color.g or 0.45, color.b or 1, color.a or 1
  end

  return 0.15, 0.45, 1, 1
end

local function PRDPreview_ResolveResourceColor(config, definition)
  config = config or {}
  definition = definition or {}

  if config.useCustomColor == true then
    return unpack(PRDPreview_CopyColor(config.customColor, 1, 1, 1, 1))
  elseif config.useClassColor == true then
    return PRDPreview_ResolveClassColor()
  elseif config.useBlizzardPowerColor == true and definition.defaultColorBySpec then
    return unpack(config.defaultColor)
  elseif config.useBlizzardPowerColor == true then
    local token = definition.colorToken or definition.token
    local color = token and PowerBarColor[token]

    if color then
      return color.r or 1, color.g or 1, color.b or 1, color.a or 1
    end

    return unpack(PRDPreview_CopyColor(
      config.defaultColor or definition.defaultColor,
      1,
      1,
      1,
      1
    ))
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
    PRDPreview_FetchStatusbar(config and config.texture),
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
  if not bar
    or not config
    or config.enabled ~= true
    or type(config.entries) ~= "table"
  then
    if bar then
      PRDPreview_HidePrimaryTicks(bar, 0)
    end
    return
  end

  if not maximum or maximum <= 0 or #config.entries == 0 then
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
    local value = type(entry) == "table" and tonumber(entry.value) or nil

    if value and value >= 0 and value <= maximum then
      shown = shown + 1

      local tick = PRDPreview_EnsurePrimaryTick(bar, shown)
      local tickWidth = PRDPreview_Clamp(entry.width or 2, 1, 50)
      local configuredHeight = tonumber(entry.height) or 0
      local tickHeight = configuredHeight <= 0
        and autoHeight
        or PRDPreview_Clamp(configuredHeight, 1, 50)
      local color = entry.color or { 1, 1, 1, 1 }

      tick:ClearAllPoints()
      tick:SetSize(tickWidth, tickHeight)
      tick:SetPoint(
        "CENTER",
        bar.status,
        "LEFT",
        width * (value / maximum),
        0
      )
      tick:SetColorTexture(
        tonumber(color[1] or color.r) or 1,
        tonumber(color[2] or color.g) or 1,
        tonumber(color[3] or color.b) or 1,
        tonumber(color[4] or color.a) or 1
      )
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
  }, bar.__puiPRDPreviewProvider)
end

local function PRDPreview_LayoutDividers(bar, maximum, config)
  maximum = math_floor(tonumber(maximum) or 0)

  local show = config
    and config.showDividers ~= false
    and maximum > 1

  if not show then
    PRDPreview_HideDividers(bar, 0)
    return
  end

  local dividerSize = PRDPreview_Clamp(
    config.dividerSize or 1,
    1,
    6
  )
  local color = config.dividerColor or {
    0.20,
    0.20,
    0.24,
    1,
  }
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
    divider:SetColorTexture(
      color[1] or 0.20,
      color[2] or 0.20,
      color[3] or 0.24,
      color[4] or 1
    )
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
  maximum = math_floor(tonumber(maximum) or 0)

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

  local inactiveAlpha = PRDPreview_Clamp(
    config.inactiveAlpha or 0.15,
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
      segment.background:SetTexture(PRDPreview_FetchStatusbar(textureKey))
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

    segment.glow:SetTexture(PRDPreview_FetchStatusbar(textureKey))
    segment.__puiWasFull = nil
    segment.__puiReadyTime = nil
    ns.PRDSecondary.ApplyResourceFont(ns.Modules.PRD, segment.text, config)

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
      PRDPreview_Clamp(fraction, 0, 1) * 100 + 0.5
    )
  ) .. "%"
end

local function PRDPreview_FormatWhole(value)
  return tostring(
    math_floor((tonumber(value) or 0) + 0.5)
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
  config = config or {}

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
  local text = config and config.text or {}
  local mode = text.mode or "CUR"
  if config.resourceKey ~= "IGNORE_PAIN" and bar.__puiPreviewDefinition.adapter == "AURA_STACKS" and (mode == "PCT" or mode == "CURP") then
    mode = "CUR"
  end
  local show = text.showNumber ~= false and mode ~= "HIDE"
  local value = ""
  local percentage = maximum > 0
    and current / maximum
    or 0

  if ns.PRDSecondary.ShouldShowApplicationCountdown(config) then
    local applications = math_floor((tonumber(current) or 0) + 0.5)
    local remaining

    if bar.__puiApplicationCountdownReady == true then
      remaining = 0
    else
      remaining = math_max(
        0,
        (tonumber(config.applicationCountdownMax) or 0) - applications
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
    local value = PRDPreview_Clamp(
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
    local inactiveAlpha = PRDPreview_Clamp(config.inactiveAlpha or 0.15, 0, 1)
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
      value = PRDPreview_Clamp(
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

      values[index] = PRDPreview_Clamp(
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
  local texture = PRDPreview_FetchStatusbar(config.texture)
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
  ns.PRDSecondary.ApplyResourceFont(ns.Modules.PRD, timer.text, config.timerText)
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
  local enabled = config.buffGlowEnabled == true and (tonumber(config.buffGlowSpellID) or 0) > 0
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
  if not definition or not config or maximum <= 0 then
    return
  end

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
      values[index] = PRDPreview_Clamp(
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
        local fraction = 1 - PRDPreview_Clamp(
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
  local adapter = definition and definition.adapter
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
    colorMode = primary.colorMode or "DEFAULT",
    customColor = primary.customColor,
  }

  local PRD = ns.Modules.PRD
  local formKey = PRD:GetDruidFormKey()
  local forms = profile.class
    and profile.class.DRUID
    and profile.class.DRUID.forms

  local formPrimary = formKey
    and forms
    and forms[formKey]
    and forms[formKey].primary

  if formPrimary
    and formPrimary.colorMode ~= nil
  then
    config.colorMode = formPrimary.colorMode

    if type(formPrimary.customColor) == "table" then
      config.customColor = formPrimary.customColor
    end
  end

  return config
end

local function PRDPreview_GetNativeText(
  profile,
  role,
  appearance
)
  if role == "primary" then
    local settings = ns.Modules.PRD:GetPrimaryResourceSettings()
    local text = settings and settings.text or {}
    return text, text
  end

  local text = profile.text
    and profile.text[role]
    or {}

  local fallback = appearance
    and appearance.text
    or profile.appearance.text

  return text, fallback or {}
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

  if not PRD or not PRD.db or not PRD.db.profile then
    return
  end

  local profile = PRD.db.profile
  PRD:GetSecondaryDefinition()
  local resources = PRD.secondaryResources or {}
  local resourceByKey = PRD.secondaryResourceByKey or {}
  local stackWidth = PRDPreview_Clamp(profile.size.width or 240, 120, 600)

  local healthAppearance = profile.health
  local primaryAppearance = profile.primary
  local healthText, healthFont = PRDPreview_GetNativeText(profile, "health", healthAppearance)
  local primaryText, primaryFont = PRDPreview_GetNativeText(profile, "primary", primaryAppearance)
  local healthHeight = PRDPreview_Clamp(healthAppearance.height or 15, 6, 40)
  local primaryHeight = PRDPreview_Clamp(primaryAppearance.height or 15, 6, 40)
  local healthWidth = profile.detachHealth == true
    and PRDPreview_Clamp(profile.health.width or stackWidth, 120, 600)
    or stackWidth
  local primaryWidth = profile.primary.detached == true
    and PRDPreview_Clamp(profile.primary.width or stackWidth, 120, 600)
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
      PRD:GetPrimaryTickMaximum(primaryTicks)
    )
  end

  for index = 1, #resources do
    local resource = resources[index]
    local definition = resource.definition
    local config = resource.config
    local maximum = math_floor(tonumber(resource.maximum) or 0)
    local visible = config ~= nil and maximum > 0

    if visible then
      local width = config.detached == true
        and PRDPreview_Clamp(config.width or stackWidth, 120, 600)
        or stackWidth
      local height = PRDPreview_Clamp(config.height or 15, 6, 40)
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
    if not bar then
      return
    end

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
      if resource and bar and bar.frame:IsShown() then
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

  local outerBorder = profile.outerBorder or {}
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

  for index = 1, #(box.__puiPRDPreviewOuterBorderInteractions or {}) do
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

  local previewZoom = PRDPreview_Clamp(box.__puiPRDPreviewZoom or 1, 0.25, 2)
  layout:SetScale(previewZoom)

  local resourceLabels = {}
  for index = 1, #(box.__puiPRDPreviewActiveResources or {}) do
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

  local activeResources = box.__puiPRDPreviewActiveResources or {}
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

  local previewZoom = PRDPreview_Clamp(previewState.zoom or 1, 0.25, 2)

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

local function Clamp(v, min, max)
  if v == nil then
    return min
  end
  v = tonumber(v)
  if not v then
    return min
  end
  if v < min then
    v = min
  end
  if v > max then
    v = max
  end
  return v
end



local function PRD_UseGlobalFont(text)
  text = text or {}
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
    if type(cfg) ~= "table" then
      return
    end

    if cfg.colorMode == nil then
      if cfg.useCustomColor == true then
        cfg.colorMode = "CUSTOM"
      elseif cfg.useClassColor == true then
        cfg.colorMode = "CLASS"
      elseif cfg.useBlizzardHealthColor == false or cfg.useBlizzardPowerColor == false then
        cfg.colorMode = "TEXTURE"
      else
        cfg.colorMode = "DEFAULT"
      end
    end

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

  local function PRD_BuildNativeBarColorGroup(cfg, role)
    PRD_NormalizeBarColorConfig(cfg, role)

    local flags = role == "health" and { health = true } or { primary = true }
    local defaultLabel = role == "health" and "Health color" or "Power color"

    return {
      type = "group",
      name = "Bar color",
      order = 30,
      inline = true,
      args = {
        colorMode = {
          type = "select",
          name = "Status bar color",
          order = 1,
          values = {
            DEFAULT = defaultLabel,
            CLASS = "Class color",
            CUSTOM = "Custom color",
            TEXTURE = "Texture color",
          },
          get = function()
            PRD_NormalizeBarColorConfig(cfg, role)
            return cfg.colorMode or "DEFAULT"
          end,
          set = function(_, value)
            cfg.colorMode = value or "DEFAULT"
            PRD_NormalizeBarColorConfig(cfg, role)
            Addon:ApplyOptionsChange("PRD", flags)
          end,
        },
        customColor = {
          type = "color",
          name = "Custom color",
          order = 2,
          hasAlpha = true,
          arg = { puiDisabledReason = "Choose Custom color in Color mode first." },
          disabled = function()
            PRD_NormalizeBarColorConfig(cfg, role)
            return cfg.colorMode ~= "CUSTOM"
          end,
          get = function()
            local c = cfg.customColor or { 1, 1, 1, 1 }
            return c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1
          end,
          set = function(_, r, g, b, a)
            cfg.customColor = { r, g, b, a }
            cfg.colorMode = "CUSTOM"
            PRD_NormalizeBarColorConfig(cfg, role)
            Addon:ApplyOptionsChange("PRD", flags)
          end,
        },
      },
    }
  end

  local function PRD_NormalizeNativeTextConfig(text, defaultMode)
    if type(text) ~= "table" then
      return
    end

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

  local function PRD_CopyResourceSetting(value)
    if type(value) ~= "table" then
      return value
    end

    local copy = {}
    for key, child in pairs(value) do
      copy[key] = PRD_CopyResourceSetting(child)
    end
    return copy
  end

  local function PRD_NormalizePrimaryResourceSettings(
    settings,
    legacyText,
    legacyAppearanceText
  )
    settings.text = settings.text or PRD_CopyResourceSetting(legacyText) or {}

    if type(legacyAppearanceText) == "table" then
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

  local function PRD_BuildNativeTextGroup(text, role, appearanceText)
    PRD_NormalizeNativeTextConfig(text, role == "health" and "PCT" or "CUR")

    local flags = role == "health" and { healthText = true } or { primaryText = true }
    local rightName = role == "health" and "Health value" or "Power value"
    local visibilityValues = {
      ALWAYS = "Always",
      MOUSEOVER = "On mouseover",
      HIDE = "Hide",
    }

    return {
      type = "group",
      name = "Text",
      order = 20,
      inline = true,
      args = {
        leftVisibility = {
          type = "select",
          name = "Percent text",
          desc = "Example: 60%. Choose when this text is visible.",
          order = 1,
          values = visibilityValues,
          get = function()
            return text.leftVisibility or "HIDE"
          end,
          set = function(_, value)
            text.leftVisibility = value or "HIDE"
            Addon:ApplyOptionsChange("PRD", flags)
          end,
        },
        rightVisibility = {
          type = "select",
          name = rightName,
          desc = role == "health" and "Example: 785k. Choose when this text is visible."
            or "Example: 60. Choose when this text is visible.",
          order = 2,
          values = visibilityValues,
          get = function()
            return text.rightVisibility or "HIDE"
          end,
          set = function(_, value)
            text.rightVisibility = value or "HIDE"
            Addon:ApplyOptionsChange("PRD", flags)
          end,
        },
        centerText = {
          type = "toggle",
          name = "Show centered",
          desc = "Centers a single visible value. When both are visible, places percent and value together around the center.",
          order = 3,
          get = function()
            return text.centerText == true
          end,
          set = function(_, value)
            text.centerText = value and true or false
            Addon:ApplyOptionsChange("PRD", flags)
          end,
        },
        leftFont = {
          type = "group",
          name = "Bar font",
          order = 10,
          inline = true,
          args = {
            useGlobalFont = {
              type = "toggle",
              name = "Use global font",
              order = 1,
              get = function()
                return PRD_UseGlobalFont(appearanceText)
              end,
              set = function(_, value)
                appearanceText.useGlobalFont = value and true or false
                Addon:ApplyOptionsChange("PRD", flags)
              end,
            },
            font = {
              type = "select",
              dialogControl = "LSM30_Font",
              name = "Font",
              order = 2,
              values = OptionsUtil.BuildFontValues,
              arg = { puiDisabledReason = "Turn off Use global font to choose a font for this bar." },
              disabled = function()
                return PRD_UseGlobalFont(appearanceText)
              end,
              get = function()
                return OptionsUtil.ResolveFontKey(appearanceText.font, appearanceText.useGlobalFont)
              end,
              set = function(_, key)
                appearanceText.font = key
                appearanceText.useGlobalFont = false
                Addon:ApplyOptionsChange("PRD", flags)
              end,
            },
            fontSize = {
              type = "range",
              name = "Font size",
              order = 3,
              min = 8,
              max = 32,
              step = 1,
              get = function()
                return Clamp(appearanceText.size or 14, 8, 32)
              end,
              set = function(_, value)
                appearanceText.size = Clamp(value, 8, 32)
                Addon:ApplyOptionsChange("PRD", flags)
              end,
            },
            fontFlags = {
              type = "select",
              name = "Font outline",
              order = 4,
              values = function()
                return OptionsUtil.BuildOutlineValues(true, "Use global outline", ns.Theme.STANDARD_OUTLINE_KEY)
              end,
              get = function()
                return OptionsUtil.GetStoredOutlineValue(appearanceText.flags, ns.Theme.STANDARD_OUTLINE_KEY)
              end,
              set = function(_, key)
                appearanceText.flags = OptionsUtil.SetStoredOutlineValue(key, ns.Theme.STANDARD_OUTLINE_KEY)
                Addon:ApplyOptionsChange("PRD", flags)
              end,
            },
          },
        },
      },
    }
  end

  local function PRD_ValidateDB(db)
    db.appearance.style.borderSize = Clamp(db.appearance.style.borderSize, 0, 12)
    db.health.style.borderSize = Clamp(db.health.style.borderSize, 0, 12)
    db.primary.style.borderSize = Clamp(db.primary.style.borderSize, 0, 12)
    db.secondary.style.borderSize = Clamp(db.secondary.style.borderSize, 0, 12)
    db.outerBorder.size = Clamp(db.outerBorder.size, 0, 12)
  end

  local function PRD_EnsureDefaults(db)
    db.size              = db.size      or {}
    db.size.spacingByPair = db.size.spacingByPair or {}
    db.health            = db.health    or {}
    db.primary           = db.primary   or {}
    db.secondary         = db.secondary or {}
    db.appearance        = db.appearance or {}
    db.appearance.style  = db.appearance.style or {}
    db.appearance.text   = db.appearance.text or {}
    db.health.style      = db.health.style or {}
    db.health.text       = db.health.text or {}
    db.primary.style     = db.primary.style or {}
    db.primary.resourceSettings = db.primary.resourceSettings or {}
    db.secondary.style   = db.secondary.style or {}
    db.outerBorder       = db.outerBorder or {}
    db.anchor            = db.anchor or {}
    db.health.anchor     = db.health.anchor or { point = "CENTER", x = 0, y = -180 }
    db.primary.anchor    = db.primary.anchor or { point = "CENTER", x = 0, y = -250 }
    db.text              = db.text      or {}
    db.text.health       = db.text.health       or {}
    db.text.secondary    = db.text.secondary    or {}

    PRD_NormalizeNativeTextConfig(db.text.health, "PCT")

    if db.primary.__puiResourceSettingsMigrated ~= true then
      local legacyText = db.text.primary
      local legacyAppearanceText = db.primary.text
      db.primary.unassignedTicks = db.primary.unassignedTicks or db.primary.ticks

      for index = 1, #PRIMARY_RESOURCE_KEYS do
        local resourceKey = PRIMARY_RESOURCE_KEYS[index]
        local settings = db.primary.resourceSettings[resourceKey]
        if type(settings) ~= "table" then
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
      if type(settings) == "table" then
        PRD_NormalizePrimaryResourceSettings(settings)
      end
    end

    db.class             = db.class or {}
    db.class.DRUID       = db.class.DRUID or {}
    db.class.DRUID.forms = db.class.DRUID.forms or {}
    db.class.DRUID.forms.CAT     = db.class.DRUID.forms.CAT     or { primary = {} }
    db.class.DRUID.forms.BEAR    = db.class.DRUID.forms.BEAR    or { primary = {} }
    db.class.DRUID.forms.MOONKIN = db.class.DRUID.forms.MOONKIN or { primary = {} }
    db.class.DRUID.forms.CASTER  = db.class.DRUID.forms.CASTER  or { primary = {} }

    if db.primary.hideAlternateMana == nil then db.primary.hideAlternateMana = false end
    db.secondary.resourceSettings = db.secondary.resourceSettings or {}

    if db.secondary.inactiveAlpha == nil then db.secondary.inactiveAlpha = 0.15 end
    if db.secondary.showDividers == nil then db.secondary.showDividers = true end
    if db.secondary.dividerSize == nil then db.secondary.dividerSize = 1 end
    if db.secondary.dividerColor == nil then db.secondary.dividerColor = { 0.20, 0.20, 0.24, 1.00 } end
    if db.text.secondary.mode == nil then db.text.secondary.mode = "CUR" end
    if db.text.secondary.showNumber == nil then db.text.secondary.showNumber = true end
    if db.appearance.height == nil then db.appearance.height = 15 end
    db.appearance.unified = nil
    if db.appearance.texture == nil then db.appearance.texture = "Pleebar" end
    if db.appearance.squareTexture == nil then db.appearance.squareTexture = true end
    if db.appearance.style.borderSize == nil then db.appearance.style.borderSize = 1 end
    if db.appearance.style.borderColor == nil then db.appearance.style.borderColor = { 0.20, 0.20, 0.24, 1.00 } end
    if db.appearance.style.bgColor == nil then db.appearance.style.bgColor = { 0, 0, 0, 0.65 } end
    if db.appearance.text.size == nil then db.appearance.text.size = 14 end
    if db.appearance.text.flags == nil then db.appearance.text.flags = "" end
    if db.appearance.text.useGlobalFont == nil then db.appearance.text.useGlobalFont = true end

    local function EnsureElementAppearance(config, textConfig)
      if config.height == nil then config.height = db.appearance.height end
      if config.texture == nil then config.texture = db.appearance.texture end
      if config.squareTexture == nil then config.squareTexture = db.appearance.squareTexture end
      if config.style.borderSize == nil then config.style.borderSize = db.appearance.style.borderSize end
      if config.style.borderColor == nil then
        local color = db.appearance.style.borderColor
        config.style.borderColor = { color[1], color[2], color[3], color[4] }
      end
      if config.style.bgColor == nil then
        local color = db.appearance.style.bgColor
        config.style.bgColor = { color[1], color[2], color[3], color[4] }
      end
      if textConfig.size == nil then textConfig.size = db.appearance.text.size end
      if textConfig.flags == nil then textConfig.flags = db.appearance.text.flags end
      if textConfig.font == nil then textConfig.font = db.appearance.text.font end
      if textConfig.useGlobalFont == nil then textConfig.useGlobalFont = db.appearance.text.useGlobalFont end
    end

    EnsureElementAppearance(db.health, db.health.text)
    EnsureElementAppearance(db.secondary, db.text.secondary)

    if db.outerBorder.enabled == nil then db.outerBorder.enabled = false end
    if db.outerBorder.size == nil then db.outerBorder.size = 1 end
    if db.outerBorder.color == nil then db.outerBorder.color = { 0.20, 0.20, 0.24, 1.00 } end

  end

  local function PRD_PrepareProfileDB(db)
    if type(db) ~= "table" then
      return nil
    end

    PRD_EnsureDefaults(db)
    if db.secondary.__puiSpecResourcesMigrated ~= true then
      ns.PRDSecondary:NormalizeProfile(db)
    end
    db.syncCVar = nil
    PRD_NormalizeBarColorConfig(db.health, "health")
    PRD_NormalizeBarColorConfig(db.primary, "primary")
    PRD_ValidateDB(db)

    return db
  end

  local function GetPRDState()
    local M = ns.Modules.PRD
    if not (M.db and M.db.profile) then
      return nil
    end

    local db = PRD_PrepareProfileDB(M.db.profile)
    if not db then
      return nil
    end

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
    if type(settings) ~= "table" then
      settings = {}
      db.primary.resourceSettings[resourceKey] = settings
    end

    return PRD_NormalizePrimaryResourceSettings(settings)
  end

  function PRD:NormalizeProfile()
    local db = self.db and self.db.profile
    if not db then
      return
    end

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

    local resourceOptions = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS) or {}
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

  function PRD:GetQuickSetupValue(key)
    local s = GetPRDState()
    if not s then
      return nil
    end

    local db = s.db

    if key == "showHealth" then
      return db.hideHealth ~= true
    elseif key == "showPrimary" then
      return db.hidePrimary ~= true
    elseif key == "texture" then
      local targets = PRD_GetMainStackAppearanceTargets(s)
      return targets[1].texture or "Pleebar"
    elseif key == "width" then
      return Clamp(s.size.width or 240, 120, 600)
    elseif key == "borderSize" then
      local targets = PRD_GetMainStackAppearanceTargets(s)
      return Clamp(targets[1].style.borderSize or 1, 0, 12)
    end

    return nil
  end

  function PRD:SetQuickSetupValue(key, value)
    local s = GetPRDState()
    if not s then
      return false
    end

    local db = s.db

    if key == "showHealth" then
      db.hideHealth = not value
      Addon:ApplyOptionsChange("PRD", { layout = true })
    elseif key == "showPrimary" then
      db.hidePrimary = not value
      db.__puiHidePrimaryUserSet = true
      Addon:ApplyOptionsChange("PRD", { visibility = true })
      Addon:ApplyOptionsChange("PRD", { layout = true })
    elseif key == "texture" then
      local targets = PRD_GetMainStackAppearanceTargets(s)
      for i = 1, #targets do
        targets[i].texture = value
      end
      Addon:ApplyOptionsChange("PRD", { health = true, primary = true, secondaryAppearance = true, layout = true })
    elseif key == "width" then
      s.size.width = Clamp(value, 120, 600)
      Addon:ApplyOptionsChange("PRD", { layout = true, mover = true })
      FrameUtil.RefreshSmartSnapState("PRD")
    elseif key == "borderSize" then
      local borderSize = Clamp(value, 0, 12)
      local targets = PRD_GetMainStackAppearanceTargets(s)
      for i = 1, #targets do
        targets[i].style.borderSize = borderSize
      end
      Addon:ApplyOptionsChange("PRD", {
        health = true,
        primary = true,
        secondaryAppearance = true,
        layout = true,
      })
    else
      return false
    end

    return true
  end

  local function PRD_ArrangePresentationArgs(args, layoutKey, state, resourceKey, config)
    local layout, appearance = args[layoutKey], args.appearanceGroup
    layout.name, layout.order = "Size and placement", 10
    layout.arg = { puiExplicit = true }
    for index, key in ipairs({ "height", "width", "detached" }) do
      local option = layout.args[key]
      option.name = key == "width" and "Width" or key == "detached" and "Detach" or "Height"
      option.order, option.width, option.relWidth = index * 10, "relative", 0.333
    end
    local detached, width = layout.args.detached, layout.args.width
    local setDetachedWidth = width.set
    width.name = function() return detached.get() and "Detached width" or "Width" end
    width.desc = "Sets the shared stack width while attached, or this bar's width while detached."
    width.disabled, width.arg = nil, nil
    width.get = function()
      return Clamp(detached.get() and (config.width or state.size.width or 240) or (state.size.width or 240), 120, 600)
    end
    width.set = function(info, value)
      if detached.get() then
        setDetachedWidth(info, value)
      else
        PRD:SetQuickSetupValue("width", value)
      end
    end
    for _, entry in ipairs({ { "spacingAbove", -1, "above" }, { "spacingBelow", 1, "below" } }) do
      local key, direction, position = entry[1], entry[2], entry[3]
      layout.args[key] = {
        type = "range", order = direction == -1 and 40 or 50,
        min = 0, max = 20, step = 1, width = "relative", relWidth = 0.5,
        name = function()
          local _, name = PRD:GetStackNeighbor(resourceKey, direction)
          return name and ("Spacing to " .. name) or ("Spacing " .. position)
        end,
        disabled = function() return detached.get() or PRD:GetStackNeighbor(resourceKey, direction) == nil end,
        arg = { puiDisabledReason = function()
          return detached.get() and "Available while attached." or ("No attached bar " .. position .. ".")
        end },
        get = function()
          local neighbor = PRD:GetStackNeighbor(resourceKey, direction)
          return neighbor and PRD:GetStackGap(resourceKey, neighbor) or 0
        end,
        set = function(_, value)
          local neighbor = PRD:GetStackNeighbor(resourceKey, direction)
          if neighbor then PRD:SetStackGap(resourceKey, neighbor, value) end
        end,
      }
    end
    for _, key in ipairs({ "point", "x", "y" }) do
      local option = layout.args[key]
      if option then option.width, option.relWidth = "relative", 0.333 end
    end
    appearance.name, appearance.order = "Bar", 20
    appearance.arg = { puiExplicit = true }
    local style = appearance.args
    args.border = {
      type = "group", name = "Individual border", order = 30, inline = true,
      arg = { puiExplicit = true }, hidden = appearance.hidden, disabled = appearance.disabled,
      args = { borderSize = style.borderSize, borderColor = style.borderColor },
    }
    args.border.args.borderSize.name, args.border.args.borderSize.order = "Thickness", 10
    args.border.args.borderColor.name, args.border.args.borderColor.order = "Color", 20
    for _, option in pairs(args.border.args) do option.width, option.relWidth = "relative", 0.5 end
    style.borderSize, style.borderColor = nil, nil
    for index, key in ipairs({ "texture", "colorMode", "customColor", "bgColor", "squareTexture" }) do
      local option = style[key]
      if option then
        option.order, option.width, option.relWidth = index * 10, "relative", index <= 3 and 0.333 or 0.5
      end
    end
    style.colorMode.name = "Color mode"
    if not style.squareTexture then
      for _, key in ipairs({ "texture", "colorMode", "customColor", "bgColor" }) do style[key].relWidth = 0.25 end
    end
    args.bar, args.appearanceGroup = appearance, nil
    local text = args.textGroup
    if text.args.leftFont then
      args.textAppearance = ns.OptionsSchema.BuildTextGroup("Text appearance", 50, text.args.leftFont.args)
      args.textAppearance.args.fontFlags.name, args.textAppearance.args.fontFlags.order = "Outline", 60
      args.textGroup = {
        type = "group", name = "Text", inline = true, order = 40,
        arg = { puiExplicit = true }, hidden = text.hidden, disabled = text.disabled,
        args = {
          percentVisibility = text.args.leftVisibility, valueVisibility = text.args.rightVisibility,
          centerText = text.args.centerText,
        },
      }
      args.textGroup.args.percentVisibility.name = "Percent visibility"
      args.textGroup.args.valueVisibility.name = "Value visibility"
      args.textGroup.args.centerText.name = "Center text"
      for index, key in ipairs({ "percentVisibility", "valueVisibility", "centerText" }) do
        local option = args.textGroup.args[key]
        option.order, option.width, option.relWidth = index * 10, "relative", 0.333
      end
      for _, option in pairs(args.textAppearance.args) do option.width, option.relWidth = "relative", 0.5 end
    else
      text.args.fontFlags.name, text.args.fontFlags.order = "Outline", 60
      text.args.textMode.name, text.args.textMode.order = "Format", 20
      args.textGroup = ns.OptionsSchema.BuildTextGroup("Text", 40, text.args)
      for _, option in pairs(args.textGroup.args) do option.width, option.relWidth = "relative", 0.5 end
      args.textGroup.args.textMode.order, args.textGroup.args.useGlobalFont.order = 10, 20
      for index, key in ipairs({ "font", "fontSize", "fontFlags" }) do
        args.textGroup.args[key].order, args.textGroup.args[key].relWidth = 20 + index * 10, 0.333
      end
    end
    if args.visibilityGroup then args.visibilityGroup.inline, args.visibilityGroup.order = true, 60 end
    return args
  end

  local function PRD_ArrangeNativeBarArgs(args, state, role)
    local config = state.db[role]
    local layout = args.layoutGroup.args
    args.visibilityGroup = args.visibilityGroup or {
      type = "group", name = "Visibility", order = 5, inline = true, args = {},
    }
    args.visibilityGroup.hidden = nil
    if args.visibilityGroup.args.hideAlternateMana then
      args.visibilityGroup.args.hideAlternateMana.hidden = not (
        ns.PRDSecondary.PlayerClassHasAlternatePower or ns.PRDForeverExtras.hasFormMana
      )
    end
    layout.detached = {
      type = "toggle",
      name = "Detach this bar",
      desc = "Gives this bar its own mover and width.",
      order = 0,
      get = function()
        return role == "health" and state.db.usePlayerHealth ~= true and state.db.detachHealth == true
          or role == "primary" and config.detached == true
      end,
      set = function(_, value)
        if role == "health" then
          state.db.detachHealth = value and true or false
        else
          config.detached = value and true or false
        end
        Addon:ApplyOptionsChange("PRD", { layout = true, mover = true })
      end,
    }
    local appearance = args.colorGroup
    appearance.name = "Appearance"
    appearance.order = 20
    appearance.args.texture = layout.texture
    appearance.args.texture.order = 0
    appearance.args.squareTexture = layout.squareTexture
    appearance.args.squareTexture.order = 0.5
    layout.texture = nil
    layout.squareTexture = nil
    for key, option in pairs(args.styleGroup.args) do
      option.order = option.order + 10
      appearance.args[key] = option
    end
    args.appearanceGroup = appearance
    args.colorGroup = nil
    args.styleGroup = nil
    args.feature = {
      type = "group", name = "Feature", inline = true, order = 0,
      arg = { puiExplicit = true }, args = {
        enabled = {
          type = "toggle", name = "Enable", order = role == "health" and 5 or 0, width = "relative", relWidth = 0.5,
          get = function() return PRD:GetQuickSetupValue(role == "health" and "showHealth" or "showPrimary") end,
          set = function(_, value) PRD:SetQuickSetupValue(role == "health" and "showHealth" or "showPrimary", value) end,
        },
      },
    }
    if role == "health" then
      args.feature.args.enabled = nil
      args.feature.args.display = {
        type = "select", name = "Health display", order = 5, width = "full",
        values = { DISABLED = "Disabled", PRD = "Resource Display health bar", PLAYER = "Player health bar" },
        sorting = { "DISABLED", "PRD", "PLAYER" },
        arg = { puiDisabledReason = "Available outside combat." },
        disabled = InCombatLockdown,
        get = function()
          if state.db.hideHealth == true then return "DISABLED" end
          return state.db.usePlayerHealth == true and "PLAYER" or "PRD"
        end,
        set = function(_, value)
          state.db.hideHealth = value == "DISABLED"
          local usePlayerHealth = value == "PLAYER"
          if (state.db.usePlayerHealth == true) ~= usePlayerHealth then
            state.M:SetUsePlayerHealth(usePlayerHealth)
          else
            PRD:SetQuickSetupValue("showHealth", value ~= "DISABLED")
          end
        end,
      }
      args.feature.args.playerSettingsDescription = {
        type = "description", order = 10,
        name = "Player health bar appearance, including height, texture, border, and text, is configured under Unit Frames > Player.",
      }
      args.feature.args.playerSettings = {
        type = "execute", name = "Open Player settings", order = 15,
        func = function() Addon:OpenOptions({ "unitframes", "player" }, false, true) end,
      }
    elseif args.visibilityGroup.args.hideAlternateMana then
      args.feature.args.hideAlternateMana = args.visibilityGroup.args.hideAlternateMana
      args.feature.args.hideAlternateMana.order = 10
      args.feature.args.hideAlternateMana.width, args.feature.args.hideAlternateMana.relWidth = "relative", 0.5
      args.visibilityGroup.args.hideAlternateMana = nil
    end
    args.textGroup.order = 30
    if args.ticksGroup then args.ticksGroup.order = 90 end
    PRD_ArrangePresentationArgs(args, "layoutGroup", state, role, config)
    if next(args.visibilityGroup.args) then
      args.visibilityGroup.inline, args.visibilityGroup.order = true, 40
      args.visibility = args.visibilityGroup
    end
    args.visibilityGroup = nil
    if args.formOverridesGroup then
      for key, group in pairs(args.formOverridesGroup.args) do
        group.name, group.inline, group.order = group.name .. " color override", true, 70 + group.order
        group.arg = { puiExplicit = true }
        args["form" .. key] = group
      end
      args.formOverridesGroup = nil
    end
    return args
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
    return {
      type = "group",
      name = "Copy appearance",
      order = 30,
      inline = true,
      args = {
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
          arg = { puiDisabledReason = "Choose a different destination bar." },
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
                local copiedStyle = PRD_CopyResourceSetting(source.config.style)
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
      },
    }
  end

  local function PRD_BuildCommonBarArgs(state, sourceKey)
    local outerBorder = state.outerBorder
    local args = {
      outerBorderGroup = {
        type = "group",
        name = "Shared outer border",
        order = 60,
        inline = true,
        arg = { puiExplicit = true },
        args = {
          enabled = {
            type = "toggle",
            name = "Show outer border",
            desc = "Draws one box around all visible bars attached to the main Resource Display stack.",
            order = 1,
            get = function()
              return outerBorder.enabled == true
            end,
            set = function(_, value)
              outerBorder.enabled = value and true or false
              Addon:ApplyOptionsChange("PRD", { outerBorder = true })
            end,
          },
          size = {
            type = "range",
            name = "Outer border size",
            order = 2,
            min = 0,
            max = 12,
            step = 1,
            arg = { puiDisabledReason = "Enable Show outer border first." },
            disabled = function()
              return outerBorder.enabled ~= true
            end,
            get = function()
              return Clamp(outerBorder.size or 1, 0, 12)
            end,
            set = function(_, value)
              outerBorder.size = Clamp(value, 0, 12)
              Addon:ApplyOptionsChange("PRD", { outerBorder = true })
            end,
          },
          color = {
            type = "color",
            name = "Outer border color",
            order = 3,
            hasAlpha = true,
            arg = { puiDisabledReason = "Enable Show outer border first." },
            disabled = function()
              return outerBorder.enabled ~= true
            end,
            get = function()
              local color = outerBorder.color
              return color[1], color[2], color[3], color[4]
            end,
            set = function(_, r, g, b, a)
              outerBorder.color = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { outerBorder = true })
            end,
          },
        },
      },
      appearanceCopyGroup = PRD_BuildAppearanceCopyGroup(state, sourceKey),
    }
    for _, group in pairs(args) do
      group.arg = { puiExplicit = true }
      for _, option in pairs(group.args) do
        if option.type ~= "description" then option.width, option.relWidth = "relative", 0.333 end
      end
    end
    args.appearanceCopyGroup.order = 100
    return args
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
    args.buffGlowEnabled = {
      type = "toggle", name = "Glow while a buff is active", order = 9,
      get = function() return config.buffGlowEnabled == true end,
      set = function(_, value)
        config.buffGlowEnabled = value and true or false
        Addon:ApplyOptionsChange("PRD", flags)
      end,
    }
    args.buffGlowSpellID = {
      type = "input",
      name = "Buff spell ID",
      desc = "Enter the spell ID of a player buff. The selected spell is shown below; switching the glow off keeps your selection.",
      order = 10,
      arg = { puiDisabledReason = "Enable Glow while a buff is active first." },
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
      get = function()
        return tostring(config.buffGlowSpellID or 0)
      end,
      set = function(_, value)
        config.buffGlowSpellID = math.floor(Clamp(value, 0, 99999999))
        Addon:ApplyOptionsChange("PRD", flags)
      end,
    }
    args.buffGlowSpell = {
      type = "description", order = 10.5,
      name = function()
        local spellID = tonumber(config.buffGlowSpellID) or 0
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
    local group = { type = "group", name = "Cues", order = 60, inline = true, args = {} }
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
        return config.buffGlowEnabled ~= true or (tonumber(config.buffGlowSpellID) or 0) <= 0
      end,
    })
    return group
  end

  local function PRD_BuildHealthArgs()
    local s = GetPRDState()
    if not s then
      return {
        unavailable = {
          type = "description",
          name = "Resource Display module is not loaded or has no profile data yet.",
          order = 1,
          fontSize = "medium",
        },
      }
    end

    local size = s.size
    local cfg = s.healthCfg
    local text = s.healthTextCfg
    local appearance = cfg
    local style = appearance.style

    local args = {
      layoutGroup = {
        type = "group",
        name = "Layout",
        order = 10,
        inline = true,
        args = {
          height = {
            type = "range",
            name = "Bar height",
            order = 1,
            min = 6,
            max = 40,
            step = 1,
            get = function()
              return Clamp(appearance.height or 15, 6, 40)
            end,
            set = function(_, val)
              appearance.height = Clamp(val, 6, 40)
              Addon:ApplyOptionsChange("PRD", { health = true, layout = true })
            end,
          },
          width = {
            type = "range",
            name = "Detached width",
            desc = "Used when the health bar is detached from the shared Resource Display stack.",
            order = 2,
            min = 120,
            max = 600,
            step = 1,
            get = function()
              return Clamp(cfg.width or size.width or 240, 120, 600)
            end,
            set = function(_, val)
              cfg.width = Clamp(val, 120, 600)
              Addon:ApplyOptionsChange("PRD", { layout = true })
              FrameUtil.RefreshSmartSnapState("PRD_HEALTH")
            end,
          },
          texture = {
            type = "select",
            dialogControl = "LSM30_Statusbar",
            name = "Texture",
            order = 3,
            values = function()
              return OptionsUtil.BuildStatusbarValues(false)
            end,
            get = function()
              return appearance.texture
            end,
            set = function(_, key)
              appearance.texture = key
              Addon:ApplyOptionsChange("PRD", { health = true })
            end,
          },
          squareTexture = {
            type = "toggle",
            name = "Square texture",
            order = 4,
            get = function()
              return appearance.squareTexture ~= false
            end,
            set = function(_, value)
              appearance.squareTexture = value and true or false
              Addon:ApplyOptionsChange("PRD", { health = true })
            end,
          },
        },
      },
      textGroup = PRD_BuildNativeTextGroup(text, "health", appearance.text),
      colorGroup = PRD_BuildNativeBarColorGroup(cfg, "health"),
      styleGroup = {
        type = "group",
        name = "Frame style",
        order = 40,
        inline = true,
        args = {
          borderSize = {
            type = "range",
            name = "Border size",
            order = 1,
            min = 0,
            max = 12,
            step = 1,
            get = function()
              return Clamp(style.borderSize or 1, 0, 12)
            end,
            set = function(_, val)
              style.borderSize = Clamp(val, 0, 12)
              Addon:ApplyOptionsChange("PRD", { health = true, layout = true })
            end,
          },
          borderColor = {
            type = "color",
            name = "Border color",
            order = 2,
            hasAlpha = true,
            get = function()
              local c = style.borderColor
              return c[1] or 0.20, c[2] or 0.20, c[3] or 0.24, c[4] or 1
            end,
            set = function(_, r, g, b, a)
              style.borderColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { health = true })
            end,
          },
          bgColor = {
            type = "color",
            name = "Background color",
            order = 3,
            hasAlpha = true,
            get = function()
              local c = style.bgColor
              return c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0.65
            end,
            set = function(_, r, g, b, a)
              style.bgColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { health = true })
            end,
          },
        },
      },
    }
    PRD_ArrangeNativeBarArgs(args, s, "health")
    args.cueGroup = PRD_BuildNativeCueGroup(cfg)
    for key, group in pairs(PRD_BuildCommonBarArgs(s, "health")) do args[key] = group end
    local function healthAppearanceDisabled()
      return s.db.hideHealth == true or s.db.usePlayerHealth == true
    end
    local function disableHealthAppearanceOverrides(group)
      for _, option in pairs(group.args) do
        local disabled = option.disabled
        if disabled ~= nil then
          option.disabled = function(info)
            return healthAppearanceDisabled()
              or (type(disabled) == "function" and disabled(info) or disabled == true)
          end
        end
        if option.type == "group" then disableHealthAppearanceOverrides(option) end
      end
    end
    for _, key in ipairs({ "bar", "border", "textGroup", "textAppearance", "appearanceCopyGroup", "cueGroup" }) do
      args[key].disabled = healthAppearanceDisabled
      disableHealthAppearanceOverrides(args[key])
    end
    args.layoutGroup.args.height.disabled = healthAppearanceDisabled
    args.layoutGroup.args.detached.disabled = healthAppearanceDisabled
    args.layoutGroup.args.width.disabled = function() return s.db.hideHealth == true end
    local sections = PRD_ArrangeSettingsSections(args)
    sections.general.args.addon = {
      type = "group",
      name = function() return "" end,
      inline = true,
      hidden = false,
      order = -10,
      arg = { puiExplicit = true },
      args = {
        disableAddon = {
          type = "execute",
          name = "Disable addon and reload",
          desc = "Disable Resource Display for this profile and reload the UI. Your settings are kept.",
          order = 10,
          disabled = function() return InCombatLockdown() end,
          func = function() Addon:SetPRDAddonEnabled(false) end,
        },
      },
    }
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

  local function PRD_BuildDruidPrimaryFormArgs(state)
    if PLAYER_CLASS ~= "DRUID" then
      return nil
    end

    local forms = state.db.class.DRUID.forms
    local formArgs = {}

    for index = 1, #DRUID_FORM_OPTIONS do
      local option = DRUID_FORM_OPTIONS[index]
      local form = forms[option.key]
      form.primary = form.primary or {}
      local config = state.M:NormalizeDruidFormPrimary(form.primary)

      formArgs[option.key] = {
        type = "group",
        name = option.name,
        order = index + 1,
        args = {
          description = {
            type = "description",
            name = "Overrides only this form's color. All other settings remain shared with Primary.",
            order = 1,
          },
          colorMode = {
            type = "select",
            name = "Status bar color",
            order = 2,
            values = DRUID_FORM_COLOR_VALUES,
            get = function()
              return config.colorMode or "INHERIT"
            end,
            set = function(_, value)
              config.colorMode = value ~= "INHERIT" and value or nil
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
          customColor = {
            type = "color",
            name = "Custom color",
            order = 3,
            hasAlpha = true,
            arg = { puiDisabledReason = "Choose Custom color in Color mode first." },
            disabled = function()
              return config.colorMode ~= "CUSTOM"
            end,
            get = function()
              local color = config.customColor or { 1, 1, 1, 1 }
              return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              config.customColor = { r, g, b, a }
              config.colorMode = "CUSTOM"
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
          reset = {
            type = "execute",
            name = "Reset form color to Primary",
            confirm = true,
            confirmText = "Clear this form's color override and use Primary's color settings?",
            order = 10,
            func = function()
              config.colorMode = nil
              config.customColor = nil
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
        },
      }
    end

    return {
      type = "group",
      name = "Form overrides",
      order = 50,
      childGroups = "tab",
      args = formArgs,
    }
  end

  local function PRD_BuildPrimaryTicksGroup(owner, tickConfig)
    local entries = tickConfig.entries

    local function GetMaximum()
      return owner:GetPrimaryTickMaximum(tickConfig)
    end

    local args = {
      enabled = {
        type = "toggle",
        name = "Enable ticks",
        desc = "Applies only to the current resource. Saved tick markers are kept when disabled.",
        order = 1,
        get = function()
          return tickConfig.enabled == true
        end,
        set = function(_, value)
          local primary = owner.db.profile.primary
          if value and primary.unassignedTicks and #entries == 0 then
            for key, savedValue in pairs(primary.unassignedTicks) do
              tickConfig[key] = PRD_CopyResourceSetting(savedValue)
            end
            PRD_NormalizePrimaryResourceSettings({ ticks = tickConfig })
            entries = tickConfig.entries
            primary.unassignedTicks = nil
          end
          tickConfig.enabled = value and true or false
          Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
          Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "primary" })
        end,
      },
      automaticMax = {
        type = "toggle",
        name = "Use detected maximum",
        desc = "Uses your current resource maximum. Updates when the resource maximum is available outside combat.",
        order = 2,
        hidden = function()
          return tickConfig.enabled ~= true
        end,
        get = function()
          return tickConfig.automaticMax ~= false
        end,
        set = function(_, value)
          tickConfig.automaticMax = value and true or false
          if tickConfig.automaticMax then
            owner:RefreshPrimaryResourceMaximum()
          end
          Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
        end,
      },
      detectedMax = {
        type = "description",
        name = function()
          local maximum = owner:GetPrimaryResourceMaximum()
          if maximum then
            return "Detected maximum: " .. tostring(maximum)
          end
          return "Waiting for the resource maximum to become available outside combat."
        end,
        order = 3,
        hidden = function()
          return tickConfig.enabled ~= true or tickConfig.automaticMax == false
        end,
      },
      maxValue = {
        type = "input",
        name = "Manual maximum",
        desc = "Sets the scale used for tick positions.",
        order = 4,
        hidden = function()
          return tickConfig.enabled ~= true or tickConfig.automaticMax ~= false
        end,
        validate = function(_, value)
          local maximum = tonumber(value)
          if maximum and maximum > 0 then
            return true
          end
          return "Enter a number greater than 0."
        end,
        get = function()
          return tostring(tickConfig.maxValue or 0)
        end,
        set = function(_, value)
          tickConfig.maxValue = tonumber(value) or 0
          Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
        end,
      },
      add = {
        type = "execute",
        name = "Add tick",
        order = 5,
        hidden = function()
          return tickConfig.enabled ~= true
        end,
        arg = { puiDisabledReason = "Set a manual maximum or wait for the detected maximum outside combat." },
        disabled = function()
          return GetMaximum() == nil
        end,
        func = function()
          entries[#entries + 1] = {
            value = 0,
            width = 2,
            height = 0,
            color = { 1, 1, 1, 1 },
          }
          Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
          Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "primary" })
        end,
      },
    }

    for index = 1, #entries do
      local tickIndex = index
      local tick = entries[tickIndex]

      args["tick" .. tickIndex] = {
        type = "group",
        name = "Tick " .. tickIndex,
        order = 10 + tickIndex,
        inline = true,
        hidden = function()
          return tickConfig.enabled ~= true
        end,
        args = {
          value = {
            type = "input",
            name = "Value",
            order = 1,
            validate = function(_, value)
              local number = tonumber(value)
              local maximum = GetMaximum() or 0
              if number and number >= 0 and number <= maximum then
                return true
              end
              return "Enter a value from 0 to " .. tostring(maximum) .. "."
            end,
            get = function()
              return tostring(tick.value or 0)
            end,
            set = function(_, value)
              tick.value = tonumber(value) or 0
              Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
            end,
          },
          width = {
            type = "range",
            name = "Tick width",
            order = 2,
            min = 1,
            max = 50,
            step = 1,
            get = function()
              return Clamp(tick.width or 2, 1, 50)
            end,
            set = function(_, value)
              tick.width = Clamp(value, 1, 50)
              Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
            end,
          },
          height = {
            type = "range",
            name = "Tick height",
            desc = "0 matches the bar height.",
            order = 3,
            min = 0,
            max = 50,
            step = 1,
            get = function()
              return Clamp(tick.height or 0, 0, 50)
            end,
            set = function(_, value)
              tick.height = Clamp(value, 0, 50)
              Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
            end,
          },
          color = {
            type = "color",
            name = "Tick color",
            order = 4,
            hasAlpha = true,
            get = function()
              local color = tick.color or { 1, 1, 1, 1 }
              return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              tick.color = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
            end,
          },
          delete = {
            type = "execute",
            name = "Delete tick",
            confirm = true,
            confirmText = "Delete this tick marker?",
            order = 5,
            func = function()
              table.remove(entries, tickIndex)
              Addon:ApplyOptionsChange("PRD", { primaryTicks = true })
              Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "primary" })
            end,
          },
        },
      }
    end

    return {
      type = "group",
      name = "Tick markers",
      order = 15,
      inline = true,
      args = args,
    }
  end

  local function PRD_BuildPrimaryArgs()
    local s = GetPRDState()
    if not s then
      return {
        unavailable = {
          type = "description",
          name = "Resource Display module is not loaded or has no profile data yet.",
          order = 1,
          fontSize = "medium",
        },
      }
    end

    local size = s.size
    local cfg = s.primaryCfg
    local resourceSettings = s.primaryResourceCfg
    local text = resourceSettings.text
    local appearance = cfg
    local style = appearance.style

    local args = {
      visibilityGroup = {
        type = "group",
        name = "Visibility",
        order = 5,
        inline = true,
        hidden = PLAYER_CLASS ~= "PRIEST" and PLAYER_CLASS ~= "DRUID" and PLAYER_CLASS ~= "SHAMAN",
        args = {
          hideAlternateMana = {
            type = "toggle",
            name = "Show alternate Mana",
            desc = "Shows Mana when your specialization or form uses another primary power.",
            order = 1,
            get = function()
              return cfg.hideAlternateMana ~= true
            end,
            set = function(_, value)
              cfg.hideAlternateMana = not value
              if ns.PRDForeverExtras.hasFormMana then
                Addon:ApplyOptionsChange("PRD", { formManaVisibility = true })
              else
                Addon:ApplyOptionsChange("PRD", { secondaryRebuild = true, secondaryText = true, layout = true })
              end
            end,
          },
        },
      },
      layoutGroup = {
        type = "group",
        name = "Layout",
        order = 10,
        inline = true,
        args = {
          height = {
            type = "range",
            name = "Bar height",
            order = 1,
            min = 6,
            max = 40,
            step = 1,
            get = function()
              return Clamp(appearance.height or 15, 6, 40)
            end,
            set = function(_, val)
              appearance.height = Clamp(val, 6, 40)
              Addon:ApplyOptionsChange("PRD", { primary = true, layout = true })
            end,
          },
          width = {
            type = "range",
            name = "Detached width",
            desc = "Used when the primary bar is detached from the shared Resource Display stack.",
            order = 2,
            min = 120,
            max = 600,
            step = 1,
            get = function()
              return Clamp(cfg.width or size.width or 240, 120, 600)
            end,
            set = function(_, val)
              cfg.width = Clamp(val, 120, 600)
              Addon:ApplyOptionsChange("PRD", { layout = true })
              FrameUtil.RefreshSmartSnapState("PRD_PRIMARY")
            end,
          },
          texture = {
            type = "select",
            dialogControl = "LSM30_Statusbar",
            name = "Texture",
            order = 3,
            values = function()
              return OptionsUtil.BuildStatusbarValues(false)
            end,
            get = function()
              return appearance.texture
            end,
            set = function(_, key)
              appearance.texture = key
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
          squareTexture = {
            type = "toggle",
            name = "Square texture",
            order = 4,
            get = function()
              return appearance.squareTexture ~= false
            end,
            set = function(_, value)
              appearance.squareTexture = value and true or false
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
        },
      },
      formOverridesGroup = PRD_BuildDruidPrimaryFormArgs(s),
      ticksGroup = PRD_BuildPrimaryTicksGroup(s.M, resourceSettings.ticks),
      textGroup = PRD_BuildNativeTextGroup(text, "primary", text),
      colorGroup = PRD_BuildNativeBarColorGroup(cfg, "primary"),
      styleGroup = {
        type = "group",
        name = "Frame style",
        order = 40,
        inline = true,
        args = {
          borderSize = {
            type = "range",
            name = "Border size",
            order = 1,
            min = 0,
            max = 12,
            step = 1,
            get = function()
              return Clamp(style.borderSize or 1, 0, 12)
            end,
            set = function(_, val)
              style.borderSize = Clamp(val, 0, 12)
              Addon:ApplyOptionsChange("PRD", { primary = true, layout = true })
            end,
          },
          borderColor = {
            type = "color",
            name = "Border color",
            order = 2,
            hasAlpha = true,
            get = function()
              local c = style.borderColor
              return c[1] or 0.20, c[2] or 0.20, c[3] or 0.24, c[4] or 1
            end,
            set = function(_, r, g, b, a)
              style.borderColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
          bgColor = {
            type = "color",
            name = "Background color",
            order = 3,
            hasAlpha = true,
            get = function()
              local c = style.bgColor
              return c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0.65
            end,
            set = function(_, r, g, b, a)
              style.bgColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { primary = true })
            end,
          },
        },
      },
    }
    PRD_ArrangeNativeBarArgs(args, s, "primary")
    args.cueGroup = PRD_BuildNativeCueGroup(cfg)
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

  local function PRD_BuildResourceBehaviorGroup(settings, resourceKey)
    local behavior = settings.behavior

    if resourceKey == "RUNES" or resourceKey == "ESSENCE" then
      local args = {
        showRechargeTime = {
          type = "toggle",
          name = "Show recharge time",
          order = 1,
          get = function()
            return behavior.showRechargeTime ~= false
          end,
          set = function(_, value)
            behavior.showRechargeTime = value and true or false
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        },
        showReadyGlow = {
          type = "toggle",
          name = "Show ready glow",
          order = 2,
          get = function()
            return behavior.showReadyGlow ~= false
          end,
          set = function(_, value)
            behavior.showReadyGlow = value and true or false
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        },
        completionAnimation = {
          type = "select",
          name = "Completion animation",
          desc = "Changes the effect shown when a segment finishes recharging.",
          order = 3,
          arg = { puiDisabledReason = "Enable Show ready glow first." },
          disabled = resourceKey == "RUNES" and function() return behavior.showReadyGlow == false end or nil,
          values = RESOURCE_COMPLETION_ANIMATION_VALUES,
          get = function()
            return behavior.completionAnimation or "FADE"
          end,
          set = function(_, value)
            behavior.completionAnimation = value or "FADE"
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        },
      }

      if resourceKey == "ESSENCE" then
        args.darkenPartial = {
          type = "toggle", name = "Darken recharging Essence", order = 6,
          get = function() return behavior.darkenPartial == true end,
          set = function(_, value)
            behavior.darkenPartial = value
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        }
      end
      if resourceKey == "RUNES" then
        args.simpleRunes = {
          type = "toggle", name = "Simple runes", order = 0,
          desc = "Shows the ready rune count in the center, without recharge fill, timers or ready effects.",
          get = function() return behavior.simpleRunes == true end,
          set = function(_, value)
            behavior.simpleRunes = value
            Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
          end,
        }
        for _, key in ipairs({ "showRechargeTime", "showReadyGlow", "completionAnimation" }) do
          args[key].disabled = function() return behavior.simpleRunes == true end
        end
        args.completionAnimation.disabled = function()
          return behavior.simpleRunes == true or behavior.showReadyGlow == false
        end
        args.customRechargeColor = {
          type = "toggle", name = "Custom recharge color", order = 6,
          disabled = function() return behavior.simpleRunes == true end,
          get = function() return behavior.customRechargeColor == true end,
          set = function(_, value)
            behavior.customRechargeColor = value
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        }
        args.rechargeColor = {
          type = "color", name = "Recharge color", hasAlpha = true, order = 7,
          disabled = function() return behavior.simpleRunes == true or behavior.customRechargeColor ~= true end,
          get = function() return unpack(behavior.rechargeColor) end,
          set = function(_, r, g, b, a)
            behavior.rechargeColor = { r, g, b, a }
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        }
        args.showQueuedRuneTime = {
          type = "toggle",
          name = "Show queued rune timers",
          desc = "Also show the estimated time until ready for runes waiting to recharge. When disabled, timers appear only on runes actively recharging.",
          order = 1.5,
          arg = { puiDisabledReason = "Enable Show recharge time first." },
          disabled = function() return behavior.simpleRunes == true or behavior.showRechargeTime == false end,
          get = function()
            return behavior.showQueuedRuneTime == true
          end,
          set = function(_, value)
            behavior.showQueuedRuneTime = value and true or false
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        }
      end

      if resourceKey == "RUNES" or resourceKey == "ESSENCE" then
        args.rechargeDirection = {
          type = "select",
          name = "Recharge direction",
          order = 5,
          values = RESOURCE_RECHARGE_DIRECTION_VALUES,
          disabled = resourceKey == "RUNES" and function() return behavior.simpleRunes == true end or nil,
          get = function()
            return behavior.rechargeDirection or "LTR"
          end,
          set = function(_, value)
            behavior.rechargeDirection = value or "LTR"
            Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
          end,
        }
      end

      return {
        type = "group",
        name = "Resource behaviour",
        order = 5,
        inline = true,
        args = args,
      }
    elseif resourceKey == "STAGGER" then
      return {
        type = "group",
        name = "Resource behaviour",
        order = 5,
        inline = true,
        args = {
          fillCeiling = {
            type = "range", name = "Fill ceiling", order = 5,
            desc = "Stagger fills the bar at this percentage of maximum health. Severity colors still use the actual health percentage.",
            min = 0.01, max = 5, step = 0.01, isPercent = true,
            get = function() return behavior.fillCeiling / 100 end,
            set = function(_, value)
              behavior.fillCeiling = math_floor(Clamp(value, 0.01, 5) * 100 + 0.5)
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          useSeverityColors = {
            type = "toggle",
            name = "Use severity colors",
            desc = "Colors Stagger green, yellow, or red based on the thresholds below.",
            order = 1,
            get = function()
              return behavior.useSeverityColors ~= false
            end,
            set = function(_, value)
              behavior.useSeverityColors = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          showSeverityLabel = {
            type = "toggle",
            name = "Show severity label",
            desc = "Adds LOW, MED, or HIGH to the Stagger text.",
            order = 2,
            get = function()
              return behavior.showSeverityLabel == true
            end,
            set = function(_, value)
              behavior.showSeverityLabel = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          yellowThreshold = {
            type = "range",
            name = "Yellow threshold",
            order = 3,
            min = 0,
            max = 0.99,
            step = 0.01,
            isPercent = true,
            get = function()
              return Clamp(behavior.yellowThreshold or 30, 0, 99) / 100
            end,
            set = function(_, value)
              value = math_floor(Clamp(value, 0, 0.99) * 100 + 0.5)
              behavior.yellowThreshold = value
              if behavior.redThreshold ~= nil and behavior.redThreshold < value then
                behavior.redThreshold = value
              end
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          redThreshold = {
            type = "range",
            name = "Red threshold",
            order = 4,
            min = 0.01,
            max = 1,
            step = 0.01,
            isPercent = true,
            get = function()
              return Clamp(behavior.redThreshold or 60, 1, 100) / 100
            end,
            set = function(_, value)
              value = math_floor(Clamp(value, 0.01, 1) * 100 + 0.5)
              behavior.redThreshold = value
              if behavior.yellowThreshold ~= nil and behavior.yellowThreshold > value then
                behavior.yellowThreshold = value
              end
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
        },
      }
    end

    local args = {}
    if resourceKey == "COMBO_POINTS" and PLAYER_CLASS == "ROGUE" and not ns.Client.IsForever then
      args.colorChargedPoints = {
        type = "toggle", name = "Color charged combo points", order = 1,
        desc = "Highlights charged points in the segmented display, including points that are not filled yet.",
        disabled = function() return settings.perSegment ~= true end,
        get = function() return behavior.colorChargedPoints == true end,
        set = function(_, value)
          behavior.colorChargedPoints = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.chargedColor = {
        type = "color", name = "Charged point color", hasAlpha = true, order = 2,
        disabled = function() return settings.perSegment ~= true or behavior.colorChargedPoints ~= true end,
        get = function() return unpack(behavior.chargedColor) end,
        set = function(_, r, g, b, a)
          behavior.chargedColor = { r, g, b, a }
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
    elseif resourceKey == "SOUL_SHARDS" then
      args.darkenPartial = {
        type = "toggle", name = "Darken partial shards", order = 1,
        desc = "Dims incomplete Soul Shards in the segmented display for Destruction.",
        disabled = function() return settings.perSegment ~= true end,
        get = function() return behavior.darkenPartial == true end,
        set = function(_, value)
          behavior.darkenPartial = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
    elseif resourceKey == "MAELSTROM_WEAPON" then
      args.fiveBarStyle = {
        type = "toggle", name = "Five-bar display", order = 1,
        desc = "Stacks 1 to 5 fill five segments. Stacks 6 to 10 recolor them from left to right.",
        get = function() return behavior.fiveBarStyle == true end,
        set = function(_, value)
          behavior.fiveBarStyle = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.overflowColor = {
        type = "color", name = "Overflow color", hasAlpha = true, order = 2,
        disabled = function() return behavior.fiveBarStyle ~= true end,
        get = function() return unpack(behavior.overflowColor) end,
        set = function(_, r, g, b, a)
          behavior.overflowColor = { r, g, b, a }
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
    elseif resourceKey == "IRONFUR" then
      args.stackCeiling = {
        type = "range", name = "Stack ceiling", order = 2,
        desc = "The stack count that fills the bar in Stack count mode.",
        min = 1, max = 50, step = 1,
        disabled = function() return behavior.fillMode ~= "STACKS" end,
        get = function() return behavior.stackCeiling end,
        set = function(_, value)
          behavior.stackCeiling = value
          Addon:ApplyOptionsChange("PRD", { secondaryRebuild = true })
        end,
      }
      args.fillMode = {
        type = "select", name = "Bar fill", order = 1,
        values = { DURATION = "Remaining duration", STACKS = "Stack count" },
        get = function() return behavior.fillMode end,
        set = function(_, value)
          behavior.fillMode = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
    elseif resourceKey == "VOID_VOLLEY" then
      args.autoMaximum = {
        type = "toggle", name = "Set maximum from talents", order = 1,
        desc = "Matches the number of segments to your talents.",
        get = function() return behavior.autoMaximum end,
        set = function(_, value)
          behavior.autoMaximum = value
          Addon:ApplyOptionsChange("PRD", { secondaryRebuild = true })
        end,
      }
      args.stackCeiling = {
        type = "range", name = "Maximum charges", order = 2,
        desc = "The number of Void Volley charges that fills the bar.",
        min = 1, max = 10, step = 1,
        arg = { puiDisabledReason = "Turn off Set maximum from talents first." },
        disabled = function() return behavior.autoMaximum end,
        get = function() return behavior.stackCeiling end,
        set = function(_, value)
          behavior.stackCeiling = value
          Addon:ApplyOptionsChange("PRD", { secondaryRebuild = true })
        end,
      }
      args.showTimer = {
        type = "toggle", name = "Show Voidform timer", order = 3,
        desc = "Adds a separate bar with the remaining Voidform time.",
        get = function() return behavior.showTimer end,
        set = function(_, value)
          behavior.showTimer = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerPosition = {
        type = "select", name = "Timer position", order = 4,
        values = { ABOVE = "Above the charges", BELOW = "Below the charges" },
        disabled = function() return not behavior.showTimer end,
        get = function() return behavior.timerPosition end,
        set = function(_, value)
          behavior.timerPosition = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerBorderSize = {
        type = "range", name = "Timer border thickness", order = 7,
        min = 0, max = 12, step = 1,
        disabled = function() return not behavior.showTimer end,
        get = function() return behavior.timerBorderSize end,
        set = function(_, value)
          behavior.timerBorderSize = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerBorderColor = {
        type = "color", name = "Timer border color", hasAlpha = true, order = 8,
        disabled = function() return not behavior.showTimer end,
        get = function() return unpack(behavior.timerBorderColor) end,
        set = function(_, r, g, b, a)
          behavior.timerBorderColor = { r, g, b, a }
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.showTimerText = {
        type = "toggle", name = "Show countdown", order = 9,
        desc = "Shows the seconds left of Voidform on the timer.",
        disabled = function() return not behavior.showTimer end,
        get = function() return behavior.showTimerText end,
        set = function(_, value)
          behavior.showTimerText = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerTextSize = {
        type = "range", name = "Countdown size", order = 10,
        min = 6, max = 32, step = 1,
        disabled = function() return not (behavior.showTimer and behavior.showTimerText) end,
        get = function() return behavior.timerTextSize end,
        set = function(_, value)
          behavior.timerTextSize = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerTextPosition = {
        type = "select", name = "Countdown position", order = 11,
        values = { LEFT = "Left", CENTER = "Center", RIGHT = "Right" },
        disabled = function() return not (behavior.showTimer and behavior.showTimerText) end,
        get = function() return behavior.timerTextPosition end,
        set = function(_, value)
          behavior.timerTextPosition = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerHeight = {
        type = "range", name = "Timer height", order = 5,
        min = 1, max = 20, step = 1,
        disabled = function() return not behavior.showTimer end,
        get = function() return behavior.timerHeight end,
        set = function(_, value)
          behavior.timerHeight = value
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
      args.timerColor = {
        type = "color", name = "Timer color", hasAlpha = true, order = 6,
        disabled = function() return not behavior.showTimer end,
        get = function() return unpack(behavior.timerColor) end,
        set = function(_, r, g, b, a)
          behavior.timerColor = { r, g, b, a }
          Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
        end,
      }
    end
    if next(args) then
      return { type = "group", name = "Resource behaviour", order = 5, inline = true, args = args }
    end
  end

  local function PRD_BuildResourceLayoutArgs(state, resource)
    local definition = ns.PRDSecondary:GetResourceDefinition(resource.key)
    local settings = ns.PRDSecondary:GetResourceSettings(
      state.db,
      resource.key,
      PLAYER_CLASS,
      resource.specID
    )
    local anchor = settings.anchor
    local style = settings.style
    local text = settings.text
    local cues = settings.cues
    local supportsNumericCues = ns.PRDSecondary:ResourceSupportsNumericCues(resource.key)
    local applicationCountdownMax = ns.PRDSecondary:GetApplicationCountdownMax(resource.key)
    local stackColorMaximum = math.max(50, tonumber(definition.max) or 0)
    local stackColorThresholds = resource.category == "TRACKED_EFFECT"
      and ns.PRDSecondary:ResourceSupportsStackColorShifts(resource.key)
      and AuraWidget.EnsureStackColorThresholds(settings)
      or nil

    local function RefreshStackColorOptions()
      Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "resources", resource.key })
    end

    local function BuildStackColorThresholdGroup(index)
      local threshold = stackColorThresholds[index]

      return {
        type = "group",
        name = (resource.key == "IGNORE_PAIN" and "Percent color shift " or "Stack color shift ") .. index,
        order = index,
        inline = true,
        args = {
          enabled = {
            type = "toggle",
            name = "Enable",
            order = 1,
            get = function()
              return threshold.enabled == true
            end,
            set = function(_, value)
              threshold.enabled = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          value = {
            type = "input",
            name = resource.key == "IGNORE_PAIN" and "Start at percent" or "Start at stack",
            order = 2,
            arg = { puiDisabledReason = "Enable this color shift first." },
            disabled = function()
              return threshold.enabled ~= true
            end,
            validate = function(_, value)
              local stack = tonumber(value)
              if stack and stack >= 1 and stack <= stackColorMaximum and stack == math.floor(stack) then
                return true
              end
              return "Enter a whole stack value from 1 to " .. stackColorMaximum .. "."
            end,
            get = function()
              return tostring(threshold.value or 1)
            end,
            set = function(_, value)
              threshold.value = tonumber(value)
              AuraWidget.EnsureStackColorThresholds(settings)
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
              RefreshStackColorOptions()
            end,
          },
          colorMode = {
            type = "select",
            name = "Color",
            order = 3,
            values = STACK_THRESHOLD_COLOR_VALUES,
            arg = { puiDisabledReason = "Enable this color shift first." },
            disabled = function()
              return threshold.enabled ~= true
            end,
            get = function()
              return threshold.colorMode
            end,
            set = function(_, value)
              threshold.colorMode = value == "CLASS" and "CLASS" or "CUSTOM"
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          customColor = {
            type = "color",
            name = "Custom color",
            order = 4,
            hasAlpha = true,
            arg = { puiDisabledReason = function()
              if threshold.enabled ~= true then return "Enable this color shift first." end
              return "Choose Custom color first."
            end },
            disabled = function()
              return threshold.enabled ~= true or threshold.colorMode ~= "CUSTOM"
            end,
            get = function()
              local color = threshold.color or { 1, 1, 1, 1 }
              return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              threshold.color = { r, g, b, a }
              threshold.colorMode = "CUSTOM"
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          delete = {
            type = "execute",
            name = "Delete color shift",
            confirm = true,
            confirmText = "Delete this color shift?",
            order = 5,
            func = function()
              if AuraWidget.RemoveStackColorThreshold(settings, index) then
                Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
                RefreshStackColorOptions()
              end
            end,
          },
        },
      }
    end

    local function BuildStackColorThresholdArgs()
      local args = {}
      if not stackColorThresholds then
        return args
      end

      for index = 1, #stackColorThresholds do
        args["shift" .. index] = BuildStackColorThresholdGroup(index)
      end

      args.add = {
        type = "execute",
        name = resource.key == "IGNORE_PAIN" and "Add percent color shift" or "Add stack color shift",
        order = #stackColorThresholds + 1,
        arg = { puiDisabledReason = "The limit is 30 color shifts. Delete a shift to add another." },
        disabled = #stackColorThresholds >= 30,
        func = function()
          if AuraWidget.AddStackColorThreshold(settings, stackColorMaximum) then
            Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            RefreshStackColorOptions()
          end
        end,
      }

      return args
    end

    local function DesaturateThresholdDisabled()
      return cues.desaturateMode == "NONE"
    end

    local function GlowThresholdDisabled()
      return cues.glowMode == "NONE"
    end

    local function BuffGlowDisabled()
      return cues.buffGlowEnabled ~= true or (tonumber(cues.buffGlowSpellID) or 0) <= 0
    end

    local args = {
      enabled = {
        type = "toggle",
        name = "Show " .. resource.name,
        order = 1,
        get = function()
          return settings.enabled ~= false
        end,
        set = function(_, value)
          PRD:SetSecondaryResourceEnabled(resource.key, value, resource.specID)
        end,
      },
      behaviorGroup = PRD_BuildResourceBehaviorGroup(settings, resource.key),
      layout = {
        type = "group",
        name = "Layout",
        order = 10,
        inline = true,
        args = {
          detached = {
            type = "toggle",
            name = "Detach this resource",
            desc = "Gives this resource its own position and width.",
            order = 1,
            get = function()
              return settings.detached == true
            end,
            set = function(_, value)
              settings.detached = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
          height = {
            type = "range",
            name = "Height",
            order = 2,
            min = 6,
            max = 40,
            step = 1,
            get = function()
              return Clamp(settings.height or 15, 6, 40)
            end,
            set = function(_, value)
              settings.height = Clamp(value, 6, 40)
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
          width = {
            type = "range",
            name = "Detached width",
            desc = "Used only while this resource is detached.",
            order = 3,
            min = 120,
            max = 600,
            step = 1,
            arg = { puiDisabledReason = "Available when detached." },
            disabled = function()
              return settings.detached ~= true
            end,
            get = function()
              return Clamp(settings.width or 240, 120, 600)
            end,
            set = function(_, value)
              settings.width = Clamp(value, 120, 600)
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
              FrameUtil.RefreshSmartSnapState("PRD_SECONDARY_" .. resource.specID .. "_" .. resource.key)
            end,
          },
          point = {
            type = "select",
            name = "Anchor point",
            order = 4,
            values = RESOURCE_ANCHOR_VALUES,
            arg = { puiDisabledReason = "Available when detached." },
            disabled = function()
              return settings.detached ~= true
            end,
            get = function()
              return anchor.point or "CENTER"
            end,
            set = function(_, value)
              anchor.point = value or "CENTER"
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
          x = {
            type = "range",
            name = "X position",
            order = 5,
            min = -2000,
            max = 2000,
            step = 1,
            arg = { puiDisabledReason = "Available when detached." },
            disabled = function()
              return settings.detached ~= true
            end,
            get = function()
              return Clamp(anchor.x or 0, -2000, 2000)
            end,
            set = function(_, value)
              anchor.x = Clamp(value, -2000, 2000)
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
          y = {
            type = "range",
            name = "Y position",
            order = 6,
            min = -2000,
            max = 2000,
            step = 1,
            arg = { puiDisabledReason = "Available when detached." },
            disabled = function()
              return settings.detached ~= true
            end,
            get = function()
              return Clamp(anchor.y or 0, -2000, 2000)
            end,
            set = function(_, value)
              anchor.y = Clamp(value, -2000, 2000)
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
        },
      },
      display = {
        type = "group",
        name = "Display",
        order = 15,
        inline = true,
        args = {
          segmentedMode = {
            type = "toggle",
            name = "Use segmented mode",
            order = 1,
            get = function()
              return settings.perSegment == true
            end,
            set = function(_, value)
              settings.perSegment = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryRebuild = true, secondaryText = true, layout = true })
            end,
          },
          showApplicationsRemaining = {
            type = "toggle",
            name = "Show casts remaining",
            desc = "Shows 3, 2, 1, then 0 while Shining Light is ready.",
            order = 1.5,
            get = function()
              return settings.showApplicationsRemaining == true
            end,
            set = function(_, value)
              settings.showApplicationsRemaining = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          showDividers = {
            type = "toggle",
            name = "Show tick separators",
            desc = "Draws separators for each possible stack or resource point.",
            order = 2,
            get = function()
              return settings.showDividers ~= false
            end,
            set = function(_, value)
              settings.showDividers = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          stackTickValues = {
            type = "input",
            name = resource.key == "IGNORE_PAIN" and "Percent ticks" or "Stack ticks",
            desc = "Use All for every stack, or enter specific stack values separated by commas.",
            order = 2.5,
            arg = { puiDisabledReason = "Enable Show tick separators first." },
            disabled = function()
              return settings.showDividers == false
            end,
            get = function()
              return settings.stackTickValues or "ALL"
            end,
            set = function(_, value)
              settings.stackTickValues = value ~= "" and value or "ALL"
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          dividerSize = {
            type = "range",
            name = "Tick thickness",
            order = 3,
            min = 1,
            max = 6,
            step = 1,
            arg = { puiDisabledReason = "Enable Show tick separators first." },
            disabled = function()
              return settings.showDividers == false
            end,
            get = function()
              return Clamp(settings.dividerSize or 1, 1, 6)
            end,
            set = function(_, value)
              settings.dividerSize = Clamp(value, 1, 6)
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          dividerColor = {
            type = "color",
            name = "Tick color",
            order = 4,
            hasAlpha = true,
            arg = { puiDisabledReason = "Enable Show tick separators first." },
            disabled = function()
              return settings.showDividers == false
            end,
            get = function()
              local color = settings.dividerColor
              return color[1], color[2], color[3], color[4]
            end,
            set = function(_, r, g, b, a)
              settings.dividerColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          inactiveAlpha = {
            type = "range",
            name = "Inactive segment opacity",
            hidden = function()
              return resource.category == "TRACKED_EFFECT" or resource.key == "STAGGER"
                or not (settings.perSegment == true or resource.key == "RUNES"
                  or resource.key == "ESSENCE" and settings.behavior.completionAnimation == "PULSE")
            end,
            order = 5,
            min = 0,
            max = 1,
            step = 0.05,
            isPercent = true,
            get = function()
              return Clamp(settings.inactiveAlpha or 0.15, 0, 1)
            end,
            set = function(_, value)
              settings.inactiveAlpha = Clamp(value, 0, 1)
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          showSpellIcon = {
            type = "toggle",
            name = "Show spell icon",
            order = 6,
            get = function()
              return settings.showSpellIcon == true
            end,
            set = function(_, value)
              settings.showSpellIcon = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
          iconGap = {
            type = "range",
            name = "Spacing between icon and bar",
            order = 7,
            min = 0,
            max = 20,
            step = 1,
            arg = { puiDisabledReason = "Enable Show spell icon first." },
            disabled = function()
              return settings.showSpellIcon ~= true
            end,
            get = function()
              return Clamp(settings.iconGap or 2, 0, 20)
            end,
            set = function(_, value)
              settings.iconGap = Clamp(value, 0, 20)
              Addon:ApplyOptionsChange("PRD", { secondaryLayout = true })
            end,
          },
        },
      },
      resourceColor = {
        type = "group",
        name = "Bar color",
        order = 18,
        inline = true,
        args = {
          colorMode = {
            type = "select",
            name = "Status bar color",
            order = 1,
            values = RESOURCE_COLOR_VALUES,
            get = function()
              return PRD_GetResourceColorMode(settings)
            end,
            set = function(_, value)
              PRD_SetResourceColorMode(settings, value or "DEFAULT")
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          customColor = {
            type = "color",
            name = "Custom color",
            order = 2,
            hasAlpha = true,
            arg = { puiDisabledReason = "Choose Custom color in Color mode first." },
            disabled = function()
              return PRD_GetResourceColorMode(settings) ~= "CUSTOM"
            end,
            get = function()
              local color = settings.customColor or { 1, 1, 1, 1 }
              return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              settings.customColor = { r, g, b, a }
              PRD_SetResourceColorMode(settings, "CUSTOM")
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          stackColorShifts = {
            type = "group",
            name = resource.key == "IGNORE_PAIN" and "Percent color shifts" or "Stack color shifts",
            order = 3,
            inline = true,
            args = BuildStackColorThresholdArgs(),
          },
        },
      },
      appearance = {
        type = "group",
        name = "Appearance",
        order = 20,
        inline = true,
        args = {
          texture = {
            type = "select",
            dialogControl = "LSM30_Statusbar",
            name = "Texture",
            order = 1,
            values = function()
              return OptionsUtil.BuildStatusbarValues(false)
            end,
            get = function()
              return settings.texture
            end,
            set = function(_, value)
              settings.texture = value
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          colorMode = {
            type = "select",
            name = "Status bar color",
            order = 2,
            values = RESOURCE_COLOR_VALUES,
            get = function()
              return PRD_GetResourceColorMode(settings)
            end,
            set = function(_, value)
              PRD_SetResourceColorMode(settings, value or "DEFAULT")
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          customColor = {
            type = "color",
            name = "Custom color",
            order = 3,
            hasAlpha = true,
            arg = { puiDisabledReason = "Choose Custom color in Color mode first." },
            disabled = function()
              return PRD_GetResourceColorMode(settings) ~= "CUSTOM"
            end,
            get = function()
              local color = settings.customColor or { 1, 1, 1, 1 }
              return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              settings.customColor = { r, g, b, a }
              PRD_SetResourceColorMode(settings, "CUSTOM")
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
        },
      },
      textGroup = {
        type = "group",
        name = "Text",
        order = 30,
        inline = true,
        args = {
          textMode = {
            type = "select",
            name = "Text format",
            order = 1,
            values = resource.key == "IGNORE_PAIN" and { PCT = "Percent of cap (60%)", HIDE = "Hide" }
              or resource.category == "TRACKED_EFFECT"
              and { CUR = "Current (3)", BOTH = "Current / Maximum (3 / 5)", HIDE = "Hide" }
              or { CUR = "Current (3)", BOTH = "Current / Maximum (3 / 5)", CURP = "Current / Percent (3 / 60%)", PCT = "Percent (60%)", HIDE = "Hide" },
            get = function()
              if resource.key ~= "IGNORE_PAIN" and resource.category == "TRACKED_EFFECT" and (text.mode == "CURP" or text.mode == "PCT") then
                return "CUR"
              end
              return text.mode or "CUR"
            end,
            set = function(_, value)
              text.mode = value or "CUR"
              text.showNumber = value ~= "HIDE"
              Addon:ApplyOptionsChange("PRD", { secondaryText = true })
            end,
          },
          useGlobalFont = {
            type = "toggle",
            name = "Use global font",
            order = 2,
            get = function()
              return PRD_UseGlobalFont(text)
            end,
            set = function(_, value)
              text.useGlobalFont = value and true or false
              Addon:ApplyOptionsChange("PRD", { secondaryText = true })
            end,
          },
          font = {
            type = "select",
            dialogControl = "LSM30_Font",
            name = "Font",
            order = 3,
            values = OptionsUtil.BuildFontValues,
            arg = { puiDisabledReason = "Turn off Use global font to choose a font for this resource." },
            disabled = function()
              return PRD_UseGlobalFont(text)
            end,
            get = function()
              return OptionsUtil.ResolveFontKey(text.font, text.useGlobalFont)
            end,
            set = function(_, value)
              text.font = value
              text.useGlobalFont = false
              Addon:ApplyOptionsChange("PRD", { secondaryText = true })
            end,
          },
          fontSize = {
            type = "range",
            name = "Font size",
            order = 4,
            min = 8,
            max = 32,
            step = 1,
            get = function()
              return Clamp(text.size or 14, 8, 32)
            end,
            set = function(_, value)
              text.size = Clamp(value, 8, 32)
              Addon:ApplyOptionsChange("PRD", { secondaryText = true })
            end,
          },
          fontFlags = {
            type = "select",
            name = "Font outline",
            order = 5,
            values = function()
              return OptionsUtil.BuildOutlineValues(true, "Use global outline", ns.Theme.STANDARD_OUTLINE_KEY)
            end,
            get = function()
              return OptionsUtil.GetStoredOutlineValue(text.flags, ns.Theme.STANDARD_OUTLINE_KEY)
            end,
            set = function(_, value)
              text.flags = OptionsUtil.SetStoredOutlineValue(value, ns.Theme.STANDARD_OUTLINE_KEY)
              Addon:ApplyOptionsChange("PRD", { secondaryText = true })
            end,
          },
        },
      },
      styleGroup = {
        type = "group",
        name = "Frame style",
        order = 50,
        inline = true,
        args = {
          borderSize = {
            type = "range",
            name = "Border size",
            order = 1,
            min = 0,
            max = 12,
            step = 1,
            get = function()
              return Clamp(style.borderSize or 1, 0, 12)
            end,
            set = function(_, value)
              style.borderSize = Clamp(value, 0, 12)
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          borderColor = {
            type = "color",
            name = "Border color",
            order = 2,
            hasAlpha = true,
            get = function()
              local color = style.borderColor or { 0.20, 0.20, 0.24, 1 }
              return color[1] or 0.20, color[2] or 0.20, color[3] or 0.24, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              style.borderColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
          bgColor = {
            type = "color",
            name = "Background color",
            order = 3,
            hasAlpha = true,
            get = function()
              local color = style.bgColor or { 0, 0, 0, 0.65 }
              return color[1] or 0, color[2] or 0, color[3] or 0, color[4] or 0.65
            end,
            set = function(_, r, g, b, a)
              style.bgColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { secondaryAppearance = true })
            end,
          },
        },
      },
      cueGroup = {
        type = "group",
        name = "Spend cues",
        order = 60,
        inline = true,
        args = {
          desaturateMode = {
            type = "select",
            name = "Grayscale",
            desc = "Turns the resource bar gray when its value meets the selected threshold.",
            order = 2,
            values = RESOURCE_THRESHOLD_VALUES,
            get = function()
              return cues.desaturateMode or "NONE"
            end,
            set = function(_, value)
              cues.desaturateMode = value or "NONE"
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          desaturateThreshold = {
            type = "range",
            name = "Grayscale threshold",
            order = 3,
            min = 0,
            max = 50,
            step = 1,
            arg = { puiDisabledReason = "Choose a Grayscale threshold mode first." },
            disabled = DesaturateThresholdDisabled,
            get = function()
              return Clamp(cues.desaturateThreshold or 0, 0, 50)
            end,
            set = function(_, value)
              cues.desaturateThreshold = Clamp(value, 0, 50)
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          glowMode = {
            type = "select",
            name = "Threshold glow",
            order = 4,
            values = RESOURCE_THRESHOLD_VALUES,
            get = function()
              return cues.glowMode or "NONE"
            end,
            set = function(_, value)
              cues.glowMode = value or "NONE"
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          glowThreshold = {
            type = "range",
            name = "Glow threshold",
            order = 5,
            min = 0,
            max = 50,
            step = 1,
            arg = { puiDisabledReason = "Choose a Threshold glow mode first." },
            disabled = GlowThresholdDisabled,
            get = function()
              return Clamp(cues.glowThreshold or 0, 0, 50)
            end,
            set = function(_, value)
              cues.glowThreshold = Clamp(value, 0, 50)
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          glowType = {
            type = "select",
            name = "Threshold glow style",
            order = 6,
            values = Glow.GetStyleValues(),
            arg = { puiDisabledReason = "Choose a Threshold glow mode first." },
            disabled = GlowThresholdDisabled,
            get = function()
              return Glow.ResolveStyle(cues.glowType, cues.glowDesign)
            end,
            set = function(_, value)
              cues.glowType, cues.glowDesign = Glow.StoreStyle(value, cues.glowDesign)
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          glowColor = {
            type = "color",
            name = "Threshold glow color",
            order = 7,
            hasAlpha = true,
            arg = { puiDisabledReason = function()
              if GlowThresholdDisabled() then return "Choose a Threshold glow mode first." end
              return "Turn off Use Blizzard's glow color first."
            end },
            disabled = function()
              return GlowThresholdDisabled() or Glow.UsesBlizzardColor(cues.glowType, cues.glowDesign)
            end,
            get = function()
              local color = cues.glowColor or { 1, 0.82, 0, 1 }
              return color[1] or 1, color[2] or 0.82, color[3] or 0, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              cues.glowColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
            end,
          },
          buffGlowStyle = {
            type = "select",
            name = "Buff glow style",
            order = 10.7,
            values = Glow.GetStyleValues(),
            arg = { puiDisabledReason = function()
              if cues.buffGlowEnabled ~= true then return "Enable Glow while a buff is active first." end
              return "Enter a buff spell ID first."
            end },
            disabled = BuffGlowDisabled,
            get = function()
              return cues.buffGlowStyle
            end,
            set = function(_, value)
              cues.buffGlowStyle = value
              Addon:ApplyOptionsChange("PRD", { secondaryCues = true })
            end,
          },
          buffGlowColor = {
            type = "color",
            name = "Buff glow color",
            order = 11,
            hasAlpha = true,
            arg = { puiDisabledReason = function()
              if cues.buffGlowEnabled ~= true then return "Enable Glow while a buff is active first." end
              if BuffGlowDisabled() then return "Enter a buff spell ID first." end
              return "Turn off Use Blizzard's glow color first."
            end },
            disabled = function()
              return BuffGlowDisabled() or Glow.UsesBlizzardColor(cues.buffGlowStyle, cues.buffGlowDesign)
            end,
            get = function()
              local color = cues.buffGlowColor or { 0.25, 0.75, 1, 1 }
              return color[1] or 0.25, color[2] or 0.75, color[3] or 1, color[4] or 1
            end,
            set = function(_, r, g, b, a)
              cues.buffGlowColor = { r, g, b, a }
              Addon:ApplyOptionsChange("PRD", { secondaryCues = true })
            end,
          },
        },
      },

    }
    if supportsNumericCues then
      Glow.AddDesignOptions(args.cueGroup.args, "glow", 7.1, {
        GetStyle = function() return GlowThresholdDisabled() and "NONE" or cues.glowType end,
        GetDesign = function() return cues.glowDesign end,
        SetDesign = function(design)
          cues.glowDesign = design
          Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
        end,
        GetColor = function() return cues.glowColor end,
        SetColor = function(color)
          cues.glowColor = color
          Addon:ApplyOptionsChange("PRD", { secondaryUpdate = true })
        end,
      })
    end
    PRD_AddBuffPickerOptions(args.cueGroup.args, cues, { secondaryCues = true })
    if definition.adapter == "AURA_STACKS" then
      Glow.AddOptions(args.cueGroup.args, "refreshGlow", 12, {
        name = "Refresh window glow",
        desc = "Glow when the buff can be refreshed without losing time. Not every buff has a refresh window.",
        colorName = "Refresh glow color",
        defaultStyle = "NONE",
        defaultColor = Glow.REFRESH_COLOR,
        Get = function(key) return cues[key] end,
        Set = function(key, value) cues[key] = value end,
        Refresh = function() Addon:ApplyOptionsChange("PRD", { secondaryCues = true }) end,
        IsHidden = function() return false end,
      })
    end
    Glow.AddDesignOptions(args.cueGroup.args, "buffGlow", 11.1, {
      GetStyle = function() return BuffGlowDisabled() and "NONE" or cues.buffGlowStyle end,
      GetDesign = function() return cues.buffGlowDesign end,
      SetDesign = function(design)
        cues.buffGlowDesign = design
        Addon:ApplyOptionsChange("PRD", { secondaryCues = true })
      end,
      GetColor = function() return cues.buffGlowColor end,
      SetColor = function(color)
        cues.buffGlowColor = color
        Addon:ApplyOptionsChange("PRD", { secondaryCues = true })
      end,
    })

    local appearance = args.appearance
    appearance.name = "Appearance"
    appearance.order = 20
    for key, option in pairs(args.styleGroup.args) do
      option.order = option.order + 10
      appearance.args[key] = option
    end
    if resource.category == "TRACKED_EFFECT" then
      appearance.args.colorMode = args.resourceColor.args.colorMode
      appearance.args.colorMode.order = 2
      appearance.args.customColor = args.resourceColor.args.customColor
      appearance.args.customColor.order = 3
      args.stackColorsGroup = args.resourceColor.args.stackColorShifts
      args.stackColorsGroup.order = 45
    end
    args.appearanceGroup = appearance
    args.appearance = nil
    args.resourceColor = nil
    args.styleGroup = nil
    args.display.order = 40
    if args.behaviorGroup then args.behaviorGroup.order = 50 end
    args.cueGroup.name = "Cues"
    args.feature = {
      type = "group", name = resource.name, inline = true, order = 0,
      arg = { puiExplicit = true }, args = { enabled = args.enabled },
    }
    args.feature.args.enabled.name = "Enable"
    if definition.cooldownCountSpellIDs then
      args.display.args.showIconCount = {
        type = "toggle", name = "Show count on spell icons", order = 8,
        get = function() return ns.ResourceCounts:GetEnabled(resource.key) end,
        set = function(_, value) ns.ResourceCounts:SetEnabled(resource.key, value) end,
      }
    end
    args.feature.args.enabled.width, args.feature.args.enabled.relWidth = "relative", 0.5
    args.feature.args.visibility = {
      type = "select", name = "Show bar", order = 2, width = "relative", relWidth = 0.5,
      values = { ALWAYS = "Always", COMBAT = "In combat", TARGET = "With a target", COMBAT_OR_TARGET = "In combat or with a target" },
      get = function() return settings.visibilityMode end,
      set = function(_, value)
        settings.visibilityMode = value
        Addon:ApplyOptionsChange("PRD", { secondaryVisibility = true })
      end,
    }
    if definition.activeOverride then
      args.feature.args.visibility.values.ACTIVE = "While " .. resource.name .. " is up"
      args.feature.args.visibility.desc = "While " .. resource.name
        .. " is up hides the bar without the buff. With the Voidform timer on, the bar also stays for all of Voidform."
    end
    args.enabled = nil
    local arranged = PRD_ArrangePresentationArgs(args, "layout", state, resource.key, settings)
    if resource.key == "RUNES" then
      arranged.textGroup.name = "Rune text"
      arranged.textGroup.args.textMode.disabled = function() return settings.behavior.simpleRunes ~= true end
    elseif definition.adapter == "SPELL_COUNT" then
      arranged.textGroup = nil
    end
    if definition.adapter ~= "POWER" or definition.forceContinuous == true then
      arranged.display.args.segmentedMode = nil
    end
    if resource.key == "RUNES" or resource.key == "STAGGER" then
      for _, key in ipairs({ "showDividers", "dividerSize", "dividerColor", "stackTickValues" }) do
        arranged.display.args[key] = nil
      end
    elseif resource.category ~= "TRACKED_EFFECT" then
      arranged.display.args.stackTickValues = nil
    end
    if not definition.auraSpellIDs then
      arranged.display.args.showSpellIcon = nil
      arranged.display.args.iconGap = nil
    end
    if applicationCountdownMax == nil then
      arranged.display.args.showApplicationsRemaining = nil
    end
    if resource.category == "TRACKED_EFFECT" or resource.key == "STAGGER" then
      arranged.display.args.inactiveAlpha = nil
    end
    if not supportsNumericCues then
      for _, key in ipairs({ "desaturateMode", "desaturateThreshold", "glowMode", "glowThreshold", "glowType", "glowColor" }) do
        arranged.cueGroup.args[key] = nil
      end
    end
    if resource.key == "IRONFUR" then
      arranged.display.args.showDividers.disabled = function() return settings.behavior.fillMode == "DURATION" end
      arranged.display.args.stackTickValues.disabled = function() return settings.behavior.fillMode == "DURATION" end
      if arranged.stackColorsGroup then
        arranged.stackColorsGroup.disabled = function() return settings.behavior.fillMode == "DURATION" end
      end
    elseif resource.key == "MAELSTROM_WEAPON" then
      arranged.display.args.stackTickValues.disabled = function() return settings.behavior.fiveBarStyle == true end
      if arranged.stackColorsGroup then
        arranged.stackColorsGroup.disabled = function() return settings.behavior.fiveBarStyle == true end
      end
    end
    if not stackColorThresholds then
      arranged.stackColorsGroup = nil
      arranged.stackRecolorCdmNotice = nil
    end
    if next(arranged.display.args) == nil then arranged.display = nil end
    arranged.feature.name = "Visibility"
    for key, group in pairs(PRD_BuildCommonBarArgs(state, resource.key)) do arranged[key] = group end
    return PRD_ArrangeSettingsSections(arranged)
  end

  local function PRD_BuildSpecResourceArgs(activeResource, buildAll)
    local state = GetPRDState()
    if not state then
      return {
        unavailable = {
          type = "description", name = "Resource Display is not available yet.", order = 1,
        },
      }
    end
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
    local function GetConfig()
      return PRD.db.profile.swingTimer
    end

    local function SetOption(key, value)
      GetConfig()[key] = value
      Addon:ApplyOptionsChange("PRD", { layout = true, mover = key == "detached" })
    end

    local function Range(key, name, order, minimum, maximum, disabled, step)
      return {
        type = "range", name = name, order = order,
        min = minimum, max = maximum, step = step or 1, disabled = disabled,
        get = function() return GetConfig()[key] end,
        set = function(_, value) SetOption(key, value) end,
      }
    end

    local function Color(key, name, order)
      return {
        type = "color", name = name, order = order, hasAlpha = true,
        get = function() return unpack(GetConfig()[key]) end,
        set = function(_, r, g, b, a) SetOption(key, { r, g, b, a }) end,
      }
    end

    local function CountdownHidden()
      return not GetConfig().showCountdown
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
      height = Range("height", "Bar height", 2, 4, 40),
      detached = {
        type = "toggle", name = "Detach swing timer", order = 3,
        desc = "Gives the swing timer its own mover and width.",
        get = function() return GetConfig().detached end,
        set = function(_, value) SetOption("detached", value) end,
      },
      width = Range("width", "Detached width", 4, 120, 600, function()
        return not GetConfig().detached
      end),
      texture = {
        type = "select", dialogControl = "LSM30_Statusbar", name = "Texture", order = 5,
        values = function() return OptionsUtil.BuildStatusbarValues(false) end,
        get = function() return GetConfig().texture end,
        set = function(_, value) SetOption("texture", value) end,
      },
      mainHandColor = Color("mainHandColor", "Main hand color", 6),
      offHandColor = Color("offHandColor", "Off hand color", 7),
      rangedColor = Color("rangedColor", "Ranged color", 8),
      borderSize = Range("borderSize", "Border size", 9, 0, 12),
      borderColor = Color("borderColor", "Border color", 10),
      showCountdown = {
        type = "toggle", name = "Show countdown", order = 11,
        get = function() return GetConfig().showCountdown end,
        set = function(_, value) SetOption("showCountdown", value) end,
      },
      font = {
        type = "select", dialogControl = "LSM30_Font", name = "Countdown font", order = 12,
        values = OptionsUtil.BuildFontValues,
        disabled = CountdownHidden,
        get = function() return OptionsUtil.ResolveFontKey(GetConfig().font, false) end,
        set = function(_, value) SetOption("font", value) end,
      },
      fontSize = Range("fontSize", "Countdown font size", 13, 6, 32, CountdownHidden),
      showWindup = {
        type = "toggle", name = "Show ranged wind-up zone", order = 14,
        desc = "Marks when to stop moving for Auto Shot or wand Shoot.",
        get = function() return GetConfig().showWindup end,
        set = function(_, value) SetOption("showWindup", value) end,
      },
      windupLead = Range("windupLead", "Wind-up lead time (sec)", 15, 0.1, 1, function()
        return not GetConfig().showWindup
      end, 0.05),
      highlightQueuedAttack = ns.PRDSwingTimer.hasQueuedAttack and {
        type = "toggle", name = "Highlight queued melee attacks", order = 16,
        get = function() return GetConfig().highlightQueuedAttack end,
        set = function(_, value) SetOption("highlightQueuedAttack", value) end,
      } or nil,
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

  Clamp = P:Def("Clamp", Clamp)
  ns.Modules.PRD.EnsurePrimaryResourceSettings = P:Def(
    "EnsurePrimaryResourceSettings",
    ns.Modules.PRD.EnsurePrimaryResourceSettings
  )
  ns.Modules.PRD.NormalizeProfile = P:Def(
    "NormalizeProfile",
    ns.Modules.PRD.NormalizeProfile
  )
  ns.PRDPreview.MarkDirty = P:Def("Preview.MarkDirty", ns.PRDPreview.MarkDirty)
