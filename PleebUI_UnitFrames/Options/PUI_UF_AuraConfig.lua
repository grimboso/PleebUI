-- Purpose: UnitFrames options, AceConfig builders, and grouped config mutation helpers.
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local LibStub  = _G.LibStub
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local P = ns.Pleebug:DropIn({})
local InlineGroup = OptionsUtil.InlineGroup
local Config = ns.UFConfig
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES
local UFCB_BlockCombat = Config.BlockCombat
local UFCB_GetGroupedModule = Config.GetGroupedModule
local UFCB_GetGroupedDB = Config.GetGroupedDB
local UFCB_RefreshGroupedTestPreview = Config.RefreshGroupedTestPreview
local UFCB_RefreshUFAuras = Config.RefreshUFAuras
local UFCB_BuildFixedGroup = Config.BuildFixedGroup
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

local UFCB_CUSTOM_AURA_DISPLAY_TYPE_VALUES = {
  group = "Aura group",
  slot = "Aura slot",
}

local UFCB_CUSTOM_AURA_TYPE_VALUES = {
  HELPFUL = "Helpful",
  HARMFUL = "Harmful",
}

local UFCB_CUSTOM_AURA_FILTER_MODE_VALUES = {
  NONE = "Disabled",
  WHITELIST = "Whitelist",
  BLACKLIST = "Blacklist",
  BOTH = "Whitelist and blacklist",
}

local UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES = {
  DEFAULT = "All helpful auras",
  RAID = "Raid",
  RAID_IN_COMBAT = "Raid in combat",
  CROWD_CONTROL = "Crowd control",
  BIG_DEFENSIVE = "Big defensive",
  EXTERNAL_DEFENSIVE = "External defensive",
  RAID_PLAYER_DISPELLABLE = "Player-dispellable raid auras",
  DISPELLABLE = "Dispellable",
  IMPORTANT = "Important",
  CANCELABLE = "Cancelable",
}

local UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES = {
  DEFAULT = "All harmful auras",
  RAID = "Raid",
  RAID_IN_COMBAT = "Raid in combat",
  CROWD_CONTROL = "Crowd control",
  RAID_PLAYER_DISPELLABLE = "Player-dispellable raid auras",
  DISPELLABLE = "Dispellable",
}

local UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS = {
  HELPFUL = {
    DEFAULT = "All helpful auras.",
    RAID = "Helpful auras Blizzard considers applicable by you.",
    RAID_IN_COMBAT = "Auras Blizzard flags for raid frames during combat. Enable Cast by me to show the self-cast HoTs described by Blizzard's raid-frame filter.",
    CROWD_CONTROL = "Auras Blizzard classifies as crowd control, such as stuns, fears, silences, and slows.",
    BIG_DEFENSIVE = "Auras Blizzard classifies as major defensive cooldowns.",
    EXTERNAL_DEFENSIVE = "Auras Blizzard classifies as defensive cooldowns applied to another unit.",
    RAID_PLAYER_DISPELLABLE = "Helpful auras that someone in your raid can purge or steal.",
    DISPELLABLE = "Helpful auras that can be dispelled, purged, or stolen, regardless of whether you or your group can currently remove them.",
    IMPORTANT = "Helpful auras Blizzard flags as important, including buffs intended to remain visible on enemy nameplates.",
    CANCELABLE = "Helpful auras the player can cancel.",
  },
  HARMFUL = {
    DEFAULT = "All harmful auras.",
    RAID = "Harmful auras Blizzard considers dispellable by you.",
    RAID_IN_COMBAT = "Auras Blizzard flags for raid frames during combat.",
    CROWD_CONTROL = "Auras Blizzard classifies as crowd control, such as stuns, fears, silences, and slows.",
    RAID_PLAYER_DISPELLABLE = "Harmful auras that someone in your raid can dispel.",
    DISPELLABLE = "Harmful auras that can be dispelled, regardless of whether you or your group can currently remove them.",
  },
}

local function UFCB_BuildAuraGeneralArgs(options)
  local function TooltipToggle(key, name)
    return options:Toggle(key, { name = name, default = true })
  end

  return {
    tooltips = options:Toggle("tooltips", {
      name = "Enable aura mouseover tooltips",
      desc = "Master toggle for PleebUI aura icon tooltips. The global unit mouseover tooltip setting also hard-disables these.",
      order = 2, default = true,
    }),
    tooltipKinds = {
      type = "group",
      name = "Tooltip categories",
      inline = true,
      order = 3,
      disabled = options:Condition(function(auras) return auras.tooltips == false end),
      args = {
        buffTooltips = TooltipToggle("buffTooltips", "Buffs"),
        debuffTooltips = TooltipToggle("debuffTooltips", "Debuffs"),
      },
    },
    clickThrough = options:Toggle("clickThrough", {
      name = "Click Through",
      desc = "Prevents the aura icons from taking mouse clicks. Use this when you want the unit frame underneath to handle your mouse instead of the icons.",
      order = 4,
    }),
    spacing = options:Range("spacing", { name = "Spacing", order = 5, min = 0, max = 20, default = 2 }),
    showAuraSpellIDs = {
      type = "toggle",
      name = "Show aura spell IDs outside /pui",
      desc = "PleebUI always shows aura spell IDs while /pui is open. Enable this to keep showing them after the window closes. The non-persistent CVar is reapplied on PLAYER_ENTERING_WORLD.",
      order = 6,
      get = function()
        local quality = Addon.db.profile.quality
        return quality and quality.showAuraSpellIDs == true or false
      end,
      set = function(_, value)
        local profile = Addon.db.profile
        profile.quality = profile.quality or {}
        profile.quality.showAuraSpellIDs = value and true or false
        ns.AuraTooltipSettings.ApplyPreference(value == true)
      end,
    },
  }
end

local function UFCB_FocusAuraSlotSpellID(displayID)
  local AceGUI = LibStub("AceGUI-3.0")

  for index = 1, AceGUI:GetWidgetCount("EditBox") do
    local editBox = _G["AceGUI-3.0EditBox" .. index]
    local widget = editBox and editBox.obj
    local user = widget and widget:GetUserDataTable()
    local option = user and user.option

    if editBox and editBox:IsShown()
      and option
      and option.arg and option.arg.puiAuraSlotSpellID == displayID
    then
      widget:SetFocus()
      widget:HighlightText()
      return
    end
  end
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
    return ns.UFAuraFilters.NormalizeDisplays(getAuras())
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

    selectedID = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_BUFF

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

  function editor:Refresh(rebuildOptions, targetPath, afterSelect, changeType, displayID)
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
      Addon:NotifyOptionsTreeChanged("unitframes", targetPath or ns._PUIActiveOptionsPath, afterSelect)
      return
    end

    self.runtimeRefreshTimer = C_Timer.NewTimer(0.15, function()
      self.runtimeRefreshTimer = nil
      refresh(request)
    end)
  end

  function editor:GetOrderedDisplays(auraType, includeProtected)
    local output = {}

    for _, display in ipairs(ns.UFAuraFilters.GetSortedDisplays(self:GetDisplays())) do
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
    ns.UFAuraFilters.NormalizeDisplay(display, display.id)
    self:SyncSelection()

    local targetPath
    if rebuildTab then
      targetPath = self:GetDisplayPath(display.id)
      targetPath[#targetPath + 1] = rebuildTab
    end

    self:Refresh(rebuildTab ~= nil, targetPath, nil, changeType, display.id)
  end

  function editor:CreateDisplay(displayType, auraType)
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
    local display = ns.UFAuraFilters.CreateDisplay(id)

    display.displayType = displayType
    display.auraType = auraType
    display.order = (ordered[#ordered] and ordered[#ordered].order or baseOrder) + 10

    display.name = (displayType == "slot" and "Aura Slot " or "Aura Group ") .. tostring(id)

    if displayType == "slot" then
      display.spellFilterMode = "WHITELIST"
      display.includeSpellIDs = {}
      display.excludeSpellIDs = {}
      display.maxIcons = 1
    end

    displays[id] = ns.UFAuraFilters.NormalizeDisplay(display, id)
    auras.nextCustomDisplayID = id + 1
    auras.selectedCustomDisplayID = id

    self:ReindexCategory(auraType)

    local afterSelect
    if displayType == "slot" then
      afterSelect = function()
        UFCB_FocusAuraSlotSpellID(id)
      end
    end

    local targetPath = self:GetDisplayPath(id)

    if displayType == "slot" then
      targetPath[#targetPath + 1] = "advanced"
    end

    self:Refresh(true, targetPath, afterSelect, "topology", id)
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

    local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS
    local replacementID = auraType == "HARMFUL"
      and builtInIDs.DEFAULT_DEBUFF
      or builtInIDs.DEFAULT_BUFF

    auras.selectedCustomDisplayID = replacementID
    self:Refresh(true, self:GetDisplayPath(replacementID), nil, "topology", selectedID)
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

    if ns.UFAuraFilters.ResetBuiltInDisplay(auras, display.builtInKey, self.defaultAuras) then
      self:Refresh(true, self:GetDisplayPath(displayID), nil, "topology", displayID)
    end
  end

  return editor
end

-- What a change to an aura display affects. rebuildTab also rebuilds the options and opens that tab.
local AURA_STATE_CHANGE = { type = "state" }
local AURA_FILTER_CHANGE = { type = "filter" }
local AURA_FILTER_PAGE_CHANGE = { type = "filter", rebuildTab = "advanced" }
local AURA_LAYOUT_CHANGE = { type = "layout" }
local AURA_SORT_CHANGE = { type = "sort" }
local AURA_NAME_CHANGE = { type = "display", rebuildTab = "overview" }

-- Appearance settings that other aura displays share. One entry per group on the Advanced tab.
local AURA_APPEARANCE_GROUPS = {
  { group = "duration", title = "Duration text", key = "durationTextSize", name = "Font size", min = 6, max = 32 },
  { group = "stacks", title = "Stack text", key = "stackTextSize", name = "Font size", min = 6, max = 32 },
  { group = "border", title = "Border", key = "borderSize", name = "Thickness", min = 0, max = 8 },
  { group = "tooltips", title = "Tooltips", key = "tooltips", name = "Show tooltips" },
  { group = "swipe", title = "Cooldown swipe", key = "disableSwipe", name = "Hide swipe" },
  { group = "countdown", title = "Countdown", key = "disableCountdownText", name = "Hide countdown" },
}

local function UFCB_BuildAuraFilterArgs(options, display, builtInKey, isSlot)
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
      name = "Maximum duration", desc = "Set to 0 to disable the maximum-duration candidate filter.",
      order = 5, min = 0, max = 10800, refresh = AURA_FILTER_CHANGE,
    }),
  }

  if not isSlot then
    args.hidePermanent = Toggle("hidePermanent", { name = "Hide permanent auras", order = 6 })
    if isHarmful then
      args.hideSated = Toggle("hideSated", { name = "Hide Sated", desc = "Hides Bloodlust-style lockout debuffs.", order = 8 })
    else
      args.hideRaidBuff = Toggle("hideRaidBuff", {
        name = "Hide raid buff", desc = "Hides the core raid buff provided by your current class.", order = 7,
      })
    end
  end

  if isCustomGroup then
    local descriptions = UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS[display.auraType]

    args.filterPreset = options:Select("filterPreset", {
      name = "Base filter", order = 1, refresh = AURA_FILTER_CHANGE,
      desc = function(settings) return descriptions[settings.filterPreset] end,
      values = isHarmful and UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES or UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES,
    })
    args.filterGuide = {
      type = "description",
      name = function()
        return descriptions[options:GetValue("filterPreset")]
          .. "\n\nThe Base filter selects one Blizzard aura category. "
          .. args.onlyPlayer.name
          .. " and the other filters below narrow that result further. Use another Aura Group to show an additional category."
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
    option.read = function(settings) return ns.UFAuraFilters.SpellIDsToText(settings[key]) end
    option.write = function(settings, value) settings[key] = ns.UFAuraFilters.NormalizeSpellIDs(value) end
    return options:Input(key, option)
  end

  local args = {}

  if display.auraType == "HARMFUL" then
    args.midnightWarning = {
      type = "description",
      name = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:16:16:0:0|t |cffffc107Midnight limitation:|r Harmful exact spell ID filters are evaluated by Blizzard's secure aura system. The editor can configure them, but cannot verify secret live aura identity in combat.",
      order = 1.5,
      width = "full",
    }
  end

  if isSlot then
    args.includeSpellIDs = SpellIDInput("includeSpellIDs", {
      arg = { puiAuraSlotSpellID = display.id },
      name = "Spell ID", desc = "Enter the single spell ID tracked by this Aura Slot.", order = 2,
    })
    return args
  end

  args.mode = options:Select("spellFilterMode", {
    name = "Spell ID filter mode", order = 1, values = UFCB_CUSTOM_AURA_FILTER_MODE_VALUES, refresh = AURA_FILTER_PAGE_CHANGE,
  })
  args.includeSpellIDs = SpellIDInput("includeSpellIDs", {
    name = "Whitelisted spell IDs", desc = "Enter spell IDs separated by commas, spaces or line breaks.", order = 2,
    disabled = function(settings)
      return settings.spellFilterMode ~= "WHITELIST" and settings.spellFilterMode ~= "BOTH"
    end,
  })
  args.excludeSpellIDs = SpellIDInput("excludeSpellIDs", {
    name = "Blacklisted spell IDs",
    desc = "Enter spell IDs separated by commas, spaces or line breaks. A spell ID present in both lists is excluded.",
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
      name = "Enable blacklist", desc = "Enable blacklisting debuffs on the " .. unitLabel .. ".", order = 1,
      refresh = AURA_FILTER_PAGE_CHANGE,
      read = function(settings) return settings.spellFilterMode == "BLACKLIST" end,
      write = function(settings, enabled) settings.spellFilterMode = enabled and "BLACKLIST" or "NONE" end,
    }),
    addSpellID = options:Input("excludeSpellIDs", {
      name = "Add Spell ID", desc = "Add a Spell ID to this frame's blacklist.", order = 2, width = "full",
      refresh = AURA_FILTER_PAGE_CHANGE,
      disabled = function(settings) return settings.spellFilterMode ~= "BLACKLIST" end,
      validate = function(_, value)
        local spellID = tonumber(value)
        if spellID and spellID > 0 and spellID == math.floor(spellID) then
          return true
        end

        return "Enter a whole Spell ID."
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
      name = "Remove blacklisted spell",
      desc = "View the spells blacklisted for this frame and select one to remove it.",
      order = 4, width = "full",
      refresh = AURA_FILTER_PAGE_CHANGE,
      values = GetSpellValues,
      disabled = function(settings) return next(settings.excludeSpellIDs) == nil end,
      confirm = function(_, spellID)
        return "Remove " .. GetSpellValues(options.owner.Get())[spellID] .. " from this frame's blacklist?"
      end,
      read = ReadNothing,
      write = function(settings, spellID) settings.excludeSpellIDs[spellID] = nil end,
    }),
  }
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
        value = ns.UFAuraFilters.BuildEffectiveAppearance(getAuras(), settings)[key]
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
      name = definition.name, order = 10, min = definition.min, max = definition.max,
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
            value = ReadAppearance(key)(settings)
          end
          settings.appearanceOverrides[key] = value
        end,
      })
    end

    return UFCB_BuildFixedGroup(definition.title, 10 + order, args, 0.5)
  end

  local function LayoutRange(key, name, order, min, max)
    return options:Range(key, { name = name, order = order, min = min, max = max, refresh = AURA_LAYOUT_CHANGE })
  end

  local function LayoutSelect(key, name, order, values, desc)
    return options:Select(key, { name = name, desc = desc, order = order, values = values, refresh = AURA_LAYOUT_CHANGE })
  end

  local general = {
    enabled = options:Toggle("enabled", { name = "Enabled", order = 1, refresh = AURA_STATE_CHANGE }),
  }

  if isDefensives then
    general.showDefensives = options:Toggle("showDefensives", { name = "Show defensives", order = 1.1, refresh = AURA_STATE_CHANGE })
    general.showExternals = options:Toggle("showExternals", { name = "Show externals", order = 1.2, refresh = AURA_STATE_CHANGE })
  else
    general.auraType = {
      type = "select",
      name = "Aura type",
      desc = "Helpful and Harmful displays cannot be converted after creation.",
      order = 4,
      values = UFCB_CUSTOM_AURA_TYPE_VALUES,
      disabled = true,
      get = function() return display.auraType end,
    }
  end

  local description = builtInKey == "CROWD_CONTROL" and "Shows the crowd-control debuff with the longest time remaining."
    or builtInKey == "IMPORTANT_BUFFS" and "Shows major offensive cooldown buffs. Big defensives and external defensives stay in their separate tracker."
  if description then
    general.description = { type = "description", name = description, order = 1.3, width = "full" }
  end

  if display.protected then
    general.reset = {
      type = "execute",
      name = "Reset to default",
      confirm = true,
      confirmText = "Restore this section to its default settings?",
      desc = "Restore this built-in aura display to the current PleebUI defaults for this frame type.",
      order = 2,
      width = 0.8,
      func = function() editor:ResetSelectedDisplay() end,
    }
  else
    general.rename = options:Input("name", {
      name = "Display name", desc = "Give this Aura Group or Aura Slot a recognizable name.", order = 0.5, width = "full",
      refresh = AURA_NAME_CHANGE,
      write = function(settings, value) settings.name = strtrim(value) end,
    })
    general.delete = {
      type = "execute",
      name = isSlot and "Delete Aura Slot" or "Delete Aura Group",
      desc = "Permanently delete this custom aura display.",
      order = 2,
      width = 0.8,
      func = function() editor:DeleteSelectedDisplay() end,
    }
  end

  local overview = { display = InlineGroup("General", isSlot and 20 or 10, general) }
  local advanced = {}

  if isDefensives then
    overview.defensiveAppearance = InlineGroup("Appearance", 5, {
      iconSize = LayoutRange("iconSize", "Icon size", 1, 8, 64),
      tooltips = AppearanceOption("Toggle", "tooltips", {
        name = "Show tooltips", order = 2, disabled = function() return getAuras().tooltips == false end,
      }),
    })
    overview.defensiveLayout = InlineGroup("Position and layout", 30, {
      spacing = LayoutRange("spacing", "Spacing", 1, 0, 20),
      anchorPoint = options:Select("anchorPoint", {
        name = "Anchor", order = 2, values = TEXT_ANCHOR_VALUES, refresh = AURA_LAYOUT_CHANGE,
        write = function(settings, value) settings.anchorPoint, settings.relativePoint = value, value end,
      }),
      xOffset = LayoutRange("xOffset", "X offset", 3, -300, 300),
      yOffset = LayoutRange("yOffset", "Y offset", 4, -300, 300),
    })
  else
    overview.iconSize = InlineGroup("Size", 5, { iconSize = LayoutRange("iconSize", "Icon size", 0.5, 8, 64) })
    overview.layout = InlineGroup("Position and layout", 30, {
      anchorPoint = LayoutSelect("anchorPoint", "Aura group point", 2, TEXT_ANCHOR_VALUES,
        "The point on the aura group that is attached to the unit frame point below."),
      relativePoint = LayoutSelect("relativePoint", "Unit frame point", 2.1, TEXT_ANCHOR_VALUES,
        "The point on the unit frame that the aura group is attached to."),
      xOffset = LayoutRange("xOffset", "X offset", 3, -300, 300),
      yOffset = LayoutRange("yOffset", "Y offset", 4, -300, 300),
    })

    for order, definition in ipairs(AURA_APPEARANCE_GROUPS) do
      advanced[definition.group] = BuildAppearanceGroup(definition, order)
    end
  end

  if not isSlot then
    -- Boss auras get their own limit next to your own debuffs.
    local function HasTwoCategories(settings)
      return isDefaultDebuff and settings.includeBossAuras == true and settings.onlyPlayer == true
    end

    local layout = overview.layout.args
    layout.maxIcons = options:Range("maxIcons", {
      name = function(settings)
        return HasTwoCategories(settings) and "Maximum auras per category" or "Maximum auras"
      end,
      desc = function(settings)
        if HasTwoCategories(settings) then
          return "Sets the separate limits for player-applied debuffs and boss or encounter debuffs."
        end

        return "Party and Raid use Icon size × Maximum auras for maximumLineSize. Player, Target, Focus and Boss use the unit-frame width."
      end,
      order = 6, min = 1, max = 40, refresh = AURA_LAYOUT_CHANGE,
    })
    layout.spacing = LayoutRange("spacing", "Icon spacing", 7, 0, 20)
    layout.growthX = LayoutSelect("growthX", "Horizontal growth", 8, UFCB_AURA_GROWTH_X_VALUES)
    layout.growthY = LayoutSelect("growthY", "Vertical growth", 9, UFCB_AURA_GROWTH_Y_VALUES)

    advanced.sorting = InlineGroup("Sorting", 50, {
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
    general.displayType = {
      type = "select",
      name = "Type",
      desc = "The display type is fixed when the display is created.",
      order = 3,
      values = UFCB_CUSTOM_AURA_DISPLAY_TYPE_VALUES,
      disabled = true,
      get = function() return display.displayType end,
    }
    advanced.regularFilters = InlineGroup("Filtering", 25, UFCB_BuildAuraFilterArgs(options, display, builtInKey, isSlot))
    if not isDefaultDebuff then
      advanced.spellIDs = InlineGroup(isSlot and "Tracked aura" or "Spell ID filtering", isSlot and 10 or 20,
        UFCB_BuildAuraSpellIDArgs(options, display, isSlot))
    elseif unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
      advanced.blacklist = InlineGroup("Blacklist", 27, UFCB_BuildAuraBlacklistArgs(options, unitKey))
      advanced.blacklist.desc = "Add Spell IDs to this frame's Default Debuffs blacklist."
    end
  end

  return {
    overview = { type = "group", name = "Overview", order = 1, args = overview },
    advanced = not isDefensives and { type = "group", name = "Advanced", order = 2, args = advanced } or nil,
  }
end

local function UFCB_GetAuraManagerTreeLabel(display)
  local amount = display.displayType == "slot" and "1 aura" or display.maxIcons .. " auras"

  return display.name .. " - " .. TEXT_ANCHOR_VALUES[display.anchorPoint] .. " / " .. amount
end

local function UFCB_BuildAuraManagerTreeArgs(getAuras, refresh, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, nil, defaultAuras)
  local displays = editor:GetDisplays()
  local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS
  local tree = {}

  local function AddPage(key, displayID, name, order)
    if not displays[displayID] then return end

    tree[key] = {
      type = "group",
      name = name,
      order = order,
      childGroups = "tab",
      args = UFCB_BuildAuraDisplayTabs(getAuras, refresh, displayID, defaultAuras, unitKey),
    }
  end

  AddPage("buffs", builtInIDs.DEFAULT_BUFF, "Default Buffs", 1)
  AddPage("defensives", builtInIDs.DEFENSIVES_EXTERNALS, "Defensives and Externals", 2)
  AddPage("important", builtInIDs.IMPORTANT_BUFFS, "Offensive Cooldowns", 3)
  AddPage("debuffs", builtInIDs.DEFAULT_DEBUFF, "Default Debuffs", 1000)

  for index, displayID in ipairs({ builtInIDs.CROWD_CONTROL, builtInIDs.ARMOR_DEBUFF }) do
    local display = displays[displayID]
    if display then
      AddPage("display_" .. displayID, displayID, display.name, 1000 + index)
    end
  end

  for _, auraType in ipairs({ "HELPFUL", "HARMFUL" }) do
    for _, display in ipairs(editor:GetOrderedDisplays(auraType, false)) do
      local displayID = display.id

      AddPage("display_" .. displayID, displayID, function()
        local current = editor:GetDisplays()[displayID]
        return current and UFCB_GetAuraManagerTreeLabel(current) or "Aura display"
      end, display.order)
    end
  end

  return tree
end

-- opts.AddGeneralArgs(args, options) is optional and adds options to the General tab.
local function UFCB_BuildAuraTabs(opts)
  local options = UFCB_NewBuilder(opts.getAuras, function() opts.refresh() end)
  local general = UFCB_BuildAuraGeneralArgs(options)
  if opts.AddGeneralArgs then
    opts.AddGeneralArgs(general, options)
  end

  return {
    general = { type = "group", name = "General", order = 1, args = general },
    customDisplays = {
      type = "group",
      name = "Aura Manager",
      order = 2,
      childGroups = "tree",
      args = UFCB_BuildAuraManagerTreeArgs(opts.getAuras, opts.refresh, opts.defaults, opts.unitKey),
    },
  }
end

local function UFCB_BuildUnitAurasArgs(unitKey)
  return UFCB_BuildAuraTabs({
    getAuras = function()
      return UF:GetConfigUnit(unitKey).auras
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

local function UFCB_CreateAuraManagerPreviewDisplay(unitKey, displayType, auraType)
  local getAuras
  local refresh

  if unitKey == "party" or unitKey == "raid" then
    getAuras = function()
      local auras = UFCB_GetGroupedDB(unitKey).auras
      auras.kind = unitKey
      return auras
    end

    refresh = function(flags)
      UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay(flags)
      UFCB_RefreshGroupedTestPreview(unitKey)
    end
  else
    getAuras = function()
      return UF:GetConfigUnit(unitKey).auras
    end

    refresh = function(flags)
      flags.unit = unitKey
      UFCB_RefreshUFAuras(flags)
    end
  end

  UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, unitKey):CreateDisplay(displayType, auraType)
end

local function UFCB_CommitAuraManagerPreviewVisibility(unitKey, displayID, enabled)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:GetConfigUnit(unitKey)).auras

  local displays = ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.enabled = enabled == true
  ns.UFAuraFilters.NormalizeDisplay(display, displayID)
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
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:GetConfigUnit(unitKey)).auras

  local displays = ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.anchorPoint = anchorPoint
  display.relativePoint = relativePoint
  display.xOffset = xOffset
  display.yOffset = yOffset
  ns.UFAuraFilters.NormalizeDisplay(display, displayID)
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

UFCB_CreateAuraManagerPreviewDisplay = P:Def(
  "UFCB_CreateAuraManagerPreviewDisplay",
  UFCB_CreateAuraManagerPreviewDisplay
)
UFCB_CommitAuraManagerPreviewVisibility = P:Def(
  "UFCB_CommitAuraManagerPreviewVisibility",
  UFCB_CommitAuraManagerPreviewVisibility
)
UFCB_CommitAuraManagerPreviewPosition = P:Def(
  "UFCB_CommitAuraManagerPreviewPosition",
  UFCB_CommitAuraManagerPreviewPosition
)
ns.UFPreview.RegisterAuraManagerDisplayCreator(UFCB_CreateAuraManagerPreviewDisplay)
ns.UFPreview.RegisterAuraManagerVisibilityCommitter(UFCB_CommitAuraManagerPreviewVisibility)
ns.UFPreview.RegisterAuraManagerPositionCommitter(UFCB_CommitAuraManagerPreviewPosition)
UFCB_CreateCustomAuraEditor = P:Def("UFCB_CreateCustomAuraEditor", UFCB_CreateCustomAuraEditor)
UFCB_GetAuraManagerTreeLabel = P:Def("UFCB_GetAuraManagerTreeLabel", UFCB_GetAuraManagerTreeLabel)
UFCB_BuildAuraManagerTreeArgs = P:Def("UFCB_BuildAuraManagerTreeArgs", UFCB_BuildAuraManagerTreeArgs)
UFCB_BuildUnitAurasArgs = P:Def("UFCB_BuildUnitAurasArgs", UFCB_BuildUnitAurasArgs)
UFCB_FocusAuraSlotSpellID = P:Def("UFCB_FocusAuraSlotSpellID", UFCB_FocusAuraSlotSpellID)
UFCB_BuildAuraBlacklistArgs = P:Def("UFCB_BuildAuraBlacklistArgs", UFCB_BuildAuraBlacklistArgs)
UFCB_BuildAuraDisplayTabs = P:Def("UFCB_BuildAuraDisplayTabs", UFCB_BuildAuraDisplayTabs)
UFCB_BuildAuraFilterArgs = P:Def("UFCB_BuildAuraFilterArgs", UFCB_BuildAuraFilterArgs)
UFCB_BuildAuraGeneralArgs = P:Def("UFCB_BuildAuraGeneralArgs", UFCB_BuildAuraGeneralArgs)
UFCB_BuildAuraSpellIDArgs = P:Def("UFCB_BuildAuraSpellIDArgs", UFCB_BuildAuraSpellIDArgs)
UFCB_BuildAuraTabs = P:Def("UFCB_BuildAuraTabs", UFCB_BuildAuraTabs)

Config.BuildAuraTabs = UFCB_BuildAuraTabs
Config.BuildUnitAurasArgs = UFCB_BuildUnitAurasArgs
