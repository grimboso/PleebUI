
-- File: PUI_UF_Layout.lua
-- Purpose: Shared UnitFrames layout resolution helpers.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local Layout = {}
ns.UFLayout = Layout

local _G = _G
local math_floor = _G.math.floor
local math_min = _G.math.min
local Round = ns.Pixel.Round

function Layout.GetRaidMainFrameSize(db)
  return Round(db.width), Round(db.height)
end

function Layout.GetRaidMaxAllowedGroups()
  return 8
end

function Layout.GetRaidEffectiveNumGroups(db)
  local numGroups = math_min(Layout.GetRaidMaxAllowedGroups(), math_floor(db.numGroups + 0.5))
  if numGroups < 1 then
    numGroups = 1
  end

  return numGroups
end

function Layout.IsLockedGroupLayout(db)
  return db.lockMembersToGroup ~= false
end

function Layout.GetGroupSortOrientation(db)
  return db.groupSortOrientation == "VERTICAL" and "VERTICAL" or "HORIZONTAL"
end

function Layout.GetRaidDisplayGridDimensions(db)
  if Layout.IsLockedGroupLayout(db) then
    local numGroups = Layout.GetRaidEffectiveNumGroups(db)
    local orientation = Layout.GetGroupSortOrientation(db)

    if orientation == "VERTICAL" then
      return numGroups, 5
    end

    return 5, numGroups
  end

  local numGroups = Layout.GetRaidEffectiveNumGroups(db)
  local unitsPerColumn = math_min(5, db.unitsPerColumn)

  return numGroups, unitsPerColumn
end

function Layout.GetRaidConfiguredHeaderBounds(db, opts)
  local groupLabelHeight = Round(opts.groupLabelHeight)
  local groupSideLabelWidth = Round(opts.groupSideLabelWidth)
  local groupSideLabelOffset = Round(opts.groupSideLabelOffset)

  if Layout.IsLockedGroupLayout(db) then
    local numGroups = Layout.GetRaidEffectiveNumGroups(db)
    local orientation = Layout.GetGroupSortOrientation(db)
    local width, height = Layout.GetRaidMainFrameSize(db)
    local rowSpacing = Round(db.rowSpacing)
    local columnSpacing = Round(db.columnSpacing)
    local horizontalSpacing = columnSpacing
    local verticalSpacing = rowSpacing
    local groupSpacing = Round(db.groupSpacing or ((orientation == "VERTICAL") and columnSpacing or rowSpacing))
    local groupsPerRowCol = db.groupsPerRowCol or 1
    local showGroupNumbers = db.showGroupNumbers ~= false
    local xDir = "RIGHT"
    local yDir = "DOWN"

    if db.growthDirection == "LEFT_DOWN" then
      xDir = "LEFT"
      yDir = "DOWN"
    elseif db.growthDirection == "RIGHT_UP" then
      xDir = "RIGHT"
      yDir = "UP"
    elseif db.growthDirection == "LEFT_UP" then
      xDir = "LEFT"
      yDir = "UP"
    end

    if groupsPerRowCol < 1 then
      groupsPerRowCol = 1
    elseif groupsPerRowCol > numGroups then
      groupsPerRowCol = numGroups
    end

    local point

    if orientation == "VERTICAL" then
      point = (yDir == "UP") and "BOTTOM" or "TOP"
    else
      point = (xDir == "LEFT") and "RIGHT" or "LEFT"
    end
    local frameWidth = width + horizontalSpacing
    local frameHeight = height + verticalSpacing
    local widthFive = frameWidth * 5
    local heightFive = frameHeight * 5
    local totalWidth = 0
    local totalHeight = 0
    local newCols = 0
    local newRows = 0

    for i = 1, numGroups do
      local lastIndex = i - 1
      local lastGroup = lastIndex % groupsPerRowCol

      if lastGroup == 0 then
        if point == "LEFT" or point == "RIGHT" then
          totalHeight = totalHeight + frameHeight + groupSpacing
          newRows = newRows + 1
        else
          totalWidth = totalWidth + frameWidth + groupSpacing
          newCols = newCols + 1
        end
      else
        if point == "LEFT" or point == "RIGHT" then
          if newRows == 1 then
            totalWidth = totalWidth + widthFive + groupSpacing
            newCols = newCols + 1
          end
        elseif newCols == 1 then
          totalHeight = totalHeight + heightFive + groupSpacing
          newRows = newRows + 1
        end
      end

      if totalHeight == 0 then
        totalHeight = totalHeight + heightFive + groupSpacing
      end

      if totalWidth == 0 then
        totalWidth = totalWidth + widthFive + groupSpacing
      end
    end

    totalWidth = totalWidth - horizontalSpacing - groupSpacing
    totalHeight = totalHeight - verticalSpacing - groupSpacing

    if showGroupNumbers then
      if orientation == "VERTICAL" then
        totalHeight = totalHeight + groupLabelHeight
      else
        totalWidth = totalWidth + groupSideLabelWidth + groupSideLabelOffset
      end
    end

    return totalWidth, totalHeight
  end

  local width, height = Layout.GetRaidMainFrameSize(db)
  local numGroups, unitsPerColumn = Layout.GetRaidDisplayGridDimensions(db)
  local columnSpacing = Round(db.columnSpacing)
  local rowSpacing = Round(db.rowSpacing)

  local totalWidth = (width * numGroups) + (columnSpacing * (numGroups - 1))
  local totalHeight = (height * unitsPerColumn) + (rowSpacing * (unitsPerColumn - 1))

  return totalWidth, totalHeight
end


local P = select(1, ns.Pleebug:DropIn(Layout, { name = "UnitFrames.Layout" }))


  Layout.GetRaidMainFrameSize = P:Def("Layout.GetRaidMainFrameSize", Layout.GetRaidMainFrameSize)
  Layout.GetRaidMaxAllowedGroups = P:Def("Layout.GetRaidMaxAllowedGroups", Layout.GetRaidMaxAllowedGroups)
  Layout.GetRaidEffectiveNumGroups = P:Def("Layout.GetRaidEffectiveNumGroups", Layout.GetRaidEffectiveNumGroups)
  Layout.IsLockedGroupLayout = P:Def("Layout.IsLockedGroupLayout", Layout.IsLockedGroupLayout)
  Layout.GetGroupSortOrientation = P:Def("Layout.GetGroupSortOrientation", Layout.GetGroupSortOrientation)
  Layout.GetRaidDisplayGridDimensions = P:Def("Layout.GetRaidDisplayGridDimensions", Layout.GetRaidDisplayGridDimensions)
  Layout.GetRaidConfiguredHeaderBounds = P:Def("Layout.GetRaidConfiguredHeaderBounds", Layout.GetRaidConfiguredHeaderBounds)


