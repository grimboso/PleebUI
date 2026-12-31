local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local Buffs = Addon:NewModule("PCM_Buffs")
ns.Modules.PCM_Buffs = Buffs

local BUFF_ICON_VIEWER = "BuffIconCooldownViewer"
local Round = ns.Pixel.Round

local function GetIconStyle()
  local owner = ns.Modules.CooldownManager
  local profile = ns.PCM_DBExports.GetProfileBuffsDB()
  local style = profile.style
  local font = ns.PCM_DBExports.GetProfileBuffsViewerFontDB(BUFF_ICON_VIEWER)
  local border = owner.GetBorderConfig(BUFF_ICON_VIEWER)
  local growth = style.viewerGrowth[BUFF_ICON_VIEWER]
  if growth ~= "LEFT" and growth ~= "RIGHT" then
    growth = "CENTER"
  end

  return {
    iconSize = style.viewerSizes[BUFF_ICON_VIEWER] or style.iconSize,
    spacing = style.viewerSpacing[BUFF_ICON_VIEWER] or style.iconSpacing,
    columns = style.viewerColumns[BUFF_ICON_VIEWER] or 0,
    growth = growth,
    backgroundColor = style.iconBgColor or { 0, 0, 0, 0.35 },
    borderThickness = border.enabled and border.thickness or 0,
    borderColor = border.color,
    cooldownFont = font.cooldown,
    chargeFont = font.charge,
    swipe = ns.PCM_DBExports.GetViewerSwipeDB(BUFF_ICON_VIEWER),
    refreshGlow = ns.PCM_DBExports.GetViewerRefreshGlowDB(BUFF_ICON_VIEWER),
    counts = ns.PCM_DBExports.GetViewerCountDB(BUFF_ICON_VIEWER),
    durationCount = owner:GetDurationCountEnabled(BUFF_ICON_VIEWER),
    tooltips = owner:GetViewerTooltipsEnabled(BUFF_ICON_VIEWER),
    hideWhenInactive = owner:GetViewerHideWhenInactive(BUFF_ICON_VIEWER),
  }
end

local function ApplyIconAnchor(frame)
  local db = ns.PCM_DBExports.GetProfileBuffsAnchorDB()
  local pos = db[BUFF_ICON_VIEWER]
  if not pos then
    pos = {
      point = "CENTER",
      rel = "UIParent",
      relPoint = "CENTER",
      x = 0,
      y = -180,
    }
    db[BUFF_ICON_VIEWER] = pos
  end

  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", Round(pos.x), Round(pos.y))
end

local function SaveIconPosition(frame)
  local x, y = ns.FrameUtil.GetPointOffsetsForFrame(frame, "CENTER")
  local db = ns.PCM_DBExports.GetProfileBuffsAnchorDB()
  db[BUFF_ICON_VIEWER] = {
    point = "CENTER",
    rel = "UIParent",
    relPoint = "CENTER",
    x = Round(x),
    y = Round(y),
  }
  ApplyIconAnchor(frame)
end

local function RegisterIconMover(frame)
  ns.FrameUtil:RegisterMover(BUFF_ICON_VIEWER, frame, {
    label = "Tracked Icons",
    moduleKey = "pcm",
    moduleLabel = "Cooldown Manager",
    optionsString = "CooldownManager,buff-icons",
    useOverlayDrag = true,
    smartSnap = {
      family = "combatBars",
      syncAxis = "NONE",
      isRuntimeActive = function()
        return ns.PCMAuraRuntime:IsReady()
      end,
    },
    savePosition = function()
      SaveIconPosition(frame)
    end,
    resetPosition = function()
      ns.PCM_DBExports.GetProfileBuffsAnchorDB()[BUFF_ICON_VIEWER] = {
        point = "CENTER",
        rel = "UIParent",
        relPoint = "CENTER",
        x = 0,
        y = -180,
      }
      ApplyIconAnchor(frame)
    end,
  })
end

function Buffs:RefreshIndividualIconSettings()
  ns.PCMAuraRuntime:RefreshAppearance(BUFF_ICON_VIEWER)
end

local BuffBars = Addon:NewModule("PCM_BuffBars")
ns.Modules.PCM_BuffBars = BuffBars

local BUFF_BAR_VIEWER = "BuffBarCooldownViewer"
local Clamp = ns.Util.Clamp

function BuffBars.GetLayoutGeometry(bb)
  local vertical = bb.orientation == "VERTICAL"
  local length = Round(Clamp(bb.width, 120, 500))
  local thickness = Round(Clamp(bb.height, 8, 40))
  local iconPlacement = bb.iconPlacement
  local showIcon = iconPlacement ~= "HIDE"
  local iconSize = showIcon and thickness or 0
  local barLength = showIcon and math.max(1, length - iconSize) or length
  local barWidth = vertical and thickness or barLength
  local barHeight = vertical and barLength or thickness
  local rowWidth = vertical and thickness or length
  local rowHeight = vertical and length or thickness
  return vertical, length, thickness, iconPlacement, showIcon, iconSize, barWidth, barHeight, rowWidth, rowHeight
end

local function GetClassColor()
  local _, class = UnitClass("player")
  local color = RAID_CLASS_COLORS[class]
  return { color.r, color.g, color.b, 1 }
end

local function GetBarStyle()
  local owner = ns.Modules.CooldownManager
  local root = ns.PCM_DBExports.GetStyleDB()
  local bb = root.buffBar
  local color = root.buffBarUseClassColor ~= false
    and GetClassColor()
    or root.buffBarColor or { 1, 0.6, 0, 1 }

  return {
    width = bb.width,
    height = bb.height,
    rowSpacing = bb.rowSpacing,
    orientation = bb.orientation,
    layoutMode = bb.layoutMode,
    growthDirection = bb.growthDirection,
    drainDirection = bb.drainDirection,
    texture = bb.texture,
    iconPlacement = bb.iconPlacement,
    borderThickness = bb.borderThickness,
    borderColor = bb.borderColor,
    backgroundColor = root.buffBarBgColor,
    color = color,
    showName = bb.showName == true,
    nameFont = owner._ResolveFontOpts("cooldown", BUFF_BAR_VIEWER),
    durationFont = owner._ResolveFontOpts("cooldown", BUFF_BAR_VIEWER),
    applicationFont = owner._ResolveFontOpts("charge", BUFF_BAR_VIEWER),
    counts = ns.PCM_DBExports.GetViewerCountDB(BUFF_BAR_VIEWER),
    refreshGlow = ns.PCM_DBExports.GetViewerRefreshGlowDB(BUFF_BAR_VIEWER),
    tooltips = owner:GetViewerTooltipsEnabled(BUFF_BAR_VIEWER),
    hideWhenInactive = owner:GetViewerHideWhenInactive(BUFF_BAR_VIEWER),
  }
end

local function GrowthAnchor(style)
  if style.orientation == "VERTICAL" then
    return style.growthDirection == "LEFT" and "TOPRIGHT" or "TOPLEFT"
  end
  return style.growthDirection == "UP" and "BOTTOMLEFT" or "TOPLEFT"
end

local function ApplyBarAnchor(frame)
  local bb = ns.PCM_DBExports.GetStyleDB().buffBar
  local pos = bb.pos
  if not pos then
    pos = {
      point = "CENTER",
      rel = "UIParent",
      relPoint = "CENTER",
      x = 0,
      y = -110,
    }
    bb.pos = pos
  end
  frame:ClearAllPoints()
  frame:SetPoint(pos.point, _G[pos.rel] or UIParent, pos.relPoint, Round(pos.x), Round(pos.y))

  if bb.layoutMode ~= "GROW" then
    return
  end

  local point = GrowthAnchor(bb)
  if pos.point ~= point then
    local x, y = ns.FrameUtil.GetPointOffsetsForFrame(frame, point)
    pos = {
      point = point,
      rel = "UIParent",
      relPoint = point,
      x = Round(x),
      y = Round(y),
    }
    bb.pos = pos
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, pos.x, pos.y)
  end
end

local function SaveBarPosition(frame)
  local bb = ns.PCM_DBExports.GetStyleDB().buffBar
  local point = bb.layoutMode == "GROW"
    and GrowthAnchor(bb) or bb.pos.point
  local x, y = ns.FrameUtil.GetPointOffsetsForFrame(frame, point)
  bb.pos = {
    point = point,
    rel = "UIParent",
    relPoint = point,
    x = Round(x),
    y = Round(y),
  }
  ApplyBarAnchor(frame)
end

local function RegisterBarMover(frame)
  ns.FrameUtil:RegisterMover(BUFF_BAR_VIEWER, frame, {
    label = "Tracked Buff Bars",
    moduleKey = "pcm",
    moduleLabel = "Cooldown Manager",
    optionsString = "CooldownManager,buff-bars",
    smartSnap = {
      family = "combatBars",
      syncAxis = "NONE",
      isRuntimeActive = function()
        return ns.PCMAuraRuntime:IsReady()
      end,
    },
    savePosition = function()
      SaveBarPosition(frame)
    end,
    onDragStop = function()
      SaveBarPosition(frame)
      ns.PCMAuraRuntime:RefreshLayout(BUFF_BAR_VIEWER)
    end,
    resetPosition = function()
      ns.PCM_DBExports.GetStyleDB().buffBar.pos = {
        point = "CENTER",
        rel = "UIParent",
        relPoint = "CENTER",
        x = 0,
        y = -110,
      }
      ApplyBarAnchor(frame)
    end,
    quickSettings = function()
      local bb = ns.PCM_DBExports.GetStyleDB().buffBar
      local vertical = bb.orientation == "VERTICAL"
      local controls = {
        {
          type = "select",
          label = "Bar layout",
          values = { FIXED = "Fixed positions", GROW = "Grow active bars" },
          sorting = { "FIXED", "GROW" },
          get = function() return bb.layoutMode end,
          set = function(value)
            bb.layoutMode = value
            BuffBars:RefreshSettings()
          end,
        },
      }
      if bb.layoutMode == "GROW" then
        controls[#controls + 1] = {
          type = "select",
          label = "Grow from",
          values = vertical
            and { RIGHT = "Left", LEFT = "Right" }
            or { DOWN = "Top", UP = "Bottom" },
          sorting = vertical and { "RIGHT", "LEFT" } or { "DOWN", "UP" },
          get = function() return bb.growthDirection end,
          set = function(value)
            bb.growthDirection = value
            BuffBars:RefreshSettings()
          end,
        }
      end
      return {
        ownerKey = BUFF_BAR_VIEWER,
        title = "Tracked Buff Bars",
        controls = controls,
      }
    end,
  })
end

local function AddViewerLifecycle(viewerModule, viewerKey, GetStyle, ApplyAnchor, RegisterMover)
  function viewerModule:RefreshSettings()
    local runtime = ns.PCMAuraRuntime
    local frame = runtime:InitializeViewer(viewerKey, UIParent)
    ApplyAnchor(frame)
    RegisterMover(frame)
    runtime:SetViewerStyle(viewerKey, GetStyle())
  end

  function viewerModule:ApplySettings(flags)
    if flags == nil
      or flags.profile == true
      or flags.layout == true
      or flags.movers == true
      or flags.fonts == true
      or flags.theme == true
    then
      self:RefreshSettings()
    end
  end

  function viewerModule:OnInitialize()
    self:SetEnabledState(false)
  end

  function viewerModule:OnEnable()
    self:RefreshSettings()
  end
end

AddViewerLifecycle(Buffs, BUFF_ICON_VIEWER, GetIconStyle, ApplyIconAnchor, RegisterIconMover)
AddViewerLifecycle(BuffBars, BUFF_BAR_VIEWER, GetBarStyle, ApplyBarAnchor, RegisterBarMover)

local P = ns.Pleebug:DropIn(Buffs, { name = "PCM", bucket = "BuffViewers" }, BuffBars)
Buffs.RefreshSettings = P:Def("Buffs:RefreshSettings", Buffs.RefreshSettings)
Buffs.ApplySettings = P:Def("Buffs:ApplySettings", Buffs.ApplySettings)
Buffs.RefreshIndividualIconSettings = P:Def("Buffs:RefreshIndividualIconSettings", Buffs.RefreshIndividualIconSettings)
BuffBars.GetLayoutGeometry = P:Def("BuffBars.GetLayoutGeometry", BuffBars.GetLayoutGeometry)
BuffBars.RefreshSettings = P:Def("BuffBars:RefreshSettings", BuffBars.RefreshSettings)
BuffBars.ApplySettings = P:Def("BuffBars:ApplySettings", BuffBars.ApplySettings)
