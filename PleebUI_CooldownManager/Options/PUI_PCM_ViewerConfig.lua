local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local Glow = ns.Glow
local UnpackColor = ns.Util.UnpackColor
local DB = ns.PCM_DBExports
local GetPCMRoot = DB.GetConfiguredRoot
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local CustomRows = OptionsUtil.CustomRows
local _PCM_ConfigRefreshViewers = Config.ConfigRefreshViewers
local GetViewerBorderDB = Config.GetViewerBorderDB
local GetViewerIconSize = Config.GetViewerIconSize
local GetViewerIconSpacing = Config.GetViewerIconSpacing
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

-- Settings that are saved per viewer in one table of the style, such as style.viewerSizes[viewerKey].
local function _PCM_NewViewerStyleRows(cm, tableKey, Refresh)
  return OptionsUtil.NewBuilder({
    Get = function() return cm.style[tableKey] end,
    Changed = Refresh,
  })
end

local function _PCM_AddViewerBorderArgs(args, cm, viewerKey, sizeKey, colorKey, order)
  local border = OptionsUtil.NewBuilder({
    Get = function() return GetViewerBorderDB(cm, viewerKey) end,
    Changed = function() Cooldowns._RefreshOwnedViewers(viewerKey) end,
  })
  args[sizeKey] = border:BorderSize("thickness", {
    field = ns.PCMFields.viewerBorderSize,
    order = order,
    write = function(settings, value)
      settings.useModule = false
      Cooldowns.SetViewerBorderThickness(viewerKey, value)
    end,
  })
  args[colorKey] = border:Color("color", {
    name = "Border color",
    order = order + 1,
    write = function(settings, color)
      settings.useModule = false
      Cooldowns.SetViewerBorderColor(viewerKey, UnpackColor(color))
    end,
  })
end

local function _PCM_AddViewerText(args, GetFonts, Refresh, prefix, role, order, sizeKey)
  OptionsUtil.NewBuilder({
    Get = function()
      local fonts = GetFonts()
      fonts[role] = fonts[role] or {}
      return fonts[role]
    end,
    Changed = Refresh,
  }):AddIconText(args, prefix, { role = role, order = order, sizeKey = sizeKey })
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

  local function Refresh()
    _PCM_RefreshBuffIconViewer(viewerKey)
  end

  local function GetFonts()
    return DB.GetProfileBuffsViewerFontDB(viewerKey)
  end

  -- Saves a tracked buff and reports whether it was added.
  local function SetTracked(key)
    return function(tracking, enabled)
      local addedBuff = enabled and tracking[key] ~= true
      tracking[key] = enabled
      _PCM_RefreshCustomBuffTracking(addedBuff)
    end
  end

  local tracking = OptionsUtil.NewBuilder({ Get = DB.GetBuffIconTrackingDB })

  args.showTooltips = CustomRows:Toggle("showTooltips", {
    name = "Show tooltips",
    desc = "Show tooltips when hovering tracked buff icons.",
    order = 7,
    read = function() return Cooldowns:GetViewerTooltipsEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetViewerTooltipsEnabled(viewerKey, enabled) end,
  })

  args.hideWhenInactive = CustomRows:Toggle("hideWhenInactive", {
    name = "Hide when inactive",
    desc = "Only show tracked buff icons while their aura is active.",
    order = 8,
    read = function() return Cooldowns:GetViewerHideWhenInactive(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetViewerHideWhenInactive(viewerKey, enabled) end,
  })

  args.powerInfusion = tracking:Toggle("powerInfusion", {
    name = "Track Power Infusion",
    desc = "Add Power Infusion to this Buff Icon group even when it is not tracked in Blizzard's Cooldown Manager.",
    order = 1,
    write = SetTracked("powerInfusion"),
  })

  args.bloodlust = tracking:Toggle("bloodlust", {
    name = "Track Bloodlust effects",
    desc = "Track Bloodlust, Heroism, Time Warp, Primal Rage, Fury of the Aspects, and Harrier's Cry as one icon.",
    order = 2,
    write = SetTracked("bloodlust"),
  })

  args.customBuffSpellIDs = tracking:Input("customSpellIDs", {
    name = "Custom buff spell IDs",
    desc = "Add buffs on you or your pet that are not tracked in Blizzard's Cooldown Manager. Separate multiple spell IDs with commas or spaces.",
    order = 3,
    width = "full",
    validate = function(_, value)
      local _, errorMessage = _PCM_ParseCustomBuffSpellIDs(value)
      return errorMessage or true
    end,
    read = function(settings) return table.concat(settings.customSpellIDs, ", ") end,
    write = function(settings, value)
      local spellIDs = _PCM_ParseCustomBuffSpellIDs(value)
      local previousIDs = {}
      for _, spellID in ipairs(settings.customSpellIDs) do
        previousIDs[spellID] = true
      end

      local addedBuff = false
      for _, spellID in ipairs(spellIDs) do
        if not previousIDs[spellID] then
          addedBuff = true
          break
        end
      end

      settings.customSpellIDs = spellIDs
      _PCM_RefreshCustomBuffTracking(addedBuff)
    end,
  })

  args.growth = _PCM_NewViewerStyleRows(cm, "viewerGrowth", Refresh):Select(viewerKey, {
    name = "Growth direction",
    order = 9,
    values = {
      CENTER = "Centered",
      RIGHT = "Grow right",
      LEFT = "Grow left",
    },
    default = "CENTER",
  })

  args.iconSize = _PCM_NewViewerStyleRows(cm, "viewerSizes", Refresh):Range(viewerKey, {
    name = "Icon size", order = 10, min = 12, max = 86,
    read = function() return GetViewerIconSize(cm, viewerKey) end,
  })

  args.iconSpacing = _PCM_NewViewerStyleRows(cm, "viewerSpacing", Refresh):Range(viewerKey, {
    name = "Icon spacing", order = 11, min = 0, max = 8,
    read = function() return GetViewerIconSpacing(cm, viewerKey) end,
  })

  args.iconsPerRow = _PCM_NewViewerStyleRows(cm, "viewerColumns", Refresh):Range(viewerKey, {
    name = "Maximum icons per row",
    desc = "Set 0 to keep the Buff Icons group on one row.",
    order = 12, min = 0, max = 40,
  })

  _PCM_AddViewerBorderArgs(args, viewerCM, viewerKey, "viewerBorderSize", "viewerBorderColor", 20)

  args.showCountdown = CustomRows:Toggle("showCountdown", {
    name = "Show countdown", order = 1,
    read = function() return Cooldowns:GetDurationCountEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetDurationCountEnabled(viewerKey, enabled) end,
  })
  args.countBuff = CustomRows:Toggle("countBuff", {
    name = "Show stacks", order = 1,
    read = function() return Cooldowns:GetBuffCountEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetBuffCountEnabled(viewerKey, enabled) end,
  })
  _PCM_AddViewerText(args, GetFonts, Refresh, "Duration", "cooldown", 30)
  _PCM_AddViewerText(args, GetFonts, Refresh, "Stack", "charge", 50)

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

  local function Refresh()
    _PCM_ConfigRefreshViewers(viewerKey, opts)
  end

  local function RefreshRows()
    _PCM_ConfigRefreshViewers(viewerKey, opts, "layout")
  end

  local function RefreshSize()
    RefreshRows()
    ns.FrameUtil.RefreshSmartSnapState("PCM_" .. viewerKey)
  end

  local function GetFonts()
    return GetViewerFontConfig(viewerKey)
  end

  local function GetViewerBorderPad()
    local border = GetViewerBorderDB(cm, viewerKey)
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

  args.widthMode = _PCM_NewViewerStyleRows(cm, "viewerWidthMode", RefreshSize):Select(viewerKey, {
    name = "Width mode",
    order = 10,
    values = {
      icon = "Icon size",
      fixed = "Fixed width",
    },
    read = function() return Cooldowns._GetWidthModeForViewer(viewerKey, style) end,
  })

  args.iconSize = _PCM_NewViewerStyleRows(cm, "viewerSizes", RefreshSize):Range(viewerKey, {
    field = ns.PCMFields.viewerIconSize, order = 11,
    hidden = function() return Cooldowns._GetWidthModeForViewer(viewerKey, style) == "fixed" end,
    read = function() return GetViewerIconSize(cm, viewerKey) end,
  })

  args.fixedWidth = _PCM_NewViewerStyleRows(cm, "viewerFixedWidth", RefreshSize):Range(viewerKey, {
    field = ns.PCMFields.viewerWidth, order = 12,
    read = GetViewerTotalWidth,
    write = function(widths, value)
      style.viewerWidthMode[viewerKey] = "fixed"
      widths[viewerKey] = ns.Util.ClampField(ns.Pixel.Round(value - GetViewerBorderPad()), ns.PCMFields.viewerWidth)
    end,
  })

  args.iconSpacing = _PCM_NewViewerStyleRows(cm, "viewerSpacing", RefreshSize):Range(viewerKey, {
    field = ns.PCMFields.viewerSpacing, order = 13,
    read = function() return GetViewerIconSpacing(cm, viewerKey) end,
  })

  if viewerKey == "EssentialCooldownViewer" or viewerKey == "UtilityCooldownViewer" then
    args.iconsPerRow = _PCM_NewViewerStyleRows(cm, "viewerColumns", RefreshRows):Range(viewerKey, {
      name = "Maximum icons on first row",
      desc = "Set 0 to keep this group on one row.",
      order = 14, min = 0, max = 40,
    })

    args.growUp = _PCM_NewViewerStyleRows(cm, "viewerRowGrowth", RefreshRows):Toggle(viewerKey, {
      name = "Grow up",
      desc = "Place overflow icons above the first row.",
      order = 15,
      read = function(growth) return growth[viewerKey] == "UP" end,
      write = function(growth, enabled) growth[viewerKey] = enabled and "UP" or "DOWN" end,
    })
  end

  args.showTooltips = CustomRows:Toggle("showTooltips", {
    name = "Show tooltips",
    desc = "Show tooltips when hovering cooldown icons.",
    order = 16,
    disabled = function() return not DB.IsRendererMigrationComplete() end,
    read = function() return Cooldowns:GetViewerTooltipsEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetViewerTooltipsEnabled(viewerKey, enabled) end,
  })

  _PCM_AddViewerBorderArgs(args, cm, viewerKey, "borderThickness", "borderColor", 30)

  local swipe = OptionsUtil.NewBuilder({
    Get = function() return DB.GetViewerSwipeDB(viewerKey) end,
    Changed = Refresh,
  })

  local function IsCooldownTimerOff()
    return DB.GetViewerSwipeDB(viewerKey).cooldownTimerEnabled == false
  end

  local function IsDurationTimerOff()
    return DB.GetViewerSwipeDB(viewerKey).forceCooldownSwipe == true
  end

  args.forceCooldown = swipe:Toggle("forceCooldownSwipe", {
    name = "Enable buff duration timer",
    desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
    order = 1,
    read = function(settings) return settings.forceCooldownSwipe ~= true end,
    write = function(settings, enabled) settings.forceCooldownSwipe = not enabled end,
  })
  args.cooldownTimerEnabled = swipe:Toggle("cooldownTimerEnabled", {
    name = "Enable spell cooldown timer",
    desc = "Tracks how long until the spell is ready again. An enabled buff duration timer takes priority while a buff, totem or other effect is active.",
    order = 1,
    default = true,
  })
  args.desaturateCooldown = swipe:Toggle("desaturateCooldown", {
    name = "Grayscale on cooldown",
    desc = "Turns icons gray during a spell cooldown. The global cooldown keeps their colors. Individual saturation settings take priority.",
    order = 39,
  })
  args.swipeGCD = swipe:Toggle("gcd", { name = "Show global cooldown swipe", order = 40 })
  args.swipeCooldown = swipe:Toggle("cooldown", {
    name = "Show cooldown swipe",
    order = 41,
    disabled = IsCooldownTimerOff,
  })
  args.swipeDuration = swipe:Toggle("duration", {
    name = "Show duration swipe",
    desc = "Draw a swipe for active auras, totems and similar effects when the duration timer is enabled.",
    order = 42,
    disabled = IsDurationTimerOff,
  })

  for index, kind in ipairs({ "cooldown", "duration", "gcd" }) do
    local label = kind == "gcd" and "GCD" or kind == "duration" and "Duration" or "Cooldown"
    local colorField = kind .. "Color"
    local edgeField = kind .. "Edge"
    args[kind .. "SwipeColor"] = swipe:Color(colorField, {
      name = label .. " swipe color",
      order = 47 + index * 2,
      read = function(settings) return settings[colorField] or settings.swipeColor end,
    })
    args[kind .. "SwipeEdge"] = swipe:Toggle(edgeField, {
      name = label .. " swipe edge",
      order = 48 + index * 2,
      read = function(settings)
        if settings[edgeField] ~= nil then return settings[edgeField] end
        return settings.drawEdge ~= false
      end,
    })
    args[kind .. "SwipeEdgeColor"] = swipe:Color(kind .. "EdgeColor", {
      name = label .. " swipe edge color",
      order = 49 + index * 2,
    })
  end

  args.countCooldown = CustomRows:Toggle("countCooldown", {
    name = "Show cooldown text",
    order = 44,
    disabled = IsCooldownTimerOff,
    read = function() return DB.GetViewerCountDB(viewerKey).cooldown ~= false end,
    write = function(_, enabled) Cooldowns:SetCooldownCountEnabled(viewerKey, enabled) end,
  })
  args.countDuration = CustomRows:Toggle("countDuration", {
    name = "Show duration text",
    order = 45,
    disabled = IsDurationTimerOff,
    read = function() return Cooldowns:GetDurationCountEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetDurationCountEnabled(viewerKey, enabled) end,
  })
  args.countCharge = CustomRows:Toggle("countCharge", {
    name = "Show charge count",
    order = 45,
    read = function() return Cooldowns:GetChargeCountEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetChargeCountEnabled(viewerKey, enabled) end,
  })
  args.countBuff = CustomRows:Toggle("countBuff", {
    name = "Show buff stacks",
    order = 47,
    hidden = true,
    read = function() return Cooldowns:GetBuffCountEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetBuffCountEnabled(viewerKey, enabled) end,
  })
  args.keybindToggle = CustomRows:Toggle("keybindToggle", {
    name = "Show keybinds",
    order = 50,
    read = function() return Cooldowns:GetKeybindTextEnabled(viewerKey) end,
    write = function(_, enabled) Cooldowns:SetKeybindTextEnabled(viewerKey, enabled) end,
  })
  args.showCountdown = CustomRows:Toggle("showCountdown", {
    name = "Show countdown",
    desc = "Show countdown text for cooldowns and active durations. Use Timers & Swipes to control each timer separately.",
    order = 1,
    read = function()
      return Cooldowns:GetCooldownCountEnabled(viewerKey) or Cooldowns:GetDurationCountEnabled(viewerKey)
    end,
    write = function(_, enabled)
      Cooldowns:SetCooldownCountEnabled(viewerKey, enabled)
      Cooldowns:SetDurationCountEnabled(viewerKey, enabled)
    end,
  })

  _PCM_AddViewerText(args, GetFonts, Refresh, "cooldown", "cooldown", 60, "FontSize")
  _PCM_AddViewerText(args, GetFonts, Refresh, "keybind", "keybind", 70, "FontSize")
  _PCM_AddViewerText(args, GetFonts, Refresh, "charge", "charge", 80, "FontSize")
  return args
end

local function _PCM_BuildEssentialGlowArgs(cm)
  local args = {}
  local glow = cm.glow

  local function Refresh()
    Cooldowns:RefreshViewerGlows()
  end

  local options = OptionsUtil.NewBuilder({ Get = function() return glow end, Changed = Refresh })

  args.enabled = options:Toggle("enabled", { name = "Enable custom glow", order = 1 })
  args.showOnCooldown = options:Toggle("showOnCooldown", {
    name = "Allow proc glow while spell is on cooldown",
    desc = "When off, the glow stays hidden until the spell is ready. The global cooldown does not count.",
    order = 1.5,
  })
  args.type = options:Select("type", {
    name = "Glow style",
    order = 2,
    values = Glow.GetStyleValues(),
    read = DB.GetProcGlowStyle,
    write = DB.SetProcGlowStyle,
  })
  args.color = options:Color("color", {
    name = "Glow color",
    order = 4,
    disabled = function() return Glow.UsesBlizzardColor(DB.GetProcGlowStyle(glow), glow) end,
  })

  Glow.AddDesignOptions(args, "procGlow", 5, {
    GetStyle = function() return glow.enabled ~= false and DB.GetProcGlowStyle(glow) or "NONE" end,
    GetDesign = function() return DB.GetProcGlowDesign(glow) end,
    SetDesign = function(design)
      DB.SetProcGlowDesign(glow, design)
      Refresh()
    end,
    GetColor = function() return glow.color end,
    SetColor = function(color)
      glow.color = color
      Refresh()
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
