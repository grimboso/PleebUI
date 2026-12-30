local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local OptionsUtil = ns.OptionsUtil
local tonumber = tonumber
local tostring = tostring
local ipairs = ipairs
local pairs = pairs
local CopyValue = ns.Util.CopyValue
local InlineGroup = OptionsUtil.InlineGroup
local PRD = ns.Modules.PRD
local Config = ns.PRDConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
local PRD_NormalizePrimaryResourceSettings = Config.NormalizePrimaryResourceSettings
local GetPRDState = Config.GetPRDState
local PRD_NewBuilder = Config.NewBuilder
local PRD_Reason = Config.Reason
local PRD_BuildFixedGroup = Config.BuildFixedGroup
local PRD_AddNativeTextGroups = Config.AddNativeTextGroups
local PRD_BuildLayoutGroup = Config.BuildLayoutGroup
local PRD_AddNativeStyleGroups = Config.AddNativeStyleGroups
local PRD_BuildCommonBarArgs = Config.BuildCommonBarArgs
local PRD_ArrangeSettingsSections = Config.ArrangeSettingsSections
local PRD_BuildNativeCueGroup = Config.BuildNativeCueGroup
local PRD_DisableWhile = Config.DisableWhile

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
      order = 2, default = true, hidden = IsOff,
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
