local _, ns = ...

local Glow = ns.Glow
local ProcGlow = {}
ns.ProcGlow = ProcGlow

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local next = next
local pairs = pairs

local SLOT_KEY = "proc"
-- Buffs from other players count too.
local AURA_FILTER = "HELPFUL|INCLUDE_NAME_PLATE_ONLY"
-- With the offset inside Glow.Create this clears the aura button that covers an icon or bar.
local FRAME_LEVEL_OFFSET = 3

local states = {}
local pending = {}
local pendingFrame = CreateFrame("Frame")
pendingFrame:Hide()

local function CanApply(state)
  return not InCombatLockdown() and (state.button or state.host):CanBeAccessedInContext()
end

local function HasSameSpells(left, right)
  if left == right then
    return true
  end
  if not left or not right then
    return false
  end
  for spellID in pairs(left) do
    if not right[spellID] then
      return false
    end
  end
  for spellID in pairs(right) do
    if not left[spellID] then
      return false
    end
  end
  return true
end

local function CreateContainer(state)
  local host = state.host
  local container = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate")
  container:SetSize(1, 1)
  container:SetPoint("CENTER", host, "CENTER")
  container:SetFrameLevel(host:GetFrameLevel() + FRAME_LEVEL_OFFSET)
  container:SetUnit("player")
  state.container = container
  state.slotSpellIDs = state.spellIDs
  container:AddAuraSlot(SLOT_KEY, AURA_FILTER, {
    candidateFilters = { includeSpellIDs = state.spellIDs },
    initializeFrame = function(button)
      state.button = button
      button:ClearAllPoints()
      button:SetAllPoints(host)
      button:SetFrameLevel(container:GetFrameLevel() + 1)
      button:EnableMouse(false)
      state.glow = Glow.Create(button, state.width, state.height, state.style, state.color, state.design)
    end,
  })
end

local function Apply(state)
  local container = state.container
  if not state.spellIDs then
    if container then
      container:SetEnabled(false)
      container:Hide()
    end
    return
  end

  if not container then
    CreateContainer(state)
    container = state.container
  else
    if not HasSameSpells(state.slotSpellIDs, state.spellIDs) then
      state.slotSpellIDs = state.spellIDs
      container:SetAuraSlotCandidateFilters(SLOT_KEY, { includeSpellIDs = state.spellIDs })
    end
    Glow.Configure(state.glow, state.width, state.height, state.style, state.color, state.design)
  end
  container:SetEnabled(true)
  container:Show()
end

local function RequestApply(state)
  if CanApply(state) then
    pending[state] = nil
    Apply(state)
    return
  end

  if next(pending) == nil then
    pendingFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    pendingFrame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
  end
  pending[state] = true
end

local function ApplyPending()
  for state in pairs(pending) do
    if CanApply(state) then
      pending[state] = nil
      Apply(state)
    end
  end
  if next(pending) == nil then
    pendingFrame:UnregisterAllEvents()
  end
end

-- Glows on host while the player has one of the buffs in spellIDs, a set. Without spellIDs the glow
-- is off. Blizzard tracks the buff, and the glow hides, fades and scales with host.
function ProcGlow.Configure(host, spellIDs, width, height, style, color, design)
  local state = states[host]
  if not state then
    if not spellIDs then
      return
    end
    state = { host = host }
    states[host] = state
  elseif not spellIDs then
    if state.spellIDs then
      state.spellIDs = nil
      RequestApply(state)
    end
    return
  elseif HasSameSpells(state.spellIDs, spellIDs)
    and state.width == width and state.height == height
    and state.style == style and state.color == color and state.design == design
  then
    return
  end

  state.spellIDs = spellIDs
  state.width = width
  state.height = height
  state.style = style
  state.color = color
  state.design = design
  RequestApply(state)
end

function ProcGlow.Resize(host, width, height)
  local state = states[host]
  if not state or state.width == width and state.height == height then
    return
  end

  state.width = width
  state.height = height
  if state.spellIDs then
    RequestApply(state)
  end
end

local P = select(1, ns.Pleebug:DropIn(ProcGlow, { name = "Core.ProcGlow" }))
CreateContainer = P:Def("ProcGlow.CreateContainer", CreateContainer)
Apply = P:Def("ProcGlow.Apply", Apply)
ApplyPending = P:Def("ProcGlow.ApplyPending", ApplyPending)
ProcGlow.Configure = P:Def("ProcGlow.Configure", ProcGlow.Configure)
ProcGlow.Resize = P:Def("ProcGlow.Resize", ProcGlow.Resize)

-- Restrictions can still be active while their events arrive, so this waits for the next frame.
pendingFrame:SetScript("OnEvent", pendingFrame.Show)
pendingFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()
  ApplyPending()
end)
