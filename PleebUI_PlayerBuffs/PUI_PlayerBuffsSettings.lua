local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local Theme = ns.Theme
local Clamp = ns.Util.Clamp

local PlayerBuffs = Addon:NewModule("PlayerBuffs", "NumyAceEvent-3.0")
ns.Modules.PlayerBuffs = PlayerBuffs

local P = ns.Pleebug:DropIn({}, { name = "PlayerBuffs.Settings" })

local DEFAULTS = ns.PlayerBuffsDefaults
local DEFAULTS_VERSION = 2
local STANDARD_FONT_KEY = ns.FontDropdown.STANDARD_FONT_KEY

PlayerBuffs.fonts = {
  buffs = CreateFont("PUI_PlayerBuffFont"),
  debuffs = CreateFont("PUI_PlayerDebuffFont"),
}

local function MergeDefaults(target, defaults)
  for key, value in pairs(defaults) do
    if type(value) == "table" then
      target[key] = target[key] or {}
      MergeDefaults(target[key], value)
    elseif target[key] == nil then
      target[key] = value
    end
  end
end

function PlayerBuffs:GetSettings()
  local profile = Addon.db.profile
  if not profile.playerBuffs then profile.playerBuffs = CopyTable(DEFAULTS) end
  local db = profile.playerBuffs

  if db.__puiDefaultsVersion ~= DEFAULTS_VERSION then
    for _, kind in ipairs({ "buffs", "debuffs" }) do
      db[kind] = db[kind] or {}
      for _, key in ipairs({ "textSize", "fontOutline", "borderSize" }) do
        if db[kind][key] == nil then db[kind][key] = db[key] end
      end
    end
    db.textSize, db.fontOutline, db.borderSize = nil, nil, nil
    MergeDefaults(db, DEFAULTS)
    db.__puiDefaultsVersion = DEFAULTS_VERSION
  end

  if not ns.Client.IsForever then
    -- Forever removes the anchors, so a profile imported from there has none.
    db.buffs.anchor = db.buffs.anchor or CopyTable(DEFAULTS.buffs.anchor)
    db.debuffs.anchor = db.debuffs.anchor or CopyTable(DEFAULTS.debuffs.anchor)
  end

  self.db = db
  return db
end
PlayerBuffs.GetSettings = P:Def("GetSettings", PlayerBuffs.GetSettings)

function PlayerBuffs:GetTextColor(kind)
  return ns.Util.UnpackColor(self.db[kind].textColor or Theme.GetColors().text)
end

function PlayerBuffs:GetBorderThickness(kind)
  return ns.Pixel.Round(Clamp(self.db[kind].borderSize, 0, 8) * ns.Pixel.GetOnePixel())
end

-- textSize replaces the saved size while a slider is being dragged.
function PlayerBuffs:ApplyFont(kind, textSize)
  local db = self.db[kind]
  local font = self.fonts[kind]
  Theme.SetRuntimeFont(
    font,
    ns.OptionsUtil.FetchFontPath(db.font, db.font == nil),
    Theme.ResolveFontSize(Clamp(textSize or db.textSize, 8, 32), "playerBuffs"),
    Theme.NormalizeOutlineFlags(db.fontOutline) or "OUTLINE"
  )
  font:SetTextColor(self:GetTextColor(kind))
  font:SetShadowColor(0, 0, 0, 0.9)
  font:SetShadowOffset(1, -1)
end
PlayerBuffs.ApplyFont = P:Def("ApplyFont", PlayerBuffs.ApplyFont)

function PlayerBuffs:RefreshFonts()
  if self:GetSettings().enabled == false then return end
  self:ApplyFont("buffs")
  self:ApplyFont("debuffs")
end

local function BuildGlobalFontValues()
  return ns.OptionsUtil.BuildFontValues(true)
end

local function UsesThemeColor(db)
  return db.textColor == nil
end

local function BuildAuraOptions(kind, name, order)
  local options = ns.OptionsUtil.NewBuilder({
    Get = function() return PlayerBuffs:GetSettings()[kind] end,
    Changed = function() PlayerBuffs:ApplySettings() end,
  })
  local isForever = ns.Client.IsForever

  return {
    type = "group", name = name, order = order, inline = true,
    arg = { puiExplicit = true },
    args = {
      -- Forever restyles Blizzard's frames, which can only be scaled.
      [isForever and "frameScale" or "iconSize"] = PlayerBuffs.BuildSizeOption(kind, options, {
        order = 10, width = "relative", relWidth = 1 / 3,
      }),
      borderSize = options:Range("borderSize", {
        name = "Border thickness", order = 20, width = "relative", relWidth = 1 / 3, min = 0, max = 8,
        desc = kind == "debuffs" and "Uses Blizzard's debuff-type colors. Zero hides the border."
          or "Uses the UI theme border color. Zero hides the border.",
      }),
      textSize = options:Range("textSize", {
        name = "Font size", order = 30, width = "relative", relWidth = 1 / 3, min = 8, max = 32,
        arg = {
          puiRefreshOnRelease = true,
          puiLivePreview = function(value) PlayerBuffs:PreviewTextSize(kind, value) end,
        },
      }),
      font = options:Select("font", {
        name = "Font", order = 40, width = "relative", relWidth = 1 / 2,
        dialogControl = "LSM30_Font", values = BuildGlobalFontValues, default = STANDARD_FONT_KEY,
        write = function(db, value) db.font = value ~= STANDARD_FONT_KEY and value or nil end,
      }),
      fontOutline = options:Select("fontOutline", {
        name = "Outline", order = 50, width = "relative", relWidth = 1 / 2, values = Theme.GetOutlineList(),
      }),
      useThemeTextColor = options:Toggle("useThemeTextColor", {
        name = isForever and "Use theme stack color" or "Use theme text color",
        desc = isForever and "Follow the UI theme color for stack counts. Blizzard colors the timers."
          or "Follow the UI theme text color. Turn off to choose a custom color.",
        order = 60, width = "relative", relWidth = 1 / 2,
        read = UsesThemeColor,
        write = function(db, value) db.textColor = not value and CopyTable(Theme.GetColors().text) or nil end,
      }),
      textColor = options:Color("textColor", {
        name = isForever and "Stack color" or "Text color",
        order = 70, width = "relative", relWidth = 1 / 2,
        arg = { puiDisabledReason = "Turn off the theme color to choose a custom color." },
        disabled = UsesThemeColor,
        read = function(db) return db.textColor or Theme.GetColors().text end,
      }),
    },
  }
end
BuildAuraOptions = P:Def("BuildAuraOptions", BuildAuraOptions)

function PlayerBuffs:GetOptions()
  local isForever = ns.Client.IsForever
  local options = ns.OptionsUtil.NewBuilder({
    Get = function() return self:GetSettings() end,
    Changed = function() self:ApplySettings() end,
  })
  return {
    type = "group",
    name = "Player Buffs",
    args = {
      addon = Addon:GetChildAddonControl("PleebUI_PlayerBuffs"),
      general = ns.OptionsUtil.InlineGroup("Player buffs", 10, {
        enabled = options:Toggle("enabled", {
          name = isForever and "Skin Blizzard buffs and debuffs" or "Enable buffs and debuffs",
          desc = isForever and "Style your player auras. Move or resize the frames in PleebUI Edit Mode (/pe)."
            or "Replaces Blizzard's buffs and debuffs. When turned off, Blizzard's return at your next buff change.",
          order = 10,
        }),
      }),
      buffs = BuildAuraOptions("buffs", "Buffs", 20),
      debuffs = BuildAuraOptions("debuffs", "Debuffs", 30),
    },
  }
end
PlayerBuffs.GetOptions = P:Def("GetOptions", PlayerBuffs.GetOptions)

function PlayerBuffs:OnInitialize()
  self:GetSettings()
  Addon:RegisterOptionsSection("PLAYER_BUFFS", function()
    return PlayerBuffs
  end, 32, "Player Buffs", nil, {
    preview = false,
  })
end

function PlayerBuffs:ApplySettings(flags)
  if flags and not (flags.playerBuffs or flags.playerBuffsStyle or flags.profile or flags.theme or flags.fonts) then
    return
  end
  if self.worldEntered then ns.JobQueue:Request(self, "ApplyRuntimeSettings") end
end

-- Blizzard has placed its own frames by now, and their position is the default for ours.
function PlayerBuffs:OnWorldEntered()
  self:UnregisterEvent("PLAYER_ENTERING_WORLD")
  self.worldEntered = true
  self:ApplyRuntimeSettings()
end

function PlayerBuffs:OnEnable()
  if self.worldEntered then
    self:ApplyRuntimeSettings()
  else
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnWorldEntered")
  end
end

function PlayerBuffs:OnDisable()
  self:ApplyRuntimeSettings()
end
