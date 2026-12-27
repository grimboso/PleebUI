-- File: PUI_PCM_Config.lua
local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Config = {}
ns.PCMConfig = Config

local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local OptionsUtil = ns.OptionsUtil
local Glow = ns.Glow
local Clamp = ns.Util.Clamp
local IconSettings = ns.PCMIconSettings
local DB = ns.PCM_DBExports
local P = ns.Pleebug:DropIn(Addon, { name = "PCM", bucket = "Config" })

-- Let AceConfigDialog finish its execute callback before replacing its controls.
local function _PCM_NavigateAfterAceExecute(path)
  local optionsFrame = Addon._OptionsWindow
  C_Timer.After(0, function()
    if optionsFrame and optionsFrame:IsShown() then
      Addon:OpenOptions(path, false, true)
    end
  end)
end

local function _PCM_RefreshPreview()
  ns.PCMPreview.Refresh()
end

local function _PCM_ConfigRefreshViewers(viewerKey, opts, refreshMode)
  opts = opts or {}

  if opts.requireReload then
    if opts.markReload then
      opts.markReload()
    end
    if opts.previewRefresh then
      opts.previewRefresh()
    end
    return
  end

  if not ns.PCM_IsModuleEnabledFast() then
    return
  end

  Cooldowns._InvalidateViewerRuleSettingCache(viewerKey)
  Cooldowns._PrimeViewerCountCache()

  if refreshMode == "layout" and viewerKey then
    Cooldowns:_RequestViewerRefresh("layout", viewerKey)
  elseif opts.borderOnly then
    Cooldowns._RefreshViewerBordersOnly(viewerKey)
  elseif opts.fontOnly and viewerKey then
    Cooldowns._RefreshViewerFontsOnly(viewerKey)
  elseif viewerKey then
    Cooldowns:_RequestViewerRefresh("all", viewerKey)
  else
    Cooldowns:_RequestViewerRefresh("all")
  end

  if opts.previewRefresh then
    opts.previewRefresh()
  end
end

local function GetViewerBorderDB(cm, viewerKey)
  cm.borders.viewer.viewers = cm.borders.viewer.viewers or {}

  local viewers = cm.borders.viewer.viewers
  local border = viewers[viewerKey]
  if not border then
    border = {
      enabled = true,
      thickness = 2,
      color = { 0.20, 0.20, 0.24, 1.00 },
    }
    viewers[viewerKey] = border
  end
  if border.thickness == nil then
    border.thickness = 2
  end

  return border
end

local function GetViewerIconSize(cm, viewerKey)
  return cm.style.viewerSizes[viewerKey] or cm.style.iconSize
end

local function GetViewerIconSpacing(cm, viewerKey)
  return cm.style.viewerSpacing[viewerKey] or cm.style.iconSpacing
end

local function SetViewerFixedWidth(cm, viewerKey, width)
  cm.style.viewerFixedWidth[viewerKey] = Clamp(width, 1, 1000)
end

local function GetViewerIconsPerRow(cm, viewerKey)
  return Clamp(cm.style.viewerColumns[viewerKey], 0, 40)
end

local function SetViewerIconsPerRow(cm, viewerKey, v)
  cm.style.viewerColumns[viewerKey] = Clamp(v, 0, 40)
end

local function GetViewerFontConfig(viewerKey)
  local viewers = Cooldowns._GetFontDB().viewers
  viewers[viewerKey] = viewers[viewerKey] or {}

  local fonts = viewers[viewerKey]
  fonts.cooldown = fonts.cooldown or {}
  fonts.charge = fonts.charge or {}
  return fonts
end

-- field is auraGlow, readyGlow or cooldownGlow.
local function _PCM_AddIconGlowDesignOptions(args, entry, field, order, Refresh)
  Glow.AddDesignOptions(args, field, order, {
    GetStyle = function()
      if field == "auraGlow"
        and (entry.hideAura == true or entry.settingsFamily ~= "buff" and entry.hasAura ~= true)
      then
        return "NONE"
      end
      return IconSettings:GetField(entry, "appearance", field .. "Style") or "NONE"
    end,
    GetDesign = function() return IconSettings:GetField(entry, "appearance", field .. "Design") end,
    SetDesign = function(design)
      IconSettings:SetField(entry, "appearance", field .. "Design", design)
      Refresh()
    end,
    GetColor = function() return IconSettings:GetField(entry, "appearance", field .. "Color") or { 1, 1, 1, 1 } end,
    SetColor = function(color)
      IconSettings:SetField(entry, "appearance", field .. "Color", color)
      Refresh()
    end,
  })
end

local function _PCM_GetIconGlowStyle(entry, field)
  return Glow.ResolveStyle(
    IconSettings:GetField(entry, "appearance", field .. "Style") or "NONE",
    IconSettings:GetField(entry, "appearance", field .. "Design")
  )
end

local function _PCM_SetIconGlowStyle(entry, field, value)
  local style, design = Glow.StoreStyle(value, IconSettings:GetField(entry, "appearance", field .. "Design"))
  IconSettings:SetField(entry, "appearance", field .. "Design", design)
  IconSettings:SetField(entry, "appearance", field .. "Style", style ~= "NONE" and style or nil)
end

local function _PCM_IsIconGlowColorDisabled(entry, field)
  local style = IconSettings:GetField(entry, "appearance", field .. "Style")
  return style == nil or Glow.UsesBlizzardColor(style, IconSettings:GetField(entry, "appearance", field .. "Design"))
end

local ICON_INHERIT = "__INHERIT"
local ICON_SETTING_SOURCES = {
  EssentialCooldownViewer = "Essential",
  UtilityCooldownViewer = "Utility",
  BuffIconCooldownViewer = "Buff Icons",
  BuffBarCooldownViewer = "Buff Bars",
}

local function _PCM_GetIconOutlineValues(viewerKey)
  local values = {}
  for key, label in pairs(OptionsUtil.BuildOutlineValues(false)) do
    values[key] = label
  end
  values[ICON_INHERIT] = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings"
  return values
end

local function _PCM_GetIconTriState(value, trueKey, falseKey)
  if value == nil then
    return ICON_INHERIT
  end
  return value == true and trueKey or falseKey
end

local function _PCM_SetIconTriState(entry, section, field, value, trueKey)
  if value == ICON_INHERIT then
    IconSettings:SetField(entry, section, field, nil)
  else
    IconSettings:SetField(entry, section, field, value == trueKey)
  end
end

local function _PCM_AddRefreshGlowOptions(args, order, context)
  context.name = "Refresh window glow"
  context.desc = "Glow when the buff or debuff can be refreshed without losing time. Not every aura has a refresh window."
  context.colorName = "Refresh glow color"
  context.defaultStyle = "NONE"
  context.defaultColor = Glow.REFRESH_COLOR
  Glow.AddOptions(args, "refreshGlow", order, context)
end

local function _PCM_AddCueGlowOptions(args, order, context)
  context.name = "Buff glow style"
  context.colorName = "Buff glow color"
  context.defaultStyle = "PROC"
  context.defaultColor = Glow.PROC_COLOR
  Glow.AddOptions(args, "cueGlow", order, context)
end

local function _PCM_AddViewerRefreshGlowOptions(args, viewerKey, order)
  local shared = DB.GetViewerRefreshGlowDB(viewerKey)
  _PCM_AddRefreshGlowOptions(args, order, {
    Get = function(key) return shared[key] end,
    Set = function(key, value) shared[key] = value end,
    Refresh = function() Cooldowns:RefreshIndividualIconSettings(viewerKey) end,
    IsHidden = function() return false end,
  })
end

local function _PCM_AddViewerCueGlowOptions(args, viewerKey, order)
  local shared = DB.GetViewerCueGlowDB(viewerKey)
  _PCM_AddCueGlowOptions(args, order, {
    desc = "Look of the glow that shows while you have a chosen buff. Choose the buff in the settings of each icon or bar.",
    Get = function(key) return shared[key] end,
    Set = function(key, value) shared[key] = value end,
    Refresh = function() Cooldowns:RefreshIndividualIconSettings(viewerKey) end,
    IsHidden = function() return false end,
  })
end

local function _PCM_AddIconRefreshGlowOptions(args, viewerKey, entry, order, Refresh)
  _PCM_AddRefreshGlowOptions(args, order, {
    shared = DB.GetViewerRefreshGlowDB(viewerKey),
    sharedLabel = "Use " .. ICON_SETTING_SOURCES[viewerKey] .. " settings",
    Get = function(key) return IconSettings:GetField(entry, "appearance", key) end,
    Set = function(key, value) IconSettings:SetField(entry, "appearance", key, value) end,
    Refresh = Refresh,
    IsHidden = function()
      return entry.hideAura == true or entry.settingsFamily ~= "buff" and entry.hasAura ~= true
    end,
  })
end

_PCM_RefreshPreview = P:Def('_PCM_RefreshPreview', _PCM_RefreshPreview)
_PCM_ConfigRefreshViewers = P:Def('_PCM_ConfigRefreshViewers', _PCM_ConfigRefreshViewers)
GetViewerBorderDB = P:Def('GetViewerBorderDB', GetViewerBorderDB)
GetViewerIconSize = P:Def('GetViewerIconSize', GetViewerIconSize)
GetViewerIconSpacing = P:Def('GetViewerIconSpacing', GetViewerIconSpacing)
SetViewerFixedWidth = P:Def('SetViewerFixedWidth', SetViewerFixedWidth)
GetViewerIconsPerRow = P:Def('GetViewerIconsPerRow', GetViewerIconsPerRow)
SetViewerIconsPerRow = P:Def('SetViewerIconsPerRow', SetViewerIconsPerRow)
GetViewerFontConfig = P:Def('GetViewerFontConfig', GetViewerFontConfig)
_PCM_GetIconOutlineValues = P:Def('_PCM_GetIconOutlineValues', _PCM_GetIconOutlineValues)
_PCM_GetIconTriState = P:Def('_PCM_GetIconTriState', _PCM_GetIconTriState)
_PCM_SetIconTriState = P:Def('_PCM_SetIconTriState', _PCM_SetIconTriState)

Config.NavigateAfterAceExecute = _PCM_NavigateAfterAceExecute
Config.RefreshPreview = _PCM_RefreshPreview
Config.ConfigRefreshViewers = _PCM_ConfigRefreshViewers
Config.GetViewerBorderDB = GetViewerBorderDB
Config.GetViewerIconSize = GetViewerIconSize
Config.GetViewerIconSpacing = GetViewerIconSpacing
Config.SetViewerFixedWidth = SetViewerFixedWidth
Config.GetViewerIconsPerRow = GetViewerIconsPerRow
Config.SetViewerIconsPerRow = SetViewerIconsPerRow
Config.GetViewerFontConfig = GetViewerFontConfig
Config.AddIconGlowDesignOptions = _PCM_AddIconGlowDesignOptions
Config.GetIconGlowStyle = _PCM_GetIconGlowStyle
Config.SetIconGlowStyle = _PCM_SetIconGlowStyle
Config.IsIconGlowColorDisabled = _PCM_IsIconGlowColorDisabled
Config.ICON_INHERIT = ICON_INHERIT
Config.ICON_SETTING_SOURCES = ICON_SETTING_SOURCES
Config.GetIconOutlineValues = _PCM_GetIconOutlineValues
Config.GetIconTriState = _PCM_GetIconTriState
Config.SetIconTriState = _PCM_SetIconTriState
Config.AddRefreshGlowOptions = _PCM_AddRefreshGlowOptions
Config.AddCueGlowOptions = _PCM_AddCueGlowOptions
Config.AddViewerRefreshGlowOptions = _PCM_AddViewerRefreshGlowOptions
Config.AddViewerCueGlowOptions = _PCM_AddViewerCueGlowOptions
Config.AddIconRefreshGlowOptions = _PCM_AddIconRefreshGlowOptions
