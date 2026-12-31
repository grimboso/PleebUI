local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local AbilityLayout = {}
ns.PCMAbilityLayout = AbilityLayout

local AuraLayout = {}
ns.PCMAuraLayout = AuraLayout

local _G = _G
local CreateFrame = _G.CreateFrame
local ipairs = _G.ipairs
local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min

local Round = ns.Pixel.Round

local ABILITY_VIEWERS = {
  "EssentialCooldownViewer",
  "UtilityCooldownViewer",
}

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

local registeredViewers = {}
local abilityQueue

local Clamp = ns.Util.Clamp

-- Collects layout requests, so a viewer is laid out once per frame at most.
local function CreateLayoutQueue(viewerOrder, FlushViewer)
  local pending = {}
  local frame = CreateFrame("Frame")
  frame:Hide()

  local queue = {}

  function queue.Request(viewerKey)
    pending[viewerKey] = true
    frame:Show()
  end

  function queue.Cancel(viewerKey)
    pending[viewerKey] = nil
  end

  function queue.Flush()
    for _, viewerKey in ipairs(viewerOrder) do
      if pending[viewerKey] then
        pending[viewerKey] = nil
        FlushViewer(viewerKey)
      end
    end
  end

  frame:SetScript("OnUpdate", function()
    frame:Hide()
    queue.Flush()
  end)
  return queue
end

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

function AbilityLayout:ApplyPlan(container, records, plan)
  container:SetSize(plan.width, plan.height)

  for index, item in ipairs(plan.items) do
    local frame = records[index].parts.frame
    frame:SetSize(item.size, item.size)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", container, "CENTER", item.x, item.y)
  end
end

function AbilityLayout:RegisterOwnedViewer(viewerKey, container, sources)
  registeredViewers[viewerKey] = {
    container = container,
    sources = sources,
    lastPlan = nil,
  }
end

function AbilityLayout:UnregisterOwnedViewer(viewerKey)
  registeredViewers[viewerKey] = nil
  abilityQueue.Cancel(viewerKey)
end

function AbilityLayout:GetLastPlan(viewerKey)
  local registration = registeredViewers[viewerKey]
  return registration and registration.lastPlan or nil
end

local function FlushAbilityViewer(viewerKey)
  local registration = registeredViewers[viewerKey]
  if not registration then
    return
  end

  local sources = registration.sources
  local style = sources.getResolvedStyle(viewerKey)
  if not style then
    return
  end

  local records = sources.getOrderedRecords(viewerKey)
  local plan = AbilityLayout:Plan(viewerKey, #records, style)
  AbilityLayout:ApplyPlan(registration.container, records, plan)
  registration.lastPlan = plan
  sources.layoutApplied(viewerKey, plan)
end

abilityQueue = CreateLayoutQueue(ABILITY_VIEWERS, FlushAbilityViewer)

function AbilityLayout:RequestLayout(viewerKey)
  if not registeredViewers[viewerKey] then
    return
  end

  abilityQueue.Request(viewerKey)
end

local BUFF_ICON_VIEWER = "BuffIconCooldownViewer"
local BUFF_BAR_VIEWER = "BuffBarCooldownViewer"

local registeredAuraViewers = {}
local auraQueue

local function ResolveIconStyle(style)
  local size = Clamp(Round(style.iconSize), 12, 86)
  local spacing = Clamp(Round(style.spacing), 0, 128)
  local columns = Clamp(math_floor(style.columns), 0, 40)
  local growth = style.growth
  if growth ~= "LEFT" and growth ~= "RIGHT" then
    growth = "CENTER"
  end
  return size, spacing, columns, growth
end

local function PlanIcons(frames, style)
  local size, spacing, columns, growth = ResolveIconStyle(style)
  local count = #frames
  local plan = { width = 1, height = 1, items = {} }
  if count == 0 then
    return plan
  end

  local rowLimit = columns > 0 and columns or count
  local rowCount = math_ceil(count / rowLimit)
  local widestRow = math_min(count, rowLimit)
  plan.width = math_max(1, widestRow * size + (widestRow - 1) * spacing)
  plan.height = math_max(1, rowCount * size + (rowCount - 1) * spacing)

  local itemIndex = 1
  local topY = ((rowCount - 1) * (size + spacing)) / 2
  for row = 1, rowCount do
    local rowItems = math_min(rowLimit, count - itemIndex + 1)
    local direction = growth == "LEFT" and -1 or 1
    local startX
    if growth == "CENTER" then
      local rowWidth = rowItems * size + (rowItems - 1) * spacing
      startX = -(rowWidth / 2) + (size / 2)
    else
      startX = 0
    end

    for column = 1, rowItems do
      plan.items[itemIndex] = {
        frame = frames[itemIndex],
        x = Round(startX + ((column - 1) * (size + spacing) * direction)),
        y = Round(topY - ((row - 1) * (size + spacing))),
        width = size,
        height = size,
      }
      itemIndex = itemIndex + 1
    end
  end
  return plan
end

local function ResolveBarGeometry(style)
  local vertical = style.orientation == "VERTICAL"
  local length = Clamp(Round(style.width), 120, 500)
  local thickness = Clamp(Round(style.height), 8, 40)
  local spacing = Clamp(Round(style.rowSpacing), -20, 40)
  local width = vertical and thickness or length
  local height = vertical and length or thickness
  local growth = style.growthDirection
  if vertical then
    growth = growth == "LEFT" and "LEFT" or "RIGHT"
  else
    growth = growth == "UP" and "UP" or "DOWN"
  end
  return vertical, width, height, spacing, growth
end

local function PlanBars(frames, style)
  local vertical, width, height, spacing, growth = ResolveBarGeometry(style)
  local count = #frames
  local plan = { width = 1, height = 1, items = {} }
  if count == 0 then
    return plan
  end

  if vertical then
    plan.width = count * width + (count - 1) * spacing
    plan.height = height
  else
    plan.width = width
    plan.height = count * height + (count - 1) * spacing
  end

  for index = 1, count do
    local x = 0
    local y = 0
    local point
    if vertical then
      local direction = growth == "LEFT" and -1 or 1
      x = (index - 1) * (width + spacing) * direction
      point = growth == "LEFT" and "TOPRIGHT" or "TOPLEFT"
    else
      local direction = growth == "UP" and 1 or -1
      y = (index - 1) * (height + spacing) * direction
      point = growth == "UP" and "BOTTOMLEFT" or "TOPLEFT"
    end
    plan.items[index] = {
      frame = frames[index],
      point = point,
      x = Round(x),
      y = Round(y),
      width = width,
      height = height,
    }
  end
  return plan
end

local function ApplyAuraPlan(container, plan)
  container:SetSize(math_max(1, Round(plan.width)), math_max(1, Round(plan.height)))
  for index = 1, #plan.items do
    local item = plan.items[index]
    local frame = item.frame
    frame:SetSize(item.width, item.height)
    frame:ClearAllPoints()
    local point = item.point or "CENTER"
    frame:SetPoint(point, container, point, item.x, item.y)
  end
end

local function FlushAuraViewer(viewerKey)
  local registration = registeredAuraViewers[viewerKey]
  if not registration then
    return
  end

  local frames = registration.getFrames()
  local style = registration.getStyle()
  local plan
  if viewerKey == BUFF_ICON_VIEWER then
    plan = PlanIcons(frames, style)
  else
    plan = PlanBars(frames, style)
  end
  ApplyAuraPlan(registration.container, plan)
  registration.lastPlan = plan
  if registration.onApplied then
    registration.onApplied(plan)
  end
end

function AuraLayout:RegisterViewer(viewerKey, container, getFrames, getStyle, onApplied)
  if viewerKey ~= BUFF_ICON_VIEWER and viewerKey ~= BUFF_BAR_VIEWER then
    return
  end
  registeredAuraViewers[viewerKey] = {
    container = container,
    getFrames = getFrames,
    getStyle = getStyle,
    onApplied = onApplied,
  }
end

function AuraLayout:UnregisterViewer(viewerKey)
  registeredAuraViewers[viewerKey] = nil
  auraQueue.Cancel(viewerKey)
end

function AuraLayout:GetLastPlan(viewerKey)
  local registration = registeredAuraViewers[viewerKey]
  return registration and registration.lastPlan or nil
end

auraQueue = CreateLayoutQueue({ BUFF_ICON_VIEWER, BUFF_BAR_VIEWER }, FlushAuraViewer)

function AuraLayout:RequestLayout(viewerKey)
  if not registeredAuraViewers[viewerKey] then
    return
  end
  auraQueue.Request(viewerKey)
end

function AuraLayout:Flush()
  auraQueue.Flush()
end

local P = select(1, ns.Pleebug:DropIn(AbilityLayout, { name = "PCM", bucket = "ViewerLayout" }, AuraLayout))
AbilityLayout.Plan = P:Def("AbilityLayout:Plan", AbilityLayout.Plan)
AbilityLayout.ApplyPlan = P:Def("AbilityLayout:ApplyPlan", AbilityLayout.ApplyPlan)
AbilityLayout.RegisterOwnedViewer = P:Def("AbilityLayout:RegisterOwnedViewer", AbilityLayout.RegisterOwnedViewer)
AbilityLayout.UnregisterOwnedViewer = P:Def("AbilityLayout:UnregisterOwnedViewer", AbilityLayout.UnregisterOwnedViewer)
AbilityLayout.GetLastPlan = P:Def("AbilityLayout:GetLastPlan", AbilityLayout.GetLastPlan)
AbilityLayout.RequestLayout = P:Def("AbilityLayout:RequestLayout", AbilityLayout.RequestLayout)
AuraLayout.RegisterViewer = P:Def("AuraLayout:RegisterViewer", AuraLayout.RegisterViewer)
AuraLayout.UnregisterViewer = P:Def("AuraLayout:UnregisterViewer", AuraLayout.UnregisterViewer)
AuraLayout.GetLastPlan = P:Def("AuraLayout:GetLastPlan", AuraLayout.GetLastPlan)
AuraLayout.RequestLayout = P:Def("AuraLayout:RequestLayout", AuraLayout.RequestLayout)
AuraLayout.Flush = P:Def("AuraLayout:Flush", AuraLayout.Flush)
