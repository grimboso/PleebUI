local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Core = ns.ActionBarsCore

local InCombatLockdown = InCombatLockdown
local ClearOverrideBindings = ClearOverrideBindings
local GetPetActionInfo = GetPetActionInfo
local GetPetActionCooldown = GetPetActionCooldown
local GetPetActionsUsable = GetPetActionsUsable
local GetPetActionSlotUsable = GetPetActionSlotUsable
local PickupPetAction = PickupPetAction
local IsPetAttackAction = IsPetAttackAction
local CooldownFrame_Set = CooldownFrame_Set
local ipairs = ipairs
local math_max = math.max
local format = string.format

local PetBar = Mixin({
  barKey = "pet",
  transientGrid = 0,
  buttonCount = 10,
  showEmptyButtons = true,
  lockActionBars = true,
}, Core.AuxiliaryBarMixin)
local P = select(1, ns.Pleebug:DropIn(PetBar))

local function GetPetDefaultPoint()
  return { "BOTTOM", UIParent, "BOTTOM", 0, 20 }
end


local function ApplyPetActionContent(button, name, texture, isToken)
  if isToken then
    button.icon:SetTexture(texture and _G[texture] or nil)
    button.tooltipName = name and _G[name] or nil
  else
    button.icon:SetTexture(texture)
    button.tooltipName = name
  end

  button.isToken = isToken
  button.__puiHasPetAction = texture and true or false
end

local function ApplyPetActionState(button, isActive, autoCastAllowed, autoCastEnabled)
  local id = button:GetID()
  local isAttack = isActive and IsPetAttackAction(id) or false

  if button.__puiPetActive ~= isActive or button.__puiPetAttack ~= isAttack then
    button.__puiPetActive = isActive
    button.__puiPetAttack = isAttack

    if isActive then
      if isAttack then
        button:StartFlash()
        button:GetCheckedTexture():SetAlpha(0.5)
      else
        button:StopFlash()
        button:GetCheckedTexture():SetAlpha(1)
      end
      button:SetChecked(true)
    else
      button:StopFlash()
      button:SetChecked(false)
    end
  end

  if button.__puiAutoCastAllowed ~= autoCastAllowed
    or button.__puiAutoCastEnabled ~= autoCastEnabled
  then
    button.__puiAutoCastAllowed = autoCastAllowed
    button.__puiAutoCastEnabled = autoCastEnabled

    local autoCastOverlay = button.AutoCastOverlay
    autoCastOverlay:SetShown(autoCastAllowed and true or false)
    autoCastOverlay:ShowAutoCastEnabled(autoCastEnabled and true or false)
  end
end

local function ApplyPetActionUsability(button, petActionsUsable)
  if not button.__puiHasPetAction then
    local alpha = (PetBar.showEmptyButtons or PetBar.transientGrid > 0) and 1 or 0
    if button.__puiEmptyPetAlpha ~= alpha then
      button.__puiEmptyPetAlpha = alpha
      button.icon:Hide()
      button:SetAlpha(alpha)
    end
    return
  end

  button.__puiEmptyPetAlpha = nil
  button.icon:Show()
  button:SetAlpha(1)

  local desaturated = not petActionsUsable
  if button.__puiPetDesaturated ~= desaturated then
    button.__puiPetDesaturated = desaturated
    button.icon:SetDesaturated(desaturated)
  end

  if GetPetActionSlotUsable(button:GetID()) then
    button.icon:SetVertexColor(1, 1, 1)
  else
    button.icon:SetVertexColor(0.4, 0.4, 0.4)
  end
end

local function UpdatePetAction(button, petActionsUsable)
  local name, texture, isToken, isActive, autoCastAllowed, autoCastEnabled = GetPetActionInfo(button:GetID())
  ApplyPetActionContent(button, name, texture, isToken)
  ApplyPetActionState(button, isActive, autoCastAllowed, autoCastEnabled)
  ApplyPetActionUsability(button, petActionsUsable)
  ns.ActionBarsPreview.QueueIconRefresh("pet")
end

local function UpdatePetActionState(button, petActionsUsable)
  local _, texture, _, isActive, autoCastAllowed, autoCastEnabled = GetPetActionInfo(button:GetID())
  button.__puiHasPetAction = texture and true or false
  ApplyPetActionState(button, isActive, autoCastAllowed, autoCastEnabled)
  ApplyPetActionUsability(button, petActionsUsable)
end

local function UpdatePetButtonFromTemplate(button)
  UpdatePetAction(button, GetPetActionsUsable())
end

local function OnDragStart(button)
  if InCombatLockdown() then return end
  if PetBar.lockActionBars and not IsModifiedClick("PICKUPACTION") then
    return
  end
  button:SetChecked(false)
  PickupPetAction(button:GetID())
  UpdatePetAction(button, GetPetActionsUsable())
end

local function OnReceiveDrag(button)
  if InCombatLockdown() then return end
  local cursorType = GetCursorInfo()
  if cursorType == "petaction" then
    button:SetChecked(false)
    PickupPetAction(button:GetID())
    UpdatePetAction(button, GetPetActionsUsable())
  end
end

local function GetPetActionName(button)
  local name, _, isToken = GetPetActionInfo(button:GetID())
  if isToken and name then
    name = _G[name]
  end
  return format("Pet Button %d (%s)", button:GetID(), name or "empty")
end

local function CreatePetButton(bar, index)
  local name = "PUI_PetActionButton" .. index
  local button = CreateFrame("CheckButton", name, bar.frame, "PetActionButtonTemplate")
  button:SetID(index)
  button.id = index
  button.parent = bar.frame
  button.showgrid = 0
  button.__puiActionBarTooltip = true

  button:UnregisterAllEvents()
  button:SetScript("OnEvent", nil)
  button:RegisterForDrag("LeftButton", "RightButton")

  button:SetScript("OnDragStart", OnDragStart)
  button:SetScript("OnReceiveDrag", OnReceiveDrag)

  Core:AttachAuxiliaryBindings(button, "BONUSACTIONBUTTON" .. index)

  button.Update = UpdatePetButtonFromTemplate
  button.SetHotkeys = button.UpdateHotkeys
  button.GetActionName = GetPetActionName

  bar.buttons[index] = button
  return button
end

PetBar.eventFrame = CreateFrame("Frame")
PetBar.eventFrame:SetScript("OnEvent", function(_, event)
  PetBar:OnEvent(event)
end)

PetBar.visibleEventFrame = CreateFrame("Frame")
PetBar.visibleEventFrame:SetScript("OnEvent", P:Def("PetBar.VisibleEvent", function(_, event)
  if event == "PET_BAR_UPDATE_COOLDOWN" then
    PetBar:QueueRuntimeUpdate("cooldown")
  elseif event == "UPDATE_VEHICLE_ACTIONBAR" then
    PetBar:QueueRuntimeUpdate("full")
  elseif event == "PET_BAR_UPDATE_USABLE" then
    PetBar:QueueRuntimeUpdate("usability")
  else
    PetBar:QueueRuntimeUpdate("state")
  end
end))

Core:RegisterFrameUpdates(PetBar)

function PetBar:EnsureEventFrame()
  if self.eventsRegistered then
    return
  end

  local frame = self.eventFrame
  frame:RegisterEvent("PET_BAR_UPDATE")
  frame:RegisterEvent("PET_UI_UPDATE")
  frame:RegisterUnitEvent("UNIT_PET", "player")
  frame:RegisterUnitEvent("UNIT_FLAGS", "pet")
  frame:RegisterEvent("PLAYER_CONTROL_LOST")
  frame:RegisterEvent("PLAYER_CONTROL_GAINED")
  frame:RegisterEvent("PLAYER_FARSIGHT_FOCUS_CHANGED")
  frame:RegisterEvent("PET_BAR_SHOWGRID")
  frame:RegisterEvent("PET_BAR_HIDEGRID")
  self.eventsRegistered = true
end

function PetBar:LoadRuntimeConfig()
  local petDB = Core:GetDB().bars.pet

  self.buttonCount = petDB.buttonCount
  self.showCooldowns = petDB.showCooldowns
  self.showEmptyButtons = Core.alwaysShowGrid
  self.lockActionBars = Core.lockActionBars
end

function PetBar:ClearCooldowns()
  if not self.bar then return end

  for index = 1, self.buttonCount do
    local cooldown = self.bar.buttons[index].cooldown
    cooldown:Clear()
    cooldown:Hide()
  end
end

function PetBar:SetVisibleEventsEnabled(enabled, reconcile)
  local frame = self.visibleEventFrame

  enabled = enabled == true
  local visibilityChanged = self.runtimeVisible ~= enabled
  self.runtimeVisible = enabled

  if enabled then
    if not self.visibleEventsRegistered then
      frame:RegisterEvent("PET_BAR_UPDATE_USABLE")
      frame:RegisterEvent("PLAYER_TARGET_CHANGED")
      frame:RegisterEvent("UPDATE_VEHICLE_ACTIONBAR")
      frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
      frame:RegisterUnitEvent("UNIT_AURA", "pet")
      self.visibleEventsRegistered = true
    end

    if self.showCooldowns then
      if not self.cooldownEventRegistered then
        frame:RegisterEvent("PET_BAR_UPDATE_COOLDOWN")
        self.cooldownEventRegistered = true
      end
    else
      if self.cooldownEventRegistered then
        frame:UnregisterEvent("PET_BAR_UPDATE_COOLDOWN")
        self.cooldownEventRegistered = nil
      end
      self:ClearCooldowns()
    end

    if reconcile ~= false and (visibilityChanged or self.runtimeReconcilePending) then
      self:QueueRuntimeUpdate("full")
    end
    return
  end

  if self.visibleEventsRegistered then
    frame:UnregisterEvent("PET_BAR_UPDATE_USABLE")
    frame:UnregisterEvent("PLAYER_TARGET_CHANGED")
    frame:UnregisterEvent("UPDATE_VEHICLE_ACTIONBAR")
    frame:UnregisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    frame:UnregisterEvent("UNIT_AURA")
    self.visibleEventsRegistered = nil
  end
  if self.cooldownEventRegistered then
    frame:UnregisterEvent("PET_BAR_UPDATE_COOLDOWN")
    self.cooldownEventRegistered = nil
  end

  self.runtimeReconcilePending = true
  self.pendingFullUpdate = nil
  self.pendingStateUpdate = nil
  self.pendingUsabilityUpdate = nil
  self.pendingCooldownUpdate = nil
  Core:CancelFrameUpdate(self)
end

function PetBar:QueueRuntimeUpdate(kind)
  local bar = self.bar
  if not bar or not bar.frame:IsVisible() then
    self.runtimeReconcilePending = true
    return
  end

  if kind == "full" then
    self.pendingFullUpdate = true
  elseif kind == "state" then
    self.pendingStateUpdate = true
  elseif kind == "usability" then
    self.pendingUsabilityUpdate = true
  elseif kind == "cooldown" then
    self.pendingCooldownUpdate = true
  end

  Core:QueueFrameUpdate(self)
end

function PetBar:OnFrameUpdate()
  local bar = self.bar
  if not bar or not bar.frame:IsVisible() then
    self.runtimeReconcilePending = true
    self.pendingFullUpdate = nil
    self.pendingStateUpdate = nil
    self.pendingUsabilityUpdate = nil
    self.pendingCooldownUpdate = nil
    return
  end

  local fullUpdate = self.pendingFullUpdate or self.runtimeReconcilePending
  local stateUpdate = self.pendingStateUpdate
  local usabilityUpdate = self.pendingUsabilityUpdate
  local cooldownUpdate = self.pendingCooldownUpdate

  self.runtimeReconcilePending = nil
  self.pendingFullUpdate = nil
  self.pendingStateUpdate = nil
  self.pendingUsabilityUpdate = nil
  self.pendingCooldownUpdate = nil

  if fullUpdate then
    self:UpdateActions()
    if self.showCooldowns then
      self:UpdateCooldowns()
    end
    return
  end

  if stateUpdate then
    self:UpdateStates()
  elseif usabilityUpdate then
    self:UpdateUsability()
  end
  if cooldownUpdate and self.showCooldowns then
    self:UpdateCooldowns()
  end
end

function PetBar:EnsureCreated()
  self:EnsureEventFrame()

  if self.bar then
    return self.bar
  end

  local bar = Core:CreateBar(
    "pet",
    "PUI_PetBar",
    "ACTIONBAR_PET",
    "Pet Action Bar",
    GetPetDefaultPoint,
    "pet"
  )
  bar.enabled = true

  bar.frame:HookScript("OnShow", function()
    PetBar:SetVisibleEventsEnabled(true, not PetBar.refreshingFull)
  end)
  bar.frame:HookScript("OnHide", function()
    PetBar:SetVisibleEventsEnabled(false)
  end)

  self.bar = bar
  return bar
end

function PetBar:EnsureButtons()
  local bar = self.bar

  for index = #bar.buttons + 1, self.buttonCount do
    CreatePetButton(bar, index)
  end

  Core:AttachAlphaHandlers(bar)
end

function PetBar:LayoutButtonDecorations(skin)
  local size = skin.iconSize
  for _, button in ipairs(self.bar.buttons) do
    button.Flash:ClearAllPoints()
    button.Flash:SetAllPoints(button)
    button.Flash:SetTexCoord(0, 1, 0, 1)

    local autoCast = button.AutoCastOverlay
    autoCast:ClearAllPoints()
    autoCast:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.__puiAutoCastBaseWidth = button.__puiAutoCastBaseWidth or autoCast:GetWidth()
    local baseWidth = button.__puiAutoCastBaseWidth
    if baseWidth and baseWidth > 0 then
      autoCast:SetScale(size / baseWidth)
    end
  end
end

function PetBar:UpdateActions()
  if not self.bar then return end
  local petActionsUsable = GetPetActionsUsable()
  for index = 1, self.buttonCount do
    UpdatePetAction(self.bar.buttons[index], petActionsUsable)
  end
end

function PetBar:UpdateStates()
  if not self.bar then return end
  local petActionsUsable = GetPetActionsUsable()
  for index = 1, self.buttonCount do
    UpdatePetActionState(self.bar.buttons[index], petActionsUsable)
  end
end

function PetBar:UpdateUsability()
  if not self.bar then return end
  local petActionsUsable = GetPetActionsUsable()
  for index = 1, self.buttonCount do
    ApplyPetActionUsability(self.bar.buttons[index], petActionsUsable)
  end
end

function PetBar:UpdateCooldowns()
  if not self.bar or not self.showCooldowns then return end

  for index = 1, self.buttonCount do
    local button = self.bar.buttons[index]
    local start, duration, enable = GetPetActionCooldown(index)
    CooldownFrame_Set(button.cooldown, start, duration, enable)
  end
end

function PetBar:UpdateHotkeys()
  if not self.bar then return end
  for index = 1, self.buttonCount do
    self.bar.buttons[index]:UpdateHotkeys()
  end
end

function PetBar:RefreshRuntimeConfig()
  self:LoadRuntimeConfig()
  self:UpdateUsability()
end

function PetBar:RefreshLayout()
  if not self.bar then return end
  local skin = Core:GetSpecialSkin("pet")
  Core:LayoutButtons(self.bar, skin, self.buttonCount, skin.iconsPerRow)
  self:LayoutButtonDecorations(skin)
end

function PetBar:RefreshVisibility()
  if not self.bar then return end

  Core:SetBarVisibilityDriver(self.bar, "[petbattle]hide;[pet,novehicleui,nooverridebar,nopossessbar,noshapeshift]show;hide")
  self:SetVisibleEventsEnabled(self.bar.frame:IsVisible(), false)
end

function PetBar:RefreshFull()
  self:LoadRuntimeConfig()

  local bar = self:EnsureCreated()
  self:EnsureButtons()

  local skin = Core:GetSpecialSkin("pet")
  local petActionsUsable = GetPetActionsUsable()

  for index = 1, self.buttonCount do
    local button = bar.buttons[index]
    Core:ApplyButtonAppearance(button, skin)
    UpdatePetAction(button, petActionsUsable)
  end

  if self.showCooldowns then
    self:UpdateCooldowns()
  else
    self:ClearCooldowns()
  end
  self.runtimeReconcilePending = nil
  self.pendingFullUpdate = nil
  self.pendingStateUpdate = nil
  self.pendingUsabilityUpdate = nil
  self.pendingCooldownUpdate = nil

  Core:LayoutButtons(bar, skin, self.buttonCount, skin.iconsPerRow)
  self:LayoutButtonDecorations(skin)
  Core:ApplyBackdrop(bar, skin)
  self.refreshingFull = true
  self:RefreshVisibility()
  self.refreshingFull = nil
  Core:RegisterMover(bar)
  Core:RefreshBarAlpha(bar, false)
  self:UpdateBindings()
end

function PetBar:ReconcileWorldState()
  self:EnsureEventFrame()
  if not self.bar then return end

  self:SetVisibleEventsEnabled(self.bar.frame:IsVisible(), false)
  self:QueueRuntimeUpdate("full")
end

function PetBar:UpdateBindings()
  local bar = self.bar
  if not bar or InCombatLockdown() then return end

  ClearOverrideBindings(bar.frame)
  for index = 1, self.buttonCount do
    Core:BindButtonKeys(bar, bar.buttons[index], "BONUSACTIONBUTTON" .. index, "LeftButton")
  end
  self:UpdateHotkeys()
end

function PetBar:OnEvent(event)
  if event == "PET_BAR_SHOWGRID" then
    self.transientGrid = self.transientGrid + 1
    self:QueueRuntimeUpdate("usability")
  elseif event == "PET_BAR_HIDEGRID" then
    self.transientGrid = math_max(0, self.transientGrid - 1)
    self:QueueRuntimeUpdate("usability")
  elseif event == "PET_BAR_UPDATE"
    or event == "PET_UI_UPDATE"
    or event == "UNIT_PET"
  then
    self:QueueRuntimeUpdate("full")
  else
    self:QueueRuntimeUpdate("state")
  end
end

function PetBar:Disable()
  self.transientGrid = 0
  self:SetVisibleEventsEnabled(false)
  self.runtimeVisible = nil
  self.runtimeReconcilePending = nil
  self.pendingFullUpdate = nil
  self.pendingStateUpdate = nil
  self.pendingUsabilityUpdate = nil
  self.pendingCooldownUpdate = nil
  Core:CancelFrameUpdate(self)

  self.eventFrame:UnregisterAllEvents()
  self.eventsRegistered = nil
  self:HideBar()
end

PetBar.EnsureEventFrame = P:Def("PetBar:EnsureEventFrame", PetBar.EnsureEventFrame)
PetBar.LoadRuntimeConfig = P:Def("PetBar:LoadRuntimeConfig", PetBar.LoadRuntimeConfig)
PetBar.ClearCooldowns = P:Def("PetBar:ClearCooldowns", PetBar.ClearCooldowns)
PetBar.SetVisibleEventsEnabled = P:Def("PetBar:SetVisibleEventsEnabled", PetBar.SetVisibleEventsEnabled)
PetBar.QueueRuntimeUpdate = P:Def("PetBar:QueueRuntimeUpdate", PetBar.QueueRuntimeUpdate)
PetBar.OnFrameUpdate = P:Def("PetBar:OnFrameUpdate", PetBar.OnFrameUpdate)
PetBar.EnsureCreated = P:Def("PetBar:EnsureCreated", PetBar.EnsureCreated)
PetBar.EnsureButtons = P:Def("PetBar:EnsureButtons", PetBar.EnsureButtons)
PetBar.LayoutButtonDecorations = P:Def("PetBar:LayoutButtonDecorations", PetBar.LayoutButtonDecorations)
PetBar.UpdateActions = P:Def("PetBar:UpdateActions", PetBar.UpdateActions)
PetBar.UpdateStates = P:Def("PetBar:UpdateStates", PetBar.UpdateStates)
PetBar.UpdateUsability = P:Def("PetBar:UpdateUsability", PetBar.UpdateUsability)
PetBar.UpdateCooldowns = P:Def("PetBar:UpdateCooldowns", PetBar.UpdateCooldowns)
PetBar.UpdateHotkeys = P:Def("PetBar:UpdateHotkeys", PetBar.UpdateHotkeys)
PetBar.RefreshRuntimeConfig = P:Def("PetBar:RefreshRuntimeConfig", PetBar.RefreshRuntimeConfig)
PetBar.RefreshFonts = P:Def("PetBar:RefreshFonts", PetBar.RefreshFonts)
PetBar.RefreshSkin = P:Def("PetBar:RefreshSkin", PetBar.RefreshSkin)
PetBar.RefreshLayout = P:Def("PetBar:RefreshLayout", PetBar.RefreshLayout)
PetBar.RefreshVisibility = P:Def("PetBar:RefreshVisibility", PetBar.RefreshVisibility)
PetBar.RefreshAlpha = P:Def("PetBar:RefreshAlpha", PetBar.RefreshAlpha)
PetBar.RefreshFull = P:Def("PetBar:RefreshFull", PetBar.RefreshFull)
PetBar.Refresh = P:Def("PetBar:Refresh", PetBar.Refresh)
PetBar.ReconcileWorldState = P:Def("PetBar:ReconcileWorldState", PetBar.ReconcileWorldState)
PetBar.UpdateBindings = P:Def("PetBar:UpdateBindings", PetBar.UpdateBindings)
PetBar.OnEvent = P:Def("PetBar:OnEvent", PetBar.OnEvent)
PetBar.HideBar = P:Def("PetBar:HideBar", PetBar.HideBar)
PetBar.Disable = P:Def("PetBar:Disable", PetBar.Disable)
GetPetDefaultPoint = P:Def("GetPetDefaultPoint", GetPetDefaultPoint)
ApplyPetActionContent = P:Def("ApplyPetActionContent", ApplyPetActionContent)
ApplyPetActionState = P:Def("ApplyPetActionState", ApplyPetActionState)
ApplyPetActionUsability = P:Def("ApplyPetActionUsability", ApplyPetActionUsability)
UpdatePetAction = P:Def("UpdatePetAction", UpdatePetAction)
UpdatePetActionState = P:Def("UpdatePetActionState", UpdatePetActionState)
UpdatePetButtonFromTemplate = P:Def("UpdatePetButtonFromTemplate", UpdatePetButtonFromTemplate)
OnDragStart = P:Def("OnDragStart", OnDragStart)
OnReceiveDrag = P:Def("OnReceiveDrag", OnReceiveDrag)
GetPetActionName = P:Def("GetPetActionName", GetPetActionName)
CreatePetButton = P:Def("CreatePetButton", CreatePetButton)

Core:RegisterSubsystem("pet", PetBar)

local GetNumShapeshiftForms = GetNumShapeshiftForms
local GetShapeshiftFormInfo = GetShapeshiftFormInfo
local GetShapeshiftFormCooldown = GetShapeshiftFormCooldown

local StanceBar = Mixin({ barKey = "stance" }, Core.AuxiliaryBarMixin)
P = ns.Pleebug:DropIn(StanceBar)

local STANCE_RUNTIME_EVENTS = {
  "UPDATE_SHAPESHIFT_COOLDOWN",
  "UPDATE_SHAPESHIFT_FORM",
  "UPDATE_SHAPESHIFT_USABLE",
  "ACTIONBAR_PAGE_CHANGED",
}

local function GetStanceDefaultPoint()
  return { "RIGHT", _G.PUI_MainBar, "LEFT", -10, 0 }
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

local function GetStanceActionName(button)
  local _, _, _, spellID = GetShapeshiftFormInfo(button:GetID())
  local spellName = spellID and C_Spell.GetSpellName(spellID)
  return format("Stance Button %d (%s)", button:GetID(), spellName or "empty")
end

local function CreateStanceButton(bar, index)
  local name = "PUI_StanceActionButton" .. index
  local button = CreateFrame("CheckButton", name, bar.frame, "StanceButtonTemplate")
  button:SetID(index)
  button.parent = bar.frame
  button.__puiActionBarTooltip = true

  button:UnregisterAllEvents()
  button:SetScript("OnEvent", nil)

  Core:AttachAuxiliaryBindings(button, "SHAPESHIFTBUTTON" .. index)

  button.Update = UpdateStanceState
  button.UpdateCooldown = UpdateStanceCooldown
  button.GetActionName = GetStanceActionName

  bar.buttons[index] = button
  return button
end

StanceBar.eventFrame = CreateFrame("Frame")
StanceBar.eventFrame:SetScript("OnEvent", function(_, event)
  StanceBar:OnEvent(event)
end)

Core:RegisterFrameUpdates(StanceBar)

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
    Core:CancelFrameUpdate(self)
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

  Core:QueueFrameUpdate(self)
end

function StanceBar:OnFrameUpdate()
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
    GetStanceDefaultPoint,
    "stance"
  )
  bar.enabled = function()
    return GetNumShapeshiftForms() > 0
  end

  for index = 1, 10 do
    CreateStanceButton(bar, index)
  end

  bar.frame:HookScript("OnShow", function()
    StanceBar:SetRuntimeEventsEnabled(GetNumShapeshiftForms() > 0)
    StanceBar:UpdateStates()
    StanceBar:UpdateCooldowns()
  end)
  bar.frame:HookScript("OnHide", function()
    StanceBar:SetRuntimeEventsEnabled(false)
  end)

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

function StanceBar:RefreshLayout()
  if not self.bar then return end

  local count = GetNumShapeshiftForms()
  local skin = Core:GetSpecialSkin("stance")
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

function StanceBar:RefreshForms()
  self:EnsureEventFrame()
  self.pendingStateUpdate = nil
  self.pendingCooldownUpdate = nil
  Core:CancelFrameUpdate(self)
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
  local skin = Core:GetSpecialSkin("stance")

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
  Core:CancelFrameUpdate(self)
  self:HideBar()
  self.eventFrame:UnregisterAllEvents()
  self.formsEventRegistered = nil
  self.runtimeEventsRegistered = nil
end

StanceBar.EnsureEventFrame = P:Def("StanceBar:EnsureEventFrame", StanceBar.EnsureEventFrame)
StanceBar.SetRuntimeEventsEnabled = P:Def("StanceBar:SetRuntimeEventsEnabled", StanceBar.SetRuntimeEventsEnabled)
StanceBar.QueueRuntimeUpdate = P:Def("StanceBar:QueueRuntimeUpdate", StanceBar.QueueRuntimeUpdate)
StanceBar.OnFrameUpdate = P:Def("StanceBar:OnFrameUpdate", StanceBar.OnFrameUpdate)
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
StanceBar.HideBar = P:Def("StanceBar:HideBar", StanceBar.HideBar)
StanceBar.Disable = P:Def("StanceBar:Disable", StanceBar.Disable)
GetStanceDefaultPoint = P:Def("GetStanceDefaultPoint", GetStanceDefaultPoint)
UpdateStanceState = P:Def("UpdateStanceState", UpdateStanceState)
UpdateStanceCooldown = P:Def("UpdateStanceCooldown", UpdateStanceCooldown)
GetStanceActionName = P:Def("GetStanceActionName", GetStanceActionName)
CreateStanceButton = P:Def("CreateStanceButton", CreateStanceButton)

Core:RegisterSubsystem("stance", StanceBar)
