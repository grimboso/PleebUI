local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local OptionsUtil = ns.OptionsUtil
local P = ns.Pleebug:DropIn({})
local tostring = tostring
local type = type
local PRD = ns.Modules.PRD
local Config = ns.PRDConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
local PLAYER_CLASS_NAME = Config.PLAYER_CLASS_NAME
local PRD_BuildHealthArgs = Config.BuildHealthArgs
local PRD_BuildPrimaryArgs = Config.BuildPrimaryArgs
local PRD_BuildSpecResourceArgs = Config.BuildSpecResourceArgs

local function PRD_GetOptionsCacheKey(path)
  local specID = tostring(ns.PRDSecondary.GetPlayerSpecialization() or 0)
  if not path or path[1] ~= "PRD" then
    return specID .. "\031all"
  end
  local activeTab = path[2] or "health"
  local resourceKey = ""
  if activeTab == "resources" then
    local resources = ns.PRDSecondary:GetResourceOptionsForClass(PLAYER_CLASS)
    resourceKey = path[3] or resources[1] and resources[1].key or ""
  end
  return table.concat({
    specID, activeTab, resourceKey,
  }, "\031")
end

local function PRD_BuildSwingTimerArgs()
  local options = OptionsUtil.NewBuilder({
    Get = function() return PRD.db.profile.swingTimer end,
    Changed = function(_, _, key)
      Addon:ApplyOptionsChange("PRD", { layout = true, mover = key == "detached" })
    end,
  })

  local function IsCountdownOff(config)
    return not config.showCountdown
  end

  return {
    enabled = {
      type = "toggle", name = "Show swing timer", order = 1, width = "full",
      desc = "Shows melee swings, Auto Shot, and wand attacks.",
      get = function() return PRD.db.profile.showSwingTimer == true end,
      set = function(_, value)
        PRD.db.profile.showSwingTimer = value
        Addon:ApplyOptionsChange("PRD", { layout = true, mover = true })
      end,
    },
    height = options:Range("height", { name = "Bar height", order = 2, min = 4, max = 40 }),
    detached = options:Toggle("detached", {
      name = "Detach swing timer", desc = "Gives the swing timer its own mover and width.", order = 3,
    }),
    width = options:Range("width", {
      name = "Detached width", order = 4, min = 120, max = 600, disabled = function(config) return not config.detached end,
    }),
    texture = options:Texture("texture", { dialogControl = "LSM30_Statusbar", name = "Texture", order = 5 }),
    mainHandColor = options:Color("mainHandColor", { name = "Main hand color", order = 6 }),
    offHandColor = options:Color("offHandColor", { name = "Off hand color", order = 7 }),
    rangedColor = options:Color("rangedColor", { name = "Ranged color", order = 8 }),
    borderSize = options:Range("borderSize", { name = "Border size", order = 9, min = 0, max = 12 }),
    borderColor = options:Color("borderColor", { name = "Border color", order = 10 }),
    showCountdown = options:Toggle("showCountdown", { name = "Show countdown", order = 11 }),
    font = options:Font("font", { name = "Countdown font", order = 12, disabled = IsCountdownOff }),
    fontSize = options:Range("fontSize", {
      name = "Countdown font size", order = 13, min = 6, max = 32, disabled = IsCountdownOff,
    }),
    showWindup = options:Toggle("showWindup", {
      name = "Show ranged wind-up zone", desc = "Marks when to stop moving for Auto Shot or wand Shoot.", order = 14,
    }),
    windupLead = options:Range("windupLead", {
      name = "Wind-up lead time (sec)", order = 15, min = 0.1, max = 1, step = 0.05,
      disabled = function(config) return not config.showWindup end,
    }),
    highlightQueuedAttack = ns.PRDSwingTimer.hasQueuedAttack
      and options:Toggle("highlightQueuedAttack", { name = "Highlight queued melee attacks", order = 16 }) or nil,
  }
end

local function PRDRootProvider()
  local provider = {}

  function provider:GetOptions()
    local activePath = ns._PUIActiveOptionsPath
    local activeTab = type(activePath) == "table" and activePath[1] == "PRD"
      and (activePath[2] or "health") or nil
    local buildAll = activeTab == nil
    local options = {
      type = "group",
      name = "Resource Display",
      childGroups = "tab",
      args = {
        health = {
          type = "group",
          name = "Health",
          order = 1,
          childGroups = "tree",
          args = (buildAll or activeTab == "health") and PRD_BuildHealthArgs() or {},
        },
        primary = {
          type = "group",
          name = "Primary power",
          order = 2,
          childGroups = "tree",
          args = (buildAll or activeTab == "primary") and PRD_BuildPrimaryArgs() or {},
        },
        resources = {
          type = "group",
          name = select(2, ns.PRDSecondary.GetPlayerSpecialization()) or PLAYER_CLASS_NAME,
          order = 3,
          childGroups = "tree",
          args = (buildAll or activeTab == "resources")
            and PRD_BuildSpecResourceArgs(activeTab and activePath[3], buildAll) or {},
        },
      },
    }

    if ns.PRDForeverExtras.hasTotems then
      options.args.totems = {
        type = "group", name = "Totems", order = 5,
        args = (buildAll or activeTab == "totems") and {
          enabled = {
            type = "toggle", name = "Show active totems", order = 1,
            desc = "Shows your elemental totems and their remaining time.",
            get = function() return PRD.db.profile.showTotems == true end,
            set = function(_, value)
              PRD.db.profile.showTotems = value
              Addon:ApplyOptionsChange("PRD", { layout = true })
            end,
          },
        } or {},
      }
    end

    if ns.PRDSwingTimer.available then
      options.args.swingTimer = {
        type = "group",
        name = "Swing Timer",
        order = 4,
        args = (buildAll or activeTab == "swingTimer") and PRD_BuildSwingTimerArgs() or {},
      }
    end

    return options
  end

  return provider
end

ns.PRDPreview.Build = P:Def("Preview.Build", ns.PRDPreview.Build)
Addon:RegisterOptionsSection("PRD", function()
  return PRDRootProvider()
end, 40, "Resource Display", nil, {
  navDescription = "Health, power, class resources, and text.",
  pageTitle = "Resource Display",
  pageDescription = "Configure health, primary power, class resources, and tracked effects.",
  pageHelp = "Tune the layout first, then refine resource behavior and text.",
  page = {
    previewWidth = 360,
    previewHeight = 280,
    previewAlwaysShown = true,
    buildPreview = ns.PRDPreview.Build,
  },
})
ns.Registry.Options.PRD.dynamicOptions = true
ns.Registry.Options.PRD.optionsCacheKey = PRD_GetOptionsCacheKey
