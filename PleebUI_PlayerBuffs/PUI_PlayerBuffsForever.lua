local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local Addon = ns.Addon

local PlayerBuffs = Addon:NewModule("PlayerBuffs", "NumyAceEvent-3.0")
ns.Modules.PlayerBuffs = PlayerBuffs


local P = select(1, ns.Pleebug:DropIn(PlayerBuffs, { name = "Modules.PlayerBuffs" }))


local Theme = ns.Theme
local HUD = ns.BlizzardHUD
local DEFAULTS = ns.PlayerBuffsDefaults
local PLAYER_BUFFS_DEFAULTS_VERSION = 2
local ICON_CROP = 0.07

local auraFonts = {
  buffs = CreateFont("PUI_PlayerBuffFont"),
  debuffs = CreateFont("PUI_PlayerDebuffFont"),
}
local auraButtons
local debuffDisplay = AuraUtil.GetDebuffDisplayInfoTable()
local debuffBorderColors = {}
for _, info in pairs(debuffDisplay) do
  debuffBorderColors[info.basicAtlas] = info.color
  if info.dispelAtlas then debuffBorderColors[info.dispelAtlas] = info.color end
end
local defaultDebuffColor = debuffDisplay.None.color

local function TintDebuffBorder(appearance, atlas)
  local edges = appearance.borderEdges
  if not edges then return end

  local color = defaultDebuffColor
  if not issecretvalue(atlas) then color = debuffBorderColors[atlas] or color end
  if appearance.borderColor == color then return end
  appearance.borderColor = color

  local r, g, b = color:GetRGB()
  for _, edge in pairs(edges) do edge:SetVertexColor(r, g, b) end
end

local function CopyTable(src)
  local out = {}

  for k, v in pairs(src) do
    if type(v) == "table" then
      out[k] = CopyTable(v)
    else
      out[k] = v
    end
  end

  return out
end

local function MergeDefaults(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then
        dst[k] = {}
      end
      MergeDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

local function Clamp(value, minValue, maxValue)
  value = tonumber(value) or minValue

  if value < minValue then
    return minValue
  end

  if value > maxValue then
    return maxValue
  end

  return value
end

local function GetProfileDB()
  local profile = Addon.db.profile

  if type(profile.playerBuffs) ~= "table" then
    profile.playerBuffs = CopyTable(DEFAULTS)
  end

  local db = profile.playerBuffs

  if db.__puiDefaultsVersion ~= PLAYER_BUFFS_DEFAULTS_VERSION then
    for _, kind in ipairs({ "buffs", "debuffs" }) do
      if type(db[kind]) ~= "table" then db[kind] = {} end
      for _, key in ipairs({ "textSize", "fontOutline", "borderSize" }) do
        if db[kind][key] == nil then db[kind][key] = db[key] end
      end
    end
    db.textSize, db.fontOutline, db.borderSize = nil, nil, nil
    MergeDefaults(db, DEFAULTS)
    db.__puiDefaultsVersion = PLAYER_BUFFS_DEFAULTS_VERSION
  end

  return db
end

local function GetAuraFrameDB(db, kind)
  kind = kind == "debuffs" and "debuffs" or "buffs"

  local frameDB = db[kind]
  if type(frameDB) ~= "table" then
    frameDB = CopyTable(DEFAULTS[kind])
    db[kind] = frameDB
  end

  return frameDB
end

local function CaptureAuraButtons(frame, kind)
  local font = auraFonts[kind]
  for _, button in ipairs(frame.auraFrames) do
    if button.Count then
      local duration = button.Duration
      local appearance = {
        button = button,
        kind = kind,
      }
      auraButtons[#auraButtons + 1] = appearance

      if kind == "debuffs" then
        hooksecurefunc(button.DebuffBorder, "SetAtlas", function(_, atlas)
          TintDebuffBorder(appearance, atlas)
        end)
      end

      -- Blizzard reapplies the duration font when creating Edit Mode samples.
      hooksecurefunc(duration, "SetFontObject", function(region, newFont)
        if PlayerBuffs.skinEnabled and not issecretvalue(newFont) and newFont ~= font then
          appearance.durationFont = newFont
          region:SetFontObject(font)
        end
      end)
    end
  end
end

function PlayerBuffs:RefreshFonts()
  if not self.skinEnabled then
    return
  end

  local colors = Theme.GetColors()
  for kind, font in pairs(auraFonts) do
    local db = GetAuraFrameDB(self.db, kind)
    local path = ns.OptionsUtil.FetchFontPath(db.font, db.font == nil)
    local size = Theme.ResolveFontSize(Clamp(db.textSize, 8, 32), "playerBuffs")
    local flags = Theme.NormalizeOutlineFlags(db.fontOutline or "OUTLINE") or "OUTLINE"
    local color = db.textColor or colors.text

    Theme.SetRuntimeFont(font, path, size, flags)
    font:SetTextColor(color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1)
    font:SetShadowColor(0, 0, 0, 0.9)
    font:SetShadowOffset(1, -1)
  end
end

function PlayerBuffs:ApplySettings(flags)
  if flags and not (flags.playerBuffs or flags.playerBuffsStyle or flags.profile or flags.theme or flags.fonts) then
    return
  end

  self.db = GetProfileDB()
  local enabled = self.skinActive and self.db.enabled ~= false
  if not enabled and not self.skinEnabled then
    return
  end

  if InCombatLockdown() then
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "ApplyAfterCombat")
    return
  end

  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  local wasEnabled = self.skinEnabled
  self.skinEnabled = enabled

  if not enabled then
    for _, appearance in ipairs(auraButtons) do
      local button = appearance.button
      button.Icon:SetTexCoord(0, 1, 0, 1)
      button.Count:SetFontObject(appearance.countFont)
      button.Duration:SetFontObject(appearance.durationFont)
      if appearance.kind == "debuffs" then
        appearance.borderEdges = nil
        button.DebuffBorder:SetAlpha(1)
      end
      ns.IconSkin.ApplySimpleBorder(button.Icon, 0)
    end
    return
  end

  if not auraButtons then
    auraButtons = {}
    CaptureAuraButtons(BuffFrame, "buffs")
    CaptureAuraButtons(BuffFrame.ConsolidatedBuffs.Tooltip.Auras, "buffs")
    CaptureAuraButtons(DebuffFrame, "debuffs")
  end

  self:RefreshFonts()
  local pixel = ns.Pixel.GetOnePixel()
  local buffBorder = ns.Pixel.Round(Clamp(self.db.buffs.borderSize, 0, 8) * pixel)
  local debuffBorder = ns.Pixel.Round(Clamp(self.db.debuffs.borderSize, 0, 8) * pixel)
  local border = Theme.GetColors().border
  for _, appearance in ipairs(auraButtons) do
    local button = appearance.button
    local font = auraFonts[appearance.kind]
    if not wasEnabled then
      appearance.countFont = button.Count:GetFontObject()
      appearance.durationFont = button.Duration:GetFontObject()
    end
    button.Icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
    button.Count:SetFontObject(font)
    button.Duration:SetFontObject(font)
    if appearance.kind == "debuffs" then
      -- Blizzard's atlas selection supplies the color without reading aura data.
      button.DebuffBorder:SetAlpha(0)
      appearance.borderEdges = ns.IconSkin.ApplySimpleBorder(button.Icon, debuffBorder)
      appearance.borderColor = nil
      TintDebuffBorder(appearance, button.DebuffBorder:GetAtlas())
    else
      ns.IconSkin.ApplySimpleBorder(button.Icon, buffBorder, border)
    end
  end
end

function PlayerBuffs:ApplyAfterCombat()
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  self:ApplySettings()
end

function PlayerBuffs:GetOptions()
  local function GetValue(info)
    return GetProfileDB()[info[#info]]
  end

  local function BuildAuraOptions(kind, name, order)
    local moverKey = kind == "debuffs" and "PlayerDebuffs" or "PlayerBuffs"
    local function GetValue(info)
      return GetAuraFrameDB(GetProfileDB(), kind)[info[#info]]
    end
    local function SetValue(info, value)
      GetAuraFrameDB(GetProfileDB(), kind)[info[#info]] = value
      self:ApplySettings({ playerBuffsStyle = true })
    end
    return {
      type = "group", name = name, order = order, inline = true,
      arg = { puiExplicit = true },
      args = {
        frameScale = {
          type = "range", name = "Frame size (%)", order = 10, width = "relative", relWidth = 1 / 3,
          min = 75, max = HUD.GetMaxScalePercent(moverKey), step = 5,
          get = function() return HUD.GetScale(moverKey) * 100 end,
          set = function(_, value) HUD.SetScale(moverKey, value / 100) end,
        },
        borderSize = {
          type = "range", name = "Border thickness", order = 20, width = "relative", relWidth = 1 / 3,
          desc = kind == "debuffs" and "Uses Blizzard's debuff-type colors. Zero hides the border."
            or "Uses the UI theme border color. Zero hides the border.",
          min = 0, max = 8, step = 1, get = GetValue, set = SetValue,
        },
        textSize = {
          type = "range", name = "Font size", order = 30, width = "relative", relWidth = 1 / 3,
          min = 8, max = 32, step = 1,
          arg = { puiRefreshOnRelease = true },
          get = GetValue, set = SetValue,
        },
        font = {
          type = "select", name = "Font", order = 40, width = "relative", relWidth = 1 / 2, dialogControl = "LSM30_Font",
          values = function() return ns.OptionsUtil.BuildFontValues(true) end,
          get = function() return GetAuraFrameDB(GetProfileDB(), kind).font or ns.FontDropdown.STANDARD_FONT_KEY end,
          set = function(_, value)
            GetAuraFrameDB(GetProfileDB(), kind).font = value ~= ns.FontDropdown.STANDARD_FONT_KEY and value or nil
            self:ApplySettings({ playerBuffsStyle = true })
          end,
        },
        useThemeTextColor = {
          type = "toggle", name = "Use theme stack color", order = 60, width = "relative", relWidth = 1 / 2,
          desc = "Follow the UI theme color for stack counts. Blizzard colors the timers.",
          get = function()
            return GetAuraFrameDB(GetProfileDB(), kind).textColor == nil
          end,
          set = function(_, value)
            local frameDB = GetAuraFrameDB(GetProfileDB(), kind)
            if value then
              frameDB.textColor = nil
            else
              frameDB.textColor = CopyTable(Theme.GetColors().text)
            end
            self:ApplySettings({ playerBuffsStyle = true })
          end,
        },
        textColor = {
          type = "color", name = "Stack color", order = 70, width = "relative", relWidth = 1 / 2, hasAlpha = true,
          arg = { puiDisabledReason = "Turn off Use theme stack color to choose a custom color." },
          disabled = function()
            return GetAuraFrameDB(GetProfileDB(), kind).textColor == nil
          end,
          get = function()
            local color = GetAuraFrameDB(GetProfileDB(), kind).textColor or Theme.GetColors().text
            return color[1], color[2], color[3], color[4] or 1
          end,
          set = function(_, r, g, b, a)
            GetAuraFrameDB(GetProfileDB(), kind).textColor = { r, g, b, a }
            self:ApplySettings({ playerBuffsStyle = true })
          end,
        },
        fontOutline = {
          type = "select", name = "Outline", order = 50, width = "relative", relWidth = 1 / 2,
          values = Theme.GetOutlineList(), get = GetValue, set = SetValue,
        },
      },
    }
  end

  return {
    type = "group",
    name = "Player Buffs",
    args = {
      addon = Addon:GetChildAddonControl("PleebUI_PlayerBuffs"),
      general = {
        type = "group",
        name = "Player buffs",
        order = 10,
        inline = true,
        args = {
          enabled = {
            type = "toggle",
            name = "Skin Blizzard buffs and debuffs",
            desc = "Style your player auras. Move or resize the frames in PleebUI Edit Mode (/pe).",
            order = 10,
            get = GetValue,
            set = function(_, value)
              GetProfileDB().enabled = value
              self:ApplySettings()
            end,
          },
        },
      },
      buffs = BuildAuraOptions("buffs", "Buffs", 20),
      debuffs = BuildAuraOptions("debuffs", "Debuffs", 30),
    },
  }
end

function PlayerBuffs:OnInitialize()
  self.db = GetProfileDB()
  Addon:RegisterOptionsSection("PLAYER_BUFFS", function()
    return PlayerBuffs
  end, 32, "Player Buffs", nil, {
    preview = false,
  })
end

function PlayerBuffs:OnEnable()
  self.skinActive = true
  self:ApplySettings()
end

function PlayerBuffs:OnDisable()
  self.skinActive = false
  self:ApplySettings()
end

CopyTable = P:Def("CopyTable", CopyTable)
MergeDefaults = P:Def("MergeDefaults", MergeDefaults)
Clamp = P:Def("Clamp", Clamp)
GetProfileDB = P:Def("GetProfileDB", GetProfileDB)
GetAuraFrameDB = P:Def("GetAuraFrameDB", GetAuraFrameDB)
TintDebuffBorder = P:Def("TintDebuffBorder", TintDebuffBorder)
CaptureAuraButtons = P:Def("CaptureAuraButtons", CaptureAuraButtons)
PlayerBuffs.RefreshFonts = P:Def("PlayerBuffs.RefreshFonts", PlayerBuffs.RefreshFonts)
PlayerBuffs.ApplySettings = P:Def("PlayerBuffs.ApplySettings", PlayerBuffs.ApplySettings)
PlayerBuffs.ApplyAfterCombat = P:Def("PlayerBuffs.ApplyAfterCombat", PlayerBuffs.ApplyAfterCombat)
PlayerBuffs.GetOptions = P:Def("PlayerBuffs.GetOptions", PlayerBuffs.GetOptions)
PlayerBuffs.OnInitialize = P:Def("PlayerBuffs.OnInitialize", PlayerBuffs.OnInitialize)
PlayerBuffs.OnEnable = P:Def("PlayerBuffs.OnEnable", PlayerBuffs.OnEnable)
PlayerBuffs.OnDisable = P:Def("PlayerBuffs.OnDisable", PlayerBuffs.OnDisable)
