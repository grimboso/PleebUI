local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local DamageMeters = ns.Modules.DamageMeters
local Config = ns.DamageMeterConfig
local Breakdown = ns.DamageMeterBreakdown
local History = ns.DamageMeterHistory
local OptionsUtil = ns.OptionsUtil
local Constants = ns.DamageMeterConstants
local P = ns.DamageMeterProfiler

local math_floor = math.floor

local FIELDS = Constants.FIELDS
local MAX_WINDOWS = Constants.MAX_WINDOWS
local BREAKDOWN_ROW_POOL_SIZE = Constants.BREAKDOWN_ROW_POOL_SIZE
local METER_NAMES = Constants.METER_NAMES
local SESSION_TYPES = Constants.SESSION_TYPES
local Clamp = ns.Util.Clamp
local ClampField = ns.Util.ClampField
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

  db.windowCount = Clamp(math_floor(db.windowCount), 0, MAX_WINDOWS)
  db.refreshRate = Clamp(db.refreshRate, 0.05, 2)
  db.headerHeight = Clamp(math_floor(db.headerHeight), 24, 40)
  db.barHeight = Clamp(math_floor(db.barHeight), 14, 32)
  db.barSpacing = Clamp(math_floor(db.barSpacing), 0, 8)
  db.fontSize = ClampField(math_floor(db.fontSize), FIELDS.fontSize)
  db.barAlpha = Clamp(db.barAlpha, 0.2, 1)

  local history = db.history
  history.bossKillsToKeep = Clamp(math_floor(history.bossKillsToKeep), 0, 50)
  history.dungeonSummariesToKeep = Clamp(math_floor(history.dungeonSummariesToKeep), 0, 30)

  local breakdown = db.breakdown
  if breakdown.position ~= "FLOATING" then
    breakdown.position = "AUTO"
  end
  breakdown.width = ClampField(math_floor(breakdown.width), FIELDS.breakdownWidth)
  breakdown.height = ClampField(math_floor(breakdown.height), FIELDS.breakdownHeight)
  breakdown.targetHeight = ClampField(math_floor(breakdown.targetHeight), FIELDS.breakdownTargetHeight)
  breakdown.x = Round(breakdown.x)
  breakdown.y = Round(breakdown.y)
  if breakdown.amounts ~= "TOTAL" and breakdown.amounts ~= "RATE" and breakdown.amounts ~= "BOTH" then
    breakdown.amounts = "BOTH"
  end
  breakdown.maxSpells = Clamp(math_floor(breakdown.maxSpells), 5, BREAKDOWN_ROW_POOL_SIZE)

  for index = 1, db.windowCount do
    local windowDB = GetWindowDB(index)

    -- A profile from Forever can contain the threat meter, which other clients do not have.
    if not METER_NAMES[windowDB.meter] then
      windowDB.meter = "DAMAGE_DONE"
    end
    if not SESSION_TYPES[windowDB.session] then
      windowDB.session = "CURRENT"
    end
    windowDB.sessionID = nil

    windowDB.width = ClampField(math_floor(windowDB.width), FIELDS.width)
    windowDB.height = ClampField(math_floor(windowDB.height), FIELDS.height)
    windowDB.x = Round(windowDB.x)
    windowDB.y = Round(windowDB.y)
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

  local profile = OptionsUtil.NewBuilder({
    Get = function() return self.db.profile end,
    Changed = function(refresh)
      if refresh == "settings" then
        self:ApplySettings()
        return
      end
      if refresh == "runtime" then self:CompileRuntimeConfig() end
      self:RefreshAppearance()
    end,
  })
  local history = OptionsUtil.NewBuilder({
    Get = function() return self.db.profile.history end,
    Changed = function()
      History:ApplyTrackingOptions()
      self:RefreshWindows()
    end,
  })
  local breakdownRows = OptionsUtil.NewBuilder({
    Get = function() return self.db.profile.breakdown end,
    Changed = function(refresh)
      if refresh == "data" then
        self:RefreshBreakdownData()
      else
        self:RefreshBreakdownAppearance()
      end
    end,
  })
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
          enabled = profile:Toggle("enabled", { name = "Enable damage meters", order = 10, refresh = "settings" }),
          castHistory = profile:Toggle("castHistory", {
            name = "Show cast history",
            desc = "Show your recent successful casts beside the damage meters.",
            order = 20,
            hidden = not ns.Client.IsForever,
            refresh = "settings",
          }),
          refreshRate = profile:Range("refreshRate", {
            name = "Meter update interval (seconds)",
            desc = "How often bars refresh when new data arrives. Visible windows update in turn.",
            order = 30,
            min = 0.05,
            max = 2,
            step = 0.05,
            refresh = false,
            write = function(settings, value)
              settings.refreshRate = value
              self:CompileRuntimeConfig()
              self:CancelCombatRefresh()
              self:RefreshWindows()
            end,
          }),
        },
      },

      history = {
        type = "group",
        name = "Saved history",
        order = 16,
        inline = true,
        args = {
          saveBossKills = history:Toggle("saveBossKills", {
            name = "Save boss kills",
            desc = "Keep completed boss kills after Blizzard no longer provides the session. Manually saved bosses are always kept.",
            order = 10,
          }),
          bossKillsToKeep = history:Range("bossKillsToKeep", {
            name = "Boss kills to keep",
            desc = "Keep the newest boss kills. Saved bosses are kept in addition to this limit.",
            order = 20,
            min = 0,
            max = 50,
            arg = { puiDisabledReason = "Enable Save boss kills first." },
            disabled = function(settings) return not settings.saveBossKills end,
          }),
          saveKeystones = history:Toggle("saveKeystones", {
            name = "Save completed keystones",
            desc = "Keep completed Mythic+ Overall runs. Manually saved keystones are always kept.",
            order = 30,
          }),
          dungeonSummariesToKeep = history:Range("dungeonSummariesToKeep", {
            name = "Keystones to keep",
            desc = "Keep this many completed Mythic+ Overall runs. Saved keystones are kept in addition to this limit.",
            order = 40,
            min = 0,
            max = 30,
            arg = { puiDisabledReason = "Enable Save completed keystones first." },
            disabled = function(settings) return not settings.saveKeystones end,
          }),
        },
      },
      appearance = {
        type = "group",
        name = "Appearance",
        order = 20,
        inline = true,
        args = {
          headerHeight = profile:Range("headerHeight", {
            name = "Header height",
            order = 10,
            min = 24,
            max = 40,
            arg = { puiRefreshOnRelease = true },
          }),
          barHeight = profile:Range("barHeight", {
            name = "Bar height",
            order = 20,
            min = 14,
            max = 32,
            arg = { puiRefreshOnRelease = true },
          }),
          barSpacing = profile:Range("barSpacing", {
            name = "Bar spacing",
            order = 30,
            min = 0,
            max = 8,
            arg = { puiRefreshOnRelease = true },
          }),
          fontSize = profile:FontSize("fontSize", { field = FIELDS.fontSize, order = 60, arg = { puiRefreshOnRelease = true } }),
          showSpecIcons = profile:Toggle("showSpecIcons", {
            name = "Show class/spec icons",
            order = 45,
            refresh = "runtime",
          }),
          barAlpha = profile:Opacity("barAlpha", { order = 50, min = 0.2, arg = { puiRefreshOnRelease = true } }),
        },
      },
      breakdown = {
        type = "group",
        name = "Breakdown",
        order = 25,
        inline = true,
        args = {
          openOnMouseover = breakdownRows:Toggle("openOnMouseover", {
            name = "Show breakdown on mouseover",
            desc = "Hover over a meter row for a temporary breakdown. Turn this off to open breakdowns only with a left-click.",
            order = 5,
            refresh = false,
            write = function(settings, value)
              settings.openOnMouseover = value
              if not value and self.breakdownSelection and not self.breakdown.pinned then
                Breakdown.Close()
              end
            end,
          }),
          position = breakdownRows:Select("position", {
            name = "Position",
            desc = "Automatic side opens the breakdown beside its meter window. Floating uses a separate position that you can move.",
            order = 10,
            values = breakdownPositionValues,
            refresh = false,
            write = function(settings, value)
              settings.position = value
              if self.breakdown then
                Breakdown.ApplyPosition(self.breakdown)
              end
            end,
          }),
          width = breakdownRows:Range("width", {
            field = FIELDS.breakdownWidth,
            order = 20,
            arg = { puiRefreshOnRelease = true },
          }),
          height = breakdownRows:Range("height", {
            field = FIELDS.breakdownHeight,
            order = 30,
            arg = { puiRefreshOnRelease = true },
          }),
          targetHeight = breakdownRows:Range("targetHeight", {
            field = FIELDS.breakdownTargetHeight,
            desc = "Height of the Targets panel below the spell breakdown. It shows who received the selected spell's damage or healing.",
            order = 40,
            arg = { puiRefreshOnRelease = true },
          }),
          showIcons = breakdownRows:Toggle("showIcons", { name = "Show spell icons", order = 50 }),
          amounts = breakdownRows:Select("amounts", {
            name = "Amounts",
            desc = "Show the spell's total amount, its amount per second, or both.",
            order = 60,
            values = breakdownAmountValues,
            refresh = "data",
          }),
          showPercent = breakdownRows:Toggle("showPercent", {
            name = "Show percentage",
            desc = "Shown only when Blizzard exposes ordinary values outside combat.",
            order = 70,
            refresh = "data",
          }),
          maxSpells = breakdownRows:Range("maxSpells", {
            name = "Maximum spells",
            desc = "Maximum spell rows visible at once in the breakdown. Scroll to see additional spells.",
            order = 80,
            min = 5,
            max = BREAKDOWN_ROW_POOL_SIZE,
          }),
          showSpellTooltips = breakdownRows:Toggle("showSpellTooltips", {
            name = "Show spell tooltips",
            order = 90,
            refresh = false,
          }),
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
  local breakdown = source.breakdown
  local details = breakdown.args
  breakdown.inline = nil
  breakdown.args = {
    details = { type = "group", name = "Spell breakdown", inline = true, order = 10, args = details },
  }
  general.args.addon = ns.Addon:GetChildAddonControl("PleebUI_DamageMeters")
  general.args.addon.order = 0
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
    local window = OptionsUtil.NewBuilder({
      Get = function() return GetWindowDB(windowIndex) end,
      Changed = function() self:ApplySettings() end,
    })
    options.args["window" .. windowIndex] = {
      type = "group",
      name = "Window " .. windowIndex,
      order = 40 + windowIndex,
      hidden = function()
        return windowIndex > self.db.profile.windowCount
      end,
      args = {
        shown = window:Toggle("shown", {
          name = "Show window",
          order = 10,
          refresh = false,
          write = function(_, value)
            if value then
              self:ReopenWindow(windowIndex)
            else
              self:CloseWindow(windowIndex)
            end
          end,
        }),
        autoHideThreat = window:Toggle("autoHideThreat", {
          name = "Auto-hide Threat",
          desc = "Hide this window while solo or when there is no threat to show.",
          order = 15,
          hidden = function()
            local windowDB = self.db.profile.windows[windowIndex]
            return not windowDB or windowDB.meter ~= "THREAT"
          end,
        }),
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

  return options
end

GetWindowDB = P:Def("GetWindowDB", GetWindowDB)
SanitizeProfile = P:Def("SanitizeProfile", SanitizeProfile)
DamageMeters.GetOptions = P:Def("DamageMeters.GetOptions", DamageMeters.GetOptions)

Config.DEFAULT_WINDOW_POSITIONS = DEFAULT_WINDOW_POSITIONS
Config.GetWindowDB = GetWindowDB
Config.SanitizeProfile = SanitizeProfile
