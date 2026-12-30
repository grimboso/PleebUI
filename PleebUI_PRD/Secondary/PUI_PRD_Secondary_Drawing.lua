local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

-- Drawing shared by the live resource bars and the options preview.
local M = ns.Modules.PRD
local Secondary = ns.PRDSecondary
local Pixel = ns.Pixel
local BarWidget = ns.BarWidget
local Glow = ns.Glow
local P = ns.Pleebug:DropIn({}, { name = "PRD_Secondary_Drawing" })

local PLAYER_CLASS = select(2, UnitClass("player"))
local PARTIAL_SHADE = 0.75

local STAGGER_SEVERITIES = {
  { label = "LOW", color = { 0, 1, 0, 1 } },
  { label = "MED", color = { 1, 1, 0, 1 } },
  { label = "HIGH", color = { 1, 0, 0, 1 } },
}

function Secondary.ResolveResourceColor(config, definition)
  if config.useCustomColor then
    return unpack(config.customColor)
  elseif config.useClassColor then
    local color = RAID_CLASS_COLORS[PLAYER_CLASS]
    return color.r, color.g, color.b, 1
  elseif config.useBlizzardPowerColor and definition.defaultColorBySpec then
    return unpack(config.defaultColor)
  elseif config.useBlizzardPowerColor then
    return ns.Util.UnpackColor(PowerBarColor[definition.colorToken or definition.token], config.defaultColor)
  end
  return 1, 1, 1, 1
end

function Secondary.ShadePartial(r, g, b)
  return r * PARTIAL_SHADE, g * PARTIAL_SHADE, b * PARTIAL_SHADE
end

function Secondary.SetBarColor(statusBar, r, g, b, a)
  if statusBar.colorR == r and statusBar.colorG == g and statusBar.colorB == b and statusBar.colorA == a then
    return
  end
  statusBar.colorR, statusBar.colorG, statusBar.colorB, statusBar.colorA = r, g, b, a
  statusBar:SetStatusBarColor(r, g, b, a)
end

function Secondary.GetStaggerSeverity(behavior, percentage)
  if percentage >= behavior.redThreshold then
    return STAGGER_SEVERITIES[3]
  elseif percentage >= behavior.yellowThreshold then
    return STAGGER_SEVERITIES[2]
  end
  return STAGGER_SEVERITIES[1]
end

-- Purifying Brew clears half of the Stagger, but at least 8% of maximum health.
local PURIFY_SHARE = 0.5
local PURIFY_MINIMUM_HEALTH = 0.08

local function EnsurePurifyPreview(status)
  local preview = status.purifyPreview
  if not preview then
    -- The invisible fill ends where the Stagger would end after the cast.
    preview = CreateFrame("StatusBar", nil, status)
    preview:SetAllPoints(status)
    preview:SetFrameLevel(status:GetFrameLevel() + 1)
    preview:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    preview:GetStatusBarTexture():SetAlpha(0)
    preview.cleared = preview:CreateTexture(nil, "ARTWORK")
    status.purifyPreview = preview
  end

  local fill = status:GetStatusBarTexture()
  if preview.fill ~= fill then
    preview.fill = fill
    preview.cleared:ClearAllPoints()
    preview.cleared:SetPoint("TOPLEFT", preview:GetStatusBarTexture(), "TOPRIGHT")
    preview.cleared:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  end
  return preview
end

-- Marks the part of the fill that Purifying Brew would clear. barMaximum is the value of a full bar.
function Secondary.UpdatePurifyPreview(status, behavior, stagger, barMaximum, maxHealth)
  if not behavior.showPurifyPreview or issecretvalue(maxHealth) then
    if status.purifyPreview then
      status.purifyPreview:Hide()
    end
    return
  end

  local preview = EnsurePurifyPreview(status)
  preview.cleared:SetColorTexture(unpack(behavior.purifyColor))
  if issecretvalue(stagger) then
    -- Half of a secret value is drawn by doubling the range. The minimum is left out here.
    preview:SetMinMaxValues(0, barMaximum / PURIFY_SHARE)
    preview:SetValue(stagger)
    preview:Show()
    return
  end

  local cleared = math.max(stagger * PURIFY_SHARE, maxHealth * PURIFY_MINIMUM_HEALTH)
  preview:SetMinMaxValues(0, barMaximum)
  preview:SetValue(math.max(0, stagger - cleared))
  preview:SetShown(stagger > 0)
end
Secondary.UpdatePurifyPreview = P:Def("UpdatePurifyPreview", Secondary.UpdatePurifyPreview)

local function ThresholdMatches(mode, value, threshold)
  if mode == "BELOW" then
    return value < threshold
  elseif mode == "AT_OR_ABOVE" then
    return value >= threshold
  end
  return false
end

local function CanCompareCue(config, current)
  return config.supportsNumericCues and current ~= nil and not issecretvalue(current)
end

function Secondary.ResolveResourceCueColor(config, current, r, g, b, a)
  local cues = config.cues
  if cues.desaturateMode ~= "NONE"
    and CanCompareCue(config, current)
    and ThresholdMatches(cues.desaturateMode, current, cues.desaturateThreshold)
  then
    local gray = r * 0.2126 + g * 0.7152 + b * 0.0722
    return gray, gray, gray, a
  end
  return r, g, b, a
end

function Secondary.HideThresholdGlow(frame)
  if frame._puiThresholdGlow then
    Glow.Hide(frame._puiThresholdGlow)
  end
end

function Secondary.UpdateResourceThresholdCue(frame, config, current)
  local cues = config.cues
  if cues.glowMode == "NONE"
    or not CanCompareCue(config, current)
    or not ThresholdMatches(cues.glowMode, current, cues.glowThreshold)
  then
    Secondary.HideThresholdGlow(frame)
    return
  end

  frame._puiThresholdGlow = frame._puiThresholdGlow or Glow.Attach(frame, 8)
  Glow.Show(frame._puiThresholdGlow, cues.glowType, cues.glowColor, cues.glowDesign)
end

function Secondary.ApplyResourceFont(text, config)
  local path, flags, size = M.ResolveTextFont(config.font)
  local key = path .. "|" .. flags .. "|" .. size
  if text._puiFontAppliedKey ~= key then
    text._puiFontAppliedKey = key
    ns.Theme.SetRuntimeFont(text, path, size, flags)
  end
end

function Secondary.StyleResourceText(text, config)
  Secondary.ApplyResourceFont(text, config)
  text:SetJustifyH("CENTER")
  text:SetTextColor(1, 1, 1, 1)
  text:SetShadowOffset(1, -1)
  text:SetShadowColor(0, 0, 0, 1)
end

function Secondary.AnchorTimerText(text, parent, position)
  local offset = position == "LEFT" and 2 or position == "RIGHT" and -2 or 0
  text:ClearAllPoints()
  text:SetPoint(position, parent, position, offset, 0)
end

function Secondary.ShouldShowApplicationCountdown(config)
  return config.showApplicationsRemaining and config.text.showNumber and config.text.mode ~= "HIDE"
end

function Secondary.FormatApplicationCountdown(config, remaining)
  if config.text.mode == "BOTH" then
    return remaining .. " / " .. config.applicationCountdownMax
  end
  return tostring(remaining)
end

-- Returns nil when the text is hidden.
function Secondary.FormatResourceText(config, current, maximum, displayCurrent, displayMaximum)
  local mode = config.text.mode
  if not config.text.showNumber or mode == "HIDE" then
    return nil
  end

  displayCurrent = displayCurrent or current
  if mode == "BOTH" then
    return displayCurrent .. " / " .. (displayMaximum or maximum)
  elseif mode == "CURP" or mode == "PCT" then
    local percentage = maximum > 0 and current / maximum * 100 or 0
    local text = math.floor(percentage + 0.5) .. "%"
    return mode == "CURP" and displayCurrent .. " / " .. text or text
  end
  return tostring(displayCurrent)
end

function Secondary.GetBorderThickness(borderSize, height)
  local maximum = Pixel.Round(math.max(0, (height - Pixel.GetOnePixel()) * 0.5))
  return math.min(Pixel.Round(ns.Util.Clamp(borderSize, 0, 12)), maximum)
end

function Secondary.GetDividerSize(config)
  return math.max(Pixel.Round(config.dividerSize), Pixel.GetOnePixel())
end

function Secondary.GetResourceTickValues(config, maximum)
  if not config.showDividers or maximum <= 1 then
    return nil
  end

  local pattern = config.stackTickValues
  local values = {}
  if pattern:upper():find("ALL", 1, true) then
    for value = 1, maximum - 1 do
      values[#values + 1] = value
    end
  else
    local seen = {}
    for token in pattern:gmatch("[^,]+") do
      local value = tonumber(token:match("^%s*(.-)%s*$"))
      if value then
        value = math.floor(value + 0.5)
        if value > 0 and value < maximum and not seen[value] then
          seen[value] = true
          values[#values + 1] = value
        end
      end
    end
    table.sort(values)
  end
  return #values > 0 and values or nil
end

function Secondary.HideDividers(owner)
  if owner.dividerFrame then
    owner.dividerFrame:Hide()
  end
end

-- The owner keeps the divider frame and its textures. Dividers follow the segments when there are any.
function Secondary.LayoutDividers(owner, parent, config, maximum, frameLevel, segments)
  local values = Secondary.GetResourceTickValues(config, maximum)
  local width = parent:GetWidth()
  if not values or width <= 0 then
    Secondary.HideDividers(owner)
    return
  end

  local frame = owner.dividerFrame
  if not frame then
    frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    frame:EnableMouse(false)
    owner.dividerFrame = frame
    owner.dividers = {}
  end
  frame:SetFrameLevel(frameLevel)
  frame:Show()

  local dividers = owner.dividers
  local size = Secondary.GetDividerSize(config)
  local r, g, b, a = unpack(config.dividerColor)
  for index = 1, #values do
    local divider = dividers[index]
    if not divider then
      divider = frame:CreateTexture(nil, "OVERLAY", nil, 7)
      dividers[index] = divider
    end

    local value = values[index]
    divider:SetColorTexture(r, g, b, a)
    divider:SetWidth(size)
    divider:ClearAllPoints()
    if segments then
      divider:SetPoint("TOPLEFT", segments[value], "TOPRIGHT", -size / 2, 0)
      divider:SetPoint("BOTTOMLEFT", segments[value], "BOTTOMRIGHT", -size / 2, 0)
    else
      local x = width * value / maximum - size / 2
      divider:SetPoint("TOPLEFT", frame, "TOPLEFT", x, 0)
      divider:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, 0)
    end
    divider:Show()
  end
  for index = #values + 1, #dividers do
    dividers[index]:Hide()
  end
end

-- Left and bottom are the normal start of a status bar.
function Secondary.SetFillDirection(statusBar, direction)
  statusBar:SetOrientation((direction == "TTB" or direction == "BTT") and "VERTICAL" or "HORIZONTAL")
  statusBar:SetReverseFill(direction == "RTL" or direction == "TTB")
end

-- Works for status bars and for plain frames. Every segment gets whole pixels.
function Secondary.LayoutSegments(segments, count, parent, gap)
  local onePixel = Pixel.GetOnePixel()
  local width = parent:GetWidth()
  if width <= 0 then
    return
  end

  local pixels = math.max(count, math.floor((width - gap * (count - 1)) / onePixel + 0.5))
  local base = math.floor(pixels / count)
  local extra = pixels - base * count
  local left = 0
  for index = 1, count do
    local segment = segments[index]
    local segmentWidth = (base + (index <= extra and 1 or 0)) * onePixel
    segment:ClearAllPoints()
    segment:SetPoint("TOPLEFT", parent, "TOPLEFT", left, 0)
    segment:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left, 0)
    segment:SetWidth(segmentWidth)
    left = left + segmentWidth + gap
  end
end

function Secondary.GetSegmentGap(config)
  if config.behavior.fiveBarStyle then
    return config.showDividers and Secondary.GetDividerSize(config) or 0
  end
  return Pixel.Round(config.segmentGap)
end

local function CreateTimerParts(segment)
  local glow = segment:CreateTexture(nil, "OVERLAY")
  glow:SetAllPoints(segment)
  glow:SetBlendMode("ADD")
  segment.glow = glow
  segment.glowBase = 0

  local group = glow:CreateAnimationGroup()
  local animation = group:CreateAnimation("Alpha")
  animation:SetOrder(1)
  animation:SetSmoothing("OUT")
  group:SetScript("OnFinished", function()
    glow:SetAlpha(segment.glowBase)
  end)
  segment.glowGroup = group
  segment.glowAnimation = animation

  local text = segment:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  text:SetPoint("CENTER", segment, "CENTER", 0, 0)
  segment.timeText = text
  segment.duration = C_DurationUtil.CreateDuration()
  segment.timeBinding = BarWidget.CreateDurationBinding(text)
end

function Secondary.SetSegmentValue(segment, value)
  if segment.timerActive then
    -- The recharge timer uses its own range.
    segment.timerActive = nil
    segment.value = nil
    segment:SetMinMaxValues(0, 1)
  end
  if segment.value ~= value then
    segment.value = value
    segment:SetValue(value)
  end
end

function Secondary.SetSegmentAlpha(segment, alpha)
  if segment.alpha ~= alpha then
    segment.alpha = alpha
    segment:SetAlpha(alpha)
  end
end

function Secondary.HideSegmentTime(segment)
  if segment.timeShown then
    segment.timeShown = nil
    segment.timeBinding:Disable()
    segment.timeText:SetText("")
    segment.timeText:Hide()
  end
end

function Secondary.StartSegmentTimer(segment, start, duration, fills, showTime)
  segment.duration:SetTimeFromStart(start, duration)
  if fills then
    segment.timerActive = true
    segment:SetTimerDuration(segment.duration)
  else
    Secondary.SetSegmentValue(segment, 0)
  end

  if showTime then
    segment.timeShown = true
    segment.timeBinding:SetDuration(segment.duration)
    segment.timeBinding:Enable()
    segment.timeText:Show()
  else
    Secondary.HideSegmentTime(segment)
  end
end

function Secondary.SetSegmentGlow(segment, alpha)
  segment.glowBase = alpha
  segment.glowGroup:Stop()
  segment.glow:SetAlpha(alpha)
end

-- Brightness added by the completion animation and how long it fades.
function Secondary.GetCompletionGlow(config)
  if config.behavior.completionAnimation == "PULSE" then
    return 0.8, 0.25
  end
  return 0.45, config.fadeGlowDuration
end

function Secondary.SetSegmentGlowColor(segment, r, g, b)
  if segment.glowR ~= r or segment.glowG ~= g or segment.glowB ~= b then
    segment.glowR, segment.glowG, segment.glowB = r, g, b
    segment.glow:SetVertexColor(r, g, b, 1)
  end
end

function Secondary.PlaySegmentGlow(segment, config)
  local strength, duration = Secondary.GetCompletionGlow(config)
  local peak = math.min(1, segment.glowBase + strength)
  local animation = segment.glowAnimation
  segment.glowGroup:Stop()
  animation:SetDuration(duration)
  animation:SetFromAlpha(peak)
  animation:SetToAlpha(segment.glowBase)
  segment.glow:SetAlpha(peak)
  segment.glowGroup:Play()
end

function Secondary.ResetSegment(segment)
  segment.state = nil
  if segment.glow then
    Secondary.HideSegmentTime(segment)
    Secondary.SetSegmentGlow(segment, 0)
  end
  Secondary.SetSegmentValue(segment, 0)
end

function Secondary.PrepareSegments(segments, count, parent, config)
  local texture = BarWidget.ResolveStatusBarTexture(config.texture)
  for index = 1, count do
    local segment = segments[index]
    if not segment then
      segment = CreateFrame("StatusBar", nil, parent)
      segment:SetMinMaxValues(0, 1)
      segment:SetValue(0)
      segment.value = 0
      segment.background = segment:CreateTexture(nil, "BACKGROUND")
      segment.background:SetAllPoints(segment)
      if config.timedSegments then
        CreateTimerParts(segment)
      end
      segments[index] = segment
    end

    segment:SetStatusBarTexture(texture)
    segment:GetStatusBarTexture():SetDrawLayer("ARTWORK")
    segment.colorR = nil
    Secondary.SetSegmentAlpha(segment, 1)
    Secondary.SetFillDirection(segment, config.timedSegments and config.behavior.rechargeDirection or "LTR")

    local background = segment.background
    if config.segmentBackground == "COLOR" then
      background:SetColorTexture(unpack(config.style.bgColor))
    else
      background:SetTexture(texture)
    end
    background:SetAlpha(config.inactiveAlpha)
    background:SetShown(config.segmentBackground ~= "NONE")

    if config.timedSegments then
      segment.glow:SetTexture(texture)
      Secondary.StyleResourceText(segment.timeText, config)
    end
    Secondary.ResetSegment(segment)
    segment:Show()
  end
  Secondary.HideSegments(segments, count)
end

function Secondary.HideSegments(segments, keepCount)
  for index = keepCount + 1, #segments do
    Secondary.ResetSegment(segments[index])
    segments[index]:Hide()
  end
end

for _, name in ipairs({
  "ResolveResourceColor",
  "SetBarColor",
  "ResolveResourceCueColor",
  "UpdateResourceThresholdCue",
  "ApplyResourceFont",
  "StyleResourceText",
  "FormatResourceText",
  "GetResourceTickValues",
  "LayoutDividers",
  "SetFillDirection",
  "LayoutSegments",
  "SetSegmentValue",
  "StartSegmentTimer",
  "PlaySegmentGlow",
  "PrepareSegments",
  "HideSegments",
}) do
  Secondary[name] = P:Def(name, Secondary[name])
end
