
-- File: PUI_UF_Config.lua
-- Purpose: UnitFrames options, AceConfig builders, and grouped config mutation helpers.


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace



local LibStub  = _G.LibStub
local Addon    = ns.Addon
local LSM      = ns.LSM
local OptionsUtil = ns.OptionsUtil
local UF       = ns.UnitFrames
local CastBar  = ns.Modules.CastBar
local FrameUtil = ns.FrameUtil
local _, PLAYER_CLASS = UnitClass("player")
local P = ns.Pleebug:DropIn({}, { name = "UnitFrames.Config" })


local function GetCBUnitCfg(unit)
  if unit == "boss" then
    return CastBar.db.profile.boss
  end

  return CastBar:GetUnitConfig(unit)
end

local CopyValue = ns.Util.CopyValue
local UnpackColor = ns.Util.UnpackColor

local lastCombatWarnTime = 0

local function WarnCombatLocked()
  local now = GetTime()
  if now > 0 and (now - lastCombatWarnTime) < 1.5 then
    -- A warning was shown very recently; skip to avoid chat spam.
    return
  end

  lastCombatWarnTime = now
  local msg = "Unit frame and cast bar settings cannot be changed while in combat."
  Addon:Print(msg)
end

local TEXT_MODE_VALUES = {
  CUR         = "Show current value",
  CUR_MAX     = "Show current / max",
  PERCENT     = "Show percent",
  CUR_PERCENT = "Show current + percent",
  HIDE        = "Hide",
}

local TEXT_ANCHOR_VALUES = {
  LEFT         = "Left",
  RIGHT        = "Right",
  CENTER       = "Center",
  TOP          = "Top",
  BOTTOM       = "Bottom",
  TOPLEFT      = "Top left",
  TOPRIGHT     = "Top right",
  BOTTOMLEFT   = "Bottom left",
  BOTTOMRIGHT  = "Bottom right",
}

local PARTY_ANCHOR_VALUES = TEXT_ANCHOR_VALUES

local PORTRAIT_STYLE_VALUES = {
  ["2D"] = "2D",
  ["3D"] = "3D",
}

local PORTRAIT_SIDE_VALUES = {
  LEFT = "Left",
  RIGHT = "Right",
}

local PORTRAIT_UNIT_KEYS = {
  "player",
  "target",
  "focus",
  "boss",
}

local MOUSEOVER_HIGHLIGHT_MODE_VALUES = {
  FRAME = "Frame glow",
  BORDER = "Health overlay",
  BOTH = "Both",
}

local THREAT_INDICATOR_STYLE_VALUES = {
  FRAME_GLOW = "Frame glow",
  BORDER_GLOW = "Border glow",
  BOTH = "Both",
}

local UFCB_RequestGroupedRefresh

local function UFCB_RefreshPartyAndRaid(flags)
  UFCB_RequestGroupedRefresh("party", false, flags)
  UFCB_RequestGroupedRefresh("raid", false, flags)
end

local function UFCB_RefreshUFTextures()
  Addon:ApplyOptionsChange("UnitFrames", { textures = true })
  UFCB_RefreshPartyAndRaid({ textures = true })
end

local function UFCB_RefreshUFMouseover()
  Addon:ApplyOptionsChange("UnitFrames", { mouseover = true })
  UFCB_RefreshPartyAndRaid({ mouseover = true })
end

local function UFCB_RefreshUFHealthPrediction()
  Addon:ApplyOptionsChange("UnitFrames", { mode = "healthPrediction" })
  UFCB_RefreshPartyAndRaid({ healthPrediction = true })
end

local function UFCB_RefreshUFTargetHighlight()
  UFCB_RefreshPartyAndRaid({ targetHighlight = true })
end

local function UFCB_RefreshUFAuras(flags)
  flags = flags or {}
  flags.auras = true
  Addon:ApplyOptionsChange("UnitFrames", flags)
end

local function UFCB_RefreshUFText()
  Addon:ApplyOptionsChange("UnitFrames", { mode = "text" })
  UFCB_RefreshPartyAndRaid({ text = true })
end

local function CB_RefreshUnit(unit)
  Addon:ApplyOptionsChange("CastBar", { unit = unit })
  ns.UFPreview.RefreshAuraManagerPreview()
end

local function UFCB_BlockCombat()
  if InCombatLockdown() then
    WarnCombatLocked()
    return true
  end
  return false
end

local function UFCB_BuildInlineArgsGroup(name, order, args)
  return {
    type = "group",
    name = name,
    order = order,
    inline = true,
    args = args,
  }
end

local function UFCB_IsUsingGlobalFont(fontKey, useGlobalFont)
  if useGlobalFont ~= nil then
    return useGlobalFont == true
  end

  return not fontKey or fontKey == "" or fontKey == ns.FontDropdown.STANDARD_FONT_KEY
end



local function UFCB_GetTextModeChoice(value)
  return value == "CUR_PCT" and "CUR_PERCENT" or value
end

local function UFCB_AreAllPortraitsEnabled()
  for index = 1, #PORTRAIT_UNIT_KEYS do
    local cfg = UF:GetConfigUnit(PORTRAIT_UNIT_KEYS[index])
    if cfg.portrait.enabled ~= true then
      return false
    end
  end

  return ns.Modules.PartyFrames.db.profile.portrait.enabled == true
end

local function UFCB_SetAllPortraitsEnabled(enabled)
  enabled = enabled == true

  for index = 1, #PORTRAIT_UNIT_KEYS do
    local cfg = UF:GetConfigUnit(PORTRAIT_UNIT_KEYS[index])
    cfg.portrait.enabled = enabled
  end

  ns.Modules.PartyFrames.db.profile.portrait.enabled = enabled

  Addon:ApplyOptionsChange("UnitFrames", { mode = "resize" })
  UFCB_RequestGroupedRefresh("party", false, { resize = true })
end

function UF:GetQuickSetupValue(key)
  local ufDB = UF.db.profile
  if key == "enabled" then
    return ufDB.enabled ~= false
  elseif key == "globalHealthTexture" then
    return ufDB.media.healthTexture
  elseif key == "globalPowerTexture" then
    return ufDB.media.powerTexture
  elseif key == "healthMode" then
    return UFCB_GetTextModeChoice(UF:GetConfigUnit("player").text.healthMode)
  elseif key == "shortenValues" then
    return ufDB.text.shortenValues == true
  elseif key == "playerPowerHeight" then
    return UF:GetConfigUnit("player").powerHeight
  elseif key == "portraitsEnabled" then
    return UFCB_AreAllPortraitsEnabled()
  elseif key == "borderThickness" then
    return ufDB.borderEdgeSize
  elseif key == "borderPlacement" then
    return ufDB.borderPlacement
  elseif key == "aurasEnabled" then
    return ufDB.auras.enabled ~= false
  end
end

function UF:SetQuickSetupValue(key, value)
  if UFCB_BlockCombat() then
    return
  end

  local ufDB = UF.db.profile
  if key == "enabled" then
    ufDB.enabled = value and true or false
  elseif key == "globalHealthTexture" then
    ufDB.media.healthTexture = value
    UFCB_RefreshUFTextures()
  elseif key == "globalPowerTexture" then
    ufDB.media.powerTexture = value
    UFCB_RefreshUFTextures()
  elseif key == "healthMode" then
    UF:GetConfigUnit("player").text.healthMode = value
    Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = "player" })
  elseif key == "shortenValues" then
    ufDB.text.shortenValues = value and true or false
    UFCB_RefreshUFText()
  elseif key == "playerPowerHeight" then
    UF:GetConfigUnit("player").powerHeight = value
    Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = "player" })
  elseif key == "portraitsEnabled" then
    UFCB_SetAllPortraitsEnabled(value)
  elseif key == "borderThickness" then
    ufDB.borderEdgeSize = value
    Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance" })
  elseif key == "borderPlacement" then
    ufDB.borderPlacement = value
    Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance" })
  elseif key == "aurasEnabled" then
    ufDB.auras.enabled = value and true or false
    UFCB_RefreshUFAuras()
  end
end


local function UFCB_GetCastbarRefreshUnit(unitKey)
  if unitKey == "boss" then
    return "boss1"
  end

  return unitKey
end

local function UFCB_GetOutlineValues()
  local STANDARD_OUTLINE_KEY = ns.Theme.STANDARD_OUTLINE_KEY
  return OptionsUtil.BuildOutlineValues(true, "Use global outline", STANDARD_OUTLINE_KEY), STANDARD_OUTLINE_KEY
end

local function UFCB_GetGlobalOutlineValue(v)
  local _, STANDARD_OUTLINE_KEY = UFCB_GetOutlineValues()
  v = ns.Theme.NormalizeOutlineFlags(v)

  if v == nil then
    return STANDARD_OUTLINE_KEY
  end

  return v
end

local function UFCB_SetStoredOutline(v)
  local _, STANDARD_OUTLINE_KEY = UFCB_GetOutlineValues()
  if v == STANDARD_OUTLINE_KEY then
    return nil
  end
  return ns.Theme.NormalizeOutlineFlags(v)
end


local function UFCB_BuildGeneralAppearanceArgs()
  local ufDB = UF.db.profile

  local colors = ufDB.colors

  return {
    borderThickness = {
      type = "range",
      name = "Border thickness",
      order = 1,
      min = 0,
      max = 6,
      step = 1,
      get = function()
        return UF:GetQuickSetupValue("borderThickness")
      end,
      set = function(_, v)
        UF:SetQuickSetupValue("borderThickness", v)
      end,
    },
    borderPlacement = {
      type = "select",
      name = "Border placement",
      order = 2,
      values = {
        inside = "Inside frame (shrinks bars)",
        outside = "Outside frame (does not cover bars)",
      },
      get = function()
        return UF:GetQuickSetupValue("borderPlacement")
      end,
      set = function(_, v)
        UF:SetQuickSetupValue("borderPlacement", v)
      end,
    },

    useReactionForNPC = {
      type = "toggle",
      name = "Use reaction color for NPCs",
      order = 4,
      
      get = function()
        return colors.useReactionForNPC ~= false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        colors.useReactionForNPC = v and true or false
        Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance" })
      end,
    },
    classColoredNames = {
      type = "toggle",
      name = "Class colored names",
      order = 4.5,
      get = function()
        return colors.useClassForNames == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        colors.useClassForNames = v and true or false
        Addon:ApplyOptionsChange("UnitFrames", { mode = "text" })
      end,
    },
    nameTextColor = {
      type = "color",
      name = "Name text",
      order = 5,
      get = function()
        local c = colors.nameText
        return c[1], c[2], c[3]
      end,
      set = function(_, r, g, b)
        if UFCB_BlockCombat() then return end
        colors.nameText = { r, g, b }
        Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance" })
      end,
    },
    deadTextColor = {
      type = "color",
      name = "Dead / ghost text",
      order = 6,
      get = function()
        local c = colors.deadText
        return c[1], c[2], c[3]
      end,
      set = function(_, r, g, b)
        if UFCB_BlockCombat() then return end
        colors.deadText = { r, g, b }
        Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance" })
      end,
    },
    healthMissingColor = {
      type = "color",
      name = "Missing Health",
      order = 7,
      hasAlpha = true,
      get = function()
        local c = colors.healthMissing
        return c[1], c[2], c[3], c[4]
      end,
      set = function(_, r, g, b, a)
        if UFCB_BlockCombat() then return end
        colors.healthMissing = { r, g, b, a or 1 }
        Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance" })
      end,
    },
    incomingHeals = UFCB_BuildInlineArgsGroup("Incoming heals", 7.5, {
      enabled = {
        type = "toggle",
        name = "Show incoming heals",
        order = 1,
        get = function()
          return ufDB.healthPrediction.incomingHeals ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          ufDB.healthPrediction.incomingHeals = v and true or false
          UFCB_RefreshUFHealthPrediction()
        end,
      },
      playerColor = {
        type = "color",
        name = "My incoming heals",
        order = 2,
        hasAlpha = true,
        disabled = function()
          return ufDB.healthPrediction.incomingHeals == false
        end,
        get = function()
          local c = colors.healthIncomingPlayer
          return c[1], c[2], c[3], c[4]
        end,
        set = function(_, r, g, b, a)
          if UFCB_BlockCombat() then return end
          colors.healthIncomingPlayer = { r, g, b, a or 0.55 }
          UFCB_RefreshUFHealthPrediction()
        end,
      },
      otherColor = {
        type = "color",
        name = "Other incoming heals",
        order = 3,
        hasAlpha = true,
        disabled = function()
          return ufDB.healthPrediction.incomingHeals == false
        end,
        get = function()
          local c = colors.healthIncomingOther
          return c[1], c[2], c[3], c[4]
        end,
        set = function(_, r, g, b, a)
          if UFCB_BlockCombat() then return end
          colors.healthIncomingOther = { r, g, b, a or 0.35 }
          UFCB_RefreshUFHealthPrediction()
        end,
      },
    }),
    damageAbsorbs = UFCB_BuildInlineArgsGroup("Shields and absorbs", 8, {
      enabled = {
        type = "toggle",
        name = "Show shields and absorbs",
        order = 1,
        get = function()
          return ufDB.healthPrediction.damageAbsorbs ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          ufDB.healthPrediction.damageAbsorbs = v and true or false
          UFCB_RefreshUFHealthPrediction()
        end,
      },
      color = {
        type = "color",
        name = "Shield absorb",
        order = 2,
        hasAlpha = true,
        disabled = function()
          return ufDB.healthPrediction.damageAbsorbs == false
        end,
        get = function()
          local c = colors.healthAbsorb
          return c[1], c[2], c[3], c[4]
        end,
        set = function(_, r, g, b, a)
          if UFCB_BlockCombat() then return end
          colors.healthAbsorb = { r, g, b, a or 0.8 }
          UFCB_RefreshUFHealthPrediction()
        end,
      },
    }),
    healAbsorbs = UFCB_BuildInlineArgsGroup("Heal absorbs", 9, {
      enabled = {
        type = "toggle",
        name = "Show heal absorbs",
        order = 1,
        get = function()
          return ufDB.healthPrediction.healAbsorbs ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          ufDB.healthPrediction.healAbsorbs = v and true or false
          UFCB_RefreshUFHealthPrediction()
        end,
      },
      color = {
        type = "color",
        name = "Heal absorb",
        order = 2,
        hasAlpha = true,
        disabled = function()
          return ufDB.healthPrediction.healAbsorbs == false
        end,
        get = function()
          local c = colors.healthHealAbsorb
          return c[1], c[2], c[3], c[4]
        end,
        set = function(_, r, g, b, a)
          if UFCB_BlockCombat() then return end
          colors.healthHealAbsorb = { r, g, b, a or 1 }
          UFCB_RefreshUFHealthPrediction()
        end,
      },
    }),
    portraitsEnabled = {
      type = "toggle",
      name = "Show portraits on supported frames",
      desc = "Show portraits on Player, Target, Focus, Boss, and Party frames. Each frame can still be changed individually in its Portrait settings.",
      order = 10,
      get = function()
        return UF:GetQuickSetupValue("portraitsEnabled")
      end,
      set = function(_, v)
        UF:SetQuickSetupValue("portraitsEnabled", v)
      end,
    },

    enableUnitMouseoverTooltips = {
      type = "toggle",
      name = "Enable unit mouseover tooltips",
      desc = "Shows the regular Blizzard unit tooltip when your mouse is over a PleebUI frame. This is the frame tooltip, not the aura icon tooltip.",
      order = 11,
      
      get = function()
        return ufDB.enableMouseoverTooltips ~= false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.enableMouseoverTooltips = v and true or false
        UFCB_RefreshUFMouseover()
      end,
    },
    enableUnitMouseoverHighlight = {
      type = "toggle",
      name = "Enable unit mouseover highlight",
      desc = "Adds a visual highlight to the full unit frame while your mouse is over it. This does not control aura icon tooltips.",
      order = 12,
      
      get = function()
        return ufDB.enableMouseoverHighlight ~= false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.enableMouseoverHighlight = v and true or false
        UFCB_RefreshUFMouseover()
      end,
    },
    unitMouseoverHighlightMode = {
      type = "select",
      name = "Mouseover highlight style",
      desc = "Choose how the frame highlight looks while the mouse is over a unit frame.",
      order = 13,
      values = MOUSEOVER_HIGHLIGHT_MODE_VALUES,
      disabled = function()
        return ufDB.enableMouseoverHighlight == false
      end,
      get = function()
        return ufDB.mouseoverHighlightMode
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.mouseoverHighlightMode = v
        UFCB_RefreshUFMouseover()
      end,
    },
    unitMouseoverHighlightStrength = {
      type = "range",
      name = "Mouseover highlight strength",
      desc = "Controls the opacity of the mouseover frame highlight.",
      order = 14,
      min = 0,
      max = 1,
      step = 0.01,
      disabled = function()
        return ufDB.enableMouseoverHighlight == false
      end,
      get = function()
        return ufDB.mouseoverHighlightStrength
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.mouseoverHighlightStrength = v
        UFCB_RefreshUFMouseover()
      end,
    },
    unitMouseoverHighlightBorderSize = {
      type = "range",
      name = "Mouseover border size",
      desc = "Controls the border thickness of the unit mouseover frame highlight.",
      order = 15,
      min = 0,
      max = 12,
      step = 1,
      disabled = function()
        return ufDB.enableMouseoverHighlight == false
      end,
      get = function()
        return ufDB.mouseoverHighlightBorderSize
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.mouseoverHighlightBorderSize = v
        UFCB_RefreshUFMouseover()
      end,
    },
    unitTargetHighlightBorderSize = {
      type = "range",
      name = "Target border size",
      desc = "Controls the border thickness of the party and raid target highlight.",
      order = 16,
      min = 0,
      max = 12,
      step = 1,
      get = function()
        return ufDB.targetHighlightBorderSize
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.targetHighlightBorderSize = v
        UFCB_RefreshUFTargetHighlight()
      end,
    },
  }
end

local function UFCB_BuildGeneralAurasArgs()
  local ufDB = UF.db.profile

  local auras = ufDB.auras
  local powerText = ufDB.powerText

  local args = {
    enableAuras = {
      type = "toggle",
      name = "Enable auras (buffs/debuffs)",
      order = 1,
      
      get = function()
        return UF:GetQuickSetupValue("aurasEnabled")
      end,
      set = function(_, v)
        UF:SetQuickSetupValue("aurasEnabled", v)
      end,
    },
    smoothBars = {
      type = "toggle",
      name = "Smooth bars",
      desc = "Health and power bars slide to their new value instead of jumping.",
      order = 12,
      get = function()
        return ufDB.smoothBars == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        ufDB.smoothBars = v == true
        ns.UFStyle.RefreshBarSmoothing()
      end,
    },
    enableAllUF = {
      type = "toggle",
      name = "Enable all unit frames",
      order = 3,
      
      get = function()
        return UF:GetQuickSetupValue("enabled")
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then
          ns.OptionsLifecycle.RefreshModel({ "unitframes" })
          return
        end

        v = v == true

        if UF:GetQuickSetupValue("enabled") == v then
          return
        end

        Addon:PUI_ConfirmAction({
          title = "Reload required",
          text = "Changing PleebUI unit frames requires reloading the UI.",
          yesText = "Apply + Reload",
          reloadUI = true,
          onYes = function()
            UF:SetQuickSetupValue("enabled", v)
          end,
          onNo = function()
            ns.OptionsLifecycle.RefreshModel({ "unitframes" })
          end,
        })
      end,
    },
    enableNumericPowerText = {
      type = "toggle",
      name = "Enable numeric power text (where used)",
      order = 5,
      
      get = function()
        return powerText.enabled ~= false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        powerText.enabled = v and true or false
        UFCB_RefreshUFText()
      end,
    },
    enableAllCastBars = {
      type = "toggle",
      name = "Enable all cast bars",
      order = 4,
      get = function()
        return CastBar.db.profile.enabled ~= false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        CastBar.db.profile.enabled = v and true or false
        CastBar:RefreshPlayerSpellcastEvents()
        CB_RefreshUnit()
      end,
    },
  }

  return args
end

local function UFCB_BuildGeneralTextFontsArgs()
  local ufDB = UF.db.profile

  local textGlobal = ufDB.text
  local outlineValues = UFCB_GetOutlineValues()

  return {
    useGlobalFont = {
      type = "toggle",
      name = "Use global font",
      order = 1,
      get = function()
        return UFCB_IsUsingGlobalFont(textGlobal.font, textGlobal.useGlobalFont)
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.useGlobalFont = v and true or false
        UFCB_RefreshUFText()
      end,
    },
    defaultFont = {
      type = "select",
      dialogControl = "LSM30_Font",
      name = "Default unit frame font",
      order = 2,
      values = OptionsUtil.BuildFontValues,
      disabled = function()
        return UFCB_IsUsingGlobalFont(textGlobal.font, textGlobal.useGlobalFont)
      end,
      get = function()
        return OptionsUtil.ResolveFontKey(textGlobal.font, textGlobal.useGlobalFont)
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.font = v
        textGlobal.useGlobalFont = false
        UFCB_RefreshUFText()
      end,
    },
    outline = {
      type = "select",
      name = "Outline",
      order = 2,
      values = outlineValues,
      get = function()
        return UFCB_GetGlobalOutlineValue(textGlobal.outline)
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.outline = UFCB_SetStoredOutline(v)
        UFCB_RefreshUFText()
      end,
    },
    fontSlug = {
      type = "toggle",
      name = "SLUG rendering",
      desc = "Use SLUG rendering for name, health, and power text on all unit frames, including party and raid. Applies to the Outline style; thick and shadow outlines keep their existing rendering.",
      order = 2.5,
      get = function()
        return textGlobal.fontSlug == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.fontSlug = v == true
        UFCB_RefreshUFText()
      end,
    },
    useNSRTNicknames = {
      type = "toggle",
      name = "Enable nicknames",
      order = 3,
      
      desc = "Uses NorthernSky nicknames for PleebUI unit frame, party frame, and raid frame names when available.",
      get = function()
        return textGlobal.useNSRTNicknames == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.useNSRTNicknames = v and true or false
        ns.UFTags.RefreshNicknames()
      end,
    },
    shortenValues = {
      type = "toggle",
      name = "Shorten values",
      order = 4,
      desc = "Shortens health and resource numbers with Blizzard-style abbreviations. Example: 12345 becomes 12.3k, and 1234567 becomes 1.2m. Percent-only modes are unchanged.",
      get = function()
        return UF:GetQuickSetupValue("shortenValues")
      end,
      set = function(_, v)
        UF:SetQuickSetupValue("shortenValues", v)
      end,
    },
    nameTextSize = {
      type = "range",
      name = "Name text size",
      order = 5,
      min = 8,
      max = 32,
      step = 1,
      get = function()
        return textGlobal.sizeName
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.sizeName = v
        UFCB_RefreshUFText()
      end,
    },
    healthTextSize = {
      type = "range",
      name = "Health text size",
      order = 6,
      min = 8,
      max = 32,
      step = 1,
      get = function()
        return textGlobal.sizeHealth
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.sizeHealth = v
        UFCB_RefreshUFText()
      end,
    },
    powerTextSize = {
      type = "range",
      name = "Power text size",
      order = 7,
      min = 8,
      max = 32,
      step = 1,
      get = function()
        return textGlobal.sizePower
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        textGlobal.sizePower = v
        UFCB_RefreshUFText()
      end,
    },
  }
end

local function UFCB_BuildGeneralAnchorsArgs()
  local ufDB = UF.db.profile

  local textGlobal = ufDB.text

  local function BuildAnchorArgs(title, orderBase, anchorKey, xKey, yKey)
    return {
      type = "group",
      name = title,
      inline = true,
      order = orderBase,
      args = {
        anchor = {
          type = "select",
          name = "Anchor point",
          order = 1,
          values = TEXT_ANCHOR_VALUES,
          get = function()
            return textGlobal[anchorKey]
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            textGlobal[anchorKey] = v
            UFCB_RefreshUFText()
          end,
        },
        offsetX = {
          type = "range",
          name = "X offset",
          order = 2,
          min = -40,
          max = 40,
          step = 1,
          get = function()
            return textGlobal[xKey]
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            textGlobal[xKey] = v
            UFCB_RefreshUFText()
          end,
        },
        offsetY = {
          type = "range",
          name = "Y offset",
          order = 3,
          min = -40,
          max = 40,
          step = 1,
          get = function()
            return textGlobal[yKey]
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            textGlobal[yKey] = v
            UFCB_RefreshUFText()
          end,
        },
      },
    }
  end

  local args = {
    name = BuildAnchorArgs("Name Settings", 1, "anchorName", "offsetNameX", "offsetNameY"),
    health = BuildAnchorArgs("Health Settings", 2, "anchorHealth", "offsetHealthX", "offsetHealthY"),
    power = BuildAnchorArgs("Power Settings", 3, "anchorPower", "offsetPowerX", "offsetPowerY"),
  }

  args.power.args.mode = {
    type = "select",
    name = "Power text mode",
    order = 4,
    values = TEXT_MODE_VALUES,
    get = function()
      return UFCB_GetTextModeChoice(textGlobal.powerMode)
    end,
    set = function(_, v)
      if UFCB_BlockCombat() then return end
      textGlobal.powerMode = v
      UFCB_RefreshUFText()
    end,
  }

  return args
end

local function UFCB_BuildGeneralTexturesArgs()
  local ufDB = UF.db.profile

  local media = ufDB.media
  local range = ufDB.range

  return {
    textures = UFCB_BuildInlineArgsGroup("Textures", 1, {
      healthTexture = {
        type = "select",
        dialogControl = "LSM30_Statusbar",
        name = "Health bar texture",
        order = 1,
        values = function()
          return OptionsUtil.BuildStatusbarValues(false)
        end,
        get = function()
          return UF:GetQuickSetupValue("globalHealthTexture")
        end,
        set = function(_, v)
          UF:SetQuickSetupValue("globalHealthTexture", v)
        end,
      },
      powerTexture = {
        type = "select",
        dialogControl = "LSM30_Statusbar",
        name = "Power bar texture",
        order = 2,
        values = function()
          return OptionsUtil.BuildStatusbarValues(false)
        end,
        get = function()
          return UF:GetQuickSetupValue("globalPowerTexture")
        end,
        set = function(_, v)
          UF:SetQuickSetupValue("globalPowerTexture", v)
        end,
      },
      absorbTexture = {
        type = "select",
        dialogControl = "LSM30_Statusbar",
        name = "Absorb texture",
        order = 3,
        values = function()
          return OptionsUtil.BuildStatusbarValues(false)
        end,
        get = function()
          return media.absorbTexture or media.healthTexture
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          media.absorbTexture = v
          UFCB_RefreshUFTextures()
        end,
      },
    }),
    range = {
      type = "group", name = "Range", inline = true, order = 2,
      arg = { puiExplicit = true },
      args = {
        outOfRangeAlpha = {
          type = "range",
          name = "Out-of-range opacity",
          order = 1,
          min = 0,
          max = 1,
          step = 0.05,
          isPercent = true,
          get = function()
            return range.outOfRangeAlpha
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            range.outOfRangeAlpha = v
            Addon:ApplyOptionsChange("UnitFrames", { mode = "range" })
          end,
        },
      },
    },
  }
end

local UFCB_MergeOptionArgs

local function UFCB_BuildSharedFrameGeneralArgs(opts)
  local function BuildOption(key, defaults)
    local src = opts[key]
    if not src then
      return nil
    end

    local out = {}
    for k, v in pairs(defaults) do
      out[k] = v
    end
    for k, v in pairs(src) do
      out[k] = v
    end
    return out
  end

  local args = {}
  local specs = {
    { "width", { type = "range", name = "Frame width", order = 1, min = 80, max = 400, step = 1 } },
    { "height", { type = "range", name = "Total frame height", order = 2, min = 12, max = 80, step = 1 } },
    { "powerHeight", { type = "range", name = "Power height", order = 3, min = 0, max = 20, step = 1 } },
    { "showPower", { type = "toggle", name = "Show power", order = 4 } },
    { "useClassColor", { type = "toggle", name = "Use class color", order = 5 } },
    { "showRoleIcon", { type = "toggle", name = "Show role icons", order = 6 } },
    { "roleIconPosition", { type = "select", name = "Role icon position", order = 6.1, values = TEXT_ANCHOR_VALUES } },
    { "borderSize", { type = "range", name = "Border size", order = 7, min = 0, max = 8, step = 1 } },
    { "spacing", { type = "range", name = "Spacing", order = 8, min = 0, max = 40, step = 1 } },
    { "orientation", { type = "select", name = "Orientation", order = 9 } },
    { "sortOrder", { type = "select", name = "Sort order", order = 10 } },
    { "growthY", { type = "select", name = "Vertical growth", order = 11 } },
    { "useCustomTexture", { type = "toggle", name = "Use custom textures for this frame", order = 12 } },
    { "healthTexture", { type = "select", dialogControl = "LSM30_Statusbar", name = "Health bar texture", order = 13, values = function() return OptionsUtil.BuildStatusbarValues(false) end } },
    { "powerTexture", { type = "select", dialogControl = "LSM30_Statusbar", name = "Power bar texture", order = 14, values = function() return OptionsUtil.BuildStatusbarValues(false) end } },
    { "absorbTexture", { type = "select", dialogControl = "LSM30_Statusbar", name = "Absorb texture", order = 15, values = function() return OptionsUtil.BuildStatusbarValues(false) end } },
  }

  for _, spec in ipairs(specs) do
    local key, defaults = spec[1], spec[2]
    local option = BuildOption(key, defaults)
    if option then
      args[key] = option
    end
  end

  if opts.note then
    args.note = {
      type = "description",
      name = opts.note.name,
      order = opts.note.order,
      fontSize = opts.note.fontSize,
    }
  end

  return UFCB_MergeOptionArgs(opts.prefixArgs, args, opts.suffixArgs)
end


local function UFCB_BuildUnitGeneralArgs(unitKey, extraNote)
  local cfg = UF:GetConfigUnit(unitKey)
  local ufDB = UF.db.profile

  cfg.media = cfg.media or {}

  local media = cfg.media
  local globalM = ufDB.media
  local unitDefaults = UF:GetDefaultUnitConfig(unitKey)
  local resetScope = "Restore frame size and texture settings to defaults."
  if unitKey == "player" then
    resetScope = "Restore frame size, texture settings, and resting, PvP and combat indicators to defaults."
  elseif unitKey == "boss" then
    resetScope = "Restore frame size, texture settings, growth direction and spacing to defaults."
  end

  return UFCB_BuildSharedFrameGeneralArgs({
    prefixArgs = {
      core = UFCB_BuildInlineArgsGroup(" ", 0.5, {
        reset = {
          type = "execute",
          name = "Reset to default",
          confirm = true,
          confirmText = resetScope .. "\n\nText, colors, auras, cast bar and portrait settings stay unchanged.",
          desc = resetScope .. " Text, colors, auras, cast bar and portrait settings stay unchanged.",
          order = 0.5,
          width = 0.8,
          func = function()
            if UFCB_BlockCombat() then return end

            cfg.width = unitDefaults.width
            cfg.height = unitDefaults.height
            cfg.powerHeight = unitDefaults.powerHeight

            if unitKey == "player" then
              cfg.showRestingIndicator = unitDefaults.showRestingIndicator ~= false
              cfg.showPvPIndicator = unitDefaults.showPvPIndicator ~= false
              cfg.showCombatIndicator = unitDefaults.showCombatIndicator ~= false
            end

            for key in pairs(media) do
              media[key] = nil
            end

            if unitKey == "boss" then
              cfg.growthDirection = unitDefaults.growthDirection
              cfg.spacing = unitDefaults.spacing
            end

            Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
            ns.OptionsLifecycle.RefreshModel({ "unitframes" })
          end,
        },
      }),
    },
    width = {
      order = 1,
      min = 120,
      max = unitKey == "player" and 600 or 400,
      get = function()
        return cfg.width
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        cfg.width = v
        Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
      end,
    },
    height = {
      order = 2,
      min = 12,
      max = 60,
      get = function()
        return cfg.height
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        cfg.height = v
        Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
      end,
    },
    powerHeight = {
      order = 3,
      min = 0,
      max = 20,
      get = function()
        if unitKey == "player" then
          return UF:GetQuickSetupValue("playerPowerHeight")
        end

        return cfg.powerHeight
      end,
      set = function(_, v)
        if unitKey == "player" then
          UF:SetQuickSetupValue("playerPowerHeight", v)
          return
        end

        if UFCB_BlockCombat() then return end
        cfg.powerHeight = v
        Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
      end,
    },
    useCustomTexture = {
      order = 4,
      name = "Use custom textures for this frame",
      desc = "If disabled, this frame uses the global textures from the Overview tab.",
      get = function()
        return media.useCustomTexture == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        media.useCustomTexture = v and true or false
        UFCB_RefreshUFTextures()
      end,
    },
    healthTexture = {
      order = 5,
      disabled = function()
        return media.useCustomTexture ~= true
      end,
      get = function()
        return media.healthTexture or globalM.healthTexture
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        media.healthTexture = v
        UFCB_RefreshUFTextures()
      end,
    },
    powerTexture = {
      order = 6,
      disabled = function()
        return media.useCustomTexture ~= true
      end,
      get = function()
        return media.powerTexture or globalM.powerTexture
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        media.powerTexture = v
        UFCB_RefreshUFTextures()
      end,
    },
    absorbTexture = {
      order = 7,
      disabled = function()
        return media.useCustomTexture ~= true
      end,
      get = function()
        return media.absorbTexture
          or media.healthTexture
          or globalM.absorbTexture
          or globalM.healthTexture
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        media.absorbTexture = v
        UFCB_RefreshUFTextures()
      end,
    },
    suffixArgs = unitKey == "player" and {
      showRestingIndicator = {
        type = "toggle",
        name = "Show rested indicator",
        order = 8,
        get = function()
          return cfg.showRestingIndicator ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          cfg.showRestingIndicator = v and true or false
          Addon:ApplyOptionsChange("UnitFrames", { mode = "indicators", unit = "player" })
        end,
      },
      showPvPIndicator = {
        type = "toggle",
        name = "Show faction / PvP indicator",
        order = 9,
        get = function()
          return cfg.showPvPIndicator ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          cfg.showPvPIndicator = v and true or false
          Addon:ApplyOptionsChange("UnitFrames", { mode = "indicators", unit = "player" })
        end,
      },
      showCombatIndicator = {
        type = "toggle",
        name = "Show combat indicator",
        order = 10,
        get = function()
          return cfg.showCombatIndicator ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          cfg.showCombatIndicator = v and true or false
          Addon:ApplyOptionsChange("UnitFrames", { mode = "indicators", unit = "player" })
        end,
      },
    } or unitKey == "boss" and {
      growthDirection = {
        type = "select",
        name = "Growth direction",
        order = 8,
        values = {
          UP = "Up",
          DOWN = "Down",
          LEFT = "Left",
          RIGHT = "Right",
        },
        get = function()
          return cfg.growthDirection
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          cfg.growthDirection = v
          Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = "boss" })
        end,
      },
      spacing = {
        type = "range",
        name = "Spacing",
        order = 9,
        min = 0,
        max = 80,
        step = 1,
        get = function()
          return cfg.spacing
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          cfg.spacing = v
          Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = "boss" })
        end,
      },
    } or nil,
    note = extraNote and {
      name = extraNote,
      order = 100,
      fontSize = "medium",
    } or nil,
  })
end

local function UFCB_BuildSharedTextLeafArgs(opts)
  local outlineValues = UFCB_GetOutlineValues()
  local typographyDisabled = opts.typographyDisabled
  local positionDisabled = opts.positionDisabled

  local args = {
    fontSize = {
      type = "range",
      name = opts.sizeName or "Font size",
      order = opts.sizeOrder or 2,
      min = opts.sizeMin or 8,
      max = opts.sizeMax or 32,
      step = opts.sizeStep or 1,
      disabled = typographyDisabled,
      get = opts.getSize,
      set = opts.setSize,
    },
    useGlobalFont = opts.getUseGlobalFont and {
      type = "toggle",
      name = "Use global font",
      order = (opts.fontOrder or 3) - 0.5,
      disabled = typographyDisabled,
      get = opts.getUseGlobalFont,
      set = opts.setUseGlobalFont,
    } or nil,
    font = {
      type = "select",
      dialogControl = "LSM30_Font",
      name = opts.fontName or "Font",
      order = opts.fontOrder or 3,
      values = OptionsUtil.BuildFontValues,
      disabled = function()
        if typographyDisabled and typographyDisabled() then
          return true
        end

        if opts.getUseGlobalFont then
          return opts.getUseGlobalFont() == true
        end

        return false
      end,
      get = opts.getFont,
      set = opts.setFont,
    },
    outline = {
      type = "select",
      name = opts.outlineName or "Outline",
      order = opts.outlineOrder or 4,
      values = outlineValues,
      disabled = typographyDisabled,
      get = opts.getOutline,
      set = opts.setOutline,
    },
    anchor = {
      type = "select",
      name = opts.anchorName or "Anchor point",
      order = opts.anchorOrder or 5,
      values = opts.anchorValues or TEXT_ANCHOR_VALUES,
      disabled = positionDisabled,
      get = opts.getAnchor,
      set = opts.setAnchor,
    },
    offsetX = {
      type = "range",
      name = opts.offsetXName or "X offset",
      order = opts.offsetXOrder or 6,
      min = opts.offsetXMin or -40,
      max = opts.offsetXMax or 40,
      step = opts.offsetXStep or 1,
      disabled = positionDisabled,
      get = opts.getOffsetX,
      set = opts.setOffsetX,
    },
    offsetY = {
      type = "range",
      name = opts.offsetYName or "Y offset",
      order = opts.offsetYOrder or 7,
      min = opts.offsetYMin or -40,
      max = opts.offsetYMax or 40,
      step = opts.offsetYStep or 1,
      disabled = positionDisabled,
      get = opts.getOffsetY,
      set = opts.setOffsetY,
    },
  }

  return UFCB_MergeOptionArgs(opts.prefixArgs, args, opts.suffixArgs)
end

local NAME_FORMAT_VALUES = {
  full = "First and last name",
  first = "First name only",
  last = "Last name only",
}

local function UFCB_BuildNameFormatOption(get, set)
  return {
    type = "select", name = "Name format", order = 20,
    values = NAME_FORMAT_VALUES, sorting = { "full", "first", "last" },
    get = get, set = set,
  }
end

local function UFCB_BuildUnitTextArgs(unitKey, kind)
  local cfg = UF:GetConfigUnit(unitKey)
  local ufDB = UF.db.profile


  local text = cfg.text
  local globalT = ufDB.text
  local unitDefaults = UF:GetDefaultUnitConfig(unitKey)
  local defaultText = unitDefaults.text

  local fontKey, outlineKey, customTypographyKey
  local anchorKey, offXKey, offYKey, customPositionKey
  if kind == "name" then
    fontKey = "nameFont"
    outlineKey = "nameOutline"
    customTypographyKey = "nameUseCustomTypography"
    anchorKey = "anchorName"
    offXKey = "offsetNameX"
    offYKey = "offsetNameY"
    customPositionKey = "nameUseCustomPosition"
  elseif kind == "health" then
    fontKey = "healthFont"
    outlineKey = "healthOutline"
    customTypographyKey = "healthUseCustomTypography"
    anchorKey = "anchorHealth"
    offXKey = "offsetHealthX"
    offYKey = "offsetHealthY"
    customPositionKey = "healthUseCustomPosition"
  else
    fontKey = "powerFont"
    outlineKey = "powerOutline"
    customTypographyKey = "powerUseCustomTypography"
    anchorKey = "anchorPower"
    offXKey = "offsetPowerX"
    offYKey = "offsetPowerY"
    customPositionKey = "powerUseCustomPosition"
  end

  local function UsesCustomTypography()
    return text[customTypographyKey] == true
  end

  local function UsesCustomPosition()
    return text[customPositionKey] == true
  end

  local function GetSizeKey()
    if kind == "name" then
      return "sizeName"
    elseif kind == "health" then
      return "sizeHealth"
    end
    return "sizePower"
  end

  local function GetMode()
    if kind == "health" then
      return UFCB_GetTextModeChoice(text.healthMode)
    elseif kind == "power" then
      return UFCB_GetTextModeChoice(text.powerMode or globalT.powerMode)
    end
    return nil
  end

  local prefixArgs = {
    resetSection = {
      type = "execute",
      name = "Reset " .. kind .. " to defaults",
      confirm = true,
      confirmText = "Restore this frame's " .. kind .. " settings to defaults?",
      desc = "Restore this frame's " .. kind .. " settings without resetting other sections.",
      order = 0.1,
      width = "full",
      func = function()
        if UFCB_BlockCombat() then return end

        local keys = {
          customTypographyKey,
          fontKey,
          outlineKey,
          GetSizeKey(),
          customPositionKey,
          anchorKey,
          offXKey,
          offYKey,
        }

        for _, key in ipairs(keys) do
          text[key] = defaultText[key]
        end

        if kind == "name" then
          text.hideNameText = defaultText.hideNameText
          text.showLevel = defaultText.showLevel
          if ns.Client.IsForever and (unitKey == "target" or unitKey == "boss") then
            text.showCreatureType = defaultText.showCreatureType
            text.creatureFontSize = defaultText.creatureFontSize
          end
          text.nameFormat = defaultText.nameFormat

        elseif kind == "health" then
          text.hideHealthText = defaultText.hideHealthText
          text.healthMode = defaultText.healthMode
          text.colorHealthByDifficulty = defaultText.colorHealthByDifficulty

        elseif kind == "power" then
          text.powerMode = defaultText.powerMode
        end

        Addon:ApplyOptionsChange("UnitFrames", {
          mode = "text",
          unit = unitKey,
        })

        ns.OptionsLifecycle.RefreshModel({ "unitframes" })
      end,
    },
    useCustomFont = {
      type = "toggle",
      name = "Override shared font settings",
      order = 1,
      desc = function()
        local sharedFont = OptionsUtil.ResolveFontKey(globalT.font, globalT.useGlobalFont)
        local sharedSize = globalT[GetSizeKey()]
        local sharedOutline = UFCB_GetGlobalOutlineValue(globalT.outline)

        return "Shared settings: "
          .. tostring(sharedFont)
          .. ", size " .. tostring(sharedSize)
          .. ", " .. tostring(sharedOutline)
          .. ". Enable this override to customize the font, size, and outline."
      end,
      get = function()
        return UsesCustomTypography()
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        text[customTypographyKey] = v and true or false
        UFCB_RefreshUFText()
      end,
    },
    useCustomPosition = {
      type = "toggle",
      name = "Override shared position",
      order = 4.5,
      desc = function()
        local anchor = globalT[anchorKey]
        local x = globalT[offXKey]
        local y = globalT[offYKey]

        return "Shared position: "
          .. TEXT_ANCHOR_VALUES[anchor]
          .. ", X " .. tostring(x)
          .. ", Y " .. tostring(y)
          .. ". Enable this override to set a separate position."
      end,
      get = function()
        return UsesCustomPosition()
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        text[customPositionKey] = v and true or false
        UFCB_RefreshUFText()
      end,
    },
  }

  if unitKey == "target" or unitKey == "boss" then
    local key, label
    if kind == "name" then
      key, label = "showLevel", "Show level"
      if ns.Client.IsForever then
        prefixArgs.showCreatureType = {
          type = "toggle", name = "Show creature type", order = 26,
          desc = "Include family or race when available.",
          get = function() return text.showCreatureType end,
          set = function(_, value)
            if UFCB_BlockCombat() then return end
            text.showCreatureType = value
            Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
          end,
        }
        prefixArgs.creatureFontSize = {
          type = "range", name = "Creature font size", order = 27,
          min = 8, max = 20, step = 1,
          disabled = function() return not text.showCreatureType end,
          get = function() return text.creatureFontSize end,
          set = function(_, value)
            if UFCB_BlockCombat() then return end
            text.creatureFontSize = value
            Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
          end,
        }
      end
    elseif kind == "health" then
      key, label = "colorHealthByDifficulty", "Color health numbers by difficulty"
    end
    if key then
      prefixArgs[key] = {
        type = "toggle", name = label, order = 25,
        get = function() return text[key] == true end,
        set = function(_, value)
          if UFCB_BlockCombat() then return end
          text[key] = value
          Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
        end,
      }
    end
  end

  if kind == "name" and ns.Client.IsForever then
    prefixArgs.nameFormat = UFCB_BuildNameFormatOption(
      function() return text.nameFormat or "full" end,
      function(_, value)
        if UFCB_BlockCombat() then return end
        text.nameFormat = value
        Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
      end
    )
  end

  if kind == "name" then
    prefixArgs.hideNameText = {
      type = "toggle",
      name = "Hide name",
      order = 0.5,
      get = function()
        return text.hideNameText == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        text.hideNameText = v == true
        Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
      end,
    }
  elseif kind == "health" then
    prefixArgs.hideHealthText = {
      type = "toggle",
      name = "Hide health numbers",
      order = 0.5,
      get = function()
        return text.hideHealthText == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        text.hideHealthText = v == true
        Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
      end,
    }

    if unitKey == "player" then
      prefixArgs.useClassColor = {
        type = "toggle",
        name = "Use class color",
        order = 0.7,
        get = function()
          return cfg.useClassColor ~= false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          cfg.useClassColor = v and true or false
          Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance", unit = "player" })
        end,
      }

      prefixArgs.healthColor = {
        type = "color",
        name = "Health color",
        order = 0.8,
        hidden = function()
          return cfg.useClassColor ~= false
        end,
        get = function()
          local themeColors = ns.UFStyle.GetUFThemeColors()
          local c = cfg.colors and cfg.colors.healthBar or themeColors.healthBar
          return c[1], c[2], c[3]
        end,
        set = function(_, r, g, b)
          if UFCB_BlockCombat() then return end
          cfg.colors = cfg.colors or {}
          cfg.colors.healthBar = { r, g, b, 1 }
          Addon:ApplyOptionsChange("UnitFrames", { mode = "appearance", unit = "player" })
        end,
      }
    end
  elseif kind == "power" then
    prefixArgs.hidePower = {
      type = "toggle",
      name = "Hide power",
      desc = "Hide the power bar and its text.",
      order = 0.5,
      get = function()
        return cfg.showPower == false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        cfg.showPower = v ~= true
        Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
      end,
    }

  end

  if kind == "health" or kind == "power" then
    prefixArgs.mode = {
      type = "select",
      name = (kind == "health") and "Health text mode" or "Power text mode",
      order = 8,
      values = TEXT_MODE_VALUES,
      get = function()
        if unitKey == "player" and kind == "health" then
          return UF:GetQuickSetupValue("healthMode")
        end

        return GetMode()
      end,
      set = function(_, v)
        if unitKey == "player" and kind == "health" then
          UF:SetQuickSetupValue("healthMode", v)
          return
        end

        if UFCB_BlockCombat() then return end

        if kind == "health" then
          text.healthMode = v
        else
          text.powerMode = v
        end

        UFCB_RefreshUFText()
      end,
    }
  end

  local function TypographyDisabled()
    return not UsesCustomTypography()
  end

  local function PositionDisabled()
    return not UsesCustomPosition()
  end

  return UFCB_BuildSharedTextLeafArgs({
    prefixArgs = prefixArgs,
    typographyDisabled = TypographyDisabled,
    positionDisabled = PositionDisabled,
    sizeName = "Font size",
    sizeOrder = 2,
    getSize = function()
      local key = GetSizeKey()
      return UsesCustomTypography() and text[key] or globalT[key]
    end,
    setSize = function(_, v)
      if UFCB_BlockCombat() then return end
      if not UsesCustomTypography() then return end
      text[GetSizeKey()] = v
      UFCB_RefreshUFText()
    end,
    getFont = function()
      if UsesCustomTypography() then
        return OptionsUtil.ResolveFontKey(text[fontKey], false)
      end

      return OptionsUtil.ResolveFontKey(globalT.font, globalT.useGlobalFont)
    end,
    setFont = function(_, v)
      if UFCB_BlockCombat() then return end
      if not UsesCustomTypography() then return end
      text[fontKey] = v
      UFCB_RefreshUFText()
    end,
    getOutline = function()
      local cur = UsesCustomTypography() and text[outlineKey] or globalT.outline
      return UFCB_GetGlobalOutlineValue(cur)
    end,
    setOutline = function(_, v)
      if UFCB_BlockCombat() then return end
      if not UsesCustomTypography() then return end
      text[outlineKey] = UFCB_SetStoredOutline(v)
      UFCB_RefreshUFText()
    end,
    anchorValues = TEXT_ANCHOR_VALUES,
    getAnchor = function()
      return UsesCustomPosition() and text[anchorKey] or globalT[anchorKey]
    end,
    setAnchor = function(_, v)
      if UFCB_BlockCombat() then return end
      if not UsesCustomPosition() then return end
      text[anchorKey] = v
      UFCB_RefreshUFText()
    end,
    getOffsetX = function()
      return UsesCustomPosition() and text[offXKey] or globalT[offXKey]
    end,
    setOffsetX = function(_, v)
      if UFCB_BlockCombat() then return end
      if not UsesCustomPosition() then return end
      text[offXKey] = v
      UFCB_RefreshUFText()
    end,
    getOffsetY = function()
      return UsesCustomPosition() and text[offYKey] or globalT[offYKey]
    end,
    setOffsetY = function(_, v)
      if UFCB_BlockCombat() then return end
      if not UsesCustomPosition() then return end
      text[offYKey] = v
      UFCB_RefreshUFText()
    end,
  })
end

local UFCB_AURA_GROWTH_X_VALUES = {
  LEFT = "Left",
  RIGHT = "Right",
}

local UFCB_AURA_GROWTH_Y_VALUES = {
  UP = "Up",
  DOWN = "Down",
}

local UFCB_AURA_SORT_DIRECTION_VALUES = {
  ASCENDING = "Ascending",
  DESCENDING = "Descending",
}

local UFCB_AURA_SORT_METHOD_VALUES = {
  TIME_REMAINING = "Time Remaining",
  DURATION = "Duration",
  NAME = "Name",
  INDEX = "Index",
  PLAYER = "Player",
}

local UFCB_CUSTOM_AURA_DISPLAY_TYPE_VALUES = {
  group = "Aura group",
  slot = "Aura slot",
}

local UFCB_CUSTOM_AURA_TYPE_VALUES = {
  HELPFUL = "Helpful",
  HARMFUL = "Harmful",
}

local UFCB_CUSTOM_AURA_FILTER_MODE_VALUES = {
  NONE = "Disabled",
  WHITELIST = "Whitelist",
  BLACKLIST = "Blacklist",
  BOTH = "Whitelist and blacklist",
}

local UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES = {
  DEFAULT = "All helpful auras",
  RAID = "Raid",
  RAID_IN_COMBAT = "Raid in combat",
  CROWD_CONTROL = "Crowd control",
  BIG_DEFENSIVE = "Big defensive",
  EXTERNAL_DEFENSIVE = "External defensive",
  RAID_PLAYER_DISPELLABLE = "Player-dispellable raid auras",
  DISPELLABLE = "Dispellable",
  IMPORTANT = "Important",
  CANCELABLE = "Cancelable",
}

local UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES = {
  DEFAULT = "All harmful auras",
  RAID = "Raid",
  RAID_IN_COMBAT = "Raid in combat",
  CROWD_CONTROL = "Crowd control",
  RAID_PLAYER_DISPELLABLE = "Player-dispellable raid auras",
  DISPELLABLE = "Dispellable",
}

local UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS = {
  HELPFUL = {
    DEFAULT = "All helpful auras.",
    RAID = "Helpful auras Blizzard considers applicable by you.",
    RAID_IN_COMBAT = "Auras Blizzard flags for raid frames during combat. Enable Cast by me to show the self-cast HoTs described by Blizzard's raid-frame filter.",
    CROWD_CONTROL = "Auras Blizzard classifies as crowd control, such as stuns, fears, silences, and slows.",
    BIG_DEFENSIVE = "Auras Blizzard classifies as major defensive cooldowns.",
    EXTERNAL_DEFENSIVE = "Auras Blizzard classifies as defensive cooldowns applied to another unit.",
    RAID_PLAYER_DISPELLABLE = "Helpful auras that someone in your raid can purge or steal.",
    DISPELLABLE = "Helpful auras that can be dispelled, purged, or stolen, regardless of whether you or your group can currently remove them.",
    IMPORTANT = "Helpful auras Blizzard flags as important, including buffs intended to remain visible on enemy nameplates.",
    CANCELABLE = "Helpful auras the player can cancel.",
  },
  HARMFUL = {
    DEFAULT = "All harmful auras.",
    RAID = "Harmful auras Blizzard considers dispellable by you.",
    RAID_IN_COMBAT = "Auras Blizzard flags for raid frames during combat.",
    CROWD_CONTROL = "Auras Blizzard classifies as crowd control, such as stuns, fears, silences, and slows.",
    RAID_PLAYER_DISPELLABLE = "Harmful auras that someone in your raid can dispel.",
    DISPELLABLE = "Harmful auras that can be dispelled, regardless of whether you or your group can currently remove them.",
  },
}

local UFCB_CUSTOM_AURA_SORT_METHOD_VALUES = UFCB_AURA_SORT_METHOD_VALUES
local UFCB_CUSTOM_AURA_SORT_DIRECTION_VALUES = UFCB_AURA_SORT_DIRECTION_VALUES


UFCB_MergeOptionArgs = function(...)
  local out = {}

  for i = 1, select("#", ...) do
    local src = select(i, ...)
    if src then
      for key, value in pairs(src) do
        out[key] = value
      end
    end
  end

  return out
end

local function UFCB_BuildAuraGeneralCommonArgs(getAuras, refresh)
  return {
    tooltips = {
      type = "toggle",
      name = "Enable aura mouseover tooltips",
      desc = "Master toggle for PleebUI aura icon tooltips. The global unit mouseover tooltip setting also hard-disables these.",
      order = 2,
      
      get = function()
        local auras = getAuras()
        return auras.tooltips ~= false
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        local auras = getAuras()
        auras.tooltips = v and true or false
        refresh()
      end,
    },
    tooltipKinds = {
      type = "group",
      name = "Tooltip categories",
      inline = true,
      order = 3,
      disabled = function()
        return getAuras().tooltips == false
      end,
      args = {
        buffTooltips = {
          type = "toggle",
          name = "Buffs",
          get = function()
            local auras = getAuras()
            return auras.buffTooltips ~= false
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            local auras = getAuras()
            auras.buffTooltips = v and true or false
            refresh()
          end,
        },
        debuffTooltips = {
          type = "toggle",
          name = "Debuffs",
          get = function()
            local auras = getAuras()
            return auras.debuffTooltips ~= false
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            local auras = getAuras()
            auras.debuffTooltips = v and true or false
            refresh()
          end,
        },

      },
    },
    clickThrough = {
      type = "toggle",
      name = "Click Through",
      desc = "Prevents the aura icons from taking mouse clicks. Use this when you want the unit frame underneath to handle your mouse instead of the icons.",
      order = 4,
      
      get = function()
        local auras = getAuras()
        return auras.clickThrough == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        local auras = getAuras()
        auras.clickThrough = v and true or false
        refresh()
      end,
    },
    spacing = {
      type = "range",
      name = "Spacing",
      order = 5,
      min = 0,
      max = 20,
      step = 1,
      get = function()
        local auras = getAuras()
        return auras.spacing or 2
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        local auras = getAuras()
        auras.spacing = v
        refresh()
      end,
    },
  }
end

local function UFCB_BuildAuraSpellIDTooltipArg(order)
  return {
    type = "toggle",
    name = "Show aura spell IDs outside /pui",
    desc = "PleebUI always shows aura spell IDs while /pui is open. Enable this to keep showing them after the window closes. The non-persistent CVar is reapplied on PLAYER_ENTERING_WORLD.",
    order = order,
    get = function()
      local quality = Addon.db.profile.quality
      return quality and quality.showAuraSpellIDs == true or false
    end,
    set = function(_, value)
      local profile = Addon.db.profile
      profile.quality = profile.quality or {}
      profile.quality.showAuraSpellIDs = value and true or false
      ns.AuraTooltipSettings.ApplyPreference(value == true)
    end,
  }
end

local function UFCB_FocusAuraSlotSpellID(displayID)
  local AceGUI = LibStub("AceGUI-3.0")

  for index = 1, AceGUI:GetWidgetCount("EditBox") do
    local editBox = _G["AceGUI-3.0EditBox" .. index]
    local widget = editBox and editBox.obj
    local user = widget and widget:GetUserDataTable()
    local option = user and user.option

    if editBox and editBox:IsShown()
      and option
      and option.arg and option.arg.puiAuraSlotSpellID == displayID
    then
      widget:SetFocus()
      widget:HighlightText()
      return
    end
  end
end

local AURA_EDITOR_PARENT_UNITS = {
  pet = "player",
  targettarget = "target",
  focustarget = "focus",
}

local function UFCB_CreateCustomAuraEditor(getAuras, refresh, fixedDisplayID, unitKey, defaultAuras)
  local editor = {
    fixedDisplayID = fixedDisplayID,
    unitKey = unitKey,
    defaultAuras = defaultAuras,
  }

  function editor:GetDisplays()
    return ns.UFAuraFilters.NormalizeDisplays(getAuras())
  end

  function editor:GetSelectedID()
    local auras = getAuras()
    local displays = self:GetDisplays()
    if self.fixedDisplayID then
      return displays[self.fixedDisplayID] and self.fixedDisplayID or nil
    end

    local selectedID = auras.selectedCustomDisplayID
    if selectedID and displays[selectedID] then
      return selectedID
    end

    selectedID = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_BUFF

    auras.selectedCustomDisplayID = selectedID
    return selectedID
  end

  function editor:GetSelectedDisplay()
    local displays = self:GetDisplays()
    local selectedID = self:GetSelectedID()
    return selectedID and displays[selectedID]
  end

  function editor:SyncSelection()
    local display = self:GetSelectedDisplay()
    if display then
      getAuras().selectedCustomDisplayID = display.id
    end
  end

  function editor:GetDisplayPath(displayID)
    local parentKey = AURA_EDITOR_PARENT_UNITS[self.unitKey]
    local path = parentKey and { "unitframes", parentKey, self.unitKey, "auras", "customDisplays" }
      or { "unitframes", self.unitKey, "auras", "customDisplays" }
    local display = self:GetDisplays()[displayID]

    if display and display.builtInKey == "DEFAULT_BUFF" then
      path[#path + 1] = "buffs"
    elseif display and display.builtInKey == "DEFENSIVES_EXTERNALS" then
      path[#path + 1] = "defensives"
    elseif display and display.builtInKey == "IMPORTANT_BUFFS" then
      path[#path + 1] = "important"
    elseif display and display.builtInKey == "DEFAULT_DEBUFF" then
      path[#path + 1] = "debuffs"
    else
      path[#path + 1] = "display_" .. tostring(displayID)
    end

    return path
  end

  function editor:Refresh(rebuildOptions, targetPath, afterSelect, changeType, displayID)
    ns.UFPreview.RefreshAuraManagerPreview()

    if self.runtimeRefreshTimer then
      self.runtimeRefreshTimer:Cancel()
      self.runtimeRefreshTimer = nil
    end

    local request = {
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = changeType,
    }

    if rebuildOptions then
      refresh(request)
      Addon:NotifyOptionsTreeChanged("unitframes", targetPath or ns._PUIActiveOptionsPath, afterSelect)
      return
    end

    self.runtimeRefreshTimer = C_Timer.NewTimer(0.15, function()
      self.runtimeRefreshTimer = nil
      refresh(request)
    end)
  end

  function editor:GetOrderedDisplays(auraType, includeProtected)
    local output = {}

    for _, display in ipairs(ns.UFAuraFilters.GetSortedDisplays(self:GetDisplays())) do
      if display.auraType == auraType and (includeProtected or not display.protected) then
        output[#output + 1] = display
      end
    end

    return output
  end

  function editor:ReindexCategory(auraType)
    local baseOrder = auraType == "HARMFUL" and 1200 or 300

    for index, display in ipairs(self:GetOrderedDisplays(auraType, false)) do
      display.order = baseOrder + (index * 10)
    end
  end

  function editor:MutateSelected(callback, rebuildOptions, changeType)
    if UFCB_BlockCombat() then
      return
    end

    local display = self:GetSelectedDisplay()
    if not display then
      return
    end

    callback(display)
    ns.UFAuraFilters.NormalizeDisplay(display, display.id)
    self:SyncSelection()

    local targetPath = rebuildOptions and self:GetDisplayPath(display.id) or nil
    local activePath = ns._PUIActiveOptionsPath
    local activeTab = activePath and activePath[#activePath]

    if targetPath and (activeTab == "overview" or activeTab == "advanced") then
      targetPath[#targetPath + 1] = activeTab
    end

    self:Refresh(rebuildOptions, targetPath, nil, changeType, display.id)
  end

  function editor:MutateSelectedBlacklist(callback)
    local display = self:GetSelectedDisplay()
    if not display or display.builtInKey ~= "DEFAULT_DEBUFF" then
      return
    end

    callback(display)
    ns.UFAuraFilters.NormalizeDisplay(display, display.id)
    self:SyncSelection()
    local targetPath = self:GetDisplayPath(display.id)
    targetPath[#targetPath + 1] = "advanced"
    self:Refresh(
      true,
      targetPath,
      nil,
      "filter",
      display.id
    )
  end

  function editor:CreateDisplay(displayType, auraType)
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local ordered = self:GetOrderedDisplays(auraType, false)
    local displays = self:GetDisplays()
    local id = auras.nextCustomDisplayID or 1

    while displays[id] do
      id = id + 1
    end

    local baseOrder = auraType == "HARMFUL" and 1200 or 300
    local display = ns.UFAuraFilters.CreateDisplay(id)

    display.displayType = displayType
    display.auraType = auraType
    display.order = (ordered[#ordered] and ordered[#ordered].order or baseOrder) + 10

    display.name = (displayType == "slot" and "Aura Slot " or "Aura Group ") .. tostring(id)

    if displayType == "slot" then
      display.spellFilterMode = "WHITELIST"
      display.includeSpellIDs = {}
      display.excludeSpellIDs = {}
      display.maxIcons = 1
    end

    displays[id] = ns.UFAuraFilters.NormalizeDisplay(display, id)
    auras.nextCustomDisplayID = id + 1
    auras.selectedCustomDisplayID = id

    self:ReindexCategory(auraType)

    local afterSelect
    if displayType == "slot" then
      afterSelect = function()
        UFCB_FocusAuraSlotSpellID(id)
      end
    end

    local targetPath = self:GetDisplayPath(id)

    if displayType == "slot" then
      targetPath[#targetPath + 1] = "advanced"
    end

    self:Refresh(true, targetPath, afterSelect, "topology", id)
  end

  function editor:DeleteSelectedDisplay()
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local displays = self:GetDisplays()
    local selectedID = self:GetSelectedID()
    local display = selectedID and displays[selectedID]
    if not display or display.protected then
      return
    end

    local auraType = display.auraType
    local remainingDisplays = {}

    for id, candidate in pairs(displays) do
      if id ~= selectedID then
        remainingDisplays[id] = candidate
      end
    end

    auras.customDisplays = remainingDisplays
    auras.selectedCustomDisplayID = nil
    self:ReindexCategory(auraType)

    local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS
    local replacementID = auraType == "HARMFUL"
      and builtInIDs.DEFAULT_DEBUFF
      or builtInIDs.DEFAULT_BUFF

    auras.selectedCustomDisplayID = replacementID
    self:Refresh(true, self:GetDisplayPath(replacementID), nil, "topology", selectedID)
  end

  function editor:ResetSelectedDisplay()
    if UFCB_BlockCombat() then
      return
    end

    local auras = getAuras()
    local display = self:GetSelectedDisplay()

    if not display then
      return
    end

    local builtInKey = display.builtInKey
    if builtInKey ~= "DEFAULT_BUFF"
      and builtInKey ~= "DEFENSIVES_EXTERNALS"
      and builtInKey ~= "IMPORTANT_BUFFS"
      and builtInKey ~= "CROWD_CONTROL"
      and builtInKey ~= "ARMOR_DEBUFF"
      and builtInKey ~= "DEFAULT_DEBUFF"
    then
      return
    end

    local displayID = display.id

    if ns.UFAuraFilters.ResetBuiltInDisplay(auras, builtInKey, self.defaultAuras) then
      self:Refresh(true, self:GetDisplayPath(displayID), nil, "topology", displayID)
    end
  end

  function editor:FieldsDisabled()
    return self:GetSelectedDisplay() == nil
  end

  function editor:IsGroupDisplay()
    local display = self:GetSelectedDisplay()
    return display and display.displayType == "group" or false
  end

  function editor:IsSlotDisplay()
    local display = self:GetSelectedDisplay()
    return display and display.displayType == "slot" or false
  end

  function editor:IsSelectedProtected()
    local display = self:GetSelectedDisplay()
    return display and display.protected == true or false
  end

  function editor:GetSelectedAuraType()
    local display = self:GetSelectedDisplay()
    return display and display.auraType or "HELPFUL"
  end

  return editor
end

local function UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, displayID, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, displayID, unitKey, defaultAuras)
  local changeTypesByField = {
    enabled = "state",
    showDefensives = "state",
    showExternals = "state",
    spellFilterMode = "filter",
    includeSpellIDs = "filter",
    excludeSpellIDs = "filter",
    filterPreset = "filter",
    onlyPlayer = "filter",
    bossAura = "filter",
    bossOrRoleAura = "filter",
    maxDuration = "filter",
    hidePermanent = "filter",
    hideRaidBuff = "filter",
    hideSated = "filter",
    iconSize = "layout",
    anchorPoint = "layout",
    relativePoint = "layout",
    xOffset = "layout",
    yOffset = "layout",
    maxIcons = "layout",
    spacing = "layout",
    growthX = "layout",
    growthY = "layout",
    sortMethod = "sort",
    sortDirection = "sort",
  }

  local function GetDisplay()
    local display = editor:GetSelectedDisplay()

    if display then
      editor:SyncSelection()
    end

    return display
  end

  local function GetValue(key, fallback)
    local display = GetDisplay()
    local value = display and display[key]

    if value == nil then
      return fallback
    end

    return value
  end

  local function SetValue(key, value, rebuildOptions)
    editor:MutateSelected(function(display)
      display[key] = value
    end, rebuildOptions, changeTypesByField[key] or "display")
  end

  local function FieldsDisabled()
    return editor:FieldsDisabled()
  end

  local function GroupOnlyDisabled()
    return FieldsDisabled() or not editor:IsGroupDisplay()
  end

  local function IsDefensivesDisplay()
    local display = GetDisplay()
    return display and display.specialType == "DEFENSIVES_EXTERNALS" or false
  end

  local function IsImportantBuffsDisplay()
    local display = GetDisplay()
    return display and display.specialType == "IMPORTANT_BUFFS" or false
  end

  local function IsCrowdControlDisplay()
    local display = GetDisplay()
    return display and display.builtInKey == "CROWD_CONTROL" or false
  end

  local function HasFixedAuraFilter()
    local display = GetDisplay()
    return IsDefensivesDisplay() or IsImportantBuffsDisplay() or IsCrowdControlDisplay()
      or (display and display.builtInKey == "ARMOR_DEBUFF")
  end

  local function IsDefaultDebuffDisplay()
    local display = GetDisplay()
    return display and display.builtInKey == "DEFAULT_DEBUFF" or false
  end

  local function IsDefaultDebuffBlacklistAvailable()
    return IsDefaultDebuffDisplay()
      and (unitKey == "target" or unitKey == "focus" or unitKey == "boss")
  end

  local function UsesDefaultDebuffEncounterUnion()
    return IsDefaultDebuffDisplay()
      and GetValue("includeBossAuras", false) == true
      and GetValue("onlyPlayer", false) == true
  end

  local function GetBlacklistUnitLabel()
    if unitKey == "boss" then
      return "boss frames"
    end

    return unitKey or "unit frame"
  end

  local function GetBlacklistedSpellValues()
    local values = {}

    for spellID in pairs(GetValue("excludeSpellIDs", {})) do
      local spellName = C_Spell.GetSpellName(spellID)
      values[spellID] = spellName
        and (spellName .. " (" .. tostring(spellID) .. ")")
        or tostring(spellID)
    end

    return values
  end

  local function HasBlacklistedSpells()
    return next(GetValue("excludeSpellIDs", {})) ~= nil
  end

  local function IsAppearanceOwner(display)
    display = display or GetDisplay()

    return display
      and (display.builtInKey == "DEFAULT_BUFF" or display.builtInKey == "DEFAULT_DEBUFF")
      or false
  end

  local function GetAppearanceStore(display)
    if IsAppearanceOwner(display) then
      display.appearance = display.appearance or {}
      return display.appearance
    end

    return display.appearanceOverrides
  end

  local function GetEffectiveAppearanceValue(key, fallback)
    local display = GetDisplay()
    if not display then
      return fallback
    end

    local store = GetAppearanceStore(display)
    if store[key] ~= nil then
      return store[key]
    end

    local auras = getAuras()
    local value = ns.UFAuraFilters.BuildEffectiveAppearance(auras, display)[key]

    if value == nil then
      return fallback
    end

    return value
  end

  local function HasAppearanceOverride(key)
    local display = GetDisplay()
    if not display then
      return false
    end

    if IsAppearanceOwner(display) then
      return true
    end

    return GetAppearanceStore(display)[key] ~= nil
  end

  local function SetAppearanceOverride(key, enabled, fallback)
    local inherited = GetEffectiveAppearanceValue(key, fallback)
    local display = GetDisplay()
    local changeType = IsAppearanceOwner(display) and "sharedAppearance" or "appearance"

    editor:MutateSelected(function(display)
      local store = GetAppearanceStore(display)
      store[key] = enabled and inherited or nil
    end, false, changeType)
  end

  local function SetAppearanceValue(key, value)
    local display = GetDisplay()
    local changeType = IsAppearanceOwner(display) and "sharedAppearance" or "appearance"

    editor:MutateSelected(function(display)
      GetAppearanceStore(display)[key] = value
    end, false, changeType)
  end

  local function AppearanceFieldDisabled(key)
    return FieldsDisabled() or not HasAppearanceOverride(key)
  end

  local function IncludeDisabled()
    if editor:IsSlotDisplay() then
      return FieldsDisabled()
    end

    local mode = GetValue("spellFilterMode", "NONE")
    return FieldsDisabled() or (mode ~= "WHITELIST" and mode ~= "BOTH")
  end

  local function ExcludeDisabled()
    if editor:IsSlotDisplay() then
      return true
    end

    local mode = GetValue("spellFilterMode", "NONE")
    return FieldsDisabled() or (mode ~= "BLACKLIST" and mode ~= "BOTH")
  end

  local sections = {
    display = {
      type = "group",
      name = "General",
      order = function()
        return editor:IsSlotDisplay() and 20 or 10
      end,
      inline = true,
      disabled = FieldsDisabled,
      args = {
        rename = {
          type = "input",
          name = "Display name",
          desc = "Give this Aura Group or Aura Slot a recognizable name.",
          order = 0.5,
          width = "full",
          hidden = function()
            return editor:IsSelectedProtected()
          end,
          get = function()
            return GetValue("name", "")
          end,
          set = function(_, value)
            local name = value:match("^%s*(.-)%s*$")
            SetValue("name", name, true)
          end,
        },
        enabled = {
          type = "toggle",
          name = "Enabled",
          order = 1,
          get = function()
            return GetValue("enabled", true) ~= false
          end,
          set = function(_, value)
            SetValue("enabled", value and true or false)
          end,
        },
        showDefensives = {
          type = "toggle",
          name = "Show defensives",
          order = 1.1,
          hidden = function()
            return not IsDefensivesDisplay()
          end,
          get = function()
            return GetValue("showDefensives", true) ~= false
          end,
          set = function(_, value)
            SetValue("showDefensives", value and true or false)
          end,
        },
        showExternals = {
          type = "toggle",
          name = "Show externals",
          order = 1.2,
          hidden = function()
            return not IsDefensivesDisplay()
          end,
          get = function()
            return GetValue("showExternals", true) ~= false
          end,
          set = function(_, value)
            SetValue("showExternals", value and true or false)
          end,
        },
        crowdControlDescription = {
          type = "description",
          name = "Shows the crowd-control debuff with the longest time remaining.",
          order = 1.3,
          width = "full",
          hidden = function()
            return not IsCrowdControlDisplay()
          end,
        },
        importantBuffsDescription = {
          type = "description",
          name = "Shows major offensive cooldown buffs. Big defensives and external defensives stay in their separate tracker.",
          order = 1.3,
          width = "full",
          hidden = function()
            return not IsImportantBuffsDisplay()
          end,
        },

        displayType = {
          type = "select",
          name = "Type",
          desc = "The display type is fixed when the display is created.",
          order = 3,
          values = UFCB_CUSTOM_AURA_DISPLAY_TYPE_VALUES,
          hidden = HasFixedAuraFilter,
          disabled = true,
          get = function()
            return GetValue("displayType", "group")
          end,
        },
        auraType = {
          type = "select",
          name = "Aura type",
          desc = "Helpful and Harmful displays cannot be converted after creation.",
          order = 4,
          values = UFCB_CUSTOM_AURA_TYPE_VALUES,
          hidden = IsDefensivesDisplay,
          disabled = true,
          get = function()
            return GetValue("auraType", "HELPFUL")
          end,
        },
        reset = {
          type = "execute",
          name = "Reset to default",
          confirm = true,
          confirmText = "Restore this section to its default settings?",
          desc = "Restore this built-in aura display to the current PleebUI defaults for this frame type.",
          order = 2,
          width = 0.8,
          hidden = function()
            local display = GetDisplay()
            return not display
              or (
                display.builtInKey ~= "DEFAULT_BUFF"
                and display.builtInKey ~= "DEFENSIVES_EXTERNALS"
                and display.builtInKey ~= "IMPORTANT_BUFFS"
                and display.builtInKey ~= "CROWD_CONTROL"
                and display.builtInKey ~= "ARMOR_DEBUFF"
                and display.builtInKey ~= "DEFAULT_DEBUFF"
              )
          end,
          func = function()
            editor:ResetSelectedDisplay()
          end,
        },
        delete = {
          type = "execute",
          name = function()
            return editor:IsSlotDisplay() and "Delete Aura Slot" or "Delete Aura Group"
          end,
          desc = "Permanently delete this custom aura display.",
          order = 2,
          width = 0.8,
          hidden = function()
            return editor:IsSelectedProtected()
          end,
          func = function()
            editor:DeleteSelectedDisplay()
          end,
        },
      },
    },
    spellIDs = {
      type = "group",
      name = function()
        return editor:IsSlotDisplay() and "Tracked aura" or "Spell ID filtering"
      end,
      order = function()
        return editor:IsSlotDisplay() and 10 or 20
      end,
      inline = true,
      hidden = function()
        return HasFixedAuraFilter() or IsDefaultDebuffDisplay()
      end,
      disabled = FieldsDisabled,
      args = {
        mode = {
          type = "select",
          name = "Spell ID filter mode",
          order = 1,
          values = UFCB_CUSTOM_AURA_FILTER_MODE_VALUES,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          get = function()
            return GetValue("spellFilterMode", "NONE")
          end,
          set = function(_, value)
            SetValue("spellFilterMode", value, true)
          end,
        },
        midnightWarning = {
          type = "description",
          name = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:16:16:0:0|t |cffffc107Midnight limitation:|r Harmful exact spell ID filters are evaluated by Blizzard's secure aura system. The editor can configure them, but cannot verify secret live aura identity in combat.",
          order = 1.5,
          width = "full",
          hidden = function()
            return editor:GetSelectedAuraType() ~= "HARMFUL"
          end,
        },
        includeSpellIDs = {
          arg = editor:IsSlotDisplay() and { puiAuraSlotSpellID = displayID } or nil,
          type = "input",
          name = function()
            return editor:IsSlotDisplay() and "Spell ID" or "Whitelisted spell IDs"
          end,
          desc = function()
            if editor:IsSlotDisplay() then
              return "Enter the single spell ID tracked by this Aura Slot."
            end

            return "Enter spell IDs separated by commas, spaces or line breaks."
          end,
          order = 2,
          width = "full",
          disabled = IncludeDisabled,
          get = function()
            return ns.UFAuraFilters.SpellIDsToText(GetValue("includeSpellIDs", {}))
          end,
          set = function(_, value)
            editor:MutateSelected(function(display)
              display.includeSpellIDs = ns.UFAuraFilters.NormalizeSpellIDs(value)
            end, false, "filter")
          end,
        },
        excludeSpellIDs = {
          type = "input",
          name = "Blacklisted spell IDs",
          desc = "Enter spell IDs separated by commas, spaces or line breaks. A spell ID present in both lists is excluded.",
          order = 3,
          width = "full",
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          disabled = ExcludeDisabled,
          get = function()
            return ns.UFAuraFilters.SpellIDsToText(GetValue("excludeSpellIDs", {}))
          end,
          set = function(_, value)
            editor:MutateSelected(function(display)
              display.excludeSpellIDs = ns.UFAuraFilters.NormalizeSpellIDs(value)
            end, false, "filter")
          end,
        },
      },
    },
    regularFilters = {
      type = "group",
      name = "Filtering",
      order = 25,
      inline = true,
      hidden = HasFixedAuraFilter,
      disabled = FieldsDisabled,
      args = {
        filterPreset = {
          type = "select",
          name = "Base filter",
          desc = function()
            local auraType = GetValue("auraType", "HELPFUL")
            local preset = GetValue("filterPreset", "DEFAULT")
            local descriptions = UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS[auraType]

            return descriptions[preset]
              or "Choose the base aura set. Spell ID filters and the options below narrow it further."
          end,
          order = 1,
          hidden = function()
            return editor:IsSlotDisplay() or IsDefaultDebuffDisplay()
          end,
          values = function()
            if GetValue("auraType", "HELPFUL") == "HARMFUL" then
              return UFCB_CUSTOM_AURA_HARMFUL_FILTER_VALUES
            end

            return UFCB_CUSTOM_AURA_HELPFUL_FILTER_VALUES
          end,
          get = function()
            return GetValue("filterPreset", "DEFAULT")
          end,
          set = function(_, value)
            SetValue("filterPreset", value)
          end,
        },
        filterGuide = {
          type = "description",
          name = function()
            local auraType = GetValue("auraType", "HELPFUL")
            local preset = GetValue("filterPreset", "DEFAULT")
            local descriptions = UFCB_CUSTOM_AURA_FILTER_DESCRIPTIONS[auraType]
            local description = descriptions[preset] or ""

            if auraType == "HARMFUL" then
              return description
                .. "\n\nThe Base filter selects one Blizzard aura category. Applied by me and the other filters below narrow that result further. Use another Aura Group to show an additional category."
            end

            return description
              .. "\n\nThe Base filter selects one Blizzard aura category. Cast by me and the other filters below narrow that result further. Use another Aura Group to show an additional category."
          end,
          order = 1.5,
          width = "full",
          hidden = function()
            return editor:IsSlotDisplay() or IsDefaultDebuffDisplay()
          end,
        },
        onlyPlayer = {
          type = "toggle",
          name = function()
            return editor:GetSelectedAuraType() == "HARMFUL"
              and "Applied by me"
              or "Cast by me"
          end,
          desc = function()
            if editor:GetSelectedAuraType() == "HARMFUL" then
              return "Show only debuffs applied by you, your pet, or your vehicle."
            end

            return "Show only buffs cast by you, your pet, or your vehicle."
          end,
          order = 2,
          get = function()
            return GetValue("onlyPlayer", false) == true
          end,
          set = function(_, value)
            SetValue("onlyPlayer", value and true or false)
          end,
        },
        bossAura = {
          type = "toggle",
          name = "Only boss auras",
          order = 3,
          hidden = function()
            return editor:IsSlotDisplay() or IsDefaultDebuffDisplay()
          end,
          get = function()
            return GetValue("bossAura", false) == true
          end,
          set = function(_, value)
            editor:MutateSelected(function(display)
              display.bossAura = value and true or false

              if value then
                display.bossOrRoleAura = false
              end
            end, false, "filter")
          end,
        },
        bossOrRoleAura = {
          type = "toggle",
          name = "Boss or role auras",
          order = 4,
          hidden = function()
            return editor:IsSlotDisplay() or IsDefaultDebuffDisplay()
          end,
          get = function()
            return GetValue("bossOrRoleAura", false) == true
          end,
          set = function(_, value)
            editor:MutateSelected(function(display)
              display.bossOrRoleAura = value and true or false

              if value then
                display.bossAura = false
              end
            end, false, "filter")
          end,
        },
        maxDuration = {
          type = "range",
          name = "Maximum duration",
          desc = "Set to 0 to disable the maximum-duration candidate filter.",
          order = 5,
          min = 0,
          max = 10800,
          step = 1,
          get = function()
            return GetValue("maxDuration", 0)
          end,
          set = function(_, value)
            SetValue("maxDuration", value)
          end,
        },
        hidePermanent = {
          type = "toggle",
          name = "Hide permanent auras",
          order = 6,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          get = function()
            return GetValue("hidePermanent", false) == true
          end,
          set = function(_, value)
            SetValue("hidePermanent", value and true or false)
          end,
        },
        hideRaidBuff = {
          type = "toggle",
          name = "Hide raid buff",
          desc = "Hides the core raid buff provided by your current class.",
          order = 7,
          hidden = function()
            return editor:IsSlotDisplay() or editor:GetSelectedAuraType() ~= "HELPFUL"
          end,
          get = function()
            return GetValue("hideRaidBuff", false) == true
          end,
          set = function(_, value)
            SetValue("hideRaidBuff", value and true or false)
          end,
        },
        hideSated = {
          type = "toggle",
          name = "Hide Sated",
          desc = "Hides Bloodlust-style lockout debuffs.",
          order = 8,
          hidden = function()
            return editor:IsSlotDisplay() or editor:GetSelectedAuraType() ~= "HARMFUL"
          end,
          get = function()
            return GetValue("hideSated", false) == true
          end,
          set = function(_, value)
            SetValue("hideSated", value and true or false)
          end,
        },
      },
    },
    blacklist = {
      type = "group",
      name = "Blacklist",
      desc = "Add Spell IDs to this frame's Default Debuffs blacklist.",
      order = 27,
      inline = true,
      hidden = function()
        return not IsDefaultDebuffBlacklistAvailable()
      end,
      disabled = FieldsDisabled,
      args = {
        enabled = {
          type = "toggle",
          name = "Enable blacklist",
          desc = function()
            return "Enable blacklisting debuffs on the " .. GetBlacklistUnitLabel() .. "."
          end,
          order = 1,
          get = function()
            return GetValue("spellFilterMode", "NONE") == "BLACKLIST"
          end,
          set = function(_, value)
            editor:MutateSelectedBlacklist(function(display)
              display.spellFilterMode = value and "BLACKLIST" or "NONE"
            end)
          end,
        },
        addSpellID = {
          type = "input",
          name = "Add Spell ID",
          desc = "Add a Spell ID to this frame's blacklist.",
          order = 2,
          width = "full",
          disabled = function()
            return GetValue("spellFilterMode", "NONE") ~= "BLACKLIST"
          end,
          validate = function(_, value)
            local spellID = tonumber(value)
            if spellID and spellID > 0 and spellID == math.floor(spellID) then
              return true
            end

            return "Enter a whole Spell ID."
          end,
          get = function()
            return ""
          end,
          set = function(_, value)
            local spellID = math.floor(tonumber(value))

            editor:MutateSelectedBlacklist(function(display)
              display.excludeSpellIDs[spellID] = true
            end)
          end,
        },
        spellIDHelp = {
          type = "description",
          name = function()
            return "While this window is open, mouse over a debuff on the "
              .. GetBlacklistUnitLabel()
              .. " to see its spell ID."
          end,
          order = 3,
          width = "full",
        },
        removeSpellID = {
          type = "select",
          name = "Remove blacklisted spell",
          desc = "View the spells blacklisted for this frame and select one to remove it.",
          order = 4,
          width = "full",
          values = GetBlacklistedSpellValues,
          disabled = function()
            return not HasBlacklistedSpells()
          end,
          confirm = function(_, spellID)
            local label = GetBlacklistedSpellValues()[tonumber(spellID)] or tostring(spellID)
            return "Remove " .. label .. " from this frame's blacklist?"
          end,
          get = function()
            return nil
          end,
          set = function(_, value)
            local spellID = tonumber(value)

            editor:MutateSelectedBlacklist(function(display)
              display.excludeSpellIDs[spellID] = nil
            end)
          end,
        },
      },
    },
    defensiveAppearance = {
      type = "group",
      name = "Appearance",
      order = 5,
      inline = true,
      hidden = function()
        return not IsDefensivesDisplay()
      end,
      disabled = FieldsDisabled,
      args = {
        iconSize = {
          type = "range",
          name = "Icon size",
          order = 1,
          min = 8,
          max = 64,
          step = 1,
          get = function()
            return GetValue("iconSize", 20)
          end,
          set = function(_, value)
            SetValue("iconSize", value)
          end,
        },
        tooltips = {
          type = "toggle",
          name = "Show tooltips",
          order = 2,
          disabled = function()
            return AppearanceFieldDisabled("tooltips") or getAuras().tooltips == false
          end,
          get = function()
            return GetEffectiveAppearanceValue("tooltips", true) ~= false
          end,
          set = function(_, value)
            SetAppearanceValue("tooltips", value == true)
          end,
        },
      },
    },
    defensiveLayout = {
      type = "group",
      name = "Position and layout",
      order = 30,
      inline = true,
      hidden = function()
        return not IsDefensivesDisplay()
      end,
      disabled = FieldsDisabled,
      args = {
        spacing = {
          type = "range",
          name = "Spacing",
          order = 1,
          min = 0,
          max = 20,
          step = 1,
          get = function()
            return GetValue("spacing", 2)
          end,
          set = function(_, value)
            SetValue("spacing", value)
          end,
        },
        anchorPoint = {
          type = "select",
          name = "Anchor",
          order = 2,
          values = PARTY_ANCHOR_VALUES,
          get = function()
            return GetValue("anchorPoint", "CENTER")
          end,
          set = function(_, value)
            editor:MutateSelected(function(display)
              display.anchorPoint = value
              display.relativePoint = value
            end, false, "layout")
          end,
        },
        xOffset = {
          type = "range",
          name = "X offset",
          order = 3,
          min = -300,
          max = 300,
          step = 1,
          get = function()
            return GetValue("xOffset", 0)
          end,
          set = function(_, value)
            SetValue("xOffset", value)
          end,
        },
        yOffset = {
          type = "range",
          name = "Y offset",
          order = 4,
          min = -300,
          max = 300,
          step = 1,
          get = function()
            return GetValue("yOffset", 0)
          end,
          set = function(_, value)
            SetValue("yOffset", value)
          end,
        },
      },
    },
    appearance = {
      type = "group",
      name = "Icon and text appearance",
      order = 5,
      inline = true,
      hidden = IsDefensivesDisplay,
      disabled = FieldsDisabled,
      args = {
        iconSize = {
          type = "range",
          name = "Icon size",
          order = 0.5,
          min = 8,
          max = 64,
          step = 1,
          get = function()
            return GetValue("iconSize", 20)
          end,
          set = function(_, value)
            SetValue("iconSize", value)
          end,
        },
        durationOverride = {
          type = "toggle",
          name = "Override duration font size",
          order = 1,
          hidden = function()
            return IsAppearanceOwner()
          end,
          get = function()
            return HasAppearanceOverride("durationTextSize")
          end,
          set = function(_, value)
            SetAppearanceOverride("durationTextSize", value == true, 11)
          end,
        },
        durationTextSize = {
          type = "range",
          name = "Duration font size",
          order = 2,
          min = 6,
          max = 32,
          step = 1,
          disabled = function()
            return AppearanceFieldDisabled("durationTextSize")
          end,
          get = function()
            return GetEffectiveAppearanceValue("durationTextSize", 11)
          end,
          set = function(_, value)
            SetAppearanceValue("durationTextSize", value)
          end,
        },
        stackOverride = {
          type = "toggle",
          name = "Override stack font size",
          order = 3,
          hidden = function()
            return IsAppearanceOwner()
          end,
          get = function()
            return HasAppearanceOverride("stackTextSize")
          end,
          set = function(_, value)
            SetAppearanceOverride("stackTextSize", value == true, 11)
          end,
        },
        stackTextSize = {
          type = "range",
          name = "Stack font size",
          order = 4,
          min = 6,
          max = 32,
          step = 1,
          disabled = function()
            return AppearanceFieldDisabled("stackTextSize")
          end,
          get = function()
            return GetEffectiveAppearanceValue("stackTextSize", 11)
          end,
          set = function(_, value)
            SetAppearanceValue("stackTextSize", value)
          end,
        },
        borderOverride = {
          type = "toggle",
          name = "Override border size",
          order = 5,
          hidden = function()
            return IsAppearanceOwner()
          end,
          get = function()
            return HasAppearanceOverride("borderSize")
          end,
          set = function(_, value)
            SetAppearanceOverride("borderSize", value == true, 1)
          end,
        },
        borderSize = {
          type = "range",
          name = "Border size",
          order = 6,
          min = 0,
          max = 8,
          step = 1,
          disabled = function()
            return AppearanceFieldDisabled("borderSize")
          end,
          get = function()
            return GetEffectiveAppearanceValue("borderSize", 1)
          end,
          set = function(_, value)
            SetAppearanceValue("borderSize", value)
          end,
        },
        tooltipsOverride = {
          type = "toggle",
          name = "Override tooltips",
          order = 7,
          hidden = function()
            return IsAppearanceOwner()
          end,
          get = function()
            return HasAppearanceOverride("tooltips")
          end,
          set = function(_, value)
            SetAppearanceOverride("tooltips", value == true, true)
          end,
        },
        tooltips = {
          type = "toggle",
          name = "Show tooltips",
          order = 8,
          disabled = function()
            return AppearanceFieldDisabled("tooltips")
          end,
          get = function()
            return GetEffectiveAppearanceValue("tooltips", true) ~= false
          end,
          set = function(_, value)
            SetAppearanceValue("tooltips", value == true)
          end,
        },
        swipeOverride = {
          type = "toggle",
          name = "Override cooldown swipe",
          order = 9,
          hidden = function()
            return IsAppearanceOwner()
          end,
          get = function()
            return HasAppearanceOverride("disableSwipe")
          end,
          set = function(_, value)
            SetAppearanceOverride("disableSwipe", value == true, false)
          end,
        },
        disableSwipe = {
          type = "toggle",
          name = "Disable cooldown swipe",
          order = 10,
          disabled = function()
            return AppearanceFieldDisabled("disableSwipe")
          end,
          get = function()
            return GetEffectiveAppearanceValue("disableSwipe", false) == true
          end,
          set = function(_, value)
            SetAppearanceValue("disableSwipe", value == true)
          end,
        },
        countdownOverride = {
          type = "toggle",
          name = "Override countdown text",
          order = 11,
          hidden = function()
            return IsAppearanceOwner()
          end,
          get = function()
            return HasAppearanceOverride("disableCountdownText")
          end,
          set = function(_, value)
            SetAppearanceOverride("disableCountdownText", value == true, false)
          end,
        },
        disableCountdownText = {
          type = "toggle",
          name = "Disable countdown text",
          order = 12,
          disabled = function()
            return AppearanceFieldDisabled("disableCountdownText")
          end,
          get = function()
            return GetEffectiveAppearanceValue("disableCountdownText", false) == true
          end,
          set = function(_, value)
            SetAppearanceValue("disableCountdownText", value == true)
          end,
        },
      },
    },
    layout = {
      type = "group",
      name = "Position and layout",
      order = 30,
      inline = true,
      hidden = IsDefensivesDisplay,
      disabled = FieldsDisabled,
      args = {
        anchorPoint = {
          type = "select",
          name = "Aura group point",
          desc = "The point on the aura group that is attached to the unit frame point below.",
          order = 2,
          values = PARTY_ANCHOR_VALUES,
          get = function()
            return GetValue("anchorPoint", "TOPLEFT")
          end,
          set = function(_, value)
            SetValue("anchorPoint", value)
          end,
        },
        relativePoint = {
          type = "select",
          name = "Unit frame point",
          desc = "The point on the unit frame that the aura group is attached to.",
          order = 2.1,
          values = PARTY_ANCHOR_VALUES,
          get = function()
            return GetValue("relativePoint", GetValue("anchorPoint", "TOPLEFT"))
          end,
          set = function(_, value)
            SetValue("relativePoint", value)
          end,
        },
        xOffset = {
          type = "range",
          name = "X offset",
          order = 3,
          min = -300,
          max = 300,
          step = 1,
          get = function()
            return GetValue("xOffset", 0)
          end,
          set = function(_, value)
            SetValue("xOffset", value)
          end,
        },
        yOffset = {
          type = "range",
          name = "Y offset",
          order = 4,
          min = -300,
          max = 300,
          step = 1,
          get = function()
            return GetValue("yOffset", 0)
          end,
          set = function(_, value)
            SetValue("yOffset", value)
          end,
        },

        maxIcons = {
          type = "range",
          name = function()
            return UsesDefaultDebuffEncounterUnion()
              and "Maximum auras per category"
              or "Maximum auras"
          end,
          desc = function()
            if UsesDefaultDebuffEncounterUnion() then
              return "Sets the separate limits for player-applied debuffs and boss or encounter debuffs."
            end

            return "Party and Raid use Icon size × Maximum auras for maximumLineSize. Player, Target, Focus and Boss use the unit-frame width."
          end,
          order = 6,
          min = 1,
          max = 40,
          step = 1,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          disabled = GroupOnlyDisabled,
          get = function()
            return GetValue("maxIcons", 4)
          end,
          set = function(_, value)
            SetValue("maxIcons", value)
          end,
        },
        spacing = {
          type = "range",
          name = "Icon spacing",
          order = 7,
          min = 0,
          max = 20,
          step = 1,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          disabled = GroupOnlyDisabled,
          get = function()
            return GetValue("spacing", 2)
          end,
          set = function(_, value)
            SetValue("spacing", value)
          end,
        },
        growthX = {
          type = "select",
          name = "Horizontal growth",
          order = 8,
          values = UFCB_AURA_GROWTH_X_VALUES,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          get = function()
            return GetValue("growthX", "RIGHT")
          end,
          set = function(_, value)
            SetValue("growthX", value)
          end,
        },
        growthY = {
          type = "select",
          name = "Vertical growth",
          order = 9,
          values = UFCB_AURA_GROWTH_Y_VALUES,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          get = function()
            return GetValue("growthY", "DOWN")
          end,
          set = function(_, value)
            SetValue("growthY", value)
          end,
        },
        sortMethod = {
          type = "select",
          name = "Sort method",
          order = 10,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          values = UFCB_CUSTOM_AURA_SORT_METHOD_VALUES,
          get = function()
            return GetValue("sortMethod", "TIME_REMAINING")
          end,
          set = function(_, value)
            SetValue("sortMethod", value)
          end,
        },
        sortDirection = {
          type = "select",
          name = "Sort direction",
          order = 11,
          hidden = function()
            return editor:IsSlotDisplay()
          end,
          values = UFCB_CUSTOM_AURA_SORT_DIRECTION_VALUES,
          get = function()
            return GetValue("sortDirection", "ASCENDING")
          end,
          set = function(_, value)
            SetValue("sortDirection", value)
          end,
        },
      },
    },
  }

  local advanced = {
    spellIDs = sections.spellIDs,
    regularFilters = sections.regularFilters,
    blacklist = sections.blacklist,
    appearance = sections.appearance,
    sorting = UFCB_BuildInlineArgsGroup("Sorting", 50, {
      sortMethod = sections.layout.args.sortMethod,
      sortDirection = sections.layout.args.sortDirection,
    }),
  }

  sections.spellIDs = nil
  sections.regularFilters = nil
  sections.blacklist = nil
  sections.iconSize = UFCB_BuildInlineArgsGroup("Size", 5, {
    iconSize = sections.appearance.args.iconSize,
  })
  sections.iconSize.hidden = IsDefensivesDisplay
  sections.iconSize.disabled = FieldsDisabled
  sections.appearance.args.iconSize = nil
  advanced.appearance = nil
  for order, definition in ipairs({
    { "duration", "Duration text", "durationTextSize", "durationOverride", "Font size" },
    { "stacks", "Stack text", "stackTextSize", "stackOverride", "Font size" },
    { "border", "Border", "borderSize", "borderOverride", "Thickness" },
    { "tooltips", "Tooltips", "tooltips", "tooltipsOverride", "Show tooltips" },
    { "swipe", "Cooldown swipe", "disableSwipe", "swipeOverride", "Hide swipe" },
    { "countdown", "Countdown", "disableCountdownText", "countdownOverride", "Hide countdown" },
  }) do
    local value = sections.appearance.args[definition[3]]
    local override = sections.appearance.args[definition[4]]
    value.name, value.order = definition[5], 10
    override.name, override.order = "Override shared setting", 20
    value.width, value.relWidth = "relative", 0.5
    override.width, override.relWidth = "relative", 0.5
    local group = UFCB_BuildInlineArgsGroup(definition[2], 10 + order, { value = value, override = override })
    group.arg = { puiExplicit = true }
    group.hidden, group.disabled = sections.appearance.hidden, sections.appearance.disabled
    advanced[definition[1]] = group
  end
  sections.appearance = nil
  sections.layout.args.sortMethod = nil
  sections.layout.args.sortDirection = nil
  for _, option in pairs(advanced.sorting.args) do
    option.width, option.relWidth = "relative", 0.5
  end

  return {
    overview = {
      type = "group",
      name = "Overview",
      order = 1,
      args = sections,
    },
    advanced = {
      type = "group",
      name = "Advanced",
      order = 2,
      args = advanced,
    },
  }
end

local function UFCB_GetAuraManagerTreeLabel(display)
  local anchor = PARTY_ANCHOR_VALUES[display.anchorPoint]
  local amount = display.displayType == "slot"
    and "1 aura"
    or tostring(display.maxIcons) .. " auras"

  return display.name .. " - " .. anchor .. " / " .. amount
end

local function UFCB_BuildAuraManagerTreeArgs(getAuras, refresh, defaultAuras, unitKey)
  local editor = UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, nil, defaultAuras)
  local displays = editor:GetDisplays()
  local builtInIDs = ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS
  local defaultBuffID = builtInIDs.DEFAULT_BUFF
  local defensivesID = builtInIDs.DEFENSIVES_EXTERNALS
  local importantBuffsID = builtInIDs.IMPORTANT_BUFFS
  local defaultDebuffID = builtInIDs.DEFAULT_DEBUFF
  local crowdControlID = builtInIDs.CROWD_CONTROL
  local tree = {}

  tree.buffs = {
    type = "group",
    name = "Default Buffs",
    order = 1,
    args = UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, defaultBuffID, defaultAuras, unitKey),
  }

  if displays[defensivesID] then
    tree.defensives = {
      type = "group",
      name = "Defensives and Externals",
      order = 2,
      args = UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, defensivesID, defaultAuras, unitKey),
    }
  end

  if displays[importantBuffsID] then
    tree.important = {
      type = "group",
      name = "Offensive Cooldowns",
      order = 3,
      args = UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, importantBuffsID, defaultAuras, unitKey),
    }
  end

  tree.debuffs = {
    type = "group",
    name = "Default Debuffs",
    order = 1000,
    args = UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, defaultDebuffID, defaultAuras, unitKey),
  }

  for index, displayID in ipairs({ crowdControlID, builtInIDs.ARMOR_DEBUFF }) do
    local display = displays[displayID]
    if display then
      tree["display_" .. displayID] = {
        type = "group",
        name = display.name,
        order = 1000 + index,
        args = UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, displayID, defaultAuras, unitKey),
      }
    end
  end

  for _, auraType in ipairs({ "HELPFUL", "HARMFUL" }) do
    for _, display in ipairs(editor:GetOrderedDisplays(auraType, false)) do
      local displayID = display.id

      tree["display_" .. tostring(displayID)] = {
        type = "group",
        name = function()
          local current = editor:GetDisplays()[displayID]
          return current and UFCB_GetAuraManagerTreeLabel(current) or "Aura display"
        end,
        order = display.order,
        args = UFCB_BuildCustomAuraDisplaysArgs(getAuras, refresh, displayID, defaultAuras, unitKey),
      }
    end
  end

  for _, page in pairs(tree) do
    page.childGroups = "tab"
  end

  return tree
end

local function UFCB_BuildSharedAuraTabs(opts)
  local getAuras = opts.getAuras
  local refresh = opts.refresh

  local generalArgs = UFCB_MergeOptionArgs(
    opts.generalPrefixArgs,
    UFCB_BuildAuraGeneralCommonArgs(getAuras, refresh),
    opts.generalSuffixArgs
  )
  local output = {
    general = {
      type = "group",
      name = "General",
      order = 1,
      args = generalArgs,
    },
  }

  generalArgs.showAuraSpellIDs = UFCB_BuildAuraSpellIDTooltipArg(6)
  output.customDisplays = {
    type = "group",
    name = "Aura Manager",
    order = 2,
    childGroups = "tree",
    args = UFCB_BuildAuraManagerTreeArgs(getAuras, refresh, opts.defaults, opts.unitKey),
  }

  return output
end

local function UFCB_BuildUnitAurasArgs(unitKey)
  return UFCB_BuildSharedAuraTabs({
    getAuras = function()
      return UF:GetConfigUnit(unitKey).auras
    end,
    refresh = function(flags)
      flags = flags or {}
      flags.unit = unitKey
      UFCB_RefreshUFAuras(flags)
    end,
    defaults = UF:GetDefaultUnitConfig(unitKey).auras,
    unitKey = unitKey,
  })
end

local function UFCB_GetGroupedModule(kind)
  return ns.Modules[kind == "raid" and "RaidFrames" or "PartyFrames"]
end

local function UFCB_GetGroupedDB(kind)
  return UFCB_GetGroupedModule(kind).db.profile
end

local function UFCB_BuildArenaPartyToggle(order)
  if ns.Client.IsForever then return end

  return {
    type = "toggle",
    name = "Use party frames in arenas",
    desc = "Show friendly arena teammates using your Party layout. Requires Party frames to be enabled.",
    order = order,
    get = function()
      return UFCB_GetGroupedDB("party").usePartyFramesInArena == true
    end,
    set = function(_, value)
      if UFCB_BlockCombat() then return end

      local party = UFCB_GetGroupedModule("party")
      party.db.profile.usePartyFramesInArena = value == true
      if party:IsEnabled() then
        party:RefreshRoster()
      end
    end,
  }
end

local groupedFramesConfirmation

local function UFCB_GetGroupedFramesEnabled(kind)
  local db = UFCB_GetGroupedDB(kind)
  local dialog = Addon._PUIConfirmDialog
  if groupedFramesConfirmation and groupedFramesConfirmation.db == db
    and dialog and dialog:IsShown() and dialog._onYes == groupedFramesConfirmation.apply
  then
    return groupedFramesConfirmation.enabled
  end

  return db.enabled ~= false
end

local function UFCB_SetGroupedModuleEnabled(kind, enabled)
  if UFCB_BlockCombat() then
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    return
  end

  local db = UFCB_GetGroupedDB(kind)

  enabled = enabled == true

  if (db.enabled ~= false) == enabled then
    return
  end

  local function ApplyEnabled()
    groupedFramesConfirmation = nil
    db.enabled = enabled
  end

  groupedFramesConfirmation = { db = db, enabled = enabled, apply = ApplyEnabled }
  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = "Changing PleebUI " .. kind .. " frames requires reloading the UI.",
    yesText = "Apply + Reload",
    reloadUI = true,
    onYes = ApplyEnabled,
    onNo = function()
      groupedFramesConfirmation = nil
      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  })
end

local function UFCB_RefreshGroupedTestPreview(kind)
  local testMode = ns.TestMode
  local controlKey = "uf." .. kind
  if not testMode:IsActive() or testMode:GetValue(controlKey) ~= true then
    return
  end

  testMode:Refresh("unitframes", "unit-frame-options", controlKey)
end

local function UFCB_RunGroupedRefreshNow(kind, fullRefresh, flags)
  local m = UFCB_GetGroupedModule(kind)
  if not m:IsEnabled() then
    return
  end

  flags = flags or {}

  if fullRefresh or flags.layout then
    m:SafeRefresh("layout")
    return
  end

  if flags.visibility then
    m:SafeRefresh("visibility")
    return
  end

  if flags.appearance then
    m:SafeRefresh("appearance")
    return
  end

  if flags.resize then
    m:SafeRefresh("resize")
    return
  end

  if flags.data then
    m:SafeRefresh("data")
    return
  end

  local handled = false

  if flags.textures then
    m:RefreshTextures()
    handled = true
  end

  if flags.mouseover then
    m:RefreshMouseoverSettings()
    handled = true
  end

  if flags.targetHighlight then
    m:RefreshTargetHighlight()
    handled = true
  end

  if flags.healthPrediction then
    m:RefreshFrames("healthPrediction")
    handled = true
  end

  if flags.auras then
    m:RefreshAuraDisplay(flags)
    handled = true
  end

  if flags.roleIcons or flags.indicators then
    m:RefreshRoleIcons(flags)
    handled = true
  end

  if flags.threat then
    m:RefreshThreat()
    handled = true
  end

  if flags.colors or flags.healthColor or flags.healthMissingColor or flags.powerMissingColor then
    m:RefreshColors(flags)
    handled = true
  end

  if flags.power then
    m:RefreshPowerLayout()
    handled = true
  end

  if flags.text then
    m:SafeRefresh("text")
    handled = true
  end

  if flags.range then
    m:SafeRefresh("range")
    handled = true
  end

  if not handled then
    m:SafeRefresh()
  end
end

local GroupedRefreshQueue = {}
local GroupedRefreshFrame = CreateFrame("Frame")
GroupedRefreshFrame:Hide()
GroupedRefreshFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()
  for kind, pending in pairs(GroupedRefreshQueue) do
    GroupedRefreshQueue[kind] = nil
    UFCB_RunGroupedRefreshNow(pending.kind, pending.fullRefresh, pending.flags)
    UFCB_RefreshGroupedTestPreview(pending.kind)
  end
end)

local function MergeGroupedRefreshFlags(target, source)
  if not source then
    return target
  end

  target = target or {}

  for key, value in pairs(source) do
    if value == true or target[key] == nil then
      target[key] = value
    end
  end

  return target
end

UFCB_RequestGroupedRefresh = function(kind, fullRefresh, flags)
  ns.UFPreview.RefreshAuraManagerPreview()

  local request = GroupedRefreshQueue[kind]
  if request then
    request.fullRefresh = request.fullRefresh or fullRefresh
    request.flags = MergeGroupedRefreshFlags(request.flags, flags)
    return
  end

  GroupedRefreshQueue[kind] = {
    kind = kind,
    fullRefresh = fullRefresh,
    flags = MergeGroupedRefreshFlags(nil, flags),
  }

  GroupedRefreshFrame:Show()
end

local function UFCB_MutateGrouped(kind, fullRefresh, flags, mutator)
  if UFCB_BlockCombat() then
    return
  end

  local m = UFCB_GetGroupedModule(kind)
  local db = UFCB_GetGroupedDB(kind)
  mutator(db, m)
  UFCB_RequestGroupedRefresh(kind, fullRefresh, flags)
end

local GROUPED_GENERAL_COMMON_RESET_KEYS = {
  enabled = true,
  width = true,
  height = true,
  powerHeight = true,
  borderSize = true,
  useClassColor = true,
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



local function UFCB_BuildPartyGeneralArgs(groupedKind, opts)
  opts = opts or {}

  local isRaid = groupedKind == "raid"
  local groupedDefaults = (
    isRaid and ns.UFDefaults.GetRaidDefaults() or ns.UFDefaults.GetPartyDefaults()
  ).profile
  local groupedResetKeys = isRaid and RAID_GENERAL_RESET_KEYS or PARTY_GENERAL_RESET_KEYS

  local function GetDB()
    return UFCB_GetGroupedDB(groupedKind)
  end

  local function SetGroupedValue(key, value, flags)
    UFCB_MutateGrouped(groupedKind, true, flags, function(db)
      db[key] = value
    end)
  end

  local function SetGroupedValueWithRefresh(key, value, fullRefresh, flags)
    if fullRefresh == true then
      SetGroupedValue(key, value, flags)
      return
    end

    UFCB_MutateGrouped(groupedKind, false, flags or { appearance = true }, function(db)
      db[key] = value
    end)
  end

  local indicatorRefreshFlagByKey = {
    showRaidRoleStrip = "indicatorRaidRoleStrip",
    raidRoleStripPosition = "indicatorRaidRoleStrip",
    raidRoleStripXOffset = "indicatorRaidRoleStrip",
    raidRoleStripYOffset = "indicatorRaidRoleStrip",
    raidRoleStripSize = "indicatorRaidRoleStrip",
    showLeader = "indicatorRaidRoleStrip",
    showRaidAssistant = "indicatorRaidRoleStrip",
    showMainTank = "indicatorRaidRoleStrip",
    showMainAssist = "indicatorRaidRoleStrip",
    showRoleIcon = "indicatorGroupRole",
    roleIconPosition = "indicatorGroupRole",
    roleIconXOffset = "indicatorGroupRole",
    roleIconYOffset = "indicatorGroupRole",
    roleIconSize = "indicatorGroupRole",
    showRaidTarget = "indicatorRaidTarget",
    raidTargetAnchorPoint = "indicatorRaidTarget",
    raidTargetXOffset = "indicatorRaidTarget",
    raidTargetYOffset = "indicatorRaidTarget",
    raidTargetSize = "indicatorRaidTarget",
    showReadyCheck = "indicatorStatus",
    showSummon = "indicatorStatus",
    showInCombat = "indicatorStatus",
    showCombatRes = "indicatorStatus",
    showPhase = "indicatorStatus",
    statusIconSize = "indicatorStatus",
  }

  local function GetGroupedRefreshFlags(key, flags)
    local indicatorFlag = flags and flags.indicators and indicatorRefreshFlagByKey[key]
    if indicatorFlag then
      flags[indicatorFlag] = true
    end

    return flags
  end

  local function BuildGroupedToggle(key, name, order, opts)
    opts = opts or {}

    return {
      type = "toggle",
      name = name,
      desc = opts.desc,
      order = order,
      
      hidden = opts.hidden,
      disabled = opts.disabled,
      get = opts.get or function()
        local db = GetDB()
        if opts.defaultTrue then
          return db[key] ~= false
        end

        return db[key] == true
      end,
      set = opts.set or function(_, v)
        SetGroupedValueWithRefresh(
          key,
          v and true or false,
          opts.fullRefresh,
          GetGroupedRefreshFlags(key, opts.flags)
        )
      end,
    }
  end

  local function SetBlizzardRaidFramesHidden(_, value)
    if UFCB_BlockCombat() then
      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
      return
    end

    value = value == true

    local db = GetDB()
    if db.hideBlizzard == value then
      return
    end

    Addon:PUI_ConfirmAction({
      title = "Reload required",
      text = "Changing Blizzard raid frames requires reloading the UI.",
      yesText = "Apply + Reload",
      reloadUI = true,
      onYes = function()
        GetDB().hideBlizzard = value
      end,
      onNo = function()
        ns.OptionsLifecycle.RefreshModel({ "unitframes" })
      end,
    })
  end

  local function BuildGroupedRange(key, name, order, minValue, maxValue, opts)
    opts = opts or {}

    return {
      type = "range",
      name = name,
      desc = opts.desc,
      order = order,
      min = minValue,
      max = maxValue,
      step = opts.step or 1,
      
      hidden = opts.hidden,
      disabled = opts.disabled,
      get = opts.get or function()
        return GetDB()[key]
      end,
      set = opts.set or function(_, v)
        SetGroupedValueWithRefresh(key, v, opts.fullRefresh, GetGroupedRefreshFlags(key, opts.flags))
      end,
    }
  end

  local function BuildGroupedSelect(key, name, order, values, opts)
    opts = opts or {}

    return {
      type = "select",
      name = name,
      desc = opts.desc,
      order = order,
      values = values,
      dialogControl = opts.dialogControl,
      
      hidden = opts.hidden,
      disabled = opts.disabled,
      get = opts.get or function()
        return GetDB()[key]
      end,
      set = opts.set or function(_, v)
        SetGroupedValueWithRefresh(key, v, opts.fullRefresh, GetGroupedRefreshFlags(key, opts.flags))
      end,
    }
  end

  local function BuildGroupedTextureSelect(key, name, order, getValue)
    return BuildGroupedSelect(key, name, order, function()
      return OptionsUtil.BuildStatusbarValues(false)
    end, {
      dialogControl = "LSM30_Statusbar",
      get = getValue,
      set = function(_, v)
        SetGroupedValueWithRefresh(key, v, false, { textures = true })
      end,
    })
  end

  local function BuildGroupedColor(colorKey, name, order, opts)
    return {
      type = "color",
      name = name,
      order = order,
      hasAlpha = opts.hasAlpha,
      hidden = opts.hidden,
      disabled = opts.disabled,
      get = function()
        local db = GetDB()
        local c = db.colors[colorKey]
        if opts.hasAlpha then
          return c[1], c[2], c[3], c[4]
        end
        return c[1], c[2], c[3]
      end,
      set = function(_, r, g, b, a)
        UFCB_MutateGrouped(groupedKind, false, opts.flags, function(db)
          db.colors[colorKey] = { r, g, b, a or 1 }
        end)
      end,
    }
  end

  local function MutateThreatIndicator(mutator)
    UFCB_MutateGrouped(groupedKind, false, { threat = true }, function(db)
      mutator(db.threatIndicator)
    end)
  end

  local frameOrientationValues = {
    VERTICAL = "Vertical",
    HORIZONTAL = "Horizontal",
  }

  local verticalGrowthValues = {
    DOWN = "Down",
    UP = "Up",
  }

  local sortOrderValues = {
    INDEX = "Group order",
    NAME = "Name",
    ROLE = "Role",
  }

  local partyGroupByValues = {
    INDEX = "Index",
    NAME = "Name",
    ROLE = "Role",
  }

  local roleSortOrderValues = {
    ["TANK,DAMAGER,HEALER,NONE"] = "Tank → DPS → Healer",
    ["TANK,HEALER,DAMAGER,NONE"] = "Tank → Healer → DPS",
    ["DAMAGER,TANK,HEALER,NONE"] = "DPS → Tank → Healer",
    ["DAMAGER,HEALER,TANK,NONE"] = "DPS → Healer → Tank",
    ["HEALER,TANK,DAMAGER,NONE"] = "Healer → Tank → DPS",
    ["HEALER,DAMAGER,TANK,NONE"] = "Healer → DPS → Tank",
  }

  local sortDirectionValues = {
    ASC = "Ascending",
    DESC = "Descending",
  }

  local function ApplyGeneralDefaults(reloadAfterReset)
    local db = GetDB()

    for key in pairs(GROUPED_GENERAL_COMMON_RESET_KEYS) do
      local value = groupedDefaults[key]
      db[key] = CopyValue(value)
    end

    for key in pairs(groupedResetKeys) do
      local value = groupedDefaults[key]
      db[key] = CopyValue(value)
    end

    for key in pairs(GROUPED_GENERAL_COLOR_RESET_KEYS) do
      local value = groupedDefaults.colors[key]
      db.colors[key] = CopyValue(value)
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
    UFCB_GetGroupedModule(groupedKind):SafeRefresh()
    UFCB_RefreshGroupedTestPreview(groupedKind)
    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end

  local resetScope = isRaid
    and "Restore raid frame activation, layout, textures, health colors, threat indicator and group settings to defaults."
    or "Restore party frame activation, layout, textures, health colors, visibility conditions and group indicators to defaults."
  local resetArenaDescription = ns.Client.IsForever and "" or " This also resets the shared arena layout setting."
  local resetDescription = resetScope .. resetArenaDescription
    .. " Text, auras, cast bar, portrait and range opacity settings stay unchanged."

  local function ResetGeneralDefaults()
    if UFCB_BlockCombat() then return end

    local db = GetDB()
    local requiresReload = db.enabled ~= groupedDefaults.enabled
      or (isRaid and db.hideBlizzard ~= groupedDefaults.hideBlizzard)
      or (not isRaid and db.showPlayer ~= groupedDefaults.showPlayer)

    Addon:PUI_ConfirmAction({
      title = "Reset " .. groupedKind .. " layout and core settings",
      text = resetDescription .. (requiresReload and "\n\nThis will reload the UI." or ""),
      yesText = requiresReload and "Reset + Reload" or "Reset",
      reloadUI = requiresReload,
      onYes = function()
        if UFCB_BlockCombat() then return end
        ApplyGeneralDefaults(requiresReload)
      end,
    })
  end

  local args = {
    core = UFCB_BuildInlineArgsGroup(" ", 1, {
      reset = {
        type = "execute",
        name = "Reset layout and core settings",
        confirm = false,
        desc = resetDescription,
        order = 0.5,
        width = 0.8,
        func = ResetGeneralDefaults,
      },
      enabled = BuildGroupedToggle("enabled", isRaid and "Enable raid frames (reload required)" or "Enable party frames (reload required)", 1, {
        desc = "Changing this setting requires a UI reload.",
        get = function()
          return UFCB_GetGroupedFramesEnabled(groupedKind)
        end,
        set = function(_, v)
          UFCB_SetGroupedModuleEnabled(groupedKind, v and true or false)
        end,
      }),
      hideBlizzard = isRaid and BuildGroupedToggle("hideBlizzard", "Hide Blizzard raid frames (reload required)", 2, {
        desc = "Fully disables Blizzard raid frames. Requires a UI reload.",
        set = SetBlizzardRaidFramesHidden,
      }) or nil,
      enableMainTankFrames = BuildGroupedToggle("enableMainTankFrames", "Enable Main Tank Frames", 2.5, {
        flags = { visibility = true },
        hidden = function()
          return not isRaid
        end,
      }),
      usePartyFramesInArena = UFCB_BuildArenaPartyToggle(4),
    }),
    frameLayout = UFCB_BuildInlineArgsGroup(" ", 2, {
      width = BuildGroupedRange("width", "Frame width", 1, isRaid and 40 or 80, 400, { flags = { resize = true } }),
      height = BuildGroupedRange("height", "Total frame height", 2, 12, 80, { flags = { resize = true } }),
      powerHeight = BuildGroupedRange("powerHeight", "Power height", 3, 0, 20, { flags = { power = true } }),
      borderSize = BuildGroupedRange("borderSize", "Border size", 4, 0, 8, { flags = { resize = true } }),
    }),
    indicators = UFCB_BuildInlineArgsGroup(" ", 4, {
      enableThreatIndicator = {
        type = "toggle",
        name = "Enable aggro indicator",
        order = 0.1,
        get = function()
          return GetDB().threatIndicator.enabled ~= false
        end,
        set = function(_, v)
          MutateThreatIndicator(function(t)
            t.enabled = v and true or false
          end)
        end,
      },
      threatIndicatorStyle = {
        type = "select",
        name = "Aggro indicator style",
        order = 0.2,
        values = THREAT_INDICATOR_STYLE_VALUES,
        disabled = function()
          return GetDB().threatIndicator.enabled == false
        end,
        get = function()
          return GetDB().threatIndicator.style
        end,
        set = function(_, v)
          MutateThreatIndicator(function(t)
            t.style = v
          end)
        end,
      },
      threatIndicatorBorderSize = {
        type = "range",
        name = "Aggro border size",
        order = 0.3,
        min = 0,
        max = 12,
        step = 1,
        disabled = function()
          return GetDB().threatIndicator.enabled == false
        end,
        get = function()
          return GetDB().threatIndicator.borderSize
        end,
        set = function(_, v)
          MutateThreatIndicator(function(t)
            t.borderSize = v
          end)
        end,
      },
      raidRoleStrip = {
        type = "group",
        name = "Raid role strip",
        order = 1,
        inline = true,
        args = {
          showRaidRoleStrip = BuildGroupedToggle("showRaidRoleStrip", "Toggle", 1, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          raidRoleStripPosition = BuildGroupedSelect("raidRoleStripPosition", "Anchor Point", 2, TEXT_ANCHOR_VALUES, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          raidRoleStripXOffset = BuildGroupedRange("raidRoleStripXOffset", "X offset", 3, -64, 64, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          raidRoleStripYOffset = BuildGroupedRange("raidRoleStripYOffset", "Y offset", 4, -64, 64, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          raidRoleStripSize = BuildGroupedRange("raidRoleStripSize", "Size", 5, 8, 32, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          showLeader = BuildGroupedToggle("showLeader", "Show leader", 6, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          showRaidAssistant = BuildGroupedToggle("showRaidAssistant", "Show raid assistant", 7, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
            hidden = function()
              return not isRaid
            end,
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          showMainTank = BuildGroupedToggle("showMainTank", "Show main tank", 8, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
            hidden = function()
              return not isRaid
            end,
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
          showMainAssist = BuildGroupedToggle("showMainAssist", "Show main assist", 9, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
            hidden = function()
              return not isRaid
            end,
            disabled = function()
              return GetDB().showRaidRoleStrip == false
            end,
          }),
        },
      },
      roleIcon = {
        type = "group",
        name = "Group role icon",
        order = 2,
        inline = true,
        args = {
          showRoleIcon = BuildGroupedToggle("showRoleIcon", "Toggle", 1, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          roleIconPosition = BuildGroupedSelect("roleIconPosition", "Anchor Point", 2, TEXT_ANCHOR_VALUES, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRoleIcon == false
            end,
          }),
          roleIconXOffset = BuildGroupedRange("roleIconXOffset", "X offset", 3, -64, 64, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRoleIcon == false
            end,
          }),
          roleIconYOffset = BuildGroupedRange("roleIconYOffset", "Y offset", 4, -64, 64, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRoleIcon == false
            end,
          }),
          roleIconSize = BuildGroupedRange("roleIconSize", "Size", 5, 8, 32, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRoleIcon == false
            end,
          }),
        },
      },
      raidMarker = {
        type = "group",
        name = "Raid marker",
        order = 3,
        inline = true,
        args = {
          showRaidTarget = BuildGroupedToggle("showRaidTarget", "Toggle", 1, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          raidTargetAnchorPoint = BuildGroupedSelect("raidTargetAnchorPoint", "Anchor Point", 2, TEXT_ANCHOR_VALUES, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidTarget == false
            end,
          }),
          raidTargetXOffset = BuildGroupedRange("raidTargetXOffset", "X offset", 3, -64, 64, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidTarget == false
            end,
          }),
          raidTargetYOffset = BuildGroupedRange("raidTargetYOffset", "Y offset", 4, -64, 64, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidTarget == false
            end,
          }),
          raidTargetSize = BuildGroupedRange("raidTargetSize", "Size", 5, 8, 60, {
            fullRefresh = false,
            flags = { indicators = true },
            disabled = function()
              return GetDB().showRaidTarget == false
            end,
          }),
        },
      },
      missingBuffs = {
        type = "group",
        name = "Missing buffs",
        order = 5,
        inline = true,
        hidden = function() return not ns.Client.IsForever end,
        args = {
          enabled = BuildGroupedToggle("showMissingBuffs", "Show missing buffs", 1, {
            desc = "Shows buffs you know how to cast on group members who are missing them. Only active out of combat.",
            flags = { indicators = true },
          }),
          thornsOnTanks = BuildGroupedToggle("missingBuffsThornsOnTanks", "Thorns only on tanks", 2, {
            hidden = function() return select(2, UnitClass("player")) ~= "DRUID" end,
            disabled = function() return GetDB().showMissingBuffs ~= true end,
            flags = { indicators = true },
          }),
        },
      },
      remainingIndicators = {
        type = "group",
        name = "Remaining indicators",
        order = 4,
        inline = true,
        args = {
          showReadyCheck = BuildGroupedToggle("showReadyCheck", "Show ready check", 1, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          showSummon = BuildGroupedToggle("showSummon", "Show summon", 2, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          showInCombat = BuildGroupedToggle("showInCombat", "Show in combat", 3, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          showCombatRes = BuildGroupedToggle("showCombatRes", "Show battle resurrection", 4, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          showPhase = BuildGroupedToggle("showPhase", "Show phase", 5, {
            defaultTrue = true,
            fullRefresh = false,
            flags = { indicators = true },
          }),
          statusIconSize = BuildGroupedRange("statusIconSize", "Size", 6, 8, 48, {
            fullRefresh = false,
            flags = { indicators = true },
          }),
        },
      },
    }),
    colors = UFCB_BuildInlineArgsGroup("Colors", 5, {
      useClassColor = BuildGroupedToggle("useClassColor", "Use class color", 1, { defaultTrue = true, fullRefresh = false, flags = { healthColor = true } }),
      unitFrameColor = BuildGroupedColor("healthBar", "Unit frame color", 2, {
        flags = { healthColor = true },
        hidden = function()
          return GetDB().useClassColor ~= false
        end,
      }),
      missingHealthColor = BuildGroupedColor("healthMissing", "Missing health color", 3, {
        hasAlpha = true,
        flags = { healthMissingColor = true },
      }),
    }),
    textures = UFCB_BuildInlineArgsGroup("Textures", 5.5, {
      healthTexture = BuildGroupedTextureSelect("healthTexture", "Health bar texture", 1, function()
        return GetDB().healthTexture
      end),
      powerTexture = BuildGroupedTextureSelect("powerTexture", "Power bar texture", 2, function()
        return GetDB().powerTexture
      end),
      absorbTexture = BuildGroupedTextureSelect("absorbTexture", "Absorb texture", 3, function()
        local db = GetDB()
        return db.absorbTexture or db.healthTexture
      end),
    }),
  }

  if not isRaid then
    args.core.args.showSelfInParty = BuildGroupedToggle("showPlayer", "Show self in party", 5, {
      flags = { visibility = true },
    })
    args.core.args.showSolo = BuildGroupedToggle("showSolo", "Show party while solo", 5.5, {
      
      desc = "Show party frames while you are not in a group.",
      flags = { visibility = true },
    })
    args.core.args.hideInRaid = BuildGroupedToggle("hideInRaid", "Hide in raid", 6, {
      
      defaultTrue = true,
      flags = { visibility = true },
    })

    args.frameLayout.args.orientation = BuildGroupedSelect("orientation", "Orientation", 4, frameOrientationValues)
    args.frameLayout.args.growthY = BuildGroupedSelect("growthY", "Vertical growth", 5, verticalGrowthValues, {
      disabled = function()
        return GetDB().orientation == "HORIZONTAL"
      end,
    })
    args.frameLayout.args.spacing = BuildGroupedRange("spacing", "Spacing", 6, 0, 40)

    args.sorting = UFCB_BuildInlineArgsGroup(" ", 6, {
      groupBy = BuildGroupedSelect("groupBy", "Group by", 1, partyGroupByValues, {
        flags = { layout = true },
        set = function(_, v)
          UFCB_MutateGrouped(groupedKind, true, { layout = true }, function(db)
            db.groupBy = v
          end)
        end,
      }),
      roleSortOrder = BuildGroupedSelect("roleSortOrder", "Role order", 2, roleSortOrderValues, {
        flags = { layout = true },
        hidden = function()
          return GetDB().groupBy ~= "ROLE"
        end,
      }),
      sortDir = BuildGroupedSelect("sortDir", "Sort direction", 3, sortDirectionValues, {
        flags = { layout = true },
        disabled = function()
          return GetDB().groupBy == "ROLE"
        end,
      }),
    })
  else
    args.frameLayout.args.growthDirection = BuildGroupedSelect("growthDirection", "Growth direction", 4, {
      RIGHT_DOWN = "Right then down",
      LEFT_DOWN = "Left then down",
      RIGHT_UP = "Right then up",
      LEFT_UP = "Left then up",
    })
    args.frameLayout.args.rowSpacing = BuildGroupedRange("rowSpacing", "Row spacing", 5, 0, 20)
    args.frameLayout.args.columnSpacing = BuildGroupedRange("columnSpacing", "Column spacing", 6, 0, 20)

    local displayGroupArgs = {}
    for groupIndex = 1, 8 do
      local index = groupIndex
      displayGroupArgs["group" .. tostring(index)] = {
        type = "toggle",
        name = tostring(index),
        order = index,
        width = "normal",
        get = function()
          local db = GetDB()
          local enabledGroups = db.enabledGroups

          if enabledGroups then
            local shown = enabledGroups[index]
            if shown == nil then
              shown = enabledGroups[tostring(index)]
            end

            if shown ~= nil then
              return shown == true
            end
          end

          return true
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end

          UFCB_MutateGrouped(groupedKind, true, { visibility = true }, function(db)
            db.enabledGroups = db.enabledGroups or {}
            db.enabledGroups[index] = v and true or false
          end)
        end,
      }
    end

    args.groupLayout = UFCB_BuildInlineArgsGroup(" ", 6, {
      sortPerGroup = BuildGroupedToggle("lockMembersToGroup", "Sort per Group", 1, {
        desc = "Keep raid members in their own raid groups instead of filling one flat grid.",
        flags = { layout = true },
        
        defaultTrue = true,
      }),
      groupSortOrientation = BuildGroupedSelect("groupSortOrientation", "Group Orientation", 2, frameOrientationValues, {
        flags = { layout = true },
        disabled = function()
          return GetDB().lockMembersToGroup == false
        end,
      }),
      showGroupNumbers = BuildGroupedToggle("showGroupNumbers", "Show group numbers", 3, {
        desc = "Label each raid group when Sort per Group is enabled.",
        flags = { layout = true },
        
        defaultTrue = true,
        disabled = function()
          return GetDB().lockMembersToGroup == false
        end,
      }),
      displayGroups = {
        type = "group",
        name = "Display groups",
        order = 4,
        inline = true,
        disabled = function()
          return GetDB().lockMembersToGroup == false
        end,
        args = displayGroupArgs,
      },
    })

    args.layout = UFCB_BuildInlineArgsGroup(" ", 7, {
      sortOrder = BuildGroupedSelect("sortOrder", "Sort method", 1, sortOrderValues),
      roleSortOrder = BuildGroupedSelect("roleSortOrder", "Role order", 2, roleSortOrderValues, {
        flags = { layout = true },
        hidden = function()
          return GetDB().sortOrder ~= "ROLE"
        end,
      }),
      sortDirection = BuildGroupedSelect("sortDir", "Sort direction", 3, sortDirectionValues, {
        disabled = function()
          return GetDB().sortOrder == "ROLE"
        end,
      }),
      numGroups = BuildGroupedRange("numGroups", "Groups", 4, 1, ns.UFLayout.GetRaidMaxAllowedGroups(), {
        flags = { layout = true },
        get = function()
          return ns.UFLayout.GetRaidEffectiveNumGroups(GetDB())
        end,
      }),
      unitsPerColumn = BuildGroupedRange("unitsPerColumn", "Units per column", 5, 1, 5, {
        disabled = function()
          return GetDB().lockMembersToGroup ~= false
        end,
      }),
    })
  end

  if opts.keepIndicators ~= true then
    args.indicators = nil
  end

  return args
end


local function UFCB_BuildGroupedIndicatorArgs(groupedKind)
  local general = UFCB_BuildPartyGeneralArgs(groupedKind, { keepIndicators = true })
  local indicators = general.indicators.args

  local aggro = UFCB_BuildInlineArgsGroup("Aggro indicator", 0.5, {
    enabled = indicators.enableThreatIndicator,
    style = indicators.threatIndicatorStyle,
    thickness = indicators.threatIndicatorBorderSize,
  })
  aggro.arg = { puiExplicit = true }
  aggro.args.enabled.name = "Enable"
  aggro.args.style.name = "Style"
  aggro.args.thickness.name = "Border thickness"
  indicators.enableThreatIndicator, indicators.threatIndicatorStyle, indicators.threatIndicatorBorderSize = nil, nil, nil
  indicators.aggro = aggro

  return UFCB_MergeOptionArgs({
    helper = {
      type = "description",
      name = "Configure aggro, role, raid target, ready check, combat, resurrection, and phase indicators.",
      order = 0,
      fontSize = "medium",
    },
  }, indicators)
end


local function UFCB_BuildPartyTextArgs(kind, groupedKind)

  local config = {
    name = {
      sizeName = "Name text size",
      sizeKey = "sizeName",
      fontKey = "nameFont",
      outlineKey = "nameOutline",
      anchorKey = "anchorName",
      offsetXKey = "offsetNameX",
      offsetYKey = "offsetNameY",
      sizeOrder = 2,
      fontOrder = 3,
      outlineOrder = 4,
      anchorOrder = 5,
      offsetXOrder = 6,
      offsetYOrder = 7,
      colors = {
        {
          key = "nameTextColor",
          name = "Name text color",
          order = 1,
          colorKey = "nameText",
        },
      },
    },
    health = {
      modeKey = "healthMode",
      modeName = "Health text mode",
      sizeName = "Health text size",
      sizeKey = "sizeHealth",
      fontKey = "healthFont",
      outlineKey = "healthOutline",
      anchorKey = "anchorHealth",
      offsetXKey = "offsetHealthX",
      offsetYKey = "offsetHealthY",
      sizeOrder = 4,
      fontOrder = 5,
      outlineOrder = 6,
      anchorOrder = 7,
      offsetXOrder = 8,
      offsetYOrder = 9,
      colors = {
        {
          key = "missingHPColor",
          name = "Missing HP color",
          order = 2,
          colorKey = "healthMissing",
        },
        {
          key = "healthTextColor",
          name = "Health text color",
          order = 3,
          colorKey = "healthText",
        },
      },
    },
    power = {
      modeKey = "powerMode",
      modeName = "Power text mode",
      sizeName = "Power text size",
      sizeKey = "sizePower",
      fontKey = "powerFont",
      outlineKey = "powerOutline",
      anchorKey = "anchorPower",
      offsetXKey = "offsetPowerX",
      offsetYKey = "offsetPowerY",
      sizeOrder = 4,
      fontOrder = 5,
      outlineOrder = 6,
      anchorOrder = 7,
      offsetXOrder = 8,
      offsetYOrder = 9,
      colors = {
        {
          key = "powerMissingColor",
          name = "Missing power color",
          order = 2,
          colorKey = "powerMissing",
        },
        {
          key = "powerTextColor",
          name = "Power text color",
          order = 3,
          colorKey = "powerText",
        },
      },
    },
  }

  local cfg = config[kind]
  local useGlobalKey = cfg.fontKey:gsub("Font$", "UseGlobalFont")

  local function GetDB()
    return UFCB_GetGroupedDB(groupedKind)
  end

  local function SetTextValue(key, value)
    UFCB_MutateGrouped(groupedKind, false, { text = true }, function(db)
      db.text[key] = value
    end)
  end

  local function SetColorValue(key, value)
    local flags

    if key == "healthMissing" then
      flags = { healthMissingColor = true }
    elseif key == "powerMissing" then
      flags = { powerMissingColor = true }
    else
      flags = { text = true }
    end

    UFCB_MutateGrouped(groupedKind, false, flags, function(db)
      db.colors[key] = value
    end)
  end

  local function BuildGroupedTextModeArg()
    return {
      type = "select",
      name = cfg.modeName,
      order = 1,
      values = TEXT_MODE_VALUES,
      get = function()
        return UFCB_GetTextModeChoice(GetDB().text[cfg.modeKey])
      end,
      set = function(_, v)
        SetTextValue(cfg.modeKey, v)
      end,
    }
  end

  local function BuildGroupedTextColorArg(colorDef)
    return {
      type = "color",
      name = colorDef.name,
      order = colorDef.order,
      hasAlpha = true,
      get = function()
        local c = GetDB().colors[colorDef.colorKey]
        return c[1], c[2], c[3], c[4]
      end,
      set = function(_, r, g, b, a)
        SetColorValue(colorDef.colorKey, { r, g, b, a or 1 })
      end,
    }
  end

  local function BuildGroupedTextTextureArg(key, name, order, getValue)
    return {
      type = "select",
      dialogControl = "LSM30_Statusbar",
      name = name,
      order = order,
      
      values = function()
        return OptionsUtil.BuildStatusbarValues(false)
      end,
      get = getValue,
      set = function(_, v)
        UFCB_MutateGrouped(groupedKind, false, { textures = true }, function(db)
          db[key] = v
        end)
      end,
    }
  end

  local function BuildGroupedHidePowerArg()
    return {
      type = "toggle",
      name = "Hide power",
      desc = "Hide the power bar and its text.",
      order = 0.5,
      get = function()
        return GetDB().showPower == false
      end,
      set = function(_, v)
        UFCB_MutateGrouped(groupedKind, false, { power = true }, function(db)
          db.showPower = v ~= true
        end)
      end,
    }
  end

  local prefixArgs = {}
  local suffixArgs = {}

  local function ResetGroupedTextSection()
    if UFCB_BlockCombat() then return end

    local defaults = (
      groupedKind == "raid"
        and ns.UFDefaults.GetRaidDefaults()
        or ns.UFDefaults.GetPartyDefaults()
    ).profile

    local defaultText = defaults.text
    local defaultColors = defaults.colors

    local keys = {
      cfg.sizeKey,
      cfg.fontKey,
      cfg.outlineKey,
      cfg.anchorKey,
      cfg.offsetXKey,
      cfg.offsetYKey,
      useGlobalKey,
    }

    if cfg.modeKey then
      keys[#keys + 1] = cfg.modeKey
    end

    local refreshFlags = { text = true }

    UFCB_MutateGrouped(groupedKind, false, refreshFlags, function(db)

      for _, key in ipairs(keys) do
        local value = defaultText[key]

        db.text[key] = CopyValue(value)
      end

      for _, colorDef in ipairs(cfg.colors) do
        local key = colorDef.colorKey
        if key == "nameText" or key == "healthText" or key == "powerText" then
          local value = defaultColors[key]
          db.colors[key] = CopyValue(value)
        end
      end

      if kind == "name" then
        db.colors.useClassForNames = defaultColors.useClassForNames
        db.text.nameFormat = defaultText.nameFormat
      end
    end)

    ns.OptionsLifecycle.RefreshModel({ "unitframes" })
  end

  prefixArgs.resetSection = {
    type = "execute",
    name = "Reset " .. kind .. " to defaults",
    confirm = true,
    confirmText = "Restore this frame's " .. kind .. " settings to defaults?",
    desc = "Restore only this " .. kind .. " section.",
    order = 0.1,
    width = "full",
    func = ResetGroupedTextSection,
  }

  if cfg.modeKey then
    prefixArgs.mode = BuildGroupedTextModeArg()
  elseif kind == "name" and ns.Client.IsForever then
    prefixArgs.nameFormat = UFCB_BuildNameFormatOption(
      function()
        return GetDB().text.nameFormat or "full"
      end,
      function(_, value) SetTextValue("nameFormat", value) end
    )
  end

  for _, colorDef in ipairs(cfg.colors) do
    prefixArgs[colorDef.key] = BuildGroupedTextColorArg(colorDef)
  end

  if kind == "health" then
    suffixArgs.healthTexture = BuildGroupedTextTextureArg("healthTexture", "Health bar texture", 20, function()
      return GetDB().healthTexture
    end)

    suffixArgs.absorbTexture = BuildGroupedTextTextureArg("absorbTexture", "Absorb texture", 21, function()
      local db = GetDB()
      return db.absorbTexture or db.healthTexture
    end)
  elseif kind == "power" then
    suffixArgs.powerTexture = BuildGroupedTextTextureArg("powerTexture", "Power bar texture", 20, function()
      return GetDB().powerTexture
    end)
  end

  local flatArgs = UFCB_BuildSharedTextLeafArgs({
    prefixArgs = prefixArgs,
    suffixArgs = suffixArgs,
    sizeName = cfg.sizeName,
    sizeOrder = cfg.sizeOrder,
    fontOrder = cfg.fontOrder,
    outlineOrder = cfg.outlineOrder,
    anchorOrder = cfg.anchorOrder,
    offsetXOrder = cfg.offsetXOrder,
    offsetYOrder = cfg.offsetYOrder,
    anchorValues = PARTY_ANCHOR_VALUES,
    getSize = function()
      local t = GetDB().text
      return t[cfg.sizeKey]
    end,
    setSize = function(_, v)
      SetTextValue(cfg.sizeKey, v)
    end,
    getUseGlobalFont = function()
      local t = GetDB().text
      local cur = t[cfg.fontKey] or t.font
      local flag = t[useGlobalKey]
      return UFCB_IsUsingGlobalFont(cur, flag)
    end,
    setUseGlobalFont = function(_, v)
      SetTextValue(useGlobalKey, v and true or false)
    end,
    getFont = function()
      local t = GetDB().text
      local cur = t[cfg.fontKey] or t.font
      local flag = t[useGlobalKey]
      return OptionsUtil.ResolveFontKey(cur, flag)
    end,
    setFont = function(_, v)
      SetTextValue(cfg.fontKey, v)
      SetTextValue(useGlobalKey, false)
    end,
    getOutline = function()
      local t = GetDB().text
      return UFCB_GetGlobalOutlineValue(t[cfg.outlineKey] or t.outline)
    end,
    setOutline = function(_, v)
      SetTextValue(cfg.outlineKey, UFCB_SetStoredOutline(v))
    end,
    getAnchor = function()
      local t = GetDB().text
      return t[cfg.anchorKey]
    end,
    setAnchor = function(_, v)
      SetTextValue(cfg.anchorKey, v)
    end,
    getOffsetX = function()
      local t = GetDB().text
      return t[cfg.offsetXKey]
    end,
    setOffsetX = function(_, v)
      SetTextValue(cfg.offsetXKey, v)
    end,
    getOffsetY = function()
      local t = GetDB().text
      return t[cfg.offsetYKey]
    end,
    setOffsetY = function(_, v)
      SetTextValue(cfg.offsetYKey, v)
    end,
  })

  if kind == "name" then
    flatArgs.classColoredNames = {
      type = "toggle", name = "Use class color", order = 65,
      get = function()
        return GetDB().colors.useClassForNames == true
      end,
      set = function(_, value) SetColorValue("useClassForNames", value == true) end,
    }
  elseif kind == "power" then
    flatArgs.hidePower = BuildGroupedHidePowerArg()
  end
  return flatArgs
end

local function UFCB_BuildPartyDispelArgs(groupedKind)

  local function GetDB()
    return UFCB_GetGroupedDB(groupedKind)
  end

  local args = {
    healthColor = {
      type = "toggle",
      name = "Health bar color",
      order = 1,
      get = function()
        local db = GetDB()
        local mode = db.debuffHighlighting
        return mode == "FILL" or mode == "BOTH"
      end,
      set = function(_, v)
        UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightState = true }, function(db)
          local mode = db.debuffHighlighting
          if v == true then
            if mode == "NONE" then
              mode = "FILL"
            elseif mode == "GLOW" then
              mode = "BOTH"
            end
          elseif mode == "FILL" then
            mode = "NONE"
          elseif mode == "BOTH" then
            mode = "GLOW"
          end
          db.debuffHighlighting = mode
        end)
      end,
    },
    border = {
      type = "toggle",
      name = "Border",
      order = 2,
      get = function()
        local db = GetDB()
        local mode = db.debuffHighlighting
        return mode == "GLOW" or mode == "BOTH"
      end,
      set = function(_, v)
        UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightState = true }, function(db)
          local mode = db.debuffHighlighting
          if v == true then
            if mode == "NONE" then
              mode = "GLOW"
            elseif mode == "FILL" then
              mode = "BOTH"
            end
          elseif mode == "GLOW" then
            mode = "NONE"
          elseif mode == "BOTH" then
            mode = "FILL"
          end
          db.debuffHighlighting = mode
        end)
      end,
    },
    borderSize = {
      type = "range",
      name = "Border thickness",
      order = 3,
      min = 0,
      max = 12,
      step = 1,
      disabled = function()
        local db = GetDB()
        local mode = db.debuffHighlighting
        return mode ~= "GLOW" and mode ~= "BOTH"
      end,
      get = function()
        return GetDB().debuffHighlight.borderSize
      end,
      set = function(_, v)
        UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightPresentation = true }, function(db)
          db.debuffHighlight.borderSize = v
        end)
      end,
    },
    blizzardIndicatorSettings = UFCB_BuildInlineArgsGroup("Blizzard dispel icon", 4, {
      enabled = {
        type = "toggle",
        name = "Blizzard dispel icon",
        order = 1,
        get = function()
          return GetDB().debuffHighlight.blizzardIndicator == true
        end,
        set = function(_, v)
          UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightState = true }, function(db)
            db.debuffHighlight.blizzardIndicator = v == true
          end)
        end,
      },
      size = {
        type = "range",
        name = "Size",
        order = 2,
        min = 8,
        max = 48,
        step = 1,
        disabled = function()
          return GetDB().debuffHighlight.blizzardIndicator ~= true
        end,
        get = function()
          return GetDB().debuffHighlight.blizzardIndicatorSize
        end,
        set = function(_, v)
          UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightPresentation = true }, function(db)
            db.debuffHighlight.blizzardIndicatorSize = v
          end)
        end,
      },
      position = {
        type = "select",
        name = "Anchor",
        order = 3,
        values = TEXT_ANCHOR_VALUES,
        disabled = function()
          return GetDB().debuffHighlight.blizzardIndicator ~= true
        end,
        get = function()
          return GetDB().debuffHighlight.blizzardIndicatorPosition
        end,
        set = function(_, v)
          UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightPresentation = true }, function(db)
            db.debuffHighlight.blizzardIndicatorPosition = v
          end)
        end,
      },
      xOffset = {
        type = "range",
        name = "X offset",
        order = 4,
        min = -50,
        max = 50,
        step = 1,
        disabled = function()
          return GetDB().debuffHighlight.blizzardIndicator ~= true
        end,
        get = function()
          return GetDB().debuffHighlight.blizzardIndicatorXOffset
        end,
        set = function(_, v)
          UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightPresentation = true }, function(db)
            db.debuffHighlight.blizzardIndicatorXOffset = v
          end)
        end,
      },
      yOffset = {
        type = "range",
        name = "Y offset",
        order = 5,
        min = -50,
        max = 50,
        step = 1,
        disabled = function()
          return GetDB().debuffHighlight.blizzardIndicator ~= true
        end,
        get = function()
          return GetDB().debuffHighlight.blizzardIndicatorYOffset
        end,
        set = function(_, v)
          UFCB_MutateGrouped(groupedKind, false, { auras = true, highlightPresentation = true }, function(db)
            db.debuffHighlight.blizzardIndicatorYOffset = v
          end)
        end,
      },
    }),
  }
  local highlighting = UFCB_BuildInlineArgsGroup("Dispel highlighting", 1, {
    healthColor = args.healthColor, border = args.border, borderSize = args.borderSize,
  })
  highlighting.arg = { puiExplicit = true }
  highlighting.args.healthColor.name = "Color health bar"
  highlighting.args.border.name = "Show border"
  return { highlighting = highlighting, blizzardIndicatorSettings = args.blizzardIndicatorSettings }
end

local function UFCB_BuildPartyAuraArgs(groupedKind)

  local function GetDB()
    return UFCB_GetGroupedDB(groupedKind)
  end


  local function Refresh(flags)
    UFCB_RequestGroupedRefresh(groupedKind, false, MergeGroupedRefreshFlags({ auras = true }, flags))
  end

  local function GetAuras()
    local auras = GetDB().auras
    auras.kind = groupedKind
    return auras
  end

  local function GetDefaultAuras()
    local defaults = groupedKind == "raid"
      and ns.UFDefaults.GetRaidDefaults()
      or ns.UFDefaults.GetPartyDefaults()
    local auras = defaults.profile.auras
    auras.kind = groupedKind
    return auras
  end

  local function BuildGroupedAuraToggle(key, name, order, desc)
    return {
      type = "toggle",
      name = name,
      desc = desc,
      order = order,
      get = function()
        return GetAuras()[key] == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        GetAuras()[key] = v and true or false
        Refresh()
      end,
    }
  end

  local shared = UFCB_BuildSharedAuraTabs({
    getAuras = GetAuras,
    refresh = Refresh,
    defaults = GetDefaultAuras(),
    unitKey = groupedKind,
    generalPrefixArgs = {
      enabled = BuildGroupedAuraToggle(
        "enabled",
        "Enable auras",
        1,
        "Master toggle for all Aura Groups and Aura Slots on these unit frames."
      ),
    },
    generalSuffixArgs = {
      disableSwipe = BuildGroupedAuraToggle("disableSwipe", "Disable swipe", 6.1),
      disableCountdownText = BuildGroupedAuraToggle("disableCountdownText", "Disable countdown text", 6.2),
    },
  })





  shared.general.args.testModePreview = {
    type = "group",
    name = "Frame test mode",
    order = 10.5,
    inline = true,
    args = {
      testMode = {
        type = "toggle",
        name = "Show test frames",
        order = 0.5,
        get = function()
          return ns.TestMode:IsActive() and ns.TestMode:GetValue("uf." .. groupedKind) == true
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end

          ns.TestMode:SetParticipantEnabled("unitframes", true)
          ns.TestMode:SetValue("uf." .. groupedKind, v == true, "unit-frame-options")
          if v == true and not ns.TestMode:IsActive() then
            Addon:SetEditMode(true)
          end
        end,
      },
      info = {
        type = "description",
        name = "Shows the configured party or raid layout with synthetic activity. Use the Test Mode toolbar to change frame count, activity, cast bars, and Movers.",
        order = 1,
        fontSize = "medium",
      },
    },
  }



  return shared
end

local EMPOWER_FIFTH_STAGE_COLOR = { 0.36, 0.90, 0.80, 0.5 }

local function UFCB_GetEmpowerStageColor(cfg, stage)
  local colors = cfg.empowerSegmentColors
  return colors and colors[stage]
    or CastBar.db.profile.player.empowerSegmentColors[stage]
    or EMPOWER_FIFTH_STAGE_COLOR
end

local function UFCB_BuildEmpowerStageColorArgs(cfg, refresh)
  local args = {}

  for i = 1, 5 do
    args["stage" .. tostring(i)] = {
      type = "color",
      name = "Stage " .. tostring(i),
      order = i,
      hasAlpha = true,
      get = function()
        return UnpackColor(UFCB_GetEmpowerStageColor(cfg, i))
      end,
      set = function(_, r, g, b, a)
        if UFCB_BlockCombat() then return end
        local colors = cfg.empowerSegmentColors or {}
        for stage = 1, 5 do
          colors[stage] = colors[stage] or CopyValue(UFCB_GetEmpowerStageColor(cfg, stage))
        end
        colors[i] = { r, g, b, a or 1 }
        cfg.empowerSegmentColors = colors
        refresh()
      end,
    }
  end

  return {
    type = "group",
    name = "Empower stage colors",
    inline = true,
    order = 11,
    args = args,
  }
end

local function UFCB_BuildCastbarArgs(unitKey)
  local cfg = GetCBUnitCfg(unitKey)
  local text = cfg.text
  local time = cfg.timeText
  local targetText = cfg.targetText
  local castbarUnit = UFCB_GetCastbarRefreshUnit(unitKey)

  local function refresh()
    CB_RefreshUnit(castbarUnit)
  end

  local outlineValues = UFCB_GetOutlineValues()

  local anchorValues = {
    LEFT = "LEFT",
    RIGHT = "RIGHT",
    CENTER = "CENTER",
    TOP = "TOP",
    BOTTOM = "BOTTOM",
  }

  local function BuildCastbarToggle(store, key, name, order, opts)
    opts = opts or {}

    return {
      type = "toggle",
      name = name,
      order = order,
      
      disabled = opts.disabled,
      get = opts.get or function()
        if opts.defaultTrue then
          return store[key] ~= false
        end

        return store[key] == true
      end,
      set = opts.set or function(_, v)
        if UFCB_BlockCombat() then return end
        store[key] = v and true or false
        refresh()
      end,
    }
  end

  local function BuildCastbarRange(store, key, name, order, minValue, maxValue, opts)
    opts = opts or {}

    return {
      type = "range",
      name = name,
      order = order,
      min = minValue,
      max = maxValue,
      step = opts.step or 1,
      
      disabled = opts.disabled,
      get = opts.get or function()
        return store[key]
      end,
      set = opts.set or function(_, v)
        if UFCB_BlockCombat() then return end
        store[key] = v
        refresh()
      end,
    }
  end

  local function BuildCastbarSelect(store, key, name, order, values, opts)
    opts = opts or {}

    return {
      type = "select",
      dialogControl = opts.dialogControl,
      name = name,
      order = order,
      
      values = values,
      disabled = opts.disabled,
      get = opts.get or function()
        return store[key]
      end,
      set = opts.set or function(_, v)
        if UFCB_BlockCombat() then return end
        store[key] = v
        refresh()
      end,
    }
  end

  local function BuildCastbarInput(store, key, name, order, opts)
    opts = opts or {}

    return {
      type = "input",
      name = name,
      order = order,
      
      disabled = opts.disabled,
      get = opts.get or function()
        return store[key]
      end,
      set = opts.set or function(_, v)
        if UFCB_BlockCombat() then return end
        if v == "" then
          v = opts.default
        end
        store[key] = v
        refresh()
      end,
    }
  end

  local function BuildCastbarColor(store, key, name, order, opts)
    opts = opts or {}

    return {
      type = "color",
      name = name,
      order = order,
      desc = opts.desc,
      disabled = opts.disabled,
      hasAlpha = opts.hasAlpha,
      get = function()
        local c = store[key]
        if key == "customColor" and not c then
          c = store.color
        end

        if opts.hasAlpha then
          return c[1], c[2], c[3], c[4]
        end

        return c[1], c[2], c[3]
      end,
      set = function(_, r, g, b, a)
        if UFCB_BlockCombat() then return end
        if opts.hasAlpha then
          store[key] = { r, g, b, a or opts.alphaDefault }
        else
          store[key] = { r, g, b }
        end
        refresh()
      end,
    }
  end

  local args = {
    enabled = BuildCastbarToggle(cfg, "enabled", "Enable cast bar", 1, {
      defaultTrue = true,
      set = function(_, v)
        if UFCB_BlockCombat() then return end
        cfg.enabled = v and true or false
        if castbarUnit == "player" then
          CastBar:RefreshPlayerSpellcastEvents()
        end
        refresh()
      end,
    }),
    width = BuildCastbarRange(cfg, "width", "Width (bar + icon)", 2, 120, 400, {
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        cfg.width = value
        refresh()
        FrameUtil.RefreshSmartSnapState("CastBar_" .. tostring(castbarUnit))
      end,
    }),
    height = BuildCastbarRange(cfg, "height", "Height", 3, 8, 40, {
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        cfg.height = value
        refresh()
        FrameUtil.RefreshSmartSnapState("CastBar_" .. tostring(castbarUnit))
      end,
    }),
    borderSize = BuildCastbarRange(cfg, "borderSize", "Border size", 4, 0, 8),
    texture = BuildCastbarSelect(cfg, "texture", "Cast bar texture", 5, function()
      return OptionsUtil.BuildStatusbarValues(false)
    end, { dialogControl = "LSM30_Statusbar" }),
    uninterruptShieldMode = BuildCastbarSelect(cfg, "uninterruptShieldMode", "Uninterruptible shield", 6, {
      NONE = "None",
      LEFT = "Left",
      RIGHT = "Right",
      BOTH = "Both",
    }),
    uninterruptTextureMode = BuildCastbarSelect(cfg, "uninterruptTextureMode", "Uninterruptible style", 7, {
      GRAY = "Gray (default)",
      DIM = "Dim (darker)",
    }),
    useCustomColor = BuildCastbarToggle(cfg, "useCustomColor", "Use custom color", 8),
    barColor = BuildCastbarColor(cfg, "customColor", "Bar color", 9),
    backgroundColor = BuildCastbarColor(cfg, "bgColor", "Background color", 10, { hasAlpha = true, alphaDefault = 0.40 }),
    empowerStageColors = PLAYER_CLASS == "EVOKER" and UFCB_BuildEmpowerStageColorArgs(cfg, refresh) or nil,
    fonts = {
      type = "group",
      name = "Fonts",
      inline = true,
      order = 20,
      args = {
        useGlobalFont = {
          type = "toggle",
          name = "Use global font",
          order = 1,
          get = function()
            return UFCB_IsUsingGlobalFont(text.fontKey, text.useGlobalFont)
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            text.useGlobalFont = v and true or false
            refresh()
          end,
        },
        font = BuildCastbarSelect(text, "fontKey", "Font type", 2, OptionsUtil.BuildFontValues, {
          dialogControl = "LSM30_Font",
          disabled = function()
            return InCombatLockdown() or UFCB_IsUsingGlobalFont(text.fontKey, text.useGlobalFont)
          end,
          get = function()
            return OptionsUtil.ResolveFontKey(text.fontKey, text.useGlobalFont)
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            text.fontKey = v
            text.useGlobalFont = false
            refresh()
          end,
        }),
        outline = BuildCastbarSelect(text, "flags", "Font outline", 2, outlineValues, {
          get = function()
            return UFCB_GetGlobalOutlineValue(text.flags)
          end,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            text.flags = UFCB_SetStoredOutline(v)
            refresh()
          end,
        }),
        fontColor = BuildCastbarColor(text, "color", "Font color", 3),
        nameFontSize = BuildCastbarRange(text, "size", "Name Font Size", 4, 6, 30),
        nameYOffset = BuildCastbarRange(text, "offY", "Name Y offset", 5, -40, 40),
        nameXOffset = BuildCastbarRange(text, "offX", "Name X offset", 6, -80, 80),
        nameMaxWidth = BuildCastbarRange(cfg, "nameMaxWidth", "Max spell name width", 6.5, 40, 400),
        timeFontSize = BuildCastbarRange(time, "size", "Time font size", 7, 6, 30),
        timeYOffset = BuildCastbarRange(time, "offY", "Time Y offset", 8, -40, 40),
        timeXOffset = BuildCastbarRange(time, "offX", "Time X offset", 9, -80, 80),
        nameAnchor = BuildCastbarSelect(text, "anchor", "Spell Name Anchor", 10, anchorValues),
        timeAnchor = BuildCastbarSelect(time, "anchor", "Cast Time anchor", 11, anchorValues),
      },
    },
    targetLabel = {
      type = "group",
      name = "Cast target",
      inline = true,
      order = 20.5,
      args = {
        anchor = BuildCastbarSelect(targetText, "anchor", "Position", 1, {
          LEFT = "Left of bar",
          RIGHT = "Right of bar",
          TOP = "Above bar",
          BOTTOM = "Below bar",
        }, {
          disabled = function()
            return InCombatLockdown() or cfg.displayTarget ~= true
          end,
        }),
        offX = BuildCastbarRange(targetText, "offX", "X offset", 2, -200, 200, {
          disabled = function()
            return InCombatLockdown() or cfg.displayTarget ~= true
          end,
        }),
        offY = BuildCastbarRange(targetText, "offY", "Y offset", 3, -200, 200, {
          disabled = function()
            return InCombatLockdown() or cfg.displayTarget ~= true
          end,
        }),
        maxWidth = BuildCastbarRange(targetText, "maxWidth", "Max target width", 4, 40, 400, {
          disabled = function()
            return InCombatLockdown() or cfg.displayTarget ~= true
          end,
        }),
      },
    },
    toggles = {
      type = "group",
      name = "Toggles",
      inline = true,
      order = 21,
      args = {
        showIcon = BuildCastbarToggle(cfg, "showIcon", "Show Spell Icon", 1, {  defaultTrue = true }),
        showPingOverlay = BuildCastbarToggle(cfg, "showPingOverlay", "Show Latency (Ping) overlay", 2, {  defaultTrue = true }),
        showName = BuildCastbarToggle(text, "showName", "Enable Spell Name", 3, {
          defaultTrue = true,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            text.showName = v and true or false
            cfg.__puiShowSpellName = v and true or false
            refresh()
          end,
        }),
        showCast = BuildCastbarToggle(time, "showCast", "Enable Cast Time", 4, {
          
          defaultTrue = true,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            time.showCast = v and true or false
            cfg.showTimeText = v and true or false
            cfg.__puiShowCastTime = v and true or false
            refresh()
          end,
        }),
        showRemainingTime = BuildCastbarToggle(cfg, "showRemainingTime", "Show remaining time", 5, {
          defaultTrue = true,
          disabled = function()
            return InCombatLockdown() or time.showCast == false
          end,
        }),
        showTotal = BuildCastbarToggle(cfg, "showTotal", "Show total duration", 6, {
          defaultTrue = true,
          disabled = function()
            return InCombatLockdown() or time.showCast == false
          end,
        }),
        displayTarget = BuildCastbarToggle(cfg, "displayTarget", "Show cast target", 7),
      },
    },
  }

  if unitKey == "player" then
    if PLAYER_CLASS == "EVOKER" then
      args.toggles.args.showEmpowerPips = BuildCastbarToggle(cfg, "showEmpowerPips", "Show empower pips", 8, {  defaultTrue = true })

      args.toggles.args.showEmpowerHold = BuildCastbarToggle(cfg, "showEmpowerHold", "Show empower hold area", 9, {  defaultTrue = true })

      args.toggles.args.empowerHoldColor = BuildCastbarColor(cfg, "empowerHoldColor", "Empower hold color", 10, {
        hasAlpha = true,
        alphaDefault = 1,
        disabled = function()
          return InCombatLockdown() or cfg.showEmpowerHold == false
        end,
      })
    end

    args.toggles.args.showChannelTicks = BuildCastbarToggle(cfg, "showChannelTicks", "Show channel tick markers", 11, {  defaultTrue = true })

    args.toggles.args.channelTickThickness = BuildCastbarRange(cfg, "channelTickThickness", "Channel tick thickness", 12, 1, 10, {
      disabled = function()
        return InCombatLockdown() or cfg.showChannelTicks == false
      end,
    })

    args.toggles.args.showDisintegrateClipWarning = BuildCastbarToggle(cfg, "showDisintegrateClipWarning", "Enable Disintegrate clip warning", 13)

    args.toggles.args.disintegrateClipWarningText = BuildCastbarInput(cfg, "disintegrateClipWarningText", "Disintegrate clip warning text", 14, {
      
      default = "DON'T CLIP",
      disabled = function()
        return InCombatLockdown() or cfg.showDisintegrateClipWarning ~= true
      end,
    })

    args.instantCast = {
      type = "group",
      name = "Instant cast bar",
      inline = true,
      order = 22,
      args = {
        showInstantCasts = BuildCastbarToggle(cfg, "showInstantCasts", "Enable instant cast bar", 1, {
          defaultTrue = true,
          set = function(_, v)
            if UFCB_BlockCombat() then return end
            cfg.showInstantCasts = v and true or false
            CastBar:RefreshPlayerSpellcastEvents()
            refresh()
          end,
        }),

        instantCastHelp = {
          type = "description",
          name = "Shows a short GCD bar when your player unit successfully fires an instant spell.",
          order = 2,
        },

        instantCastFillMode = BuildCastbarSelect(cfg, "instantCastFillMode", "Instant cast bar mode", 3, {
          DRAIN = "Drain",
          FILL = "Fill",
        }, {
          
          disabled = function()
            return InCombatLockdown() or cfg.showInstantCasts == false
          end,
        }),

        instantCastAlpha = BuildCastbarRange(cfg, "instantCastAlpha", "Instant cast bar alpha", 4, 0.10, 1, {
          
          step = 0.05,
          disabled = function()
            return InCombatLockdown() or cfg.showInstantCasts == false
          end,
        }),

        instantCastTexture = BuildCastbarSelect(cfg, "instantCastTexture", "Instant cast texture", 5, function()
          return OptionsUtil.BuildStatusbarValues(false)
        end, {
          dialogControl = "LSM30_Statusbar",
          
          get = function()
            return cfg.instantCastTexture
          end,
          disabled = function()
            return InCombatLockdown() or cfg.showInstantCasts == false
          end,
        }),

        instantCastUseOverlay = BuildCastbarToggle(cfg, "instantCastUseOverlay", "Use instant cast overlay", 6, {
          
          defaultTrue = true,
          disabled = function()
            return InCombatLockdown() or cfg.showInstantCasts == false
          end,
        }),

        instantCastOverlayTexture = BuildCastbarSelect(cfg, "instantCastOverlayTexture", "Instant cast overlay texture", 7, function()
          return OptionsUtil.BuildStatusbarValues(false)
        end, {
          dialogControl = "LSM30_Statusbar",
          
          disabled = function()
            return InCombatLockdown() or cfg.showInstantCasts == false or cfg.instantCastUseOverlay == false
          end,
        }),

        instantCastOverlayAlpha = BuildCastbarRange(cfg, "instantCastOverlayAlpha", "Instant cast overlay alpha", 8, 0, 1, {
          
          step = 0.05,
          disabled = function()
            return InCombatLockdown() or cfg.showInstantCasts == false or cfg.instantCastUseOverlay == false
          end,
        }),
      },
    }

    args.testMode = {
      type = "toggle",
      name = "Test bar (cast + channel)",
      order = 30,
      
      get = function()
        return ns.TestMode:IsActive() and ns.TestMode:GetValue("uf.castbars") == true
      end,
      set = function(_, v)
        if UFCB_BlockCombat() then return end

        ns.TestMode:SetParticipantEnabled("unitframes", true)
        ns.TestMode:SetValue("uf.castbars", v == true, "unit-frame-options")
        if v == true and not ns.TestMode:IsActive() then
          Addon:SetEditMode(true)
        end
      end,
    }
  end

  local fonts = args.fonts.args
  local toggles = args.toggles.args

  args.spellName = UFCB_BuildInlineArgsGroup("Spell name", 5, {
    showName = toggles.showName,
    useGlobalFont = fonts.useGlobalFont,
    font = fonts.font,
    outline = fonts.outline,
    fontColor = fonts.fontColor,
    fontSize = fonts.nameFontSize,
    anchor = fonts.nameAnchor,
    offsetX = fonts.nameXOffset,
    offsetY = fonts.nameYOffset,
    maxWidth = fonts.nameMaxWidth,
  })

  args.spellName.args.useGlobalFont.name = "Use shared font"
  args.spellName.args.showName.name = "Show spell name"
  args.spellName.args.showName.order = 0
  args.spellName.args.outline.order = 3
  args.spellName.args.fontColor.order = 4
  args.spellName.args.fontSize.order = 5
  args.spellName.args.anchor.order = 6
  args.spellName.args.offsetX.order = 7
  args.spellName.args.offsetY.order = 8
  args.spellName.args.maxWidth.order = 9

  args.castTime = UFCB_BuildInlineArgsGroup("Cast time", 6, {
    showCast = toggles.showCast,
    showRemainingTime = toggles.showRemainingTime,
    showTotal = toggles.showTotal,
    useGlobalFont = BuildCastbarToggle(time, "useGlobalFont", "Use shared font", 2, {
      get = function()
        return UFCB_IsUsingGlobalFont(time.fontKey, time.useGlobalFont)
      end,
    }),
    font = BuildCastbarSelect(time, "fontKey", "Font", 3, OptionsUtil.BuildFontValues, {
      dialogControl = "LSM30_Font",
      disabled = function()
        return InCombatLockdown() or UFCB_IsUsingGlobalFont(time.fontKey, time.useGlobalFont)
      end,
      get = function()
        return OptionsUtil.ResolveFontKey(time.fontKey, time.useGlobalFont)
      end,
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        time.fontKey = value
        time.useGlobalFont = false
        refresh()
      end,
    }),
    outline = BuildCastbarSelect(time, "flags", "Outline", 4, outlineValues, {
      get = function()
        return UFCB_GetGlobalOutlineValue(time.flags)
      end,
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        time.flags = UFCB_SetStoredOutline(value)
        refresh()
      end,
    }),
    color = BuildCastbarColor(time, "color", "Text color", 5),
    fontSize = fonts.timeFontSize,
    anchor = fonts.timeAnchor,
    offsetX = fonts.timeXOffset,
    offsetY = fonts.timeYOffset,
  })

  args.castTime.args.showCast.name = "Show cast time"
  args.castTime.args.showCast.order = 0
  args.castTime.args.showRemainingTime.order = 1
  args.castTime.args.showTotal.order = 2
  args.castTime.args.useGlobalFont.order = 3
  args.castTime.args.font.order = 4
  args.castTime.args.outline.order = 5
  args.castTime.args.color.order = 6
  args.castTime.args.fontSize.order = 7
  args.castTime.args.anchor.order = 8
  args.castTime.args.offsetX.order = 9
  args.castTime.args.offsetY.order = 10
  args.castTime.args.showRemainingTime.desc = "Enable Show cast time to display remaining time."
  args.castTime.args.showTotal.desc = "Enable Show cast time to display total duration."

  args.castTime.args.font.desc = function()
    if UFCB_IsUsingGlobalFont(time.fontKey, time.useGlobalFont) then
      return "Using the global font. Turn off Use global font to select a font here."
    end
    return "Font used for the cast time."
  end

  args.castTarget = UFCB_BuildInlineArgsGroup("Cast target", 7, {
    displayTarget = toggles.displayTarget,
    anchor = args.targetLabel.args.anchor,
    offX = args.targetLabel.args.offX,
    offY = args.targetLabel.args.offY,
    maxWidth = args.targetLabel.args.maxWidth,
    help = {
      type = "description",
      name = "The cast target uses the spell name's font. Choose its position around the bar below.",
      order = 0.5,
      fontSize = "medium",
    },
  })

  args.castTarget.args.displayTarget.order = 0
  for key, option in pairs(args.castTarget.args) do
    if key ~= "displayTarget" and key ~= "help" then
      option.desc = "Enable Show cast target to change its position and width."
    end
  end

  args.appearance = UFCB_BuildInlineArgsGroup("Appearance", 4, {
    enabled = args.enabled,
    width = args.width,
    height = args.height,
    borderSize = args.borderSize,
    texture = args.texture,
    uninterruptShieldMode = args.uninterruptShieldMode,
    uninterruptTextureMode = args.uninterruptTextureMode,
    useCustomColor = args.useCustomColor,
    barColor = args.barColor,
    backgroundColor = args.backgroundColor,
    empowerStageColors = args.empowerStageColors,
    showIcon = toggles.showIcon,
    showPingOverlay = toggles.showPingOverlay,
    showEmpowerPips = toggles.showEmpowerPips,
    showEmpowerHold = toggles.showEmpowerHold,
    empowerHoldColor = toggles.empowerHoldColor,
    showChannelTicks = toggles.showChannelTicks,
    channelTickThickness = toggles.channelTickThickness,
    showDisintegrateClipWarning = toggles.showDisintegrateClipWarning,
    disintegrateClipWarningText = toggles.disintegrateClipWarningText,
    testMode = args.testMode,
  })

  local appearanceOrder = {
    "enabled", "width", "height", "borderSize", "texture",
    "showIcon", "showPingOverlay", "uninterruptShieldMode", "uninterruptTextureMode",
    "useCustomColor", "barColor", "backgroundColor", "empowerStageColors",
    "showEmpowerPips", "showEmpowerHold", "empowerHoldColor",
    "showChannelTicks", "channelTickThickness", "showDisintegrateClipWarning",
    "disintegrateClipWarningText", "testMode",
  }

  for order, key in ipairs(appearanceOrder) do
    local option = args.appearance.args[key]
    if option then
      option.order = order
    end
  end

  args.appearance.args.barColor.disabled = function()
    return InCombatLockdown() or cfg.useCustomColor ~= true
  end
  args.appearance.args.barColor.desc = "Enable Use custom color to choose a bar color."

  if unitKey == "player" then
    if PLAYER_CLASS == "EVOKER" then
      args.appearance.args.empowerHoldColor.desc = "Enable Show empower hold area to choose its color."
    end
    args.appearance.args.channelTickThickness.desc = "Enable Show channel tick markers to change their thickness."
    args.appearance.args.disintegrateClipWarningText.desc = "Enable Disintegrate clip warning to change its text."
  end

  for _, key in ipairs({
    "fonts",
    "toggles",
    "targetLabel",
    "enabled",
    "width",
    "height",
    "borderSize",
    "texture",
    "uninterruptShieldMode",
    "uninterruptTextureMode",
    "useCustomColor",
    "barColor",
    "backgroundColor",
    "empowerStageColors",
    "testMode",
  }) do
    args[key] = nil
  end

  args.appearance.args.reset = {
    type = "execute",
    name = "Reset cast bar to defaults",
    confirm = true,
    confirmText = "Restore this cast bar to its default settings?",
    desc = "Restore this cast bar's appearance, text, behavior, and position.",
    order = 0.1,
    width = "full",
    func = function()
      if UFCB_BlockCombat() then return end

      local defaults = CastBar.defaults.profile[unitKey]

      for key in pairs(cfg) do
        if key ~= "text" and key ~= "timeText" and key ~= "targetText" then
          cfg[key] = nil
        end
      end

      for key, value in pairs(defaults) do
        if key ~= "text" and key ~= "timeText" and key ~= "targetText" then
          cfg[key] = CopyValue(value)
        end
      end

      for key in pairs(text) do
        text[key] = nil
      end

      for key, value in pairs(defaults.text) do
        text[key] = CopyValue(value)
      end

      for key in pairs(time) do
        time[key] = nil
      end

      for key, value in pairs(defaults.timeText) do
        time[key] = CopyValue(value)
      end

      for key in pairs(targetText) do
        targetText[key] = nil
      end

      for key, value in pairs(defaults.targetText) do
        targetText[key] = CopyValue(value)
      end

      CastBar:NormalizeConfigProfile()

      if castbarUnit == "player" then
        CastBar:RefreshPlayerSpellcastEvents()
      end

      refresh()
      FrameUtil.RefreshSmartSnapState("CastBar_" .. tostring(castbarUnit))

      ns.OptionsLifecycle.RefreshModel({ "unitframes" })
    end,
  }

  local appearance = args.appearance.args
  args.feature = UFCB_BuildInlineArgsGroup("Feature", 0, {
    enabled = appearance.enabled, testMode = appearance.testMode, reset = appearance.reset,
  })
  args.size = UFCB_BuildInlineArgsGroup("Size", 1, { width = appearance.width, height = appearance.height })
  args.bar = UFCB_BuildInlineArgsGroup("Bar", 2, {
    useCustomColor = appearance.useCustomColor,
    texture = appearance.texture, color = appearance.barColor, backgroundColor = appearance.backgroundColor,
  })
  args.bar.args.useCustomColor.order = 1
  args.bar.args.texture.name, args.bar.args.texture.order = "Texture", 2
  args.bar.args.color.name, args.bar.args.color.order = "Color", 3
  args.bar.args.backgroundColor.order = 4
  args.border = UFCB_BuildInlineArgsGroup("Border", 4, {
    thickness = appearance.borderSize,
    color = BuildCastbarColor(cfg, "borderColor", "Color", 2, { hasAlpha = true, alphaDefault = 1 }),
  })
  args.border.args.thickness.name, args.border.args.thickness.order = "Thickness", 1
  args.appearance = UFCB_BuildInlineArgsGroup("Appearance", 3, {
    showIcon = appearance.showIcon, showPingOverlay = appearance.showPingOverlay,
  })
  args.uninterruptible = UFCB_BuildInlineArgsGroup("Uninterruptible casts", 8, {
    shield = appearance.uninterruptShieldMode, texture = appearance.uninterruptTextureMode,
  })
  args.uninterruptible.args.shield.name = "Shield"
  args.uninterruptible.args.texture.name = "Shield style"
  if unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
    local gray = BuildCastbarToggle(cfg, "grayUninterruptible", "Gray bar", 1, { defaultTrue = true })
    gray.desc = "Turn the bar gray while the cast can't be interrupted."
    args.uninterruptible.args.gray = gray

    args.important = UFCB_BuildInlineArgsGroup("Important casts", 9, {
      showGlow = BuildCastbarToggle(cfg, "showImportantGlow", "Show glow", 1, { defaultTrue = true }),
    })
    args.important.args.showGlow.desc = "Add a glow to casts the game marks as important, such as deadly spells you should interrupt."
    ns.Glow.AddOptions(args.important.args, "importantGlow", 2, {
      name = "Glow style",
      colorName = "Glow color",
      defaultStyle = CastBar.defaults.profile[unitKey].importantGlowStyle,
      defaultColor = CastBar.defaults.profile[unitKey].importantGlowColor,
      Get = function(key) return cfg[key] end,
      Set = function(key, value) cfg[key] = value end,
      Refresh = function() refresh() end,
      IsHidden = function() return cfg.showImportantGlow == false end,
    })
  end
  args.empowerStageColors = appearance.empowerStageColors
  if PLAYER_CLASS == "EVOKER" then
    args.empowerStageColors.order = 10
  end
  if unitKey == "player" then
    if PLAYER_CLASS == "EVOKER" then
      args.empower = UFCB_BuildInlineArgsGroup("Empowered casts", 9, {
        showPips = appearance.showEmpowerPips, showHold = appearance.showEmpowerHold,
        holdColor = appearance.empowerHoldColor,
      })
    end
    args.channel = UFCB_BuildInlineArgsGroup("Channels", 11, {
      showTicks = appearance.showChannelTicks, thickness = appearance.channelTickThickness,
      showClipWarning = appearance.showDisintegrateClipWarning, clipWarningText = appearance.disintegrateClipWarningText,
    })
    args.channel.args.showClipWarning.order = 1
    args.channel.args.showTicks.order = 2
    args.channel.args.thickness.order = 3
    args.channel.args.clipWarningText.order = 4
    local instant = args.instantCast.args
    instant.showInstantCasts.desc = instant.instantCastHelp.name
    instant.instantCastHelp = nil
    for index, entry in ipairs({
      { "showInstantCasts", "Enable" },
      { "instantCastFillMode", "GCD direction" },
      { "instantCastTexture", "Texture" },
      { "instantCastAlpha", "Opacity" },
      { "instantCastUseOverlay", "Show overlay" },
      { "instantCastOverlayTexture", "Texture" },
      { "instantCastOverlayAlpha", "Opacity" },
    }) do
      instant[entry[1]].name, instant[entry[1]].order = entry[2], index
    end
    instant.instantCastUseOverlay.desc = "Add a decorative texture over the timed bar."
  end
  args.castTarget.args.displayTarget.desc = args.castTarget.args.help.name
  args.castTarget.args.help = nil
  for _, group in pairs(args) do
    group.arg = { puiExplicit = true }
    for _, option in pairs(group.args) do
      if option.type ~= "description" and option.type ~= "group" then
        option.width, option.relWidth = "relative", group == args.bar and 0.333 or 0.5
      end
    end
  end
  args.bar.args.useCustomColor.relWidth = 1
  if unitKey == "player" then
    for _, key in ipairs({ "instantCastUseOverlay", "instantCastOverlayTexture", "instantCastOverlayAlpha" }) do
      args.instantCast.args[key].relWidth = 0.333
    end
  end
  args.feature.args.reset.order = 900

  local instantArgs
  if unitKey == "player" then
    local instant = args.instantCast.args
    instantArgs = {
      feature = UFCB_BuildInlineArgsGroup("Enable", 10, {
        showInstantCasts = instant.showInstantCasts,
      }),
      overlay = UFCB_BuildInlineArgsGroup("Overlay settings", 20, {
        showOverlay = instant.instantCastUseOverlay,
        texture = instant.instantCastOverlayTexture,
        opacity = instant.instantCastOverlayAlpha,
      }),
      bar = UFCB_BuildInlineArgsGroup("Bar settings", 30, {
        direction = instant.instantCastFillMode,
        texture = instant.instantCastTexture,
        opacity = instant.instantCastAlpha,
      }),
    }
    for _, group in pairs(instantArgs) do group.arg = { puiExplicit = true } end
    args.instantCast = nil
  end

  local empowerArgs
  if PLAYER_CLASS == "EVOKER" then
    empowerArgs = { overlay = args.empower, bar = args.empowerStageColors }
    if empowerArgs.overlay then
      empowerArgs.overlay.name, empowerArgs.overlay.order = "Overlay settings", 10
      empowerArgs.overlay.args.showPips.name, empowerArgs.overlay.args.showPips.order = "Show stage pips", 1
      empowerArgs.overlay.args.showHold.name, empowerArgs.overlay.args.showHold.order = "Show hold area", 2
      empowerArgs.overlay.args.holdColor.name, empowerArgs.overlay.args.holdColor.order = "Hold area color", 3
    end
    empowerArgs.bar.name, empowerArgs.bar.order = "Bar settings", 20
    args.empower = nil
    args.empowerStageColors = nil
  end

  return args, instantArgs, empowerArgs
end

local function UFCB_BuildTreeGroupLeaf(name, order, args, childGroups)
  local function LockControls(controls, inheritedDisabled)
    for _, option in pairs(controls) do
      local disabled = option.disabled
      if disabled == nil then disabled = inheritedDisabled end
      if option.type == "group" then
        LockControls(option.args, disabled)
      elseif option.type ~= "description" and option.type ~= "header" then
        option.disabled = function(info)
          if InCombatLockdown() then return true end
          if type(disabled) == "function" then return disabled(info) end
          return disabled == true
        end
      end
    end
  end
  LockControls(args)
  args.combatNotice = {
    type = "description",
    name = "Unit frame and cast-bar settings cannot be changed in combat.",
    order = -10,
    hidden = function()
      return not InCombatLockdown()
    end,
  }

  local leaf = {
    type = "group",
    name = name,
    order = order,
    args = args,
  }

  if childGroups then
    leaf.childGroups = childGroups
  end

  return leaf
end

local function UFCB_BuildTreeArgsFromSpecs(specs)
  local args = {}

  for _, spec in ipairs(specs) do
    args[spec.key] = UFCB_BuildTreeGroupLeaf(spec.name, spec.order, spec.args, spec.childGroups)
  end

  return args
end

local function UFCB_BuildExtraLeaf(key, name, order, args, childGroups)
  return {
    key = key,
    def = UFCB_BuildTreeGroupLeaf(name, order, args, childGroups),
  }
end

local function UFCB_BuildPortraitArgs(getPortrait, refresh)
  local function IsDisabled()
    return getPortrait().enabled ~= true
  end

  return {
    enabled = {
      type = "toggle",
      name = "Show portrait",
      order = 1,
      get = function()
        return getPortrait().enabled == true
      end,
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        getPortrait().enabled = value == true
        refresh()
      end,
    },
    style = {
      type = "select",
      name = "Portrait style",
      order = 2,
      values = PORTRAIT_STYLE_VALUES,
      disabled = IsDisabled,
      get = function()
        return getPortrait().style
      end,
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        getPortrait().style = value
        refresh()
      end,
    },
    side = {
      type = "select",
      name = "Portrait side",
      order = 3,
      values = PORTRAIT_SIDE_VALUES,
      disabled = IsDisabled,
      get = function()
        return getPortrait().side
      end,
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        getPortrait().side = value
        refresh()
      end,
    },
    zoom = {
      type = "range",
      name = "Portrait zoom",
      order = 4,
      min = 0,
      max = 100,
      step = 1,
      disabled = IsDisabled,
      get = function()
        return getPortrait().zoom * 100
      end,
      set = function(_, value)
        if UFCB_BlockCombat() then return end
        getPortrait().zoom = value / 100
        refresh()
      end,
    },
  }
end

local function UFCB_BuildUnitPortraitArgs(unitKey)
  return UFCB_BuildPortraitArgs(
    function()
      return UF:GetConfigUnit(unitKey).portrait
    end,
    function()
      Addon:ApplyOptionsChange("UnitFrames", { mode = "resize", unit = unitKey })
    end
  )
end

local function UFCB_BuildPartyPortraitArgs()
  return UFCB_BuildPortraitArgs(
    function()
      return UFCB_GetGroupedDB("party").portrait
    end,
    function()
      UFCB_RequestGroupedRefresh("party", false, { resize = true })
    end
  )
end



local function UFCB_BuildFrameLeafSpecs(general, name, health, power, indicators, grouped)
  local layout = {}
  local size = grouped and general.frameLayout.args or general
  local textures = grouped and general.textures.args or general
  local colors = grouped and general.colors.args or health

  layout.size = UFCB_BuildInlineArgsGroup("Size", 10, { width = size.width, height = size.height })
  layout.size.args.width.name = "Width"
  layout.size.args.height.name = "Height"
  layout.power = UFCB_BuildInlineArgsGroup("Power bar", 30, {
    hidePower = power.hidePower, height = size.powerHeight,
    backgroundColor = power.powerMissingColor,
  })
  layout.power.args.height.name = "Height"
  if layout.power.args.backgroundColor then layout.power.args.backgroundColor.name = "Background color" end
  layout.health = UFCB_BuildInlineArgsGroup("Health bar", 20, {
    useClassColor = colors.useClassColor,
    color = grouped and colors.unitFrameColor or health.healthColor,
    backgroundColor = grouped and colors.missingHealthColor or health.missingHPColor,
  })
  if layout.health.args.color then layout.health.args.color.name = "Color" end
  if layout.health.args.backgroundColor then layout.health.args.backgroundColor.name = "Background color" end
  if not next(layout.health.args) then layout.health = nil end
  layout.textures = UFCB_BuildInlineArgsGroup("Textures", 40, {
    useCustomTexture = not grouped and general.useCustomTexture or nil,
    healthTexture = textures.healthTexture,
    powerTexture = textures.powerTexture,
    absorbTexture = textures.absorbTexture,
  })
  if layout.textures.args.useCustomTexture then layout.textures.args.useCustomTexture.order = 5 end
  layout.textures.args.healthTexture.name, layout.textures.args.healthTexture.order = "Health texture", 10
  layout.textures.args.powerTexture.name, layout.textures.args.powerTexture.order = "Power texture", 20
  layout.textures.args.absorbTexture.name, layout.textures.args.absorbTexture.order = "Absorb texture", 30
  if not grouped then
    general.useCustomTexture = nil
    local arrangement = { growthDirection = general.growthDirection, spacing = general.spacing }
    if next(arrangement) then layout.arrangement = UFCB_BuildInlineArgsGroup("Arrangement", 50, arrangement) end
    general.growthDirection, general.spacing = nil, nil
    general.width, general.height, general.powerHeight = nil, nil, nil
    general.healthTexture, general.powerTexture, general.absorbTexture = nil, nil, nil
    general.showRestingIndicator, general.showPvPIndicator, general.showCombatIndicator = nil, nil, nil
  else
    local arrangement = {}
    for key, option in pairs(size) do
      if key ~= "width" and key ~= "height" and key ~= "powerHeight" and key ~= "borderSize" then arrangement[key] = option end
    end
    layout.arrangement = UFCB_BuildInlineArgsGroup("Arrangement", 50, arrangement)
    size.borderSize.name = "Thickness"
    layout.border = UFCB_BuildInlineArgsGroup("Border", 45, { thickness = size.borderSize })
    for index, key in ipairs({ "sorting", "groupLayout", "layout" }) do
      local option = general[key]
      if option then
        option.name = key == "groupLayout" and "Raid groups" or "Sorting"
        option.order = 50 + index
        layout[key] = option
        general[key] = nil
      end
    end
    general.frameLayout, general.textures, general.colors = nil, nil, nil
  end
  health.healthColor, health.useClassColor, health.healthTexture, health.absorbTexture, health.missingHPColor = nil, nil, nil, nil, nil
  power.hidePower, power.powerTexture, power.powerMissingColor = nil, nil, nil

  local visibility = {}
  local range
  if grouped then
    range = UFCB_BuildInlineArgsGroup("Range", 20, {
      opacity = {
        type = "range", name = "Out-of-range opacity", order = 10,
        min = 0, max = 1, step = 0.05, isPercent = true,
        get = function() return UFCB_GetGroupedDB(grouped).range.outOfRangeAlpha end,
        set = function(_, value)
          UFCB_MutateGrouped(grouped, false, { range = true }, function(db)
            db.range.outOfRangeAlpha = value
          end)
        end,
      },
    })
  else
    range = UFCB_BuildGeneralTexturesArgs().range
    range.name = "Shared range opacity"
    range.args.note = { type = "description", name = "This range opacity is shared by individual unit frames.", order = 0 }
  end
  if grouped then
    for _, key in ipairs({ "showSolo", "hideInRaid" }) do
      visibility[key] = general.core.args[key]
      general.core.args[key] = nil
    end
    general.core.name = "Feature"
  end
  local reset = general.core.args.reset
  reset.name, reset.order = "Reset layout and core settings", 900
  if not grouped then
    general.shared = { type = "description", name = "Feature activation and shared settings are configured in General settings.", order = 1 }
  end
  for _, group in pairs(layout) do group.arg = { puiExplicit = true } end
  layout.range = range
  layout.range.order = 70
  if next(visibility) then
    layout.conditions = UFCB_BuildInlineArgsGroup("Visibility", 60, visibility)
  end
  local specs = {
    { key = "layout", name = "Layout and appearance", order = 1, args = UFCB_MergeOptionArgs(general, layout) },
    { key = "text", name = "Text", order = 4, args = {
      name = ns.OptionsSchema.BuildTextGroup("Name", 10, name),
      health = ns.OptionsSchema.BuildTextGroup("Health", 20, health),
      power = ns.OptionsSchema.BuildTextGroup("Power", 30, power),
    } },
    { key = "indicators", name = "Indicators", order = 5, args = indicators },
  }
  return specs
end

local function UFCB_BuildUnitBaseLeafSpecs(unitKey, opts)
  local general = UFCB_BuildUnitGeneralArgs(unitKey, unitKey == "boss" and "Boss 1-5 share the same size, power, text and aura settings. Boss 1 anchors to the Boss Frames mover. Boss 2-5 follow the shared growth direction and spacing." or nil)
  local shared = UFCB_BuildGeneralAppearanceArgs()
  local indicators = {
    sharedMouseover = UFCB_BuildInlineArgsGroup("Shared mouseover highlight", 20, {
      description = { type = "description", name = "These settings apply to all unit frames, including party and raid.", order = 0 },
      enabled = shared.enableUnitMouseoverHighlight,
      style = shared.unitMouseoverHighlightMode,
      opacity = shared.unitMouseoverHighlightStrength,
      thickness = shared.unitMouseoverHighlightBorderSize,
    }),
  }
  indicators.sharedMouseover.arg = { puiExplicit = true }
  indicators.sharedMouseover.args.enabled.name = "Show highlight"
  indicators.sharedMouseover.args.style.name = "Style"
  indicators.sharedMouseover.args.opacity.name = "Opacity"
  indicators.sharedMouseover.args.thickness.name = "Border thickness"
  if unitKey == "player" then
    indicators.status = UFCB_BuildInlineArgsGroup("Status", 10, {
      showRestingIndicator = general.showRestingIndicator,
      showPvPIndicator = general.showPvPIndicator,
      showCombatIndicator = general.showCombatIndicator,
    })
  end
  if unitKey == "target" then
    local function ClassificationOption(key, name, order)
      return {
        type = "toggle", name = name, order = order,
        disabled = key == "classificationInInstances" and function()
          return UF:GetConfigUnit(unitKey).showClassification ~= true
        end or nil,
        get = function() return UF:GetConfigUnit(unitKey)[key] == true end,
        set = function(_, value)
          if UFCB_BlockCombat() then return end
          UF:GetConfigUnit(unitKey)[key] = value
          Addon:ApplyOptionsChange("UnitFrames", { mode = "text", unit = unitKey })
        end,
      }
    end
    indicators.classification = UFCB_BuildInlineArgsGroup("Elite and rare", 10, {
      enabled = ClassificationOption("showClassification", "Elite/Rare indicator", 10),
      inInstances = ClassificationOption("classificationInInstances", "Show in instances", 20),
    })
    indicators.classification.arg = { puiExplicit = true }
    if ns.Client.IsForever and ns.UFTargetComboPoints.supported then
      indicators.comboPoints = UFCB_BuildInlineArgsGroup("Combo points", 20, {
        enabled = {
          type = "toggle",
          name = "Show combo points",
          order = 10,
          get = function() return UF:GetConfigUnit(unitKey).showComboPoints == true end,
          set = function(_, value)
            UF:GetConfigUnit(unitKey).showComboPoints = value
            Addon:ApplyOptionsChange("UnitFrames", { mode = "indicators", unit = unitKey })
          end,
        },
      })
      indicators.comboPoints.arg = { puiExplicit = true }
    end
  end
  local specs = UFCB_BuildFrameLeafSpecs(general,
    UFCB_BuildUnitTextArgs(unitKey, "name"), UFCB_BuildUnitTextArgs(unitKey, "health"),
    UFCB_BuildUnitTextArgs(unitKey, "power"), indicators, false)
  specs[#specs + 1] = { key = "auras", name = "Auras", order = 6, childGroups = "tab", args = UFCB_BuildUnitAurasArgs(unitKey) }
  if unitKey == "player" or unitKey == "target" or unitKey == "focus" or unitKey == "boss" then
    specs[#specs + 1] = { key = "portrait", name = "Portrait", order = 7, args = UFCB_BuildUnitPortraitArgs(unitKey) }
  end
  if opts.includeCastbar ~= false then
    local castbar, instantCast, empower = UFCB_BuildCastbarArgs(opts.castbarUnit or unitKey)
    specs[#specs + 1] = { key = "castbar", name = "Cast bar", order = 8, args = castbar }
    if instantCast then
      specs[#specs + 1] = { key = "instantCast", name = "Instant cast bar", order = 8.1, args = instantCast }
    end
    if empower then
      specs[#specs + 1] = { key = "empower", name = "Empower cast bar", order = 8.2, args = empower }
    end
  end
  return specs
end

local function UFCB_BuildUnitTree(unitKey, opts)
  local tree = UFCB_BuildTreeArgsFromSpecs(UFCB_BuildUnitBaseLeafSpecs(unitKey, opts))

  if opts.extraLeaves then
    for _, leaf in ipairs(opts.extraLeaves) do
      tree[leaf.key] = leaf.def
    end
  end

  return {
    type = "group",
    name = opts.rootName,
    childGroups = "tree",
    args = tree,
  }
end

local function UFCB_BuildPartyPetsArgs()
  local function GetPetDB()
    local db = UFCB_GetGroupedDB("party")
    return db, db.partyPets
  end

  local function Refresh(flags, registerAuraEvents)
    local m = UFCB_GetGroupedModule("party")
    if registerAuraEvents then
      m:RegisterAuraUnitEvents()
    end
    UFCB_RequestGroupedRefresh("party", false, flags)
  end

  return {
    behavior = UFCB_BuildInlineArgsGroup("Behaviour", 1, {
      enabled = {
        type = "toggle",
        name = "Enable party pets",
        desc = "Show or hide the party pet frames.",
        order = 1,
        
        get = function()
          local _, petDB = GetPetDB()
          return petDB.enabled or false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          local _, petDB = GetPetDB()
          petDB.enabled = v and true or false
          Refresh({ visibility = true, resize = true }, false)
        end,
      },
      trackAuras = {
        type = "toggle",
        name = "Track auras on party pets",
        desc = "Disabled by default. When off, party pet auras and party pet aura event listeners stay off.",
        order = 2,
        
        get = function()
          local _, petDB = GetPetDB()
          return petDB.trackAuras or false
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          local _, petDB = GetPetDB()
          petDB.trackAuras = v and true or false
          Refresh({ auras = true }, true)
        end,
      },
    }),
    anchor = UFCB_BuildInlineArgsGroup("Anchoring", 2, {
      anchorPoint = {
        type = "select",
        name = "Anchor point",
        order = 1,
        values = PARTY_ANCHOR_VALUES,
        get = function()
          local _, petDB = GetPetDB()
          return petDB.anchorPoint
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          local _, petDB = GetPetDB()
          petDB.anchorPoint = v
          Refresh({ layout = true }, false)
        end,
      },
      relativePoint = {
        type = "select",
        name = "Attach to point",
        order = 2,
        values = PARTY_ANCHOR_VALUES,
        get = function()
          local _, petDB = GetPetDB()
          return petDB.relativePoint
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          local _, petDB = GetPetDB()
          petDB.relativePoint = v
          Refresh({ layout = true }, false)
        end,
      },
    }),
    size = UFCB_BuildInlineArgsGroup("Size", 3, {
      width = {
        type = "range",
        name = "Width",
        order = 1,
        min = 40,
        max = 240,
        step = 1,
        get = function()
          local _, petDB = GetPetDB()
          return petDB.width
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          local _, petDB = GetPetDB()
          petDB.width = v
          Refresh({ resize = true }, false)
        end,
      },
      height = {
        type = "range",
        name = "Height",
        order = 2,
        min = 8,
        max = 40,
        step = 1,
        get = function()
          local _, petDB = GetPetDB()
          return petDB.height
        end,
        set = function(_, v)
          if UFCB_BlockCombat() then return end
          local _, petDB = GetPetDB()
          petDB.height = v
          Refresh({ resize = true }, false)
        end,
      },
    }),
  }
end




local function UFCB_BuildGroupedRootLeafSpecs(kind)
  local specs = UFCB_BuildFrameLeafSpecs(UFCB_BuildPartyGeneralArgs(kind),
    UFCB_BuildPartyTextArgs("name", kind), UFCB_BuildPartyTextArgs("health", kind),
    UFCB_BuildPartyTextArgs("power", kind), UFCB_BuildGroupedIndicatorArgs(kind), kind)
  specs[#specs + 1] = { key = "auras", name = "Auras", order = 6, childGroups = "tab", args = UFCB_BuildPartyAuraArgs(kind) }
  specs[#specs + 1] = { key = "dispels", name = "Dispels", order = 7, args = UFCB_BuildPartyDispelArgs(kind) }

  if kind == "party" then
    specs[#specs + 1] = {
      key = "portrait",
      name = "Portrait",
      order = 8,
      args = UFCB_BuildPartyPortraitArgs(),
    }
    specs[#specs + 1] = {
      key = "partypets",
      name = "Party Pets",
      order = 9,
      args = UFCB_BuildPartyPetsArgs(),
    }
  end

  return specs
end

local function UFCB_BuildGeneralRootLeafSpecs()
  local appearance = UFCB_BuildGeneralAppearanceArgs()
  local media = UFCB_BuildGeneralTexturesArgs()
  local typography = UFCB_BuildGeneralTextFontsArgs()
  local anchors = UFCB_BuildGeneralAnchorsArgs()
  for index, role in ipairs({ "name", "health", "power" }) do
    local key = role .. "TextSize"
    anchors[role].args.fontSize = typography[key]
    typography[key] = nil
    if role == "name" then
      anchors[role].args.useNSRTNicknames = typography.useNSRTNicknames
      typography.useNSRTNicknames = nil
    end
    anchors[role] = ns.OptionsSchema.BuildTextGroup(role == "name" and "Name" or role == "health" and "Health" or "Power", index * 10, anchors[role].args)
  end
  typography.defaultFont.name = "Font"
  anchors.shared = ns.OptionsSchema.BuildTextGroup("Shared typography", 5, typography)
  local highlights = UFCB_BuildInlineArgsGroup("Frame highlights", 10, {
    enabled = appearance.enableUnitMouseoverHighlight,
    style = appearance.unitMouseoverHighlightMode,
    opacity = appearance.unitMouseoverHighlightStrength,
    mouseoverThickness = appearance.unitMouseoverHighlightBorderSize,
    targetThickness = appearance.unitTargetHighlightBorderSize,
  })
  highlights.arg = { puiExplicit = true }
  highlights.args.enabled.name = "Show mouseover highlight"
  highlights.args.style.name = "Mouseover style"
  highlights.args.opacity.name = "Mouseover opacity"
  highlights.args.mouseoverThickness.name = "Mouseover border thickness"
  highlights.args.targetThickness.name = "Target border thickness"
  local indicators = { highlights = highlights }
  for _, key in ipairs({ "enableUnitMouseoverHighlight", "unitMouseoverHighlightMode", "unitMouseoverHighlightStrength", "unitMouseoverHighlightBorderSize", "unitTargetHighlightBorderSize" }) do
    appearance[key] = nil
  end
  local general = UFCB_BuildGeneralAurasArgs()
  general.addon = Addon:GetChildAddonControl("PleebUI_UnitFrames")
  general.usePartyFramesInArena = UFCB_BuildArenaPartyToggle(4)
  general.enableUnitMouseoverTooltips = appearance.enableUnitMouseoverTooltips
  general.portraitsEnabled = appearance.portraitsEnabled
  appearance.enableUnitMouseoverTooltips, appearance.portraitsEnabled = nil, nil
  return {
    { key = "appearance", name = "Layout and appearance", order = 1, args = UFCB_MergeOptionArgs(general, appearance, { textures = media.textures, range = media.range }) },
    { key = "textfonts", name = "Text", order = 4, args = anchors },
    { key = "indicators", name = "Indicators", order = 5, args = indicators },
  }
end

local function UFCB_BuildUnitEntryArgs(spec)
  return {
    order = spec.order,
    name = spec.name,
    type = "group",
    childGroups = "tree",
    args = UFCB_BuildUnitTree(spec.unitKey, {
      rootName = spec.rootName,
      castbarUnit = spec.castbarUnit,
      extraLeaves = spec.extraLeaves,
    }).args,
  }
end

local function UFCB_BuildTopLevelUnitArgs(activeKey)
  local specs = {
    {
      key = "player",
      order = 2,
      name = "Player",
      unitKey = "player",
      rootName = "Player",
      castbarUnit = "player",
      extraLeavesBuilder = function()
        return {
          UFCB_BuildExtraLeaf(
            "pet",
            "Pet",
            8,
            UFCB_BuildUnitTree("pet", { rootName = "Pet" }).args,
            "tree"
          ),
        }
      end,
    },
    {
      key = "target",
      order = 3,
      name = "Target",
      unitKey = "target",
      rootName = "Target",
      castbarUnit = "target",
      extraLeavesBuilder = function()
        return {
          UFCB_BuildExtraLeaf("targettarget", "Target of Target", 9, UFCB_BuildUnitTree("targettarget", { rootName = "Target of Target", includeCastbar = false }).args, "tree"),
        }
      end,
    },
    {
      key = "focus",
      order = 6,
      name = "Focus",
      unitKey = "focus",
      rootName = "Focus",
      castbarUnit = "focus",
      extraLeavesBuilder = function()
        return {
          UFCB_BuildExtraLeaf("focustarget", "Focus Target", 9, UFCB_BuildUnitTree("focustarget", { rootName = "Focus Target", includeCastbar = false }).args, "tree"),
        }
      end,
    },
    {
      key = "boss",
      order = 7,
      name = "Boss Frames",
      unitKey = "boss",
      rootName = "Boss Frames",
      castbarUnit = "boss",
    },
  }

  local args = {}

  for _, spec in ipairs(specs) do
    if not activeKey or activeKey == spec.key then
      local buildSpec = {
        key = spec.key,
        order = spec.order,
        name = spec.name,
        unitKey = spec.unitKey,
        rootName = spec.rootName,
        castbarUnit = spec.castbarUnit,
        extraLeaves = spec.extraLeavesBuilder and spec.extraLeavesBuilder() or nil,
      }
      args[spec.key] = UFCB_BuildUnitEntryArgs(buildSpec)
    else
      args[spec.key] = {
        order = spec.order,
        name = spec.name,
        type = "group",
        childGroups = "tree",
        args = {},
      }
    end
  end

  return args
end



Addon:RegisterOptionsSection("unitframes", function()
  local provider = {}

  function provider:GetOptions()
    local activePath = ns._PUIActiveOptionsPath
    local activeTab = activePath and activePath[1] == "unitframes" and activePath[2] or nil
    local lazyBuild = activeTab ~= nil

    local options = {
      type = "group",
      name = "Unit Frames",
      childGroups = "tab",
      args = UFCB_MergeOptionArgs(
        {
          general = {
            type = "group",
            name = "General settings",
            order = 1,
            childGroups = "tree",
            args = (not lazyBuild or activeTab == "general") and UFCB_BuildTreeArgsFromSpecs(UFCB_BuildGeneralRootLeafSpecs()) or {},
          },
        },
        UFCB_BuildTopLevelUnitArgs(lazyBuild and activeTab or nil),
        {
          party = {
            order = 4,
            name = "Party",
            type = "group",
            childGroups = "tree",
            args = (not lazyBuild or activeTab == "party") and UFCB_BuildTreeArgsFromSpecs(UFCB_BuildGroupedRootLeafSpecs("party")) or {},
          },
          raid = {
            order = 5,
            name = "Raid",
            type = "group",
            childGroups = "tree",
            args = (not lazyBuild or activeTab == "raid") and UFCB_BuildTreeArgsFromSpecs(UFCB_BuildGroupedRootLeafSpecs("raid")) or {},
          },
        }
      ),
    }

    return options
  end

  return provider
end, 20, "Unit Frames", nil, {
  navDescription = "Frames, auras, text, and layout.",
  pageTitle = "Unit Frames",
  pageDescription = "Configure frame families, shared visuals, aura behavior, text, and previews.",
  pageHelp = "Set the global frame language first, then tune each family.",
  page = {
    previewWidth = 360,
    previewHeight = 248,
    previewAlwaysShown = true,
    previewPathMatches = ns.UFPreview.IsUnitFramesOptionsPath,
    onOptionsPathChanged = ns.UFPreview.HandleUnitFrameOptionsPathChanged,
    buildPreview = ns.UFPreview.BuildUnitFramePreview,
  },

})

ns.Registry.Options.unitframes.dynamicOptions = true

local function UFCB_CreateAuraManagerPreviewDisplay(unitKey, displayType, auraType)
  local getAuras
  local refresh

  if unitKey == "party" or unitKey == "raid" then
    getAuras = function()
      local auras = UFCB_GetGroupedDB(unitKey).auras
      auras.kind = unitKey
      return auras
    end

    refresh = function(flags)
      UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay(flags)
      UFCB_RefreshGroupedTestPreview(unitKey)
    end
  else
    getAuras = function()
      return UF:GetConfigUnit(unitKey).auras
    end

    refresh = function(flags)
      flags.unit = unitKey
      UFCB_RefreshUFAuras(flags)
    end
  end

  UFCB_CreateCustomAuraEditor(getAuras, refresh, nil, unitKey):CreateDisplay(displayType, auraType)
end

local function UFCB_CommitAuraManagerPreviewVisibility(unitKey, displayID, enabled)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:GetConfigUnit(unitKey)).auras

  local displays = ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.enabled = enabled == true
  ns.UFAuraFilters.NormalizeDisplay(display, displayID)
  auraDB.selectedCustomDisplayID = displayID

  ns.UFPreview.RefreshAuraManagerPreview()

  if grouped then
    UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay({
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = "state",
    })
    UFCB_RefreshGroupedTestPreview(unitKey)
  else
    UFCB_RefreshUFAuras({
      unit = unitKey,
      rebuildDB = true,
      displayID = displayID,
      auraChange = "state",
    })
  end

  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

local function UFCB_CommitAuraManagerPreviewPosition(
  unitKey,
  displayID,
  anchorPoint,
  relativePoint,
  xOffset,
  yOffset
)
  if UFCB_BlockCombat() then
    return
  end

  local grouped = unitKey == "party" or unitKey == "raid"
  local auraDB = (grouped and UFCB_GetGroupedDB(unitKey) or UF:GetConfigUnit(unitKey)).auras

  local displays = ns.UFAuraFilters.NormalizeDisplays(auraDB)
  local display = displays[displayID]
  if not display then
    return
  end

  display.anchorPoint = anchorPoint
  display.relativePoint = relativePoint
  display.xOffset = xOffset
  display.yOffset = yOffset
  ns.UFAuraFilters.NormalizeDisplay(display, displayID)
  auraDB.selectedCustomDisplayID = displayID

  ns.UFPreview.RefreshAuraManagerPreview()

  if grouped then
    UFCB_GetGroupedModule(unitKey):RefreshAuraDisplay({
      rebuildDB = true,
      auras = true,
      displayID = displayID,
      auraChange = "layout",
    })
    UFCB_RefreshGroupedTestPreview(unitKey)
  else
    UFCB_RefreshUFAuras({
      unit = unitKey,
      rebuildDB = true,
      displayID = displayID,
      auraChange = "layout",
    })
  end

  ns.OptionsLifecycle.RefreshModel({ "unitframes" })
end

UFCB_CreateAuraManagerPreviewDisplay = P:Def(
  "UFCB_CreateAuraManagerPreviewDisplay",
  UFCB_CreateAuraManagerPreviewDisplay
)
UFCB_CommitAuraManagerPreviewVisibility = P:Def(
  "UFCB_CommitAuraManagerPreviewVisibility",
  UFCB_CommitAuraManagerPreviewVisibility
)
UFCB_CommitAuraManagerPreviewPosition = P:Def(
  "UFCB_CommitAuraManagerPreviewPosition",
  UFCB_CommitAuraManagerPreviewPosition
)
ns.UFPreview.RegisterAuraManagerDisplayCreator(UFCB_CreateAuraManagerPreviewDisplay)
ns.UFPreview.RegisterAuraManagerVisibilityCommitter(UFCB_CommitAuraManagerPreviewVisibility)
ns.UFPreview.RegisterAuraManagerPositionCommitter(UFCB_CommitAuraManagerPreviewPosition)


  GetCBUnitCfg = P:Def("GetCBUnitCfg", GetCBUnitCfg)
  WarnCombatLocked = P:Def("WarnCombatLocked", WarnCombatLocked)
  UFCB_RefreshUFTextures = P:Def("UFCB_RefreshUFTextures", UFCB_RefreshUFTextures)
  UFCB_RefreshUFMouseover = P:Def("UFCB_RefreshUFMouseover", UFCB_RefreshUFMouseover)
  UFCB_RefreshUFHealthPrediction = P:Def("UFCB_RefreshUFHealthPrediction", UFCB_RefreshUFHealthPrediction)
  UFCB_RefreshUFTargetHighlight = P:Def("UFCB_RefreshUFTargetHighlight", UFCB_RefreshUFTargetHighlight)
  UFCB_RefreshUFAuras = P:Def("UFCB_RefreshUFAuras", UFCB_RefreshUFAuras)
  UFCB_RefreshUFText = P:Def("UFCB_RefreshUFText", UFCB_RefreshUFText)
  CB_RefreshUnit = P:Def("CB_RefreshUnit", CB_RefreshUnit)
  UFCB_BlockCombat = P:Def("UFCB_BlockCombat", UFCB_BlockCombat)
  UFCB_BuildInlineArgsGroup = P:Def("UFCB_BuildInlineArgsGroup", UFCB_BuildInlineArgsGroup)
  UFCB_GetTextModeChoice = P:Def("UFCB_GetTextModeChoice", UFCB_GetTextModeChoice)
  UFCB_GetCastbarRefreshUnit = P:Def("UFCB_GetCastbarRefreshUnit", UFCB_GetCastbarRefreshUnit)
  UFCB_GetOutlineValues = P:Def("UFCB_GetOutlineValues", UFCB_GetOutlineValues)
  UFCB_GetGlobalOutlineValue = P:Def("UFCB_GetGlobalOutlineValue", UFCB_GetGlobalOutlineValue)
  UFCB_SetStoredOutline = P:Def("UFCB_SetStoredOutline", UFCB_SetStoredOutline)
  UFCB_BuildGeneralAppearanceArgs = P:Def("UFCB_BuildGeneralAppearanceArgs", UFCB_BuildGeneralAppearanceArgs)
  UFCB_BuildGeneralAurasArgs = P:Def("UFCB_BuildGeneralAurasArgs", UFCB_BuildGeneralAurasArgs)
  UFCB_BuildGeneralTextFontsArgs = P:Def("UFCB_BuildGeneralTextFontsArgs", UFCB_BuildGeneralTextFontsArgs)
  UFCB_BuildGeneralAnchorsArgs = P:Def("UFCB_BuildGeneralAnchorsArgs", UFCB_BuildGeneralAnchorsArgs)
  UFCB_BuildGeneralTexturesArgs = P:Def("UFCB_BuildGeneralTexturesArgs", UFCB_BuildGeneralTexturesArgs)
  UFCB_BuildSharedFrameGeneralArgs = P:Def("UFCB_BuildSharedFrameGeneralArgs", UFCB_BuildSharedFrameGeneralArgs)
  UFCB_BuildUnitGeneralArgs = P:Def("UFCB_BuildUnitGeneralArgs", UFCB_BuildUnitGeneralArgs)
  UFCB_BuildSharedTextLeafArgs = P:Def("UFCB_BuildSharedTextLeafArgs", UFCB_BuildSharedTextLeafArgs)
  UFCB_BuildUnitTextArgs = P:Def("UFCB_BuildUnitTextArgs", UFCB_BuildUnitTextArgs)
  UFCB_BuildAuraGeneralCommonArgs = P:Def("UFCB_BuildAuraGeneralCommonArgs", UFCB_BuildAuraGeneralCommonArgs)
  UFCB_BuildAuraSpellIDTooltipArg = P:Def("UFCB_BuildAuraSpellIDTooltipArg", UFCB_BuildAuraSpellIDTooltipArg)
  UFCB_CreateCustomAuraEditor = P:Def("UFCB_CreateCustomAuraEditor", UFCB_CreateCustomAuraEditor)
  UFCB_BuildCustomAuraDisplaysArgs = P:Def("UFCB_BuildCustomAuraDisplaysArgs", UFCB_BuildCustomAuraDisplaysArgs)
  UFCB_GetAuraManagerTreeLabel = P:Def("UFCB_GetAuraManagerTreeLabel", UFCB_GetAuraManagerTreeLabel)
  UFCB_BuildAuraManagerTreeArgs = P:Def("UFCB_BuildAuraManagerTreeArgs", UFCB_BuildAuraManagerTreeArgs)
  UFCB_BuildSharedAuraTabs = P:Def("UFCB_BuildSharedAuraTabs", UFCB_BuildSharedAuraTabs)
  UFCB_BuildUnitAurasArgs = P:Def("UFCB_BuildUnitAurasArgs", UFCB_BuildUnitAurasArgs)
  UFCB_GetGroupedModule = P:Def("UFCB_GetGroupedModule", UFCB_GetGroupedModule)
  UFCB_GetGroupedDB = P:Def("UFCB_GetGroupedDB", UFCB_GetGroupedDB)
  UFCB_SetGroupedModuleEnabled = P:Def("UFCB_SetGroupedModuleEnabled", UFCB_SetGroupedModuleEnabled)
  UFCB_RefreshGroupedTestPreview = P:Def("UFCB_RefreshGroupedTestPreview", UFCB_RefreshGroupedTestPreview)
  UFCB_MutateGrouped = P:Def("UFCB_MutateGrouped", UFCB_MutateGrouped)
  UFCB_BuildPartyGeneralArgs = P:Def("UFCB_BuildPartyGeneralArgs", UFCB_BuildPartyGeneralArgs)
  UFCB_BuildPartyTextArgs = P:Def("UFCB_BuildPartyTextArgs", UFCB_BuildPartyTextArgs)
  UFCB_BuildPartyAuraArgs = P:Def("UFCB_BuildPartyAuraArgs", UFCB_BuildPartyAuraArgs)
  UFCB_BuildCastbarArgs = P:Def("UFCB_BuildCastbarArgs", UFCB_BuildCastbarArgs)
  UFCB_BuildTreeGroupLeaf = P:Def("UFCB_BuildTreeGroupLeaf", UFCB_BuildTreeGroupLeaf)
  UFCB_BuildTreeArgsFromSpecs = P:Def("UFCB_BuildTreeArgsFromSpecs", UFCB_BuildTreeArgsFromSpecs)
  UFCB_BuildExtraLeaf = P:Def("UFCB_BuildExtraLeaf", UFCB_BuildExtraLeaf)
  UFCB_BuildUnitBaseLeafSpecs = P:Def("UFCB_BuildUnitBaseLeafSpecs", UFCB_BuildUnitBaseLeafSpecs)
  UFCB_BuildUnitTree = P:Def("UFCB_BuildUnitTree", UFCB_BuildUnitTree)
  UFCB_BuildPartyPetsArgs = P:Def("UFCB_BuildPartyPetsArgs", UFCB_BuildPartyPetsArgs)
  UFCB_BuildGroupedRootLeafSpecs = P:Def("UFCB_BuildGroupedRootLeafSpecs", UFCB_BuildGroupedRootLeafSpecs)
  UFCB_BuildGeneralRootLeafSpecs = P:Def("UFCB_BuildGeneralRootLeafSpecs", UFCB_BuildGeneralRootLeafSpecs)
  UFCB_BuildUnitEntryArgs = P:Def("UFCB_BuildUnitEntryArgs", UFCB_BuildUnitEntryArgs)
  UFCB_BuildTopLevelUnitArgs = P:Def("UFCB_BuildTopLevelUnitArgs", UFCB_BuildTopLevelUnitArgs)
  UFCB_IsUsingGlobalFont = P:Def("UFCB_IsUsingGlobalFont", UFCB_IsUsingGlobalFont)
  UF.GetQuickSetupValue = P:Def("UF.GetQuickSetupValue", UF.GetQuickSetupValue)
  UF.SetQuickSetupValue = P:Def("UF.SetQuickSetupValue", UF.SetQuickSetupValue)
  UFCB_MergeOptionArgs = P:Def("UFCB_MergeOptionArgs", UFCB_MergeOptionArgs)
  UFCB_FocusAuraSlotSpellID = P:Def("UFCB_FocusAuraSlotSpellID", UFCB_FocusAuraSlotSpellID)
  UFCB_RunGroupedRefreshNow = P:Def("UFCB_RunGroupedRefreshNow", UFCB_RunGroupedRefreshNow)
  MergeGroupedRefreshFlags = P:Def("MergeGroupedRefreshFlags", MergeGroupedRefreshFlags)
  UFCB_RequestGroupedRefresh = P:Def("UFCB_RequestGroupedRefresh", UFCB_RequestGroupedRefresh)
  UFCB_BuildGroupedIndicatorArgs = P:Def("UFCB_BuildGroupedIndicatorArgs", UFCB_BuildGroupedIndicatorArgs)
  UFCB_GetEmpowerStageColor = P:Def("UFCB_GetEmpowerStageColor", UFCB_GetEmpowerStageColor)
  UFCB_BuildEmpowerStageColorArgs = P:Def("UFCB_BuildEmpowerStageColorArgs", UFCB_BuildEmpowerStageColorArgs)
