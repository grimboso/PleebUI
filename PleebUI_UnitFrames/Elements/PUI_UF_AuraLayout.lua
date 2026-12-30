local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local AuraLayout = {}
ns.UFAuraLayout = AuraLayout

local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min

local Round = ns.Pixel.Round

function AuraLayout.ResolveAttachTarget(frame, attachTo)
  if attachTo == "HEALTH" then
    return frame.Health
  elseif attachTo == "POWER" then
    return frame.Power:IsShown() and frame.Power or frame
  end

  return frame
end

function AuraLayout.ResolveIconSize(healthHeight, display)
  if not display.autoIconSize then
    return display.iconSize
  end

  healthHeight = math_max(1, healthHeight)

  if display.autoIconSizeMode == "HEALTH" then
    return healthHeight
  end

  local size = math_floor(healthHeight * 0.62 + 0.5)

  if size < 18 then
    return 18
  elseif size > 30 then
    return 30
  end

  return size
end

function AuraLayout.ResolveDisplayMetrics(frameWidth, healthHeight, scale, grouped, display)
  local rawSize = math_max(1, AuraLayout.ResolveIconSize(healthHeight, display))
  local rawSpacing = display.spacing
  local size = math_max(Round(1), Round(rawSize * scale))
  local spacing = math_max(0, Round(rawSpacing * scale))
  local maxIcons = display.displayType == "slot" and 1 or display.maxIcons
  local iconsPerLine

  if grouped then
    iconsPerLine = maxIcons
  else
    local rawMaximumLineSize = math_max(rawSize, frameWidth)

    iconsPerLine = math_max(
      1,
      math_floor((rawMaximumLineSize + rawSpacing) / (rawSize + rawSpacing))
    )
    iconsPerLine = math_min(iconsPerLine, maxIcons)
  end

  local maximumLineSize = size * iconsPerLine + spacing * (iconsPerLine - 1)

  return {
    size = size,
    spacing = spacing,
    maxIcons = maxIcons,
    maximumLineSize = maximumLineSize,
    iconsPerLine = iconsPerLine,
    lineCount = math_ceil(maxIcons / iconsPerLine),
    growthX = display.growthX == "LEFT" and "LEFT" or "RIGHT",
    growthY = display.growthY == "UP" and "UP" or "DOWN",
  }
end

-- Size of one aura button. frameWidth and frameHeight are already scaled, the saved bar sizes are not.
function AuraLayout.ResolveButtonSize(look, iconSize, frameWidth, frameHeight, scale)
  if look.showAs == "BAR" then
    local length = look.barMatchFrame and (look.barVertical and frameHeight or frameWidth)
      or look.barLength * scale
    length = math_max(Round(1), Round(length))
    local thickness = math_max(Round(1), Round(look.barThickness * scale))

    if look.barVertical then
      return thickness, length
    end
    return length, thickness
  elseif look.showAs == "GLOW" or look.showAs == "HEALTH" then
    return Round(frameWidth), Round(frameHeight)
  end

  return iconSize, iconSize
end

function AuraLayout.GetSyntheticDisplayIconCount(display, maximum)
  if display.specialType ~= "DEFENSIVES_EXTERNALS" then
    return maximum
  end

  local count = 0

  if display.showDefensives ~= false then
    count = count + 1
  end

  if display.showExternals ~= false then
    count = count + 1
  end

  return math_min(maximum, count)
end

function AuraLayout.GetSyntheticDisplayAnchorOffset(metrics, display, anchorPoint, iconCount)
  if display.specialType ~= "DEFENSIVES_EXTERNALS" or anchorPoint ~= "CENTER" then
    return 0, 0
  end

  if iconCount == 0 then
    return 0, 0
  end

  local iconsInFirstLine = math_min(iconCount, metrics.iconsPerLine)
  local lineWidth = metrics.size * iconsInFirstLine
    + metrics.spacing * math_max(0, iconsInFirstLine - 1)
  local xOffset = (lineWidth - metrics.size) * 0.5

  if metrics.growthX == "RIGHT" then
    xOffset = -xOffset
  end

  return Round(xOffset), 0
end

function AuraLayout.GetIconOffset(metrics, index)
  local column = (index - 1) % metrics.iconsPerLine
  local row = math_floor((index - 1) / metrics.iconsPerLine)
  local xDirection = metrics.growthX == "LEFT" and -1 or 1
  local yDirection = metrics.growthY == "UP" and 1 or -1
  local step = metrics.size + metrics.spacing

  return column * step * xDirection, row * step * yDirection
end

local P = select(1, ns.Pleebug:DropIn(AuraLayout, { name = "UnitFrames.AuraLayout" }))
AuraLayout.ResolveAttachTarget = P:Def("AuraLayout.ResolveAttachTarget", AuraLayout.ResolveAttachTarget)
AuraLayout.ResolveIconSize = P:Def("AuraLayout.ResolveIconSize", AuraLayout.ResolveIconSize)
AuraLayout.ResolveDisplayMetrics = P:Def("AuraLayout.ResolveDisplayMetrics", AuraLayout.ResolveDisplayMetrics)
AuraLayout.ResolveButtonSize = P:Def("AuraLayout.ResolveButtonSize", AuraLayout.ResolveButtonSize)
AuraLayout.GetSyntheticDisplayIconCount = P:Def(
  "AuraLayout.GetSyntheticDisplayIconCount",
  AuraLayout.GetSyntheticDisplayIconCount
)
AuraLayout.GetSyntheticDisplayAnchorOffset = P:Def(
  "AuraLayout.GetSyntheticDisplayAnchorOffset",
  AuraLayout.GetSyntheticDisplayAnchorOffset
)
AuraLayout.GetIconOffset = P:Def("AuraLayout.GetIconOffset", AuraLayout.GetIconOffset)
