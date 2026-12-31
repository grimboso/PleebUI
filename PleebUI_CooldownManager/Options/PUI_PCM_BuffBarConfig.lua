local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local DB = ns.PCM_DBExports
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig
local CustomRows = OptionsUtil.CustomRows

local VIEWER_KEY = "BuffBarCooldownViewer"

local function IsVertical(bar)
  return bar.orientation == "VERTICAL"
end

local function RefreshBars()
  ns.Modules.PCM_BuffBars:RefreshSettings()
end

local function _PCM_BuildBuffBarsTabArgs()
  local options = OptionsUtil.NewBuilder({
    Get = function() return DB.GetStyleDB().buffBar end,
    Changed = RefreshBars,
  })
  local colors = OptionsUtil.NewBuilder({ Get = function() return DB.GetStyleDB() end, Changed = RefreshBars })

  return {
    general = OptionsUtil.InlineGroup("General", 10, {
      showName = options:Toggle("showName", {
        name = "Show spell name",
        desc = "Show spell names inside horizontal buff bars.",
        order = 7,
      }),
      showTooltips = CustomRows:Toggle("showTooltips", {
        name = "Show tooltips",
        desc = "Show tooltips when hovering tracked buff bars.",
        order = 8,
        read = function() return Cooldowns:GetViewerTooltipsEnabled(VIEWER_KEY) end,
        write = function(_, enabled) Cooldowns:SetViewerTooltipsEnabled(VIEWER_KEY, enabled) end,
      }),
      hideWhenInactive = CustomRows:Toggle("hideWhenInactive", {
        name = "Hide when inactive",
        desc = "Only show tracked buff bars while their aura is active.",
        order = 9,
        read = function() return Cooldowns:GetViewerHideWhenInactive(VIEWER_KEY) end,
        write = function(_, enabled) Cooldowns:SetViewerHideWhenInactive(VIEWER_KEY, enabled) end,
      }),
      iconPlacement = options:Select("iconPlacement", {
        name = "Icon",
        order = 10,
        values = function(bar)
          return IsVertical(bar) and { TOP = "Show on top", BOTTOM = "Show on bottom", HIDE = "Hide" }
            or { LEFT = "Show on left", RIGHT = "Show on right", HIDE = "Hide" }
        end,
        sorting = function(bar)
          return IsVertical(bar) and { "TOP", "BOTTOM", "HIDE" } or { "LEFT", "RIGHT", "HIDE" }
        end,
      }),
      useClassColor = colors:Toggle("buffBarUseClassColor", { name = "Use class color", order = 17 }),
    }),
    layout = OptionsUtil.InlineGroup("Layout", 20, {
      orientation = options:Select("orientation", {
        name = "Orientation",
        order = 9,
        values = { HORIZONTAL = "Horizontal", VERTICAL = "Vertical" },
        sorting = { "HORIZONTAL", "VERTICAL" },
        write = function(bar, value)
          bar.orientation = value
          -- Changes the directions to ones that fit the new orientation.
          DB.GetStyleDB()
        end,
      }),
      drainDirection = options:Select("drainDirection", {
        name = "Drain direction",
        order = 10,
        values = function(bar)
          return IsVertical(bar) and { BOTTOM_TO_TOP = "Bottom to top", TOP_TO_BOTTOM = "Top to bottom" }
            or { RIGHT_TO_LEFT = "Right to left", LEFT_TO_RIGHT = "Left to right" }
        end,
        sorting = function(bar)
          return IsVertical(bar) and { "BOTTOM_TO_TOP", "TOP_TO_BOTTOM" } or { "RIGHT_TO_LEFT", "LEFT_TO_RIGHT" }
        end,
      }),
      layoutMode = options:Select("layoutMode", {
        name = "Bar layout",
        desc = "Keep tracked bars in their assigned slots, or pack active bars together.",
        order = 10.5,
        values = { FIXED = "Fixed positions", GROW = "Grow active bars" },
        sorting = { "FIXED", "GROW" },
      }),
      growthDirection = options:Select("growthDirection", {
        name = "Grow from",
        desc = "Choose which edge stays in place as additional bars appear.",
        order = 11,
        hidden = function(bar) return bar.layoutMode ~= "GROW" end,
        values = function(bar)
          return IsVertical(bar) and { RIGHT = "Left", LEFT = "Right" } or { DOWN = "Top", UP = "Bottom" }
        end,
        sorting = function(bar)
          return IsVertical(bar) and { "RIGHT", "LEFT" } or { "DOWN", "UP" }
        end,
      }),
      width = options:Range("width", { name = "Bar length", order = 12, min = 120, max = 400, step = 4 }),
      height = options:Range("height", { name = "Bar thickness", order = 13, min = 8, max = 40 }),
      rowSpacing = options:Range("rowSpacing", { name = "Bar spacing", order = 14, min = 0, max = 40 }),
    }),
    appearance = OptionsUtil.InlineGroup("Appearance", 30, {
      texture = options:Texture("texture", { name = "Bar texture", order = 16 }),
      buffBarColor = colors:NamedColor("buffBarColor", { name = "Bar color", order = 18, default = { 1, 0.6, 0, 1 } }),
      buffBarBgColor = colors:NamedColor("buffBarBgColor", {
        name = "Background color", order = 19,
      }),
      borderThickness = options:BorderSize("borderThickness", { order = 13 }),
      borderColor = options:NamedColor("borderColor", { name = "Border color", order = 14 }),
    }),
  }
end
_PCM_BuildBuffBarsTabArgs = P:Def('_PCM_BuildBuffBarsTabArgs', _PCM_BuildBuffBarsTabArgs)

Config.BuildBuffBarsTabArgs = _PCM_BuildBuffBarsTabArgs
