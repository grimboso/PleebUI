
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local GetNumSpecializations = GetNumSpecializations
local GetSpecializationInfo = GetSpecializationInfo
if ns.Client.IsForever then
  GetNumSpecializations = ns.Client.GetNumSpecializations
  GetSpecializationInfo = C_SpecializationInfo.GetSpecializationInfo
end

local Addon = ns.Addon
local P = select(1, ns.Pleebug:DropIn(ns, { name = "PCM", bucket = "DB" }))



local _G = _G
local Clamp = ns.Util.Clamp
local ClampField = ns.Util.ClampField
local UnpackColor = ns.Util.UnpackColor
local math_floor = _G.math.floor
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local _, PLAYER_CLASS = UnitClass("player")
local DEFAULT_BUFF_GLOW_COLOR = { 0.25, 0.75, 1, 1 }
local DEFAULT_BAR_BACKGROUND_COLOR = { 0.12, 0.12, 0.12, 0.955 }

local BORDER_SIZE, FONT_SIZE = ns.OptionsUtil.BORDER_SIZE, ns.OptionsUtil.FONT_SIZE
-- 0 uses the font size of the theme.
local BUFF_BAR_FONT_SIZE = { name = "Font size", min = 0, max = FONT_SIZE.max }

local function BuildBarFields(minWidth, minHeight, maxHeight, borderSize, fontSize)
  return {
    width = { name = "Total width", quickName = "Width", min = minWidth, max = 600 },
    height = { name = "Bar height", quickName = "Height", min = minHeight, max = maxHeight },
    borderSize = borderSize,
    fontSize = fontSize,
  }
end

local BUFF_BAR_FIELDS = BuildBarFields(50, 5, 80, BORDER_SIZE, BUFF_BAR_FONT_SIZE)

local FIELDS = {
  viewerIconSize = { name = "Icon size", min = 8, max = 96 },
  viewerSpacing = { name = "Icon spacing", min = -20, max = 40 },
  viewerWidth = { name = "Width", min = 1, max = 1000 },
  viewerBorderSize = { name = "Border thickness", min = 0, max = 8 },
  customBars = {
    cooldown = BuildBarFields(80, 6, 40, BORDER_SIZE, FONT_SIZE),
    charge = BuildBarFields(80, 6, 80, { name = "Slot border thickness", quickName = "Border thickness", min = 0, max = 5 },
      FONT_SIZE),
    stack = BUFF_BAR_FIELDS,
    duration = BUFF_BAR_FIELDS,
  },
  customIconSize = { name = "Button size", min = 20, max = 96 },
  customIconOpacity = { min = 0, max = 100 },
  consumableIconSize = { name = "Icon size", min = 16, max = 86 },
  consumableSpacing = { name = "Spacing", min = 0, max = 16 },
}
ns.PCMFields = FIELDS

local function ClampWhole(value, minimum, maximum)
  return Clamp(math_floor(value + 0.5), minimum, maximum)
end

local function _PCM_DB_Attach(Cooldowns)
  local Theme = ns.Theme
  local Round = ns.Pixel.Round

  local function _GetWidthModeForViewer(viewerKey, style)
    style = style or ns.PCM_DBExports.GetStyleDB()
    return style.viewerWidthMode[viewerKey] == "fixed" and "fixed" or "icon"
  end

  local function _GetFixedWidthForViewer(viewerKey, style)
    style = style or ns.PCM_DBExports.GetStyleDB()
    local w = style.viewerFixedWidth[viewerKey]

    -- Defaults:
    -- Essential should start at 400.
    -- Utility should start at 300.
    if w == nil and viewerKey == "EssentialCooldownViewer" then
      w = 400
      style.viewerFixedWidth[viewerKey] = w
    elseif w == nil and viewerKey == "UtilityCooldownViewer" then
      w = 300
      style.viewerFixedWidth[viewerKey] = w
    elseif w == nil then
      w = 400
    end

    return ClampField(w, FIELDS.viewerWidth)
  end


  local function _GetIconSizeForViewer(viewerKey, style)
    style = style or ns.PCM_DBExports.GetStyleDB()
    return ClampField(style.viewerSizes[viewerKey] or style.iconSize, FIELDS.viewerIconSize)
  end

  local function _GetIconSpacingForViewer(viewerKey, style)
    style = style or ns.PCM_DBExports.GetStyleDB()
    return ClampField(style.viewerSpacing[viewerKey] or style.iconSpacing, FIELDS.viewerSpacing)
  end


  local function _EnsureFontOffsets(entry)
    if entry.offsetX == nil then entry.offsetX = 0 end
    if entry.offsetY == nil then entry.offsetY = 0 end
  end

  local _PUI_PCM_FontDBProfile
  local _PUI_PCM_FontDB
  local _PUI_PCM_FontOptsCache = {}

  local function _GetFontDB()
    local root = Addon.db
    if _PUI_PCM_FontDBProfile == root.profile then
      return _PUI_PCM_FontDB
    end

    local cooldownManager = ns.PCM_DBExports.GetPCMRoot()
    cooldownManager.fonts = cooldownManager.fonts or {}

    local fonts = cooldownManager.fonts

    fonts.global = fonts.global or {}
    if fonts.global.cooldown == nil and type(fonts.cooldown) == "table" then
      fonts.global.cooldown = fonts.cooldown
    end
    if fonts.global.charge == nil and type(fonts.charge) == "table" then
      fonts.global.charge = fonts.charge
    end
    if fonts.global.keybind == nil and type(fonts.keybind) == "table" then
      fonts.global.keybind = fonts.keybind
    end
    fonts.cooldown = nil
    fonts.charge = nil
    fonts.keybind = nil

    fonts.global.cooldown = fonts.global.cooldown or {}
    fonts.global.charge   = fonts.global.charge   or {}
    fonts.global.keybind  = fonts.global.keybind  or {}

    fonts.viewers = fonts.viewers or {}

    _EnsureFontOffsets(fonts.global.cooldown)
    _EnsureFontOffsets(fonts.global.charge)
    _EnsureFontOffsets(fonts.global.keybind)

    for _, v in pairs(fonts.viewers) do
      if v.cooldown then _EnsureFontOffsets(v.cooldown) end
      if v.charge then _EnsureFontOffsets(v.charge) end
      if v.keybind then _EnsureFontOffsets(v.keybind) end
    end

    _PUI_PCM_FontDBProfile = root.profile
    _PUI_PCM_FontDB = fonts
    wipe(_PUI_PCM_FontOptsCache)
    return fonts
  end

  local function _HasAnyFontField(cfg)
    if not cfg then
      return false
    end

    if cfg.font or cfg.size or cfg.flags or cfg.flagsUseGlobal or cfg.color or cfg.point then
      return true
    end
    if cfg.offsetX ~= nil or cfg.offsetY ~= nil then
      return true
    end

    return false
  end

  local _PUI_PCM_FontOptsEmpty = {
    cooldown = { role = "cooldown", scope = "cooldownManager" },
    charge = { role = "charge", scope = "cooldownManager" },
    keybind = { role = "keybind", scope = "cooldownManager" },
  }

  local function _ResolveFontOpts(kind, viewerKey)
    local fonts = _GetFontDB()
    local role = kind
    local viewerFonts = viewerKey and fonts.viewers[viewerKey]
    local viewerCfg = viewerFonts and viewerFonts[role]

    local cfg
    if _HasAnyFontField(viewerCfg) then
      cfg = viewerCfg
    elseif _HasAnyFontField(fonts.global[role]) then
      cfg = fonts.global[role]
    end

    if not cfg then
      return _PUI_PCM_FontOptsEmpty[role]
    end

    local viewerCacheKey = viewerKey or "__global"
    local bucket = _PUI_PCM_FontOptsCache[viewerCacheKey]
    if not bucket then
      bucket = {}
      _PUI_PCM_FontOptsCache[viewerCacheKey] = bucket
    end

    local font = (cfg.font and cfg.font ~= "") and cfg.font or nil

    local size = nil
    if cfg.size then
      local sz = tonumber(cfg.size)
      if sz and sz > 0 then
        size = sz
      end
    end

    local flags = Theme.GetOutlineFlags(cfg, "flags")

    local color1, color2, color3, color4 = nil, nil, nil, nil
    if cfg.color then
      color1, color2, color3, color4 = UnpackColor(cfg.color)
    end

    local offsetX = cfg.offsetX
    local offsetY = cfg.offsetY
    local point = cfg.point

    local cached = bucket[role]
    if cached
      and cached.source == cfg
      and cached.font == font
      and cached.size == size
      and cached.flags == flags
      and cached.color1 == color1
      and cached.color2 == color2
      and cached.color3 == color3
      and cached.color4 == color4
      and cached.offsetX == offsetX
      and cached.offsetY == offsetY
      and cached.point == point
    then
      return cached.opts
    end

    cached = cached or {}
    local opts = cached.opts or { role = role }

    opts.role = role
    opts.scope = "cooldownManager"
    opts.font = font
    opts.size = size
    opts.flags = flags
    opts.offsetX = offsetX
    opts.offsetY = offsetY
    opts.point = point

    if color1 ~= nil then
      local c = opts.color or {}
      opts.color = c
      c[1], c[2], c[3], c[4] = color1, color2, color3, color4
    else
      opts.color = nil
    end

    cached.source = cfg
    cached.font = font
    cached.size = size
    cached.flags = flags
    cached.color1 = color1
    cached.color2 = color2
    cached.color3 = color3
    cached.color4 = color4
    cached.offsetX = offsetX
    cached.offsetY = offsetY
    cached.point = point
    cached.opts = opts
    bucket[role] = cached

    return opts
  end

  local function _GetModuleDB()
    local cm = ns.PCM_DBExports.GetPCMRoot()
    if cm.enabled == nil then
      cm.enabled = true
    end

    return cm
  end

  local function _GetBorderDB()
    local db = _GetModuleDB()
    db.borders = db.borders or {}
    local b = db.borders

    -- Schema:
    b.module = b.module or {}
    b.viewer = b.viewer or {}
    b.viewer.viewers = b.viewer.viewers or {}

    local m = b.module

    if m.thickness == nil then
      m.thickness = 2
    end
    if m.color == nil then
      m.color = { 0.20, 0.20, 0.24, 1.00 }
    end

    return b
  end

  -- Runtime helper: resolve the effective border config for a viewer.
  -- This matches the config schema (borders.module + borders.viewer.viewers[viewerKey]).
  local _PUI_PCM_BorderCfgCache = {}

  local function GetBorderConfig(viewerKey)
    local b = _GetBorderDB()
    local m = b.module
    local v = b.viewer.viewers[viewerKey]

    -- 1) Module-level defaults
    local enabled = true
    if m.enabled ~= nil then
      enabled = (m.enabled == true)
    end

    local thickness = m.thickness
    local color = m.color

    -- 2) Per-viewer overrides (no useModule, always override when set)
    if v then
      if v.enabled ~= nil then
        enabled = (v.enabled == true)
      end

      if v.thickness ~= nil then
        thickness = v.thickness
      end

      if v.color ~= nil then
        color = v.color
      end
    end

    thickness = ClampField(thickness, FIELDS.viewerBorderSize)

    local color1, color2, color3, color4 = UnpackColor(color)

    local cached = _PUI_PCM_BorderCfgCache[viewerKey]
    if cached
      and cached.enabled == enabled
      and cached.thickness == thickness
      and cached.colorSource == color
      and cached.color1 == color1
      and cached.color2 == color2
      and cached.color3 == color3
      and cached.color4 == color4
    then
      return cached.value
    end

    cached = cached or {}
    local out = cached.value or {}

    out.enabled = enabled
    out.thickness = thickness

    local c = out.color or {}
    out.color = c
    c[1], c[2], c[3], c[4] = color1, color2, color3, color4
    c.r, c.g, c.b, c.a = color1, color2, color3, color4

    cached.enabled = enabled
    cached.thickness = thickness
    cached.colorSource = color
    cached.color1 = color1
    cached.color2 = color2
    cached.color3 = color3
    cached.color4 = color4
    cached.value = out
    _PUI_PCM_BorderCfgCache[viewerKey] = cached

    return out
  end

  local function _GetViewerBorderDB(viewerKey)
    local viewers = _GetBorderDB().viewer.viewers
    viewers[viewerKey] = viewers[viewerKey] or {}
    return viewers[viewerKey]
  end

  local function SetViewerBorderThickness(viewerKey, v)
    _GetViewerBorderDB(viewerKey).thickness = ClampField(v, FIELDS.viewerBorderSize)
  end

  local function SetViewerBorderColor(viewerKey, r, g, b, a)
    _GetViewerBorderDB(viewerKey).color = { r = r, g = g, b = b, a = a }
  end

  local function _GetViewerDB()
    local cooldownManager = ns.PCM_DBExports.GetPCMRoot()
    cooldownManager.viewers = cooldownManager.viewers or {}
    return cooldownManager.viewers
  end

  local function _SavePosition(frame, key)
    local point, relTo, relPoint, x, y = frame:GetPoint(1)
    if not point then return end

    _GetViewerDB()[key] = {
      point    = point,
      rel      = relTo and relTo:GetName() or "UIParent",
      relPoint = relPoint,
      x        = Round(x),
      y        = Round(y),
    }
  end

  -- Spell Cooldown Bars DB (supports Shared + per-character Enable)
  

  local function _SpellBars_GetProfileBars()
    local cm = ns.PCM_DBExports.GetPCMRoot()
    cm.spellBars = cm.spellBars or {}
    return cm.spellBars
  end


  local _PCM_GetCurrentSpecializationID = ns.PCMIconSettings.GetCurrentSpecializationID

  local function _PCM_AreSpecAssignmentsValid(assignments)
    if type(assignments) ~= "table" then
      return false
    end

    for specID, assignment in pairs(assignments) do
      if type(specID) ~= "number"
        or specID <= 0
        or type(assignment) ~= "table"
        or type(assignment.enabled) ~= "boolean"
        or assignment.spellID ~= nil
          and (type(assignment.spellID) ~= "number" or assignment.spellID <= 0)
        or assignment.spellName ~= nil and type(assignment.spellName) ~= "string"
      then
        return false
      end
    end
    return true
  end

  local function _PCM_EnsureSpecAssignments(entry)
    local assignments = entry.specAssignments
    local valid = _PCM_AreSpecAssignmentsValid(assignments)
    if not valid then
      assignments = {}
    end

    if not valid and type(entry.specAssignments) == "table" then
      for rawSpecID, rawAssignment in pairs(entry.specAssignments) do
        local specID = tonumber(rawSpecID)
        if specID and specID > 0 and type(rawAssignment) == "table" then
          local spellID = tonumber(rawAssignment.spellID)
          if spellID and spellID <= 0 then
            spellID = nil
          end

          assignments[specID] = {
            enabled = rawAssignment.enabled ~= false,
            spellID = spellID,
            spellName = type(rawAssignment.spellName) == "string" and rawAssignment.spellName or nil,
            spellIcon = rawAssignment.spellIcon,
          }
        end
      end
    end

    entry.specAssignments = assignments

    local currentSpecID = _PCM_GetCurrentSpecializationID()
    local current = currentSpecID and assignments[currentSpecID] or nil

    if current and current.enabled ~= false and current.spellID then
      entry.trackedSpellID = current.spellID
      entry.trackedSpellName = current.spellName
      entry.trackedSpellIcon = current.spellIcon
    else
      entry.trackedSpellID = nil
      entry.trackedSpellName = nil
      entry.trackedSpellIcon = nil
    end

    return assignments
  end

  local function _PCM_GetCurrentSpecAssignment(entry)
    local specID = _PCM_GetCurrentSpecializationID()
    if not specID or not entry.specAssignments then
      return nil
    end

    return entry.specAssignments[specID]
  end

  local function _PCM_GetTrackedSpellIDForCurrentSpec(entry)
    local assignment = _PCM_GetCurrentSpecAssignment(entry)
    local spellID = assignment and assignment.enabled ~= false and assignment.spellID

    if not spellID then
      entry.trackedSpellID = nil
      entry.trackedSpellName = nil
      entry.trackedSpellIcon = nil
      return nil
    end

    entry.trackedSpellID = spellID
    entry.trackedSpellName = assignment.spellName
    entry.trackedSpellIcon = assignment.spellIcon
    return spellID
  end

  local function _PCM_GetCustomBarDisplayName(entry)
    local assignments = _PCM_EnsureSpecAssignments(entry)
    local assignment = _PCM_GetCurrentSpecAssignment(entry)

    if not (assignment and assignment.spellID) then
      for specIndex = 1, GetNumSpecializations() do
        local specID = GetSpecializationInfo(specIndex)
        local candidate = assignments[specID]
        if candidate and candidate.spellID then
          assignment = candidate
          break
        end
      end
    end

    local spellID = assignment and assignment.spellID
    if not spellID then
      return "Select a spell"
    end

    local spellName = C_Spell.GetSpellName(spellID) or assignment.spellName
    if not spellName or spellName == "" then
      return "Spell " .. spellID
    end

    assignment.spellName = spellName
    return spellName
  end

  local function _PCM_AllowsCurrentSpec(entry)
    return _PCM_GetTrackedSpellIDForCurrentSpec(entry) ~= nil
  end

  local function _CooldownStackBars_GetProfileBars()
    local cm = ns.PCM_DBExports.GetPCMRoot()
    cm.cooldownStackBars = cm.cooldownStackBars or {}
    return cm.cooldownStackBars
  end



  local function NormalizeCustomBarBuffGlow(entry)
    entry.buffGlowEnabled = entry.buffGlowEnabled == true

    if entry.buffGlowSource ~= "CUSTOM" then
      entry.buffGlowSource = "CDM"
    end

    entry.buffGlowHideViewerIcon = entry.buffGlowHideViewerIcon == true

    local spellID = tonumber(entry.buffGlowSpellID)
    if spellID and spellID > 0 then
      entry.buffGlowSpellID = math_floor(spellID)
    else
      entry.buffGlowSpellID = nil
    end

    local thickness = tonumber(entry.buffGlowThickness)
    if thickness then
      thickness = math_floor(thickness + 0.5)
      if thickness < 1 then
        thickness = 1
      elseif thickness > 8 then
        thickness = 8
      end
      entry.buffGlowThickness = thickness
    else
      entry.buffGlowThickness = 2
    end

    entry.buffGlowColor = ns.Util.CopyColor(entry.buffGlowColor, DEFAULT_BUFF_GLOW_COLOR)
  end

  local BAR_TEXT_ANCHORS = { CENTER = true, LEFT = true, RIGHT = true, TOP = true, BOTTOM = true }

  local function NormalizeBarOptions(entry, kind)
    if kind ~= "stack" then
      if not BAR_TEXT_ANCHORS[entry.textAnchor] then
        entry.textAnchor = "CENTER"
      end
      entry.textOffsetX = ClampWhole(entry.textOffsetX or 0, -200, 200)
      entry.textOffsetY = ClampWhole(entry.textOffsetY or 0, -200, 200)
    end

    if kind == "charge" then
      entry.showChargeText = entry.showChargeText == true
      if not BAR_TEXT_ANCHORS[entry.chargeTextAnchor] then
        entry.chargeTextAnchor = "RIGHT"
      end
      entry.chargeTextOffsetX = ClampWhole(entry.chargeTextOffsetX or 0, -200, 200)
      entry.chargeTextOffsetY = ClampWhole(entry.chargeTextOffsetY or 0, -200, 200)
      entry.chargeTextSize = ClampWhole(entry.chargeTextSize or 14, 6, 48)
    end

    if entry.orientation == "vertical" then
      if entry.iconAnchor ~= "top" and entry.iconAnchor ~= "bottom" then
        entry.iconAnchor = kind == "cooldown" and "top" or "bottom"
      end
    elseif entry.iconAnchor ~= "left" and entry.iconAnchor ~= "right" then
      entry.iconAnchor = "left"
    end
  end

  local function NormalizeCustomTrackerPresentation(entry, kind)
    entry.readyAlpha = Clamp(entry.readyAlpha or 100, 0, 100)
    entry.onCooldownAlpha = Clamp(entry.onCooldownAlpha or 100, 0, 100)
    entry.activeAlpha = Clamp(entry.activeAlpha or 100, 0, 100)
    -- direction: "fill" (ready = full) or "drain" (ready = empty)
    if entry.direction ~= "fill" and entry.direction ~= "drain" then
      entry.direction = "fill"
    end

    if entry.orientation ~= "horizontal" and entry.orientation ~= "vertical" then
      entry.orientation = "horizontal"
    end

    if entry.fillDirection ~= "LEFT"
      and entry.fillDirection ~= "RIGHT"
      and entry.fillDirection ~= "UP"
      and entry.fillDirection ~= "DOWN"
    then
      entry.fillDirection = entry.orientation == "vertical" and "UP" or "RIGHT"
    end
    NormalizeBarOptions(entry, kind)

    entry.width  = tonumber(entry.width)  or 250
    local validStateGlowStyles = { NONE = true, PIXEL = true, AUTOCAST = true, PROC = true }
    if not validStateGlowStyles[entry.readyGlowStyle] then entry.readyGlowStyle = "NONE" end
    if not validStateGlowStyles[entry.cooldownGlowStyle] then entry.cooldownGlowStyle = "NONE" end
    if not validStateGlowStyles[entry.activeGlowStyle] then entry.activeGlowStyle = "NONE" end
    entry.readyGlowColor = type(entry.readyGlowColor) == "table"
      and entry.readyGlowColor or { 0.25, 0.75, 1, 1 }
    entry.cooldownGlowColor = type(entry.cooldownGlowColor) == "table"
      and entry.cooldownGlowColor or { 1, 0.55, 0.1, 1 }
    entry.activeGlowColor = type(entry.activeGlowColor) == "table"
      and entry.activeGlowColor or { 1, 0.55, 0.1, 1 }

    if entry.presentation ~= "BUTTON" then
      entry.presentation = "BAR"
      entry.icon = nil
      entry.views = nil
      return
    end
    entry.views = nil

    entry.icon = type(entry.icon) == "table" and entry.icon or {}
    local icon = entry.icon
    icon.size = ClampField(icon.size or 40, FIELDS.customIconSize)
    icon.pos = type(icon.pos) == "table" and icon.pos or {}

    if icon.visibility ~= "ACTIVE" and icon.visibility ~= "INACTIVE" then
      icon.visibility = "ALWAYS"
    end
    icon.combatOnly = icon.combatOnly == true
    icon.outOfCombatAlpha = Clamp(icon.outOfCombatAlpha or 0, 0, 100)
    icon.readyAlpha = Clamp(icon.readyAlpha or 35, 0, 100)
    icon.onCooldownAlpha = Clamp(icon.onCooldownAlpha or 100, 0, 100)
    if icon.desaturateReady == nil then icon.desaturateReady = true end
    if icon.showSwipe == nil then icon.showSwipe = true end
    if icon.showDuration == nil then icon.showDuration = true end
    if icon.showCount == nil then icon.showCount = kind == "charge" or kind == "stack" end
    if icon.showStackStrip == nil then icon.showStackStrip = kind == "stack" end
    if icon.showTooltip == nil then icon.showTooltip = true end

    icon.desaturateReady = icon.desaturateReady == true
    icon.desaturateCooldown = icon.desaturateCooldown == true
    icon.showSwipe = icon.showSwipe == true
    icon.showDuration = icon.showDuration == true
    icon.showCount = icon.showCount == true
    icon.showPips = icon.showPips == true
    icon.showStackStrip = icon.showStackStrip == true
    icon.showTooltip = icon.showTooltip == true

    icon.borderSize = ClampWhole(icon.borderSize or 2, 0, 12)
    icon.borderColor = type(icon.borderColor) == "table" and icon.borderColor or { 0.10, 0.10, 0.12, 1 }
    icon.backgroundColor = type(icon.backgroundColor) == "table" and icon.backgroundColor or { 0.03, 0.03, 0.04, 1 }
    icon.fontSize = ClampWhole(icon.fontSize or 14, 6, 48)
    icon.countFontSize = ClampWhole(icon.countFontSize or 13, 6, 48)
    icon.font = type(icon.font) == "string" and icon.font ~= "" and icon.font or nil
    icon.outline = type(icon.outline) == "string" and icon.outline or "OUTLINE"

    local validAnchors = {
      CENTER = true,
      TOP = true,
      BOTTOM = true,
      LEFT = true,
      RIGHT = true,
      TOPLEFT = true,
      TOPRIGHT = true,
      BOTTOMLEFT = true,
      BOTTOMRIGHT = true,
    }
    if not validAnchors[icon.durationTextAnchor] then icon.durationTextAnchor = "CENTER" end
    if not validAnchors[icon.countTextAnchor] then icon.countTextAnchor = "BOTTOMRIGHT" end
    icon.durationTextX = ClampWhole(icon.durationTextX or 0, -200, 200)
    icon.durationTextY = ClampWhole(icon.durationTextY or 0, -200, 200)
    icon.countTextX = ClampWhole(icon.countTextX or -2, -200, 200)
    icon.countTextY = ClampWhole(icon.countTextY or 2, -200, 200)
    icon.durationTextScale = ClampWhole(icon.durationTextScale or 100, 50, 200)
    icon.countTextScale = ClampWhole(icon.countTextScale or 100, 50, 200)
    icon.durationTextColor = type(icon.durationTextColor) == "table" and icon.durationTextColor or { 1, 1, 1, 1 }
    icon.countTextColor = type(icon.countTextColor) == "table" and icon.countTextColor or { 1, 1, 1, 1 }

    if icon.chromeStyle ~= "SQUARE" and icon.chromeStyle ~= "BLIZZARD" then
      icon.chromeStyle = "PLEEBUI"
    end
    local validGlowStyles = {
      NONE = true,
      PIXEL = true,
      AUTOCAST = true,
      PROC = true,
    }
    if not validGlowStyles[icon.cooldownGlowStyle] then icon.cooldownGlowStyle = "NONE" end
    if not validGlowStyles[icon.readyGlowStyle] then icon.readyGlowStyle = "NONE" end
    icon.cooldownGlowColor = type(icon.cooldownGlowColor) == "table" and icon.cooldownGlowColor or { 1, 0.55, 0.1, 1 }
    icon.readyGlowColor = type(icon.readyGlowColor) == "table" and icon.readyGlowColor or { 0.25, 0.75, 1, 1 }
    icon.activeAuraEnabled = icon.activeAuraEnabled == true
    icon.activeAuraAlpha = Clamp(icon.activeAuraAlpha or 100, 0, 100)
    icon.activeAuraDesaturate = icon.activeAuraDesaturate == true
    if not validGlowStyles[icon.activeAuraGlowStyle] then icon.activeAuraGlowStyle = "NONE" end
    icon.activeAuraGlowColor = type(icon.activeAuraGlowColor) == "table"
      and icon.activeAuraGlowColor or { 1, 0.55, 0.1, 1 }
  end

  local function NormalizeCooldownStackBarEntry(entry, id)
    if type(entry) ~= "table" then
      entry = {}
    end

    if id and entry.id == nil then
      entry.id = id
    end

    NormalizeCustomBarBuffGlow(entry)
    NormalizeCustomTrackerPresentation(entry, "charge")

    if entry.enabled == nil then
      entry.enabled = true
    end
    if entry.hideOutOfCombat == nil then
      entry.hideOutOfCombat = false
    end
    if entry.outOfCombatAlpha == nil then
      entry.outOfCombatAlpha = 0
    end

    if type(entry.label) ~= "string" or entry.label == "" then
      entry.label = "Charge Cooldown Bar " .. tostring(entry.id or id or "")
    end

    _PCM_EnsureSpecAssignments(entry)

    entry.width = ClampField(entry.width or 250, FIELDS.customBars.charge.width)
    entry.height = ClampField(entry.height or 25, FIELDS.customBars.charge.height)

    entry.texture = (type(entry.texture) == "string" and entry.texture ~= "") and entry.texture or "Pleebar"

    if entry.showIcon == nil then
      entry.showIcon = true
    else
      entry.showIcon = not not entry.showIcon
    end

    if entry.useClassColor == nil then
      entry.useClassColor = true
    else
      entry.useClassColor = not not entry.useClassColor
    end

    if entry.durationBarFillMode ~= "fill" and entry.durationBarFillMode ~= "drain" then
      entry.durationBarFillMode = "fill"
    end

    entry.maxCharges = Clamp(entry.maxCharges, 2, 3)

    if entry.showText == nil then
      entry.showText = true
    else
      entry.showText = not not entry.showText
    end

    entry.fontSize = ClampField(entry.fontSize or 14, FONT_SIZE)

    if type(entry.font) ~= "string" or entry.font == "" then
      entry.font = Theme.GetFont("cooldown")
    end

    if type(entry.fontOutline) ~= "string" then
      entry.fontOutline = Theme.GetFontRoleInfo("cooldown").outline
    end

    if type(entry.fontColor) ~= "table" then
      local color = Theme.GetColors().text
      entry.fontColor = { color[1], color[2], color[3], color[4] }
    end

    if type(entry.barColor) ~= "table" then
      entry.barColor = nil
    end

    if type(entry.borderColor) ~= "table" then
      entry.borderColor = nil
    end

    if entry.showSlotBorder == nil then
      entry.showSlotBorder = true
    else
      entry.showSlotBorder = not not entry.showSlotBorder
    end

    if type(entry.slotBorderColor) ~= "table" then
      entry.slotBorderColor = { 0.20, 0.20, 0.24, 1.00 }
    end

    entry.slotBorderThickness = ClampField(entry.slotBorderThickness or 2, FIELDS.customBars.charge.borderSize)
    entry.slotSpacing = Clamp(entry.slotSpacing, 0, 20)

    if type(entry.slotBackgroundColor) ~= "table" then
      entry.slotBackgroundColor = { 0.12, 0.12, 0.12, 0.95 }
    end

    entry.opacity = Clamp(entry.opacity or 1, 0, 1)

    entry.useDifferentFullColor = entry.useDifferentFullColor == true
    if type(entry.fullChargeColor) ~= "table" then
      entry.fullChargeColor = { 1, 1, 1, 1 }
    end

    entry.usePerSlotColors = entry.usePerSlotColors == true
    for index = 1, 60 do
      local field = "chargeSlot" .. index .. "Color"
      if entry[field] ~= nil and type(entry[field]) ~= "table" then
        entry[field] = nil
      end
    end

    if entry.rotateTexture ~= true and entry.rotateTexture ~= false then
      entry.rotateTexture = nil
    end
    if entry.dynamicTextOnSlot == nil then
      entry.dynamicTextOnSlot = true
    else
      entry.dynamicTextOnSlot = not not entry.dynamicTextOnSlot
    end

    local root = _CooldownStackBars_GetProfileBars()
    if id ~= nil and root[id] ~= entry then
      root[id] = entry
    end

    return entry
  end



  local function NormalizeSpellBarEntry(entry, id)
    if type(entry) ~= "table" then
      entry = {}
    end

    if id and entry.id == nil then
      entry.id = id
    end

    NormalizeCustomBarBuffGlow(entry)
    NormalizeCustomTrackerPresentation(entry, "cooldown")

    if entry.enabled == nil then
      entry.enabled = true
    end
    if entry.hideOutOfCombat == nil then
      entry.hideOutOfCombat = false
    end
    if entry.outOfCombatAlpha == nil then
      entry.outOfCombatAlpha = 0
    end

    -- Visibility settings

    if type(entry.label) ~= "string" or entry.label == "" then
      entry.label = "Cooldown Bar " .. tostring(entry.id or id or "")
    end

    _PCM_EnsureSpecAssignments(entry)

    entry.width = ClampField(entry.width or 250, FIELDS.customBars.cooldown.width)
    entry.height = ClampField(entry.height or 25, FIELDS.customBars.cooldown.height)

    if entry.mode ~= "charge_cooldown" then
      entry.mode = "cooldown"
    end

    if entry.mode == "charge_cooldown" then
      entry.maxCharges = Clamp(entry.maxCharges, 2, 3)
    else
      entry.maxCharges = nil
    end

    entry.texture = (type(entry.texture) == "string" and entry.texture ~= "") and entry.texture or "Pleebar"

    entry.fontSize = ClampField(entry.fontSize or 14, FONT_SIZE)

    if entry.showText == nil then
      entry.showText = true
    else
      entry.showText = not not entry.showText
    end

    if entry.useClassColor == nil then
      entry.useClassColor = true
    else
      entry.useClassColor = not not entry.useClassColor
    end

    if type(entry.font) ~= "string" or entry.font == "" then
      entry.font = Theme.GetFont("cooldown")
    end

    if type(entry.fontOutline) ~= "string" then
      entry.fontOutline = Theme.GetFontRoleInfo("cooldown").outline
    end

    if type(entry.fontColor) ~= "table" then
      local color = Theme.GetColors().text
      entry.fontColor = { color[1], color[2], color[3], color[4] }
    end

    -- Seed barColor to class color if requested and missing/invalid
    if entry.useClassColor and type(entry.barColor) ~= "table" then
      local cc = RAID_CLASS_COLORS[PLAYER_CLASS]
      entry.barColor = { cc.r, cc.g, cc.b, 1 }
    end

    if entry.showIcon == nil then
      entry.showIcon = true
    else
      entry.showIcon = not not entry.showIcon
    end

    if type(entry.barColor) ~= "table" then
      entry.barColor = nil
    end

    if type(entry.borderColor) ~= "table" then
      entry.borderColor = nil
    end

    entry.borderSize = ClampField(entry.borderSize or 2, BORDER_SIZE)

    if type(entry.backgroundColor) ~= "table" then
      entry.backgroundColor = ns.Util.CopyColor(entry.borderColor, DEFAULT_BAR_BACKGROUND_COLOR)
    end

    -- Ensure the normalized entry is written back into the DB table.
    if id ~= nil then
      local root = _SpellBars_GetProfileBars()
      if root[id] ~= entry then
        root[id] = entry
      end
    end

    return entry
  end

  -- Export helpers onto the module table.
  Cooldowns._ResolveFontOpts = _ResolveFontOpts
  Cooldowns.GetBorderConfig = GetBorderConfig
  Cooldowns.SetViewerBorderThickness = SetViewerBorderThickness
  Cooldowns.SetViewerBorderColor     = SetViewerBorderColor
  Cooldowns._GetFixedWidthForViewer = _GetFixedWidthForViewer
  Cooldowns._GetFontDB = _GetFontDB
  Cooldowns._GetIconSizeForViewer = _GetIconSizeForViewer
  Cooldowns._GetIconSpacingForViewer = _GetIconSpacingForViewer
  Cooldowns._GetModuleDB = _GetModuleDB
  Cooldowns._GetViewerDB = _GetViewerDB

  -- Spell Bars DB
  Cooldowns.GetSpellBarsDB = _SpellBars_GetProfileBars
  Cooldowns.NormalizeCustomBarBuffGlow = NormalizeCustomBarBuffGlow
  Cooldowns.NormalizeCustomTrackerPresentation = NormalizeCustomTrackerPresentation
  Cooldowns.NormalizeSpellBarEntry = NormalizeSpellBarEntry
  Cooldowns.NormalizeSpecAssignments = _PCM_EnsureSpecAssignments
  Cooldowns.GetCurrentSpecializationID = _PCM_GetCurrentSpecializationID
  Cooldowns.GetCurrentSpecAssignment = _PCM_GetCurrentSpecAssignment
  Cooldowns.GetTrackedSpellIDForCurrentSpec = _PCM_GetTrackedSpellIDForCurrentSpec
  Cooldowns.GetCustomBarDisplayName = _PCM_GetCustomBarDisplayName
  Cooldowns.AllowsCurrentSpecialization = _PCM_AllowsCurrentSpec
  Cooldowns.GetCooldownStackBarsDB = _CooldownStackBars_GetProfileBars
  Cooldowns.NormalizeCooldownStackBarEntry = NormalizeCooldownStackBarEntry
  Cooldowns._GetWidthModeForViewer = _GetWidthModeForViewer
  Cooldowns._SavePosition = _SavePosition
end



-- Central shared DB exports (all PCM runtime files must use these)
ns.PCM_DBExports = {}
local E = ns.PCM_DBExports
E.Attach = _PCM_DB_Attach
local CMSubDBCache = {
  profile = nil,
  fields = {},
}
local ConsumableTrackerDBCache = {
  profile = nil,
  cfg = nil,
}
local VIEWER_COUNT_DEFAULTS = ns.ResourceCounts.ViewerDefaults
local PCM_RENDERER_MIGRATION_VERSION = 2
local PCM_OWNED_TOOLTIP_VIEWERS = {
  EssentialCooldownViewer = true,
  UtilityCooldownViewer = true,
  BuffIconCooldownViewer = true,
  BuffBarCooldownViewer = true,
}
local PCM_OWNED_HIDE_WHEN_INACTIVE_VIEWERS = {
  BuffIconCooldownViewer = true,
  BuffBarCooldownViewer = true,
}
local PCM_GROUP_SCHEMA_VERSION = 1
local PCM_DEFAULT_GROUPS = {
  {
    id = "essential",
    name = "Essential",
    kind = "ICON",
    viewerKey = "EssentialCooldownViewer",
  },
  {
    id = "utility",
    name = "Utility",
    kind = "ICON",
    viewerKey = "UtilityCooldownViewer",
  },
  {
    id = "buff-icons",
    name = "Buff Icons",
    kind = "ICON",
    viewerKey = "BuffIconCooldownViewer",
  },
  {
    id = "buff-bars",
    name = "Buff Bars",
    kind = "BAR",
    viewerKey = "BuffBarCooldownViewer",
  },
}
do

  local function GetCharacterDB()
    return Addon.db.char
  end

  function E.IsRendererMigrationComplete()
    local characterDB = GetCharacterDB()
    if (characterDB.pcmRendererMigrationVersion or 0) < PCM_RENDERER_MIGRATION_VERSION then
      return false
    end

    local tooltips = characterDB.pcmViewerTooltips
    local hideWhenInactive = characterDB.pcmViewerHideWhenInactive
    return type(tooltips) == "table"
      and type(tooltips.EssentialCooldownViewer) == "boolean"
      and type(tooltips.UtilityCooldownViewer) == "boolean"
      and type(tooltips.BuffIconCooldownViewer) == "boolean"
      and type(tooltips.BuffBarCooldownViewer) == "boolean"
      and type(hideWhenInactive) == "table"
      and type(hideWhenInactive.BuffIconCooldownViewer) == "boolean"
      and type(hideWhenInactive.BuffBarCooldownViewer) == "boolean"
  end

  function E.CommitRendererSettingsMigration(settings)
    if E.IsRendererMigrationComplete() then
      return true
    end

    for viewerKey in pairs(PCM_OWNED_TOOLTIP_VIEWERS) do
      local value = settings.tooltips[viewerKey]
      if value ~= 0 and value ~= 1 then
        return false
      end
    end
    for viewerKey in pairs(PCM_OWNED_HIDE_WHEN_INACTIVE_VIEWERS) do
      local value = settings.hideWhenInactive[viewerKey]
      if value ~= 0 and value ~= 1 then
        return false
      end
    end

    local characterDB = GetCharacterDB()
    local tooltips = characterDB.pcmViewerTooltips
    if type(tooltips) ~= "table" then
      tooltips = {}
      characterDB.pcmViewerTooltips = tooltips
    end

    local hideWhenInactive = characterDB.pcmViewerHideWhenInactive
    if type(hideWhenInactive) ~= "table" then
      hideWhenInactive = {}
      characterDB.pcmViewerHideWhenInactive = hideWhenInactive
    end

    for viewerKey in pairs(PCM_OWNED_TOOLTIP_VIEWERS) do
      tooltips[viewerKey] = settings.tooltips[viewerKey] == 1
    end
    for viewerKey in pairs(PCM_OWNED_HIDE_WHEN_INACTIVE_VIEWERS) do
      hideWhenInactive[viewerKey] = settings.hideWhenInactive[viewerKey] == 1
    end
    characterDB.pcmRendererMigrationVersion = PCM_RENDERER_MIGRATION_VERSION
    return true
  end

  function E.GetOwnedViewerTooltipEnabled(viewerKey)
    if not PCM_OWNED_TOOLTIP_VIEWERS[viewerKey]
      or not E.IsRendererMigrationComplete()
    then
      return nil
    end
    return GetCharacterDB().pcmViewerTooltips[viewerKey]
  end

  function E.SetOwnedViewerTooltipEnabled(viewerKey, enabled)
    if not PCM_OWNED_TOOLTIP_VIEWERS[viewerKey]
      or type(enabled) ~= "boolean"
      or not E.IsRendererMigrationComplete()
    then
      return false
    end

    GetCharacterDB().pcmViewerTooltips[viewerKey] = enabled
    return true
  end

  function E.GetOwnedViewerHideWhenInactive(viewerKey)
    if not PCM_OWNED_HIDE_WHEN_INACTIVE_VIEWERS[viewerKey]
      or not E.IsRendererMigrationComplete()
    then
      return nil
    end
    return GetCharacterDB().pcmViewerHideWhenInactive[viewerKey]
  end

  function E.SetOwnedViewerHideWhenInactive(viewerKey, enabled)
    if not PCM_OWNED_HIDE_WHEN_INACTIVE_VIEWERS[viewerKey]
      or type(enabled) ~= "boolean"
      or not E.IsRendererMigrationComplete()
    then
      return false
    end
    GetCharacterDB().pcmViewerHideWhenInactive[viewerKey] = enabled
    return true
  end

  function E.GetPCMRoot()
    local root = Addon.db.profile
    root.cooldownManager = root.cooldownManager or {}
    return root.cooldownManager
  end

  local PROC_GLOW_STYLES = { pixel = "PIXEL", autocast = "AUTOCAST", proc = "PROC", actionbutton = "ANTS" }
  local PROC_GLOW_TYPES = {
    PIXEL = "pixel", AUTOCAST = "autocast", PROC = "proc", ANTS = "actionbutton", PULSE = "pixel", SHINE = "pixel",
  }
  -- At the same saved speed, autocast dots circle faster here than in the shared glow.
  local AUTOCAST_PROC_SPEED = 2.4
  local procGlow = {}

  function E.GetProcGlowStyle(glow)
    if glow.type == "pixel" and glow.pixelStyle then
      return glow.pixelStyle
    end
    return PROC_GLOW_STYLES[glow.type] or "PROC"
  end

  -- Earlier releases do not know Pulse and Shine and show them as Pixel.
  function E.SetProcGlowStyle(glow, style)
    glow.type = PROC_GLOW_TYPES[style]
    glow.pixelStyle = (style == "PULSE" or style == "SHINE") and style or nil
  end

  -- The proc glow keeps the saved keys of earlier releases. Its speed is a percentage, and dots
  -- and lines share one count.
  function E.GetProcGlowDesign(glow)
    local speed = (glow.speed or 100) / 100
    if glow.type == "autocast" then
      speed = speed * AUTOCAST_PROC_SPEED
    end
    return {
      speed = speed,
      size = glow.size,
      burst = glow.burst,
      blizzardColor = glow.blizzardColor == true or glow.type == nil and glow.color == nil,
      lines = glow.lines,
      length = glow.length,
      thickness = glow.thickness,
      border = glow.border,
      dots = glow.lines,
      dotSize = glow.scale,
    }
  end

  function E.SetProcGlowDesign(glow, design)
    local autocast = glow.type == "autocast"
    glow.speed = design.speed * 100 / (autocast and AUTOCAST_PROC_SPEED or 1)
    glow.size = design.size
    glow.burst = design.burst
    glow.blizzardColor = design.blizzardColor
    glow.lines = autocast and design.dots or design.lines
    glow.length = design.length
    glow.thickness = design.thickness
    glow.border = design.border
    glow.scale = design.dotSize
  end

  -- Icon styles keep a reference to this table, so it is refilled instead of replaced.
  function E.RefreshProcGlow()
    local glow = E.GetPCMRoot().glow
    if glow and glow.enabled ~= false then
      procGlow.style = E.GetProcGlowStyle(glow)
      procGlow.color = glow.color or { 0.95, 0.95, 0.32, 1 }
      procGlow.design = E.GetProcGlowDesign(glow)
    else
      procGlow.style = "PROC"
      procGlow.color = nil
      procGlow.design = { blizzardColor = true }
    end
    procGlow.showOnCooldown = glow ~= nil and glow.showOnCooldown == true
    return procGlow
  end

  function E.GetCooldownGroupsDB()
    local root = E.GetPCMRoot()
    local groups = root.groups
    if type(groups) ~= "table" then
      groups = {}
      root.groups = groups
    end

    groups.order = type(groups.order) == "table" and groups.order or {}
    groups.byID = type(groups.byID) == "table" and groups.byID or {}
    groups.assignments = type(groups.assignments) == "table" and groups.assignments or {}
    groups.nextID = math.max(1, math.floor(tonumber(groups.nextID) or 1))

    local present = {}
    for index = 1, #groups.order do
      local groupID = groups.order[index]
      if type(groupID) == "string" and type(groups.byID[groupID]) == "table" then
        present[groupID] = true
      end
    end

    for index = 1, #PCM_DEFAULT_GROUPS do
      local defaults = PCM_DEFAULT_GROUPS[index]
      local group = groups.byID[defaults.id]
      if type(group) ~= "table" then
        group = {}
        groups.byID[defaults.id] = group
      end

      group.id = defaults.id
      group.name = type(group.name) == "string" and group.name ~= "" and group.name or defaults.name
      group.kind = defaults.kind
      group.defaultViewerKey = defaults.viewerKey
      group.members = type(group.members) == "table" and group.members or {}
      group.isDefault = true

      if not present[defaults.id] then
        groups.order[#groups.order + 1] = defaults.id
        present[defaults.id] = true
      end
    end

    groups.schemaVersion = PCM_GROUP_SCHEMA_VERSION
    return groups
  end

  function E.GetBuffIconTrackingDB()
    local root = E.GetPCMRoot()
    local tracking = root.buffIconTracking
    if type(tracking) ~= "table" then
      tracking = {}
      root.buffIconTracking = tracking
    end

    if tracking.powerInfusion == nil then tracking.powerInfusion = false end
    if tracking.bloodlust == nil then tracking.bloodlust = false end
    tracking.customSpellIDs = type(tracking.customSpellIDs) == "table"
      and tracking.customSpellIDs
      or {}
    return tracking
  end

  function E.GetViewerSwipeDB(viewerKey, root)
    root = root or E.GetPCMRoot()
    root.viewerSwipes = root.viewerSwipes or {}
    root.viewerSwipes[viewerKey] = root.viewerSwipes[viewerKey] or {}
    local entry = root.viewerSwipes[viewerKey]

    if entry.desaturateCooldown == nil then entry.desaturateCooldown = true end
    if entry.gcd == nil then entry.gcd = true end
    if entry.cooldown == nil then entry.cooldown = true end
    if entry.duration == nil then entry.duration = true end
    if entry.drawEdge == nil then entry.drawEdge = true end
    if entry.swipeColor == nil then entry.swipeColor = { 0, 0, 0, 0.8 } end
    if entry.forceCooldownSwipe == nil then entry.forceCooldownSwipe = false end

    entry.__puiSeeded = nil
    entry.enabled = nil
    entry.showCount = nil
    entry.showSwipe = nil
    entry.mode = nil

    return entry
  end

  function E.GetViewerRefreshGlowDB(viewerKey)
    local root = E.GetPCMRoot()
    root.viewerRefreshGlows = root.viewerRefreshGlows or {}
    root.viewerRefreshGlows[viewerKey] = root.viewerRefreshGlows[viewerKey] or {}
    return root.viewerRefreshGlows[viewerKey]
  end

  function E.GetViewerCueGlowDB(viewerKey)
    local root = E.GetPCMRoot()
    root.viewerCueGlows = root.viewerCueGlows or {}
    root.viewerCueGlows[viewerKey] = root.viewerCueGlows[viewerKey] or {}
    return root.viewerCueGlows[viewerKey]
  end

  function E.GetProfileBuffsDB()
    local root = Addon.db.profile
    root.pcmBuffs = root.pcmBuffs or {}

    local cm = root.pcmBuffs
    cm.style   = cm.style   or {}
    cm.borders = cm.borders or {}

    local style = cm.style
    style.viewerSizes   = style.viewerSizes   or {}
    style.viewerSpacing = style.viewerSpacing or {}
    style.viewerColumns = style.viewerColumns or {}
    style.viewerGrowth  = style.viewerGrowth  or {}

    if style.iconSize == nil then style.iconSize = 36 end
    if style.iconSpacing == nil then style.iconSpacing = 1 end

    return cm
  end

  function E.GetProfileBuffsAnchorDB()
    local cm = E.GetProfileBuffsDB()
    cm.anchor = cm.anchor or {}
    return cm.anchor
  end

  function E.GetProfileBuffsViewerFontDB(viewerKey)
    local cm = E.GetProfileBuffsDB()
    cm.fonts = cm.fonts or {}
    cm.fonts.viewers = cm.fonts.viewers or {}
    cm.fonts.viewers[viewerKey] = cm.fonts.viewers[viewerKey] or {}

    local v = cm.fonts.viewers[viewerKey]
    v.cooldown = v.cooldown or {}
    v.charge   = v.charge   or {}

    return v
  end

  -- Profile style DB (db.profile.cooldownManager.style)
  local abilityViewerKeys = { "EssentialCooldownViewer", "UtilityCooldownViewer" }

  function E.GetStyleDB(root)
    root = root or E.GetPCMRoot()
    root.style = root.style or {}
    local style = root.style

    -- Seed runtime defaults so layout reads correct values before config UI is opened.
    if style.iconSize == nil then style.iconSize = 36 end
    if style.iconSpacing == nil then style.iconSpacing = 2 end

    -- Keep tables stable for runtime helpers.
    style.viewerSizes      = style.viewerSizes      or {}
    style.viewerSpacing    = style.viewerSpacing    or {}
    style.viewerColumns    = style.viewerColumns    or {}
    style.viewerRowGrowth  = style.viewerRowGrowth  or {}
    style.viewerWidthMode  = style.viewerWidthMode  or {}
    style.viewerFixedWidth = style.viewerFixedWidth or {}

    for _, viewerKey in ipairs(abilityViewerKeys) do
      if style.viewerWidthMode[viewerKey] == nil then
        style.viewerWidthMode[viewerKey] = "icon"
        if style.viewerSizes[viewerKey] == nil then
          style.viewerSizes[viewerKey] = 35
        end
      end
    end

    -- BuffViewer defaults live here now too.
    style.buffBar = style.buffBar or {}
    local bb = style.buffBar

    if bb.showName == nil then bb.showName = false end
    if bb.height == nil then bb.height = 20 end
    if bb.width == nil then bb.width = 250 end
    if bb.rowSpacing == nil then bb.rowSpacing = 1 end
    if bb.layoutMode ~= "GROW" then bb.layoutMode = "FIXED" end
    if bb.orientation ~= "VERTICAL" then bb.orientation = "HORIZONTAL" end

    if bb.orientation == "VERTICAL" then
      if bb.growthDirection == "UP" then
        bb.growthDirection = "LEFT"
      elseif bb.growthDirection ~= "LEFT" and bb.growthDirection ~= "RIGHT" then
        bb.growthDirection = "RIGHT"
      end

      if bb.drainDirection == "LEFT_TO_RIGHT" then
        bb.drainDirection = "TOP_TO_BOTTOM"
      elseif bb.drainDirection ~= "TOP_TO_BOTTOM" and bb.drainDirection ~= "BOTTOM_TO_TOP" then
        bb.drainDirection = "BOTTOM_TO_TOP"
      end

      if bb.iconPlacement == "RIGHT" then
        bb.iconPlacement = "BOTTOM"
      elseif bb.iconPlacement == "LEFT" then
        bb.iconPlacement = "TOP"
      elseif bb.iconPlacement ~= "TOP" and bb.iconPlacement ~= "BOTTOM" and bb.iconPlacement ~= "HIDE" then
        bb.iconPlacement = bb.iconOnBar == false and "HIDE" or "TOP"
      end
    else
      if bb.growthDirection == "LEFT" then
        bb.growthDirection = "UP"
      elseif bb.growthDirection ~= "UP" and bb.growthDirection ~= "DOWN" then
        bb.growthDirection = "DOWN"
      end

      if bb.drainDirection == "TOP_TO_BOTTOM" then
        bb.drainDirection = "LEFT_TO_RIGHT"
      elseif bb.drainDirection ~= "LEFT_TO_RIGHT" and bb.drainDirection ~= "RIGHT_TO_LEFT" then
        bb.drainDirection = "RIGHT_TO_LEFT"
      end

      if bb.iconPlacement == "BOTTOM" then
        bb.iconPlacement = "RIGHT"
      elseif bb.iconPlacement == "TOP" then
        bb.iconPlacement = "LEFT"
      elseif bb.iconPlacement ~= "LEFT" and bb.iconPlacement ~= "RIGHT" and bb.iconPlacement ~= "HIDE" then
        bb.iconPlacement = bb.iconOnBar == false and "HIDE" or "LEFT"
      end
    end

    if bb.texture == nil then bb.texture = "Pleebar" end
    bb.iconOnBar = nil

    if bb.borderThickness == nil then bb.borderThickness = 2 end
    if not bb.borderColor then bb.borderColor = { 0.20, 0.20, 0.24, 1.00 } end

    if style.buffBarUseClassColor == nil then
      style.buffBarUseClassColor = true
    end
    if not style.buffBarBgColor then
      style.buffBarBgColor = { 0.12, 0.12, 0.12, 0.95 }
    end

    return style
  end

  function E.IsPCMEnabled()
    local root = Addon.db.profile.cooldownManager
    return not root or root.enabled ~= false
  end

  -- Hot path: cached sub-DBs under db.profile.cooldownManager[field]
  function E.GetCMSubDB(field)
    local profile = Addon.db.profile
    local cache = CMSubDBCache

    if cache.profile ~= profile then
      cache.profile = profile
      wipe(cache.fields)
    end

    local sub = cache.fields[field]
    if sub then
      return sub
    end

    local cm = E.GetPCMRoot()
    cm[field] = cm[field] or {}
    sub = cm[field]
    cache.fields[field] = sub
    return sub
  end

  function E.EnsureViewerSubDB(field, viewerKey, defaults)
    local db = E.GetCMSubDB(field)
    local cfg = db[viewerKey]
    if not cfg then
      cfg = {}
      db[viewerKey] = cfg
    end

    if not cfg.__puiSeeded then
      cfg.__puiSeeded = true
      for k, v in pairs(defaults) do
        if cfg[k] == nil then
          cfg[k] = v
        end
      end
    end

    return cfg
  end

  function E.GetViewerCountDB(viewerKey)
    return E.EnsureViewerSubDB("count", viewerKey, VIEWER_COUNT_DEFAULTS)
  end

  function E.GetConsumableTrackerDB()
    local profile = Addon.db.profile
    local cache = ConsumableTrackerDBCache
    local cm = profile.cooldownManager
    local current = cm and cm.consumableTracker or nil
    if cache.profile == profile and cache.cfg == current then
      return cache.cfg
    end

    CMSubDBCache.fields.consumableTracker = nil
    local cfg = E.GetCMSubDB("consumableTracker")

    if cfg.enabled == nil then cfg.enabled = true end
    if cfg.iconSize == nil then cfg.iconSize = 36 end
    if cfg.spacing == nil then cfg.spacing = 4 end
    if cfg.orientation == nil then cfg.orientation = "HORIZONTAL" end
    if cfg.growth == nil then cfg.growth = "RIGHT" end
    if cfg.wrap == nil then cfg.wrap = 8 end
    if cfg.combatOnly == nil then cfg.combatOnly = false end
    if cfg.countVisibility == nil then
      cfg.countVisibility = cfg.showCounts == false and "NEVER" or "ALWAYS"
    end
    cfg.showCounts = nil
    if cfg.showItemQuality == nil then cfg.showItemQuality = false end
    if cfg.showKeybinds == nil then cfg.showKeybinds = true end
    if cfg.showTooltips == nil then cfg.showTooltips = true end
    if cfg.onlyOnUseTrinkets == nil then cfg.onlyOnUseTrinkets = true end
    if cfg.timerSource == nil then
      cfg.timerSource = cfg.showDurationSwipe == false and "COOLDOWN" or "AUTOMATIC"
      cfg.showDurationSwipe = true
    end
    if cfg.timerSource ~= "COOLDOWN" then cfg.timerSource = "AUTOMATIC" end
    if cfg.showDurationSwipe == nil then cfg.showDurationSwipe = true end
    if cfg.showDurationText == nil then cfg.showDurationText = true end
    if cfg.glowDuringDurationSwipe == nil then cfg.glowDuringDurationSwipe = false end
    if cfg.showCooldownText == nil then cfg.showCooldownText = true end
    if cfg.missingAlpha == nil then cfg.missingAlpha = 0.38 end
    if cfg.borderSize == nil then cfg.borderSize = 2 end
    if cfg.backgroundColor == nil then cfg.backgroundColor = { 0.03, 0.03, 0.04, 1 } end
    if cfg.borderColor == nil then cfg.borderColor = { 0.10, 0.10, 0.12, 1 } end
    if cfg.font == nil then cfg.font = "PleebUI" end
    if cfg.cooldownFontSize == nil then cfg.cooldownFontSize = 11 end
    if cfg.countFontSize == nil then cfg.countFontSize = 10 end
    if cfg.keybindFontSize == nil then cfg.keybindFontSize = 8 end

    cfg.pos = cfg.pos or {
      point = "CENTER",
      rel = "UIParent",
      relPoint = "CENTER",
      x = 0,
      y = -120,
    }
    cfg.slots = cfg.slots or {}

    if cfg.slots.liquidLuster == nil
      and cfg.slots.lightfusedMana == nil
      and cfg.slots.invisibilityPotion == nil
    then
      for _, slot in pairs(cfg.slots) do
        if type(slot) == "table" and type(slot.order) == "number" and slot.order >= 4 then
          slot.order = slot.order + 3
        end
      end
    end

    local defaults = {
      healthPotion = { enabled = true, missing = "HIDE", order = 1 },
      lightsPotential = { enabled = true, missing = "HIDE", order = 2 },
      recklessness = { enabled = true, missing = "HIDE", order = 3 },
      liquidLuster = { enabled = true, missing = "HIDE", order = 4 },
      lightfusedMana = { enabled = false, missing = "HIDE", order = 5 },
      invisibilityPotion = { enabled = false, missing = "HIDE", order = 6 },
      healthstone = { enabled = true, missing = "HIDE", order = 7 },
      demonicHealthstone = { enabled = true, missing = "HIDE", order = 8 },
      combatRes = { enabled = true, missing = "HIDE", order = 9 },
      trinket1 = { enabled = true, missing = "HIDE", order = 10 },
      trinket2 = { enabled = true, missing = "HIDE", order = 11 },
      racial = { enabled = true, missing = "HIDE", order = 12 },
    }

    for key, values in pairs(defaults) do
      local slot = cfg.slots[key]
      if type(slot) ~= "table" then
        slot = {}
        cfg.slots[key] = slot
      end
      for field, value in pairs(values) do
        if slot[field] == nil then
          slot[field] = value
        end
      end
    end

    cache.profile = profile
    cache.cfg = cfg
    return cfg
  end
end

-- Defaults the settings pages need before they read the profile.
local configuredRoot

local function _PCM_EnsureRootDefaults(cm)
  local style = E.GetStyleDB(cm)
  cm.borders = cm.borders or {}
  cm.flags   = cm.flags   or {}
  cm.viewerSwipes = cm.viewerSwipes or {}
  cm.iconSettings = cm.iconSettings or {}
  cm.effects = cm.effects or {}
  cm.glow    = cm.glow    or {}
  cm.count   = cm.count   or {}

  if cm.enabled == nil then
    cm.enabled = true
  end

  cm.borders.module  = cm.borders.module  or {}
  cm.borders.viewer  = cm.borders.viewer  or {}
  cm.borders.buffBar = cm.borders.buffBar or {}

  if cm.borders.enabled == nil then
    cm.borders.enabled = true
  end
  if cm.borders.module.enabled == nil then
    cm.borders.module.enabled = true
  end
  if cm.borders.viewer.enabled == nil then
    cm.borders.viewer.enabled = true
  end
  if cm.borders.buffBar.enabled == nil then
    cm.borders.buffBar.enabled = true
  end

  if not style.bgColor then
    style.bgColor = { 0.12, 0.12, 0.12, 0.95 }
  end
  if not style.headerTextColor then
    style.headerTextColor = { 1, 1, 1, 1 }
  end
  if not style.moduleTitleColor then
    style.moduleTitleColor = { 1, 1, 1, 1 }
  end
  if not style.viewerTitleColor then
    style.viewerTitleColor = { 1, 1, 1, 1 }
  end
  if not style.iconBgColor then
    style.iconBgColor = { 0, 0, 0, 0.35 }
  end
  if not style.buffBarTextColor then
    style.buffBarTextColor = { 1, 1, 1, 1 }
  end

  if cm.effects.hideEssential == nil then
    cm.effects.hideEssential = false
  end
  if cm.effects.hideUtility == nil then
    cm.effects.hideUtility = false
  end

  if cm.glow.enabled == nil then
    cm.glow.enabled = true
  end
  if not cm.glow.type then
    cm.glow.type = "proc"
    if not cm.glow.color then
      cm.glow.blizzardColor = true
    end
  end
  if not cm.glow.color then
    cm.glow.color = { 0.95, 0.95, 0.32, 1 }
  end
  if cm.glow.speed == nil then
    cm.glow.speed = 100
  end
  if cm.glow.scale == nil then
    cm.glow.scale = 1.0
  end
  if cm.glow.lines == nil then
    cm.glow.lines = 8
  end
  if cm.glow.thickness == nil then
    cm.glow.thickness = 2
  end
end


function E.GetConfiguredRoot()
  local cm = E.GetPCMRoot()
  if configuredRoot ~= cm then
    _PCM_EnsureRootDefaults(cm)
    configuredRoot = cm
  end

  return cm
end

  E.Attach = P:Def('E.Attach', E.Attach)
  E.IsRendererMigrationComplete = P:Def('E.IsRendererMigrationComplete', E.IsRendererMigrationComplete)
  E.CommitRendererSettingsMigration = P:Def('E.CommitRendererSettingsMigration', E.CommitRendererSettingsMigration)
  E.GetOwnedViewerTooltipEnabled = P:Def('E.GetOwnedViewerTooltipEnabled', E.GetOwnedViewerTooltipEnabled)
  E.SetOwnedViewerTooltipEnabled = P:Def('E.SetOwnedViewerTooltipEnabled', E.SetOwnedViewerTooltipEnabled)
  E.GetOwnedViewerHideWhenInactive = P:Def('E.GetOwnedViewerHideWhenInactive', E.GetOwnedViewerHideWhenInactive)
  E.SetOwnedViewerHideWhenInactive = P:Def('E.SetOwnedViewerHideWhenInactive', E.SetOwnedViewerHideWhenInactive)
  _PCM_EnsureRootDefaults = P:Def('_PCM_EnsureRootDefaults', _PCM_EnsureRootDefaults)
  E.GetPCMRoot = P:Def('E.GetPCMRoot', E.GetPCMRoot)
  E.GetConfiguredRoot = P:Def('E.GetConfiguredRoot', E.GetConfiguredRoot)
  E.GetCooldownGroupsDB = P:Def('E.GetCooldownGroupsDB', E.GetCooldownGroupsDB)
  E.GetBuffIconTrackingDB = P:Def('E.GetBuffIconTrackingDB', E.GetBuffIconTrackingDB)
  E.GetViewerSwipeDB = P:Def('E.GetViewerSwipeDB', E.GetViewerSwipeDB)
  E.GetViewerRefreshGlowDB = P:Def('E.GetViewerRefreshGlowDB', E.GetViewerRefreshGlowDB)
  E.GetProfileBuffsDB = P:Def('E.GetProfileBuffsDB', E.GetProfileBuffsDB)
  E.GetProfileBuffsAnchorDB = P:Def('E.GetProfileBuffsAnchorDB', E.GetProfileBuffsAnchorDB)
  E.GetProfileBuffsViewerFontDB = P:Def('E.GetProfileBuffsViewerFontDB', E.GetProfileBuffsViewerFontDB)
  E.EnsureViewerSubDB = P:Def('E.EnsureViewerSubDB', E.EnsureViewerSubDB)
  E.GetViewerCountDB = P:Def('E.GetViewerCountDB', E.GetViewerCountDB)
  E.GetConsumableTrackerDB = P:Def('E.GetConsumableTrackerDB', E.GetConsumableTrackerDB)

