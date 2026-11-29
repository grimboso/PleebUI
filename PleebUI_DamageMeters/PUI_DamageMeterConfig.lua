local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local DamageMeters = ns.Modules.DamageMeters
local Config = ns.DamageMeterConfig
local Breakdown = ns.DamageMeterBreakdown
local History = ns.DamageMeterHistory
local Constants = ns.DamageMeterConstants
local P = ns.DamageMeterProfiler

local _G = _G
local math_floor = _G.math.floor

local MAX_WINDOWS = Constants.MAX_WINDOWS
local BREAKDOWN_ROW_POOL_SIZE = Constants.BREAKDOWN_ROW_POOL_SIZE
local METER_NAMES = Constants.METER_NAMES
local SESSION_TYPES = Constants.SESSION_TYPES
local Clamp = ns.DamageMeterUtil.Clamp
local Round = ns.Pixel.Round

local DEFAULT_WINDOW_POSITIONS = {
  [1] = { x = 420, y = -250 },
  [2] = { x = 420, y = -50 },
  [3] = { x = 420, y = 150 },
  [4] = { x = 444, y = -226 },
  [5] = { x = 468, y = -202 },
  [6] = { x = 492, y = -178 },
  [7] = { x = 516, y = -154 },
  [8] = { x = 540, y = -130 },
  [9] = { x = 564, y = -106 },
  [10] = { x = 588, y = -82 },
}

local function GetWindowDB(index)
  local db = DamageMeters.db.profile
  local windowDB = db.windows[index]

  if not windowDB then
    local position = DEFAULT_WINDOW_POSITIONS[index]
    windowDB = {
      meter = "DAMAGE_DONE",
      session = "CURRENT",
      syncSegments = false,
      autoCurrentOnCombat = false,
      locked = true,
      shown = true,
      width = 320,
      height = 180,
      x = position.x,
      y = position.y,
    }
    db.windows[index] = windowDB
  end

  return windowDB
end

local function SanitizeProfile()
  local db = DamageMeters.db.profile

  db.visible = db.visible ~= false
  db.windowCount = Clamp(math_floor(db.windowCount or 1), 0, MAX_WINDOWS)
  db.refreshRate = Clamp(db.refreshRate or 1, 0.05, 2)
  db.headerHeight = Clamp(math_floor(db.headerHeight or 30), 24, 40)
  db.barHeight = Clamp(math_floor(db.barHeight or 20), 14, 32)
  db.barSpacing = Clamp(math_floor(db.barSpacing or 2), 0, 8)
  db.fontSize = Clamp(math_floor(db.fontSize or 11), 8, 18)
  db.barAlpha = Clamp(db.barAlpha or 0.82, 0.2, 1)
  db.showSpecIcons = db.showSpecIcons ~= false
  db.history = db.history or {}
  db.history.bossKillsToKeep = Clamp(math_floor(db.history.bossKillsToKeep or 15), 0, 50)
  db.history.dungeonSummariesToKeep = Clamp(
    math_floor(db.history.dungeonSummariesToKeep or 10),
    0,
    30
  )
  db.history.saveBossKills = db.history.saveBossKills ~= false
  db.history.saveKeystones = db.history.saveKeystones ~= false
  db.breakdown = db.breakdown or {}
  if db.breakdown.position ~= "FLOATING" then
    db.breakdown.position = "AUTO"
  end
  db.breakdown.width = Clamp(math_floor(db.breakdown.width or 360), 260, 700)
  db.breakdown.height = Clamp(math_floor(db.breakdown.height or 260), 120, 600)
  db.breakdown.targetHeight = Clamp(math_floor(db.breakdown.targetHeight or 150), 90, 400)
  db.breakdown.x = Round(db.breakdown.x or 0)
  db.breakdown.y = Round(db.breakdown.y or 0)
  db.breakdown.showIcons = db.breakdown.showIcons ~= false
  if db.breakdown.amounts ~= "TOTAL" and db.breakdown.amounts ~= "RATE" and db.breakdown.amounts ~= "BOTH" then
    db.breakdown.amounts = "BOTH"
  end
  db.breakdown.showPercent = db.breakdown.showPercent ~= false
  db.breakdown.maxSpells = Clamp(math_floor(db.breakdown.maxSpells or 20), 5, BREAKDOWN_ROW_POOL_SIZE)
  db.breakdown.showSpellTooltips = db.breakdown.showSpellTooltips ~= false
  db.minimap = db.minimap or {}
  db.minimap.hide = db.minimap.hide == true
  db.minimap.minimapPos = db.minimap.minimapPos or 250

  for index = 1, db.windowCount do
    local windowDB = GetWindowDB(index)
    local defaultPosition = DEFAULT_WINDOW_POSITIONS[index]

    if not METER_NAMES[windowDB.meter] then
      windowDB.meter = "DAMAGE_DONE"
    end
    if not SESSION_TYPES[windowDB.session] then
      windowDB.session = "CURRENT"
    end
    windowDB.sessionID = nil

    windowDB.locked = windowDB.locked ~= false
    windowDB.shown = windowDB.shown ~= false
    windowDB.alwaysShowMe = windowDB.alwaysShowMe == true
    windowDB.autoHideThreat = windowDB.autoHideThreat == true
    windowDB.syncSegments = windowDB.syncSegments == true
    windowDB.autoCurrentOnCombat = windowDB.autoCurrentOnCombat == true
    windowDB.width = Clamp(math_floor(windowDB.width or 320), 220, 700)
    windowDB.height = Clamp(math_floor(windowDB.height or 180), 90, 600)
    windowDB.x = Round(windowDB.x or defaultPosition.x)
    windowDB.y = Round(windowDB.y or defaultPosition.y)
  end
end

function DamageMeters:GetOptions()
  local breakdownPositionValues = {
    AUTO = "Automatic side",
    FLOATING = "Floating",
  }

  local breakdownAmountValues = {
    TOTAL = "Total",
    RATE = "Rate",
    BOTH = "Total and rate",
  }

  local options = {
    type = "group",
    name = "Damage Meters",
    args = {
      general = {
        type = "group",
        name = "General",
        order = 10,
        inline = true,
        args = {
          enabled = {
            type = "toggle",
            name = "Enable damage meters",
            order = 10,
            get = function()
              return self.db.profile.enabled
            end,
            set = function(_, value)
              self.db.profile.enabled = value
              self:ApplySettings()
            end,
          },
          castHistory = {
            type = "toggle",
            name = "Show cast history",
            desc = "Show your recent successful casts beside the damage meters.",
            order = 20,
            hidden = not ns.Client.IsForever,
            get = function() return self.db.profile.castHistory == true end,
            set = function(_, value)
              self.db.profile.castHistory = value
              self:ApplySettings()
            end,
          },
          refreshRate = {
            type = "range",
            name = "Combat update interval (seconds)",
            desc = "Time between scheduled bar updates during combat. 0.05 seconds allows up to 20 updates per second when new data is available. Visible windows update in turn.",
            order = 30,
            min = 0.05,
            max = 2,
            step = 0.05,
            get = function()
              return self.db.profile.refreshRate
            end,
            set = function(_, value)
              self.db.profile.refreshRate = Clamp(value, 0.05, 2)
              self:CompileRuntimeConfig()
              self:CancelCombatRefresh()
              self:RefreshWindows()
            end,
          },
        },
      },

      history = {
        type = "group",
        name = "Saved history",
        order = 16,
        inline = true,
        args = {
          saveBossKills = {
            type = "toggle",
            name = "Save boss kills",
            desc = "Keep completed boss kills after Blizzard no longer provides the session. Manually saved bosses are always kept.",
            order = 10,
            get = function()
              return self.db.profile.history.saveBossKills
            end,
            set = function(_, value)
              self.db.profile.history.saveBossKills = value
              History:ApplyTrackingOptions()
              self:RefreshWindows()
            end,
          },
          bossKillsToKeep = {
            type = "range",
            name = "Boss kills to keep",
            desc = "Keep the newest boss kills. Saved bosses are kept in addition to this limit.",
            order = 20,
            min = 0,
            max = 50,
            step = 1,
            arg = { puiDisabledReason = "Enable Save boss kills first." },
            disabled = function()
              return not self.db.profile.history.saveBossKills
            end,
            get = function()
              return self.db.profile.history.bossKillsToKeep
            end,
            set = function(_, value)
              self.db.profile.history.bossKillsToKeep = value
              History:ApplyTrackingOptions()
              self:RefreshWindows()
            end,
          },
          saveKeystones = {
            type = "toggle",
            name = "Save completed keystones",
            desc = "Keep completed Mythic+ Overall runs. Manually saved keystones are always kept.",
            order = 30,
            get = function()
              return self.db.profile.history.saveKeystones
            end,
            set = function(_, value)
              self.db.profile.history.saveKeystones = value
              History:ApplyTrackingOptions()
              self:RefreshWindows()
            end,
          },
          dungeonSummariesToKeep = {
            type = "range",
            name = "Keystones to keep",
            desc = "Keep this many completed Mythic+ Overall runs. Saved keystones are kept in addition to this limit.",
            order = 40,
            min = 0,
            max = 30,
            step = 1,
            arg = { puiDisabledReason = "Enable Save completed keystones first." },
            disabled = function()
              return not self.db.profile.history.saveKeystones
            end,
            get = function()
              return self.db.profile.history.dungeonSummariesToKeep
            end,
            set = function(_, value)
              self.db.profile.history.dungeonSummariesToKeep = value
              History:ApplyTrackingOptions()
              self:RefreshWindows()
            end,
          },
        },
      },
      appearance = {
        type = "group",
        name = "Appearance",
        order = 20,
        inline = true,
        args = {
          headerHeight = {
            type = "range",
            name = "Header height",
            order = 10,
            min = 24,
            max = 40,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.headerHeight
            end,
            set = function(_, value)
              self.db.profile.headerHeight = value
              self:RefreshAppearance()
            end,
          },
          barHeight = {
            type = "range",
            name = "Bar height",
            order = 20,
            min = 14,
            max = 32,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.barHeight
            end,
            set = function(_, value)
              self.db.profile.barHeight = value
              self:RefreshAppearance()
            end,
          },
          barSpacing = {
            type = "range",
            name = "Bar spacing",
            order = 30,
            min = 0,
            max = 8,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.barSpacing
            end,
            set = function(_, value)
              self.db.profile.barSpacing = value
              self:RefreshAppearance()
            end,
          },
          fontSize = {
            type = "range",
            name = "Text size",
            order = 40,
            min = 8,
            max = 18,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.fontSize
            end,
            set = function(_, value)
              self.db.profile.fontSize = value
              self:RefreshAppearance()
            end,
          },
          showSpecIcons = {
            type = "toggle",
            name = "Show class/spec icons",
            order = 45,
            get = function()
              return self.db.profile.showSpecIcons
            end,
            set = function(_, value)
              self.db.profile.showSpecIcons = value
              self:CompileRuntimeConfig()
              self:RefreshAppearance()
            end,
          },
          barAlpha = {
            type = "range",
            name = "Bar opacity",
            order = 50,
            min = 0.2,
            max = 1,
            step = 0.05,
            isPercent = true,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.barAlpha
            end,
            set = function(_, value)
              self.db.profile.barAlpha = value
              self:RefreshAppearance()
            end,
          },
        },
      },
      breakdown = {
        type = "group",
        name = "Breakdown",
        order = 25,
        inline = true,
        args = {
          openOnMouseover = {
            type = "toggle",
            name = "Show breakdown on mouseover",
            desc = "Hover over a meter row for a temporary breakdown. Turn this off to open breakdowns only with a left-click.",
            order = 5,
            get = function()
              return self.db.profile.breakdown.openOnMouseover
            end,
            set = function(_, value)
              self.db.profile.breakdown.openOnMouseover = value
              if not value and self.breakdownSelection and not self.breakdown.pinned then
                Breakdown.Close()
              end
            end,
          },
          position = {
            type = "select",
            name = "Position",
            desc = "Automatic side opens the breakdown beside its meter window. Floating uses a separate position that you can move.",
            order = 10,
            values = breakdownPositionValues,
            get = function()
              return self.db.profile.breakdown.position
            end,
            set = function(_, value)
              self.db.profile.breakdown.position = value
              if self.breakdown then
                Breakdown.ApplyPosition(self.breakdown)
              end
            end,
          },
          width = {
            type = "range",
            name = "Width",
            order = 20,
            min = 260,
            max = 700,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.breakdown.width
            end,
            set = function(_, value)
              self.db.profile.breakdown.width = value
              self:RefreshBreakdownAppearance()
            end,
          },
          height = {
            type = "range",
            name = "Height",
            order = 30,
            min = 120,
            max = 600,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.breakdown.height
            end,
            set = function(_, value)
              self.db.profile.breakdown.height = value
              self:RefreshBreakdownAppearance()
            end,
          },
          targetHeight = {
            type = "range",
            name = "Target list height",
            desc = "Height of the Targets panel below the spell breakdown. It shows who received the selected spell's damage or healing.",
            order = 40,
            min = 90,
            max = 400,
            step = 1,
            arg = { puiRefreshOnRelease = true },
            get = function()
              return self.db.profile.breakdown.targetHeight
            end,
            set = function(_, value)
              self.db.profile.breakdown.targetHeight = value
              self:RefreshBreakdownAppearance()
            end,
          },
          showIcons = {
            type = "toggle",
            name = "Show spell icons",
            order = 50,
            get = function()
              return self.db.profile.breakdown.showIcons
            end,
            set = function(_, value)
              self.db.profile.breakdown.showIcons = value
              self:RefreshBreakdownAppearance()
            end,
          },
          amounts = {
            type = "select",
            name = "Amounts",
            desc = "Show the spell's total amount, its amount per second, or both.",
            order = 60,
            values = breakdownAmountValues,
            get = function()
              return self.db.profile.breakdown.amounts
            end,
            set = function(_, value)
              self.db.profile.breakdown.amounts = value
              self:RefreshBreakdownData()
            end,
          },
          showPercent = {
            type = "toggle",
            name = "Show percentage",
            desc = "Shown only when Blizzard exposes ordinary values outside combat.",
            order = 70,
            get = function()
              return self.db.profile.breakdown.showPercent
            end,
            set = function(_, value)
              self.db.profile.breakdown.showPercent = value
              self:RefreshBreakdownData()
            end,
          },
          maxSpells = {
            type = "range",
            name = "Maximum spells",
            desc = "Maximum spell rows visible at once in the breakdown. Scroll to see additional spells.",
            order = 80,
            min = 5,
            max = BREAKDOWN_ROW_POOL_SIZE,
            step = 1,
            get = function()
              return self.db.profile.breakdown.maxSpells
            end,
            set = function(_, value)
              self.db.profile.breakdown.maxSpells = value
              self:RefreshBreakdownAppearance()
            end,
          },
          showSpellTooltips = {
            type = "toggle",
            name = "Show spell tooltips",
            order = 90,
            get = function()
              return self.db.profile.breakdown.showSpellTooltips
            end,
            set = function(_, value)
              self.db.profile.breakdown.showSpellTooltips = value
            end,
          },
        },
      },
    },
  }

  local source = options.args
  local appearance = source.appearance.args
  local general = source.general
  general.inline = nil
  general.args = { feature = { type = "group", name = "Feature", inline = true, order = 10, args = general.args } }
  appearance.barHeight.name = "Height"
  appearance.barSpacing.name = "Spacing"
  appearance.barAlpha.name = "Opacity"
  local breakdown = source.breakdown
  local details = breakdown.args
  breakdown.inline = nil
  breakdown.args = {
    details = { type = "group", name = "Spell breakdown", inline = true, order = 10, args = details },
  }
  general.args.addon = {
    type = "group",
    name = function() return "" end,
    inline = true,
    hidden = false,
    order = 0,
    arg = { puiExplicit = true },
    args = {
      disableAddon = {
        type = "execute",
        name = "Disable addon and reload",
        desc = "Disable Damage Meters for this profile and reload the UI. Your settings are kept.",
        order = 10,
        disabled = function()
          return InCombatLockdown()
        end,
        func = function()
          ns.Addon:SetDamageMetersAddonEnabled(false)
        end,
      },
    },
  }
  general.args.bar = { type = "group", name = "Bars", order = 20, inline = true, arg = { puiExplicit = true }, args = {
    showSpecIcons = appearance.showSpecIcons, height = appearance.barHeight, spacing = appearance.barSpacing,
    headerHeight = appearance.headerHeight, opacity = appearance.barAlpha, fontSize = appearance.fontSize,
  } }
  source.history.inline, source.history.order = true, 10
  breakdown.order = 20
  options.childGroups = "tree"
  options.arg = { puiExplicit = true }
  options.args = {
    general = general,
    breakdown = breakdown,
    history = { type = "group", name = "Saved history", order = 30, args = { history = source.history } },
  }
  for index = 1, MAX_WINDOWS do
    local windowIndex = index
    options.args["window" .. windowIndex] = {
      type = "group",
      name = "Window " .. windowIndex,
      order = 40 + windowIndex,
      hidden = function()
        return windowIndex > self.db.profile.windowCount
      end,
      args = {
        shown = {
          type = "toggle",
          name = "Show window",
          order = 10,
          get = function()
            return GetWindowDB(windowIndex).shown == true
          end,
          set = function(_, value)
            if value then
              self:ReopenWindow(windowIndex)
            else
              self:CloseWindow(windowIndex)
            end
          end,
        },
        autoHideThreat = {
          type = "toggle",
          name = "Auto-hide Threat",
          desc = "Hide this window while solo or when there is no threat to show.",
          order = 15,
          hidden = function()
            local windowDB = self.db.profile.windows[windowIndex]
            return not windowDB or windowDB.meter ~= "THREAT"
          end,
          get = function()
            return GetWindowDB(windowIndex).autoHideThreat == true
          end,
          set = function(_, value)
            GetWindowDB(windowIndex).autoHideThreat = value
            self:ApplySettings()
          end,
        },
        resetPosition = {
          type = "execute",
          name = "Reset position",
          order = 20,
          func = function()
            self:ResetWindowPosition(windowIndex)
          end,
        },
        delete = {
          type = "execute",
          name = "Delete window",
          confirm = true,
          confirmText = "Delete this window and its saved settings?",
          order = 30,
          func = function()
            self:DeleteWindow(windowIndex)
          end,
        },
      },
    }
  end

  appearance.fontSize.name = "Font size"
  appearance.fontSize.order = 60
  return options
end

GetWindowDB = P:Def("GetWindowDB", GetWindowDB)
SanitizeProfile = P:Def("SanitizeProfile", SanitizeProfile)
DamageMeters.GetOptions = P:Def("DamageMeters.GetOptions", DamageMeters.GetOptions)

Config.DEFAULT_WINDOW_POSITIONS = DEFAULT_WINDOW_POSITIONS
Config.GetWindowDB = GetWindowDB
Config.SanitizeProfile = SanitizeProfile
