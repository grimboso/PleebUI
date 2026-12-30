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


function OptionsUtil.GetStoredOutlineValue(value, defaultKey)
  return value == nil and (defaultKey or STANDARD_OUTLINE_KEY) or value
end
OptionsUtil.GetStoredOutlineValue = PUI_OptionsProfiler:Def("OptionsUtil.GetStoredOutlineValue", OptionsUtil.GetStoredOutlineValue)


function OptionsUtil.SetStoredOutlineValue(value, defaultKey)
  if value == nil or value == (defaultKey or STANDARD_OUTLINE_KEY) then
    return nil
  end

  return value == "NONE" and "" or value
end
OptionsUtil.SetStoredOutlineValue = PUI_OptionsProfiler:Def("OptionsUtil.SetStoredOutlineValue", OptionsUtil.SetStoredOutlineValue)


-- Builds AceConfig options for one table of saved settings.
-- owner.Get() returns the settings table, or nil when it does not exist.
-- owner.Changed(refresh, settings, key) runs after a change. refresh is the value from the option.
-- owner.IsBlocked() is optional. No option can be changed while it returns true.
--
-- Each method takes the saved key and an AceConfig option table without type, get and set. Extra fields:
--   default: value to show when nothing is saved
--   refresh: passed on to owner.Changed
--   read(settings), write(settings, value): for values that are not saved as is under the key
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
  owner.Changed(refresh, settings, key)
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
    owner.Changed(refresh, settings, key)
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

local function ShowRange(value, default, option)
  if value == nil then value = default or option.min end
  return ns.Util.Clamp(value, option.min, option.max)
end

function OptionBuilder:Range(key, option)
  option.step = option.step or 1
  return BuildOption(self, "range", key, option, ShowRange, StoreValue)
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

local function BuildThemeOutlineValues()
  return OptionsUtil.BuildOutlineValues(true, "Use theme default", "")
end

local function ShowThemeOutline(value)
  return value or ""
end

local function StoreThemeOutline(value)
  return value ~= "" and value or nil
end

-- An outline that follows the theme while nothing is saved.
function OptionBuilder:ThemeOutline(key, option)
  option.values = BuildThemeOutlineValues
  return BuildOption(self, "select", key, option, ShowThemeOutline, StoreThemeOutline)
end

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
