local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local Options = ns.PCMOptions
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local _PCM_RefreshPreview = Config.RefreshPreview
local _PCMValueCache = Config.ValueCache
local _PCM_BuildSpellBarLeafArgs = Config.BuildSpellBarLeafArgs
local _PCM_BuildChargeCooldownBarLeafArgs = Config.BuildChargeCooldownBarLeafArgs
local _PCM_BuildBuffBarLeafArgs = Config.BuildBuffBarLeafArgs
local _PCM_BuildConsumablesTabArgs = Config.BuildConsumablesTabArgs
local _PCM_BuildCustomGroupSettings = Config.BuildCustomGroupSettings
local _PCM_BuildDefaultGroupSettings = Config.BuildDefaultGroupSettings
local _PCM_BuildUnifiedManagerArgs = Config.BuildUnifiedManagerArgs

local _PCM_BuildDeveloperTabArgs

_PCM_BuildDeveloperTabArgs = function()
  return {
    help = {
      type = "description",
      name = "PleebUI automatically enables Blizzard's Cooldown Manager when its reminder sounds or stack colors need it, and disables it when they do not. Blizzard's own icons stay hidden unless you raise the comparison opacity below.",
      order = 1,
    },
    nativeState = {
      type = "group",
      name = "Blizzard Cooldown Manager",
      order = 10,
      inline = true,
      args = {
        status = {
          type = "description",
          name = function()
            local value = C_CVar.GetCVar("cooldownViewerEnabled")
            local enabled = value == "1"
            return "Blizzard Cooldown Manager: "
              .. tostring(value)
              .. " - "
              .. (enabled and "Enabled" or "Disabled")
          end,
          order = 1,
        },
        settings = {
          type = "execute",
          name = "Open Blizzard settings",
          desc = "Open Blizzard's Cooldown Manager settings to choose tracked spells and reminder sounds.",
          order = 2,
          disabled = function()
            return InCombatLockdown()
          end,
          func = function()
            Settings.OpenToCategory(
              Settings.ADVANCED_OPTIONS_CATEGORY_ID,
              ENABLE_COOLDOWN_VIEWER
            )
          end,
        },
        alpha = {
          type = "range",
          name = "Blizzard icon opacity",
          desc = "Set above zero to compare Blizzard's icons with the PleebUI groups. This does not enable or disable Blizzard's Cooldown Manager.",
          order = 3,
          min = 0,
          max = 1,
          step = 0.05,
          isPercent = true,
          disabled = function()
            return InCombatLockdown()
              or C_CVar.GetCVar("cooldownViewerEnabled") ~= "1"
          end,
          get = function()
            return ns.PCMNativeBridge:GetDevNativeViewerAlpha()
          end,
          set = function(_, alpha)
            ns.PCMNativeBridge:SetDevNativeViewerAlpha(alpha)
          end,
        },
      },
    },
  }
end

local function _PCM_WrapPreviewRefresh(option)
  if option.set then
    local set = option.set
    option.set = function(...)
      set(...)
      _PCM_RefreshPreview()
    end
  end

  if option.func then
    local func = option.func
    option.func = function(...)
      func(...)
      _PCM_RefreshPreview()
    end
  end

  if option.args then
    for _, child in pairs(option.args) do
      _PCM_WrapPreviewRefresh(child)
    end
  end
end

function Options.GetSearchSections(kind, id, config)
  if kind == "groups" then
    local source = config.isDefault and _PCM_BuildDefaultGroupSettings(config)
      or _PCM_BuildCustomGroupSettings(id, config)
    return Options:BuildSections(source, { buffBars = config.defaultViewerKey == "BuffBarCooldownViewer" })
  elseif kind == "consumables" then
    return _PCM_BuildConsumablesTabArgs()
  end
  local source
  if kind == "spell" then source = _PCM_BuildSpellBarLeafArgs(id)
  elseif kind == "chargeSpell" then source = _PCM_BuildChargeCooldownBarLeafArgs(id)
  elseif kind == "bb" then source = _PCM_BuildBuffBarLeafArgs(id) end
  return Options:BuildSections(source, {
    customTracker = true, auraTracker = config.kind == "duration" or config.kind == "stack",
  })
end

local function PCMOptionsProvider(Addon)
  local provider = {}

  function provider:GetOptions()
    wipe(_PCMValueCache)

    ns.Flags.__puiPCM_OptionsOpen = true

    local activePath = ns._PUIActiveOptionsPath
    local activeKey = activePath
      and activePath[1] == "CooldownManager"
      and activePath[2]
      or "overview"

    local options = {
      type = "group",
      name = "Cooldown Manager",
      childGroups = "tree",
      args = _PCM_BuildUnifiedManagerArgs(activeKey, activePath or {}),
    }

    _PCM_WrapPreviewRefresh(options)
    return options
  end

  return provider
end

Addon:RegisterOptionsSection("CooldownManager", PCMOptionsProvider, 50, "Cooldown Manager", nil, {
  navDescription = "Cooldown groups, consumables, buff displays, and custom trackers.",
  pageTitle = "Cooldown Manager",
  pageDescription = "Arrange cooldowns, buffs, bars, consumables, and custom trackers in one place.",
  pageHelp = "100% preview zoom matches the in-game widget size. Click an icon to open its settings.",
  page = {
    previewWidth = 380,
    previewHeight = 180,
    previewAlwaysShown = function(path)
      local group = path[2] == "groups" and ns.PCMGroupManager:GetGroups().byID[path[3]]
      return group and group.isDefault == true
    end,
    buildPreview = ns.PCMPreview.Build,
  },
})

ns.Registry.Options.CooldownManager.dynamicOptions = true
ns.Registry.Options.CooldownManager.optionsCacheKey = Options.CacheKey
ns.Registry.Options.CooldownManager.resolveOptionsPath = Options.ResolvePath
ns.Registry.Options.CooldownManager.getSearchEntries = Options.GetSearchEntries
_PCM_WrapPreviewRefresh = P:Def('_PCM_WrapPreviewRefresh', _PCM_WrapPreviewRefresh)
PCMOptionsProvider = P:Def('PCMOptionsProvider', PCMOptionsProvider)

Config.BuildDeveloperTabArgs = _PCM_BuildDeveloperTabArgs
