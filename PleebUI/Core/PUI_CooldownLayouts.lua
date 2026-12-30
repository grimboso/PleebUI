local _, ns = ...
local Addon = ns.Addon

local CooldownLayouts = {}
ns.CooldownLayouts = CooldownLayouts

-- Blizzard's saved layout format: version, selected layout per spec, layouts per spec, layout names.
local FORMAT_VERSION = 5
local FIELD_VERSION = 1
local FIELD_SELECTED = 2
local FIELD_LAYOUTS = 3
local FIELD_NAMES = 4

-- Table levels in each layout field: icon order, categories, alerts, hidden group buffs, group buff alerts.
local LAYOUT_FIELD_DEPTHS = { 1, 2, 3, 1, 1 }

local CLIENT_KEY = ns.Client.IsForever and "Forever" or "Retail"

function CooldownLayouts.Decode(serialized)
  local payload = serialized:match("^1|(.*)$")
  local decoded = payload and C_EncodingUtil.DecodeBase64(payload)
  local inflated = decoded and C_EncodingUtil.DecompressString(decoded, Enum.CompressionMethod.Deflate)
  local data = inflated and C_EncodingUtil.DeserializeCBOR(inflated)
  if type(data) ~= "table" then
    return nil
  end

  local version = data[FIELD_VERSION]
  if version ~= 1 and version ~= 2 and version ~= 3 and version ~= 4 and version ~= 5 then
    return nil
  end
  return data
end

local function Encode(data)
  local compressed = C_EncodingUtil.CompressString(C_EncodingUtil.SerializeCBOR(data), Enum.CompressionMethod.Deflate)
  return "1|" .. C_EncodingUtil.EncodeBase64(compressed)
end

local function ReadLayouts(serialized)
  if serialized == "" then
    return { [FIELD_SELECTED] = {}, [FIELD_LAYOUTS] = {}, [FIELD_NAMES] = {} }
  end

  local data = CooldownLayouts.Decode(serialized)
  if not data then
    return nil
  end

  local selected = data[FIELD_SELECTED] or {}
  local layouts = data[FIELD_LAYOUTS] or {}
  if data[FIELD_VERSION] >= 4 then
    return {
      [FIELD_SELECTED] = selected,
      [FIELD_LAYOUTS] = layouts,
      [FIELD_NAMES] = data[FIELD_NAMES] or {},
    }
  end

  -- Before version 4, layouts were stored by name instead of by ID.
  local out = { [FIELD_SELECTED] = {}, [FIELD_LAYOUTS] = {}, [FIELD_NAMES] = {} }
  local layoutID = 0
  for specTag, layoutsByName in pairs(layouts) do
    out[FIELD_LAYOUTS][specTag] = {}
    for name, layout in pairs(layoutsByName) do
      layoutID = layoutID + 1
      out[FIELD_LAYOUTS][specTag][layoutID] = layout
      out[FIELD_NAMES][layoutID] = name
      if selected[specTag] == name then
        out[FIELD_SELECTED][specTag] = layoutID
      end
    end
  end
  return out
end

local function IsNumberTree(value, depth)
  if depth == 0 then
    return type(value) == "number"
  end
  if type(value) ~= "table" then
    return false
  end
  for key, child in pairs(value) do
    if type(key) ~= "number" or not IsNumberTree(child, depth - 1) then
      return false
    end
  end
  return true
end

-- Blizzard loads saved layouts without checking them, so a damaged one would raise errors at every login.
local function CopyValidLayout(source)
  if type(source) ~= "table" then
    return nil
  end

  local layout = {}
  for field, depth in ipairs(LAYOUT_FIELD_DEPTHS) do
    local value = source[field]
    if value ~= nil then
      if not IsNumberTree(value, depth) then
        return nil
      end
      layout[field] = value
    end
  end
  return layout
end

local function HasSameLayout(layouts, layout)
  for _, existing in pairs(layouts) do
    if tCompare(existing, layout, 4) then
      return true
    end
  end
  return false
end

local function GetUniqueName(names, name, specTag)
  if type(name) ~= "string" or name == "" or not C_EditMode.IsValidLayoutName(name) then
    name = CooldownViewerUtil.GetClassAndSpecTagText(specTag) or UNKNOWN
  end

  local used = {}
  for _, existing in pairs(names) do
    used[existing] = true
  end

  local candidate = name
  local index = 2
  while used[candidate] do
    candidate = name .. " " .. index
    index = index + 1
  end
  return candidate
end

local function CollectImportedLayouts(imported, currentTag)
  local classID = select(3, UnitClass("player"))
  local candidates = {}
  local otherClass = false

  for specTag, layouts in pairs(imported[FIELD_LAYOUTS]) do
    if type(specTag) == "number" and specTag % 1 == 0 and type(layouts) == "table" then
      if math.floor(specTag / 10) ~= classID then
        otherClass = true
      else
        for layoutID, source in pairs(layouts) do
          local layout = type(layoutID) == "number" and CopyValidLayout(source)
          if layout then
            candidates[#candidates + 1] = {
              specTag = specTag,
              layoutID = layoutID,
              layout = layout,
              name = imported[FIELD_NAMES][layoutID],
              isCurrentSpec = specTag == currentTag,
              isSelected = imported[FIELD_SELECTED][specTag] == layoutID,
            }
          end
        end
      end
    end
  end

  table.sort(candidates, function(a, b)
    if a.isCurrentSpec ~= b.isCurrentSpec then return a.isCurrentSpec end
    if a.isSelected ~= b.isSelected then return a.isSelected end
    if a.specTag ~= b.specTag then return a.specTag < b.specTag end
    return a.layoutID < b.layoutID
  end)
  return candidates, otherClass
end

local function GetMaxLayouts()
  return CooldownViewerSettings:GetLayoutManager():GetMaxLayoutsForType(Enum.CooldownLayoutType.Character)
end

local function MergeLayouts(serialized)
  local merged = ReadLayouts(C_CooldownViewer.GetLayoutData())
  local imported = ReadLayouts(serialized)
  if not merged or not imported then
    return nil
  end

  local count, highestID = 0, 0
  for _, layouts in pairs(merged[FIELD_LAYOUTS]) do
    for layoutID in pairs(layouts) do
      count = count + 1
      highestID = math.max(highestID, layoutID)
    end
  end

  local currentTag = CooldownViewerUtil.GetCurrentClassAndSpecTag()
  local candidates, otherClass = CollectImportedLayouts(imported, currentTag)
  local result = { data = merged, added = {}, noRoom = {}, otherClass = otherClass }
  local maxLayouts = GetMaxLayouts()

  for _, candidate in ipairs(candidates) do
    local specTag = candidate.specTag
    local layouts = merged[FIELD_LAYOUTS][specTag] or {}
    if HasSameLayout(layouts, candidate.layout) then
      result.alreadyOwned = true
    else
      local name = GetUniqueName(merged[FIELD_NAMES], candidate.name, specTag)
      if count >= maxLayouts then
        result.noRoom[#result.noRoom + 1] = name
      else
        count = count + 1
        highestID = highestID + 1
        layouts[highestID] = candidate.layout
        merged[FIELD_LAYOUTS][specTag] = layouts
        merged[FIELD_NAMES][highestID] = name
        result.added[#result.added + 1] = name
        if candidate.isCurrentSpec and candidate.isSelected then
          merged[FIELD_SELECTED][specTag] = highestID
        end
      end
    end
  end

  merged[FIELD_VERSION] = FORMAT_VERSION
  return result
end

local function SaveImportedLayouts(serialized)
  local result = MergeLayouts(serialized)
  if not result or #result.added == 0 then
    return
  end

  -- Blizzard reads saved layouts only while loading, so this must be followed by a reload.
  Addon.db.char.importedCooldownLayouts = result.added
  C_CooldownViewer.SetLayoutData(Encode(result.data))
end

local function GetSkippedText(result)
  local lines = {}
  if #result.noRoom > 0 then
    lines[#lines + 1] = "No room for: " .. table.concat(result.noRoom, ", ")
      .. ". A character can have " .. GetMaxLayouts() .. " layouts. Delete one in /cdm and import again to add more."
  end
  if result.otherClass then
    lines[#lines + 1] = "Layouts for other classes are skipped."
  end
  return table.concat(lines, "\n\n")
end

function CooldownLayouts.GetExportData()
  local serialized = C_CooldownViewer.GetLayoutData()
  if serialized == "" then
    return nil
  end
  return { client = CLIENT_KEY, layouts = serialized }
end

-- Returns a status message when there is nothing to add.
function CooldownLayouts.OfferImport(exportData)
  if type(exportData) ~= "table" or type(exportData.layouts) ~= "string" then
    return nil
  end
  if exportData.client ~= CLIENT_KEY then
    return "Its Cooldown Manager layouts are for another game version and were skipped."
  end

  local result = MergeLayouts(exportData.layouts)
  if not result then
    return "Its Cooldown Manager layouts could not be read and were skipped."
  end

  local skipped = GetSkippedText(result)
  if #result.added == 0 then
    if skipped == "" and result.alreadyOwned then
      return "You already have its Cooldown Manager layouts."
    end
    return skipped ~= "" and skipped or nil
  end

  local text = "This profile comes with Cooldown Manager layouts, including their alerts:\n"
    .. table.concat(result.added, ", ")
    .. "\n\nAdd them next to your own layouts? You can switch between them in /cdm."
  if skipped ~= "" then
    text = text .. "\n\n" .. skipped
  end

  Addon:ShowProfileReloadOffer({
    title = "Cooldown Manager layouts",
    text = text,
    yesText = "Add and reload",
    noText = "Skip",
    apply = function()
      SaveImportedLayouts(exportData.layouts)
    end,
  })
  return nil
end

local function ReportImportedLayouts()
  local expected = Addon.db.char.importedCooldownLayouts
  if not expected then
    return
  end
  Addon.db.char.importedCooldownLayouts = nil

  local saved = ReadLayouts(C_CooldownViewer.GetLayoutData())
  local names = {}
  for _, name in pairs(saved and saved[FIELD_NAMES] or {}) do
    names[name] = true
  end
  for _, name in ipairs(expected) do
    if not names[name] then
      Addon:Print("The game did not save the imported Cooldown Manager layouts.")
      return
    end
  end
  Addon:Print("Cooldown Manager layouts added: " .. table.concat(expected, ", "))
end

local DataLoadedFrame = CreateFrame("Frame")
DataLoadedFrame:RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED")
DataLoadedFrame:SetScript("OnEvent", function(self, event)
  self:UnregisterEvent(event)
  ReportImportedLayouts()
end)
