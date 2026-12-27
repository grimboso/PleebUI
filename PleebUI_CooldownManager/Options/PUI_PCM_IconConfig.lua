local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local Glow = ns.Glow
local UnpackColor = ns.Util.UnpackColor
local IconSkin = ns.IconSkin
local IconSettings = ns.PCMIconSettings
local DB = ns.PCM_DBExports
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local _PCM_AddIconGlowDesignOptions = Config.AddIconGlowDesignOptions
local _PCM_GetIconGlowStyle = Config.GetIconGlowStyle
local _PCM_SetIconGlowStyle = Config.SetIconGlowStyle
local _PCM_IsIconGlowColorDisabled = Config.IsIconGlowColorDisabled
local ICON_INHERIT = Config.ICON_INHERIT
local ICON_SETTING_SOURCES = Config.ICON_SETTING_SOURCES
local _PCM_GetIconOutlineValues = Config.GetIconOutlineValues
local _PCM_GetIconTriState = Config.GetIconTriState
local _PCM_SetIconTriState = Config.SetIconTriState
local _PCM_AddIconRefreshGlowOptions = Config.AddIconRefreshGlowOptions

local _PCM_BuildIconOverrideArgs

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
_PCM_BuildIconTextSettingsArgs = P:Def('_PCM_BuildIconTextSettingsArgs', _PCM_BuildIconTextSettingsArgs)
_PCM_BuildIconOverrideArgs = P:Def('_PCM_BuildIconOverrideArgs', _PCM_BuildIconOverrideArgs)

Config.BuildIconOverrideArgs = _PCM_BuildIconOverrideArgs
