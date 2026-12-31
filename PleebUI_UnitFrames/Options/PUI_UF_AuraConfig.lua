local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local AuraFilters = ns.UFAuraFilters
local P = ns.Pleebug:DropIn({})
local InlineGroup = OptionsUtil.InlineGroup
local Config = ns.UFConfig
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES
local UFCB_BlockCombat = Config.BlockCombat
local UFCB_GetGroupedModule = Config.GetGroupedModule
local UFCB_GetGroupedDB = Config.GetGroupedDB
local UFCB_RefreshGroupedTestPreview = Config.RefreshGroupedTestPreview
local UFCB_RefreshUFAuras = Config.RefreshUFAuras
local UFCB_BuildFixedGroup = OptionsUtil.FixedGroup
local UFCB_NewBuilder = Config.NewBuilder

local UFCB_AURA_GROWTH_X_VALUES = {
  LEFT = "Left",
  RIGHT = "Right",
}

local UFCB_AURA_GROWTH_Y_VALUES = {
  UP = "Up",
  DOWN = "Down",
}

local UFCB_AURA_SORT_DIRECTION_VALUES = {
  ASCENDING = "Ascending",
  DESCENDING = "Descending",
}

local UFCB_AURA_SORT_METHOD_VALUES = {
  TIME_REMAINING = "Time Remaining",
  DURATION = "Duration",
  NAME = "Name",
  INDEX = "Index",
  PLAYER = "Player",
}

local UFCB_NEW_AURA_TYPE_VALUES = {
  HELPFUL = "Buff",
  HARMFUL = "Debuff",
}

local UFCB_SHOW_AS_VALUES = {
  ICON = "Icon",
  BAR = "Bar",
  GLOW = "Frame glow",
  HEALTH = "Health bar color",
}

local UFCB_SHOW_AS_SORTING = { "ICON", "BAR", "GLOW", "HEALTH" }

local UFCB_SHOW_AS_DESCRIPTIONS = {
  ICON = "The spell icon with its time and stacks.",
  BAR = "A bar that runs down with the time left.",
  GLOW = "A glow around the whole frame while the aura is active.",
  HEALTH = "Colors the health bar while the aura is active.",
}

local UFCB_CUSTOM_AURA_FILTER_MODE_VALUES = {
  NONE = "Disabled",
  WHITELIST = "Only show listed spells",
  BLACKLIST = "Hide listed spells",
  BOTH = "Use both lists",
}

local UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES = {
  DEFAULT = "All buffs",
  RAID = "Buffs you can cast",
  RAID_IN_COMBAT = "Raid frame buffs in combat",
  CROWD_CONTROL = "Crowd control",
  BIG_DEFENSIVE = "Big defensive",
  EXTERNAL_DEFENSIVE = "External defensive",
  RAID_PLAYER_DISPELLABLE = "Your group can remove",
  DISPELLABLE = "Can be removed",
  IMPORTANT = "Important",
  CANCELABLE = "You can cancel",
}

local UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES = {
  DEFAULT = "All debuffs",
  RAID = "You can dispel",
  RAID_IN_COMBAT = "Raid frame debuffs in combat",
  CROWD_CONTROL = "Crowd control",
  RAID_PLAYER_DISPELLABLE = "Your group can dispel",
  DISPELLABLE = "Can be dispelled",
}

local UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS = {
  HELPFUL = {
    DEFAULT = "Every buff.",
    RAID = "Buffs that you can cast yourself.",
    RAID_IN_COMBAT = "Buffs that Blizzard shows on raid frames in combat. Turn on Cast by me to see your own HoTs.",
    CROWD_CONTROL = "Stuns, fears, silences, slows and other crowd control.",
    BIG_DEFENSIVE = "Major defensive cooldowns.",
    EXTERNAL_DEFENSIVE = "Defensive cooldowns cast on someone else.",
    RAID_PLAYER_DISPELLABLE = "Buffs that someone in your group can purge or steal.",
    DISPELLABLE = "Buffs that can be dispelled, purged or stolen, even if nobody in your group can do it.",
    IMPORTANT = "Buffs that Blizzard marks as important, such as the ones on enemy nameplates.",
    CANCELABLE = "Buffs that you can cancel yourself.",
  },
  HARMFUL = {
    DEFAULT = "Every debuff.",
    RAID = "Debuffs that you can dispel.",
    RAID_IN_COMBAT = "Debuffs that Blizzard shows on raid frames in combat.",
    CROWD_CONTROL = "Stuns, fears, silences, slows and other crowd control.",
    RAID_PLAYER_DISPELLABLE = "Debuffs that someone in your group can dispel.",
    DISPELLABLE = "Debuffs that can be dispelled, even if nobody in your group can do it.",
  },
}

local function UFCB_BuildAuraGeneralArgs(options)
  local function TooltipToggle(key, name)
    return options:Toggle(key, { name = name, default = true })
  end

  return {
    tooltips = options:Toggle("tooltips", {
      name = "Show aura tooltips",
      desc = "Shows a tooltip when you point at an aura icon. Tooltips stay hidden if unit frame tooltips are turned off.",
      order = 2, default = true,
    }),
    tooltipKinds = {
      type = "group",
      name = "Show tooltips for",
      inline = true,
      order = 3,
      disabled = options:Condition(function(auras) return auras.tooltips == false end),
      args = {
        buffTooltips = TooltipToggle("buffTooltips", "Buffs"),
        debuffTooltips = TooltipToggle("debuffTooltips", "Debuffs"),
      },
    },
    clickThrough = options:Toggle("clickThrough", {
      name = "Click through icons",
      desc = "Clicks go to the unit frame under the icons.",
      order = 4,
    }),
    spacing = options:Range("spacing", { name = "Spacing", order = 5, min = 0, max = 20, default = 2 }),
    showAuraSpellIDs = OptionsUtil.CustomRows:Toggle("showAuraSpellIDs", {
      name = "Always show spell IDs in aura tooltips",
      desc = "Spell IDs always show while this window is open. Turn this on to keep them after you close it.",
      order = 6,
      read = function()
        local quality = Addon.db.profile.quality
        return quality and quality.showAuraSpellIDs
      end,
      write = function(_, value)
        local profile = Addon.db.profile
        profile.quality = profile.quality or {}
        profile.quality.showAuraSpellIDs = value
        ns.AuraTooltipSettings.ApplyPreference(value)
      end,
    }),
  }
end

local AURA_EDITOR_PARENT_UNITS = {
  pet = "player",
  targettarget = "target",
  focustarget = "focus",
}

local function UFCB_CreateCustomAuraEditor(getAuras, refresh, fixedDisplayID, unitKey, defaultAuras)
  local editor = {
    fixedDisplayID = fixedDisplayID,
    unitKey = unitKey,
    defaultAuras = defaultAuras,
  }

  function editor:GetDisplays()
    return AuraFilters.NormalizeDisplays(getAuras())
  end

  function editor:GetSelectedID()
    local auras = getAuras()
    local displays = self:GetDisplays()
    if self.fixedDisplayID then
      return displays[self.fixedDisplayID] and self.fixedDisplayID or nil
    end

    local selectedID = auras.selectedCustomDisplayID
    if selectedID and displays[selectedID] then
      return selectedID
    end

    selectedID = AuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_BUFF

    auras.selectedCustomDisplayID = selectedID
    return selectedID
  end

  function editor:GetSelectedDisplay()
    local displays = self:GetDisplays()
    local selectedID = self:GetSelectedID()
    return selectedID and displays[selectedID]
  end

  function editor:SyncSelection()
    local display = self:GetSelectedDisplay()
    if display then
      getAuras().selectedCustomDisplayID = display.id
    end
  end

  function editor:GetDisplayPath(displayID)
    local parentKey = AURA_EDITOR_PARENT_UNITS[self.unitKey]
    local path = parentKey and { "unitframes", parentKey, self.unitKey, "auras", "customDisplays" }
      or { "unitframes", self.unitKey, "auras", "customDisplays" }
    local display = self:GetDisplays()[displayID]

    if display and display.builtInKey == "DEFAULT_BUFF" then
      path[#path + 1] = "buffs"
    elseif display and display.builtInKey == "DEFENSIVES_EXTERNALS" then
      path[#path + 1] = "defensives"
    elseif display and display.builtInKey == "IMPORTANT_BUFFS" then
      path[#path + 1] = "important"
    elseif display and display.builtInKey == "DEFAULT_DEBUFF" then
      path[#path + 1] = "debuffs"
    else
      path[#path + 1] = "display_" .. tostring(displayID)
    end

    return path
  end

  function editor:Refresh(rebuildOptions, targetPath, changeType, displayID)
    ns.UFPreview.RefreshAuraManagerPreview()

    if self.runtimeRefreshTimer then
      self.runtimeRefreshTimer:Cancel()
      self.runtimeRefreshTimer = nil
    end

    local request = {
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = changeType,
    }

    if rebuildOptions then
      refresh(request)
      Addon:NotifyOptionsTreeChanged("unitframes", targetPath or ns._PUIActiveOptionsPath)
      return
    end

    self.runtimeRefreshTimer = C_Timer.NewTimer(0.15, function()
      self.runtimeRefreshTimer = nil
      refresh(request)
    end)
  end

  function editor:GetOrderedDisplays(auraType, includeProtected)
    local output = {}

    for _, display in ipairs(AuraFilters.GetSortedDisplays(self:GetDisplays())) do
      if display.auraType == auraType and (includeProtected or not display.protected) then
        output[#output + 1] = display
      end
    end

    return output
  end

  function editor:ReindexCategory(auraType)
    local baseOrder = auraType == "HARMFUL" and 1200 or 300

    for index, display in ipairs(self:GetOrderedDisplays(auraType, false)) do
      display.order = baseOrder + (index * 10)
    end
  end

  -- rebuildTab also rebuilds the options and opens that tab of the display.
  function editor:CommitDisplay(display, changeType, rebuildTab)
    AuraFilters.NormalizeDisplay(display, display.id)
    self:SyncSelection()

    local targetPath
    if rebuildTab then
      targetPath = self:GetDisplayPath(display.id)
      targetPath[#targetPath + 1] = rebuildTab
    end

    self:Refresh(rebuildTab ~= nil, targetPath, changeType, display.id)
  end

  -- With a spell ID it shows that one spell, otherwise it is a group that shows several auras.
  function editor:CreateDisplay(auraType, spellID, showAs)
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local ordered = self:GetOrderedDisplays(auraType, false)
    local displays = self:GetDisplays()
    local id = auras.nextCustomDisplayID or 1

    while displays[id] do
      id = id + 1
    end

    local baseOrder = auraType == "HARMFUL" and 1200 or 300
    local display = AuraFilters.CreateDisplay(id)

    display.auraType = auraType
    display.order = (ordered[#ordered] and ordered[#ordered].order or baseOrder) + 10

    if spellID then
      display.displayType = "slot"
      display.name = C_Spell.GetSpellName(spellID)
      display.spellFilterMode = "WHITELIST"
      display.includeSpellIDs = { [spellID] = true }
      display.maxIcons = 1

      if showAs ~= "ICON" then
        display.showAs = showAs
      end
      if showAs == "BAR" then
        display.anchorPoint = "BOTTOMLEFT"
        display.relativePoint = "BOTTOMLEFT"
      end
    end

    displays[id] = AuraFilters.NormalizeDisplay(display, id)
    auras.nextCustomDisplayID = id + 1
    auras.selectedCustomDisplayID = id

    self:ReindexCategory(auraType)

    local targetPath = self:GetDisplayPath(id)
    targetPath[#targetPath + 1] = spellID and "look" or "show"
    self:Refresh(true, targetPath, "topology", id)
  end

  function editor:DeleteSelectedDisplay()
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local displays = self:GetDisplays()
    local selectedID = self:GetSelectedID()
    local display = selectedID and displays[selectedID]
    if not display or display.protected then
      return
    end

    local auraType = display.auraType
    local remainingDisplays = {}

    for id, candidate in pairs(displays) do
      if id ~= selectedID then
        remainingDisplays[id] = candidate
      end
    end

    auras.customDisplays = remainingDisplays
    auras.selectedCustomDisplayID = nil
    self:ReindexCategory(auraType)

    local builtInIDs = AuraFilters.BUILT_IN_DISPLAY_IDS
    local replacementID = auraType == "HARMFUL"
      and builtInIDs.DEFAULT_DEBUFF
      or builtInIDs.DEFAULT_BUFF

    auras.selectedCustomDisplayID = replacementID
    self:Refresh(true, self:GetDisplayPath(replacementID), "topology", selectedID)
  end

  function editor:ResetSelectedDisplay()
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local display = self:GetSelectedDisplay()

    if not display or not display.protected then
      return
    end

    local displayID = display.id

    if AuraFilters.ResetBuiltInDisplay(auras, display.builtInKey, self.defaultAuras) then
      self:Refresh(true, self:GetDisplayPath(displayID), "topology", displayID)
    end
  end

  return editor
end

-- What a change to an aura display affects. rebuildTab also rebuilds the options and opens that tab.
local AURA_STATE_CHANGE = { type = "state" }
local AURA_FILTER_CHANGE = { type = "filter" }
local AURA_FILTER_PAGE_CHANGE = { type = "filter", rebuildTab = "show" }
local AURA_LAYOUT_CHANGE = { type = "layout" }
local AURA_LOOK_CHANGE = { type = "appearance" }
local AURA_SORT_CHANGE = { type = "sort" }
local AURA_NAME_CHANGE = { type = "display", rebuildTab = "show" }

local function UFCB_IsShownAs(...)
  local looks = { ... }
  return function(settings)
    return tContains(looks, AuraFilters.GetShowAs(settings))
  end
end

local function UFCB_Not(condition)
  return function(settings)
    return not condition(settings)
  end
end

local UFCB_IsIcon = UFCB_IsShownAs("ICON")
local UFCB_IsBar = UFCB_IsShownAs("BAR")
local UFCB_IsIconOrBar = UFCB_IsShownAs("ICON", "BAR")

local function UFCB_HasBarText(key)
  return function(settings)
    return UFCB_IsIcon(settings) or UFCB_IsBar(settings) and AuraFilters.GetLookSetting(settings, key)
  end
end

-- Appearance settings that other aura displays share. One entry per group on the Look tab.
local AURA_APPEARANCE_GROUPS = {
  {
    group = "duration", title = "Duration text", key = "durationTextSize", name = "Font size", min = 6, max = 32,
    IsUsed = UFCB_HasBarText("barShowTime"),
  },
  {
    group = "stacks", title = "Stack text", key = "stackTextSize", name = "Font size", min = 6, max = 32,
    IsUsed = UFCB_HasBarText("barShowStacks"),
  },
  { group = "border", title = "Border", key = "borderSize", name = "Thickness", min = 0, max = 8, IsUsed = UFCB_IsIconOrBar },
  { group = "tooltips", title = "Tooltips", key = "tooltips", name = "Show tooltips", IsUsed = UFCB_IsIconOrBar },
  { group = "swipe", title = "Cooldown swipe", key = "disableSwipe", name = "Hide swipe", IsUsed = UFCB_IsIcon },
  { group = "countdown", title = "Countdown", key = "disableCountdownText", name = "Hide countdown", IsUsed = UFCB_IsIcon },
  {
    group = "refreshGlow", title = "Refresh glow", key = "refreshGlow", name = "Glow when it can be refreshed",
    desc = "The icon or bar glows when you can cast the spell again without losing time. Not every buff or debuff has this window.",
    IsUsed = UFCB_IsIconOrBar,
  },
}

local function UFCB_BuildAuraFilterArgs(options, display, builtInKey, isSlot, unitKey)
  local isHarmful = display.auraType == "HARMFUL"
  local isDefaultDebuff = builtInKey == "DEFAULT_DEBUFF"
  local isCustomGroup = not isSlot and not isDefaultDebuff

  local function Toggle(key, option)
    option.refresh = AURA_FILTER_CHANGE
    return options:Toggle(key, option)
  end

  -- Boss auras and boss or role auras exclude each other.
  local function BossToggle(key, otherKey, name, order)
    return Toggle(key, {
      name = name, order = order,
      write = function(settings, value)
        settings[key] = value
        if value then settings[otherKey] = false end
      end,
    })
  end

  local args = {
    onlyPlayer = Toggle("onlyPlayer", {
      name = isHarmful and "Applied by me" or "Cast by me",
      desc = isHarmful and "Show only debuffs applied by you, your pet, or your vehicle."
        or "Show only buffs cast by you, your pet, or your vehicle.",
      order = 2,
    }),
    maxDuration = options:Range("maxDuration", {
      name = "Maximum duration", desc = "Only shows auras that last this many seconds or less. Set to 0 to show all.",
      order = 5, min = 0, max = 10800, refresh = AURA_FILTER_CHANGE,
    }),
  }

  if not isSlot then
    args.hidePermanent = Toggle("hidePermanent", { name = "Hide permanent auras", order = 6 })
    if isHarmful then
      args.hideSated = Toggle("hideSated", { name = "Hide Sated", desc = "Hides Sated and the other debuffs that block a new Bloodlust.", order = 8 })
    else
      args.hideRaidBuff = Toggle("hideRaidBuff", {
        name = "Hide raid buff", desc = "Hides the raid buff of your own class.", order = 7,
      })
      if builtInKey == "DEFAULT_BUFF" and (unitKey == "party" or unitKey == "raid") then
        args.hideDefensives = Toggle("hideDefensives", {
          name = "Hide defensives",
          desc = "Leaves defensives and externals out of this group, so they only show in Defensives and externals.",
          order = 9,
        })
      end
    end
  end

  if isCustomGroup then
    local descriptions = UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS[display.auraType]

    args.filterPreset = options:Select("filterPreset", {
      name = "Show", order = 1, refresh = AURA_FILTER_CHANGE,
      desc = function(settings) return descriptions[settings.filterPreset] end,
      values = isHarmful and UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES or UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES,
    })
    args.filterGuide = {
      type = "description",
      name = function()
        return descriptions[options:GetValue("filterPreset")]
          .. "\n\nThe options below hide more of these. To show another kind of aura as well, use Add aura."
      end,
      order = 1.5,
      width = "full",
    }
    args.bossAura = BossToggle("bossAura", "bossOrRoleAura", "Only boss auras", 3)
    args.bossOrRoleAura = BossToggle("bossOrRoleAura", "bossAura", "Boss or role auras", 4)
  end

  return args
end

local function UFCB_BuildAuraSpellIDArgs(options, display, isSlot)
  local function SpellIDInput(key, option)
    option.width = "full"
    option.refresh = AURA_FILTER_CHANGE
    option.read = function(settings) return AuraFilters.SpellIDsToText(settings[key]) end
    option.write = function(settings, value) settings[key] = AuraFilters.NormalizeSpellIDs(value) end
    return options:Input(key, option)
  end

  local args = {}

  if display.auraType == "HARMFUL" then
    args.midnightWarning = {
      type = "description",
      name = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:16:16:0:0|t |cffffc107Midnight limitation:|r Blizzard checks debuff spell IDs itself. PleebUI can't see in combat whether an ID matches, so test it on a real target.",
      order = 1.5,
      width = "full",
    }
  end

  if isSlot then
    args.includeSpellIDs = SpellIDInput("includeSpellIDs", {
      name = "Spell ID", desc = "Point at an aura while this window is open to see its spell ID.", order = 2,
    })
    return args
  end

  args.mode = options:Select("spellFilterMode", {
    name = "Use spell list", order = 1, values = UFCB_CUSTOM_AURA_FILTER_MODE_VALUES, refresh = AURA_FILTER_PAGE_CHANGE,
  })
  args.includeSpellIDs = SpellIDInput("includeSpellIDs", {
    name = "Only show these spell IDs", desc = "Separate spell IDs with commas or spaces.", order = 2,
    disabled = function(settings)
      return settings.spellFilterMode ~= "WHITELIST" and settings.spellFilterMode ~= "BOTH"
    end,
  })
  args.excludeSpellIDs = SpellIDInput("excludeSpellIDs", {
    name = "Hide these spell IDs",
    desc = "Separate spell IDs with commas or spaces. A spell in both lists is hidden.",
    order = 3,
    disabled = function(settings)
      return settings.spellFilterMode ~= "BLACKLIST" and settings.spellFilterMode ~= "BOTH"
    end,
  })

  return args
end

local function UFCB_BuildAuraBlacklistArgs(options, unitKey)
  local unitLabel = unitKey == "boss" and "boss frames" or unitKey

  local function GetSpellValues(settings)
    local values = {}

    for spellID in pairs(settings.excludeSpellIDs) do
      local spellName = C_Spell.GetSpellName(spellID)
      values[spellID] = spellName and (spellName .. " (" .. spellID .. ")") or tostring(spellID)
    end

    return values
  end

  local function ReadNothing() end

  return {
    enabled = options:Toggle("spellFilterMode", {
      name = "Hide chosen debuffs", desc = "Hides the debuffs in this list on the " .. unitLabel .. ".", order = 1,
      refresh = AURA_FILTER_PAGE_CHANGE,
      read = function(settings) return settings.spellFilterMode == "BLACKLIST" end,
      write = function(settings, enabled) settings.spellFilterMode = enabled and "BLACKLIST" or "NONE" end,
    }),
    addSpellID = options:Input("excludeSpellIDs", {
      name = "Add spell ID", desc = "Hides this debuff on this frame.", order = 2, width = "full",
      refresh = AURA_FILTER_PAGE_CHANGE,
      disabled = function(settings) return settings.spellFilterMode ~= "BLACKLIST" end,
      validate = function(_, value)
        local spellID = tonumber(value)
        if spellID and spellID > 0 and spellID == math.floor(spellID) then
          return true
        end

        return "Enter a spell ID, for example 57723."
      end,
      read = ReadNothing,
      write = function(settings, value) settings.excludeSpellIDs[tonumber(value)] = true end,
    }),
    spellIDHelp = {
      type = "description",
      name = "While this window is open, mouse over a debuff on the " .. unitLabel .. " to see its spell ID.",
      order = 3,
      width = "full",
    },
    removeSpellID = options:Select("excludeSpellIDs", {
      name = "Hidden debuffs",
      desc = "Choose a debuff to show it again.",
      order = 4, width = "full",
      refresh = AURA_FILTER_PAGE_CHANGE,
      values = GetSpellValues,
      disabled = function(settings) return next(settings.excludeSpellIDs) == nil end,
      confirm = function(_, spellID)
        return "Show " .. GetSpellValues(options.owner.Get())[spellID] .. " on this frame again?"
      end,
      read = ReadNothing,
      write = function(settings, spellID) settings.excludeSpellIDs[spellID] = nil end,
    }),
  }
end

local showForChoices

local function UFCB_GetShowForChoices()
  if showForChoices then
    return showForChoices
  end

  local values, sorting, sortKeys = {}, {}, {}
  local playerClass = Config.PLAYER_CLASS

  local function AddChoice(key, name, sortKey)
    values[key] = name
    sorting[#sorting + 1] = key
    sortKeys[key] = sortKey
  end

  for classID = 1, GetNumClasses() do
    local class = C_CreatureInfo.GetClassInfo(classID)
    if class then
      local isPlayerClass = class.classFile == playerClass
      local sortKey = (isPlayerClass and "1" or "2") .. class.className

      if ns.Client.IsForever then
        AddChoice(class.classFile, class.className, sortKey)
      else
        for index = 1, C_SpecializationInfo.GetNumSpecializationsForClassID(classID) do
          local specID, name, _, icon = GetSpecializationInfoForClassID(classID, index)
          if not isPlayerClass then
            name = class.className .. ": " .. name
          end
          AddChoice(specID, "|T" .. icon .. ":16:16:0:0|t " .. name, sortKey .. index)
        end
      end
    end
  end

  table.sort(sorting, function(left, right) return sortKeys[left] < sortKeys[right] end)

  showForChoices = { values = values, sorting = sorting }
  return showForChoices
end

local function UFCB_BuildAuraShowForArgs(options, GetDisplay, Commit)
  local isForever = ns.Client.IsForever

  local function ShowsForEveryone()
    local settings = GetDisplay()
    return not settings or settings.showFor == nil
  end

  return {
    mode = options:Select("showFor", {
      name = "Show for", order = 1, refresh = AURA_STATE_CHANGE,
      desc = "This profile can be used by several characters and specs. Choose who sees this aura.",
      values = {
        ALL = isForever and "All classes" or "All specs",
        CHOSEN = isForever and "Chosen classes" or "Chosen specs",
      },
      sorting = { "ALL", "CHOSEN" },
      read = function(settings) return settings.showFor and "CHOSEN" or "ALL" end,
      write = function(settings, value)
        if value == "ALL" then
          settings.showFor = nil
        elseif not settings.showFor then
          local key = AuraFilters.GetPlayerShowForKey()
          settings.showFor = {}
          if key then
            settings.showFor[key] = true
          end
        end
      end,
    }),
    chosen = OptionsUtil.CustomRows:Multiselect("showFor", {
      name = isForever and "Classes" or "Specs",
      order = 2,
      hidden = ShowsForEveryone,
      values = function() return UFCB_GetShowForChoices().values end,
      sorting = function() return UFCB_GetShowForChoices().sorting end,
      read = function(_, key)
        local settings = GetDisplay()
        return settings and settings.showFor and settings.showFor[key]
      end,
      write = function(_, key, chosen)
        if UFCB_BlockCombat() then return end
        local settings = GetDisplay()
        if settings and settings.showFor then
          settings.showFor[key] = chosen or nil
          Commit(settings)
        end
      end,
    }),
    status = {
      type = "description",
      order = 3,
      width = "full",
      hidden = ShowsForEveryone,
      name = function()
        local settings = GetDisplay()
        if not settings or AuraFilters.IsShownForPlayer(settings) then
          return isForever and "Your class sees this aura." or "Your current spec sees this aura."
        elseif next(settings.showFor) == nil then
          return "Nothing is chosen, so nobody sees this aura."
        end
        return isForever and "Your class doesn't see this aura." or "Your current spec doesn't see this aura."
      end,
    },
  }
end

-- The settings of a display with one aura that decide what it looks like. args is the Look tab.
local function UFCB_AddAuraLookArgs(args, options, GetDisplay, Commit)
  local function LookOption(optionType, key, option)
    option.default = AuraFilters.GetLookSetting({}, key)
    option.refresh = AURA_LOOK_CHANGE
    return options[optionType](options, key, option)
  end

  local function MatchesFrame(settings)
    return AuraFilters.GetLookSetting(settings, "barMatchFrame")
  end

  local function HasGlow()
    local settings = GetDisplay()
    return settings and AuraFilters.BuildLook(settings).glowStyle ~= nil
  end

  args.showAs = InlineGroup("Show as", 1, {
    showAs = options:Select("showAs", {
      name = "Show as", order = 1, values = UFCB_SHOW_AS_VALUES, sorting = UFCB_SHOW_AS_SORTING, refresh = AURA_LOOK_CHANGE,
      read = AuraFilters.GetShowAs,
    }),
    description = {
      type = "description",
      name = function()
        local settings = GetDisplay()
        return settings and UFCB_SHOW_AS_DESCRIPTIONS[AuraFilters.GetShowAs(settings)] or ""
      end,
      order = 2,
      width = "full",
    },
  })

  args.bar = InlineGroup("Bar", 5, {
    barColor = LookOption("Color", "barColor", { name = "Bar color", order = 1 }),
    barBackgroundColor = LookOption("Color", "barBackgroundColor", { name = "Background color", order = 2 }),
    barVertical = options:Select("barVertical", {
      name = "Bar direction", order = 3, values = { HORIZONTAL = "Horizontal", VERTICAL = "Vertical" }, refresh = AURA_LOOK_CHANGE,
      read = function(settings) return AuraFilters.GetLookSetting(settings, "barVertical") and "VERTICAL" or "HORIZONTAL" end,
      write = function(settings, value) settings.barVertical = value == "VERTICAL" end,
    }),
    barReverse = LookOption("Toggle", "barReverse", {
      name = "Reverse fill", desc = "Fills the bar from the right, or from the top when it is vertical.", order = 4,
    }),
    barThickness = LookOption("Range", "barThickness", { name = "Thickness", order = 5, min = 1, max = 40 }),
    barMatchFrame = LookOption("Toggle", "barMatchFrame", {
      name = "As long as the frame", desc = "The bar follows the width of the frame, or its height when the bar is vertical.", order = 6,
    }),
    barLength = LookOption("Range", "barLength", { name = "Length", order = 7, min = 4, max = 400, hidden = MatchesFrame }),
    barShowTime = LookOption("Toggle", "barShowTime", { name = "Show time left", order = 8 }),
    barShowStacks = LookOption("Toggle", "barShowStacks", { name = "Show stacks", order = 9 }),
  }, options:Condition(UFCB_Not(UFCB_IsBar)))

  args.health = InlineGroup("Health bar color", 5, {
    healthColor = LookOption("Color", "healthColor", { name = "Color", order = 1, hasAlpha = false }),
    healthStrength = LookOption("Range", "healthStrength", {
      name = "Strength", desc = "Lower values let more of the normal health color through.",
      order = 2, min = 0.1, max = 1, step = 0.05, isPercent = true,
    }),
  }, options:Condition(UFCB_Not(UFCB_IsShownAs("HEALTH"))))

  local glow = {
    activeGlow = options:Toggle("activeGlow", {
      name = "Glow while active", desc = "Keeps the icon or bar glowing for as long as the aura is there.",
      order = 1, width = "full", refresh = AURA_LOOK_CHANGE, hidden = UFCB_Not(UFCB_IsIconOrBar),
    }),
  }
  ns.Glow.AddOptions(glow, "activeGlow", 2, {
    name = "Glow style",
    colorName = "Glow color",
    Get = function(key)
      local settings = GetDisplay()
      if not settings then return nil end
      if key == "activeGlowStyle" and not settings.activeGlowStyle then
        return AuraFilters.GetDefaultGlowStyle(AuraFilters.GetShowAs(settings))
      end
      return AuraFilters.GetLookSetting(settings, key)
    end,
    Set = function(key, value)
      if not UFCB_BlockCombat() then
        GetDisplay()[key] = value
      end
    end,
    Refresh = function()
      if not InCombatLockdown() then
        Commit(GetDisplay())
      end
    end,
    IsHidden = function() return not HasGlow() end,
  })
  args.activeGlow = InlineGroup("Glow", 6, glow, options:Condition(UFCB_IsShownAs("HEALTH")))
end

local function UFCB_BuildAuraDisplayTabs(getAuras, refresh, displayID, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, displayID, unitKey, defaultAuras)
  local display = editor:GetSelectedDisplay()
  local builtInKey = display.builtInKey
  local isSlot = display.displayType == "slot"
  local isDefensives = builtInKey == "DEFENSIVES_EXTERNALS"
  local isDefaultDebuff = builtInKey == "DEFAULT_DEBUFF"
  -- The default groups hold the appearance that the other displays share.
  local isAppearanceOwner = isDefaultDebuff or builtInKey == "DEFAULT_BUFF"

  local function GetDisplay()
    local settings = editor:GetSelectedDisplay()
    if settings then
      editor:SyncSelection()
    end
    return settings
  end

  local options = UFCB_NewBuilder(GetDisplay, function(change, settings)
    editor:CommitDisplay(settings, change.type, change.rebuildTab)
  end)

  local appearance = UFCB_NewBuilder(GetDisplay, function(_, settings)
    editor:CommitDisplay(settings, isAppearanceOwner and "sharedAppearance" or "appearance")
  end)

  local function GetAppearanceStore(settings)
    if isAppearanceOwner then
      settings.appearance = settings.appearance or {}
      return settings.appearance
    end

    return settings.appearanceOverrides
  end

  local function ReadAppearance(key)
    return function(settings)
      local value = GetAppearanceStore(settings)[key]
      if value == nil then
        value = AuraFilters.BuildEffectiveAppearance(getAuras(), settings)[key]
      end
      return value
    end
  end

  local function AppearanceOption(optionType, key, option)
    option.read = ReadAppearance(key)
    option.write = function(settings, value) GetAppearanceStore(settings)[key] = value end
    return appearance[optionType](appearance, key, option)
  end

  local function BuildAppearanceGroup(definition, order)
    local key = definition.key

    local function IsInherited(settings)
      return GetAppearanceStore(settings)[key] == nil
    end

    local option = {
      name = definition.name, desc = definition.desc, order = 10, min = definition.min, max = definition.max,
      disabled = not isAppearanceOwner and IsInherited or nil,
    }
    local args = { value = AppearanceOption(definition.min and "Range" or "Toggle", key, option) }

    if not isAppearanceOwner then
      args.override = appearance:Toggle(key, {
        name = "Override shared setting", order = 20,
        read = function(settings) return not IsInherited(settings) end,
        write = function(settings, enabled)
          local value
          if enabled then
            value = ReadAppearance(key)(settings) or false
          end
          settings.appearanceOverrides[key] = value
        end,
      })
    end

    if key == "refreshGlow" and isAppearanceOwner then
      ns.Glow.AddOptions(args, "refreshGlow", 30, {
        name = "Glow style",
        colorName = "Glow color",
        defaultStyle = ns.UFAuraButtons.DEFAULT_REFRESH_GLOW_STYLE,
        defaultColor = ns.Glow.REFRESH_COLOR,
        Get = function(field)
          local settings = GetDisplay()
          return settings and ReadAppearance(field)(settings)
        end,
        Set = function(field, value)
          if not UFCB_BlockCombat() then
            GetAppearanceStore(GetDisplay())[field] = value
          end
        end,
        Refresh = function()
          if not InCombatLockdown() then
            editor:CommitDisplay(GetDisplay(), "sharedAppearance")
          end
        end,
        IsHidden = function()
          local settings = GetDisplay()
          return not settings or ReadAppearance("refreshGlow")(settings) ~= true
        end,
      })
    end

    local group = UFCB_BuildFixedGroup(definition.title, 10 + order, args, 0.5)
    group.hidden = options:Condition(UFCB_Not(definition.IsUsed))
    return group
  end

  local function LayoutRange(key, name, order, min, max)
    return options:Range(key, { name = name, order = order, min = min, max = max, refresh = AURA_LAYOUT_CHANGE })
  end

  local function LayoutSelect(key, name, order, values, desc)
    return options:Select(key, { name = name, desc = desc, order = order, values = values, refresh = AURA_LAYOUT_CHANGE })
  end

  local general = {
    enabled = options:Toggle("enabled", { name = "Enable", order = 1, refresh = AURA_STATE_CHANGE }),
  }

  if isDefensives then
    general.showDefensives = options:Toggle("showDefensives", { name = "Show defensives", order = 1.1, refresh = AURA_STATE_CHANGE })
    general.showExternals = options:Toggle("showExternals", { name = "Show externals", order = 1.2, refresh = AURA_STATE_CHANGE })
  end

  local auraNoun = display.auraType == "HARMFUL" and "debuff" or "buff"
  local description = builtInKey == "CROWD_CONTROL" and "Shows the crowd control effect with the longest time left."
    or builtInKey == "IMPORTANT_BUFFS" and "Shows major offensive cooldowns. Defensives and externals have their own entry."
    or not builtInKey and (isSlot and "Shows one " .. auraNoun .. "." or "Shows several " .. auraNoun .. "s.")
  if description then
    general.description = { type = "description", name = description, order = 0.8, width = "full" }
  end

  if display.protected then
    general.reset = {
      type = "execute",
      name = "Reset to defaults",
      confirm = true,
      confirmText = "Restore this section to its default settings?",
      desc = "Restores the PleebUI defaults for these auras.",
      order = 2,
      width = 0.8,
      func = function() editor:ResetSelectedDisplay() end,
    }
  else
    general.rename = options:Input("name", {
      name = "Name", desc = "The name shown in the list.", order = 0.5, width = "full",
      refresh = AURA_NAME_CHANGE,
      write = function(settings, value) settings.name = strtrim(value) end,
    })
    general.delete = {
      type = "execute",
      name = "Delete",
      desc = "Deletes this aura and its settings for good.",
      confirm = true,
      confirmText = "Delete this aura and its settings?",
      order = 2,
      width = 0.8,
      func = function() editor:DeleteSelectedDisplay() end,
    }
  end

  local show = { display = InlineGroup("General", 1, general) }
  local look = {
    iconSize = InlineGroup("Size", 5, { iconSize = LayoutRange("iconSize", "Icon size", 1, 8, 64) },
      options:Condition(UFCB_Not(UFCB_IsIcon))),
  }
  local positionArgs = {
    xOffset = LayoutRange("xOffset", "Horizontal offset", 3, -300, 300),
    yOffset = LayoutRange("yOffset", "Vertical offset", 4, -300, 300),
  }
  local position = {
    layout = InlineGroup("Position and layout", 1, positionArgs, options:Condition(UFCB_Not(UFCB_IsIconOrBar))),
    coversFrame = {
      type = "description",
      name = "Frame glows and health bar colors always follow the frame, so there is nothing to place.",
      order = 2,
      width = "full",
      hidden = options:Condition(UFCB_IsIconOrBar),
    },
  }

  if isSlot then
    UFCB_AddAuraLookArgs(look, options, GetDisplay, function(settings)
      editor:CommitDisplay(settings, "appearance")
    end)
  end

  if isDefensives then
    look.tooltips = InlineGroup("Tooltips", 14, {
      value = AppearanceOption("Toggle", "tooltips", {
        name = "Show tooltips", order = 2, disabled = function() return getAuras().tooltips == false end,
      }),
    }, options:Condition(UFCB_Not(UFCB_IsIconOrBar)))
    positionArgs.anchorPoint = options:Select("anchorPoint", {
      name = "Anchor point", order = 2, values = TEXT_ANCHOR_VALUES, refresh = AURA_LAYOUT_CHANGE,
      write = function(settings, value) settings.anchorPoint, settings.relativePoint = value, value end,
    })
  else
    positionArgs.anchorPoint = LayoutSelect("anchorPoint", "Aura point", 2, TEXT_ANCHOR_VALUES,
      "The point on the auras that is attached to the frame point.")
    positionArgs.relativePoint = LayoutSelect("relativePoint", "Frame point", 2.1, TEXT_ANCHOR_VALUES,
      "The point on the unit frame that the auras are attached to.")

    for order, definition in ipairs(AURA_APPEARANCE_GROUPS) do
      -- The other built-in displays never show the refresh glow.
      if definition.key ~= "refreshGlow" or isAppearanceOwner or not builtInKey then
        look[definition.group] = BuildAppearanceGroup(definition, order)
      end
    end
  end

  if not isSlot then
    -- Boss auras get their own limit next to your own debuffs.
    local function HasTwoCategories(settings)
      return isDefaultDebuff and settings.includeBossAuras == true and settings.onlyPlayer == true
    end

    positionArgs.maxIcons = options:Range("maxIcons", {
      name = function(settings)
        return HasTwoCategories(settings) and "Maximum auras per category" or "Maximum auras"
      end,
      desc = function(settings)
        if HasTwoCategories(settings) then
          return "Your own debuffs and boss debuffs each get this many icons."
        end

        return "The most icons to show at once. Party and raid frames keep them on one line. Other frames start a new line when the frame is full."
      end,
      order = 6, min = 1, max = 40, refresh = AURA_LAYOUT_CHANGE,
    })
    positionArgs.spacing = LayoutRange("spacing", "Icon spacing", 7, 0, 20)
    positionArgs.growthX = LayoutSelect("growthX", "Horizontal growth", 8, UFCB_AURA_GROWTH_X_VALUES)
    positionArgs.growthY = LayoutSelect("growthY", "Vertical growth", 9, UFCB_AURA_GROWTH_Y_VALUES)

    show.sorting = InlineGroup("Sorting", 50, {
      sortMethod = options:Select("sortMethod", {
        name = "Sort method", order = 10, width = "relative", relWidth = 0.5,
        values = UFCB_AURA_SORT_METHOD_VALUES, refresh = AURA_SORT_CHANGE,
      }),
      sortDirection = options:Select("sortDirection", {
        name = "Sort direction", order = 11, width = "relative", relWidth = 0.5,
        values = UFCB_AURA_SORT_DIRECTION_VALUES, refresh = AURA_SORT_CHANGE,
      }),
    })
  end

  -- The other built-in slots have a fixed filter.
  if not isSlot or not builtInKey then
    show.regularFilters = InlineGroup("Filtering", 25, UFCB_BuildAuraFilterArgs(options, display, builtInKey, isSlot, unitKey))
    if not isDefaultDebuff then
      show.spellIDs = InlineGroup(isSlot and "Spell" or "Spell list", isSlot and 10 or 20,
        UFCB_BuildAuraSpellIDArgs(options, display, isSlot))
    elseif unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
      show.blacklist = InlineGroup("Hidden debuffs", 27, UFCB_BuildAuraBlacklistArgs(options, unitKey))
      show.blacklist.desc = "Debuffs that never show on this frame."
    end
  end

  if not builtInKey then
    show.showFor = InlineGroup("Show for", 30, UFCB_BuildAuraShowForArgs(options, GetDisplay, function(settings)
      editor:CommitDisplay(settings, "state")
    end))
  end

  return {
    show = { type = "group", name = "What to show", order = 1, args = show },
    look = { type = "group", name = "Look", order = 2, args = look },
    position = { type = "group", name = "Position", order = 3, args = position },
  }
end

local function UFCB_GetAuraManagerTreeLabel(display)
  if display.enabled == false then
    return display.name .. " - Off"
  elseif not AuraFilters.IsShownForPlayer(display) then
    return display.name .. (ns.Client.IsForever and " - Other classes" or " - Other specs")
  elseif display.builtInKey then
    return display.name
  elseif display.displayType ~= "slot" then
    return display.name .. " - up to " .. display.maxIcons
  end

  return display.name .. " - " .. UFCB_SHOW_AS_VALUES[AuraFilters.GetShowAs(display)]
end

local function UFCB_FindSpellID(text)
  local spellID = tonumber(text)
  if spellID then
    return spellID > 0 and spellID == math.floor(spellID) and C_Spell.DoesSpellExist(spellID) and spellID or nil
  end

  return text ~= "" and C_Spell.GetSpellIDForSpellIdentifier(text) or nil
end

local classSpells
local classSpellsListener = CreateFrame("Frame")
classSpellsListener:SetScript("OnEvent", function(self)
  self:UnregisterEvent("SPELLS_CHANGED")
  classSpells = nil
end)

-- The buffs and debuffs that Blizzard's Cooldown Manager tracks for the player come first, because those are aura IDs.
-- The spellbook only has the ID of the spell that is cast.
local function UFCB_GetClassSpells()
  if classSpells then
    return classSpells
  end

  local values, sorting, auraTypes = {}, {}, {}
  local names, nameCounts, positions = {}, {}, {}

  local function IsDebuffSpell(spellID)
    return C_Spell.IsSpellHarmful(spellID) and not C_Spell.IsSpellHelpful(spellID)
  end

  local function AddSpell(spellID, isDebuff)
    local name = not auraTypes[spellID] and C_Spell.GetSpellName(spellID)
    if not name then return end

    auraTypes[spellID] = isDebuff and "HARMFUL" or "HELPFUL"
    sorting[#sorting + 1] = spellID
    positions[spellID] = #sorting
    names[spellID] = name
    nameCounts[name] = (nameCounts[name] or 0) + 1
  end

  for _, category in ipairs({ Enum.CooldownViewerCategory.TrackedBuff, Enum.CooldownViewerCategory.TrackedBar }) do
    for _, cooldownID in ipairs(C_CooldownViewer.GetCooldownViewerCategorySet(category)) do
      local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
      if info and info.spellID then
        local isDebuff = not info.selfAura and IsDebuffSpell(info.spellID)
        for _, spellID in ipairs(info.linkedSpellIDs) do
          AddSpell(spellID, isDebuff)
        end
        if #info.linkedSpellIDs == 0 then
          AddSpell(info.spellID, isDebuff)
        end
      end
    end
  end

  local bank = Enum.SpellBookSpellBank.Player
  for lineIndex = Enum.SpellBookSkillLineIndex.Class, C_SpellBook.GetNumSpellBookSkillLines() do
    local line = C_SpellBook.GetSpellBookSkillLineInfo(lineIndex)
    if line and not line.offSpecID and not line.shouldHide then
      for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
        if item and item.itemType == Enum.SpellBookItemType.Spell and item.spellID
          and not item.isPassive and not item.isOffSpec
          and not (ns.Client.IsForever and C_SpellBook.IsSpellBookItemLowRank(slot, bank))
        then
          AddSpell(item.spellID, IsDebuffSpell(item.spellID))
        end
      end
    end
  end

  table.sort(sorting, function(left, right)
    if names[left] == names[right] then
      return positions[left] < positions[right]
    end
    return names[left] < names[right]
  end)

  for _, spellID in ipairs(sorting) do
    local name = names[spellID]
    local icon = C_Spell.GetSpellTexture(spellID)
    values[spellID] = (icon and "|T" .. icon .. ":16:16:0:0|t " or "")
      .. name .. (nameCounts[name] > 1 and " (" .. spellID .. ")" or "")
  end

  classSpells = { values = values, sorting = sorting, auraTypes = auraTypes }
  classSpellsListener:RegisterEvent("SPELLS_CHANGED")
  return classSpells
end

-- What is filled in on the Add aura page of each frame. Not saved.
local newAuras = {}

local function UFCB_BuildAddAuraArgs(editor)
  local newAura = newAuras[editor.unitKey]
  if not newAura then
    newAura = { spell = "", auraType = "HELPFUL", showAs = "ICON" }
    newAuras[editor.unitKey] = newAura
  end

  local options = UFCB_NewBuilder(function() return newAura end, function() end)

  local function Description(order, GetText)
    return { type = "description", name = GetText, order = order, width = "full" }
  end

  local function AddGroup(auraType, name, order)
    return {
      type = "execute",
      name = name,
      order = order,
      func = function() editor:CreateDisplay(auraType) end,
    }
  end

  return {
    single = InlineGroup("One buff or debuff", 1, {
      classSpell = options:Select("spell", {
        name = "Your spells",
        desc = "Buffs and debuffs that Blizzard tracks for you, and the spells in your spellbook. If a name is listed more than once, try the first one first.",
        order = 0.5,
        width = "full",
        values = function() return UFCB_GetClassSpells().values end,
        sorting = function() return UFCB_GetClassSpells().sorting end,
        read = function(settings)
          local spellID = UFCB_FindSpellID(settings.spell)
          return spellID and UFCB_GetClassSpells().auraTypes[spellID] and spellID or nil
        end,
        write = function(settings, spellID)
          settings.spell = tostring(spellID)
          settings.auraType = UFCB_GetClassSpells().auraTypes[spellID] or settings.auraType
        end,
      }),
      spell = options:Input("spell", {
        name = "Or any spell name or ID",
        desc = "Names work for spells your character knows. For any other spell, use its ID. Point at an aura while this window is open to see its spell ID.",
        order = 1,
        width = "full",
        write = function(settings, value) settings.spell = strtrim(value) end,
      }),
      result = Description(2, function()
        if newAura.spell == "" then
          return "Choose one of your spells or type another one. You can change everything else later."
        end

        local spellID = UFCB_FindSpellID(newAura.spell)
        if not spellID then
          return "No spell found. Try its spell ID."
        end
        return (C_Spell.GetSpellName(spellID) or "Spell") .. " (" .. spellID .. ")\n"
          .. "Some buffs and debuffs have another ID than the spell that applies them."
      end),
      auraType = options:Select("auraType", { name = "Buff or debuff", order = 3, values = UFCB_NEW_AURA_TYPE_VALUES }),
      showAs = options:Select("showAs", {
        name = "Show as", order = 4, values = UFCB_SHOW_AS_VALUES, sorting = UFCB_SHOW_AS_SORTING,
      }),
      showAsDescription = Description(5, function() return UFCB_SHOW_AS_DESCRIPTIONS[newAura.showAs] end),
      add = {
        type = "execute",
        name = "Add aura",
        order = 6,
        disabled = function() return UFCB_FindSpellID(newAura.spell) == nil end,
        func = function()
          if InCombatLockdown() then
            UFCB_BlockCombat()
            return
          end
          local spellID = UFCB_FindSpellID(newAura.spell)
          newAuras[editor.unitKey] = nil
          editor:CreateDisplay(newAura.auraType, spellID, newAura.showAs)
        end,
      },
    }),
    several = InlineGroup("Several auras", 2, {
      description = Description(1, "A row of icons with every buff or debuff that matches the filters you choose."),
      buffs = AddGroup("HELPFUL", "Add buffs", 2),
      debuffs = AddGroup("HARMFUL", "Add debuffs", 3),
    }),
  }
end

local function UFCB_BuildAuraManagerTreeArgs(getAuras, refresh, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, unitKey, defaultAuras)
  local displays = editor:GetDisplays()
  local builtInIDs = AuraFilters.BUILT_IN_DISPLAY_IDS
  local tree = {
    heading_always = OptionsUtil.TreeHeading("Always shown", 10),
    heading_cooldowns = OptionsUtil.TreeHeading("Cooldowns and control", 20),
    heading_own = OptionsUtil.TreeHeading("My own auras", 30),
    add = { type = "group", name = "+ Add aura", order = 31, args = UFCB_BuildAddAuraArgs(editor) },
  }

  local function AddPage(key, displayID, order)
    if not displays[displayID] then return end

    tree[key] = {
      type = "group",
      name = function()
        local current = editor:GetDisplays()[displayID]
        return current and UFCB_GetAuraManagerTreeLabel(current) or ""
      end,
      order = order,
      childGroups = "tab",
      args = UFCB_BuildAuraDisplayTabs(getAuras, refresh, displayID, defaultAuras, unitKey),
    }
  end

  AddPage("buffs", builtInIDs.DEFAULT_BUFF, 11)
  AddPage("debuffs", builtInIDs.DEFAULT_DEBUFF, 12)
  AddPage("defensives", builtInIDs.DEFENSIVES_EXTERNALS, 21)
  AddPage("important", builtInIDs.IMPORTANT_BUFFS, 22)
  AddPage("display_" .. builtInIDs.CROWD_CONTROL, builtInIDs.CROWD_CONTROL, 23)
  AddPage("display_" .. builtInIDs.ARMOR_DEBUFF, builtInIDs.ARMOR_DEBUFF, 24)

  for _, auraType in ipairs({ "HELPFUL", "HARMFUL" }) do
    for _, display in ipairs(editor:GetOrderedDisplays(auraType, false)) do
      local displayID = display.id

      AddPage("display_" .. displayID, displayID, 100 + display.order)
    end
  end

  return tree
end

-- opts.AddGeneralArgs(args, options) is optional and adds options to the All auras tab.
local function UFCB_BuildAuraTabs(opts)
  local options = UFCB_NewBuilder(opts.getAuras, function() opts.refresh() end)
  local general = UFCB_BuildAuraGeneralArgs(options)
  if opts.AddGeneralArgs then
    opts.AddGeneralArgs(general, options)
  end

  return {
    general = { type = "group", name = "For all auras", order = 2, args = general },
    customDisplays = {
      type = "group",
      name = "Auras",
      order = 1,
      childGroups = "tree",
      args = UFCB_BuildAuraManagerTreeArgs(opts.getAuras, opts.refresh, opts.defaults, opts.unitKey),
    },
  }
end

local function UFCB_BuildUnitAurasArgs(unitKey)
  return UFCB_BuildAuraTabs({
    getAuras = function()
      return UF:ResolveUnitConfig(unitKey).auras
    end,
    refresh = function(flags)
      flags = flags or {}
      flags.unit = unitKey
      UFCB_RefreshUFAuras(flags)
    end,
    defaults = UF:GetDefaultUnitConfig(unitKey).auras,
    unitKey = unitKey,
  })
end

local function UFCB_CommitAuraManagerPreviewVisibility(unitKey, displayID, enabled)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:ResolveUnitConfig(unitKey)).auras

  local displays = AuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.enabled = enabled == true
  AuraFilters.NormalizeDisplay(display, displayID)
  auraDB.selectedCustomDisplayID = displayID

  ns.UFPreview.RefreshAuraManagerPreview()

  if grouped then
    UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay({
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = "state",
    })
    UFCB_RefreshGroupedTestPreview(unitKey)
  else
    UFCB_RefreshUFAuras({
      unit = unitKey,
      rebuildDB = true,
      displayID = displayID,
      auraChange = "state",
    })
  end

  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

local function UFCB_CommitAuraManagerPreviewPosition(
  unitKey,
  displayID,
  anchorPoint,
  relativePoint,
  xOffset,
  yOffset
)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:ResolveUnitConfig(unitKey)).auras

  local displays = AuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.anchorPoint = anchorPoint
  display.relativePoint = relativePoint
  display.xOffset = xOffset
  display.yOffset = yOffset
  AuraFilters.NormalizeDisplay(display, displayID)
  auraDB.selectedCustomDisplayID = displayID

  ns.UFPreview.RefreshAuraManagerPreview()

  if grouped then
    UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay({
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = "layout",
    })
    UFCB_RefreshGroupedTestPreview(unitKey)
  else
    UFCB_RefreshUFAuras({
      unit = unitKey,
      rebuildDB = true,
      displayID = displayID,
      auraChange = "layout",
    })
  end

  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

local REFRESH_GLOW_PROMPT_UNITS = { "party", "raid", "target" }

local function UFCB_GetDefaultBuffAppearance(unitKey)
  local auras
  if unitKey == "target" then
    auras = UF:ResolveUnitConfig(unitKey).auras
  else
    auras = UFCB_GetGroupedDB(unitKey).auras
    auras.kind = unitKey
  end

  local display = AuraFilters.NormalizeDisplays(auras)[AuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_BUFF]
  display.appearance = display.appearance or {}
  return display.appearance
end

local function UFCB_EnableBuffRefreshGlow()
  for _, unitKey in ipairs(REFRESH_GLOW_PROMPT_UNITS) do
    UFCB_GetDefaultBuffAppearance(unitKey).refreshGlow = true

    local request = {
      rebuildDB = true,
      auras = true,
      displayID = AuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_BUFF,
      auraChange = "sharedAppearance",
    }
    if unitKey == "target" then
      request.unit = unitKey
      UFCB_RefreshUFAuras(request)
    else
      UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay(request)
      UFCB_RefreshGroupedTestPreview(unitKey)
    end
  end

  ns.UFPreview.RefreshAuraManagerPreview()
  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

local function UFCB_IsBuffRefreshGlowEnabled()
  for _, unitKey in ipairs(REFRESH_GLOW_PROMPT_UNITS) do
    if UFCB_GetDefaultBuffAppearance(unitKey).refreshGlow ~= true then
      return false
    end
  end

  return true
end

local function UFCB_OfferBuffRefreshGlow()
  local global = Addon.db.global
  local dialog = Addon._PUIConfirmDialog
  if global.refreshGlowPromptDismissed == true
    or Addon:IsInstallWizardPending()
    or not UF:IsEnabled()
    or InCombatLockdown()
    or dialog and dialog:IsShown()
    or UFCB_IsBuffRefreshGlowEnabled()
  then
    return
  end

  Addon:PUI_ConfirmAction({
    title = "Refresh glow for buffs",
    text = "Buffs on party, raid and target frames can glow when you can cast them again without losing time.\n\n"
      .. "Turn this on? You can change it later for each frame under Unit Frames, Auras, Buffs, Look.",
    checkboxText = "Don't show this again",
    yesText = YES,
    noText = NO,
    onYes = function()
      if UFCB_BlockCombat() then
        return
      end
      global.refreshGlowPromptDismissed = true
      UFCB_EnableBuffRefreshGlow()
    end,
    onNo = function(dontShowAgain)
      if dontShowAgain then
        global.refreshGlowPromptDismissed = true
      end
    end,
  })
end

if not ns.Client.IsForever then
  local loginFrame = CreateFrame("Frame")
  loginFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  loginFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    UFCB_OfferBuffRefreshGlow()
  end)
end

UFCB_CommitAuraManagerPreviewVisibility = P:Def(
  "UFCB_CommitAuraManagerPreviewVisibility",
  UFCB_CommitAuraManagerPreviewVisibility
)
UFCB_CommitAuraManagerPreviewPosition = P:Def(
  "UFCB_CommitAuraManagerPreviewPosition",
  UFCB_CommitAuraManagerPreviewPosition
)
ns.UFPreview.RegisterAuraManagerVisibilityCommitter(UFCB_CommitAuraManagerPreviewVisibility)
ns.UFPreview.RegisterAuraManagerPositionCommitter(UFCB_CommitAuraManagerPreviewPosition)
UFCB_CreateCustomAuraEditor = P:Def("UFCB_CreateCustomAuraEditor", UFCB_CreateCustomAuraEditor)
UFCB_GetAuraManagerTreeLabel = P:Def("UFCB_GetAuraManagerTreeLabel", UFCB_GetAuraManagerTreeLabel)
UFCB_BuildAuraManagerTreeArgs = P:Def("UFCB_BuildAuraManagerTreeArgs", UFCB_BuildAuraManagerTreeArgs)
UFCB_BuildUnitAurasArgs = P:Def("UFCB_BuildUnitAurasArgs", UFCB_BuildUnitAurasArgs)
UFCB_AddAuraLookArgs = P:Def("UFCB_AddAuraLookArgs", UFCB_AddAuraLookArgs)
UFCB_BuildAddAuraArgs = P:Def("UFCB_BuildAddAuraArgs", UFCB_BuildAddAuraArgs)
UFCB_FindSpellID = P:Def("UFCB_FindSpellID", UFCB_FindSpellID)
UFCB_GetClassSpells = P:Def("UFCB_GetClassSpells", UFCB_GetClassSpells)
UFCB_GetShowForChoices = P:Def("UFCB_GetShowForChoices", UFCB_GetShowForChoices)
UFCB_BuildAuraShowForArgs = P:Def("UFCB_BuildAuraShowForArgs", UFCB_BuildAuraShowForArgs)
UFCB_BuildAuraBlacklistArgs = P:Def("UFCB_BuildAuraBlacklistArgs", UFCB_BuildAuraBlacklistArgs)
UFCB_BuildAuraDisplayTabs = P:Def("UFCB_BuildAuraDisplayTabs", UFCB_BuildAuraDisplayTabs)
UFCB_BuildAuraFilterArgs = P:Def("UFCB_BuildAuraFilterArgs", UFCB_BuildAuraFilterArgs)
UFCB_BuildAuraGeneralArgs = P:Def("UFCB_BuildAuraGeneralArgs", UFCB_BuildAuraGeneralArgs)
UFCB_BuildAuraSpellIDArgs = P:Def("UFCB_BuildAuraSpellIDArgs", UFCB_BuildAuraSpellIDArgs)
UFCB_BuildAuraTabs = P:Def("UFCB_BuildAuraTabs", UFCB_BuildAuraTabs)

Config.BuildAuraTabs = UFCB_BuildAuraTabs
Config.BuildUnitAurasArgs = UFCB_BuildUnitAurasArgs
