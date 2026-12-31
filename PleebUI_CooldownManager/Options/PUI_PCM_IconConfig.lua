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
local CustomRows = OptionsUtil.CustomRows
local ICON_INHERIT = Config.ICON_INHERIT
local ICON_SETTING_SOURCES = Config.ICON_SETTING_SOURCES
local _PCM_AddIconRefreshGlowOptions = Config.AddIconRefreshGlowOptions

local function IsSet(value)
  return value ~= nil
end

-- Builds options for the overrides of one icon. Each override is saved per section, and nil follows the group.
-- show(value) and store(value) are optional and convert the saved value.
local function _PCM_NewIconRows(viewerKey, entry, Refresh)
  local builder = OptionsUtil.NewBuilder({ Get = function() return entry end, Changed = Refresh })
  local rows = {}

  function rows.Get(section, field)
    return IconSettings:GetField(entry, section, field)
  end

  function rows.Set(section, field, value)
    IconSettings:SetField(entry, section, field, value)
  end

  function rows.Add(method, section, field, option)
    local show, store = option.show, option.store
    option.show, option.store = nil, nil
    option.read = function()
      local value = rows.Get(section, field)
      if show then return show(value) end
      return value
    end
    option.write = option.write or function(_, value)
      if store then value = store(value) end
      rows.Set(section, field, value)
    end
    return builder[method](builder, field, option)
  end

  -- Turns an override on with the value from GetStart, or off.
  function rows.Override(section, field, option, GetStart)
    option.show = IsSet
    option.write = function(_, enabled)
      rows.Set(section, field, enabled and GetStart() or nil)
    end
    return rows.Add("Toggle", section, field, option)
  end

  function rows.IsOff(section, field)
    return function() return rows.Get(section, field) == nil end
  end

  -- values: one label per choice, and the choice that is saved as true. The first choice follows the group.
  function rows.Choice(section, field, option, inheritLabel)
    local onKey, offKey = "SHOW", "HIDE"
    if option.values then
      onKey, offKey = option.onKey, option.offKey
      option.onKey, option.offKey = nil, nil
    else
      option.values = { SHOW = "Show", HIDE = "Hide" }
    end
    option.values[ICON_INHERIT] = inheritLabel or "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings"
    option.show = function(value)
      if value == nil then return ICON_INHERIT end
      return value == true and onKey or offKey
    end
    option.write = function(_, value)
      if value == ICON_INHERIT then
        rows.Set(section, field, nil)
      else
        rows.Set(section, field, value == onKey)
      end
    end
    return rows.Add("Select", section, field, option)
  end

  -- Adds an opacity or saturation with the toggle that turns it on.
  function rows.AddPercent(args, field, order, overrideName, option)
    args[field .. "Override"] = rows.Override("appearance", field, { name = overrideName, order = order },
      function() return 1 end)
    option.order = order + 1
    option.default = 1
    option.disabled = rows.IsOff("appearance", field)
    args[field] = rows.Add("Opacity", "appearance", field, option)
  end

  function rows.AddGlow(args, field, order, context)
    context.defaultStyle = "NONE"
    context.keepColorRow = true
    context.defaultColor = context.defaultColor or { 1, 1, 1, 1 }
    context.Get = function(key) return rows.Get("appearance", key) end
    context.Set = function(key, value) rows.Set("appearance", key, value) end
    context.Refresh = Refresh
    context.IsHidden = function() return false end
    Glow.AddOptions(args, field, order, context)
  end

  function rows.Texture(order)
    return rows.Add("Input", "appearance", "texture", {
      name = "Custom texture",
      desc = "Leave empty to use the spell icon. Enter a texture path or file ID.",
      order = order,
      store = function(value)
        value = value:match("^%s*(.-)%s*$")
        if value == "" then return nil end
        return tonumber(value) or value
      end,
    })
  end

  function rows.Reset(order)
    return {
      type = "execute",
      name = "Reset this icon to shared settings",
      confirm = true,
      confirmText = "Clear this icon's text, timer and appearance overrides for this specialization? Shared settings and group placement stay unchanged.",
      order = order,
      func = function()
        IconSettings:ResetEntry(entry)
        Refresh()
      end,
    }
  end

  return rows
end

local function _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, role, label, orderBase)
  local rows = _PCM_NewIconRows(viewerKey, entry, function()
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
  end)
  local prefix = role

  local function GetViewerFont()
    if viewerKey == "BuffIconCooldownViewer" then
      return DB.GetProfileBuffsViewerFontDB(viewerKey)[role]
    end
    return Cooldowns._ResolveFontOpts(role, viewerKey)
  end

  args[prefix .. "Header"] = {
    type = "header",
    name = label,
    order = orderBase,
  }
  args[prefix .. "Show"] = rows.Choice(role, "show", {
    name = role == "cooldown" and (entry.settingsFamily == "buff" and "Show duration countdown" or "Show cooldown countdown")
      or role == "charge" and (entry.settingsFamily == "buff" and "Show stacks" or "Show charges")
      or "Show keybinds",
    order = orderBase + 1,
  })
  args[prefix .. "FontOverride"] = rows.Override(role, "font", {
    name = "Custom font",
    order = orderBase + 2,
  }, function() return OptionsUtil.ResolveFontKey(GetViewerFont().font) end)
  args[prefix .. "Font"] = rows.Add("Font", role, "font", {
    name = "Font",
    order = orderBase + 2.5,
    disabled = rows.IsOff(role, "font"),
    show = function(value) return value or GetViewerFont().font end,
  })
  args[prefix .. "SizeOverride"] = rows.Override(role, "size", {
    name = "Custom font size",
    order = orderBase + 3,
  }, function() return GetViewerFont().size or 12 end)
  args[prefix .. "Size"] = rows.Add("FontSize", role, "size", {
    order = orderBase + 4,
    disabled = rows.IsOff(role, "size"),
    show = function(value) return value or GetViewerFont().size or 12 end,
  })
  args[prefix .. "Outline"] = rows.Add("Select", role, "flags", {
    name = "Outline",
    desc = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings to match its text outline, or choose an outline for this icon.",
    order = orderBase + 5,
    values = function()
      return OptionsUtil.BuildOutlineValues(true, "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings", ICON_INHERIT)
    end,
    default = ICON_INHERIT,
    store = function(value) return value ~= ICON_INHERIT and value or nil end,
  })

  local function HasCustomPosition()
    return rows.Get(role, "point") ~= nil
      or rows.Get(role, "offsetX") ~= nil
      or rows.Get(role, "offsetY") ~= nil
  end

  local function HasGroupPosition()
    return not HasCustomPosition()
  end

  args[prefix .. "PositionOverride"] = rows.Add("Toggle", role, "point", {
    name = "Custom position",
    order = orderBase + 6,
    show = HasCustomPosition,
    write = function(_, enabled)
      local viewerFont = GetViewerFont()
      rows.Set(role, "point", enabled and IconSkin.GetTextAnchor(role, viewerFont.point) or nil)
      rows.Set(role, "offsetX", enabled and (viewerFont.offsetX or 0) or nil)
      rows.Set(role, "offsetY", enabled and (viewerFont.offsetY or 0) or nil)
    end,
  })
  args[prefix .. "Anchor"] = rows.Add("Anchor", role, "point", {
    order = orderBase + 6.5,
    disabled = HasGroupPosition,
    show = function(value) return IconSkin.GetTextAnchor(role, value or GetViewerFont().point) end,
  })
  args[prefix .. "OffsetX"] = rows.Add("OffsetX", role, "offsetX", {
    order = orderBase + 7,
    min = -64, max = 64,
    disabled = HasGroupPosition,
    show = function(value) return value or GetViewerFont().offsetX or 0 end,
  })
  args[prefix .. "OffsetY"] = rows.Add("OffsetY", role, "offsetY", {
    order = orderBase + 8,
    min = -64, max = 64,
    disabled = HasGroupPosition,
    show = function(value) return value or GetViewerFont().offsetY or 0 end,
  })
  args[prefix .. "ColorOverride"] = rows.Override(role, "color", {
    name = "Custom color",
    order = orderBase + 9,
  }, function() return { UnpackColor(GetViewerFont().color) } end)
  args[prefix .. "Color"] = rows.Add("Color", role, "color", {
    name = "Color",
    order = orderBase + 10,
    disabled = rows.IsOff(role, "color"),
    show = function(value) return value or GetViewerFont().color end,
  })
end

local function _PCM_BuildPreviewStateOption(viewerKey, entry)
  return CustomRows:Select("previewState", {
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
    read = function() return IconSettings:GetPreviewState(viewerKey) or "AUTO" end,
    write = function(_, value)
      IconSettings:SetPreviewState(viewerKey, value ~= "AUTO" and value or nil)
      ns.PCMPreview.Refresh()
    end,
  })
end

local function _PCM_AddBuffIconArgs(args, viewerKey, entry)
  local function RefreshAuraPreview()
    IconSettings:SetPreviewState(viewerKey, "AURA", 3)
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
    ns.PCMPreview.Refresh()
  end
  local rows = _PCM_NewIconRows(viewerKey, entry, RefreshAuraPreview)

  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "cooldown", "Duration text", 10)
  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "charge", "Stack text", 30)

  args.swipeHeader = {
    type = "header",
    name = "Aura swipe",
    order = 50,
  }
  args.swipeShow = rows.Choice("swipe", "show", { name = "Visibility", order = 51 })
  args.auraHeader = {
    type = "header",
    name = "Aura active",
    order = 60,
  }
  rows.AddPercent(args, "auraAlpha", 61, "Custom opacity", { name = "Opacity" })
  rows.AddPercent(args, "auraSaturation", 63, "Custom saturation", {
    name = "Saturation",
    desc = "0% is grayscale; 100% keeps full color.",
  })
  rows.AddGlow(args, "auraGlow", 65, {
    name = "Glow",
    colorName = "Glow color",
    defaultColor = { 1, 0.55, 0.1, 1 },
  })
  _PCM_AddIconRefreshGlowOptions(args, viewerKey, entry, 66.3, RefreshAuraPreview)
  args.customTexture = rows.Texture(67)
  args.resetIcon = rows.Reset(80)
end

local function _PCM_AddCooldownIconArgs(args, viewerKey, entry)
  local function Refresh()
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
  end
  local rows = _PCM_NewIconRows(viewerKey, entry, Refresh)
  local source = ICON_SETTING_SOURCES[viewerKey]

  local function HasNoCharges()
    return entry.hasCharges ~= true
  end

  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "cooldown", "Cooldown text", 10)
  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "charge", "Charge text", 30)
  _PCM_BuildIconTextSettingsArgs(args, viewerKey, entry, "keybind", "Keybind text", 50)

  local resourceKey, _, countDefinition = ns.ResourceSettings:GetCooldownCountResourceKey(entry)
  if resourceKey then
    args.chargeDisplay = CustomRows:Select("chargeDisplay", {
      name = countDefinition.countDisplayName,
      desc = countDefinition.countDisplayDescription,
      order = 29,
      values = { ICONS = "Icons only", BAR = "Bar only", BOTH = "Both", NONE = "Nothing" },
      sorting = { "ICONS", "BAR", "BOTH", "NONE" },
      read = function() return ns.ResourceSettings:GetResourceDisplayMode(resourceKey) end,
      write = function(_, value) ns.ResourceSettings:SetResourceDisplayMode(resourceKey, value) end,
    })
  end

  args.swipeHeader = {
    type = "header",
    name = "Swipes and timers",
    order = 70,
  }
  args.swipeSource = rows.Add("Select", "swipe", "source", {
    name = "Enable buff duration timer",
    desc = "Tracks how long the buff, totem or other effect remains active. Use " .. source .. " settings to follow its timer choice. Swipe and countdown controls apply to this timer.",
    order = 70.5,
    values = {
      [ICON_INHERIT] = "Use " .. source .. " settings",
      AUTOMATIC = "Enabled",
      COOLDOWN = "Disabled",
    },
    default = ICON_INHERIT,
    store = function(value) return value ~= ICON_INHERIT and value or nil end,
  })
  args.swipeShow = rows.Choice("swipe", "show", { name = "Cooldown swipe", order = 71 })
  args.durationSwipe = rows.Choice("swipe", "showDuration", {
    name = "Duration swipe",
    desc = "Draw the swipe for active auras, totems and similar effects when the duration timer is enabled.",
    order = 71.1,
  })
  args.durationText = rows.Choice("cooldown", "durationShow", { name = "Duration text", order = 71.2 })
  args.swipeEdge = rows.Choice("swipe", "drawEdge", {
    name = "All swipe edges",
    desc = "Overrides the " .. source .. " swipe edges for spell cooldowns, buff durations and the global cooldown. Recharge edge takes priority while charges recover.",
    order = 73,
  })
  args.swipeReverse = rows.Choice("swipe", "reverse", {
    name = "Swipe direction",
    desc = "The default is normal for cooldowns and reverse for durations. This override applies to both.",
    order = 74,
    values = { NORMAL = "Normal", REVERSE = "Reverse" },
    onKey = "REVERSE",
    offKey = "NORMAL",
  }, "Default direction")
  args.swipeColorOverride = rows.Override("swipe", "color", {
    name = "Override all swipe colors",
    desc = "Uses this icon color for spell cooldown, buff duration and global cooldown swipes instead of the " .. source .. " colors.",
    order = 75,
  }, function()
    local viewerSwipe = DB.GetViewerSwipeDB(viewerKey)
    return { UnpackColor(viewerSwipe.cooldownColor or viewerSwipe.swipeColor) }
  end)
  args.swipeColor = rows.Add("Color", "swipe", "color", {
    name = "Swipe color",
    order = 76,
    disabled = rows.IsOff("swipe", "color"),
    show = function(value) return value or DB.GetViewerSwipeDB(viewerKey).swipeColor end,
  })

  args.alphaHeader = {
    type = "header",
    name = "State opacity",
    order = 80,
  }
  rows.AddPercent(args, "readyAlpha", 81, "Custom ready opacity", { name = "Ready opacity" })
  rows.AddPercent(args, "cooldownAlpha", 83, "Custom cooldown opacity", {
    name = entry.hasCharges and "Recharging opacity" or "On cooldown opacity",
    desc = "Set this to 0% to hide the icon while it is cooling down or recharging.",
  })
  args.swipeGCD = rows.Choice("swipe", "showGCD", { name = "GCD swipe", order = 85 })
  args.rechargeEdge = rows.Choice("swipe", "rechargeEdge", {
    name = "Recharge edge",
    order = 86,
    hidden = HasNoCharges,
  }, "Use swipe setting")
  args.rechargeCountdown = rows.Choice("cooldown", "rechargeShow", {
    name = "Recharge countdown",
    order = 87,
    hidden = HasNoCharges,
  }, "Use cooldown text setting")

  args.stateHeader = {
    type = "header",
    name = "State appearance",
    order = 90,
  }
  rows.AddPercent(args, "readySaturation", 91,
    entry.hasCharges and "Custom maximum-charges saturation" or "Custom ready saturation", {
    name = entry.hasCharges and "Maximum charges saturation" or "Ready saturation",
    desc = "0% is grayscale; 100% keeps full color.",
  })
  rows.AddPercent(args, "cooldownSaturation", 93,
    entry.hasCharges and "Custom recharging saturation" or "Custom cooldown saturation", {
    name = entry.hasCharges and "Recharging saturation" or "On cooldown saturation",
    desc = "0% is grayscale; 100% keeps full color.",
  })
  rows.AddGlow(args, "readyGlow", 95, {
    name = entry.hasCharges and "Maximum charges glow" or "Ready glow",
    colorName = entry.hasCharges and "Maximum charges glow color" or "Ready glow color",
  })
  rows.AddGlow(args, "cooldownGlow", 97, {
    name = entry.hasCharges and "Recharging glow" or "Cooldown glow",
    colorName = entry.hasCharges and "Recharging glow color" or "Cooldown glow color",
  })

  local function RefreshActiveAuraGlow()
    IconSettings:SetPreviewState(viewerKey, "AURA", 3)
    Refresh()
    ns.PCMPreview.Refresh()
  end

  if entry.hasAura == true and entry.hideAura ~= true then
    _PCM_NewIconRows(viewerKey, entry, RefreshActiveAuraGlow).AddGlow(args, "auraGlow", 98.1, {
      name = "Glow",
      desc = "Show a glow while the spell's aura is active, including buffs with no duration. Requires the duration timer to be enabled.",
      colorName = "Glow color",
    })
  end
  _PCM_AddIconRefreshGlowOptions(args, viewerKey, entry, 98.4, RefreshActiveAuraGlow)
  args.customTexture = rows.Texture(99)
  args.resetIcon = rows.Reset(110)
end

local function _PCM_BuildIconOverrideArgs(viewerKey, entry)
  local args = {}
  if not entry then
    return args
  end

  args.identity = {
    type = "description",
    name = "|T" .. tostring(entry.texture or 134400) .. ":20:20:0:0|t " .. entry.name,
    order = 2,
  }
  args.previewState = _PCM_BuildPreviewStateOption(viewerKey, entry)

  if entry.settingsFamily == "buff" then
    _PCM_AddBuffIconArgs(args, viewerKey, entry)
  else
    _PCM_AddCooldownIconArgs(args, viewerKey, entry)
  end
  return args
end

_PCM_BuildIconTextSettingsArgs = P:Def('_PCM_BuildIconTextSettingsArgs', _PCM_BuildIconTextSettingsArgs)
_PCM_BuildIconOverrideArgs = P:Def('_PCM_BuildIconOverrideArgs', _PCM_BuildIconOverrideArgs)

Config.BuildIconOverrideArgs = _PCM_BuildIconOverrideArgs
