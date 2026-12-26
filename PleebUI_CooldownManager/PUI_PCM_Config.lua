-- File: PUI_PCM_Config.lua
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local GetNumSpecializations = GetNumSpecializations
local GetSpecializationInfo = GetSpecializationInfo
if ns.Client.IsForever then
  GetNumSpecializations = ns.Client.GetNumSpecializations
  GetSpecializationInfo = C_SpecializationInfo.GetSpecializationInfo
end



local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local PCMPresentation = ns.PCMPresentation
local AuraWidget = ns.PCMAuraWidget
local Glow = ns.Glow
local IconSkin = ns.IconSkin
local IconSettings = ns.PCMIconSettings
local DB = ns.PCM_DBExports
local Options = ns.PCMOptions
local P, TrackThis = ns.Pleebug:DropIn(Addon, { name = "PCM", bucket = "Config" })

-- Let AceConfigDialog finish its execute callback before replacing its controls.
local function _PCM_NavigateAfterAceExecute(path)
  local optionsFrame = Addon._OptionsWindow
  C_Timer.After(0, function()
    if optionsFrame and optionsFrame:IsShown() then
      Addon:OpenOptions(path, false, true)
    end
  end)
end

local function _PCM_RefreshPreview()
  ns.PCMPreview.Refresh()
end

local function _PCM_ConfigRefreshViewers(viewerKey, opts, refreshMode)
  opts = type(opts) == "table" and opts or {}

  if opts.requireReload then
    if opts.markReload then
      opts.markReload()
    end
    if opts.previewRefresh then
      opts.previewRefresh()
    end
    return
  end

  if not ns.PCM_IsModuleEnabledFast() then
    return
  end

  Cooldowns._InvalidateViewerRuleSettingCache(viewerKey)
  Cooldowns._PrimeViewerCountCache()

  if refreshMode == "layout" and viewerKey then
    Cooldowns:_RequestViewerRefresh("layout", viewerKey)
  elseif opts.borderOnly then
    Cooldowns._RefreshViewerBordersOnly(viewerKey)
  elseif opts.fontOnly and viewerKey then
    Cooldowns._RefreshViewerFontsOnly(viewerKey)
  elseif viewerKey then
    Cooldowns:_RequestViewerRefresh("all", viewerKey)
  else
    Cooldowns:_RequestViewerRefresh("all")
  end

  if opts.previewRefresh then
    opts.previewRefresh()
  end
end




local _PCM_ConfigCache = {
  pcmProfile = nil,
  buffsProfile = nil,
}

local function _PCM_ValidateRoot(cm)
  local style = cm.style or {}
  cm.style = style

  if style.iconSize ~= nil then
    style.iconSize = tonumber(style.iconSize) or 36
  end
  if style.iconSpacing ~= nil then
    style.iconSpacing = tonumber(style.iconSpacing) or 2
  end

  cm.glow.speed = tonumber(cm.glow.speed) or 100
  cm.glow.scale = tonumber(cm.glow.scale) or 1.0
  cm.glow.lines = tonumber(cm.glow.lines) or 8
  cm.glow.thickness = tonumber(cm.glow.thickness) or 2
end

local function _PCM_EnsureRootDefaults(cm)
  cm.style   = cm.style   or {}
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

  local style = cm.style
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
  if not style.buffBarBgColor then
    style.buffBarBgColor = { 0.12, 0.12, 0.12, 0.95 }
  end

  if style.buffBarUseClassColor == nil then
    style.buffBarUseClassColor = true
  end
  if not style.buffBarTextColor then
    style.buffBarTextColor = { 1, 1, 1, 1 }
  end

  if style.iconSize == nil then
    style.iconSize = 36
  end
  if style.iconSpacing == nil then
    style.iconSpacing = 2
  end

  style.viewerSizes      = style.viewerSizes      or {}
  style.viewerSpacing    = style.viewerSpacing    or {}
  style.viewerColumns    = style.viewerColumns    or {}
  style.viewerRowGrowth  = style.viewerRowGrowth  or {}
  style.viewerWidthMode  = style.viewerWidthMode  or {}
  style.viewerFixedWidth = style.viewerFixedWidth or {}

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

local function GetPCMRoot()
  local root = Addon.db
  local cm = root.profile.cooldownManager or {}
  root.profile.cooldownManager = cm

  if _PCM_ConfigCache.pcmProfile ~= cm then
    _PCM_EnsureRootDefaults(cm)
    _PCM_ValidateRoot(cm)
    _PCM_ConfigCache.pcmProfile = cm
  end

  return cm
end

local function _PCM_EnsureBuffRootDefaults(cm)
  cm.style   = cm.style   or {}
  cm.borders = cm.borders or {}

  local style = cm.style
  style.viewerSizes   = style.viewerSizes   or {}
  style.viewerSpacing = style.viewerSpacing or {}
  style.viewerColumns = style.viewerColumns or {}
  style.viewerGrowth  = style.viewerGrowth  or {}

  if style.iconSize == nil then style.iconSize = 36 end
  if style.iconSpacing == nil then style.iconSpacing = 1 end

end

local function GetPCMBuffsRoot()
  local cm = ns.PCM_DBExports.GetProfileBuffsDB()

  if _PCM_ConfigCache.buffsProfile ~= cm then
    _PCM_EnsureBuffRootDefaults(cm)
    _PCM_ConfigCache.buffsProfile = cm
  end

  return cm
end

local function GetViewerBorderDB(cm, viewerKey)
  local borders = cm.borders or {}
  borders.viewer = borders.viewer or {}
  borders.viewer.viewers = borders.viewer.viewers or {}
  cm.borders = borders

  local viewers = borders.viewer.viewers

  local viewerCfg = viewers[viewerKey]
  if type(viewerCfg) ~= "table" then
    viewerCfg = {
      enabled = true,
      thickness = 2,
      color = { 0.20, 0.20, 0.24, 1.00 },
    }
    viewers[viewerKey] = viewerCfg
  end

  if viewerCfg.thickness == nil then
    viewerCfg.thickness = 2
  end

  return borders, viewerCfg
end

local function _PCM_GetStyleMapNumber(cm, mapName, viewerKey, defaultValue, minV, maxV)
  if not cm then
    return defaultValue
  end

  local style = cm.style or {}
  cm.style = style

  local map = style[mapName]
  if type(map) ~= "table" then
    map = {}
    style[mapName] = map
  end

  local v = map[viewerKey]
  if v == nil then
    v = defaultValue
  end

  v = tonumber(v) or defaultValue
  if minV ~= nil and v < minV then
    v = minV
  end

  if maxV ~= nil and v > maxV then
    v = maxV
  end
  return v
end

local function _PCM_SetStyleMapNumber(cm, mapName, viewerKey, value, defaultValue, minV, maxV)
  if not cm then
    return
  end

  local style = cm.style or {}
  cm.style = style

  local map = style[mapName]
  if type(map) ~= "table" then
    map = {}
    style[mapName] = map
  end

  local v = tonumber(value)
  if v == nil then
    v = defaultValue
  end

  if minV ~= nil and v < minV then
    v = minV
  end

  if maxV ~= nil and v > maxV then
    v = maxV
  end

  map[viewerKey] = v
end

local function GetViewerIconSize(cm, viewerKey)
  local style = cm.style or {}
  cm.style = style
  local fallback = style.iconSize or 36
  return _PCM_GetStyleMapNumber(cm, "viewerSizes", viewerKey, fallback, 12, 86)
end

local function SetViewerIconSize(cm, viewerKey, v)
  _PCM_SetStyleMapNumber(cm, "viewerSizes", viewerKey, v, 36, 12, 86)
end

local function GetViewerIconSpacing(cm, viewerKey)
  local style = cm.style or {}
  cm.style = style
  local fallback = style.iconSpacing or 0
  return _PCM_GetStyleMapNumber(cm, "viewerSpacing", viewerKey, fallback, 0, 8)
end

local function SetViewerIconSpacing(cm, viewerKey, v)
  _PCM_SetStyleMapNumber(cm, "viewerSpacing", viewerKey, v, 4, 0, 8)
end

local function SetViewerWidthMode(cm, viewerKey, mode)
  local style = cm.style or {}
  cm.style = style
  style.viewerWidthMode = style.viewerWidthMode or {}

  if mode == "fixed" then
    style.viewerWidthMode[viewerKey] = "fixed"
  else
    style.viewerWidthMode[viewerKey] = "icon"
  end
end

local function GetViewerFixedWidth(cm, viewerKey)
  local style = cm.style or {}
  cm.style = style
  style.viewerFixedWidth = style.viewerFixedWidth or {}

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

  w = tonumber(w) or 300
  if w < 1 then w = 1 end
  if w > 1000 then w = 1000 end
  return w
end

local function SetViewerFixedWidth(cm, viewerKey, width)
  local style = cm.style or {}
  cm.style = style
  style.viewerFixedWidth = style.viewerFixedWidth or {}

  local w = tonumber(width) or 300
  if w < 1 then w = 1 end
  if w > 1000 then w = 1000 end
  style.viewerFixedWidth[viewerKey] = w
end

local function GetViewerIconsPerRow(cm, viewerKey)
  local style = cm.style or {}
  cm.style = style
  style.viewerColumns = style.viewerColumns or {}

  local v = style.viewerColumns[viewerKey]
  v = tonumber(v) or 0
  if v < 0 then v = 0 end
  if v > 40 then v = 40 end
  return v
end

local function SetViewerIconsPerRow(cm, viewerKey, v)
  local style = cm.style or {}
  cm.style = style
  style.viewerColumns = style.viewerColumns or {}

  v = tonumber(v) or 0
  if v < 0 then v = 0 end
  if v > 40 then v = 40 end
  style.viewerColumns[viewerKey] = v
end

local function GetViewerRowGrowth(cm, viewerKey)
  local style = cm.style or {}
  cm.style = style
  style.viewerRowGrowth = style.viewerRowGrowth or {}

  if style.viewerRowGrowth[viewerKey] == "UP" then
    return "UP"
  end

  return "DOWN"
end

local function SetViewerRowGrowth(cm, viewerKey, growth)
  local style = cm.style or {}
  cm.style = style
  style.viewerRowGrowth = style.viewerRowGrowth or {}
  style.viewerRowGrowth[viewerKey] = growth == "UP" and "UP" or "DOWN"
end


local function GetViewerSwipeDB(cm, viewerKey)
  if not cm then
    return nil, nil
  end

  local entry = ns.PCM_DBExports.GetViewerSwipeDB(viewerKey)
  return cm.viewerSwipes, entry
end

local function GetViewerFontConfig(viewerKey)
  local fonts = Cooldowns._GetFontDB()
  fonts.viewers = fonts.viewers or {}
  local v = fonts.viewers[viewerKey]
  if not v then
    v = {}
    fonts.viewers[viewerKey] = v
  end

  v.cooldown = v.cooldown or {}
  v.charge   = v.charge   or {}

  return fonts, v
end

local function _PCM_GetFontColorValue(tbl)
  local c = tbl and tbl.color or nil
  local r, g, b, a = 1, 1, 1, 1
  if type(c) == "table" then
    r = c.r or c[1] or r
    g = c.g or c[2] or g
    b = c.b or c[3] or b
    a = c.a or c[4] or a
  end
  return r, g, b, a
end

local function _PCM_RefreshBuffIconViewer(viewerKey)
  _PCM_ConfigRefreshViewers(viewerKey, {
    splitFonts = true,
    fontLabelPrefix = "Buff/proc",
    depthRole = "child",
    showWidthMode = false,
    showViewerBorder = false,
    showIconBorder = true,
    requireReload = false,
    fontOnly = true,
  })
end

local function _PCM_BuildBuffIconFontArgs(cm, viewerKey, prefix, fontKey, orderBase)
  local args = {}

  local function GetFontTable()
    local viewerFonts = ns.PCM_DBExports.GetProfileBuffsViewerFontDB(viewerKey)
    viewerFonts[fontKey] = viewerFonts[fontKey] or {}
    return viewerFonts[fontKey]
  end

  args[prefix .. "Size"] = {
    type = "range",
    name = "Font size",
    desc = "Set to 0 to use the UI theme.",
    order = orderBase + 2,
    min = 0,
    max = 48,
    step = 1,

    get = function()
      local f = GetFontTable()
      local sz = tonumber(f.size) or 0
      if sz < 0 then sz = 0 end
      if sz > 48 then sz = 48 end
      return sz
    end,
    set = function(_, v)
      local f = GetFontTable()
      v = tonumber(v) or 0
      if v <= 0 then
        f.size = nil
      else
        f.size = v
      end
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "Font"] = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Font",
    order = orderBase + 1,

    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local f = GetFontTable()
      return OptionsUtil.ResolveFontKey(f.font)
    end,
    set = function(_, key)
      local f = GetFontTable()
      f.font = (key ~= "") and key or nil
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "Outline"] = {
    type = "select",
    name = "Font outline",
    order = orderBase + 3,

    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local f = GetFontTable()
      return f.flags or ""
    end,
    set = function(_, key)
      local f = GetFontTable()
      f.flags = (key ~= "") and key or nil
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "Anchor"] = {
    type = "select",
    name = "Anchor point",
    order = orderBase + 5,
    values = IconSkin.TextAnchorValues,
    sorting = IconSkin.TextAnchorOrder,

    get = function()
      local f = GetFontTable()
      return IconSkin.GetTextAnchor(fontKey, f.point)
    end,
    set = function(_, value)
      local f = GetFontTable()
      f.point = value
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "OffsetX"] = {
    type = "range",
    name = "X offset",
    order = orderBase + 6,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetFontTable()
      local off = tonumber(f.offsetX) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local f = GetFontTable()
      f.offsetX = tonumber(v) or 0
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "OffsetY"] = {
    type = "range",
    name = "Y offset",
    order = orderBase + 7,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetFontTable()
      local off = tonumber(f.offsetY) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local f = GetFontTable()
      f.offsetY = tonumber(v) or 0
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "Color"] = {
    type = "color",
    name = "Font color",
    order = orderBase + 4,
    hasAlpha = true,

    get = function()
      return _PCM_GetFontColorValue(GetFontTable())
    end,
    set = function(_, r, g, b, a)
      local f = GetFontTable()
      f.color = { r, g, b, a or 1 }
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  return args
end

local _PCM_BuildIconOverrideArgs

local function _PCM_ParseCustomBuffSpellIDs(value)
  local spellIDs = {}
  local seen = {}
  for token in tostring(value or ""):gmatch("[^,%s]+") do
    local spellID = tonumber(token)
    if not spellID or spellID <= 0 or spellID ~= math.floor(spellID) then
      return nil, "Enter positive spell IDs separated by commas or spaces."
    end
    if not seen[spellID] then
      seen[spellID] = true
      spellIDs[#spellIDs + 1] = spellID
    end
  end
  return spellIDs
end

local function _PCM_RefreshCustomBuffTracking(addedBuff)
  Cooldowns:RefreshAbilityCatalog()
  if addedBuff and ns.PCM_IsModuleEnabledFast() and ns.PCMRuntime:IsAuraRestricted() then
    Addon:PUI_ConfirmAction({
      title = "Reload required",
      text = "New buff tracking was saved. Reload the UI to show the new icon now.",
      yesText = "Reload now",
      noText = "Later",
      reloadUI = true,
    })
  end
end

local function _PCM_BuildBuffIconsTabArgs()
  local cm = GetPCMBuffsRoot()
  local viewerCM = GetPCMRoot()
  local args = {}
  local viewerKey = "BuffIconCooldownViewer"

  if not cm then
    args.__missing = {
      type = "description",
      name = "Buffs profile is not available.",
      order = 1,

    }
    return args
  end

  args.showTooltips = {
    type = "toggle",
    name = "Show tooltips",
    desc = "Show tooltips when hovering tracked buff icons.",
    order = 7,
    get = function()
      return Cooldowns:GetViewerTooltipsEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerTooltipsEnabled(viewerKey, enabled == true)
    end,
  }

  args.hideWhenInactive = {
    type = "toggle",
    name = "Hide when inactive",
    desc = "Only show tracked buff icons while their aura is active.",
    order = 8,
    get = function()
      return Cooldowns:GetViewerHideWhenInactive(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerHideWhenInactive(viewerKey, enabled == true)
    end,
  }

  args.powerInfusion = {
    type = "toggle",
    name = "Track Power Infusion",
    desc = "Add Power Infusion to this Buff Icon group even when it is not tracked in Blizzard's Cooldown Manager.",
    order = 1,
    get = function()
      return ns.PCM_DBExports.GetBuffIconTrackingDB().powerInfusion == true
    end,
    set = function(_, enabled)
      local tracking = ns.PCM_DBExports.GetBuffIconTrackingDB()
      local addedBuff = enabled == true and tracking.powerInfusion ~= true
      tracking.powerInfusion = enabled == true
      _PCM_RefreshCustomBuffTracking(addedBuff)
    end,
  }

  args.bloodlust = {
    type = "toggle",
    name = "Track Bloodlust effects",
    desc = "Track Bloodlust, Heroism, Time Warp, Primal Rage, Fury of the Aspects, and Harrier's Cry as one icon.",
    order = 2,
    get = function()
      return ns.PCM_DBExports.GetBuffIconTrackingDB().bloodlust == true
    end,
    set = function(_, enabled)
      local tracking = ns.PCM_DBExports.GetBuffIconTrackingDB()
      local addedBuff = enabled == true and tracking.bloodlust ~= true
      tracking.bloodlust = enabled == true
      _PCM_RefreshCustomBuffTracking(addedBuff)
    end,
  }

  args.customBuffSpellIDs = {
    type = "input",
    name = "Custom buff spell IDs",
    desc = "Add player buffs that are not tracked in Blizzard's Cooldown Manager. Separate multiple spell IDs with commas or spaces.",
    order = 3,
    width = "full",
    validate = function(_, value)
      local _, errorMessage = _PCM_ParseCustomBuffSpellIDs(value)
      return errorMessage or true
    end,
    get = function()
      return table.concat(ns.PCM_DBExports.GetBuffIconTrackingDB().customSpellIDs, ", ")
    end,
    set = function(_, value)
      local spellIDs = _PCM_ParseCustomBuffSpellIDs(value)
      local tracking = ns.PCM_DBExports.GetBuffIconTrackingDB()
      local previousIDs = {}
      for _, spellID in ipairs(tracking.customSpellIDs) do
        previousIDs[spellID] = true
      end
      local addedBuff = false
      for _, spellID in ipairs(spellIDs) do
        if not previousIDs[spellID] then
          addedBuff = true
          break
        end
      end
      tracking.customSpellIDs = spellIDs
      _PCM_RefreshCustomBuffTracking(addedBuff)
    end,
  }

  args.growth = {
    type = "select",
    name = "Growth direction",
    order = 9,
    values = {
      CENTER = "Centered",
      RIGHT = "Grow right",
      LEFT = "Grow left",
    },
    get = function()
      return cm.style.viewerGrowth[viewerKey] or "CENTER"
    end,
    set = function(_, value)
      cm.style.viewerGrowth[viewerKey] = value
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args.iconSize = {
    type = "range",
    name = "Icon size",
    order = 10,
    min = 12,
    max = 86,
    step = 1,

    get = function()
      return GetViewerIconSize(cm, viewerKey)
    end,
    set = function(_, v)
      SetViewerIconSize(cm, viewerKey, v)
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args.iconSpacing = {
    type = "range",
    name = "Icon spacing",
    order = 11,
    min = 0,
    max = 8,
    step = 1,

    get = function()
      return GetViewerIconSpacing(cm, viewerKey)
    end,
    set = function(_, v)
      SetViewerIconSpacing(cm, viewerKey, v)
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args.iconsPerRow = {
    type = "range",
    name = "Max icons per row",
    desc = "Set 0 to keep the Buff Icons group on one row.",
    order = 12,
    min = 0,
    max = 40,
    step = 1,

    get = function()
      return GetViewerIconsPerRow(cm, viewerKey)
    end,
    set = function(_, v)
      SetViewerIconsPerRow(cm, viewerKey, v)
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args.viewerBorderSize = {
    type = "range",
    name = "Border size",
    order = 20,
    min = 0,
    max = 6,
    step = 1,

    get = function()
      local _, vb = GetViewerBorderDB(viewerCM, viewerKey)
      local size = tonumber(vb.thickness) or 2
      if size < 0 then size = 0 end
      if size > 6 then size = 6 end
      return size
    end,
    set = function(_, value)
      local _, vb = GetViewerBorderDB(viewerCM, viewerKey)
      vb.thickness = tonumber(value) or 0
      vb.useModule = false
      Cooldowns.SetViewerBorderThickness(viewerKey, value)
      Cooldowns._RefreshViewerBordersOnly(viewerKey)
    end,
  }

  args.viewerBorderColor = {
    type = "color",
    name = "Border color",
    order = 21,
    hasAlpha = true,

    get = function()
      local _, vb = GetViewerBorderDB(viewerCM, viewerKey)
      local c = vb.color or { 1, 1, 1, 1 }
      return c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, c.a or c[4] or 1
    end,
    set = function(_, r, g, b, a)
      local _, vb = GetViewerBorderDB(viewerCM, viewerKey)
      vb.color = { r, g, b, a or 1 }
      vb.useModule = false
      Cooldowns.SetViewerBorderColor(viewerKey, r, g, b, a or 1)
      Cooldowns._RefreshViewerBordersOnly(viewerKey)
    end,
  }

  args.showCountdown = {
    type = "toggle", name = "Show countdown", order = 1,
    get = function() return Cooldowns:GetDurationCountEnabled(viewerKey) end,
    set = function(_, enabled) Cooldowns:SetDurationCountEnabled(viewerKey, enabled == true) end,
  }
  args.countBuff = {
    type = "toggle", name = "Show stacks", order = 1,
    get = function() return Cooldowns:GetBuffCountEnabled(viewerKey) end,
    set = function(_, enabled) Cooldowns:SetBuffCountEnabled(viewerKey, enabled == true) end,
  }
  local durationArgs = _PCM_BuildBuffIconFontArgs(cm, viewerKey, "Duration", "cooldown", 30)
  for k, v in pairs(durationArgs) do
    args[k] = v
  end

  local stackArgs = _PCM_BuildBuffIconFontArgs(cm, viewerKey, "Stack", "charge", 50)
  for k, v in pairs(stackArgs) do
    args[k] = v
  end

  return {
    tracking = {
      type = "group",
      name = "Tracked buffs",
      order = 5,
      args = {
        powerInfusion = args.powerInfusion,
        bloodlust = args.bloodlust,
        customBuffSpellIDs = args.customBuffSpellIDs,
      },
    },
    layout = {
      type = "group",
      name = "Layout",
      order = 10,
      args = {
        behavior = {
          type = "group",
          name = "Behaviour",
          order = 10,
          inline = true,
          args = {
            showTooltips = args.showTooltips,
            hideWhenInactive = args.hideWhenInactive,
          },
        },
        icons = {
          type = "group",
          name = "Icons",
          order = 20,
          inline = true,
          args = {
            growth = args.growth,
            iconSize = args.iconSize,
            iconSpacing = args.iconSpacing,
            iconsPerRow = args.iconsPerRow,
          },
        },
        border = {
          type = "group",
          name = "Border",
          order = 30,
          inline = true,
          args = {
            viewerBorderSize = args.viewerBorderSize,
            viewerBorderColor = args.viewerBorderColor,
          },
        },
      },
    },
    text = {
      type = "group",
      name = "Text",
      order = 20,
      args = {
        durationText = {
          type = "group",
          name = "Duration text",
          order = 10,
          inline = true,
          args = {
            showCountdown = args.showCountdown,
            DurationSize = args.DurationSize,
            DurationFont = args.DurationFont,
            DurationOutline = args.DurationOutline,
            DurationColor = args.DurationColor,
            DurationAnchor = args.DurationAnchor,
            DurationOffsetX = args.DurationOffsetX,
            DurationOffsetY = args.DurationOffsetY,
          },
        },
        stackText = {
          type = "group",
          name = "Stack text",
          order = 20,
          inline = true,
          args = {
            countBuff = args.countBuff,
            StackSize = args.StackSize,
            StackFont = args.StackFont,
            StackOutline = args.StackOutline,
            StackColor = args.StackColor,
            StackAnchor = args.StackAnchor,
            StackOffsetX = args.StackOffsetX,
            StackOffsetY = args.StackOffsetY,
          },
        },
      },
    },
  }
end

local function _PCM_GetMainBuffBarsRoot()
  local E = ns.PCM_DBExports
  local cm = E.GetPCMRoot()
  if not cm then
    return nil, nil
  end

  local style = E.GetStyleDB()
  cm.style = style
  style.buffBar = style.buffBar or {}

  return cm, style
end


local function _PCM_BuildCooldownViewerArgs(cm, viewerKey, opts)
  local style = DB.GetStyleDB(cm)
  opts = opts or {}
  local args = {}


  local function GetViewerBorder()
    local _, viewerBorders = GetViewerBorderDB(cm, viewerKey)
    return viewerBorders
  end

  local function GetViewerFonts()
    local _, viewerFonts = GetViewerFontConfig(viewerKey)
    return viewerFonts
  end

  local function GetViewerBorderPad()
    local border = GetViewerBorder()
    local thickness = border and border.enabled ~= false and tonumber(border.thickness) or 0
    return ns.Pixel.Round(math.max(0, thickness) * 2)
  end

  local function GetViewerTotalWidth()
    if Cooldowns._GetWidthModeForViewer(viewerKey, style) == "fixed" then
      return ns.Pixel.Round(GetViewerFixedWidth(cm, viewerKey) + GetViewerBorderPad())
    end

    local anchor = Cooldowns:GetViewerAnchorFrame(viewerKey)
    local width = anchor and anchor:GetWidth() or nil
    if width and width > 1 then
      return ns.Pixel.Round(width)
    end

    return ns.Pixel.Round(GetViewerFixedWidth(cm, viewerKey) + GetViewerBorderPad())
  end

  local function SetViewerTotalWidth(value)
    local totalWidth = math.max(1, math.min(1000, tonumber(value) or 1))
    SetViewerWidthMode(cm, viewerKey, "fixed")
    SetViewerFixedWidth(
      cm,
      viewerKey,
      math.max(1, ns.Pixel.Round(totalWidth - GetViewerBorderPad()))
    )
    _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
    ns.FrameUtil.RefreshSmartSnapState("PCM_" .. viewerKey)
  end

  args.widthMode = {
    type = "select",
    name = "Width mode",
    order = 10,

    values = {
      icon = "Icon size",
      fixed = "Fixed width",
    },
    get = function()
      return Cooldowns._GetWidthModeForViewer(viewerKey, style)
    end,
    set = function(_, key)
      SetViewerWidthMode(cm, viewerKey, key)
      _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
      ns.FrameUtil.RefreshSmartSnapState("PCM_" .. viewerKey)
    end,
  }

  args.iconSize = {
    type = "range",
    name = "Icon size",
    order = 11,
    min = 8,
    max = 96,
    step = 1,

    hidden = function()
      return Cooldowns._GetWidthModeForViewer(viewerKey, style) == "fixed"
    end,
    get = function()
      return GetViewerIconSize(cm, viewerKey)
    end,
    set = function(_, v)
      SetViewerIconSize(cm, viewerKey, v)
      _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
      ns.FrameUtil.RefreshSmartSnapState("PCM_" .. viewerKey)
    end,
  }

  args.fixedWidth = {
    type = "range",
    name = "Width",
    order = 12,
    min = 1,
    max = 1000,
    step = 1,

    get = function()
      return GetViewerTotalWidth()
    end,
    set = function(_, v)
      SetViewerTotalWidth(v)
    end,
  }

  args.iconSpacing = {
    type = "range",
    name = "Icon spacing",
    order = 13,
    min = -20,
    max = 40,
    step = 1,

    get = function()
      return GetViewerIconSpacing(cm, viewerKey)
    end,
    set = function(_, v)
      SetViewerIconSpacing(cm, viewerKey, v)
      _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
      ns.FrameUtil.RefreshSmartSnapState("PCM_" .. viewerKey)
    end,
  }

  if viewerKey == "EssentialCooldownViewer" or viewerKey == "UtilityCooldownViewer" then
    args.iconsPerRow = {
      type = "range",
      name = "Max icons on first row",
      desc = "Set 0 to keep this group on one row.",
      order = 14,
      min = 0,
      max = 40,
      step = 1,

      get = function()
        return GetViewerIconsPerRow(cm, viewerKey)
      end,
      set = function(_, v)
        SetViewerIconsPerRow(cm, viewerKey, v)
        _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
      end,
    }

    args.growUp = {
      type = "toggle",
      name = "Grow up",
      desc = "Place overflow icons above the first row.",
      order = 15,
      get = function()
        return GetViewerRowGrowth(cm, viewerKey) == "UP"
      end,
      set = function(_, enabled)
        SetViewerRowGrowth(cm, viewerKey, enabled and "UP" or "DOWN")
        _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
      end,
    }
  end

  args.showTooltips = {
    type = "toggle",
    name = "Show tooltips",
    desc = "Show tooltips when hovering cooldown icons.",
    order = 16,
    disabled = function()
      return not DB.IsRendererMigrationComplete()
    end,
    get = function()
      return Cooldowns:GetViewerTooltipsEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerTooltipsEnabled(viewerKey, enabled == true)
    end,
  }

  args.borderThickness = {
    type = "range",
    name = "Border thickness",
    order = 30,
    min = 0,
    max = 8,
    step = 1,

    get = function()
      local t = GetViewerBorder().thickness or 2
      t = tonumber(t) or 2
      if t < 0 then t = 0 end
      if t > 8 then t = 8 end
      return t
    end,
    set = function(_, v)
      local vb = GetViewerBorder()
      vb.thickness = v
      vb.useModule = false

      Cooldowns.SetViewerBorderThickness(viewerKey, v)
      Cooldowns._RefreshViewerBordersOnly(viewerKey)
    end,
  }

  args.borderColor = {
    type = "color",
    name = "Border color",
    order = 31,
    hasAlpha = true,

    get = function()
      local c = GetViewerBorder().color or { 1, 1, 1, 1 }
      return c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, c.a or c[4] or 1
    end,
    set = function(_, r, g, b, a)
      local vb = GetViewerBorder()
      vb.color = { r, g, b, a or 1 }
      vb.useModule = false

      Cooldowns.SetViewerBorderColor(viewerKey, r, g, b, a or 1)
      Cooldowns._RefreshViewerBordersOnly(viewerKey)
    end,
  }

  args.swipeGCD = {
    type = "toggle",
    name = "Show global cooldown swipe",
    order = 40,

    get = function()
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      return v and v.gcd ~= false or false
    end,
    set = function(_, enabled)
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      v.gcd = enabled == true
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownTimerEnabled = {
    type = "toggle",
    name = "Enable spell cooldown timer",
    desc = "Tracks how long until the spell is ready again. An enabled buff duration timer takes priority while a buff, totem or other effect is active.",
    order = 1,
    get = function()
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      return v.cooldownTimerEnabled ~= false
    end,
    set = function(_, enabled)
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      v.cooldownTimerEnabled = enabled == true
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.swipeCooldown = {
    type = "toggle",
    name = "Show cooldown swipe",
    disabled = function() return DB.GetViewerSwipeDB(viewerKey).cooldownTimerEnabled == false end,
    order = 41,

    get = function()
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      return v and v.cooldown ~= false or false
    end,
    set = function(_, enabled)
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      v.cooldown = enabled == true
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.swipeDuration = {
    type = "toggle",
    name = "Show duration swipe",
    desc = "Draw a swipe for active auras, totems and similar effects when the duration timer is enabled.",
    disabled = function() return DB.GetViewerSwipeDB(viewerKey).forceCooldownSwipe == true end,
    order = 42,

    get = function()
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      return v and v.duration ~= false or false
    end,
    set = function(_, enabled)
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      v.duration = enabled == true
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.desaturateCooldown = {
    type = "toggle",
    name = "Grayscale on cooldown",
    desc = "Turns icons gray during a spell cooldown. The global cooldown keeps their colors. Individual saturation settings take priority.",
    order = 39,
    get = function()
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      return v.desaturateCooldown ~= false
    end,
    set = function(_, enabled)
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      v.desaturateCooldown = enabled == true
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  for index, kind in ipairs({ "cooldown", "duration", "gcd" }) do
    local label = kind == "gcd" and "GCD" or kind == "duration" and "Duration" or "Cooldown"
    local colorField = kind .. "Color"
    local edgeField = kind .. "Edge"
    local edgeColorField = kind .. "EdgeColor"
    args[kind .. "SwipeColor"] = {
      type = "color",
      name = label .. " swipe color",
      order = 47 + index * 2,
      hasAlpha = true,
      get = function()
        local _, v = GetViewerSwipeDB(cm, viewerKey)
        local c = v[colorField] or v.swipeColor
        return c.r or c[1] or 0, c.g or c[2] or 0, c.b or c[3] or 0, c.a or c[4] or 1
      end,
      set = function(_, r, g, b, a)
        local _, v = GetViewerSwipeDB(cm, viewerKey)
        v[colorField] = { r, g, b, a }
        _PCM_ConfigRefreshViewers(viewerKey, opts)
      end,
    }
    args[kind .. "SwipeEdge"] = {
      type = "toggle",
      name = label .. " swipe edge",
      order = 48 + index * 2,
      get = function()
        local _, v = GetViewerSwipeDB(cm, viewerKey)
        if v[edgeField] ~= nil then return v[edgeField] end
        return v.drawEdge ~= false
      end,
      set = function(_, enabled)
        local _, v = GetViewerSwipeDB(cm, viewerKey)
        v[edgeField] = enabled == true
        _PCM_ConfigRefreshViewers(viewerKey, opts)
      end,
    }
    args[kind .. "SwipeEdgeColor"] = {
      type = "color",
      name = label .. " swipe edge color",
      order = 49 + index * 2,
      hasAlpha = true,
      get = function()
        local _, v = GetViewerSwipeDB(cm, viewerKey)
        local c = v[edgeColorField]
        if not c then return 1, 1, 1, 1 end
        return c[1], c[2], c[3], c[4]
      end,
      set = function(_, r, g, b, a)
        local _, v = GetViewerSwipeDB(cm, viewerKey)
        v[edgeColorField] = { r, g, b, a }
        _PCM_ConfigRefreshViewers(viewerKey, opts)
      end,
    }
  end

  args.countCooldown = {
    type = "toggle",
    name = "Show cooldown text",
    disabled = function() return DB.GetViewerSwipeDB(viewerKey).cooldownTimerEnabled == false end,
    order = 44,

    get = function()
      cm.count = cm.count or {}
      cm.count[viewerKey] = cm.count[viewerKey] or {}
      return cm.count[viewerKey].cooldown ~= false
    end,
    set = function(_, enabled)
      Cooldowns:SetCooldownCountEnabled(viewerKey, enabled == true)
    end,
  }

  args.countDuration = {
    type = "toggle",
    name = "Show duration text",
    disabled = function() return DB.GetViewerSwipeDB(viewerKey).forceCooldownSwipe == true end,
    order = 45,

    get = function()
      return Cooldowns:GetDurationCountEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetDurationCountEnabled(viewerKey, enabled == true)
    end,
  }

  args.countCharge = {
    type = "toggle",
    name = "Show charge count",
    order = 45,

    get = function()
      return Cooldowns:GetChargeCountEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetChargeCountEnabled(viewerKey, enabled == true)
    end,
  }

  args.forceCooldown = {
    type = "toggle",
    name = "Enable buff duration timer",
    desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
    order = 1,
    get = function()
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      return v.forceCooldownSwipe ~= true
    end,
    set = function(_, value)
      local _, v = GetViewerSwipeDB(cm, viewerKey)
      v.forceCooldownSwipe = value ~= true
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.countBuff = {
    type = "toggle",
    name = "Show buff stacks",
    order = 47,

    hidden = true,
    get = function()
      return Cooldowns:GetBuffCountEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetBuffCountEnabled(viewerKey, enabled == true)
    end,
  }

  args.keybindToggle = {
    type = "toggle",
    name = "Show keybinds",
    order = 50,

    get = function()
      return Cooldowns:GetKeybindTextEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetKeybindTextEnabled(viewerKey, not not enabled)
    end,
  }

  args.cooldownFontSize = {
    type = "range",
    name = "Cooldown font size",
    desc = "Set to 0 to use the UI theme.",
    order = 60,
    min = 0,
    max = 48,
    step = 1,

    get = function()
      local f = GetViewerFonts().cooldown or {}
      local sz = tonumber(f.size) or 0
      if sz < 0 then sz = 0 end
      if sz > 48 then sz = 48 end
      return sz
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      if tonumber(v) <= 0 then
        vf.cooldown.size = nil
      else
        vf.cooldown.size = tonumber(v)
      end
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownFont = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Cooldown font",
    order = 61,

    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local f = GetViewerFonts().cooldown or {}
      return OptionsUtil.ResolveFontKey(f.font)
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      vf.cooldown.font = (key ~= "") and key or nil
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownOutline = {
    type = "select",
    name = "Cooldown font outline",
    order = 62,

    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local f = GetViewerFonts().cooldown or {}
      return f.flags or ""
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      vf.cooldown.flags = (key ~= "") and key or nil
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownAnchor = {
    type = "select",
    name = "Anchor point",
    order = 62.5,
    values = IconSkin.TextAnchorValues,
    sorting = IconSkin.TextAnchorOrder,

    get = function()
      local f = GetViewerFonts().cooldown or {}
      return IconSkin.GetTextAnchor("cooldown", f.point)
    end,
    set = function(_, value)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      vf.cooldown.point = value
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownOffsetX = {
    type = "range",
    name = "Cooldown X offset",
    order = 63,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetViewerFonts().cooldown or {}
      local off = tonumber(f.offsetX) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      vf.cooldown.offsetX = tonumber(v) or 0
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownOffsetY = {
    type = "range",
    name = "Cooldown Y offset",
    order = 64,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetViewerFonts().cooldown or {}
      local off = tonumber(f.offsetY) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      vf.cooldown.offsetY = tonumber(v) or 0
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownColor = {
    type = "color",
    name = "Cooldown font color",
    order = 65,
    hasAlpha = true,

    get = function()
      local f = GetViewerFonts().cooldown or {}
      local c = f.color or { 1, 1, 1, 1 }
      return c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1, c[4] or c.a or 1
    end,
    set = function(_, r, g, b, a)
      local vf = GetViewerFonts()
      vf.cooldown = vf.cooldown or {}
      vf.cooldown.color = { r, g, b, a or 1 }
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindFontSize = {
    type = "range",
    name = "Keybind font size",
    desc = "Set to 0 to use the UI theme.",
    order = 70,
    min = 0,
    max = 32,
    step = 1,

    get = function()
      local f = GetViewerFonts().keybind or {}
      local sz = tonumber(f.size) or 0
      if sz < 0 then sz = 0 end
      if sz > 32 then sz = 32 end
      return sz
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      if tonumber(v) <= 0 then
        vf.keybind.size = nil
      else
        vf.keybind.size = tonumber(v)
      end
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindFont = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Keybind font",
    order = 71,

    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local f = GetViewerFonts().keybind or {}
      return OptionsUtil.ResolveFontKey(f.font)
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.font = (key ~= "") and key or nil
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindOutline = {
    type = "select",
    name = "Keybind font outline",
    order = 72,

    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local f = GetViewerFonts().keybind or {}
      return f.flags or ""
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.flags = (key ~= "") and key or nil
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindAnchor = {
    type = "select",
    name = "Anchor point",
    order = 72.5,
    values = IconSkin.TextAnchorValues,
    sorting = IconSkin.TextAnchorOrder,

    get = function()
      local f = GetViewerFonts().keybind or {}
      return IconSkin.GetTextAnchor("keybind", f.point)
    end,
    set = function(_, value)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.point = value
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindOffsetX = {
    type = "range",
    name = "Keybind X offset",
    order = 73,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetViewerFonts().keybind or {}
      local off = tonumber(f.offsetX) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.offsetX = tonumber(v) or 0
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindOffsetY = {
    type = "range",
    name = "Keybind Y offset",
    order = 74,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetViewerFonts().keybind or {}
      local off = tonumber(f.offsetY) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.offsetY = tonumber(v) or 0
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.keybindColor = {
    type = "color",
    name = "Keybind font color",
    order = 75,
    hasAlpha = true,

    get = function()
      local f = GetViewerFonts().keybind or {}
      local c = f.color or { 1, 1, 1, 1 }
      return c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1, c[4] or c.a or 1
    end,
    set = function(_, r, g, b, a)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.color = { r, g, b, a or 1 }
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeFontSize = {
    type = "range",
    name = "Charge font size",
    desc = "Set to 0 to use the UI theme.",
    order = 80,
    min = 0,
    max = 48,
    step = 1,

    get = function()
      local f = GetViewerFonts().charge or {}
      local sz = tonumber(f.size) or 0
      if sz < 0 then sz = 0 end
      if sz > 48 then sz = 48 end
      return sz
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      if tonumber(v) <= 0 then
        vf.charge.size = nil
      else
        vf.charge.size = tonumber(v)
      end
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeFont = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Charge font",
    order = 81,

    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local f = GetViewerFonts().charge or {}
      return OptionsUtil.ResolveFontKey(f.font)
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      vf.charge.font = (key ~= "") and key or nil
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeOutline = {
    type = "select",
    name = "Charge font outline",
    order = 82,

    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local f = GetViewerFonts().charge or {}
      return f.flags or ""
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      vf.charge.flags = (key ~= "") and key or nil
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeAnchor = {
    type = "select",
    name = "Anchor point",
    order = 82.5,
    values = IconSkin.TextAnchorValues,
    sorting = IconSkin.TextAnchorOrder,

    get = function()
      local f = GetViewerFonts().charge or {}
      return IconSkin.GetTextAnchor("charge", f.point)
    end,
    set = function(_, value)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      vf.charge.point = value
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeOffsetX = {
    type = "range",
    name = "Charge X offset",
    order = 83,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetViewerFonts().charge or {}
      local off = tonumber(f.offsetX) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      vf.charge.offsetX = tonumber(v) or 0
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeOffsetY = {
    type = "range",
    name = "Charge Y offset",
    order = 84,
    min = -64,
    max = 64,
    step = 1,

    get = function()
      local f = GetViewerFonts().charge or {}
      local off = tonumber(f.offsetY) or 0
      if off < -64 then off = -64 end
      if off > 64 then off = 64 end
      return off
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      vf.charge.offsetY = tonumber(v) or 0
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeColor = {
    type = "color",
    name = "Charge font color",
    order = 85,
    hasAlpha = true,

    get = function()
      local f = GetViewerFonts().charge or {}
      local c = f.color or { 1, 1, 1, 1 }
      return c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1, c[4] or c.a or 1
    end,
    set = function(_, r, g, b, a)
      local vf = GetViewerFonts()
      vf.charge = vf.charge or {}
      vf.charge.color = { r, g, b, a or 1 }
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.showCountdown = {
    type = "toggle", name = "Show countdown", order = 1,
    desc = "Show countdown text for cooldowns and active durations. Use Timers & Swipes to control each timer separately.",
    get = function()
      return Cooldowns:GetCooldownCountEnabled(viewerKey) or Cooldowns:GetDurationCountEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetCooldownCountEnabled(viewerKey, enabled == true)
      Cooldowns:SetDurationCountEnabled(viewerKey, enabled == true)
    end,
  }
  return args
end


local function _PCM_BuildEssentialGlowArgs(cm)
  local args = {}
  local glow = cm.glow or {}
  cm.glow = glow

  args.enabled = {
    type = "toggle",
    name = "Enable custom glow",
    order = 1,

    get = function()
      return glow.enabled ~= false
    end,
    set = function(_, v)
      glow.enabled = (v and true) or false
      Cooldowns:RefreshViewerGlows()
    end,
  }

  args.type = {
    type = "select",
    name = "Glow style",
    order = 2,

    values = Glow.GetStyleValues(),
    get = function() return DB.GetProcGlowStyle(glow) end,
    set = function(_, style)
      DB.SetProcGlowStyle(glow, style)
      Cooldowns:RefreshViewerGlows()
    end,
  }

  args.color = {
    type = "color",
    name = "Glow color",
    order = 4,
    hasAlpha = true,

    disabled = function()
      return Glow.UsesBlizzardColor(DB.GetProcGlowStyle(glow), glow)
    end,
    get = function()
      local c = glow.color or { 0.95, 0.95, 0.32, 1 }
      return c[1] or 1, c[2] or 1, c[3] or 0.32, c[4] or 1
    end,
    set = function(_, r, g, b, a)
      glow.color = { r, g, b, a or 1 }
      Cooldowns:RefreshViewerGlows()
    end,
  }

  Glow.AddDesignOptions(args, "procGlow", 5, {
    GetStyle = function() return glow.enabled ~= false and DB.GetProcGlowStyle(glow) or "NONE" end,
    GetDesign = function() return DB.GetProcGlowDesign(glow) end,
    SetDesign = function(design)
      DB.SetProcGlowDesign(glow, design)
      Cooldowns:RefreshViewerGlows()
    end,
    GetColor = function() return glow.color or { 0.95, 0.95, 0.32, 1 } end,
    SetColor = function(color)
      glow.color = color
      Cooldowns:RefreshViewerGlows()
    end,
  })

  return args
end

-- field is auraGlow, readyGlow or cooldownGlow.
local function _PCM_AddIconGlowDesignOptions(args, entry, field, order, Refresh)
  Glow.AddDesignOptions(args, field, order, {
    GetStyle = function()
      if field == "auraGlow"
        and (entry.hideAura == true or entry.settingsFamily ~= "buff" and entry.hasAura ~= true)
      then
        return "NONE"
      end
      return IconSettings:GetField(entry, "appearance", field .. "Style") or "NONE"
    end,
    GetDesign = function() return IconSettings:GetField(entry, "appearance", field .. "Design") end,
    SetDesign = function(design)
      IconSettings:SetField(entry, "appearance", field .. "Design", design)
      Refresh()
    end,
    GetColor = function() return IconSettings:GetField(entry, "appearance", field .. "Color") or { 1, 1, 1, 1 } end,
    SetColor = function(color)
      IconSettings:SetField(entry, "appearance", field .. "Color", color)
      Refresh()
    end,
  })
end

local function _PCM_GetIconGlowStyle(entry, field)
  return Glow.ResolveStyle(
    IconSettings:GetField(entry, "appearance", field .. "Style") or "NONE",
    IconSettings:GetField(entry, "appearance", field .. "Design")
  )
end

local function _PCM_SetIconGlowStyle(entry, field, value)
  local style, design = Glow.StoreStyle(value, IconSettings:GetField(entry, "appearance", field .. "Design"))
  IconSettings:SetField(entry, "appearance", field .. "Design", design)
  IconSettings:SetField(entry, "appearance", field .. "Style", style ~= "NONE" and style or nil)
end

local function _PCM_IsIconGlowColorDisabled(entry, field)
  local style = IconSettings:GetField(entry, "appearance", field .. "Style")
  return style == nil or Glow.UsesBlizzardColor(style, IconSettings:GetField(entry, "appearance", field .. "Design"))
end

local ICON_INHERIT = "__INHERIT"
local ICON_SETTING_SOURCES = {
  EssentialCooldownViewer = "Essential",
  UtilityCooldownViewer = "Utility",
  BuffIconCooldownViewer = "Buff Icons",
  BuffBarCooldownViewer = "Buff Bars",
}


local function _PCM_GetIconOutlineValues(viewerKey)
  local values = {}
  for key, label in pairs(OptionsUtil.BuildOutlineValues(false)) do
    values[key] = label
  end
  values[ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings"
  return values
end

local function _PCM_GetIconTriState(value, trueKey, falseKey)
  if value == nil then
    return ICON_INHERIT
  end
  return value == true and trueKey or falseKey
end

local function _PCM_SetIconTriState(entry, section, field, value, trueKey)
  if value == ICON_INHERIT then
    IconSettings:SetField(entry, section, field, nil)
  else
    IconSettings:SetField(entry, section, field, value == trueKey)
  end
end

local function _PCM_GetColorComponents(color)
  color = type(color) == "table" and color or {}
  return color.r or color[1] or 1,
    color.g or color[2] or 1,
    color.b or color[3] or 1,
    color.a or color[4] or 1
end

local function _PCM_AddRefreshGlowOptions(args, order, context)
  context.name = "Refresh window glow"
  context.desc = "Glow when the buff or debuff can be refreshed without losing time. Not every aura has a refresh window."
  context.colorName = "Refresh glow color"
  context.defaultStyle = "NONE"
  context.defaultColor = Glow.REFRESH_COLOR
  Glow.AddOptions(args, "refreshGlow", order, context)
end

local function _PCM_AddCueGlowOptions(args, order, context)
  context.name = "Buff glow style"
  context.colorName = "Buff glow color"
  context.defaultStyle = "PROC"
  context.defaultColor = Glow.PROC_COLOR
  Glow.AddOptions(args, "cueGlow", order, context)
end

local function _PCM_AddViewerRefreshGlowOptions(args, viewerKey, order)
  local shared = DB.GetViewerRefreshGlowDB(viewerKey)
  _PCM_AddRefreshGlowOptions(args, order, {
    Get = function(key) return shared[key] end,
    Set = function(key, value) shared[key] = value end,
    Refresh = function() Cooldowns:RefreshIndividualIconSettings(viewerKey) end,
    IsHidden = function() return false end,
  })
end

local function _PCM_AddViewerCueGlowOptions(args, viewerKey, order)
  local shared = DB.GetViewerCueGlowDB(viewerKey)
  _PCM_AddCueGlowOptions(args, order, {
    desc = "Look of the glow that shows while you have a chosen buff. Choose the buff in the settings of each icon or bar.",
    Get = function(key) return shared[key] end,
    Set = function(key, value) shared[key] = value end,
    Refresh = function() Cooldowns:RefreshIndividualIconSettings(viewerKey) end,
    IsHidden = function() return false end,
  })
end

local function _PCM_AddIconRefreshGlowOptions(args, viewerKey, entry, order, Refresh)
  _PCM_AddRefreshGlowOptions(args, order, {
    shared = DB.GetViewerRefreshGlowDB(viewerKey),
    sharedLabel = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
    Get = function(key) return IconSettings:GetField(entry, "appearance", key) end,
    Set = function(key, value) IconSettings:SetField(entry, "appearance", key, value) end,
    Refresh = Refresh,
    IsHidden = function()
      return entry.hideAura == true or entry.settingsFamily ~= "buff" and entry.hasAura ~= true
    end,
  })
end

local function _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, role, label, orderBase)
  local function Refresh()
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
  end

  local function GetViewerFont()
    if viewerKey == "BuffIconCooldownViewer" then
      local viewerFonts = ns.PCM_DBExports.GetProfileBuffsViewerFontDB(viewerKey)
      return viewerFonts[role] or {}
    end

    return Cooldowns._ResolveFontOpts(role, viewerKey) or {}
  end

  local prefix = role
  args[prefix .. "Header"] = {
    type = "header",
    name = label,
    order = orderBase,
  }

  args[prefix .. "Show"] = {
    type = "select",
    name = role == "cooldown" and (entry.settingsFamily == "buff" and "Show duration countdown" or "Show cooldown countdown")
      or role == "charge" and (entry.settingsFamily == "buff" and "Show stacks" or "Show charges")
      or "Show keybinds",
    order = orderBase + 1,
    values = {
      [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
      SHOW = "Show",
      HIDE = "Hide",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, role, "show"),
        "SHOW",
        "HIDE"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, role, "show", value, "SHOW")
      Refresh()
    end,
  }

  args[prefix .. "FontOverride"] = {
    type = "toggle",
    name = "Custom font",
    order = orderBase + 2,
    get = function()
      return IconSettings:GetField(entry, role, "font") ~= nil
    end,
    set = function(_, enabled)
      IconSettings:SetField(
        entry,
        role,
        "font",
        enabled and OptionsUtil.ResolveFontKey(GetViewerFont().font) or nil
      )
      Refresh()
    end,
  }

  args[prefix .. "Font"] = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Font",
    order = orderBase + 2.5,
    values = function()
      return OptionsUtil.BuildFontValues(false)
    end,
    disabled = function()
      return IconSettings:GetField(entry, role, "font") == nil
    end,
    get = function()
      return IconSettings:GetField(entry, role, "font")
        or OptionsUtil.ResolveFontKey(GetViewerFont().font)
    end,
    set = function(_, value)
      IconSettings:SetField(entry, role, "font", value)
      Refresh()
    end,
  }

  args[prefix .. "SizeOverride"] = {
    type = "toggle",
    name = "Custom font size",
    order = orderBase + 3,
    get = function()
      return IconSettings:GetField(entry, role, "size") ~= nil
    end,
    set = function(_, enabled)
      IconSettings:SetField(
        entry,
        role,
        "size",
        enabled and (GetViewerFont().size or 12) or nil
      )
      Refresh()
    end,
  }

  args[prefix .. "Size"] = {
    type = "range",
    name = "Font size",
    order = orderBase + 4,
    min = 6,
    max = 48,
    step = 1,
    disabled = function()
      return IconSettings:GetField(entry, role, "size") == nil
    end,
    get = function()
      return IconSettings:GetField(entry, role, "size") or GetViewerFont().size or 12
    end,
    set = function(_, value)
      IconSettings:SetField(entry, role, "size", tonumber(value) or 12)
      Refresh()
    end,
  }

  args[prefix .. "Outline"] = {
    type = "select",
    name = "Outline",
    desc = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings to match its text outline, or choose an outline for this icon.",
    order = orderBase + 5,
    values = function() return _PCM_GetIconOutlineValues(viewerKey) end,
    get = function()
      local value = IconSettings:GetField(entry, role, "flags")
      return value == nil and ICON_INHERIT or value
    end,
    set = function(_, value)
      IconSettings:SetField(
        entry,
        role,
        "flags",
        value == ICON_INHERIT and nil or value
      )
      Refresh()
    end,
  }

  local function HasCustomPosition()
    return IconSettings:GetField(entry, role, "point") ~= nil
      or IconSettings:GetField(entry, role, "offsetX") ~= nil
      or IconSettings:GetField(entry, role, "offsetY") ~= nil
  end

  args[prefix .. "PositionOverride"] = {
    type = "toggle",
    name = "Custom position",
    order = orderBase + 6,
    get = HasCustomPosition,
    set = function(_, enabled)
      if enabled then
        local viewerFont = GetViewerFont()
        IconSettings:SetField(entry, role, "point", IconSkin.GetTextAnchor(role, viewerFont.point))
        IconSettings:SetField(entry, role, "offsetX", viewerFont.offsetX or 0)
        IconSettings:SetField(entry, role, "offsetY", viewerFont.offsetY or 0)
      else
        IconSettings:SetField(entry, role, "point", nil)
        IconSettings:SetField(entry, role, "offsetX", nil)
        IconSettings:SetField(entry, role, "offsetY", nil)
      end
      Refresh()
    end,
  }

  args[prefix .. "Anchor"] = {
    type = "select",
    name = "Anchor point",
    order = orderBase + 6.5,
    values = IconSkin.TextAnchorValues,
    sorting = IconSkin.TextAnchorOrder,
    disabled = function()
      return not HasCustomPosition()
    end,
    get = function()
      local point = IconSettings:GetField(entry, role, "point")
      return IconSkin.GetTextAnchor(role, point or GetViewerFont().point)
    end,
    set = function(_, value)
      IconSettings:SetField(entry, role, "point", value)
      Refresh()
    end,
  }

  args[prefix .. "OffsetX"] = {
    type = "range",
    name = "X offset",
    order = orderBase + 7,
    min = -64,
    max = 64,
    step = 1,
    disabled = function()
      return not HasCustomPosition()
    end,
    get = function()
      return IconSettings:GetField(entry, role, "offsetX") or GetViewerFont().offsetX or 0
    end,
    set = function(_, value)
      IconSettings:SetField(entry, role, "offsetX", tonumber(value) or 0)
      Refresh()
    end,
  }

  args[prefix .. "OffsetY"] = {
    type = "range",
    name = "Y offset",
    order = orderBase + 8,
    min = -64,
    max = 64,
    step = 1,
    disabled = function()
      return not HasCustomPosition()
    end,
    get = function()
      return IconSettings:GetField(entry, role, "offsetY") or GetViewerFont().offsetY or 0
    end,
    set = function(_, value)
      IconSettings:SetField(entry, role, "offsetY", tonumber(value) or 0)
      Refresh()
    end,
  }

  args[prefix .. "ColorOverride"] = {
    type = "toggle",
    name = "Custom color",
    order = orderBase + 9,
    get = function()
      return IconSettings:GetField(entry, role, "color") ~= nil
    end,
    set = function(_, enabled)
      local color
      if enabled then
        local r, g, b, a = _PCM_GetColorComponents(GetViewerFont().color)
        color = { r, g, b, a }
      end
      IconSettings:SetField(entry, role, "color", color)
      Refresh()
    end,
  }

  args[prefix .. "Color"] = {
    type = "color",
    name = "Color",
    order = orderBase + 10,
    hasAlpha = true,
    disabled = function()
      return IconSettings:GetField(entry, role, "color") == nil
    end,
    get = function()
      return _PCM_GetColorComponents(
        IconSettings:GetField(entry, role, "color") or GetViewerFont().color
      )
    end,
    set = function(_, r, g, b, a)
      IconSettings:SetField(entry, role, "color", { r, g, b, a or 1 })
      Refresh()
    end,
  }
end

_PCM_BuildIconOverrideArgs = function(viewerKey, entry)
  local args = {}

  if not entry then
    return args
  end

  args.identity = {
    type = "description",
    name = "|T" .. tostring(entry.texture or 134400) .. ":20:20:0:0|t " .. entry.name,
    order = 2,
  }

  args.previewState = {
    type = "select",
    name = "Preview state",
    order = 3,
    values = function()
      local values = { AUTO = "Auto" }
      if entry.settingsFamily == "buff" then
        values.AURA = "Aura active"
      else
        values.GCD = "Global cooldown"
        values.READY = entry.hasCharges and "Maximum charges" or "Ready"
        values.COOLDOWN = entry.hasCharges and "Recharging" or "Cooldown"
        if entry.hasAura == true and entry.hideAura ~= true then
          values.AURA = "Aura active"
        end
      end
      return values
    end,
    get = function()
      return IconSettings:GetPreviewState(viewerKey) or "AUTO"
    end,
    set = function(_, value)
      IconSettings:SetPreviewState(viewerKey, value == "AUTO" and nil or value)
      ns.PCMPreview.Refresh()
    end,
  }

  if entry.settingsFamily == "buff" then
    _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "cooldown", "Duration text", 10)
    _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "charge", "Stack text", 30)

    local function RefreshAuraPreview()
      IconSettings:SetPreviewState(viewerKey, "AURA", 3)
      Cooldowns:RefreshIndividualIconSettings(viewerKey)
      ns.PCMPreview.Refresh()
    end

    args.swipeHeader = {
      type = "header",
      name = "Aura swipe",
      order = 50,
    }
    args.swipeShow = {
      type = "select",
      name = "Visibility",
      order = 51,
      values = {
        [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
        SHOW = "Show",
        HIDE = "Hide",
      },
      get = function()
        return _PCM_GetIconTriState(
          IconSettings:GetField(entry, "swipe", "show"),
          "SHOW",
          "HIDE"
        )
      end,
      set = function(_, value)
        _PCM_SetIconTriState(entry, "swipe", "show", value, "SHOW")
        RefreshAuraPreview()
      end,
    }

    args.auraHeader = {
      type = "header",
      name = "Aura active",
      order = 60,
    }
    args.auraAlphaOverride = {
      type = "toggle",
      name = "Custom opacity",
      order = 61,
      get = function()
        return IconSettings:GetField(entry, "appearance", "auraAlpha") ~= nil
      end,
      set = function(_, enabled)
        IconSettings:SetField(entry, "appearance", "auraAlpha", enabled and 1 or nil)
        RefreshAuraPreview()
      end,
    }
    args.auraAlpha = {
      type = "range",
      name = "Opacity",
      order = 62,
      min = 0,
      max = 1,
      step = 0.05,
      isPercent = true,
      disabled = function()
        return IconSettings:GetField(entry, "appearance", "auraAlpha") == nil
      end,
      get = function()
        return IconSettings:GetField(entry, "appearance", "auraAlpha") or 1
      end,
      set = function(_, value)
        IconSettings:SetField(entry, "appearance", "auraAlpha", tonumber(value) or 1)
        RefreshAuraPreview()
      end,
    }
    args.auraSaturationOverride = {
      type = "toggle",
      name = "Custom saturation",
      order = 63,
      get = function()
        return IconSettings:GetField(entry, "appearance", "auraSaturation") ~= nil
      end,
      set = function(_, enabled)
        IconSettings:SetField(entry, "appearance", "auraSaturation", enabled and 1 or nil)
        RefreshAuraPreview()
      end,
    }
    args.auraSaturation = {
      type = "range",
      name = "Saturation",
      desc = "0% is grayscale; 100% keeps full color.",
      order = 64,
      min = 0,
      max = 1,
      step = 0.05,
      isPercent = true,
      disabled = function()
        return IconSettings:GetField(entry, "appearance", "auraSaturation") == nil
      end,
      get = function()
        return IconSettings:GetField(entry, "appearance", "auraSaturation") or 1
      end,
      set = function(_, value)
        IconSettings:SetField(entry, "appearance", "auraSaturation", tonumber(value) or 1)
        RefreshAuraPreview()
      end,
    }
    args.auraGlowStyle = {
      type = "select",
      name = "Glow",
      order = 65,
      values = Glow.GetStyleValues(true),
      get = function() return _PCM_GetIconGlowStyle(entry, "auraGlow") end,
      set = function(_, value)
        _PCM_SetIconGlowStyle(entry, "auraGlow", value)
        RefreshAuraPreview()
      end,
    }
    args.auraGlowColor = {
      type = "color",
      name = "Glow color",
      order = 66,
      hasAlpha = true,
      disabled = function() return _PCM_IsIconGlowColorDisabled(entry, "auraGlow") end,
      get = function()
        return _PCM_GetColorComponents(
          IconSettings:GetField(entry, "appearance", "auraGlowColor") or { 1, 0.55, 0.1, 1 }
        )
      end,
      set = function(_, r, g, b, a)
        IconSettings:SetField(entry, "appearance", "auraGlowColor", { r, g, b, a or 1 })
        RefreshAuraPreview()
      end,
    }
    _PCM_AddIconGlowDesignOptions(args, entry, "auraGlow", 66.1, RefreshAuraPreview)
    _PCM_AddIconRefreshGlowOptions(args, viewerKey, entry, 66.3, RefreshAuraPreview)
    args.customTexture = {
      type = "input",
      name = "Custom texture",
      desc = "Leave empty to use the spell icon. Enter a texture path or file ID.",
      order = 67,
      get = function()
        local value = IconSettings:GetField(entry, "appearance", "texture")
        return value == nil and "" or tostring(value)
      end,
      set = function(_, value)
        value = type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
        local texture
        if value ~= "" then
          texture = tonumber(value) or value
        end
        IconSettings:SetField(entry, "appearance", "texture", texture)
        RefreshAuraPreview()
      end,
    }
    args.resetIcon = {
      type = "execute",
      name = "Reset this icon to shared settings",
      confirm = true,
      confirmText = "Clear this icon's text, timer and appearance overrides for this specialization? Shared settings and group placement stay unchanged.",
      order = 80,
      func = function()
        IconSettings:ResetEntry(entry)
        RefreshAuraPreview()
      end,
    }
    return args
  end

  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "cooldown", "Cooldown text", 10)
  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "charge", "Charge text", 30)
  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "keybind", "Keybind text", 50)

  local resourceKey, _, countDefinition = ns.ResourceSettings:GetCooldownCountResourceKey(entry)
  if resourceKey then
    args.chargeDisplay = {
      type = "select",
      name = countDefinition.countDisplayName,
      desc = countDefinition.countDisplayDescription,
      order = 29,
      values = { ICONS = "Icons only", BAR = "Bar only", BOTH = "Both", NONE = "Nothing" },
      sorting = { "ICONS", "BAR", "BOTH", "NONE" },
      get = function()
        return ns.ResourceSettings:GetResourceDisplayMode(resourceKey)
      end,
      set = function(_, value)
        ns.ResourceSettings:SetResourceDisplayMode(resourceKey, value)
      end,
    }
  end

  local function Refresh()
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
  end

  args.swipeHeader = {
    type = "header",
    name = "Swipes and timers",
    order = 70,
  }

  args.swipeShow = {
    type = "select",
    name = "Cooldown swipe",
    order = 71,
    values = {
      [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
      SHOW = "Show",
      HIDE = "Hide",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, "swipe", "show"),
        "SHOW",
        "HIDE"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "swipe", "show", value, "SHOW")
      Refresh()
    end,
  }

  args.durationSwipe = {
    type = "select",
    name = "Duration swipe",
    desc = "Draw the swipe for active auras, totems and similar effects when the duration timer is enabled.",
    order = 71.1,
    values = { [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings", SHOW = "Show", HIDE = "Hide" },
    get = function()
      return _PCM_GetIconTriState(IconSettings:GetField(entry, "swipe", "showDuration"), "SHOW", "HIDE")
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "swipe", "showDuration", value, "SHOW")
      Refresh()
    end,
  }
  args.durationText = {
    type = "select",
    name = "Duration text",
    order = 71.2,
    values = { [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings", SHOW = "Show", HIDE = "Hide" },
    get = function()
      return _PCM_GetIconTriState(IconSettings:GetField(entry, "cooldown", "durationShow"), "SHOW", "HIDE")
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "cooldown", "durationShow", value, "SHOW")
      Refresh()
    end,
  }

  args.swipeSource = {
    type = "select",
    name = "Enable buff duration timer",
    desc = "Tracks how long the buff, totem or other effect remains active. Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings to follow its timer choice. Swipe and countdown controls apply to this timer.",
    order = 70.5,
    values = {
      [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
      AUTOMATIC = "Enabled",
      COOLDOWN = "Disabled",
    },
    get = function()
      return IconSettings:GetField(entry, "swipe", "source") or ICON_INHERIT
    end,
    set = function(_, value)
      IconSettings:SetField(
        entry,
        "swipe",
        "source",
        value == ICON_INHERIT and nil or value
      )
      Refresh()
    end,
  }

  args.swipeEdge = {
    type = "select",
    name = "All swipe edges",
    desc = "Overrides the " .. ICON_SETTING_SOURCES[viewerKey] .. " swipe edges for spell cooldowns, buff durations and the global cooldown. Recharge edge takes priority while charges recover.",
    order = 73,
    values = {
      [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
      SHOW = "Show",
      HIDE = "Hide",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, "swipe", "drawEdge"),
        "SHOW",
        "HIDE"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "swipe", "drawEdge", value, "SHOW")
      Refresh()
    end,
  }

  args.swipeReverse = {
    type = "select",
    name = "Swipe direction",
    desc = "The default is normal for cooldowns and reverse for durations. This override applies to both.",
    order = 74,
    values = {
      [ICON_INHERIT] = "Default direction",
      NORMAL = "Normal",
      REVERSE = "Reverse",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, "swipe", "reverse"),
        "REVERSE",
        "NORMAL"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "swipe", "reverse", value, "REVERSE")
      Refresh()
    end,
  }

  args.swipeColorOverride = {
    type = "toggle",
    name = "Override all swipe colors",
    desc = "Uses this icon color for spell cooldown, buff duration and global cooldown swipes instead of the " .. ICON_SETTING_SOURCES[viewerKey] .. " colors.",
    order = 75,
    get = function()
      return IconSettings:GetField(entry, "swipe", "color") ~= nil
    end,
    set = function(_, enabled)
      local color
      if enabled then
        local _, viewerSwipe = GetViewerSwipeDB(GetPCMRoot(), viewerKey)
        local r, g, b, a = _PCM_GetColorComponents(viewerSwipe.cooldownColor or viewerSwipe.swipeColor)
        color = { r, g, b, a }
      end
      IconSettings:SetField(entry, "swipe", "color", color)
      Refresh()
    end,
  }

  args.swipeColor = {
    type = "color",
    name = "Swipe color",
    order = 76,
    hasAlpha = true,
    disabled = function()
      return IconSettings:GetField(entry, "swipe", "color") == nil
    end,
    get = function()
      local _, viewerSwipe = GetViewerSwipeDB(GetPCMRoot(), viewerKey)
      return _PCM_GetColorComponents(
        IconSettings:GetField(entry, "swipe", "color") or viewerSwipe.swipeColor
      )
    end,
    set = function(_, r, g, b, a)
      IconSettings:SetField(entry, "swipe", "color", { r, g, b, a or 1 })
      Refresh()
    end,
  }

  args.alphaHeader = {
    type = "header",
    name = "State opacity",
    order = 80,
  }

  args.readyAlphaOverride = {
    type = "toggle",
    name = "Custom ready opacity",
    order = 81,
    get = function()
      return IconSettings:GetField(entry, "appearance", "readyAlpha") ~= nil
    end,
    set = function(_, enabled)
      IconSettings:SetField(entry, "appearance", "readyAlpha", enabled and 1 or nil)
      Refresh()
    end,
  }

  args.readyAlpha = {
    type = "range",
    name = "Ready opacity",
    order = 82,
    min = 0,
    max = 1,
    step = 0.05,
    isPercent = true,
    disabled = function()
      return IconSettings:GetField(entry, "appearance", "readyAlpha") == nil
    end,
    get = function()
      return IconSettings:GetField(entry, "appearance", "readyAlpha") or 1
    end,
    set = function(_, value)
      IconSettings:SetField(entry, "appearance", "readyAlpha", tonumber(value) or 1)
      Refresh()
    end,
  }

  args.cooldownAlphaOverride = {
    type = "toggle",
    name = "Custom cooldown opacity",
    order = 83,
    get = function()
      return IconSettings:GetField(entry, "appearance", "cooldownAlpha") ~= nil
    end,
    set = function(_, enabled)
      IconSettings:SetField(entry, "appearance", "cooldownAlpha", enabled and 1 or nil)
      Refresh()
    end,
  }

  args.cooldownAlpha = {
    type = "range",
    name = entry.hasCharges and "Recharging opacity" or "On cooldown opacity",
    desc = "Set this to 0% to hide the icon while it is cooling down or recharging.",
    order = 84,
    min = 0,
    max = 1,
    step = 0.05,
    isPercent = true,
    disabled = function()
      return IconSettings:GetField(entry, "appearance", "cooldownAlpha") == nil
    end,
    get = function()
      return IconSettings:GetField(entry, "appearance", "cooldownAlpha") or 1
    end,
    set = function(_, value)
      IconSettings:SetField(entry, "appearance", "cooldownAlpha", tonumber(value) or 1)
      Refresh()
    end,
  }

  args.swipeGCD = {
    type = "select",
    name = "GCD swipe",
    order = 85,
    values = {
      [ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
      SHOW = "Show",
      HIDE = "Hide",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, "swipe", "showGCD"),
        "SHOW",
        "HIDE"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "swipe", "showGCD", value, "SHOW")
      Refresh()
    end,
  }

  args.rechargeEdge = {
    type = "select",
    name = "Recharge edge",
    order = 86,
    hidden = function()
      return entry.hasCharges ~= true
    end,
    values = {
      [ICON_INHERIT] = "Use swipe setting",
      SHOW = "Show",
      HIDE = "Hide",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, "swipe", "rechargeEdge"),
        "SHOW",
        "HIDE"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "swipe", "rechargeEdge", value, "SHOW")
      Refresh()
    end,
  }

  args.rechargeCountdown = {
    type = "select",
    name = "Recharge countdown",
    order = 87,
    hidden = function()
      return entry.hasCharges ~= true
    end,
    values = {
      [ICON_INHERIT] = "Use cooldown text setting",
      SHOW = "Show",
      HIDE = "Hide",
    },
    get = function()
      return _PCM_GetIconTriState(
        IconSettings:GetField(entry, "cooldown", "rechargeShow"),
        "SHOW",
        "HIDE"
      )
    end,
    set = function(_, value)
      _PCM_SetIconTriState(entry, "cooldown", "rechargeShow", value, "SHOW")
      Refresh()
    end,
  }

  args.stateHeader = {
    type = "header",
    name = "State appearance",
    order = 90,
  }

  args.readySaturationOverride = {
    type = "toggle",
    name = entry.hasCharges and "Custom maximum-charges saturation" or "Custom ready saturation",
    order = 91,
    get = function()
      return IconSettings:GetField(entry, "appearance", "readySaturation") ~= nil
    end,
    set = function(_, enabled)
      IconSettings:SetField(entry, "appearance", "readySaturation", enabled and 1 or nil)
      Refresh()
    end,
  }

  args.readySaturation = {
    type = "range",
    name = entry.hasCharges and "Maximum charges saturation" or "Ready saturation",
    desc = "0% is grayscale; 100% keeps full color.",
    order = 92,
    min = 0,
    max = 1,
    step = 0.05,
    isPercent = true,
    disabled = function()
      return IconSettings:GetField(entry, "appearance", "readySaturation") == nil
    end,
    get = function()
      return IconSettings:GetField(entry, "appearance", "readySaturation") or 1
    end,
    set = function(_, value)
      IconSettings:SetField(entry, "appearance", "readySaturation", tonumber(value) or 1)
      Refresh()
    end,
  }

  args.cooldownSaturationOverride = {
    type = "toggle",
    name = entry.hasCharges and "Custom recharging saturation" or "Custom cooldown saturation",
    order = 93,
    get = function()
      return IconSettings:GetField(entry, "appearance", "cooldownSaturation") ~= nil
    end,
    set = function(_, enabled)
      IconSettings:SetField(entry, "appearance", "cooldownSaturation", enabled and 1 or nil)
      Refresh()
    end,
  }

  args.cooldownSaturation = {
    type = "range",
    name = entry.hasCharges and "Recharging saturation" or "On cooldown saturation",
    desc = "0% is grayscale; 100% keeps full color.",
    order = 94,
    min = 0,
    max = 1,
    step = 0.05,
    isPercent = true,
    disabled = function()
      return IconSettings:GetField(entry, "appearance", "cooldownSaturation") == nil
    end,
    get = function()
      return IconSettings:GetField(entry, "appearance", "cooldownSaturation") or 1
    end,
    set = function(_, value)
      IconSettings:SetField(entry, "appearance", "cooldownSaturation", tonumber(value) or 1)
      Refresh()
    end,
  }

  args.readyGlowStyle = {
    type = "select",
    name = entry.hasCharges and "Maximum charges glow" or "Ready glow",
    order = 95,
    values = Glow.GetStyleValues(true),
    get = function()
      return _PCM_GetIconGlowStyle(entry, "readyGlow")
    end,
    set = function(_, value)
      _PCM_SetIconGlowStyle(entry, "readyGlow", value)
      Refresh()
    end,
  }

  args.readyGlowColor = {
    type = "color",
    name = entry.hasCharges and "Maximum charges glow color" or "Ready glow color",
    order = 96,
    hasAlpha = true,
    disabled = function()
      return _PCM_IsIconGlowColorDisabled(entry, "readyGlow")
    end,
    get = function()
      return _PCM_GetColorComponents(
        IconSettings:GetField(entry, "appearance", "readyGlowColor") or { 1, 1, 1, 1 }
      )
    end,
    set = function(_, r, g, b, a)
      IconSettings:SetField(entry, "appearance", "readyGlowColor", { r, g, b, a or 1 })
      Refresh()
    end,
  }
  _PCM_AddIconGlowDesignOptions(args, entry, "readyGlow", 96.1, Refresh)

  args.cooldownGlowStyle = {
    type = "select",
    name = entry.hasCharges and "Recharging glow" or "Cooldown glow",
    order = 97,
    values = Glow.GetStyleValues(true),
    get = function()
      return _PCM_GetIconGlowStyle(entry, "cooldownGlow")
    end,
    set = function(_, value)
      _PCM_SetIconGlowStyle(entry, "cooldownGlow", value)
      Refresh()
    end,
  }

  args.cooldownGlowColor = {
    type = "color",
    name = entry.hasCharges and "Recharging glow color" or "Cooldown glow color",
    order = 98,
    hasAlpha = true,
    disabled = function()
      return _PCM_IsIconGlowColorDisabled(entry, "cooldownGlow")
    end,
    get = function()
      return _PCM_GetColorComponents(
        IconSettings:GetField(entry, "appearance", "cooldownGlowColor") or { 1, 1, 1, 1 }
      )
    end,
    set = function(_, r, g, b, a)
      IconSettings:SetField(entry, "appearance", "cooldownGlowColor", { r, g, b, a or 1 })
      Refresh()
    end,
  }
  _PCM_AddIconGlowDesignOptions(args, entry, "cooldownGlow", 98.01, Refresh)

  local function RefreshActiveAuraGlow()
    IconSettings:SetPreviewState(viewerKey, "AURA", 3)
    Refresh()
    ns.PCMPreview.Refresh()
  end

  args.auraGlowStyle = {
    type = "select",
    name = "Glow",
    desc = "Show a glow while the spell's aura is active, including buffs with no duration. Requires the duration timer to be enabled.",
    order = 98.1,
    hidden = entry.hasAura ~= true or entry.hideAura == true,
    values = Glow.GetStyleValues(true),
    get = function()
      return _PCM_GetIconGlowStyle(entry, "auraGlow")
    end,
    set = function(_, value)
      _PCM_SetIconGlowStyle(entry, "auraGlow", value)
      RefreshActiveAuraGlow()
    end,
  }

  args.auraGlowColor = {
    type = "color",
    name = "Glow color",
    order = 98.2,
    hasAlpha = true,
    hidden = entry.hasAura ~= true or entry.hideAura == true,
    disabled = function() return _PCM_IsIconGlowColorDisabled(entry, "auraGlow") end,
    get = function()
      return _PCM_GetColorComponents(
        IconSettings:GetField(entry, "appearance", "auraGlowColor") or { 1, 1, 1, 1 }
      )
    end,
    set = function(_, r, g, b, a)
      IconSettings:SetField(entry, "appearance", "auraGlowColor", { r, g, b, a or 1 })
      RefreshActiveAuraGlow()
    end,
  }
  _PCM_AddIconGlowDesignOptions(args, entry, "auraGlow", 98.21, RefreshActiveAuraGlow)
  _PCM_AddIconRefreshGlowOptions(args, viewerKey, entry, 98.4, RefreshActiveAuraGlow)

  args.customTexture = {
    type = "input",
    name = "Custom texture",
    desc = "Leave empty to use the spell icon. Enter a texture path or file ID.",
    order = 99,
    get = function()
      local value = IconSettings:GetField(entry, "appearance", "texture")
      return value == nil and "" or tostring(value)
    end,
    set = function(_, value)
      value = type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
      local texture
      if value ~= "" then
        texture = tonumber(value) or value
      end
      IconSettings:SetField(entry, "appearance", "texture", texture)
      Refresh()
    end,
  }

  args.resetIcon = {
    type = "execute",
    name = "Reset this icon to shared settings",
      confirm = true,
      confirmText = "Clear this icon's text, timer and appearance overrides for this specialization? Shared settings and group placement stay unchanged.",
    order = 110,
    func = function()
      IconSettings:ResetEntry(entry)
      Refresh()
    end,
  }

  return args
end

local function _PCM_BuildCooldownViewerTreeArgs(cm, viewerKey, viewerLabel, opts, extraGroups)
  opts = opts or {}
  local args = {}
  local baseArgs = _PCM_BuildCooldownViewerArgs(cm, viewerKey, opts)
  local order = 10

  local function CollectArgs(argKeys)
    local groupArgs = {}

    for _, argKey in ipairs(argKeys) do
      if baseArgs[argKey] then
        groupArgs[argKey] = baseArgs[argKey]
      end
    end

    return groupArgs
  end

  local function AddGroup(key, label, argKeys)
    local groupArgs = CollectArgs(argKeys)

    if next(groupArgs) ~= nil then
      args[key] = {
        type = "group",
        name = label,
        order = order,
        args = groupArgs,
      }
      order = order + 10
    end
  end

  AddGroup("general", "General", {
    "showTooltips",
  })

  AddGroup("layout", "Layout", {
    "widthMode",
    "iconSize",
    "fixedWidth",
    "iconSpacing",
    "iconsPerRow",
    "growUp",
    "borderThickness",
    "borderColor",
  })

  AddGroup("swipe", "Swipe", {
    "swipeGCD",
    "swipeCooldown",
    "swipeDuration",
    "forceCooldown",
    "cooldownTimerEnabled",
    "desaturateCooldown",
    "cooldownSwipeColor",
    "cooldownSwipeEdge",
    "cooldownSwipeEdgeColor",
    "durationSwipeColor",
    "durationSwipeEdge",
    "durationSwipeEdgeColor",
    "gcdSwipeColor",
    "gcdSwipeEdge",
    "gcdSwipeEdgeColor",
  })

  local textArgs = {
    cooldownFont = {
      type = "group",
      name = "Timer text",
      order = 10,
      inline = true,
      args = CollectArgs({
        "countCooldown",
        "countDuration",
        "showCountdown",
        "cooldownFontSize",
        "cooldownFont",
        "cooldownOutline",
        "cooldownAnchor",
        "cooldownOffsetX",
        "cooldownOffsetY",
        "cooldownColor",
      }),
    },
    keybindFont = {
      type = "group",
      name = "Keybind text",
      order = 20,
      inline = true,
      args = CollectArgs({
        "keybindToggle",
        "keybindFontSize",
        "keybindFont",
        "keybindOutline",
        "keybindAnchor",
        "keybindOffsetX",
        "keybindOffsetY",
        "keybindColor",
      }),
    },
    chargeFont = {
      type = "group",
      name = "Charge text",
      order = 30,
      inline = true,
      args = CollectArgs({
        "countCharge",
        "countBuff",
        "chargeFontSize",
        "chargeFont",
        "chargeOutline",
        "chargeAnchor",
        "chargeOffsetX",
        "chargeOffsetY",
        "chargeColor",
      }),
    },
  }

  args.textsFonts = {
    type = "group",
    name = "Text",
    order = order,
    args = textArgs,
  }
  order = order + 10

  if type(extraGroups) == "table" then
    for _, extra in ipairs(extraGroups) do
      if type(extra) == "table" and extra.key and extra.name and type(extra.args) == "table" and next(extra.args) ~= nil then
        args[extra.key] = {
          type = "group",
          name = extra.name,
          order = order,
          args = extra.args,
        }
        order = order + 10
      end
    end
  end

  return args
end

local function _PCM_BuildEssentialTabArgs()
  local cm = GetPCMRoot()

  if not cm then
    return {
      __missing = {
        type = "description",
        name = "Cooldown Manager settings are unavailable.",
        order = 1,
      },
    }
  end

  local viewerKey = "EssentialCooldownViewer"
  local args = _PCM_BuildCooldownViewerTreeArgs(cm, viewerKey, "Essential", {
    effectsKey = "essential",
    fontLabelPrefix = "Essential",
    splitFonts = true,
    showIconBorder = true,
  }, {
    {
      key = "glow",
      name = "Glow",
      args = _PCM_BuildEssentialGlowArgs(cm),
    },
  })

  return args
end

local function _PCM_BuildBuffBarsTabArgs()
  local args = {}
  local viewerKey = "BuffBarCooldownViewer"

  args.showName = {
    type = "toggle",
    name = "Show spell name",
    desc = "Show spell names inside horizontal buff bars.",
    order = 7,
    get = function()
      return ns.PCM_DBExports.GetStyleDB().buffBar.showName == true
    end,
    set = function(_, enabled)
      ns.PCM_DBExports.GetStyleDB().buffBar.showName = enabled == true
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.help = {
    type = "description",
    name = "Buff bar (tracked buffs)",
    order = 1,

  }

  args.showTooltips = {
    type = "toggle",
    name = "Show tooltips",
    desc = "Show tooltips when hovering tracked buff bars.",
    order = 8,
    get = function()
      return Cooldowns:GetViewerTooltipsEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerTooltipsEnabled(viewerKey, enabled == true)
    end,
  }

  args.hideWhenInactive = {
    type = "toggle",
    name = "Hide when inactive",
    desc = "Only show tracked buff bars while their aura is active.",
    order = 9,
    get = function()
      return Cooldowns:GetViewerHideWhenInactive(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerHideWhenInactive(viewerKey, enabled == true)
    end,
  }

  args.orientation = {
    type = "select",
    name = "Orientation",
    order = 9,
    values = {
      HORIZONTAL = "Horizontal",
      VERTICAL = "Vertical",
    },
    sorting = { "HORIZONTAL", "VERTICAL" },
    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      return bb and bb.orientation == "VERTICAL" and "VERTICAL" or "HORIZONTAL"
    end,
    set = function(_, value)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      style.buffBar.orientation = value == "VERTICAL" and "VERTICAL" or "HORIZONTAL"
      ns.PCM_DBExports.GetStyleDB()
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.iconPlacement = {
    type = "select",
    name = "Icon",
    order = 10,
    values = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if bb and bb.orientation == "VERTICAL" then
        return {
          TOP = "Show on top",
          BOTTOM = "Show on bottom",
          HIDE = "Hide",
        }
      end
      return {
        LEFT = "Show on left",
        RIGHT = "Show on right",
        HIDE = "Hide",
      }
    end,
    sorting = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if bb and bb.orientation == "VERTICAL" then
        return { "TOP", "BOTTOM", "HIDE" }
      end
      return { "LEFT", "RIGHT", "HIDE" }
    end,
    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if not bb then
        return "LEFT"
      end
      return bb.iconPlacement
    end,
    set = function(_, value)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      if bb.orientation == "VERTICAL" then
        bb.iconPlacement = value == "BOTTOM" and "BOTTOM" or value == "HIDE" and "HIDE" or "TOP"
      else
        bb.iconPlacement = value == "RIGHT" and "RIGHT" or value == "HIDE" and "HIDE" or "LEFT"
      end
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.drainDirection = {
    type = "select",
    name = "Drain direction",
    order = 10,
    values = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if bb and bb.orientation == "VERTICAL" then
        return {
          BOTTOM_TO_TOP = "Bottom to top",
          TOP_TO_BOTTOM = "Top to bottom",
        }
      end
      return {
        RIGHT_TO_LEFT = "Right to left",
        LEFT_TO_RIGHT = "Left to right",
      }
    end,
    sorting = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if bb and bb.orientation == "VERTICAL" then
        return { "BOTTOM_TO_TOP", "TOP_TO_BOTTOM" }
      end
      return { "RIGHT_TO_LEFT", "LEFT_TO_RIGHT" }
    end,
    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if not bb then
        return "RIGHT_TO_LEFT"
      end
      return bb.drainDirection
    end,
    set = function(_, value)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      if bb.orientation == "VERTICAL" then
        bb.drainDirection = value == "TOP_TO_BOTTOM" and "TOP_TO_BOTTOM" or "BOTTOM_TO_TOP"
      else
        bb.drainDirection = value == "LEFT_TO_RIGHT" and "LEFT_TO_RIGHT" or "RIGHT_TO_LEFT"
      end
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.layoutMode = {
    type = "select",
    name = "Bar layout",
    desc = "Keep tracked bars in their assigned slots, or pack active bars together.",
    order = 10.5,
    values = { FIXED = "Fixed positions", GROW = "Grow active bars" },
    sorting = { "FIXED", "GROW" },
    get = function()
      return ns.PCM_DBExports.GetStyleDB().buffBar.layoutMode
    end,
    set = function(_, value)
      ns.PCM_DBExports.GetStyleDB().buffBar.layoutMode = value
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.growthDirection = {
    type = "select",
    name = "Grow from",
    desc = "Choose which edge stays in place as additional bars appear.",
    hidden = function()
      return ns.PCM_DBExports.GetStyleDB().buffBar.layoutMode ~= "GROW"
    end,
    order = 11,
    values = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if bb and bb.orientation == "VERTICAL" then
        return {
          RIGHT = "Left",
          LEFT = "Right",
        }
      end
      return {
        DOWN = "Top",
        UP = "Bottom",
      }
    end,
    sorting = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if bb and bb.orientation == "VERTICAL" then
        return { "RIGHT", "LEFT" }
      end
      return { "DOWN", "UP" }
    end,
    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      if not bb then
        return "DOWN"
      end
      return bb.growthDirection
    end,
    set = function(_, value)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      if bb.orientation == "VERTICAL" then
        bb.growthDirection = value == "LEFT" and "LEFT" or "RIGHT"
      else
        bb.growthDirection = value == "UP" and "UP" or "DOWN"
      end
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.height = {
    type = "range",
    name = "Bar thickness",
    order = 13,
    min = 8,
    max = 40,
    step = 1,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      local h = bb and bb.height or 12
      h = tonumber(h) or 12
      if h < 8 then h = 8 end
      if h > 40 then h = 40 end
      return h
    end,
    set = function(_, v)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      bb.height = tonumber(v) or 12
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.width = {
    type = "range",
    name = "Bar length",
    order = 12,
    min = 120,
    max = 400,
    step = 4,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      local w = bb and bb.width or 200
      w = tonumber(w) or 200
      if w < 120 then w = 120 end
      if w > 400 then w = 400 end
      return w
    end,
    set = function(_, v)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      bb.width = tonumber(v) or 200
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.borderThickness = {
    type = "range",
    name = "Border size",
    order = 13,
    min = 0,
    max = 6,
    step = 1,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      local t = bb and bb.borderThickness
      if t == nil then t = 2 end
      t = tonumber(t) or 2
      if t < 0 then t = 0 end
      if t > 6 then t = 6 end
      return t
    end,
    set = function(_, v)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      v = tonumber(v) or 2
      if v < 0 then v = 0 end
      if v > 6 then v = 6 end
      bb.borderThickness = v
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.borderColor = {
    type = "color",
    name = "Border color",
    order = 14,
    hasAlpha = true,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      local c = (bb and bb.borderColor) or { 1, 1, 1, 1 }
      local r = c.r or c[1] or 1
      local g = c.g or c[2] or 1
      local b = c.b or c[3] or 1
      local a = c.a or c[4] or 1
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      bb.borderColor = { r = r, g = g, b = b, a = a }
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.rowSpacing = {
    type = "range",
    name = "Bar spacing",
    order = 14,
    min = 0,
    max = 40,
    step = 1,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      local s = bb and bb.rowSpacing
      if s == nil then s = 4 end
      s = tonumber(s) or 4
      if s < 0 then s = 0 end
      if s > 40 then s = 40 end
      return s
    end,
    set = function(_, v)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      v = tonumber(v) or 4
      if v < 0 then v = 0 end
      if v > 40 then v = 40 end
      bb.rowSpacing = v
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.texture = {
    type = "select",
    name = "Bar texture",
    order = 16,

    values = function()
      return OptionsUtil.BuildStatusbarValues(false)
    end,
    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local bb = style and style.buffBar or nil
      return (bb and bb.texture) or "Pleebar"
    end,
    set = function(_, key)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      local bb = style.buffBar
      if key and OptionsUtil.BuildStatusbarValues(false)[key] then
        bb.texture = key
        ns.Modules.PCM_BuffBars:RefreshSettings()
      end
    end,
  }

  args.useClassColor = {
    type = "toggle",
    name = "Use class color",
    order = 17,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      return style and style.buffBarUseClassColor ~= false or false
    end,
    set = function(_, v)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      style.buffBarUseClassColor = v and true or false
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.buffBarColor = {
    type = "color",
    name = "Bar color",
    order = 18,
    hasAlpha = true,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local c = (style and style.buffBarColor) or { 1, 0.6, 0, 1 }
      local r = c.r or c[1] or 1
      local g = c.g or c[2] or 0.6
      local b = c.b or c[3] or 0
      local a = c.a or c[4] or 1
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      style.buffBarColor = { r = r, g = g, b = b, a = a }
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.buffBarBgColor = {
    type = "color",
    name = "Background color",
    order = 19,
    hasAlpha = true,

    get = function()
      local cm, style = _PCM_GetMainBuffBarsRoot()
      local c = (style and style.buffBarBgColor) or { 0, 0, 0, 0.5 }
      local r = c.r or c[1] or 0
      local g = c.g or c[2] or 0
      local b = c.b or c[3] or 0
      local a = c.a or c[4] or 0.5
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local cm, style = _PCM_GetMainBuffBarsRoot()
      if not style then return end
      style.buffBarBgColor = { r = r, g = g, b = b, a = a }
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  return {
    general = {
      type = "group",
      name = "General",
      order = 10,
      inline = true,
      args = {
        showTooltips = args.showTooltips,
        hideWhenInactive = args.hideWhenInactive,
        showName = args.showName,
        iconPlacement = args.iconPlacement,
        useClassColor = args.useClassColor,
      },
    },
    layout = {
      type = "group",
      name = "Layout",
      order = 20,
      inline = true,
      args = {
        orientation = args.orientation,
        drainDirection = args.drainDirection,
        layoutMode = args.layoutMode,
        growthDirection = args.growthDirection,
        width = args.width,
        height = args.height,
        rowSpacing = args.rowSpacing,
      },
    },
    appearance = {
      type = "group",
      name = "Appearance",
      order = 30,
      inline = true,
      args = {
        texture = args.texture,
        buffBarColor = args.buffBarColor,
        buffBarBgColor = args.buffBarBgColor,
        borderThickness = args.borderThickness,
        borderColor = args.borderColor,
      },
    },
  }
end

local function _PCM_GetNextCustomBarID(root)
  local nextId = 1
  for id in pairs(root) do
    if type(id) == "number" and id >= nextId then
      nextId = id + 1
    end
  end
  return nextId
end

local function _PCM_MakeUniqueCustomBarLabel(root, base)
  local used = {}
  for id, entry in pairs(root) do
    if type(id) == "number" and type(entry) == "table" then
      local label = entry.label
      if type(label) == "string" and label ~= "" then
        used[label] = true
      end
    end
  end

  if not used[base] then
    return base
  end

  local suffix = 2
  while used[base .. " " .. suffix] do
    suffix = suffix + 1
  end
  return base .. " " .. suffix
end

local function _PCM_GetPlayerClassColor()
  local cr, cg, cb = 1, 1, 1
  local class = select(2, UnitClass("player"))
  local color = C_ClassColor.GetClassColor(class)
  if color then
    cr = tonumber(color.r) or cr
    cg = tonumber(color.g) or cg
    cb = tonumber(color.b) or cb
  end
  return cr, cg, cb
end

local function _PCM_CreateNewSpellBar(draft)
  local CM = Cooldowns
  local root = CM:GetSpellBarsDB()
  local nextId = _PCM_GetNextCustomBarID(root)
  local cr, cg, cb = _PCM_GetPlayerClassColor()
  draft = draft or {}

  local cfg = CM.NormalizeSpellBarEntry({
    id = nextId,
    label = _PCM_MakeUniqueCustomBarLabel(
      root,
      (draft.presentation == "BUTTON" and "Cooldown Button " or "Cooldown Bar ") .. nextId
    ),
    enabled = true,
    presentation = draft.presentation == "BUTTON" and "BUTTON" or "BAR",
    icon = draft.presentation == "BUTTON" and draft.icon or nil,
    specAssignments = {
      [CM:GetCurrentSpecializationID()] = { enabled = true },
    },
    mode = "cooldown",
    direction = "fill",
    width = tonumber(draft.width) or 250,
    height = tonumber(draft.height) or 25,
    texture = "Pleebar",
    showIcon = draft.showBarIcon ~= false,
    useClassColor = true,
    barColor = { cr, cg, cb, 1 },
    fontSize = 14,
  }, nextId)

  root[nextId] = cfg

  CM:Enable()
  CM:SpellBars_Rebuild()

  return nextId, cfg
end

local function _PCM_CreateNewChargeCooldownBar(draft)
  local CM = Cooldowns
  local root = CM:GetCooldownStackBarsDB()
  local nextId = _PCM_GetNextCustomBarID(root)
  local cr, cg, cb = _PCM_GetPlayerClassColor()
  draft = draft or {}

  local cfg = CM.NormalizeCooldownStackBarEntry({
    id = nextId,
    label = _PCM_MakeUniqueCustomBarLabel(
      root,
      (draft.presentation == "BUTTON" and "Charge Button " or "Charge Bar ") .. nextId
    ),
    enabled = true,
    presentation = draft.presentation == "BUTTON" and "BUTTON" or "BAR",
    icon = draft.presentation == "BUTTON" and draft.icon or nil,
    specAssignments = {
      [CM:GetCurrentSpecializationID()] = { enabled = true },
    },
    width = tonumber(draft.width) or 250,
    height = tonumber(draft.height) or 25,
    texture = "Pleebar",
    showIcon = draft.showBarIcon ~= false,
    useClassColor = true,
    barColor = { cr, cg, cb, 1 },
    font = "PleebUI",
    showSlotBorder = true,
    slotBorderThickness = 2,
    slotBorderColor = { 0.20, 0.20, 0.24, 1.00 },
  }, nextId)

  root[nextId] = cfg

  CM:Enable()
  CM:CooldownStackBars_Rebuild()

  return nextId, cfg
end

local function _PCM_GetCustomBarsRootLists()
  local API = ns.Modules.PCM_BB
  return Cooldowns, API, Cooldowns:GetSpellBarsDB(), Cooldowns:GetCooldownStackBarsDB(), API.GetStackBarsDB()
end

local function _PCM_GetCustomBarNodeLabel(kind, id, cfg)
  local label = Cooldowns:GetCustomBarDisplayName(cfg)
  local previewKind
  if cfg and cfg.presentation == "BUTTON" then
    previewKind = "ICON"
  elseif kind == "chargeSpell" then
    previewKind = "CHARGE"
  elseif cfg and cfg.kind == "stack" then
    previewKind = "STACK"
  else
    previewKind = "DURATION"
  end

  Cooldowns:NormalizeSpecAssignments(cfg)

  local assignment = Cooldowns:GetCurrentSpecAssignment(cfg)
  if not (assignment and assignment.spellID) then
    local assignments = cfg.specAssignments

    for specIndex = 1, GetNumSpecializations() do
      local specID = GetSpecializationInfo(specIndex)
      local candidate = assignments[specID]
      if candidate and candidate.spellID then
        assignment = candidate
        break
      end
    end
  end

  local spellID = assignment and tonumber(assignment.spellID) or nil
  local icon = spellID and (C_Spell.GetSpellTexture(spellID) or assignment.spellIcon) or nil
  icon = icon or 134400
  if assignment and spellID then
    assignment.spellIcon = icon
  end

  return string.format(
    "|T%s:16:16:0:0|t |c00000000PUI_PCM_TRACKER:%s|r %s",
    tostring(icon),
    previewKind,
    tostring(label)
  )
end

local _PCM_RefreshCustomBarsOptionsTree
local _PCM_BuildCustomBarsTreeNodes

local function _PCM_GetCustomBarsTargetPath(targetKey)
  if type(targetKey) == "string" and targetKey ~= "" then
    local nodes = _PCM_BuildCustomBarsTreeNodes(false)
    if type(nodes) == "table" then
      if type(nodes[targetKey]) == "table" then
        return { "CooldownManager", "customTrackers", targetKey }
      end

      local unavailable = nodes.__disabledNotLoaded
      local unavailableArgs = unavailable and unavailable.args
      if type(unavailableArgs) == "table" and type(unavailableArgs[targetKey]) == "table" then
        return { "CooldownManager", "customTrackers", "__disabledNotLoaded", targetKey }
      end
    end
  end

  return { "CooldownManager", "customTrackers" }
end

local _PCMValueCache = {}

local function _PCM_RefreshCustomTrackerOptions(targetKey)
  wipe(_PCMValueCache)

  local targetPath = _PCM_GetCustomBarsTargetPath(targetKey)
  local activePath = ns._PUIActiveOptionsPath
  if targetKey and targetPath[#targetPath] == targetKey
    and activePath and activePath[1] == "CooldownManager" and activePath[2] == "customTrackers"
  then
    local trackerIndex = activePath[3] == "__disabledNotLoaded" and 4 or 3
    if activePath[trackerIndex] == targetKey then
      for index = trackerIndex + 1, #activePath do
        targetPath[#targetPath + 1] = activePath[index]
      end
    end
  end
  Addon:NotifyOptionsTreeChanged("CooldownManager", targetPath)
end

local function _PCM_GetSpellBarById(id)
  local CM = Cooldowns
  local root = CM:GetSpellBarsDB()

  local cfg = root[id]
  if cfg == nil and tonumber(id) ~= nil then
    id = tonumber(id)
    cfg = root[id]
  end

  if cfg then
    cfg = CM.NormalizeSpellBarEntry(cfg, id)
    root[id] = cfg
  end

  return CM, root, cfg
end

local function _PCM_GetSpecializations()
  local specs = {}

  for specIndex = 1, GetNumSpecializations() do
    local specID, name, _, icon = GetSpecializationInfo(specIndex)
    specs[#specs + 1] = {
      index = specIndex,
      id = specID,
      name = name,
      icon = icon,
    }
  end

  return specs
end

local function _PCM_GetSpecAssignment(cfg, specID)
  local assignments = cfg and cfg.specAssignments
  return type(assignments) == "table" and assignments[specID] or nil
end

local function _PCM_SaveTrackedSpellIdentity(cfg, specID, spellID)
  Cooldowns:NormalizeSpecAssignments(cfg)

  local assignments = cfg.specAssignments
  local assignment = assignments[specID]

  if not assignment then
    assignment = { enabled = true }
    assignments[specID] = assignment
  end

  spellID = tonumber(spellID)
  if not spellID or spellID <= 0 then
    assignment.spellID = nil
    assignment.spellName = nil
    assignment.spellIcon = nil
  else
    assignment.spellID = spellID
    assignment.spellName = C_Spell.GetSpellName(spellID)
    assignment.spellIcon = C_Spell.GetSpellTexture(spellID)
  end

  Cooldowns:NormalizeSpecAssignments(cfg)
end

function ns.PCM_ApplyInstallerDraft(cfg, draft)
  local icon = draft.icon
  icon.readyAlpha = draft.showReady and draft.readyAlpha or 0
  icon.onCooldownAlpha = draft.showCooldown and draft.cooldownAlpha or 0
  icon.desaturateReady = draft.desaturateReady == true
  icon.desaturateCooldown = draft.desaturateCooldown == true
  icon.readyGlowStyle = draft.readyGlowStyle
  icon.cooldownGlowStyle = draft.cooldownGlowStyle
  icon.activeAuraEnabled = (draft.kind == "cooldown" or draft.kind == "charge")
    and draft.showActive == true
  icon.activeAuraAlpha = draft.activeAlpha
  icon.activeAuraDesaturate = draft.desaturateActive == true
  icon.activeAuraGlowStyle = draft.customGlowEnabled == true
    and draft.activeGlowStyle or "NONE"
  icon.combatOnly = draft.combatOnly == true
  icon.visibility = (draft.kind == "duration" or draft.kind == "stack")
    and draft.showOnlyWhenActive == true and "ACTIVE" or "ALWAYS"
  icon.showCount = (draft.kind == "charge" or draft.kind == "stack")
    and icon.showCount ~= false
  icon.showStackStrip = draft.kind == "stack" and draft.addColorShift == true

  cfg.presentation = draft.presentation == "BUTTON" and "BUTTON" or "BAR"
  cfg.hideOutOfCombat = draft.combatOnly == true
  cfg.outOfCombatAlpha = 0
  cfg.showOnlyWhenActive = draft.showOnlyWhenActive == true
  cfg.readyAlpha = draft.showReady and draft.readyAlpha or 0
  cfg.onCooldownAlpha = draft.showCooldown and draft.cooldownAlpha or 0
  cfg.activeAlpha = draft.showActive and draft.activeAlpha or 0
  cfg.desaturateReady = draft.desaturateReady == true
  cfg.desaturateCooldown = draft.desaturateCooldown == true
  cfg.desaturateActive = draft.desaturateActive == true
  cfg.activeAuraEnabled = draft.showActive == true
  cfg.readyGlowStyle = draft.readyGlowStyle
  cfg.cooldownGlowStyle = draft.cooldownGlowStyle
  cfg.activeGlowStyle = draft.customGlowEnabled == true
    and draft.activeGlowStyle or "NONE"
  cfg.activeGlowColor = draft.icon.activeAuraGlowColor
  cfg.buffGlowColor = draft.icon.activeAuraGlowColor
  cfg.buffGlowEnabled = draft.customGlowEnabled == true
    and draft.showActive == true
    and draft.activeGlowStyle ~= nil and draft.activeGlowStyle ~= "NONE"
  cfg.buffGlowThickness = tonumber(draft.customGlowThickness) or cfg.buffGlowThickness
  cfg.buffGlowHideViewerIcon = draft.activeAuraHideViewerIcon == true

  if draft.kind == "cooldown" or draft.kind == "charge" then
    cfg.buffGlowSource = draft.activeAuraSource == "CUSTOM" and "CUSTOM" or "CDM"
    cfg.buffGlowSpellID = tonumber(draft.activeAuraSpellID)
  else
    cfg.buffGlowSource = "CDM"
    cfg.buffGlowSpellID = tonumber(draft.spellID)
  end

  if draft.kind == "duration" or draft.kind == "stack" then
    cfg.auraTrackMode = draft.auraTrackMode or "automatic"
    if draft.kind == "duration" then
      cfg.durationSource = draft.durationSource or "automatic"
    end
    cfg.hideViewerIcon = draft.kind == "stack" and draft.hideViewerIcon == true
    cfg.maxStacks = draft.kind == "stack" and (tonumber(draft.maximum) or 3) or 1
    if draft.kind == "stack" and draft.addColorShift == true then
      AuraWidget.AddStackColorThreshold(cfg, cfg.maxStacks)
    end
  end

  if cfg.presentation == "BUTTON" then
    cfg.icon = draft.icon
  else
    cfg.icon = nil
    cfg.width = tonumber(draft.width) or cfg.width
    cfg.height = tonumber(draft.height) or cfg.height
    cfg.orientation = draft.orientation == "vertical" and "vertical" or "horizontal"
    cfg.fillDirection = draft.fillDirection
    cfg.showText = draft.showText ~= false

    if draft.kind == "cooldown" then
      cfg.direction = draft.barMode == "drain" and "drain" or "fill"
      cfg.texture = draft.texture
      cfg.showIcon = draft.showBarIcon ~= false
    elseif draft.kind == "charge" then
      cfg.durationBarFillMode = draft.barMode == "drain" and "drain" or "fill"
      cfg.texture = draft.texture
      cfg.showIcon = draft.showBarIcon ~= false
    elseif draft.kind == "duration" then
      cfg.durationBarFillMode = draft.barMode == "drain" and "drain" or "fill"
      cfg.durationTexture = draft.texture
      cfg.durationHideIconFrame = draft.showBarIcon ~= true
    else
      cfg.durationBarFillMode = draft.barMode == "drain" and "drain" or "fill"
      cfg.stackTexture = draft.texture
      cfg.showSpellIconNextToBar = draft.showBarIcon ~= false
    end
  end

  local spellID = tonumber(draft.spellID)
  if spellID and spellID > 0 then
    _PCM_SaveTrackedSpellIdentity(cfg, Cooldowns:GetCurrentSpecializationID(), spellID)
  end
end

function ns.PCM_CreateCustomTrackerFromDraft(draft)
  local kind = draft and draft.kind
  if kind == "cooldown" then
    local id, cfg = _PCM_CreateNewSpellBar(draft)
    ns.PCM_ApplyInstallerDraft(cfg, draft)
    Cooldowns.NormalizeSpellBarEntry(cfg, id)
    Cooldowns:SpellBars_Rebuild()
    local key = "spell:" .. tostring(id)
    _PCM_RefreshCustomTrackerOptions(key)
    return key
  end

  if kind == "charge" then
    local id, cfg = _PCM_CreateNewChargeCooldownBar(draft)
    ns.PCM_ApplyInstallerDraft(cfg, draft)
    Cooldowns.NormalizeCooldownStackBarEntry(cfg, id)
    Cooldowns:CooldownStackBars_Rebuild()
    local key = "chargeSpell:" .. tostring(id)
    _PCM_RefreshCustomTrackerOptions(key)
    return key
  end

  local API = ns.Modules.PCM_BB
  local id, cfg
  if kind == "duration" then
    id, cfg = API.CreateNewDurationBar()
  elseif kind == "stack" then
    id, cfg = API.CreateNewStackBar()
  end
  if not id or not cfg then
    return nil
  end

  ns.PCM_ApplyInstallerDraft(cfg, draft)
  cfg.kind = kind
  local root = API.GetStackBarsDB()
  cfg.label = _PCM_MakeUniqueCustomBarLabel(
    root,
    (kind == "duration" and "Duration " or "Stack ")
      .. (draft.presentation == "BUTTON" and "Button " or "Bar ")
      .. tostring(id)
  )
  API.EnsureStackBarDefaults(cfg, id)
  API.RebuildCustomBars()
  local key = "bb:" .. tostring(id)
  _PCM_RefreshCustomTrackerOptions(key)
  return key
end

local function _PCM_BuildTrackedSpellDropdown(list, sorting, assignment, editable)
  local out = { ["none"] = "-- Select --" }
  local outSorting = { "none" }

  if editable then
    for key, value in pairs(list or {}) do
      if key ~= "none" then
        out[key] = value
      end
    end

    for index = 1, #(sorting or {}) do
      local key = sorting[index]
      if key ~= "none" and out[key] then
        outSorting[#outSorting + 1] = key
      end
    end
  end

  local spellID = assignment and tonumber(assignment.spellID) or nil
  if not spellID or spellID <= 0 then
    return out, outSorting
  end

  local key = tostring(spellID)
  if out[key] then
    return out, outSorting
  end

  local resolvedName = C_Spell.GetSpellName(spellID)
  local resolvedIcon = C_Spell.GetSpellTexture(spellID)
  local name = resolvedName or assignment.spellName or ("Spell " .. key)
  local icon = resolvedIcon or assignment.spellIcon

  if resolvedName then
    assignment.spellName = resolvedName
  end
  if resolvedIcon then
    assignment.spellIcon = resolvedIcon
  end

  local label = name .. " (" .. key .. ")"
  if icon then
    label = string.format("|T%s:16:16:0:0|t %s", tostring(icon), label)
  end

  out[key] = "|cff808080" .. label .. "|r"
  outSorting[#outSorting + 1] = key
  return out, outSorting
end

local function _PCM_IsSpecializationEnabled(cfg, specID)
  local assignment = _PCM_GetSpecAssignment(cfg, specID)
  return assignment and assignment.enabled ~= false or false
end

local function _PCM_SetSpecializationEnabled(cfg, specID, enabled)
  Cooldowns:NormalizeSpecAssignments(cfg)

  local assignments = cfg.specAssignments
  local assignment = assignments[specID]
  local currentlyEnabled = assignment and assignment.enabled ~= false or false

  if enabled ~= true and currentlyEnabled then
    local enabledCount = 0
    for _, spec in ipairs(_PCM_GetSpecializations()) do
      local other = assignments[spec.id]
      if other and other.enabled ~= false then
        enabledCount = enabledCount + 1
      end
    end

    if enabledCount <= 1 then
      return false
    end
  end

  if not assignment then
    assignment = {}
    assignments[specID] = assignment
  end

  assignment.enabled = enabled == true
  Cooldowns:NormalizeSpecAssignments(cfg)
  return true
end

local function _PCM_BuildSpecializationSpellGroup(GetCfg, GetSpellList, OnChanged, order)
  local specs = _PCM_GetSpecializations()
  local rows = {
    help = {
      type = "description",
      name = "Choose which specializations use this bar, then select a spell for each.",
      order = 1,
    },
    enabled = {
      type = "group",
      name = "Specializations",
      inline = true,
      order = 10,
      args = {},
    },
    spells = {
      type = "group",
      name = "Spell assignments",
      inline = true,
      order = 20,
      args = {},
    },
  }

  local function BuildEnabledOption(spec)
    local specID = spec.id
    local specName = spec.name
    local specIcon = spec.icon
    local optionName = specName

    if specIcon then
      optionName = string.format("|T%s:16:16:0:0|t %s", tostring(specIcon), specName)
    end

    if Cooldowns:GetCurrentSpecializationID() == specID then
      optionName = optionName .. " |cffffff00(Current)|r"
    end

    return {
      type = "toggle",
      name = optionName,
      order = spec.index,
      get = function()
        local _, _, cfg = GetCfg()
        return cfg and _PCM_IsSpecializationEnabled(cfg, specID) or false
      end,
      set = function(_, value)
        local _, _, cfg = GetCfg()
        if not cfg then return end

        if _PCM_SetSpecializationEnabled(cfg, specID, value) then
          OnChanged()
        end
      end,
    }
  end

  local function BuildSpellOption(spec)
    local specID = spec.id
    local specName = spec.name

    local function GetDropdownData()
      local _, _, cfg = GetCfg()
      local assignment = cfg and _PCM_GetSpecAssignment(cfg, specID) or nil
      local editable = cfg and _PCM_IsSpecializationEnabled(cfg, specID)
      local list, sorting

      if editable then
        list, sorting = GetSpellList(cfg)
      end

      return _PCM_BuildTrackedSpellDropdown(list, sorting, assignment, editable)
    end

    return {
      type = "select",
      name = "Tracked spell",
      order = spec.index,
      disabled = function()
        local _, _, cfg = GetCfg()
        return not (cfg and _PCM_IsSpecializationEnabled(cfg, specID))
      end,
      desc = function()
        local _, _, cfg = GetCfg()
        if not (cfg and _PCM_IsSpecializationEnabled(cfg, specID)) then
          return "Enable " .. specName .. " to use this specialization."
        end

        return "You can select any available Cooldown Manager spell, even if it is not currently shown there. Shown spells are listed first; spells not currently shown are grey."
      end,
      values = function()
        local values = GetDropdownData()
        return values
      end,
      sorting = function()
        local _, sorting = GetDropdownData()
        return sorting
      end,
      get = function()
        local _, _, cfg = GetCfg()
        local assignment = cfg and _PCM_GetSpecAssignment(cfg, specID) or nil
        return assignment and assignment.spellID and tostring(assignment.spellID) or "none"
      end,
      set = function(_, key)
        local _, _, cfg = GetCfg()
        if not cfg then return end

        local spellID = nil
        key = tostring(key or "none")
        if key ~= "none" then
          spellID = tonumber(key)
        end

        _PCM_SaveTrackedSpellIdentity(cfg, specID, spellID)
        OnChanged()
      end,
    }
  end

  for _, spec in ipairs(specs) do
    rows.enabled.args["spec_" .. tostring(spec.id)] = BuildEnabledOption(spec)
    rows.spells.args["spec_" .. tostring(spec.id)] = BuildSpellOption(spec)
  end

  return {
    type = "group",
    name = "Spell picker",
    order = order,
    inline = true,
    args = rows,
  }
end

local function _PCM_GetCustomBarSpellList(kind)
  local cache = _PCMValueCache
  cache.customBarSpellLists = cache.customBarSpellLists or {}

  local cached = cache.customBarSpellLists[kind]
  if cached then
    return cached.values, cached.sorting
  end

  local values, sorting = Cooldowns:GetCustomBarSpellDropdown(kind)
  cached = {
    values = values,
    sorting = sorting,
  }
  cache.customBarSpellLists[kind] = cached
  return values, sorting
end

local _PCM_BuildCustomBarBuffGlowGroup

local function _PCM_BuildCustomIconGroup(GetCfg, RebuildRuntime, kind, order)
  local auraKind = kind == "stack" or kind == "duration"
  local chargeKind = kind == "charge"
  local stackKind = kind == "stack"
  local textAnchors = {
    CENTER = "Center",
    TOP = "Top",
    BOTTOM = "Bottom",
    LEFT = "Left",
    RIGHT = "Right",
    TOPLEFT = "Top left",
    TOPRIGHT = "Top right",
    BOTTOMLEFT = "Bottom left",
    BOTTOMRIGHT = "Bottom right",
  }
  local function GetIcon()
    local _, _, cfg = GetCfg()
    return cfg, cfg and cfg.icon
  end

  local function SetIconValue(key, value)
    local cfg, icon = GetIcon()
    if not cfg or not icon then
      return
    end
    icon[key] = value
    RebuildRuntime()
  end

  local function HiddenWhenIconOff()
    local cfg = select(1, GetIcon())
    return not (cfg and cfg.presentation == "BUTTON")
  end

  local function GetStateGlowStyle(field)
    local _, icon = GetIcon()
    return icon and Glow.ResolveStyle(icon[field .. "Style"], icon[field .. "Design"]) or "NONE"
  end

  local function SetStateGlowStyle(field, value)
    local _, icon = GetIcon()
    if not icon then return end
    local style
    style, icon[field .. "Design"] = Glow.StoreStyle(value, icon[field .. "Design"])
    SetIconValue(field .. "Style", style)
  end

  local function StateGlowUsesBlizzardColor(field)
    local _, icon = GetIcon()
    return icon ~= nil and Glow.UsesBlizzardColor(icon[field .. "Style"], icon[field .. "Design"])
  end

  local function AddStateGlowDesignOptions(target, field, order, defaultColor)
    Glow.AddDesignOptions(target, field, order, {
      GetStyle = function() return HiddenWhenIconOff() and "NONE" or GetStateGlowStyle(field) end,
      GetDesign = function()
        local _, icon = GetIcon()
        return icon and icon[field .. "Design"]
      end,
      SetDesign = function(design) SetIconValue(field .. "Design", design) end,
      GetColor = function()
        local _, icon = GetIcon()
        return icon and icon[field .. "Color"] or defaultColor
      end,
      SetColor = function(color) SetIconValue(field .. "Color", color) end,
    })
  end

  local args = {
    size = {
      type = "range",
      name = "Button size",
      order = 10,
      min = 20,
      max = 96,
      step = 1,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.size or 40
      end,
      set = function(_, value) SetIconValue("size", math.floor(value + 0.5)) end,
    },
    visibility = {
      type = "select",
      name = "Show icon",
      order = 11,
      hidden = HiddenWhenIconOff,
      values = auraKind and {
        ALWAYS = "Always",
        ACTIVE = "While aura is active",
      } or chargeKind and {
        ALWAYS = "Always",
        ACTIVE = "While recharging",
        INACTIVE = "At full charges",
      } or {
        ALWAYS = "Always",
        ACTIVE = "While cooling down",
        INACTIVE = "While ready",
      },
      get = function()
        local _, icon = GetIcon()
        return icon and icon.visibility or "ALWAYS"
      end,
      set = function(_, value) SetIconValue("visibility", value) end,
    },
    combatOnly = {
      type = "toggle",
      name = "Only show in combat",
      order = 12,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.combatOnly == true or false
      end,
      set = function(_, value) SetIconValue("combatOnly", value == true) end,
    },
    outOfCombatAlpha = {
      type = "range",
      name = "Out-of-combat opacity",
      order = 13,
      min = 0,
      max = 100,
      step = 1,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff() or not (icon and icon.combatOnly == true)
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.outOfCombatAlpha or 0
      end,
      set = function(_, value) SetIconValue("outOfCombatAlpha", value) end,
    },
    readyAlpha = {
      type = "range",
      name = auraKind and "Inactive alpha" or "Ready alpha",
      desc = auraKind and "Opacity while the aura is inactive. Set this to 0 to hide the configured button until the aura appears."
        or chargeKind and "Opacity while all charges are available. Set this to 0 to hide the button while charges are full."
        or "Opacity while the cooldown is ready. Set this to 0 to hide the button while ready.",
      order = 14,
      min = 0,
      max = 100,
      step = 1,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff() or not icon or icon.visibility == "ACTIVE"
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.readyAlpha or 35
      end,
      set = function(_, value) SetIconValue("readyAlpha", value) end,
    },
    onCooldownAlpha = {
      type = "range",
      name = "On cooldown alpha",
      desc = chargeKind and "Opacity while charges are recharging. Set this to 0 to hide the icon while recharging."
        or "Opacity while the spell is cooling down. Set this to 0 to hide the icon while on cooldown.",
      order = 15,
      min = 0,
      max = 100,
      step = 1,
      hidden = function()
        local _, icon = GetIcon()
        return auraKind or HiddenWhenIconOff() or not icon or icon.visibility == "INACTIVE"
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.onCooldownAlpha or 100
      end,
      set = function(_, value) SetIconValue("onCooldownAlpha", value) end,
    },
    desaturateReady = {
      type = "toggle",
      name = auraKind and "Grayscale while inactive" or "Grayscale while ready",
      order = 16,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff() or not icon or icon.visibility == "ACTIVE"
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.desaturateReady == true or false
      end,
      set = function(_, value) SetIconValue("desaturateReady", value == true) end,
    },
    desaturateCooldown = {
      type = "toggle",
      name = chargeKind and "Grayscale while recharging" or "Grayscale on cooldown",
      order = 17,
      hidden = function()
        local _, icon = GetIcon()
        return auraKind or HiddenWhenIconOff() or not icon or icon.visibility == "INACTIVE"
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.desaturateCooldown == true or false
      end,
      set = function(_, value) SetIconValue("desaturateCooldown", value == true) end,
    },
    showSwipe = {
      type = "toggle",
      name = "Show timer swipe",
      order = 20,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.showSwipe == true or false
      end,
      set = function(_, value) SetIconValue("showSwipe", value == true) end,
    },
    showDuration = {
      type = "toggle",
      name = "Show countdown",
      order = 21,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.showDuration == true or false
      end,
      set = function(_, value) SetIconValue("showDuration", value == true) end,
    },
    showCount = {
      type = "toggle",
      name = chargeKind and "Show charge count" or "Show stack count",
      order = 22,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.showCount == true or false
      end,
      set = function(_, value) SetIconValue("showCount", value == true) end,
    },
    showPips = {
      type = "toggle",
      name = "Show charge pips",
      order = 23,
      hidden = function() return HiddenWhenIconOff() or not chargeKind end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.showPips == true or false
      end,
      set = function(_, value) SetIconValue("showPips", value == true) end,
    },
    showStackStrip = {
      type = "toggle",
      name = "Show stack strip",
      order = 24,
      hidden = function() return HiddenWhenIconOff() or not stackKind end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.showStackStrip == true or false
      end,
      set = function(_, value) SetIconValue("showStackStrip", value == true) end,
    },
    showTooltip = {
      type = "toggle",
      name = "Show tooltip",
      order = 25,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.showTooltip == true or false
      end,
      set = function(_, value) SetIconValue("showTooltip", value == true) end,
    },
    timerDisplay = {
      type = "toggle",
      name = "Enable buff duration timer",
      desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
      order = 1,
      hidden = function() return auraKind or HiddenWhenIconOff() end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.activeAuraEnabled == true or false
      end,
      set = function(_, value) SetIconValue("activeAuraEnabled", value == true) end,
    },
    activeAuraSource = {
      type = "select",
      name = "Active aura source",
      order = 25.11,
      values = {
        CDM = "Buff from Cooldown Manager",
        CUSTOM = "Custom player buff",
      },
      hidden = function()
        local cfg, icon = GetIcon()
        return auraKind or HiddenWhenIconOff() or not (icon and icon.activeAuraEnabled == true)
      end,
      get = function()
        local cfg = select(1, GetIcon())
        return cfg and cfg.buffGlowSource == "CUSTOM" and "CUSTOM" or "CDM"
      end,
      set = function(_, value)
        local cfg = select(1, GetIcon())
        if not cfg then return end
        cfg.buffGlowSource = value == "CUSTOM" and "CUSTOM" or "CDM"
        cfg.buffGlowSpellID = nil
        RebuildRuntime()
      end,
    },
    activeAuraCDM = {
      type = "select",
      name = "Buff from Cooldown Manager",
      order = 25.12,
      values = function()
        local values = _PCM_GetCustomBarSpellList("aura")
        return values
      end,
      sorting = function()
        local _, sorting = _PCM_GetCustomBarSpellList("aura")
        return sorting
      end,
      hidden = function()
        local cfg, icon = GetIcon()
        return auraKind
          or HiddenWhenIconOff()
          or not (icon and icon.activeAuraEnabled == true)
          or cfg.buffGlowSource == "CUSTOM"
      end,
      get = function()
        local cfg = select(1, GetIcon())
        local spellID = cfg and tonumber(cfg.buffGlowSpellID) or nil
        return spellID and tostring(spellID) or "none"
      end,
      set = function(_, value)
        local cfg = select(1, GetIcon())
        if not cfg then return end
        cfg.buffGlowSpellID = value ~= "none" and tonumber(value) or nil
        RebuildRuntime()
      end,
    },
    activeAuraCustom = {
      type = "input",
      name = "Custom player buff",
      order = 25.12,
      hidden = function()
        local cfg, icon = GetIcon()
        return auraKind
          or HiddenWhenIconOff()
          or not (icon and icon.activeAuraEnabled == true)
          or cfg.buffGlowSource ~= "CUSTOM"
      end,
      validate = function(_, value)
        if value == nil or value == "" then return true end
        local spellID = tonumber(value)
        if spellID and spellID > 0 and spellID == math.floor(spellID) then return true end
        return "Enter a whole spell ID."
      end,
      get = function()
        local cfg = select(1, GetIcon())
        return cfg and cfg.buffGlowSpellID and tostring(cfg.buffGlowSpellID) or ""
      end,
      set = function(_, value)
        local cfg = select(1, GetIcon())
        if not cfg then return end
        local spellID = tonumber(value)
        cfg.buffGlowSpellID = spellID and math.floor(spellID) or nil
        RebuildRuntime()
      end,
    },
    activeAuraAlpha = {
      type = "range",
      name = "Active aura alpha",
      order = 25.2,
      min = 0,
      max = 100,
      step = 1,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff() or not auraKind and not (icon and icon.activeAuraEnabled == true)
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.activeAuraAlpha or 100
      end,
      set = function(_, value) SetIconValue("activeAuraAlpha", value) end,
    },
    activeAuraDesaturate = {
      type = "toggle",
      name = "Grayscale while buff is active",
      order = 25.3,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff() or not auraKind and not (icon and icon.activeAuraEnabled == true)
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.activeAuraDesaturate == true or false
      end,
      set = function(_, value) SetIconValue("activeAuraDesaturate", value == true) end,
    },
    activeAuraGlowStyle = {
      type = "select",
      name = "Active aura glow",
      order = 25.4,
      values = Glow.GetStyleValues(true),
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff() or not auraKind and not (icon and icon.activeAuraEnabled == true)
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and Glow.ResolveStyle(icon.activeAuraGlowStyle, icon.activeAuraGlowDesign) or "NONE"
      end,
      set = function(_, value)
        local _, icon = GetIcon()
        if not icon then return end
        local style
        style, icon.activeAuraGlowDesign = Glow.StoreStyle(value, icon.activeAuraGlowDesign)
        SetIconValue("activeAuraGlowStyle", style)
      end,
    },
    activeAuraHideViewerIcon = {
      type = "toggle",
      name = auraKind and "Hide tracked buff from Buff Icons" or "Hide glow buff from Buff Icons",
      desc = auraKind
        and "Hide this icon's tracked buff from the Buff Icons group when its active glow is enabled."
        or "Hide the buff selected for the active glow from the Buff Icons group. The cooldown icon stays visible.",
      order = 25.45,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff()
          or not icon
          or icon.activeAuraGlowStyle == "NONE"
          or (not auraKind and icon.activeAuraEnabled ~= true)
      end,
      get = function()
        local cfg = select(1, GetIcon())
        return cfg and cfg.buffGlowHideViewerIcon == true or false
      end,
      set = function(_, value)
        local cfg = select(1, GetIcon())
        if not cfg then return end
        cfg.buffGlowHideViewerIcon = value == true
        RebuildRuntime()
      end,
    },
    activeAuraGlowColor = {
      type = "color",
      name = "Active aura glow color",
      order = 25.5,
      hasAlpha = true,
      disabled = function()
        local _, icon = GetIcon()
        return icon ~= nil and Glow.UsesBlizzardColor(icon.activeAuraGlowStyle, icon.activeAuraGlowDesign)
      end,
      hidden = function()
        local _, icon = GetIcon()
        return HiddenWhenIconOff()
          or not icon
          or (not auraKind and icon.activeAuraEnabled ~= true)
          or icon.activeAuraGlowStyle == "NONE"
      end,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.activeAuraGlowColor or { 1, 0.55, 0.1, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("activeAuraGlowColor", { r, g, b, a }) end,
    },
    cooldownGlowStyle = {
      type = "select",
      name = chargeKind and "Recharging glow" or "Cooldown glow",
      order = 26,
      hidden = function() return auraKind or HiddenWhenIconOff() end,
      values = Glow.GetStyleValues(true),
      get = function() return GetStateGlowStyle("cooldownGlow") end,
      set = function(_, value) SetStateGlowStyle("cooldownGlow", value) end,
    },
    cooldownGlowColor = {
      type = "color",
      name = chargeKind and "Recharging glow color" or "Cooldown glow color",
      order = 27,
      hasAlpha = true,
      disabled = function() return StateGlowUsesBlizzardColor("cooldownGlow") end,
      hidden = function()
        local _, icon = GetIcon()
        return auraKind or HiddenWhenIconOff() or not icon or icon.cooldownGlowStyle == "NONE"
      end,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.cooldownGlowColor or { 1, 0.55, 0.1, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("cooldownGlowColor", { r, g, b, a }) end,
    },
    readyGlowStyle = {
      type = "select",
      name = chargeKind and "Full-charge glow" or "Ready glow",
      order = 28,
      hidden = function() return auraKind or HiddenWhenIconOff() end,
      values = Glow.GetStyleValues(true),
      get = function() return GetStateGlowStyle("readyGlow") end,
      set = function(_, value) SetStateGlowStyle("readyGlow", value) end,
    },
    readyGlowColor = {
      type = "color",
      name = chargeKind and "Full-charge glow color" or "Ready glow color",
      order = 29,
      hasAlpha = true,
      disabled = function() return StateGlowUsesBlizzardColor("readyGlow") end,
      hidden = function()
        local _, icon = GetIcon()
        return auraKind or HiddenWhenIconOff() or not icon or icon.readyGlowStyle == "NONE"
      end,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.readyGlowColor or { 0.25, 0.75, 1, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("readyGlowColor", { r, g, b, a }) end,
    },
    chromeStyle = {
      type = "select",
      name = "Icon style",
      order = 30,
      hidden = HiddenWhenIconOff,
      values = {
        PLEEBUI = "PleebUI",
        SQUARE = "Square",
        BLIZZARD = "Blizzard",
      },
      get = function()
        local _, icon = GetIcon()
        return icon and icon.chromeStyle or "PLEEBUI"
      end,
      set = function(_, value) SetIconValue("chromeStyle", value) end,
    },
    borderSize = {
      type = "range",
      name = "Border size",
      order = 31,
      min = 0,
      max = 8,
      step = 1,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.borderSize or 2
      end,
      set = function(_, value) SetIconValue("borderSize", math.floor(value + 0.5)) end,
    },
    borderColor = {
      type = "color",
      name = "Border color",
      order = 32,
      hasAlpha = true,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.borderColor or { 0.1, 0.1, 0.12, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("borderColor", { r, g, b, a }) end,
    },
    backgroundColor = {
      type = "color",
      name = "Background color",
      order = 33,
      hasAlpha = true,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.backgroundColor or { 0.03, 0.03, 0.04, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("backgroundColor", { r, g, b, a }) end,
    },
    fontSize = {
      type = "range",
      name = "Countdown font size",
      order = 40,
      min = 8,
      max = 28,
      step = 1,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.fontSize or 14
      end,
      set = function(_, value) SetIconValue("fontSize", math.floor(value + 0.5)) end,
    },
    durationTextScale = {
      type = "range",
      name = "Countdown scale",
      order = 41,
      min = 50,
      max = 200,
      step = 1,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.durationTextScale or 100
      end,
      set = function(_, value) SetIconValue("durationTextScale", math.floor(value + 0.5)) end,
    },
    durationTextAnchor = {
      type = "select",
      name = "Countdown anchor",
      order = 42,
      hidden = HiddenWhenIconOff,
      values = textAnchors,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.durationTextAnchor or "CENTER"
      end,
      set = function(_, value) SetIconValue("durationTextAnchor", value) end,
    },
    durationTextX = {
      type = "range",
      name = "Countdown X",
      order = 43,
      min = -50,
      max = 50,
      step = 1,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.durationTextX or 0
      end,
      set = function(_, value) SetIconValue("durationTextX", math.floor(value + 0.5)) end,
    },
    durationTextY = {
      type = "range",
      name = "Countdown Y",
      order = 44,
      min = -50,
      max = 50,
      step = 1,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.durationTextY or 0
      end,
      set = function(_, value) SetIconValue("durationTextY", math.floor(value + 0.5)) end,
    },
    durationTextColor = {
      type = "color",
      name = "Countdown color",
      order = 45,
      hasAlpha = true,
      hidden = HiddenWhenIconOff,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.durationTextColor or { 1, 1, 1, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("durationTextColor", { r, g, b, a }) end,
    },
    countFontSize = {
      type = "range",
      name = "Count font size",
      order = 50,
      min = 8,
      max = 28,
      step = 1,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.countFontSize or 13
      end,
      set = function(_, value) SetIconValue("countFontSize", math.floor(value + 0.5)) end,
    },
    countTextScale = {
      type = "range",
      name = "Count scale",
      order = 51,
      min = 50,
      max = 200,
      step = 1,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.countTextScale or 100
      end,
      set = function(_, value) SetIconValue("countTextScale", math.floor(value + 0.5)) end,
    },
    countTextAnchor = {
      type = "select",
      name = "Count anchor",
      order = 52,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      values = textAnchors,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.countTextAnchor or "BOTTOMRIGHT"
      end,
      set = function(_, value) SetIconValue("countTextAnchor", value) end,
    },
    countTextX = {
      type = "range",
      name = "Count X",
      order = 53,
      min = -50,
      max = 50,
      step = 1,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.countTextX or -2
      end,
      set = function(_, value) SetIconValue("countTextX", math.floor(value + 0.5)) end,
    },
    countTextY = {
      type = "range",
      name = "Count Y",
      order = 54,
      min = -50,
      max = 50,
      step = 1,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.countTextY or 2
      end,
      set = function(_, value) SetIconValue("countTextY", math.floor(value + 0.5)) end,
    },
    countTextColor = {
      type = "color",
      name = "Count color",
      order = 55,
      hasAlpha = true,
      hidden = function() return HiddenWhenIconOff() or not (chargeKind or stackKind) end,
      get = function()
        local _, icon = GetIcon()
        local color = icon and icon.countTextColor or { 1, 1, 1, 1 }
        return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
      end,
      set = function(_, r, g, b, a) SetIconValue("countTextColor", { r, g, b, a }) end,
    },
    font = {
      type = "select",
      dialogControl = "LSM30_Font",
      name = "Font",
      order = 60,
      hidden = HiddenWhenIconOff,
      values = function()
        return OptionsUtil.BuildFontValues(false, "Use theme default", "")
      end,
      get = function()
        local _, icon = GetIcon()
        return OptionsUtil.ResolveFontKey(icon and icon.font)
      end,
      set = function(_, value) SetIconValue("font", value ~= "" and value or nil) end,
    },
    outline = {
      type = "select",
      name = "Font outline",
      order = 61,
      hidden = HiddenWhenIconOff,
      values = function()
        return OptionsUtil.BuildOutlineValues(false)
      end,
      get = function()
        local _, icon = GetIcon()
        return icon and icon.outline or "OUTLINE"
      end,
      set = function(_, value) SetIconValue("outline", value) end,
    },
  }

  local glowDesignArgs = {}
  Glow.AddDesignOptions(glowDesignArgs, "activeAuraGlow", 25.6, {
    GetStyle = function()
      local _, icon = GetIcon()
      if HiddenWhenIconOff() or not icon or not auraKind and icon.activeAuraEnabled ~= true then return "NONE" end
      return icon.activeAuraGlowStyle or "NONE"
    end,
    GetDesign = function()
      local _, icon = GetIcon()
      return icon and icon.activeAuraGlowDesign
    end,
    SetDesign = function(design) SetIconValue("activeAuraGlowDesign", design) end,
    GetColor = function()
      local _, icon = GetIcon()
      return icon and icon.activeAuraGlowColor or { 1, 0.55, 0.1, 1 }
    end,
    SetColor = function(color) SetIconValue("activeAuraGlowColor", color) end,
    GetThickness = function()
      local cfg = GetIcon()
      return cfg and tonumber(cfg.buffGlowThickness) or 2
    end,
    SetThickness = function(value)
      local cfg = GetIcon()
      if not cfg then return end
      cfg.buffGlowThickness = value
      RebuildRuntime()
    end,
  })

  local readyArgs = {
    readyAlpha = args.readyAlpha,
    desaturateReady = args.desaturateReady,
    readyGlowStyle = args.readyGlowStyle,
    readyGlowColor = args.readyGlowColor,
  }
  if not auraKind then
    AddStateGlowDesignOptions(readyArgs, "readyGlow", 29.1, { 0.25, 0.75, 1, 1 })
  end

  local cooldownArgs = {}
  local activeArgs = {
    activeAuraSource = args.activeAuraSource,
    activeAuraCDM = args.activeAuraCDM,
    activeAuraCustom = args.activeAuraCustom,
    activeAuraAlpha = args.activeAuraAlpha,
    activeAuraDesaturate = args.activeAuraDesaturate,
    activeAuraGlowStyle = args.activeAuraGlowStyle,
    activeAuraHideViewerIcon = args.activeAuraHideViewerIcon,
    activeAuraGlowColor = args.activeAuraGlowColor,
  }
  for key, option in pairs(glowDesignArgs) do
    activeArgs[key] = option
  end
  _PCM_AddRefreshGlowOptions(activeArgs, 31, {
    Get = function(key)
      local _, icon = GetIcon()
      return icon and icon[key]
    end,
    Set = function(key, value)
      local _, icon = GetIcon()
      if icon then icon[key] = value end
    end,
    Refresh = RebuildRuntime,
    IsHidden = function()
      local _, icon = GetIcon()
      return HiddenWhenIconOff() or not icon or not auraKind and icon.activeAuraEnabled ~= true
    end,
  })

  if auraKind then
    activeArgs.showCount = args.showCount
    activeArgs.showStackStrip = args.showStackStrip
  else
    cooldownArgs.onCooldownAlpha = args.onCooldownAlpha
    cooldownArgs.desaturateCooldown = args.desaturateCooldown
    cooldownArgs.cooldownGlowStyle = args.cooldownGlowStyle
    cooldownArgs.cooldownGlowColor = args.cooldownGlowColor
    AddStateGlowDesignOptions(cooldownArgs, "cooldownGlow", 27.1, { 1, 0.55, 0.1, 1 })
    cooldownArgs.showCount = args.showCount
    cooldownArgs.showPips = args.showPips
  end

  return {
    type = "group",
    name = "Button settings",
    order = order,
    inline = true,
    hidden = HiddenWhenIconOff,
    args = {
      design = {
        type = "group",
        name = "Button Size & Design",
        order = 10,
        inline = true,
        args = {
          size = args.size,
          visibility = args.visibility,
          combatOnly = args.combatOnly,
          outOfCombatAlpha = args.outOfCombatAlpha,
          chromeStyle = args.chromeStyle,
          borderSize = args.borderSize,
          borderColor = args.borderColor,
          backgroundColor = args.backgroundColor,
          showTooltip = args.showTooltip,
        },
      },
      timer = {
        type = "group",
        name = "Timer",
        order = 15,
        inline = true,
        args = {
          timerDisplay = args.timerDisplay,
          showSwipe = args.showSwipe,
          showDuration = args.showDuration,
        },
      },
      ready = {
        type = "group",
        name = auraKind and "When inactive" or chargeKind and "At full charges" or "When ready",
        order = 20,
        inline = true,
        args = readyArgs,
      },
      cooldown = {
        type = "group",
        name = chargeKind and "When recharging" or "When on CD",
        order = 30,
        inline = true,
        hidden = auraKind,
        args = cooldownArgs,
      },
      active = {
        type = "group",
        name = "When Active",
        order = 40,
        inline = true,
        args = activeArgs,
      },
      fonts = {
        type = "group",
        name = "Font Settings",
        order = 50,
        inline = true,
        args = {
          font = args.font,
          outline = args.outline,
          fontSize = args.fontSize,
          durationTextScale = args.durationTextScale,
          durationTextAnchor = args.durationTextAnchor,
          durationTextX = args.durationTextX,
          durationTextY = args.durationTextY,
          durationTextColor = args.durationTextColor,
          countFontSize = args.countFontSize,
          countTextScale = args.countTextScale,
          countTextAnchor = args.countTextAnchor,
          countTextX = args.countTextX,
          countTextY = args.countTextY,
          countTextColor = args.countTextColor,
        },
      },
    },
  }
end

local function _PCM_BuildCustomBarStateGroups(GetCfg, RebuildRuntime, chargeKind, order)
  local function GetValue(key, fallback)
    local _, _, cfg = GetCfg()
    local value = cfg and cfg[key]
    if value == nil then return fallback end
    return value
  end

  local function SetValue(key, value)
    local _, _, cfg = GetCfg()
    if not cfg then return end
    cfg[key] = value
    RebuildRuntime()
  end

  local function Hidden()
    local _, _, cfg = GetCfg()
    return not cfg or cfg.presentation ~= "BAR"
  end

  local function GetGlowStyle(field)
    return Glow.ResolveStyle(GetValue(field .. "Style", "NONE"), GetValue(field .. "Design"))
  end

  local function SetGlowStyle(field, value)
    local _, _, cfg = GetCfg()
    if not cfg then return end
    local style
    style, cfg[field .. "Design"] = Glow.StoreStyle(value, cfg[field .. "Design"])
    SetValue(field .. "Style", style)
  end

  local function IsGlowColorDisabled(field)
    local style = GetValue(field .. "Style", "NONE")
    return style == "NONE" or Glow.UsesBlizzardColor(style, GetValue(field .. "Design"))
  end

  local function AddGlowDesignOptions(args, field, defaultColor)
    Glow.AddDesignOptions(args, "glow", 5, {
      GetStyle = function() return GetValue(field .. "Style", "NONE") end,
      GetDesign = function() return GetValue(field .. "Design") end,
      SetDesign = function(design) SetValue(field .. "Design", design) end,
      GetColor = function() return GetValue(field .. "Color", defaultColor) end,
      SetColor = function(color) SetValue(field .. "Color", color) end,
    })
  end

  local readyAlpha = {
    type = "range",
    name = chargeKind and "Full-charge opacity" or "Ready opacity",
    order = 1,
    min = 0,
    max = 100,
    step = 1,
    get = function() return GetValue("readyAlpha", 100) end,
    set = function(_, value) SetValue("readyAlpha", value) end,
  }
  local desaturateReady = {
    type = "toggle",
    name = chargeKind and "Grayscale at full charges" or "Grayscale while ready",
    order = 2,
    get = function() return GetValue("desaturateReady", false) == true end,
    set = function(_, value) SetValue("desaturateReady", value == true) end,
  }
  local readyGlow = {
    type = "select",
    name = chargeKind and "Full-charge glow" or "Ready glow",
    order = 3,
    values = Glow.GetStyleValues(true),
    get = function() return GetGlowStyle("readyGlow") end,
    set = function(_, value) SetGlowStyle("readyGlow", value) end,
  }
  local readyGlowColor = {
    type = "color",
    name = chargeKind and "Full-charge glow color" or "Ready glow color",
    order = 4,
    hasAlpha = true,
    disabled = function() return IsGlowColorDisabled("readyGlow") end,
    get = function()
      local color = GetValue("readyGlowColor", { 0.25, 0.75, 1, 1 })
      return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
    end,
    set = function(_, r, g, b, a)
      SetValue("readyGlowColor", { r, g, b, a or 1 })
    end,
  }

  local cooldownAlpha = {
    type = "range",
    name = chargeKind and "Recharging opacity" or "On cooldown opacity",
    order = 1,
    min = 0,
    max = 100,
    step = 1,
    get = function() return GetValue("onCooldownAlpha", 100) end,
    set = function(_, value) SetValue("onCooldownAlpha", value) end,
  }
  local desaturateCooldown = {
    type = "toggle",
    name = chargeKind and "Grayscale while recharging" or "Grayscale on cooldown",
    order = 2,
    get = function() return GetValue("desaturateCooldown", false) == true end,
    set = function(_, value) SetValue("desaturateCooldown", value == true) end,
  }
  local cooldownGlow = {
    type = "select",
    name = chargeKind and "Recharging glow" or "Cooldown glow",
    order = 3,
    values = Glow.GetStyleValues(true),
    get = function() return GetGlowStyle("cooldownGlow") end,
    set = function(_, value) SetGlowStyle("cooldownGlow", value) end,
  }
  local cooldownGlowColor = {
    type = "color",
    name = chargeKind and "Recharging glow color" or "Cooldown glow color",
    order = 4,
    hasAlpha = true,
    disabled = function() return IsGlowColorDisabled("cooldownGlow") end,
    get = function()
      local color = GetValue("cooldownGlowColor", { 1, 0.55, 0.1, 1 })
      return color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a
    end,
    set = function(_, r, g, b, a)
      SetValue("cooldownGlowColor", { r, g, b, a or 1 })
    end,
  }

  local groups = {
    ready = {
      type = "group",
      name = chargeKind and "At full charges" or "When ready",
      order = order or 45,
      inline = true,
      hidden = Hidden,
      args = {
        alpha = readyAlpha,
        desaturate = desaturateReady,
        glow = readyGlow,
        glowColor = readyGlowColor,
      },
    },
    cooldown = {
      type = "group",
      name = chargeKind and "When recharging" or "When on CD",
      order = (order or 45) + 1,
      inline = true,
      hidden = Hidden,
      args = {
        alpha = cooldownAlpha,
        desaturate = desaturateCooldown,
        glow = cooldownGlow,
        glowColor = cooldownGlowColor,
      },
    },
  }
  AddGlowDesignOptions(groups.ready.args, "readyGlow", { 0.25, 0.75, 1, 1 })
  AddGlowDesignOptions(groups.cooldown.args, "cooldownGlow", { 1, 0.55, 0.1, 1 })
  return groups
end

local function _PCM_BuildSpellBarLeafArgs(id)
  local flat = {}

  local function GetCfg()
    local CM, root, cfg = _PCM_GetSpellBarById(id)
    return CM, root, cfg
  end

  local function RebuildRuntime()
    Cooldowns:SpellBars_Rebuild()
  end

  local function IsButtonTracker()
    local _, _, cfg = GetCfg()
    return cfg and cfg.presentation == "BUTTON" or false
  end

  local function RefreshRuntime(flags)
    Cooldowns:SpellBars_RefreshBar(id, flags)
    ns.FrameUtil.RefreshSmartSnapState("PCM_SpellBar_" .. tostring(id))
  end

  local function RefreshNodeName()
    RebuildRuntime()
    _PCM_RefreshCustomTrackerOptions("spell:" .. tostring(id))
  end

  flat.enabled = {
    type = "toggle",
    name = "Enable tracker",
    order = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.enabled ~= false or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.enabled = not not v
      RefreshNodeName()
    end,
  }

  flat.deleteBar = {
    type = "execute",
    name = "Delete tracker",
    order = 3,

    confirm = true,
    confirmText = "Delete this cooldown tracker?",
    func = function()
      local CM, root, cfg = GetCfg()

      wipe(_PCMValueCache)

      CM:Enable()
      CM:SpellBars_DeleteBar(id)

      _PCM_RefreshCustomTrackerOptions(nil)
    end,
  }

  flat.specializationSpells = _PCM_BuildSpecializationSpellGroup(
    GetCfg,
    function()
      return _PCM_GetCustomBarSpellList("cooldown")
    end,
    RefreshNodeName,
    15
  )

  flat.showIcon = {
    type = "toggle",
    name = "Show icon beside bar",
    order = 21,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.showIcon == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showIcon = not not v
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.hideOutOfCombat = {
    type = "toggle",
    name = "Hide out of combat",
    order = 22,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.hideOutOfCombat == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.hideOutOfCombat = not not v
      if cfg.outOfCombatAlpha == nil then
        cfg.outOfCombatAlpha = 0
      end
      RefreshRuntime({ visibility = true })
    end,
  }

  flat.outOfCombatAlpha = {
    type = "range",
    name = "Out-of-combat opacity",
    order = 23,
    min = 0,
    max = 100,
    step = 1,

    disabled = function()
      local CM, root, cfg = GetCfg()
      return not (cfg and cfg.hideOutOfCombat == true)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and (tonumber(cfg.outOfCombatAlpha) or 0) or 0
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      v = tonumber(v) or 0
      if v < 0 then v = 0 end
      if v > 100 then v = 100 end
      cfg.outOfCombatAlpha = v
      RefreshRuntime({ visibility = true })
    end,
  }

  flat.width = {
    type = "range",
    name = "Total width",
    order = 30,
    min = 80,
    max = 600,
    step = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.width) or 250
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.width = tonumber(v) or 250
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  flat.height = {
    type = "range",
    name = "Bar height",
    order = 31,
    min = 6,
    max = 40,
    step = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.height) or 25
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.height = tonumber(v) or 25
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  flat.orientation = {
    type = "select",
    name = "Orientation",
    order = 32,
    values = {
      horizontal = "Horizontal",
      vertical = "Vertical",
    },
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.orientation == "vertical" and "vertical" or "horizontal"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.orientation = value == "vertical" and "vertical" or "horizontal"
      cfg.fillDirection = cfg.orientation == "vertical" and "UP" or "RIGHT"
      cfg.iconAnchor = cfg.orientation == "vertical" and "top" or "left"
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  flat.barMode = {
    type = "select",
    name = "Bar mode",
    order = 33,
    values = {
      fill = "Fill",
      drain = "Drain",
    },
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.direction == "drain" and "drain" or "fill"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.direction = value == "drain" and "drain" or "fill"
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fillDirection = {
    type = "select",
    name = "Direction",
    order = 34,
    values = function()
      local CM, root, cfg = GetCfg()
      if cfg and cfg.orientation == "vertical" then
        return { UP = "Up", DOWN = "Down" }
      end
      return { LEFT = "Left", RIGHT = "Right" }
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      if not cfg then return "RIGHT" end
      if cfg.orientation == "vertical" then
        return cfg.fillDirection == "DOWN" and "DOWN" or "UP"
      end
      return cfg.fillDirection == "LEFT" and "LEFT" or "RIGHT"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      if cfg.orientation == "vertical" then
        cfg.fillDirection = value == "DOWN" and "DOWN" or "UP"
      else
        cfg.fillDirection = value == "LEFT" and "LEFT" or "RIGHT"
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.texture = {
    type = "select",
    name = "Bar texture",
    order = 35,

    values = function()
      return OptionsUtil.BuildStatusbarValues(false)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.texture) or "Pleebar"
    end,
    set = function(_, key)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      if type(key) == "string" and key ~= "" then
        cfg.texture = key
      else
        cfg.texture = nil
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.useClassColor = {
    type = "toggle",
    name = "Use class color",
    order = 40,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.useClassColor == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.useClassColor = not not v
      if cfg.useClassColor then
        local r, g, b = 1, 1, 1
        local class = select(2, UnitClass("player"))
        local c = C_ClassColor.GetClassColor(class)
        if c then
          r = tonumber(c.r) or r
          g = tonumber(c.g) or g
          b = tonumber(c.b) or b
        end
        cfg.barColor = { r, g, b, 1 }
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.barColor = {
    type = "color",
    name = "Bar color",
    order = 41,
    hasAlpha = true,

    disabled = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.useClassColor == true or false
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      local c = cfg and cfg.barColor or nil
      local r, g, b, a = 1, 1, 1, 1
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.useClassColor = false
      cfg.barColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.borderColor = {
    type = "color",
    name = "Border color",
    order = 42,
    hasAlpha = true,

    get = function()
      local CM, root, cfg = GetCfg()
      local c = cfg and cfg.borderColor or nil
      local r, g, b, a = 0.12, 0.12, 0.12, 0.955
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.borderColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.borderSize = {
    type = "range",
    name = "Border thickness",
    order = 43,
    min = 0,
    max = 6,
    step = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and (tonumber(cfg.borderSize) or 2) or 2
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.borderSize = tonumber(value) or 2
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.backgroundColor = {
    type = "color",
    name = "Background color",
    order = 44,
    hasAlpha = true,

    get = function()
      local CM, root, cfg = GetCfg()
      local c = cfg and cfg.backgroundColor or nil
      local r, g, b, a = 0.12, 0.12, 0.12, 0.955
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.backgroundColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.showText = {
    type = "toggle",
    name = "Show text",
    order = 59,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.showText ~= false or false
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showText = value == true
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fontSize = {
    type = "range",
    name = "Font size",
    order = 60,
    min = 8,
    max = 28,
    step = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.fontSize) or 14
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontSize = tonumber(v) or 14
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.font = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Timer font",
    order = 61,
    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.font or "PleebUI"
    end,
    set = function(_, key)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.font = type(key) == "string" and key ~= "" and key or nil
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fontOutline = {
    type = "select",
    name = "Font outline",
    order = 62,
    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.fontOutline or ""
    end,
    set = function(_, key)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontOutline = type(key) == "string" and key ~= "" and key or nil
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fontColor = {
    type = "color",
    name = "Font color",
    order = 63,
    hasAlpha = true,
    get = function()
      local CM, root, cfg = GetCfg()
      return _PCM_GetColorComponents(cfg and cfg.fontColor, { 1, 1, 1, 1 })
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.iconAnchor = {
    type = "select",
    name = "Icon position",
    order = 35,
    values = function()
      local CM, root, cfg = GetCfg()
      if cfg and cfg.orientation == "vertical" then
        return { top = "Top", bottom = "Bottom" }
      end
      return { left = "Left", right = "Right" }
    end,
    disabled = function()
      local CM, root, cfg = GetCfg()
      return not (cfg and cfg.showIcon == true)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.iconAnchor or "left"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.iconAnchor = value
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  local stateGroups = _PCM_BuildCustomBarStateGroups(GetCfg, RebuildRuntime, false, 45)

  return {
    general = {
      type = "group",
      name = "General",
      order = 10,
      inline = true,
      args = {
        enabled = flat.enabled,
        deleteBar = flat.deleteBar,
      },
    },
    specializationSpells = flat.specializationSpells,
    icon = _PCM_BuildCustomIconGroup(GetCfg, RebuildRuntime, "cooldown", 15),
    visibility = {
      type = "group",
      name = "Visibility",
      order = 20,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showIcon = flat.showIcon,
        hideOutOfCombat = flat.hideOutOfCombat,
        outOfCombatAlpha = flat.outOfCombatAlpha,
      },
    },
    barLayout = {
      type = "group",
      name = "Bar Size & Layout",
      order = 30,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        width = flat.width,
        height = flat.height,
        orientation = flat.orientation,
        barMode = flat.barMode,
        fillDirection = flat.fillDirection,
        texture = flat.texture,
        iconAnchor = flat.iconAnchor,
      },
    },
    barDesign = {
      type = "group",
      name = "Bar Design",
      order = 40,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        useClassColor = flat.useClassColor,
        barColor = flat.barColor,
        borderSize = flat.borderSize,
        borderColor = flat.borderColor,
        backgroundColor = flat.backgroundColor,
      },
    },
    whenReady = stateGroups.ready,
    whenCooldown = stateGroups.cooldown,
    whenActive = _PCM_BuildCustomBarBuffGlowGroup(
      GetCfg,
      RebuildRuntime,
      "cooldown:" .. tostring(id),
      47
    ),
    fontSettings = {
      type = "group",
      name = "Font Settings",
      order = 60,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showText = flat.showText,
        fontSize = flat.fontSize,
        font = flat.font,
        fontOutline = flat.fontOutline,
        fontColor = flat.fontColor,
      },
    },
  }
end

local function _PCM_GetChargeCooldownBarById(id)
  local CM = Cooldowns
  local root = CM:GetCooldownStackBarsDB()

  local cfg = root[id]
  if cfg == nil and tonumber(id) ~= nil then
    id = tonumber(id)
    cfg = root[id]
  end

  if cfg then
    cfg = CM.NormalizeCooldownStackBarEntry(cfg, id)
    root[id] = cfg
  end

  return CM, root, cfg
end

local function _PCM_BuildChargeCooldownBarLeafArgs(id)
  local flat = {}

  local function GetCfg()
    local CM, root, cfg = _PCM_GetChargeCooldownBarById(id)
    return CM, root, cfg
  end

  local function RebuildRuntime()
    Cooldowns:CooldownStackBars_Rebuild()
  end

  local function IsButtonTracker()
    local _, _, cfg = GetCfg()
    return cfg and cfg.presentation == "BUTTON" or false
  end

  local function RefreshRuntime(flags)
    Cooldowns:CooldownStackBars_RefreshBar(id, flags)
    ns.FrameUtil.RefreshSmartSnapState("PCMChargeCooldownBar:" .. tostring(id))
  end

  local function RefreshNodeName()
    RebuildRuntime()
    _PCM_RefreshCustomTrackerOptions("chargeSpell:" .. tostring(id))
  end

  local function GetLiveMaxCharges()
    local CM, root, cfg = GetCfg()
    local spellID = cfg and CM:GetTrackedSpellIDForCurrentSpec(cfg) or nil
    local chargeInfo = spellID and C_Spell.GetSpellCharges(spellID) or nil
    if _G.issecretvalue(chargeInfo) or type(chargeInfo) ~= "table" then
      return 2
    end

    local maxCharges = math.floor(chargeInfo.maxCharges + 0.5)
    if maxCharges < 1 then maxCharges = 1 end
    if maxCharges > 60 then maxCharges = 60 end
    return maxCharges
  end

  flat.enabled = {
    type = "toggle",
    name = "Enable tracker",
    order = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.enabled ~= false or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.enabled = not not v
      RefreshNodeName()
    end,
  }

  flat.deleteBar = {
    type = "execute",
    name = "Delete tracker",
    order = 3,

    confirm = true,
    confirmText = "Delete this charge cooldown tracker?",
    func = function()
      local CM, root, cfg = GetCfg()

      wipe(_PCMValueCache)

      CM:Enable()
      CM:CooldownStackBars_DeleteBar(id)

      _PCM_RefreshCustomTrackerOptions(nil)
    end,
  }

  flat.specializationSpells = _PCM_BuildSpecializationSpellGroup(
    GetCfg,
    function()
      return _PCM_GetCustomBarSpellList("cooldown")
    end,
    RefreshNodeName,
    15
  )

  flat.showIcon = {
    type = "toggle",
    name = "Show icon beside bar",
    order = 21,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.showIcon == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showIcon = not not v
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.hideOutOfCombat = {
    type = "toggle",
    name = "Hide out of combat",
    order = 22,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.hideOutOfCombat == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.hideOutOfCombat = not not v
      if cfg.outOfCombatAlpha == nil then
        cfg.outOfCombatAlpha = 0
      end
      RefreshRuntime({ visibility = true })
    end,
  }

  flat.outOfCombatAlpha = {
    type = "range",
    name = "Out-of-combat opacity",
    order = 23,
    min = 0,
    max = 100,
    step = 1,

    disabled = function()
      local CM, root, cfg = GetCfg()
      return not (cfg and cfg.hideOutOfCombat == true)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and (tonumber(cfg.outOfCombatAlpha) or 0) or 0
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      v = tonumber(v) or 0
      if v < 0 then v = 0 end
      if v > 100 then v = 100 end
      cfg.outOfCombatAlpha = v
      RefreshRuntime({ visibility = true })
    end,
  }

  flat.width = {
    type = "range",
    name = "Total width",
    order = 30,
    min = 80,
    max = 600,
    step = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.width) or 250
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.width = tonumber(v) or 250
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  flat.height = {
    type = "range",
    name = "Bar height",
    order = 31,
    min = 6,
    max = 40,
    step = 1,

    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.height) or 25
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.height = tonumber(v) or 25
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  flat.orientation = {
    type = "select",
    name = "Orientation",
    order = 32,
    values = {
      horizontal = "Horizontal",
      vertical = "Vertical",
    },
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.orientation == "vertical" and "vertical" or "horizontal"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.orientation = value == "vertical" and "vertical" or "horizontal"
      cfg.fillDirection = cfg.orientation == "vertical" and "UP" or "RIGHT"
      RefreshRuntime({ presentation = true, layout = true })
    end,
  }

  flat.barMode = {
    type = "select",
    name = "Bar mode",
    order = 33,
    values = {
      fill = "Fill",
      drain = "Drain",
    },
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.durationBarFillMode == "drain" and "drain" or "fill"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationBarFillMode = value == "drain" and "drain" or "fill"
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fillDirection = {
    type = "select",
    name = "Direction",
    order = 34,
    values = function()
      local CM, root, cfg = GetCfg()
      if cfg and cfg.orientation == "vertical" then
        return { UP = "Up", DOWN = "Down" }
      end
      return { LEFT = "Left", RIGHT = "Right" }
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      if not cfg then return "RIGHT" end
      if cfg.orientation == "vertical" then
        return cfg.fillDirection == "DOWN" and "DOWN" or "UP"
      end
      return cfg.fillDirection == "LEFT" and "LEFT" or "RIGHT"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      if cfg.orientation == "vertical" then
        cfg.fillDirection = value == "DOWN" and "DOWN" or "UP"
      else
        cfg.fillDirection = value == "LEFT" and "LEFT" or "RIGHT"
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.texture = {
    type = "select",
    name = "Bar texture",
    order = 35,

    values = function()
      return OptionsUtil.BuildStatusbarValues(false)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return (cfg and cfg.texture) or "Pleebar"
    end,
    set = function(_, key)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      if type(key) == "string" and key ~= "" then
        cfg.texture = key
      else
        cfg.texture = nil
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.showText = {
    type = "toggle",
    name = "Show text",
    order = 32,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.showText ~= false or false
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showText = value == true
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.font = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Timer font",
    order = 33,

    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      local v = cfg and cfg.font
      if v == nil or v == "" then
        return "PleebUI"
      end
      return v
    end,
    set = function(_, key)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      if type(key) == "string" and key ~= "" then
        cfg.font = key
      else
        cfg.font = nil
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fontSize = {
    type = "range",
    name = "Font size",
    order = 34,
    min = 8,
    max = 28,
    step = 1,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and (tonumber(cfg.fontSize) or 14) or 14
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontSize = tonumber(value) or 14
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fontOutline = {
    type = "select",
    name = "Font outline",
    order = 35,
    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.fontOutline or ""
    end,
    set = function(_, key)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontOutline = type(key) == "string" and key ~= "" and key or nil
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fontColor = {
    type = "color",
    name = "Font color",
    order = 36,
    hasAlpha = true,
    get = function()
      local CM, root, cfg = GetCfg()
      return _PCM_GetColorComponents(cfg and cfg.fontColor, { 1, 1, 1, 1 })
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.useClassColor = {
    type = "toggle",
    name = "Use class color",
    order = 40,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.useClassColor == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.useClassColor = not not v
      if cfg.useClassColor then
        local r, g, b = 1, 1, 1
        local class = select(2, UnitClass("player"))
        local c = C_ClassColor.GetClassColor(class)
        if c then
          r = tonumber(c.r) or r
          g = tonumber(c.g) or g
          b = tonumber(c.b) or b
        end
        cfg.barColor = { r, g, b, 1 }
      end
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.barColor = {
    type = "color",
    name = "Bar color",
    order = 41,
    hasAlpha = true,

    disabled = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.useClassColor == true or false
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      local c = cfg and cfg.barColor or nil
      local r, g, b, a = 1, 1, 1, 1
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.useClassColor = false
      cfg.barColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.showSlotBorder = {
    type = "toggle",
    name = "Show slot borders",
    order = 43,

    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.showSlotBorder == true or false
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showSlotBorder = not not v
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.slotBorderThickness = {
    type = "range",
    name = "Slot border thickness",
    order = 44,
    min = 0,
    max = 5,
    step = 1,

    disabled = function()
      local CM, root, cfg = GetCfg()
      return not (cfg and cfg.showSlotBorder == true)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      local v = cfg and tonumber(cfg.slotBorderThickness) or 1
      if v < 0 then v = 0 end
      if v > 5 then v = 5 end
      return v
    end,
    set = function(_, v)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      v = tonumber(v) or 1
      if v < 0 then v = 0 end
      if v > 5 then v = 5 end
      cfg.slotBorderThickness = v
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.slotBorderColor = {
    type = "color",
    name = "Slot border color",
    order = 45,
    hasAlpha = true,

    disabled = function()
      local CM, root, cfg = GetCfg()
      return not (cfg and cfg.showSlotBorder == true)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      local c = cfg and cfg.slotBorderColor or nil
      local r, g, b, a = 0, 0, 0, 1
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.slotBorderColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.slotSpacing = {
    type = "range",
    name = "Slot spacing",
    order = 46,
    min = 0,
    max = 20,
    step = 1,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and (tonumber(cfg.slotSpacing) or 0) or 0
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.slotSpacing = tonumber(value) or 0
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.slotBackgroundColor = {
    type = "color",
    name = "Slot background color",
    order = 47,
    hasAlpha = true,
    get = function()
      local CM, root, cfg = GetCfg()
      return _PCM_GetColorComponents(cfg and cfg.slotBackgroundColor, { 0.12, 0.12, 0.12, 0.95 })
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.slotBackgroundColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.opacity = {
    type = "range",
    name = "Bar opacity",
    order = 48,
    min = 0,
    max = 100,
    step = 1,
    get = function()
      local CM, root, cfg = GetCfg()
      return math.floor(((cfg and tonumber(cfg.opacity)) or 1) * 100 + 0.5)
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.opacity = (tonumber(value) or 100) / 100
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.useDifferentFullColor = {
    type = "toggle",
    name = "Use a different full-charge color",
    order = 49,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.useDifferentFullColor == true or false
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.useDifferentFullColor = value == true
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.fullChargeColor = {
    type = "color",
    name = "Full-charge color",
    order = 50,
    hasAlpha = true,
    disabled = function()
      local CM, root, cfg = GetCfg()
      return not (cfg and cfg.useDifferentFullColor == true)
    end,
    get = function()
      local CM, root, cfg = GetCfg()
      return _PCM_GetColorComponents(cfg and cfg.fullChargeColor, cfg and cfg.barColor or { 1, 1, 1, 1 })
    end,
    set = function(_, r, g, b, a)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fullChargeColor = { r, g, b, a or 1 }
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.rotateTexture = {
    type = "select",
    name = "Texture rotation",
    order = 51,
    values = {
      AUTO = "Automatic",
      ON = "Always rotate",
      OFF = "Never rotate",
    },
    get = function()
      local CM, root, cfg = GetCfg()
      if cfg and cfg.rotateTexture == true then return "ON" end
      if cfg and cfg.rotateTexture == false then return "OFF" end
      return "AUTO"
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.rotateTexture = value == "ON" and true or value == "OFF" and false or nil
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.dynamicTextOnSlot = {
    type = "toggle",
    name = "Follow the recharging slot",
    order = 52,
    hidden = ns.Client.IsRetail122,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.dynamicTextOnSlot ~= false or false
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.dynamicTextOnSlot = value == true
      RefreshRuntime({ presentation = true })
    end,
  }

  flat.usePerSlotColors = {
    type = "toggle",
    name = "Use per-slot colors",
    order = 53,
    get = function()
      local CM, root, cfg = GetCfg()
      return cfg and cfg.usePerSlotColors == true or false
    end,
    set = function(_, value)
      local CM, root, cfg = GetCfg()
      if not cfg then return end
      cfg.usePerSlotColors = value == true
      RefreshRuntime({ presentation = true })
    end,
  }

  local slotColorArgs = {}
  local defaultSlotColors = {
    { 0.8, 0.2, 0.2, 1 },
    { 0.8, 0.8, 0.2, 1 },
    { 0.2, 0.8, 0.2, 1 },
    { 0.2, 0.6, 0.8, 1 },
    { 0.6, 0.2, 0.8, 1 },
  }

  for index = 1, GetLiveMaxCharges() do
    local slotIndex = index
    local field = "chargeSlot" .. slotIndex .. "Color"
    slotColorArgs[field] = {
      type = "color",
      name = "Slot " .. slotIndex .. " color",
      order = slotIndex,
      hasAlpha = true,
      get = function()
        local CM, root, cfg = GetCfg()
        return _PCM_GetColorComponents(
          cfg and cfg[field],
          defaultSlotColors[slotIndex] or cfg and cfg.barColor or { 1, 1, 1, 1 }
        )
      end,
      set = function(_, r, g, b, a)
        local CM, root, cfg = GetCfg()
        if not cfg then return end
        cfg[field] = { r, g, b, a or 1 }
        RefreshRuntime({ presentation = true })
      end,
    }
  end

  local stateGroups = _PCM_BuildCustomBarStateGroups(GetCfg, RebuildRuntime, true, 45)

  return {
    general = {
      type = "group",
      name = "General",
      order = 10,
      inline = true,
      args = {
        enabled = flat.enabled,
        deleteBar = flat.deleteBar,
      },
    },
    specializationSpells = flat.specializationSpells,
    icon = _PCM_BuildCustomIconGroup(GetCfg, RebuildRuntime, "charge", 15),
    visibility = {
      type = "group",
      name = "Visibility",
      order = 20,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showIcon = flat.showIcon,
        hideOutOfCombat = flat.hideOutOfCombat,
        outOfCombatAlpha = flat.outOfCombatAlpha,
      },
    },
    barLayout = {
      type = "group",
      name = "Bar Size & Layout",
      order = 30,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        width = flat.width,
        height = flat.height,
        orientation = flat.orientation,
        barMode = flat.barMode,
        fillDirection = flat.fillDirection,
        texture = flat.texture,
      },
    },
    barDesign = {
      type = "group",
      name = "Bar Design",
      order = 40,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        useClassColor = flat.useClassColor,
        barColor = flat.barColor,
        showSlotBorder = flat.showSlotBorder,
        slotBorderThickness = flat.slotBorderThickness,
        slotBorderColor = flat.slotBorderColor,
        slotSpacing = flat.slotSpacing,
        slotBackgroundColor = flat.slotBackgroundColor,
        opacity = flat.opacity,
        useDifferentFullColor = flat.useDifferentFullColor,
        fullChargeColor = flat.fullChargeColor,
        rotateTexture = flat.rotateTexture,
        dynamicTextOnSlot = flat.dynamicTextOnSlot,
        usePerSlotColors = flat.usePerSlotColors,
      },
    },
    slotColors = {
      type = "group",
      name = "Slot Colors",
      order = 45,
      inline = true,
      hidden = function()
        local CM, root, cfg = GetCfg()
        return IsButtonTracker() or not (cfg and cfg.usePerSlotColors == true)
      end,
      args = slotColorArgs,
    },
    whenReady = stateGroups.ready,
    whenCooldown = stateGroups.cooldown,
    whenActive = _PCM_BuildCustomBarBuffGlowGroup(
      GetCfg,
      RebuildRuntime,
      "charge:" .. tostring(id),
      47
    ),
    fontSettings = {
      type = "group",
      name = "Font Settings",
      order = 60,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showText = flat.showText,
        font = flat.font,
        fontSize = flat.fontSize,
        fontOutline = flat.fontOutline,
        fontColor = flat.fontColor,
      },
    },
  }
end

local function _PCM_GetBuffBarById(id)
  local API = ns.Modules.PCM_BB
  local root = API.GetStackBarsDB()

  local actualId = id
  local cfg = root[actualId]

  if cfg == nil and tonumber(actualId) ~= nil then
    actualId = tonumber(actualId)
    cfg = root[actualId]
  end

  if cfg then
    cfg = API.EnsureStackBarDefaults(cfg, actualId)
    root[actualId] = cfg
  end

  return API, root, cfg, actualId
end

local function _PCM_RebuildBuffBarsRuntime()
  ns.Modules.PCM_BB:Enable()
  ns.Modules.PCM_BB.RebuildCustomBars()
end


_PCM_BuildCustomBarBuffGlowGroup = function(GetCfg, RebuildRuntime, trackKey, order)
  local function GetGlowConfig()
    local _, _, cfg = GetCfg()
    return cfg
  end

  local function IsAuraTracker(cfg)
    return cfg and (cfg.kind == "duration" or cfg.kind == "stack") or false
  end

  local function IsGlowEnabled()
    local cfg = GetGlowConfig()
    if not cfg then
      return false
    end
    if IsAuraTracker(cfg) then
      return cfg.buffGlowEnabled == true
    end
    return cfg.activeAuraEnabled == true and cfg.activeGlowStyle ~= "NONE"
  end

  local function IsActiveAuraEnabled()
    local cfg = GetGlowConfig()
    return cfg and (IsAuraTracker(cfg) or cfg.activeAuraEnabled == true) or false
  end

  local function GetActiveGlowStyle()
    if not IsGlowEnabled() then return "NONE" end
    local style = GetGlowConfig().activeGlowStyle
    return style ~= "NONE" and style or "PIXEL"
  end

  local function GetGlowSource()
    local cfg = GetGlowConfig()
    return cfg and cfg.buffGlowSource == "CUSTOM" and "CUSTOM" or "CDM"
  end

  local function RefreshGlowStyle()
    local API, _, cfg, actualId = GetCfg()
    if not cfg then
      return
    end
    if cfg.kind == "duration" then
      API.RefreshCustomBarStyle(actualId)
    else
      PCMPresentation.RefreshCustomBarBuffGlowStyle(trackKey, cfg)
    end
  end

  local group = {
    type = "group",
    name = "When active",
    order = order or 55,
    inline = true,
    hidden = function()
      local cfg = GetGlowConfig()
      return cfg and cfg.presentation == "BUTTON" or false
    end,
    args = {
      showActive = {
        type = "toggle",
        name = "Show while aura is active",
        order = 1,
        hidden = function()
          local cfg = GetGlowConfig()
          return cfg and (cfg.kind == "duration" or cfg.kind == "stack") or false
        end,
        get = function() return IsActiveAuraEnabled() end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.activeAuraEnabled = value == true
          cfg.buffGlowEnabled = cfg.activeAuraEnabled and cfg.activeGlowStyle ~= "NONE"
          RebuildRuntime()
        end,
      },
      activeAlpha = {
        type = "range",
        name = "Active alpha",
        order = 2,
        min = 0,
        max = 100,
        step = 1,
        hidden = function() return not IsActiveAuraEnabled() end,
        get = function()
          local cfg = GetGlowConfig()
          return cfg and cfg.activeAlpha or 100
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.activeAlpha = value
          RebuildRuntime()
        end,
      },
      desaturateActive = {
        type = "toggle",
        name = "Grayscale while buff is active",
        order = 3,
        hidden = function() return not IsActiveAuraEnabled() end,
        get = function()
          local cfg = GetGlowConfig()
          return cfg and cfg.desaturateActive == true or false
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.desaturateActive = value == true
          RebuildRuntime()
        end,
      },
      activeGlowStyle = {
        type = "select",
        name = "Active glow",
        order = 4,
        values = Glow.GetStyleValues(true),
        hidden = function() return not IsActiveAuraEnabled() end,
        get = function()
          local cfg = GetGlowConfig()
          return cfg and Glow.ResolveStyle(cfg.activeGlowStyle, cfg.buffGlowDesign) or "NONE"
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.activeGlowStyle, cfg.buffGlowDesign = Glow.StoreStyle(value, cfg.buffGlowDesign)
          cfg.buffGlowEnabled = value ~= "NONE"
            and (IsAuraTracker(cfg) or cfg.activeAuraEnabled == true)
          RebuildRuntime()
        end,
      },
      source = {
        type = "select",
        name = "Buff source",
        order = 10,
        values = {
          CDM = "Buff from Cooldown Manager",
          CUSTOM = "Custom buff",
        },
        hidden = function()
          return not IsActiveAuraEnabled()
        end,
        get = function()
          return GetGlowSource()
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.buffGlowSource = value == "CUSTOM" and "CUSTOM" or "CDM"
          cfg.buffGlowSpellID = nil
          RebuildRuntime()
        end,
      },
      cdmBuff = {
        type = "select",
        name = "Buff from Cooldown Manager",
        desc = "You can select any available Cooldown Manager buff, even if it is not currently shown there. Shown buffs are listed first; buffs not currently shown are grey.",
        order = 11,
        values = function()
          local values = _PCM_GetCustomBarSpellList("aura")
          return values
        end,
        sorting = function()
          local _, sorting = _PCM_GetCustomBarSpellList("aura")
          return sorting
        end,
        hidden = function()
          return not IsActiveAuraEnabled() or GetGlowSource() ~= "CDM"
        end,
        get = function()
          local cfg = GetGlowConfig()
          local spellID = cfg and tonumber(cfg.buffGlowSpellID) or nil
          return spellID and tostring(spellID) or "none"
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.buffGlowSpellID = value ~= "none" and tonumber(value) or nil
          RebuildRuntime()
        end,
      },
      customBuff = {
        type = "input",
        name = "Custom buff",
        desc = "Enter a player buff spell ID.",
        order = 11,
        hidden = function()
          return not IsActiveAuraEnabled() or GetGlowSource() ~= "CUSTOM"
        end,
        validate = function(_, value)
          if value == nil or value == "" then
            return true
          end

          local spellID = tonumber(value)
          if spellID and spellID > 0 and spellID == math.floor(spellID) then
            return true
          end

          return "Enter a whole spell ID."
        end,
        get = function()
          local cfg = GetGlowConfig()
          return cfg and cfg.buffGlowSpellID and tostring(cfg.buffGlowSpellID) or ""
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          local spellID = tonumber(value)
          cfg.buffGlowSpellID = spellID and math.floor(spellID) or nil
          RebuildRuntime()
        end,
      },
      hideViewerIcon = {
        type = "toggle",
        name = "Hide from Buff Icons",
        desc = "Hide the aura used for this glow from the Buff Icons group.",
        order = 12,
        hidden = function()
          return not IsGlowEnabled()
        end,
        get = function()
          local cfg = GetGlowConfig()
          return cfg and cfg.buffGlowHideViewerIcon == true or false
        end,
        set = function(_, value)
          local cfg = GetGlowConfig()
          if not cfg then return end
          cfg.buffGlowHideViewerIcon = value == true
          RebuildRuntime()
        end,
      },
      color = {
        type = "color",
        name = "Glow color",
        order = 14,
        hasAlpha = true,
        disabled = function()
          local cfg = GetGlowConfig()
          return cfg ~= nil and Glow.UsesBlizzardColor(cfg.activeGlowStyle, cfg.buffGlowDesign)
        end,
        hidden = function()
          return not IsGlowEnabled()
        end,
        get = function()
          local cfg = GetGlowConfig()
          local color = cfg and (cfg.activeGlowColor or cfg.buffGlowColor) or nil
          local r, g, b, a = 0.25, 0.75, 1, 1
          if type(color) == "table" then
            r = tonumber(color[1] or color.r) or r
            g = tonumber(color[2] or color.g) or g
            b = tonumber(color[3] or color.b) or b
            a = tonumber(color[4] or color.a) or a
          end
          return r, g, b, a
        end,
        set = function(_, r, g, b, a)
          local cfg = GetGlowConfig()
          if not cfg then return end
          local color = { r, g, b, a or 1 }
          cfg.activeGlowColor = color
          cfg.buffGlowColor = color
          RefreshGlowStyle()
        end,
      },
    },
  }

  Glow.AddDesignOptions(group.args, "glow", 15, {
    GetStyle = GetActiveGlowStyle,
    GetDesign = function()
      local cfg = GetGlowConfig()
      return cfg and cfg.buffGlowDesign
    end,
    SetDesign = function(design)
      local cfg = GetGlowConfig()
      if not cfg then return end
      cfg.buffGlowDesign = design
      RefreshGlowStyle()
    end,
    GetColor = function()
      local cfg = GetGlowConfig()
      return cfg and (cfg.activeGlowColor or cfg.buffGlowColor) or { 0.25, 0.75, 1, 1 }
    end,
    SetColor = function(color)
      local cfg = GetGlowConfig()
      if not cfg then return end
      cfg.activeGlowColor = color
      cfg.buffGlowColor = color
      RefreshGlowStyle()
    end,
    GetThickness = function()
      local cfg = GetGlowConfig()
      return cfg and tonumber(cfg.buffGlowThickness) or 2
    end,
    SetThickness = function(value)
      local cfg = GetGlowConfig()
      if not cfg then return end
      cfg.buffGlowThickness = value
      RefreshGlowStyle()
    end,
  })
  _PCM_AddRefreshGlowOptions(group.args, 31, {
    Get = function(key)
      local cfg = GetGlowConfig()
      return cfg and cfg[key]
    end,
    Set = function(key, value)
      local cfg = GetGlowConfig()
      if cfg then cfg[key] = value end
    end,
    Refresh = function(styleChanged)
      local API, _, cfg, actualId = GetCfg()
      if styleChanged then
        RebuildRuntime()
      elseif cfg and IsAuraTracker(cfg) then
        API.RefreshCustomBarStyle(actualId)
      else
        RefreshGlowStyle()
      end
    end,
    IsHidden = function() return not IsActiveAuraEnabled() end,
  })
  return group
end

local STACK_THRESHOLD_COLOR_VALUES = {
  CLASS = "Class color",
  CUSTOM = "Custom color",
}

local function _PCM_BuildBuffBarLeafArgs(id)
  local args = {}

  local function GetCfg()
    local API, root, cfg, actualId = _PCM_GetBuffBarById(id)
    return API, root, cfg, actualId
  end

  local function NotifyAndRebuildName()
    _PCM_RebuildBuffBarsRuntime()
    _PCM_RefreshCustomTrackerOptions("bb:" .. tostring(id))
  end

  local function IsDuration()
    local API, root, cfg = GetCfg()
    return cfg and cfg.kind == "duration"
  end

  local function IsButtonTracker()
    local _, _, cfg = GetCfg()
    return cfg and cfg.presentation == "BUTTON" or false
  end

  local function GetStackColorThresholds()
    local _, _, cfg = GetCfg()
    if not cfg or cfg.kind == "duration" then
      return nil, cfg
    end

    return AuraWidget.EnsureStackColorThresholds(cfg), cfg
  end

  local function GetStackColorThreshold(index)
    local thresholds, cfg = GetStackColorThresholds()
    return thresholds and thresholds[index], cfg
  end

  local function RefreshStackColors(rebuildOptions)
    local API, _, cfg, actualId = GetCfg()
    if cfg then
      API.RefreshCustomBarStyle(actualId)
      ns.PCMCustomIcons:FlushAuraStyles()
    end
    _PCM_RefreshPreview()
    ns.PCM_ReconcileNativeCDM()

    if rebuildOptions then
      _PCM_RefreshCustomTrackerOptions("bb:" .. tostring(id))
    end
  end

  local function BuildStackColorThresholdGroup(index)
    local threshold = GetStackColorThreshold(index)

    return {
      type = "group",
      name = "Stack color shift " .. index,
      order = index,
      inline = true,
      hidden = IsDuration,
      args = {
        enabled = {
          type = "toggle",
          name = "Enable",
          order = 1,
          get = function()
            return threshold and threshold.enabled == true or false
          end,
          set = function(_, value)
            if not threshold then return end
            threshold.enabled = value and true or false
            RefreshStackColors(false)
          end,
        },
        value = {
          type = "range",
          name = "Start at stack",
          order = 2,
          min = 1,
          max = 30,
          step = 1,
          disabled = function()
            return not threshold or threshold.enabled ~= true
          end,
          get = function()
            return threshold and threshold.value or 1
          end,
          set = function(_, value)
            local _, cfg = GetStackColorThresholds()
            if not threshold or not cfg then return end
            threshold.value = value
            AuraWidget.EnsureStackColorThresholds(cfg)
            RefreshStackColors(true)
          end,
        },
        colorMode = {
          type = "select",
          name = "Color",
          order = 3,
          values = STACK_THRESHOLD_COLOR_VALUES,
          disabled = function()
            return not threshold or threshold.enabled ~= true
          end,
          get = function()
            return threshold and threshold.colorMode or "CUSTOM"
          end,
          set = function(_, value)
            if not threshold then return end
            threshold.colorMode = value == "CLASS" and "CLASS" or "CUSTOM"
            RefreshStackColors(false)
          end,
        },
        customColor = {
          type = "color",
          name = "Custom color",
          order = 4,
          hasAlpha = true,
          disabled = function()
            local threshold = GetStackColorThreshold(index)
            return not threshold
              or threshold.enabled ~= true
              or threshold.colorMode ~= "CUSTOM"
          end,
          get = function()
            local color = threshold and threshold.color or { 1, 1, 1, 1 }
            return color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1
          end,
          set = function(_, r, g, b, a)
            if not threshold then return end
            threshold.color = { r, g, b, a }
            threshold.colorMode = "CUSTOM"
            RefreshStackColors(false)
          end,
        },
        delete = {
          type = "execute",
          name = "Delete color shift",
          confirm = true,
          confirmText = "Delete this color shift?",
          order = 5,
          func = function()
            local _, cfg = GetStackColorThresholds()
            if cfg and AuraWidget.RemoveStackColorThreshold(cfg, index) then
              RefreshStackColors(true)
            end
          end,
        },
      },
    }
  end

  local function BuildStackColorThresholdArgs()
    local thresholds, cfg = GetStackColorThresholds()
    local thresholdArgs = {}
    if not thresholds or not cfg then
      return thresholdArgs
    end

    for index = 1, #thresholds do
      thresholdArgs["shift" .. index] = BuildStackColorThresholdGroup(index)
    end

    thresholdArgs.add = {
      type = "execute",
      name = "Add stack color shift",
      order = #thresholds + 1,
      disabled = #thresholds >= 30,
      func = function()
        if AuraWidget.AddStackColorThreshold(cfg, 30) then
          RefreshStackColors(true)
        end
      end,
    }

    return thresholdArgs
  end

  args.enabled = {
    type = "toggle",
    name = "Enable tracker",
    order = 1,

    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.enabled ~= false or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.enabled = not not v
      NotifyAndRebuildName()
    end,
  }

  args.deleteBar = {
    type = "execute",
    name = "Delete tracker",
    order = 3,

    confirm = true,
    confirmText = "Delete this aura tracker?",
    func = function()
      local API, root, cfg, actualId = GetCfg()
      wipe(_PCMValueCache)

      API.DeleteCustomBar(actualId)

      _PCM_RefreshCustomTrackerOptions(nil)
    end,
  }

  args.specializationSpells = _PCM_BuildSpecializationSpellGroup(
    GetCfg,
    function()
      return _PCM_GetCustomBarSpellList("aura")
    end,
    NotifyAndRebuildName,
    15
  )

  args.durationSource = {
    type = "select",
    name = "Duration source",
    desc = ns.PCMCustomDurationSource.sourceHelp,
    order = 10.4,
    width = "full",
    values = ns.PCMCustomDurationSource.sourceValues,
    sorting = { "automatic", "ground", "aura" },
    hidden = function() return not IsDuration() end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and ns.PCMCustomDurationSource:Normalize(cfg) or "aura"
    end,
    set = function(_, value)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationSource = value
      NotifyAndRebuildName()
    end,
  }

  args.auraTrackMode = {
    type = "select",
    name = "Aura type",
    order = 10.5,
    values = {
      automatic = "Automatic",
      player_buff = "Buff",
      target_debuff = "Debuff",
    },
    sorting = { "automatic", "player_buff", "target_debuff" },
    hidden = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.kind == "duration" and cfg.durationSource == "ground"
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.auraTrackMode or "player_buff"
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end

      cfg.auraTrackMode = v
      NotifyAndRebuildName()
    end,
  }

  args.maxStacks = {
    type = "range",
    name = "Max stacks (segments)",
    order = 11,
    min = 1,
    max = 30,
    step = 1,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and math.max(1, math.min(30, tonumber(cfg.maxStacks) or 3)) or 3
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.maxStacks = math.max(1, math.min(30, tonumber(v) or 3))
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.hideViewerIcon = {
    type = "toggle",
    name = "Hide buff icon",
    order = 12,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.hideViewerIcon == true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.hideViewerIcon = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationHideIconFrame = {
    type = "toggle",
    name = "Show icon",
    order = 12,

    hidden = function()
      return not IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.durationHideIconFrame ~= true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationHideIconFrame = v ~= true
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.showOnlyWhenActive = {
    type = "toggle",
    name = "Show only when active",
    order = 13,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.showOnlyWhenActive == true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showOnlyWhenActive = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.showSpellIconNextToBar = {
    type = "toggle",
    name = "Show icon beside bar",
    order = 13,
    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.showSpellIconNextToBar == true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showSpellIconNextToBar = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.hideOutOfCombat = {
    type = "toggle",
    name = "Hide out of combat",
    order = 14,

    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.hideOutOfCombat == true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.hideOutOfCombat = not not v
      if cfg.outOfCombatAlpha == nil then
        cfg.outOfCombatAlpha = 0
      end
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.outOfCombatAlpha = {
    type = "range",
    name = "Out-of-combat opacity",
    order = 15,
    min = 0,
    max = 100,
    step = 1,

    disabled = function()
      local API, root, cfg = GetCfg()
      return not (cfg and cfg.hideOutOfCombat == true)
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and (tonumber(cfg.outOfCombatAlpha) or 0) or 0
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      v = tonumber(v) or 0
      if v < 0 then v = 0 end
      if v > 100 then v = 100 end
      cfg.outOfCombatAlpha = v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.width = {
    type = "range",
    name = "Total width",
    order = 20,
    min = 50,
    max = 600,
    step = 1,

    get = function()
      local API, root, cfg = GetCfg()
      local fallback = IsDuration() and 200 or 180
      return cfg and (tonumber(cfg.width) or fallback) or fallback
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.width = tonumber(v) or cfg.width
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.height = {
    type = "range",
    name = "Bar height",
    order = 21,
    min = 5,
    max = 80,
    step = 1,

    get = function()
      local API, root, cfg = GetCfg()
      local fallback = IsDuration() and 20 or 10
      return cfg and (tonumber(cfg.height) or fallback) or fallback
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.height = tonumber(v) or cfg.height
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.barTexture = {
    type = "select",
    name = "Bar texture",
    order = 22,

    values = function()
      return OptionsUtil.BuildStatusbarValues(true, "Use theme default", "")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      if not cfg then return "" end
      if cfg.kind == "duration" then
        return cfg.durationTexture or ""
      end
      return cfg.stackTexture or ""
    end,
    set = function(_, key)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      if cfg.kind == "duration" then
        cfg.durationTexture = (key ~= "") and key or nil
      else
        cfg.stackTexture = (key ~= "") and key or nil
      end
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.orientation = {
    type = "select",
    name = "Orientation",
    order = 30,

    values = {
      horizontal = "Horizontal",
      vertical = "Vertical",
    },
    get = function()
      local API, root, cfg = GetCfg()
      return (cfg and cfg.orientation == "vertical") and "vertical" or "horizontal"
    end,
    set = function(_, key)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.orientation = (key == "vertical") and "vertical" or "horizontal"
      cfg.fillDirection = (cfg.orientation == "vertical") and "UP" or "RIGHT"
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.barMode = {
    type = "select",
    name = "Bar mode",
    order = 31,
    hidden = function()
      return not IsDuration()
    end,
    values = {
      fill = "Fill",
      drain = "Drain",
    },
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.durationBarFillMode == "fill" and "fill" or "drain"
    end,
    set = function(_, value)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationBarFillMode = value == "fill" and "fill" or "drain"
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.fillDirection = {
    type = "select",
    name = "Direction",
    order = 32,
    values = function()
      local API, root, cfg = GetCfg()
      if cfg and cfg.orientation == "vertical" then
        return { UP = "Up", DOWN = "Down" }
      end
      return { RIGHT = "Right", LEFT = "Left" }
    end,
    get = function()
      local API, root, cfg = GetCfg()
      if not cfg then return "RIGHT" end
      return tostring(cfg.fillDirection or ((cfg.orientation == "vertical") and "UP" or "RIGHT"))
    end,
    set = function(_, key)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fillDirection = tostring(key or "")
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.useClassColor = {
    type = "toggle",
    name = "Use class color",
    order = 40,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.useClassColor ~= false or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.useClassColor = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.barColor = {
    type = "color",
    name = "Custom bar color",
    order = 41,
    hasAlpha = true,

    hidden = function()
      return IsDuration()
    end,
    disabled = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.useClassColor ~= false or false
    end,
    get = function()
      local API, root, cfg = GetCfg()
      local c = cfg and cfg.barColor or nil
      local r, g, b, a = 1, 1, 1, 1
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.barColor = { r, g, b, a or 1 }
      cfg.useClassColor = false
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.borderSize = {
    type = "range",
    name = "Border size",
    order = 50,
    min = 0,
    max = 12,
    step = 1,

    get = function()
      local API, root, cfg = GetCfg()
      local fallback = IsDuration() and 2 or 2
      return cfg and (tonumber(cfg.borderSize) or fallback) or fallback
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.borderSize = tonumber(v) or cfg.borderSize
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.borderColor = {
    type = "color",
    name = "Border color",
    order = 51,
    hasAlpha = true,

    get = function()
      local API, root, cfg = GetCfg()
      local c = cfg and cfg.borderColor or nil
      local r, g, b, a = 0.20, 0.20, 0.20, 1.00
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.borderColor = { r, g, b, a or 1 }
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.backgroundColor = {
    type = "color",
    name = "Background color",
    order = 52,
    hasAlpha = true,

    hidden = function()
      return not IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      local c = cfg and cfg.backgroundColor or nil
      local r, g, b, a = 0.12, 0.12, 0.12, 0.95
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.backgroundColor = { r, g, b, a or 1 }
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.showText = {
    type = "toggle",
    name = "Show text",
    order = 59,

    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.showText ~= false or false
    end,
    set = function(_, value)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showText = value == true
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.fontSize = {
    type = "range",
    name = "Font size",
    order = 60,
    min = 0,
    max = 32,
    step = 1,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.fontSize) or 14) or 14
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontSize = tonumber(v) or 14
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.fontOffsetX = {
    type = "range",
    name = "Charge font offset X",
    order = 61,
    min = -50,
    max = 50,
    step = 1,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.fontOffsetX) or 0) or 0
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontOffsetX = tonumber(v) or 0
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.fontOffsetY = {
    type = "range",
    name = "Charge font offset Y",
    order = 62,
    min = -50,
    max = 50,
    step = 1,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.fontOffsetY) or 0) or 0
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.fontOffsetY = tonumber(v) or 0
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.font = {
    type = "select",
    dialogControl = "LSM30_Font",
    name = "Font",
    order = 63,
    values = function()
      return OptionsUtil.BuildFontValues(false, "Use theme default", "")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      if not cfg then return "FiraSans Heavy" end
      if cfg.kind == "duration" then
        return OptionsUtil.ResolveFontKey(cfg.durationFont)
      end
      return OptionsUtil.ResolveFontKey(cfg.font)
    end,
    set = function(_, key)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      if cfg.kind == "duration" then
        cfg.durationFont = (key ~= "") and key or nil
      else
        cfg.font = (key ~= "") and key or nil
      end
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.outline = {
    type = "select",
    name = "Font outline",
    order = 64,
    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      if not cfg then return "" end
      if cfg.kind == "duration" then
        return cfg.durationOutline or ""
      end
      return cfg.outline or ""
    end,
    set = function(_, key)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      if cfg.kind == "duration" then
        cfg.durationOutline = (key ~= "") and key or nil
      else
        cfg.outline = (key ~= "") and key or nil
      end
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.showDuration = {
    type = "toggle",
    name = "Enable indicator",
    order = 70,

    hidden = function()
      return IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.showDuration == true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.showDuration = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationAnchor = {
    type = "select",
    name = "Indicator position",
    order = 71,
    hidden = function()
      return IsDuration() or not (select(3, GetCfg()) and select(3, GetCfg()).showDuration == true)
    end,
    values = {
      ["TOP"] = "Bar above",
      ["BOTTOM"] = "Bar below",
      ["LEFT"] = "Icon left",
      ["RIGHT"] = "Icon right",
    },
    get = function()
      local API, root, cfg = GetCfg()
      return tostring((cfg and cfg.durationAnchor) or "BOTTOM"):upper()
    end,
    set = function(_, key)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationAnchor = tostring(key or "BOTTOM"):upper()
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationGap = {
    type = "range",
    name = "Spacing between icon and bar",
    order = 72,
    min = 0,
    max = 20,
    step = 1,

    hidden = function()
      if IsDuration() then
        return false
      end
      local API, root, cfg = GetCfg()
      return not (cfg and cfg.showDuration == true)
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.durationGap) or 2) or 2
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationGap = tonumber(v) or 2
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.hideDurationWhenMissing = {
    type = "toggle",
    name = "Hide when inactive",
    order = 73,
    hidden = function()
      if IsDuration() then
        return false
      end
      local API, root, cfg = GetCfg()
      return not (cfg and cfg.showDuration == true)
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.hideDurationWhenMissing ~= false or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.hideDurationWhenMissing = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationHeight = {
    type = "range",
    name = "Bar height",
    order = 74,
    min = 2,
    max = 40,
    step = 1,

    hidden = function()
      local API, root, cfg = GetCfg()
      if not cfg then return true end

      if cfg.kind == "duration" then
        local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
        return (anchor == "LEFT" or anchor == "RIGHT")
      end

      if cfg.showDuration ~= true then
        return true
      end

      local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
      return (anchor == "LEFT" or anchor == "RIGHT")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.durationHeight) or 10) or 10
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationHeight = tonumber(v) or 10
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationBarColor = {
    type = "color",
    name = "Bar color",
    order = 75,
    hasAlpha = true,

    hidden = function()
      local API, root, cfg = GetCfg()
      if not cfg then return true end

      if cfg.kind == "duration" then
        local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
        return (anchor == "LEFT" or anchor == "RIGHT")
      end

      if cfg.showDuration ~= true then
        return true
      end

      local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
      return (anchor == "LEFT" or anchor == "RIGHT")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      local c = cfg and cfg.durationBarColor or nil
      local r, g, b, a = 1, 1, 1, 1
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationBarColor = { r, g, b, a or 1 }
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationIconSize = {
    type = "range",
    name = "Icon size",
    order = 76,
    min = 8,
    max = 86,
    step = 1,

    hidden = function()
      local API, root, cfg = GetCfg()
      if not cfg then return true end

      if cfg.kind == "duration" then
        local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
        return not (anchor == "LEFT" or anchor == "RIGHT")
      end

      if cfg.showDuration ~= true then
        return true
      end

      local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
      return not (anchor == "LEFT" or anchor == "RIGHT")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      local fallback = cfg and (tonumber(cfg.height) or 10) or 10
      return tonumber((cfg and cfg.durationIconSize) or fallback) or fallback
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationIconSize = tonumber(v) or cfg.durationIconSize
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationIconBorderSize = {
    type = "range",
    name = "Icon border size",
    order = 77,
    min = 0,
    max = 12,
    step = 1,

    hidden = function()
      local API, root, cfg = GetCfg()
      if not cfg then return true end

      if cfg.kind == "duration" then
        local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
        return not (anchor == "LEFT" or anchor == "RIGHT")
      end

      if cfg.showDuration ~= true then
        return true
      end

      local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
      return not (anchor == "LEFT" or anchor == "RIGHT")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.durationIconBorderSize) or 0) or 0
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationIconBorderSize = tonumber(v) or 0
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationIconBorderColor = {
    type = "color",
    name = "Icon border color",
    order = 78,
    hasAlpha = true,

    hidden = function()
      local API, root, cfg = GetCfg()
      if not cfg then return true end

      if cfg.kind == "duration" then
        local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
        return not (anchor == "LEFT" or anchor == "RIGHT")
      end

      if cfg.showDuration ~= true then
        return true
      end

      local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
      return not (anchor == "LEFT" or anchor == "RIGHT")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      local c = cfg and cfg.durationIconBorderColor or nil
      local r, g, b, a = 0.20, 0.20, 0.20, 1.00
      if type(c) == "table" then
        r = tonumber(c[1]) or tonumber(c.r) or r
        g = tonumber(c[2]) or tonumber(c.g) or g
        b = tonumber(c[3]) or tonumber(c.b) or b
        a = tonumber(c[4]) or tonumber(c.a) or a
      end
      return r, g, b, a
    end,
    set = function(_, r, g, b, a)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationIconBorderColor = { r, g, b, a or 1 }
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationHideSpellIcon = {
    type = "toggle",
    name = "Hide spell icon",
    order = 79,

    hidden = function()
      local API, root, cfg = GetCfg()
      if not cfg then return true end

      if cfg.kind == "duration" then
        local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
        return not (anchor == "LEFT" or anchor == "RIGHT")
      end

      if cfg.showDuration ~= true then
        return true
      end

      local anchor = tostring(cfg.durationAnchor or "BOTTOM"):upper()
      return not (anchor == "LEFT" or anchor == "RIGHT")
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return cfg and cfg.durationHideSpellIcon == true or false
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationHideSpellIcon = not not v
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  args.durationCountFontSize = {
    type = "range",
    name = "Font size",
    order = 80,
    min = 0,
    max = 32,
    step = 1,

    hidden = function()
      return not IsDuration()
    end,
    get = function()
      local API, root, cfg = GetCfg()
      return tonumber((cfg and cfg.durationCountFontSize) or 0) or 0
    end,
    set = function(_, v)
      local API, root, cfg = GetCfg()
      if not cfg then return end
      cfg.durationCountFontSize = tonumber(v) or 0
      _PCM_RebuildBuffBarsRuntime()
    end,
  }

  return {
    general = {
      type = "group",
      name = "General",
      order = 10,
      inline = true,
      args = {
        enabled = args.enabled,
        auraTrackMode = args.auraTrackMode,
        durationSource = args.durationSource,
        maxStacks = args.maxStacks,
        hideViewerIcon = args.hideViewerIcon,
        deleteBar = args.deleteBar,
      },
    },
    specializationSpells = args.specializationSpells,
    icon = _PCM_BuildCustomIconGroup(GetCfg, _PCM_RebuildBuffBarsRuntime, select(3, GetCfg()).kind, 15),
    visibility = {
      type = "group",
      name = "Visibility",
      order = 20,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showOnlyWhenActive = args.showOnlyWhenActive,
        showSpellIconNextToBar = args.showSpellIconNextToBar,
        hideOutOfCombat = args.hideOutOfCombat,
        outOfCombatAlpha = args.outOfCombatAlpha,
      },
    },
    barLayout = {
      type = "group",
      name = "Bar Size & Layout",
      order = 30,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        width = args.width,
        height = args.height,
        barTexture = args.barTexture,
        orientation = args.orientation,
        barMode = args.barMode,
        fillDirection = args.fillDirection,
      },
    },
    barDesign = {
      type = "group",
      name = "Bar Design",
      order = 40,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        useClassColor = args.useClassColor,
        barColor = args.barColor,
        borderSize = args.borderSize,
        borderColor = args.borderColor,
        backgroundColor = args.backgroundColor,
      },
    },
    stackColors = {
      type = "group",
      name = "Stack color shifts",
      order = 45,
      inline = true,
      hidden = IsDuration,
      args = BuildStackColorThresholdArgs(),
    },
    whenActive = _PCM_BuildCustomBarBuffGlowGroup(
      GetCfg,
      _PCM_RebuildBuffBarsRuntime,
      "buff:" .. tostring(id),
      50
    ),
    fontSettings = {
      type = "group",
      name = "Font Settings",
      order = 60,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showText = args.showText,
        fontSize = args.fontSize,
        fontOffsetX = args.fontOffsetX,
        fontOffsetY = args.fontOffsetY,
        font = args.font,
        outline = args.outline,
      },
    },
    duration = {
      type = "group",
      name = "Duration indicator",
      order = 70,
      inline = true,
      hidden = IsButtonTracker,
      args = {
        showDuration = args.showDuration,
        durationHideIconFrame = args.durationHideIconFrame,
        durationAnchor = args.durationAnchor,
        durationGap = args.durationGap,
        hideDurationWhenMissing = args.hideDurationWhenMissing,
        durationHeight = args.durationHeight,
        durationBarColor = args.durationBarColor,
        durationIconSize = args.durationIconSize,
        durationIconBorderSize = args.durationIconBorderSize,
        durationIconBorderColor = args.durationIconBorderColor,
        durationHideSpellIcon = args.durationHideSpellIcon,
        durationCountFontSize = args.durationCountFontSize,
      },
    },
  }
end


local function _PCM_IsSpellBarLoaded(cfg)
  if type(cfg) ~= "table" or cfg.enabled == false then
    return false
  end

  Cooldowns:NormalizeSpecAssignments(cfg)

  local spellID = Cooldowns:GetTrackedSpellIDForCurrentSpec(cfg)
  if not spellID then
    return false
  end

  if cfg.forceShow == true then
    return true
  end

  return Cooldowns:DoesPlayerKnowSavedSpell(spellID) == true
end

local function _PCM_IsChargeCooldownBarLoaded(cfg)
  if type(cfg) ~= "table" or cfg.enabled == false then
    return false
  end

  Cooldowns:NormalizeSpecAssignments(cfg)

  local spellID = Cooldowns:GetTrackedSpellIDForCurrentSpec(cfg)
  if not spellID then
    return false
  end

  return Cooldowns:DoesPlayerKnowSavedSpell(spellID, true) == true
end

local function _PCM_IsBuffBarLoaded(cfg)
  if type(cfg) ~= "table" or cfg.enabled == false then
    return false
  end

  Cooldowns:NormalizeSpecAssignments(cfg)
  return ns.Modules.PCM_BB.IsTrackedSpellAvailable(cfg) == true
end

local function _PCM_SortedCustomBarIds(root)
  local ids = {}
  for id in pairs(root or {}) do
    if type(id) == "number" or type(id) == "string" then
      ids[#ids + 1] = id
    end
  end

  table.sort(ids, function(a, b)
    local ea = root[a]
    local eb = root[b]
    local la = Cooldowns:GetCustomBarDisplayName(ea)
    local lb = Cooldowns:GetCustomBarDisplayName(eb)
    if la == lb then
      return tostring(a) < tostring(b)
    end
    return la < lb
  end)

  return ids
end


_PCM_BuildCustomBarsTreeNodes = function(buildLeaves)
  local out = {}
  local unavailableArgs = {
    help = {
      type = "description",
      name = "These trackers are disabled, unavailable in the current specialization, or not enabled for this specialization.",
      order = 1,
    },
  }

  local _, _, spellRoot, chargeRoot, stackRoot = _PCM_GetCustomBarsRootLists()

  local loadedOrder = 2
  local unavailableOrder = 2
  local unavailableCount = 0

  local function AddNode(kind, id, cfg, loaded, buildArgs)
    local key = kind .. ":" .. tostring(id)
    local name = _PCM_GetCustomBarNodeLabel(kind, id, cfg)

    if not loaded then
      name = "|cff808080" .. name .. "|r"
    end

    local activePath = ns._PUIActiveOptionsPath or {}
    local selectedKey = activePath[3] == "__disabledNotLoaded" and activePath[4] or activePath[3]
    local nodeArgs = buildLeaves ~= false and selectedKey == key
      and Options:BuildSections(buildArgs(id), { customTracker = true, auraTracker = cfg.kind == "duration" or cfg.kind == "stack" }) or {}

    local node = {
      type = "group",
      name = name,
      childGroups = "tab",
      arg = { puiSingleRowTabs = true },
      args = nodeArgs,
    }

    if loaded then
      node.order = loadedOrder
      loadedOrder = loadedOrder + 1
      out[key] = node
    else
      node.order = unavailableOrder
      unavailableOrder = unavailableOrder + 1
      unavailableArgs[key] = node
      unavailableCount = unavailableCount + 1
    end
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(spellRoot)) do
    AddNode("spell", id, spellRoot[id], _PCM_IsSpellBarLoaded(spellRoot[id]), _PCM_BuildSpellBarLeafArgs)
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(chargeRoot)) do
    AddNode("chargeSpell", id, chargeRoot[id], _PCM_IsChargeCooldownBarLoaded(chargeRoot[id]), _PCM_BuildChargeCooldownBarLeafArgs)
  end

  for _, id in ipairs(_PCM_SortedCustomBarIds(stackRoot)) do
    AddNode("bb", id, stackRoot[id], _PCM_IsBuffBarLoaded(stackRoot[id]), _PCM_BuildBuffBarLeafArgs)
  end

  if unavailableCount > 0 then
    out.__disabledNotLoaded = {
      type = "group",
      name = "Unavailable trackers",
      order = loadedOrder,
      childGroups = "tree",
      args = unavailableArgs,
    }
  end

  if loadedOrder == 2 and unavailableCount == 0 then
    out.__empty = {
      type = "group",
      name = "No custom trackers yet",
      order = 1,
      args = {
        help = {
          type = "description",
          name = "Click Create custom tracker to begin.",
          order = 1,
        },
      },
    }
  end

  return out
end

_PCM_RefreshCustomBarsOptionsTree = function()
  wipe(_PCMValueCache)
  Addon:InvalidateOptionsRender("CooldownManager")
end

function ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange()
  local activePath = ns._PUIActiveOptionsPath
  if type(activePath) ~= "table"
    or activePath[1] ~= "CooldownManager"
    or activePath[2] ~= "customTrackers"
  then
    _PCM_RefreshCustomBarsOptionsTree()
    _PCM_RefreshPreview()
    return
  end

  local targetKey = activePath[#activePath]
  if targetKey == "customTrackers" or targetKey == "__disabledNotLoaded" then
    targetKey = nil
  end

  _PCM_RefreshCustomTrackerOptions(targetKey)
  _PCM_RefreshPreview()
end

local function _PCM_BuildCustomBarsManagerArgs(buildContent)
  local args = {}
  local _, API = _PCM_GetCustomBarsRootLists()

  if buildContent ~= false then
    args.create_controls = {
      type = "group",
      name = "Create custom tracker",
      inline = true,
      order = 1,
      args = {
        description = {
          type = "description",
          name = "Build a button or bar in a guided setup with a live state preview.",
          order = 1,
        },
        createButton = {
          type = "execute",
          name = function()
            return ns.PCMCustomTrackerInstaller:HasDraft()
              and "Resume custom tracker" or "Create custom tracker"
          end,
          desc = "Open the guided tracker installer.",
          order = 2,
          width = 1.5,
          func = function()
            ns.PCMCustomTrackerInstaller:Open()
          end,
        },
      },
    }
  end

  local barArgs = _PCM_BuildCustomBarsTreeNodes(buildContent ~= false)
  for key, value in pairs(barArgs) do
    args[key] = value
  end

  return args
end


local _PCM_BuildConsumablesTabArgs
local _PCM_BuildDeveloperTabArgs

local PCM_CONSUMABLE_TRACKER_VALUE = "__PUI_PCM_CONSUMABLE_TRACKER"
local PCM_CREATE_GROUP_VALUE = "__PUI_SEPARATOR_BEFORE__PCM_CREATE_GROUP"

local function _PCM_GetGroupValues(kind, record)
  local values = {}
  local groups = ns.PCMGroupManager:GetGroups()
  if record.viewerKey == "ConsumableTracker" then
    values[PCM_CONSUMABLE_TRACKER_VALUE] = "Consumable Tracker"
  end
  for index = 1, #groups.order do
    local groupID = groups.order[index]
    local group = groups.byID[groupID]
    if group
      and group.kind == kind
      and (group.isDefault ~= true
        or record.viewerKey == "ConsumableTracker"
        or group.defaultViewerKey == record.viewerKey)
    then
      values[groupID] = group.name
    end
  end
  values[PCM_CREATE_GROUP_VALUE] = "Create new group"
  return values
end

local function _PCM_GetGroupSorting(kind, record)
  local sorting = {}
  local groups = ns.PCMGroupManager:GetGroups()
  if record.viewerKey == "ConsumableTracker" then
    sorting[#sorting + 1] = PCM_CONSUMABLE_TRACKER_VALUE
  end
  for index = 1, #groups.order do
    local groupID = groups.order[index]
    local group = groups.byID[groupID]
    if group
      and group.kind == kind
      and (group.isDefault ~= true
        or record.viewerKey == "ConsumableTracker"
        or group.defaultViewerKey == record.viewerKey)
    then
      sorting[#sorting + 1] = groupID
    end
  end
  sorting[#sorting + 1] = PCM_CREATE_GROUP_VALUE
  return sorting
end

local function _PCM_IsGroupStructureLocked()
  return ns.PCMGroupManager:IsStructureLocked()
end

local function _PCM_AddEntryCueGlowOptions(args, viewerKey, entry, order)
  local function Refresh()
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
  end

  local function GetSpellID()
    return IconSettings:GetField(entry, "appearance", "cueGlowSpellID")
  end

  local function SetSpellID(spellID)
    IconSettings:SetField(entry, "appearance", "cueGlowSpellID", spellID)
    Refresh()
  end

  -- A buff entered by ID can be missing from the Cooldown Manager list.
  local function GetUnlistedKey(values)
    local spellID = GetSpellID()
    local key = spellID and tostring(spellID)
    return key and not values[key] and key or nil
  end

  args.cueGlowSpell = {
    type = "select",
    name = "Glow while a buff is active",
    desc = "Glows while you have this buff. Buffs not currently shown in the Cooldown Manager are grey.",
    order = order,
    values = function()
      local values = CopyTable((_PCM_GetCustomBarSpellList("aura")))
      values.none = "None"
      local key = GetUnlistedKey(values)
      if key then
        values[key] = (C_Spell.GetSpellName(tonumber(key)) or "Spell") .. " (" .. key .. ")"
      end
      return values
    end,
    sorting = function()
      local values, sorting = _PCM_GetCustomBarSpellList("aura")
      local key = GetUnlistedKey(values)
      if key then
        sorting = CopyTable(sorting)
        table.insert(sorting, 2, key)
      end
      return sorting
    end,
    get = function()
      local spellID = GetSpellID()
      return spellID and tostring(spellID) or "none"
    end,
    set = function(_, value)
      SetSpellID(value ~= "none" and tonumber(value) or nil)
    end,
  }
  args.cueGlowSpellID = {
    type = "input",
    name = "Buff spell ID",
    desc = "For a buff that is not in the list. Leave empty for no glow.",
    order = order + 0.1,
    validate = function(_, value)
      if value == nil or value == "" then
        return true
      end
      local spellID = tonumber(value)
      if not spellID or spellID <= 0 or spellID ~= math.floor(spellID) then
        return "Enter a whole spell ID."
      end
      return C_Spell.GetSpellName(spellID) and true or "Spell not found. Check the spell ID."
    end,
    get = function()
      local spellID = GetSpellID()
      return spellID and tostring(spellID) or ""
    end,
    set = function(_, value)
      SetSpellID(tonumber(value))
    end,
  }
  _PCM_AddCueGlowOptions(args, order + 0.2, {
    shared = DB.GetViewerCueGlowDB(viewerKey),
    sharedLabel = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
    Get = function(key) return IconSettings:GetField(entry, "appearance", key) end,
    Set = function(key, value) IconSettings:SetField(entry, "appearance", key, value) end,
    Refresh = Refresh,
    IsHidden = function() return GetSpellID() == nil end,
  })
end

local function _PCM_BuildGroupEntryArgs(groupID, record, order)
  local entry = record.entry
  local recordKey = entry.catalogKey
  local kind = record.viewerKey == "BuffBarCooldownViewer" and "BAR" or "ICON"
  local groupData = ns.PCMGroupManager:GetGroups().byID[groupID]
  local groupManager = ns.PCMGroupManager
  local placementArgs = {
    group = {
      type = "select",
      name = "Group",
      order = 1,
      values = function()
        return _PCM_GetGroupValues(kind, record)
      end,
      sorting = function()
        return _PCM_GetGroupSorting(kind, record)
      end,
      get = function()
        return record.__puiPCMGroupID
      end,
      disabled = _PCM_IsGroupStructureLocked,
      set = function(_, value)
        if record.viewerKey == "ConsumableTracker" and value == PCM_CONSUMABLE_TRACKER_VALUE then
          if ns.PCMGroupManager:ClearRecordAssignment(recordKey) then
            Cooldowns:ConsumableTracker_Rebuild()
          end
          return
        end
        if value == PCM_CREATE_GROUP_VALUE then
          if ns.PCMGroupManager:CreateGroupForRecord(recordKey) and record.viewerKey == "ConsumableTracker" then
            Cooldowns:ConsumableTracker_Rebuild()
          end
          return
        end
        if ns.PCMGroupManager:MoveRecord(recordKey, value) and record.viewerKey == "ConsumableTracker" then
          Cooldowns:ConsumableTracker_Rebuild()
        end
      end,
    },
  }

  if not groupManager:CanReorderRecord(groupData, record) then
    placementArgs.orderSource = {
      type = "description",
      name = record.viewerKey == "ConsumableTracker"
        and "Consumables are placed after Blizzard entries. Use Order under Consumables to arrange them."
        or "Order follows Blizzard Cooldown Manager. Reorder this entry in /cdm.",
      order = 2,
    }
  else
    placementArgs.moveStatus = {
      type = "description",
      order = 4,
      hidden = function()
        local group = groupManager:GetActiveGroup(groupID)
        local secondRecord = group and group.records[2]
        return not _PCM_IsGroupStructureLocked() and secondRecord
          and (not groupData.isDefault or secondRecord.viewerKey == record.viewerKey)
      end,
      name = function()
        if _PCM_IsGroupStructureLocked() then
          return "Icon order is locked while the game restricts addon access."
        end
        return "Add another entry to this group to change the order."
      end,
    }
    local previousLabel, nextLabel = groupManager:GetOrderDirections(groupData)
    placementArgs.moveUp = {
      type = "execute",
      name = previousLabel,
      order = 2,
      disabled = function()
        return order <= 1 or _PCM_IsGroupStructureLocked()
      end,
      func = function()
        ns.PCMGroupManager:MoveRecord(recordKey, groupID, order - 1)
      end,
    }
    placementArgs.moveDown = {
      type = "execute",
      name = nextLabel,
      order = 3,
      disabled = function()
        local group = groupManager:GetActiveGroup(groupID)
        local nextRecord = group and group.records[order + 1]
        return _PCM_IsGroupStructureLocked() or not nextRecord
          or (groupData.isDefault and nextRecord.viewerKey ~= record.viewerKey)
      end,
      func = function()
        ns.PCMGroupManager:MoveRecord(recordKey, groupID, order + 1)
      end,
    }
  end

  local args = {
    placement = {
      type = "group",
      name = "Placement",
      order = 1,
      inline = true,
      args = placementArgs,
    },
  }

  if record.viewerKey == "ConsumableTracker" then
    args.description = {
      type = "description",
      name = "Timer and appearance use Items & racials settings. Layout uses this group.",
      order = 10,
    }
    args.editItem = {
      type = "execute",
      name = "Edit item settings",
      order = 11,
      func = function()
        local definitions = Cooldowns:GetConsumableTrackerDefinitions()
        for index = 1, #definitions do
          local definition = definitions[index]
          if Cooldowns:GetConsumableTrackerRecordKey(definition.key) == recordKey then
            Options.itemReturnPath = { "CooldownManager", "groups", groupID, "entries", recordKey }
            _PCM_NavigateAfterAceExecute({ "CooldownManager", "consumables", "slots", definition.key })
            return
          end
        end
      end,
    }
  elseif kind == "ICON" then
    local appearanceArgs = _PCM_BuildIconOverrideArgs(record.viewerKey, entry)
    for key, option in pairs(appearanceArgs) do
      option.order = (tonumber(option.order) or 0) + 10
      args[key] = option
    end
  else
    args.description = {
      type = "description",
      name = "This bar uses the appearance settings of its Buff Bar group. Only the glow for a chosen buff is set here.",
      order = 10,
    }
  end
  if record.viewerKey ~= "ConsumableTracker" then
    _PCM_AddEntryCueGlowOptions(args, record.viewerKey, entry, 200)
  end
  if kind == "ICON" and record.viewerKey ~= "ConsumableTracker" then
    local inheritedValues = {
      swipeSource = function()
        local _, swipe = GetViewerSwipeDB(GetPCMRoot(), record.viewerKey)
        return swipe.forceCooldownSwipe == true and "Disabled" or "Enabled"
      end,
      swipeShow = function()
        local _, swipe = GetViewerSwipeDB(GetPCMRoot(), record.viewerKey)
        return swipe[entry.settingsFamily == "buff" and "duration" or "cooldown"] ~= false
      end,
      durationSwipe = function()
        local _, swipe = GetViewerSwipeDB(GetPCMRoot(), record.viewerKey)
        return swipe.duration ~= false
      end,
      swipeGCD = function()
        local _, swipe = GetViewerSwipeDB(GetPCMRoot(), record.viewerKey)
        return swipe.gcd ~= false
      end,
      cooldownShow = function()
        if entry.settingsFamily == "buff" then return Cooldowns:GetDurationCountEnabled(record.viewerKey) end
        return Cooldowns:GetCooldownCountEnabled(record.viewerKey)
      end,
      durationText = function() return Cooldowns:GetDurationCountEnabled(record.viewerKey) end,
      chargeShow = function()
        if entry.settingsFamily == "buff" then return Cooldowns:GetBuffCountEnabled(record.viewerKey) end
        return IconSettings:GetInheritedCountVisibility(entry, Cooldowns:GetChargeCountEnabled(record.viewerKey))
      end,
      keybindShow = function() return Cooldowns:GetKeybindTextEnabled(record.viewerKey) end,
    }
    for key, resolveValue in pairs(inheritedValues) do
      local option = args[key]
      if option then
        if key ~= "swipeSource" then
          local source = key == "chargeShow" and ns.ResourceSettings:GetCooldownCountResourceKey(entry)
            and "resource" or ICON_SETTING_SOURCES[record.viewerKey]
          option.desc = (option.desc and option.desc .. "\n\n" or "")
            .. "Use " .. source .. " settings to follow its current Show or Hide choice."
        end
        local values = option.values
        option.values = function()
          local effective = resolveValue()
          local source = key == "chargeShow" and ns.ResourceSettings:GetCooldownCountResourceKey(entry)
            and "resource" or ICON_SETTING_SOURCES[record.viewerKey]
          values[ICON_INHERIT] = "Use " .. source .. " settings ("
            .. (type(effective) == "boolean" and (effective and "Show" or "Hide") or effective) .. ")"
          return values
        end
      end
    end
    args.inheritance = {
      type = "description",
      order = 4,
      name = function()
        local source = IconSettings:GetField(entry, "swipe", "source")
        local _, swipe = GetViewerSwipeDB(GetPCMRoot(), record.viewerKey)
        local effective = source or (swipe.forceCooldownSwipe == true and "COOLDOWN" or "AUTOMATIC")
        local owner = source and "This icon" or ICON_SETTING_SOURCES[record.viewerKey] .. " settings"
        local countSource = ns.ResourceSettings:GetCooldownCountResourceKey(entry)
          and "resource settings" or ICON_SETTING_SOURCES[record.viewerKey] .. " settings"
        return "Buff duration timer: " .. (effective == "COOLDOWN" and "Disabled" or "Enabled")
          .. " (" .. owner .. "). Text and timers use " .. ICON_SETTING_SOURCES[record.viewerKey]
          .. " settings; counts use " .. countSource .. ". Layout uses this group."
      end,
    }
    args.inheritedTimer = {
      type = "execute",
      name = "Reset timer overrides",
      desc = "Clears this icon's duration timer, swipe visibility and countdown overrides. Uses shared timer settings; swipe colors, edges, direction, fonts and appearance stay unchanged.",
      order = 70,
      func = function()
        for _, field in ipairs({ "source", "show", "showDuration", "showGCD" }) do
          IconSettings:SetField(entry, "swipe", field, nil)
        end
        for _, field in ipairs({ "show", "durationShow", "rechargeShow" }) do
          IconSettings:SetField(entry, "cooldown", field, nil)
        end
        Cooldowns:RefreshIndividualIconSettings(record.viewerKey)
      end,
    }
    args.editInherited = {
      type = "execute",
      name = "Edit " .. ICON_SETTING_SOURCES[record.viewerKey] .. " timer settings",
      order = 5,
      func = function()
        local groupIDs = {
          EssentialCooldownViewer = "essential", UtilityCooldownViewer = "utility",
          BuffIconCooldownViewer = "buff-icons",
        }
        _PCM_NavigateAfterAceExecute({ "CooldownManager", "groups", groupIDs[record.viewerKey], "timer" })
      end,
    }
  end
  return Options:BuildSections(args)
end

local function _PCM_BuildCustomGroupSettings(groupID, group)
  group.layout = type(group.layout) == "table" and group.layout or {}
  local layout = group.layout
  local args = {
    name = {
      type = "input",
      name = "Group name",
      order = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return group.name end,
      set = function(_, value) ns.PCMGroupManager:RenameGroup(groupID, value) end,
    },
  }

  if group.kind == "ICON" then
    args.iconSize = {
      type = "range",
      name = "Icon size",
      order = 10,
      min = 8,
      max = 96,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.iconSize or 36 end,
      set = function(_, value) layout.iconSize = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.spacing = {
      type = "range",
      name = "Spacing",
      order = 11,
      min = -20,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.spacing or 2 end,
      set = function(_, value) layout.spacing = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.columns = {
      type = "range",
      name = "Icons per row",
      order = 12,
      min = 0,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.columns or 0 end,
      set = function(_, value) layout.columns = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.growth = {
      type = "select",
      name = "Horizontal growth",
      order = 13,
      values = { LEFT = "Left", CENTER = "Centered", RIGHT = "Right" },
      sorting = { "LEFT", "CENTER", "RIGHT" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.growth or "CENTER" end,
      set = function(_, value) layout.growth = value ns.PCMGroupManager:RequestLayout() end,
    }
    args.rowGrowth = {
      type = "select",
      name = "Row growth",
      order = 14,
      values = { UP = "Up", DOWN = "Down" },
      sorting = { "UP", "DOWN" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.rowGrowth or "DOWN" end,
      set = function(_, value) layout.rowGrowth = value ns.PCMGroupManager:RequestLayout() end,
    }
  else
    args.width = {
      type = "range",
      name = "Bar width",
      order = 10,
      min = 120,
      max = 500,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.width or 250 end,
      set = function(_, value) layout.width = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.height = {
      type = "range",
      name = "Bar height",
      order = 11,
      min = 8,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.height or 20 end,
      set = function(_, value) layout.height = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.spacing = {
      type = "range",
      name = "Bar spacing",
      order = 12,
      min = -20,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.rowSpacing or 1 end,
      set = function(_, value) layout.rowSpacing = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.layoutMode = {
      type = "select",
      name = "Bar layout",
      order = 13,
      values = { FIXED = "Fixed positions", GROW = "Grow active bars" },
      sorting = { "FIXED", "GROW" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.layoutMode == "GROW" and "GROW" or "FIXED" end,
      set = function(_, value)
        layout.layoutMode = value
        ns.PCMGroupManager:RequestLayout()
      end,
    }
    args.growthDirection = {
      type = "select",
      name = "Grow from",
      order = 14,
      hidden = function() return layout.layoutMode ~= "GROW" end,
      values = function()
        if layout.orientation == "VERTICAL" then
          return { RIGHT = "Left", LEFT = "Right" }
        end
        return { DOWN = "Top", UP = "Bottom" }
      end,
      sorting = function()
        return layout.orientation == "VERTICAL" and { "RIGHT", "LEFT" } or { "DOWN", "UP" }
      end,
      disabled = _PCM_IsGroupStructureLocked,
      get = function()
        if layout.orientation == "VERTICAL" then
          return layout.growthDirection == "LEFT" and "LEFT" or "RIGHT"
        end
        return layout.growthDirection == "UP" and "UP" or "DOWN"
      end,
      set = function(_, value)
        layout.growthDirection = value
        ns.PCMGroupManager:RequestLayout()
      end,
    }
  end

  args.delete = {
    type = "execute",
    name = "Delete group",
    order = 100,
    confirm = true,
    disabled = _PCM_IsGroupStructureLocked,
    func = function() ns.PCMGroupManager:DeleteGroup(groupID) end,
  }
  return args
end

local function _PCM_BuildDefaultGroupSettings(group)
  local viewerKey = group.defaultViewerKey
  local args
  if viewerKey == "EssentialCooldownViewer" then
    args = _PCM_BuildEssentialTabArgs()
  elseif viewerKey == "UtilityCooldownViewer" then
    args = _PCM_BuildCooldownViewerTreeArgs(GetPCMRoot(), viewerKey, "Utility", {
      effectsKey = "utility",
      fontLabelPrefix = "Utility",
      splitFonts = true,
      showIconBorder = true,
    }, {
      { key = "glow", name = "Glow", args = _PCM_BuildEssentialGlowArgs(GetPCMRoot()) },
    })
  elseif viewerKey == "BuffIconCooldownViewer" then
    args = _PCM_BuildBuffIconsTabArgs()
    args.timer = {
      type = "group", name = "Timer", order = 15,
      args = {
        swipeDuration = {
          type = "toggle", name = "Show duration swipe", order = 1,
          get = function() return DB.GetViewerSwipeDB(viewerKey).duration ~= false end,
          set = function(_, value)
            DB.GetViewerSwipeDB(viewerKey).duration = value == true
            _PCM_RefreshBuffIconViewer(viewerKey)
          end,
        },
        countDuration = {
          type = "toggle", name = "Show duration countdown", order = 2,
          get = function() return Cooldowns:GetDurationCountEnabled(viewerKey) end,
          set = function(_, value) Cooldowns:SetDurationCountEnabled(viewerKey, value == true) end,
        },
      },
    }
  else
    args = _PCM_BuildBuffBarsTabArgs()
  end
  args.glow = args.glow or { type = "group", name = "Glow", order = 50, args = {} }
  _PCM_AddViewerRefreshGlowOptions(args.glow.args, viewerKey, 20)
  _PCM_AddViewerCueGlowOptions(args.glow.args, viewerKey, 30)
  args.tracking = args.tracking or { type = "group", name = "Tracking", order = 1, args = {} }
  args.tracking.args.arrangeWith = {
    type = "select", name = "Arrange with", order = 8,
    desc = "Choose PleebUI to rearrange entries in the preview.",
    values = { BLIZZARD = "Blizzard Cooldown Manager", PLEEBUI = "PleebUI" },
    sorting = { "BLIZZARD", "PLEEBUI" },
    disabled = _PCM_IsGroupStructureLocked,
    get = function() return group.arrangeWithPleebUI and "PLEEBUI" or "BLIZZARD" end,
    set = function(_, value)
      ns.PCMGroupManager:SetDefaultArrangement(group.id, value == "PLEEBUI")
    end,
  }
  args.tracking.args.nativeTracking = {
    type = "execute", name = "Edit tracked spells", order = 10,
    desc = "Open Blizzard's tracking and reminder sound settings.",
    disabled = InCombatLockdown,
    func = function() _G.CooldownViewerSettings:ShowUIPanel(false) end,
  }
  return args
end

local function _PCM_BuildGroupNode(groupID, group, order, buildContent, activePath)
  local settingsArgs = {}
  if buildContent then
    settingsArgs = group.isDefault
      and _PCM_BuildDefaultGroupSettings(group)
      or _PCM_BuildCustomGroupSettings(groupID, group)
  end

  local args = Options:BuildSections(settingsArgs, { buffBars = group.defaultViewerKey == "BuffBarCooldownViewer" })

  local activeGroup = ns.PCMGroupManager:GetActiveGroup(groupID)
  local records = activeGroup and activeGroup.records or {}
  local entryArgs = {}
  local selectedKey = activePath and activePath[5]
  local firstKey
  for index = 1, #records do
    local record = records[index]
    local entry = record.entry
    firstKey = firstKey or entry.catalogKey
    entryArgs[entry.catalogKey] = {
      type = "group",
      name = "|T" .. tostring(entry.texture or 134400) .. ":16:16:0:0|t " .. tostring(entry.name),
      order = index + 10,
      childGroups = "tab",
      arg = { puiSingleRowTabs = true },
      args = buildContent and activePath[4] == "entries"
        and (selectedKey == entry.catalogKey or not selectedKey and firstKey == entry.catalogKey)
        and _PCM_BuildGroupEntryArgs(groupID, record, index) or {},
    }
  end
  if buildContent then
    entryArgs.summary = {
      type = "description", order = 2,
      name = firstKey and "Select a spell or item to override its settings."
        or "This group has no entries. Add tracking in /cdm or move an entry into this group.",
    }
  end
  args.entries = {
    type = "group", name = "Icon Overrides", order = 80, childGroups = "select", args = entryArgs,
  }

  return {
    type = "group",
    name = group.name,
    order = order,
    childGroups = "tab",
    arg = { puiSingleRowTabs = true },
    args = args,
  }
end

local function _PCM_BuildUnifiedManagerArgs(activeKey, activePath)
  local overviewArgs = {}
  local groups = ns.PCMGroupManager:GetGroups()
  local function CreateGroupArgs()
    return {
      createIconGroup = {
        type = "execute", name = "Create icon group", order = 2,
        func = function() ns.PCMGroupManager:CreateGroup("ICON") end,
      },
      createBarGroup = {
        type = "execute", name = "Create bar group", order = 3,
        func = function() ns.PCMGroupManager:CreateGroup("BAR") end,
      },
    }
  end
  if activeKey == "overview" then
    overviewArgs = CreateGroupArgs()
    overviewArgs.addon = {
      type = "group", name = function() return "" end, inline = true, order = -10,
      arg = { puiExplicit = true },
      args = {
        disableAddon = {
          type = "execute", name = "Disable addon and reload", order = 1,
          desc = "Disable Cooldown Manager for this profile and reload the UI. Your settings are kept.",
          disabled = InCombatLockdown,
          func = function() Addon:SetCooldownManagerAddonEnabled(false) end,
        },
      },
    }
    overviewArgs.enabled = {
      type = "toggle", name = "Enable Cooldown Manager", order = 1,
      disabled = InCombatLockdown,
      get = function() return Cooldowns:IsModuleEnabledByUser() end,
      set = function(_, value)
        if Cooldowns:SetModuleEnabled(value == true) then
          ns.PCMHooks.RefreshRuntimeState()
        end
      end,
    }
    overviewArgs.addTracker = {
      type = "execute", name = "Add tracker", order = 4,
      func = function() ns.PCMCustomTrackerInstaller:Open() end,
    }
    overviewArgs.editLayout = {
      type = "execute", name = "Open layout", order = 5,
      disabled = InCombatLockdown,
      func = function() Addon:SetEditMode(true) end,
    }
    overviewArgs.summary = {
      type = "description", order = 6,
      name = function()
        local _, _, spellRoot, chargeRoot, auraRoot = _PCM_GetCustomBarsRootLists()
        local trackers, enabledTrackers = 0, 0
        for _, root in ipairs({ spellRoot, chargeRoot, auraRoot }) do
          for _, config in pairs(root) do
            if type(config) == "table" then
              trackers = trackers + 1
              if config.enabled ~= false then enabledTrackers = enabledTrackers + 1 end
            end
          end
        end
        return tostring(#groups.order) .. " groups | " .. tostring(trackers) .. " custom trackers ("
          .. tostring(enabledTrackers) .. " enabled) | Items & racials "
          .. (DB.GetConsumableTrackerDB().enabled == true and "enabled" or "disabled")
      end,
    }
    overviewArgs.groups = {
      type = "group", name = "Your groups", inline = true, order = 10, args = {},
    }
    for index = 1, #groups.order do
      local groupID = groups.order[index]
      local group = groups.byID[groupID]
      local activeGroup = ns.PCMGroupManager:GetActiveGroup(groupID)
      overviewArgs.groups.args[groupID] = {
        type = "execute", order = index,
        name = group.name .. " (" .. tostring(activeGroup and #activeGroup.records or 0) .. " entries)",
        func = function() _PCM_NavigateAfterAceExecute({ "CooldownManager", "groups", groupID }) end,
      }
    end
    overviewArgs.items = {
      type = "execute", name = "Edit items & racials", order = 11,
      func = function() _PCM_NavigateAfterAceExecute({ "CooldownManager", "consumables" }) end,
    }
    overviewArgs.trackers = {
      type = "execute", name = "Edit custom trackers", order = 12,
      func = function() _PCM_NavigateAfterAceExecute({ "CooldownManager", "customTrackers" }) end,
    }
    overviewArgs.information = {
      type = "description", order = 20,
      name = "Choose how to arrange each default group in Groups. Use /cdm to manage Blizzard tracking and reminder sounds.",
    }
  end

  local args = {
    overview = {
      type = "group",
      name = "Overview",
      order = 1,
      args = overviewArgs,
    },
  }

  local groupArgs = activeKey == "groups" and CreateGroupArgs() or {}
  for index = 1, #groups.order do
    local groupID = groups.order[index]
    local group = groups.byID[groupID]
    if group then
      groupArgs[groupID] = _PCM_BuildGroupNode(
        groupID,
        group,
        index + 10,
        activeKey == "groups" and activePath[3] == groupID,
        activePath
      )
    end
  end
  args.groups = {
    type = "group", name = "Groups", order = 10, childGroups = "tree", args = groupArgs,
  }

  args.customTrackers = {
    type = "group",
    name = "Custom trackers",
    order = 1000,
    childGroups = "tree",
    args = _PCM_BuildCustomBarsManagerArgs(activeKey == "customTrackers"),
  }
  args.consumables = {
    type = "group",
    name = "Items & racials",
    order = 1010,
    childGroups = "tab",
    arg = { puiSingleRowTabs = true },
    args = activeKey == "consumables" and _PCM_BuildConsumablesTabArgs() or {},
  }
  args.advanced = {
    type = "group",
    name = "Advanced",
    order = 1020,
    args = activeKey == "advanced" and _PCM_BuildDeveloperTabArgs() or {},
  }
  if activeKey == "advanced" then
    args.advanced.args.resetGroups = {
      type = "execute", name = "Reset groups and assignments", order = 100, confirm = true,
      desc = "Deletes custom groups and restores default group assignments.",
      confirmText = "Delete custom groups and restore default group assignments?",
      disabled = _PCM_IsGroupStructureLocked,
      func = function() ns.PCMGroupManager:ResetGroups() end,
    }
  end
  return args
end


_PCM_BuildConsumablesTabArgs = function()
  local function GetCfg()
    return DB.GetConsumableTrackerDB()
  end

  local function Rebuild()
    Cooldowns:ConsumableTracker_Rebuild()
  end

  local function SetSlotOrder(slotKey, value)
    local cfg = GetCfg()
    local slot = cfg.slots[slotKey]
    local newOrder = math.floor(tonumber(value) or slot.order or 1)
    local oldOrder = slot.order

    for otherKey, otherSlot in pairs(cfg.slots) do
      if otherKey ~= slotKey and otherSlot.order == newOrder then
        otherSlot.order = oldOrder
        break
      end
    end

    slot.order = newOrder
    Rebuild()
  end

  local args = {
    general = {
      type = "group",
      name = "Tracker",
      order = 10,
      inline = true,
      args = {
        enabled = {
          type = "toggle",
          name = "Enable tracker",
          order = 1,
          get = function() return GetCfg().enabled == true end,
          set = function(_, value) Cooldowns:SetConsumableTrackerEnabled(value) end,
        },
        combatOnly = {
          type = "toggle",
          name = "Only show in combat",
          order = 2,
          get = function() return GetCfg().combatOnly == true end,
          set = function(_, value) GetCfg().combatOnly = value == true Rebuild() end,
        },
        countVisibility = {
          type = "select",
          name = "Show counts",
          order = 3,
          values = {
            ALWAYS = "Always",
            OOC = "Out of combat",
            NEVER = "Never",
          },
          get = function() return GetCfg().countVisibility end,
          set = function(_, value) GetCfg().countVisibility = value Rebuild() end,
        },
        showItemQuality = {
          type = "toggle",
          name = "Show item quality",
          desc = "Show the crafted quality rank on tracked potions.",
          order = 4,
          get = function() return GetCfg().showItemQuality == true end,
          set = function(_, value) GetCfg().showItemQuality = value == true Rebuild() end,
        },
        showKeybinds = {
          type = "toggle",
          name = "Show keybinds",
          order = 5,
          get = function() return GetCfg().showKeybinds == true end,
          set = function(_, value)
            GetCfg().showKeybinds = value == true
            Cooldowns:_Keybinds_Enable()
            Rebuild()
          end,
        },
        showTooltips = {
          type = "toggle",
          name = "Show tooltips",
          order = 6,
          get = function() return GetCfg().showTooltips == true end,
          set = function(_, value) GetCfg().showTooltips = value == true Rebuild() end,
        },
        showCooldownText = {
          type = "toggle",
          name = "Show cooldown countdown",
          order = 7,
          get = function() return GetCfg().showCooldownText == true end,
          set = function(_, value) GetCfg().showCooldownText = value == true Rebuild() end,
        },
      },
    },
    trinkets = {
      type = "group",
      name = "Trinkets",
      order = 15,
      inline = true,
      args = {
        onlyOnUseTrinkets = {
          type = "toggle",
          name = "Only show on-use trinkets",
          desc = "Hide passive and proc trinkets.",
          order = 1,
          get = function() return GetCfg().onlyOnUseTrinkets == true end,
          set = function(_, value) GetCfg().onlyOnUseTrinkets = value == true Rebuild() end,
        },
      },
    },
    timer = {
      type = "group",
      name = "Timer",
      order = 16,
      inline = true,
      args = {
        timerDisplay = {
          type = "toggle",
          name = "Enable buff duration timer",
          desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
          order = 1,
          get = function() return GetCfg().timerSource ~= "COOLDOWN" end,
          set = function(_, value) GetCfg().timerSource = value == true and "AUTOMATIC" or "COOLDOWN" Rebuild() end,
        },
        showDurationSwipe = {
          type = "toggle",
          name = "Show duration swipe",
          order = 3,
          disabled = function() return GetCfg().timerSource == "COOLDOWN" end,
          get = function() return GetCfg().showDurationSwipe == true end,
          set = function(_, value) GetCfg().showDurationSwipe = value == true Rebuild() end,
        },
        showDurationText = {
          type = "toggle",
          name = "Show duration countdown",
          order = 4,
          disabled = function() return GetCfg().timerSource == "COOLDOWN" end,
          get = function() return GetCfg().showDurationText == true end,
          set = function(_, value) GetCfg().showDurationText = value == true Rebuild() end,
        },
        glowDuringDurationSwipe = {
          type = "toggle",
          name = "Glow while aura is active",
          order = 5,
          disabled = function() return GetCfg().timerSource == "COOLDOWN" end,
          get = function() return GetCfg().glowDuringDurationSwipe == true end,
          set = function(_, value) GetCfg().glowDuringDurationSwipe = value == true Rebuild() end,
        },
      },
    },
    layout = {
      type = "group",
      name = "Layout",
      order = 20,
      inline = true,
      args = {
        iconSize = {
          type = "range",
          name = "Icon size",
          order = 1,
          min = 16,
          max = 86,
          step = 1,
          get = function() return GetCfg().iconSize end,
          set = function(_, value) GetCfg().iconSize = math.floor(value + 0.5) Rebuild() end,
        },
        spacing = {
          type = "range",
          name = "Spacing",
          order = 2,
          min = 0,
          max = 16,
          step = 1,
          get = function() return GetCfg().spacing end,
          set = function(_, value) GetCfg().spacing = math.floor(value + 0.5) Rebuild() end,
        },
        orientation = {
          type = "select",
          name = "Orientation",
          order = 3,
          values = { HORIZONTAL = "Horizontal", VERTICAL = "Vertical" },
          get = function() return GetCfg().orientation end,
          set = function(_, value)
            local cfg = GetCfg()
            cfg.orientation = value
            cfg.growth = value == "VERTICAL" and "DOWN" or "RIGHT"
            Rebuild()
          end,
        },
        growth = {
          type = "select",
          name = "Growth direction",
          order = 4,
          values = function()
            if GetCfg().orientation == "VERTICAL" then
              return { DOWN = "Down", UP = "Up" }
            end
            return { RIGHT = "Right", LEFT = "Left", CENTER = "Center" }
          end,
          get = function() return GetCfg().growth end,
          set = function(_, value) GetCfg().growth = value Rebuild() end,
        },
        wrap = {
          type = "range",
          name = "Icons per row or column",
          order = 5,
          min = 1,
          max = 8,
          step = 1,
          get = function() return GetCfg().wrap end,
          set = function(_, value) GetCfg().wrap = math.floor(value + 0.5) Rebuild() end,
        },
      },
    },
    appearance = {
      type = "group",
      name = "Appearance",
      order = 30,
      inline = true,
      args = {
        missingAlpha = {
          type = "range",
          name = "Unavailable opacity",
          order = 1,
          min = 0,
          max = 1,
          step = 0.05,
          isPercent = true,
          get = function() return GetCfg().missingAlpha end,
          set = function(_, value) GetCfg().missingAlpha = value Rebuild() end,
        },
        borderSize = {
          type = "range",
          name = "Border size",
          order = 2,
          min = 0,
          max = 8,
          step = 1,
          get = function() return GetCfg().borderSize end,
          set = function(_, value) GetCfg().borderSize = math.floor(value + 0.5) Rebuild() end,
        },
        backgroundColor = {
          type = "color",
          name = "Background color",
          order = 3,
          hasAlpha = true,
          get = function() return unpack(GetCfg().backgroundColor) end,
          set = function(_, r, g, b, a) GetCfg().backgroundColor = { r, g, b, a } Rebuild() end,
        },
        borderColor = {
          type = "color",
          name = "Border color",
          order = 4,
          hasAlpha = true,
          get = function() return unpack(GetCfg().borderColor) end,
          set = function(_, r, g, b, a) GetCfg().borderColor = { r, g, b, a } Rebuild() end,
        },
        font = {
          type = "select",
          dialogControl = "LSM30_Font",
          name = "Font",
          order = 5,
          values = function() return OptionsUtil.BuildFontValues(false) end,
          get = function() return GetCfg().font end,
          set = function(_, value) GetCfg().font = value Rebuild() end,
        },
        cooldownFontSize = {
          type = "range",
          name = "Cooldown font size",
          order = 6,
          min = 6,
          max = 24,
          step = 1,
          get = function() return GetCfg().cooldownFontSize end,
          set = function(_, value) GetCfg().cooldownFontSize = math.floor(value + 0.5) Rebuild() end,
        },
        countFontSize = {
          type = "range",
          name = "Count font size",
          order = 7,
          min = 6,
          max = 24,
          step = 1,
          get = function() return GetCfg().countFontSize end,
          set = function(_, value) GetCfg().countFontSize = math.floor(value + 0.5) Rebuild() end,
        },
        keybindFontSize = {
          type = "range",
          name = "Keybind font size",
          order = 8,
          min = 6,
          max = 24,
          step = 1,
          get = function() return GetCfg().keybindFontSize end,
          set = function(_, value) GetCfg().keybindFontSize = math.floor(value + 0.5) Rebuild() end,
        },
      },
    },
    slots = {
      type = "group",
      name = "Tracked abilities and items",
      order = 40,
      inline = true,
      args = {},
    },
  }

  local definitions = Cooldowns:GetConsumableTrackerDefinitions()
  local consumableGroupRecord = { viewerKey = "ConsumableTracker" }
  local function BuildSlotArgs(definition, index)
    local slotKey = definition.key
    local recordKey = Cooldowns:GetConsumableTrackerRecordKey(slotKey)
    return {
      type = "group",
      name = definition.label,
      order = index,
      inline = true,
      args = {
        enabled = {
          type = "toggle",
          name = "Enabled",
          order = 1,
          get = function() return GetCfg().slots[slotKey].enabled ~= false end,
          set = function(_, value) GetCfg().slots[slotKey].enabled = value == true Rebuild() end,
        },
        group = {
          type = "select",
          name = "Group",
          order = 2,
          values = function()
            return _PCM_GetGroupValues("ICON", consumableGroupRecord)
          end,
          sorting = function()
            return _PCM_GetGroupSorting("ICON", consumableGroupRecord)
          end,
          get = function()
            return ns.PCMGroupManager:GetRecordGroupID(recordKey) or PCM_CONSUMABLE_TRACKER_VALUE
          end,
          disabled = _PCM_IsGroupStructureLocked,
          set = function(_, value)
            if value == PCM_CONSUMABLE_TRACKER_VALUE then
              if ns.PCMGroupManager:ClearRecordAssignment(recordKey) then
                Rebuild()
              end
              return
            end
            if value == PCM_CREATE_GROUP_VALUE then
              if ns.PCMGroupManager:CreateGroupForRecord(recordKey) then
                Rebuild()
              end
              return
            end
            if ns.PCMGroupManager:MoveRecord(recordKey, value) then
              Rebuild()
            end
          end,
        },
        missing = {
          type = "select",
          name = "When unavailable",
          order = 3,
          values = { GRAY = "Gray", HIDE = "Hide" },
          get = function() return GetCfg().slots[slotKey].missing end,
          set = function(_, value) GetCfg().slots[slotKey].missing = value Rebuild() end,
        },
        order = {
          type = "range",
          name = "Order",
          order = 4,
          min = 1,
          max = #definitions,
          step = 1,
          get = function() return GetCfg().slots[slotKey].order end,
          set = function(_, value) SetSlotOrder(slotKey, value) end,
        },
      },
    }
  end

  for index = 1, #definitions do
    local definition = definitions[index]
    args.slots.args[definition.key] = BuildSlotArgs(definition, index)
  end
  local slots = args.slots
  args.slots = nil
  slots.name = "Items"
  slots.inline = false
  slots.childGroups = "select"
  slots.order = 80
  for _, slot in pairs(slots.args) do
    slot.inline = false
  end
  local sections = Options:BuildSections(args, { items = true })
  sections.slots = slots
  sections.returnToGroup = {
    type = "execute", name = "Back to group entry", order = 0,
    hidden = function() return Options.itemReturnPath == nil end,
    func = function() _PCM_NavigateAfterAceExecute(Options.itemReturnPath) end,
  }
  return sections
end

_PCM_BuildDeveloperTabArgs = function()
  return {
    help = {
      type = "description",
      name = "PleebUI automatically enables Blizzard's Cooldown Manager when its reminder sounds or stack colors need it, and disables it when they do not. Blizzard's own icons stay hidden unless you raise the comparison opacity below.",
      order = 1,
    },
    nativeState = {
      type = "group",
      name = "Blizzard Cooldown Manager",
      order = 10,
      inline = true,
      args = {
        status = {
          type = "description",
          name = function()
            local value = C_CVar.GetCVar("cooldownViewerEnabled")
            local enabled = value == "1"
            return "Blizzard Cooldown Manager: "
              .. tostring(value)
              .. " - "
              .. (enabled and "Enabled" or "Disabled")
          end,
          order = 1,
        },
        settings = {
          type = "execute",
          name = "Open Blizzard settings",
          desc = "Open Blizzard's Cooldown Manager settings to choose tracked spells and reminder sounds.",
          order = 2,
          disabled = function()
            return InCombatLockdown()
          end,
          func = function()
            Settings.OpenToCategory(
              Settings.ADVANCED_OPTIONS_CATEGORY_ID,
              ENABLE_COOLDOWN_VIEWER
            )
          end,
        },
        alpha = {
          type = "range",
          name = "Blizzard icon opacity",
          desc = "Set above zero to compare Blizzard's icons with the PleebUI groups. This does not enable or disable Blizzard's Cooldown Manager.",
          order = 3,
          min = 0,
          max = 1,
          step = 0.05,
          isPercent = true,
          disabled = function()
            return InCombatLockdown()
              or C_CVar.GetCVar("cooldownViewerEnabled") ~= "1"
          end,
          get = function()
            return ns.PCMNativeBridge:GetDevNativeViewerAlpha()
          end,
          set = function(_, alpha)
            ns.PCMNativeBridge:SetDevNativeViewerAlpha(alpha)
          end,
        },
      },
    },
  }
end

local function _PCM_WrapPreviewRefresh(option)
  if type(option) ~= "table" then
    return
  end

  if type(option.set) == "function" then
    local set = option.set
    option.set = function(...)
      set(...)
      _PCM_RefreshPreview()
    end
  end

  if type(option.func) == "function" then
    local func = option.func
    option.func = function(...)
      func(...)
      _PCM_RefreshPreview()
    end
  end

  if type(option.args) == "table" then
    for _, child in pairs(option.args) do
      _PCM_WrapPreviewRefresh(child)
    end
  end
end

function Options.GetSearchSections(kind, id, config)
  if kind == "groups" then
    local source = config.isDefault and _PCM_BuildDefaultGroupSettings(config)
      or _PCM_BuildCustomGroupSettings(id, config)
    return Options:BuildSections(source, { buffBars = config.defaultViewerKey == "BuffBarCooldownViewer" })
  elseif kind == "consumables" then
    return _PCM_BuildConsumablesTabArgs()
  end
  local source
  if kind == "spell" then source = _PCM_BuildSpellBarLeafArgs(id)
  elseif kind == "chargeSpell" then source = _PCM_BuildChargeCooldownBarLeafArgs(id)
  elseif kind == "bb" then source = _PCM_BuildBuffBarLeafArgs(id) end
  return Options:BuildSections(source, {
    customTracker = true, auraTracker = config.kind == "duration" or config.kind == "stack",
  })
end

local function PCMOptionsProvider(Addon)
  local provider = {}

  function provider:GetOptions()
    wipe(_PCMValueCache)

    ns.Flags.__puiPCM_OptionsOpen = true

    local activePath = ns._PUIActiveOptionsPath
    local activeKey = type(activePath) == "table"
      and activePath[1] == "CooldownManager"
      and activePath[2]
      or "overview"

    local options = {
      type = "group",
      name = "Cooldown Manager",
      childGroups = "tree",
      args = _PCM_BuildUnifiedManagerArgs(activeKey, activePath or {}),
    }

    _PCM_WrapPreviewRefresh(options)
    return options
  end

  return provider
end

Addon:RegisterOptionsSection("CooldownManager", PCMOptionsProvider, 50, "Cooldown Manager", nil, {
  navDescription = "Cooldown groups, consumables, buff displays, and custom trackers.",
  pageTitle = "Cooldown Manager",
  pageDescription = "Arrange cooldowns, buffs, bars, consumables, and custom trackers in one place.",
  pageHelp = "100% preview zoom matches the in-game widget size. Click an icon to open its settings.",
  page = {
    previewWidth = 380,
    previewHeight = 180,
    previewAlwaysShown = function(path)
      local group = path[2] == "groups" and ns.PCMGroupManager:GetGroups().byID[path[3]]
      return group and group.isDefault == true
    end,
    buildPreview = ns.PCMPreview.Build,
  },
})

ns.Registry.Options.CooldownManager.dynamicOptions = true
ns.Registry.Options.CooldownManager.optionsCacheKey = Options.CacheKey
ns.Registry.Options.CooldownManager.resolveOptionsPath = Options.ResolvePath
ns.Registry.Options.CooldownManager.getSearchEntries = Options.GetSearchEntries



  _PCM_RefreshPreview = P:Def('_PCM_RefreshPreview', _PCM_RefreshPreview)
  _PCM_ConfigRefreshViewers = P:Def('_PCM_ConfigRefreshViewers', _PCM_ConfigRefreshViewers)
  _PCM_ValidateRoot = P:Def('_PCM_ValidateRoot', _PCM_ValidateRoot)
  _PCM_EnsureRootDefaults = P:Def('_PCM_EnsureRootDefaults', _PCM_EnsureRootDefaults)
  GetPCMRoot = P:Def('GetPCMRoot', GetPCMRoot)
  _PCM_EnsureBuffRootDefaults = P:Def('_PCM_EnsureBuffRootDefaults', _PCM_EnsureBuffRootDefaults)
  GetViewerBorderDB = P:Def('GetViewerBorderDB', GetViewerBorderDB)
  _PCM_GetStyleMapNumber = P:Def('_PCM_GetStyleMapNumber', _PCM_GetStyleMapNumber)
  _PCM_SetStyleMapNumber = P:Def('_PCM_SetStyleMapNumber', _PCM_SetStyleMapNumber)
  GetViewerIconSize = P:Def('GetViewerIconSize', GetViewerIconSize)
  SetViewerIconSize = P:Def('SetViewerIconSize', SetViewerIconSize)
  GetViewerIconSpacing = P:Def('GetViewerIconSpacing', GetViewerIconSpacing)
  SetViewerIconSpacing = P:Def('SetViewerIconSpacing', SetViewerIconSpacing)
  SetViewerWidthMode = P:Def('SetViewerWidthMode', SetViewerWidthMode)
  GetViewerFixedWidth = P:Def('GetViewerFixedWidth', GetViewerFixedWidth)
  SetViewerFixedWidth = P:Def('SetViewerFixedWidth', SetViewerFixedWidth)
  GetViewerIconsPerRow = P:Def('GetViewerIconsPerRow', GetViewerIconsPerRow)
  SetViewerIconsPerRow = P:Def('SetViewerIconsPerRow', SetViewerIconsPerRow)
  GetViewerSwipeDB = P:Def('GetViewerSwipeDB', GetViewerSwipeDB)
  GetViewerFontConfig = P:Def('GetViewerFontConfig', GetViewerFontConfig)
  _PCM_GetFontColorValue = P:Def('_PCM_GetFontColorValue', _PCM_GetFontColorValue)
  _PCM_RefreshBuffIconViewer = P:Def('_PCM_RefreshBuffIconViewer', _PCM_RefreshBuffIconViewer)
  _PCM_BuildBuffIconFontArgs = P:Def('_PCM_BuildBuffIconFontArgs', _PCM_BuildBuffIconFontArgs)
  _PCM_BuildBuffIconsTabArgs = P:Def('_PCM_BuildBuffIconsTabArgs', _PCM_BuildBuffIconsTabArgs)
  _PCM_GetMainBuffBarsRoot = P:Def('_PCM_GetMainBuffBarsRoot', _PCM_GetMainBuffBarsRoot)
  _PCM_BuildCooldownViewerArgs = P:Def('_PCM_BuildCooldownViewerArgs', _PCM_BuildCooldownViewerArgs)
  _PCM_BuildEssentialGlowArgs = P:Def('_PCM_BuildEssentialGlowArgs', _PCM_BuildEssentialGlowArgs)
  _PCM_GetIconOutlineValues = P:Def('_PCM_GetIconOutlineValues', _PCM_GetIconOutlineValues)
  _PCM_GetIconTriState = P:Def('_PCM_GetIconTriState', _PCM_GetIconTriState)
  _PCM_SetIconTriState = P:Def('_PCM_SetIconTriState', _PCM_SetIconTriState)
  _PCM_GetColorComponents = P:Def('_PCM_GetColorComponents', _PCM_GetColorComponents)
  _PCM_BuildIconTextSettingsArgs = P:Def('_PCM_BuildIconTextSettingsArgs', _PCM_BuildIconTextSettingsArgs)
  _PCM_BuildIconOverrideArgs = P:Def('_PCM_BuildIconOverrideArgs', _PCM_BuildIconOverrideArgs)
  _PCM_BuildCooldownViewerTreeArgs = P:Def('_PCM_BuildCooldownViewerTreeArgs', _PCM_BuildCooldownViewerTreeArgs)
  _PCM_BuildEssentialTabArgs = P:Def('_PCM_BuildEssentialTabArgs', _PCM_BuildEssentialTabArgs)
  _PCM_BuildBuffBarsTabArgs = P:Def('_PCM_BuildBuffBarsTabArgs', _PCM_BuildBuffBarsTabArgs)
  _PCM_GetNextCustomBarID = P:Def('_PCM_GetNextCustomBarID', _PCM_GetNextCustomBarID)
  _PCM_MakeUniqueCustomBarLabel = P:Def('_PCM_MakeUniqueCustomBarLabel', _PCM_MakeUniqueCustomBarLabel)
  _PCM_GetPlayerClassColor = P:Def('_PCM_GetPlayerClassColor', _PCM_GetPlayerClassColor)
  _PCM_CreateNewSpellBar = P:Def('_PCM_CreateNewSpellBar', _PCM_CreateNewSpellBar)
  _PCM_CreateNewChargeCooldownBar = P:Def('_PCM_CreateNewChargeCooldownBar', _PCM_CreateNewChargeCooldownBar)
  _PCM_GetCustomBarsRootLists = P:Def('_PCM_GetCustomBarsRootLists', _PCM_GetCustomBarsRootLists)
  _PCM_GetCustomBarNodeLabel = P:Def('_PCM_GetCustomBarNodeLabel', _PCM_GetCustomBarNodeLabel)
  _PCM_GetCustomBarsTargetPath = P:Def('_PCM_GetCustomBarsTargetPath', _PCM_GetCustomBarsTargetPath)
  _PCM_RefreshCustomTrackerOptions = P:Def('_PCM_RefreshCustomTrackerOptions', _PCM_RefreshCustomTrackerOptions)
  _PCM_GetSpellBarById = P:Def('_PCM_GetSpellBarById', _PCM_GetSpellBarById)
  _PCM_GetSpecializations = P:Def('_PCM_GetSpecializations', _PCM_GetSpecializations)
  _PCM_GetSpecAssignment = P:Def('_PCM_GetSpecAssignment', _PCM_GetSpecAssignment)
  _PCM_SaveTrackedSpellIdentity = P:Def('_PCM_SaveTrackedSpellIdentity', _PCM_SaveTrackedSpellIdentity)
  _PCM_BuildTrackedSpellDropdown = P:Def('_PCM_BuildTrackedSpellDropdown', _PCM_BuildTrackedSpellDropdown)
  _PCM_IsSpecializationEnabled = P:Def('_PCM_IsSpecializationEnabled', _PCM_IsSpecializationEnabled)
  _PCM_SetSpecializationEnabled = P:Def('_PCM_SetSpecializationEnabled', _PCM_SetSpecializationEnabled)
  _PCM_BuildSpecializationSpellGroup = P:Def('_PCM_BuildSpecializationSpellGroup', _PCM_BuildSpecializationSpellGroup)
  _PCM_GetCustomBarSpellList = P:Def('_PCM_GetCustomBarSpellList', _PCM_GetCustomBarSpellList)
  _PCM_BuildSpellBarLeafArgs = P:Def('_PCM_BuildSpellBarLeafArgs', _PCM_BuildSpellBarLeafArgs)
  _PCM_GetChargeCooldownBarById = P:Def('_PCM_GetChargeCooldownBarById', _PCM_GetChargeCooldownBarById)
  _PCM_BuildChargeCooldownBarLeafArgs = P:Def('_PCM_BuildChargeCooldownBarLeafArgs', _PCM_BuildChargeCooldownBarLeafArgs)
  _PCM_GetBuffBarById = P:Def('_PCM_GetBuffBarById', _PCM_GetBuffBarById)
  _PCM_RebuildBuffBarsRuntime = P:Def('_PCM_RebuildBuffBarsRuntime', _PCM_RebuildBuffBarsRuntime)
  _PCM_BuildCustomBarBuffGlowGroup = P:Def('_PCM_BuildCustomBarBuffGlowGroup', _PCM_BuildCustomBarBuffGlowGroup)
  _PCM_BuildBuffBarLeafArgs = P:Def('_PCM_BuildBuffBarLeafArgs', _PCM_BuildBuffBarLeafArgs)
  _PCM_IsSpellBarLoaded = P:Def('_PCM_IsSpellBarLoaded', _PCM_IsSpellBarLoaded)
  _PCM_IsChargeCooldownBarLoaded = P:Def('_PCM_IsChargeCooldownBarLoaded', _PCM_IsChargeCooldownBarLoaded)
  _PCM_IsBuffBarLoaded = P:Def('_PCM_IsBuffBarLoaded', _PCM_IsBuffBarLoaded)
  Cooldowns.IsSpellBarLoaded = _PCM_IsSpellBarLoaded
  Cooldowns.IsChargeCooldownBarLoaded = _PCM_IsChargeCooldownBarLoaded
  Cooldowns.IsBuffBarLoaded = _PCM_IsBuffBarLoaded
  _PCM_SortedCustomBarIds = P:Def('_PCM_SortedCustomBarIds', _PCM_SortedCustomBarIds)
  _PCM_BuildCustomBarsManagerArgs = P:Def('_PCM_BuildCustomBarsManagerArgs', _PCM_BuildCustomBarsManagerArgs)
  _PCM_WrapPreviewRefresh = P:Def('_PCM_WrapPreviewRefresh', _PCM_WrapPreviewRefresh)
  PCMOptionsProvider = P:Def('PCMOptionsProvider', PCMOptionsProvider)
  _PCM_BuildCustomBarsTreeNodes = P:Def('_PCM_BuildCustomBarsTreeNodes', _PCM_BuildCustomBarsTreeNodes)
  _PCM_RefreshCustomBarsOptionsTree = P:Def('_PCM_RefreshCustomBarsOptionsTree', _PCM_RefreshCustomBarsOptionsTree)
  ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange = P:Def('ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange', ns.PCM_RefreshCustomBarsOptionsAfterSpecializationChange)

