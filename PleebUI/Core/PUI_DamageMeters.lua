local _, ns = ...

ns.DamageMetersDefaults = {
  profile = {
    enabled = true,
    visible = true,
    castHistory = false,
    windowCount = 1,
    refreshRate = 1,
    headerHeight = 30,
    barHeight = 20,
    barSpacing = 2,
    fontSize = 11,
    barAlpha = 0.82,
    showSpecIcons = true,
    history = {
      saveBossKills = true,
      bossKillsToKeep = 15,
      saveKeystones = true,
      dungeonSummariesToKeep = 10,
    },
    breakdown = {
      openOnMouseover = true,
      position = "AUTO",
      width = 360,
      height = 260,
      targetHeight = 150,
      x = 0,
      y = 0,
      showIcons = true,
      amounts = "BOTH",
      showPercent = true,
      maxSpells = 20,
      showSpellTooltips = true,
    },
    minimap = {
      hide = false,
      minimapPos = 250,
    },
    windows = {
      [1] = {
        meter = "DAMAGE_DONE",
        session = "CURRENT",
        syncSegments = false,
        autoCurrentOnCombat = false,
        locked = true,
        shown = true,
        width = 320,
        height = 180,
        x = 420,
        y = -250,
      },
    },
  },
  char = {
    history = {
      savedSegments = {},
      savedDungeons = {},
      nextRecordID = 0,
    },
  },
}
