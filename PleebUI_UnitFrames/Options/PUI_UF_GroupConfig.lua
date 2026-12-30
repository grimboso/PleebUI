local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon    = ns.Addon
local OptionsUtil = ns.OptionsUtil
local P = ns.Pleebug:DropIn({})
local CopyValue = ns.Util.CopyValue
local InlineGroup = OptionsUtil.InlineGroup
local Config = ns.UFConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
local TEXT_ANCHOR_VALUES = Config.TEXT_ANCHOR_VALUES
local THREAT_INDICATOR_STYLE_VALUES = Config.THREAT_INDICATOR_STYLE_VALUES
local UFCB_BlockCombat = Config.BlockCombat
local UFCB_GetGroupedModule = Config.GetGroupedModule
local UFCB_GetGroupedDB = Config.GetGroupedDB
local UFCB_GetGroupedFramesEnabled = Config.GetGroupedFramesEnabled
local UFCB_SetGroupedModuleEnabled = Config.SetGroupedModuleEnabled
local UFCB_RefreshGroupedTestPreview = Config.RefreshGroupedTestPreview
local MergeGroupedRefreshFlags = Config.MergeGroupedRefreshFlags
local UFCB_RequestGroupedRefresh = Config.RequestGroupedRefresh
local UFCB_MutateGrouped = Config.MutateGrouped
local UFCB_BuildFixedGroup = Config.BuildFixedGroup
local UFCB_BuildGlobalFontToggle = Config.BuildGlobalFontToggle
local UFCB_BuildFontSelect = Config.BuildFontSelect
local UFCB_BuildOutlineSelect = Config.BuildOutlineSelect
local UFCB_BuildTextureSelect = Config.BuildTextureSelect
local UFCB_BuildHealthOverlayToggles = Config.BuildHealthOverlayToggles
local TEXT_KEYS = Config.TEXT_KEYS
local UFCB_BuildNameFormatOption = Config.BuildNameFormatOption
local UFCB_BuildTextPlacementArgs = Config.BuildTextPlacementArgs
local UFCB_BuildTextModeSelect = Config.BuildTextModeSelect
local UFCB_NewGroupedBuilder = Config.NewGroupedBuilder
local UFCB_BuildArenaPartyToggle = Config.BuildArenaPartyToggle
local UFCB_BuildAuraTabs = Config.BuildAuraTabs
local UFCB_BuildTestModeToggle = Config.BuildTestModeToggle

local GROUPED_GENERAL_COMMON_RESET_KEYS = {
  enabled = true,
  width = true,
  height = true,
  powerHeight = true,
  borderSize = true,
  useClassColor = true,
  showIncomingHeals = true,
  showDamageAbsorbs = true,
  showHealAbsorbs = true,
  healthTexture = true,
  powerTexture = true,
  absorbTexture = true,
  threatIndicator = true,
}

local PARTY_GENERAL_RESET_KEYS = {
  showMissingBuffs = true,
  missingBuffsThornsOnTanks = true,
  hideInRaid = true,
  showPlayer = true,
  showSolo = true,
  orientation = true,
  growthY = true,
  spacing = true,
  groupBy = true,
  sortDir = true,
  roleSortOrder = true,
  showRaidRoleStrip = true,
  raidRoleStripPosition = true,
  raidRoleStripXOffset = true,
  raidRoleStripYOffset = true,
  raidRoleStripSize = true,
  showLeader = true,
  showRoleIcon = true,
  roleIconPosition = true,
  roleIconXOffset = true,
  roleIconYOffset = true,
  roleIconSize = true,
  showRaidTarget = true,
  raidTargetAnchorPoint = true,
  raidTargetXOffset = true,
  raidTargetYOffset = true,
  raidTargetSize = true,
  showReadyCheck = true,
  showSummon = true,
  showInCombat = true,
  showCombatRes = true,
  showPhase = true,
  statusIconSize = true,
}

local RAID_GENERAL_RESET_KEYS = {
  showMissingBuffs = true,
  missingBuffsThornsOnTanks = true,
  hideBlizzard = true,
  enableMainTankFrames = true,
  growthDirection = true,
  rowSpacing = true,
  columnSpacing = true,
  lockMembersToGroup = true,
  groupSortOrientation = true,
  showGroupNumbers = true,
  enabledGroups = true,
  sortOrder = true,
  sortDir = true,
  roleSortOrder = true,
  numGroups = true,
  unitsPerColumn = true,
}

local GROUPED_GENERAL_COLOR_RESET_KEYS = {
  healthBar = true,
  healthMissing = true,
}

local FRAME_ORIENTATION_VALUES = {
  VERTICAL = "Vertical",
  HORIZONTAL = "Horizontal",
}

local ROLE_SORT_ORDER_VALUES = {
  ["TANK,DAMAGER,HEALER,NONE"] = "Tank → DPS → Healer",
  ["TANK,HEALER,DAMAGER,NONE"] = "Tank → Healer → DPS",
  ["DAMAGER,TANK,HEALER,NONE"] = "DPS → Tank → Healer",
  ["DAMAGER,HEALER,TANK,NONE"] = "DPS → Healer → Tank",
  ["HEALER,TANK,DAMAGER,NONE"] = "Healer → Tank → DPS",
  ["HEALER,DAMAGER,TANK,NONE"] = "Healer → DPS → Tank",
}

local SORT_DIRECTION_VALUES = {
  ASC = "Ascending",
  DESC = "Descending",
}

local LAYOUT_REFRESH = { layout = true }
local VISIBILITY_REFRESH = { visibility = true }
local RESIZE_REFRESH = { resize = true }

local function UFCB_GetGroupedDefaults(kind)
  return (kind == "raid" and ns.UFDefaults.GetRaidDefaults() or ns.UFDefaults.GetPartyDefaults()).profile
end

local function UFCB_BuildGroupedResetOption(kind)
  local isRaid = kind == "raid"
  local defaults = UFCB_GetGroupedDefaults(kind)

  local function ApplyDefaults(reloadAfterReset)
    local db = UFCB_GetGroupedDB(kind)

    for _, keys in ipairs({ GROUPED_GENERAL_COMMON_RESET_KEYS, isRaid and RAID_GENERAL_RESET_KEYS or PARTY_GENERAL_RESET_KEYS }) do
      for key in pairs(keys) do
        db[key] = CopyValue(defaults[key])
      end
    end

    for key in pairs(GROUPED_GENERAL_COLOR_RESET_KEYS) do
      db.colors[key] = CopyValue(defaults.colors[key])
    end

    local party = UFCB_GetGroupedModule("party")
    local resetArenaLayout = not ns.Client.IsForever and party.db.profile.usePartyFramesInArena == true
    if resetArenaLayout then
      party.db.profile.usePartyFramesInArena = false
    end

    if reloadAfterReset then return end

    if resetArenaLayout and isRaid and party:IsEnabled() then
      party:RefreshRoster()
    end
    UFCB_GetGroupedModule(kind):SafeRefresh()
    UFCB_RefreshGroupedTestPreview(kind)
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end

  local resetScope = isRaid
    and "Restore raid frame activation, layout, textures, health colors, threat indicator and group settings to defaults."
    or "Restore party frame activation, layout, textures, health colors, visibility conditions and group indicators to defaults."
  local resetArenaDescription = ns.Client.IsForever and "" or " This also resets the shared arena layout setting."
  local resetDescription = resetScope .. resetArenaDescription
    .. " Text, auras, cast bar, portrait and range opacity settings stay unchanged."

  return {
    type = "execute",
    name = "Reset layout and core settings",
    confirm = false,
    desc = resetDescription,
    order = 900,
    width = 0.8,
    func = function()
      if UFCB_BlockCombat() then return end

      local db = UFCB_GetGroupedDB(kind)
      local requiresReload = db.enabled ~= defaults.enabled
        or (isRaid and db.hideBlizzard ~= defaults.hideBlizzard)
        or (not isRaid and db.showPlayer ~= defaults.showPlayer)

      Addon:PUI_ConfirmAction({
        title = "Reset " .. kind .. " layout and core settings",
        text = resetDescription .. (requiresReload and "\n\nThis will reload the UI." or ""),
        yesText = requiresReload and "Reset + Reload" or "Reset",
        reloadUI = requiresReload,
        onYes = function()
          if UFCB_BlockCombat() then return end
          ApplyDefaults(requiresReload)
        end,
      })
    end,
  }
end

local function UFCB_ConfirmBlizzardRaidFramesHidden(_, value)
  if UFCB_BlockCombat() then
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    return
  end

  value = value == true

  if UFCB_GetGroupedDB("raid").hideBlizzard == value then
    return
  end

  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = "Changing Blizzard raid frames requires reloading the UI.",
    yesText = "Apply + Reload",
    reloadUI = true,
    onYes = function()
      UFCB_GetGroupedDB("raid").hideBlizzard = value
    end,
    onNo = function()
      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  })
end

local function UFCB_AddPartyLayoutArgs(args, options)
  local function IsSortedByRole(db)
    return db.groupBy == "ROLE"
  end

  args.core.args.showSelfInParty = options:Toggle("showPlayer", {
    name = "Show self in party", order = 5, refresh = VISIBILITY_REFRESH,
  })
  args.arrangement = UFCB_BuildFixedGroup("Arrangement", 50, {
    orientation = options:Select("orientation", { name = "Orientation", order = 4, values = FRAME_ORIENTATION_VALUES }),
    growthY = options:Select("growthY", {
      name = "Vertical growth", order = 5, values = { DOWN = "Down", UP = "Up" },
      disabled = function(db) return db.orientation == "HORIZONTAL" end,
    }),
    spacing = options:Range("spacing", { name = "Spacing", order = 6, min = 0, max = 40 }),
  })
  args.sorting = UFCB_BuildFixedGroup("Sorting", 51, {
    groupBy = options:Select("groupBy", {
      name = "Group by", order = 1, values = { INDEX = "Index", NAME = "Name", ROLE = "Role" }, refresh = LAYOUT_REFRESH,
    }),
    roleSortOrder = options:Select("roleSortOrder", {
      name = "Role order", order = 2, values = ROLE_SORT_ORDER_VALUES, refresh = LAYOUT_REFRESH,
      hidden = function(db) return not IsSortedByRole(db) end,
    }),
    sortDir = options:Select("sortDir", {
      name = "Sort direction", order = 3, values = SORT_DIRECTION_VALUES, refresh = LAYOUT_REFRESH, disabled = IsSortedByRole,
    }),
  })
  args.conditions = InlineGroup("Visibility", 60, {
    showSolo = options:Toggle("showSolo", {
      name = "Show party while solo", desc = "Show party frames while you are not in a group.", order = 5.5, refresh = VISIBILITY_REFRESH,
    }),
    hideInRaid = options:Toggle("hideInRaid", { name = "Hide in raid", order = 6, default = true, refresh = VISIBILITY_REFRESH }),
  })
end

local function UFCB_AddRaidLayoutArgs(args, options)
  local function IsFlatGrid(db)
    return db.lockMembersToGroup == false
  end

  local function IsSortedByRole(db)
    return db.sortOrder == "ROLE"
  end

  args.core.args.hideBlizzard = options:Toggle("hideBlizzard", {
    name = "Hide Blizzard raid frames (reload required)", order = 2,
    desc = "Fully disables Blizzard raid frames. Requires a UI reload.",
  })
  args.core.args.hideBlizzard.set = UFCB_ConfirmBlizzardRaidFramesHidden
  args.core.args.enableMainTankFrames = options:Toggle("enableMainTankFrames", {
    name = "Enable Main Tank Frames", order = 2.5, refresh = VISIBILITY_REFRESH,
  })
  args.arrangement = UFCB_BuildFixedGroup("Arrangement", 50, {
    growthDirection = options:Select("growthDirection", {
      name = "Growth direction", order = 4,
      values = {
        RIGHT_DOWN = "Right then down",
        LEFT_DOWN = "Left then down",
        RIGHT_UP = "Right then up",
        LEFT_UP = "Left then up",
      },
    }),
    rowSpacing = options:Range("rowSpacing", { name = "Row spacing", order = 5, min = 0, max = 20 }),
    columnSpacing = options:Range("columnSpacing", { name = "Column spacing", order = 6, min = 0, max = 20 }),
  })

  local displayGroups = {}
  for index = 1, 8 do
    displayGroups["group" .. index] = options:Toggle("enabledGroups", {
      name = tostring(index), order = index, width = "normal", default = true, refresh = LAYOUT_REFRESH,
      read = function(db)
        local enabledGroups = db.enabledGroups
        if not enabledGroups then return nil end
        local shown = enabledGroups[index]
        if shown == nil then
          shown = enabledGroups[tostring(index)]
        end
        return shown
      end,
      write = function(db, value)
        db.enabledGroups = db.enabledGroups or {}
        db.enabledGroups[index] = value
      end,
    })
  end

  args.groupLayout = UFCB_BuildFixedGroup("Raid groups", 52, {
    sortPerGroup = options:Toggle("lockMembersToGroup", {
      name = "Sort per Group", order = 1, default = true, refresh = LAYOUT_REFRESH,
      desc = "Keep raid members in their own raid groups instead of filling one flat grid.",
    }),
    groupSortOrientation = options:Select("groupSortOrientation", {
      name = "Group Orientation", order = 2, values = FRAME_ORIENTATION_VALUES, refresh = LAYOUT_REFRESH, disabled = IsFlatGrid,
    }),
    showGroupNumbers = options:Toggle("showGroupNumbers", {
      name = "Show group numbers", order = 3, default = true, refresh = LAYOUT_REFRESH, disabled = IsFlatGrid,
      desc = "Label each raid group when Sort per Group is enabled.",
    }),
    displayGroups = {
      type = "group",
      name = "Display groups",
      order = 4,
      inline = true,
      disabled = options:Condition(IsFlatGrid),
      args = displayGroups,
    },
  })
  args.layout = UFCB_BuildFixedGroup("Sorting", 53, {
    sortOrder = options:Select("sortOrder", {
      name = "Sort method", order = 1, values = { INDEX = "Group order", NAME = "Name", ROLE = "Role" },
    }),
    roleSortOrder = options:Select("roleSortOrder", {
      name = "Role order", order = 2, values = ROLE_SORT_ORDER_VALUES, refresh = LAYOUT_REFRESH,
      hidden = function(db) return not IsSortedByRole(db) end,
    }),
    sortDirection = options:Select("sortDir", {
      name = "Sort direction", order = 3, values = SORT_DIRECTION_VALUES, disabled = IsSortedByRole,
    }),
    numGroups = options:Range("numGroups", {
      name = "Groups", order = 4, min = 1, max = ns.UFLayout.GetRaidMaxAllowedGroups(), refresh = LAYOUT_REFRESH,
      read = ns.UFLayout.GetRaidEffectiveNumGroups,
    }),
    unitsPerColumn = options:Range("unitsPerColumn", {
      name = "Units per column", order = 5, min = 1, max = 5,
      disabled = function(db) return not IsFlatGrid(db) end,
    }),
  })
end

local function UFCB_BuildGroupedLayoutArgs(kind)
  local isRaid = kind == "raid"
  local options = UFCB_NewGroupedBuilder(kind, { appearance = true })
  local colors = UFCB_NewGroupedBuilder(kind, nil, "colors")

  local function Texture(key, name, order, read)
    return UFCB_BuildTextureSelect(options, key, { name = name, order = order, read = read, refresh = { textures = true } })
  end

  local health = UFCB_BuildHealthOverlayToggles(options, { healthPrediction = true })
  health.useClassColor = options:Toggle("useClassColor", {
    name = "Use class color", order = 1, default = true, refresh = { healthColor = true },
  })
  health.color = colors:Color("healthBar", {
    name = "Color", order = 2, hasAlpha = false, refresh = { healthColor = true },
    hidden = function() return UFCB_GetGroupedDB(kind).useClassColor ~= false end,
  })
  health.backgroundColor = colors:Color("healthMissing", {
    name = "Background color", order = 3, refresh = { healthMissingColor = true },
  })

  local args = {
    core = InlineGroup("Feature", 1, {
      reset = UFCB_BuildGroupedResetOption(kind),
      enabled = {
        type = "toggle",
        name = isRaid and "Enable raid frames (reload required)" or "Enable party frames (reload required)",
        desc = "Changing this setting requires a UI reload.",
        order = 1,
        get = function() return UFCB_GetGroupedFramesEnabled(kind) end,
        set = function(_, value) UFCB_SetGroupedModuleEnabled(kind, value) end,
      },
      usePartyFramesInArena = UFCB_BuildArenaPartyToggle(4),
    }),
    size = UFCB_BuildFixedGroup("Size", 10, {
      width = options:Range("width", { name = "Width", order = 1, min = isRaid and 40 or 80, max = 400, refresh = RESIZE_REFRESH }),
      height = options:Range("height", { name = "Height", order = 2, min = 12, max = 80, refresh = RESIZE_REFRESH }),
    }),
    health = UFCB_BuildFixedGroup("Health bar", 20, health),
    power = UFCB_BuildFixedGroup("Power bar", 30, {
      hidePower = options:Toggle("showPower", {
        name = "Hide power", desc = "Hide the power bar and its text.", order = 0.5, refresh = { power = true },
        read = function(db) return db.showPower == false end,
        write = function(db, hide) db.showPower = not hide end,
      }),
      height = options:Range("powerHeight", { name = "Height", order = 3, min = 0, max = 20, refresh = { power = true } }),
      backgroundColor = colors:Color("powerMissing", {
        name = "Background color", order = 2, refresh = { powerMissingColor = true },
      }),
    }),
    textures = UFCB_BuildFixedGroup("Textures", 40, {
      healthTexture = Texture("healthTexture", "Health texture", 10),
      powerTexture = Texture("powerTexture", "Power texture", 20),
      absorbTexture = Texture("absorbTexture", "Absorb texture", 30, function(db)
        return db.absorbTexture or db.healthTexture
      end),
    }),
    border = UFCB_BuildFixedGroup("Border", 45, {
      thickness = options:Range("borderSize", { name = "Thickness", order = 4, min = 0, max = 8, refresh = RESIZE_REFRESH }),
    }),
    range = InlineGroup("Range", 70, {
      opacity = UFCB_NewGroupedBuilder(kind, { range = true }, "range"):Range("outOfRangeAlpha", {
        name = "Out-of-range opacity", order = 10, min = 0, max = 1, step = 0.05, isPercent = true,
      }),
    }),
  }

  if isRaid then
    UFCB_AddRaidLayoutArgs(args, options)
  else
    UFCB_AddPartyLayoutArgs(args, options)
  end

  return args
end

-- A group with a toggle, position, offsets and size for one indicator icon.
-- keys holds the saved keys, which are also the option keys.
local function UFCB_BuildIndicatorIconGroup(options, name, order, keys, refresh, maxSize)
  local function IsOff(db)
    return db[keys.show] == false
  end

  local function Range(key, label, rangeOrder, min, max)
    return options:Range(key, { name = label, order = rangeOrder, min = min, max = max, refresh = refresh, disabled = IsOff })
  end

  return InlineGroup(name, order, {
    [keys.show] = options:Toggle(keys.show, { name = "Toggle", order = 1, default = true, refresh = refresh }),
    [keys.anchor] = options:Select(keys.anchor, {
      name = "Anchor Point", order = 2, values = TEXT_ANCHOR_VALUES, refresh = refresh, disabled = IsOff,
    }),
    [keys.offsetX] = Range(keys.offsetX, "X offset", 3, -64, 64),
    [keys.offsetY] = Range(keys.offsetY, "Y offset", 4, -64, 64),
    [keys.size] = Range(keys.size, "Size", 5, 8, maxSize),
  })
end

local function UFCB_BuildGroupedIndicatorArgs(kind)
  local options = UFCB_NewGroupedBuilder(kind, { indicators = true, indicatorStatus = true })
  local threat = UFCB_NewGroupedBuilder(kind, { threat = true }, "threatIndicator")
  local roleStripRefresh = { indicators = true, indicatorRaidRoleStrip = true }

  local function IsThreatOff(indicator)
    return indicator.enabled == false
  end

  local function StatusToggle(key, name, order)
    return options:Toggle(key, { name = name, order = order, default = true })
  end

  local function RoleStripToggle(key, name, order)
    return options:Toggle(key, {
      name = name, order = order, default = true, refresh = roleStripRefresh,
      disabled = function(db) return db.showRaidRoleStrip == false end,
    })
  end

  local raidRoleStrip = UFCB_BuildIndicatorIconGroup(options, "Raid role strip", 1, {
    show = "showRaidRoleStrip", anchor = "raidRoleStripPosition",
    offsetX = "raidRoleStripXOffset", offsetY = "raidRoleStripYOffset", size = "raidRoleStripSize",
  }, roleStripRefresh, 32)
  raidRoleStrip.args.showLeader = RoleStripToggle("showLeader", "Show leader", 6)
  if kind == "raid" then
    raidRoleStrip.args.showRaidAssistant = RoleStripToggle("showRaidAssistant", "Show raid assistant", 7)
    raidRoleStrip.args.showMainTank = RoleStripToggle("showMainTank", "Show main tank", 8)
    raidRoleStrip.args.showMainAssist = RoleStripToggle("showMainAssist", "Show main assist", 9)
  end

  local args = {
    helper = {
      type = "description",
      name = "Configure aggro, role, raid target, ready check, combat, resurrection, and phase indicators.",
      order = 0,
      fontSize = "medium",
    },
    aggro = UFCB_BuildFixedGroup("Aggro indicator", 0.5, {
      enabled = threat:Toggle("enabled", { name = "Enable", order = 0.1, default = true }),
      style = threat:Select("style", {
        name = "Style", order = 0.2, values = THREAT_INDICATOR_STYLE_VALUES, disabled = IsThreatOff,
      }),
      thickness = threat:Range("borderSize", { name = "Border thickness", order = 0.3, min = 0, max = 12, disabled = IsThreatOff }),
    }),
    raidRoleStrip = raidRoleStrip,
    roleIcon = UFCB_BuildIndicatorIconGroup(options, "Group role icon", 2, {
      show = "showRoleIcon", anchor = "roleIconPosition",
      offsetX = "roleIconXOffset", offsetY = "roleIconYOffset", size = "roleIconSize",
    }, { indicators = true, indicatorGroupRole = true }, 32),
    raidMarker = UFCB_BuildIndicatorIconGroup(options, "Raid marker", 3, {
      show = "showRaidTarget", anchor = "raidTargetAnchorPoint",
      offsetX = "raidTargetXOffset", offsetY = "raidTargetYOffset", size = "raidTargetSize",
    }, { indicators = true, indicatorRaidTarget = true }, 60),
    remainingIndicators = InlineGroup("Remaining indicators", 4, {
      showReadyCheck = StatusToggle("showReadyCheck", "Show ready check", 1),
      showSummon = StatusToggle("showSummon", "Show summon", 2),
      showInCombat = StatusToggle("showInCombat", "Show in combat", 3),
      showCombatRes = StatusToggle("showCombatRes", "Show battle resurrection", 4),
      showPhase = StatusToggle("showPhase", "Show phase", 5),
      statusIconSize = options:Range("statusIconSize", { name = "Size", order = 6, min = 8, max = 48 }),
    }),
  }

  if ns.Client.IsForever then
    args.missingBuffs = InlineGroup("Missing buffs", 5, {
      enabled = options:Toggle("showMissingBuffs", {
        name = "Show missing buffs", order = 1, refresh = { indicators = true },
        desc = "Shows buffs you know how to cast on group members who are missing them. Only active out of combat.",
      }),
      thornsOnTanks = PLAYER_CLASS == "DRUID" and options:Toggle("missingBuffsThornsOnTanks", {
        name = "Thorns only on tanks", order = 2, refresh = { indicators = true },
        disabled = function(db) return db.showMissingBuffs ~= true end,
      }) or nil,
    })
  end

  return args
end

local function UFCB_BuildGroupedTextArgs(groupedKind, kind)
  local keys = TEXT_KEYS[kind]
  local colorKey = kind .. "Text"
  local options = UFCB_NewGroupedBuilder(groupedKind, { text = true }, "text")
  local colors = UFCB_NewGroupedBuilder(groupedKind, { text = true }, "colors")

  local args = UFCB_BuildTextPlacementArgs(options, keys)
  args.useGlobalFont = UFCB_BuildGlobalFontToggle(options, keys.font, keys.globalFont, {})
  args.font = UFCB_BuildFontSelect(options, keys.font, keys.globalFont, {})
  args.outline = UFCB_BuildOutlineSelect(options, keys.outline, {}, function(text)
    return text[keys.outline] or text.outline
  end)
  args[kind .. "TextColor"] = colors:Color(colorKey, {})
  args.resetSection = {
    type = "execute",
    confirm = true,
    confirmText = "Restore this frame's " .. kind .. " settings to defaults?",
    desc = "Restore only this " .. kind .. " section.",
    width = "full",
    func = function()
      if UFCB_BlockCombat() then return end

      local defaults = UFCB_GetGroupedDefaults(groupedKind)

      UFCB_MutateGrouped(groupedKind, { text = true }, function(db)
        for _, key in ipairs({
          keys.size, keys.font, keys.globalFont, keys.outline, keys.anchor, keys.offsetX, keys.offsetY, keys.mode or "nameFormat",
        }) do
          db.text[key] = CopyValue(defaults.text[key])
        end

        db.colors[colorKey] = CopyValue(defaults.colors[colorKey])

        if kind == "name" then
          db.colors.useClassForNames = defaults.colors.useClassForNames
        end
      end)

      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  }

  if keys.mode then
    args.mode = UFCB_BuildTextModeSelect(options, keys.mode)
  end

  if kind == "name" then
    args.classColoredNames = colors:Toggle("useClassForNames", { name = "Use class color", order = 65 })
    if ns.Client.IsForever then
      args.nameFormat = UFCB_BuildNameFormatOption(options)
    end
  end

  return args
end

local function UFCB_BuildGroupedDispelArgs(kind)
  local options = UFCB_NewGroupedBuilder(kind)
  local highlight = UFCB_NewGroupedBuilder(kind, { auras = true, highlightPresentation = true }, "debuffHighlight")
  local stateRefresh = { auras = true, highlightState = true }

  -- One saved mode holds both toggles: NONE, FILL, GLOW or BOTH.
  local function HighlightToggle(mode, otherMode, name, order)
    local function Has(db, wanted)
      return db.debuffHighlighting == wanted or db.debuffHighlighting == "BOTH"
    end

    return options:Toggle("debuffHighlighting", {
      name = name, order = order, refresh = stateRefresh,
      read = function(db) return Has(db, mode) end,
      write = function(db, enabled)
        if Has(db, otherMode) then
          db.debuffHighlighting = enabled and "BOTH" or otherMode
        else
          db.debuffHighlighting = enabled and mode or "NONE"
        end
      end,
    })
  end

  local function IsIconOff(settings)
    return settings.blizzardIndicator ~= true
  end

  local function IconRange(key, name, order, min, max)
    return highlight:Range(key, { name = name, order = order, min = min, max = max, disabled = IsIconOff })
  end

  return {
    highlighting = UFCB_BuildFixedGroup("Dispel highlighting", 1, {
      healthColor = HighlightToggle("FILL", "GLOW", "Color health bar", 1),
      border = HighlightToggle("GLOW", "FILL", "Show border", 2),
      borderSize = highlight:Range("borderSize", {
        name = "Border thickness", order = 3, min = 0, max = 12,
        disabled = function()
          local mode = UFCB_GetGroupedDB(kind).debuffHighlighting
          return mode ~= "GLOW" and mode ~= "BOTH"
        end,
      }),
    }),
    blizzardIndicatorSettings = InlineGroup("Blizzard dispel icon", 4, {
      enabled = highlight:Toggle("blizzardIndicator", { name = "Blizzard dispel icon", order = 1, refresh = stateRefresh }),
      size = IconRange("blizzardIndicatorSize", "Size", 2, 8, 48),
      position = highlight:Select("blizzardIndicatorPosition", {
        name = "Anchor", order = 3, values = TEXT_ANCHOR_VALUES, disabled = IsIconOff,
      }),
      xOffset = IconRange("blizzardIndicatorXOffset", "X offset", 4, -50, 50),
      yOffset = IconRange("blizzardIndicatorYOffset", "Y offset", 5, -50, 50),
    }),
  }
end

local function UFCB_BuildGroupedAuraArgs(kind)
  local function GetAuras()
    local auras = UFCB_GetGroupedDB(kind).auras
    auras.kind = kind
    return auras
  end

  local defaults = UFCB_GetGroupedDefaults(kind).auras
  defaults.kind = kind

  return UFCB_BuildAuraTabs({
    getAuras = GetAuras,
    refresh = function(flags)
      UFCB_RequestGroupedRefresh(kind, MergeGroupedRefreshFlags({ auras = true }, flags))
    end,
    defaults = defaults,
    unitKey = kind,
    AddGeneralArgs = function(args, options)
      args.enabled = options:Toggle("enabled", {
        name = "Enable auras", desc = "Turns all auras on these frames on or off.", order = 1,
      })
      args.disableSwipe = options:Toggle("disableSwipe", { name = "Hide swipe", order = 6.1 })
      args.disableCountdownText = options:Toggle("disableCountdownText", { name = "Hide countdown", order = 6.2 })
      args.testModePreview = InlineGroup("Frame test mode", 10.5, {
        testMode = UFCB_BuildTestModeToggle("uf." .. kind, "Show test frames", 0.5),
        info = {
          type = "description",
          name = "Shows example frames with your layout. Use the Test Mode toolbar to change the number of frames, the activity and the cast bars.",
          order = 1,
          fontSize = "medium",
        },
      })
    end,
  })
end
UFCB_BuildGroupedIndicatorArgs = P:Def("UFCB_BuildGroupedIndicatorArgs", UFCB_BuildGroupedIndicatorArgs)
UFCB_AddPartyLayoutArgs = P:Def("UFCB_AddPartyLayoutArgs", UFCB_AddPartyLayoutArgs)
UFCB_AddRaidLayoutArgs = P:Def("UFCB_AddRaidLayoutArgs", UFCB_AddRaidLayoutArgs)
UFCB_BuildGroupedAuraArgs = P:Def("UFCB_BuildGroupedAuraArgs", UFCB_BuildGroupedAuraArgs)
UFCB_BuildGroupedDispelArgs = P:Def("UFCB_BuildGroupedDispelArgs", UFCB_BuildGroupedDispelArgs)
UFCB_BuildGroupedLayoutArgs = P:Def("UFCB_BuildGroupedLayoutArgs", UFCB_BuildGroupedLayoutArgs)
UFCB_BuildGroupedResetOption = P:Def("UFCB_BuildGroupedResetOption", UFCB_BuildGroupedResetOption)
UFCB_BuildGroupedTextArgs = P:Def("UFCB_BuildGroupedTextArgs", UFCB_BuildGroupedTextArgs)
UFCB_BuildIndicatorIconGroup = P:Def("UFCB_BuildIndicatorIconGroup", UFCB_BuildIndicatorIconGroup)
UFCB_ConfirmBlizzardRaidFramesHidden = P:Def("UFCB_ConfirmBlizzardRaidFramesHidden", UFCB_ConfirmBlizzardRaidFramesHidden)
UFCB_GetGroupedDefaults = P:Def("UFCB_GetGroupedDefaults", UFCB_GetGroupedDefaults)

Config.RESIZE_REFRESH = RESIZE_REFRESH
Config.BuildGroupedLayoutArgs = UFCB_BuildGroupedLayoutArgs
Config.BuildGroupedIndicatorArgs = UFCB_BuildGroupedIndicatorArgs
Config.BuildGroupedTextArgs = UFCB_BuildGroupedTextArgs
Config.BuildGroupedDispelArgs = UFCB_BuildGroupedDispelArgs
Config.BuildGroupedAuraArgs = UFCB_BuildGroupedAuraArgs
