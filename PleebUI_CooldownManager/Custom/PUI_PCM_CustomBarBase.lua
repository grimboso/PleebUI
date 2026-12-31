local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local _G = _G
local C_Spell = _G.C_Spell
local CreateFrame = _G.CreateFrame
local GetShapeshiftForm = _G.GetShapeshiftForm
local GetShapeshiftFormInfo = _G.GetShapeshiftFormInfo
local InCombatLockdown = _G.InCombatLockdown
local IsInInstance = _G.IsInInstance
local IsMounted = _G.IsMounted
local IsResting = _G.IsResting
local UnitCanAssist = _G.UnitCanAssist
local UnitCanAttack = _G.UnitCanAttack
local UnitExists = _G.UnitExists
local issecretvalue = _G.issecretvalue
local ipairs = _G.ipairs
local next = _G.next
local pairs = _G.pairs
local select = _G.select
local tostring = _G.tostring
local type = _G.type
local wipe = _G.wipe

local Cooldowns = ns.Modules.CooldownManager
local FrameUtil = ns.FrameUtil
local PCMPresentation = ns.PCMPresentation
local Pixel = ns.Pixel
local Round = Pixel.Round
local Clamp = ns.Util.Clamp
local CopyColor = ns.Util.CopyColor
local CopyValue = ns.Util.CopyValue
local UnpackColor = ns.Util.UnpackColor

local CustomBars = {
  inCombat = InCombatLockdown(),
}
ns.PCMCustomBars = CustomBars

local P = ns.Pleebug:DropIn(CustomBars, { name = "PCM", bucket = "CustomBarBase" })

local movers = {}
local auraStates = setmetatable({}, { __mode = "k" })

-- Remembers which Cooldown Manager entry an aura tracker uses, by its settings table.
function CustomBars.GetAuraState(cfg)
  local state = auraStates[cfg]
  if not state then
    state = {}
    auraStates[cfg] = state
  end
  return state
end

function CustomBars.UpdateCombatState(event)
  CustomBars.inCombat = event == "PLAYER_REGEN_DISABLED"
end

-- Druid forms that take the place of a mount.
local MOUNT_FORM_SPELL_IDS = { [783] = true, [210053] = true }

local LOCATION_RULES = {
  party = "hideInDungeon",
  raid = "hideInRaid",
  pvp = "hideInPvP",
  arena = "hideInPvP",
  scenario = "hideInScenario",
}

local LOCATION_EVENTS = { ZONE_CHANGED_NEW_AREA = true }

-- The value is a unit for events that are registered for one unit.
local RULE_EVENTS = {
  hideMounted = { PLAYER_MOUNT_DISPLAY_CHANGED = true, UPDATE_SHAPESHIFT_FORM = true },
  hideResting = { PLAYER_UPDATE_RESTING = true },
  hideInWorld = LOCATION_EVENTS,
  hideInDungeon = LOCATION_EVENTS,
  hideInRaid = LOCATION_EVENTS,
  hideInPvP = LOCATION_EVENTS,
  hideInScenario = LOCATION_EVENTS,
  target = { PLAYER_TARGET_CHANGED = true, UNIT_FACTION = "target" },
  form = { UPDATE_SHAPESHIFT_FORM = true },
}

-- 0 without a form.
local function GetFormSpellID()
  local index = GetShapeshiftForm()
  return index > 0 and select(4, GetShapeshiftFormInfo(index)) or 0
end

local function IsTargetAllowed(target)
  if target == "ENEMY" then
    return UnitCanAttack("player", "target")
  elseif target == "FRIENDLY" then
    return UnitCanAssist("player", "target")
  end
  return UnitExists("target")
end

-- An icon for a missing debuff would also show without an enemy to put it on.
local function NeedsEnemyTarget(cfg)
  local state = auraStates[cfg]
  return state ~= nil and state.needsEnemyTarget == true
end

function CustomBars.SetEnemyTargetNeeded(cfg, needed)
  if NeedsEnemyTarget(cfg) ~= needed then
    CustomBars.GetAuraState(cfg).needsEnemyTarget = needed
    CustomBars.UpdateRuleEvents()
  end
end

-- A tracker is hidden as soon as one of its rules matches. Trackers without rules have no table.
function CustomBars.IsHiddenByRules(cfg)
  if NeedsEnemyTarget(cfg) and not IsTargetAllowed("ENEMY") then
    return true
  end

  local rules = cfg.visibilityRules
  if not rules then
    return false
  end

  if rules.hideMounted and (IsMounted() or MOUNT_FORM_SPELL_IDS[GetFormSpellID()]) then
    return true
  end
  if rules.hideResting and IsResting() then
    return true
  end
  if rules.target and not IsTargetAllowed(rules.target) then
    return true
  end
  if rules.form and rules.form ~= GetFormSpellID() then
    return true
  end
  local _, instanceType = IsInInstance()
  return rules[LOCATION_RULES[instanceType] or "hideInWorld"] == true
end

function CustomBars.GetVisibilityRule(cfg, key)
  local rules = cfg.visibilityRules
  return rules and rules[key]
end

-- A rule that is off is stored as nil.
function CustomBars.SetVisibilityRule(cfg, key, value)
  local rules = cfg.visibilityRules or {}
  rules[key] = value or nil
  cfg.visibilityRules = next(rules) and rules or nil
end

local ruleHosts = {}
local ruleFrame = CreateFrame("Frame")

-- forEach calls its argument with every active tracker and its settings.
function CustomBars.RegisterRuleHost(forEach, applyVisibility)
  ruleHosts[#ruleHosts + 1] = {
    forEach = forEach,
    applyVisibility = applyVisibility,
    applyRules = function(tracker, cfg)
      if cfg.visibilityRules or NeedsEnemyTarget(cfg) then
        applyVisibility(tracker, cfg)
      end
    end,
  }
end

local function RegisterRuleEvents(_, cfg)
  local rules = cfg.visibilityRules
  local needsEnemyTarget = NeedsEnemyTarget(cfg)
  if not rules and not needsEnemyTarget then
    return
  end

  ruleFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  for key, events in pairs(RULE_EVENTS) do
    if rules and rules[key] or needsEnemyTarget and key == "target" then
      for event, unit in pairs(events) do
        if unit == true then
          ruleFrame:RegisterEvent(event)
        else
          ruleFrame:RegisterUnitEvent(event, unit)
        end
      end
    end
  end
end

-- Only events that a rule in use needs are registered.
function CustomBars.UpdateRuleEvents()
  ruleFrame:UnregisterAllEvents()
  for _, ruleHost in ipairs(ruleHosts) do
    ruleHost.forEach(RegisterRuleEvents)
  end
end

function CustomBars.RefreshVisibilityRules()
  CustomBars.UpdateRuleEvents()
  for _, ruleHost in ipairs(ruleHosts) do
    ruleHost.forEach(ruleHost.applyVisibility)
  end
end

function CustomBars.GetVisibilityAlpha(cfg)
  if CustomBars.IsHiddenByRules(cfg) then
    return 0
  end
  if cfg.hideOutOfCombat == true and not CustomBars.inCombat then
    return Clamp(cfg.outOfCombatAlpha, 0, 100) / 100
  end
  return 1
end

function CustomBars.GetSortedKeys(root)
  local keys = {}
  for key in pairs(root) do
    keys[#keys + 1] = key
  end

  table.sort(keys, function(a, b)
    local labelA, labelB = root[a].label, root[b].label
    if labelA == labelB then
      return tostring(a) < tostring(b)
    end
    return labelA < labelB
  end)
  return keys
end

function CustomBars.GetBarColor(cfg)
  if cfg.useClassColor then
    local _, classFile = _G.UnitClass("player")
    local color = _G.C_ClassColor.GetClassColor(classFile)
    return { color.r, color.g, color.b, 1 }
  end
  return cfg.barColor
end

-- owner holds the textures. The frame they are drawn around is passed to ApplyChrome.
function CustomBars.CreateChrome(owner, borderLayer, borderSubLevel)
  return {
    borderSize = 0,
    shown = true,
    background = owner:CreateTexture(nil, "BACKGROUND", nil, -8),
    edges = ns.Pixel.CreateEdges(owner, borderLayer, borderSubLevel),
  }
end

function CustomBars.SetChromeShown(chrome, shown)
  chrome.shown = shown
  local borderShown = shown and chrome.borderSize > 0
  chrome.background:SetShown(shown)
  for _, edge in pairs(chrome.edges) do
    edge:SetShown(borderShown)
  end
end

function CustomBars.ApplyChrome(chrome, frame, backgroundColor, borderColor, borderSize)
  chrome.background:ClearAllPoints()
  chrome.background:SetAllPoints(frame)
  chrome.background:SetColorTexture(UnpackColor(backgroundColor))

  chrome.borderSize = borderSize
  if borderSize > 0 then
    local r, g, b, a = UnpackColor(borderColor)
    ns.Pixel.LayoutEdges(chrome.edges, frame, borderSize, 0, borderSize)
    for _, edge in pairs(chrome.edges) do
      edge:SetColorTexture(r, g, b, a)
    end
  end
  CustomBars.SetChromeShown(chrome, chrome.shown)
end

function CustomBars.InvalidateState(bar)
  bar.stateAlpha = nil
  bar.stateDesaturated = nil
end

function CustomBars.ReleaseState(bar)
  CustomBars.InvalidateState(bar)
  bar.stateActive = nil
  if bar.stateGlow then
    bar.stateGlow = nil
    PCMPresentation.ReleaseCustomTrackerStateGlow(bar.stateGlowKey)
  end
end

-- active is nil while the cooldown state cannot be read. The last known state stays in use then.
function CustomBars.ApplyState(bar, cfg, active, visibilityAlpha)
  if active == nil then
    active = bar.stateActive
  end
  bar.stateActive = active

  local alpha = visibilityAlpha
  if active ~= nil then
    alpha = alpha * (active and cfg.onCooldownAlpha or cfg.readyAlpha) / 100
  end
  if bar.stateAlpha ~= alpha then
    bar.stateAlpha = alpha
    bar.frame:SetAlpha(alpha)
  end
  if active == nil then
    return
  end

  local desaturated
  if active then
    desaturated = cfg.desaturateCooldown == true
  else
    desaturated = cfg.desaturateReady == true
  end
  if bar.stateDesaturated ~= desaturated then
    bar.stateDesaturated = desaturated
    bar:SetFillDesaturated(desaturated)
  end

  local style, color, design
  if active then
    style, color, design = cfg.cooldownGlowStyle, cfg.cooldownGlowColor, cfg.cooldownGlowDesign
  else
    style, color, design = cfg.readyGlowStyle, cfg.readyGlowColor, cfg.readyGlowDesign
  end
  if alpha <= 0 then
    style = "NONE"
  end

  local glow = bar.stateGlow
  if style == "NONE" then
    if glow then
      bar.stateGlow = nil
      PCMPresentation.ReleaseCustomTrackerStateGlow(bar.stateGlowKey)
    end
    return
  end

  if not glow then
    glow = {}
    bar.stateGlow = glow
  end
  local r, g, b, a = UnpackColor(color)
  if glow.style ~= style
    or glow.design ~= design
    or glow.r ~= r
    or glow.g ~= g
    or glow.b ~= b
    or glow.a ~= a
  then
    glow.style, glow.design = style, design
    glow.r, glow.g, glow.b, glow.a = r, g, b, a
    PCMPresentation.ApplyCustomTrackerStateGlow(bar.stateGlowKey, bar.frame, style, color, design)
  end
end

local function IndexSpell(index, spellID, bar)
  if issecretvalue(spellID) or type(spellID) ~= "number" then
    return
  end
  local bucket = index[spellID]
  if not bucket then
    bucket = {}
    index[spellID] = bucket
  end
  bucket[bar] = true
end

-- Finds bars by their chosen spell, the spell that currently replaces it, and both base spells.
function CustomBars.GetBarsForSpell(host, spellID)
  local index = host.spellIndex
  if not index then
    index = {}
    host.spellIndex = index
    for _, key in ipairs(host.keys) do
      local bar = host.bars[key]
      local trackedSpellID = bar.cfg.trackedSpellID
      local runtimeSpellID = bar.runtimeSpellID
      IndexSpell(index, trackedSpellID, bar)
      IndexSpell(index, C_Spell.GetBaseSpell(trackedSpellID), bar)
      if runtimeSpellID and runtimeSpellID ~= trackedSpellID then
        IndexSpell(index, runtimeSpellID, bar)
        IndexSpell(index, C_Spell.GetBaseSpell(runtimeSpellID), bar)
      end
      IndexSpell(index, bar.previousSpellID, bar)
    end
  end
  return index[spellID]
end

-- Urgent bars update together in the next frame. The rest follow one per frame, so an event
-- that touches every bar does not land in a single frame.
function CustomBars.CreateUpdateQueue(host, updateBar)
  local queue = { urgent = {}, waiting = {} }
  local frame = CreateFrame("Frame")
  frame:Hide()

  frame:SetScript("OnUpdate", function()
    local urgent, waiting = queue.urgent, queue.waiting
    if next(urgent) then
      for _, key in ipairs(host.keys) do
        local bar = host.bars[key]
        if urgent[bar] then
          waiting[bar] = nil
          updateBar(bar, bar.cfg)
        end
      end
      wipe(urgent)
    else
      local bar = next(waiting)
      if bar then
        waiting[bar] = nil
        updateBar(bar, bar.cfg)
      end
    end

    if not next(waiting) then
      frame:Hide()
    end
  end)

  function queue:Add(bar, isUrgent)
    local list = isUrgent and self.urgent or self.waiting
    list[bar] = true
    frame:Show()
  end

  function queue:AddAll()
    for _, key in ipairs(host.keys) do
      self.waiting[host.bars[key]] = true
    end
    if next(self.waiting) then
      frame:Show()
    end
  end

  function queue:Remove(bar)
    self.urgent[bar] = nil
    self.waiting[bar] = nil
  end

  function queue:Clear()
    wipe(self.urgent)
    wipe(self.waiting)
    frame:Hide()
  end

  return queue
end

local function BuildMoverOptions(adapter, id, cfg)
  local key = adapter.moverPrefix .. tostring(id)
  local vertical = cfg.orientation == "vertical"
  local label = Cooldowns.GetCustomBarDisplayName(cfg)

  local function Refresh(flags)
    adapter.Refresh(id, flags)
    FrameUtil:RefreshGhostMover(key)
    FrameUtil.RefreshSmartSnapState(key)
  end

  local fields = adapter.fields
  local function Slider(field, get, set, flags)
    return {
      type = "slider",
      field = field,
      commitOnRelease = flags.layout == true,
      get = get,
      set = function(value)
        set(Round(value))
        Refresh(flags)
      end,
    }
  end

  local function SetTexture(texture)
    for _, textureKey in ipairs(adapter.textureKeys) do
      cfg[textureKey] = texture
    end
  end

  return {
    moduleKey = "pcm",
    moduleLabel = "Cooldown Manager",
    groupKey = adapter.groupKey,
    groupLabel = adapter.groupLabel,
    label = label,
    optionsString = "CooldownManager,customTrackers," .. adapter.optionsPrefix .. tostring(id),
    useOverlayDrag = true,
    liveFrame = function()
      return adapter.GetFrame(id)
    end,
    shouldShow = function()
      return adapter.IsShown(id)
    end,
    savePosition = function(ghost)
      local x, y = FrameUtil.GetMoverOffsets(ghost)
      adapter.SavePosition(id, cfg, Round(x), Round(y))
    end,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(key)
    end,
    resetPosition = function()
      adapter.ResetPosition(id, cfg)
      FrameUtil:RefreshGhostMover(key)
    end,
    quickSettings = function()
      return {
        ownerKey = key,
        title = label,
        description = adapter.quickSettingsDescription,
        controls = {
          Slider(fields.width, function()
            return cfg.width
          end, function(value)
            cfg.width = value
          end, { presentation = true, layout = true }),
          Slider(fields.height, function()
            return cfg.height
          end, function(value)
            cfg.height = value
          end, { presentation = true, layout = true }),
          {
            type = "statusbar",
            label = "Texture",
            values = ns.OptionsUtil.BuildStatusbarValues(false),
            get = function()
              return cfg[adapter.textureKeys[1]]
            end,
            set = function(value)
              SetTexture(value)
              Refresh({ presentation = true })
            end,
          },
          Slider(fields.borderSize, function()
            return adapter.GetBorderSize(cfg)
          end, function(value)
            adapter.SetBorderSize(cfg, value)
          end, { presentation = true }),
          Slider(fields.fontSize, function()
            return cfg[adapter.GetFontSizeKey(cfg)]
          end, function(value)
            cfg[adapter.GetFontSizeKey(cfg)] = value
          end, { presentation = true }),
        },
      }
    end,
    smartSnap = {
      family = "combatBars",
      syncAxis = "WIDTH",
      -- A vertical bar is as wide on screen as its height setting.
      syncWidthMin = fields[vertical and "height" or "width"].min,
      syncWidthMax = fields[vertical and "height" or "width"].max,
      getSyncWidth = function()
        return vertical and cfg.height or cfg.width
      end,
      applySyncWidth = function(width)
        cfg[vertical and "height" or "width"] = Round(width)
        adapter.Refresh(id, { presentation = true, layout = true })
        FrameUtil:RefreshGhostMover(key)
      end,
      getDesign = function()
        return {
          texture = cfg[adapter.textureKeys[1]],
          borderSize = adapter.GetBorderSize(cfg),
          borderColor = CopyValue(cfg[adapter.borderColorKey]),
          backgroundColor = CopyValue(cfg[adapter.backgroundColorKey]),
        }
      end,
      applyDesign = function(design)
        if design.texture ~= nil then
          SetTexture(design.texture)
        end
        if design.borderSize ~= nil then
          adapter.SetBorderSize(cfg, ns.Util.ClampField(Round(design.borderSize), fields.borderSize))
        end
        if design.borderColor then
          cfg[adapter.borderColorKey] = CopyColor(design.borderColor)
        end
        if design.backgroundColor then
          cfg[adapter.backgroundColorKey] = CopyColor(design.backgroundColor)
        end
        adapter.Refresh(id, { presentation = true })
        FrameUtil:RefreshGhostMover(key)
      end,
    },
  }
end

function CustomBars.RegisterMover(adapter, id, cfg)
  local key = adapter.moverPrefix .. tostring(id)
  local label = Cooldowns.GetCustomBarDisplayName(cfg)
  local mover = movers[key]
  if mover
    and mover.cfg == cfg
    and mover.label == label
    and mover.orientation == cfg.orientation
  then
    FrameUtil:RefreshGhostMover(key)
    return
  end

  movers[key] = { cfg = cfg, label = label, orientation = cfg.orientation }
  FrameUtil:EnsureGhostMover(key, BuildMoverOptions(adapter, id, cfg))
end

function CustomBars.UnregisterMover(adapter, id)
  local key = adapter.moverPrefix .. tostring(id)
  if not movers[key] then
    return
  end

  movers[key] = nil
  FrameUtil:RefreshGhostMover(key):Hide()
  FrameUtil:UnregisterMover(key)
end

function CustomBars.DeleteMover(adapter, id)
  FrameUtil.ClearSmartSnapForKey(adapter.moverPrefix .. tostring(id))
  CustomBars.UnregisterMover(adapter, id)
end

function CustomBars.RefreshMover(adapter, id)
  FrameUtil:RefreshGhostMover(adapter.moverPrefix .. tostring(id))
end

ruleFrame:SetScript("OnEvent", P:Def("VisibilityRules.OnEvent", function()
  for _, ruleHost in ipairs(ruleHosts) do
    ruleHost.forEach(ruleHost.applyRules)
  end
end))

CustomBars.UpdateRuleEvents = P:Def("UpdateRuleEvents", CustomBars.UpdateRuleEvents)
CustomBars.RefreshVisibilityRules = P:Def("RefreshVisibilityRules", CustomBars.RefreshVisibilityRules)
CustomBars.ApplyChrome = P:Def("ApplyChrome", CustomBars.ApplyChrome)
CustomBars.ApplyState = P:Def("ApplyState", CustomBars.ApplyState)
CustomBars.GetBarsForSpell = P:Def("GetBarsForSpell", CustomBars.GetBarsForSpell)
CustomBars.RegisterMover = P:Def("RegisterMover", CustomBars.RegisterMover)

local DurationSource = {}
ns.PCMCustomDurationSource = DurationSource

DurationSource.sourceValues = {
  automatic = "Automatic",
  ground = "Ground effect / Totem / Summons",
  aura = "Buff/debuff",
}
DurationSource.sourceHelp = "Automatic\nUses an available ground effect, totem or summon duration first, then the buff/debuff."
  .. "\n\n" .. DurationSource.sourceValues.ground
  .. "\nTracks the effect's remaining lifetime, even when you leave its area."
  .. "\nPossible uses, when the game provides a matching duration:"
  .. "\n- Ground effects, such as Consecration."
  .. "\n- Totems, such as Shaman totems."
  .. "\n- Temporary summons, such as elementals and guardians."
  .. "\n- Duplicates, such as Augmentation Evoker duplicates."
  .. "\nStays inactive when no matching duration is available."
  .. "\n\nBuff/debuff\nTracks the player buff or target debuff, including the buff from standing in a ground effect."
  .. "\n\nCreate separate bars or icons for the effect's lifetime and its buff/debuff."

local TotemTracker = ns.TotemTracker
local records = {}
local listening = false

function DurationSource:Normalize(cfg)
  if cfg.kind ~= "duration" then
    return "aura"
  end
  if cfg.durationSource ~= "automatic" and cfg.durationSource ~= "ground" then
    cfg.durationSource = "aura"
  end
  return cfg.durationSource
end

function DurationSource:GetAuraUnitAndFilter(cfg)
  local mode = cfg.auraTrackMode
  if mode == "automatic" then
    local spellID = tonumber(cfg.trackedSpellID)
    local cooldownID = ns.PCMCustomBars.GetAuraState(cfg).cooldownID
    local best
    for _, entry in ipairs(ns.PCMCatalog:GetEntries()) do
      if entry.hasAura then
        for _, identity in ipairs(entry.identitySpellIDs) do
          if identity == spellID then
            if not best or entry.cooldownID == cooldownID then
              best = entry
            end
            break
          end
        end
      end
    end
    mode = best and not best.selfAura and "target_debuff" or "player_buff"
  end
  if mode == "target_debuff" then
    return "target", "HARMFUL|PLAYER", mode
  end
  return "player", "HELPFUL|PLAYER", "player_buff"
end

local function RefreshRecord(owner, record, force)
  local mode = DurationSource:Normalize(record.cfg)
  local selected
  if mode ~= "aura" then
    for spellID in pairs(record.spellIDs) do
      local binding = TotemTracker.bindingsBySpellID[spellID]
      if binding and binding.sequence ~= record.expiredSequence
        and (not selected or binding.sequence > selected.sequence)
      then
        selected = binding
      end
    end
  end
  local duration = selected and selected.duration or nil
  if selected and selected.slot then
    duration = GetTotemDuration(selected.slot)
  end
  local useAura = mode == "aura" or (mode == "automatic" and duration == nil)
  local sequence = duration ~= nil and selected.sequence or nil
  if force or record.sequence ~= sequence or record.useAura ~= useAura then
    record.sequence = sequence
    record.useAura = useAura
    record.callback(owner, duration, useAura)
  end
end

local function RefreshBindings()
  for owner, record in pairs(records) do
    RefreshRecord(owner, record, false)
  end
end

local function RefreshSubscription()
  local needed = next(records) ~= nil
  if needed == listening then return end
  listening = needed
  if needed then
    TotemTracker:RegisterListener(DurationSource, RefreshBindings)
    return true
  else
    TotemTracker:UnregisterListener(DurationSource)
  end
end

function DurationSource:Attach(owner, cfg, spellIDs, callback)
  local mode = self:Normalize(cfg)
  if mode == "aura" then
    self:Detach(owner)
    callback(owner, nil, true)
    return
  end
  local record = records[owner]
  if not record or record.cfg ~= cfg or record.spellID ~= cfg.trackedSpellID or record.mode ~= mode then
    record = { cfg = cfg, spellID = cfg.trackedSpellID, mode = mode }
    records[owner] = record
  end
  record.spellIDs = spellIDs
  record.callback = callback
  if not RefreshSubscription() then
    RefreshRecord(owner, record, true)
  end
end

function DurationSource:Expire(owner)
  local record = records[owner]
  if not record or record.sequence == nil then return end
  record.expiredSequence = record.sequence
  RefreshRecord(owner, record, true)
end

function DurationSource:Detach(owner)
  records[owner] = nil
  RefreshSubscription()
end

P = ns.Pleebug:DropIn(DurationSource, { name = "PCM", bucket = "CustomDurationSource" })
RefreshRecord = P:Def("CustomDurationSource.RefreshRecord", RefreshRecord)
RefreshBindings = P:Def("CustomDurationSource.RefreshBindings", RefreshBindings)
DurationSource.Normalize = P:Def("CustomDurationSource:Normalize", DurationSource.Normalize)
DurationSource.GetAuraUnitAndFilter = P:Def("CustomDurationSource:GetAuraUnitAndFilter", DurationSource.GetAuraUnitAndFilter)
DurationSource.Attach = P:Def("CustomDurationSource:Attach", DurationSource.Attach)
DurationSource.Expire = P:Def("CustomDurationSource:Expire", DurationSource.Expire)
DurationSource.Detach = P:Def("CustomDurationSource:Detach", DurationSource.Detach)
