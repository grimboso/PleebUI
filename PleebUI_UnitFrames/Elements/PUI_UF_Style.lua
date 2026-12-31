-- Shared UnitFrames style, media, texture, and theme helpers.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local UFStyle = {}
ns.UFStyle = UFStyle

local _G = _G
local CreateFrame = _G.CreateFrame
local math_max = _G.math.max
local pairs = _G.pairs
local setmetatable = _G.setmetatable
local type = _G.type
local StatusBarInterpolation = _G.Enum.StatusBarInterpolation

local UFHealth = ns.UFHealth
local UFHealPrediction = ns.UFHealPrediction
local UFPortrait = ns.UFPortrait
local Pixel = ns.Pixel

local ResolveStatusBarTexture = ns.BarWidget.ResolveStatusBarTexture
local BASE_COLORS = {
  bg = { 0, 0, 0, 0.55 },
  border = { 0.10, 0.10, 0.10, 1 },
  borderColor = { 0.10, 0.10, 0.10, 1 },
  healthBar = { 0.35, 0.35, 0.35, 1 },
  healthMissing = { 0.15, 0.15, 0.15, 0.95 },
  powerMissing = { 0.10, 0.10, 0.10, 0.95 },
  nameText = { 1, 1, 1, 1 },
  healthText = { 1, 1, 1, 1 },
  powerText = { 1, 1, 1, 1 },
  deadText = { 0.7, 0.7, 0.7, 1 },
  healthAbsorb = { 0.50196081399918, 0.75294125080109, 1, 0.8 },
  healthHealAbsorb = { 0.50196078431373, 0.25098039215686, 1, 1 },
}
local BASE_SIZES = {
  edgeSize = 1,
  inset = 1,
  gap = 1,
}
local FrameLayoutCache = setmetatable({}, { __mode = "k" })

local function CopyFlatTable(src)
  local out = {}
  for k, v in pairs(src) do
    if type(v) == "table" then
      out[k] = { v[1], v[2], v[3], v[4] }
    else
      out[k] = v
    end
  end
  return out
end


local P = select(1, ns.Pleebug:DropIn(UFStyle, { name = "UnitFrames.Style" }))


local Round = Pixel.Round

local function GetConfigMediaOverride(config, kind)
  local key = kind .. "Texture"
  local media = config.media
  local value = media and media[key] or config[key]

  if kind == "absorb" and not value then
    value = media and media.healthTexture or config.healthTexture
  end

  return value
end

local function GetUnitMediaOverride(unit, kind)
  local cfg = ns.UnitFrames.db.profile.units[unit]
  local media = cfg and cfg.media
  if not media or not media.useCustomTexture then
    return nil
  end

  if kind == "health" then
    return media.healthTexture
  elseif kind == "power" then
    return media.powerTexture
  end

  return media.absorbTexture or media.healthTexture
end

function UFStyle.ResolveStatusbarTexture(kind, unit, config)
  local texture = ns.UnitFrames.Media[kind .. "Texture"]

  if unit then
    texture = ResolveStatusBarTexture(GetUnitMediaOverride(unit, kind), texture)
  end

  return ResolveStatusBarTexture(GetConfigMediaOverride(config, kind), texture)
end

function UFStyle.ResolveMedia(owner)
  owner._colorsCache = nil

  local media = owner.Media
  local profileMedia = owner.db.profile.media

  media.healthTexture = ResolveStatusBarTexture(profileMedia.healthTexture)
  media.powerTexture = ResolveStatusBarTexture(profileMedia.powerTexture)
  media.absorbTexture = ResolveStatusBarTexture(profileMedia.absorbTexture or profileMedia.healthTexture)

  owner._fontRev = owner._fontRev + 1
  owner._styleRev = owner._styleRev + 1
end


function UFStyle.GetUFThemeColors()
  local UF = ns.UnitFrames
  if UF._colorsCache then
    return UF._colorsCache
  end

  local colors = CopyFlatTable(BASE_COLORS)

  for key, value in pairs(UF.db.profile.colors) do
    colors[key] = type(value) == "table" and { value[1], value[2], value[3], value[4] } or value
  end

  UF._colorsCache = colors

  return colors
end


function UFStyle.ApplyStyleIfNeeded(frame, unit)
  local rev = ns.UnitFrames._styleRev
  if frame.__puiUF_styleRev == rev then
    return
  end
  frame.__puiUF_styleRev = rev

  local texH = UFStyle.ResolveStatusbarTexture("health", unit, frame.config)
  frame.__puiUF_healthTexPath = texH
  Pixel.SetStatusBarTexture(frame.Health, texH)

  local texP = UFStyle.ResolveStatusbarTexture("power", unit, frame.config)
  frame.__puiUF_powerTexPath = texP
  Pixel.SetStatusBarTexture(frame.Power, texP)
end

function UFStyle.RefreshFrameTextures(frame)
  local unit = frame.__puiConfigUnit
  if not unit then
    return
  end

  UFStyle.ApplyStyleIfNeeded(frame, unit)

  local absorbTexture = UFStyle.ResolveStatusbarTexture("absorb", unit, frame.config)

  UFHealPrediction.Configure(frame, absorbTexture)
end

function UFStyle.RefreshAllFrameTextures(owner)
  UFStyle.ResolveMedia(owner)

  owner:IterateSingleFrames(function(frame)
    UFStyle.RefreshFrameTextures(frame)
    UFStyle.UpdateOverlayLevels(frame)
  end)
end


-- A full update can mean a different unit, so its bars must not slide from the previous unit's values.
local function SnapBars(frame)
  frame.Health:SetToTargetValue()
  frame.Power:SetToTargetValue()
end

function UFStyle.ApplyBarSmoothing(frame)
  local smooth = ns.UnitFrames.db.profile.smoothBars == true
  local smoothing = smooth and StatusBarInterpolation.ExponentialEaseOut or StatusBarInterpolation.Immediate

  frame.Health.smoothing = smoothing
  frame.Power.smoothing = smoothing
  frame.PostUpdate = smooth and SnapBars or nil
  SnapBars(frame)
end

function UFStyle.RefreshBarSmoothing()
  local objects = ns.oUF.objects
  for index = 1, #objects do
    local frame = objects[index]
    if frame.__puiUF_VisualsBuilt then
      UFStyle.ApplyBarSmoothing(frame)
    end
  end
end

function UFStyle.CreateRaisedElement(frame)
  local baseLevel = frame:GetFrameLevel()
  local frameStrata = frame:GetFrameStrata()

  local background = frame:CreateTexture(nil, "BACKGROUND", "PleebUI_UnitFrameBackgroundTemplate")
  background:SetAllPoints(frame)
  frame.__pui_bg = background

  local raised = CreateFrame("Frame", nil, frame)
  raised:SetAllPoints(background)
  raised:EnableMouse(false)
  raised:SetFrameStrata(frameStrata)
  raised:SetFrameLevel(baseLevel + 10)
  raised.RaidRoleLevel = baseLevel + 19
  raised.AuraLevel = baseLevel + 20
  raised.AuraWatchLevel = baseLevel + 25
  raised.TrackingRootLevel = baseLevel + 25
  frame.RaisedElementParent = raised

  local textureParent = CreateFrame("Frame", nil, raised)
  textureParent:SetAllPoints(background)
  textureParent:SetFrameStrata(frameStrata)
  textureParent:SetFrameLevel(baseLevel + 11)
  textureParent:EnableMouse(false)
  frame.TextureParent = textureParent
end


function UFStyle.BuildUnitFrameVisuals(frame, unit, cfg)
  UFStyle.CreateRaisedElement(frame)

  UFHealth.Construct(frame)
  ns.UFPower.Construct(frame, unit)

  if cfg.portrait and cfg.portrait.enabled == true and UFPortrait.IsApplicableUnit(unit, frame.__puiGroupKind) then
    UFPortrait.PrepareFrame(frame, cfg)
  end

  ns.UFIndicators.ConstructNativeStatusElements(frame, unit, cfg)
  ns.UFText.Construct(frame, unit, cfg)

  frame.__puiUF_VisualsBuilt = true
  UFStyle.UpdateOverlayLevels(frame)
end

function UFStyle.ResolveFrameSize(cfg)
  local width = Round(cfg.width)
  local height = Round(cfg.height)
  local portraitDB = cfg.portrait

  if portraitDB and portraitDB.enabled == true then
    width = Round(width + height)
  end

  return width, height
end

function UFStyle.CalculateFrameLayout(cfg, db, opts)
  -- Party and raid profiles have no border settings of their own.
  local placement = db.borderPlacement or "inside"
  local onePixel = ns.Pixel.GetOnePixel()
  local borderSize = BASE_SIZES.edgeSize + (db.borderEdgeSize or 0)
  local edgeSize = Round(borderSize * onePixel)
  local inset = Round(BASE_SIZES.inset * onePixel)
  if placement == "inside" then
    inset = edgeSize
  end

  local gap = Round(BASE_SIZES.gap * onePixel)
  local width, totalHeight = UFStyle.ResolveFrameSize(cfg)
  local powerHeight = cfg.showPower ~= false and Round(cfg.powerHeight) or 0

  if opts.forceNoPower == true then
    powerHeight = 0
  end

  local innerAvail = Round(math_max(1, totalHeight - inset * 2))
  if powerHeight > 0 then
    local maxPowerHeight = Round(math_max(0, innerAvail - gap - 1))
    if powerHeight > maxPowerHeight then
      powerHeight = maxPowerHeight
    end
  end

  local extraPower = (powerHeight > 0) and (gap + powerHeight) or 0
  local healthHeight = Round(math_max(1, innerAvail - extraPower))

  local portraitDB = cfg.portrait
  local portraitEnabled = portraitDB ~= nil and portraitDB.enabled == true
  local portraitSide = portraitEnabled and portraitDB.side == "RIGHT" and "RIGHT" or "LEFT"
  local portraitSize = portraitEnabled and totalHeight or 0

  local contentLeft = inset
  local contentRight = inset
  if portraitSize > 0 then
    if portraitSide == "RIGHT" then
      contentRight = inset + portraitSize
    else
      contentLeft = inset + portraitSize
    end
  end

  local cached = FrameLayoutCache[cfg]

  if cached
    and cached.width == width
    and cached.totalHeight == totalHeight
    and cached.powerHeight == powerHeight
    and cached.healthHeight == healthHeight
    and cached.inset == inset
    and cached.gap == gap
    and cached.edgeSize == edgeSize
    and cached.borderSize == borderSize
    and cached.placement == placement
    and cached.portraitEnabled == portraitEnabled
    and cached.portraitSide == portraitSide
    and cached.portraitSize == portraitSize
    and cached.contentLeft == contentLeft
    and cached.contentRight == contentRight
  then
    return cached
  end

  local layout = {
    width = width,
    totalHeight = totalHeight,
    powerHeight = powerHeight,
    healthHeight = healthHeight,
    inset = inset,
    gap = gap,
    edgeSize = edgeSize,
    borderSize = borderSize,
    placement = placement,
    portraitEnabled = portraitEnabled,
    portraitSide = portraitSide,
    portraitSize = portraitSize,
    contentLeft = contentLeft,
    contentRight = contentRight,
  }

  FrameLayoutCache[cfg] = layout

  return layout
end

function UFStyle.ConfigureFrameChrome(frame, layout, colors)
  local bg = colors.bg

  Pixel.SetColorTexture(frame.__pui_bg, bg[1], bg[2], bg[3], bg[4] or 1)

  ns.IconSkin.ApplyBorder(frame, {
    enabled = true,
    thickness = layout.borderSize,
    color = colors.border,
    placement = layout.placement,
    anchorRegion = frame.__pui_bg,
  })

  ns.UFFrameGlow.InvalidateAnchorCache(frame)
end

function UFStyle.UpdateOverlayLevels(frame)
  local baseLevel = frame.Health:GetFrameLevel()
  local frameStrata = frame:GetFrameStrata()
  local raised = frame.RaisedElementParent

  raised:SetFrameStrata(frameStrata)
  raised:SetFrameLevel(baseLevel + 10)
  raised.RaidRoleLevel = baseLevel + 19
  raised.AuraLevel = baseLevel + 20
  raised.AuraWatchLevel = baseLevel + 25
  raised.TrackingRootLevel = baseLevel + 25

  frame.TextureParent:SetFrameStrata(frameStrata)
  frame.TextureParent:SetFrameLevel(baseLevel + 11)

  frame.TextParent:SetFrameStrata(frameStrata)
  frame.TextParent:SetFrameLevel(baseLevel + 12)
end

function UFStyle.UpdateFrameStyleElement(frame)
  UFStyle.RefreshFrameTextures(frame)
  UFStyle.UpdateOverlayLevels(frame)
end



  CopyFlatTable = P:Def("CopyFlatTable", CopyFlatTable)
  GetConfigMediaOverride = P:Def("GetConfigMediaOverride", GetConfigMediaOverride)
  GetUnitMediaOverride = P:Def("GetUnitMediaOverride", GetUnitMediaOverride)
  UFStyle.ResolveStatusbarTexture = P:Def("UFStyle.ResolveStatusbarTexture", UFStyle.ResolveStatusbarTexture)
  UFStyle.ResolveMedia = P:Def("UFStyle.ResolveMedia", UFStyle.ResolveMedia)
  UFStyle.GetUFThemeColors = P:Def("UFStyle.GetUFThemeColors", UFStyle.GetUFThemeColors)
  UFStyle.ApplyStyleIfNeeded = P:Def("UFStyle.ApplyStyleIfNeeded", UFStyle.ApplyStyleIfNeeded)
  UFStyle.RefreshFrameTextures = P:Def("UFStyle.RefreshFrameTextures", UFStyle.RefreshFrameTextures)
  UFStyle.RefreshAllFrameTextures = P:Def("UFStyle.RefreshAllFrameTextures", UFStyle.RefreshAllFrameTextures)
  SnapBars = P:Def("SnapBars", SnapBars)
  UFStyle.ApplyBarSmoothing = P:Def("UFStyle.ApplyBarSmoothing", UFStyle.ApplyBarSmoothing)
  UFStyle.RefreshBarSmoothing = P:Def("UFStyle.RefreshBarSmoothing", UFStyle.RefreshBarSmoothing)
  UFStyle.CreateRaisedElement = P:Def("UFStyle.CreateRaisedElement", UFStyle.CreateRaisedElement)
  UFStyle.BuildUnitFrameVisuals = P:Def("UFStyle.BuildUnitFrameVisuals", UFStyle.BuildUnitFrameVisuals)
  UFStyle.ResolveFrameSize = P:Def("UFStyle.ResolveFrameSize", UFStyle.ResolveFrameSize)
  UFStyle.CalculateFrameLayout = P:Def("UFStyle.CalculateFrameLayout", UFStyle.CalculateFrameLayout)
  UFStyle.ConfigureFrameChrome = P:Def("UFStyle.ConfigureFrameChrome", UFStyle.ConfigureFrameChrome)
  UFStyle.UpdateOverlayLevels = P:Def("UFStyle.UpdateOverlayLevels", UFStyle.UpdateOverlayLevels)
  UFStyle.UpdateFrameStyleElement = P:Def("UFStyle.UpdateFrameStyleElement", UFStyle.UpdateFrameStyleElement)

-- Shared UnitFrames layout resolution helpers.

local Layout = {}
ns.UFLayout = Layout

local math_floor = _G.math.floor
local math_min = _G.math.min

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

P = ns.Pleebug:DropIn(Layout, { name = "UnitFrames.Layout" })

  Layout.GetRaidMainFrameSize = P:Def("Layout.GetRaidMainFrameSize", Layout.GetRaidMainFrameSize)
  Layout.GetRaidMaxAllowedGroups = P:Def("Layout.GetRaidMaxAllowedGroups", Layout.GetRaidMaxAllowedGroups)
  Layout.GetRaidEffectiveNumGroups = P:Def("Layout.GetRaidEffectiveNumGroups", Layout.GetRaidEffectiveNumGroups)
  Layout.IsLockedGroupLayout = P:Def("Layout.IsLockedGroupLayout", Layout.IsLockedGroupLayout)
  Layout.GetGroupSortOrientation = P:Def("Layout.GetGroupSortOrientation", Layout.GetGroupSortOrientation)
  Layout.GetRaidDisplayGridDimensions = P:Def("Layout.GetRaidDisplayGridDimensions", Layout.GetRaidDisplayGridDimensions)
  Layout.GetRaidConfiguredHeaderBounds = P:Def("Layout.GetRaidConfiguredHeaderBounds", Layout.GetRaidConfiguredHeaderBounds)
