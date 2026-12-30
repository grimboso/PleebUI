local _, ns = ...

local Secondary = {}
ns.ResourceSettings = Secondary

local CopyColor = ns.Util.CopyColor

local FOREVER_CLASS_SETTINGS = 0

local COMBO_POINTS = {
  adapter = "POWER",
  resourceKey = "COMBO_POINTS",
  name = "Combo Points",
  category = "CLASS_RESOURCE",
  numericCues = true,
  powerType = Enum.PowerType.ComboPoints,
  token = "COMBO_POINTS",
  maxFromPowerType = Enum.PowerType.ComboPoints,
  minRealMax = 2,
}

local ROGUE_COMBO_POINTS = CreateFromMixins(COMBO_POINTS, {
  behaviorDefaults = {
    colorChargedPoints = false,
    chargedColor = { 0.44, 0.77, 1, 1 },
  },
})

local ALTERNATE_MANA = {
  adapter = "POWER_SECRET",
  isAlternatePower = true,
  resourceKey = "ALTERNATE_MANA",
  name = "Alternate Mana",
  powerType = Enum.PowerType.Mana,
  token = "MANA",
  colorToken = "MANA",
  max = 1,
  forceContinuous = true,
}

local DEFINITIONS = {
  WARLOCK = {
    adapter = "POWER",
    resourceKey = "SOUL_SHARDS",
    name = "Soul Shards",
    category = "CLASS_RESOURCE",
    numericCues = true,
    powerType = Enum.PowerType.SoulShards,
    token = "SOUL_SHARDS",
    maxFromPowerType = Enum.PowerType.SoulShards,
    minRealMax = 2,
    -- Destruction counts tenths of a shard.
    powerDivisorBySpec = { [267] = 10 },
  },

  PALADIN = {
    resources = {
      {
        adapter = "POWER",
        resourceKey = "HOLY_POWER",
        name = "Holy Power",
        category = "CLASS_RESOURCE",
        numericCues = true,
        powerType = Enum.PowerType.HolyPower,
        token = "HOLY_POWER",
        maxFromPowerType = Enum.PowerType.HolyPower,
        minRealMax = 2,
      },
      {
        adapter = "AURA_STACKS",
        resourceKey = "SHINING_LIGHT",
        name = "Shining Light",
        category = "TRACKED_EFFECT",
        stackColorShift = false,
        applicationCountdownMax = 3,
        buffGlowSpellID = 327510,
        token = "SHINING_LIGHT",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        defaultColor = { 1.00, 0.82, 0.20, 1.00 },
        max = 2,
        auraSpellIDs = {
          182104,
        },
        forceContinuous = true,
        specIDs = {
          [66] = true,
        },
      },
    },
  },

  MONK = {
    bySpec = {
      [268] = {
        adapter = "STAGGER",
        resourceKey = "STAGGER",
        name = "Stagger",
        category = "CLASS_RESOURCE",
        behaviorDefaults = {
          useSeverityColors = true,
          showSeverityLabel = false,
          showPurifyPreview = false,
          purifyColor = { 1, 1, 1, 0.45 },
        },
        behaviorLimits = {
          yellowThreshold = { 0, 99, 30 },
          redThreshold = { 1, 100, 60 },
          fillCeiling = { 1, 500, 100 },
        },
        token = "STAGGER",
        max = 1,
        defaultColor = { 0.52, 1, 0.52, 1 },
      },
      [269] = {
        adapter = "POWER",
        resourceKey = "CHI",
        name = "Chi",
        category = "CLASS_RESOURCE",
        numericCues = true,
        powerType = Enum.PowerType.Chi,
        token = "CHI",
        maxFromPowerType = Enum.PowerType.Chi,
        minRealMax = 2,
      },
      [270] = {
        adapter = "SPELL_COUNT",
        resourceKey = "SHEILUNS_GIFT",
        name = "Sheilun's Gift",
        category = "TRACKED_EFFECT",
        stackColorShift = false,
        token = "SHEILUNS_GIFT",
        defaultColor = { 0.30, 0.85, 0.65, 1.00 },
        max = 10,
        maxAuraSpellID = 399497,
        castCountSpellID = 399491,
        cooldownCountSpellIDs = { 399491 },
        countDisplayName = "Sheilun's Gift display",
        countDisplayDescription = "Show cloud count on the Sheilun's Gift icon, the resource bar, both, or neither.",
        forceContinuous = true,
      },
    },
  },

  ROGUE = ns.Client.IsForever and COMBO_POINTS or ROGUE_COMBO_POINTS,

  DEMONHUNTER = {
    bySpec = {
      [581] = {
        adapter = ns.Client.IsRetail122 and "AURA_STACKS" or "SPELL_COUNT",
        resourceKey = "SOUL_FRAGMENTS_VENGEANCE",
        name = "Soul Fragments (Vengeance)",
        category = "CLASS_RESOURCE",
        auraSpellIDs = ns.Client.IsRetail122 and { 203981 } or nil,
        token = "SOUL_FRAGMENTS_VENGEANCE",
        colorToken = "FURY",
        max = 6,
        castCountSpellID = 228477,
        cooldownCountSpellIDs = { 228477, 247454 },
        countDisplayName = "Soul Fragment display",
        countDisplayDescription = "Track Soul Fragments on the Soul Cleave and Spirit Bomb icons, the resource bar, both, or neither.",
        forceContinuous = true,
      },
      [1480] = {
        adapter = "AURA_STACKS",
        resourceKey = "SOUL_FRAGMENTS_DEVOURER",
        name = "Soul Fragments (Devourer)",
        category = "TRACKED_EFFECT",
        token = "SOUL_FRAGMENTS",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        colorToken = "FURY",
        max = 50,
        knownMaxSpellID = 1247534,
        maxWhenKnown = 35,
        maxWhenUnknown = 50,
        auraSpellIDs = {
          1225789,
          1227702,
        },
        forceContinuous = true,
      },
    },
  },

  DRUID = {
    byForm = {
      [0] = {
        bySpec = {
          [102] = ALTERNATE_MANA,
        },
      },
      [DRUID_BEAR_FORM] = {
        bySpec = {
          [104] = {
            adapter = "AURA_STACKS",
            resourceKey = "IRONFUR",
            name = "Ironfur",
            category = "TRACKED_EFFECT",
            behaviorDefaults = { fillMode = "DURATION" },
            behaviorLimits = { stackCeiling = { 1, 50, 10 } },
            configurableMaximum = true,
            token = "IRONFUR",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            defaultColor = { 0.70, 0.55, 0.30, 1 },
            max = 10,
            auraSpellIDs = { 192081 },
            forceContinuous = true,
            defaultEnabled = false,
          },
        },
      },
      [DRUID_CAT_FORM] = COMBO_POINTS,
      [DRUID_MOONKIN_FORM_1] = ALTERNATE_MANA,
      [DRUID_MOONKIN_FORM_2] = ALTERNATE_MANA,
    },
  },

  MAGE = {
    bySpec = {
      [62] = {
        resources = {
          {
            adapter = "POWER",
            resourceKey = "ARCANE_CHARGES",
            name = "Arcane Charges",
            category = "CLASS_RESOURCE",
            numericCues = true,
            powerType = Enum.PowerType.ArcaneCharges,
            token = "ARCANE_CHARGES",
            maxFromPowerType = Enum.PowerType.ArcaneCharges,
            minRealMax = 2,
          },
          {
            adapter = "AURA_STACKS",
            resourceKey = "ARCANE_SALVO",
            name = "Arcane Salvo",
            category = "TRACKED_EFFECT",
            buffGlowSpellID = 1223797,
            token = "ARCANE_SALVO",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            colorToken = "MANA",
            max = 20,
            knownMaxSpellID = 1260616,
            maxWhenKnown = 25,
            maxWhenUnknown = 20,
            auraSpellIDs = {
              1242974,
            },
            castCountSpellID = 44425,
            cooldownCountSpellIDs = { 44425 },
            countDisplayName = "Arcane Salvo display",
            countDisplayDescription = "Show Arcane Salvo stacks on the Arcane Barrage icon, the resource bar, both, or neither.",
            forceContinuous = true,
          },
        },
      },
      [64] = {
        resources = {
          {
            adapter = "AURA_STACKS",
            resourceKey = "ICICLES",
            name = "Icicles",
            category = "TRACKED_EFFECT",
            token = "ICICLES",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            colorToken = "MANA",
            max = 5,
            maxAuraSpellID = 205473,
            auraSpellIDs = {
              205473,
            },
          },
          {
            adapter = "AURA_STACKS",
            resourceKey = "FREEZING",
            name = "Freezing",
            category = "TRACKED_EFFECT",
            buffGlowSpellID = 1247730,
            token = "FREEZING",
            unit = "target",
            filter = "HARMFUL|PLAYER",
            defaultColor = { 0.35, 0.75, 1.00, 1.00 },
            max = 20,
            maxAuraSpellID = 1221389,
            auraSpellIDs = {
              1221389,
            },
          },
          {
            adapter = "AURA_STACKS",
            resourceKey = "FINGERS_OF_FROST",
            name = "Fingers of Frost",
            category = "TRACKED_EFFECT",
            token = "FINGERS_OF_FROST",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            defaultColor = { 0.45, 0.80, 1.00, 1.00 },
            max = 2,
            maxAuraSpellID = 44544,
            auraSpellIDs = { 44544 },
            castCountSpellID = 30455,
            cooldownCountSpellIDs = { 30455 },
            countDisplayName = "Fingers of Frost display",
            countDisplayDescription = "Show Fingers of Frost charges on the Ice Lance icon, the resource bar, both, or neither.",
            forceContinuous = true,
          },
        },
      },
    },
  },

  HUNTER = {
    bySpec = {
      [255] = {
        adapter = "AURA_STACKS",
        resourceKey = "TIP_OF_THE_SPEAR",
        name = "Tip of the Spear",
        category = "TRACKED_EFFECT",
        token = "TIP_OF_THE_SPEAR",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        defaultColor = { 0.4235, 0.7373, 0.1569, 1.00 },
        max = 3,
        maxAuraSpellID = 260286,
        auraSpellIDs = {
          260286,
        },
      },
    },
  },

  PRIEST = {
    bySpec = {
      [257] = {
        adapter = "AURA_STACKS",
        resourceKey = "LIGHTWEAVER",
        name = "Lightweaver",
        category = "TRACKED_EFFECT",
        token = "LIGHTWEAVER",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        defaultColor = { 1.00, 0.90, 0.55, 1.00 },
        max = 4,
        maxAuraSpellID = 390993,
        auraSpellIDs = { 390993 },
        castCountSpellID = 596,
        cooldownCountSpellIDs = { 596 },
        countDisplayName = "Lightweaver display",
        countDisplayDescription = "Show Lightweaver charges on the Prayer of Healing icon, the resource bar, both, or neither.",
        forceContinuous = true,
      },
      [258] = {
        resources = {
          ALTERNATE_MANA,
          {
            adapter = "AURA_STACKS",
            resourceKey = "VOID_VOLLEY",
            name = "Void Volley",
            category = "TRACKED_EFFECT",
            defaultVisibilityMode = "ACTIVE",
            behaviorDefaults = {
              autoMaximum = true,
              showTimer = true,
              timerPosition = "BELOW",
              timerBorderSize = 1,
              timerBorderColor = { 0.20, 0.20, 0.24, 1 },
              timerColor = { 0.90, 0.75, 1, 1 },
              showTimerText = true,
              timerTextPosition = "RIGHT",
            },
            behaviorLimits = {
              stackCeiling = { 1, 10, 5 },
              timerHeight = { 1, 20, 5 },
              timerTextSize = { 6, 32, 10 },
            },
            configurableMaximum = true,
            token = "VOID_VOLLEY",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            defaultColor = { 0.55, 0.30, 0.95, 1.00 },
            max = 3,
            -- Improved Voidform adds two uses before 12.2.
            knownMaxSpellID = 341240,
            maxWhenKnown = ns.Client.IsRetail122 and 3 or 5,
            maxWhenUnknown = 3,
            maximumApplications = 10,
            auraSpellIDs = { 1242171, 1279437 },
            timerSpellIDs = { [194249] = true },
            -- Aura state is secret in combat; the spell overrides these auras apply are not.
            activeOverride = { spellID = 228260, overrideSpellID = 1242173 },
            timerOverride = { spellID = 232698, overrideSpellID = 194249 },
            forceContinuous = true,
          },
        },
      },
    },
  },

  SHAMAN = {
    bySpec = {
      [262] = ALTERNATE_MANA,
      [263] = {
        resources = {
          {
            adapter = "AURA_STACKS",
            resourceKey = "MAELSTROM_WEAPON",
            name = "Maelstrom Weapon",
            category = "TRACKED_EFFECT",
            behaviorDefaults = {
              fiveBarStyle = false,
              overflowColor = { 1, 0.6, 0.2, 1 },
            },
            token = "MAELSTROM_WEAPON",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            colorToken = "MAELSTROM",
            max = 10,
            maxAuraSpellID = 344179,
            auraSpellIDs = { 344179 },
          },
          {
            adapter = "AURA_STACKS",
            resourceKey = "HAILSTORM",
            name = "Hailstorm",
            category = "TRACKED_EFFECT",
            token = "HAILSTORM",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            defaultColor = { 0.45, 0.80, 1.00, 1.00 },
            max = 5,
            maxAuraSpellID = 334196,
            auraSpellIDs = { 334196 },
            castCountSpellID = 196840,
            cooldownCountSpellIDs = { 196840 },
            countDisplayName = "Hailstorm display",
            countDisplayDescription = "Show Hailstorm stacks on the Frost Shock icon, the resource bar, both, or neither.",
            forceContinuous = true,
          },
          {
            adapter = "AURA_STACKS",
            resourceKey = "OVERFLOWING_MAELSTROM",
            name = "Overflowing Maelstrom",
            category = "TRACKED_EFFECT",
            token = "OVERFLOWING_MAELSTROM",
            unit = "player",
            filter = "HELPFUL|PLAYER",
            defaultColor = { 0.30, 0.85, 0.65, 1.00 },
            max = 20,
            maxAuraSpellID = 410681,
            auraSpellIDs = { 410681 },
            castCountSpellID = 8004,
            cooldownCountSpellIDs = { 8004, 1064 },
            countDisplayName = "Overflowing Maelstrom display",
            countDisplayDescription = "Show Overflowing Maelstrom stacks on the Healing Surge and Chain Heal icons, the resource bar, both, or neither.",
            forceContinuous = true,
          },
        },
      },
    },
  },

  EVOKER = {
    adapter = "ESSENCE",
    resourceKey = "ESSENCE",
    name = "Essence",
    category = "CLASS_RESOURCE",
    numericCues = true,
    segmentBackground = "NONE",
    timedSegments = true,
    fadeGlowDuration = 0.25,
    behaviorDefaults = {
      showRechargeTime = true,
      showReadyGlow = true,
    },
    powerType = Enum.PowerType.Essence,
    token = "ESSENCE",
    defaultColor = { 100 / 255, 173 / 255, 206 / 255, 1.00 },
    maxFromPowerType = Enum.PowerType.Essence,
    minRealMax = 2,
  },

  WARRIOR = {
    resources = {
      {
        legacySpecID = 71,
        adapter = ns.Client.IsRetail122 and "AURA_STACKS" or "SPELL_COUNT",
        resourceKey = "SWEEPING_STRIKES",
        name = "Sweeping Strikes",
        category = "TRACKED_EFFECT",
        stackColorShift = false,
        auraSpellIDs = ns.Client.IsRetail122 and { 260708 } or nil,
        token = "SWEEPING_STRIKES",
        defaultColor = { 0.78, 0.61, 0.43, 1.00 },
        max = 12,
        knownMaxSpellID = 1261049,
        maxWhenKnown = 18,
        maxWhenUnknown = 12,
        castCountSpellID = 260708,
        cooldownCountSpellIDs = { 260708 },
        countDisplayName = "Sweeping Strikes display",
        countDisplayDescription = "Show remaining Sweeping Strikes uses on its icon, the resource bar, both, or neither.",
        forceContinuous = true,
      },
      {
        legacySpecID = 72,
        adapter = "AURA_STACKS",
        resourceKey = "WHIRLWIND_STACKS",
        name = "Whirlwind stacks",
        category = "TRACKED_EFFECT",
        token = "WHIRLWIND_STACKS",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        defaultColor = { 0.78, 0.61, 0.43, 1 },
        max = 4,
        auraSpellIDs = { 85739 },
        forceContinuous = true,
        defaultEnabled = false,
      },
      {
        legacySpecID = 73,
        adapter = "AURA_STACKS",
        resourceKey = "IGNORE_PAIN",
        name = "Ignore Pain",
        category = "TRACKED_EFFECT",
        percentText = true,
        defaultDividers = false,
        token = "IGNORE_PAIN",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        defaultColor = { 0.85, 0.65, 0.20, 1 },
        max = 100,
        auraSpellIDs = { 190456 },
        forceContinuous = true,
        defaultEnabled = false,
      },
    },
  },

  DEATHKNIGHT = {
    resources = {
      {
        adapter = "RUNES",
        resourceKey = "RUNES",
        name = "Runes",
        category = "CLASS_RESOURCE",
        numericCues = true,
        segmentGap = 2,
        segmentBackground = "COLOR",
        timedSegments = true,
        fadeGlowDuration = 0.45,
        behaviorDefaults = {
          simpleRunes = false,
          customRechargeColor = false,
          rechargeColor = { 0.5, 0.5, 0.5, 1 },
          showRechargeTime = true,
          showQueuedRuneTime = false,
          showReadyGlow = true,
        },
        powerType = Enum.PowerType.RunicPower,
        token = "RUNIC_POWER",
        defaultColor = { 1, 0, 0, 1 },
        defaultColorBySpec = {
          [251] = { 0, 0.5, 1, 1 },
          [252] = { 0, 1, 0, 1 },
        },
        max = 6,
      },
      {
        adapter = "AURA_STACKS",
        resourceKey = "BONE_SHIELD",
        name = "Bone Shield",
        category = "TRACKED_EFFECT",
        token = "BONE_SHIELD",
        unit = "player",
        filter = "HELPFUL|PLAYER",
        defaultColor = { 0.85, 0.82, 0.70, 1.00 },
        max = 10,
        maxAuraSpellID = 195181,
        auraSpellIDs = { 195181 },
        castCountSpellID = 195182,
        cooldownCountSpellIDs = { 195182, 195292 },
        countDisplayName = "Bone Shield display",
        countDisplayDescription = "Track Bone Shield stacks on the Marrowrend and Death's Caress icons, the resource bar, both, or neither.",
        forceContinuous = true,
        specIDs = { [250] = true },
      },
    },
  },
}

local RESOURCE_DEFINITIONS_BY_CLASS = {}

local function IndexResourceDefinitions(entry, indexed)
  if entry.adapter then
    indexed[entry.resourceKey] = entry
    return
  end

  for _, branch in ipairs({ "resources", "bySpec", "byForm" }) do
    for _, definition in pairs(entry[branch] or {}) do
      IndexResourceDefinitions(definition, indexed)
    end
  end
end

for classToken, entry in pairs(DEFINITIONS) do
  local indexed = {}
  IndexResourceDefinitions(entry, indexed)
  RESOURCE_DEFINITIONS_BY_CLASS[classToken] = indexed
end

local function DefinitionContainsAlternatePower(entry)
  if entry.isAlternatePower == true then
    return true
  end

  for _, branch in ipairs({ "resources", "bySpec", "byForm" }) do
    for _, definition in pairs(entry[branch] or {}) do
      if DefinitionContainsAlternatePower(definition) then
        return true
      end
    end
  end

  return false
end

local PLAYER_CLASS = select(2, UnitClass("player"))
Secondary.PlayerClassHasAlternatePower = not ns.Client.IsForever
  and DefinitionContainsAlternatePower(DEFINITIONS[PLAYER_CLASS])

function Secondary:GetResourceDefinition(resourceKey)
  return RESOURCE_DEFINITIONS_BY_CLASS[PLAYER_CLASS][resourceKey]
end

local function GetPlayerSpecID()
  if ns.Client.IsForever then return nil end
  local specIndex = C_SpecializationInfo.GetSpecialization()
  if not specIndex then
    return nil
  end
  return C_SpecializationInfo.GetSpecializationInfo(specIndex)
end

Secondary.Specializations = {}
local SPECIALIZATIONS_BY_CLASS = {}
for classID = 1, GetNumClasses() do
  local classInfo = C_CreatureInfo.GetClassInfo(classID)
  if classInfo then
    local specs = {}
    SPECIALIZATIONS_BY_CLASS[classInfo.classFile] = specs
    for index = 1, C_SpecializationInfo.GetNumSpecializationsForClassID(classID) do
      local specID, name = GetSpecializationInfoForClassID(classID, index)
      local spec = { id = specID, name = name, classToken = classInfo.classFile }
      specs[#specs + 1] = spec
      Secondary.Specializations[#Secondary.Specializations + 1] = spec
    end
  end
end

local FOREVER_COMBO_POINTS = { COMBO_POINTS }

local function GetResolvedDefinitionCandidates()
  if ns.Client.IsForever then
    if PLAYER_CLASS == "ROGUE"
      or PLAYER_CLASS == "DRUID" and GetShapeshiftFormID() == DRUID_CAT_FORM
    then
      return FOREVER_COMBO_POINTS, FOREVER_CLASS_SETTINGS
    end
    return nil, FOREVER_CLASS_SETTINGS
  end
  local entry = DEFINITIONS[PLAYER_CLASS]
  local specID = GetPlayerSpecID()
  if not specID then return nil, nil end
  local resolvedEntry = entry

  if entry.byForm then
    resolvedEntry = entry.byForm[GetShapeshiftFormID() or 0]
  elseif entry.bySpec then
    resolvedEntry = entry.bySpec[specID]
  end

  if resolvedEntry and resolvedEntry.bySpec then
    resolvedEntry = resolvedEntry.bySpec[specID]
  end

  if not resolvedEntry then
    return nil, specID
  end

  if resolvedEntry.resources then
    return resolvedEntry.resources, specID
  end

  return { resolvedEntry }, specID
end

function Secondary:GetCooldownCountResourceKey(entry)
  if entry.settingsFamily ~= "cooldown" or not entry.identitySpellIDs then
    return nil
  end

  local candidates, specID = GetResolvedDefinitionCandidates()
  if not candidates then return nil end
  for index = 1, #candidates do
    local definition = candidates[index]
    local spellIDs = definition.cooldownCountSpellIDs
    if spellIDs and (not definition.specIDs or definition.specIDs[specID] == true) then
      for spellIndex = 1, #spellIDs do
        for identityIndex = 1, #entry.identitySpellIDs do
          if entry.identitySpellIDs[identityIndex] == spellIDs[spellIndex] then
            return definition.resourceKey, definition.castCountSpellID, definition
          end
        end
      end
    end
  end
end

function Secondary:GetResourceDisplayMode(resourceKey)
  local icons = ns.ResourceCounts:GetEnabled(resourceKey)
  local profile = ns.Addon.PRDDB.profile
  if profile.secondary.__puiSpecResourcesMigrated ~= true then self:NormalizeProfile(profile) end
  local bar = self:GetResourceSettings(profile, resourceKey).enabled ~= false
  if icons then return bar and "BOTH" or "ICONS" end
  return bar and "BAR" or "NONE"
end

function Secondary:SetResourceDisplayMode(resourceKey, mode)
  ns.ResourceCounts:SetEnabled(resourceKey, mode == "ICONS" or mode == "BOTH")
  local module = ns.Modules.PRD
  if module then
    module:SetSecondaryResourceEnabled(resourceKey, mode == "BAR" or mode == "BOTH")
  else
    local profile = ns.Addon.PRDDB.profile
    if profile.secondary.__puiSpecResourcesMigrated ~= true then self:NormalizeProfile(profile) end
    self:GetResourceSettings(profile, resourceKey).enabled = mode == "BAR" or mode == "BOTH"
  end
end

-- Forms with a resource of their own, in the order of the settings list.
local FORMS_WITH_OPTIONS = { DRUID_CAT_FORM, DRUID_BEAR_FORM }

local function AppendResourceOptions(options, entry, specID)
  if entry.adapter then
    if not entry.isAlternatePower and (not entry.specIDs or entry.specIDs[specID]) then
      options[#options + 1] = {
        key = entry.resourceKey, name = entry.name, category = entry.category, specID = specID,
      }
    end
  elseif entry.resources then
    for _, definition in ipairs(entry.resources) do
      AppendResourceOptions(options, definition, specID)
    end
  elseif entry.byForm then
    for _, form in ipairs(FORMS_WITH_OPTIONS) do
      AppendResourceOptions(options, entry.byForm[form], specID)
    end
  elseif entry.bySpec[specID] then
    AppendResourceOptions(options, entry.bySpec[specID], specID)
  end
end

local RESOURCE_OPTIONS_BY_SPEC = {}
local NO_RESOURCE_OPTIONS = {}
for classToken, specs in pairs(SPECIALIZATIONS_BY_CLASS) do
  local bySpec = {}
  RESOURCE_OPTIONS_BY_SPEC[classToken] = bySpec
  if DEFINITIONS[classToken] then
    for _, spec in ipairs(specs) do
      bySpec[spec.id] = {}
      AppendResourceOptions(bySpec[spec.id], DEFINITIONS[classToken], spec.id)
    end
  end
end

local FOREVER_COMBO_POINT_OPTIONS = {}
AppendResourceOptions(FOREVER_COMBO_POINT_OPTIONS, COMBO_POINTS, FOREVER_CLASS_SETTINGS)

function Secondary:GetResourceOptionsForClass(classToken, specID)
  if ns.Client.IsForever then
    if classToken == "ROGUE" or classToken == "DRUID" then
      return FOREVER_COMBO_POINT_OPTIONS
    end
    return NO_RESOURCE_OPTIONS
  end
  return RESOURCE_OPTIONS_BY_SPEC[classToken][specID or GetPlayerSpecID()] or NO_RESOURCE_OPTIONS
end

local function NormalizeBehavior(behavior, definition)
  if behavior.darkenPartial == nil then behavior.darkenPartial = false end
  for field, value in pairs(definition.behaviorDefaults or {}) do
    if behavior[field] == nil then
      behavior[field] = ns.Util.CopyValue(value)
    end
  end
  for field, limit in pairs(definition.behaviorLimits or {}) do
    behavior[field] = math.max(limit[1], math.min(limit[2], tonumber(behavior[field]) or limit[3]))
  end

  if definition.timedSegments then
    if behavior.completionAnimation ~= "FADE" and behavior.completionAnimation ~= "PULSE" then
      behavior.completionAnimation = "FADE"
    end
    if behavior.rechargeDirection ~= "LTR"
      and behavior.rechargeDirection ~= "RTL"
      and behavior.rechargeDirection ~= "TTB"
      and behavior.rechargeDirection ~= "BTT"
    then
      behavior.rechargeDirection = "LTR"
    end
  end
  if definition.adapter == "RUNES" then
    behavior.rechargeAnimation = nil
  elseif definition.adapter == "STAGGER" then
    behavior.redThreshold = math.max(behavior.redThreshold, behavior.yellowThreshold)
  end
end

function Secondary:GetResourceSettings(profile, resourceKey, classToken, specID)
  local secondary = profile.secondary
  classToken = classToken or PLAYER_CLASS
  specID = specID or (ns.Client.IsForever and FOREVER_CLASS_SETTINGS or GetPlayerSpecID())
  if not specID then return nil end
  local classSettings = secondary.resourceSettings[classToken]
  if not classSettings then
    classSettings = {}
    secondary.resourceSettings[classToken] = classSettings
  end

  local specSettings = classSettings[specID]
  if not specSettings then
    specSettings = {}
    classSettings[specID] = specSettings
  end
  local settings = specSettings[resourceKey]
  if not settings then
    settings = {}
    specSettings[resourceKey] = settings
  end

  local definition = RESOURCE_DEFINITIONS_BY_CLASS[classToken][resourceKey]
  if settings.enabled == nil then
    settings.enabled = definition.defaultEnabled ~= false
      and (not definition.legacySpecID or definition.legacySpecID == specID)
  end
  if settings.visibilityMode == nil then
    settings.visibilityMode = definition.defaultVisibilityMode or "ALWAYS"
  end

  settings.behavior = settings.behavior or {}
  NormalizeBehavior(settings.behavior, definition)

  if settings.detached == nil then settings.detached = secondary.detached == true end
  settings.useSharedAppearance = nil
  if settings.height == nil then settings.height = secondary.height end
  if settings.width == nil then settings.width = secondary.width or profile.size.width end
  if settings.perSegment == nil then
    settings.perSegment = (ns.Client.IsForever and resourceKey == "COMBO_POINTS") or secondary.perSegment == true
  end
  if settings.texture == nil then settings.texture = secondary.texture end
  if settings.useCustomColor == nil then settings.useCustomColor = secondary.useCustomColor == true end
  if settings.useBlizzardPowerColor == nil then settings.useBlizzardPowerColor = secondary.useBlizzardPowerColor ~= false end
  if settings.useClassColor == nil then settings.useClassColor = secondary.useClassColor == true end
  if settings.customColor == nil then settings.customColor = CopyColor(secondary.customColor) end

  settings.style = settings.style or {}
  local secondaryStyle = secondary.style
  if settings.style.borderSize == nil then settings.style.borderSize = secondaryStyle.borderSize end
  if settings.style.borderColor == nil then settings.style.borderColor = CopyColor(secondaryStyle.borderColor) end
  if settings.style.bgColor == nil then settings.style.bgColor = CopyColor(secondaryStyle.bgColor) end

  settings.text = settings.text or {}
  local secondaryText = profile.text.secondary
  if settings.text.mode == nil then
    settings.text.mode = definition.percentText and "PCT" or secondaryText.mode
  end
  if settings.text.showNumber == nil then settings.text.showNumber = secondaryText.showNumber ~= false end
  if settings.text.size == nil then settings.text.size = secondaryText.size end
  if settings.text.flags == nil then settings.text.flags = secondaryText.flags end
  if settings.text.font == nil then settings.text.font = secondaryText.font or profile.appearance.text.font end
  if settings.text.useGlobalFont == nil then settings.text.useGlobalFont = secondaryText.useGlobalFont ~= false end

  settings.anchor = settings.anchor or {}
  if settings.anchor.point == nil then settings.anchor.point = "CENTER" end
  if settings.anchor.x == nil then settings.anchor.x = secondary.anchor.x end
  if settings.anchor.y == nil then
    settings.anchor.y = secondary.anchor.y
  end

  if settings.inactiveAlpha == nil then settings.inactiveAlpha = secondary.inactiveAlpha end
  if settings.showDividers == nil then
    settings.showDividers = definition.defaultDividers ~= false and secondary.showDividers ~= false
  end
  if settings.stackTickValues == nil then settings.stackTickValues = "ALL" end
  if settings.dividerSize == nil then settings.dividerSize = secondary.dividerSize end
  if settings.dividerColor == nil then settings.dividerColor = CopyColor(secondary.dividerColor) end
  if settings.showSpellIcon == nil then settings.showSpellIcon = false end
  if settings.iconGap == nil then settings.iconGap = 2 end
  if definition.applicationCountdownMax and settings.showApplicationsRemaining == nil then
    settings.showApplicationsRemaining = false
  end
  if definition.stackColorShift == false then
    settings.stackColorThresholds = nil
  end

  settings.cues = settings.cues or {}
  local cues = settings.cues
  if cues.desaturateMode == nil then cues.desaturateMode = "NONE" end
  if cues.desaturateThreshold == nil then cues.desaturateThreshold = 0 end
  if cues.glowMode == nil then cues.glowMode = "NONE" end
  if cues.glowThreshold == nil then cues.glowThreshold = 0 end
  if cues.glowType == nil then cues.glowType = "PIXEL" end
  if cues.glowColor == nil then cues.glowColor = { 1, 0.82, 0, 1 } end
  if cues.buffGlowSpellID == nil then cues.buffGlowSpellID = definition.buffGlowSpellID or 0 end
  if cues.buffGlowEnabled == nil then
    cues.buffGlowEnabled = cues.buffGlowSpellID > 0
  end
  cues.buffGlowType = nil
  if cues.buffGlowStyle == nil then cues.buffGlowStyle = "PIXEL" end
  if cues.buffGlowColor == nil then cues.buffGlowColor = { 0.25, 0.75, 1, 1 } end

  return settings
end

local function CopyMissingResourceSettings(target, source)
  for key, value in pairs(source) do
    if type(value) == "table" then
      if target[key] == nil then target[key] = {} end
      if type(target[key]) == "table" then
        CopyMissingResourceSettings(target[key], value)
      end
    elseif target[key] == nil then
      target[key] = value
    end
  end
end

function Secondary:NormalizeProfile(profile)
  if ns.Client.IsForever then return end
  local secondary = profile.secondary
  local migrating = secondary.__puiSpecResourcesMigrated ~= true
  local allSettings = secondary.resourceSettings
  for classToken, definitions in pairs(RESOURCE_DEFINITIONS_BY_CLASS) do
    local classSettings = allSettings[classToken] or {}
    allSettings[classToken] = classSettings
    for _, spec in ipairs(SPECIALIZATIONS_BY_CLASS[classToken]) do
      local specSettings = classSettings[spec.id] or {}
      classSettings[spec.id] = specSettings
      for resourceKey, definition in pairs(definitions) do
        local settings = specSettings[resourceKey] or {}
        specSettings[resourceKey] = settings
        if migrating then
          local hadEnabled = settings.enabled ~= nil
          if classSettings[resourceKey] then
            CopyMissingResourceSettings(settings, classSettings[resourceKey])
          end
          if allSettings[resourceKey] then
            CopyMissingResourceSettings(settings, allSettings[resourceKey])
          end
          if not hadEnabled then
            if definition.isAlternatePower ~= true and secondary.enabled == false then
              settings.enabled = false
            elseif definition.legacySpecID and definition.legacySpecID ~= spec.id then
              settings.enabled = false
            elseif settings.enabled == nil and secondary.resourceEnabled then
              settings.enabled = secondary.resourceEnabled[resourceKey]
            end
          end
          if settings.visibilityMode == nil then
            settings.visibilityMode = secondary.visibilityMode
          end
        end
        self:GetResourceSettings(profile, resourceKey, classToken, spec.id)
      end
    end
    if migrating then
      for resourceKey in pairs(definitions) do classSettings[resourceKey] = nil end
    end
  end

  if migrating then
    -- Copy every class/spec before retiring shared settings from existing profiles.
    for _, definitions in pairs(RESOURCE_DEFINITIONS_BY_CLASS) do
      for resourceKey in pairs(definitions) do
        allSettings[resourceKey] = nil
        if secondary.resourceEnabled then secondary.resourceEnabled[resourceKey] = nil end
      end
    end
    if secondary.resourceEnabled and not next(secondary.resourceEnabled) then
      secondary.resourceEnabled = nil
    end
    secondary.enabled = nil
    secondary.visibilityMode = nil
    secondary.__puiClassResourcesMigrated = nil
    secondary.__puiSpecResourcesMigrated = true
  end
end

function Secondary:ResourceSupportsNumericCues(resourceKey)
  return self:GetResourceDefinition(resourceKey).numericCues == true
end

function Secondary:ResourceSupportsStackColorShifts(resourceKey)
  return self:GetResourceDefinition(resourceKey).stackColorShift ~= false
end

function Secondary:GetApplicationCountdownMax(resourceKey)
  return self:GetResourceDefinition(resourceKey).applicationCountdownMax
end

Secondary.GetPlayerSpecialization = GetPlayerSpecID
Secondary.GetResolvedDefinitionCandidates = GetResolvedDefinitionCandidates
