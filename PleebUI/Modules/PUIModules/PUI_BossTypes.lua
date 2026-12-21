local _, ns = ...
if not ns.Client.IsForever then return end
if ns.BossTypes then return end
local P = ns.Pleebug and ns.Pleebug:DropIn({})

local BossTypes = {}
ns.BossTypes = BossTypes

-- Raid entries pair the base creature type ID with a race or family.
local typeNames = { "Beast", "Dragonkin", "Demon", "Elemental", "Giant", "Undead", "Humanoid" }
local nightElf = { 7, "Night Elf" }
local instances = {
  -- Onyxia's Lair
  [249] = { [10184] = { 2, "Black Dragon" } },
  -- Hyjal Summit
  [2981] = {
    [249790] = { 7, "Keeper of the Grove" }, [250076] = { 4, "Plant" },
    [250081] = nightElf, [250080] = { 5, "Mountain Giant" }, [261790] = { 2, "Faerie Dragon" },
    [257638] = nightElf, [250071] = { 1, "Hippogryph" }, [250070] = { 4, "Mistlurker" },
    [250075] = { 6, "Wild God" }, [254472] = { 6, "Banshee" }, [250077] = { 6, "Banshee" },
    [249787] = nightElf, [253861] = nightElf, [250073] = { 7, "Bear" },
    [254160] = nightElf, [254161] = nightElf, [250074] = nightElf,
    [250082] = nightElf, [250083] = nightElf, [250084] = nightElf, [250085] = nightElf,
    [250078] = { 2, "Green Dragon" }, [250079] = nightElf,
  },
  -- The Barrow Deeps
  [3052] = {
    [259867] = { 1, "Yeti" }, [259904] = { 7, "Furbolg" },
    [259902] = { 1, "Spider" }, [271308] = { 1, "Spider" },
    [259866] = { 4, "Water Elemental" }, [259907] = { 5, "Colossus" },
    [259911] = nightElf, [259905] = { 3, "Incubus" }, [259906] = { 3, "Succubus" },
    [259912] = nightElf, [259913] = { 3, "Pit Lord" },
  },
  -- Uldaman
  [70] = {
    [7228] = "Titan-forged", [7206] = "Golem", [4854] = true, [6910] = true, [7023] = "Golem",
    [7291] = "Dark Iron Dwarf", [2748] = "Titan-forged", [6907] = "Dwarf", [6908] = "Dwarf",
    [6906] = "Dwarf",
  },
  -- Zul'Farrak
  [209] = {
    [8127] = "Troll", [7796] = "Troll", [7275] = "Troll", [7604] = true, [7273] = true, [10082] = "Troll",
    [7272] = "Troll", [10080] = "Troll", [7271] = "Troll", [10081] = "Troll", [7795] = "Troll",
    [7267] = "Troll", [7797] = "Troll",
  },
  -- Maraudon
  [349] = {
    [12258] = "Plant", [12203] = "Mountain Giant", [13596] = true, [13282] = true, [12236] = "Satyr",
    [12225] = true, [13601] = true, [12201] = "Earth Elemental", [13738] = true, [12237] = true,
    [13739] = true,
  },
  -- Temple of Atal'Hakkar
  [109] = {
    [5710] = "Troll", [5711] = "Troll", [5720] = true, [5721] = true, [5719] = true, [5722] = true,
    [8580] = "Troll", [5708] = true, [8440] = true, [5709] = true, [5712] = "Troll", [5713] = "Troll",
    [5714] = "Troll", [5715] = "Troll", [5716] = "Troll", [5717] = "Troll",
  },
  -- Alcaz Prison
  [2994] = {
    [255391] = "Dwarf", [256236] = true, [255997] = "Naga", [257016] = true, [255702] = true,
    [255707] = true,
  },
  -- Blackrock Depths
  [230] = {
    [9025] = true, [9027] = "Orc", [9029] = "Worgen", [9030] = "Ogre", [9032] = true,
    [9056] = "Dark Iron Dwarf", [9016] = true, [8983] = "Dark Iron Dwarf", [9019] = "Dark Iron Dwarf",
    [9018] = true, [9319] = "Dark Iron Dwarf", [9028] = "Troll", [9031] = true, [9024] = true,
    [9041] = "Dark Iron Dwarf", [9042] = true, [9476] = "Dark Iron Dwarf", [9017] = "Fire Elemental",
    [9033] = "Dark Iron Dwarf", [9502] = "Golem", [9156] = true, [8923] = "Golem", [9938] = true,
    [8929] = "Dwarf", [16059] = "Dwarf", [9537] = "Dark Iron Dwarf", [9499] = true, [9543] = true,
    [9034] = "Dark Iron Dwarf", [9035] = "Dark Iron Dwarf", [9036] = "Dark Iron Dwarf",
    [9037] = "Dark Iron Dwarf", [9038] = "Dark Iron Dwarf", [9039] = "Dark Iron Dwarf",
    [9040] = "Dark Iron Dwarf",
  },
  -- Blackrock Spire
  [229] = {
    [10263] = true, [9196] = "Ogre", [9237] = "Troll", [10596] = true, [10584] = "Ogre", [10220] = "Wolf",
    [9718] = "Orc", [9219] = "Ogre", [9218] = "Ogre", [9217] = "Ogre", [9236] = "Troll", [9596] = "Orc",
    [10376] = true, [9736] = "Orc", [10268] = "Wolf", [9568] = true, [16080] = true,
    [9816] = "Fire Elemental", [10509] = "Orc", [10339] = true, [10430] = true, [10264] = true,
    [10899] = "Orc", [10429] = "Orc", [10363] = true, [16042] = true,
  },
  -- Dire Maul
  [429] = {
    [14354] = true, [13280] = true, [11492] = "Satyr", [11490] = "Satyr", [14327] = true, [16097] = true,
    [14326] = "Ogre", [14323] = "Ogre", [14325] = "Ogre", [11501] = "Ogre", [14322] = "Ogre",
    [14321] = "Ogre", [14324] = "Ogre", [11489] = "Plant", [11487] = true, [11486] = true, [11488] = true,
    [11467] = true, [11496] = true, [14506] = true,
  },
  -- Scholomance
  [289] = {
    [14861] = true, [10503] = true, [14516] = true, [10433] = true, [10508] = true, [11261] = true,
    [10507] = true, [10502] = true, [10506] = true, [11622] = true, [10432] = true, [10505] = true,
    [10901] = true, [10504] = true, [1853] = true, [16118] = "Ogre",
  },
  -- Stratholme
  [329] = {
    [10393] = true, [10558] = true, [11143] = true, [11032] = true, [10997] = true, [11082] = true,
    [10516] = true, [10808] = true, [11120] = true, [10811] = true, [10813] = true, [10435] = true,
    [11121] = true, [10437] = true, [10439] = true, [10809] = true, [10436] = true, [10438] = true,
    [10440] = true, [16101] = true, [16102] = true, [10812] = true, [11058] = true,
  },
  -- Blackmaw Hold
  [2974] = {
    [247195] = true, [247206] = "Satyr", [247209] = "Furbolg", [247198] = "Swine", [247234] = "Satyr",
    [247207] = "Furbolg", [247231] = true, [269104] = true, [269111] = true, [250034] = true,
    [247412] = true, [269151] = true,
  },
  -- Shaper's Terrace
  [3001] = {
    [253201] = "Dinosaur", [261813] = true, [261812] = true, [262127] = "Dinosaur", [261811] = "Dinosaur",
    [253218] = "Dinosaur", [261974] = "Dinosaur", [262297] = "Dinosaur", [262081] = "Dinosaur",
    [272561] = "Dinosaur", [261809] = "Titan-forged", [261993] = true,
  },
}

local function ResolveBoss(guid)
  local map, npc = guid:match("^Creature%-%d+%-%d+%-(%d+)%-%d+%-(%d+)%-")
  if not map then return end
  local bosses = instances[tonumber(map)]
  local entry = bosses and bosses[tonumber(npc)]
  if type(entry) == "table" then return true, entry[2], entry[1] end
  if entry == true then return true end
  if entry then return true, entry end
end

-- Only the public GUID and static database result are reusable across consumers.
local lastGUID, lastKnown, lastSubtype, lastTypeID
function BossTypes.Lookup(guid)
  if not canaccessvalue(guid) or not guid then return end
  if guid ~= lastGUID then
    lastGUID = guid
    lastKnown, lastSubtype, lastTypeID = ResolveBoss(guid)
  end
  return lastKnown, lastSubtype, lastTypeID
end

function BossTypes.CreatureType(unit, raidType)
  local kind, id = UnitCreatureType(unit)
  if raidType and canaccessallvalues(kind, id) and (not id or id == 0 or id == 10 or not kind or kind == "") then
    return typeNames[raidType], raidType
  end
  return kind, id
end

function BossTypes.SetCreatureText(label, unit, empty)
  local _, detail, raidType = BossTypes.Lookup(UnitGUID(unit))
  local kind, id = BossTypes.CreatureType(unit, raidType)
  if not canaccessallvalues(kind, id) then
    label:SetText(kind)
    return
  end
  if not kind or kind == "" then
    label:SetText(empty)
    return
  end

  if not detail then
    detail = UnitCreatureFamily(unit)
    if id == 7 and canaccessvalue(detail) and (not detail or detail == "") then
      detail = UnitRace(unit)
    end
  end
  if not canaccessvalue(detail) then
    label:SetFormattedText("%s  %s", kind, detail)
  elseif detail and detail ~= "" and detail ~= kind then
    label:SetFormattedText("%s · %s", kind, detail)
  else
    label:SetText(kind)
  end
end
if P then BossTypes.SetCreatureText = P:Def("BossTypes.SetCreatureText", BossTypes.SetCreatureText) end
