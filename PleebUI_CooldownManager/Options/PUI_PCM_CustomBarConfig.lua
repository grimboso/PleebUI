local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local PCMPresentation = ns.PCMPresentation
local AuraWidget = ns.AuraWidget
local CustomBars = ns.PCMCustomBars
local Glow = ns.Glow
local Clamp = ns.Util.Clamp
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local _PCM_RefreshPreview = Config.RefreshPreview
local _PCM_AddRefreshGlowOptions = Config.AddRefreshGlowOptions
local _PCM_GetPlayerClassColor = Config.GetPlayerClassColor
local _PCMValueCache = Config.ValueCache
local _PCM_RefreshCustomTrackerOptions = Config.RefreshCustomTrackerOptions
local _PCM_GetSpellBarById = Config.GetSpellBarById
local _PCM_BuildSpecializationSpellGroup = Config.BuildSpecializationSpellGroup
local _PCM_GetCustomBarSpellList = Config.GetCustomBarSpellList
local REFRESH_STYLE = Config.REFRESH_STYLE
local REFRESH_LAYOUT = Config.REFRESH_LAYOUT
local REFRESH_VISIBILITY = Config.REFRESH_VISIBILITY
local REFRESH_TRACKER = Config.REFRESH_TRACKER
local REFRESH_STACK_ORDER = Config.REFRESH_STACK_ORDER
local TEXT_ANCHOR_VALUES = {
  CENTER = "Center",
  TOP = "Top",
  BOTTOM = "Bottom",
  LEFT = "Left",
  RIGHT = "Right",
}
local TEXT_ANCHOR_SORTING = { "CENTER", "TOP", "BOTTOM", "LEFT", "RIGHT" }
local _PCM_IsAuraTracker = Config.IsAuraTracker
local _PCM_IsButtonTracker = Config.IsButtonTracker
local _PCM_AddStateGlowOptions = Config.AddStateGlowOptions
local _PCM_AddActiveBuffOptions = Config.AddActiveBuffOptions
local _PCM_BuildCustomIconGroup = Config.BuildCustomIconGroup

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

local TARGET_RULE_VALUES = {
  ANY = "Always",
  EXISTS = "With a target",
  ENEMY = "With an enemy target",
  FRIENDLY = "With a friendly target",
}
local TARGET_RULE_SORTING = { "ANY", "EXISTS", "ENEMY", "FRIENDLY" }

-- The key is the form's spell ID, 0 stands for no form.
local function _PCM_BuildFormRuleValues(cfg)
  local values = { ANY = "In every form", [0] = "Without a form" }
  local sorting = { "ANY", 0 }
  local function AddForm(spellID)
    if not values[spellID] then
      values[spellID] = C_Spell.GetSpellName(spellID)
      sorting[#sorting + 1] = spellID
    end
  end

  for index = 1, GetNumShapeshiftForms() do
    AddForm((select(4, GetShapeshiftFormInfo(index))))
  end
  local saved = cfg and CustomBars.GetVisibilityRule(cfg, "form")
  if saved then
    AddForm(saved)
  end
  return values, sorting
end

-- These rules work for bars and buttons and are saved on the tracker itself.
local function _PCM_BuildVisibilityRulesGroup(GetCfg, order)
  local options = OptionsUtil.NewBuilder({
    Get = GetCfg,
    Changed = CustomBars.RefreshVisibilityRules,
  })

  local function Rule(optionType, key, option, off)
    option.read = function(cfg)
      local value = CustomBars.GetVisibilityRule(cfg, key)
      if value == nil then return off end
      return value
    end
    option.write = function(cfg, value)
      CustomBars.SetVisibilityRule(cfg, key, value ~= off and value)
    end
    return options[optionType](options, key, option)
  end

  return OptionsUtil.InlineGroup("Show and hide", order, {
    hideMounted = Rule("Toggle", "hideMounted", {
      name = "Hide while mounted",
      desc = "Also hides the tracker in druid travel form.",
      order = 1,
    }),
    hideResting = Rule("Toggle", "hideResting", { name = "Hide while resting", order = 2 }),
    hideInWorld = Rule("Toggle", "hideInWorld", { name = "Hide in the open world", order = 3 }),
    hideInDungeon = Rule("Toggle", "hideInDungeon", { name = "Hide in dungeons", order = 4 }),
    hideInRaid = Rule("Toggle", "hideInRaid", { name = "Hide in raids", order = 5 }),
    hideInPvP = Rule("Toggle", "hideInPvP", { name = "Hide in battlegrounds and arenas", order = 6 }),
    hideInScenario = Rule("Toggle", "hideInScenario", {
      name = "Hide in delves and scenarios",
      order = 7,
      hidden = ns.Client.IsForever,
    }),
    showWithTarget = Rule("Select", "target", {
      name = "Show with target",
      order = 8,
      values = TARGET_RULE_VALUES,
      sorting = TARGET_RULE_SORTING,
    }, "ANY"),
    showInForm = Rule("Select", "form", {
      name = "Show in form",
      desc = "Shows the tracker only in the chosen form or stance.",
      order = 9,
      values = _PCM_BuildFormRuleValues,
      sorting = function(cfg) return select(2, _PCM_BuildFormRuleValues(cfg)) end,
      hidden = function() return GetNumShapeshiftForms() == 0 end,
    }, "ANY"),
  })
end

-- Settings shared by every custom bar. tracker describes the bar:
--   Get, Rebuild, RefreshBar(flags), RefreshNode, RefreshStyle(cfg), Delete
--   kind, spellList, deleteText, widthMin, heightMin, heightMax
--   modeKey: saved key for the fill or drain choice
--   verticalIconAnchor: icon position a bar gets when it is made vertical
--   IsIconOff(cfg): true when the bar has no icon beside it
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
    visibilityRules = _PCM_BuildVisibilityRulesGroup(tracker.Get, 25),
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
          cfg.iconAnchor = value == "vertical" and tracker.verticalIconAnchor or "left"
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
      iconAnchor = options:Select("iconAnchor", {
        name = "Icon position",
        order = 35,
        refresh = REFRESH_LAYOUT,
        values = function(cfg)
          if cfg and cfg.orientation == "vertical" then
            return { top = "Top", bottom = "Bottom" }
          end
          return { left = "Left", right = "Right" }
        end,
        disabled = tracker.IsIconOff,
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

  if tracker.kind ~= "stack" then
    local fontArgs = groups.fontSettings.args
    fontArgs.textAnchor = options:Select("textAnchor", {
      name = "Text position",
      order = 81,
      values = TEXT_ANCHOR_VALUES,
      sorting = TEXT_ANCHOR_SORTING,
    })
    fontArgs.textOffsetX = options:Range("textOffsetX", { name = "Text offset X", order = 82, min = -200, max = 200 })
    fontArgs.textOffsetY = options:Range("textOffsetY", { name = "Text offset Y", order = 83, min = -200, max = 200 })
  end

  return groups, options
end

local function _PCM_IsIconBesideBarOff(cfg)
  return cfg.showIcon ~= true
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
    verticalIconAnchor = "top",
    IsIconOff = _PCM_IsIconBesideBarOff,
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
    verticalIconAnchor = "bottom",
    IsIconOff = _PCM_IsIconBesideBarOff,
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

  local function IsChargeTextOff(cfg)
    return cfg.showChargeText ~= true
  end
  groups.chargeText = OptionsUtil.InlineGroup("Charge Count", 61, {
    showChargeText = options:Toggle("showChargeText", { name = "Show charge count", order = 1 }),
    chargeTextSize = options:Range("chargeTextSize", {
      name = "Font size",
      order = 2,
      min = 8,
      max = 28,
      disabled = IsChargeTextOff,
    }),
    chargeTextAnchor = options:Select("chargeTextAnchor", {
      name = "Text position",
      order = 3,
      values = TEXT_ANCHOR_VALUES,
      sorting = TEXT_ANCHOR_SORTING,
      disabled = IsChargeTextOff,
    }),
    chargeTextOffsetX = options:Range("chargeTextOffsetX", {
      name = "Text offset X",
      order = 4,
      min = -200,
      max = 200,
      disabled = IsChargeTextOff,
    }),
    chargeTextOffsetY = options:Range("chargeTextOffsetY", {
      name = "Text offset Y",
      order = 5,
      min = -200,
      max = 200,
      disabled = IsChargeTextOff,
    }),
  }, options:Condition(_PCM_IsButtonTracker))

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
    _PCM_RefreshPreview()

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

  -- LEFT and RIGHT show the duration as an icon, TOP and BOTTOM as a bar.
  local function UsesDurationIcon(settings)
    return settings.durationAnchor == "LEFT" or settings.durationAnchor == "RIGHT"
  end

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
    RefreshBar = function()
      ns.Modules.PCM_BB.RefreshCustomBar(id)
      ns.Modules.PCM_BB:QueueViewerHiddenState()
      ns.FrameUtil.RefreshSmartSnapState("PCM_CustomStackBar_" .. tostring(id))
    end,
    verticalIconAnchor = "bottom",
    IsIconOff = function(settings)
      if isDuration then
        return settings.durationHideIconFrame == true
      elseif settings.showDuration == true and UsesDurationIcon(settings) then
        return settings.orientation ~= "vertical"
      end
      return settings.showSpellIconNextToBar ~= true
    end,
    RefreshNode = function()
      _PCM_RebuildBuffBarsRuntime()
      _PCM_RefreshCustomTrackerOptions("bb:" .. tostring(id))
    end,
    RefreshStyle = function() ns.Modules.PCM_BB.RefreshCustomBarStyle(id) end,
    Delete = function() ns.Modules.PCM_BB.DeleteCustomBar(id) end,
  })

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
  designArgs.backgroundColor = options:Color("backgroundColor", {
    name = "Background color",
    order = 52,
    default = { 0.12, 0.12, 0.12, 0.95 },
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

  generalArgs.autoMaxStacks = options:Toggle("autoMaxStacks", {
    name = "Detect max stacks",
    desc = "Uses the maximum of the buff itself, including talents. If the game does not report one, you can set the number below.",
    order = 10.9,
  })
  generalArgs.maxStacks = options:Range("maxStacks", {
    name = "Max stacks (segments)",
    order = 11,
    min = 1,
    max = 30,
    arg = { puiDisabledReason = "Turn off Detect max stacks to set the number yourself." },
    disabled = ns.Modules.PCM_BB.HasDetectedMaxStacks,
  })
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
  fontArgs.fontOffsetX = options:Range("fontOffsetX", { name = "Text offset X", order = 61, min = -50, max = 50 })
  fontArgs.fontOffsetY = options:Range("fontOffsetY", { name = "Text offset Y", order = 62, min = -50, max = 50 })
  durationArgs.showDuration = options:Toggle("showDuration", { name = "Enable indicator", order = 70 })
  durationArgs.durationAnchor = options:Select("durationAnchor", {
    name = "Indicator position",
    order = 71,
    values = { TOP = "Bar above", BOTTOM = "Bar below", LEFT = "Icon left", RIGHT = "Icon right" },
    hidden = IsDurationOff,
  })
  durationArgs.durationTexture = options:Texture("durationTexture", {
    name = "Bar texture",
    order = 75.1,
    values = function() return OptionsUtil.BuildStatusbarValues(true, "Use theme default", "") end,
    write = function(settings, value) settings.durationTexture = value ~= "" and value or nil end,
    hidden = IsDurationBarHidden,
  })
  durationArgs.durationBarFillMode = options:Select("durationBarFillMode", {
    name = "Bar mode",
    order = 75.2,
    values = { fill = "Fill", drain = "Drain" },
    hidden = IsDurationBarHidden,
  })
  durationArgs.durationFont = options:Font("durationFont", { name = "Font", order = 80, hidden = IsDurationOff })
  durationArgs.durationCountFontSize = options:Range("durationCountFontSize", {
    name = "Font size",
    order = 81,
    min = 0,
    max = 32,
    hidden = IsDurationOff,
  })
  durationArgs.durationOutline = options:ThemeOutline("durationOutline", {
    name = "Font outline",
    order = 82,
    hidden = IsDurationOff,
  })
  groups.stackColors = InlineGroup("Stack color shifts", 45, _PCM_BuildStackColorThresholdArgs(id, cfg))

  return groups
end
_PCM_BuildSpellBarLeafArgs = P:Def('_PCM_BuildSpellBarLeafArgs', _PCM_BuildSpellBarLeafArgs)
_PCM_GetChargeCooldownBarById = P:Def('_PCM_GetChargeCooldownBarById', _PCM_GetChargeCooldownBarById)
_PCM_BuildChargeCooldownBarLeafArgs = P:Def('_PCM_BuildChargeCooldownBarLeafArgs', _PCM_BuildChargeCooldownBarLeafArgs)
_PCM_GetBuffBarById = P:Def('_PCM_GetBuffBarById', _PCM_GetBuffBarById)
_PCM_RebuildBuffBarsRuntime = P:Def('_PCM_RebuildBuffBarsRuntime', _PCM_RebuildBuffBarsRuntime)
_PCM_BuildCustomBarBuffGlowGroup = P:Def('_PCM_BuildCustomBarBuffGlowGroup', _PCM_BuildCustomBarBuffGlowGroup)
_PCM_BuildBuffBarLeafArgs = P:Def('_PCM_BuildBuffBarLeafArgs', _PCM_BuildBuffBarLeafArgs)

Config.BuildSpellBarLeafArgs = _PCM_BuildSpellBarLeafArgs
Config.BuildChargeCooldownBarLeafArgs = _PCM_BuildChargeCooldownBarLeafArgs
Config.BuildBuffBarLeafArgs = _PCM_BuildBuffBarLeafArgs
