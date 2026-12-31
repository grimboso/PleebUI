local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local OptionsUtil = ns.OptionsUtil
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
local PRD_BuildFixedGroup = OptionsUtil.FixedGroup
local PRD = ns.Modules.PRD
local Config = ns.PRDConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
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

local FONT_KEYS = { font = "font", global = "useGlobalFont", outline = "flags" }

local function PRD_BuildFontArgs(options, barLabel)
  local rows = options:FontRows(FONT_KEYS, {})
  rows.font.arg = PRD_Reason("Turn off Use global font to choose a font for this " .. barLabel .. ".")
  rows.outline.order = 60
  return {
    useGlobalFont = rows.useGlobalFont,
    font = rows.font,
    fontSize = options:FontSize("size", {}),
    fontFlags = rows.outline,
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

    return OptionsUtil.CustomRows:Range("spacing", {
      order = order,
      min = 0, max = 20, width = "relative", relWidth = 0.5,
      name = function()
        local _, name = GetNeighbor()
        return name and ("Spacing to " .. name) or ("Spacing " .. position)
      end,
      disabled = function() return bar.IsDetached() or GetNeighbor() == nil end,
      arg = PRD_Reason(function()
        return bar.IsDetached() and "Available while attached." or ("No attached bar " .. position .. ".")
      end),
      read = function()
        local neighbor = GetNeighbor()
        return neighbor and PRD:GetStackGap(key, neighbor) or 0
      end,
      write = function(_, value)
        local neighbor = GetNeighbor()
        if neighbor then PRD:SetStackGap(key, neighbor, value) end
      end,
    })
  end

  local group = PRD_BuildFixedGroup("Size and placement", 10, {
    height = options:Range("height", { field = PRD.FIELDS.height, order = 10, refresh = bar.heightFlags }),
    width = options:Range("width", {
      name = function() return bar.IsDetached() and "Detached width" or "Width" end,
      desc = "Sets the shared stack width while attached, or this bar's width while detached.",
      field = PRD.FIELDS.width, order = 20,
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
    borderSize = style:BorderSize("borderSize", { order = 10, refresh = borderFlags }),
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
    name = "Square texture", order = 50, width = "relative",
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
    source = OptionsUtil.CustomRows:Select("source", {
      name = "Copy from", order = 1, values = labels,
      read = function() return sourceKey end,
      write = function(_, value) sourceKey = value end,
    }),
    target = OptionsUtil.CustomRows:Select("target", {
      name = "Copy to", order = 2, values = targetLabels,
      read = function() return targetKey end,
      write = function(_, value) targetKey = value end,
    }),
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
            for _, field in ipairs({ "font", "size", "flags", "flagsUseGlobal", "useGlobalFont" }) do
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
      size = outerBorder:BorderSize("size", {
        name = "Outer border thickness", order = 2,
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
Config.AddNativeTextGroups = PRD_AddNativeTextGroups
Config.BuildLayoutGroup = PRD_BuildLayoutGroup
Config.AddBarStyleGroups = PRD_AddBarStyleGroups
Config.AddNativeStyleGroups = PRD_AddNativeStyleGroups
Config.BuildCommonBarArgs = PRD_BuildCommonBarArgs
Config.ArrangeSettingsSections = PRD_ArrangeSettingsSections
Config.AddBuffPickerOptions = PRD_AddBuffPickerOptions
Config.BuildNativeCueGroup = PRD_BuildNativeCueGroup
Config.DisableWhile = PRD_DisableWhile

local PRD_NormalizePrimaryResourceSettings = Config.NormalizePrimaryResourceSettings
local GetPRDState = Config.GetPRDState

local function PRD_BuildHealthArgs()
  local s = GetPRDState()
  local db, cfg = s.db, s.healthCfg
  local flags = { health = true }

  local args = {
    feature = PRD_BuildFixedGroup("Feature", 0, {
      display = PRD_NewBuilder(db):Select("hideHealth", {
        name = "Health display", order = 5, width = "full",
        values = { DISABLED = "Disabled", PRD = "Resource Display health bar", PLAYER = "Player health bar" },
        sorting = { "DISABLED", "PRD", "PLAYER" },
        arg = PRD_Reason("Available outside combat."),
        disabled = InCombatLockdown,
        read = function()
          if db.hideHealth == true then return "DISABLED" end
          return db.usePlayerHealth == true and "PLAYER" or "PRD"
        end,
        write = function(_, value)
          db.hideHealth = value == "DISABLED"
          local usePlayerHealth = value == "PLAYER"
          if (db.usePlayerHealth == true) ~= usePlayerHealth then
            PRD:SetUsePlayerHealth(usePlayerHealth)
          end
        end,
        refresh = { layout = true },
      }),
      playerSettingsDescription = {
        type = "description", order = 10,
        name = "Player health bar appearance, including height, texture, border, and text, is configured under Unit Frames > Player.",
      },
      playerSettings = {
        type = "execute", name = "Open Player settings", order = 15,
        func = function() Addon:OpenOptions({ "unitframes", "player" }, false, true) end,
      },
    }),
    layoutGroup = PRD_BuildLayoutGroup(s, {
      key = "health",
      config = cfg,
      IsDetached = function() return db.usePlayerHealth ~= true and db.detachHealth == true end,
      SetDetached = function(value) db.detachHealth = value end,
      detachedDesc = "Gives this bar its own mover and width.",
      detachFlags = { layout = true, mover = true },
      heightFlags = { health = true, layout = true },
      widthFlags = { layout = true },
      snapKey = "PRD_HEALTH",
    }),
    cueGroup = PRD_BuildNativeCueGroup(cfg),
  }
  PRD_AddNativeStyleGroups(args, cfg, "health", flags)
  PRD_AddNativeTextGroups(args, "health", s.healthTextCfg, cfg.text, { healthText = true })
  for key, group in pairs(PRD_BuildCommonBarArgs(s, "health")) do args[key] = group end

  local function IsAppearanceDisabled()
    return db.hideHealth == true or db.usePlayerHealth == true
  end
  for _, key in ipairs({ "bar", "border", "textGroup", "textAppearance", "appearanceCopyGroup", "cueGroup" }) do
    PRD_DisableWhile(args[key], IsAppearanceDisabled)
  end
  args.layoutGroup.args.height.disabled = IsAppearanceDisabled
  args.layoutGroup.args.detached.disabled = IsAppearanceDisabled
  args.layoutGroup.args.width.disabled = function() return db.hideHealth == true end

  local sections = PRD_ArrangeSettingsSections(args)
  sections.general.args.addon = Addon:GetChildAddonControl("PleebUI_PRD")
  return sections
end

local DRUID_FORM_COLOR_VALUES = {
  INHERIT = "Use Primary setting",
  DEFAULT = "Primary resource (Default)",
  CLASS = "Class color",
  CUSTOM = "Custom color",
  TEXTURE = "Texture color",
}

local DRUID_FORM_OPTIONS = {
  { key = "CASTER", name = "Caster" },
  { key = "MOONKIN", name = "Moonkin" },
  { key = "CAT", name = "Cat" },
  { key = "BEAR", name = "Bear" },
}

local function PRD_AddDruidFormGroups(args, state)
  local flags = { primary = true }

  for index, form in ipairs(DRUID_FORM_OPTIONS) do
    local config = PRD:NormalizeDruidFormPrimary(state.db.class.DRUID.forms[form.key].primary)
    local options = PRD_NewBuilder(config, flags)

    args["form" .. form.key] = PRD_BuildFixedGroup(form.name .. " color override", 71 + index, {
      description = {
        type = "description",
        name = "Overrides only this form's color. All other settings remain shared with Primary.",
        order = 1,
      },
      colorMode = options:Select("colorMode", {
        name = "Status bar color", order = 2, values = DRUID_FORM_COLOR_VALUES, default = "INHERIT",
        write = function(_, value) config.colorMode = value ~= "INHERIT" and value or nil end,
      }),
      customColor = options:Color("customColor", {
        name = "Custom color", order = 3,
        arg = PRD_Reason("Choose Custom color in Color mode first."),
        disabled = function() return config.colorMode ~= "CUSTOM" end,
        write = function(_, value)
          config.customColor = value
          config.colorMode = "CUSTOM"
        end,
      }),
      reset = {
        type = "execute",
        name = "Reset form color to Primary",
        confirm = true,
        confirmText = "Clear this form's color override and use Primary's color settings?",
        order = 10,
        func = function()
          config.colorMode = nil
          config.customColor = nil
          Addon:ApplyOptionsChange("PRD", flags)
        end,
      },
    })
  end
end

-- Spells from the spell book that use the power on the bar. 0 stands for a fixed value.
local function PRD_BuildTickSpellValues(entries)
  local values, sorting = { [0] = "None" }, {}
  local _, powerType = PRD:GetPrimaryResourceKey()

  local function AddSpell(spellID)
    local name = not values[spellID] and C_Spell.GetSpellName(spellID)
    if name then
      values[spellID] = name
      sorting[#sorting + 1] = spellID
    end
  end

  local bank = Enum.SpellBookSpellBank.Player
  for lineIndex = 1, C_SpellBook.GetNumSpellBookSkillLines() do
    local line = C_SpellBook.GetSpellBookSkillLineInfo(lineIndex)
    if line and not line.offSpecID and not line.shouldHide then
      for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
        if item and item.itemType == Enum.SpellBookItemType.Spell and item.spellID
          and not item.isPassive and not item.isOffSpec
          and not (ns.Client.IsForever and C_SpellBook.IsSpellBookItemLowRank(slot, bank))
        then
          for _, cost in ipairs(C_Spell.GetSpellPowerCost(item.spellID) or {}) do
            if cost.type == powerType then
              AddSpell(C_Spell.GetBaseSpell(item.spellID))
            end
          end
        end
      end
    end
  end
  for _, entry in ipairs(entries) do
    if entry.spellID then
      AddSpell(entry.spellID)
    end
  end

  table.sort(sorting, function(left, right)
    if values[left] == values[right] then
      return left < right
    end
    return values[left] < values[right]
  end)
  table.insert(sorting, 1, 0)
  return values, sorting
end

local function PRD_BuildPrimaryTicksGroup(tickConfig)
  local entries = tickConfig.entries
  local flags = { primaryTicks = true }
  local options = PRD_NewBuilder(tickConfig, flags)

  local function RefreshTickList()
    Addon:ApplyOptionsChange("PRD", flags)
    Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "primary" })
  end

  local function IsOff()
    return tickConfig.enabled ~= true
  end

  local function GetMaximum()
    return PRD:GetPrimaryTickMaximum(tickConfig)
  end

  local args = {
    enabled = options:Toggle("enabled", {
      name = "Enable ticks",
      desc = "Applies only to the current resource. Saved tick markers are kept when disabled.",
      order = 1,
      refresh = RefreshTickList,
      write = function(_, value)
        local primary = PRD.db.profile.primary
        if value and primary.unassignedTicks and #entries == 0 then
          for key, savedValue in pairs(primary.unassignedTicks) do
            tickConfig[key] = CopyValue(savedValue)
          end
          PRD_NormalizePrimaryResourceSettings({ ticks = tickConfig })
          entries = tickConfig.entries
          primary.unassignedTicks = nil
        end
        tickConfig.enabled = value
      end,
    }),
    automaticMax = options:Toggle("automaticMax", {
      name = "Use detected maximum",
      desc = "Uses your current resource maximum. Updates when the resource maximum is available outside combat.",
      order = 2, hidden = IsOff,
      write = function(_, value)
        tickConfig.automaticMax = value
        if value then
          PRD:RefreshPrimaryResourceMaximum()
        end
      end,
    }),
    detectedMax = {
      type = "description",
      name = function()
        local maximum = PRD:GetPrimaryResourceMaximum()
        if maximum then
          return "Detected maximum: " .. tostring(maximum)
        end
        return "Waiting for the resource maximum to become available outside combat."
      end,
      order = 3,
      hidden = function() return IsOff() or tickConfig.automaticMax == false end,
    },
    maxValue = options:Input("maxValue", {
      name = "Manual maximum", desc = "Sets the scale used for tick positions.", order = 4,
      hidden = function() return IsOff() or tickConfig.automaticMax ~= false end,
      validate = function(_, value)
        local maximum = tonumber(value)
        if maximum and maximum > 0 then
          return true
        end
        return "Enter a number greater than 0."
      end,
      write = function(_, value) tickConfig.maxValue = tonumber(value) or 0 end,
    }),
    add = {
      type = "execute",
      name = "Add tick",
      order = 5,
      hidden = IsOff,
      arg = PRD_Reason("Set a manual maximum or wait for the detected maximum outside combat."),
      disabled = function() return GetMaximum() == nil end,
      func = function()
        entries[#entries + 1] = {
          value = 0,
          width = 2,
          height = 0,
          color = { 1, 1, 1, 1 },
        }
        RefreshTickList()
      end,
    },
  }

  local spellValues, spellSorting
  if #entries > 0 and not IsOff() then
    spellValues, spellSorting = PRD_BuildTickSpellValues(entries)
  end

  for index, tick in ipairs(entries) do
    local tickOptions = PRD_NewBuilder(tick, flags)

    args["tick" .. index] = InlineGroup("Tick " .. index, 10 + index, {
      spell = tickOptions:Select("spellID", {
        name = "Follow spell cost",
        desc = "Keeps the tick at the current cost of a spell. The tick is hidden while you do not know the spell.",
        order = 0.5, default = 0, values = spellValues or {}, sorting = spellSorting,
        write = function(_, value) tick.spellID = value ~= 0 and value or nil end,
      }),
      value = tickOptions:Input("value", {
        name = "Value", order = 1,
        arg = PRD_Reason("Set Follow spell cost to None to enter a value."),
        disabled = function() return tick.spellID ~= nil end,
        validate = function(_, value)
          local number = tonumber(value)
          local maximum = GetMaximum() or 0
          if number and number >= 0 and number <= maximum then
            return true
          end
          return "Enter a value from 0 to " .. tostring(maximum) .. "."
        end,
        read = function() return tick.value or 0 end,
        write = function(_, value) tick.value = tonumber(value) or 0 end,
      }),
      width = tickOptions:Range("width", { name = "Tick width", order = 2, min = 1, max = 50, default = 2 }),
      height = tickOptions:Range("height", {
        name = "Tick height", desc = "0 matches the bar height.", order = 3, min = 0, max = 50,
      }),
      color = tickOptions:Color("color", { name = "Tick color", order = 4 }),
      delete = {
        type = "execute",
        name = "Delete tick",
        confirm = true,
        confirmText = "Delete this tick marker?",
        order = 5,
        func = function()
          table.remove(entries, index)
          RefreshTickList()
        end,
      },
    }, IsOff)
  end

  return InlineGroup("Tick markers", 90, args)
end

local function PRD_BuildPrimaryArgs()
  local s = GetPRDState()
  local db, cfg = s.db, s.primaryCfg
  local text = s.primaryResourceCfg.text
  local options = PRD_NewBuilder(db)

  local args = {
    feature = PRD_BuildFixedGroup("Feature", 0, {
      enabled = options:Toggle("hidePrimary", {
        name = "Enable", order = 0, refresh = { visibility = true, layout = true },
        read = function() return db.hidePrimary ~= true end,
        write = function(_, value)
          db.hidePrimary = not value
          db.__puiHidePrimaryUserSet = true
        end,
      }),
      hideAlternateMana = PRD_NewBuilder(cfg):Toggle("hideAlternateMana", {
        name = "Show alternate Mana",
        desc = "Shows Mana when your specialization or form uses another primary power.",
        order = 10,
        hidden = not (ns.PRDSecondary.PlayerClassHasAlternatePower or ns.PRDForeverExtras.hasFormMana),
        refresh = ns.PRDForeverExtras.hasFormMana and { formManaVisibility = true }
          or { secondaryRebuild = true, secondaryText = true, layout = true },
        read = function() return cfg.hideAlternateMana ~= true end,
        write = function(_, value) cfg.hideAlternateMana = not value end,
      }),
    }, 0.5),
    layoutGroup = PRD_BuildLayoutGroup(s, {
      key = "primary",
      config = cfg,
      IsDetached = function() return cfg.detached == true end,
      SetDetached = function(value) cfg.detached = value end,
      detachedDesc = "Gives this bar its own mover and width.",
      detachFlags = { layout = true, mover = true },
      heightFlags = { primary = true, layout = true },
      widthFlags = { layout = true },
      snapKey = "PRD_PRIMARY",
    }),
    ticksGroup = PRD_BuildPrimaryTicksGroup(s.primaryResourceCfg.ticks),
    cueGroup = PRD_BuildNativeCueGroup(cfg),
  }
  PRD_AddNativeStyleGroups(args, cfg, "primary", { primary = true })
  PRD_AddNativeTextGroups(args, "primary", text, text, { primaryText = true })
  if PLAYER_CLASS == "DRUID" then
    PRD_AddDruidFormGroups(args, s)
  end
  for key, group in pairs(PRD_BuildCommonBarArgs(s, "primary")) do args[key] = group end
  return PRD_ArrangeSettingsSections(args)
end

Config.BuildHealthArgs = PRD_BuildHealthArgs
Config.BuildPrimaryArgs = PRD_BuildPrimaryArgs

local AuraWidget = ns.AuraWidget
local math_max = math.max
local math_min = math.min
local PRD_GetResourceColorMode = Config.GetResourceColorMode
local PRD_SetResourceColorMode = Config.SetResourceColorMode

local RESOURCE_THRESHOLD_VALUES = {
  NONE = "Disabled",
  BELOW = "Below threshold",
  AT_OR_ABOVE = "At or above threshold",
}

local RESOURCE_COMPLETION_ANIMATION_VALUES = {
  FADE = "Fade",
  PULSE = "Pulse",
}

local RESOURCE_RECHARGE_DIRECTION_VALUES = {
  LTR = "Left to right",
  RTL = "Right to left",
  TTB = "Top down",
  BTT = "Bottom up",
}

-- Adds the options that only one resource has. Its behavior settings hold the values.
local RESOURCE_BEHAVIOR_OPTIONS = {}

local function PRD_AddRechargeOptions(options, args, simpleRunes)
  local update = { secondaryUpdate = true }

  args.showRechargeTime = options:Toggle("showRechargeTime", {
    name = "Show recharge time", order = 1, refresh = update, disabled = simpleRunes,
  })
  args.showReadyGlow = options:Toggle("showReadyGlow", {
    name = "Show ready glow", order = 2, refresh = update, disabled = simpleRunes,
  })
  args.completionAnimation = options:Select("completionAnimation", {
    name = "Completion animation", desc = "Changes the effect shown when a segment finishes recharging.",
    order = 3, refresh = update, values = RESOURCE_COMPLETION_ANIMATION_VALUES,
    arg = PRD_Reason("Enable Show ready glow first."),
    disabled = simpleRunes and function(behavior)
      return simpleRunes(behavior) or behavior.showReadyGlow == false
    end,
  })
  args.rechargeDirection = options:Select("rechargeDirection", {
    name = "Recharge direction", order = 5, refresh = update,
    values = RESOURCE_RECHARGE_DIRECTION_VALUES, disabled = simpleRunes,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.ESSENCE(options, args)
  PRD_AddRechargeOptions(options, args)
  args.darkenPartial = options:Toggle("darkenPartial", {
    name = "Darken recharging Essence", order = 6, refresh = { secondaryUpdate = true },
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.RUNES(options, args)
  local update = { secondaryUpdate = true }
  local function IsSimple(behavior)
    return behavior.simpleRunes == true
  end

  PRD_AddRechargeOptions(options, args, IsSimple)
  args.simpleRunes = options:Toggle("simpleRunes", {
    name = "Simple runes", order = 0,
    desc = "Shows the ready rune count in the center, without recharge fill, timers or ready effects.",
  })
  args.showQueuedRuneTime = options:Toggle("showQueuedRuneTime", {
    name = "Show queued rune timers",
    desc = "Also show the estimated time until ready for runes waiting to recharge. When disabled, timers appear only on runes actively recharging.",
    order = 1.5, refresh = update,
    arg = PRD_Reason("Enable Show recharge time first."),
    disabled = function(behavior) return IsSimple(behavior) or behavior.showRechargeTime == false end,
  })
  args.customRechargeColor = options:Toggle("customRechargeColor", {
    name = "Custom recharge color", order = 6, refresh = update, disabled = IsSimple,
  })
  args.rechargeColor = options:Color("rechargeColor", {
    name = "Recharge color", order = 7, refresh = update,
    disabled = function(behavior) return IsSimple(behavior) or behavior.customRechargeColor ~= true end,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.STAGGER(options, args)
  local update = { secondaryUpdate = true }

  -- Saved as whole percentages.
  local function Percent(key, option, write)
    option.step, option.isPercent, option.refresh = 0.01, true, update
    option.read = function(behavior) return behavior[key] / 100 end
    option.write = function(behavior, value)
      value = math_floor(value * 100 + 0.5)
      behavior[key] = value
      if write then write(behavior, value) end
    end
    return options:Range(key, option)
  end

  args.useSeverityColors = options:Toggle("useSeverityColors", {
    name = "Use severity colors", desc = "Colors Stagger green, yellow, or red based on the thresholds below.",
    order = 1, refresh = update,
  })
  args.showSeverityLabel = options:Toggle("showSeverityLabel", {
    name = "Show severity label", desc = "Adds LOW, MED, or HIGH to the Stagger text.", order = 2, refresh = update,
  })
  args.yellowThreshold = Percent("yellowThreshold", { name = "Yellow threshold", order = 3, min = 0, max = 0.99 },
    function(behavior, value) behavior.redThreshold = math_max(behavior.redThreshold, value) end)
  args.redThreshold = Percent("redThreshold", { name = "Red threshold", order = 4, min = 0.01, max = 1 },
    function(behavior, value) behavior.yellowThreshold = math_min(behavior.yellowThreshold, value) end)
  args.fillCeiling = Percent("fillCeiling", {
    name = "Fill ceiling", order = 5, min = 0.01, max = 5,
    desc = "Stagger fills the bar at this percentage of maximum health. Severity colors still use the actual health percentage.",
  })
  args.showPurifyPreview = options:Toggle("showPurifyPreview", {
    name = "Show Purifying Brew preview",
    desc = "Marks the part of the bar Purifying Brew would clear. Only shown while the spell is ready.",
    order = 6, refresh = update,
  })
  args.purifyColor = options:Color("purifyColor", {
    name = "Preview color", order = 7, refresh = update,
    arg = PRD_Reason("Enable Show Purifying Brew preview first."),
    disabled = function(behavior) return behavior.showPurifyPreview ~= true end,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.COMBO_POINTS(options, args, settings)
  if PLAYER_CLASS ~= "ROGUE" or ns.Client.IsForever then return end

  args.colorChargedPoints = options:Toggle("colorChargedPoints", {
    name = "Color charged combo points", order = 1,
    desc = "Highlights charged points in the segmented display, including points that are not filled yet.",
    disabled = function() return settings.perSegment ~= true end,
  })
  args.chargedColor = options:Color("chargedColor", {
    name = "Charged point color", order = 2,
    disabled = function(behavior) return settings.perSegment ~= true or behavior.colorChargedPoints ~= true end,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.SOUL_SHARDS(options, args, settings)
  args.darkenPartial = options:Toggle("darkenPartial", {
    name = "Darken partial shards", order = 1,
    desc = "Dims incomplete Soul Shards in the segmented display for Destruction.",
    disabled = function() return settings.perSegment ~= true end,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.MAELSTROM_WEAPON(options, args)
  args.fiveBarStyle = options:Toggle("fiveBarStyle", {
    name = "Five-bar display", order = 1,
    desc = "Stacks 1 to 5 fill five segments. Stacks 6 to 10 recolor them from left to right.",
  })
  args.overflowColor = options:Color("overflowColor", {
    name = "Overflow color", order = 2, disabled = function(behavior) return behavior.fiveBarStyle ~= true end,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.IRONFUR(options, args)
  args.fillMode = options:Select("fillMode", {
    name = "Bar fill", order = 1, values = { DURATION = "Remaining duration", STACKS = "Stack count" },
  })
  args.stackCeiling = options:Range("stackCeiling", {
    name = "Stack ceiling", order = 2, min = 1, max = 50, refresh = { secondaryRebuild = true },
    desc = "The stack count that fills the bar in Stack count mode.",
    disabled = function(behavior) return behavior.fillMode ~= "STACKS" end,
  })
end

function RESOURCE_BEHAVIOR_OPTIONS.VOID_VOLLEY(options, args)
  local rebuild = { secondaryRebuild = true }

  local function IsTimerOff(behavior)
    return not behavior.showTimer
  end

  local function IsCountdownOff(behavior)
    return not (behavior.showTimer and behavior.showTimerText)
  end

  args.autoMaximum = options:Toggle("autoMaximum", {
    name = "Set maximum from talents", desc = "Matches the number of segments to your talents.", order = 1, refresh = rebuild,
  })
  args.stackCeiling = options:Range("stackCeiling", {
    name = "Maximum charges", desc = "The number of Void Volley charges that fills the bar.",
    order = 2, min = 1, max = 10, refresh = rebuild,
    arg = PRD_Reason("Turn off Set maximum from talents first."),
    disabled = function(behavior) return behavior.autoMaximum end,
  })
  args.showTimer = options:Toggle("showTimer", {
    name = "Show Voidform timer", desc = "Adds a separate bar with the remaining Voidform time.", order = 3,
  })
  args.timerPosition = options:Select("timerPosition", {
    name = "Timer position", order = 4, disabled = IsTimerOff,
    values = { ABOVE = "Above the charges", BELOW = "Below the charges" },
  })
  args.timerHeight = options:Range("timerHeight", { name = "Timer height", order = 5, min = 1, max = 20, disabled = IsTimerOff })
  args.timerColor = options:Color("timerColor", { name = "Timer color", order = 6, disabled = IsTimerOff })
  args.timerBorderSize = options:BorderSize("timerBorderSize", {
    name = "Timer border thickness", order = 7, disabled = IsTimerOff,
  })
  args.timerBorderColor = options:Color("timerBorderColor", { name = "Timer border color", order = 8, disabled = IsTimerOff })
  args.showTimerText = options:Toggle("showTimerText", {
    name = "Show countdown", desc = "Shows the seconds left of Voidform on the timer.", order = 9, disabled = IsTimerOff,
  })
  args.timerTextSize = options:FontSize("timerTextSize", {
    name = "Countdown font size", order = 10, disabled = IsCountdownOff,
  })
  args.timerTextPosition = options:Select("timerTextPosition", {
    name = "Countdown position", order = 11, disabled = IsCountdownOff,
    values = { LEFT = "Left", CENTER = "Center", RIGHT = "Right" },
  })
end

local function PRD_BuildResourceBehaviorGroup(settings, resourceKey)
  local AddOptions = RESOURCE_BEHAVIOR_OPTIONS[resourceKey]
  local args = {}
  if AddOptions then
    AddOptions(PRD_NewBuilder(settings.behavior, { secondaryAppearance = true }), args, settings)
  end
  return next(args) and InlineGroup("Resource behaviour", 50, args) or nil
end

local function PRD_BuildStackColorGroup(settings, resource, definition)
  local maximum = math_max(50, definition.max or 0)
  local thresholds = AuraWidget.EnsureStackColorThresholds(settings)
  local unit = resource.key == "IGNORE_PAIN" and "percent" or "stack"
  local label = resource.key == "IGNORE_PAIN" and "Percent" or "Stack"
  local flags = { secondaryAppearance = true }

  local function RefreshList()
    Addon:ApplyOptionsChange("PRD", flags)
    Addon:NotifyOptionsTreeChanged("PRD", { "PRD", "resources", resource.key })
  end

  local function IsOff(threshold)
    return threshold.enabled ~= true
  end

  local args = {
    add = {
      type = "execute",
      name = "Add " .. unit .. " color shift",
      order = #thresholds + 1,
      arg = PRD_Reason("The limit is 30 color shifts. Delete a shift to add another."),
      disabled = #thresholds >= 30,
      func = function()
        if AuraWidget.AddStackColorThreshold(settings, maximum) then
          RefreshList()
        end
      end,
    },
  }

  for index, threshold in ipairs(thresholds) do
    local options = PRD_NewBuilder(threshold, flags)

    args["shift" .. index] = InlineGroup(label .. " color shift " .. index, index, {
      enabled = options:Toggle("enabled", { name = "Enable", order = 1 }),
      value = options:Input("value", {
        name = "Start at " .. unit, order = 2, refresh = RefreshList,
        arg = PRD_Reason("Enable this color shift first."),
        disabled = IsOff,
        validate = function(_, value)
          local stack = tonumber(value)
          if stack and stack >= 1 and stack <= maximum and stack == math_floor(stack) then
            return true
          end
          return "Enter a whole stack value from 1 to " .. maximum .. "."
        end,
        write = function(_, value)
          threshold.value = tonumber(value)
          AuraWidget.EnsureStackColorThresholds(settings)
        end,
      }),
      colorMode = options:Select("colorMode", {
        name = "Color", order = 3, values = STACK_THRESHOLD_COLOR_VALUES,
        arg = PRD_Reason("Enable this color shift first."),
        disabled = IsOff,
      }),
      customColor = options:Color("color", {
        name = "Custom color", order = 4,
        arg = PRD_Reason(function()
          return IsOff(threshold) and "Enable this color shift first." or "Choose Custom color first."
        end),
        disabled = function() return IsOff(threshold) or threshold.colorMode ~= "CUSTOM" end,
        write = function(_, value)
          threshold.color = value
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
          if AuraWidget.RemoveStackColorThreshold(settings, index) then
            RefreshList()
          end
        end,
      },
    })
  end

  return InlineGroup(label .. " color shifts", 45, args)
end

local function PRD_BuildResourceTextGroup(text, resource, simpleOnly)
  local options = PRD_NewBuilder(text, { secondaryText = true })
  local isTrackedEffect = resource.category == "TRACKED_EFFECT"
  local values
  if resource.key == "IGNORE_PAIN" then
    values = { PCT = "Percent of cap (60%)", HIDE = "Hide" }
  else
    values = { CUR = "Current (3)", BOTH = "Current / Maximum (3 / 5)", HIDE = "Hide" }
    if not isTrackedEffect then
      values.CURP, values.PCT = "Current / Percent (3 / 60%)", "Percent (60%)"
    end
  end

  local args = PRD_BuildFontArgs(options, "resource")
  for _, option in pairs(args) do option.width, option.relWidth = "relative", 0.333 end
  args.textMode = options:Select("mode", {
    name = "Format", order = 10, width = "relative", relWidth = 0.5, values = values, disabled = simpleOnly,
    read = function() return values[text.mode] and text.mode or isTrackedEffect and resource.key ~= "IGNORE_PAIN" and "CUR" or text.mode end,
    write = function(_, value)
      text.mode = value
      text.showNumber = value ~= "HIDE"
    end,
  })

  local group = ns.OptionsSchema.BuildTextGroup(simpleOnly and "Rune text" or "Text", 40, args)
  args.useGlobalFont.order, args.useGlobalFont.relWidth = 20, 0.5
  args.font.order, args.fontSize.order, args.fontFlags.order = 30, 40, 50
  return group
end

local function PRD_BuildResourceDisplayGroup(settings, resource, definition)
  local options = PRD_NewBuilder(settings, { secondaryAppearance = true })
  local behavior = settings.behavior
  local isTrackedEffect = resource.category == "TRACKED_EFFECT"
  local isRunes, isStagger = resource.key == "RUNES", resource.key == "STAGGER"
  local args = {}

  if definition.adapter == "POWER" and definition.forceContinuous ~= true then
    args.segmentedMode = options:Toggle("perSegment", {
      name = "Use segmented mode", order = 1, refresh = { secondaryRebuild = true, secondaryText = true, layout = true },
    })
  end

  if ns.PRDSecondary:GetApplicationCountdownMax(resource.key) then
    args.showApplicationsRemaining = options:Toggle("showApplicationsRemaining", {
      name = "Show casts remaining", desc = "Shows 3, 2, 1, then 0 while Shining Light is ready.", order = 1.5,
    })
  end

  if not isRunes and not isStagger then
    local reason = PRD_Reason("Enable Show tick separators first.")
    local function IsOff()
      return settings.showDividers == false
    end
    local function IsDurationFill()
      return behavior.fillMode == "DURATION"
    end

    args.showDividers = options:Toggle("showDividers", {
      name = "Show tick separators", desc = "Draws separators for each possible stack or resource point.",
      order = 2, disabled = resource.key == "IRONFUR" and IsDurationFill or nil,
    })
    args.dividerSize = options:Range("dividerSize", {
      name = "Tick thickness", order = 3, min = 1, max = 6, arg = reason, disabled = IsOff,
    })
    args.dividerColor = options:Color("dividerColor", { name = "Tick color", order = 4, arg = reason, disabled = IsOff })

    if isTrackedEffect then
      args.stackTickValues = options:Input("stackTickValues", {
        name = resource.key == "IGNORE_PAIN" and "Percent ticks" or "Stack ticks",
        desc = "Use All for every stack, or enter specific stack values separated by commas.",
        order = 2.5,
        arg = reason,
        disabled = resource.key == "IRONFUR" and IsDurationFill
          or resource.key == "MAELSTROM_WEAPON" and function() return behavior.fiveBarStyle == true end
          or IsOff,
        read = function() return settings.stackTickValues or "ALL" end,
        write = function(_, value) settings.stackTickValues = value ~= "" and value or "ALL" end,
      })
    end
  end

  if not isTrackedEffect and not isStagger then
    args.inactiveAlpha = options:Opacity("inactiveAlpha", {
      name = "Inactive segment opacity", order = 5,
      hidden = function()
        return not (settings.perSegment == true or isRunes
          or resource.key == "ESSENCE" and behavior.completionAnimation == "PULSE")
      end,
    })
  end

  if definition.auraSpellIDs then
    args.showSpellIcon = options:Toggle("showSpellIcon", { name = "Show spell icon", order = 6, refresh = { secondaryLayout = true } })
    args.iconGap = options:Range("iconGap", {
      name = "Spacing between icon and bar", order = 7, min = 0, max = 20, refresh = { secondaryLayout = true },
      arg = PRD_Reason("Enable Show spell icon first."),
      disabled = function() return settings.showSpellIcon ~= true end,
    })
  end

  if definition.cooldownCountSpellIDs then
    args.showIconCount = OptionsUtil.CustomRows:Toggle("showIconCount", {
      name = "Show count on spell icons", order = 8,
      read = function() return ns.ResourceCounts:GetEnabled(resource.key) end,
      write = function(_, value) ns.ResourceCounts:SetEnabled(resource.key, value) end,
    })
  end

  return next(args) and InlineGroup("Display", 40, args) or nil
end

local function PRD_AddThresholdCues(args, cues)
  local flags = { secondaryUpdate = true }
  local options = PRD_NewBuilder(cues, flags)
  local glowReason = "Choose a Threshold glow mode first."

  local function IsGlowOff()
    return cues.glowMode == "NONE"
  end

  args.desaturateMode = options:Select("desaturateMode", {
    name = "Grayscale", desc = "Turns the resource bar gray when its value meets the selected threshold.",
    order = 2, values = RESOURCE_THRESHOLD_VALUES,
  })
  args.desaturateThreshold = options:Range("desaturateThreshold", {
    name = "Grayscale threshold", order = 3, min = 0, max = 50,
    arg = PRD_Reason("Choose a Grayscale threshold mode first."),
    disabled = function() return cues.desaturateMode == "NONE" end,
  })
  args.glowMode = options:Select("glowMode", {
    name = "Threshold glow", order = 4, values = RESOURCE_THRESHOLD_VALUES,
  })
  args.glowThreshold = options:Range("glowThreshold", {
    name = "Glow threshold", order = 5, min = 0, max = 50, arg = PRD_Reason(glowReason), disabled = IsGlowOff,
  })
  args.glowType = options:Select("glowType", {
    name = "Threshold glow style", order = 6, values = Glow.GetStyleValues(), arg = PRD_Reason(glowReason), disabled = IsGlowOff,
    read = function() return Glow.ResolveStyle(cues.glowType, cues.glowDesign) end,
    write = function(_, value) cues.glowType, cues.glowDesign = Glow.StoreStyle(value, cues.glowDesign) end,
  })
  args.glowColor = options:Color("glowColor", {
    name = "Threshold glow color", order = 7,
    arg = PRD_Reason(function()
      return IsGlowOff() and glowReason or "Turn off Use Blizzard's glow color first."
    end),
    disabled = function() return IsGlowOff() or Glow.UsesBlizzardColor(cues.glowType, cues.glowDesign) end,
  })
  Glow.AddDesignOptions(args, "glow", 7.1, {
    GetStyle = function() return IsGlowOff() and "NONE" or cues.glowType end,
    GetDesign = function() return cues.glowDesign end,
    SetDesign = function(design) options:SetValue("glowDesign", design) end,
    GetColor = function() return cues.glowColor end,
    SetColor = function(color) options:SetValue("glowColor", color) end,
  })
end

local function PRD_AddResourceBuffCues(args, cues, isAuraStack)
  local flags = { secondaryCues = true }
  local options = PRD_NewBuilder(cues, flags)

  local function IsOff()
    return cues.buffGlowEnabled ~= true or cues.buffGlowSpellID <= 0
  end

  local function GetReason()
    if cues.buffGlowEnabled ~= true then return "Enable Glow while a buff is active first." end
    return IsOff() and "Enter a buff spell ID first." or "Turn off Use Blizzard's glow color first."
  end

  PRD_AddBuffPickerOptions(args, cues, flags)
  args.buffGlowStyle = options:Select("buffGlowStyle", {
    name = "Buff glow style", order = 10.7, values = Glow.GetStyleValues(), arg = PRD_Reason(GetReason), disabled = IsOff,
  })
  args.buffGlowColor = options:Color("buffGlowColor", {
    name = "Buff glow color", order = 11, arg = PRD_Reason(GetReason),
    disabled = function() return IsOff() or Glow.UsesBlizzardColor(cues.buffGlowStyle, cues.buffGlowDesign) end,
  })
  Glow.AddDesignOptions(args, "buffGlow", 11.1, {
    GetStyle = function() return IsOff() and "NONE" or cues.buffGlowStyle end,
    GetDesign = function() return cues.buffGlowDesign end,
    SetDesign = function(design) options:SetValue("buffGlowDesign", design) end,
    GetColor = function() return cues.buffGlowColor end,
    SetColor = function(color) options:SetValue("buffGlowColor", color) end,
  })
  if isAuraStack then
    Glow.AddOptions(args, "refreshGlow", 12, {
      name = "Refresh window glow",
      desc = "Glow when the buff can be refreshed without losing time. Not every buff has a refresh window.",
      colorName = "Refresh glow color",
      defaultStyle = "NONE",
      defaultColor = Glow.REFRESH_COLOR,
      Get = function(key) return cues[key] end,
      Set = function(key, value) cues[key] = value end,
      Refresh = function() Addon:ApplyOptionsChange("PRD", flags) end,
      IsHidden = function() return false end,
    })
  end
end

local function PRD_BuildResourceLayoutArgs(state, resource)
  local definition = ns.PRDSecondary:GetResourceDefinition(resource.key)
  local settings = ns.PRDSecondary:GetResourceSettings(state.db, resource.key, PLAYER_CLASS, resource.specID)
  local behavior = settings.behavior
  local isTrackedEffect = resource.category == "TRACKED_EFFECT"
  local layoutFlags = { secondaryLayout = true }
  local appearanceFlags = { secondaryAppearance = true }

  local args = {
    feature = PRD_BuildFixedGroup("Visibility", 0, {
      enabled = PRD_NewBuilder(settings):Toggle("enabled", {
        name = "Enable", order = 1, refresh = false,
        write = function(_, value) PRD:SetSecondaryResourceEnabled(resource.key, value, resource.specID) end,
      }),
      visibility = PRD_NewBuilder(settings, { secondaryVisibility = true }):Select("visibilityMode", {
        name = "Show bar", order = 2,
        desc = definition.activeOverride and "While " .. resource.name
          .. " is up hides the bar without the buff. With the Voidform timer on, the bar also stays for all of Voidform." or nil,
        values = {
          ALWAYS = "Always", COMBAT = "In combat", TARGET = "With a target", COMBAT_OR_TARGET = "In combat or with a target",
          ACTIVE = definition.activeOverride and "While " .. resource.name .. " is up" or nil,
        },
      }),
    }, 0.5),
    behaviorGroup = PRD_BuildResourceBehaviorGroup(settings, resource.key),
    layout = PRD_BuildLayoutGroup(state, {
      key = resource.key,
      config = settings,
      IsDetached = function() return settings.detached == true end,
      SetDetached = function(value) settings.detached = value end,
      detachedDesc = "Gives this resource its own position and width.",
      detachFlags = layoutFlags,
      heightFlags = layoutFlags,
      widthFlags = layoutFlags,
      snapKey = "PRD_SECONDARY_" .. resource.specID .. "_" .. resource.key,
    }),
    display = PRD_BuildResourceDisplayGroup(settings, resource, definition),
    cueGroup = InlineGroup("Cues", 60, {}),
  }

  local anchor = PRD_NewBuilder(settings.anchor, layoutFlags)
  local function AnchorOption(optionType, key, option)
    option.width, option.relWidth = "relative", 0.333
    option.arg = PRD_Reason("Available when detached.")
    option.disabled = function() return settings.detached ~= true end
    args.layout.args[key] = anchor[optionType](anchor, key, option)
  end
  AnchorOption("Anchor", "point", { order = 4 })
  AnchorOption("Range", "x", { name = "X position", order = 5, min = -2000, max = 2000 })
  AnchorOption("Range", "y", { name = "Y position", order = 6, min = -2000, max = 2000 })

  PRD_AddBarStyleGroups(args, settings, appearanceFlags, appearanceFlags, {
    values = RESOURCE_COLOR_VALUES,
    flags = isTrackedEffect and appearanceFlags or { secondaryUpdate = true },
    Get = PRD_GetResourceColorMode,
    Set = PRD_SetResourceColorMode,
  })

  if isTrackedEffect and ns.PRDSecondary:ResourceSupportsStackColorShifts(resource.key) then
    args.stackColorsGroup = PRD_BuildStackColorGroup(settings, resource, definition)
    if resource.key == "IRONFUR" then
      args.stackColorsGroup.disabled = function() return behavior.fillMode == "DURATION" end
    elseif resource.key == "MAELSTROM_WEAPON" then
      args.stackColorsGroup.disabled = function() return behavior.fiveBarStyle == true end
    end
  end

  -- Spell counts have no text settings. Runes only show text in the simple style.
  if definition.adapter ~= "SPELL_COUNT" then
    args.textGroup = PRD_BuildResourceTextGroup(settings.text, resource,
      resource.key == "RUNES" and function() return behavior.simpleRunes ~= true end or nil)
  end

  if ns.PRDSecondary:ResourceSupportsNumericCues(resource.key) then
    PRD_AddThresholdCues(args.cueGroup.args, settings.cues)
  end
  PRD_AddResourceBuffCues(args.cueGroup.args, settings.cues, definition.adapter == "AURA_STACKS")

  for key, group in pairs(PRD_BuildCommonBarArgs(state, resource.key)) do args[key] = group end
  return PRD_ArrangeSettingsSections(args)
end

local function PRD_BuildSpecResourceArgs(activeResource, buildAll)
  local state = GetPRDState()
  local resourceArgs = {}
  local resources = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
  for index, resource in ipairs(resources) do
    resourceArgs[resource.key] = {
      type = "group", name = resource.name, order = index,
      desc = resource.category == "TRACKED_EFFECT" and "Tracked effect" or "Class resource",
      childGroups = "tab",
      args = (buildAll or activeResource == resource.key or not activeResource and index == 1)
        and PRD_BuildResourceLayoutArgs(state, resource) or {},
    }
  end
  if #resources == 0 then
    resourceArgs.unavailable = {
      type = "description", order = 1,
      name = "There are no class resources or tracked effects for this specialization.",
    }
  end
  return resourceArgs
end

Config.BuildSpecResourceArgs = PRD_BuildSpecResourceArgs

local P = ns.Pleebug:DropIn({})
local PLAYER_CLASS_NAME = Config.PLAYER_CLASS_NAME

local function PRD_GetOptionsCacheKey(path)
  local specID = tostring(ns.PRDSecondary.GetPlayerSpecialization() or 0)
  if not path or path[1] ~= "PRD" then
    return specID .. "\031all"
  end
  local activeTab = path[2] or "health"
  local resourceKey = ""
  if activeTab == "resources" then
    local resources = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
    resourceKey = path[3] or resources[1] and resources[1].key or ""
  end
  return table.concat({
    specID, activeTab, resourceKey,
  }, "\031")
end

local function PRD_BuildSwingTimerArgs()
  local options = OptionsUtil.NewBuilder({
    Get = function() return PRD.db.profile.swingTimer end,
    Changed = function(_, _, key)
      Addon:ApplyOptionsChange("PRD", { layout = true, mover = key == "detached" })
    end,
  })

  local function IsCountdownOff(config)
    return not config.showCountdown
  end

  return {
    enabled = PRD_NewBuilder(PRD.db.profile, { layout = true, mover = true }):Toggle("showSwingTimer", {
      name = "Show swing timer", order = 1, width = "full",
      desc = "Shows melee swings, Auto Shot, and wand attacks.",
    }),
    height = options:Range("height", { name = "Bar height", order = 2, min = 4, max = 40 }),
    detached = options:Toggle("detached", {
      name = "Detach swing timer", desc = "Gives the swing timer its own mover and width.", order = 3,
    }),
    width = options:Range("width", {
      field = PRD.FIELDS.width, name = "Detached width", order = 4, disabled = function(config) return not config.detached end,
    }),
    texture = options:Texture("texture", { dialogControl = "LSM30_Statusbar", name = "Texture", order = 5 }),
    mainHandColor = options:Color("mainHandColor", { name = "Main hand color", order = 6 }),
    offHandColor = options:Color("offHandColor", { name = "Off hand color", order = 7 }),
    rangedColor = options:Color("rangedColor", { name = "Ranged color", order = 8 }),
    borderSize = options:BorderSize("borderSize", { order = 9 }),
    borderColor = options:Color("borderColor", { name = "Border color", order = 10 }),
    showCountdown = options:Toggle("showCountdown", { name = "Show countdown", order = 11 }),
    font = options:Font("font", { name = "Countdown font", order = 12, disabled = IsCountdownOff }),
    fontSize = options:FontSize("fontSize", {
      name = "Countdown font size", order = 13, disabled = IsCountdownOff,
    }),
    showWindup = options:Toggle("showWindup", {
      name = "Show ranged wind-up zone", desc = "Marks when to stop moving for Auto Shot or wand Shoot.", order = 14,
    }),
    windupLead = options:Range("windupLead", {
      name = "Wind-up lead time (sec)", order = 15, min = 0.1, max = 1, step = 0.05,
      disabled = function(config) return not config.showWindup end,
    }),
    highlightQueuedAttack = ns.PRDSwingTimer.hasQueuedAttack
      and options:Toggle("highlightQueuedAttack", { name = "Highlight queued melee attacks", order = 16 }) or nil,
  }
end

local function PRDRootProvider()
  local provider = {}

  function provider:GetOptions()
    local activePath = ns._PUIActiveOptionsPath
    local activeTab = type(activePath) == "table" and activePath[1] == "PRD"
      and (activePath[2] or "health") or nil
    local buildAll = activeTab == nil
    local options = {
      type = "group",
      name = "Resource Display",
      childGroups = "tab",
      args = {
        health = {
          type = "group",
          name = "Health",
          order = 1,
          childGroups = "tree",
          args = (buildAll or activeTab == "health") and PRD_BuildHealthArgs() or {},
        },
        primary = {
          type = "group",
          name = "Primary power",
          order = 2,
          childGroups = "tree",
          args = (buildAll or activeTab == "primary") and PRD_BuildPrimaryArgs() or {},
        },
        resources = {
          type = "group",
          name = select(2, ns.PRDSecondary.GetPlayerSpecialization()) or PLAYER_CLASS_NAME,
          order = 3,
          childGroups = "tree",
          args = (buildAll or activeTab == "resources")
            and PRD_BuildSpecResourceArgs(activeTab and activePath[3], buildAll) or {},
        },
      },
    }

    if ns.PRDForeverExtras.hasTotems then
      options.args.totems = {
        type = "group", name = "Totems", order = 5,
        args = (buildAll or activeTab == "totems") and {
          enabled = PRD_NewBuilder(PRD.db.profile, { layout = true }):Toggle("showTotems", {
            name = "Show active totems", order = 1,
            desc = "Shows your elemental totems and their remaining time.",
          }),
        } or {},
      }
    end

    if ns.PRDSwingTimer.available then
      options.args.swingTimer = {
        type = "group",
        name = "Swing Timer",
        order = 4,
        args = (buildAll or activeTab == "swingTimer") and PRD_BuildSwingTimerArgs() or {},
      }
    end

    return options
  end

  return provider
end

ns.PRDPreview.Build = P:Def("Preview.Build", ns.PRDPreview.Build)
Addon:RegisterOptionsSection("PRD", function()
  return PRDRootProvider()
end, 40, "Resource Display", nil, {
  navDescription = "Health, power, class resources, and text.",
  pageTitle = "Resource Display",
  pageDescription = "Configure health, primary power, class resources, and tracked effects.",
  pageHelp = "Tune the layout first, then refine resource behavior and text.",
  page = {
    previewWidth = 360,
    previewHeight = 280,
    previewAlwaysShown = true,
    buildPreview = ns.PRDPreview.Build,
  },
})
ns.Registry.Options.PRD.dynamicOptions = true
ns.Registry.Options.PRD.optionsCacheKey = PRD_GetOptionsCacheKey
