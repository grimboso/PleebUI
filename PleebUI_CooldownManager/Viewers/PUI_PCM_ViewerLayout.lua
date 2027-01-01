local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local AbilityLayout = {}
ns.PCMAbilityLayout = AbilityLayout

local _G = _G
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min

local Round = ns.Pixel.Round

local MIN_ICON_SIZE = 8
local MAX_ICON_SIZE = 96
local MIN_SPACING = -20
local MAX_SPACING = 40
local MIN_FIRST_ROW = 0
local MAX_FIRST_ROW = 40
local MIN_BORDER = 0
local MAX_BORDER = 8
local MIN_FIXED_WIDTH = 1
local MAX_FIXED_WIDTH = 1000

local Clamp = ns.Util.Clamp

local function FloorToPixel(value)
  local onePixel = ns.Pixel.GetOnePixel()
  return math_floor(value / onePixel) * onePixel
end

local function ResolveStyle(resolvedStyle)
  local widthMode = resolvedStyle.widthMode
  return {
    widthMode = widthMode,
    fixedWidth = widthMode == "fixed"
      and Clamp(Round(resolvedStyle.fixedWidth), MIN_FIXED_WIDTH, MAX_FIXED_WIDTH) or nil,
    iconSize = Clamp(Round(resolvedStyle.iconSize), MIN_ICON_SIZE, MAX_ICON_SIZE),
    spacing = Clamp(Round(resolvedStyle.spacing), MIN_SPACING, MAX_SPACING),
    firstRowLimit = Clamp(math_floor(resolvedStyle.firstRowLimit), MIN_FIRST_ROW, MAX_FIRST_ROW),
    rowGrowth = resolvedStyle.rowGrowth,
    borderThickness = Clamp(Round(resolvedStyle.borderThickness), MIN_BORDER, MAX_BORDER),
  }
end

function AbilityLayout:Plan(viewerKey, count, resolvedStyle)
  local style = ResolveStyle(resolvedStyle)

  local plan = {
    viewerKey = viewerKey,
    width = 1,
    height = 1,
    items = {},
  }

  if count == 0 then
    return plan
  end

  local row1Count
  if style.firstRowLimit == 0 then
    row1Count = count
  else
    row1Count = math_min(style.firstRowLimit, count)
  end

  local row2Count = math_max(count - row1Count, 0)

  local row1Size = style.iconSize
  if style.widthMode == "fixed" then
    row1Size = FloorToPixel(
      (style.fixedWidth - ((row1Count - 1) * style.spacing)) / row1Count
    )
  end
  if row1Size < 1 then
    row1Size = 1
  end

  local row2Size = row1Size
  if row2Count > 0 and style.widthMode == "fixed" then
    local row2Fitted = (
      style.fixedWidth - ((row2Count - 1) * style.spacing)
    ) / row2Count
    row2Size = math_min(row1Size, FloorToPixel(row2Fitted))
    if row2Size < 1 then
      row2Size = 1
    end
  end

  local row1Width = (row1Count * row1Size)
    + ((row1Count - 1) * style.spacing)
  local row2Width = row2Count > 0
    and ((row2Count * row2Size) + ((row2Count - 1) * style.spacing))
    or 0

  local contentWidth
  if style.widthMode == "fixed" then
    contentWidth = style.fixedWidth
  else
    contentWidth = math_max(row1Width, row2Width, row1Size)
  end

  local contentHeight = row1Size
  if row2Count > 0 then
    contentHeight = contentHeight + style.spacing + row2Size
  end

  local borderPad = style.borderThickness * 2
  local containerWidth = math_max(1, Round(contentWidth + borderPad))
  local containerHeight = math_max(1, Round(contentHeight + borderPad))

  local row1Y = (containerHeight / 2) - (row1Size / 2)
  local row2Y = row1Y - (row1Size / 2) - style.spacing - (row2Size / 2)

  if row2Count > 0 and style.rowGrowth == "UP" then
    row1Y = -(containerHeight / 2) + (row1Size / 2)
    row2Y = row1Y + (row1Size / 2) + style.spacing + (row2Size / 2)
  end

  local row1StartX = -(row1Width / 2) + (row1Size / 2)
  for index = 1, row1Count do
    plan.items[index] = {
      x = Round(row1StartX + ((index - 1) * (row1Size + style.spacing))),
      y = Round(row1Y),
      size = row1Size,
    }
  end

  if row2Count > 0 then
    local row2StartX = -(row2Width / 2) + (row2Size / 2)
    for column = 1, row2Count do
      local index = row1Count + column
      plan.items[index] = {
        x = Round(row2StartX + ((column - 1) * (row2Size + style.spacing))),
        y = Round(row2Y),
        size = row2Size,
      }
    end
  end

  plan.width = containerWidth
  plan.height = containerHeight
  return plan
end

local P = select(1, ns.Pleebug:DropIn(AbilityLayout, { name = "PCM", bucket = "ViewerLayout" }))
AbilityLayout.Plan = P:Def("AbilityLayout:Plan", AbilityLayout.Plan)
