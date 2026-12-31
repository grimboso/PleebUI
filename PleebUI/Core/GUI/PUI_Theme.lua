local ADDON_NAME, ns = ...
local ThemeShared = {}
ns.ThemeShared = ThemeShared
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local Addon = ns.Addon
local LSM = ns.LSM
local Theme = {
  WidgetSkins = {},
}
ns.Theme = Theme

do
  local function RegisterPleebUIFontAssets()

    local base = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\Fonts\\"

    local fonts = {
      ["Accidental Presidency"]       = base .. "Accidental Presidency.ttf",
      ["ActionMan"]                   = base .. "ActionMan.ttf",
      ["Arheiuhk Bd"]                 = base .. "ActionMan.ttf",
      ["Carlito Regular"]             = base .. "Carlito-Regular.ttf",
      ["ContinuumMedium"]             = base .. "ContinuumMedium.ttf",
      ["DieDieDie"]                   = base .. "DieDieDie.ttf",
      ["ElMessiri Variable"]          = base .. "ElMessiri-VariableFont_wght.ttf",
      ["Expressway"]                  = base .. "Expressway.ttf",
      ["FiraMono Medium"]             = base .. "FiraMono-Medium.ttf",
      ["FiraSans Heavy"]              = base .. "FiraSans-Heavy.ttf",
      ["FiraSans Medium"]             = base .. "FiraSans-Medium.ttf",
      ["FiraSansCond Heavy"]          = base .. "FiraSansCondensed-Heavy.ttf",
      ["FiraSansCond Medium"]         = base .. "FiraSansCondensed-Medium.ttf",
      ["PleebUI"]                     = base .. "FiraSans-Heavy.ttf",
      ["FORCED SQUARE"]               = base .. "FORCED SQUARE.ttf",
      ["FRIZQT"]                      = base .. "Expressway.ttf",
      ["Gotham Narrow Ultra"]         = base .. "gotham_narrow_ultra.ttf",
      ["HARRYP"]                      = base .. "HARRYP__.TTF",
      ["Homespun"]                    = base .. "Homespun.ttf",
      ["Invisible"]                   = base .. "Invisible.ttf",
      ["Lexend Black"]                = base .. "Lexend-Black.ttf",
      ["Lexend Bold"]                 = base .. "Lexend-Bold.ttf",
      ["Lexend ExtraBold"]            = base .. "Lexend-ExtraBold.ttf",
      ["Lexend ExtraLight"]           = base .. "Lexend-ExtraLight.ttf",
      ["Lexend Light"]                = base .. "Lexend-Light.ttf",
      ["Lexend Medium"]               = base .. "Lexend-Medium.ttf",
      ["Lexend Regular"]              = base .. "Lexend-Regular.ttf",
      ["Lexend SemiBold"]             = base .. "Lexend-SemiBold.ttf",
      ["Lexend Thin"]                 = base .. "Lexend-Thin.ttf",
      ["NotoNaskhArabic Regular"]     = base .. "NotoNaskhArabic-Regular.ttf",
      ["NotoSans Medium"]             = base .. "NotoSans-Medium.otf",
      ["NotoSans Regular"]            = base .. "NotoSans-Regular.otf",
      ["NotoSans SemiCondensed"]      = base .. "NotoSans-SemiCondensed.otf",
      ["Nueva Std Cond"]              = base .. "Nueva Std Cond.ttf",
      ["OpenDyslexic3 Bold"]          = base .. "OpenDyslexic3-Bold.ttf",
      ["OpenDyslexic3 Regular"]       = base .. "OpenDyslexic3-Regular.ttf",
      ["Oswald Regular"]              = base .. "Oswald-Regular.ttf",
      ["PTSansNarrow"]                = base .. "PTSansNarrow.ttf",
      ["PTSansNarrow Bold"]           = base .. "PTSansNarrow-Bold.ttf",
      ["PTSansNarrow Regular"]        = base .. "PTSansNarrow-Regular.ttf",
      ["TrashHand"]                   = base .. "TrashHand.TTF",
      ["Ubuntu Arabic Regular"]       = base .. "Ubuntu Arabic Regular.otf",
      ["Woweucn"]                     = base .. "PTSansNarrow-Bold.ttf",
    }

    for name, path in pairs(fonts) do
      LSM:Register(LSM.MediaType.FONT, name, path)
    end
  end
  RegisterPleebUIFontAssets = PUI_OptionsProfiler:Def("RegisterPleebUIFontAssets", RegisterPleebUIFontAssets)

  RegisterPleebUIFontAssets()
end

Theme.STANDARD_OUTLINE_KEY = "__PUI_STANDARD_OUTLINE__"

Theme.outlineList = {
  [""] = "None",
  OUTLINE = "Outline",
  THICKOUTLINE = "Thick Outline",
  SHADOWOUTLINE = "Shadow + Outline",
  SHADOWTHICKOUTLINE = "Shadow + Thick Outline",
}

function Theme.GetOutlineList()
  return Theme.outlineList
end
Theme.GetOutlineList = PUI_OptionsProfiler:Def("Theme.GetOutlineList", Theme.GetOutlineList)

function Theme.NormalizeOutlineFlags(flags)
  if flags == nil then
    return nil
  end

  if flags == "NONE" or flags == "" then
    return ""
  end

  if Theme.outlineList[flags] then
    return flags
  end

  local value = tostring(flags):upper()
  local wantShadow = value:find("^SHADOW") ~= nil
  local base = value:find("THICKOUTLINE") and "THICKOUTLINE" or "OUTLINE"

  if wantShadow then
    return base == "THICKOUTLINE" and "SHADOWTHICKOUTLINE" or "SHADOWOUTLINE"
  end

  return base
end
Theme.NormalizeOutlineFlags = PUI_OptionsProfiler:Def("Theme.NormalizeOutlineFlags", Theme.NormalizeOutlineFlags)

do
  local function RegisterPleebUIStatusbarAssets()
    local baseStatusbars = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\Statusbars\\"

    local bars = {
      ["PUI: Arcane Power"] = baseStatusbars .. "PUI_ArcanePower.tga",
      ["PUI: Chi"] = baseStatusbars .. "PUI_Chi.tga",
      ["PUI: Combo Points"] = baseStatusbars .. "PUI_ComboPoint.tga",
      ["PUI: Runes Blood"] = baseStatusbars .. "PUI_RunesBlood.tga",
      ["PUI: Runes Frost"] = baseStatusbars .. "PUI_RunesFrost.tga",
      ["PUI: Runes Unholy"] = baseStatusbars .. "PUI_RunesUnholy.tga",
      ["PUI: Mana"] = baseStatusbars .. "PUI_Mana.tga",
      ["PUI: Runic"] = baseStatusbars .. "PUI_Runic.tga",
      ["PUI: Focus"] = baseStatusbars .. "PUI_Focus.tga",
      ["Pleebar"] = baseStatusbars .. "Pleebar.tga",
      ["PUI Stripes"] = baseStatusbars .. "Stripes.png",
      ["PUI Thin Stripes"] = baseStatusbars .. "ThinStripes.png",
    }

    for name, path in pairs(bars) do
      LSM:Register(LSM.MediaType.STATUSBAR, name, path)
    end
  end
  RegisterPleebUIStatusbarAssets = PUI_OptionsProfiler:Def("RegisterPleebUIStatusbarAssets", RegisterPleebUIStatusbarAssets)

  RegisterPleebUIStatusbarAssets()
end

Theme.FontRoles = {
  title = {
    size    = 18,
    outline = "OUTLINE",
  },
  nav = {
    size    = 12,
    outline = "OUTLINE",
  },
  header = {
    size    = 14,
    outline = "OUTLINE",
  },
  section = {
    size    = 13,
    outline = "OUTLINE",
  },
  body = {
    size    = 12,
    outline = nil,
  },
  button = {
    size    = 12,
    outline = "OUTLINE",
  },
  checkbox = {
    size    = 12,
    outline = nil,
  },
  tab = {
    size    = 12,
    outline = "OUTLINE",
  },
  cooldown = {
    size    = 12,
    outline = "OUTLINE",
  },
  tiny = {
    size    = 10,
    outline = nil,
  },
}

function Theme.GetFont()
  return Addon:GetMediaDB().iconTextGlobalFont
end
Theme.GetFont = PUI_OptionsProfiler:Def("Theme.GetFont", Theme.GetFont)

function Theme.GetFontRoleInfo(role)
  return Theme.FontRoles[role]
end
Theme.GetFontRoleInfo = PUI_OptionsProfiler:Def("Theme.GetFontRoleInfo", Theme.GetFontRoleInfo)

Theme.OptionsFontRoles = {
  body = { name = "Body and controls", font = "FiraSans Medium", size = 14, outline = "OUTLINE", shadow = false, fontSlug = false },
  title = { name = "Titles", font = "FiraSans Heavy", size = 18, outline = "OUTLINE", shadow = false, fontSlug = false },
  header = { name = "Group headings", font = "FiraSans Heavy", size = 16, outline = "OUTLINE", shadow = false, fontSlug = false },
  nav = { name = "Navigation and trees", font = "FiraSans Medium", size = 14, outline = "OUTLINE", shadow = false, fontSlug = false },
  tab = { name = "Tabs", font = "FiraSans Medium", size = 14, outline = "OUTLINE", shadow = false, fontSlug = false },
  button = { name = "Buttons", font = "FiraSans Medium", size = 14, outline = "OUTLINE", shadow = false, fontSlug = false },
  tiny = { name = "Small text", font = "FiraSans Medium", size = 12, outline = "OUTLINE", shadow = false, fontSlug = false },
}
Theme.OptionsFontRoleOrder = { "body", "title", "header", "nav", "tab", "button", "tiny" }

local OPTIONS_FONT_ROLE_ALIASES = { label = "body", checkbox = "body", section = "header", cooldown = "body" }

function Theme.GetOptionsFontSettings(role)
  role = OPTIONS_FONT_ROLE_ALIASES[role] or role
  local fonts = Addon:GetOptionsDB().optionsFonts
  return fonts and fonts[role] or Theme.OptionsFontRoles[role]
end
Theme.GetOptionsFontSettings = PUI_OptionsProfiler:Def("Theme.GetOptionsFontSettings", Theme.GetOptionsFontSettings)

Theme.DefaultColors = {
  background = { 0.12, 0.12, 0.16, 0.92 },
  control    = { 0.070, 0.070, 0.090, 0.96 },
  controlBorder = { 1.00, 1.00, 1.00, 0.40 },
  accent     = { 0.20, 0.65, 1.00, 1.00 },
  border     = { 1.00, 1.00, 1.00, 0.08 },
  text       = { 0.96, 0.96, 0.96, 1.00 },

  borderSize = 1,
}

local CopyColor = ns.Util.CopyColor

local function _PUI_CopyColorWithAlpha(src, alphaMultiplier)
  return {
    src[1],
    src[2],
    src[3],
    (src[4] or 1) * (alphaMultiplier or 1),
  }
end
_PUI_CopyColorWithAlpha = PUI_OptionsProfiler:Def("_PUI_CopyColorWithAlpha", _PUI_CopyColorWithAlpha)

local function _PUI_BlendControlColor(base, accent, amount)
  return {
    base[1] + (accent[1] - base[1]) * amount,
    base[2] + (accent[2] - base[2]) * amount,
    base[3] + (accent[3] - base[3]) * amount,
    base[4],
  }
end
_PUI_BlendControlColor = PUI_OptionsProfiler:Def("_PUI_BlendControlColor", _PUI_BlendControlColor)

local function _PUI_CopyColors(src)
  local out = {}
  for k, v in pairs(src) do
    out[k] = type(v) == "table" and CopyColor(v) or v
  end
  return out
end
_PUI_CopyColors = PUI_OptionsProfiler:Def("_PUI_CopyColors", _PUI_CopyColors)

local function DeriveControlColors(colors)
  colors.mutedText = _PUI_CopyColorWithAlpha(colors.text, 0.72)
  colors.disabledText = _PUI_CopyColorWithAlpha(colors.text, 0.52)
  colors.disabledControl = _PUI_CopyColorWithAlpha(colors.control, 0.45)
  colors.disabledBorder = _PUI_CopyColorWithAlpha(colors.border, 0.45)
  colors.disabledControlBorder = _PUI_CopyColorWithAlpha(colors.controlBorder, 0.45)
  colors.selection = CopyColor(colors.accent)
  colors.hoverBorder = _PUI_BlendControlColor(colors.controlBorder, colors.accent, 0.35)
  colors.hoverControl = _PUI_BlendControlColor(colors.control, colors.accent, 0.08)
  colors.pressedControl = _PUI_BlendControlColor(colors.control, colors.accent, 0.16)
end
DeriveControlColors = PUI_OptionsProfiler:Def("DeriveControlColors", DeriveControlColors)

-- Direct skin settings only.
local _PUI_ThemeColorsCache
local _PUI_ThemeColorsCacheSignature

function Theme.InvalidateColors()
  _PUI_ThemeColorsCache = nil
  _PUI_ThemeColorsCacheSignature = nil
end
Theme.InvalidateColors = PUI_OptionsProfiler:Def("Theme.InvalidateColors", Theme.InvalidateColors)

function Theme.GetColors()
  local sdb = Addon:GetOptionsDB().skin
  local signature = tostring(sdb)
    .. "|" .. tostring(sdb.backgroundColor)
    .. "|" .. tostring(sdb.controlBgColor)
    .. "|" .. tostring(sdb.accentColor)
    .. "|" .. tostring(sdb.borderColor)
    .. "|" .. tostring(sdb.controlBorderColor)
    .. "|" .. tostring(sdb.textColor)

  if _PUI_ThemeColorsCache and _PUI_ThemeColorsCacheSignature == signature then
    return _PUI_ThemeColorsCache
  end

  local colors = _PUI_CopyColors(Theme.DefaultColors)

  local function ApplyColorOverride(dstKey, srcKey)
    local src = sdb[srcKey]
    if type(src) == "table" then
      colors[dstKey] = CopyColor(src)
    end
  end
  ApplyColorOverride = PUI_OptionsProfiler:DefCallback("Theme.GetColors > ApplyColorOverride", ApplyColorOverride)

  ApplyColorOverride("background", "backgroundColor")
  ApplyColorOverride("control", "controlBgColor")
  ApplyColorOverride("accent", "accentColor")
  ApplyColorOverride("border", "borderColor")
  ApplyColorOverride("controlBorder", "controlBorderColor")
  ApplyColorOverride("text", "textColor")

  DeriveControlColors(colors)

  colors.borderSize = 1

  _PUI_ThemeColorsCache = colors
  _PUI_ThemeColorsCacheSignature = signature

  return colors
end
Theme.GetColors = PUI_OptionsProfiler:Def("Theme.GetColors", Theme.GetColors)

function Theme.GetControlStateColors(disabled, hovered, pressed, active, palette)
  local colors = palette or Theme.GetColors()
  if disabled then
    return colors.disabledControl, colors.disabledControlBorder, colors.disabledText
  end
  if pressed then
    return colors.pressedControl, colors.accent, colors.text
  end
  if active then
    return colors.control, colors.accent, colors.text
  end
  if hovered then
    return colors.hoverControl, colors.hoverBorder, colors.text
  end
  return colors.control, colors.controlBorder, colors.text
end
Theme.GetControlStateColors = PUI_OptionsProfiler:Def("Theme.GetControlStateColors", Theme.GetControlStateColors)

function Theme.GetBarTexture()
  return LSM:Fetch("statusbar", "Pleebar", true)
end
Theme.GetBarTexture = PUI_OptionsProfiler:Def("Theme.GetBarTexture", Theme.GetBarTexture)

Theme.FontSizeOffsetRange = {
  min = -5,
  max = 10,
  step = 1,
}

Theme.FontSizeScopes = {
  { key = "general", label = "General UI" },
  { key = "options", label = "Options" },
  { key = "unitFrames", label = "Unit Frames" },
  { key = "actionBars", label = "Action Bars" },
  { key = "cooldownManager", label = "Cooldown Manager" },
  { key = "resourceDisplay", label = "Resource Display" },
  { key = "playerBuffs", label = "Player Buffs" },
  { key = "minimap", label = "Minimap" },
  { key = "qualityOfLife", label = "Combat Tools and Convenience" },
}

local _PUI_FontSizeOffset = 0
local _PUI_FontSizeScopeEnabled = {
  general = true,
  options = true,
  unitFrames = true,
  actionBars = true,
  cooldownManager = true,
  resourceDisplay = true,
  playerBuffs = true,
  minimap = true,
  qualityOfLife = true,
}

function Theme.RefreshFontSizeOffsetCache()
  local media = Addon:GetMediaDB()
  local range = Theme.FontSizeOffsetRange
  local offset = media.fontSizeOffset

  if offset < range.min then offset = range.min end
  if offset > range.max then offset = range.max end

  _PUI_FontSizeOffset = offset

  local scopes = media.fontSizeScopes
  for index = 1, #Theme.FontSizeScopes do
    local key = Theme.FontSizeScopes[index].key
    _PUI_FontSizeScopeEnabled[key] = scopes[key] ~= false
  end
end
Theme.RefreshFontSizeOffsetCache = PUI_OptionsProfiler:Def("Theme.RefreshFontSizeOffsetCache", Theme.RefreshFontSizeOffsetCache)

function Theme.ResolveFontSize(baseSize, scope)
  local size = tonumber(baseSize) or 12
  if _PUI_FontSizeScopeEnabled[scope or "general"] ~= false then
    size = size + _PUI_FontSizeOffset
  end

  if size < 1 then size = 1 end
  return size
end
Theme.ResolveFontSize = PUI_OptionsProfiler:Def("Theme.ResolveFontSize", Theme.ResolveFontSize)

Theme._AppliedFonts = setmetatable({}, { __mode = "k" })

local function _PUI_GetOptionsFontSizeDelta()
  return Addon:GetOptionsDB().puiOptionsFontSize - 14
end
_PUI_GetOptionsFontSizeDelta = PUI_OptionsProfiler:Def("_PUI_GetOptionsFontSizeDelta", _PUI_GetOptionsFontSizeDelta)

local function GetOptionsOwnedFontSize(role, size)
  local base = Theme.FontRoles[role == "label" and "body" or role].size
  local finalSize = Theme.GetOptionsFontSettings(role).size + ((size or base) - base) + _PUI_GetOptionsFontSizeDelta()

  if finalSize < 6 then finalSize = 6 end
  if finalSize > 72 then finalSize = 72 end

  return finalSize
end
GetOptionsOwnedFontSize = PUI_OptionsProfiler:Def("GetOptionsOwnedFontSize", GetOptionsOwnedFontSize)

local optionsFontMeasure
local optionsFontHeights = {}

function Theme.GetOptionsFontSignature(role, size)
  local settings = Theme.GetOptionsFontSettings(role)
  return table.concat({
    settings.font, settings.outline, tostring(settings.shadow), tostring(settings.fontSlug == true), tostring(settings.size), tostring(size),
    tostring(Addon:GetOptionsDB().optionsFontSlug == true),
    tostring(_PUI_GetOptionsFontSizeDelta()),
    tostring(Theme.ResolveFontSize(12, "options")),
  }, "|")
end
Theme.GetOptionsFontSignature = PUI_OptionsProfiler:Def("Theme.GetOptionsFontSignature", Theme.GetOptionsFontSignature)

function Theme.GetOptionsFontHeight(role, size)
  local key = role .. "|" .. tostring(size)
  local cached = optionsFontHeights[key]
  local settings = Theme.GetOptionsFontSettings(role)
  local optionsFontSlug = Addon:GetOptionsDB().optionsFontSlug == true
  local fontSizeDelta = _PUI_GetOptionsFontSizeDelta()
  local resolvedOptionsFontSize = Theme.ResolveFontSize(12, "options")

  if not cached
    or cached.font ~= settings.font
    or cached.outline ~= settings.outline
    or cached.shadow ~= settings.shadow
    or cached.fontSlug ~= settings.fontSlug
    or cached.size ~= settings.size
    or cached.optionsFontSlug ~= optionsFontSlug
    or cached.fontSizeDelta ~= fontSizeDelta
    or cached.resolvedOptionsFontSize ~= resolvedOptionsFontSize
  then
    if not optionsFontMeasure then
      local frame = CreateFrame("Frame")
      frame:Hide()
      optionsFontMeasure = frame:CreateFontString(nil, "OVERLAY")
      optionsFontMeasure.__puiOptionsFontOwned = true
      optionsFontMeasure:SetWordWrap(false)
    end

    Theme.ApplyFont(optionsFontMeasure, role, size)
    optionsFontMeasure:SetText("Agj0123456789")
    local _, fontSize = optionsFontMeasure:GetFont()
    cached = {
      font = settings.font,
      outline = settings.outline,
      shadow = settings.shadow,
      fontSlug = settings.fontSlug,
      size = settings.size,
      optionsFontSlug = optionsFontSlug,
      fontSizeDelta = fontSizeDelta,
      resolvedOptionsFontSize = resolvedOptionsFontSize,
      height = math.ceil(math.max(fontSize, optionsFontMeasure:GetStringHeight()) + 2),
    }
    optionsFontHeights[key] = cached
  end

  return cached.height
end
Theme.GetOptionsFontHeight = PUI_OptionsProfiler:Def("Theme.GetOptionsFontHeight", Theme.GetOptionsFontHeight)

local runtimeFonts = setmetatable({}, { __mode = "k" })

function Theme.ApplyFont(fs, role, size, outline, scope)
  runtimeFonts[fs] = nil
  local meta = Theme._AppliedFonts[fs]
  if not meta then
    meta = {}
    Theme._AppliedFonts[fs] = meta
  end

  meta.role = role
  meta.size = size
  meta.outline = outline
  meta.scope = scope

  local roleMeta = role == "label" and Theme.FontRoles.body or Theme.FontRoles[role]
  local font = Theme.GetFont()
  local fontSlug = Addon:GetMediaDB().runtimeFontSlug == true
  size = size or roleMeta.size
  outline = outline or roleMeta.outline or "OUTLINE"

  if fs.__puiOptionsFontOwned == true and fs.__puiSkipOptionsGlobalFont ~= true then
    local settings = Theme.GetOptionsFontSettings(role)
    font = settings.font
    size = GetOptionsOwnedFontSize(role, size)
    outline = (settings.shadow and "SHADOW" or "") .. settings.outline
    fontSlug = Addon:GetOptionsDB().optionsFontSlug == true or settings.fontSlug == true
    scope = "options"
  end

  size = Theme.ResolveFontSize(size, scope or "general")
  if size < 6 then size = 6 end
  if size > 72 then size = 72 end

  local style = outline:upper()
  local wantShadow = false

  if style == "NONE" then
    style = ""
  elseif style:find("^SHADOW") then
    wantShadow = true
    style = style:gsub("^SHADOW", "")
    if style == "NONE" then
      style = ""
    end
  end

  if style ~= "" then
    style = style:gsub("MONOCHROME", "")
    style = style:gsub(",,", ",")
    style = style:gsub("^,", "")
    style = style:gsub(",$", "")
  end

  if fontSlug and not style:find("SLUG", 1, true) then style = style == "" and "SLUG" or style .. ", SLUG" end

  fs:SetFont(ns.OptionsUtil.FetchFontPath(font), size, style)

  if fs:GetObjectType() == "FontString" then
    if wantShadow then
      fs:SetShadowColor(0, 0, 0, 1)
      fs:SetShadowOffset(1, -1)
    else
      fs:SetShadowColor(0, 0, 0, 0)
      fs:SetShadowOffset(0, 0)
    end
  end
end
Theme.ApplyFont = PUI_OptionsProfiler:Def("Theme.ApplyFont", Theme.ApplyFont)

-- Settings text in plugin windows. The plugin's size is what the text gets with the default options font size,
-- so its layout still fits, and it grows or shrinks with the options font settings.
function Theme.ApplyPluginOptionsFont(fs, role, size)
  role = OPTIONS_FONT_ROLE_ALIASES[role] or role
  local baseSize = Theme.FontRoles[role].size
  fs.__puiOptionsFontOwned = true
  Theme.ApplyFont(fs, role, (size or baseSize) + baseSize - Theme.OptionsFontRoles[role].size)
end
Theme.ApplyPluginOptionsFont = PUI_OptionsProfiler:Def("Theme.ApplyPluginOptionsFont", Theme.ApplyPluginOptionsFont)

-- The shadow outlines are names of our own: the game gets the plain outline and a shadow.
local function RuntimeFontFlags(flags)
  flags = flags:gsub("^SHADOW", "")
  if Addon:GetMediaDB().runtimeFontSlug == true and not flags:find("SLUG", 1, true) then
    return flags == "" and "SLUG" or flags .. ", SLUG"
  end
  return flags
end
RuntimeFontFlags = PUI_OptionsProfiler:Def("RuntimeFontFlags", RuntimeFontFlags)

local function SetRuntimeShadow(target, font, wantShadow)
  if wantShadow then
    if not font.originalShadow then
      local r, g, b, a = target:GetShadowColor()
      local x, y = target:GetShadowOffset()
      font.originalShadow = canaccessallvalues(r, g, b, a, x, y) and { r, g, b, a, x, y } or { 0, 0, 0, 0, 0, 0 }
    end
    target:SetShadowColor(0, 0, 0, 1)
    target:SetShadowOffset(1, -1)
  elseif font.originalShadow then
    target:SetShadowColor(unpack(font.originalShadow, 1, 4))
    target:SetShadowOffset(unpack(font.originalShadow, 5, 6))
    font.originalShadow = nil
  end
end
SetRuntimeShadow = PUI_OptionsProfiler:Def("SetRuntimeShadow", SetRuntimeShadow)

function Theme.SetRuntimeFont(target, path, size, flags)
  Theme._AppliedFonts[target] = nil
  local font = runtimeFonts[target]
  if not font then
    font = {}
    runtimeFonts[target] = font
  end
  font.path, font.size, font.flags = path, size, flags or ""
  font.appliedFlags = RuntimeFontFlags(font.flags)
  SetRuntimeShadow(target, font, font.flags:find("^SHADOW") ~= nil)
  return target:SetFont(path, size, font.appliedFlags)
end
Theme.SetRuntimeFont = PUI_OptionsProfiler:Def("Theme.SetRuntimeFont", Theme.SetRuntimeFont)

function Theme.GetRuntimeFont(target)
  local path, size, flags = target:GetFont()
  local font = runtimeFonts[target]
  if font and canaccessallvalues(path, size, flags) and path == font.path and flags == font.appliedFlags then
    flags = font.flags
  end
  return path, size, flags
end
Theme.GetRuntimeFont = PUI_OptionsProfiler:Def("Theme.GetRuntimeFont", Theme.GetRuntimeFont)

function Theme.RestoreRuntimeFont(target, path, size, flags)
  local font = runtimeFonts[target]
  if font then
    SetRuntimeShadow(target, font, false)
    runtimeFonts[target] = nil
  end
  target:SetFont(path, size, flags)
end
Theme.RestoreRuntimeFont = PUI_OptionsProfiler:Def("Theme.RestoreRuntimeFont", Theme.RestoreRuntimeFont)

function Theme.RefreshRuntimeFonts()
  for target, font in pairs(runtimeFonts) do
    local canAccess = target:CanBeAccessedInContext()
    if canaccessvalue(canAccess) and canAccess then
      font.appliedFlags = RuntimeFontFlags(font.flags)
      target:SetFont(font.path, font.size, font.appliedFlags)
    end
  end
end
Theme.RefreshRuntimeFonts = PUI_OptionsProfiler:Def("Theme.RefreshRuntimeFonts", Theme.RefreshRuntimeFonts)

function Theme.RefreshAppliedFonts()
  for fs, meta in pairs(Theme._AppliedFonts) do
    Theme.ApplyFont(fs, meta.role, meta.size, meta.outline, meta.scope)
  end
end
Theme.RefreshAppliedFonts = PUI_OptionsProfiler:Def("Theme.RefreshAppliedFonts", Theme.RefreshAppliedFonts)

Theme.iconText = {
  cooldown = {
    size = 16,
    color = { 0.95, 0.95, 0.95, 1.0 },
    shadow = { 0, 0, 0, 0.9, 1, -1 },
    justifyH = "CENTER",
    justifyV = "MIDDLE",
  },
  charge = {
    size = 14,
    color = { 1.0, 1.0, 1.0, 1.0 },
    shadow = { 0, 0, 0, 0.9, 1, -1 },
    justifyH = "CENTER",
    justifyV = "MIDDLE",
  },
  stack = {
    size = 14,
    color = { 1.0, 0.95, 0.6, 1.0 },
    shadow = { 0, 0, 0, 0.9, 1, -1 },
    justifyH = "CENTER",
    justifyV = "MIDDLE",
  },
}

Theme.iconTextGlobal = {
  font = "FiraSans Heavy",
  flags = "OUTLINE",
}

function Theme.GetIconTextGlobal()
  return Theme.iconTextGlobal.font, Theme.iconTextGlobal.flags
end
Theme.GetIconTextGlobal = PUI_OptionsProfiler:Def("Theme.GetIconTextGlobal", Theme.GetIconTextGlobal)

function Theme.SetIconTextGlobalFont(fontKey)
  Theme.iconTextGlobal.font = fontKey
end
Theme.SetIconTextGlobalFont = PUI_OptionsProfiler:Def("Theme.SetIconTextGlobalFont", Theme.SetIconTextGlobalFont)

function Theme.SetIconTextGlobalFlags(flags)
  Theme.iconTextGlobal.flags = Theme.NormalizeOutlineFlags(flags) or "OUTLINE"
end
Theme.SetIconTextGlobalFlags = PUI_OptionsProfiler:Def("Theme.SetIconTextGlobalFlags", Theme.SetIconTextGlobalFlags)

-- Returns the saved outline, STANDARD_OUTLINE_KEY when it follows the global outline, or nil when nothing is saved.
-- Following the global outline is saved under its own key, because an empty outline gets its default back on load.
function Theme.ReadOutline(settings, key)
  if settings[key .. "UseGlobal"] == true then
    return Theme.STANDARD_OUTLINE_KEY
  end
  return Theme.NormalizeOutlineFlags(settings[key])
end
Theme.ReadOutline = PUI_OptionsProfiler:Def("Theme.ReadOutline", Theme.ReadOutline)

function Theme.WriteOutline(settings, key, outline)
  local useGlobal = outline == Theme.STANDARD_OUTLINE_KEY
  settings[key .. "UseGlobal"] = useGlobal or nil
  settings[key] = not useGlobal and Theme.NormalizeOutlineFlags(outline) or nil
end
Theme.WriteOutline = PUI_OptionsProfiler:Def("Theme.WriteOutline", Theme.WriteOutline)

-- Turns the result of ReadOutline into the flags to draw with.
function Theme.ResolveOutline(outline)
  if outline == nil or outline == Theme.STANDARD_OUTLINE_KEY then
    return Theme.iconTextGlobal.flags
  end
  return Theme.NormalizeOutlineFlags(outline)
end
Theme.ResolveOutline = PUI_OptionsProfiler:Def("Theme.ResolveOutline", Theme.ResolveOutline)

function Theme.GetOutlineFlags(settings, key)
  return Theme.ResolveOutline(Theme.ReadOutline(settings, key))
end
Theme.GetOutlineFlags = PUI_OptionsProfiler:Def("Theme.GetOutlineFlags", Theme.GetOutlineFlags)

function Theme.ResolveIconTextRole(role)
  local roleDef = Theme.iconText[role]
  local out = {}
  out.font, out.flags = Theme.GetIconTextGlobal()
  out.size     = roleDef.size
  out.color    = roleDef.color
  out.shadow   = roleDef.shadow
  out.justifyH = roleDef.justifyH
  out.justifyV = roleDef.justifyV

  return out
end
Theme.ResolveIconTextRole = PUI_OptionsProfiler:Def("Theme.ResolveIconTextRole", Theme.ResolveIconTextRole)

Theme.ControlBorderSize = 1

function ns.Theme.GetEdgeSize()
  return 1
end
ns.Theme.GetEdgeSize = PUI_OptionsProfiler:Def("ns.Theme.GetEdgeSize", ns.Theme.GetEdgeSize)

ns.FontDropdown = {
  STANDARD_FONT_KEY = "__PUI_STANDARD_FONT__",
}
Theme.STANDARD_FONT_KEY = ns.FontDropdown.STANDARD_FONT_KEY
local _cache = {}

function Theme.BuildGlobalFontList()
  if _cache.fontsGlobal then
    return _cache.fontsGlobal
  end

  local list = {}
  for _, name in ipairs(LSM:List(LSM.MediaType.FONT)) do
    list[name] = name
  end

  _cache.fontsGlobal = list
  return list
end
Theme.BuildGlobalFontList = PUI_OptionsProfiler:Def("Theme.BuildGlobalFontList", Theme.BuildGlobalFontList)

local function RefreshThemeColors()
  Addon:RefreshOptionsTheme()
  Theme.RefreshExpandCollapseControls()
  Addon:RequestThemeUpdates()
  ns.PublicAPI:_NotifyOptionsThemeChanged()
end
RefreshThemeColors = PUI_OptionsProfiler:Def("RefreshThemeColors", RefreshThemeColors)

local function RefreshGlobalFont()
  Theme.ApplyBlizzardFonts(Addon.db.profile)
  Addon:RefreshIconFonts()
  Addon:RefreshOptionsTheme()
  Theme.RefreshExpandCollapseControls()
  if ns.Modules.PlayerBuffs then
    ns.Modules.PlayerBuffs:ApplySettings({ playerBuffsStyle = true })
  end
end
RefreshGlobalFont = PUI_OptionsProfiler:Def("RefreshGlobalFont", RefreshGlobalFont)

function Theme.GetFontSizeOffset()
  return Addon:GetMediaDB().fontSizeOffset
end
Theme.GetFontSizeOffset = PUI_OptionsProfiler:Def("Theme.GetFontSizeOffset", Theme.GetFontSizeOffset)

function Theme.SetFontSizeOffset(value)
  local range = Theme.FontSizeOffsetRange
  if value < range.min then value = range.min end
  if value > range.max then value = range.max end

  Addon:GetMediaDB().fontSizeOffset = value
  Addon:RefreshIconFonts()
  Addon:RefreshOptionsTheme()
  ns.OptionsLifecycle.RefreshModel()
end
Theme.SetFontSizeOffset = PUI_OptionsProfiler:Def("Theme.SetFontSizeOffset", Theme.SetFontSizeOffset)

function Theme.GetFontSizeScope(scope)
  return Addon:GetMediaDB().fontSizeScopes[scope] ~= false
end
Theme.GetFontSizeScope = PUI_OptionsProfiler:Def("Theme.GetFontSizeScope", Theme.GetFontSizeScope)

function Theme.SetFontSizeScope(scope, enabled)
  Addon:GetMediaDB().fontSizeScopes[scope] = enabled == true
  Addon:RefreshIconFonts()
  Addon:RefreshOptionsTheme()
  ns.OptionsLifecycle.RefreshModel()
end
Theme.SetFontSizeScope = PUI_OptionsProfiler:Def("Theme.SetFontSizeScope", Theme.SetFontSizeScope)

function Theme.GetAllFontSizeScopes()
  local scopes = Addon:GetMediaDB().fontSizeScopes
  for index = 1, #Theme.FontSizeScopes do
    if scopes[Theme.FontSizeScopes[index].key] == false then
      return false
    end
  end
  return true
end
Theme.GetAllFontSizeScopes = PUI_OptionsProfiler:Def("Theme.GetAllFontSizeScopes", Theme.GetAllFontSizeScopes)

function Theme.SetAllFontSizeScopes(enabled)
  local scopes = Addon:GetMediaDB().fontSizeScopes
  enabled = enabled == true

  for index = 1, #Theme.FontSizeScopes do
    scopes[Theme.FontSizeScopes[index].key] = enabled
  end

  Addon:RefreshIconFonts()
  Addon:RefreshOptionsTheme()
  ns.OptionsLifecycle.RefreshModel()
end
Theme.SetAllFontSizeScopes = PUI_OptionsProfiler:Def("Theme.SetAllFontSizeScopes", Theme.SetAllFontSizeScopes)

Theme.OptionsFontSizeRange = {
  min = 10,
  max = 24,
  step = 1,
}

Theme.OptionsUIScaleRange = {
  min = 0.75,
  max = 2.00,
  step = 0.01,
}

function Theme.GetGlobalUIFont()
  return Addon:GetMediaDB().iconTextGlobalFont
end
Theme.GetGlobalUIFont = PUI_OptionsProfiler:Def("Theme.GetGlobalUIFont", Theme.GetGlobalUIFont)

function Theme.SetGlobalUIFont(value)
  local mediaDB = Addon:GetMediaDB()
  mediaDB.iconTextGlobalFont = value
  Theme.SetIconTextGlobalFont(value)
  RefreshGlobalFont()
end
Theme.SetGlobalUIFont = PUI_OptionsProfiler:Def("Theme.SetGlobalUIFont", Theme.SetGlobalUIFont)

function Theme.GetGlobalUIOutline()
  return Addon:GetMediaDB().iconTextGlobalFlags
end
Theme.GetGlobalUIOutline = PUI_OptionsProfiler:Def("Theme.GetGlobalUIOutline", Theme.GetGlobalUIOutline)

function Theme.SetGlobalUIOutline(value)
  local mediaDB = Addon:GetMediaDB()
  value = Theme.NormalizeOutlineFlags(value)
  if value == nil then
    value = "OUTLINE"
  end

  mediaDB.iconTextGlobalFlags = value
  Theme.SetIconTextGlobalFlags(value)
  RefreshGlobalFont()
end
Theme.SetGlobalUIOutline = PUI_OptionsProfiler:Def("Theme.SetGlobalUIOutline", Theme.SetGlobalUIOutline)

function Theme.GetOptionsFontSize()
  return Addon:GetOptionsDB().puiOptionsFontSize
end
Theme.GetOptionsFontSize = PUI_OptionsProfiler:Def("Theme.GetOptionsFontSize", Theme.GetOptionsFontSize)

function Theme.SetOptionsFontSize(value)
  local range = Theme.OptionsFontSizeRange
  if value < range.min then value = range.min end
  if value > range.max then value = range.max end

  Addon:GetOptionsDB().puiOptionsFontSize = value
  Theme.ApplyBlizzardFonts(Addon.db.profile)
  Theme.RefreshAppliedFonts()
  Addon:RefreshOptionsTheme()
  Theme.RefreshExpandCollapseControls()
  ns.OptionsLifecycle.RefreshModel()
end
Theme.SetOptionsFontSize = PUI_OptionsProfiler:Def("Theme.SetOptionsFontSize", Theme.SetOptionsFontSize)

local function RefreshOptionsTypography()
  Theme.RefreshAppliedFonts()
  Addon:RefreshOptionsTheme()
  ns.OptionsLifecycle.RefreshModel()
end
RefreshOptionsTypography = PUI_OptionsProfiler:Def("RefreshOptionsTypography", RefreshOptionsTypography)

function Theme.SetOptionsFontDefaults(role, enabled)
  local options = Addon:GetOptionsDB()
  options.optionsFonts = options.optionsFonts or {}
  if enabled then
    options.optionsFonts[role] = nil
  else
    local defaults = Theme.OptionsFontRoles[role]
    options.optionsFonts[role] = {
      font = defaults.font, size = defaults.size, outline = defaults.outline, shadow = defaults.shadow, fontSlug = defaults.fontSlug,
    }
  end
  RefreshOptionsTypography()
end
Theme.SetOptionsFontDefaults = PUI_OptionsProfiler:Def("Theme.SetOptionsFontDefaults", Theme.SetOptionsFontDefaults)

function Theme.SetOptionsFontSetting(role, key, value)
  local options = Addon:GetOptionsDB()
  options.optionsFonts = options.optionsFonts or {}
  if not options.optionsFonts[role] then
    local defaults = Theme.OptionsFontRoles[role]
    options.optionsFonts[role] = {
      font = defaults.font, size = defaults.size, outline = defaults.outline, shadow = defaults.shadow, fontSlug = defaults.fontSlug,
    }
  end
  options.optionsFonts[role][key] = value
  RefreshOptionsTypography()
end
Theme.SetOptionsFontSetting = PUI_OptionsProfiler:Def("Theme.SetOptionsFontSetting", Theme.SetOptionsFontSetting)

function Theme.GetOptionsUIScale()
  local range = Theme.OptionsUIScaleRange
  local value = Addon:GetOptionsDB().optionsScale

  if value < range.min then
    return range.min
  end

  if value > range.max then
    return range.max
  end

  return value
end
Theme.GetOptionsUIScale = PUI_OptionsProfiler:Def("Theme.GetOptionsUIScale", Theme.GetOptionsUIScale)

function Theme.SetOptionsUIScale(value)
  local range = Theme.OptionsUIScaleRange
  if value < range.min then
    value = range.min
  elseif value > range.max then
    value = range.max
  end

  Addon:GetOptionsDB().optionsScale = value
  Addon:ApplyOptionsUIScale()
  Addon:RefreshOptionsTheme()
  if ns.UFPreview then
    ns.UFPreview.RefreshAuraManagerPreview()
  end
  Addon:NotifyOptionsTreeChanged("UITheme", ns._PUIActiveOptionsPath)
end
Theme.SetOptionsUIScale = PUI_OptionsProfiler:Def("Theme.SetOptionsUIScale", Theme.SetOptionsUIScale)

Theme.ColorPresets = {
  default = {
    label = "Default",
    description = "PleebUI default",
  },
  highContrast = {
    label = "High Contrast - White",
    description = "White and cyan on black",
    colors = {
      backgroundColor = { 0.000000, 0.000000, 0.000000, 1.00 },
      controlBgColor = { 0.000000, 0.000000, 0.000000, 1.00 },
      accentColor = { 0.000000, 1.000000, 1.000000, 1.00 },
      borderColor = { 1.000000, 1.000000, 1.000000, 1.00 },
      controlBorderColor = { 1.000000, 1.000000, 1.000000, 1.00 },
      textColor = { 1.000000, 1.000000, 1.000000, 1.00 },
    },
  },
  highContrastYellow = {
    label = "High Contrast - Yellow",
    description = "Yellow on black with white borders",
    colors = {
      backgroundColor = { 0.000000, 0.000000, 0.000000, 1.00 },
      controlBgColor = { 0.000000, 0.000000, 0.000000, 1.00 },
      accentColor = { 1.000000, 1.000000, 0.000000, 1.00 },
      borderColor = { 1.000000, 1.000000, 1.000000, 1.00 },
      controlBorderColor = { 1.000000, 1.000000, 1.000000, 1.00 },
      textColor = { 1.000000, 1.000000, 0.000000, 1.00 },
    },
  },
  protanopia = {
    label = "Protanopia",
    description = "Blue and yellow contrast",
    colors = {
      backgroundColor = { 0.027451, 0.082353, 0.129412, 1.00 },
      controlBgColor = { 0.007843, 0.039216, 0.062745, 1.00 },
      accentColor = { 0.337255, 0.705882, 0.913725, 1.00 },
      borderColor = { 0.941176, 0.894118, 0.258824, 1.00 },
      controlBorderColor = { 0.941176, 0.894118, 0.258824, 1.00 },
      textColor = { 1.000000, 1.000000, 1.000000, 1.00 },
    },
  },
  deuteranopia = {
    label = "Deuteranopia",
    description = "Orange and blue contrast",
    colors = {
      backgroundColor = { 0.086275, 0.062745, 0.023529, 1.00 },
      controlBgColor = { 0.031373, 0.023529, 0.000000, 1.00 },
      accentColor = { 0.901961, 0.623529, 0.000000, 1.00 },
      borderColor = { 0.337255, 0.705882, 0.913725, 1.00 },
      controlBorderColor = { 0.337255, 0.705882, 0.913725, 1.00 },
      textColor = { 1.000000, 1.000000, 1.000000, 1.00 },
    },
  },
  tritanopia = {
    label = "Tritanopia",
    description = "Magenta and orange contrast",
    colors = {
      backgroundColor = { 0.101961, 0.039216, 0.086275, 1.00 },
      controlBgColor = { 0.035294, 0.011765, 0.027451, 1.00 },
      accentColor = { 0.800000, 0.474510, 0.654902, 1.00 },
      borderColor = { 0.835294, 0.368627, 0.000000, 1.00 },
      controlBorderColor = { 0.835294, 0.368627, 0.000000, 1.00 },
      textColor = { 1.000000, 1.000000, 1.000000, 1.00 },
    },
  },
}

-- Chosen to stay apart with every common kind of color blindness.
local COLORBLIND_DISPEL_COLORS = {
  Magic = CreateColor(0.40, 0.75, 1.00),
  Curse = CreateColor(0.25, 0.20, 0.90),
  Disease = CreateColor(1.00, 1.00, 0.60),
  Poison = CreateColor(0.00, 0.45, 0.30),
  Bleed = CreateColor(1.00, 0.50, 0.00),
}

local usesColorblindDispelColors

-- Returns nil while Blizzard's own colors are used. Aura buttons keep the colors they were built with,
-- so the choice stays the same until a reload.
function Theme.GetDispelColorMap()
  if usesColorblindDispelColors == nil then
    usesColorblindDispelColors = Addon:GetOptionsDB().colorblindDispelColors == true
  end
  return usesColorblindDispelColors and COLORBLIND_DISPEL_COLORS or nil
end
Theme.GetDispelColorMap = PUI_OptionsProfiler:Def("Theme.GetDispelColorMap", Theme.GetDispelColorMap)

function Theme.GetDispelColor(dispelType)
  local colors = Theme.GetDispelColorMap()
  return colors and colors[dispelType] or AuraUtil.GetAuraBorderColor(dispelType)
end
Theme.GetDispelColor = PUI_OptionsProfiler:Def("Theme.GetDispelColor", Theme.GetDispelColor)

Theme.ColorPresetOrder = {
  "default",
  "highContrast",
  "highContrastYellow",
  "protanopia",
  "deuteranopia",
  "tritanopia",
}

local COLOR_PRESET_DB_KEYS = {
  "controlBorderColor",
  "backgroundColor",
  "controlBgColor",
  "accentColor",
  "borderColor",
  "textColor",
}

function Theme.GetColorPresetLabel(key)
  return Theme.ColorPresets[key].label
end
Theme.GetColorPresetLabel = PUI_OptionsProfiler:Def("Theme.GetColorPresetLabel", Theme.GetColorPresetLabel)

function Theme.GetColorPresetDefinition(key)
  return Theme.ColorPresets[key]
end
Theme.GetColorPresetDefinition = PUI_OptionsProfiler:Def("Theme.GetColorPresetDefinition", Theme.GetColorPresetDefinition)

local COLOR_PRESET_PREVIEW_KEYS = {
  controlBorderColor = "controlBorder",
  backgroundColor = "background",
  controlBgColor = "control",
  accentColor = "accent",
  borderColor = "border",
  textColor = "text",
}

function Theme.GetColorPresetPreviewColors(key)
  local source = Theme.ColorPresets[key].colors or {}
  local colors = _PUI_CopyColors(Theme.DefaultColors)

  for dbKey, runtimeKey in pairs(COLOR_PRESET_PREVIEW_KEYS) do
    colors[runtimeKey] = CopyColor(source[dbKey] or Theme.DefaultColors[runtimeKey])
  end
  DeriveControlColors(colors)

  return colors
end
Theme.GetColorPresetPreviewColors = PUI_OptionsProfiler:Def("Theme.GetColorPresetPreviewColors", Theme.GetColorPresetPreviewColors)

local function IsSameColor(first, second)
  if not first or not second then return first == second end
  return first[1] == second[1] and first[2] == second[2] and first[3] == second[3]
    and (first[4] or 1) == (second[4] or 1)
end
IsSameColor = PUI_OptionsProfiler:Def("IsSameColor", IsSameColor)

-- A color changed by hand after the preset stays as it is.
local function CanRestorePresetColor(undo, dbKey)
  local color = Addon:GetOptionsDB().skin[dbKey]
  return IsSameColor(color, undo.applied[dbKey]) and not IsSameColor(color, undo.previous[dbKey])
end
CanRestorePresetColor = PUI_OptionsProfiler:Def("CanRestorePresetColor", CanRestorePresetColor)

function Theme.CanUndoColorPreset()
  local undo = Addon:GetOptionsDB().colorPresetUndo
  if not undo then return false end
  for i = 1, #COLOR_PRESET_DB_KEYS do
    if CanRestorePresetColor(undo, COLOR_PRESET_DB_KEYS[i]) then return true end
  end
  return false
end
Theme.CanUndoColorPreset = PUI_OptionsProfiler:Def("Theme.CanUndoColorPreset", Theme.CanUndoColorPreset)

function Theme.UndoColorPreset()
  local options = Addon:GetOptionsDB()
  local undo = options.colorPresetUndo
  for i = 1, #COLOR_PRESET_DB_KEYS do
    local dbKey = COLOR_PRESET_DB_KEYS[i]
    if CanRestorePresetColor(undo, dbKey) then options.skin[dbKey] = undo.previous[dbKey] end
  end
  options.colorPresetUndo = nil

  Theme.InvalidateColors()
  RefreshThemeColors()
end
Theme.UndoColorPreset = PUI_OptionsProfiler:Def("Theme.UndoColorPreset", Theme.UndoColorPreset)

function Theme.ApplyColorPreset(key)
  local options = Addon:GetOptionsDB()
  local skinDB = options.skin
  local lastUndo = options.colorPresetUndo
  local presetColors = Theme.ColorPresets[key].colors or {}
  local undo = { previous = {}, applied = {} }

  -- Trying several presets in a row still goes back to the player's own colors.
  for i = 1, #COLOR_PRESET_DB_KEYS do
    local dbKey = COLOR_PRESET_DB_KEYS[i]
    local color = skinDB[dbKey]
    if lastUndo and CanRestorePresetColor(lastUndo, dbKey) then color = lastUndo.previous[dbKey] end
    undo.previous[dbKey] = color
    undo.applied[dbKey] = presetColors[dbKey] and CopyColor(presetColors[dbKey])
    skinDB[dbKey] = nil
  end
  options.colorPresetUndo = undo

  for dbKey, color in pairs(Theme.ColorPresets[key].colors or {}) do
    skinDB[dbKey] = CopyColor(color)
  end

  Theme.InvalidateColors()
  RefreshThemeColors()
end
Theme.ApplyColorPreset = PUI_OptionsProfiler:Def("Theme.ApplyColorPreset", Theme.ApplyColorPreset)

local function _PUI_ThemeRegistry_SetColorOverride(key, r, g, b, a)
  Addon:GetOptionsDB().skin[key] = { r, g, b, a }
  Theme.InvalidateColors()
  RefreshThemeColors()
end
_PUI_ThemeRegistry_SetColorOverride = PUI_OptionsProfiler:Def("_PUI_ThemeRegistry_SetColorOverride", _PUI_ThemeRegistry_SetColorOverride)

ThemeShared.RefreshThemeColors = RefreshThemeColors
ThemeShared.RefreshOptionsTypography = RefreshOptionsTypography
ThemeShared.COLOR_PRESET_PREVIEW_KEYS = COLOR_PRESET_PREVIEW_KEYS
ThemeShared.ThemeRegistry_SetColorOverride = _PUI_ThemeRegistry_SetColorOverride
