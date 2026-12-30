local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local OptionsUtil = ns.OptionsUtil
local Glow = ns.Glow
local Config = ns.PCMConfig
local _PCM_AddRefreshGlowOptions = Config.AddRefreshGlowOptions
local _PCM_GetCustomBarSpellList = Config.GetCustomBarSpellList
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES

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

  -- These icons are only visible without the buff, so they have no timer, count or active state.
  local function ShowsMissing(icon)
    return auraKind and icon.visibility == "INACTIVE"
  end

  local function IsActiveHidden(icon)
    return ShowsMissing(icon) or not auraKind and icon.activeAuraEnabled ~= true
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
    showSwipe = options:Toggle("showSwipe", { name = "Show timer swipe", order = 20, hidden = ShowsMissing }),
    showDuration = options:Toggle("showDuration", { name = "Show countdown", order = 21, hidden = ShowsMissing }),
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
    font = options:Font("font", { name = "Font", order = 60, hidden = ShowsMissing }),
    outline = options:Select("outline", {
      name = "Font outline",
      order = 61,
      hidden = ShowsMissing,
      values = function() return OptionsUtil.BuildOutlineValues(false) end,
    }),
  }
  local function AddTextOptions(prefix, sizeKey, label, textOrder)
    fontArgs[sizeKey] = options:Range(sizeKey, { name = label .. " font size", order = textOrder, min = 8, max = 28, hidden = ShowsMissing })
    fontArgs[prefix .. "Scale"] = options:Range(prefix .. "Scale", { name = label .. " scale", order = textOrder + 1, min = 50, max = 200, hidden = ShowsMissing })
    fontArgs[prefix .. "Anchor"] = options:Select(prefix .. "Anchor", { name = label .. " anchor", order = textOrder + 2, values = TEXT_ANCHOR_VALUES, hidden = ShowsMissing })
    fontArgs[prefix .. "X"] = options:Range(prefix .. "X", { name = label .. " X", order = textOrder + 3, min = -50, max = 50, hidden = ShowsMissing })
    fontArgs[prefix .. "Y"] = options:Range(prefix .. "Y", { name = label .. " Y", order = textOrder + 4, min = -50, max = 50, hidden = ShowsMissing })
    fontArgs[prefix .. "Color"] = options:Color(prefix .. "Color", { name = label .. " color", order = textOrder + 5, hidden = ShowsMissing })
  end
  AddTextOptions("durationText", "fontSize", "Countdown", 40)

  local countArgs = {}
  if countKind then
    AddTextOptions("countText", "countFontSize", "Count", 50)
    countArgs.showCount = options:Toggle("showCount", {
      name = chargeKind and "Show charge count" or "Show stack count",
      order = 22,
      hidden = ShowsMissing,
    })
  end

  local cooldownGroup
  if auraKind then
    if countKind then
      activeArgs.showCount = countArgs.showCount
      activeArgs.showStackStrip = options:Toggle("showStackStrip", { name = "Show stack strip", order = 24, hidden = ShowsMissing })
    end
    _PCM_AddStateGlowOptions(readyArgs, options, "readyGlow", 28, {
      name = "Missing glow",
      hidden = function(icon) return not ShowsMissing(icon) end,
      hideColorWhenOff = true,
    })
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
        values = auraKind and { ALWAYS = "Always", ACTIVE = "While aura is active", INACTIVE = "While aura is missing" }
          or chargeKind and { ALWAYS = "Always", ACTIVE = "While recharging", INACTIVE = "At full charges" }
          or { ALWAYS = "Always", ACTIVE = "While cooling down", INACTIVE = "While ready" },
        write = function(icon, value)
          icon.visibility = value
          -- The inactive look is faded and gray by default, which is easy to miss for a reminder.
          if ShowsMissing(icon) then
            icon.readyAlpha = 100
            icon.desaturateReady = false
          end
        end,
      }),
      combatOnly = options:Toggle("combatOnly", { name = "Only show in combat", order = 12 }),
      outOfCombatAlpha = options:Range("outOfCombatAlpha", {
        name = "Out-of-combat opacity",
        order = 13,
        min = 0,
        max = 100,
        hidden = function(icon) return icon.combatOnly ~= true end,
      }),
      showTooltip = options:Toggle("showTooltip", { name = "Show tooltip", order = 25, hidden = ShowsMissing }),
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

Config.AddStateGlowOptions = _PCM_AddStateGlowOptions
Config.AddActiveBuffOptions = _PCM_AddActiveBuffOptions
Config.BuildCustomIconGroup = _PCM_BuildCustomIconGroup
