local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Core = ns.ActionBarsCore

local InCombatLockdown = InCombatLockdown
local ClearOverrideBindings = ClearOverrideBindings
local GetNumShapeshiftForms = GetNumShapeshiftForms
local GetShapeshiftFormInfo = GetShapeshiftFormInfo
local GetShapeshiftFormCooldown = GetShapeshiftFormCooldown
local CooldownFrame_Set = CooldownFrame_Set
local ipairs = ipairs
local type = type
local format = string.format
local math_max = math.max

local StanceBar = {}
local P = select(1, ns.Pleebug:DropIn(StanceBar))

local STANCE_RUNTIME_EVENTS = {
  "UPDATE_SHAPESHIFT_COOLDOWN",
  "UPDATE_SHAPESHIFT_FORM",
  "UPDATE_SHAPESHIFT_USABLE",
  "ACTIONBAR_PAGE_CHANGED",
}

local function GetDefaultPoint()
  local mainBar = _G.PUI_MainBar
  if mainBar then
    return { "RIGHT", mainBar, "LEFT", -10, 0 }
  end
  return { "BOTTOM", UIParent, "BOTTOM", -300, 80 }
end

local function UpdateStanceState(button)
  if not button:IsShown() then return end

  local texture, isActive, isCastable = GetShapeshiftFormInfo(button:GetID())
  button.icon:SetTexture(texture)

  if texture then
    button.icon:Show()
    button.cooldown:Show()
  else
    button.icon:Hide()
    button.cooldown:Hide()
  end

  button:SetChecked(isActive and true or false)

  if isCastable then
    button.icon:SetVertexColor(1, 1, 1)
  else
    button.icon:SetVertexColor(0.4, 0.4, 0.4)
  end
  ns.ActionBarsPreview.QueueIconRefresh("stance")
end

local function UpdateStanceCooldown(button)
  if not button:IsShown() then return end

  local start, duration, enable = GetShapeshiftFormCooldown(button:GetID())
  CooldownFrame_Set(button.cooldown, start, duration, enable)
end

local function GetActionName(button)
  local _, _, _, spellID = GetShapeshiftFormInfo(button:GetID())
  local spellName = spellID and C_Spell.GetSpellName(spellID)
  return format("Stance Button %d (%s)", button:GetID(), spellName or "empty")
end

local function CreateButton(bar, index)
  local name = "PUI_StanceActionButton" .. index
  local button = CreateFrame("CheckButton", name, bar.frame, "StanceButtonTemplate")
  button:SetID(index)
  button.parent = bar.frame
  button.__puiActionBarTooltip = true

  button:UnregisterAllEvents()
  button:SetScript("OnEvent", nil)

  Core:NormalizeButtonRegions(button)
  Core:AttachAuxiliaryBindings(button, "SHAPESHIFTBUTTON" .. index)

  button.Update = UpdateStanceState
  button.UpdateCooldown = UpdateStanceCooldown
  button.GetActionName = GetActionName

  bar.buttons[index] = button
  return button
end

StanceBar.eventFrame = CreateFrame("Frame")
StanceBar.eventFrame:SetScript("OnEvent", function(_, event)
  StanceBar:OnEvent(event)
end)

StanceBar.runtimeUpdateFrame = CreateFrame("Frame")
StanceBar.runtimeUpdateFrame:Hide()
StanceBar.runtimeUpdateFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()
  StanceBar:FlushRuntimeUpdate()
end)

function StanceBar:EnsureEventFrame()
  if self.formsEventRegistered then
    return
  end

  self.eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
  self.formsEventRegistered = true
end

function StanceBar:SetRuntimeEventsEnabled(enabled)
  self:EnsureEventFrame()
  enabled = enabled == true

  if not enabled then
    self.pendingStateUpdate = nil
    self.pendingCooldownUpdate = nil
    self.runtimeUpdateFrame:Hide()
  end

  if self.runtimeEventsRegistered == enabled then
    return
  end

  for _, event in ipairs(STANCE_RUNTIME_EVENTS) do
    if enabled then
      self.eventFrame:RegisterEvent(event)
    else
      self.eventFrame:UnregisterEvent(event)
    end
  end
  self.runtimeEventsRegistered = enabled
end

function StanceBar:QueueRuntimeUpdate(kind)
  if kind == "cooldown" then
    self.pendingCooldownUpdate = true
  else
    self.pendingStateUpdate = true
  end

  self.runtimeUpdateFrame:Show()
end

function StanceBar:FlushRuntimeUpdate()
  local stateUpdate = self.pendingStateUpdate
  local cooldownUpdate = self.pendingCooldownUpdate

  self.pendingStateUpdate = nil
  self.pendingCooldownUpdate = nil

  local bar = self.bar
  if not self.runtimeEventsRegistered or not bar or not bar.frame:IsVisible() then
    return
  end

  if stateUpdate then
    self:UpdateStates()
  end
  if cooldownUpdate then
    self:UpdateCooldowns()
  end
end

function StanceBar:EnsureCreated()
  self:EnsureEventFrame()

  if self.bar then
    return self.bar
  end

  local bar = Core:CreateBar(
    "stance",
    "PUI_StanceBar",
    "ACTIONBAR_STANCE",
    "Stance Bar",
    GetDefaultPoint,
    "stance"
  )
  bar.defaultSize = 23
  bar.enabled = function()
    return GetNumShapeshiftForms() > 0
  end

  for index = 1, 10 do
    CreateButton(bar, index)
  end

  if not bar.stanceRuntimeHookAttached then
    bar.stanceRuntimeHookAttached = true
    bar.frame:HookScript("OnShow", function()
      StanceBar:SetRuntimeEventsEnabled(GetNumShapeshiftForms() > 0)
      StanceBar:UpdateStates()
      StanceBar:UpdateCooldowns()
    end)
    bar.frame:HookScript("OnHide", function()
      StanceBar:SetRuntimeEventsEnabled(false)
    end)
  end

  Core:AttachAlphaHandlers(bar)
  self.bar = bar
  return bar
end

function StanceBar:UpdateStates()
  if not self.bar or not self.bar.frame:IsVisible() then return end
  for _, button in ipairs(self.bar.buttons) do
    if button:IsShown() then
      UpdateStanceState(button)
    end
  end
end

function StanceBar:UpdateCooldowns()
  if not self.bar or not self.bar.frame:IsVisible() then return end
  for _, button in ipairs(self.bar.buttons) do
    if button:IsShown() then
      UpdateStanceCooldown(button)
    end
  end
end

function StanceBar:UpdateHotkeys()
  if not self.bar then return end
  for _, button in ipairs(self.bar.buttons) do
    if button:IsShown() then
      button:UpdateHotkeys()
    end
  end
end

function StanceBar:RefreshFonts()
  if not self.bar then return end
  local skin = Core:GetSpecialSkin("stance", 23)
  for _, button in ipairs(self.bar.buttons) do
    Core:ApplyAuxiliaryFonts(button, skin)
    Core:ApplyButtonCooldownAppearance(button, skin)
  end
end

function StanceBar:RefreshSkin()
  if not self.bar then return end
  local skin = Core:GetSpecialSkin("stance", 23)
  for _, button in ipairs(self.bar.buttons) do
    Core:ApplyButtonAppearance(button, skin)
  end
  Core:ApplyBackdrop(self.bar, skin)
end

function StanceBar:RefreshLayout()
  if not self.bar then return end

  local count = GetNumShapeshiftForms()
  local skin = Core:GetSpecialSkin("stance", 23)
  Core:LayoutButtons(self.bar, skin, math_max(1, count), math_max(1, count))

  for index, button in ipairs(self.bar.buttons) do
    button:SetShown(index <= count)
  end

  self.bar.formCount = count
  self:SetRuntimeEventsEnabled(count > 0 and self.bar.frame:IsVisible())
end

function StanceBar:RefreshVisibility()
  if not self.bar then return end

  local count = GetNumShapeshiftForms()
  Core:SetBarVisibilityDriver(
    self.bar,
    count > 0 and "[petbattle]hide;[vehicleui][overridebar][possessbar][shapeshift]hide;show" or "hide"
  )
  self:SetRuntimeEventsEnabled(count > 0 and self.bar.frame:IsVisible())
end

function StanceBar:RefreshAlpha()
  if self.bar then
    Core:RefreshBarAlpha(self.bar, false)
  end
end

function StanceBar:RefreshForms()
  self:EnsureEventFrame()
  self.pendingStateUpdate = nil
  self.pendingCooldownUpdate = nil
  self.runtimeUpdateFrame:Hide()
  local count = GetNumShapeshiftForms()

  if InCombatLockdown() then
    if count == 0 or not self.bar or not self.bar.frame:IsVisible() then
      self:SetRuntimeEventsEnabled(false)
    end
    Core:QueueSubsystemRefresh("stance", "forms")
    self:UpdateStates()
    return
  end

  if count == 0 and not self.bar then
    self:SetRuntimeEventsEnabled(false)
    return
  end

  if count > 0 and (not self.bar or self.fullRefreshPending) then
    self.fullRefreshPending = nil
    self:RefreshFull()
    return
  end

  local bar = self:EnsureCreated()

  if bar.formCount ~= count then
    self:RefreshLayout()
    self:RefreshVisibility()
    Core:RegisterMover(bar)
    self:UpdateBindings()
  end

  self:SetRuntimeEventsEnabled(count > 0 and bar.frame:IsVisible())
  self:UpdateStates()
  self:UpdateCooldowns()
end

function StanceBar:RefreshFull()
  self:EnsureEventFrame()
  local count = GetNumShapeshiftForms()

  if count == 0 then
    self.fullRefreshPending = true
    if self.bar then
      self:RefreshLayout()
      self:RefreshVisibility()
      self:UpdateBindings()
    end
    self:SetRuntimeEventsEnabled(false)
    return
  end

  self.fullRefreshPending = nil
  local bar = self:EnsureCreated()
  local skin = Core:GetSpecialSkin("stance", 23)

  for index, button in ipairs(bar.buttons) do
    Core:ApplyButtonAppearance(button, skin)
    button:SetShown(index <= count)
    if index <= count then
      UpdateStanceState(button)
      UpdateStanceCooldown(button)
    end
  end

  Core:LayoutButtons(bar, skin, math_max(1, count), math_max(1, count))
  for index, button in ipairs(bar.buttons) do
    button:SetShown(index <= count)
  end
  bar.formCount = count

  Core:ApplyBackdrop(bar, skin)
  self:RefreshVisibility()
  Core:RegisterMover(bar)
  Core:RefreshBarAlpha(bar, false)
  self:UpdateBindings()
  self:SetRuntimeEventsEnabled(count > 0 and bar.frame:IsVisible())
end

function StanceBar:ReconcileWorldState()
  self:RefreshForms()
end

function StanceBar:Refresh(flags)
  flags = type(flags) == "table" and flags or { full = true }
  if InCombatLockdown() then
    Core:QueueRefresh(flags)
    return
  end

  if flags.full then
    self:RefreshFull()
    return
  end

  if flags.fonts then
    self:RefreshFonts()
  end
  if flags.skin then
    self:RefreshSkin()
  end
  if flags.layout then
    self:RefreshLayout()
  end
  if flags.visibility then
    self:RefreshVisibility()
  end
  if flags.alpha then
    self:RefreshAlpha()
  end
  if flags.bindings then
    self:UpdateBindings()
  end
end

function StanceBar:RefreshDeferred(pending)
  if pending.forms then
    self:RefreshForms()
  end
end

function StanceBar:UpdateBindings()
  local bar = self.bar
  if not bar then return end
  if InCombatLockdown() then
    Core:QueueBindings()
    return
  end

  ClearOverrideBindings(bar.frame)
  local count = GetNumShapeshiftForms()
  for index = 1, count do
    Core:BindButtonKeys(bar, bar.buttons[index], "SHAPESHIFTBUTTON" .. index, "LeftButton")
  end
  self:UpdateHotkeys()
end

function StanceBar:OnEvent(event)
  if event == "UPDATE_SHAPESHIFT_COOLDOWN" then
    self:QueueRuntimeUpdate("cooldown")
    return
  end

  if event == "UPDATE_SHAPESHIFT_FORMS" then
    self:RefreshForms()
    ns.ActionBarsPreview.QueueIconRefresh("stance")
    return
  end

  self:QueueRuntimeUpdate("state")
end

function StanceBar:Disable()
  self.pendingStateUpdate = nil
  self.pendingCooldownUpdate = nil
  self.runtimeUpdateFrame:Hide()
  if self.bar then
    ClearOverrideBindings(self.bar.frame)
    UnregisterStateDriver(self.bar.frame, "visibility")
    self.bar.visibilityDriver = nil
    self.bar.frame:Hide()
  end
  self.eventFrame:UnregisterAllEvents()
  self.formsEventRegistered = nil
  self.runtimeEventsRegistered = nil
end

StanceBar.EnsureEventFrame = P:Def("StanceBar:EnsureEventFrame", StanceBar.EnsureEventFrame)
StanceBar.SetRuntimeEventsEnabled = P:Def("StanceBar:SetRuntimeEventsEnabled", StanceBar.SetRuntimeEventsEnabled)
StanceBar.QueueRuntimeUpdate = P:Def("StanceBar:QueueRuntimeUpdate", StanceBar.QueueRuntimeUpdate)
StanceBar.FlushRuntimeUpdate = P:Def("StanceBar:FlushRuntimeUpdate", StanceBar.FlushRuntimeUpdate)
StanceBar.EnsureCreated = P:Def("StanceBar:EnsureCreated", StanceBar.EnsureCreated)
StanceBar.UpdateStates = P:Def("StanceBar:UpdateStates", StanceBar.UpdateStates)
StanceBar.UpdateCooldowns = P:Def("StanceBar:UpdateCooldowns", StanceBar.UpdateCooldowns)
StanceBar.UpdateHotkeys = P:Def("StanceBar:UpdateHotkeys", StanceBar.UpdateHotkeys)
StanceBar.RefreshFonts = P:Def("StanceBar:RefreshFonts", StanceBar.RefreshFonts)
StanceBar.RefreshSkin = P:Def("StanceBar:RefreshSkin", StanceBar.RefreshSkin)
StanceBar.RefreshLayout = P:Def("StanceBar:RefreshLayout", StanceBar.RefreshLayout)
StanceBar.RefreshVisibility = P:Def("StanceBar:RefreshVisibility", StanceBar.RefreshVisibility)
StanceBar.RefreshAlpha = P:Def("StanceBar:RefreshAlpha", StanceBar.RefreshAlpha)
StanceBar.RefreshForms = P:Def("StanceBar:RefreshForms", StanceBar.RefreshForms)
StanceBar.RefreshFull = P:Def("StanceBar:RefreshFull", StanceBar.RefreshFull)
StanceBar.ReconcileWorldState = P:Def("StanceBar:ReconcileWorldState", StanceBar.ReconcileWorldState)
StanceBar.Refresh = P:Def("StanceBar:Refresh", StanceBar.Refresh)
StanceBar.RefreshDeferred = P:Def("StanceBar:RefreshDeferred", StanceBar.RefreshDeferred)
StanceBar.UpdateBindings = P:Def("StanceBar:UpdateBindings", StanceBar.UpdateBindings)
StanceBar.OnEvent = P:Def("StanceBar:OnEvent", StanceBar.OnEvent)
StanceBar.Disable = P:Def("StanceBar:Disable", StanceBar.Disable)
GetDefaultPoint = P:Def("GetDefaultPoint", GetDefaultPoint)
UpdateStanceState = P:Def("UpdateStanceState", UpdateStanceState)
UpdateStanceCooldown = P:Def("UpdateStanceCooldown", UpdateStanceCooldown)
GetActionName = P:Def("GetActionName", GetActionName)
CreateButton = P:Def("CreateButton", CreateButton)

Core:RegisterSubsystem("stance", StanceBar)
