local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local Glow = ns.Glow
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local IconSkin = ns.IconSkin
local DB = ns.PCM_DBExports
local GetPCMRoot = DB.GetConfiguredRoot
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local _PCM_ConfigRefreshViewers = Config.ConfigRefreshViewers
local GetViewerBorderDB = Config.GetViewerBorderDB
local GetViewerIconSize = Config.GetViewerIconSize
local GetViewerIconSpacing = Config.GetViewerIconSpacing
local SetViewerFixedWidth = Config.SetViewerFixedWidth
local GetViewerIconsPerRow = Config.GetViewerIconsPerRow
local SetViewerIconsPerRow = Config.SetViewerIconsPerRow
local GetViewerFontConfig = Config.GetViewerFontConfig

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
    desc = "Add buffs on you or your pet that are not tracked in Blizzard's Cooldown Manager. Separate multiple spell IDs with commas or spaces.",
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
      Cooldowns._RefreshOwnedViewers(viewerKey)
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
      Cooldowns._RefreshOwnedViewers(viewerKey)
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
      Cooldowns._RefreshOwnedViewers(viewerKey)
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
      Cooldowns._RefreshOwnedViewers(viewerKey)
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

  args.showOnCooldown = {
    type = "toggle",
    name = "Allow proc glow while spell is on cooldown",
    desc = "When off, the glow stays hidden until the spell is ready. The global cooldown does not count.",
    order = 1.5,

    get = function() return glow.showOnCooldown == true end,
    set = function(_, v)
      glow.showOnCooldown = v == true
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
_PCM_RefreshBuffIconViewer = P:Def('_PCM_RefreshBuffIconViewer', _PCM_RefreshBuffIconViewer)
_PCM_BuildBuffIconFontArgs = P:Def('_PCM_BuildBuffIconFontArgs', _PCM_BuildBuffIconFontArgs)
_PCM_BuildBuffIconsTabArgs = P:Def('_PCM_BuildBuffIconsTabArgs', _PCM_BuildBuffIconsTabArgs)
_PCM_BuildCooldownViewerArgs = P:Def('_PCM_BuildCooldownViewerArgs', _PCM_BuildCooldownViewerArgs)
_PCM_BuildEssentialGlowArgs = P:Def('_PCM_BuildEssentialGlowArgs', _PCM_BuildEssentialGlowArgs)
_PCM_BuildCooldownViewerTreeArgs = P:Def('_PCM_BuildCooldownViewerTreeArgs', _PCM_BuildCooldownViewerTreeArgs)
_PCM_BuildEssentialTabArgs = P:Def('_PCM_BuildEssentialTabArgs', _PCM_BuildEssentialTabArgs)

Config.RefreshBuffIconViewer = _PCM_RefreshBuffIconViewer
Config.BuildBuffIconsTabArgs = _PCM_BuildBuffIconsTabArgs
Config.BuildEssentialGlowArgs = _PCM_BuildEssentialGlowArgs
Config.BuildCooldownViewerTreeArgs = _PCM_BuildCooldownViewerTreeArgs
Config.BuildEssentialTabArgs = _PCM_BuildEssentialTabArgs
