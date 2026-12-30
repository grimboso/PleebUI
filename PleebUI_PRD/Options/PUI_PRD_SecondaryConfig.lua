local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local OptionsUtil = ns.OptionsUtil
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local tonumber = tonumber
local ipairs = ipairs
local pairs = pairs
local InlineGroup = OptionsUtil.InlineGroup
local PRD = ns.Modules.PRD
local Config = ns.PRDConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
local RESOURCE_COLOR_VALUES = Config.RESOURCE_COLOR_VALUES
local STACK_THRESHOLD_COLOR_VALUES = Config.STACK_THRESHOLD_COLOR_VALUES
local PRD_GetResourceColorMode = Config.GetResourceColorMode
local PRD_SetResourceColorMode = Config.SetResourceColorMode
local GetPRDState = Config.GetPRDState
local PRD_NewBuilder = Config.NewBuilder
local PRD_Reason = Config.Reason
local PRD_BuildFixedGroup = Config.BuildFixedGroup
local PRD_BuildFontArgs = Config.BuildFontArgs
local PRD_BuildLayoutGroup = Config.BuildLayoutGroup
local PRD_AddBarStyleGroups = Config.AddBarStyleGroups
local PRD_BuildCommonBarArgs = Config.BuildCommonBarArgs
local PRD_ArrangeSettingsSections = Config.ArrangeSettingsSections
local PRD_AddBuffPickerOptions = Config.AddBuffPickerOptions

local RESOURCE_ANCHOR_VALUES = {
  TOPLEFT = "Top left",
  TOP = "Top",
  TOPRIGHT = "Top right",
  LEFT = "Left",
  CENTER = "Center",
  RIGHT = "Right",
  BOTTOMLEFT = "Bottom left",
  BOTTOM = "Bottom",
  BOTTOMRIGHT = "Bottom right",
}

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
    name = "Show recharge time", order = 1, default = true, refresh = update, disabled = simpleRunes,
  })
  args.showReadyGlow = options:Toggle("showReadyGlow", {
    name = "Show ready glow", order = 2, default = true, refresh = update, disabled = simpleRunes,
  })
  args.completionAnimation = options:Select("completionAnimation", {
    name = "Completion animation", desc = "Changes the effect shown when a segment finishes recharging.",
    order = 3, default = "FADE", refresh = update, values = RESOURCE_COMPLETION_ANIMATION_VALUES,
    arg = PRD_Reason("Enable Show ready glow first."),
    disabled = simpleRunes and function(behavior)
      return simpleRunes(behavior) or behavior.showReadyGlow == false
    end,
  })
  args.rechargeDirection = options:Select("rechargeDirection", {
    name = "Recharge direction", order = 5, default = "LTR", refresh = update,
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
    order = 1, default = true, refresh = update,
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
  args.timerBorderSize = options:Range("timerBorderSize", {
    name = "Timer border thickness", order = 7, min = 0, max = 12, disabled = IsTimerOff,
  })
  args.timerBorderColor = options:Color("timerBorderColor", { name = "Timer border color", order = 8, disabled = IsTimerOff })
  args.showTimerText = options:Toggle("showTimerText", {
    name = "Show countdown", desc = "Shows the seconds left of Voidform on the timer.", order = 9, disabled = IsTimerOff,
  })
  args.timerTextSize = options:Range("timerTextSize", {
    name = "Countdown size", order = 10, min = 6, max = 32, disabled = IsCountdownOff,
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
      order = 2, default = true, disabled = resource.key == "IRONFUR" and IsDurationFill or nil,
    })
    args.dividerSize = options:Range("dividerSize", {
      name = "Tick thickness", order = 3, min = 1, max = 6, default = 1, arg = reason, disabled = IsOff,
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
    args.inactiveAlpha = options:Range("inactiveAlpha", {
      name = "Inactive segment opacity", order = 5, min = 0, max = 1, step = 0.05, isPercent = true, default = 0.15,
      hidden = function()
        return not (settings.perSegment == true or isRunes
          or resource.key == "ESSENCE" and behavior.completionAnimation == "PULSE")
      end,
    })
  end

  if definition.auraSpellIDs then
    args.showSpellIcon = options:Toggle("showSpellIcon", { name = "Show spell icon", order = 6, refresh = { secondaryLayout = true } })
    args.iconGap = options:Range("iconGap", {
      name = "Spacing between icon and bar", order = 7, min = 0, max = 20, default = 2, refresh = { secondaryLayout = true },
      arg = PRD_Reason("Enable Show spell icon first."),
      disabled = function() return settings.showSpellIcon ~= true end,
    })
  end

  if definition.cooldownCountSpellIDs then
    args.showIconCount = {
      type = "toggle", name = "Show count on spell icons", order = 8,
      get = function() return ns.ResourceCounts:GetEnabled(resource.key) end,
      set = function(_, value) ns.ResourceCounts:SetEnabled(resource.key, value) end,
    }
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
    order = 2, default = "NONE", values = RESOURCE_THRESHOLD_VALUES,
  })
  args.desaturateThreshold = options:Range("desaturateThreshold", {
    name = "Grayscale threshold", order = 3, min = 0, max = 50,
    arg = PRD_Reason("Choose a Grayscale threshold mode first."),
    disabled = function() return cues.desaturateMode == "NONE" end,
  })
  args.glowMode = options:Select("glowMode", {
    name = "Threshold glow", order = 4, default = "NONE", values = RESOURCE_THRESHOLD_VALUES,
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
      enabled = {
        type = "toggle", name = "Enable", order = 1,
        get = function() return settings.enabled ~= false end,
        set = function(_, value) PRD:SetSecondaryResourceEnabled(resource.key, value, resource.specID) end,
      },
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
  AnchorOption("Select", "point", { name = "Anchor point", order = 4, default = "CENTER", values = RESOURCE_ANCHOR_VALUES })
  AnchorOption("Range", "x", { name = "X position", order = 5, min = -2000, max = 2000, default = 0 })
  AnchorOption("Range", "y", { name = "Y position", order = 6, min = -2000, max = 2000, default = 0 })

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
