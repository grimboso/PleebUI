local _, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local OptionsUtil = {
  _cache = {
    statusbars = {},
    fonts = {},
    outlines = {},
  },
}
ns.OptionsUtil = OptionsUtil

local LSM = ns.LSM
local STANDARD_FONT_KEY = ns.FontDropdown.STANDARD_FONT_KEY
local STANDARD_OUTLINE_KEY = ns.Theme.STANDARD_OUTLINE_KEY

local function CacheKey(includeDefault, defaultLabel, defaultKey)
  return table.concat({
    includeDefault == true and "1" or "0",
    tostring(defaultLabel or ""),
    tostring(defaultKey or ""),
  }, "\031")
end
CacheKey = PUI_OptionsProfiler:Def("CacheKey", CacheKey)



function OptionsUtil.BuildStatusbarValues(includeDefault, defaultLabel, defaultKey)
  local key = CacheKey(includeDefault, defaultLabel, defaultKey)
  local cached = OptionsUtil._cache.statusbars[key]
  if cached then
    return cached
  end

  local list = {}
  if includeDefault then
    list[defaultKey or ""] = defaultLabel or "Use default"
  end

  for name in pairs(LSM:HashTable("statusbar")) do
    list[name] = name
  end

  OptionsUtil._cache.statusbars[key] = list
  return list
end
OptionsUtil.BuildStatusbarValues = PUI_OptionsProfiler:Def("OptionsUtil.BuildStatusbarValues", OptionsUtil.BuildStatusbarValues)


local function HasLSMFontKey(fontKey)
  return type(fontKey) == "string"
    and fontKey ~= ""
    and fontKey ~= STANDARD_FONT_KEY
    and LSM:HashTable("font")[fontKey] ~= nil
end
HasLSMFontKey = PUI_OptionsProfiler:Def("HasLSMFontKey", HasLSMFontKey)


function OptionsUtil.BuildFontValues(includeDefault, defaultLabel, defaultKey)
  local key = CacheKey(includeDefault, defaultLabel, defaultKey)
  local cached = OptionsUtil._cache.fonts[key]
  if cached then
    return cached
  end

  local list = {}
  if includeDefault then
    list[defaultKey or STANDARD_FONT_KEY] = defaultLabel or "Use global font"
  end

  for fontKey, value in pairs(ns.Theme.BuildGlobalFontList()) do
    list[fontKey] = value
  end

  OptionsUtil._cache.fonts[key] = list
  return list
end
OptionsUtil.BuildFontValues = PUI_OptionsProfiler:Def("OptionsUtil.BuildFontValues", OptionsUtil.BuildFontValues)


function OptionsUtil.ResolveFontKey(value, useGlobalFont)
  if useGlobalFont ~= true and HasLSMFontKey(value) then
    return value
  end

  local fontKey = ns.Theme.GetFont()
  return HasLSMFontKey(fontKey) and fontKey or "FiraSans Heavy"
end
OptionsUtil.ResolveFontKey = PUI_OptionsProfiler:Def("OptionsUtil.ResolveFontKey", OptionsUtil.ResolveFontKey)



function OptionsUtil.FetchFontPath(value, useGlobalFont)
  return LSM:Fetch("font", OptionsUtil.ResolveFontKey(value, useGlobalFont))
end
OptionsUtil.FetchFontPath = PUI_OptionsProfiler:Def("OptionsUtil.FetchFontPath", OptionsUtil.FetchFontPath)


function OptionsUtil.BuildOutlineValues(includeDefault, defaultLabel, defaultKey)
  local key = CacheKey(includeDefault, defaultLabel, defaultKey)
  local cached = OptionsUtil._cache.outlines[key]
  if cached then
    return cached
  end

  local list = {}
  if includeDefault then
    list[defaultKey or STANDARD_OUTLINE_KEY] = defaultLabel or "Use global outline"
  end

  for outlineKey, value in pairs(ns.Theme.GetOutlineList()) do
    list[outlineKey] = value
  end

  OptionsUtil._cache.outlines[key] = list
  return list
end
OptionsUtil.BuildOutlineValues = PUI_OptionsProfiler:Def("OptionsUtil.BuildOutlineValues", OptionsUtil.BuildOutlineValues)


-- Settings without the switch use the global font until a font is chosen.
function OptionsUtil.IsUsingGlobalFont(font, useGlobalFont)
  if useGlobalFont ~= nil then
    return useGlobalFont == true
  end

  return not (type(font) == "string" and font ~= "" and font ~= STANDARD_FONT_KEY)
end
OptionsUtil.IsUsingGlobalFont = PUI_OptionsProfiler:Def("OptionsUtil.IsUsingGlobalFont", OptionsUtil.IsUsingGlobalFont)


-- Builds AceConfig options for one table of saved settings.
-- owner.Get() returns the settings table, or nil when it does not exist.
-- owner.Changed(refresh, settings, key) is optional and runs after a change. refresh is the value from the option.
-- owner.IsBlocked() is optional. No option can be changed while it returns true.
--
-- Each method takes the saved key and an AceConfig option table without type, get and set. Extra fields:
--   default: value to show when nothing is saved
--   refresh: passed on to owner.Changed, or false to skip it
--   read(settings), write(settings, value): for values that are not saved as is under the key
--   field: a definition with name, desc, min, max and step, for a setting that Edit Mode or the module itself also
--     uses. The quick settings in Edit Mode take the same field, and show its quickName when it has one.
--     Util.ClampField keeps a value within it.
-- Functions for hidden, disabled, values, sorting, name and desc receive the settings table.
-- Options with a hidden or disabled function are hidden or disabled while there is no settings table.
local OptionBuilder = {}
OptionBuilder.__index = OptionBuilder

local STATE_FIELDS = { "hidden", "disabled" }
local CONTENT_FIELDS = { "values", "sorting", "name", "desc" }

function OptionsUtil.NewBuilder(owner)
  return setmetatable({ owner = owner }, OptionBuilder)
end
OptionsUtil.NewBuilder = PUI_OptionsProfiler:Def("OptionsUtil.NewBuilder", OptionsUtil.NewBuilder)

local FIELD_KEYS = { "name", "desc", "min", "max", "step" }

local function ApplyField(option)
  local field = option.field
  if not field then return end
  option.field = nil
  for _, key in ipairs(FIELD_KEYS) do
    if option[key] == nil then option[key] = field[key] end
  end
end

-- Returns a function without arguments for a condition on the settings table.
function OptionBuilder:Condition(condition)
  local owner = self.owner
  return function()
    local settings = owner.Get()
    return not settings or condition(settings) and true or false
  end
end

function OptionBuilder:GetValue(key)
  local settings = self.owner.Get()
  return settings and settings[key]
end

function OptionBuilder:SetValue(key, value, refresh)
  local owner = self.owner
  if owner.IsBlocked and owner.IsBlocked() then return end
  local settings = owner.Get()
  if not settings then return end
  settings[key] = value
  if owner.Changed then owner.Changed(refresh, settings, key) end
end

local function BuildOption(builder, optionType, key, option, Show, Store)
  local owner = builder.owner
  local default, refresh, read, write = option.default, option.refresh, option.read, option.write
  option.default, option.refresh, option.read, option.write = nil, nil, nil, nil
  option.type = optionType

  for _, field in ipairs(STATE_FIELDS) do
    if type(option[field]) == "function" then
      option[field] = builder:Condition(option[field])
    end
  end
  for _, field in ipairs(CONTENT_FIELDS) do
    local content = option[field]
    if type(content) == "function" then
      option[field] = function()
        return content(owner.Get())
      end
    end
  end

  option.get = function()
    local settings = owner.Get()
    local value
    if settings then
      if read then
        value = read(settings)
      else
        value = settings[key]
      end
    end
    return Show(value, default, option)
  end

  option.set = function(_, ...)
    if owner.IsBlocked and owner.IsBlocked() then return end
    local settings = owner.Get()
    if not settings then return end
    local value = Store(...)
    if write then
      write(settings, value)
    else
      settings[key] = value
    end
    if owner.Changed and refresh ~= false then owner.Changed(refresh, settings, key) end
  end

  return option
end
BuildOption = PUI_OptionsProfiler:Def("OptionBuilder.BuildOption", BuildOption)

local function StoreValue(value)
  return value
end

local function ShowValue(value, default)
  if value == nil then return default end
  return value
end

local function ShowToggle(value, default)
  if value == nil then return default == true end
  return value == true
end

local function StoreToggle(value)
  return value == true
end

function OptionBuilder:Toggle(key, option)
  return BuildOption(self, "toggle", key, option, ShowToggle, StoreToggle)
end

function OptionBuilder:Range(key, option)
  ApplyField(option)
  option.step = option.step or 1
  -- The options page can turn the limits of the option into percentages later.
  local minimum, maximum = option.min, option.max
  return BuildOption(self, "range", key, option, function(value, default)
    if value == nil then value = default or minimum end
    return ns.Util.Clamp(value, minimum, maximum)
  end, StoreValue)
end

function OptionBuilder:Select(key, option)
  return BuildOption(self, "select", key, option, ShowValue, StoreValue)
end

local function ShowColor(value, default)
  return ns.Util.UnpackColor(value, default)
end

local function StoreColor(r, g, b, a)
  return { r, g, b, a or 1 }
end

function OptionBuilder:Color(key, option)
  option.hasAlpha = option.hasAlpha ~= false
  return BuildOption(self, "color", key, option, ShowColor, StoreColor)
end

local function StoreNamedColor(r, g, b, a)
  return { r = r, g = g, b = b, a = a or 1 }
end

-- For colors that are saved as { r = r, g = g, b = b, a = a }.
function OptionBuilder:NamedColor(key, option)
  option.hasAlpha = option.hasAlpha ~= false
  return BuildOption(self, "color", key, option, ShowColor, StoreNamedColor)
end

local function ShowText(value)
  return value == nil and "" or tostring(value)
end

function OptionBuilder:Input(key, option)
  return BuildOption(self, "input", key, option, ShowText, StoreValue)
end

-- Several choices, saved as a table with true for every chosen key. read and write also get the choice.
function OptionBuilder:Multiselect(key, option)
  local owner, read, write, refresh = self.owner, option.read, option.write, option.refresh
  BuildOption(self, "multiselect", key, option)
  option.get = function(_, choice)
    local settings = owner.Get()
    if not settings then return false end
    if read then return read(settings, choice) == true end
    return settings[key][choice] == true
  end
  option.set = function(_, choice, chosen)
    if owner.IsBlocked and owner.IsBlocked() then return end
    local settings = owner.Get()
    if not settings then return end
    if write then
      write(settings, choice, chosen == true)
    else
      settings[key][choice] = chosen == true
    end
    if owner.Changed and refresh ~= false then owner.Changed(refresh, settings, key) end
  end
  return option
end

local function BuildTextureValues()
  return OptionsUtil.BuildStatusbarValues(false)
end

function OptionBuilder:Texture(key, option)
  option.values = option.values or BuildTextureValues
  return self:Select(key, option)
end

local function BuildFontValues()
  return OptionsUtil.BuildFontValues(false)
end

local function ShowFont(value)
  return OptionsUtil.ResolveFontKey(value)
end

function OptionBuilder:Font(key, option)
  option.dialogControl = "LSM30_Font"
  option.values = BuildFontValues
  return BuildOption(self, "select", key, option, ShowFont, StoreValue)
end

local function BuildGlobalOutlineValues()
  return OptionsUtil.BuildOutlineValues(true, "Use global outline", STANDARD_OUTLINE_KEY)
end

-- An outline of its own or the global outline. Draw it with Theme.GetOutlineFlags. A read function has to return
-- the result of Theme.ReadOutline.
function OptionBuilder:GlobalOutline(key, option)
  option.name = option.name or "Outline"
  option.values = BuildGlobalOutlineValues
  option.default = STANDARD_OUTLINE_KEY
  option.read = option.read or function(settings)
    return ns.Theme.ReadOutline(settings, key)
  end
  option.write = function(settings, value)
    ns.Theme.WriteOutline(settings, key, value)
  end
  return self:Select(key, option)
end

local function ReadSetting(settings, key)
  return settings[key]
end

-- The rows for a text that uses the global font or one of its own: useGlobalFont, font and outline.
-- keys: the saved keys, named font, global and outline
-- source: disabled and refresh for every row, order of the first row, and Read(settings, key) for the font and
--   ReadOutline(settings) for the outline when the value in use can come from somewhere else than settings[key]
function OptionBuilder:FontRows(keys, source)
  local Read = source.Read or ReadSetting
  local IsDisabled, refresh, order = source.disabled, source.refresh, source.order or 1

  local function UsesGlobalFont(settings)
    return OptionsUtil.IsUsingGlobalFont(Read(settings, keys.font), Read(settings, keys.global))
  end

  return {
    useGlobalFont = self:Toggle(keys.global, {
      name = "Use global font", order = order, disabled = IsDisabled, refresh = refresh, read = UsesGlobalFont,
    }),
    font = self:Font(keys.font, {
      name = "Font", order = order + 1, refresh = refresh,
      disabled = function(settings) return IsDisabled and IsDisabled(settings) or UsesGlobalFont(settings) end,
      read = function(settings)
        return OptionsUtil.ResolveFontKey(Read(settings, keys.font), Read(settings, keys.global))
      end,
      write = function(settings, value)
        settings[keys.font] = value
        settings[keys.global] = false
      end,
    }),
    outline = self:GlobalOutline(keys.outline, {
      order = order + 2, disabled = IsDisabled, refresh = refresh, read = source.ReadOutline,
    }),
  }
end

-- The settings below repeat on many pages. Their names and limits are only set here.
-- A page gives its own limits only when what it draws can't use the whole range.

OptionsUtil.FONT_SIZE = { name = "Font size", min = 6, max = 48 }
OptionsUtil.BORDER_SIZE = { name = "Border thickness", min = 0, max = 12 }
OptionsUtil.OPACITY = { name = "Opacity", min = 0, max = 1, step = 0.05 }
local THEME_FONT_SIZE = { name = "Font size", min = 0, max = OptionsUtil.FONT_SIZE.max }
local OFFSET_X = { name = "Horizontal offset", min = -200, max = 200 }
local OFFSET_Y = { name = "Vertical offset", min = -200, max = 200 }

local function BuildShared(builder, key, option, field)
  ApplyField(option)
  option.field = field
  return builder:Range(key, option)
end

function OptionBuilder:FontSize(key, option)
  return BuildShared(self, key, option, OptionsUtil.FONT_SIZE)
end

local function StoreThemeFontSize(key)
  return function(settings, value)
    settings[key] = value > 0 and value or nil
  end
end

-- A font size that follows the theme while nothing is saved.
function OptionBuilder:ThemeFontSize(key, option)
  option.desc = option.desc or "Set to 0 to use the UI theme."
  option.write = StoreThemeFontSize(key)
  return BuildShared(self, key, option, THEME_FONT_SIZE)
end

function OptionBuilder:BorderSize(key, option)
  return BuildShared(self, key, option, OptionsUtil.BORDER_SIZE)
end

function OptionBuilder:OffsetX(key, option)
  return BuildShared(self, key, option, OFFSET_X)
end

function OptionBuilder:OffsetY(key, option)
  return BuildShared(self, key, option, OFFSET_Y)
end

-- An opacity that is saved from 0 to 1.
function OptionBuilder:Opacity(key, option)
  option.isPercent = true
  return BuildShared(self, key, option, OptionsUtil.OPACITY)
end

function OptionBuilder:Anchor(key, option)
  option.name = option.name or "Anchor point"
  option.values = option.values or ns.IconSkin.TextAnchorValues
  option.sorting = option.sorting or ns.IconSkin.TextAnchorOrder
  return self:Select(key, option)
end

local BAR_ANCHOR_ORDER = { "CENTER", "TOP", "BOTTOM", "LEFT", "RIGHT" }

-- For text on a bar, which can't go in a corner.
function OptionBuilder:BarAnchor(key, option)
  option.values = {}
  for _, point in ipairs(BAR_ANCHOR_ORDER) do
    option.values[point] = ns.IconSkin.TextAnchorValues[point]
  end
  option.sorting = BAR_ANCHOR_ORDER
  return self:Anchor(key, option)
end

-- Adds every setting for the text of an icon. The settings table holds font, size, flags, color, point, offsetX
-- and offsetY. text: role (the default anchor point), order, and optional sizeKey and maxSize.
function OptionBuilder:AddIconText(args, prefix, text)
  local order = text.order
  args[prefix .. "Font"] = self:Font("font", { name = "Font", order = order + 1 })
  args[prefix .. (text.sizeKey or "Size")] = self:ThemeFontSize("size", { order = order + 2, max = text.maxSize })
  args[prefix .. "Outline"] = self:GlobalOutline("flags", { order = order + 3 })
  args[prefix .. "Color"] = self:Color("color", { name = "Text color", order = order + 4 })
  args[prefix .. "Anchor"] = self:Anchor("point", {
    order = order + 5,
    read = function(settings) return ns.IconSkin.GetTextAnchor(text.role, settings.point) end,
  })
  args[prefix .. "OffsetX"] = self:OffsetX("offsetX", { order = order + 6, default = 0, min = -64, max = 64 })
  args[prefix .. "OffsetY"] = self:OffsetY("offsetY", { order = order + 7, default = 0, min = -64, max = 64 })
end

-- For settings that a module reads and saves with its own functions. Every option needs read and write.
local NO_SETTINGS = {}
OptionsUtil.CustomRows = OptionsUtil.NewBuilder({ Get = function() return NO_SETTINGS end })

-- A title between the pages of a tree. It can't be selected. Its key has to start with this prefix.
local TREE_HEADING_PREFIX = "heading_"

function OptionsUtil.TreeHeading(name, order)
  return { type = "group", name = name, order = order, disabled = true, args = {} }
end

function OptionsUtil.IsTreeHeading(key)
  return type(key) == "string" and key:sub(1, #TREE_HEADING_PREFIX) == TREE_HEADING_PREFIX
end

function OptionsUtil.InlineGroup(name, order, args, hidden)
  return { type = "group", name = name, order = order, inline = true, hidden = hidden, args = args }
end

-- A group that keeps the names and order given here. width is the share of a row each option takes.
function OptionsUtil.FixedGroup(name, order, args, width)
  local group = OptionsUtil.InlineGroup(name, order, args)
  group.arg = { puiExplicit = true }
  if width then
    for _, option in pairs(args) do
      if option.type ~= "group" and option.type ~= "description" then
        option.width, option.relWidth = "relative", width
      end
    end
  end
  return group
end
