local _, ns = ...

ns.ActionBarsDefaults = {
  char = { spellRanks = {} },
  profile = {
    upgradeSpellRanks = true,
    movers = {},

    lockActionBars = true,
    castOnKeyDown = true,
    alwaysShowGrid = true,
    countdownForCooldowns = true,
    spellUIForceAlpha = false,
    tooltipMode = "enabled",
    useBlizzardVehicleUI = false,

    experienceBar = {
      width = 500,
      height = 14,
      fillColor = { 0.56, 0.36, 0.82, 1 },
      restedColor = { 0.20, 0.47, 0.82, 0.65 },
      showTicks = false,
      text = "blizzard",
    },

    bars = {
      ["1"] = { enabled = true, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["2"] = { enabled = true, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["3"] = { enabled = true, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["4"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["5"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["6"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["7"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["8"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["9"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["10"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["11"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },
      ["12"] = { enabled = false, buttonOffset = 0, flyoutDirection = "UP", visibility = {} },

      pet = {
        buttonCount = 10,
        showCooldowns = true,
      },
      stance = {},
    },

    frameBgColor = { 0, 0, 0, 0.7 },
    frameBorderSize = 1,
    frameBorderColor = { 0.20, 0.20, 0.24, 1.00 },

    skin = {
      iconSize = 35,
      iconSpacing = 2,
      iconsPerRow = 12,
      iconsPerBar = 12,

      borderSize = 2,
      borderColor = { 0.20, 0.20, 0.24, 1.00 },

      frameBorderSize = 1,
      frameBorderColor = { 0.20, 0.20, 0.24, 1.00 },
      frameBgColor = { 0, 0, 0, 0.7 },
      showBarBackground = true,

      fontSize = 12,
      fontOutline = "OUTLINE",
      fontColor = { 1, 1, 1, 1 },

      showCooldownText = true,
      showHotkeyText = true,
      showMacroText = true,
      showChargeText = true,

      hotkeyFontFace = nil,
      hotkeyFontSize = 15,
      hotkeyFontOutline = nil,
      hotkeyFontColor = nil,

      macroFontFace = nil,
      macroFontSize = 10,
      macroFontOutline = nil,
      macroFontColor = nil,

      chargeFontFace = nil,
      chargeFontSize = 15,
      chargeFontOutline = nil,
      chargeFontColor = nil,

      cooldownFontFace = nil,
      cooldownFontSize = 12,
      cooldownFontOutline = nil,
      cooldownFontColor = nil,

      alpha = 1.0,
      fadeOutAlpha = 0,
      fadeOutEnabled = false,
      fadeOutDuration = 0,
    },

    overrides = {},
  },
}
