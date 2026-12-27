local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local DB = ns.PCM_DBExports
local P = ns.Pleebug:DropIn({})
local Config = ns.PCMConfig

local function _PCM_BuildBuffBarsTabArgs()
  local args = {}
  local viewerKey = "BuffBarCooldownViewer"

  args.showName = {
    type = "toggle",
    name = "Show spell name",
    desc = "Show spell names inside horizontal buff bars.",
    order = 7,
    get = function()
      return ns.PCM_DBExports.GetStyleDB().buffBar.showName == true
    end,
    set = function(_, enabled)
      ns.PCM_DBExports.GetStyleDB().buffBar.showName = enabled == true
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.help = {
    type = "description",
    name = "Buff bar (tracked buffs)",
    order = 1,

  }

  args.showTooltips = {
    type = "toggle",
    name = "Show tooltips",
    desc = "Show tooltips when hovering tracked buff bars.",
    order = 8,
    get = function()
      return Cooldowns:GetViewerTooltipsEnabled(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerTooltipsEnabled(viewerKey, enabled == true)
    end,
  }

  args.hideWhenInactive = {
    type = "toggle",
    name = "Hide when inactive",
    desc = "Only show tracked buff bars while their aura is active.",
    order = 9,
    get = function()
      return Cooldowns:GetViewerHideWhenInactive(viewerKey)
    end,
    set = function(_, enabled)
      Cooldowns:SetViewerHideWhenInactive(viewerKey, enabled == true)
    end,
  }

  args.orientation = {
    type = "select",
    name = "Orientation",
    order = 9,
    values = {
      HORIZONTAL = "Horizontal",
      VERTICAL = "Vertical",
    },
    sorting = { "HORIZONTAL", "VERTICAL" },
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.orientation
    end,
    set = function(_, value)
      local style = DB.GetStyleDB()
      style.buffBar.orientation = value == "VERTICAL" and "VERTICAL" or "HORIZONTAL"
      ns.PCM_DBExports.GetStyleDB()
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.iconPlacement = {
    type = "select",
    name = "Icon",
    order = 10,
    values = function()
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return {
          TOP = "Show on top",
          BOTTOM = "Show on bottom",
          HIDE = "Hide",
        }
      end
      return {
        LEFT = "Show on left",
        RIGHT = "Show on right",
        HIDE = "Hide",
      }
    end,
    sorting = function()
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return { "TOP", "BOTTOM", "HIDE" }
      end
      return { "LEFT", "RIGHT", "HIDE" }
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.iconPlacement
    end,
    set = function(_, value)
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        bb.iconPlacement = value == "BOTTOM" and "BOTTOM" or value == "HIDE" and "HIDE" or "TOP"
      else
        bb.iconPlacement = value == "RIGHT" and "RIGHT" or value == "HIDE" and "HIDE" or "LEFT"
      end
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.drainDirection = {
    type = "select",
    name = "Drain direction",
    order = 10,
    values = function()
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return {
          BOTTOM_TO_TOP = "Bottom to top",
          TOP_TO_BOTTOM = "Top to bottom",
        }
      end
      return {
        RIGHT_TO_LEFT = "Right to left",
        LEFT_TO_RIGHT = "Left to right",
      }
    end,
    sorting = function()
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return { "BOTTOM_TO_TOP", "TOP_TO_BOTTOM" }
      end
      return { "RIGHT_TO_LEFT", "LEFT_TO_RIGHT" }
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.drainDirection
    end,
    set = function(_, value)
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        bb.drainDirection = value == "TOP_TO_BOTTOM" and "TOP_TO_BOTTOM" or "BOTTOM_TO_TOP"
      else
        bb.drainDirection = value == "LEFT_TO_RIGHT" and "LEFT_TO_RIGHT" or "RIGHT_TO_LEFT"
      end
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.layoutMode = {
    type = "select",
    name = "Bar layout",
    desc = "Keep tracked bars in their assigned slots, or pack active bars together.",
    order = 10.5,
    values = { FIXED = "Fixed positions", GROW = "Grow active bars" },
    sorting = { "FIXED", "GROW" },
    get = function()
      return ns.PCM_DBExports.GetStyleDB().buffBar.layoutMode
    end,
    set = function(_, value)
      ns.PCM_DBExports.GetStyleDB().buffBar.layoutMode = value
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.growthDirection = {
    type = "select",
    name = "Grow from",
    desc = "Choose which edge stays in place as additional bars appear.",
    hidden = function()
      return ns.PCM_DBExports.GetStyleDB().buffBar.layoutMode ~= "GROW"
    end,
    order = 11,
    values = function()
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return {
          RIGHT = "Left",
          LEFT = "Right",
        }
      end
      return {
        DOWN = "Top",
        UP = "Bottom",
      }
    end,
    sorting = function()
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        return { "RIGHT", "LEFT" }
      end
      return { "DOWN", "UP" }
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.growthDirection
    end,
    set = function(_, value)
      local bb = DB.GetStyleDB().buffBar
      if bb.orientation == "VERTICAL" then
        bb.growthDirection = value == "LEFT" and "LEFT" or "RIGHT"
      else
        bb.growthDirection = value == "UP" and "UP" or "DOWN"
      end
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.height = {
    type = "range",
    name = "Bar thickness",
    order = 13,
    min = 8,
    max = 40,
    step = 1,

    get = function()
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.height, 8, 40)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
      bb.height = v
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.width = {
    type = "range",
    name = "Bar length",
    order = 12,
    min = 120,
    max = 400,
    step = 4,

    get = function()
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.width, 120, 400)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
      bb.width = v
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.borderThickness = {
    type = "range",
    name = "Border size",
    order = 13,
    min = 0,
    max = 6,
    step = 1,

    get = function()
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.borderThickness, 0, 6)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
      if v < 0 then v = 0 end
      if v > 6 then v = 6 end
      bb.borderThickness = v
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.borderColor = {
    type = "color",
    name = "Border color",
    order = 14,
    hasAlpha = true,

    get = function()
      local bb = DB.GetStyleDB().buffBar
      return UnpackColor(bb.borderColor, { 1, 1, 1, 1 })
    end,
    set = function(_, r, g, b, a)
      local bb = DB.GetStyleDB().buffBar
      bb.borderColor = { r = r, g = g, b = b, a = a }
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.rowSpacing = {
    type = "range",
    name = "Bar spacing",
    order = 14,
    min = 0,
    max = 40,
    step = 1,

    get = function()
      local bb = DB.GetStyleDB().buffBar
      return Clamp(bb.rowSpacing, 0, 40)
    end,
    set = function(_, v)
      local bb = DB.GetStyleDB().buffBar
      if v < 0 then v = 0 end
      if v > 40 then v = 40 end
      bb.rowSpacing = v
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.texture = {
    type = "select",
    name = "Bar texture",
    order = 16,

    values = function()
      return OptionsUtil.BuildStatusbarValues(false)
    end,
    get = function()
      local bb = DB.GetStyleDB().buffBar
      return bb.texture
    end,
    set = function(_, key)
      local bb = DB.GetStyleDB().buffBar
      if key and OptionsUtil.BuildStatusbarValues(false)[key] then
        bb.texture = key
        ns.Modules.PCM_BuffBars:RefreshSettings()
      end
    end,
  }

  args.useClassColor = {
    type = "toggle",
    name = "Use class color",
    order = 17,

    get = function()
      local style = DB.GetStyleDB()
      return style and style.buffBarUseClassColor ~= false or false
    end,
    set = function(_, v)
      local style = DB.GetStyleDB()
      style.buffBarUseClassColor = v and true or false
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.buffBarColor = {
    type = "color",
    name = "Bar color",
    order = 18,
    hasAlpha = true,

    get = function()
      local style = DB.GetStyleDB()
      return UnpackColor(style.buffBarColor, { 1, 0.6, 0, 1 })
    end,
    set = function(_, r, g, b, a)
      local style = DB.GetStyleDB()
      style.buffBarColor = { r = r, g = g, b = b, a = a }
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  args.buffBarBgColor = {
    type = "color",
    name = "Background color",
    order = 19,
    hasAlpha = true,

    get = function()
      local style = DB.GetStyleDB()
      return UnpackColor(style.buffBarBgColor, { 0, 0, 0, 0.5 })
    end,
    set = function(_, r, g, b, a)
      local style = DB.GetStyleDB()
      style.buffBarBgColor = { r = r, g = g, b = b, a = a }
      ns.Modules.PCM_BuffBars:RefreshSettings()
    end,
  }

  return {
    general = {
      type = "group",
      name = "General",
      order = 10,
      inline = true,
      args = {
        showTooltips = args.showTooltips,
        hideWhenInactive = args.hideWhenInactive,
        showName = args.showName,
        iconPlacement = args.iconPlacement,
        useClassColor = args.useClassColor,
      },
    },
    layout = {
      type = "group",
      name = "Layout",
      order = 20,
      inline = true,
      args = {
        orientation = args.orientation,
        drainDirection = args.drainDirection,
        layoutMode = args.layoutMode,
        growthDirection = args.growthDirection,
        width = args.width,
        height = args.height,
        rowSpacing = args.rowSpacing,
      },
    },
    appearance = {
      type = "group",
      name = "Appearance",
      order = 30,
      inline = true,
      args = {
        texture = args.texture,
        buffBarColor = args.buffBarColor,
        buffBarBgColor = args.buffBarBgColor,
        borderThickness = args.borderThickness,
        borderColor = args.borderColor,
      },
    },
  }
end
_PCM_BuildBuffBarsTabArgs = P:Def('_PCM_BuildBuffBarsTabArgs', _PCM_BuildBuffBarsTabArgs)

Config.BuildBuffBarsTabArgs = _PCM_BuildBuffBarsTabArgs
