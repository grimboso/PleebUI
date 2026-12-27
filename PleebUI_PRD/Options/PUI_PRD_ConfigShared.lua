local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local OptionsUtil = ns.OptionsUtil
local Theme = ns.Theme
local FrameUtil = ns.FrameUtil
local Glow = ns.Glow
local math_floor = math.floor
local tonumber = tonumber
local tostring = tostring
local type = type
local ipairs = ipairs
local pairs = pairs
local Clamp = ns.Util.Clamp
local CopyValue = ns.Util.CopyValue
local InlineGroup = OptionsUtil.InlineGroup
local PRD = ns.Modules.PRD
local Config = ns.PRDConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
local PRD_UseGlobalFont = Config.UseGlobalFont
local PRD_NormalizeBarColorConfig = Config.NormalizeBarColorConfig

local PRD_SETTINGS_SECTIONS = {
  { key = "general", name = "General", order = 10,
    groups = { "feature", "layoutGroup", "layout", "bar", "border", "ticksGroup", "outerBorderGroup", "appearanceCopyGroup" } },
  { key = "text", name = "Text", order = 20,
    groups = { "textGroup", "textAppearance" } },
}
local PRD_SETTINGS_SECTION_BY_GROUP = {}
for _, section in ipairs(PRD_SETTINGS_SECTIONS) do
  for _, key in ipairs(section.groups) do
    PRD_SETTINGS_SECTION_BY_GROUP[key] = section.key
  end
end

local RESOURCE_COLOR_VALUES = {
  DEFAULT = "Resource color (Default)",
  CLASS = "Class color",
  CUSTOM = "Custom color",
  TEXTURE = "Texture color",
}

local STACK_THRESHOLD_COLOR_VALUES = {
  CLASS = "Class color",
  CUSTOM = "Custom color",
}

-- An option's refresh holds the resource display refresh flags, or a function for any other refresh.
local function PRD_NewBuilder(settings, defaultRefresh)
  return OptionsUtil.NewBuilder({
    Get = function() return settings end,
    Changed = function(refresh)
      refresh = refresh or defaultRefresh
      if type(refresh) == "function" then
        refresh()
      else
        Addon:ApplyOptionsChange("PRD", refresh)
      end
    end,
  })
end

local function PRD_Reason(text)
  return { puiDisabledReason = text }
end

-- A group that keeps the names and order given here. width is the share of a row each option takes.
local function PRD_BuildFixedGroup(name, order, args, width)
  local group = InlineGroup(name, order, args)
  group.arg = { puiExplicit = true }
  for _, option in pairs(args) do
    if width and option.type ~= "description" then
      option.width, option.relWidth = "relative", width
    end
  end
  return group
end

local function PRD_BuildFontValues()
  return OptionsUtil.BuildFontValues(false)
end

local function PRD_BuildOutlineValues()
  return OptionsUtil.BuildOutlineValues(true, "Use global outline", Theme.STANDARD_OUTLINE_KEY)
end

local function PRD_BuildFontArgs(options, barLabel)
  return {
    useGlobalFont = options:Toggle("useGlobalFont", { read = PRD_UseGlobalFont }),
    font = options:Select("font", {
      dialogControl = "LSM30_Font",
      values = PRD_BuildFontValues,
      arg = PRD_Reason("Turn off Use global font to choose a font for this " .. barLabel .. "."),
      disabled = PRD_UseGlobalFont,
      read = function(text) return OptionsUtil.ResolveFontKey(text.font, text.useGlobalFont) end,
      write = function(text, value)
        text.font = value
        text.useGlobalFont = false
      end,
    }),
    fontSize = options:Range("size", { min = 8, max = 32, default = 14 }),
    fontFlags = options:Select("flags", {
      name = "Outline", order = 60, values = PRD_BuildOutlineValues,
      read = function(text) return OptionsUtil.GetStoredOutlineValue(text.flags) end,
      write = function(text, value) text.flags = OptionsUtil.SetStoredOutlineValue(value) end,
    }),
  }
end

local TEXT_VISIBILITY_VALUES = {
  ALWAYS = "Always",
  MOUSEOVER = "On mouseover",
  HIDE = "Hide",
}

-- fontText holds the font settings, which can be another table than the text settings.
local function PRD_AddNativeTextGroups(args, role, text, fontText, flags)
  local options = PRD_NewBuilder(text, flags)

  local function Visibility(key, name, order, example)
    return options:Select(key, {
      name = name, desc = "Example: " .. example .. ". Choose when this text is visible.",
      order = order, values = TEXT_VISIBILITY_VALUES,
    })
  end

  args.textGroup = PRD_BuildFixedGroup("Text", 40, {
    percentVisibility = Visibility("leftVisibility", "Percent visibility", 10, "60%"),
    valueVisibility = Visibility("rightVisibility", "Value visibility", 20, role == "health" and "785k" or "60"),
    centerText = options:Toggle("centerText", {
      name = "Center text",
      desc = "Centers a single visible value. When both are visible, places percent and value together around the center.",
      order = 30,
    }),
  }, 0.333)

  local fontArgs = PRD_BuildFontArgs(PRD_NewBuilder(fontText, flags), "bar")
  for _, option in pairs(fontArgs) do option.width, option.relWidth = "relative", 0.5 end
  args.textAppearance = ns.OptionsSchema.BuildTextGroup("Text appearance", 50, fontArgs)
end

-- bar: key, config, and
--   IsDetached(), SetDetached(value), detachedDesc, detachFlags: how the bar leaves the shared stack
--   heightFlags, widthFlags, snapKey: refreshes for the size
local function PRD_BuildLayoutGroup(state, bar)
  local config, key = bar.config, bar.key
  local options = PRD_NewBuilder(config)

  local function GetWidthOwner()
    return bar.IsDetached() and config.width and config or state.size
  end

  local function Spacing(order, direction, position)
    local function GetNeighbor()
      return PRD:GetStackNeighbor(key, direction)
    end

    return {
      type = "range", order = order,
      min = 0, max = 20, step = 1, width = "relative", relWidth = 0.5,
      name = function()
        local _, name = GetNeighbor()
        return name and ("Spacing to " .. name) or ("Spacing " .. position)
      end,
      disabled = function() return bar.IsDetached() or GetNeighbor() == nil end,
      arg = PRD_Reason(function()
        return bar.IsDetached() and "Available while attached." or ("No attached bar " .. position .. ".")
      end),
      get = function()
        local neighbor = GetNeighbor()
        return neighbor and PRD:GetStackGap(key, neighbor) or 0
      end,
      set = function(_, value)
        local neighbor = GetNeighbor()
        if neighbor then PRD:SetStackGap(key, neighbor, value) end
      end,
    }
  end

  local group = PRD_BuildFixedGroup("Size and placement", 10, {
    height = options:Range("height", { name = "Height", order = 10, min = 6, max = 40, default = 15, refresh = bar.heightFlags }),
    width = options:Range("width", {
      name = function() return bar.IsDetached() and "Detached width" or "Width" end,
      desc = "Sets the shared stack width while attached, or this bar's width while detached.",
      order = 20, min = 120, max = 600,
      read = function() return GetWidthOwner().width end,
      write = function(_, value) (bar.IsDetached() and config or state.size).width = value end,
      refresh = function()
        if bar.IsDetached() then
          Addon:ApplyOptionsChange("PRD", bar.widthFlags)
          FrameUtil.RefreshSmartSnapState(bar.snapKey)
        else
          Addon:ApplyOptionsChange("PRD", { layout = true, mover = true })
          FrameUtil.RefreshSmartSnapState("PRD")
        end
      end,
    }),
    detached = options:Toggle("detached", {
      name = "Detach", desc = bar.detachedDesc, order = 30, read = bar.IsDetached, refresh = bar.detachFlags,
      write = function(_, value) bar.SetDetached(value) end,
    }),
  }, 0.333)
  group.args.spacingAbove = Spacing(40, -1, "above")
  group.args.spacingBelow = Spacing(50, 1, "below")
  return group
end

-- flags and borderFlags are the refreshes for the look and the border thickness.
-- color: values, Get(config), Set(config, mode) and flags.
local function PRD_AddBarStyleGroups(args, config, flags, borderFlags, color)
  local options = PRD_NewBuilder(config, flags)
  local style = PRD_NewBuilder(config.style, flags)

  args.bar = PRD_BuildFixedGroup("Bar", 20, {
    texture = options:Texture("texture", { dialogControl = "LSM30_Statusbar", name = "Texture", order = 10 }),
    colorMode = options:Select("colorMode", {
      name = "Color mode", order = 20, values = color.values, refresh = color.flags, read = color.Get, write = color.Set,
    }),
    customColor = options:Color("customColor", {
      name = "Custom color", order = 30, refresh = color.flags,
      arg = PRD_Reason("Choose Custom color in Color mode first."),
      disabled = function() return color.Get(config) ~= "CUSTOM" end,
      write = function(_, value)
        config.customColor = value
        color.Set(config, "CUSTOM")
      end,
    }),
    bgColor = style:Color("bgColor", { name = "Background color", order = 40 }),
  }, 0.25)
  args.border = PRD_BuildFixedGroup("Individual border", 30, {
    borderSize = style:Range("borderSize", { name = "Thickness", order = 10, min = 0, max = 12, default = 1, refresh = borderFlags }),
    borderColor = style:Color("borderColor", { name = "Color", order = 20 }),
  }, 0.5)
end

local function PRD_AddNativeStyleGroups(args, config, role, flags)
  PRD_AddBarStyleGroups(args, config, flags, { [role] = true, layout = true }, {
    values = {
      DEFAULT = role == "health" and "Health color" or "Power color",
      CLASS = "Class color",
      CUSTOM = "Custom color",
      TEXTURE = "Texture color",
    },
    flags = flags,
    Get = function(cfg) return cfg.colorMode end,
    Set = function(cfg, mode)
      cfg.colorMode = mode
      PRD_NormalizeBarColorConfig(cfg, role)
    end,
  })

  local bar = args.bar.args
  bar.squareTexture = PRD_NewBuilder(config, flags):Toggle("squareTexture", {
    name = "Square texture", order = 50, default = true, width = "relative",
  })
  for _, key in ipairs({ "texture", "colorMode", "customColor" }) do bar[key].relWidth = 0.333 end
  bar.bgColor.relWidth, bar.squareTexture.relWidth = 0.5, 0.5
end

local function PRD_BuildAppearanceCopyGroup(state, sourceKey)
  local targetKey = "ALL"
  local labels = { health = "Health", primary = "Primary power" }
  local targets = {
    health = { config = state.healthCfg, font = state.healthCfg.text },
    primary = { config = state.primaryCfg, font = state.primaryResourceCfg.text },
  }
  for _, resource in ipairs(ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)) do
    local config = ns.PRDSecondary:GetResourceSettings(state.db, resource.key)
    targets[resource.key] = { config = config, font = config.text }
    labels[resource.key] = resource.name
  end
  if ns.PRDSecondary.PlayerClassHasAlternatePower and ns.PRDSecondary.GetPlayerSpecialization() then
    local config = ns.PRDSecondary:GetResourceSettings(state.db, "ALTERNATE_MANA")
    targets.ALTERNATE_MANA = { config = config, font = config.text }
    labels.ALTERNATE_MANA = "Alternate Mana"
  end
  local targetLabels = { ALL = "All other Resource Display bars" }
  for key, label in pairs(labels) do targetLabels[key] = label end
  return PRD_BuildFixedGroup("Copy appearance", 100, {
    description = {
      type = "description",
      name = "Copy height, texture, border, background, and font. Each bar keeps its colors, text format, position, and behavior.",
      order = 0,
    },
    source = {
      type = "select", name = "Copy from", order = 1, values = labels,
      get = function() return sourceKey end,
      set = function(_, value) sourceKey = value end,
    },
    target = {
      type = "select", name = "Copy to", order = 2, values = targetLabels,
      get = function() return targetKey end,
      set = function(_, value) targetKey = value end,
    },
    copy = {
      type = "execute", name = "Copy appearance", order = 3,
      arg = PRD_Reason("Choose a different destination bar."),
      disabled = function() return sourceKey == targetKey end,
      func = function()
        local source = targets[sourceKey]
        for key, target in pairs(targets) do
          if key ~= sourceKey and (targetKey == "ALL" or key == targetKey) then
            local config = target.config
            config.height = source.config.height
            config.texture = source.config.texture
            if (key == "health" or key == "primary") and source.config.squareTexture ~= nil then
              config.squareTexture = source.config.squareTexture
            end
            local copiedStyle = CopyValue(source.config.style)
            wipe(config.style)
            for field, value in pairs(copiedStyle) do
              config.style[field] = value
            end
            for _, field in ipairs({ "font", "size", "flags", "useGlobalFont" }) do
              target.font[field] = source.font[field]
            end
          end
        end
        Addon:ApplyOptionsChange("PRD", {
          health = true, primary = true, healthText = true, primaryText = true,
          secondaryAppearance = true, secondaryText = true, layout = true,
        })
      end,
    },
  }, 0.333)
end

local function PRD_BuildCommonBarArgs(state, sourceKey)
  local outerBorder = PRD_NewBuilder(state.outerBorder, { outerBorder = true })
  local function IsOff(border)
    return border.enabled ~= true
  end

  return {
    outerBorderGroup = PRD_BuildFixedGroup("Shared outer border", 60, {
      enabled = outerBorder:Toggle("enabled", {
        name = "Show outer border", order = 1,
        desc = "Draws one box around all visible bars attached to the main Resource Display stack.",
      }),
      size = outerBorder:Range("size", {
        name = "Outer border size", order = 2, min = 0, max = 12, default = 1,
        arg = PRD_Reason("Enable Show outer border first."), disabled = IsOff,
      }),
      color = outerBorder:Color("color", {
        name = "Outer border color", order = 3,
        arg = PRD_Reason("Enable Show outer border first."), disabled = IsOff,
      }),
    }, 0.333),
    appearanceCopyGroup = PRD_BuildAppearanceCopyGroup(state, sourceKey),
  }
end

local function PRD_ArrangeSettingsSections(args)
  for _, section in ipairs(PRD_SETTINGS_SECTIONS) do
    local groups = {}
    for _, key in ipairs(section.groups) do
      local group = args[key]
      if group then
        group.inline = true
        groups[key], args[key] = group, nil
      end
    end
    if next(groups) then
      args[section.key] = {
        type = "group", name = section.name, order = section.order, args = groups,
      }
    end
  end
  for _, group in pairs(args) do
    if group.type == "group" then
      group.inline = false
    end
  end
  return args
end

-- config holds the buffGlow settings, and flags name the refresh they need.
local function PRD_AddBuffPickerOptions(args, config, flags)
  local options = PRD_NewBuilder(config, flags)

  args.buffGlowEnabled = options:Toggle("buffGlowEnabled", { name = "Glow while a buff is active", order = 9 })
  args.buffGlowSpellID = options:Input("buffGlowSpellID", {
    name = "Buff spell ID",
    desc = "Enter the spell ID of a player buff. The selected spell is shown below; switching the glow off keeps your selection.",
    order = 10,
    arg = PRD_Reason("Enable Glow while a buff is active first."),
    disabled = function() return config.buffGlowEnabled ~= true end,
    validate = function(_, value)
      local spellID = tonumber(value)
      if not spellID or spellID <= 0 or spellID ~= math_floor(spellID) then
        return "Enter a whole spell ID greater than 0."
      end
      if not C_Spell.GetSpellName(spellID) then
        return "Spell not found. Check the spell ID."
      end
      return true
    end,
    read = function() return config.buffGlowSpellID or 0 end,
    write = function(_, value) config.buffGlowSpellID = math_floor(Clamp(value, 0, 99999999)) end,
  })
  args.buffGlowSpell = {
    type = "description", order = 10.5,
    name = function()
      local spellID = config.buffGlowSpellID or 0
      if spellID <= 0 then return "Enter a player buff spell ID." end
      local name = C_Spell.GetSpellName(spellID)
      if not name then return "Unknown spell ID: " .. tostring(spellID) end
      local icon = C_Spell.GetSpellTexture(spellID)
      return (icon and ("|T" .. icon .. ":20:20|t ") or "") .. name .. " (" .. tostring(spellID) .. ")"
    end,
  }
end

local function PRD_BuildNativeCueGroup(config)
  local flags = { buffGlow = true }
  local group = InlineGroup("Cues", 60, {})
  PRD_AddBuffPickerOptions(group.args, config, flags)
  Glow.AddOptions(group.args, "buffGlow", 11, {
    name = "Buff glow style",
    colorName = "Buff glow color",
    defaultStyle = "PROC",
    defaultColor = Glow.PROC_COLOR,
    Get = function(key) return config[key] end,
    Set = function(key, value) config[key] = value end,
    Refresh = function() Addon:ApplyOptionsChange("PRD", flags) end,
    IsHidden = function()
      return config.buffGlowEnabled ~= true or (config.buffGlowSpellID or 0) <= 0
    end,
  })
  return group
end

-- Also covers options that have their own disabled state, because those do not follow the group.
local function PRD_DisableWhile(option, condition)
  local disabled = option.disabled
  if type(disabled) == "function" then
    option.disabled = function() return condition() or disabled() end
  else
    option.disabled = disabled or condition
  end
  for _, child in pairs(option.args or {}) do
    if child.disabled ~= nil or child.type == "group" then
      PRD_DisableWhile(child, condition)
    end
  end
end

Config.SETTINGS_SECTION_BY_GROUP = PRD_SETTINGS_SECTION_BY_GROUP
Config.RESOURCE_COLOR_VALUES = RESOURCE_COLOR_VALUES
Config.STACK_THRESHOLD_COLOR_VALUES = STACK_THRESHOLD_COLOR_VALUES
Config.NewBuilder = PRD_NewBuilder
Config.Reason = PRD_Reason
Config.BuildFixedGroup = PRD_BuildFixedGroup
Config.BuildFontArgs = PRD_BuildFontArgs
Config.AddNativeTextGroups = PRD_AddNativeTextGroups
Config.BuildLayoutGroup = PRD_BuildLayoutGroup
Config.AddBarStyleGroups = PRD_AddBarStyleGroups
Config.AddNativeStyleGroups = PRD_AddNativeStyleGroups
Config.BuildCommonBarArgs = PRD_BuildCommonBarArgs
Config.ArrangeSettingsSections = PRD_ArrangeSettingsSections
Config.AddBuffPickerOptions = PRD_AddBuffPickerOptions
Config.BuildNativeCueGroup = PRD_BuildNativeCueGroup
Config.DisableWhile = PRD_DisableWhile
