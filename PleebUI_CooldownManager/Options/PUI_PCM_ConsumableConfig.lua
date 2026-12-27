local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local DB = ns.PCM_DBExports
local Options = ns.PCMOptions
local Config = ns.PCMConfig
local _PCM_NavigateAfterAceExecute = Config.NavigateAfterAceExecute
local PCM_CONSUMABLE_TRACKER_VALUE = Config.CONSUMABLE_TRACKER_VALUE
local PCM_CREATE_GROUP_VALUE = Config.CREATE_GROUP_VALUE
local _PCM_GetGroupValues = Config.GetGroupValues
local _PCM_GetGroupSorting = Config.GetGroupSorting
local _PCM_IsGroupStructureLocked = Config.IsGroupStructureLocked

local _PCM_BuildConsumablesTabArgs

_PCM_BuildConsumablesTabArgs = function()
  local function GetCfg()
    return DB.GetConsumableTrackerDB()
  end

  local function Rebuild()
    Cooldowns:ConsumableTracker_Rebuild()
  end

  local function SetSlotOrder(slotKey, value)
    local cfg = GetCfg()
    local slot = cfg.slots[slotKey]
    local newOrder = math.floor(value)
    local oldOrder = slot.order

    for otherKey, otherSlot in pairs(cfg.slots) do
      if otherKey ~= slotKey and otherSlot.order == newOrder then
        otherSlot.order = oldOrder
        break
      end
    end

    slot.order = newOrder
    Rebuild()
  end

  local args = {
    general = {
      type = "group",
      name = "Tracker",
      order = 10,
      inline = true,
      args = {
        enabled = {
          type = "toggle",
          name = "Enable tracker",
          order = 1,
          get = function() return GetCfg().enabled == true end,
          set = function(_, value) Cooldowns:SetConsumableTrackerEnabled(value) end,
        },
        combatOnly = {
          type = "toggle",
          name = "Only show in combat",
          order = 2,
          get = function() return GetCfg().combatOnly == true end,
          set = function(_, value) GetCfg().combatOnly = value == true Rebuild() end,
        },
        countVisibility = {
          type = "select",
          name = "Show counts",
          order = 3,
          values = {
            ALWAYS = "Always",
            OOC = "Out of combat",
            NEVER = "Never",
          },
          get = function() return GetCfg().countVisibility end,
          set = function(_, value) GetCfg().countVisibility = value Rebuild() end,
        },
        showItemQuality = {
          type = "toggle",
          name = "Show item quality",
          desc = "Show the crafted quality rank on tracked potions.",
          order = 4,
          get = function() return GetCfg().showItemQuality == true end,
          set = function(_, value) GetCfg().showItemQuality = value == true Rebuild() end,
        },
        showKeybinds = {
          type = "toggle",
          name = "Show keybinds",
          order = 5,
          get = function() return GetCfg().showKeybinds == true end,
          set = function(_, value)
            GetCfg().showKeybinds = value == true
            Cooldowns:_Keybinds_Enable()
            Rebuild()
          end,
        },
        showTooltips = {
          type = "toggle",
          name = "Show tooltips",
          order = 6,
          get = function() return GetCfg().showTooltips == true end,
          set = function(_, value) GetCfg().showTooltips = value == true Rebuild() end,
        },
        showCooldownText = {
          type = "toggle",
          name = "Show cooldown countdown",
          order = 7,
          get = function() return GetCfg().showCooldownText == true end,
          set = function(_, value) GetCfg().showCooldownText = value == true Rebuild() end,
        },
      },
    },
    trinkets = {
      type = "group",
      name = "Trinkets",
      order = 15,
      inline = true,
      args = {
        onlyOnUseTrinkets = {
          type = "toggle",
          name = "Only show on-use trinkets",
          desc = "Hide passive and proc trinkets.",
          order = 1,
          get = function() return GetCfg().onlyOnUseTrinkets == true end,
          set = function(_, value) GetCfg().onlyOnUseTrinkets = value == true Rebuild() end,
        },
      },
    },
    timer = {
      type = "group",
      name = "Timer",
      order = 16,
      inline = true,
      args = {
        timerDisplay = {
          type = "toggle",
          name = "Enable buff duration timer",
          desc = "Tracks how long the buff, totem or other effect remains active. Its duration takes priority while active. When it ends, shows the spell cooldown if that timer is enabled.",
          order = 1,
          get = function() return GetCfg().timerSource ~= "COOLDOWN" end,
          set = function(_, value) GetCfg().timerSource = value == true and "AUTOMATIC" or "COOLDOWN" Rebuild() end,
        },
        showDurationSwipe = {
          type = "toggle",
          name = "Show duration swipe",
          order = 3,
          disabled = function() return GetCfg().timerSource == "COOLDOWN" end,
          get = function() return GetCfg().showDurationSwipe == true end,
          set = function(_, value) GetCfg().showDurationSwipe = value == true Rebuild() end,
        },
        showDurationText = {
          type = "toggle",
          name = "Show duration countdown",
          order = 4,
          disabled = function() return GetCfg().timerSource == "COOLDOWN" end,
          get = function() return GetCfg().showDurationText == true end,
          set = function(_, value) GetCfg().showDurationText = value == true Rebuild() end,
        },
        glowDuringDurationSwipe = {
          type = "toggle",
          name = "Glow while aura is active",
          order = 5,
          disabled = function() return GetCfg().timerSource == "COOLDOWN" end,
          get = function() return GetCfg().glowDuringDurationSwipe == true end,
          set = function(_, value) GetCfg().glowDuringDurationSwipe = value == true Rebuild() end,
        },
      },
    },
    layout = {
      type = "group",
      name = "Layout",
      order = 20,
      inline = true,
      args = {
        iconSize = {
          type = "range",
          name = "Icon size",
          order = 1,
          min = 16,
          max = 86,
          step = 1,
          get = function() return GetCfg().iconSize end,
          set = function(_, value) GetCfg().iconSize = math.floor(value + 0.5) Rebuild() end,
        },
        spacing = {
          type = "range",
          name = "Spacing",
          order = 2,
          min = 0,
          max = 16,
          step = 1,
          get = function() return GetCfg().spacing end,
          set = function(_, value) GetCfg().spacing = math.floor(value + 0.5) Rebuild() end,
        },
        orientation = {
          type = "select",
          name = "Orientation",
          order = 3,
          values = { HORIZONTAL = "Horizontal", VERTICAL = "Vertical" },
          get = function() return GetCfg().orientation end,
          set = function(_, value)
            local cfg = GetCfg()
            cfg.orientation = value
            cfg.growth = value == "VERTICAL" and "DOWN" or "RIGHT"
            Rebuild()
          end,
        },
        growth = {
          type = "select",
          name = "Growth direction",
          order = 4,
          values = function()
            if GetCfg().orientation == "VERTICAL" then
              return { DOWN = "Down", UP = "Up" }
            end
            return { RIGHT = "Right", LEFT = "Left", CENTER = "Center" }
          end,
          get = function() return GetCfg().growth end,
          set = function(_, value) GetCfg().growth = value Rebuild() end,
        },
        wrap = {
          type = "range",
          name = "Icons per row or column",
          order = 5,
          min = 1,
          max = 8,
          step = 1,
          get = function() return GetCfg().wrap end,
          set = function(_, value) GetCfg().wrap = math.floor(value + 0.5) Rebuild() end,
        },
      },
    },
    appearance = {
      type = "group",
      name = "Appearance",
      order = 30,
      inline = true,
      args = {
        missingAlpha = {
          type = "range",
          name = "Unavailable opacity",
          order = 1,
          min = 0,
          max = 1,
          step = 0.05,
          isPercent = true,
          get = function() return GetCfg().missingAlpha end,
          set = function(_, value) GetCfg().missingAlpha = value Rebuild() end,
        },
        borderSize = {
          type = "range",
          name = "Border size",
          order = 2,
          min = 0,
          max = 8,
          step = 1,
          get = function() return GetCfg().borderSize end,
          set = function(_, value) GetCfg().borderSize = math.floor(value + 0.5) Rebuild() end,
        },
        backgroundColor = {
          type = "color",
          name = "Background color",
          order = 3,
          hasAlpha = true,
          get = function() return unpack(GetCfg().backgroundColor) end,
          set = function(_, r, g, b, a) GetCfg().backgroundColor = { r, g, b, a } Rebuild() end,
        },
        borderColor = {
          type = "color",
          name = "Border color",
          order = 4,
          hasAlpha = true,
          get = function() return unpack(GetCfg().borderColor) end,
          set = function(_, r, g, b, a) GetCfg().borderColor = { r, g, b, a } Rebuild() end,
        },
        font = {
          type = "select",
          dialogControl = "LSM30_Font",
          name = "Font",
          order = 5,
          values = function() return OptionsUtil.BuildFontValues(false) end,
          get = function() return GetCfg().font end,
          set = function(_, value) GetCfg().font = value Rebuild() end,
        },
        cooldownFontSize = {
          type = "range",
          name = "Cooldown font size",
          order = 6,
          min = 6,
          max = 24,
          step = 1,
          get = function() return GetCfg().cooldownFontSize end,
          set = function(_, value) GetCfg().cooldownFontSize = math.floor(value + 0.5) Rebuild() end,
        },
        countFontSize = {
          type = "range",
          name = "Count font size",
          order = 7,
          min = 6,
          max = 24,
          step = 1,
          get = function() return GetCfg().countFontSize end,
          set = function(_, value) GetCfg().countFontSize = math.floor(value + 0.5) Rebuild() end,
        },
        keybindFontSize = {
          type = "range",
          name = "Keybind font size",
          order = 8,
          min = 6,
          max = 24,
          step = 1,
          get = function() return GetCfg().keybindFontSize end,
          set = function(_, value) GetCfg().keybindFontSize = math.floor(value + 0.5) Rebuild() end,
        },
      },
    },
    slots = {
      type = "group",
      name = "Tracked abilities and items",
      order = 40,
      inline = true,
      args = {},
    },
  }

  local definitions = Cooldowns:GetConsumableTrackerDefinitions()
  local consumableGroupRecord = { viewerKey = "ConsumableTracker" }
  local function BuildSlotArgs(definition, index)
    local slotKey = definition.key
    local recordKey = Cooldowns:GetConsumableTrackerRecordKey(slotKey)
    return {
      type = "group",
      name = definition.label,
      order = index,
      inline = true,
      args = {
        enabled = {
          type = "toggle",
          name = "Enabled",
          order = 1,
          get = function() return GetCfg().slots[slotKey].enabled ~= false end,
          set = function(_, value) GetCfg().slots[slotKey].enabled = value == true Rebuild() end,
        },
        group = {
          type = "select",
          name = "Group",
          order = 2,
          values = function()
            return _PCM_GetGroupValues("ICON", consumableGroupRecord)
          end,
          sorting = function()
            return _PCM_GetGroupSorting("ICON", consumableGroupRecord)
          end,
          get = function()
            return ns.PCMGroupManager:GetRecordGroupID(recordKey) or PCM_CONSUMABLE_TRACKER_VALUE
          end,
          disabled = _PCM_IsGroupStructureLocked,
          set = function(_, value)
            if value == PCM_CONSUMABLE_TRACKER_VALUE then
              if ns.PCMGroupManager:ClearRecordAssignment(recordKey) then
                Rebuild()
              end
              return
            end
            if value == PCM_CREATE_GROUP_VALUE then
              if ns.PCMGroupManager:CreateGroupForRecord(recordKey) then
                Rebuild()
              end
              return
            end
            if ns.PCMGroupManager:MoveRecord(recordKey, value) then
              Rebuild()
            end
          end,
        },
        missing = {
          type = "select",
          name = "When unavailable",
          order = 3,
          values = { GRAY = "Gray", HIDE = "Hide" },
          get = function() return GetCfg().slots[slotKey].missing end,
          set = function(_, value) GetCfg().slots[slotKey].missing = value Rebuild() end,
        },
        order = {
          type = "range",
          name = "Order",
          order = 4,
          min = 1,
          max = #definitions,
          step = 1,
          get = function() return GetCfg().slots[slotKey].order end,
          set = function(_, value) SetSlotOrder(slotKey, value) end,
        },
      },
    }
  end

  for index = 1, #definitions do
    local definition = definitions[index]
    args.slots.args[definition.key] = BuildSlotArgs(definition, index)
  end
  local slots = args.slots
  args.slots = nil
  slots.name = "Items"
  slots.inline = false
  slots.childGroups = "select"
  slots.order = 80
  for _, slot in pairs(slots.args) do
    slot.inline = false
  end
  local sections = Options:BuildSections(args, { items = true })
  sections.slots = slots
  sections.returnToGroup = {
    type = "execute", name = "Back to group entry", order = 0,
    hidden = function() return Options.itemReturnPath == nil end,
    func = function() _PCM_NavigateAfterAceExecute(Options.itemReturnPath) end,
  }
  return sections
end

Config.BuildConsumablesTabArgs = _PCM_BuildConsumablesTabArgs
