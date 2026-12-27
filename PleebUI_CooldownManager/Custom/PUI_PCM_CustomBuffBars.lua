local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local BB = Addon:NewModule("PCM_BB")
ns.Modules.PCM_BB = BB

local P = ns.Pleebug:DropIn(BB, { name = "PCM", bucket = "CustomBuffBars" })

local function _PCM_BB_Enabled()
  if ns.PCM_IsTransitionPending() then
    return false
  end

  return ns.PCM_IsModuleEnabledFast() == true
end

local API = BB

local _G = _G
local Theme = ns.Theme
local Pixel = ns.Pixel
local Round = Pixel.Round
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local FrameScale = ns.FrameScale
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow
local AuraSlotDriver = ns.AuraSlotDriver
local BarWidget = ns.BarWidget
local FrameUtil = ns.FrameUtil
local PCMRuntime = ns.PCMRuntime
local PCMPresentation = ns.PCMPresentation
local CustomIcons = ns.PCMCustomIcons
local DurationSource = ns.PCMCustomDurationSource
local IsSecret = issecretvalue

local UnitClass           = _G.UnitClass
local C_CooldownViewer    = _G.C_CooldownViewer
local wipe                = _G.wipe
local InCombatLockdown    = _G.InCombatLockdown
local UnitAffectingCombat = _G.UnitAffectingCombat
local C_Spell             = _G.C_Spell
local C_Secrets = _G.C_Secrets
local C_StringUtil = _G.C_StringUtil
local _, PLAYER_CLASS = UnitClass("player")
local PLAYER_CLASS_COLOR = RAID_CLASS_COLORS[PLAYER_CLASS]


local VIEWER_KEY = "BuffIconCooldownViewer"
local DEFAULT_BACKGROUND_COLOR = { 0.12, 0.12, 0.12, 0.95 }
local DEFAULT_BORDER_COLOR = { 0.20, 0.20, 0.24, 1 }

local _cache = {
  cm = nil,
}

local function _GetBuffsDB()
  if not _cache.cm then
    _cache.cm = ns.PCM_DBExports.GetProfileBuffsDB()
  end

  return _cache.cm
end

-- Custom stack bars DB (per-profile, under the same CooldownManager root)
local function _GetStackBarsDB()
  local cm = _GetBuffsDB()
  cm.stackBars = cm.stackBars or {}
  return cm.stackBars
end

local _CustomBars = {
  frames = {},
  retiredFrames = {},
  barsByCooldownID = {},
  barsBySpellID = {},
}

_CustomBars._lastCombatState = nil

local function EnsureStackBarDefaults(cfg, id)
  cfg.id = cfg.id or id
  if cfg.enabled == nil then cfg.enabled = true end
  if cfg.hideOutOfCombat == nil then cfg.hideOutOfCombat = false end
  if cfg.outOfCombatAlpha == nil then cfg.outOfCombatAlpha = 0 end
  if cfg.showOnlyWhenActive == nil then cfg.showOnlyWhenActive = false end
  cfg.viewerName = cfg.viewerName or VIEWER_KEY
  cfg.kind = cfg.kind or "stack"

  ns.Modules.CooldownManager.NormalizeSpecAssignments(cfg)
  ns.Modules.CooldownManager.NormalizeCustomBarBuffGlow(cfg)
  ns.Modules.CooldownManager.NormalizeCustomTrackerPresentation(cfg, cfg.kind)
  DurationSource:Normalize(cfg)

  local isDuration = cfg.kind == "duration"
  if not isDuration then
    AuraWidget.EnsureStackColorThresholds(cfg)
  end

  if cfg.auraTrackMode ~= "target_debuff" and cfg.auraTrackMode ~= "automatic" then
    cfg.auraTrackMode = "player_buff"
  end

  if not cfg.label or cfg.label == "" then
    cfg.label = (isDuration and "Duration Bar " or "Stack Duration Bar ") .. tostring(id or "")
  end

  -- Hide this buff from the visible buff icon list (viewer), while still tracking stacks/duration.
  if cfg.hideViewerIcon == nil then cfg.hideViewerIcon = false end

  -- Optional: show the tracked spell icon next to the stack/duration bar.
  if cfg.showSpellIconNextToBar == nil then cfg.showSpellIconNextToBar = true end

  cfg.maxStacks = isDuration and 1 or Clamp(cfg.maxStacks or 3, 1, 30)
  cfg.width = Clamp(cfg.width or 250, 50, 600)
  cfg.height = Clamp(cfg.height or 25, 5, 80)

  -- Optional duration element (bar for TOP/BOTTOM, icon+swipe for LEFT/RIGHT).
  -- Duration-only bars are the duration element, so they must always drive duration.
  cfg.showDuration = isDuration or cfg.showDuration == true
  cfg.durationAnchor = cfg.durationAnchor or "BOTTOM"
  cfg.durationHeight = Clamp(cfg.durationHeight or 10, 2, 40)
  if cfg.durationIconSize then
    cfg.durationIconSize = Clamp(cfg.durationIconSize, 8, 86)
  end

  -- Duration icon: allow hiding the spell texture while still showing swipe/numbers.
  if cfg.durationHideSpellIcon == nil then cfg.durationHideSpellIcon = false end

  -- Duration icon frame: allow hiding the entire icon (still keep the duration bar).
  if cfg.durationHideIconFrame == nil then cfg.durationHideIconFrame = false end

  cfg.durationCountFontSize = Clamp(cfg.durationCountFontSize or 14, 0, 32)
  cfg.durationGap = Clamp(cfg.durationGap or 2, 0, 20)
  if cfg.durationBarFillMode ~= "fill" then
    cfg.durationBarFillMode = "drain"
  end
  cfg.stackTexture = cfg.stackTexture or "Pleebar"
  cfg.durationTexture = cfg.durationTexture or "Pleebar"
  cfg.borderSize = Clamp(cfg.borderSize or 2, 0, 12)

  -- 0 uses the bar's border size.
  cfg.durationIconBorderSize = Clamp(cfg.durationIconBorderSize or 0, 0, 12)

  if cfg.useClassColor == nil then cfg.useClassColor = true end
  cfg.outline = cfg.outline or "OUTLINE"
  cfg.fontSize = Clamp(cfg.fontSize or 14, 0, 32)
  cfg.fontOffsetX = Clamp(cfg.fontOffsetX or 0, -200, 200)
  cfg.fontOffsetY = Clamp(cfg.fontOffsetY or 0, -200, 200)

  cfg.pos = cfg.pos or {
    point = "CENTER",
    rel = "UIParent",
    relPoint = "CENTER",
    x = 0,
    y = 0,
  }

  return cfg
end

local function _CustomBars_GetAccentRGBA()
  local color = Theme.GetColors().accent
  return color[1], color[2], color[3], color[4]
end

local function _CustomBars_GetLayoutGeometry(cfg)
  local totalLength = Round(cfg.width)
  local thickness = Round(cfg.height)
  local isVertical = cfg.orientation == "vertical"
  local gap = Round(cfg.durationGap)

  local inlineKind
  local inlineAnchor
  local requestedIconSize

  if cfg.kind == "duration" then
    if cfg.durationHideIconFrame ~= true then
      inlineKind = "duration"
      inlineAnchor = isVertical and "BOTTOM" or "LEFT"
      requestedIconSize = cfg.durationIconSize or thickness
    end
  else
    local durationAnchor = cfg.durationAnchor
    local durationUsesIcon = cfg.showDuration == true
      and (durationAnchor == "LEFT" or durationAnchor == "RIGHT")

    if durationUsesIcon then
      inlineKind = "duration"
      inlineAnchor = isVertical and "BOTTOM" or durationAnchor
      requestedIconSize = cfg.durationIconSize or thickness
    elseif cfg.showSpellIconNextToBar == true then
      inlineKind = "spell"
      inlineAnchor = isVertical and "BOTTOM" or "LEFT"
      requestedIconSize = thickness
    end
  end

  local inlineIconSize = 0
  if requestedIconSize then
    inlineIconSize = math.min(Round(requestedIconSize), math.max(1, totalLength - gap - 1))
  end

  local mainLength = totalLength
  if inlineIconSize > 0 then
    mainLength = math.max(1, totalLength - inlineIconSize - gap)
  end

  local frameWidth = isVertical and thickness or mainLength
  local frameHeight = isVertical and mainLength or thickness
  local visualWidth = isVertical
    and math.max(thickness, inlineIconSize)
    or totalLength
  local visualHeight = isVertical
    and totalLength
    or math.max(thickness, inlineIconSize)

  return {
    totalLength = totalLength,
    thickness = thickness,
    isVertical = isVertical,
    gap = gap,
    inlineKind = inlineKind,
    inlineAnchor = inlineAnchor,
    inlineIconSize = inlineIconSize,
    mainLength = mainLength,
    frameWidth = frameWidth,
    frameHeight = frameHeight,
    visualWidth = visualWidth,
    visualHeight = visualHeight,
  }
end

API.GetCustomBarLayoutGeometry = _CustomBars_GetLayoutGeometry

local function _CustomBars_GetAnchorVisualOffset(cfg)
  local geometry = _CustomBars_GetLayoutGeometry(cfg)
  if geometry.inlineIconSize <= 0 then
    return 0, 0
  end

  local half = Round((geometry.inlineIconSize + geometry.gap) * 0.5)
  if geometry.inlineAnchor == "RIGHT" then
    return -half, 0
  elseif geometry.inlineAnchor == "BOTTOM" then
    return 0, half
  end

  return half, 0
end

local function _CustomBars_ApplyAnchor(f, cfg)
  local pos = cfg.pos
  local ox, oy = _CustomBars_GetAnchorVisualOffset(cfg)

  -- Pixel-snap anchors for crisp borders.
  f:ClearAllPoints()
  f:SetPoint(pos.point, UIParent, pos.relPoint, Round(pos.x + ox), Round(pos.y + oy))
end

local function _CustomBars_SaveAnchor(f, cfg)
  local x, y = FrameUtil.GetMoverOffsets(f)

  cfg.pos.point = "CENTER"
  cfg.pos.rel = "UIParent"
  cfg.pos.relPoint = "CENTER"
  cfg.pos.x = Round(x)
  cfg.pos.y = Round(y)
end

local function _CustomBars_ApplyExternalChrome(
  background,
  top,
  bottom,
  left,
  right,
  backgroundColor,
  borderColor,
  borderSize
)
  background:SetColorTexture(UnpackColor(backgroundColor))

  local r, g, b, a = UnpackColor(borderColor)

  top:SetHeight(borderSize)
  top:SetColorTexture(r, g, b, a)
  bottom:SetHeight(borderSize)
  bottom:SetColorTexture(r, g, b, a)
  left:SetWidth(borderSize)
  left:SetColorTexture(r, g, b, a)
  right:SetWidth(borderSize)
  right:SetColorTexture(r, g, b, a)
end

local function _CustomBars_ApplyAppearance(f, cfg)
  local isDuration = cfg.kind == "duration"
  local backgroundColor = isDuration and cfg.backgroundColor or DEFAULT_BACKGROUND_COLOR
  local borderColor = isDuration and cfg.borderColor or DEFAULT_BORDER_COLOR
  local borderSize = f.__puiBorderThickness
  _CustomBars_ApplyExternalChrome(
    f.bg,
    f.__puiBorderTop,
    f.__puiBorderBottom,
    f.__puiBorderLeft,
    f.__puiBorderRight,
    backgroundColor,
    borderColor,
    borderSize
  )
  _CustomBars_ApplyExternalChrome(
    f.durBG,
    f.__puiDurBorderTop,
    f.__puiDurBorderBottom,
    f.__puiDurBorderLeft,
    f.__puiDurBorderRight,
    backgroundColor,
    borderColor,
    borderSize
  )

  local iconBorderSize = cfg.durationIconBorderSize > 0 and cfg.durationIconBorderSize or borderSize
  local iconBorderColor = cfg.durationIconBorderColor or borderColor

  _CustomBars_ApplyExternalChrome(
    f.durIconBG,
    f.__puiDurIconBorderTop,
    f.__puiDurIconBorderBottom,
    f.__puiDurIconBorderLeft,
    f.__puiDurIconBorderRight,
    backgroundColor,
    iconBorderColor,
    iconBorderSize
  )
  _CustomBars_ApplyExternalChrome(
    f.spellIconBG,
    f.__puiSpellIconBorderTop,
    f.__puiSpellIconBorderBottom,
    f.__puiSpellIconBorderLeft,
    f.__puiSpellIconBorderRight,
    backgroundColor,
    borderColor,
    borderSize
  )

  local texture = f.__puiTrackedSpellID
    and C_Spell.GetSpellTexture(f.__puiTrackedSpellID)
    or nil

  local showStaticDurationIcon = texture ~= nil
    and f.__puiDurHideSpellIcon ~= true
    and f.__puiShowOnlyWhenActive ~= true
  local showStaticSpellIcon = texture ~= nil
    and f.__puiShowSpellIconNextToBar == true
    and f.__puiShowOnlyWhenActive ~= true

  f.durIconTex:SetTexture(texture)
  f.durIconTex:SetShown(showStaticDurationIcon)
  f.spellIconTex:SetTexture(texture)
  f.spellIconTex:SetShown(showStaticSpellIcon)
end

local _CustomBars_ApplyVisibility
local _CustomBars_IsTrackedSpellAvailable
local _CustomBars_CompleteFrameRetirement
local _customBarsAuraDriver
local _CustomBars_RefreshDurationSource

local function _CustomBars_CreateChrome(frame)
  local background = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
  background:SetAllPoints(frame)

  local top = frame:CreateTexture(nil, "BORDER")
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  local bottom = frame:CreateTexture(nil, "BORDER")
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

  local left = frame:CreateTexture(nil, "BORDER")
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)

  local right = frame:CreateTexture(nil, "BORDER")
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

  return background, top, bottom, left, right
end

local function _CustomBars_CreateNativeAnchor(parent)
  local frame = CreateFrame("Frame", nil, parent)
  return frame, _CustomBars_CreateChrome(frame)
end

local function _CustomBars_EnsureFrame(id)
  local f = _CustomBars.frames[id]
  if f then
    return f
  end

  local retiredIndex = #_CustomBars.retiredFrames
  if retiredIndex > 0 then
    f = _CustomBars.retiredFrames[retiredIndex]
    _CustomBars.retiredFrames[retiredIndex] = nil
    f.__puiBarId = id
    f.__puiRetiredBarID = nil
    _CustomBars.frames[id] = f
    return f
  end

  local name = "PleebUI_PCM_CustomBar_" .. tostring(id)
  f = CreateFrame("Frame", name, UIParent)
  f:SetSize(180, 10)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("LOW")
  f:SetFrameLevel(1)
  f:SetClampedToScreen(true)
  f.__puiBorderThickness = 2

  f.bg,
    f.__puiBorderTop,
    f.__puiBorderBottom,
    f.__puiBorderLeft,
    f.__puiBorderRight = _CustomBars_CreateChrome(f)

  f.durFrame,
    f.durBG,
    f.__puiDurBorderTop,
    f.__puiDurBorderBottom,
    f.__puiDurBorderLeft,
    f.__puiDurBorderRight = _CustomBars_CreateNativeAnchor(f)

  f.durIconFrame,
    f.durIconBG,
    f.__puiDurIconBorderTop,
    f.__puiDurIconBorderBottom,
    f.__puiDurIconBorderLeft,
    f.__puiDurIconBorderRight = _CustomBars_CreateNativeAnchor(f)

  f.durIconTex = f.durIconFrame:CreateTexture(nil, "ARTWORK")
  f.durIconTex:SetAllPoints(f.durIconFrame)
  f.durIconTex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  f.spellIconFrame,
    f.spellIconBG,
    f.__puiSpellIconBorderTop,
    f.__puiSpellIconBorderBottom,
    f.__puiSpellIconBorderLeft,
    f.__puiSpellIconBorderRight = _CustomBars_CreateNativeAnchor(f)

  f.spellIconTex = f.spellIconFrame:CreateTexture(nil, "ARTWORK")
  f.spellIconTex:SetAllPoints(f.spellIconFrame)
  f.spellIconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  f.__puiBarId = id
  _CustomBars.frames[id] = f
  return f
end

_CustomBars_CompleteFrameRetirement = function(f)
  if f.__puiRetiredBarID == nil then
    return
  end

  f.__puiRetiredBarID = nil
  f.__puiBarId = nil
  f.__puiCBBVisShown = nil
  f.__puiCBBVisHidden = true
  f.__puiCBBVisAlpha = nil
  f:Hide()
  f:ClearAllPoints()
  _CustomBars.retiredFrames[#_CustomBars.retiredFrames + 1] = f
end

local function _CustomBars_LayoutNativeFrame(f, cfg)
  local geometry = _CustomBars_GetLayoutGeometry(cfg)
  local isVertical = geometry.isVertical
  local gap = geometry.gap

  f:SetSize(geometry.frameWidth, geometry.frameHeight)

  local border = Round(cfg.borderSize)
  f.__puiBorderThickness = border

  if cfg.kind == "duration" then
    f.durFrame:ClearAllPoints()
    f.durFrame:SetPoint("TOPLEFT", f, "TOPLEFT", border, -border)
    f.durFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -border, border)

    local hideIconFrame = cfg.durationHideIconFrame == true
    local iconSize = geometry.inlineIconSize

    f.durIconFrame:ClearAllPoints()
    if iconSize > 0 then
      if isVertical then
        f.durIconFrame:SetPoint("TOP", f, "BOTTOM", 0, -gap)
      else
        f.durIconFrame:SetPoint("RIGHT", f, "LEFT", -gap, 0)
      end
      f.durIconFrame:SetSize(iconSize, iconSize)
    end
    f.durIconFrame:SetShown(not hideIconFrame and iconSize > 0)

    f.spellIconFrame:Hide()
    f.__puiIsDurationOnly = true
    f.__puiDurEnabled = true
    f.__puiDurAnchor = "DURATION_ONLY"
    f.__puiDurUseIcon = false
    f.__puiDurHideIconFrame = hideIconFrame
    return
  end

  f.__puiIsDurationOnly = false

  local durationEnabled = cfg.showDuration == true
  local durationAnchor = cfg.durationAnchor
  local durationUsesIcon = geometry.inlineKind == "duration"
  f.__puiDurEnabled = durationEnabled
  f.__puiDurAnchor = durationAnchor
  f.__puiDurUseIcon = durationUsesIcon
  f.__puiDurHideIconFrame = false
  f.__puiShowSpellIconNextToBar = cfg.showSpellIconNextToBar == true

  f.durFrame:ClearAllPoints()
  if durationEnabled and not durationUsesIcon then
    if durationAnchor == "TOP" then
      f.durFrame:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, gap)
      f.durFrame:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, gap)
    else
      f.durFrame:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -gap)
      f.durFrame:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -gap)
    end
    f.durFrame:SetHeight(Round(cfg.durationHeight))
    f.durFrame:Show()
  else
    f.durFrame:Hide()
  end

  f.durIconFrame:ClearAllPoints()
  if durationUsesIcon then
    local iconSize = geometry.inlineIconSize

    if isVertical then
      f.durIconFrame:SetPoint("TOP", f, "BOTTOM", 0, -gap)
    elseif geometry.inlineAnchor == "LEFT" then
      f.durIconFrame:SetPoint("RIGHT", f, "LEFT", -gap, 0)
    else
      f.durIconFrame:SetPoint("LEFT", f, "RIGHT", gap, 0)
    end
    f.durIconFrame:SetSize(iconSize, iconSize)
    f.durIconFrame:Show()
  else
    f.durIconFrame:Hide()
  end

  f.spellIconFrame:ClearAllPoints()
  if geometry.inlineKind == "spell" then
    local iconSize = geometry.inlineIconSize
    if isVertical then
      f.spellIconFrame:SetPoint("TOP", f, "BOTTOM", 0, -gap)
    else
      f.spellIconFrame:SetPoint("RIGHT", f, "LEFT", -gap, 0)
    end
    f.spellIconFrame:SetSize(iconSize, iconSize)
    f.spellIconFrame:Show()
  else
    f.spellIconFrame:Hide()
  end
end

local function _CustomBars_RebuildSegments(f, cfg)
  _CustomBars_LayoutNativeFrame(f, cfg)
  _CustomBars_ApplyAppearance(f, cfg)
end

local function _CustomBars_RegisterMover(id, f, cfg)
  if not _PCM_BB_Enabled() then
    return
  end

  local key = "PCM_CustomStackBar_" .. tostring(id)

  local function SavePosition(frame)
    _CustomBars_SaveAnchor(frame or f, cfg)
    _CustomBars_ApplyAnchor(f, cfg)
  end

  local moverOpts = {
    moduleKey = "pcm",
    moduleLabel = "Cooldown Manager",
    groupKey = "buffBars",
    groupLabel = "Custom Buff Bars",
    label = ns.Modules.CooldownManager.GetCustomBarDisplayName(cfg),
    optionsString = "CooldownManager,customTrackers,bb:" .. tostring(id),
    liveFrame = function()
      return f
    end,
    shouldShow = function()
      return cfg.enabled ~= false and _CustomBars_IsTrackedSpellAvailable(cfg)
    end,
    savePosition = SavePosition,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(key)
    end,
    quickSettings = function()
      local function RefreshGeometry()
        _CustomBars_RebuildSegments(f, cfg)
        FrameUtil:RefreshGhostMover(key)
        FrameUtil.RefreshSmartSnapState(key)
      end

      local function Rebuild()
        API.RebuildCustomBars()
        FrameUtil:RefreshGhostMover(key)
        FrameUtil.RefreshSmartSnapState(key)
      end

      return {
        ownerKey = key,
        title = ns.Modules.CooldownManager.GetCustomBarDisplayName(cfg),
        description = "Live aura bar settings.",
        controls = {
          {
            type = "slider",
            label = "Total width",
            min = 50,
            max = 600,
            step = 1,
            commitOnRelease = true,
            get = function() return cfg.width end,
            set = function(value) cfg.width = value RefreshGeometry() end,
          },
          {
            type = "slider",
            label = "Height",
            min = 5,
            max = 50,
            step = 1,
            commitOnRelease = true,
            get = function() return cfg.height end,
            set = function(value) cfg.height = value RefreshGeometry() end,
          },
          {
            type = "statusbar",
            label = "Texture",
            values = ns.OptionsUtil.BuildStatusbarValues(false),
            get = function() return cfg.stackTexture end,
            set = function(value)
              cfg.stackTexture = value
              cfg.durationTexture = value
              Rebuild()
            end,
          },
          {
            type = "slider",
            label = "Border size",
            min = 0,
            max = 12,
            step = 1,
            get = function() return cfg.borderSize end,
            set = function(value) cfg.borderSize = value Rebuild() end,
          },
          {
            type = "slider",
            label = "Font size",
            min = 0,
            max = 30,
            step = 1,
            get = function() return cfg.fontSize end,
            set = function(value) cfg.fontSize = value Rebuild() end,
          },
        },
      }
    end,
    smartSnap = {
      family = "combatBars",
      syncAxis = "WIDTH",
      syncWidthMin = cfg.orientation == "vertical" and 5 or 50,
      syncWidthMax = cfg.orientation == "vertical" and 50 or 600,
      getSyncWidth = function()
        if cfg.orientation == "vertical" then
          return cfg.height
        end
        return cfg.width
      end,
      applySyncWidth = function(width)
        if cfg.orientation == "vertical" then
          cfg.height = Round(width)
        else
          cfg.width = Round(width)
        end
        _CustomBars_RebuildSegments(f, cfg)
        FrameUtil:RefreshGhostMover(key)
      end,
      getDesign = function()
        return {
          texture = cfg.stackTexture,
          borderSize = cfg.borderSize,
          borderColor = ns.Util.CopyValue(cfg.borderColor),
          backgroundColor = ns.Util.CopyValue(cfg.backgroundColor),
        }
      end,
      applyDesign = function(design)
        if design.texture ~= nil then
          cfg.stackTexture = design.texture
          cfg.durationTexture = design.texture
        end
        if design.borderSize ~= nil then cfg.borderSize = Round(design.borderSize) end
        if design.borderColor then cfg.borderColor = ns.Util.CopyColor(design.borderColor) end
        if design.backgroundColor then cfg.backgroundColor = ns.Util.CopyColor(design.backgroundColor) end
        API.RebuildCustomBars()
        FrameUtil:RefreshGhostMover(key)
      end,
    },
  }

  FrameUtil:EnsureGhostMover(key, moverOpts)
end


_CustomBars_ApplyVisibility = function(f, cfg, isInCombat)
  if isInCombat == nil then
    isInCombat = UnitAffectingCombat("player") == true
  end
  CustomIcons:RefreshVisibility("aura:" .. tostring(f.__puiBarId), isInCombat)
  if cfg.presentation ~= "BAR" then
    f:Hide()
    f.__puiCBBVisShown = nil
    f.__puiCBBVisHidden = true
    return
  end

  if f.__puiCBBVisShown ~= true then
    f:Show()
    f.__puiCBBVisShown = true
    f.__puiCBBVisHidden = nil
  end

  local hideWhenInactive = false
  if f.__puiShowOnlyWhenActive == true then
    if f.__puiIsDurationOnly then
      hideWhenInactive = f.__puiHasActiveDurationObject ~= true
    else
      hideWhenInactive = f.__puiHasActiveAura ~= true
    end
  end

  local alpha = 1
  if hideWhenInactive then
    alpha = 0
  elseif cfg.hideOutOfCombat == true or cfg.hideOutOfCombat == 1 then
    if isInCombat == nil then
      isInCombat = UnitAffectingCombat("player")
    end
    if not isInCombat then
      alpha = Clamp(cfg.outOfCombatAlpha, 0, 100) / 100
    end
  end

  if f.__puiCBBVisAlpha ~= alpha then
    f.__puiCBBVisAlpha = alpha
    f:SetAlpha(alpha)
  end
  local attachment = _customBarsAuraDriver.attachments[f]
  local auraButton = attachment and attachment.slot.button
  if auraButton then
    _customBarsAuraDriver:ApplyButtonAlpha(auraButton, f, cfg)
  end
  PCMPresentation.SetCustomBarBuffGlowContextAlpha(
    "buff:" .. tostring(f.__puiBarId),
    alpha
  )
end

local function _CustomBars_ApplyConfig(id, cfg)
  local isLoaded = cfg.enabled ~= false
    and (cfg.presentation == "BAR" or cfg.presentation == "BUTTON")
    and _CustomBars_IsTrackedSpellAvailable(cfg)
  if not isLoaded then
    local f = _CustomBars.frames[id]
    if f then
      DurationSource:Detach(f)
      _customBarsAuraDriver:ClearGroundDuration(f)
      PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(id))
      CustomIcons:Release("aura:" .. tostring(id))
      _customBarsAuraDriver:Detach(f)
      f.__puiCfg = nil
      f.__puiIsActive = false
      f.__puiHasActiveAura = false
      f.__puiHasActiveDurationObject = false
      f:SetAlpha(0)
      f:Hide()
      f.__puiCBBVisHidden = true
      f.__puiCBBVisShown = nil
      f.__puiCBBVisAlpha = 0
    end

    local moverKey = "PCM_CustomStackBar_" .. tostring(id)
    local ghost = FrameUtil:RefreshGhostMover(moverKey)
    if ghost then
      ghost:Hide()
    end
    FrameUtil:UnregisterMover(moverKey)
    return
  end

  local f = _CustomBars_EnsureFrame(id)
  _CustomBars_ApplyAnchor(f, cfg)

  f.__puiTrackedSpellID = cfg.trackedSpellID
  f.__puiShowSpellIconNextToBar = cfg.showSpellIconNextToBar == true
  f.__puiDurHideSpellIcon = cfg.durationHideSpellIcon == true
  f.__puiDurHideIconFrame = cfg.durationHideIconFrame == true
  f.__puiIsDurationOnly = cfg.kind == "duration"
  f.__puiDurAnchor = f.__puiIsDurationOnly
    and "DURATION_ONLY"
    or cfg.durationAnchor
  f.__puiDurEnabled = cfg.showDuration ~= false
  f.__puiShowOnlyWhenActive = cfg.showOnlyWhenActive == true or cfg.showOnlyWhenActive == 1
  f.__puiCfg = cfg

  _CustomBars_RebuildSegments(f, cfg)
  if cfg.presentation == "BAR" then
    if cfg.kind == "duration" then
      local candidate = _customBarsAuraDriver:ResolveCandidate(cfg)
      DurationSource:Attach(f, cfg, candidate.spellIDs, _CustomBars_RefreshDurationSource)
    else
      DurationSource:Detach(f)
      _customBarsAuraDriver:ClearGroundDuration(f)
      PCMPresentation.ConfigureCustomBarBuffGlow("buff:" .. tostring(id), f, cfg)
      _customBarsAuraDriver:Attach(f, cfg)
    end
    f:Show()
    _CustomBars_RegisterMover(id, f, cfg)
  else
    PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(id))
    DurationSource:Detach(f)
    _customBarsAuraDriver:ClearGroundDuration(f)
    _customBarsAuraDriver:Detach(f)
    f:Hide()
    FrameUtil:UnregisterMover("PCM_CustomStackBar_" .. tostring(id))
  end

  if cfg.presentation == "BUTTON" then
    local unit, filter = DurationSource:GetAuraUnitAndFilter(cfg)
    local candidate = _customBarsAuraDriver:ResolveCandidate(cfg)
    CustomIcons:ConfigureAura("aura:" .. tostring(id), cfg, {
      auraKind = cfg.kind,
      label = ns.Modules.CooldownManager.GetCustomBarDisplayName(cfg) .. " icon",
      optionsString = "CooldownManager,customTrackers,bb:" .. tostring(id),
      moverKey = "PCM_CustomAuraIcon_" .. tostring(id),
      defaultY = -60 - ((id - 1) * 50),
      spellID = cfg.trackedSpellID,
      texture = C_Spell.GetSpellTexture(cfg.trackedSpellID),
      inCombat = UnitAffectingCombat("player") == true,
      unit = unit,
      filter = filter,
      candidateSpellIDs = candidate.spellIDs,
      maximum = cfg.kind == "duration" and 1 or cfg.maxStacks,
    })
  else
    CustomIcons:Release("aura:" .. tostring(id))
  end

  _CustomBars_ApplyVisibility(f, cfg, nil)
end

local function _CustomBars_AddSourceIndex(index, key, id)
  if not key then
    return
  end

  local bucket = index[key]
  if not bucket then
    bucket = {}
    index[key] = bucket
  end

  bucket[id] = true
end

local function _CustomBars_RebuildAll()
  local db = _GetStackBarsDB()

  wipe(_CustomBars.barsByCooldownID)
  wipe(_CustomBars.barsBySpellID)

  for id, cfg in pairs(db) do
    EnsureStackBarDefaults(cfg, id)
    _CustomBars_ApplyConfig(id, cfg)

    local f = _CustomBars.frames[id]
    if f and f.__puiCfg == cfg then
      _CustomBars_AddSourceIndex(_CustomBars.barsByCooldownID, cfg.__puiCooldownID, id)
      _CustomBars_AddSourceIndex(_CustomBars.barsBySpellID, cfg.trackedSpellID, id)
    end
  end

  local staleIDs = {}
  for id in pairs(_CustomBars.frames) do
    if not db[id] then
      staleIDs[#staleIDs + 1] = id
    end
  end

  for i = 1, #staleIDs do
    local id = staleIDs[i]
    local f = _CustomBars.frames[id]
    PCMPresentation.ReleaseCustomBarBuffGlow("buff:" .. tostring(id))
    CustomIcons:Delete("aura:" .. tostring(id))
    f.__puiCfg = nil
    f.__puiRetiredBarID = id
    _CustomBars.frames[id] = nil
    _customBarsAuraDriver:Release(f)
  end
end

local _glowAuraHiddenBySpellID = {}

_CustomBars_IsTrackedSpellAvailable = function(cfg)
  if not ns.Modules.CooldownManager.AllowsCurrentSpecialization(cfg) then
    cfg.__puiCooldownID = nil
    cfg.__puiTrackedAvailable = false
    return false
  end

  local trackedSpellID = cfg.trackedSpellID

  if InCombatLockdown() then
    return cfg.__puiTrackedAvailable == true
  end

  local cooldownID = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(
    trackedSpellID,
    cfg.__puiCooldownID
  )
  local available = false

  if cooldownID then
    local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
    if info and info.isKnown ~= nil then
      available = info.isKnown == true
    end
  end

  if not available then
    available = ns.Modules.CooldownManager.DoesPlayerKnowSavedSpell(trackedSpellID) == true
  end

  cfg.__puiCooldownID = cooldownID
  cfg.__puiTrackedAvailable = available
  return available
end

_customBarsAuraDriver = {
  attachments = setmetatable({}, { __mode = "k" }),
  slotCache = setmetatable({}, { __mode = "k" }),
  candidateCache = setmetatable({}, { __mode = "k" }),
  styleDeferred = setmetatable({}, { __mode = "k" }),
}

function _customBarsAuraDriver:IsButtonRestyleLocked()
  return C_Secrets.ShouldAurasBeSecret() == true
end

function _customBarsAuraDriver:ApplyButtonAlpha(button, f, cfg)
  if not button:CanBeAccessedInContext() then
    self.styleDeferred[f] = cfg
    return
  end

  local activeAlpha = cfg.activeAuraEnabled == true
    and cfg.activeAlpha / 100 or 1
  button:SetAlpha((f.__puiCBBVisAlpha or 1) * activeAlpha)
end

function _customBarsAuraDriver:InvalidateCandidateCache()
  wipe(self.candidateCache)
end

function _customBarsAuraDriver:ResolveCandidate(cfg)
  local trackedSpellID = cfg.trackedSpellID
  local cooldownID = cfg.__puiCooldownID
  local candidate = self.candidateCache[cfg]

  if candidate
    and candidate.trackedSpellID == trackedSpellID
    and candidate.cooldownID == cooldownID
  then
    return candidate
  end

  local resolvedCooldownID, spellIDs = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(
    trackedSpellID,
    cooldownID
  )
  if resolvedCooldownID then
    cooldownID = resolvedCooldownID
    cfg.__puiCooldownID = cooldownID
  end

  if not spellIDs then
    spellIDs = { [trackedSpellID] = true }
  end

  local signatureParts = {}
  for spellID in pairs(spellIDs) do
    signatureParts[#signatureParts + 1] = spellID
  end
  table.sort(signatureParts)

  candidate = {
    trackedSpellID = trackedSpellID,
    cooldownID = cooldownID,
    spellIDs = spellIDs,
    signature = table.concat(signatureParts, ":"),
  }
  self.candidateCache[cfg] = candidate
  return candidate
end

function _customBarsAuraDriver:SetSlotAttached(sub, attached)
  if sub.attached == attached then
    return
  end

  sub.attached = attached
  AuraSlotDriver:SetSlotActive(sub.auraSlot, attached)
end

function _customBarsAuraDriver:ApplyFont(target, fontKey, fontSize, fontFlags)
  local fontPath = ns.OptionsUtil.FetchFontPath(fontKey)

  if fontFlags == "NONE" then
    fontFlags = nil
  end

  if target.__puiFontPath ~= fontPath
    or target.__puiFontSize ~= fontSize
    or target.__puiFontFlags ~= fontFlags
  then
    target.__puiFontPath = fontPath
    target.__puiFontSize = fontSize
    target.__puiFontFlags = fontFlags
    ns.Theme.SetRuntimeFont(target, fontPath, fontSize, fontFlags)
  end

  target:SetTextColor(1, 1, 1, 1)
  target:SetShadowColor(0, 0, 0, 1)
  target:SetShadowOffset(1, -1)
end

function _customBarsAuraDriver:GetBarAppearance(cfg, duration)
  local textureKey = duration and cfg.durationTexture or cfg.stackTexture
  local texturePath = BarWidget.ResolveStatusBarTexture(textureKey)
  local orientation = cfg.orientation == "vertical" and "VERTICAL" or "HORIZONTAL"
  local reverseFill = orientation == "VERTICAL" and cfg.fillDirection == "DOWN"
    or orientation == "HORIZONTAL" and cfg.fillDirection == "LEFT"

  local r, g, b, a = _CustomBars_GetAccentRGBA()
  if cfg.useClassColor ~= false then
    r, g, b = PLAYER_CLASS_COLOR.r, PLAYER_CLASS_COLOR.g, PLAYER_CLASS_COLOR.b
  elseif cfg.barColor then
    r, g, b, a = UnpackColor(cfg.barColor)
  end

  if duration and cfg.durationBarColor then
    r, g, b, a = UnpackColor(cfg.durationBarColor)
  end

  return texturePath, orientation, reverseFill, r, g, b, a
end


function _customBarsAuraDriver:CreateChrome(button)
  return {
    background = button:CreateTexture(nil, "BACKGROUND", nil, -8),
    top = button:CreateTexture(nil, "OVERLAY", nil, 7),
    bottom = button:CreateTexture(nil, "OVERLAY", nil, 7),
    left = button:CreateTexture(nil, "OVERLAY", nil, 7),
    right = button:CreateTexture(nil, "OVERLAY", nil, 7),
  }
end

function _customBarsAuraDriver:ApplyChrome(chrome, target, bgR, bgG, bgB, bgA, borderR, borderG, borderB, borderA, borderSize, shown)
  chrome.background:ClearAllPoints()
  chrome.background:SetAllPoints(target)
  chrome.background:SetColorTexture(bgR, bgG, bgB, bgA)

  chrome.top:ClearAllPoints()
  chrome.top:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
  chrome.top:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
  chrome.top:SetHeight(borderSize)
  chrome.top:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.bottom:ClearAllPoints()
  chrome.bottom:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
  chrome.bottom:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
  chrome.bottom:SetHeight(borderSize)
  chrome.bottom:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.left:ClearAllPoints()
  chrome.left:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
  chrome.left:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
  chrome.left:SetWidth(borderSize)
  chrome.left:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.right:ClearAllPoints()
  chrome.right:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
  chrome.right:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
  chrome.right:SetWidth(borderSize)
  chrome.right:SetColorTexture(borderR, borderG, borderB, borderA)

  chrome.background:SetShown(shown)
  chrome.top:SetShown(shown)
  chrome.bottom:SetShown(shown)
  chrome.left:SetShown(shown)
  chrome.right:SetShown(shown)
end

function _customBarsAuraDriver:SetExternalChromeShown(background, top, bottom, left, right, shown)
  background:SetShown(shown)
  top:SetShown(shown)
  bottom:SetShown(shown)
  left:SetShown(shown)
  right:SetShown(shown)
end

function _customBarsAuraDriver:GetChromeColors(cfg)
  local isDuration = cfg.kind == "duration"
  local bgR, bgG, bgB, bgA = UnpackColor(isDuration and cfg.backgroundColor or DEFAULT_BACKGROUND_COLOR)
  local borderR, borderG, borderB, borderA = UnpackColor(isDuration and cfg.borderColor or DEFAULT_BORDER_COLOR)

  return bgR, bgG, bgB, bgA, borderR, borderG, borderB, borderA
end

function _customBarsAuraDriver:UpdateActivity(f)
  local attachment = self.attachments[f]
  local configured = attachment ~= nil and attachment.slot.attached
  local durationEnabled = f.__puiDurEnabled ~= false
  local durationOnly = f.__puiIsDurationOnly == true
  local durationUsesIcon = f.__puiDurUseIcon == true
  local hideIconFrame = f.__puiDurHideIconFrame == true
  local showOnlyWhenActive = f.__puiShowOnlyWhenActive == true

  if f.__puiAuraDriverActive == configured
    and f.__puiAuraDriverDurationEnabled == durationEnabled
    and f.__puiAuraDriverDurationOnly == durationOnly
    and f.__puiAuraDriverUsesIcon == durationUsesIcon
    and f.__puiAuraDriverHideIconFrame == hideIconFrame
    and f.__puiAuraDriverShowOnlyWhenActive == showOnlyWhenActive
  then
    return
  end

  f.__puiAuraDriverActive = configured
  f.__puiAuraDriverDurationEnabled = durationEnabled
  f.__puiAuraDriverDurationOnly = durationOnly
  f.__puiAuraDriverUsesIcon = durationUsesIcon
  f.__puiAuraDriverHideIconFrame = hideIconFrame
  f.__puiAuraDriverShowOnlyWhenActive = showOnlyWhenActive
  f.__puiHasActiveAura = configured
  f.__puiHasActiveDurationObject = configured and durationEnabled
  f.__puiIsActive = configured

  if durationOnly then
    f.durFrame:SetShown(configured and durationEnabled)
    f.durIconFrame:SetShown(configured and durationEnabled and not hideIconFrame)
  elseif durationUsesIcon then
    f.durFrame:Hide()
    f.durIconFrame:SetShown(configured and durationEnabled)
  else
    f.durIconFrame:Hide()
    f.durFrame:SetShown(configured and durationEnabled)
  end

  _CustomBars_ApplyVisibility(f, f.__puiCfg, _CustomBars._lastCombatState)
end

function _customBarsAuraDriver:ApplyAuraExternalChrome(f, applicationsEnabled, durationEnabled, mode)
  local secretVisibility = f.__puiShowOnlyWhenActive == true
  local durationBarEnabled = durationEnabled and (mode == "bar" or mode == "bar+icon")
  local durationFrameEnabled = durationEnabled and (mode == "icon" or mode == "bar+icon")

  self:SetExternalChromeShown(
    f.bg,
    f.__puiBorderTop,
    f.__puiBorderBottom,
    f.__puiBorderLeft,
    f.__puiBorderRight,
    not secretVisibility
  )

  self:SetExternalChromeShown(
    f.durBG,
    f.__puiDurBorderTop,
    f.__puiDurBorderBottom,
    f.__puiDurBorderLeft,
    f.__puiDurBorderRight,
    durationBarEnabled and not secretVisibility
  )

  self:SetExternalChromeShown(
    f.durIconBG,
    f.__puiDurIconBorderTop,
    f.__puiDurIconBorderBottom,
    f.__puiDurIconBorderLeft,
    f.__puiDurIconBorderRight,
    durationFrameEnabled and not secretVisibility
  )

  self:SetExternalChromeShown(
    f.spellIconBG,
    f.__puiSpellIconBorderTop,
    f.__puiSpellIconBorderBottom,
    f.__puiSpellIconBorderLeft,
    f.__puiSpellIconBorderRight,
    applicationsEnabled
      and f.__puiShowSpellIconNextToBar == true
      and not durationFrameEnabled
      and not secretVisibility
  )
end

function _customBarsAuraDriver:ApplyCombinedStyle(sub, f, cfg)
  local button = sub.button
  sub.applicationThresholdParent = f
  sub.refreshGlow = Glow.ConfigureRefresh(
    sub.refreshGlow,
    button,
    f:GetWidth(),
    f:GetHeight(),
    cfg.refreshGlowStyle,
    cfg.refreshGlowColor,
    cfg.refreshGlowDesign
  )
  local applicationsEnabled = sub.applicationsEnabled
  local textEnabled = cfg.showText ~= false
  local applicationTextEnabled = textEnabled
    and applicationsEnabled
    and cfg.fontSize > 0
  local durationBarEnabled = sub.durationEnabled and (sub.mode == "bar" or sub.mode == "bar+icon")
  local durationTextEnabled = textEnabled and durationBarEnabled and sub.textEnabled
  local durationFrameEnabled = sub.durationEnabled and (sub.mode == "icon" or sub.mode == "bar+icon")
  local durationIconEnabled = durationFrameEnabled and cfg.durationHideSpellIcon ~= true
  local secretVisibility = f.__puiShowOnlyWhenActive == true
  local activeOnlySpellIconEnabled = applicationsEnabled
    and f.__puiShowSpellIconNextToBar == true
    and not durationFrameEnabled
    and secretVisibility
  local auraIconTarget = durationFrameEnabled and f.durIconFrame
    or activeOnlySpellIconEnabled and f.spellIconFrame
    or nil
  local auraIconEnabled = durationIconEnabled or activeOnlySpellIconEnabled
  local bgR, bgG, bgB, bgA, borderR, borderG, borderB, borderA = self:GetChromeColors(cfg)
  local borderSize = f.__puiBorderThickness

  self:ApplyChrome(
    sub.applicationChrome,
    f,
    bgR, bgG, bgB, bgA,
    borderR, borderG, borderB, borderA,
    borderSize,
    secretVisibility
  )

  self:ApplyChrome(
    sub.durationChrome,
    f.durFrame,
    bgR, bgG, bgB, bgA,
    borderR, borderG, borderB, borderA,
    borderSize,
    durationBarEnabled and secretVisibility
  )

  local iconBorderSize = cfg.durationIconBorderSize > 0 and cfg.durationIconBorderSize or borderSize
  local iconBorderR, iconBorderG, iconBorderB, iconBorderA = borderR, borderG, borderB, borderA
  if cfg.durationIconBorderColor then
    iconBorderR, iconBorderG, iconBorderB, iconBorderA = UnpackColor(cfg.durationIconBorderColor)
  end

  self:ApplyChrome(
    sub.iconChrome,
    auraIconTarget or f.durIconFrame,
    bgR, bgG, bgB, bgA,
    iconBorderR, iconBorderG, iconBorderB, iconBorderA,
    iconBorderSize,
    (durationFrameEnabled and secretVisibility) or activeOnlySpellIconEnabled
  )

  if applicationsEnabled then
    local engineBar = sub.applicationBar
    sub.applicationBase:Hide()

    local texturePath, orientation, reverseFill, r, g, b, a = self:GetBarAppearance(cfg, false)
    if sub.applicationTexture ~= texturePath then
      sub.applicationTexture = texturePath
      engineBar:SetStatusBarTexture(texturePath)
    end

    if sub.applicationOrientation ~= orientation then
      sub.applicationOrientation = orientation
      engineBar:SetOrientation(orientation)
    end

    if sub.applicationReverseFill ~= reverseFill then
      sub.applicationReverseFill = reverseFill
      engineBar:SetReverseFill(reverseFill)
    end

    if sub.applicationR ~= r
      or sub.applicationG ~= g
      or sub.applicationB ~= b
      or sub.applicationA ~= a
    then
      sub.applicationR = r
      sub.applicationG = g
      sub.applicationB = b
      sub.applicationA = a
      engineBar:SetStatusBarColor(r, g, b, a)
    end

    local inset = f.__puiBorderThickness
    if sub.applicationInset ~= inset then
      sub.applicationInset = inset
      engineBar:ClearAllPoints()
      engineBar:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
      engineBar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    end

    local applicationFrameLevel = button:GetFrameLevel() + 1
    if sub.applicationFrameLevel ~= applicationFrameLevel then
      sub.applicationFrameLevel = applicationFrameLevel
      engineBar:SetFrameLevel(applicationFrameLevel)
    end

    local maxStacks = cfg.maxStacks
    sub.applicationThresholdAlpha = cfg.activeAuraEnabled == true
      and cfg.activeAlpha / 100 or 1
    engineBar:SetAlpha(1)
    engineBar:GetStatusBarTexture():SetAlpha(1)

    AuraWidget.ConfigureApplicationThresholds(
      sub,
      cfg.stackColorThresholds,
      texturePath,
      orientation,
      reverseFill,
      PLAYER_CLASS_COLOR,
      maxStacks
    )

    AuraWidget.ConfigureApplicationBar(
      sub,
      maxStacks,
      Enum.StatusBarInterpolation.Immediate
    )

    local dividerFrame = sub.applicationDividerFrame
    dividerFrame:ClearAllPoints()
    dividerFrame:SetAllPoints(engineBar)
    dividerFrame:SetFrameStrata(engineBar:GetFrameStrata())

    sub.applicationThresholdTopFrameLevel =
      engineBar:GetFrameLevel() + (sub.applicationThresholdLayerCount or 0)
    dividerFrame:SetFrameLevel(math.max(
      engineBar:GetFrameLevel() + 3,
      sub.applicationThresholdTopFrameLevel + 1
    ))
    dividerFrame:Show()

    sub.dividers = sub.dividers or {}
    local width = f:GetWidth() - (inset * 2)
    local height = f:GetHeight() - (inset * 2)

    if sub.dividerMax ~= maxStacks
      or sub.dividerOrientation ~= orientation
      or sub.dividerWidth ~= width
      or sub.dividerHeight ~= height
    then
      sub.dividerMax = maxStacks
      sub.dividerOrientation = orientation
      sub.dividerWidth = width
      sub.dividerHeight = height

      local dividerSize = Round(1)
      for i = 1, maxStacks - 1 do
        local divider = sub.dividers[i]
        if not divider then
          divider = dividerFrame:CreateTexture(nil, "OVERLAY")
          divider:SetColorTexture(0, 0, 0, 0.65)
          sub.dividers[i] = divider
        end

        divider:ClearAllPoints()
        if orientation == "VERTICAL" then
          local y = Round((height * i) / maxStacks)
          divider:SetPoint("BOTTOMLEFT", dividerFrame, "BOTTOMLEFT", 0, y)
          divider:SetPoint("BOTTOMRIGHT", dividerFrame, "BOTTOMRIGHT", 0, y)
          divider:SetHeight(dividerSize)
        else
          local x = Round((width * i) / maxStacks)
          divider:SetPoint("TOPLEFT", dividerFrame, "TOPLEFT", x, 0)
          divider:SetPoint("BOTTOMLEFT", dividerFrame, "BOTTOMLEFT", x, 0)
          divider:SetWidth(dividerSize)
        end
        divider:Show()
      end

      for i = maxStacks, #sub.dividers do
        sub.dividers[i]:Hide()
      end
    end

    if applicationTextEnabled then
      if not sub.applicationFormatter then
        local formatter = C_StringUtil.CreateNumericRuleFormatter()
        formatter:AddBreakpoint({ threshold = 0, format = "%.0f" })
        sub.applicationFormatter = formatter
      end

      self:ApplyFont(sub.applicationText, cfg.font, cfg.fontSize, cfg.outline)
      AuraWidget.ConfigureApplicationCount(sub, sub.applicationFormatter)
      local x = cfg.fontOffsetX
      local y = 2 + cfg.fontOffsetY
      if sub.applicationTextPoint ~= "BOTTOM"
        or sub.applicationTextX ~= x
        or sub.applicationTextY ~= y
      then
        sub.applicationTextPoint = "BOTTOM"
        sub.applicationTextX = x
        sub.applicationTextY = y
        sub.applicationText:ClearAllPoints()
        sub.applicationText:SetPoint("BOTTOM", sub.applicationHolder, "TOP", x, y)
      end

      local strata = f:GetFrameStrata()
      local level = math.max(
        f:GetFrameLevel() + 12,
        sub.applicationThresholdTopFrameLevel + 2
      )
      if sub.applicationHolderStrata ~= strata then
        sub.applicationHolderStrata = strata
        sub.applicationHolder:SetFrameStrata(strata)
      end
      if sub.applicationHolderLevel ~= level then
        sub.applicationHolderLevel = level
        sub.applicationHolder:SetFrameLevel(level)
      end
    else
      AuraWidget.DisableApplicationCount(sub)
    end
  else
    AuraWidget.ClearApplicationThresholdBar(sub)
    AuraWidget.DisableApplicationBar(sub)
    AuraWidget.DisableApplicationCount(sub)
    sub.applicationDividerFrame:Hide()
    if sub.dividers then
      for i = 1, #sub.dividers do
        sub.dividers[i]:Hide()
      end
      sub.dividerMax = nil
    end
  end

  if durationBarEnabled then
    local target = f.durFrame
    local engineBar = sub.durationBar
    local texturePath, orientation, reverseFill, r, g, b, a = self:GetBarAppearance(cfg, true)
    if sub.durationTexture ~= texturePath then
      sub.durationTexture = texturePath
      Pixel.SetStatusBarTexture(engineBar, texturePath)
    end

    if sub.durationOrientation ~= orientation then
      sub.durationOrientation = orientation
      engineBar:SetOrientation(orientation)
    end

    if sub.durationReverseFill ~= reverseFill then
      sub.durationReverseFill = reverseFill
      engineBar:SetReverseFill(reverseFill)
    end

    if sub.durationR ~= r
      or sub.durationG ~= g
      or sub.durationB ~= b
      or sub.durationA ~= a
    then
      sub.durationR = r
      sub.durationG = g
      sub.durationB = b
      sub.durationA = a
      engineBar:SetStatusBarColor(r, g, b, a)
    end

    if sub.durationBarTarget ~= target then
      sub.durationBarTarget = target
      engineBar:ClearAllPoints()
      engineBar:SetAllPoints(target)
    end

    local strata = target:GetFrameStrata()
    local level = target:GetFrameLevel() + 1
    if sub.durationBarStrata ~= strata then
      sub.durationBarStrata = strata
      engineBar:SetFrameStrata(strata)
    end
    if sub.durationBarLevel ~= level then
      sub.durationBarLevel = level
      engineBar:SetFrameLevel(level)
    end

    local timerDirection = cfg.durationBarFillMode == "fill"
      and Enum.StatusBarTimerDirection.ElapsedTime
      or Enum.StatusBarTimerDirection.RemainingTime

    AuraWidget.ConfigureDurationBar(
      sub,
      Enum.StatusBarInterpolation.None,
      timerDirection
    )

    if durationTextEnabled then
      self:ApplyFont(
        sub.durationText,
        cfg.durationFont,
        cfg.durationCountFontSize,
        cfg.durationOutline
      )
      AuraWidget.ConfigureDurationText(sub, BarWidget.GetDurationFormatter())
      if sub.durationTextTarget ~= target then
        sub.durationTextTarget = target
        sub.durationTextHolder:ClearAllPoints()
        sub.durationTextHolder:SetAllPoints(target)
      end

      level = target:GetFrameLevel() + 2
      if sub.durationTextStrata ~= strata then
        sub.durationTextStrata = strata
        sub.durationTextHolder:SetFrameStrata(strata)
      end
      if sub.durationTextLevel ~= level then
        sub.durationTextLevel = level
        sub.durationTextHolder:SetFrameLevel(level)
      end
    else
      AuraWidget.DisableDurationText(sub)
    end
  else
    AuraWidget.DisableDurationBar(sub)
    AuraWidget.DisableDurationText(sub)
  end

  if auraIconTarget then
    if sub.iconTarget ~= auraIconTarget then
      sub.iconTarget = auraIconTarget
      sub.icon:ClearAllPoints()
      sub.icon:SetAllPoints(auraIconTarget)
    end

    if auraIconEnabled then
      AuraWidget.ConfigureIcon(sub)
    else
      AuraWidget.DisableIcon(sub)
    end
  else
    AuraWidget.DisableIcon(sub)
  end

  if durationFrameEnabled then
    local target = f.durIconFrame

    if sub.durationCooldownTarget ~= target then
      sub.durationCooldownTarget = target
      sub.durationCooldown:ClearAllPoints()
      sub.durationCooldown:SetAllPoints(target)
    end

    local strata = target:GetFrameStrata()
    local level = target:GetFrameLevel() + 2
    if sub.durationCooldownStrata ~= strata then
      sub.durationCooldownStrata = strata
      sub.durationCooldown:SetFrameStrata(strata)
    end
    if sub.durationCooldownLevel ~= level then
      sub.durationCooldownLevel = level
      sub.durationCooldown:SetFrameLevel(level)
    end

    local hideNumbers = cfg.showText == false
      or cfg.durationCountFontSize <= 0
    if sub.durationNumbersHidden ~= hideNumbers then
      sub.durationNumbersHidden = hideNumbers
      sub.durationCooldown:SetHideCountdownNumbers(hideNumbers)
    end

    AuraWidget.ConfigureDurationCooldown(sub)

    self:ApplyFont(
      sub.durationCooldown:GetCountdownFontString(),
      cfg.durationFont,
      cfg.durationCountFontSize,
      cfg.durationOutline
    )
  else
    AuraWidget.DisableDurationCooldown(sub)
  end

  local activeAppearanceEnabled = cfg.activeAuraEnabled == true
  local activeDesaturated = activeAppearanceEnabled and cfg.desaturateActive == true
  self:ApplyButtonAlpha(button, f, cfg)
  sub.icon:SetDesaturated(activeDesaturated)
  if sub.applicationBar:GetStatusBarTexture() then
    sub.applicationBar:GetStatusBarTexture():SetDesaturated(activeDesaturated)
  end
  if sub.durationBar:GetStatusBarTexture() then
    sub.durationBar:GetStatusBarTexture():SetDesaturated(activeDesaturated)
  end
end

function _customBarsAuraDriver:ApplyStyle(f, cfg)
  if f.__puiGroundSelected == true then
    self:ApplyGroundStyle(f, cfg, f.__puiGroundParts.groundDuration)
  end
  local attachment = self.attachments[f]
  if not attachment then
    return
  end

  if self:IsButtonRestyleLocked() or not attachment.slot.button:CanBeAccessedInContext() then
    self.styleDeferred[f] = cfg
    return
  end

  self.styleDeferred[f] = nil
  self:ApplyCombinedStyle(attachment.slot, f, cfg)
end

function _customBarsAuraDriver:WireCombinedButton(button, f, cfg, sub)
  AuraWidget.BindApplicationDurationButton(button, sub)
  sub.applicationChrome = self:CreateChrome(button)
  sub.durationChrome = self:CreateChrome(button)
  sub.iconChrome = self:CreateChrome(button)
  sub.applicationDividerFrame = CreateFrame("Frame", nil, button)
  sub.applicationDividerFrame:EnableMouse(false)

  sub.applicationTexture = nil
  sub.applicationOrientation = nil
  sub.applicationReverseFill = nil
  sub.applicationR = nil
  sub.applicationG = nil
  sub.applicationB = nil
  sub.applicationA = nil
  sub.applicationInset = nil
  sub.applicationFrameLevel = nil
  sub.applicationBarEnabled = false
  sub.applicationCountEnabled = false
  sub.maxApplications = nil
  sub.applicationTextPoint = nil
  sub.applicationTextX = nil
  sub.applicationTextY = nil
  sub.applicationHolderStrata = nil
  sub.applicationHolderLevel = nil
  sub.dividers = nil
  sub.dividerMax = nil
  sub.dividerOrientation = nil
  sub.dividerWidth = nil
  sub.dividerHeight = nil

  sub.durationTexture = nil
  sub.durationOrientation = nil
  sub.durationReverseFill = nil
  sub.durationR = nil
  sub.durationG = nil
  sub.durationB = nil
  sub.durationA = nil
  sub.durationBarTarget = nil
  sub.durationBarStrata = nil
  sub.durationBarLevel = nil
  sub.durationBarEnabled = false
  sub.durationTextEnabled = false
  sub.durationTextTarget = nil
  sub.durationTextStrata = nil
  sub.durationTextLevel = nil
  sub.iconTarget = nil
  sub.iconEnabled = false
  sub.durationCooldownTarget = nil
  sub.durationCooldownStrata = nil
  sub.durationCooldownLevel = nil
  sub.durationNumbersHidden = nil
  sub.durationCooldownEnabled = false

  button:ClearAllPoints()
  button:SetAllPoints(f)
  button:SetFrameStrata(f:GetFrameStrata())
  button:SetFrameLevel(f:GetFrameLevel() + 1)
  button:EnableMouse(false)

  self:ApplyCombinedStyle(sub, f, cfg)
end

function _customBarsAuraDriver:ApplyGroundStyle(f, cfg, duration)
  local parts = f.__puiGroundParts
  if not parts then
    local button = CreateFrame("Frame", nil, f, "PUI_AuraApplicationDurationTemplate")
    parts = AuraWidget.BindApplicationDurationButton(button)
    f.__puiGroundParts = parts
    button:SetAllPoints(f)
    button:SetFrameLevel(f:GetFrameLevel() + 1)
    button:EnableMouse(false)
    parts.durationChrome = self:CreateChrome(button)
    parts.iconChrome = self:CreateChrome(button)
    parts.frameChrome = self:CreateChrome(button)
    parts.glow = Glow.Create(button, f:GetWidth(), f:GetHeight(), "NONE", cfg.buffGlowColor)
    parts.durationBinding = BarWidget.CreateDurationBinding(parts.durationText)
    parts.expiryCooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    parts.expiryCooldown:SetAllPoints(f)
    parts.expiryCooldown:SetDrawSwipe(false)
    parts.expiryCooldown:SetDrawEdge(false)
    parts.expiryCooldown:SetDrawBling(false)
    parts.expiryCooldown:SetHideCountdownNumbers(true)
    parts.expiryCooldown:SetScript("OnCooldownDone", function()
      DurationSource:Expire(f)
    end)
    button:Hide()
  end

  parts.groundDuration = duration
  local texture, orientation, reverse, r, g, b, a = self:GetBarAppearance(cfg, true)
  parts.button:SetFrameStrata(f:GetFrameStrata())
  local bar = parts.durationBar
  Pixel.SetStatusBarTexture(bar, texture)
  bar:SetOrientation(orientation)
  bar:SetReverseFill(reverse)
  bar:SetStatusBarColor(r, g, b, a)
  bar:ClearAllPoints()
  bar:SetAllPoints(f.durFrame)
  bar:SetFrameStrata(f.durFrame:GetFrameStrata())
  bar:SetFrameLevel(f.durFrame:GetFrameLevel() + 1)
  bar:Show()
  parts.durationDirection = cfg.durationBarFillMode == "fill"
    and Enum.StatusBarTimerDirection.ElapsedTime or Enum.StatusBarTimerDirection.RemainingTime
  parts.durationTextHolder:ClearAllPoints()
  parts.durationTextHolder:SetAllPoints(f.durFrame)
  parts.durationTextHolder:SetFrameStrata(bar:GetFrameStrata())
  parts.durationTextHolder:SetFrameLevel(bar:GetFrameLevel() + 2)
  local textEnabled = cfg.showText ~= false and cfg.durationCountFontSize > 0
  parts.durationTextHolder:SetShown(textEnabled)
  self:ApplyFont(parts.durationText, cfg.durationFont, cfg.durationCountFontSize, cfg.durationOutline)
  parts.icon:ClearAllPoints()
  parts.icon:SetAllPoints(f.durIconFrame)
  parts.icon:SetTexture(C_Spell.GetSpellTexture(cfg.trackedSpellID))
  parts.icon:SetShown(cfg.durationHideIconFrame ~= true and cfg.durationHideSpellIcon ~= true)
  parts.durationCooldown:ClearAllPoints()
  parts.durationCooldown:SetAllPoints(f.durIconFrame)
  parts.durationCooldown:SetFrameStrata(f.durIconFrame:GetFrameStrata())
  parts.durationCooldown:SetFrameLevel(f.durIconFrame:GetFrameLevel() + 2)
  parts.durationCooldown:SetHideCountdownNumbers(not textEnabled)
  self:ApplyFont(parts.durationCooldown:GetCountdownFontString(),
    cfg.durationFont, cfg.durationCountFontSize, cfg.durationOutline)
  parts.durationCooldown:SetShown(cfg.durationHideIconFrame ~= true)

  local bgR, bgG, bgB, bgA, edgeR, edgeG, edgeB, edgeA = self:GetChromeColors(cfg)
  local activeOnly = f.__puiShowOnlyWhenActive == true
  self:SetExternalChromeShown(f.bg, f.__puiBorderTop, f.__puiBorderBottom,
    f.__puiBorderLeft, f.__puiBorderRight, not activeOnly)
  self:SetExternalChromeShown(f.durBG, f.__puiDurBorderTop, f.__puiDurBorderBottom,
    f.__puiDurBorderLeft, f.__puiDurBorderRight, false)
  self:SetExternalChromeShown(f.durIconBG, f.__puiDurIconBorderTop, f.__puiDurIconBorderBottom,
    f.__puiDurIconBorderLeft, f.__puiDurIconBorderRight, false)
  f.durIconTex:Hide()
  self:ApplyChrome(parts.frameChrome, f,
    bgR, bgG, bgB, bgA, edgeR, edgeG, edgeB, edgeA, f.__puiBorderThickness, activeOnly)
  self:ApplyChrome(parts.durationChrome, f.durFrame,
    bgR, bgG, bgB, bgA, edgeR, edgeG, edgeB, edgeA, f.__puiBorderThickness, true)
  local iconEdgeR, iconEdgeG, iconEdgeB, iconEdgeA = edgeR, edgeG, edgeB, edgeA
  if cfg.durationIconBorderColor then
    iconEdgeR, iconEdgeG, iconEdgeB, iconEdgeA = UnpackColor(cfg.durationIconBorderColor)
  end
  self:ApplyChrome(parts.iconChrome, f.durIconFrame,
    bgR, bgG, bgB, bgA, iconEdgeR, iconEdgeG, iconEdgeB, iconEdgeA,
    cfg.durationIconBorderSize > 0 and cfg.durationIconBorderSize or f.__puiBorderThickness,
    cfg.durationHideIconFrame ~= true)
  local glowStyle = "NONE"
  if duration ~= nil and cfg.buffGlowEnabled == true
    and (cfg.buffGlowSpellID == nil or cfg.buffGlowSpellID == cfg.trackedSpellID)
  then
    glowStyle = cfg.activeGlowStyle
    if glowStyle == "NONE" then glowStyle = "PIXEL" end
  end
  parts.glowColor = cfg.buffGlowColor
  Glow.Configure(parts.glow, f:GetWidth(), f:GetHeight(), glowStyle,
    parts.glowColor, cfg.buffGlowDesign, cfg.buffGlowThickness)
  local appearanceEnabled = cfg.activeAuraEnabled == true
  local desaturated = appearanceEnabled and cfg.desaturateActive == true
  parts.icon:SetDesaturated(desaturated)
  bar:GetStatusBarTexture():SetDesaturated(desaturated)
  parts.button:SetAlpha(appearanceEnabled and cfg.activeAlpha / 100 or 1)
  if parts.groundDuration then
    bar:SetTimerDuration(parts.groundDuration, Enum.StatusBarInterpolation.None, parts.durationDirection)
    parts.durationBinding:SetDuration(parts.groundDuration)
    if textEnabled then parts.durationBinding:Enable() else parts.durationBinding:Disable() end
  end
end

function _customBarsAuraDriver:ClearGroundDuration(f)
  f.__puiGroundSelected = nil
  local parts = f.__puiGroundParts
  if not parts then return end
  parts.groundDuration = nil
  parts.button:Hide()
  parts.expiryCooldown:Clear()
  parts.durationCooldown:Clear()
  parts.durationBinding:Disable()
  parts.durationText:SetText("")
  Glow.Configure(parts.glow, f:GetWidth(), f:GetHeight(), "NONE", parts.glowColor)
  BarWidget.StopTimerBar(parts.durationBar)
end

_CustomBars_RefreshDurationSource = function(f, duration, useAura)
  local cfg = f.__puiCfg
  if useAura then
    _customBarsAuraDriver:ClearGroundDuration(f)
    PCMPresentation.ConfigureCustomBarBuffGlow("buff:" .. tostring(f.__puiBarId), f, cfg)
    _customBarsAuraDriver:Attach(f, cfg)
    return
  end

  if cfg.buffGlowSpellID == nil or cfg.buffGlowSpellID == cfg.trackedSpellID then
    PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(f.__puiBarId))
  else
    PCMPresentation.ConfigureCustomBarBuffGlow("buff:" .. tostring(f.__puiBarId), f, cfg)
  end
  _customBarsAuraDriver:Detach(f)
  f.__puiGroundSelected = true
  _customBarsAuraDriver:ApplyGroundStyle(f, cfg, duration)
  local parts = f.__puiGroundParts
  local active = duration ~= nil
  parts.button:SetShown(active)
  f.durFrame:SetShown(active)
  f.durIconFrame:SetShown(active and cfg.durationHideIconFrame ~= true)
  f.__puiHasActiveAura = false
  f.__puiHasActiveDurationObject = active
  f.__puiIsActive = active
  if active then
    parts.durationCooldown:SetCooldownFromDurationObject(duration, true)
    parts.expiryCooldown:SetCooldownFromDurationObject(duration, true)
  else
    parts.durationBinding:Disable()
    parts.durationText:SetText("")
    BarWidget.StopTimerBar(parts.durationBar)
    parts.durationCooldown:Clear()
    parts.expiryCooldown:Clear()
  end
  _CustomBars_ApplyVisibility(f, cfg, _CustomBars._lastCombatState)
end

function _customBarsAuraDriver:CreateSlot(unit, filter, candidate, f, cfg, applicationsEnabled, durationEnabled, mode, textEnabled)
  local frameCache = self.slotCache[f]
  if not frameCache then
    frameCache = {}
    self.slotCache[f] = frameCache
  end

  local sub = frameCache[unit]
  if sub then
    sub.unit = unit
    sub.applicationsEnabled = applicationsEnabled
    sub.durationEnabled = durationEnabled
    sub.mode = mode
    sub.textEnabled = textEnabled

    if sub.filter ~= filter then
      sub.filter = filter
      AuraSlotDriver:SetSlotFilter(sub.auraSlot, filter)
    end

    if sub.candidateSignature ~= candidate.signature or sub.attached ~= true then
      sub.candidate = candidate
      sub.candidateSignature = candidate.signature
      AuraSlotDriver:SetSlotCandidates(sub.auraSlot, {
        includeSpellIDs = candidate.spellIDs,
      })
    end

    AuraWidget.ConfigureApplicationThresholdSource(
      "CooldownManager", sub, sub.auraSlot, candidate.spellIDs
    )
    self:SetSlotAttached(sub, true)

    if self:IsButtonRestyleLocked() or not sub.button:CanBeAccessedInContext() then
      self.styleDeferred[f] = cfg
    else
      self.styleDeferred[f] = nil
      self:ApplyCombinedStyle(sub, f, cfg)
    end

    return sub
  end

  sub = {
    filter = filter,
    candidate = candidate,
    candidateSignature = candidate.signature,
    unit = unit,
    attached = false,
    applicationsEnabled = applicationsEnabled,
    durationEnabled = durationEnabled,
    mode = mode,
    textEnabled = textEnabled,
  }
  frameCache[unit] = sub

  sub.auraSlot = AuraSlotDriver:CreateSlot(unit, filter, {
    candidateFilters = { includeSpellIDs = candidate.spellIDs },
    templateNames = { "PUI_AuraApplicationDurationTemplate" },
    initializeFrame = function(button)
      self:WireCombinedButton(button, f, cfg, sub)
    end,
  })

  AuraWidget.ConfigureApplicationThresholdSource(
    "CooldownManager", sub, sub.auraSlot, candidate.spellIDs
  )
  self:SetSlotAttached(sub, true)
  return sub
end

function _customBarsAuraDriver:GetMode(f, cfg)
  if cfg.kind == "duration" then
    return cfg.durationHideIconFrame == true and "bar" or "bar+icon"
  end

  return f.__puiDurUseIcon == true and "icon" or "bar"
end

function _customBarsAuraDriver:Detach(f)
  self.styleDeferred[f] = nil

  local attachment = self.attachments[f]
  if not attachment then
    return
  end

  local sub = attachment.slot
  AuraWidget.ClearApplicationThresholdBar(sub)
  self:SetSlotAttached(sub, false)
  sub.applicationsEnabled = false
  sub.durationEnabled = false
  sub.candidate = nil
  sub.candidateSignature = nil

  self.attachments[f] = nil
  self:UpdateActivity(f)
end

function _customBarsAuraDriver:Release(f)
  DurationSource:Detach(f)
  self:ClearGroundDuration(f)
  self.styleDeferred[f] = nil

  local frameCache = self.slotCache[f]
  if frameCache then
    self.attachments[f] = nil

    for _, sub in pairs(frameCache) do
      AuraWidget.ClearApplicationThresholdBar(sub)
      self:SetSlotAttached(sub, false)
      sub.applicationsEnabled = false
      sub.durationEnabled = false
      sub.candidate = nil
      sub.candidateSignature = nil
    end
  else
    self.attachments[f] = nil
  end

  if f.__puiCfg then
    self:UpdateActivity(f)
  else
    f.__puiAuraDriverActive = false
    f.__puiHasActiveAura = false
    f.__puiHasActiveDurationObject = false
    f.__puiIsActive = false
    f.durFrame:Hide()
    f.durIconFrame:Hide()
    f.spellIconFrame:Hide()
    f:Hide()
  end

  _CustomBars_CompleteFrameRetirement(f)
end

function _customBarsAuraDriver:Attach(f, cfg)
  local applicationsEnabled = cfg.enabled ~= false and cfg.kind ~= "duration"
  local durationEnabled = cfg.enabled ~= false and (cfg.kind == "duration" or cfg.showDuration == true)
  if (not applicationsEnabled and not durationEnabled) or not _CustomBars_IsTrackedSpellAvailable(cfg) then
    self:Detach(f)
    return
  end

  local unit, filter = DurationSource:GetAuraUnitAndFilter(cfg)
  local candidate = self:ResolveCandidate(cfg)
  local mode = self:GetMode(f, cfg)
  local textEnabled = cfg.durationCountFontSize > 0
  local previous = self.attachments[f]

  if previous and previous.slot.unit ~= unit then
    local oldSub = previous.slot
    AuraWidget.ClearApplicationThresholdBar(oldSub)
    self:SetSlotAttached(oldSub, false)
    oldSub.applicationsEnabled = false
    oldSub.durationEnabled = false
    oldSub.candidate = nil
    oldSub.candidateSignature = nil
  end

  self:ApplyAuraExternalChrome(f, applicationsEnabled, durationEnabled, mode)

  local slot = self:CreateSlot(
    unit,
    filter,
    candidate,
    f,
    cfg,
    applicationsEnabled,
    durationEnabled,
    mode,
    textEnabled
  )

  self.attachments[f] = {
    unit = unit,
    slot = slot,
  }

  self:UpdateActivity(f)
end

function _customBarsAuraDriver:FlushDeferred()
  if self:IsButtonRestyleLocked() then
    return
  end

  local deferred = {}
  for f, cfg in pairs(self.styleDeferred) do
    deferred[#deferred + 1] = { f, cfg }
  end
  for i = 1, #deferred do
    self:ApplyStyle(deferred[i][1], deferred[i][2])
  end
end

function _customBarsAuraDriver:DetachAll()
  wipe(self.styleDeferred)

  local frames = {}
  for f in pairs(self.attachments) do
    frames[#frames + 1] = f
  end
  for i = 1, #frames do
    self:Detach(frames[i])
  end
end

local function _BB_ApplyViewerIconHiddenState()
  ns.PCMAuraRuntime:RefreshBuffIconVisibility()
end

local function _BB_CustomTrackerUsesAuraGlow(cfg)
  if cfg.enabled == false
    or cfg.buffGlowHideViewerIcon ~= true
    or ns.Modules.CooldownManager.AllowsCurrentSpecialization(cfg) ~= true
  then
    return false
  end

  if cfg.presentation == "BAR" then
    local auraTracker = cfg.kind == "duration" or cfg.kind == "stack"
    if auraTracker then
      return cfg.buffGlowEnabled == true
    end
    return cfg.activeAuraEnabled == true and cfg.activeGlowStyle ~= "NONE"
  end

  if cfg.presentation == "BUTTON" then
    local auraKind = cfg.kind == "duration" or cfg.kind == "stack"
    return cfg.icon.activeAuraGlowStyle ~= nil
      and cfg.icon.activeAuraGlowStyle ~= "NONE"
      and (auraKind or cfg.icon.activeAuraEnabled == true)
  end

  return false
end

local function _BB_GetCustomTrackerGlowAuraSpellID(cfg)
  if cfg.presentation == "BUTTON" and (cfg.kind == "duration" or cfg.kind == "stack") then
    return cfg.trackedSpellID
  end

  return cfg.buffGlowSpellID or cfg.trackedSpellID
end

local function _BB_RebuildGlowAuraHiddenState()
  wipe(_glowAuraHiddenBySpellID)

  local resolved = {}

  local function AddSpell(spellID)
    if not spellID then
      return
    end

    local spellIDs = resolved[spellID]
    if spellIDs == nil then
      local _, resolvedSpellIDs = ns.Modules.CooldownManager:ResolveCustomBarAuraEntry(spellID)
      spellIDs = resolvedSpellIDs or false
      resolved[spellID] = spellIDs
    end

    if spellIDs then
      for resolvedSpellID in pairs(spellIDs) do
        _glowAuraHiddenBySpellID[resolvedSpellID] = true
      end
    else
      _glowAuraHiddenBySpellID[spellID] = true
    end
  end

  local function AddStore(store)
    for _, cfg in pairs(store) do
      if _BB_CustomTrackerUsesAuraGlow(cfg) then
        AddSpell(_BB_GetCustomTrackerGlowAuraSpellID(cfg))
      end
    end
  end

  AddStore(ns.Modules.CooldownManager.GetSpellBarsDB())
  AddStore(ns.Modules.CooldownManager.GetCooldownStackBarsDB())
  AddStore(_GetStackBarsDB())
end

local function _BB_RefreshViewerHiddenState()
  _BB_RebuildGlowAuraHiddenState()

  local needsViewerIdentity = next(_glowAuraHiddenBySpellID) ~= nil

  if not needsViewerIdentity then
    local db = _GetStackBarsDB()
    for _, cfg in pairs(db) do
      if cfg.enabled ~= false and cfg.hideViewerIcon == true then
        needsViewerIdentity = true
        break
      end
    end
  end

  BB.__puiNeedsViewerIdentity = needsViewerIdentity
  _BB_ApplyViewerIconHiddenState()
end

function API.RefreshViewerHiddenState()
  _BB_RefreshViewerHiddenState()
end

function API.ShouldHideViewerEntry(entry)
  local spellIDs = entry.identitySpellIDs
  for index = 1, #spellIDs do
    local spellID = spellIDs[index]
    if _glowAuraHiddenBySpellID[spellID] then
      return true
    end
  end

  local db = _GetStackBarsDB()
  local bucket = _CustomBars.barsByCooldownID[entry.cooldownID]
  if bucket then
    for id in pairs(bucket) do
      local cfg = db[id]
      if cfg and cfg.enabled ~= false and cfg.hideViewerIcon == true then
        return true
      end
    end
  end
  for index = 1, #spellIDs do
    bucket = _CustomBars.barsBySpellID[spellIDs[index]]
    if bucket then
      for id in pairs(bucket) do
        local cfg = db[id]
        if cfg and cfg.enabled ~= false and cfg.hideViewerIcon == true then
          return true
        end
      end
    end
  end
  return false
end


local function _CustomBars_DeleteRuntimeBar(id)
  local f = _CustomBars.frames[id]
  if not f then
    return
  end

  PCMPresentation.ReleaseCustomBarBuffGlow("buff:" .. tostring(id))
  CustomIcons:Delete("aura:" .. tostring(id))
  f.__puiCfg = nil
  f.__puiRetiredBarID = id
  _CustomBars.frames[id] = nil
  _customBarsAuraDriver:Release(f)

  local moverKey = "PCM_CustomStackBar_" .. tostring(id)
  local ghost = FrameUtil:RefreshGhostMover(moverKey)
  if ghost then
    ghost:Hide()
  end
  FrameUtil:UnregisterMover(moverKey)
end

-- NOTE: API exports for stack bar creation/defaults are wired after the helper
-- functions are defined (later in this file).

local function _BB_RebuildCustomBars()
  if not _PCM_BB_Enabled() then
    return
  end

  _CustomBars_RebuildAll()

  local db = _GetStackBarsDB()
  for id, cfg in pairs(db) do
    if cfg.enabled ~= false then
      FrameUtil.RefreshSmartSnapState("PCM_CustomStackBar_" .. tostring(id))
    end
  end

  _BB_RefreshViewerHiddenState()
end

API.RebuildCustomBars = _BB_RebuildCustomBars

function API.DeleteCustomBar(id)
  FrameUtil.ClearSmartSnapForKey("PCM_CustomStackBar_" .. tostring(id))

  _GetStackBarsDB()[id] = nil
  _CustomBars_DeleteRuntimeBar(id)
  API.RebuildCustomBars()
end


-- Ensure custom bars are built on reload without needing to open options.
local _bbStartupDid = false
local _bbRebuildQueued = false
local _bbAvailabilityRefreshQueued = false
local _bbDeferredFlushQueued = false
local _bbWorkFrame = _G.CreateFrame("Frame")
_bbWorkFrame:Hide()

local function _BB_QueueWork()
  _bbWorkFrame:Show()
end

local function _BB_ScheduleRebuildPasses()
  if _bbRebuildQueued then
    return
  end

  _bbRebuildQueued = true
  _BB_QueueWork()
end

local function _BB_StartupRebuild()
  if not _PCM_BB_Enabled() or _bbStartupDid then
    return
  end

  _bbStartupDid = true
  API.RebuildCustomBars()
end


function API.RefreshCustomBarStyle(id)
  local frame = _CustomBars.frames[id]
  if not frame or not frame.__puiCfg then
    return
  end

  _customBarsAuraDriver:ApplyStyle(frame, frame.__puiCfg)
  local cfg = frame.__puiCfg
  if frame.__puiGroundSelected ~= true
    or (cfg.buffGlowSpellID ~= nil and cfg.buffGlowSpellID ~= cfg.trackedSpellID)
  then
    PCMPresentation.RefreshCustomBarBuffGlowStyle("buff:" .. tostring(id), cfg)
  end
end

function BB:ApplySettings(flags)
  if not _PCM_BB_Enabled() then
    return
  end

  if flags.profile == true then
    _cache.cm = nil
  end

  if flags.theme == true then
    for _, frame in pairs(_CustomBars.frames) do
      local cfg = frame.__puiCfg
      if cfg then
        _CustomBars_ApplyAppearance(frame, cfg)
        _customBarsAuraDriver:ApplyStyle(frame, cfg)
      end
    end
  end
end

function BB:SoftRebuild(flags)
  if not _PCM_BB_Enabled() then
    return
  end

  if flags.profile == true or flags.layout == true or flags.movers == true then
    _BB_ScheduleRebuildPasses()
  end
end

function BB:_OnVisibilityEvent(event)
  local isInCombat = event == "PLAYER_REGEN_DISABLED"
  _CustomBars._lastCombatState = isInCombat

  for _, f in pairs(_CustomBars.frames) do
    if f.__puiCfg then
      _CustomBars_ApplyVisibility(f, f.__puiCfg, isInCombat)
    end
  end
end

local function _BB_RefreshTrackedSpellAvailability()
  if not _PCM_BB_Enabled() then
    return false
  end

  _customBarsAuraDriver:InvalidateCandidateCache()

  local db = _GetStackBarsDB()
  local changed = false

  for _, cfg in pairs(db) do
    if cfg.enabled ~= false then
      local previousCooldownID = cfg.__puiCooldownID
      local previousAvailable = cfg.__puiTrackedAvailable == true
      local available = _CustomBars_IsTrackedSpellAvailable(cfg)

      if available ~= previousAvailable or cfg.__puiCooldownID ~= previousCooldownID then
        changed = true
      end
    end
  end

  if changed then
    API.RebuildCustomBars()
  end

  return changed
end

local function _BB_QueueTrackedSpellAvailabilityRefresh()
  if InCombatLockdown() then
    BB.__puiPendingTrackedAvailabilityRefresh = true
    return
  end

  if _bbAvailabilityRefreshQueued then
    return
  end

  _bbAvailabilityRefreshQueued = true
  _BB_QueueWork()
end

_bbWorkFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()

  local rebuild = _bbRebuildQueued
  local availability = _bbAvailabilityRefreshQueued
  local deferred = _bbDeferredFlushQueued

  _bbRebuildQueued = false
  _bbAvailabilityRefreshQueued = false
  _bbDeferredFlushQueued = false

  if rebuild and _PCM_BB_Enabled() then
    API.RebuildCustomBars()
  end

  if availability then
    _BB_RefreshTrackedSpellAvailability()
  end

  if deferred then
    _customBarsAuraDriver:FlushDeferred()
    CustomIcons:FlushAuraStyles()
  end
end)

function API.RefreshAfterTalentSwap()
  _customBarsAuraDriver:InvalidateCandidateCache()
  API.RebuildCustomBars()
end


function BB:_OnPlayerRegenEnabled()
  self:_OnVisibilityEvent("PLAYER_REGEN_ENABLED")

  if self.__puiPendingTrackedAvailabilityRefresh then
    self.__puiPendingTrackedAvailabilityRefresh = nil
    _BB_QueueTrackedSpellAvailabilityRefresh()
  end
end

function BB:_OnSpellsChanged()
  if ns.PCM_IsTransitionPending() then
    return
  end

  _BB_QueueTrackedSpellAvailabilityRefresh()
end

function BB:_OnCooldownViewerDataLoaded()
  if ns.PCM_IsTransitionPending() then
    return
  end

  _BB_QueueTrackedSpellAvailabilityRefresh()
end

function BB:_OnCooldownViewerSpellOverrideUpdated(baseSpellID, overrideSpellID)
  if ns.PCM_IsTransitionPending() or IsSecret(baseSpellID) or type(baseSpellID) ~= "number" then
    return
  end
  if overrideSpellID ~= nil
    and (IsSecret(overrideSpellID) or type(overrideSpellID) ~= "number")
  then
    return
  end

  for _, cfg in pairs(_GetStackBarsDB()) do
    if cfg.enabled ~= false then
      local trackedSpellID = cfg.trackedSpellID
      local candidate = _customBarsAuraDriver.candidateCache[cfg]
      local spellIDs = candidate and candidate.spellIDs
      if not spellIDs
        or trackedSpellID == baseSpellID
        or trackedSpellID == overrideSpellID
        or spellIDs[baseSpellID]
        or (overrideSpellID and spellIDs[overrideSpellID])
      then
        _BB_QueueTrackedSpellAvailabilityRefresh()
        return
      end
    end
  end
end

function BB:_OnCooldownViewerTableHotfixed()
  if ns.PCM_IsTransitionPending() then
    return
  end

  _BB_QueueTrackedSpellAvailabilityRefresh()
end

PCMRuntime:RegisterSubscriber("CustomBuffBars", {
  OnLifecycleEvent = function(event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
      _BB_StartupRebuild()
    elseif event == "PLAYER_REGEN_DISABLED" then
      BB:_OnVisibilityEvent(event)
    elseif event == "PLAYER_REGEN_ENABLED" then
      BB:_OnPlayerRegenEnabled()
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
      _bbDeferredFlushQueued = true
      _BB_QueueWork()
    elseif event == "SPELLS_CHANGED" then
      BB:_OnSpellsChanged()
    elseif event == "COOLDOWN_VIEWER_DATA_LOADED" then
      BB:_OnCooldownViewerDataLoaded()
    elseif event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
      BB:_OnCooldownViewerSpellOverrideUpdated(...)
    elseif event == "COOLDOWN_VIEWER_TABLE_HOTFIXED" then
      BB:_OnCooldownViewerTableHotfixed()
    end
  end,
})

function BB:OnInitialize()
  self:SetEnabledState(false)
end

function BB:OnEnable()
  if not _PCM_BB_Enabled() then
    self:Disable()
    return
  end

  if not self.__puiCustomBarsScaleListener then
    self.__puiCustomBarsScaleListener = function()
      API.RebuildCustomBars()
    end
    FrameScale:RegisterScaleListener(self.__puiCustomBarsScaleListener)
  end

  PCMRuntime:SetSubscriberEnabled("CustomBuffBars", true)
  ns.PCMAuraRuntime:SetBuffIconHiddenResolver(function(entry)
    return API.ShouldHideViewerEntry(entry)
  end)
  _BB_StartupRebuild()
end

function BB:OnDisable()
  PCMRuntime:SetSubscriberEnabled("CustomBuffBars", false)
  ns.PCMAuraRuntime:SetBuffIconHiddenResolver(nil)

  _bbWorkFrame:Hide()
  _bbRebuildQueued = false
  _bbAvailabilityRefreshQueued = false
  _bbDeferredFlushQueued = false
  _bbStartupDid = false

  wipe(_glowAuraHiddenBySpellID)
  self.__puiNeedsViewerIdentity = nil
  if self.__puiCustomBarsScaleListener then
    FrameScale:UnregisterScaleListener(self.__puiCustomBarsScaleListener)
    self.__puiCustomBarsScaleListener = nil
  end

  _customBarsAuraDriver:DetachAll()

  for id, f in pairs(_CustomBars.frames) do
    DurationSource:Detach(f)
    _customBarsAuraDriver:ClearGroundDuration(f)
    PCMPresentation.DisableCustomBarBuffGlow("buff:" .. tostring(id))
    CustomIcons:Release("aura:" .. tostring(id))
    f:Hide()
  end
end


local function AddStackBar(cfg)
  local stackBars = _GetStackBarsDB()
  local nextId = 1
  for id in pairs(stackBars) do
    if id >= nextId then
      nextId = id + 1
    end
  end

  cfg.specAssignments = {
    [ns.Modules.CooldownManager:GetCurrentSpecializationID()] = { enabled = true },
  }
  stackBars[nextId] = EnsureStackBarDefaults(cfg, nextId)
  return nextId, cfg
end

local function CreateNewStackBar()
  return AddStackBar({ kind = "stack" })
end

local function CreateNewDurationBar()
  return AddStackBar({
    kind = "duration",
    durationSource = "automatic",
    auraTrackMode = "automatic",
    durationAnchor = "LEFT",
  })
end


_PCM_BB_Enabled = P:Def("_PCM_BB_Enabled", _PCM_BB_Enabled)
_GetBuffsDB = P:Def("_GetBuffsDB", _GetBuffsDB)
_GetStackBarsDB = P:Def("_GetStackBarsDB", _GetStackBarsDB)
_CustomBars_GetAccentRGBA = P:Def("_CustomBars_GetAccentRGBA", _CustomBars_GetAccentRGBA)
_CustomBars_GetLayoutGeometry = P:Def("_CustomBars_GetLayoutGeometry", _CustomBars_GetLayoutGeometry)
_CustomBars_GetAnchorVisualOffset = P:Def("_CustomBars_GetAnchorVisualOffset", _CustomBars_GetAnchorVisualOffset)
_CustomBars_ApplyAnchor = P:Def("_CustomBars_ApplyAnchor", _CustomBars_ApplyAnchor)
_CustomBars_SaveAnchor = P:Def("_CustomBars_SaveAnchor", _CustomBars_SaveAnchor)
_CustomBars_ApplyExternalChrome = P:Def("_CustomBars_ApplyExternalChrome", _CustomBars_ApplyExternalChrome)
_CustomBars_ApplyAppearance = P:Def("_CustomBars_ApplyAppearance", _CustomBars_ApplyAppearance)
_CustomBars_CreateChrome = P:Def("_CustomBars_CreateChrome", _CustomBars_CreateChrome)
_CustomBars_CreateNativeAnchor = P:Def("_CustomBars_CreateNativeAnchor", _CustomBars_CreateNativeAnchor)
_CustomBars_EnsureFrame = P:Def("_CustomBars_EnsureFrame", _CustomBars_EnsureFrame)
_CustomBars_CompleteFrameRetirement = P:Def("_CustomBars_CompleteFrameRetirement", _CustomBars_CompleteFrameRetirement)
_CustomBars_LayoutNativeFrame = P:Def("_CustomBars_LayoutNativeFrame", _CustomBars_LayoutNativeFrame)
_CustomBars_RebuildSegments = P:Def("_CustomBars_RebuildSegments", _CustomBars_RebuildSegments)
_CustomBars_RegisterMover = P:Def("_CustomBars_RegisterMover", _CustomBars_RegisterMover)
_CustomBars_ApplyVisibility = P:Def("_CustomBars_ApplyVisibility", _CustomBars_ApplyVisibility)
_CustomBars_ApplyConfig = P:Def("_CustomBars_ApplyConfig", _CustomBars_ApplyConfig)
_CustomBars_AddSourceIndex = P:Def("_CustomBars_AddSourceIndex", _CustomBars_AddSourceIndex)
_CustomBars_RebuildAll = P:Def("_CustomBars_RebuildAll", _CustomBars_RebuildAll)
_CustomBars_IsTrackedSpellAvailable = P:Def("_CustomBars_IsTrackedSpellAvailable", _CustomBars_IsTrackedSpellAvailable)
_BB_ApplyViewerIconHiddenState = P:Def("_BB_ApplyViewerIconHiddenState", _BB_ApplyViewerIconHiddenState)
_CustomBars_DeleteRuntimeBar = P:Def("_CustomBars_DeleteRuntimeBar", _CustomBars_DeleteRuntimeBar)
_BB_RebuildCustomBars = P:Def("_BB_RebuildCustomBars", _BB_RebuildCustomBars)
_BB_ScheduleRebuildPasses = P:Def("_BB_ScheduleRebuildPasses", _BB_ScheduleRebuildPasses)
_BB_StartupRebuild = P:Def("_BB_StartupRebuild", _BB_StartupRebuild)
_BB_RefreshTrackedSpellAvailability = P:Def("_BB_RefreshTrackedSpellAvailability", _BB_RefreshTrackedSpellAvailability)
_BB_QueueTrackedSpellAvailabilityRefresh = P:Def("_BB_QueueTrackedSpellAvailabilityRefresh", _BB_QueueTrackedSpellAvailabilityRefresh)
EnsureStackBarDefaults = P:Def("EnsureStackBarDefaults", EnsureStackBarDefaults)
CreateNewStackBar = P:Def("CreateNewStackBar", CreateNewStackBar)
CreateNewDurationBar = P:Def("CreateNewDurationBar", CreateNewDurationBar)

BB.ApplySettings = P:Def("BB:ApplySettings", BB.ApplySettings)
BB.SoftRebuild = P:Def("BB:SoftRebuild", BB.SoftRebuild)
BB._OnVisibilityEvent = P:Def("BB:_OnVisibilityEvent", BB._OnVisibilityEvent)
BB._OnPlayerRegenEnabled = P:Def("BB:_OnPlayerRegenEnabled", BB._OnPlayerRegenEnabled)
BB._OnSpellsChanged = P:Def("BB:_OnSpellsChanged", BB._OnSpellsChanged)
BB._OnCooldownViewerDataLoaded = P:Def("BB:_OnCooldownViewerDataLoaded", BB._OnCooldownViewerDataLoaded)
BB._OnCooldownViewerSpellOverrideUpdated = P:Def("BB:_OnCooldownViewerSpellOverrideUpdated", BB._OnCooldownViewerSpellOverrideUpdated)
BB._OnCooldownViewerTableHotfixed = P:Def("BB:_OnCooldownViewerTableHotfixed", BB._OnCooldownViewerTableHotfixed)
BB.OnInitialize = P:Def("BB:OnInitialize", BB.OnInitialize)
BB.OnEnable = P:Def("BB:OnEnable", BB.OnEnable)
BB.OnDisable = P:Def("BB:OnDisable", BB.OnDisable)

_customBarsAuraDriver.IsButtonRestyleLocked = P:Def("_customBarsAuraDriver:IsButtonRestyleLocked", _customBarsAuraDriver.IsButtonRestyleLocked)
_customBarsAuraDriver.InvalidateCandidateCache = P:Def("_customBarsAuraDriver:InvalidateCandidateCache", _customBarsAuraDriver.InvalidateCandidateCache)
_customBarsAuraDriver.ResolveCandidate = P:Def("_customBarsAuraDriver:ResolveCandidate", _customBarsAuraDriver.ResolveCandidate)
_customBarsAuraDriver.ApplyFont = P:Def("_customBarsAuraDriver:ApplyFont", _customBarsAuraDriver.ApplyFont)
_customBarsAuraDriver.GetBarAppearance = P:Def("_customBarsAuraDriver:GetBarAppearance", _customBarsAuraDriver.GetBarAppearance)
_customBarsAuraDriver.CreateChrome = P:Def("_customBarsAuraDriver:CreateChrome", _customBarsAuraDriver.CreateChrome)
_customBarsAuraDriver.ApplyChrome = P:Def("_customBarsAuraDriver:ApplyChrome", _customBarsAuraDriver.ApplyChrome)
_customBarsAuraDriver.SetExternalChromeShown = P:Def("_customBarsAuraDriver:SetExternalChromeShown", _customBarsAuraDriver.SetExternalChromeShown)
_customBarsAuraDriver.GetChromeColors = P:Def("_customBarsAuraDriver:GetChromeColors", _customBarsAuraDriver.GetChromeColors)
_customBarsAuraDriver.UpdateActivity = P:Def("_customBarsAuraDriver:UpdateActivity", _customBarsAuraDriver.UpdateActivity)
_customBarsAuraDriver.ApplyCombinedStyle = P:Def("_customBarsAuraDriver:ApplyCombinedStyle", _customBarsAuraDriver.ApplyCombinedStyle)
_customBarsAuraDriver.ApplyStyle = P:Def("_customBarsAuraDriver:ApplyStyle", _customBarsAuraDriver.ApplyStyle)
_customBarsAuraDriver.ApplyGroundStyle = P:Def("_customBarsAuraDriver:ApplyGroundStyle", _customBarsAuraDriver.ApplyGroundStyle)
_customBarsAuraDriver.ClearGroundDuration = P:Def("_customBarsAuraDriver:ClearGroundDuration", _customBarsAuraDriver.ClearGroundDuration)
_CustomBars_RefreshDurationSource = P:Def("_CustomBars_RefreshDurationSource", _CustomBars_RefreshDurationSource)
_customBarsAuraDriver.WireCombinedButton = P:Def("_customBarsAuraDriver:WireCombinedButton", _customBarsAuraDriver.WireCombinedButton)
_customBarsAuraDriver.CreateSlot = P:Def("_customBarsAuraDriver:CreateSlot", _customBarsAuraDriver.CreateSlot)
_customBarsAuraDriver.GetMode = P:Def("_customBarsAuraDriver:GetMode", _customBarsAuraDriver.GetMode)
_customBarsAuraDriver.Detach = P:Def("_customBarsAuraDriver:Detach", _customBarsAuraDriver.Detach)
_customBarsAuraDriver.Release = P:Def("_customBarsAuraDriver:Release", _customBarsAuraDriver.Release)
_customBarsAuraDriver.Attach = P:Def("_customBarsAuraDriver:Attach", _customBarsAuraDriver.Attach)
_customBarsAuraDriver.FlushDeferred = P:Def("_customBarsAuraDriver:FlushDeferred", _customBarsAuraDriver.FlushDeferred)
_customBarsAuraDriver.DetachAll = P:Def("_customBarsAuraDriver:DetachAll", _customBarsAuraDriver.DetachAll)

API.EnsureStackBarDefaults = EnsureStackBarDefaults
API.CreateNewStackBar = CreateNewStackBar
API.CreateNewDurationBar = CreateNewDurationBar
API.GetStackBarsDB = _GetStackBarsDB
API.IsTrackedSpellAvailable = _CustomBars_IsTrackedSpellAvailable
API.RebuildCustomBars = _BB_RebuildCustomBars
API.RefreshCustomBarStyle = P:Def("API.RefreshCustomBarStyle", API.RefreshCustomBarStyle)
API.DeleteCustomBar = P:Def("API.DeleteCustomBar", API.DeleteCustomBar)
API.RefreshViewerHiddenState = P:Def("API.RefreshViewerHiddenState", API.RefreshViewerHiddenState)
API.ShouldHideViewerEntry = P:Def("API.ShouldHideViewerEntry", API.ShouldHideViewerEntry)
API.RefreshAfterTalentSwap = P:Def("API.RefreshAfterTalentSwap", API.RefreshAfterTalentSwap)
