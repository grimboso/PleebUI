local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Inspector = {}
ns.UFTestInspector = Inspector

local Addon = ns.Addon
local PartyFrames = ns.Modules.PartyFrames
local RaidFrames = ns.Modules.RaidFrames
local TestMode = ns.TestMode
local UF = ns.Modules.UnitFrames

local C_Timer = _G.C_Timer
local InCombatLockdown = _G.InCombatLockdown
local math_floor = _G.math.floor
local pairs = _G.pairs
local tonumber = _G.tonumber
local type = _G.type

local OWNER_KEY = "unitframes-test"

Inspector.active = false
Inspector.groupRefreshQueued = Inspector.groupRefreshQueued or {}

local function IsBossUnit(unit)
  return type(unit) == "string" and unit:match("^boss%d$") ~= nil
end

local function CopyTable(source)
  local output = {}

  for key, value in pairs(source or {}) do
    if type(value) == "table" then
      output[key] = CopyTable(value)
    else
      output[key] = value
    end
  end

  return output
end

local function ResolveContext(frame)
  local sample = frame and frame.__puiTestSample
  if not sample then
    return nil
  end

  if sample.groupKind == "party" then
    local db = PartyFrames.db.profile
    db.text = db.text or {}
    db.colors = db.colors or {}
    db.partyPets = db.partyPets or {}
    db.auras = db.auras or {}

    return {
      frame = frame,
      family = "party",
      title = sample.isPet and "Party pet" or "Party frame",
      geometry = sample.isPet and db.partyPets or db,
      visual = db,
      text = db.text,
      colors = db.colors,
      profile = db,
      auraDB = db.auras,
      unit = sample.unit,
      isPet = sample.isPet == true,
    }
  elseif sample.groupKind == "raid" then
    local db = RaidFrames.db.profile
    db.text = db.text or {}
    db.colors = db.colors or {}
    db.auras = db.auras or {}

    return {
      frame = frame,
      family = "raid",
      title = "Raid frame",
      geometry = db,
      visual = db,
      text = db.text,
      colors = db.colors,
      profile = db,
      auraDB = db.auras,
      unit = sample.unit,
    }
  end

  local profile = UF.db.profile
  local unit = sample.unit
  local visualKey = IsBossUnit(unit) and "boss" or unit
  local visual = profile.units[visualKey]
  if not visual then
    return nil
  end

  visual.text = visual.text or {}
  visual.media = visual.media or {}
  visual.auras = visual.auras or {}
  profile.colors = profile.colors or {}
  profile.media = profile.media or {}

  return {
    frame = frame,
    family = "single",
    title = sample.name or unit,
    geometry = visual,
    visual = visual,
    text = visual.text,
    colors = profile.colors,
    profile = profile,
    auraDB = visual.auras,
    unit = unit,
    visualKey = visualKey,
  }
end

local function RequestGroupedRefresh(family)
  if Inspector.groupRefreshQueued[family] then
    return
  end

  Inspector.groupRefreshQueued[family] = true
  C_Timer.After(0, function()
    Inspector.groupRefreshQueued[family] = nil

    if InCombatLockdown() then
      return
    end

    local module = family == "party" and PartyFrames or RaidFrames
    module:Refresh()

    if TestMode:IsActive() and TestMode:GetValue("uf." .. family) == true then
      TestMode:Refresh("unitframes", "quick-settings", "uf." .. family .. "Settings")
    end
  end)
end

local function RequestFrameRefresh(context)
  if InCombatLockdown() then
    return false
  end

  if context.family == "single" then
    Addon:ApplyOptionsChange("UnitFrames", {
      mode = "resize",
      unit = context.visualKey,
    })
  else
    RequestGroupedRefresh(context.family)
  end

  return true
end

local function SupportsPortrait(context)
  if context.family == "party" then
    return context.isPet ~= true
  end

  if context.family ~= "single" then
    return false
  end

  return context.visualKey == "player"
    or context.visualKey == "target"
    or context.visualKey == "focus"
    or context.visualKey == "boss"
end

local function RequestPortraitRefresh(context)
  if InCombatLockdown() then
    return false
  end

  if context.family == "single" then
    Addon:ApplyOptionsChange("UnitFrames", {
      mode = "resize",
      unit = context.visualKey,
    })
  elseif context.family == "party" then
    PartyFrames:SafeRefresh("resize")

    if TestMode:IsActive() and TestMode:GetValue("uf.party") == true then
      TestMode:Refresh("unitframes", "quick-settings", "uf.partySettings")
    end
  end

  return true
end

local function RoundValue(value)
  return math_floor((tonumber(value) or 0) + 0.5)
end

local function GetDetailedOptionsRoute(context)
  if context.family == "party" then
    return "party"
  elseif context.family == "raid" then
    return "raid"
  elseif context.visualKey == "player" then
    return "player"
  elseif context.visualKey == "target" then
    return "target"
  elseif context.visualKey == "targettarget" then
    return "targettarget"
  elseif context.visualKey == "focus" then
    return "focus"
  elseif context.visualKey == "focustarget" then
    return "focustarget"
  elseif context.visualKey == "boss" then
    return "boss"
  elseif context.visualKey == "pet" then
    return "special"
  end

  return "general"
end

local function AddSlider(controls, label, minimum, maximum, step, get, set, commitOnRelease)
  controls[#controls + 1] = {
    type = "slider",
    label = label,
    min = minimum,
    max = maximum,
    step = step,
    get = get,
    set = set,
    commitOnRelease = commitOnRelease == true,
  }
end

local function AddToggle(controls, label, get, set)
  controls[#controls + 1] = {
    type = "toggle",
    label = label,
    get = get,
    set = set,
  }
end

local function AddFrameSizeControls(controls, context)
  local geometry = context.geometry
  local isPlayer = context.family == "single" and context.visualKey == "player"
  local minWidth = isPlayer and 120 or 30
  local maxWidth = isPlayer and 600 or (context.family == "raid" and 300 or 500)

  AddSlider(
    controls,
    "Frame width",
    minWidth,
    maxWidth,
    1,
    function()
      return tonumber(geometry.width) or 100
    end,
    function(value)
      geometry.width = RoundValue(value)
      RequestFrameRefresh(context)
    end,
    true
  )

  AddSlider(
    controls,
    "Frame height",
    10,
    150,
    1,
    function()
      return tonumber(geometry.height) or 30
    end,
    function(value)
      geometry.height = RoundValue(value)
      RequestFrameRefresh(context)
    end
  )
end

local function AddShowPortraitControl(controls, context)
  if not SupportsPortrait(context) then
    return
  end

  AddToggle(
    controls,
    "Show portrait",
    function()
      return context.visual.portrait.enabled == true
    end,
    function(value)
      if InCombatLockdown() then return end
      context.visual.portrait.enabled = value == true
      RequestPortraitRefresh(context)
    end
  )
end

local function AddShowPowerControl(controls, context, onChanged)
  local geometry = context.geometry

  AddToggle(
    controls,
    "Show power",
    function()
      return geometry.showPower ~= false
    end,
    function(value)
      geometry.showPower = value
      if value and (tonumber(geometry.powerHeight) or 0) <= 0 then
        geometry.powerHeight = 5
      end
      RequestFrameRefresh(context)
      if onChanged then
        onChanged()
      end
    end
  )
end

local function AddPowerHeightControl(controls, context)
  local geometry = context.geometry

  AddSlider(
    controls,
    "Power height",
    0,
    30,
    1,
    function()
      return tonumber(geometry.powerHeight) or 0
    end,
    function(value)
      value = RoundValue(value)
      geometry.powerHeight = value
      geometry.showPower = value > 0
      RequestFrameRefresh(context)
    end
  )
end

local function AddUnifiedFrameControls(controls, context, onPowerChanged)
  AddFrameSizeControls(controls, context)
  AddShowPowerControl(controls, context, onPowerChanged)
  if context.geometry.showPower ~= false then
    AddPowerHeightControl(controls, context)
  end
  AddShowPortraitControl(controls, context)
end

function Inspector:BuildFrameSpec(frame)
  if not self.active or InCombatLockdown() then
    return nil
  end

  local context = ResolveContext(frame)
  if not context then
    return nil
  end

  local controls = {}

  if context.family == "single" and context.visualKey == "player" then
    controls[#controls + 1] = {
      type = "toggle",
      label = "Use Player Unit Frame in the Resource Display",
      disabled = function()
        return InCombatLockdown() or not ns.Modules.PRD
      end,
      get = function()
        return ns.Modules.PRD ~= nil and Addon.PRDDB.profile.usePlayerHealth == true
      end,
      set = function(value)
        ns.Modules.PRD:SetUsePlayerHealth(value)
      end,
    }
    controls[#controls + 1] = {
      type = "description",
      text = "Player Unit Frame can display more information, such as shields or absorbs. ",
    }
  end

  local function UpdatePanel()
    if Inspector.positionPanelRefreshQueued then
      return
    end
    Inspector.positionPanelRefreshQueued = true
    C_Timer.After(0, function()
      Inspector.positionPanelRefreshQueued = nil
      local panel = ns.EditModeQuickSettings.panel
      if panel and panel:IsShown() and panel.ownerKey == OWNER_KEY then
        ns.EditModeQuickSettings:Refresh(OWNER_KEY, panel.anchor, function()
          return Inspector:BuildFrameSpec(frame)
        end)
      end
    end)
  end

  AddUnifiedFrameControls(controls, context, UpdatePanel)

  if context.family == "raid" then
    controls[#controls + 1] = {
      type = "slider",
      label = "Groups to show",
      tooltip = "Set the manual group count. Turn off current raid size to change it.",
      min = 1,
      max = 8,
      step = 1,
      commitOnRelease = true,
      disabled = function()
        return context.profile.moverUseRaidSize == true
      end,
      get = function()
        return ns.UFLayout.GetRaidEffectiveNumGroups(context.profile)
      end,
      set = function(value)
        context.profile.numGroups = RoundValue(value)
        RaidFrames:SafeRefresh("layout")
        TestMode:Refresh("unitframes", "quick-settings", "uf.raidGroupSettings")
      end,
    }
    controls[#controls + 1] = {
      type = "toggle",
      label = "Display mover based on current raid size",
      tooltip = "Fit the raid preview and mover to your current raid size, in groups of five. This overrides the manual group count. Outside a raid, use the configured group count.",
      get = function()
        return context.profile.moverUseRaidSize == true
      end,
      set = function(value)
        context.profile.moverUseRaidSize = value == true
        TestMode:Refresh("unitframes", "quick-settings", "uf.raidGroupSettings")
        UpdatePanel()
      end,
    }
  end

  local unit = context.family == "single" and context.visualKey or nil
  if unit == "boss" then
    unit = "boss1"
  end
  if unit == "target" or unit == "focus" or unit == "boss1" then
    Inspector.expandedPositionUnits = Inspector.expandedPositionUnits or {}
    local moreOpen = Inspector.expandedPositionUnits[unit] == true
    controls[#controls + 1] = {
      type = "button", label = moreOpen and "Less: group positions" or "More: group positions",
      action = function()
        Inspector.expandedPositionUnits[unit] = not moreOpen
        UpdatePanel()
      end,
    }
    if moreOpen then
    local shared = UF.db.profile.units[unit]
    local position = shared.contextPositions
    local selected = UF:GetPositionEditContext(unit)
    local linked = ns.FrameUtil.HasSmartSnapLinks("UF_" .. unit)
    controls[#controls + 1] = { type = "heading", label = "Group positions" }
    controls[#controls + 1] = {
      type = "select", label = "When your group changes",
      values = { Never = "Never switch", Prompt = "Ask before switching", Auto = "Switch automatically" },
      get = function() return UF:GetPositionSettings().switchMode end,
      set = function(value) UF:SetPositionSwitchMode(value); UpdatePanel() end,
    }
    controls[#controls + 1] = {
      type = "select", label = "Active position layout",
      values = { Shared = "Shared", Solo = "Solo", Party = "Party", Raid = "Raid" },
      get = function() return UF:GetPositionSettings().active end,
      set = function(value) UF:ActivatePositionContext(value); UpdatePanel() end,
    }
    controls[#controls + 1] = {
      type = "toggle", label = "Use different positions by group",
      disabled = function() return linked and not (shared.contextPositions and shared.contextPositions.enabled == true) end,
      get = function() return shared.contextPositions and shared.contextPositions.enabled == true end,
      set = function(value) UF:SetSeparatePosition(unit, value); UpdatePanel() end,
    }
    if linked and not (position and position.enabled == true) then
      controls[#controls + 1] = {
        type = "description", text = "This mover is linked with Smart Snap. Unlink it before using separate positions.",
      }
    end
    if position and position.enabled == true then
      controls[#controls + 1] = {
        type = "select", label = "Position to edit",
        values = { Shared = "Shared", Solo = "Solo", Party = "Party", Raid = "Raid" },
        get = function() return UF:GetPositionEditContext(unit) end,
        set = function(value) UF:SetPositionEditContext(unit, value); UpdatePanel() end,
      }
      if selected ~= "Shared" then
        controls[#controls + 1] = {
          type = "toggle", label = "Use a separate " .. selected .. " position",
          get = function()
            local override = shared.contextPositions and shared.contextPositions[selected]
            return override and override.enabled == true or false
          end,
          set = function(value) UF:SetContextPositionEnabled(unit, selected, value); UpdatePanel() end,
        }
        local override = position[selected]
        if not override or override.enabled ~= true then
          controls[#controls + 1] = {
            type = "description", text = "This context inherits Shared. Enable its separate position before dragging.",
          }
        end
        if override then
          controls[#controls + 1] = {
            type = "button", label = "Remove " .. selected .. " position",
            action = function() UF:RemoveContextPosition(unit, selected); UpdatePanel() end,
          }
        end
      end
    end
    end
  end

  return {
    ownerKey = OWNER_KEY,
    title = context.title,
    description = "Quick settings. Right-click the mover for all options.",
    controls = controls,
  }
end

local function GetMoverKey(context)
  if context.family == "party" then
    return "PartyFrames"
  elseif context.family == "raid" then
    return "RaidFrames"
  elseif context.visualKey == "boss" then
    return "UF_boss1"
  end

  if context.visualKey then
    return "UF_" .. context.visualKey
  end
end

function Inspector:AttachAura(icon, ownerFrame, auraInfo)
  auraInfo.ownerFrame = ownerFrame
  icon.__puiTestAuraInfo = auraInfo
  icon:SetFrameLevel(ownerFrame:GetFrameLevel() + 130)
  icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  if icon.__puiTestAuraInspectorReady then
    return
  end

  icon:SetScript("OnClick", function(self, button)
    if not ns.Flags.IsEditing or not Inspector.active or InCombatLockdown() then
      return
    end

    local info = self.__puiTestAuraInfo
    local context = ResolveContext(info and info.ownerFrame)
    if not context then
      return
    end

    if button == "RightButton" then
      Addon:OpenOptionsSection("unitframes", GetDetailedOptionsRoute(context))
      return
    end

    local moverKey = GetMoverKey(context)
    local entry = moverKey and ns.FrameUtil.GetMoverEntry(moverKey) or nil
    local spec = moverKey and ns.FrameUtil.GetMoverQuickSettingsSpec(moverKey, info.ownerFrame) or nil
    if not entry or type(spec) ~= "table" then
      return
    end

    local anchor = entry.overlay or entry.frame
    local panel = ns.EditModeQuickSettings.panel
    if panel
      and panel:IsShown()
      and panel.anchor == anchor
      and panel.ownerKey == spec.ownerKey
    then
      ns.EditModeQuickSettings:Hide()
      return
    end

    ns.EditModeQuickSettings:Hide()
    ns.EditModeQuickSettings:Open(anchor, spec)
  end)
  icon:SetScript("OnEnter", function(self)
    local info = self.__puiTestAuraInfo
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
    GameTooltip:SetText(info and info.name or "Auras")
    GameTooltip:AddLine("Left-click for frame quick settings.", 1, 1, 1)
    GameTooltip:AddLine("Right-click for all Unit Frame settings.", 1, 1, 1)
    GameTooltip:Show()
  end)
  icon:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  icon.__puiTestAuraInspectorReady = true
end

function Inspector:OnFrameHidden()
  local panel = ns.EditModeQuickSettings.panel
  if panel and panel.ownerKey == OWNER_KEY then
    ns.EditModeQuickSettings:Hide()
  end
end

function Inspector:SetActive(active)
  self.active = active == true

  if not self.active then
    self:OnFrameHidden()
  end
end

local P = select(1, ns.Pleebug:DropIn(Inspector, { name = "UnitFrames.TestMode.Inspector" }))
ResolveContext = P:Def("ResolveContext", ResolveContext)
RequestFrameRefresh = P:Def("RequestFrameRefresh", RequestFrameRefresh)
SupportsPortrait = P:Def("SupportsPortrait", SupportsPortrait)
RequestPortraitRefresh = P:Def("RequestPortraitRefresh", RequestPortraitRefresh)
Inspector.BuildFrameSpec = P:Def("Inspector:BuildFrameSpec", Inspector.BuildFrameSpec)
Inspector.AttachAura = P:Def("Inspector:AttachAura", Inspector.AttachAura)
Inspector.OnFrameHidden = P:Def("Inspector:OnFrameHidden", Inspector.OnFrameHidden)
Inspector.SetActive = P:Def("Inspector:SetActive", Inspector.SetActive)
