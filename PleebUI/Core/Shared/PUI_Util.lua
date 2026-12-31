local _, ns = ...
local Util = {}
ns.Util = Util

local CopyTable = CopyTable
local tonumber = tonumber
local type = type

local WHITE = { 1, 1, 1, 1 }

-- Anything that is not a number counts as the minimum.
function Util.Clamp(value, minimum, maximum)
  value = tonumber(value) or minimum
  if value < minimum then return minimum end
  if value > maximum then return maximum end
  return value
end

-- field is a shared setting definition with min and max, see OptionsUtil.NewBuilder.
function Util.ClampField(value, field)
  return Util.Clamp(value, field.min, field.max)
end

-- Reads { r, g, b, a } and { r = r, g = g, b = b, a = a }. Missing channels come from the fallback, then white.
local function UnpackColor(color, fallback)
  fallback = fallback or WHITE
  if type(color) ~= "table" then
    color = fallback
  end

  return tonumber(color[1] or color.r) or fallback[1] or fallback.r or 1,
    tonumber(color[2] or color.g) or fallback[2] or fallback.g or 1,
    tonumber(color[3] or color.b) or fallback[3] or fallback.b or 1,
    tonumber(color[4] or color.a) or fallback[4] or fallback.a or 1
end
Util.UnpackColor = UnpackColor

function Util.CopyColor(color, fallback)
  return { UnpackColor(color, fallback) }
end

function Util.CopyValue(value)
  return type(value) == "table" and CopyTable(value) or value
end

function Util.CapturePoints(region)
  local points = {}
  for index = 1, region:GetNumPoints() do points[index] = { region:GetPoint(index) } end
  return points
end

function Util.RestorePoints(region, points)
  region:ClearAllPoints()
  for _, point in ipairs(points) do region:SetPoint(unpack(point, 1, 5)) end
end

function Util.CaptureGeometry(region)
  local width, height = region:GetSize()
  return { points = Util.CapturePoints(region), width = width, height = height, scale = region:GetScale() }
end

function Util.RestoreGeometry(region, geometry)
  region:SetScale(geometry.scale)
  region:SetSize(geometry.width, geometry.height)
  Util.RestorePoints(region, geometry.points)
end
