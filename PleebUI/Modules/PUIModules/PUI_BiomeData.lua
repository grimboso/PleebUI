local _, ns = ...
if not ns.Client.IsForever then return end
if ns.Biomes then return end

local Biomes = {}
ns.Biomes = Biomes
local P = ns.Pleebug and ns.Pleebug:DropIn({})
local colors = {
  Forest = "83D565", Marsh = "55CBB7", Wasteland = "D1A574",
  Desert = "FFD56E", Snow = "B9E6FF", Mountain = "B7C4D5",
  Haunted = "BB96FF", Underground = "BFAFA1", City = "FFB655", Volcanic = "FF704D",
}

local lines = {}
local function Line(...)
  local keys = { ... }
  local key = table.concat(keys, ",")
  if not lines[key] then
    local names = {}
    for i, name in ipairs(keys) do
      names[i] = "|cff" .. colors[name] .. name .. "|r"
    end
    lines[key] = { keys = keys, text = table.concat(names, " |cffaaaaaa·|r ") }
  end
  return lines[key]
end

local maps, instances, zones, places, subzones = {}, {}, {}, {}, {}
-- Equal biome tags can have different zone-specific equipment bonuses.
local function NamedLine(name, ...)
  local line = Line(...)
  return { text = line.text, keys = line.keys, zone = name }
end

local function Map(id, name, ...)
  local line = NamedLine(name, ...)
  maps[id], zones[name] = line, line
end

local function Instance(id, name, ...)
  local line = NamedLine(name, ...)
  instances[id], instances[name] = line, line
end

local function IndexArea(index, areaID, name, value)
  index[name] = value
  local localized = C_Map.GetAreaInfo(areaID)
  if canaccessvalue(localized) and localized and localized ~= "" then index[localized] = value end
end

local function Place(id, name, ...)
  IndexArea(places, id, name, Line(...))
end

local function Dungeon(instanceID, areaID, name, ...)
  local line = Line(...)
  instances[instanceID] = line
  IndexArea(instances, areaID, name, line)
end

local function Subzone(map, id, name, ...)
  local overrides = subzones[map] or {}
  subzones[map] = overrides
  IndexArea(overrides, id, name, NamedLine(name, ...))
end

-- Forever 1.60.1 area classifications. Instance IDs and UI map IDs are separate namespaces.
Map(1411, "Durotar", "Wasteland", "Desert")
Map(1412, "Mulgore", "Forest", "Mountain")
Map(1413, "The Barrens", "Wasteland", "Desert", "Mountain")
Map(1416, "Alterac Mountains", "Snow", "Mountain")
Map(1417, "Arathi Highlands", "Forest", "Mountain")
Map(1418, "Badlands", "Wasteland", "Desert", "Mountain")
Map(1419, "Blasted Lands", "Wasteland", "Desert")
Map(1420, "Tirisfal Glades", "Forest", "Wasteland", "Haunted")
Map(1421, "Silverpine Forest", "Forest", "Wasteland", "Haunted")
Map(1422, "Western Plaguelands", "Forest", "Wasteland", "Haunted")
Map(1423, "Eastern Plaguelands", "Forest", "Wasteland", "Haunted")
Map(1424, "Hillsbrad Foothills", "Forest", "Mountain")
Map(1425, "The Hinterlands", "Forest", "Mountain")
Map(1426, "Dun Morogh", "Forest", "Snow", "Mountain")
Map(1427, "Searing Gorge", "Wasteland", "Mountain")
Map(1428, "Burning Steppes", "Wasteland", "Mountain")
Map(1429, "Elwynn Forest", "Forest")
Map(1430, "Deadwind Pass", "Wasteland", "Mountain", "Haunted")
Map(1431, "Duskwood", "Forest", "Haunted")
Map(1432, "Loch Modan", "Forest", "Mountain")
Map(1433, "Redridge Mountains", "Forest", "Mountain")
Map(1434, "Stranglethorn Vale", "Forest", "Mountain")
Map(1435, "Swamp of Sorrows", "Forest", "Marsh", "Haunted")
Map(1436, "Westfall", "Forest", "Wasteland")
Map(1437, "Wetlands", "Forest", "Marsh")
Map(1438, "Teldrassil", "Forest")
Map(1439, "Darkshore", "Forest", "Marsh")
Map(1440, "Ashenvale", "Forest")
Map(1441, "Thousand Needles", "Desert", "Mountain")
Map(1442, "Stonetalon Mountains", "Forest", "Mountain")
Map(1443, "Desolace", "Wasteland", "Desert")
Map(1444, "Feralas", "Forest", "Marsh")
Map(1445, "Dustwallow Marsh", "Forest", "Marsh")
Map(1446, "Tanaris", "Wasteland", "Desert")
Map(1447, "Azshara", "Forest", "Mountain")
Map(1448, "Felwood", "Forest", "Wasteland", "Haunted")
Map(1449, "Un'Goro Crater", "Forest", "Marsh")
Map(1450, "Moonglade", "Forest")
Map(1451, "Silithus", "Wasteland", "Desert")
Map(1452, "Winterspring", "Forest", "Snow", "Mountain")
Map(1453, "Stormwind City", "Forest", "City")
Map(1454, "Orgrimmar", "Wasteland", "Desert", "City")
Map(1455, "Ironforge", "Underground", "City")
Map(1456, "Thunder Bluff", "Mountain", "City")
Map(1457, "Darnassus", "Forest", "City")
Map(1458, "Undercity", "Wasteland", "Haunted", "Underground", "City")
Map(2482, "Mount Hyjal", "Forest", "Mountain")
Map(2521, "Zephras Isle", "Forest", "Mountain")
maps[2665] = maps[2521]
Map(2524, "Darkspear Islands", "Forest")
Map(2548, "Riverglades", "Forest", "Marsh")
Map(2652, "Shen'dralas", "Forest", "Wasteland", "Haunted")

Subzone(1434, 2177, "Battle Ring", "Forest", "Mountain")
Subzone(1444, 3217, "The Maul", "Forest", "Marsh")
Subzone(1434, 35, "Booty Bay", "Forest", "City")
Subzone(1444, 489, "Thalanaar", "Forest")
Subzone(1446, 976, "Gadgetzan", "City")
Subzone(1451, 3478, "Gates of Ahn'Qiraj", "Desert", "City")
Subzone(1452, 2255, "Everlook", "City")
Place(25, "Blackrock Mountain", "Mountain", "City")

for mapID, areaID in pairs({ [2482] = 16004, [2548] = 16591, [2652] = 16651 }) do
  local localized = C_Map.GetAreaInfo(areaID)
  if canaccessvalue(localized) and localized and localized ~= "" then zones[localized] = maps[mapID] end
end

Place(3428, "Ahn'Qiraj", "Desert", "City")
Place(16544, "City of Dalaran", "City")
Place(16554, "Blackmaw Hold", "Forest", "Mountain", "Underground", "City")
Place(16558, "Dalaran", "City")
Place(16593, "Zephras Isle", "Forest", "Mountain")
Place(16606, "Darkspear Islands", "Forest")
Place(16638, "Valanaar", "Forest", "Mountain", "City")
Place(16667, "The Shaper's Terrace", "Forest", "Marsh")

Instance(30, "Alterac Valley", "Forest", "Snow", "Mountain")
Instance(33, "Shadowfang Keep", "Forest", "Haunted", "City")
Instance(34, "The Stockade", "Underground", "City")
Instance(36, "The Deadmines", "Underground", "City")
Instance(43, "Wailing Caverns", "Marsh", "Underground")
Instance(47, "Razorfen Kraul", "Wasteland", "City")
Instance(48, "Blackfathom Deeps", "City")
Instance(70, "Uldaman", "Desert", "Underground", "City")
Instance(90, "Gnomeregan", "Underground", "City")
Instance(109, "The Temple of Atal'Hakkar", "Marsh", "Haunted", "City")
Instance(129, "Razorfen Downs", "Wasteland", "Haunted", "City")
Instance(189, "Scarlet Monastery", "Haunted", "City")
Instance(209, "Zul'Farrak", "Wasteland", "Desert", "Haunted", "City")
Instance(229, "Blackrock Spire", "Underground", "City")
Instance(230, "Blackrock Depths", "Underground", "City")
Instance(249, "Onyxia's Lair", "Underground", "Volcanic")
Instance(289, "Scholomance", "Haunted", "City")
Instance(309, "Zul'Gurub", "Forest", "Haunted", "City")
Instance(329, "Stratholme", "Wasteland", "Haunted", "City")
Instance(349, "Maraudon", "Marsh", "Haunted", "Underground")
Instance(389, "Ragefire Chasm", "Underground")
Instance(409, "Molten Core", "Underground")
Instance(429, "Dire Maul", "Forest", "Haunted", "City")
Instance(469, "Blackwing Lair", "Underground", "City")
Instance(489, "Warsong Gulch", "Forest", "City")
Instance(509, "Ruins of Ahn'Qiraj", "Desert", "City")
Instance(529, "Arathi Basin", "Forest", "Mountain")
Instance(531, "Temple of Ahn'Qiraj", "Desert", "City")
Instance(533, "Naxxramas", "Haunted", "City")

Dungeon(2970, 16550, "The Drowned City", "Marsh", "Haunted", "City")
Dungeon(2974, 16554, "Blackmaw Hold", "Forest", "Mountain", "Underground", "City")
Dungeon(3001, 16667, "The Shaper's Terrace", "Forest", "Marsh")
Dungeon(2994, 16620, "Alcaz Prison", "Underground", "City")
Dungeon(2998, 16732, "Excavation Site: Wetlands", "Forest", "Marsh")
Dungeon(2999, 16611, "Ruins of Lordaeron", "Wasteland", "Haunted", "City")
Dungeon(3039, 16842, "Krol'dok Stronghold", "Forest", "Mountain", "City")
Dungeon(3065, 16919, "The Hall of Thanes", "Haunted", "Underground", "City")

-- Room names are scoped to their raid. The entrance and unlisted rooms use the raid's base biomes.
local raidIDs = {}
IndexArea(raidIDs, 16597, "Hyjal Summit", 2981)
IndexArea(raidIDs, 16871, "The Barrow Deeps", 3052)
local summit, deeps = {}, {}
local rooms = { [2981] = summit, [3052] = deeps }
instances[2981] = NamedLine("Hyjal Summit", "Forest", "Mountain")
instances[3052] = Line("Underground")

IndexArea(summit, 16587, "Southern Peaks", Line("Snow"))
IndexArea(summit, 16590, "Verdant Labyrinth", Line("Haunted"))
IndexArea(summit, 16805, "The Undergrove", Line("Marsh", "Haunted", "Underground"))
IndexArea(summit, 17845, "Dreambound Pinnacle", instances[2981])

local frozen = Line("Snow", "Underground")
local prison = Line("Wasteland", "Underground", "City")
local forest = Line("Forest", "Marsh")
IndexArea(deeps, 17179, "Shimmering Cavern", frozen)
IndexArea(deeps, 17180, "The Barrow Deeps", Line("Haunted", "Underground"))
IndexArea(deeps, 17181, "Vor'danar Prison", prison)
IndexArea(deeps, 17182, "Vault of Chains", prison)
IndexArea(deeps, 17183, "Blackmaw Den", forest)
IndexArea(deeps, 17184, "Seat of the Raven", Line("Snow", "Underground", "City"))
IndexArea(deeps, 17185, "Fungi Forest", forest)
IndexArea(deeps, 17186, "Lucent Grotto", frozen)
IndexArea(deeps, 17187, "Silken Hollow", Line("Marsh"))
IndexArea(deeps, 17188, "Lair of the Seer", forest)
IndexArea(deeps, 17189, "The Shadow Expanse", instances[3052])
deeps["Vor'danaar Prison"] = prison
deeps["Prison of Desire"] = prison
deeps["Enfeeblement Chamber"] = prison

local function LocationLine()
  local name, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
  if not canaccessvalue(kind) then return end
  if kind ~= "none" then
    if not canaccessvalue(instanceID) then instanceID = nil end
    if not canaccessvalue(name) then name = nil end
    if not instances[instanceID] then instanceID = raidIDs[name] end
    local overrides = rooms[instanceID]
    if overrides then
      local room = GetSubZoneText()
      if canaccessvalue(room) and overrides[room] then return overrides[room] end
    end
    return instances[instanceID] or instances[name] or places[name]
  end

  local sub = GetSubZoneText()
  if not canaccessvalue(sub) then return end
  if places[sub] then return places[sub] end

  local id = C_Map.GetBestMapForUnit("player")
  local mapName
  for depth = 1, 6 do
    if not canaccessvalue(id) or not id or id == 0 then break end
    local overrides = subzones[id]
    if overrides and overrides[sub] then return overrides[sub] end
    if maps[id] then return maps[id] end
    local info = C_Map.GetMapInfo(id)
    if not canaccessvalue(info) or not info or not canaccessvalue(info.mapType) then break end
    if not mapName and canaccessvalue(info.name) then mapName = info.name end
    if info.mapType <= Enum.UIMapType.Zone then break end
    if not canaccessvalue(info.parentMapID) then break end
    id = info.parentMapID
  end
  local zone = GetRealZoneText()
  if not canaccessvalue(zone) then return end
  return places[zone] or zones[zone] or places[mapName] or zones[mapName]
end
if P then LocationLine = P:Def("LocationLine", LocationLine) end

function Biomes.BannerAnchor()
  local pvp = PVPArenaTextString:GetText()
  return canaccessvalue(pvp) and pvp and pvp ~= "" and PVPArenaTextString or SubZoneTextString
end
if P then Biomes.BannerAnchor = P:Def("Biomes.BannerAnchor", Biomes.BannerAnchor) end

local zoneEvents = CreateFrame("Frame")
local listeners = {}
local current, pending, entering
local verified, updatingLocation

function Biomes.SetVerifiedLocation(location)
  local previous = verified or current
  verified = location
  local display = verified or current
  if updatingLocation or display == previous then return end
  for listener, useVerified in pairs(listeners) do
    if useVerified then listener(display, true, false) end
  end
end

local function UpdateLocation()
  pending = nil
  local previous = current
  local previousDisplay = verified or current
  current = LocationLine()
  local changed = current ~= previous
  if entering or changed then
    -- Let the verifier recompute for this location before updating the display.
    verified = nil
    updatingLocation = true
    for listener, useVerified in pairs(listeners) do
      if not useVerified then listener(current, changed) end
    end
    updatingLocation = false
    local display = verified or current
    for listener, useVerified in pairs(listeners) do
      if useVerified then listener(display, display ~= previousDisplay, true) end
    end
  end
  entering = nil
end
if P then UpdateLocation = P:Def("UpdateLocation", UpdateLocation) end

local function QueueLocation(_, event)
  if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then entering = true end
  -- Subzone text can settle after the map event.
  if not pending then pending = C_Timer.NewTimer(0.2, UpdateLocation) end
end
if P then QueueLocation = P:Def("QueueLocation", QueueLocation) end
zoneEvents:SetScript("OnEvent", QueueLocation)

function Biomes.Subscribe(listener, useVerified)
  if not next(listeners) then
    zoneEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
    zoneEvents:RegisterEvent("ZONE_CHANGED")
    zoneEvents:RegisterEvent("ZONE_CHANGED_INDOORS")
    zoneEvents:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    current = LocationLine()
  end
  listeners[listener] = useVerified == true
  if useVerified and verified then return verified end
  return current
end
if P then Biomes.Subscribe = P:Def("Biomes.Subscribe", Biomes.Subscribe) end

function Biomes.Unsubscribe(listener)
  listeners[listener] = nil
  if next(listeners) then return end
  zoneEvents:UnregisterAllEvents()
  if pending then pending:Cancel() end
  current, pending, entering, verified = nil, nil, nil, nil
end
if P then Biomes.Unsubscribe = P:Def("Biomes.Unsubscribe", Biomes.Unsubscribe) end
