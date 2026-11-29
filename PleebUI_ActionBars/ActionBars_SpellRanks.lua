local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local Core = ns.ActionBarsCore
local bank = Enum.SpellBookSpellBank.Player
local events = CreateFrame("Frame")
local pending = false
local enabled, waitingForBook

local function Upgrade()
  if InCombatLockdown() then
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  events:UnregisterEvent("PLAYER_REGEN_ENABLED")
  if GetCursorInfo() then
    events:RegisterEvent("CURSOR_CHANGED")
    return
  end
  events:UnregisterEvent("CURSOR_CHANGED")

  local lowerRanks, learnedRanks, failedRanks = {}, {}, {}
  local known = ns.Addon.ActionBarsDB.char.spellRanks
  for lineIndex = 1, C_SpellBook.GetNumSpellBookSkillLines() do
    local line = C_SpellBook.GetSpellBookSkillLineInfo(lineIndex)
    if line and not line.offSpecID then
      local highest, lower = {}, {}
      for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
        if item and item.itemType == Enum.SpellBookItemType.Spell and item.spellID and item.name and not item.isPassive then
          if C_SpellBook.IsSpellBookItemLowRank(slot, bank) then
            lower[item.spellID] = item.name
          else
            highest[item.name] = { id = item.spellID, slot = slot, name = item.name }
          end
        end
      end
      for id, name in pairs(lower) do
        local rank = highest[name]
        if rank and known[name] ~= rank.id then
          lowerRanks[id], learnedRanks[name] = rank, rank.id
        end
      end
    end
  end

  if not next(lowerRanks) then return end
  for action = 1, 180 do
    local kind, id = GetActionInfo(action)
    local rank = not issecretvalue(kind) and kind == "spell" and not issecretvalue(id) and id and lowerRanks[id]
    if rank then
      C_SpellBook.PickupSpellBookItem(rank.slot, bank)
      if GetCursorInfo() == "spell" then
        PlaceAction(action)
        ClearCursor()
      end
      local _, placedID = GetActionInfo(action)
      if issecretvalue(placedID) or placedID ~= rank.id then failedRanks[rank.name] = true end
    end
  end
  for name, id in pairs(learnedRanks) do
    if not failedRanks[name] then known[name] = id end
  end
end

local function QueueUpgrade()
  if pending then return end
  pending = true
  C_Timer.After(0, function()
    pending = false
    if enabled then Upgrade() end
  end)
end

events:SetScript("OnEvent", function(_, event)
  if event == "SPELLS_CHANGED" then
    if not waitingForBook then return end
    waitingForBook = false
  elseif event == "PLAYER_ENTERING_WORLD" then
    events:UnregisterEvent("PLAYER_ENTERING_WORLD")
    waitingForBook = true
  elseif event == "LEARNED_SPELL_IN_SKILL_LINE" then
    waitingForBook = true
  end
  QueueUpgrade()
end)

function Core:ApplySpellRankUpgrades(active)
  if enabled == active then return end
  enabled = active
  events:UnregisterAllEvents()
  waitingForBook = active
  if not active then return end
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("SPELLS_CHANGED")
  events:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
  QueueUpgrade()
end
