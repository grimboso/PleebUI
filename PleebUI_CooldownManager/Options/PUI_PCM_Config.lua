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
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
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
  opts = opts or {}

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




local configuredRoot

local function _PCM_EnsureRootDefaults(cm)
  local style = DB.GetStyleDB(cm)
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

local function GetPCMRoot()
  local cm = DB.GetPCMRoot()
  if configuredRoot ~= cm then
    _PCM_EnsureRootDefaults(cm)
    configuredRoot = cm
  end

  return cm
end

local function GetViewerBorderDB(cm, viewerKey)
  cm.borders.viewer.viewers = cm.borders.viewer.viewers or {}

  local viewers = cm.borders.viewer.viewers
  local border = viewers[viewerKey]
  if not border then
    border = {
      enabled = true,
      thickness = 2,
      color = { 0.20, 0.20, 0.24, 1.00 },
    }
    viewers[viewerKey] = border
  end
  if border.thickness == nil then
    border.thickness = 2
  end

  return border
end

local function GetViewerIconSize(cm, viewerKey)
  return cm.style.viewerSizes[viewerKey] or cm.style.iconSize
end

local function GetViewerIconSpacing(cm, viewerKey)
  return cm.style.viewerSpacing[viewerKey] or cm.style.iconSpacing
end

local function SetViewerFixedWidth(cm, viewerKey, width)
  cm.style.viewerFixedWidth[viewerKey] = Clamp(width, 1, 1000)
end

local function GetViewerIconsPerRow(cm, viewerKey)
  return Clamp(cm.style.viewerColumns[viewerKey], 0, 40)
end

local function SetViewerIconsPerRow(cm, viewerKey, v)
  cm.style.viewerColumns[viewerKey] = Clamp(v, 0, 40)
end

local function GetViewerFontConfig(viewerKey)
  local viewers = Cooldowns._GetFontDB().viewers
  viewers[viewerKey] = viewers[viewerKey] or {}

  local fonts = viewers[viewerKey]
  fonts.cooldown = fonts.cooldown or {}
  fonts.charge = fonts.charge or {}
  return fonts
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
      return Clamp(f.size, 0, 48)
    end,
    set = function(_, v)
      local f = GetFontTable()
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
      return Clamp(f.offsetX or 0, -64, 64)
    end,
    set = function(_, v)
      local f = GetFontTable()
      f.offsetX = v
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
      return Clamp(f.offsetY or 0, -64, 64)
    end,
    set = function(_, v)
      local f = GetFontTable()
      f.offsetY = v
      _PCM_RefreshBuffIconViewer(viewerKey)
    end,
  }

  args[prefix .. "Color"] = {
    type = "color",
    name = "Font color",
    order = orderBase + 4,
    hasAlpha = true,

    get = function()
      return UnpackColor(GetFontTable().color)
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
  local cm = DB.GetProfileBuffsDB()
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
      cm.style.viewerSizes[viewerKey] = v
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
      cm.style.viewerSpacing[viewerKey] = v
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
      local vb = GetViewerBorderDB(viewerCM, viewerKey)
      return Clamp(vb.thickness or 2, 0, 6)
    end,
    set = function(_, value)
      local vb = GetViewerBorderDB(viewerCM, viewerKey)
      vb.thickness = value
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
      local vb = GetViewerBorderDB(viewerCM, viewerKey)
      return UnpackColor(vb.color)
    end,
    set = function(_, r, g, b, a)
      local vb = GetViewerBorderDB(viewerCM, viewerKey)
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

local function _PCM_BuildCooldownViewerArgs(cm, viewerKey, opts)
  local style = DB.GetStyleDB(cm)
  opts = opts or {}
  local args = {}


  local function GetViewerBorder()
    return GetViewerBorderDB(cm, viewerKey)
  end

  local function GetViewerFonts()
    return GetViewerFontConfig(viewerKey)
  end

  local function GetViewerBorderPad()
    local border = GetViewerBorder()
    local thickness = border.enabled ~= false and border.thickness or 0
    return ns.Pixel.Round(thickness * 2)
  end

  local function GetViewerTotalWidth()
    if Cooldowns._GetWidthModeForViewer(viewerKey, style) == "fixed" then
      return ns.Pixel.Round(Cooldowns._GetFixedWidthForViewer(viewerKey, style) + GetViewerBorderPad())
    end

    local anchor = Cooldowns:GetViewerAnchorFrame(viewerKey)
    local width = anchor and anchor:GetWidth()
    if width and width > 1 then
      return ns.Pixel.Round(width)
    end

    return ns.Pixel.Round(Cooldowns._GetFixedWidthForViewer(viewerKey, style) + GetViewerBorderPad())
  end

  local function SetViewerTotalWidth(value)
    local totalWidth = Clamp(value, 1, 1000)
    style.viewerWidthMode[viewerKey] = "fixed"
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
      style.viewerWidthMode[viewerKey] = key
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
      cm.style.viewerSizes[viewerKey] = v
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
      cm.style.viewerSpacing[viewerKey] = v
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
        return style.viewerRowGrowth[viewerKey] == "UP"
      end,
      set = function(_, enabled)
        style.viewerRowGrowth[viewerKey] = enabled and "UP" or "DOWN"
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
      return Clamp(GetViewerBorder().thickness, 0, 8)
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
      return UnpackColor(GetViewerBorder().color)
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
      local v = DB.GetViewerSwipeDB(viewerKey)
      return v.gcd ~= false
    end,
    set = function(_, enabled)
      local v = DB.GetViewerSwipeDB(viewerKey)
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
      local v = DB.GetViewerSwipeDB(viewerKey)
      return v.cooldownTimerEnabled ~= false
    end,
    set = function(_, enabled)
      local v = DB.GetViewerSwipeDB(viewerKey)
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
      local v = DB.GetViewerSwipeDB(viewerKey)
      return v.cooldown ~= false
    end,
    set = function(_, enabled)
      local v = DB.GetViewerSwipeDB(viewerKey)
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
      local v = DB.GetViewerSwipeDB(viewerKey)
      return v.duration ~= false
    end,
    set = function(_, enabled)
      local v = DB.GetViewerSwipeDB(viewerKey)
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
      local v = DB.GetViewerSwipeDB(viewerKey)
      return v.desaturateCooldown ~= false
    end,
    set = function(_, enabled)
      local v = DB.GetViewerSwipeDB(viewerKey)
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
        local v = DB.GetViewerSwipeDB(viewerKey)
        return UnpackColor(v[colorField] or v.swipeColor)
      end,
      set = function(_, r, g, b, a)
        local v = DB.GetViewerSwipeDB(viewerKey)
        v[colorField] = { r, g, b, a }
        _PCM_ConfigRefreshViewers(viewerKey, opts)
      end,
    }
    args[kind .. "SwipeEdge"] = {
      type = "toggle",
      name = label .. " swipe edge",
      order = 48 + index * 2,
      get = function()
        local v = DB.GetViewerSwipeDB(viewerKey)
        if v[edgeField] ~= nil then return v[edgeField] end
        return v.drawEdge ~= false
      end,
      set = function(_, enabled)
        local v = DB.GetViewerSwipeDB(viewerKey)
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
        local v = DB.GetViewerSwipeDB(viewerKey)
        return UnpackColor(v[edgeColorField])
      end,
      set = function(_, r, g, b, a)
        local v = DB.GetViewerSwipeDB(viewerKey)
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
      return DB.GetViewerCountDB(viewerKey).cooldown ~= false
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
      local v = DB.GetViewerSwipeDB(viewerKey)
      return v.forceCooldownSwipe ~= true
    end,
    set = function(_, value)
      local v = DB.GetViewerSwipeDB(viewerKey)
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
      local f = GetViewerFonts().cooldown
      return Clamp(f.size, 0, 48)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      if v <= 0 then
        vf.cooldown.size = nil
      else
        vf.cooldown.size = v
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
      local f = GetViewerFonts().cooldown
      return OptionsUtil.ResolveFontKey(f.font)
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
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
      local f = GetViewerFonts().cooldown
      return f.flags or ""
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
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
      local f = GetViewerFonts().cooldown
      return IconSkin.GetTextAnchor("cooldown", f.point)
    end,
    set = function(_, value)
      local vf = GetViewerFonts()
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
      local f = GetViewerFonts().cooldown
      return Clamp(f.offsetX or 0, -64, 64)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.cooldown.offsetX = v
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
      local f = GetViewerFonts().cooldown
      return Clamp(f.offsetY or 0, -64, 64)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.cooldown.offsetY = v
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.cooldownColor = {
    type = "color",
    name = "Cooldown font color",
    order = 65,
    hasAlpha = true,

    get = function()
      local f = GetViewerFonts().cooldown
      return UnpackColor(f.color)
    end,
    set = function(_, r, g, b, a)
      local vf = GetViewerFonts()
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
      return Clamp(f.size, 0, 32)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      if v <= 0 then
        vf.keybind.size = nil
      else
        vf.keybind.size = v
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
      return Clamp(f.offsetX or 0, -64, 64)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.offsetX = v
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
      return Clamp(f.offsetY or 0, -64, 64)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.keybind = vf.keybind or {}
      vf.keybind.offsetY = v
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
      return UnpackColor(f.color)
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
      local f = GetViewerFonts().charge
      return Clamp(f.size, 0, 48)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      if v <= 0 then
        vf.charge.size = nil
      else
        vf.charge.size = v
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
      local f = GetViewerFonts().charge
      return OptionsUtil.ResolveFontKey(f.font)
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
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
      local f = GetViewerFonts().charge
      return f.flags or ""
    end,
    set = function(_, key)
      local vf = GetViewerFonts()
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
      local f = GetViewerFonts().charge
      return IconSkin.GetTextAnchor("charge", f.point)
    end,
    set = function(_, value)
      local vf = GetViewerFonts()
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
      local f = GetViewerFonts().charge
      return Clamp(f.offsetX or 0, -64, 64)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.charge.offsetX = v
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
      local f = GetViewerFonts().charge
      return Clamp(f.offsetY or 0, -64, 64)
    end,
    set = function(_, v)
      local vf = GetViewerFonts()
      vf.charge.offsetY = v
      _PCM_ConfigRefreshViewers(viewerKey, opts)
    end,
  }

  args.chargeColor = {
    type = "color",
    name = "Charge font color",
    order = 85,
    hasAlpha = true,

    get = function()
      local f = GetViewerFonts().charge
      return UnpackColor(f.color)
    end,
    set = function(_, r, g, b, a)
      local vf = GetViewerFonts()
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
  local glow = cm.glow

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
      return UnpackColor(glow.color)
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
    GetColor = function() return glow.color end,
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
      return viewerFonts[role]
    end

    return Cooldowns._ResolveFontOpts(role, viewerKey)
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
      IconSettings:SetField(entry, role, "size", value)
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
      IconSettings:SetField(entry, role, "offsetX", value)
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
      IconSettings:SetField(entry, role, "offsetY", value)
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
        local r, g, b, a = UnpackColor(GetViewerFont().color)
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
      return UnpackColor(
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
        IconSettings:SetField(entry, "appearance", "auraAlpha", value)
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
        IconSettings:SetField(entry, "appearance", "auraSaturation", value)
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
        return UnpackColor(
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
        local viewerSwipe = DB.GetViewerSwipeDB(viewerKey)
        local r, g, b, a = UnpackColor(viewerSwipe.cooldownColor or viewerSwipe.swipeColor)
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
      local viewerSwipe = DB.GetViewerSwipeDB(viewerKey)
      return UnpackColor(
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
      IconSettings:SetField(entry, "appearance", "readyAlpha", value)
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
      IconSettings:SetField(entry, "appearance", "cooldownAlpha", value)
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
      IconSettings:SetField(entry, "appearance", "readySaturation", value)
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
      IconSettings:SetField(entry, "appearance", "cooldownSaturation", value)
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
      return UnpackColor(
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
      return UnpackColor(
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
      return UnpackColor(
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

  if extraGroups then
    for _, extra in ipairs(extraGroups) do
      args[extra.key] = {
        type = "group",
        name = extra.name,
        order = order,
        args = extra.args,
      }
      order = order + 10
    end
  end

  return args
end

local function _PCM_BuildEssentialTabArgs()
  local cm = GetPCMRoot()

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
      local bb = DB.GetStyleDB().buffBar
      return bb.orientation
    end,
    set = function(_, value)
      local style = DB.GetStyleDB()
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
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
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
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return { "TOP", "BOTTOM", "HIDE" }
      end
      return { "LEFT", "RIGHT", "HIDE" }
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.iconPlacement
    end,
    set = function(_, value)
      local bb = DB.GetStyleDB().buffBar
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
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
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
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return { "BOTTOM_TO_TOP", "TOP_TO_BOTTOM" }
      end
      return { "RIGHT_TO_LEFT", "LEFT_TO_RIGHT" }
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.drainDirection
    end,
    set = function(_, value)
      local bb = DB.GetStyleDB().buffBar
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
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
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
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return { "RIGHT", "LEFT" }
      end
      return { "DOWN", "UP" }
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.growthDirection
    end,
    set = function(_, value)
      local bb = DB.GetStyleDB().buffBar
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
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.height, 8, 40)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
      bb.height = v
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
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.width, 120, 400)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
      bb.width = v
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
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.borderThickness, 0, 6)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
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
      local bb = DB.GetStyleDB().buffBar
      return UnpackColor(bb.borderColor, { 1, 1, 1, 1 })
    end,
    set = function(_, r, g, b, a)
      local bb = DB.GetStyleDB().buffBar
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
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.rowSpacing, 0, 40)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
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
      local bb = DB.GetStyleDB().buffBar
      return bb.texture
    end,
    set = function(_, key)
      local bb = DB.GetStyleDB().buffBar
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
      local style = DB.GetStyleDB()
      return style and style.buffBarUseClassColor ~= false or false
    end,
    set = function(_, v)
      local style = DB.GetStyleDB()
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
      local style = DB.GetStyleDB()
      return UnpackColor(style.buffBarColor, { 1, 0.6, 0, 1 })
    end,
    set = function(_, r, g, b, a)
      local style = DB.GetStyleDB()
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
      local style = DB.GetStyleDB()
      return UnpackColor(style.buffBarBgColor, { 0, 0, 0, 0.5 })
    end,
    set = function(_, r, g, b, a)
      local style = DB.GetStyleDB()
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
    if id >= nextId then
      nextId = id + 1
    end
  end
  return nextId
end

local function _PCM_MakeUniqueCustomBarLabel(root, base)
  local used = {}
  for _, entry in pairs(root) do
    if entry.label then
      used[entry.label] = true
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
  local color = RAID_CLASS_COLORS[select(2, UnitClass("player"))]
  return color.r, color.g, color.b
end

local function _PCM_CreateNewSpellBar(draft)
  local CM = Cooldowns
  local root = CM:GetSpellBarsDB()
  local nextId = _PCM_GetNextCustomBarID(root)
  local cr, cg, cb = _PCM_GetPlayerClassColor()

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
    width = draft.width,
    height = draft.height,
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
    width = draft.width,
    height = draft.height,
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
  local label = Cooldowns.GetCustomBarDisplayName(cfg)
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

  Cooldowns.NormalizeSpecAssignments(cfg)

  local assignment = Cooldowns.GetCurrentSpecAssignment(cfg)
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

  local spellID = assignment and assignment.spellID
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
  if targetKey then
    local nodes = _PCM_BuildCustomBarsTreeNodes(false)
    if nodes[targetKey] then
      return { "CooldownManager", "customTrackers", targetKey }
    end

    local unavailable = nodes.__disabledNotLoaded
    if unavailable and unavailable.args[targetKey] then
      return { "CooldownManager", "customTrackers", "__disabledNotLoaded", targetKey }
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
  local cfg = Cooldowns:GetSpellBarsDB()[id]
  if cfg then
    Cooldowns.NormalizeSpellBarEntry(cfg, id)
  end
  return cfg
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
  return cfg and cfg.specAssignments[specID] or nil
end

local function _PCM_SaveTrackedSpellIdentity(cfg, specID, spellID)
  Cooldowns.NormalizeSpecAssignments(cfg)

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

  Cooldowns.NormalizeSpecAssignments(cfg)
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
  cfg.buffGlowThickness = draft.customGlowThickness
  cfg.buffGlowHideViewerIcon = draft.activeAuraHideViewerIcon == true

  if draft.kind == "cooldown" or draft.kind == "charge" then
    cfg.buffGlowSource = draft.activeAuraSource == "CUSTOM" and "CUSTOM" or "CDM"
    cfg.buffGlowSpellID = tonumber(draft.activeAuraSpellID)
  else
    cfg.buffGlowSource = "CDM"
    cfg.buffGlowSpellID = tonumber(draft.spellID)
  end

  if draft.kind == "duration" or draft.kind == "stack" then
    cfg.auraTrackMode = draft.auraTrackMode
    if draft.kind == "duration" then
      cfg.durationSource = draft.durationSource
    end
    cfg.hideViewerIcon = draft.kind == "stack" and draft.hideViewerIcon == true
    cfg.maxStacks = draft.kind == "stack" and draft.maximum or 1
    if draft.kind == "stack" and draft.addColorShift == true then
      AuraWidget.AddStackColorThreshold(cfg, cfg.maxStacks)
    end
  end

  if cfg.presentation == "BUTTON" then
    cfg.icon = draft.icon
  else
    cfg.icon = nil
    cfg.width = draft.width
    cfg.height = draft.height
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
  local kind = draft.kind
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
  else
    id, cfg = API.CreateNewStackBar()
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
    for key, value in pairs(list) do
      if key ~= "none" then
        out[key] = value
      end
    end

    for index = 1, #sorting do
      local key = sorting[index]
      if key ~= "none" and out[key] then
        outSorting[#outSorting + 1] = key
      end
    end
  end

  local spellID = assignment and assignment.spellID
  if not spellID then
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
  Cooldowns.NormalizeSpecAssignments(cfg)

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
  Cooldowns.NormalizeSpecAssignments(cfg)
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
        local cfg = GetCfg()
        return cfg and _PCM_IsSpecializationEnabled(cfg, specID) or false
      end,
      set = function(_, value)
        local cfg = GetCfg()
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
      local cfg = GetCfg()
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
        local cfg = GetCfg()
        return not (cfg and _PCM_IsSpecializationEnabled(cfg, specID))
      end,
      desc = function()
        local cfg = GetCfg()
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
        local cfg = GetCfg()
        local assignment = cfg and _PCM_GetSpecAssignment(cfg, specID) or nil
        return assignment and assignment.spellID and tostring(assignment.spellID) or "none"
      end,
      set = function(_, key)
        local cfg = GetCfg()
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

local TEXT_ANCHOR_VALUES = {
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

-- Refresh kinds for the option builders of the custom trackers.
local REFRESH_STYLE = { presentation = true }
local REFRESH_LAYOUT = { presentation = true, layout = true }
local REFRESH_VISIBILITY = { visibility = true }
local REFRESH_TRACKER = {}
local REFRESH_STACK_ORDER = {}

local function _PCM_IsAuraTracker(cfg)
  return cfg.kind == "duration" or cfg.kind == "stack"
end

local function _PCM_IsButtonTracker(cfg)
  return cfg.presentation == "BUTTON"
end

-- The glow is saved as <field>Style, <field>Color and <field>Design.
local function _PCM_AddStateGlowOptions(args, options, field, order, spec)
  local styleKey, colorKey, designKey = field .. "Style", field .. "Color", field .. "Design"
  local optionPrefix = spec.optionPrefix or field
  local colorOrder = order + (spec.orderStep or 1)

  local function IsOff(settings)
    return settings[styleKey] == "NONE"
  end

  args[spec.styleOption or styleKey] = options:Select(styleKey, {
    name = spec.name,
    order = order,
    values = Glow.GetStyleValues(true),
    hidden = spec.hidden,
    read = function(settings) return Glow.ResolveStyle(settings[styleKey], settings[designKey]) end,
    write = function(settings, value)
      settings[styleKey], settings[designKey] = Glow.StoreStyle(value, settings[designKey])
    end,
  })
  args[optionPrefix .. "Color"] = options:Color(colorKey, {
    name = spec.name .. " color",
    order = colorOrder,
    hidden = spec.hideColorWhenOff and function(settings)
      return IsOff(settings) or spec.hidden ~= nil and spec.hidden(settings)
    end or nil,
    disabled = function(settings)
      return IsOff(settings) or Glow.UsesBlizzardColor(settings[styleKey], settings[designKey])
    end,
  })
  Glow.AddDesignOptions(args, optionPrefix, colorOrder + 0.1, {
    GetStyle = function()
      local settings = options.owner.Get()
      if not settings or spec.hidden and spec.hidden(settings) then return "NONE" end
      return settings[styleKey]
    end,
    GetDesign = function() return options:GetValue(designKey) end,
    SetDesign = function(design) options:SetValue(designKey, design) end,
    GetColor = function() return options:GetValue(colorKey) end,
    SetColor = function(color) options:SetValue(colorKey, color) end,
    GetThickness = spec.GetThickness,
    SetThickness = spec.SetThickness,
  })
end

-- Lets the user pick the buff that marks a tracker as active.
local function _PCM_AddActiveBuffOptions(args, options, keys, order, text, hidden)
  args[keys.source] = options:Select("buffGlowSource", {
    name = text.source,
    order = order,
    values = { CDM = "Buff from Cooldown Manager", CUSTOM = text.custom },
    hidden = hidden,
    write = function(cfg, value)
      cfg.buffGlowSource = value
      cfg.buffGlowSpellID = nil
    end,
  })
  args[keys.cooldownManager] = options:Select("buffGlowSpellID", {
    name = "Buff from Cooldown Manager",
    desc = text.cooldownManagerDesc,
    order = order + 0.01,
    values = function() return (_PCM_GetCustomBarSpellList("aura")) end,
    sorting = function() return (select(2, _PCM_GetCustomBarSpellList("aura"))) end,
    hidden = function(cfg) return hidden(cfg) or cfg.buffGlowSource == "CUSTOM" end,
    read = function(cfg) return cfg.buffGlowSpellID and tostring(cfg.buffGlowSpellID) or "none" end,
    write = function(cfg, value) cfg.buffGlowSpellID = tonumber(value) end,
  })
  args[keys.custom] = options:Input("buffGlowSpellID", {
    name = text.custom,
    desc = text.customDesc,
    order = order + 0.01,
    hidden = function(cfg) return hidden(cfg) or cfg.buffGlowSource ~= "CUSTOM" end,
    validate = function(_, value)
      if value == "" then return true end
      local spellID = tonumber(value)
      return spellID and spellID > 0 and spellID == math.floor(spellID) or "Enter a whole spell ID."
    end,
    write = function(cfg, value) cfg.buffGlowSpellID = tonumber(value) end,
  })
end

local function _PCM_BuildCustomIconGroup(GetCfg, RebuildRuntime, kind, order)
  local auraKind = kind == "stack" or kind == "duration"
  local chargeKind = kind == "charge"
  local countKind = chargeKind or kind == "stack"
  local InlineGroup = OptionsUtil.InlineGroup

  local tracker = OptionsUtil.NewBuilder({ Get = GetCfg, Changed = RebuildRuntime })
  -- Bars have no icon settings, so these options are only shown for buttons.
  local options = OptionsUtil.NewBuilder({
    Get = function()
      local cfg = GetCfg()
      return cfg and cfg.icon
    end,
    Changed = RebuildRuntime,
  })

  local function IsActiveHidden(icon)
    return not auraKind and icon.activeAuraEnabled ~= true
  end

  local function IsCfgActiveHidden(cfg)
    return not cfg.icon or IsActiveHidden(cfg.icon)
  end

  local readyArgs = {
    readyAlpha = options:Range("readyAlpha", {
      name = auraKind and "Inactive alpha" or "Ready alpha",
      desc = auraKind and "Opacity while the aura is inactive. Set this to 0 to hide the configured button until the aura appears."
        or chargeKind and "Opacity while all charges are available. Set this to 0 to hide the button while charges are full."
        or "Opacity while the cooldown is ready. Set this to 0 to hide the button while ready.",
      order = 14,
      min = 0,
      max = 100,
      hidden = function(icon) return icon.visibility == "ACTIVE" end,
    }),
    desaturateReady = options:Toggle("desaturateReady", {
      name = auraKind and "Grayscale while inactive" or "Grayscale while ready",
      order = 16,
      hidden = function(icon) return icon.visibility == "ACTIVE" end,
    }),
  }

  local timerArgs = {
    showSwipe = options:Toggle("showSwipe", { name = "Show timer swipe", order = 20 }),
    showDuration = options:Toggle("showDuration", { name = "Show countdown", order = 21 }),
  }

  local activeArgs = {
    activeAuraAlpha = options:Range("activeAuraAlpha", {
      name = "Active aura alpha",
      order = 25.2,
      min = 0,
      max = 100,
      hidden = IsActiveHidden,
    }),
    activeAuraDesaturate = options:Toggle("activeAuraDesaturate", {
      name = "Grayscale while buff is active",
      order = 25.3,
      hidden = IsActiveHidden,
    }),
    activeAuraHideViewerIcon = tracker:Toggle("buffGlowHideViewerIcon", {
      name = auraKind and "Hide tracked buff from Buff Icons" or "Hide glow buff from Buff Icons",
      desc = auraKind
        and "Hide this icon's tracked buff from the Buff Icons group when its active glow is enabled."
        or "Hide the buff selected for the active glow from the Buff Icons group. The cooldown icon stays visible.",
      order = 25.45,
      hidden = function(cfg) return IsCfgActiveHidden(cfg) or cfg.icon.activeAuraGlowStyle == "NONE" end,
    }),
  }
  _PCM_AddStateGlowOptions(activeArgs, options, "activeAuraGlow", 25.4, {
    name = "Active aura glow",
    orderStep = 0.1,
    hidden = IsActiveHidden,
    hideColorWhenOff = true,
    GetThickness = function() return tracker:GetValue("buffGlowThickness") end,
    SetThickness = function(value) tracker:SetValue("buffGlowThickness", value) end,
  })
  _PCM_AddRefreshGlowOptions(activeArgs, 31, {
    Get = function(key) return options:GetValue(key) end,
    Set = function(key, value)
      local icon = options.owner.Get()
      if icon then icon[key] = value end
    end,
    Refresh = RebuildRuntime,
    IsHidden = options:Condition(IsActiveHidden),
  })

  local fontArgs = {
    font = options:Font("font", { name = "Font", order = 60 }),
    outline = options:Select("outline", {
      name = "Font outline",
      order = 61,
      values = function() return OptionsUtil.BuildOutlineValues(false) end,
    }),
  }
  local function AddTextOptions(prefix, sizeKey, label, textOrder)
    fontArgs[sizeKey] = options:Range(sizeKey, { name = label .. " font size", order = textOrder, min = 8, max = 28 })
    fontArgs[prefix .. "Scale"] = options:Range(prefix .. "Scale", { name = label .. " scale", order = textOrder + 1, min = 50, max = 200 })
    fontArgs[prefix .. "Anchor"] = options:Select(prefix .. "Anchor", { name = label .. " anchor", order = textOrder + 2, values = TEXT_ANCHOR_VALUES })
    fontArgs[prefix .. "X"] = options:Range(prefix .. "X", { name = label .. " X", order = textOrder + 3, min = -50, max = 50 })
    fontArgs[prefix .. "Y"] = options:Range(prefix .. "Y", { name = label .. " Y", order = textOrder + 4, min = -50, max = 50 })
    fontArgs[prefix .. "Color"] = options:Color(prefix .. "Color", { name = label .. " color", order = textOrder + 5 })
  end
  AddTextOptions("durationText", "fontSize", "Countdown", 40)

  local countArgs = {}
  if countKind then
    AddTextOptions("countText", "countFontSize", "Count", 50)
    countArgs.showCount = options:Toggle("showCount", {
      name = chargeKind and "Show charge count" or "Show stack count",
      order = 22,
    })
  end

  local cooldownGroup
  if auraKind then
    if countKind then
      activeArgs.showCount = countArgs.showCount
      activeArgs.showStackStrip = options:Toggle("showStackStrip", { name = "Show stack strip", order = 24 })
    end
  else
    timerArgs.timerDisplay = options:Toggle("activeAuraEnabled", {
      name = "Enable buff duration timer",
      desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
      order = 1,
    })
    _PCM_AddActiveBuffOptions(activeArgs, tracker, {
      source = "activeAuraSource",
      cooldownManager = "activeAuraCDM",
      custom = "activeAuraCustom",
    }, 25.11, { source = "Active aura source", custom = "Custom player buff" }, IsCfgActiveHidden)
    _PCM_AddStateGlowOptions(readyArgs, options, "readyGlow", 28, {
      name = chargeKind and "Full-charge glow" or "Ready glow",
      hideColorWhenOff = true,
    })

    local cooldownArgs = countArgs
    cooldownArgs.onCooldownAlpha = options:Range("onCooldownAlpha", {
      name = "On cooldown alpha",
      desc = chargeKind and "Opacity while charges are recharging. Set this to 0 to hide the icon while recharging."
        or "Opacity while the spell is cooling down. Set this to 0 to hide the icon while on cooldown.",
      order = 15,
      min = 0,
      max = 100,
      hidden = function(icon) return icon.visibility == "INACTIVE" end,
    })
    cooldownArgs.desaturateCooldown = options:Toggle("desaturateCooldown", {
      name = chargeKind and "Grayscale while recharging" or "Grayscale on cooldown",
      order = 17,
      hidden = function(icon) return icon.visibility == "INACTIVE" end,
    })
    _PCM_AddStateGlowOptions(cooldownArgs, options, "cooldownGlow", 26, {
      name = chargeKind and "Recharging glow" or "Cooldown glow",
      hideColorWhenOff = true,
    })
    if chargeKind then
      cooldownArgs.showPips = options:Toggle("showPips", { name = "Show charge pips", order = 23 })
    end
    cooldownGroup = InlineGroup(chargeKind and "When recharging" or "When on CD", 30, cooldownArgs)
  end

  return InlineGroup("Button settings", order, {
    design = InlineGroup("Button Size & Design", 10, {
      size = options:Range("size", { name = "Button size", order = 10, min = 20, max = 96 }),
      visibility = options:Select("visibility", {
        name = "Show icon",
        order = 11,
        values = auraKind and { ALWAYS = "Always", ACTIVE = "While aura is active" }
          or chargeKind and { ALWAYS = "Always", ACTIVE = "While recharging", INACTIVE = "At full charges" }
          or { ALWAYS = "Always", ACTIVE = "While cooling down", INACTIVE = "While ready" },
      }),
      combatOnly = options:Toggle("combatOnly", { name = "Only show in combat", order = 12 }),
      outOfCombatAlpha = options:Range("outOfCombatAlpha", {
        name = "Out-of-combat opacity",
        order = 13,
        min = 0,
        max = 100,
        hidden = function(icon) return icon.combatOnly ~= true end,
      }),
      showTooltip = options:Toggle("showTooltip", { name = "Show tooltip", order = 25 }),
      chromeStyle = options:Select("chromeStyle", {
        name = "Icon style",
        order = 30,
        values = { PLEEBUI = "PleebUI", SQUARE = "Square", BLIZZARD = "Blizzard" },
      }),
      borderSize = options:Range("borderSize", { name = "Border size", order = 31, min = 0, max = 8 }),
      borderColor = options:Color("borderColor", { name = "Border color", order = 32 }),
      backgroundColor = options:Color("backgroundColor", { name = "Background color", order = 33 }),
    }),
    timer = InlineGroup("Timer", 15, timerArgs),
    ready = InlineGroup(auraKind and "When inactive" or chargeKind and "At full charges" or "When ready", 20, readyArgs),
    cooldown = cooldownGroup,
    active = InlineGroup("When Active", 40, activeArgs),
    fonts = InlineGroup("Font Settings", 50, fontArgs),
  }, options:Condition(function() return false end))
end

local function _PCM_BuildCustomBarStateGroups(GetCfg, RebuildRuntime, chargeKind)
  local options = OptionsUtil.NewBuilder({ Get = GetCfg, Changed = RebuildRuntime })

  local function BuildGroup(name, order, alphaKey, alphaName, desaturateKey, desaturateName, glowField, glowName)
    local args = {
      alpha = options:Range(alphaKey, { name = alphaName, order = 1, min = 0, max = 100 }),
      desaturate = options:Toggle(desaturateKey, { name = desaturateName, order = 2 }),
    }
    _PCM_AddStateGlowOptions(args, options, glowField, 3, {
      name = glowName,
      styleOption = "glow",
      optionPrefix = "glow",
    })
    return OptionsUtil.InlineGroup(name, order, args, options:Condition(_PCM_IsButtonTracker))
  end

  return BuildGroup(
    chargeKind and "At full charges" or "When ready", 45,
    "readyAlpha", chargeKind and "Full-charge opacity" or "Ready opacity",
    "desaturateReady", chargeKind and "Grayscale at full charges" or "Grayscale while ready",
    "readyGlow", chargeKind and "Full-charge glow" or "Ready glow"
  ), BuildGroup(
    chargeKind and "When recharging" or "When on CD", 46,
    "onCooldownAlpha", chargeKind and "Recharging opacity" or "On cooldown opacity",
    "desaturateCooldown", chargeKind and "Grayscale while recharging" or "Grayscale on cooldown",
    "cooldownGlow", chargeKind and "Recharging glow" or "Cooldown glow"
  )
end

-- RefreshStyle(cfg) redraws the glow without rebuilding the tracker.
local function _PCM_BuildCustomBarBuffGlowGroup(GetCfg, RebuildRuntime, RefreshStyle, order)
  local options = OptionsUtil.NewBuilder({
    Get = GetCfg,
    Changed = function(refresh, cfg)
      if refresh == REFRESH_STYLE then
        RefreshStyle(cfg)
      else
        RebuildRuntime()
      end
    end,
  })

  local function IsInactive(cfg)
    return not _PCM_IsAuraTracker(cfg) and cfg.activeAuraEnabled ~= true
  end

  local function IsGlowOff(cfg)
    if _PCM_IsAuraTracker(cfg) then
      return cfg.buffGlowEnabled ~= true
    end
    return cfg.activeAuraEnabled ~= true or cfg.activeGlowStyle == "NONE"
  end

  local function StoreGlowColor(cfg, color)
    cfg.activeGlowColor = color
    cfg.buffGlowColor = color
  end

  local args = {
    showActive = options:Toggle("activeAuraEnabled", {
      name = "Show while aura is active",
      order = 1,
      hidden = _PCM_IsAuraTracker,
      write = function(cfg, value)
        cfg.activeAuraEnabled = value
        cfg.buffGlowEnabled = value and cfg.activeGlowStyle ~= "NONE"
      end,
    }),
    activeAlpha = options:Range("activeAlpha", {
      name = "Active alpha",
      order = 2,
      min = 0,
      max = 100,
      hidden = IsInactive,
    }),
    desaturateActive = options:Toggle("desaturateActive", {
      name = "Grayscale while buff is active",
      order = 3,
      hidden = IsInactive,
    }),
    activeGlowStyle = options:Select("activeGlowStyle", {
      name = "Active glow",
      order = 4,
      values = Glow.GetStyleValues(true),
      hidden = IsInactive,
      read = function(cfg) return Glow.ResolveStyle(cfg.activeGlowStyle, cfg.buffGlowDesign) end,
      write = function(cfg, value)
        cfg.activeGlowStyle, cfg.buffGlowDesign = Glow.StoreStyle(value, cfg.buffGlowDesign)
        cfg.buffGlowEnabled = value ~= "NONE" and not IsInactive(cfg)
      end,
    }),
    hideViewerIcon = options:Toggle("buffGlowHideViewerIcon", {
      name = "Hide from Buff Icons",
      desc = "Hide the aura used for this glow from the Buff Icons group.",
      order = 12,
      hidden = IsGlowOff,
    }),
    color = options:Color("activeGlowColor", {
      name = "Glow color",
      order = 14,
      hidden = IsGlowOff,
      disabled = function(cfg) return Glow.UsesBlizzardColor(cfg.activeGlowStyle, cfg.buffGlowDesign) end,
      refresh = REFRESH_STYLE,
      write = StoreGlowColor,
    }),
  }
  _PCM_AddActiveBuffOptions(args, options, {
    source = "source",
    cooldownManager = "cdmBuff",
    custom = "customBuff",
  }, 10, {
    source = "Buff source",
    custom = "Custom buff",
    customDesc = "Enter a player buff spell ID.",
    cooldownManagerDesc = "You can select any available Cooldown Manager buff, even if it is not currently shown there. Shown buffs are listed first; buffs not currently shown are grey.",
  }, IsInactive)

  Glow.AddDesignOptions(args, "glow", 15, {
    GetStyle = function()
      local cfg = GetCfg()
      if not cfg or IsGlowOff(cfg) then return "NONE" end
      return cfg.activeGlowStyle ~= "NONE" and cfg.activeGlowStyle or "PIXEL"
    end,
    GetDesign = function() return options:GetValue("buffGlowDesign") end,
    SetDesign = function(design) options:SetValue("buffGlowDesign", design, REFRESH_STYLE) end,
    GetColor = function() return options:GetValue("activeGlowColor") end,
    SetColor = function(color)
      local cfg = GetCfg()
      if not cfg then return end
      StoreGlowColor(cfg, color)
      RefreshStyle(cfg)
    end,
    GetThickness = function() return options:GetValue("buffGlowThickness") end,
    SetThickness = function(value) options:SetValue("buffGlowThickness", value, REFRESH_STYLE) end,
  })
  _PCM_AddRefreshGlowOptions(args, 31, {
    Get = function(key) return options:GetValue(key) end,
    Set = function(key, value)
      local cfg = GetCfg()
      if cfg then cfg[key] = value end
    end,
    Refresh = function(styleChanged)
      local cfg = GetCfg()
      if styleChanged then
        RebuildRuntime()
      elseif cfg then
        RefreshStyle(cfg)
      end
    end,
    IsHidden = options:Condition(IsInactive),
  })

  return OptionsUtil.InlineGroup("When active", order, args, options:Condition(_PCM_IsButtonTracker))
end

-- Settings shared by every custom bar. tracker describes the bar:
--   Get, Rebuild, RefreshBar(flags), RefreshNode, RefreshStyle(cfg), Delete
--   kind, spellList, deleteText, widthMin, heightMin, heightMax
--   modeKey: saved key for the fill or drain choice
local function _PCM_BuildCustomBarGroups(tracker)
  local InlineGroup = OptionsUtil.InlineGroup
  local options = OptionsUtil.NewBuilder({
    Get = tracker.Get,
    Changed = function(refresh)
      if refresh == REFRESH_TRACKER then
        tracker.RefreshNode()
      else
        tracker.RefreshBar(refresh or REFRESH_STYLE)
      end
    end,
  })
  local IsButton = options:Condition(_PCM_IsButtonTracker)

  local groups = {
    general = InlineGroup("General", 10, {
      enabled = options:Toggle("enabled", {
        name = "Enable tracker",
        order = 1,
        default = true,
        refresh = REFRESH_TRACKER,
      }),
      deleteBar = {
        type = "execute",
        name = "Delete tracker",
        order = 3,
        confirm = true,
        confirmText = tracker.deleteText,
        func = function()
          wipe(_PCMValueCache)
          tracker.Delete()
          _PCM_RefreshCustomTrackerOptions(nil)
        end,
      },
    }),
    specializationSpells = _PCM_BuildSpecializationSpellGroup(tracker.Get, function()
      return _PCM_GetCustomBarSpellList(tracker.spellList)
    end, tracker.RefreshNode, 15),
    icon = _PCM_BuildCustomIconGroup(tracker.Get, tracker.Rebuild, tracker.kind, 15),
    visibility = InlineGroup("Visibility", 20, {
      hideOutOfCombat = options:Toggle("hideOutOfCombat", {
        name = "Hide out of combat",
        order = 22,
        refresh = REFRESH_VISIBILITY,
      }),
      outOfCombatAlpha = options:Range("outOfCombatAlpha", {
        name = "Out-of-combat opacity",
        order = 23,
        min = 0,
        max = 100,
        refresh = REFRESH_VISIBILITY,
        disabled = function(cfg) return cfg.hideOutOfCombat ~= true end,
      }),
    }, IsButton),
    barLayout = InlineGroup("Bar Size & Layout", 30, {
      width = options:Range("width", {
        name = "Total width",
        order = 30,
        min = tracker.widthMin,
        max = 600,
        refresh = REFRESH_LAYOUT,
      }),
      height = options:Range("height", {
        name = "Bar height",
        order = 31,
        min = tracker.heightMin,
        max = tracker.heightMax,
        refresh = REFRESH_LAYOUT,
      }),
      orientation = options:Select("orientation", {
        name = "Orientation",
        order = 32,
        values = { horizontal = "Horizontal", vertical = "Vertical" },
        refresh = REFRESH_LAYOUT,
        write = function(cfg, value)
          cfg.orientation = value
          cfg.fillDirection = value == "vertical" and "UP" or "RIGHT"
          if cfg.iconAnchor then
            cfg.iconAnchor = value == "vertical" and "top" or "left"
          end
        end,
      }),
      fillDirection = options:Select("fillDirection", {
        name = "Direction",
        order = 34,
        values = function(cfg)
          if cfg and cfg.orientation == "vertical" then
            return { UP = "Up", DOWN = "Down" }
          end
          return { LEFT = "Left", RIGHT = "Right" }
        end,
      }),
    }, IsButton),
    barDesign = InlineGroup("Bar Design", 40, {}, IsButton),
    whenActive = _PCM_BuildCustomBarBuffGlowGroup(tracker.Get, tracker.Rebuild, tracker.RefreshStyle, 47),
    fontSettings = InlineGroup("Font Settings", 60, {
      showText = options:Toggle("showText", { name = "Show text", order = 59, default = true }),
    }, IsButton),
  }

  if tracker.modeKey then
    groups.barLayout.args.barMode = options:Select(tracker.modeKey, {
      name = "Bar mode",
      order = 33,
      values = { fill = "Fill", drain = "Drain" },
    })
  end

  return groups, options
end

-- Settings shared by the cooldown and charge bars.
local function _PCM_BuildCooldownBarGroups(tracker)
  local groups, options = _PCM_BuildCustomBarGroups(tracker)

  groups.visibility.args.showIcon = options:Toggle("showIcon", { name = "Show icon beside bar", order = 21 })
  groups.barLayout.args.texture = options:Texture("texture", { name = "Bar texture", order = 35 })
  groups.barDesign.args.useClassColor = options:Toggle("useClassColor", {
    name = "Use class color",
    order = 40,
    write = function(cfg, value)
      cfg.useClassColor = value
      if value then
        local r, g, b = _PCM_GetPlayerClassColor()
        cfg.barColor = { r, g, b, 1 }
      end
    end,
  })
  groups.barDesign.args.barColor = options:Color("barColor", {
    name = "Bar color",
    order = 41,
    disabled = function(cfg) return cfg.useClassColor == true end,
    write = function(cfg, color)
      cfg.useClassColor = false
      cfg.barColor = color
    end,
  })
  groups.whenReady, groups.whenCooldown = _PCM_BuildCustomBarStateGroups(tracker.Get, tracker.Rebuild, tracker.kind == "charge")

  local fontArgs = groups.fontSettings.args
  fontArgs.fontSize = options:Range("fontSize", { name = "Font size", order = 60, min = 8, max = 28 })
  fontArgs.font = options:Font("font", { name = "Timer font", order = 61 })
  fontArgs.fontOutline = options:ThemeOutline("fontOutline", { name = "Font outline", order = 62 })
  fontArgs.fontColor = options:Color("fontColor", { name = "Font color", order = 63 })

  return groups, options
end

local function _PCM_BuildSpellBarLeafArgs(id)
  local groups, options = _PCM_BuildCooldownBarGroups({
    kind = "cooldown",
    spellList = "cooldown",
    deleteText = "Delete this cooldown tracker?",
    widthMin = 80,
    heightMin = 6,
    heightMax = 40,
    modeKey = "direction",
    Get = function() return _PCM_GetSpellBarById(id) end,
    Rebuild = function() Cooldowns:SpellBars_Rebuild() end,
    RefreshBar = function(flags)
      Cooldowns:SpellBars_RefreshBar(id, flags)
      ns.FrameUtil.RefreshSmartSnapState("PCM_SpellBar_" .. tostring(id))
    end,
    RefreshNode = function()
      Cooldowns:SpellBars_Rebuild()
      _PCM_RefreshCustomTrackerOptions("spell:" .. tostring(id))
    end,
    RefreshStyle = function(cfg)
      PCMPresentation.RefreshCustomBarBuffGlowStyle("cooldown:" .. tostring(id), cfg)
    end,
    Delete = function()
      Cooldowns:Enable()
      Cooldowns:SpellBars_DeleteBar(id)
    end,
  })

  groups.barLayout.args.iconAnchor = options:Select("iconAnchor", {
    name = "Icon position",
    order = 35,
    refresh = REFRESH_LAYOUT,
    values = function(cfg)
      if cfg and cfg.orientation == "vertical" then
        return { top = "Top", bottom = "Bottom" }
      end
      return { left = "Left", right = "Right" }
    end,
    disabled = function(cfg) return cfg.showIcon ~= true end,
  })

  local designArgs = groups.barDesign.args
  designArgs.borderColor = options:Color("borderColor", {
    name = "Border color",
    order = 42,
    default = { 0.12, 0.12, 0.12, 0.955 },
  })
  designArgs.borderSize = options:Range("borderSize", {
    name = "Border thickness",
    order = 43,
    default = 2,
    min = 0,
    max = 6,
  })
  designArgs.backgroundColor = options:Color("backgroundColor", {
    name = "Background color",
    order = 44,
    default = { 0.12, 0.12, 0.12, 0.955 },
  })

  return groups
end

local function _PCM_GetChargeCooldownBarById(id)
  local cfg = Cooldowns:GetCooldownStackBarsDB()[id]
  if cfg then
    Cooldowns.NormalizeCooldownStackBarEntry(cfg, id)
  end
  return cfg
end

local CHARGE_SLOT_COLORS = {
  { 0.8, 0.2, 0.2, 1 },
  { 0.8, 0.8, 0.2, 1 },
  { 0.2, 0.8, 0.2, 1 },
  { 0.2, 0.6, 0.8, 1 },
  { 0.6, 0.2, 0.8, 1 },
}

local function _PCM_GetLiveMaxCharges(cfg)
  local spellID = cfg and Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
  local chargeInfo = spellID and C_Spell.GetSpellCharges(spellID)
  if _G.issecretvalue(chargeInfo) or not chargeInfo then
    return 2
  end
  return Clamp(chargeInfo.maxCharges, 1, 60)
end

local function _PCM_BuildChargeCooldownBarLeafArgs(id)
  local groups, options = _PCM_BuildCooldownBarGroups({
    kind = "charge",
    spellList = "cooldown",
    deleteText = "Delete this charge cooldown tracker?",
    widthMin = 80,
    heightMin = 6,
    heightMax = 40,
    modeKey = "durationBarFillMode",
    Get = function() return _PCM_GetChargeCooldownBarById(id) end,
    Rebuild = function() Cooldowns:CooldownStackBars_Rebuild() end,
    RefreshBar = function(flags)
      Cooldowns:CooldownStackBars_RefreshBar(id, flags)
      ns.FrameUtil.RefreshSmartSnapState("PCMChargeCooldownBar:" .. tostring(id))
    end,
    RefreshNode = function()
      Cooldowns:CooldownStackBars_Rebuild()
      _PCM_RefreshCustomTrackerOptions("chargeSpell:" .. tostring(id))
    end,
    RefreshStyle = function(cfg)
      PCMPresentation.RefreshCustomBarBuffGlowStyle("charge:" .. tostring(id), cfg)
    end,
    Delete = function()
      Cooldowns:Enable()
      Cooldowns:CooldownStackBars_DeleteBar(id)
    end,
  })

  local function HasNoSlotBorder(cfg)
    return cfg.showSlotBorder ~= true
  end

  local designArgs = groups.barDesign.args
  designArgs.showSlotBorder = options:Toggle("showSlotBorder", { name = "Show slot borders", order = 43 })
  designArgs.slotBorderThickness = options:Range("slotBorderThickness", {
    name = "Slot border thickness",
    order = 44,
    min = 0,
    max = 5,
    disabled = HasNoSlotBorder,
  })
  designArgs.slotBorderColor = options:Color("slotBorderColor", {
    name = "Slot border color",
    order = 45,
    disabled = HasNoSlotBorder,
  })
  designArgs.slotSpacing = options:Range("slotSpacing", { name = "Slot spacing", order = 46, min = 0, max = 20 })
  designArgs.slotBackgroundColor = options:Color("slotBackgroundColor", { name = "Slot background color", order = 47 })
  designArgs.opacity = options:Range("opacity", {
    name = "Bar opacity",
    order = 48,
    min = 0,
    max = 100,
    read = function(cfg) return math.floor(cfg.opacity * 100 + 0.5) end,
    write = function(cfg, value) cfg.opacity = value / 100 end,
  })
  designArgs.useDifferentFullColor = options:Toggle("useDifferentFullColor", {
    name = "Use a different full-charge color",
    order = 49,
  })
  designArgs.fullChargeColor = options:Color("fullChargeColor", {
    name = "Full-charge color",
    order = 50,
    disabled = function(cfg) return cfg.useDifferentFullColor ~= true end,
  })
  designArgs.rotateTexture = options:Select("rotateTexture", {
    name = "Texture rotation",
    order = 51,
    values = { AUTO = "Automatic", ON = "Always rotate", OFF = "Never rotate" },
    read = function(cfg)
      if cfg.rotateTexture == nil then return "AUTO" end
      return cfg.rotateTexture and "ON" or "OFF"
    end,
    write = function(cfg, value)
      cfg.rotateTexture = nil
      if value ~= "AUTO" then
        cfg.rotateTexture = value == "ON"
      end
    end,
  })
  designArgs.dynamicTextOnSlot = options:Toggle("dynamicTextOnSlot", {
    name = "Follow the recharging slot",
    order = 52,
    hidden = ns.Client.IsRetail122,
  })
  designArgs.usePerSlotColors = options:Toggle("usePerSlotColors", { name = "Use per-slot colors", order = 53 })

  local slotColorArgs = {}
  for index = 1, _PCM_GetLiveMaxCharges(_PCM_GetChargeCooldownBarById(id)) do
    local key = "chargeSlot" .. index .. "Color"
    slotColorArgs[key] = options:Color(key, {
      name = "Slot " .. index .. " color",
      order = index,
      read = function(cfg) return cfg[key] or CHARGE_SLOT_COLORS[index] or cfg.barColor end,
    })
  end
  groups.slotColors = OptionsUtil.InlineGroup("Slot Colors", 45, slotColorArgs, options:Condition(function(cfg)
    return _PCM_IsButtonTracker(cfg) or cfg.usePerSlotColors ~= true
  end))

  return groups
end

local function _PCM_GetBuffBarById(id)
  local API = ns.Modules.PCM_BB
  local cfg = API.GetStackBarsDB()[id]
  if cfg then
    API.EnsureStackBarDefaults(cfg, id)
  end
  return cfg
end

local function _PCM_RebuildBuffBarsRuntime()
  ns.Modules.PCM_BB:Enable()
  ns.Modules.PCM_BB.RebuildCustomBars()
end

local STACK_THRESHOLD_COLOR_VALUES = {
  CLASS = "Class color",
  CUSTOM = "Custom color",
}

local function _PCM_BuildStackColorThresholdArgs(id, cfg)
  local thresholds = AuraWidget.EnsureStackColorThresholds(cfg)

  local function RefreshStackColors(rebuildOptions)
    ns.Modules.PCM_BB.RefreshCustomBarStyle(id)
    ns.PCMCustomIcons:FlushAuraStyles()
    _PCM_RefreshPreview()
    ns.PCM_ReconcileNativeCDM()

    if rebuildOptions then
      _PCM_RefreshCustomTrackerOptions("bb:" .. tostring(id))
    end
  end

  local function BuildThresholdGroup(index)
    local threshold = thresholds[index]
    local options = OptionsUtil.NewBuilder({
      Get = function() return threshold end,
      Changed = function(refresh) RefreshStackColors(refresh == REFRESH_STACK_ORDER) end,
    })

    local function IsOff()
      return threshold.enabled ~= true
    end

    return OptionsUtil.InlineGroup("Stack color shift " .. index, index, {
      enabled = options:Toggle("enabled", { name = "Enable", order = 1 }),
      value = options:Range("value", {
        name = "Start at stack",
        order = 2,
        min = 1,
        max = 30,
        disabled = IsOff,
        refresh = REFRESH_STACK_ORDER,
        write = function(_, value)
          threshold.value = value
          AuraWidget.EnsureStackColorThresholds(cfg)
        end,
      }),
      colorMode = options:Select("colorMode", {
        name = "Color",
        order = 3,
        default = "CUSTOM",
        values = STACK_THRESHOLD_COLOR_VALUES,
        disabled = IsOff,
      }),
      customColor = options:Color("color", {
        name = "Custom color",
        order = 4,
        disabled = function() return IsOff() or threshold.colorMode ~= "CUSTOM" end,
        write = function(_, color)
          threshold.color = color
          threshold.colorMode = "CUSTOM"
        end,
      }),
      delete = {
        type = "execute",
        name = "Delete color shift",
        confirm = true,
        confirmText = "Delete this color shift?",
        order = 5,
        func = function()
          if AuraWidget.RemoveStackColorThreshold(cfg, index) then
            RefreshStackColors(true)
          end
        end,
      },
    })
  end

  local args = {
    add = {
      type = "execute",
      name = "Add stack color shift",
      order = #thresholds + 1,
      disabled = #thresholds >= 30,
      func = function()
        if AuraWidget.AddStackColorThreshold(cfg, 30) then
          RefreshStackColors(true)
        end
      end,
    },
  }
  for index = 1, #thresholds do
    args["shift" .. index] = BuildThresholdGroup(index)
  end
  return args
end

local function _PCM_BuildBuffBarLeafArgs(id)
  local cfg = _PCM_GetBuffBarById(id)
  local isDuration = cfg.kind == "duration"
  local InlineGroup = OptionsUtil.InlineGroup

  local groups, options = _PCM_BuildCustomBarGroups({
    kind = cfg.kind,
    spellList = "aura",
    deleteText = "Delete this aura tracker?",
    widthMin = 50,
    heightMin = 5,
    heightMax = 80,
    modeKey = isDuration and "durationBarFillMode" or nil,
    Get = function() return _PCM_GetBuffBarById(id) end,
    Rebuild = _PCM_RebuildBuffBarsRuntime,
    RefreshBar = _PCM_RebuildBuffBarsRuntime,
    RefreshNode = function()
      _PCM_RebuildBuffBarsRuntime()
      _PCM_RefreshCustomTrackerOptions("bb:" .. tostring(id))
    end,
    RefreshStyle = function() ns.Modules.PCM_BB.RefreshCustomBarStyle(id) end,
    Delete = function() ns.Modules.PCM_BB.DeleteCustomBar(id) end,
  })

  -- LEFT and RIGHT show the duration as an icon, TOP and BOTTOM as a bar.
  local function UsesDurationIcon(settings)
    return settings.durationAnchor == "LEFT" or settings.durationAnchor == "RIGHT"
  end
  local function IsDurationOff(settings)
    return settings.showDuration ~= true
  end
  local function IsDurationBarHidden(settings)
    return IsDurationOff(settings) or UsesDurationIcon(settings)
  end
  local function IsDurationIconHidden(settings)
    return IsDurationOff(settings) or not UsesDurationIcon(settings)
  end

  local generalArgs = groups.general.args
  generalArgs.auraTrackMode = options:Select("auraTrackMode", {
    name = "Aura type",
    order = 10.5,
    values = { automatic = "Automatic", player_buff = "Buff", target_debuff = "Debuff" },
    sorting = { "automatic", "player_buff", "target_debuff" },
    refresh = REFRESH_TRACKER,
    hidden = function(settings) return isDuration and settings.durationSource == "ground" end,
  })

  local visibilityArgs = groups.visibility.args
  visibilityArgs.showOnlyWhenActive = options:Toggle("showOnlyWhenActive", { name = "Show only when active", order = 13 })

  groups.barLayout.args.barTexture = options:Texture(isDuration and "durationTexture" or "stackTexture", {
    name = "Bar texture",
    order = 22,
    values = function() return OptionsUtil.BuildStatusbarValues(true, "Use theme default", "") end,
    write = function(settings, value)
      settings[isDuration and "durationTexture" or "stackTexture"] = value ~= "" and value or nil
    end,
  })

  local designArgs = groups.barDesign.args
  designArgs.borderSize = options:Range("borderSize", { name = "Border size", order = 50, min = 0, max = 12 })
  designArgs.borderColor = options:Color("borderColor", {
    name = "Border color",
    order = 51,
    default = { 0.20, 0.20, 0.20, 1 },
  })

  local fontArgs = groups.fontSettings.args
  fontArgs.font = options:Font(isDuration and "durationFont" or "font", { name = "Font", order = 63 })
  fontArgs.outline = options:ThemeOutline(isDuration and "durationOutline" or "outline", { name = "Font outline", order = 64 })

  local durationArgs = {
    durationGap = options:Range("durationGap", {
      name = "Spacing between icon and bar",
      order = 72,
      min = 0,
      max = 20,
      hidden = IsDurationOff,
    }),
    durationHeight = options:Range("durationHeight", {
      name = "Bar height",
      order = 74,
      min = 2,
      max = 40,
      hidden = IsDurationBarHidden,
    }),
    durationBarColor = options:Color("durationBarColor", {
      name = "Bar color",
      order = 75,
      hidden = IsDurationBarHidden,
    }),
    durationIconSize = options:Range("durationIconSize", {
      name = "Icon size",
      order = 76,
      min = 8,
      max = 86,
      hidden = IsDurationIconHidden,
      read = function(settings) return settings.durationIconSize or settings.height end,
    }),
    durationIconBorderSize = options:Range("durationIconBorderSize", {
      name = "Icon border size",
      order = 77,
      min = 0,
      max = 12,
      hidden = IsDurationIconHidden,
    }),
    durationIconBorderColor = options:Color("durationIconBorderColor", {
      name = "Icon border color",
      order = 78,
      default = { 0.20, 0.20, 0.20, 1 },
      hidden = IsDurationIconHidden,
    }),
    durationHideSpellIcon = options:Toggle("durationHideSpellIcon", {
      name = "Hide spell icon",
      order = 79,
      hidden = IsDurationIconHidden,
    }),
  }
  groups.duration = InlineGroup("Duration indicator", 70, durationArgs, options:Condition(_PCM_IsButtonTracker))

  if isDuration then
    generalArgs.durationSource = options:Select("durationSource", {
      name = "Duration source",
      desc = ns.PCMCustomDurationSource.sourceHelp,
      order = 10.4,
      width = "full",
      values = ns.PCMCustomDurationSource.sourceValues,
      sorting = { "automatic", "ground", "aura" },
      refresh = REFRESH_TRACKER,
    })
    designArgs.backgroundColor = options:Color("backgroundColor", {
      name = "Background color",
      order = 52,
      default = { 0.12, 0.12, 0.12, 0.95 },
    })
    durationArgs.durationHideIconFrame = options:Toggle("durationHideIconFrame", {
      name = "Show icon",
      order = 12,
      read = function(settings) return not settings.durationHideIconFrame end,
      write = function(settings, value) settings.durationHideIconFrame = not value end,
    })
    durationArgs.durationCountFontSize = options:Range("durationCountFontSize", {
      name = "Font size",
      order = 80,
      min = 0,
      max = 32,
    })
    return groups
  end

  generalArgs.maxStacks = options:Range("maxStacks", { name = "Max stacks (segments)", order = 11, min = 1, max = 30 })
  generalArgs.hideViewerIcon = options:Toggle("hideViewerIcon", { name = "Hide buff icon", order = 12 })
  visibilityArgs.showSpellIconNextToBar = options:Toggle("showSpellIconNextToBar", {
    name = "Show icon beside bar",
    order = 13,
  })
  designArgs.useClassColor = options:Toggle("useClassColor", { name = "Use class color", order = 40 })
  designArgs.barColor = options:Color("barColor", {
    name = "Custom bar color",
    order = 41,
    disabled = function(settings) return settings.useClassColor end,
    write = function(settings, color)
      settings.barColor = color
      settings.useClassColor = false
    end,
  })
  fontArgs.fontSize = options:Range("fontSize", { name = "Font size", order = 60, min = 0, max = 32 })
  fontArgs.fontOffsetX = options:Range("fontOffsetX", { name = "Charge font offset X", order = 61, min = -50, max = 50 })
  fontArgs.fontOffsetY = options:Range("fontOffsetY", { name = "Charge font offset Y", order = 62, min = -50, max = 50 })
  durationArgs.showDuration = options:Toggle("showDuration", { name = "Enable indicator", order = 70 })
  durationArgs.durationAnchor = options:Select("durationAnchor", {
    name = "Indicator position",
    order = 71,
    values = { TOP = "Bar above", BOTTOM = "Bar below", LEFT = "Icon left", RIGHT = "Icon right" },
    hidden = IsDurationOff,
  })
  groups.stackColors = InlineGroup("Stack color shifts", 45, _PCM_BuildStackColorThresholdArgs(id, cfg))

  return groups
end

local function _PCM_IsSpellBarLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  Cooldowns.NormalizeSpecAssignments(cfg)

  local spellID = Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
  if not spellID then
    return false
  end

  if cfg.forceShow == true then
    return true
  end

  return Cooldowns.DoesPlayerKnowSavedSpell(spellID) == true
end

local function _PCM_IsChargeCooldownBarLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  Cooldowns.NormalizeSpecAssignments(cfg)

  local spellID = Cooldowns.GetTrackedSpellIDForCurrentSpec(cfg)
  if not spellID then
    return false
  end

  return Cooldowns.DoesPlayerKnowSavedSpell(spellID) == true
end

local function _PCM_IsBuffBarLoaded(cfg)
  if cfg.enabled == false then
    return false
  end

  Cooldowns.NormalizeSpecAssignments(cfg)
  return ns.Modules.PCM_BB.IsTrackedSpellAvailable(cfg) == true
end

local function _PCM_SortedCustomBarIds(root)
  local ids = {}
  for id in pairs(root) do
    ids[#ids + 1] = id
  end

  table.sort(ids, function(a, b)
    local ea = root[a]
    local eb = root[b]
    local la = Cooldowns.GetCustomBarDisplayName(ea)
    local lb = Cooldowns.GetCustomBarDisplayName(eb)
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
  if not activePath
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
      option.order = option.order + 10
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
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe.forceCooldownSwipe == true and "Disabled" or "Enabled"
      end,
      swipeShow = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe[entry.settingsFamily == "buff" and "duration" or "cooldown"] ~= false
      end,
      durationSwipe = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe.duration ~= false
      end,
      swipeGCD = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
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
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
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
      get = function() return layout.iconSize end,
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
      get = function() return layout.spacing end,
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
      get = function() return layout.columns end,
      set = function(_, value) layout.columns = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.growth = {
      type = "select",
      name = "Horizontal growth",
      order = 13,
      values = { LEFT = "Left", CENTER = "Centered", RIGHT = "Right" },
      sorting = { "LEFT", "CENTER", "RIGHT" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.growth end,
      set = function(_, value) layout.growth = value ns.PCMGroupManager:RequestLayout() end,
    }
    args.rowGrowth = {
      type = "select",
      name = "Row growth",
      order = 14,
      values = { UP = "Up", DOWN = "Down" },
      sorting = { "UP", "DOWN" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.rowGrowth end,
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
      get = function() return layout.width end,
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
      get = function() return layout.height end,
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
      get = function() return layout.rowSpacing end,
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
    overviewArgs.addon = Addon:GetChildAddonControl("PleebUI_CooldownManager")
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
            trackers = trackers + 1
            if config.enabled ~= false then enabledTrackers = enabledTrackers + 1 end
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
    local newOrder = math.floor(value)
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
  if option.set then
    local set = option.set
    option.set = function(...)
      set(...)
      _PCM_RefreshPreview()
    end
  end

  if option.func then
    local func = option.func
    option.func = function(...)
      func(...)
      _PCM_RefreshPreview()
    end
  end

  if option.args then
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
    local activeKey = activePath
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
  _PCM_EnsureRootDefaults = P:Def('_PCM_EnsureRootDefaults', _PCM_EnsureRootDefaults)
  GetPCMRoot = P:Def('GetPCMRoot', GetPCMRoot)
  GetViewerBorderDB = P:Def('GetViewerBorderDB', GetViewerBorderDB)
  GetViewerIconSize = P:Def('GetViewerIconSize', GetViewerIconSize)
  GetViewerIconSpacing = P:Def('GetViewerIconSpacing', GetViewerIconSpacing)
  SetViewerFixedWidth = P:Def('SetViewerFixedWidth', SetViewerFixedWidth)
  GetViewerIconsPerRow = P:Def('GetViewerIconsPerRow', GetViewerIconsPerRow)
  SetViewerIconsPerRow = P:Def('SetViewerIconsPerRow', SetViewerIconsPerRow)
  GetViewerFontConfig = P:Def('GetViewerFontConfig', GetViewerFontConfig)
  _PCM_RefreshBuffIconViewer = P:Def('_PCM_RefreshBuffIconViewer', _PCM_RefreshBuffIconViewer)
  _PCM_BuildBuffIconFontArgs = P:Def('_PCM_BuildBuffIconFontArgs', _PCM_BuildBuffIconFontArgs)
  _PCM_BuildBuffIconsTabArgs = P:Def('_PCM_BuildBuffIconsTabArgs', _PCM_BuildBuffIconsTabArgs)
  _PCM_BuildCooldownViewerArgs = P:Def('_PCM_BuildCooldownViewerArgs', _PCM_BuildCooldownViewerArgs)
  _PCM_BuildEssentialGlowArgs = P:Def('_PCM_BuildEssentialGlowArgs', _PCM_BuildEssentialGlowArgs)
  _PCM_GetIconOutlineValues = P:Def('_PCM_GetIconOutlineValues', _PCM_GetIconOutlineValues)
  _PCM_GetIconTriState = P:Def('_PCM_GetIconTriState', _PCM_GetIconTriState)
  _PCM_SetIconTriState = P:Def('_PCM_SetIconTriState', _PCM_SetIconTriState)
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

