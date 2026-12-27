-- Purpose: UnitFrames options, AceConfig builders, and grouped config mutation helpers.
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local CastBar  = ns.Modules.CastBar
local FrameUtil = ns.FrameUtil
local P = ns.Pleebug:DropIn({})
local CopyValue = ns.Util.CopyValue
local Config = ns.UFConfig
local PLAYER_CLASS = Config.PLAYER_CLASS
local UFCB_BlockCombat = Config.BlockCombat
local CB_RefreshUnit = Config.CB_RefreshUnit
local UFCB_BuildFixedGroup = Config.BuildFixedGroup
local UFCB_NewBuilder = Config.NewBuilder
local UFCB_BuildGlobalFontToggle = Config.BuildGlobalFontToggle
local UFCB_BuildFontSelect = Config.BuildFontSelect
local UFCB_BuildOutlineSelect = Config.BuildOutlineSelect
local UFCB_BuildTextureSelect = Config.BuildTextureSelect
local UFCB_BuildTestModeToggle = Config.BuildTestModeToggle

local EMPOWER_FIFTH_STAGE_COLOR = { 0.36, 0.90, 0.80, 0.5 }

local function UFCB_GetEmpowerStageColor(cfg, stage)
  local colors = cfg.empowerSegmentColors
  return colors and colors[stage]
    or CastBar.db.profile.player.empowerSegmentColors[stage]
    or EMPOWER_FIFTH_STAGE_COLOR
end

local function UFCB_BuildEmpowerStageColorArgs(options)
  local args = {}

  for index = 1, 5 do
    args["stage" .. index] = options:Color("empowerSegmentColors", {
      name = "Stage " .. index,
      order = index,
      read = function(cfg) return UFCB_GetEmpowerStageColor(cfg, index) end,
      write = function(cfg, color)
        local colors = cfg.empowerSegmentColors or {}
        for stage = 1, 5 do
          colors[stage] = colors[stage] or CopyValue(UFCB_GetEmpowerStageColor(cfg, stage))
        end
        colors[index] = color
        cfg.empowerSegmentColors = colors
      end,
    })
  end

  return args
end

local CASTBAR_ANCHOR_VALUES = {
  LEFT = "LEFT",
  RIGHT = "RIGHT",
  CENTER = "CENTER",
  TOP = "TOP",
  BOTTOM = "BOTTOM",
}

-- Keeps the nested tables, because the cast bar options and frames hold on to them.
local function UFCB_RestoreDefaults(settings, defaults)
  for key, value in pairs(settings) do
    if type(value) == "table" and type(defaults[key]) == "table" then
      UFCB_RestoreDefaults(value, defaults[key])
    else
      settings[key] = CopyValue(defaults[key])
    end
  end

  for key, value in pairs(defaults) do
    if settings[key] == nil then
      settings[key] = CopyValue(value)
    end
  end
end

-- The options for the cast bar text and for its timer: font, size and position.
local function UFCB_BuildCastbarTextArgs(options, names)
  return {
    useGlobalFont = UFCB_BuildGlobalFontToggle(options, "fontKey", "useGlobalFont", { name = "Use shared font" }),
    font = UFCB_BuildFontSelect(options, "fontKey", "useGlobalFont", { name = names.font }),
    outline = UFCB_BuildOutlineSelect(options, "flags", { name = names.outline }),
    fontSize = options:Range("size", { name = names.size, min = 6, max = 30 }),
    anchor = options:Select("anchor", { name = names.anchor, values = CASTBAR_ANCHOR_VALUES }),
    offsetX = options:Range("offX", { name = names.offsetX, min = -80, max = 80 }),
    offsetY = options:Range("offY", { name = names.offsetY, min = -40, max = 40 }),
  }
end

local function UFCB_SetOptionOrder(args, keys)
  for order, key in ipairs(keys) do
    args[key].order = order
  end
end

local function UFCB_BuildInstantCastArgs(options, RefreshSpellcastEvents)
  local function IsOff(cfg)
    return cfg.showInstantCasts == false
  end

  local function IsOverlayOff(cfg)
    return cfg.showInstantCasts == false or cfg.instantCastUseOverlay == false
  end

  return {
    feature = UFCB_BuildFixedGroup("Enable", 10, {
      showInstantCasts = options:Toggle("showInstantCasts", {
        name = "Enable", desc = "Shows a short GCD bar when your player unit successfully fires an instant spell.",
        order = 1, default = true, refresh = RefreshSpellcastEvents,
      }),
    }, 0.5),
    overlay = UFCB_BuildFixedGroup("Overlay settings", 20, {
      showOverlay = options:Toggle("instantCastUseOverlay", {
        name = "Show overlay", desc = "Add a decorative texture over the timed bar.", order = 5, default = true, disabled = IsOff,
      }),
      texture = UFCB_BuildTextureSelect(options, "instantCastOverlayTexture", { name = "Texture", order = 6, disabled = IsOverlayOff }),
      opacity = options:Range("instantCastOverlayAlpha", {
        name = "Opacity", order = 7, min = 0, max = 1, step = 0.05, disabled = IsOverlayOff,
      }),
    }, 0.333),
    bar = UFCB_BuildFixedGroup("Bar settings", 30, {
      direction = options:Select("instantCastFillMode", {
        name = "GCD direction", order = 2, values = { DRAIN = "Drain", FILL = "Fill" }, disabled = IsOff,
      }),
      texture = UFCB_BuildTextureSelect(options, "instantCastTexture", { name = "Texture", order = 3, disabled = IsOff }),
      opacity = options:Range("instantCastAlpha", { name = "Opacity", order = 4, min = 0.10, max = 1, step = 0.05, disabled = IsOff }),
    }, 0.5),
  }
end

-- Returns the options for the cast bar page, the instant cast page and the empower page.
local function UFCB_BuildCastbarArgs(unitKey)
  local cfg = CastBar.db.profile[unitKey]
  local isPlayer = unitKey == "player"
  local castbarUnit = unitKey == "boss" and "boss1" or unitKey

  -- An option's refresh is an extra function to run.
  local function NewBuilder(settings)
    return UFCB_NewBuilder(function() return settings end, function(refresh)
      if refresh then refresh() end
      CB_RefreshUnit(castbarUnit)
    end)
  end

  local options = NewBuilder(cfg)
  local text = NewBuilder(cfg.text)
  local time = NewBuilder(cfg.timeText)
  local target = NewBuilder(cfg.targetText)

  local function RefreshSnap()
    FrameUtil.RefreshSmartSnapState("CastBar_" .. castbarUnit)
  end

  local function RefreshSpellcastEvents()
    if isPlayer then
      CastBar:RefreshPlayerSpellcastEvents()
    end
  end

  local function IsTimeHidden()
    return cfg.timeText.showCast == false
  end

  local function IsTargetHidden()
    return cfg.displayTarget ~= true
  end

  local function TargetRange(key, name, order, min, max)
    return target:Range(key, {
      name = name, desc = "Enable Show cast target to change its position and width.",
      order = order, min = min, max = max, disabled = IsTargetHidden,
    })
  end

  local spellName = UFCB_BuildCastbarTextArgs(text, {
    font = "Font type", outline = "Font outline", size = "Name Font Size",
    anchor = "Spell Name Anchor", offsetX = "Name X offset", offsetY = "Name Y offset",
  })
  spellName.showName = text:Toggle("showName", {
    name = "Show spell name", default = true,
    write = function(settings, value)
      settings.showName = value
      cfg.__puiShowSpellName = value
    end,
  })
  spellName.fontColor = text:Color("color", { name = "Font color", hasAlpha = false })
  spellName.maxWidth = options:Range("nameMaxWidth", { name = "Max spell name width", min = 40, max = 400 })
  UFCB_SetOptionOrder(spellName, {
    "showName", "useGlobalFont", "font", "outline", "fontColor", "fontSize", "anchor", "offsetX", "offsetY", "maxWidth",
  })

  local castTime = UFCB_BuildCastbarTextArgs(time, {
    font = "Font", outline = "Outline", size = "Time font size",
    anchor = "Cast Time anchor", offsetX = "Time X offset", offsetY = "Time Y offset",
  })
  castTime.showCast = time:Toggle("showCast", {
    name = "Show cast time", default = true,
    write = function(settings, value)
      settings.showCast = value
      cfg.showTimeText = value
      cfg.__puiShowCastTime = value
    end,
  })
  castTime.showRemainingTime = options:Toggle("showRemainingTime", {
    name = "Show remaining time", desc = "Enable Show cast time to display remaining time.", default = true, disabled = IsTimeHidden,
  })
  castTime.showTotal = options:Toggle("showTotal", {
    name = "Show total duration", desc = "Enable Show cast time to display total duration.", default = true, disabled = IsTimeHidden,
  })
  castTime.font.desc = function()
    if castTime.font.disabled() then
      return "Using the global font. Turn off Use shared font to select a font here."
    end
    return "Font used for the cast time."
  end
  castTime.color = time:Color("color", { name = "Text color", hasAlpha = false })
  UFCB_SetOptionOrder(castTime, {
    "showCast", "showRemainingTime", "showTotal", "useGlobalFont", "font", "outline", "color",
    "fontSize", "anchor", "offsetX", "offsetY",
  })

  local uninterruptible = {
    shield = options:Select("uninterruptShieldMode", {
      name = "Shield", order = 8, values = { NONE = "None", LEFT = "Left", RIGHT = "Right", BOTH = "Both" },
    }),
    texture = options:Select("uninterruptTextureMode", {
      name = "Shield style", order = 9, values = { GRAY = "Gray (default)", DIM = "Dim (darker)" },
    }),
  }

  local args = {
    feature = UFCB_BuildFixedGroup("Feature", 0, {
      enabled = options:Toggle("enabled", { name = "Enable cast bar", order = 1, default = true, refresh = RefreshSpellcastEvents }),
      testMode = isPlayer and UFCB_BuildTestModeToggle("uf.castbars", "Test bar (cast + channel)", 21) or nil,
      reset = {
        type = "execute",
        name = "Reset cast bar to defaults",
        confirm = true,
        confirmText = "Restore this cast bar to its default settings?",
        desc = "Restore this cast bar's appearance, text, behavior, and position.",
        order = 900,
        func = function()
          if UFCB_BlockCombat() then return end

          UFCB_RestoreDefaults(cfg, CastBar.defaults.profile[unitKey])
          CastBar:NormalizeConfigProfile()
          RefreshSpellcastEvents()
          CB_RefreshUnit(castbarUnit)
          RefreshSnap()
          ns.OptionsLifecycle.RefreshModel({ "unitframes" })
        end,
      },
    }, 0.5),
    size = UFCB_BuildFixedGroup("Size", 1, {
      width = options:Range("width", { name = "Width (bar + icon)", order = 2, min = 120, max = 400, refresh = RefreshSnap }),
      height = options:Range("height", { name = "Height", order = 3, min = 8, max = 40, refresh = RefreshSnap }),
    }, 0.5),
    bar = UFCB_BuildFixedGroup("Bar", 2, {
      useCustomColor = options:Toggle("useCustomColor", { name = "Use custom color", order = 1 }),
      texture = UFCB_BuildTextureSelect(options, "texture", { name = "Texture", order = 2 }),
      color = options:Color("customColor", {
        name = "Color", desc = "Enable Use custom color to choose a bar color.", order = 3, hasAlpha = false,
        disabled = function() return cfg.useCustomColor ~= true end,
        read = function() return cfg.customColor or cfg.color end,
      }),
      backgroundColor = options:Color("bgColor", { name = "Background color", order = 4 }),
    }, 0.333),
    appearance = UFCB_BuildFixedGroup("Appearance", 3, {
      showIcon = options:Toggle("showIcon", { name = "Show Spell Icon", order = 6, default = true }),
      showPingOverlay = options:Toggle("showPingOverlay", { name = "Show Latency (Ping) overlay", order = 7, default = true }),
    }, 0.5),
    border = UFCB_BuildFixedGroup("Border", 4, {
      thickness = options:Range("borderSize", { name = "Thickness", order = 1, min = 0, max = 8 }),
      color = options:Color("borderColor", { name = "Color", order = 2 }),
    }, 0.5),
    spellName = UFCB_BuildFixedGroup("Spell name", 5, spellName, 0.5),
    castTime = UFCB_BuildFixedGroup("Cast time", 6, castTime, 0.5),
    castTarget = UFCB_BuildFixedGroup("Cast target", 7, {
      displayTarget = options:Toggle("displayTarget", {
        name = "Show cast target",
        desc = "The cast target uses the spell name's font. Choose its position around the bar below.",
        order = 0,
      }),
      anchor = target:Select("anchor", {
        name = "Position", desc = "Enable Show cast target to change its position and width.", order = 1,
        values = { LEFT = "Left of bar", RIGHT = "Right of bar", TOP = "Above bar", BOTTOM = "Below bar" },
        disabled = IsTargetHidden,
      }),
      offX = TargetRange("offX", "X offset", 2, -200, 200),
      offY = TargetRange("offY", "Y offset", 3, -200, 200),
      maxWidth = TargetRange("maxWidth", "Max target width", 4, 40, 400),
    }, 0.5),
    uninterruptible = UFCB_BuildFixedGroup("Uninterruptible casts", 8, uninterruptible, 0.5),
  }
  args.bar.args.useCustomColor.relWidth = 1

  if unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
    local defaults = CastBar.defaults.profile[unitKey]

    uninterruptible.gray = options:Toggle("grayUninterruptible", {
      name = "Gray bar", desc = "Turn the bar gray while the cast can't be interrupted.",
      order = 1, default = true, width = "relative", relWidth = 0.5,
    })

    local important = {
      showGlow = options:Toggle("showImportantGlow", {
        name = "Show glow",
        desc = "Add a glow to casts the game marks as important, such as deadly spells you should interrupt.",
        order = 1, default = true,
      }),
    }
    ns.Glow.AddOptions(important, "importantGlow", 2, {
      name = "Glow style",
      colorName = "Glow color",
      defaultStyle = defaults.importantGlowStyle,
      defaultColor = defaults.importantGlowColor,
      Get = function(key) return cfg[key] end,
      Set = function(key, value) cfg[key] = value end,
      Refresh = function() CB_RefreshUnit(castbarUnit) end,
      IsHidden = function() return cfg.showImportantGlow == false end,
    })
    args.important = UFCB_BuildFixedGroup("Important casts", 9, important, 0.5)
  end

  local instantArgs, empowerArgs

  if PLAYER_CLASS == "EVOKER" then
    empowerArgs = { bar = UFCB_BuildFixedGroup("Bar settings", 20, UFCB_BuildEmpowerStageColorArgs(options), 0.5) }
  end

  if isPlayer then
    if empowerArgs then
      empowerArgs.overlay = UFCB_BuildFixedGroup("Overlay settings", 10, {
        showPips = options:Toggle("showEmpowerPips", { name = "Show stage pips", order = 1, default = true }),
        showHold = options:Toggle("showEmpowerHold", { name = "Show hold area", order = 2, default = true }),
        holdColor = options:Color("empowerHoldColor", {
          name = "Hold area color", desc = "Enable Show empower hold area to choose its color.", order = 3,
          disabled = function() return cfg.showEmpowerHold == false end,
        }),
      }, 0.5)
    end

    args.channel = UFCB_BuildFixedGroup("Channels", 11, {
      showClipWarning = options:Toggle("showDisintegrateClipWarning", { name = "Enable Disintegrate clip warning", order = 1 }),
      showTicks = options:Toggle("showChannelTicks", { name = "Show channel tick markers", order = 2, default = true }),
      thickness = options:Range("channelTickThickness", {
        name = "Channel tick thickness", desc = "Enable Show channel tick markers to change their thickness.",
        order = 3, min = 1, max = 10,
        disabled = function() return cfg.showChannelTicks == false end,
      }),
      clipWarningText = options:Input("disintegrateClipWarningText", {
        name = "Disintegrate clip warning text", desc = "Enable Disintegrate clip warning to change its text.", order = 4,
        disabled = function() return cfg.showDisintegrateClipWarning ~= true end,
        write = function(_, value) cfg.disintegrateClipWarningText = value ~= "" and value or "DON'T CLIP" end,
      }),
    }, 0.5)

    instantArgs = UFCB_BuildInstantCastArgs(options, RefreshSpellcastEvents)
  end

  return args, instantArgs, empowerArgs
end
UFCB_BuildCastbarArgs = P:Def("UFCB_BuildCastbarArgs", UFCB_BuildCastbarArgs)
UFCB_GetEmpowerStageColor = P:Def("UFCB_GetEmpowerStageColor", UFCB_GetEmpowerStageColor)
UFCB_BuildEmpowerStageColorArgs = P:Def("UFCB_BuildEmpowerStageColorArgs", UFCB_BuildEmpowerStageColorArgs)
UFCB_BuildCastbarTextArgs = P:Def("UFCB_BuildCastbarTextArgs", UFCB_BuildCastbarTextArgs)
UFCB_BuildInstantCastArgs = P:Def("UFCB_BuildInstantCastArgs", UFCB_BuildInstantCastArgs)
UFCB_RestoreDefaults = P:Def("UFCB_RestoreDefaults", UFCB_RestoreDefaults)
UFCB_SetOptionOrder = P:Def("UFCB_SetOptionOrder", UFCB_SetOptionOrder)

Config.BuildCastbarArgs = UFCB_BuildCastbarArgs
