local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local IconSettings = ns.PCMIconSettings
local DB = ns.PCM_DBExports
local GetPCMRoot = DB.GetConfiguredRoot
local Options = ns.PCMOptions
local Config = ns.PCMConfig
local _PCM_NavigateAfterAceExecute = Config.NavigateAfterAceExecute
local _PCM_RefreshBuffIconViewer = Config.RefreshBuffIconViewer
local _PCM_BuildIconOverrideArgs = Config.BuildIconOverrideArgs
local _PCM_BuildBuffIconsTabArgs = Config.BuildBuffIconsTabArgs
local _PCM_BuildEssentialGlowArgs = Config.BuildEssentialGlowArgs
local ICON_INHERIT = Config.ICON_INHERIT
local ICON_SETTING_SOURCES = Config.ICON_SETTING_SOURCES
local _PCM_AddCueGlowOptions = Config.AddCueGlowOptions
local _PCM_AddViewerRefreshGlowOptions = Config.AddViewerRefreshGlowOptions
local _PCM_AddViewerCueGlowOptions = Config.AddViewerCueGlowOptions
local _PCM_BuildCooldownViewerTreeArgs = Config.BuildCooldownViewerTreeArgs
local _PCM_BuildEssentialTabArgs = Config.BuildEssentialTabArgs
local _PCM_BuildBuffBarsTabArgs = Config.BuildBuffBarsTabArgs
local _PCM_GetCustomBarsRootLists = Config.GetCustomBarsRootLists
local _PCM_GetCustomBarSpellList = Config.GetCustomBarSpellList
local _PCM_BuildCustomBarsManagerArgs = Config.BuildCustomBarsManagerArgs

local PCM_CONSUMABLE_TRACKER_VALUE = "__PUI_PCM_CONSUMABLE_TRACKER"
local PCM_CREATE_GROUP_VALUE = "__PUI_SEPARATOR_BEFORE__PCM_CREATE_GROUP"

local function _PCM_GetGroupValues(kind, record)
  local values = {}
  local groups = ns.PCMGroupManager:GetGroups()
  if record.viewerKey == "ConsumableTracker" then
    values[PCM_CONSUMABLE_TRACKER_VALUE] = "Consumable Tracker"
  end
  for index = 1, #groups.order do
    local groupID = groups.order[index]
    local group = groups.byID[groupID]
    if group
      and group.kind == kind
      and (group.isDefault ~= true
        or record.viewerKey == "ConsumableTracker"
        or group.defaultViewerKey == record.viewerKey)
    then
      values[groupID] = group.name
    end
  end
  values[PCM_CREATE_GROUP_VALUE] = "Create new group"
  return values
end

local function _PCM_GetGroupSorting(kind, record)
  local sorting = {}
  local groups = ns.PCMGroupManager:GetGroups()
  if record.viewerKey == "ConsumableTracker" then
    sorting[#sorting + 1] = PCM_CONSUMABLE_TRACKER_VALUE
  end
  for index = 1, #groups.order do
    local groupID = groups.order[index]
    local group = groups.byID[groupID]
    if group
      and group.kind == kind
      and (group.isDefault ~= true
        or record.viewerKey == "ConsumableTracker"
        or group.defaultViewerKey == record.viewerKey)
    then
      sorting[#sorting + 1] = groupID
    end
  end
  sorting[#sorting + 1] = PCM_CREATE_GROUP_VALUE
  return sorting
end

local function _PCM_IsGroupStructureLocked()
  return ns.PCMGroupManager:IsStructureLocked()
end

local function _PCM_AddEntryCueGlowOptions(args, viewerKey, entry, order)
  local function Refresh()
    Cooldowns:RefreshIndividualIconSettings(viewerKey)
  end

  local function GetSpellID()
    return IconSettings:GetField(entry, "appearance", "cueGlowSpellID")
  end

  local function SetSpellID(spellID)
    IconSettings:SetField(entry, "appearance", "cueGlowSpellID", spellID)
    Refresh()
  end

  -- A buff entered by ID can be missing from the Cooldown Manager list.
  local function GetUnlistedKey(values)
    local spellID = GetSpellID()
    local key = spellID and tostring(spellID)
    return key and not values[key] and key or nil
  end

  args.cueGlowSpell = {
    type = "select",
    name = "Glow while a buff is active",
    desc = "Glows while you have this buff. Buffs not currently shown in the Cooldown Manager are grey.",
    order = order,
    values = function()
      local values = CopyTable((_PCM_GetCustomBarSpellList("aura")))
      values.none = "None"
      local key = GetUnlistedKey(values)
      if key then
        values[key] = (C_Spell.GetSpellName(tonumber(key)) or "Spell") .. " (" .. key .. ")"
      end
      return values
    end,
    sorting = function()
      local values, sorting = _PCM_GetCustomBarSpellList("aura")
      local key = GetUnlistedKey(values)
      if key then
        sorting = CopyTable(sorting)
        table.insert(sorting, 2, key)
      end
      return sorting
    end,
    get = function()
      local spellID = GetSpellID()
      return spellID and tostring(spellID) or "none"
    end,
    set = function(_, value)
      SetSpellID(value ~= "none" and tonumber(value) or nil)
    end,
  }
  args.cueGlowSpellID = {
    type = "input",
    name = "Buff spell ID",
    desc = "For a buff that is not in the list. Leave empty for no glow.",
    order = order + 0.1,
    validate = function(_, value)
      if value == nil or value == "" then
        return true
      end
      local spellID = tonumber(value)
      if not spellID or spellID <= 0 or spellID ~= math.floor(spellID) then
        return "Enter a whole spell ID."
      end
      return C_Spell.GetSpellName(spellID) and true or "Spell not found. Check the spell ID."
    end,
    get = function()
      local spellID = GetSpellID()
      return spellID and tostring(spellID) or ""
    end,
    set = function(_, value)
      SetSpellID(tonumber(value))
    end,
  }
  _PCM_AddCueGlowOptions(args, order + 0.2, {
    shared = DB.GetViewerCueGlowDB(viewerKey),
    sharedLabel = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
    Get = function(key) return IconSettings:GetField(entry, "appearance", key) end,
    Set = function(key, value) IconSettings:SetField(entry, "appearance", key, value) end,
    Refresh = Refresh,
    IsHidden = function() return GetSpellID() == nil end,
  })
end

local function _PCM_BuildGroupEntryArgs(groupID, record, order)
  local entry = record.entry
  local recordKey = entry.catalogKey
  local kind = record.viewerKey == "BuffBarCooldownViewer" and "BAR" or "ICON"
  local groupData = ns.PCMGroupManager:GetGroups().byID[groupID]
  local groupManager = ns.PCMGroupManager
  local placementArgs = {
    group = {
      type = "select",
      name = "Group",
      order = 1,
      values = function()
        return _PCM_GetGroupValues(kind, record)
      end,
      sorting = function()
        return _PCM_GetGroupSorting(kind, record)
      end,
      get = function()
        return record.__puiPCMGroupID
      end,
      disabled = _PCM_IsGroupStructureLocked,
      set = function(_, value)
        if record.viewerKey == "ConsumableTracker" and value == PCM_CONSUMABLE_TRACKER_VALUE then
          if ns.PCMGroupManager:ClearRecordAssignment(recordKey) then
            Cooldowns:ConsumableTracker_Rebuild()
          end
          return
        end
        if value == PCM_CREATE_GROUP_VALUE then
          if ns.PCMGroupManager:CreateGroupForRecord(recordKey) and record.viewerKey == "ConsumableTracker" then
            Cooldowns:ConsumableTracker_Rebuild()
          end
          return
        end
        if ns.PCMGroupManager:MoveRecord(recordKey, value) and record.viewerKey == "ConsumableTracker" then
          Cooldowns:ConsumableTracker_Rebuild()
        end
      end,
    },
  }

  if not groupManager:CanReorderRecord(groupData, record) then
    placementArgs.orderSource = {
      type = "description",
      name = record.viewerKey == "ConsumableTracker"
        and "Consumables are placed after Blizzard entries. Use Order under Consumables to arrange them."
        or "Order follows Blizzard Cooldown Manager. Reorder this entry in /cdm.",
      order = 2,
    }
  else
    placementArgs.moveStatus = {
      type = "description",
      order = 4,
      hidden = function()
        local group = groupManager:GetActiveGroup(groupID)
        local secondRecord = group and group.records[2]
        return not _PCM_IsGroupStructureLocked() and secondRecord
          and (not groupData.isDefault or secondRecord.viewerKey == record.viewerKey)
      end,
      name = function()
        if _PCM_IsGroupStructureLocked() then
          return "Icon order is locked while the game restricts addon access."
        end
        return "Add another entry to this group to change the order."
      end,
    }
    local previousLabel, nextLabel = groupManager:GetOrderDirections(groupData)
    placementArgs.moveUp = {
      type = "execute",
      name = previousLabel,
      order = 2,
      disabled = function()
        return order <= 1 or _PCM_IsGroupStructureLocked()
      end,
      func = function()
        ns.PCMGroupManager:MoveRecord(recordKey, groupID, order - 1)
      end,
    }
    placementArgs.moveDown = {
      type = "execute",
      name = nextLabel,
      order = 3,
      disabled = function()
        local group = groupManager:GetActiveGroup(groupID)
        local nextRecord = group and group.records[order + 1]
        return _PCM_IsGroupStructureLocked() or not nextRecord
          or (groupData.isDefault and nextRecord.viewerKey ~= record.viewerKey)
      end,
      func = function()
        ns.PCMGroupManager:MoveRecord(recordKey, groupID, order + 1)
      end,
    }
  end

  local args = {
    placement = {
      type = "group",
      name = "Placement",
      order = 1,
      inline = true,
      args = placementArgs,
    },
  }

  if record.viewerKey == "ConsumableTracker" then
    args.description = {
      type = "description",
      name = "Timer and appearance use Items & racials settings. Layout uses this group.",
      order = 10,
    }
    args.editItem = {
      type = "execute",
      name = "Edit item settings",
      order = 11,
      func = function()
        local definitions = Cooldowns:GetConsumableTrackerDefinitions()
        for index = 1, #definitions do
          local definition = definitions[index]
          if Cooldowns:GetConsumableTrackerRecordKey(definition.key) == recordKey then
            Options.itemReturnPath = { "CooldownManager", "groups", groupID, "entries", recordKey }
            _PCM_NavigateAfterAceExecute({ "CooldownManager", "consumables", "slots", definition.key })
            return
          end
        end
      end,
    }
  elseif kind == "ICON" then
    local appearanceArgs = _PCM_BuildIconOverrideArgs(record.viewerKey, entry)
    for key, option in pairs(appearanceArgs) do
      option.order = option.order + 10
      args[key] = option
    end
  else
    args.description = {
      type = "description",
      name = "This bar uses the appearance settings of its Buff Bar group. Only the glow for a chosen buff is set here.",
      order = 10,
    }
  end
  if record.viewerKey ~= "ConsumableTracker" then
    _PCM_AddEntryCueGlowOptions(args, record.viewerKey, entry, 200)
  end
  if kind == "ICON" and record.viewerKey ~= "ConsumableTracker" then
    local inheritedValues = {
      swipeSource = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe.forceCooldownSwipe == true and "Disabled" or "Enabled"
      end,
      swipeShow = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe[entry.settingsFamily == "buff" and "duration" or "cooldown"] ~= false
      end,
      durationSwipe = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe.duration ~= false
      end,
      swipeGCD = function()
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        return swipe.gcd ~= false
      end,
      cooldownShow = function()
        if entry.settingsFamily == "buff" then return Cooldowns:GetDurationCountEnabled(record.viewerKey) end
        return Cooldowns:GetCooldownCountEnabled(record.viewerKey)
      end,
      durationText = function() return Cooldowns:GetDurationCountEnabled(record.viewerKey) end,
      chargeShow = function()
        if entry.settingsFamily == "buff" then return Cooldowns:GetBuffCountEnabled(record.viewerKey) end
        return IconSettings:GetInheritedCountVisibility(entry, Cooldowns:GetChargeCountEnabled(record.viewerKey))
      end,
      keybindShow = function() return Cooldowns:GetKeybindTextEnabled(record.viewerKey) end,
    }
    for key, resolveValue in pairs(inheritedValues) do
      local option = args[key]
      if option then
        if key ~= "swipeSource" then
          local source = key == "chargeShow" and ns.ResourceSettings:GetCooldownCountResourceKey(entry)
            and "resource" or ICON_SETTING_SOURCES[record.viewerKey]
          option.desc = (option.desc and option.desc .. "\n\n" or "")
            .. "Use " .. source .. " settings to follow its current Show or Hide choice."
        end
        local values = option.values
        option.values = function()
          local effective = resolveValue()
          local source = key == "chargeShow" and ns.ResourceSettings:GetCooldownCountResourceKey(entry)
            and "resource" or ICON_SETTING_SOURCES[record.viewerKey]
          values[ICON_INHERIT] = "Use " .. source .. " settings ("
            .. (type(effective) == "boolean" and (effective and "Show" or "Hide") or effective) .. ")"
          return values
        end
      end
    end
    args.inheritance = {
      type = "description",
      order = 4,
      name = function()
        local source = IconSettings:GetField(entry, "swipe", "source")
        local swipe = DB.GetViewerSwipeDB(record.viewerKey)
        local effective = source or (swipe.forceCooldownSwipe == true and "COOLDOWN" or "AUTOMATIC")
        local owner = source and "This icon" or ICON_SETTING_SOURCES[record.viewerKey] .. " settings"
        local countSource = ns.ResourceSettings:GetCooldownCountResourceKey(entry)
          and "resource settings" or ICON_SETTING_SOURCES[record.viewerKey] .. " settings"
        return "Buff duration timer: " .. (effective == "COOLDOWN" and "Disabled" or "Enabled")
          .. " (" .. owner .. "). Text and timers use " .. ICON_SETTING_SOURCES[record.viewerKey]
          .. " settings; counts use " .. countSource .. ". Layout uses this group."
      end,
    }
    args.inheritedTimer = {
      type = "execute",
      name = "Reset timer overrides",
      desc = "Clears this icon's duration timer, swipe visibility and countdown overrides. Uses shared timer settings; swipe colors, edges, direction, fonts and appearance stay unchanged.",
      order = 70,
      func = function()
        for _, field in ipairs({ "source", "show", "showDuration", "showGCD" }) do
          IconSettings:SetField(entry, "swipe", field, nil)
        end
        for _, field in ipairs({ "show", "durationShow", "rechargeShow" }) do
          IconSettings:SetField(entry, "cooldown", field, nil)
        end
        Cooldowns:RefreshIndividualIconSettings(record.viewerKey)
      end,
    }
    args.editInherited = {
      type = "execute",
      name = "Edit " .. ICON_SETTING_SOURCES[record.viewerKey] .. " timer settings",
      order = 5,
      func = function()
        local groupIDs = {
          EssentialCooldownViewer = "essential", UtilityCooldownViewer = "utility",
          BuffIconCooldownViewer = "buff-icons",
        }
        _PCM_NavigateAfterAceExecute({ "CooldownManager", "groups", groupIDs[record.viewerKey], "timer" })
      end,
    }
  end
  return Options:BuildSections(args)
end

local function _PCM_BuildCustomGroupSettings(groupID, group)
  local layout = group.layout
  local args = {
    name = {
      type = "input",
      name = "Group name",
      order = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return group.name end,
      set = function(_, value) ns.PCMGroupManager:RenameGroup(groupID, value) end,
    },
  }

  if group.kind == "ICON" then
    args.iconSize = {
      type = "range",
      name = "Icon size",
      order = 10,
      min = 8,
      max = 96,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.iconSize end,
      set = function(_, value) layout.iconSize = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.spacing = {
      type = "range",
      name = "Spacing",
      order = 11,
      min = -20,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.spacing end,
      set = function(_, value) layout.spacing = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.columns = {
      type = "range",
      name = "Icons per row",
      order = 12,
      min = 0,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.columns end,
      set = function(_, value) layout.columns = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.growth = {
      type = "select",
      name = "Horizontal growth",
      order = 13,
      values = { LEFT = "Left", CENTER = "Centered", RIGHT = "Right" },
      sorting = { "LEFT", "CENTER", "RIGHT" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.growth end,
      set = function(_, value) layout.growth = value ns.PCMGroupManager:RequestLayout() end,
    }
    args.rowGrowth = {
      type = "select",
      name = "Row growth",
      order = 14,
      values = { UP = "Up", DOWN = "Down" },
      sorting = { "UP", "DOWN" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.rowGrowth end,
      set = function(_, value) layout.rowGrowth = value ns.PCMGroupManager:RequestLayout() end,
    }
  else
    args.width = {
      type = "range",
      name = "Bar width",
      order = 10,
      min = 120,
      max = 500,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.width end,
      set = function(_, value) layout.width = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.height = {
      type = "range",
      name = "Bar height",
      order = 11,
      min = 8,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.height end,
      set = function(_, value) layout.height = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.spacing = {
      type = "range",
      name = "Bar spacing",
      order = 12,
      min = -20,
      max = 40,
      step = 1,
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.rowSpacing end,
      set = function(_, value) layout.rowSpacing = Round(value) ns.PCMGroupManager:RequestLayout() end,
    }
    args.layoutMode = {
      type = "select",
      name = "Bar layout",
      order = 13,
      values = { FIXED = "Fixed positions", GROW = "Grow active bars" },
      sorting = { "FIXED", "GROW" },
      disabled = _PCM_IsGroupStructureLocked,
      get = function() return layout.layoutMode == "GROW" and "GROW" or "FIXED" end,
      set = function(_, value)
        layout.layoutMode = value
        ns.PCMGroupManager:RequestLayout()
      end,
    }
    args.growthDirection = {
      type = "select",
      name = "Grow from",
      order = 14,
      hidden = function() return layout.layoutMode ~= "GROW" end,
      values = function()
        if layout.orientation == "VERTICAL" then
          return { RIGHT = "Left", LEFT = "Right" }
        end
        return { DOWN = "Top", UP = "Bottom" }
      end,
      sorting = function()
        return layout.orientation == "VERTICAL" and { "RIGHT", "LEFT" } or { "DOWN", "UP" }
      end,
      disabled = _PCM_IsGroupStructureLocked,
      get = function()
        if layout.orientation == "VERTICAL" then
          return layout.growthDirection == "LEFT" and "LEFT" or "RIGHT"
        end
        return layout.growthDirection == "UP" and "UP" or "DOWN"
      end,
      set = function(_, value)
        layout.growthDirection = value
        ns.PCMGroupManager:RequestLayout()
      end,
    }
  end

  args.delete = {
    type = "execute",
    name = "Delete group",
    order = 100,
    confirm = true,
    disabled = _PCM_IsGroupStructureLocked,
    func = function() ns.PCMGroupManager:DeleteGroup(groupID) end,
  }
  return args
end

local function _PCM_BuildDefaultGroupSettings(group)
  local viewerKey = group.defaultViewerKey
  local args
  if viewerKey == "EssentialCooldownViewer" then
    args = _PCM_BuildEssentialTabArgs()
  elseif viewerKey == "UtilityCooldownViewer" then
    args = _PCM_BuildCooldownViewerTreeArgs(GetPCMRoot(), viewerKey, "Utility", {
      effectsKey = "utility",
      fontLabelPrefix = "Utility",
      splitFonts = true,
      showIconBorder = true,
    }, {
      { key = "glow", name = "Glow", args = _PCM_BuildEssentialGlowArgs(GetPCMRoot()) },
    })
  elseif viewerKey == "BuffIconCooldownViewer" then
    args = _PCM_BuildBuffIconsTabArgs()
    args.timer = {
      type = "group", name = "Timer", order = 15,
      args = {
        swipeDuration = {
          type = "toggle", name = "Show duration swipe", order = 1,
          get = function() return DB.GetViewerSwipeDB(viewerKey).duration ~= false end,
          set = function(_, value)
            DB.GetViewerSwipeDB(viewerKey).duration = value == true
            _PCM_RefreshBuffIconViewer(viewerKey)
          end,
        },
        countDuration = {
          type = "toggle", name = "Show duration countdown", order = 2,
          get = function() return Cooldowns:GetDurationCountEnabled(viewerKey) end,
          set = function(_, value) Cooldowns:SetDurationCountEnabled(viewerKey, value == true) end,
        },
      },
    }
  else
    args = _PCM_BuildBuffBarsTabArgs()
  end
  args.glow = args.glow or { type = "group", name = "Glow", order = 50, args = {} }
  _PCM_AddViewerRefreshGlowOptions(args.glow.args, viewerKey, 20)
  _PCM_AddViewerCueGlowOptions(args.glow.args, viewerKey, 30)
  args.tracking = args.tracking or { type = "group", name = "Tracking", order = 1, args = {} }
  args.tracking.args.arrangeWith = {
    type = "select", name = "Arrange with", order = 8,
    desc = "Choose PleebUI to rearrange entries in the preview.",
    values = { BLIZZARD = "Blizzard Cooldown Manager", PLEEBUI = "PleebUI" },
    sorting = { "BLIZZARD", "PLEEBUI" },
    disabled = _PCM_IsGroupStructureLocked,
    get = function() return group.arrangeWithPleebUI and "PLEEBUI" or "BLIZZARD" end,
    set = function(_, value)
      ns.PCMGroupManager:SetDefaultArrangement(group.id, value == "PLEEBUI")
    end,
  }
  args.tracking.args.nativeTracking = {
    type = "execute", name = "Edit tracked spells", order = 10,
    desc = "Open Blizzard's tracking and reminder sound settings.",
    disabled = InCombatLockdown,
    func = function() _G.CooldownViewerSettings:ShowUIPanel(false) end,
  }
  return args
end

local function _PCM_BuildGroupNode(groupID, group, order, buildContent, activePath)
  local settingsArgs = {}
  if buildContent then
    settingsArgs = group.isDefault
      and _PCM_BuildDefaultGroupSettings(group)
      or _PCM_BuildCustomGroupSettings(groupID, group)
  end

  local args = Options:BuildSections(settingsArgs, { buffBars = group.defaultViewerKey == "BuffBarCooldownViewer" })

  local activeGroup = ns.PCMGroupManager:GetActiveGroup(groupID)
  local records = activeGroup and activeGroup.records or {}
  local entryArgs = {}
  local selectedKey = activePath and activePath[5]
  local firstKey
  for index = 1, #records do
    local record = records[index]
    local entry = record.entry
    firstKey = firstKey or entry.catalogKey
    entryArgs[entry.catalogKey] = {
      type = "group",
      name = "|T" .. tostring(entry.texture or 134400) .. ":16:16:0:0|t " .. tostring(entry.name),
      order = index + 10,
      childGroups = "tab",
      arg = { puiSingleRowTabs = true },
      args = buildContent and activePath[4] == "entries"
        and (selectedKey == entry.catalogKey or not selectedKey and firstKey == entry.catalogKey)
        and _PCM_BuildGroupEntryArgs(groupID, record, index) or {},
    }
  end
  if buildContent then
    entryArgs.summary = {
      type = "description", order = 2,
      name = firstKey and "Select a spell or item to override its settings."
        or "This group has no entries. Add tracking in /cdm or move an entry into this group.",
    }
  end
  args.entries = {
    type = "group", name = "Icon Overrides", order = 80, childGroups = "select", args = entryArgs,
  }

  return {
    type = "group",
    name = group.name,
    order = order,
    childGroups = "tab",
    arg = { puiSingleRowTabs = true },
    args = args,
  }
end

local function _PCM_BuildUnifiedManagerArgs(activeKey, activePath)
  local overviewArgs = {}
  local groups = ns.PCMGroupManager:GetGroups()
  local function CreateGroupArgs()
    return {
      createIconGroup = {
        type = "execute", name = "Create icon group", order = 2,
        func = function() ns.PCMGroupManager:CreateGroup("ICON") end,
      },
      createBarGroup = {
        type = "execute", name = "Create bar group", order = 3,
        func = function() ns.PCMGroupManager:CreateGroup("BAR") end,
      },
    }
  end
  if activeKey == "overview" then
    overviewArgs = CreateGroupArgs()
    overviewArgs.addon = Addon:GetChildAddonControl("PleebUI_CooldownManager")
    overviewArgs.enabled = {
      type = "toggle", name = "Enable Cooldown Manager", order = 1,
      disabled = InCombatLockdown,
      get = function() return Cooldowns:IsModuleEnabledByUser() end,
      set = function(_, value)
        if Cooldowns:SetModuleEnabled(value == true) then
          ns.PCMHooks.RefreshRuntimeState()
        end
      end,
    }
    overviewArgs.addTracker = {
      type = "execute", name = "Add tracker", order = 4,
      func = function() ns.PCMCustomTrackerInstaller:Open() end,
    }
    overviewArgs.editLayout = {
      type = "execute", name = "Open layout", order = 5,
      disabled = InCombatLockdown,
      func = function() Addon:SetEditMode(true) end,
    }
    overviewArgs.summary = {
      type = "description", order = 6,
      name = function()
        local _, _, spellRoot, chargeRoot, auraRoot = _PCM_GetCustomBarsRootLists()
        local trackers, enabledTrackers = 0, 0
        for _, root in ipairs({ spellRoot, chargeRoot, auraRoot }) do
          for _, config in pairs(root) do
            trackers = trackers + 1
            if config.enabled ~= false then enabledTrackers = enabledTrackers + 1 end
          end
        end
        return tostring(#groups.order) .. " groups | " .. tostring(trackers) .. " custom trackers ("
          .. tostring(enabledTrackers) .. " enabled) | Items & racials "
          .. (DB.GetConsumableTrackerDB().enabled == true and "enabled" or "disabled")
      end,
    }
    overviewArgs.groups = {
      type = "group", name = "Your groups", inline = true, order = 10, args = {},
    }
    for index = 1, #groups.order do
      local groupID = groups.order[index]
      local group = groups.byID[groupID]
      local activeGroup = ns.PCMGroupManager:GetActiveGroup(groupID)
      overviewArgs.groups.args[groupID] = {
        type = "execute", order = index,
        name = group.name .. " (" .. tostring(activeGroup and #activeGroup.records or 0) .. " entries)",
        func = function() _PCM_NavigateAfterAceExecute({ "CooldownManager", "groups", groupID }) end,
      }
    end
    overviewArgs.items = {
      type = "execute", name = "Edit items & racials", order = 11,
      func = function() _PCM_NavigateAfterAceExecute({ "CooldownManager", "consumables" }) end,
    }
    overviewArgs.trackers = {
      type = "execute", name = "Edit custom trackers", order = 12,
      func = function() _PCM_NavigateAfterAceExecute({ "CooldownManager", "customTrackers" }) end,
    }
    overviewArgs.information = {
      type = "description", order = 20,
      name = "Choose how to arrange each default group in Groups. Use /cdm to manage Blizzard tracking and reminder sounds.",
    }
  end

  local args = {
    overview = {
      type = "group",
      name = "Overview",
      order = 1,
      args = overviewArgs,
    },
  }

  local groupArgs = activeKey == "groups" and CreateGroupArgs() or {}
  for index = 1, #groups.order do
    local groupID = groups.order[index]
    local group = groups.byID[groupID]
    if group then
      groupArgs[groupID] = _PCM_BuildGroupNode(
        groupID,
        group,
        index + 10,
        activeKey == "groups" and activePath[3] == groupID,
        activePath
      )
    end
  end
  args.groups = {
    type = "group", name = "Groups", order = 10, childGroups = "tree", args = groupArgs,
  }

  args.customTrackers = {
    type = "group",
    name = "Custom trackers",
    order = 1000,
    childGroups = "tree",
    args = _PCM_BuildCustomBarsManagerArgs(activeKey == "customTrackers"),
  }
  args.consumables = {
    type = "group",
    name = "Items & racials",
    order = 1010,
    childGroups = "tab",
    arg = { puiSingleRowTabs = true },
    args = activeKey == "consumables" and Config.BuildConsumablesTabArgs() or {},
  }
  args.advanced = {
    type = "group",
    name = "Advanced",
    order = 1020,
    args = activeKey == "advanced" and Config.BuildDeveloperTabArgs() or {},
  }
  if activeKey == "advanced" then
    args.advanced.args.resetGroups = {
      type = "execute", name = "Reset groups and assignments", order = 100, confirm = true,
      desc = "Deletes custom groups and restores default group assignments.",
      confirmText = "Delete custom groups and restore default group assignments?",
      disabled = _PCM_IsGroupStructureLocked,
      func = function() ns.PCMGroupManager:ResetGroups() end,
    }
  end
  return args
end

Config.CONSUMABLE_TRACKER_VALUE = PCM_CONSUMABLE_TRACKER_VALUE
Config.CREATE_GROUP_VALUE = PCM_CREATE_GROUP_VALUE
Config.GetGroupValues = _PCM_GetGroupValues
Config.GetGroupSorting = _PCM_GetGroupSorting
Config.IsGroupStructureLocked = _PCM_IsGroupStructureLocked
Config.BuildCustomGroupSettings = _PCM_BuildCustomGroupSettings
Config.BuildDefaultGroupSettings = _PCM_BuildDefaultGroupSettings
Config.BuildUnifiedManagerArgs = _PCM_BuildUnifiedManagerArgs
