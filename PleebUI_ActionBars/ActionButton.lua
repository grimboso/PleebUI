local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Core = ns.ActionBarsCore

local Engine = {
  enabled = false,
  buttons = setmetatable({}, { __mode = "k" }),
  activeButtons = {},
  actionSlotButtons = {},
  rangeActionCounts = {},
  spellEventButtons = {},
  flyoutButtons = {},
  summonPetButtons = {},
  pendingButtonRefreshes = {},
  flushingButtonRefreshes = {},
  pendingIconButtons = {},
  pendingCooldownButtons = {},
  flushingIconButtons = {},
  flashingButtons = setmetatable({}, { __mode = "k" }),
  flashingButtonCount = 0,
  flashTime = 0,
  runtimeFlushID = 0,
}
ns.ActionButtonEngine = Engine

local P = select(1, ns.Pleebug:DropIn(Engine))
local LibKeyBound = Core.LibKeyBound

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local GetActionInfo = GetActionInfo
local issecretvalue = issecretvalue
local C_ActionBar = C_ActionBar
local C_Spell = C_Spell
local EMPTY_COOLDOWN_DURATION = C_DurationUtil.CreateDuration()
local GetActionCooldownDuration = C_ActionBar.GetActionCooldownDuration
local GetActionCharges = C_ActionBar.GetActionCharges
local GetActionChargeDuration = C_ActionBar.GetActionChargeDuration
local GetActionLossOfControlCooldownInfo = C_ActionBar.GetActionLossOfControlCooldownInfo
local GetActionLossOfControlCooldownDuration = C_ActionBar.GetActionLossOfControlCooldownDuration
local ActionBarActionButtonMixin = ActionBarActionButtonMixin
local BaseActionButtonMixin = BaseActionButtonMixin
local ActionButtonSpellAlertManager = ActionButtonSpellAlertManager
local useOwnedProcGlow = ns.Client.IsRetail122
local Glow = ns.Glow
local PROC_GLOW_DESIGN = { blizzardColor = true }
local ClearNewActionHighlight = ClearNewActionHighlight
local pairs = pairs
local select = select
local type = type
local tostring = tostring
local string_format = string.format
local wipe = wipe
local ACTION_FLASH_TIME = ATTACK_BUTTON_FLASH_TIME

local UpdateButtonCooldown

local ACTION_BUTTON_CAST_TYPE = {
  Cast = 1,
  Channel = 2,
  Empowered = 3,
}

local PUI_UPDATE_STATE_SNIPPET = [[
  local state = tostring(...)
  self:SetAttribute("state", state)

  local active = self:GetAttribute("pui-active")
  local page
  if self:GetAttribute("pui-paged") then
    page = tonumber(state) or 0
    if self:GetAttribute("pui-normal-visible") ~= true then
      active = false
    end
  end

  local action
  if active then
    if page then
      if page > 0 then
        local buttonIndex = self:GetAttribute("pui-button-index")
        if buttonIndex then
          action = buttonIndex + ((page - 1) * 12)
        end
      end
    else
      action = self:GetAttribute(format("pui-action-%s", state))
    end
  end

  if action then
    self:SetAttribute("type", "action")
    self:SetAttribute("action", action)
    self:SetAttribute("typerelease", "actionrelease")
  else
    self:SetAttribute("type", "empty")
    self:SetAttribute("action", nil)
    self:SetAttribute("typerelease", nil)
  end

  if active then
    self:SetAttribute("statehidden", nil)
    self:Show(true)
  else
    self:SetAttribute("statehidden", true)
    self:Hide(true)
  end
]]

local PUI_CHILD_UPDATE_STATE_SNIPPET = [[
  self:RunAttribute("PUI_UpdateState", message)
  self:CallMethod("UpdateAction")
]]

local function GetActionName(button)
  return string_format("%s Button %d", button.__puiBarLabel, button.__puiButtonIndex)
end

local function OnEnter(button)
  BaseActionButtonMixin.BaseActionButtonMixin_OnEnter(button)
  if button.action and Core:ShouldShowActionTooltip() then
    button:SetTooltip()
  end
  LibKeyBound:Set(button)
end

local function OnLeave(button)
  BaseActionButtonMixin.BaseActionButtonMixin_OnLeave(button)
  GameTooltip:Hide()
end

local function SetButtonChecked(button, checked)
  button:SetChecked(checked)
  local border = button.__puiCheckedBorder
  if border then
    border:SetShown(checked)
  end
end

local function ApplyButtonCheckedState(button, isCurrent, isAutoRepeat, isAutoCastPet)
  SetButtonChecked(button, (isCurrent or isAutoRepeat) and not isAutoCastPet)
end

local function UpdateButtonState(button)
  local action = button.action
  if not action then
    SetButtonChecked(button, false)
    return
  end

  local isCurrent = C_ActionBar.IsCurrentAction(action)
  local isAutoRepeat = C_ActionBar.IsAutoRepeatAction(action)
  local isAutoCastPet = C_ActionBar.IsAutoCastPetAction(action)
  if issecretvalue(isCurrent) or issecretvalue(isAutoRepeat) or issecretvalue(isAutoCastPet) then
    return
  end

  ApplyButtonCheckedState(button, isCurrent, isAutoRepeat, isAutoCastPet)
end

local function UpdateButtonUsable(button, action, isUsable, notEnoughMana)
  if issecretvalue(action) then
    return
  end
  if action ~= nil and action ~= button.action then
    return
  end

  if issecretvalue(isUsable) or issecretvalue(notEnoughMana) then
    return
  end
  if isUsable == nil or notEnoughMana == nil then
    isUsable, notEnoughMana = C_ActionBar.IsUsableAction(button.action)
    if issecretvalue(isUsable) or issecretvalue(notEnoughMana) then
      return
    end
  end

  if isUsable then
    button.icon:SetVertexColor(1, 1, 1)
  elseif notEnoughMana then
    button.icon:SetVertexColor(0.5, 0.5, 1)
  else
    button.icon:SetVertexColor(0.4, 0.4, 0.4)
  end

  local locked = C_LevelLink.IsActionLocked(button.action)
  if issecretvalue(locked) then
    return
  end

  button.icon:SetDesaturated(locked == true)
  button.LevelLinkLockIcon:SetShown(locked == true)
end

local function UsesPleebUIProcGlow()
  return useOwnedProcGlow or Glow.IsCalm()
end

local function RefreshButtonProcGlowCooldown(button)
  local duration
  if not Core.procGlowOnCooldown and button.action and button.__puiHasAction then
    duration = GetActionCooldownDuration(button.action, true)
  end

  if UsesPleebUIProcGlow() then
    Glow.HideDuringCooldown(button.__puiProcGlow, duration)
  elseif duration then
    button.SpellActivationAlert:SetAlphaFromBoolean(duration:IsActive(), 0, 1)
  else
    button.SpellActivationAlert:SetAlpha(1)
  end
end

local function IsButtonProcGlowShown(button)
  if UsesPleebUIProcGlow() then
    return button.__puiProcGlow ~= nil and button.__puiProcGlow.shown
  end
  return button.SpellActivationAlert ~= nil and button.SpellActivationAlert:IsShown()
end

local function SetButtonProcGlow(button, shown)
  if UsesPleebUIProcGlow() then
    local glow = button.__puiProcGlow
    if shown then
      if not glow then
        glow = Glow.Attach(button, 8)
        button.__puiProcGlow = glow
      end
      Glow.Show(glow, "PROC", nil, PROC_GLOW_DESIGN)
    elseif glow then
      Glow.Hide(glow)
    end
  elseif shown then
    ActionButtonSpellAlertManager:ShowAlert(button)
  else
    ActionButtonSpellAlertManager:HideAlert(button)
  end

  if shown and IsButtonProcGlowShown(button) then
    RefreshButtonProcGlowCooldown(button)
  end
end

local function UpdateButtonSpellAlert(button)
  local spellID = button.__puiSpellEventID
  if not spellID then
    if not useOwnedProcGlow or not button.__puiFlyoutID then
      SetButtonProcGlow(button, false)
    end
    return
  end

  local shown = C_SpellActivationOverlay.IsSpellOverlayed(spellID)
  if useOwnedProcGlow and not issecretvalue(shown) and not shown then
    local override = C_Spell.GetOverrideSpell(spellID)
    if not issecretvalue(override) and override and override ~= spellID then
      shown = C_SpellActivationOverlay.IsSpellOverlayed(override)
    end
  end
  if not issecretvalue(shown) then
    SetButtonProcGlow(button, shown == true)
  end
end

local function ClearNativeProcRequest(button)
  button.spellAlertRequested = false
end

local function StartButtonFlash(button, skipStateRefresh)
  if button.flashing ~= 1 then
    button.flashing = 1
    Engine.flashingButtons[button] = true
    Engine.flashingButtonCount = Engine.flashingButtonCount + 1
  end

  Engine.flashTime = 0
  if not skipStateRefresh then
    button:UpdateState()
  end

  Engine.flashDriver:Show()
end

local function StopButtonFlash(button, skipStateRefresh)
  if button.flashing == 1 then
    button.flashing = 0
    if Engine.flashingButtons[button] then
      Engine.flashingButtons[button] = nil
      Engine.flashingButtonCount = Engine.flashingButtonCount - 1
    end
  end

  button.Flash:Hide()
  if not skipStateRefresh then
    button:UpdateState()
  end

  if Engine.flashingButtonCount == 0 then
    Engine.flashDriver:Hide()
  end
end

local function IsButtonFlashing(button)
  return button.flashing == 1
end

local function ClearButtonFlash(button)
  button.AutoCastOverlay:ShowAutoCastEnabled(false)
  button.AutoCastOverlay:Hide()
end

local function FlashDriverOnUpdate(_, elapsed)
  local flashTime = Engine.flashTime - elapsed
  if flashTime > 0 then
    Engine.flashTime = flashTime
    return
  end

  local overtime = -flashTime
  if overtime >= ACTION_FLASH_TIME then
    overtime = 0
  end
  Engine.flashTime = ACTION_FLASH_TIME - overtime

  for button in pairs(Engine.flashingButtons) do
    if button.Flash:IsShown() then
      button.Flash:Hide()
    else
      button.Flash:Show()
    end
  end
end

local function ApplyButtonFlashState(button, isAttack, isCurrent, isAutoRepeat, skipStateRefresh)
  if (isAttack and isCurrent) or isAutoRepeat then
    button:StartFlash(skipStateRefresh)
  else
    button:StopFlash(skipStateRefresh)
  end
end

local function UpdateButtonFlash(button, skipStateRefresh)
  local action = button.action
  if not action then
    button:StopFlash(skipStateRefresh)
    return
  end

  local isAttack = C_ActionBar.IsAttackAction(action)
  local isCurrent = C_ActionBar.IsCurrentAction(action)
  local isAutoRepeat = C_ActionBar.IsAutoRepeatAction(action)
  if issecretvalue(isAttack) or issecretvalue(isCurrent) or issecretvalue(isAutoRepeat) then
    return
  end

  ApplyButtonFlashState(button, isAttack, isCurrent, isAutoRepeat, skipStateRefresh)
end

local function UpdateButtonStateAndFlash(button)
  local action = button.action
  if not action then
    SetButtonChecked(button, false)
    button:StopFlash(true)
    return
  end

  local isAttack = C_ActionBar.IsAttackAction(action)
  local isCurrent = C_ActionBar.IsCurrentAction(action)
  local isAutoRepeat = C_ActionBar.IsAutoRepeatAction(action)
  local isAutoCastPet = C_ActionBar.IsAutoCastPetAction(action)
  if issecretvalue(isAttack)
    or issecretvalue(isCurrent)
    or issecretvalue(isAutoRepeat)
    or issecretvalue(isAutoCastPet)
  then
    return
  end

  ApplyButtonCheckedState(button, isCurrent, isAutoRepeat, isAutoCastPet)
  ApplyButtonFlashState(button, isAttack, isCurrent, isAutoRepeat, true)
end

local function UpdateButtonProfessionQuality(button)
  local isItem = C_ActionBar.IsItemAction(button.action)
  if issecretvalue(isItem) then
    return
  end

  if isItem then
    local qualityInfo = C_ActionBar.GetProfessionQualityInfo(button.action)
    if not issecretvalue(qualityInfo) and qualityInfo ~= nil then
      local atlas = qualityInfo.iconInventory
      if not issecretvalue(atlas) and atlas ~= nil then
        if not button.ProfessionQualityOverlayFrame then
          button.ProfessionQualityOverlayFrame = button:CreateTextureOverlayFrame()
          button.ProfessionQualityOverlayFrame:SetPoint("TOPLEFT", 14, -14)
        end
        button.ProfessionQualityOverlayFrame:Show()
        button.ProfessionQualityOverlayFrame.Texture:SetAtlas(atlas, TextureKitConstants.UseAtlasSize)
        return
      end
    end
  end

  button:ClearProfessionQuality()
end

local function UpdateButtonEquipped(button)
  button:UpdateProfessionQuality()

  local isEquipped = C_ActionBar.IsEquippedAction(button.action)
  if not issecretvalue(isEquipped) then
    if isEquipped == true then
      button.Border:Show()
    else
      button.Border:Hide()
    end
  end
end

local function UpdateButtonAssistedCombat(button)
  local action = button.action
  if not action then
    if button.AssistedCombatRotationFrame then
      button.AssistedCombatRotationFrame:Hide()
    end
    return false
  end

  local shown = C_ActionBar.IsAssistedCombatAction(action)
  if issecretvalue(shown) then
    if button.AssistedCombatRotationFrame then
      button.AssistedCombatRotationFrame:Hide()
    end
    return false
  end

  local rotationFrame = button.AssistedCombatRotationFrame
  if shown and not rotationFrame then
    rotationFrame = CreateFrame("Frame", nil, button, "ActionBarButtonAssistedCombatRotationTemplate")
    button.AssistedCombatRotationFrame = rotationFrame
  end

  if rotationFrame then
    local isShown = rotationFrame:IsShown()
    if shown ~= isShown then
      rotationFrame:SetShown(shown == true)
      EventRegistry:TriggerEvent("ActionButton.OnAssistedCombatRotationFrameChanged", button, shown)
    end
  end
  return shown == true
end

local function OnShow(button)
  if button.__puiActionActive then
    Engine:RefreshButton(button)
  end
end

local function OnHide(button)
  Engine:UnregisterButtonRangeCheck(button)
  button:StopFlash(true)
  Engine:UnregisterButtonTopology(button)
end

local function UpdateRangeIndicator(button, checksRange, inRange)
  local outOfRange = checksRange and not inRange or false
  if button.__puiOutOfRange ~= outOfRange then
    button.__puiOutOfRange = outOfRange
    Core:ApplyTextColor(button, button.__puiActionBarSkin, "hotkey")
  end
end

local function OnEvent(button, event, ...)
  if event == "ACTION_RANGE_CHECK_UPDATE" then
    local _, inRange, checksRange = ...
    UpdateRangeIndicator(button, checksRange, inRange)
  end
end

local function PostClick(button)
  if button.__puiActionActive and button.action then
    button:UpdateState()
  end
end

local BUTTON_PRESS_SNIPPET = [[
  local fromKeybind = button == "PUI_Keybind"

  if down then
    -- A mouse press that can start a drag must wait for the release, or it would cast first.
    -- Hold spells still start on the press, because the release ends their cast.
    local canDrag = not fromKeybind
      and (not self:GetAttribute("buttonlock") or IsModifiedClick("PICKUPACTION"))

    -- Read the slot on every press because its contents can change during combat.
    local action = self:GetAttribute("action")
    local isHoldSpell = false
    if action then
      local actionType, id, subType = GetActionInfo(action)
      if actionType == "spell" or (actionType == "macro" and subType == "spell") then
        isHoldSpell = IsPressHoldReleaseSpell(id)
      end
    end

    self:SetAttribute("pressAndHoldAction", isHoldSpell)
    self:SetAttribute("useOnKeyDown", self:GetAttribute("pui-cast-on-down") and not canDrag)
  end

  if fromKeybind then
    return "LeftButton"
  end
]]

local BUTTON_DRAG_SNIPPET = [[
  local action = self:GetAttribute("action")
  if not action or (self:GetAttribute("buttonlock") and not IsModifiedClick("PICKUPACTION")) then
    return false
  end
  return "action", action
]]

-- Picking up a slot while holding something places it there.
local BUTTON_DROP_SNIPPET = [[
  local action = self:GetAttribute("action")
  if not action or not kind then
    return false
  end
  return "action", action
]]

local function SetupButtonInput(button, header)
  header:WrapScript(button, "OnClick", BUTTON_PRESS_SNIPPET)
  header:WrapScript(button, "OnDragStart", BUTTON_DRAG_SNIPPET)
  header:WrapScript(button, "OnReceiveDrag", BUTTON_DROP_SNIPPET)
end

local function SpellVFXCastingAnimOnHide(frame)
  local button = frame:GetParent()
  button:ClearReticle()
  button.cooldown:SetSwipeColor(0, 0, 0, 1)
  UpdateButtonCooldown(button, false, false)
end

local function SpellVFXCastingFinishAnimOnFinished(animation)
  animation:GetParent():GetParent():Hide()
  local button = animation:GetParent():GetParent():GetParent()
  button:StopSpellCastAnim(false, button.actionButtonCastType)
end

local function PlayTargettingReticleAnim(button)
  if not button.action or not button:SpellFXEnabled() then
    return
  end

  if button.InterruptDisplay:IsShown() then
    button.InterruptDisplay:Hide()
  end

  local assistedCombat = C_ActionBar.IsAssistedCombatAction(button.action)
  if issecretvalue(assistedCombat) or assistedCombat then
    return
  end

  button.TargetReticleAnimFrame:Setup()
end

local function OnButtonCooldownDone(cooldown)
  local button = cooldown:GetParent()
  if IsButtonProcGlowShown(button) then
    RefreshButtonProcGlowCooldown(button)
  end
end

local function AttachBlizzardRenderMethods(button)
  button.UpdateState = UpdateButtonState
  button.UpdateUsable = UpdateButtonUsable
  button.CreateTextureOverlayFrame = ActionBarActionButtonMixin.CreateTextureOverlayFrame
  button.UpdateProfessionQuality = UpdateButtonProfessionQuality
  button.ClearProfessionQuality = ActionBarActionButtonMixin.ClearProfessionQuality
  button.UpdateSpellAlert = UpdateButtonSpellAlert
  button.UpdateAssistedCombatRotationFrame = UpdateButtonAssistedCombat
  button.UpdateFlash = UpdateButtonFlash
  button.ClearFlash = ClearButtonFlash
  button.StartFlash = StartButtonFlash
  button.StopFlash = StopButtonFlash
  button.IsFlashing = IsButtonFlashing
  button.SpellFXEnabled = ActionBarActionButtonMixin.SpellFXEnabled
  button.ClearReticle = ActionBarActionButtonMixin.ClearReticle
  button.ClearInterruptDisplay = ActionBarActionButtonMixin.ClearInterruptDisplay
  button.PlaySpellCastAnim = ActionBarActionButtonMixin.PlaySpellCastAnim
  button.PlayTargettingReticleAnim = PlayTargettingReticleAnim
  button.StopTargettingReticleAnim = ActionBarActionButtonMixin.StopTargettingReticleAnim
  button.StopSpellCastAnim = ActionBarActionButtonMixin.StopSpellCastAnim
  button.PlaySpellInterruptedAnim = ActionBarActionButtonMixin.PlaySpellInterruptedAnim
  button.SetTooltip = ActionBarActionButtonMixin.SetTooltip
end

function Engine:CreateButton(name, header)
  local button = CreateFrame("CheckButton", name, header, "ActionButtonTemplate, SecureActionButtonTemplate")
  AttachBlizzardRenderMethods(button)
  if useOwnedProcGlow then
    -- This button receives proc events through the engine and never requests a native alert.
    button.RequestSpellAlert = ClearNativeProcRequest
    button.RefreshSpellAlert = ClearNativeProcRequest
    ActionBarButtonEventsFrame:UnregisterShownFrame(button)
    ActionBarActionEventsFrame:UnregisterShownFrame(button)
  end

  button.cooldown:SetScript("OnCooldownDone", OnButtonCooldownDone)
  button.SpellCastAnimFrame:SetScript("OnHide", SpellVFXCastingAnimOnHide)
  button.SpellCastAnimFrame.EndBurst.FinishCastAnim:SetScript("OnFinished", SpellVFXCastingFinishAnimOnFinished)

  button.__puiActionBarManaged = true
  button.__puiActionBarTooltip = true
  button.__puiActionActive = false
  button.__puiOutOfRange = false
  button.header = header
  button.flashing = 0
  button.enableLOCCooldown = true
  button.maxDisplayCount = 9999

  button:SetAttribute("PUI_UpdateState", PUI_UPDATE_STATE_SNIPPET)
  button:SetAttributeNoHandler("_childupdate-state", PUI_CHILD_UPDATE_STATE_SNIPPET)
  button:SetAttribute("checkselfcast", true)
  button:SetAttribute("checkfocuscast", true)
  button:SetAttribute("checkmouseovercast", true)
  button:SetAttribute("useparent-unit", true)
  button:SetAttribute("buttonlock", Core.lockActionBars)
  button:SetAttribute("pui-cast-on-down", Core.castOnKeyDown)
  button:SetAttribute("state", "0")
  button:SetAttribute("pui-active", false)

  button:RegisterForDrag("LeftButton", "RightButton")
  button:RegisterForClicks("AnyDown", "AnyUp")
  button:SetScript("OnAttributeChanged", nil)
  button:SetScript("OnEnter", OnEnter)
  button:SetScript("OnLeave", OnLeave)
  button:SetScript("OnShow", OnShow)
  button:SetScript("OnHide", OnHide)
  button:SetScript("PostClick", PostClick)
  button.OnEvent = OnEvent

  button.HasAction = function(self)
    return self.__puiHasAction == true
  end
  button.UpdateAction = function(self, force)
    local action = self:GetAttribute("action")
    if force or self.action ~= action then
      Engine:RefreshButton(self)
    end
  end
  button.OnActionBarSlotChanged = function(self)
    if self.action then
      ClearNewActionHighlight(self.action, true)
    end
    Engine:QueueButtonRefresh(self)
  end

  SetupButtonInput(button, header)

  self.buttons[button] = true
  self:ApplyButtonSecureState(button)
  return button
end

function Engine:ConfigureButton(button, bindingAction, barLabel, buttonIndex)
  Core:SetButtonBindings(button, bindingAction)
  button.__puiBarLabel = barLabel
  button.__puiButtonIndex = buttonIndex
  button:SetAttribute("buttonlock", Core.lockActionBars)
  button:SetAttribute("pui-cast-on-down", Core.castOnKeyDown)

  button.GetActionName = GetActionName
  button.OnEnter = function(self)
    LibKeyBound:Set(self)
  end

  button:UpdateHotkeys()
end

local function RemoveIndexedButton(buttons, button, indexField)
  local index = button[indexField]
  if not index then
    return
  end

  local lastIndex = #buttons
  local lastButton = buttons[lastIndex]

  if index ~= lastIndex then
    buttons[index] = lastButton
    lastButton[indexField] = index
  end

  buttons[lastIndex] = nil
  button[indexField] = nil
end

function Engine:UnregisterButtonContent(button)
  if useOwnedProcGlow then
    SetButtonProcGlow(button, false)
  end
  local spellID = button.__puiSpellEventID
  if spellID and button.__puiSpellEventIndex then
    local buttons = self.spellEventButtons[spellID]
    if buttons then
      RemoveIndexedButton(buttons, button, "__puiSpellEventIndex")
      if #buttons == 0 then
        self.spellEventButtons[spellID] = nil
      end
    else
      button.__puiSpellEventIndex = nil
    end
  end

  if button.__puiFlyoutIndex then
    RemoveIndexedButton(self.flyoutButtons, button, "__puiFlyoutIndex")
  end

  if button.__puiSummonPetIndex then
    RemoveIndexedButton(self.summonPetButtons, button, "__puiSummonPetIndex")
  end

  button.__puiSpellEventID = nil
  button.__puiFlyoutID = nil
  button.__puiContentActionType = nil
  button.__puiContentActionID = nil
  button.__puiContentActionSubType = nil
  button.__puiIgnoresPetState = nil
end

function Engine:RefreshButtonContent(button)
  if not button.__puiActiveButtonIndex or not button.action or not button.__puiHasAction then
    self:UnregisterButtonContent(button)
    return
  end

  local actionType, actionID, actionSubType = GetActionInfo(button.action)
  if issecretvalue(actionType) or issecretvalue(actionID) or issecretvalue(actionSubType) then
    self:UnregisterButtonContent(button)
    return
  end

  if button.__puiContentActionType == actionType
    and button.__puiContentActionID == actionID
    and button.__puiContentActionSubType == actionSubType
  then
    return
  end

  self:UnregisterButtonContent(button)
  button.__puiContentActionType = actionType
  button.__puiContentActionID = actionID
  button.__puiContentActionSubType = actionSubType
  -- Macros can cast pet abilities, so only the player's own spells and items are independent of the pet.
  button.__puiIgnoresPetState = actionType == "item" or (actionType == "spell" and actionSubType == "spell")

  if (actionType == "spell" or (actionType == "macro" and actionSubType == "spell"))
    and type(actionID) == "number"
    and actionID > 0
  then
    local buttons = self.spellEventButtons[actionID]
    if not buttons then
      buttons = {}
      self.spellEventButtons[actionID] = buttons
    end

    local index = #buttons + 1
    buttons[index] = button
    button.__puiSpellEventID = actionID
    button.__puiSpellEventIndex = index
  end

  if actionType == "flyout" and type(actionID) == "number" and actionID > 0 then
    local index = #self.flyoutButtons + 1
    self.flyoutButtons[index] = button
    button.__puiFlyoutID = actionID
    button.__puiFlyoutIndex = index
  elseif actionType == "summonpet" then
    local index = #self.summonPetButtons + 1
    self.summonPetButtons[index] = button
    button.__puiSummonPetIndex = index
  end
end

local function HasButtonContentChanged(button)
  local actionType, actionID, actionSubType = GetActionInfo(button.action)
  if issecretvalue(actionType) or issecretvalue(actionID) or issecretvalue(actionSubType) then
    return false
  end
  return button.__puiContentActionType ~= actionType
    or button.__puiContentActionID ~= actionID
    or button.__puiContentActionSubType ~= actionSubType
end

-- Blizzard override buttons share these action slots, so PleebUI keeps its range subscribers addon-owned.
function Engine:RegisterButtonRangeCheck(button)
  local action = button.action
  if not action or button.__puiRangeAction == action then
    return
  end

  if button.__puiRangeAction then
    self:UnregisterButtonRangeCheck(button)
  end

  local count = self.rangeActionCounts[action] or 0
  self.rangeActionCounts[action] = count + 1
  button.__puiRangeAction = action
  if count == 0 then
    C_ActionBar.EnableActionRangeCheck(action, true)
  end

  local inRange = C_ActionBar.IsActionInRange(action, "target")
  if not issecretvalue(inRange) then
    UpdateRangeIndicator(button, inRange ~= nil, inRange)
  end
end

function Engine:UnregisterButtonRangeCheck(button)
  local action = button.__puiRangeAction
  if not action then
    return
  end

  button.__puiRangeAction = nil
  local count = self.rangeActionCounts[action]
  if count == 1 then
    self.rangeActionCounts[action] = nil
    C_ActionBar.EnableActionRangeCheck(action, false)
  else
    self.rangeActionCounts[action] = count - 1
  end
  UpdateRangeIndicator(button, false, false)
end

function Engine:ClearButton(button)
  self:UnregisterButtonContent(button)
  button.__puiHasAction = false
  button.icon:Hide()
  button.icon:SetDesaturated(false)
  button.icon:SetVertexColor(1, 1, 1)
  button.Count:SetText("")
  button.Name:SetText("")
  button.Border:Hide()
  button.LevelLinkLockIcon:Hide()
  button.cooldown:SetCooldownFromDurationObject(EMPTY_COOLDOWN_DURATION, true)
  button.chargeCooldown:Clear()
  button.lossOfControlCooldown:SetCooldownFromDurationObject(EMPTY_COOLDOWN_DURATION, true)
  button.__puiLossOfControlReplacesNormal = nil
  button.__puiLossOfControlActive = nil
  button:StopFlash(true)
  SetButtonChecked(button, false)
  button:ClearFlash()
  button:ClearProfessionQuality()
  button:UpdateAssistedCombatRotationFrame()
  SetButtonProcGlow(button, false)
  ns.ActionBarsPreview.QueueIconRefresh("standard")
end

function Engine:UpdateCount(button)
  if button.action and button.__puiHasAction then
    button.Count:SetText(C_ActionBar.GetActionDisplayCount(button.action, button.maxDisplayCount, "*"))
  else
    button.Count:SetText("")
  end
end

local function RefreshButtonChargeCooldown(button)
  local action = button.action
  local duration
  if action and button.__puiHasAction and not button.__puiLossOfControlReplacesNormal then
    local chargeInfo = GetActionCharges(action)
    if chargeInfo and chargeInfo.isActive then
      duration = GetActionChargeDuration(action)
    end
  end

  local chargeCooldown = button.chargeCooldown
  if duration then
    chargeCooldown:SetCooldownFromDurationObject(duration, true)
  else
    chargeCooldown:Clear()
  end

  local countdownText = button.cooldown:GetCountdownFontString()
  if ns.Client.IsRetail122 then
    if duration then
      countdownText:SetAlphaFromBoolean(duration:IsActive(), 0, 1)
    else
      countdownText:SetAlpha(1)
    end
  else
    countdownText:SetAlphaFromBoolean(chargeCooldown:IsShown(), 0, 1)
  end
end

local function RefreshLossOfControlCooldown(button)
  local action = button.action
  local lossOfControlInfo = GetActionLossOfControlCooldownInfo(action)
  local replacesNormal = lossOfControlInfo.shouldReplaceNormalCooldown

  button.__puiLossOfControlReplacesNormal = replacesNormal
  button.__puiLossOfControlActive = lossOfControlInfo.isActive
  button.lossOfControlCooldown:SetCooldownFromDurationObject(
    GetActionLossOfControlCooldownDuration(action),
    true
  )

  return replacesNormal
end

UpdateButtonCooldown = function(button, refreshCharge, refreshLossOfControl)
  local action = button.action
  if not action or not button.__puiHasAction then
    button.cooldown:SetCooldownFromDurationObject(EMPTY_COOLDOWN_DURATION, true)
    button.chargeCooldown:Clear()
    button.lossOfControlCooldown:SetCooldownFromDurationObject(EMPTY_COOLDOWN_DURATION, true)
    button.__puiLossOfControlReplacesNormal = nil
    button.__puiLossOfControlActive = nil
    return
  end

  local replaceNormalCooldown = button.__puiLossOfControlReplacesNormal
  -- During a lockout the longer of the two cooldowns is shown, and any cooldown change can switch them.
  local readLossOfControl = refreshLossOfControl
    or replaceNormalCooldown == nil
    or button.__puiLossOfControlActive
  if readLossOfControl then
    replaceNormalCooldown = RefreshLossOfControlCooldown(button)
  end

  if replaceNormalCooldown then
    if readLossOfControl then
      button.cooldown:SetCooldownFromDurationObject(EMPTY_COOLDOWN_DURATION, true)
    end
  else
    button.cooldown:SetCooldownFromDurationObject(GetActionCooldownDuration(action), true)
  end

  if refreshCharge or readLossOfControl then
    RefreshButtonChargeCooldown(button)
  end

  if IsButtonProcGlowShown(button) then
    RefreshButtonProcGlowCooldown(button)
  end
end

function Engine:SyncActionUIButton(button, action)
  if action then
    if button.__puiActionUIButtonAction == action then
      return
    end

    C_ActionBar.RegisterActionUIButton(button, action, button.cooldown)
    button.__puiActionUIButtonAction = action
  elseif button.__puiActionUIButtonAction then
    C_ActionBar.UnregisterActionUIButton(button)
    button.__puiActionUIButtonAction = nil
  end
end

function Engine:RefreshButton(button)
  if not button.__puiActionActive then
    return
  end

  local action = button:GetAttribute("action")
  if button.action ~= action then
    self:UnregisterButtonRangeCheck(button)
    self:UnregisterButtonTopology(button)
    button.action = action
  end
  self:RegisterButtonTopology(button)
  self:SyncActionUIButton(button, action)

  if not action then
    self:ClearButton(button)
    return
  end

  local hasAction = C_ActionBar.HasAction(action)
  if issecretvalue(hasAction) then
    if button:IsVisible() then
      self:RegisterButtonRangeCheck(button)
    end
    return
  end
  button.__puiHasAction = hasAction

  if not hasAction then
    self:UnregisterButtonRangeCheck(button)
    self:ClearButton(button)
    button:SetAlpha((Core.alwaysShowGrid or Core.actionGridShown) and 1 or 0)
    button:UpdateFlyout()
    return
  end

  if button:IsVisible() then
    self:RegisterButtonRangeCheck(button)
  end

  self:RefreshButtonContent(button)

  button:SetAlpha(1)
  button.icon:SetTexture(C_ActionBar.GetActionTexture(action))
  button.icon:Show()
  button.icon:SetDesaturated(false)
  ns.ActionBarsPreview.QueueIconRefresh("standard")

  UpdateButtonStateAndFlash(button)
  button:UpdateUsable()
  UpdateButtonEquipped(button)

  local usesActionText = C_ActionBar.UsesActionText(action)
  if not issecretvalue(usesActionText) then
    if usesActionText then
      button.Name:SetText(C_ActionBar.GetActionText(action))
    else
      button.Name:SetText("")
    end
  end

  self:UpdateCount(button)
  UpdateButtonCooldown(button, true, true)
  button:UpdateFlyout()
  button:UpdateSpellAlert()
  button:UpdateAssistedCombatRotationFrame()

  if GameTooltip:GetOwner() == button and Core:ShouldShowActionTooltip() then
    button:SetTooltip()
  end
end

function Engine:RefreshTooltipPolicy()
  if GameTooltip:IsForbidden() then
    return
  end

  local tooltipOwner = GameTooltip:GetOwner()
  if not tooltipOwner or not tooltipOwner.__puiActionBarTooltip then
    return
  end

  if not Core:ShouldShowActionTooltip() then
    GameTooltip:Hide()
  elseif self.buttons[tooltipOwner] and tooltipOwner.__puiActionActive and tooltipOwner.__puiHasAction then
    tooltipOwner:SetTooltip()
  end
end

function Engine:ApplyButtonSecureState(button)
  if InCombatLockdown() then
    return
  end

  local header = button.header
  header:SetFrameRef("puiStateButton", button)
  header:Execute([[
    local frame = self:GetFrameRef("puiStateButton")
    control:RunFor(frame, frame:GetAttribute("PUI_UpdateState"), frame:GetAttribute("state"))
  ]])
end

function Engine:SetButtonAction(button, action, active)
  if active ~= true then
    self:DeactivateButton(button)
    return
  end

  button.__puiActionActive = true
  button:SetAttribute("pui-active", true)

  if not button:GetAttribute("pui-paged") then
    local state = tostring(button:GetAttribute("state") or "0")
    button:SetAttribute("pui-action-" .. state, action)
  end
  self:ApplyButtonSecureState(button)
  self:RefreshButton(button)
end

function Engine:DeactivateButton(button)
  self:UnregisterButtonRangeCheck(button)
  button.__puiActionActive = false
  button:SetAttribute("pui-active", false)

  if not button:GetAttribute("pui-paged") then
    local state = tostring(button:GetAttribute("state") or "0")
    button:SetAttribute("pui-action-" .. state, nil)
  end
  self:ApplyButtonSecureState(button)
  self:UnregisterButtonTopology(button)
  self:SyncActionUIButton(button, nil)
  button.action = nil
  self:ClearButton(button)
end

function Engine:UnregisterButtonTopology(button)
  self:UnregisterButtonContent(button)

  local activeIndex = button.__puiActiveButtonIndex
  if activeIndex then
    local lastIndex = #self.activeButtons
    local lastButton = self.activeButtons[lastIndex]

    if activeIndex ~= lastIndex then
      self.activeButtons[activeIndex] = lastButton
      lastButton.__puiActiveButtonIndex = activeIndex
    end

    self.activeButtons[lastIndex] = nil
    button.__puiActiveButtonIndex = nil
  end

  local indexedAction = button.__puiIndexedAction
  local actionSlotIndex = button.__puiActionSlotIndex
  if indexedAction and actionSlotIndex then
    local buttons = self.actionSlotButtons[indexedAction]
    if buttons then
      local lastIndex = #buttons
      local lastButton = buttons[lastIndex]

      if actionSlotIndex ~= lastIndex then
        buttons[actionSlotIndex] = lastButton
        lastButton.__puiActionSlotIndex = actionSlotIndex
      end

      buttons[lastIndex] = nil
      if #buttons == 0 then
        self.actionSlotButtons[indexedAction] = nil
      end
    end

    button.__puiIndexedAction = nil
    button.__puiActionSlotIndex = nil
  end
end

function Engine:RegisterButtonTopology(button)
  if not button.__puiActionActive
    or not button.action
    or not button:IsVisible()
  then
    self:UnregisterButtonTopology(button)
    return
  end

  local action = button.action
  if button.__puiIndexedAction and button.__puiIndexedAction ~= action then
    self:UnregisterButtonTopology(button)
  end

  if not button.__puiActiveButtonIndex then
    local activeIndex = #self.activeButtons + 1
    self.activeButtons[activeIndex] = button
    button.__puiActiveButtonIndex = activeIndex
  end

  if button.__puiIndexedAction == action and button.__puiActionSlotIndex then
    return
  end

  local buttons = self.actionSlotButtons[action]
  if not buttons then
    buttons = {}
    self.actionSlotButtons[action] = buttons
  end

  local actionSlotIndex = #buttons + 1
  buttons[actionSlotIndex] = button
  button.__puiIndexedAction = action
  button.__puiActionSlotIndex = actionSlotIndex
end

function Engine:RefreshUsable(changes)
  for changeIndex = 1, #changes do
    local change = changes[changeIndex]
    local action = change.slot

    if not issecretvalue(action) then
      local buttons = self.actionSlotButtons[action]
      if buttons then
        for buttonIndex = 1, #buttons do
          buttons[buttonIndex]:UpdateUsable(action, change.usable, change.noMana)
        end
      end
    end
  end
end

function Engine:RefreshAllButtons()
  for button in pairs(self.buttons) do
    -- Hidden buttons refresh in OnShow.
    if button.__puiActionActive and button:IsVisible() then
      self:RefreshButton(button)
    end
  end
end

function Engine:QueueButtonRefresh(button)
  if self.pendingFullRefresh
    or not button.__puiActionActive
    or button.__puiRuntimeRefreshQueued
  then
    return
  end

  button.__puiRuntimeRefreshQueued = true
  local buttons = self.pendingButtonRefreshes
  buttons[#buttons + 1] = button
  Core:QueueFrameUpdate(self)
end

function Engine:QueueButtonIcon(button)
  if self.pendingFullRefresh
    or not button.__puiActionActive
    or button.__puiRuntimeIconQueued
  then
    return
  end

  button.__puiRuntimeIconQueued = true
  local buttons = self.pendingIconButtons
  buttons[#buttons + 1] = button
  Core:QueueFrameUpdate(self)
end

function Engine:QueueAllButtonRefresh()
  self.pendingFullRefresh = true
  Core:QueueFrameUpdate(self)
end

function Engine:QueueActionSlotRefresh(action)
  if action == 0 then
    self:QueueAllButtonRefresh()
    return
  end

  local buttons = self.actionSlotButtons[action]
  if not buttons then
    return
  end

  for index = 1, #buttons do
    self:QueueButtonRefresh(buttons[index])
  end
end

-- An icon change can mean the spell was replaced, so its buttons refresh completely.
function Engine:QueueSpellRefresh(spellID)
  if issecretvalue(spellID) then
    return
  end
  if spellID == nil then
    self:QueueRuntimeUpdate("icons")
    return
  end

  local actionSlots = C_ActionBar.FindSpellActionButtons(spellID)
  if not actionSlots then
    return
  end

  for slotIndex = 1, #actionSlots do
    local buttons = self.actionSlotButtons[actionSlots[slotIndex]]
    if buttons then
      for buttonIndex = 1, #buttons do
        self:QueueButtonRefresh(buttons[buttonIndex])
      end
    end
  end
end

function Engine:QueueCooldownButtons(buttons)
  local pending = self.pendingCooldownButtons
  for index = 1, #buttons do
    local button = buttons[index]
    if not button.__puiRuntimeCooldownQueued then
      button.__puiRuntimeCooldownQueued = true
      pending[#pending + 1] = button
      Core:QueueFrameUpdate(self)
    end
  end
end

-- Cooldowns that get shorter are reported per spell. No spell ID means every cooldown changed.
function Engine:QueueSpellCooldown(spellID, baseSpellID)
  if self.pendingFullRefresh or self.pendingCooldownRefresh then
    return
  end
  if issecretvalue(spellID) or issecretvalue(baseSpellID) or spellID == nil then
    self:QueueRuntimeUpdate("cooldown")
    return
  end

  local buttons = self.spellEventButtons[spellID]
  if buttons then
    self:QueueCooldownButtons(buttons)
  end
  local relatedSpellID = baseSpellID or C_Spell.GetOverrideSpell(spellID)
  if issecretvalue(relatedSpellID) or relatedSpellID == spellID then
    return
  end
  local relatedButtons = self.spellEventButtons[relatedSpellID]
  if relatedButtons then
    self:QueueCooldownButtons(relatedButtons)
  end
end

function Engine:QueueSummonPetIcons()
  for index = 1, #self.summonPetButtons do
    self:QueueButtonIcon(self.summonPetButtons[index])
  end
end

function Engine:QueueRuntimeUpdate(kind, value)
  if self.pendingFullRefresh then
    return
  end

  if kind == "cooldown" then
    self.pendingCooldownRefresh = true
  elseif kind == "chargeCount" then
    self.pendingChargeCountRefresh = true
  elseif kind == "lossOfControl" then
    self.pendingLossOfControlRefresh = true
  elseif kind == "icons" then
    self.pendingIconRefresh = true
  elseif kind == "equipped" then
    self.pendingEquippedRefresh = true
  elseif kind == "usable" then
    self.pendingUsableRefresh = true
  elseif kind == "state" then
    self.pendingStateRefresh = true
  elseif kind == "petState" then
    self.pendingPetStateRefresh = true
  elseif kind == "assisted" then
    self.pendingAssistedCombatRefresh = true
  elseif kind == "combatFlash" then
    self.pendingCombatFlash = value
  elseif kind == "autoRepeatFlash" then
    self.pendingAutoRepeatFlash = value
  end

  Core:QueueFrameUpdate(self)
end

local function RefreshCooldownTooltip(flushID)
  if GameTooltip:IsForbidden() then
    return
  end

  local tooltipOwner = GameTooltip:GetOwner()
  if tooltipOwner
    and tooltipOwner.__puiRuntimeFlushID ~= flushID
    and Engine.buttons[tooltipOwner]
    and tooltipOwner.__puiActionActive
    and tooltipOwner.__puiHasAction
    and Core:ShouldShowActionTooltip()
  then
    tooltipOwner:SetTooltip()
  end
end

local function FlushFullRefresh(self, refreshButtons, iconButtons)
  for index = 1, #refreshButtons do
    refreshButtons[index].__puiRuntimeRefreshQueued = nil
  end
  for index = 1, #iconButtons do
    iconButtons[index].__puiRuntimeIconQueued = nil
  end
  wipe(refreshButtons)
  wipe(iconButtons)
  self:RefreshAllButtons()
end

local function FlushQueuedButtonRefreshes(self, refreshButtons, flushID)
  for index = 1, #refreshButtons do
    local button = refreshButtons[index]
    button.__puiRuntimeRefreshQueued = nil

    if button.__puiActionActive then
      self:RefreshButton(button)
      button.__puiRuntimeFlushID = flushID
    end
  end
  wipe(refreshButtons)
end

local function FlushQueuedIconRefreshes(self, iconButtons, iconRefresh, flushID)
  if not iconRefresh then
    for index = 1, #iconButtons do
      local button = iconButtons[index]
      button.__puiRuntimeIconQueued = nil

      if button.__puiRuntimeFlushID ~= flushID and button.__puiHasAction then
        button.icon:SetTexture(C_ActionBar.GetActionTexture(button.action))
      end
    end
  else
    for index = 1, #iconButtons do
      iconButtons[index].__puiRuntimeIconQueued = nil
    end
  end
  wipe(iconButtons)
end

local function FlushQueuedCooldowns(self, cooldownButtons, alreadyCovered, flushID)
  for index = 1, #cooldownButtons do
    local button = cooldownButtons[index]
    button.__puiRuntimeCooldownQueued = nil

    if not alreadyCovered and button.__puiRuntimeFlushID ~= flushID and button.__puiHasAction then
      UpdateButtonCooldown(button, true, false)
    end
  end
  wipe(cooldownButtons)

  if not alreadyCovered then
    RefreshCooldownTooltip(flushID)
  end
end

local function FlushCooldownAndCountRefresh(self, flushID, cooldownRefresh, chargeCountRefresh)
  for index = 1, #self.activeButtons do
    local button = self.activeButtons[index]
    if button.__puiRuntimeFlushID ~= flushID and button.__puiHasAction then
      if chargeCountRefresh then
        self:UpdateCount(button)
      end
      -- A temporary recast can switch timers on either event.
      if cooldownRefresh or chargeCountRefresh then
        UpdateButtonCooldown(button, true, false)
      end
    end
  end

  if cooldownRefresh then
    RefreshCooldownTooltip(flushID)
  end
end

local function RefreshButtonIcon(self, button)
  button.icon:SetTexture(C_ActionBar.GetActionTexture(button.action))
  if HasButtonContentChanged(button) then
    self:QueueButtonRefresh(button)
  end
end

local function FlushIconRefresh(self, flushID)
  for index = 1, #self.activeButtons do
    local button = self.activeButtons[index]
    if button.__puiRuntimeFlushID ~= flushID and button.__puiHasAction then
      RefreshButtonIcon(self, button)
    end
  end
end

local function FlushBroadRefresh(
  self,
  flushID,
  cooldownRefresh,
  chargeCountRefresh,
  lossOfControlRefresh,
  iconRefresh,
  equippedRefresh,
  usableRefresh,
  stateRefresh,
  petStateRefresh,
  assistedCombatRefresh,
  combatFlash,
  autoRepeatFlash
)
  for index = 1, #self.activeButtons do
    local button = self.activeButtons[index]
    if button.__puiRuntimeFlushID ~= flushID and button.__puiHasAction then
      local refreshPetState = petStateRefresh and not button.__puiIgnoresPetState
      if refreshPetState then
        UpdateButtonStateAndFlash(button)
      elseif stateRefresh then
        button:UpdateState()
      end

      local refreshCheckedState = false
      local isAttack

      if combatFlash ~= nil then
        isAttack = C_ActionBar.IsAttackAction(button.action)
        if not issecretvalue(isAttack) and isAttack then
          if combatFlash then
            button:StartFlash(true)
          else
            button:StopFlash(true)
          end
          refreshCheckedState = true
        end
      end

      if autoRepeatFlash ~= nil then
        if autoRepeatFlash then
          local isAutoRepeat = C_ActionBar.IsAutoRepeatAction(button.action)
          if not issecretvalue(isAutoRepeat) and isAutoRepeat then
            button:StartFlash(true)
            refreshCheckedState = true
          end
        elseif button:IsFlashing() then
          if isAttack == nil then
            isAttack = C_ActionBar.IsAttackAction(button.action)
          end
          if not issecretvalue(isAttack) and not isAttack then
            button:StopFlash(true)
            refreshCheckedState = true
          end
        end
      end

      if refreshCheckedState and not refreshPetState and not stateRefresh then
        button:UpdateState()
      end

      if usableRefresh then
        button:UpdateUsable()
      end

      if iconRefresh then
        RefreshButtonIcon(self, button)
      end

      if equippedRefresh then
        UpdateButtonEquipped(button)
      end

      if chargeCountRefresh then
        self:UpdateCount(button)
      end

      if cooldownRefresh or chargeCountRefresh or lossOfControlRefresh then
        UpdateButtonCooldown(button, true, lossOfControlRefresh == true)
      end

      if assistedCombatRefresh then
        button:UpdateAssistedCombatRotationFrame()
      end
    end
  end

  if cooldownRefresh or lossOfControlRefresh then
    RefreshCooldownTooltip(flushID)
  end
end

function Engine:FlushRuntimeUpdate()
  local refreshButtons = self.pendingButtonRefreshes
  self.pendingButtonRefreshes = self.flushingButtonRefreshes
  self.flushingButtonRefreshes = refreshButtons
  wipe(self.pendingButtonRefreshes)

  local iconButtons = self.pendingIconButtons
  self.pendingIconButtons = self.flushingIconButtons
  self.flushingIconButtons = iconButtons
  wipe(self.pendingIconButtons)

  local fullRefresh = self.pendingFullRefresh
  local cooldownRefresh = self.pendingCooldownRefresh
  local chargeCountRefresh = self.pendingChargeCountRefresh
  local lossOfControlRefresh = self.pendingLossOfControlRefresh
  local iconRefresh = self.pendingIconRefresh
  local equippedRefresh = self.pendingEquippedRefresh
  local usableRefresh = self.pendingUsableRefresh
  local stateRefresh = self.pendingStateRefresh
  local petStateRefresh = self.pendingPetStateRefresh
  local assistedCombatRefresh = self.pendingAssistedCombatRefresh
  local combatFlash = self.pendingCombatFlash
  local autoRepeatFlash = self.pendingAutoRepeatFlash

  self.pendingFullRefresh = nil
  self.pendingCooldownRefresh = nil
  self.pendingChargeCountRefresh = nil
  self.pendingLossOfControlRefresh = nil
  self.pendingIconRefresh = nil
  self.pendingEquippedRefresh = nil
  self.pendingUsableRefresh = nil
  self.pendingStateRefresh = nil
  self.pendingPetStateRefresh = nil
  self.pendingAssistedCombatRefresh = nil
  self.pendingCombatFlash = nil
  self.pendingAutoRepeatFlash = nil

  self.runtimeFlushID = self.runtimeFlushID + 1
  local flushID = self.runtimeFlushID

  if not fullRefresh and #refreshButtons > 0 then
    FlushQueuedButtonRefreshes(self, refreshButtons, flushID)
  end

  if #self.pendingCooldownButtons > 0 then
    FlushQueuedCooldowns(
      self,
      self.pendingCooldownButtons,
      fullRefresh or cooldownRefresh or chargeCountRefresh or lossOfControlRefresh,
      flushID
    )
  end

  if fullRefresh then
    FlushFullRefresh(self, refreshButtons, iconButtons)
    return
  end

  if #iconButtons > 0 then
    FlushQueuedIconRefreshes(self, iconButtons, iconRefresh, flushID)
  end

  local hasBroadRefresh = cooldownRefresh
    or chargeCountRefresh
    or lossOfControlRefresh
    or iconRefresh
    or equippedRefresh
    or usableRefresh
    or stateRefresh
    or petStateRefresh
    or assistedCombatRefresh
    or combatFlash ~= nil
    or autoRepeatFlash ~= nil

  if not hasBroadRefresh then
    return
  end

  local hasNonCooldownRefresh = lossOfControlRefresh
    or iconRefresh
    or equippedRefresh
    or usableRefresh
    or stateRefresh
    or petStateRefresh
    or assistedCombatRefresh
    or combatFlash ~= nil
    or autoRepeatFlash ~= nil

  if (cooldownRefresh or chargeCountRefresh) and not hasNonCooldownRefresh then
    FlushCooldownAndCountRefresh(self, flushID, cooldownRefresh, chargeCountRefresh)
    return
  end

  local hasNonIconRefresh = cooldownRefresh
    or chargeCountRefresh
    or lossOfControlRefresh
    or equippedRefresh
    or usableRefresh
    or stateRefresh
    or petStateRefresh
    or assistedCombatRefresh
    or combatFlash ~= nil
    or autoRepeatFlash ~= nil

  if iconRefresh and not hasNonIconRefresh then
    FlushIconRefresh(self, flushID)
    return
  end

  FlushBroadRefresh(
    self,
    flushID,
    cooldownRefresh,
    chargeCountRefresh,
    lossOfControlRefresh,
    iconRefresh,
    equippedRefresh,
    usableRefresh,
    stateRefresh,
    petStateRefresh,
    assistedCombatRefresh,
    combatFlash,
    autoRepeatFlash
  )
end

function Engine:OnFrameUpdate()
  if not self.enabled then
    return
  end

  local refreshIcons = self.pendingIconRefresh or #self.pendingIconButtons > 0
  self:FlushRuntimeUpdate()
  if refreshIcons then
    ns.ActionBarsPreview.QueueIconRefresh("standard")
  end
end

function Engine:UpdateProcGlow(spellID, shown)
  if issecretvalue(spellID) or spellID == nil then
    return
  end

  local buttons = self.spellEventButtons[spellID]
  if buttons then
    for buttonIndex = 1, #buttons do
      SetButtonProcGlow(buttons[buttonIndex], shown)
    end
  end

  if useOwnedProcGlow then
    local baseSpellID = C_Spell.GetBaseSpell(spellID)
    if not issecretvalue(baseSpellID) and baseSpellID and baseSpellID ~= spellID then
      local baseButtons = self.spellEventButtons[baseSpellID]
      if baseButtons then
        local override = C_Spell.GetOverrideSpell(baseSpellID)
        if not issecretvalue(override) and override == spellID then
          for index = 1, #baseButtons do
            SetButtonProcGlow(baseButtons[index], shown)
          end
        end
      end
    end
  end

  for index = 1, #self.flyoutButtons do
    local button = self.flyoutButtons[index]
    local containsSpell = FlyoutHasSpell(button.__puiFlyoutID, spellID)
    if not issecretvalue(containsSpell) and containsSpell then
      SetButtonProcGlow(button, shown)
    end
  end
end

function Engine:RefreshProcGlowCooldowns()
  for index = 1, #self.activeButtons do
    local button = self.activeButtons[index]
    if IsButtonProcGlowShown(button) then
      RefreshButtonProcGlowCooldown(button)
    end
  end
end

function Engine:DispatchSpellCastVisual(event, ...)
  local spellID
  if event == "UNIT_SPELLCAST_SENT" then
    spellID = select(4, ...)
  else
    spellID = select(3, ...)
  end
  if issecretvalue(spellID) or spellID == nil then
    return
  end

  local actionSlots = C_ActionBar.FindSpellActionButtons(C_Spell.GetBaseSpell(spellID))
  if not actionSlots then
    return
  end

  for slotIndex = 1, #actionSlots do
    local buttons = self.actionSlotButtons[actionSlots[slotIndex]]
    if buttons then
      for buttonIndex = 1, #buttons do
        local button = buttons[buttonIndex]
        if event == "UNIT_SPELLCAST_INTERRUPTED" then
          button:PlaySpellInterruptedAnim()
        elseif event == "UNIT_SPELLCAST_START" then
          button:PlaySpellCastAnim(ACTION_BUTTON_CAST_TYPE.Cast)
        elseif event == "UNIT_SPELLCAST_STOP" then
          button:StopSpellCastAnim(true, ACTION_BUTTON_CAST_TYPE.Cast)
          button:StopTargettingReticleAnim()
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
          button:StopSpellCastAnim(false, ACTION_BUTTON_CAST_TYPE.Cast)
          button:StopTargettingReticleAnim()
        elseif event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_FAILED" then
          button:StopTargettingReticleAnim()
        elseif event == "UNIT_SPELLCAST_EMPOWER_START" then
          button:PlaySpellCastAnim(ACTION_BUTTON_CAST_TYPE.Empowered)
        elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
          -- The payload is secret as a whole, and a secret spell ID already returned above.
          if select(4, ...) then
            button:StopSpellCastAnim(false, ACTION_BUTTON_CAST_TYPE.Empowered)
          else
            button:PlaySpellInterruptedAnim()
          end
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
          button:PlaySpellCastAnim(ACTION_BUTTON_CAST_TYPE.Channel)
        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
          button:StopSpellCastAnim(false, ACTION_BUTTON_CAST_TYPE.Channel)
        elseif event == "UNIT_SPELLCAST_RETICLE_TARGET" then
          button:PlayTargettingReticleAnim()
        elseif event == "UNIT_SPELLCAST_RETICLE_CLEAR" then
          button:StopTargettingReticleAnim()
        end
      end
    end
  end
end

function Engine:OnEvent(event, arg1, arg2, ...)
  if event == "ACTIONBAR_SLOT_CHANGED" then
    self:QueueActionSlotRefresh(arg1)
  elseif event == "ACTION_RANGE_CHECK_UPDATE" then
    local buttons = self.actionSlotButtons[arg1]
    if buttons then
      for index = 1, #buttons do
        local button = buttons[index]
        if button.__puiRangeAction == arg1 then
          button:OnEvent(event, arg1, arg2, ...)
        end
      end
    end
  elseif event == "ACTION_USABLE_CHANGED" then
    self:RefreshUsable(arg1)
  elseif event == "ACTIONBAR_UPDATE_STATE"
    or event == "TRADE_SKILL_SHOW"
    or event == "TRADE_SKILL_CLOSE"
    or event == "ARCHAEOLOGY_CLOSED"
  then
    self:QueueRuntimeUpdate("state")
  elseif event == "ACTIONBAR_UPDATE_COOLDOWN" then
    self:QueueRuntimeUpdate("cooldown")
  elseif event == "SPELL_UPDATE_COOLDOWN" then
    self:QueueSpellCooldown(arg1, arg2)
  elseif event == "LOADING_SCREEN_DISABLED" then
    self:QueueRuntimeUpdate("chargeCount")
    self:QueueRuntimeUpdate("lossOfControl")
  elseif event == "SPELL_UPDATE_CHARGES" then
    self:QueueRuntimeUpdate("chargeCount")
  elseif event == "SPELL_UPDATE_ICON" then
    self:QueueSpellRefresh(arg1)
  elseif event == "UPDATE_SHAPESHIFT_FORM" then
    self:QueueRuntimeUpdate("icons")
  elseif event == "PLAYER_EQUIPMENT_CHANGED" then
    self:QueueRuntimeUpdate("equipped")
  elseif event == "START_AUTOREPEAT_SPELL" then
    self:QueueRuntimeUpdate("autoRepeatFlash", true)
  elseif event == "STOP_AUTOREPEAT_SPELL" then
    self:QueueRuntimeUpdate("autoRepeatFlash", false)
  elseif event == "LOSS_OF_CONTROL_ADDED" or event == "LOSS_OF_CONTROL_UPDATE" then
    self:QueueRuntimeUpdate("lossOfControl")
  elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
    self:UpdateProcGlow(arg1, true)
  elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
    self:UpdateProcGlow(arg1, false)
  elseif event == "UNIT_INVENTORY_CHANGED" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
    if Core:ShouldShowActionTooltip() and not GameTooltip:IsForbidden() then
      local tooltipOwner = GameTooltip:GetOwner()
      if tooltipOwner and self.buttons[tooltipOwner] then
        tooltipOwner:SetTooltip()
      end
    end
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    self:RefreshTooltipPolicy()
  elseif event == "PET_STABLE_UPDATE" or event == "PET_STABLE_SHOW" then
    self:QueueAllButtonRefresh()
  elseif event == "UPDATE_SUMMONPETS_ACTION" then
    self:QueueSummonPetIcons()
  elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
    self:QueueRuntimeUpdate("usable")
  elseif event == "PET_BAR_UPDATE" or event == "UNIT_FLAGS" or event == "UNIT_AURA" then
    self:QueueRuntimeUpdate("petState")
  elseif event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
    self:QueueRuntimeUpdate("state")
  elseif event == "COMPANION_UPDATE" and arg1 == "MOUNT" then
    self:QueueRuntimeUpdate("state")
  elseif event == "PLAYER_ENTER_COMBAT" then
    self:QueueRuntimeUpdate("combatFlash", true)
  elseif event == "PLAYER_LEAVE_COMBAT" then
    self:QueueRuntimeUpdate("combatFlash", false)
  else
    self:DispatchSpellCastVisual(event, arg1, arg2, ...)
  end
end

GetActionName = P:Def("ActionButton:GetActionName", GetActionName)
ApplyButtonCheckedState = P:Def("ActionButton:ApplyButtonCheckedState", ApplyButtonCheckedState)
StartButtonFlash = P:Def("ActionButton:StartButtonFlash", StartButtonFlash)
StopButtonFlash = P:Def("ActionButton:StopButtonFlash", StopButtonFlash)
IsButtonFlashing = P:Def("ActionButton:IsButtonFlashing", IsButtonFlashing)
ClearButtonFlash = P:Def("ActionButton:ClearButtonFlash", ClearButtonFlash)
FlashDriverOnUpdate = P:Def("ActionButton:FlashDriverOnUpdate", FlashDriverOnUpdate)
ApplyButtonFlashState = P:Def("ActionButton:ApplyButtonFlashState", ApplyButtonFlashState)
SetupButtonInput = P:Def("ActionButton:SetupButtonInput", SetupButtonInput)
SpellVFXCastingAnimOnHide = P:Def("ActionButton:SpellVFXCastingAnimOnHide", SpellVFXCastingAnimOnHide)
SpellVFXCastingFinishAnimOnFinished = P:Def("ActionButton:SpellVFXCastingFinishAnimOnFinished", SpellVFXCastingFinishAnimOnFinished)
PlayTargettingReticleAnim = P:Def("ActionButton:PlayTargettingReticleAnim", PlayTargettingReticleAnim)
AttachBlizzardRenderMethods = P:Def("ActionButton:AttachBlizzardRenderMethods", AttachBlizzardRenderMethods)
RemoveIndexedButton = P:Def("ActionButton:RemoveIndexedButton", RemoveIndexedButton)
RefreshButtonChargeCooldown = P:Def("ActionButton:RefreshButtonChargeCooldown", RefreshButtonChargeCooldown)
RefreshLossOfControlCooldown = P:Def("ActionButton:RefreshLossOfControlCooldown", RefreshLossOfControlCooldown)
RefreshCooldownTooltip = P:Def("ActionButton:RefreshCooldownTooltip", RefreshCooldownTooltip)
Engine.OnFrameUpdate = P:Def("Engine:OnFrameUpdate", Engine.OnFrameUpdate)

Engine.eventFrame = CreateFrame("Frame")
Engine.eventFrame:SetScript("OnEvent", function(_, event, ...)
  Engine:OnEvent(event, ...)
end)
Core:RegisterFrameUpdates(Engine)
Engine.flashDriver = CreateFrame("Frame")
Engine.flashDriver:Hide()
Engine.flashDriver:SetScript("OnUpdate", FlashDriverOnUpdate)

function Engine:Enable()
  if self.enabled then
    return
  end
  self.enabled = true

  local frame = self.eventFrame
  Core:CancelFrameUpdate(self)

  frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
  frame:RegisterEvent("ACTION_RANGE_CHECK_UPDATE")
  frame:RegisterEvent("ACTION_USABLE_CHANGED")
  frame:RegisterEvent("ACTIONBAR_UPDATE_STATE")
  frame:RegisterEvent("TRADE_SKILL_SHOW")
  frame:RegisterEvent("TRADE_SKILL_CLOSE")
  frame:RegisterEvent("ARCHAEOLOGY_CLOSED")
  frame:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
  frame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
  if ns.Client.IsForever then
    frame:RegisterEvent("LOADING_SCREEN_DISABLED")
  end
  frame:RegisterEvent("SPELL_UPDATE_CHARGES")
  frame:RegisterEvent("SPELL_UPDATE_ICON")
  frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
  frame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
  frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  frame:RegisterEvent("START_AUTOREPEAT_SPELL")
  frame:RegisterEvent("STOP_AUTOREPEAT_SPELL")
  frame:RegisterUnitEvent("LOSS_OF_CONTROL_ADDED", "player")
  frame:RegisterUnitEvent("LOSS_OF_CONTROL_UPDATE", "player")
  frame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
  frame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
  frame:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
  frame:RegisterEvent("PET_STABLE_UPDATE")
  frame:RegisterEvent("PET_STABLE_SHOW")
  frame:RegisterEvent("UPDATE_SUMMONPETS_ACTION")
  frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
  frame:RegisterEvent("PET_BAR_UPDATE")
  frame:RegisterUnitEvent("UNIT_FLAGS", "pet")
  frame:RegisterUnitEvent("UNIT_AURA", "pet")
  frame:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
  frame:RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player")
  frame:RegisterEvent("COMPANION_UPDATE")
  frame:RegisterEvent("PLAYER_REGEN_DISABLED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:RegisterEvent("PLAYER_ENTER_COMBAT")
  frame:RegisterEvent("PLAYER_LEAVE_COMBAT")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_RETICLE_TARGET", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_RETICLE_CLEAR", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_START", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_STOP", "player")
  frame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")

  self.flashDriver:Hide()

  EventRegistry:RegisterCallback("AssistedCombatManager.OnSetActionSpell", function()
    if Engine.enabled then
      Engine:QueueRuntimeUpdate("assisted")
    end
  end, self)
end

function Engine:Disable()
  if not self.enabled then
    return
  end

  self.enabled = false

  self.eventFrame:UnregisterAllEvents()

  EventRegistry:UnregisterCallback("AssistedCombatManager.OnSetActionSpell", self)

  for button in pairs(self.buttons) do
    self:UnregisterButtonRangeCheck(button)
    self:UnregisterButtonTopology(button)
    self:SyncActionUIButton(button, nil)
    button.__puiRuntimeRefreshQueued = nil
    button.__puiRuntimeIconQueued = nil
    button.__puiRuntimeCooldownQueued = nil
    button:StopFlash(true)
    SetButtonProcGlow(button, false)
  end

  self.flashDriver:Hide()

  Core:CancelFrameUpdate(self)

  wipe(self.flashingButtons)
  self.flashingButtonCount = 0
  self.flashTime = 0
  wipe(self.activeButtons)
  wipe(self.actionSlotButtons)
  wipe(self.rangeActionCounts)
  wipe(self.spellEventButtons)
  wipe(self.flyoutButtons)
  wipe(self.summonPetButtons)
  wipe(self.pendingButtonRefreshes)
  wipe(self.flushingButtonRefreshes)
  wipe(self.pendingIconButtons)
  wipe(self.flushingIconButtons)
  wipe(self.pendingCooldownButtons)
  self.pendingFullRefresh = nil
  self.pendingCooldownRefresh = nil
  self.pendingChargeCountRefresh = nil
  self.pendingLossOfControlRefresh = nil
  self.pendingIconRefresh = nil
  self.pendingEquippedRefresh = nil
  self.pendingUsableRefresh = nil
  self.pendingStateRefresh = nil
  self.pendingPetStateRefresh = nil
  self.pendingAssistedCombatRefresh = nil
  self.pendingCombatFlash = nil
  self.pendingAutoRepeatFlash = nil
end

Engine.CreateButton = P:Def("Engine:CreateButton", Engine.CreateButton)
Engine.ConfigureButton = P:Def("Engine:ConfigureButton", Engine.ConfigureButton)
Engine.SyncActionUIButton = P:Def("Engine:SyncActionUIButton", Engine.SyncActionUIButton)
Engine.RefreshButton = P:Def("Engine:RefreshButton", Engine.RefreshButton)
Engine.RefreshButtonContent = P:Def("Engine:RefreshButtonContent", Engine.RefreshButtonContent)
Engine.UnregisterButtonContent = P:Def("Engine:UnregisterButtonContent", Engine.UnregisterButtonContent)
Engine.RefreshTooltipPolicy = P:Def("Engine:RefreshTooltipPolicy", Engine.RefreshTooltipPolicy)
Engine.ApplyButtonSecureState = P:Def("Engine:ApplyButtonSecureState", Engine.ApplyButtonSecureState)
Engine.SetButtonAction = P:Def("Engine:SetButtonAction", Engine.SetButtonAction)
Engine.DeactivateButton = P:Def("Engine:DeactivateButton", Engine.DeactivateButton)
Engine.RegisterButtonTopology = P:Def("Engine:RegisterButtonTopology", Engine.RegisterButtonTopology)
Engine.UnregisterButtonTopology = P:Def("Engine:UnregisterButtonTopology", Engine.UnregisterButtonTopology)
Engine.RefreshUsable = P:Def("Engine:RefreshUsable", Engine.RefreshUsable)
Engine.RefreshAllButtons = P:Def("Engine:RefreshAllButtons", Engine.RefreshAllButtons)
Engine.QueueButtonRefresh = P:Def("Engine:QueueButtonRefresh", Engine.QueueButtonRefresh)
Engine.QueueButtonIcon = P:Def("Engine:QueueButtonIcon", Engine.QueueButtonIcon)
Engine.QueueSpellCooldown = P:Def("Engine:QueueSpellCooldown", Engine.QueueSpellCooldown)
Engine.QueueAllButtonRefresh = P:Def("Engine:QueueAllButtonRefresh", Engine.QueueAllButtonRefresh)
Engine.QueueActionSlotRefresh = P:Def("Engine:QueueActionSlotRefresh", Engine.QueueActionSlotRefresh)
Engine.QueueSpellRefresh = P:Def("Engine:QueueSpellRefresh", Engine.QueueSpellRefresh)
Engine.QueueSummonPetIcons = P:Def("Engine:QueueSummonPetIcons", Engine.QueueSummonPetIcons)
Engine.QueueRuntimeUpdate = P:Def("Engine:QueueRuntimeUpdate", Engine.QueueRuntimeUpdate)
FlushQueuedIconRefreshes = P:Def("Engine:FlushQueuedIconRefreshes", FlushQueuedIconRefreshes)
FlushQueuedCooldowns = P:Def("Engine:FlushQueuedCooldowns", FlushQueuedCooldowns)
FlushIconRefresh = P:Def("Engine:FlushIconRefresh", FlushIconRefresh)
FlushFullRefresh = P:Def("Engine:FlushFullRefresh", FlushFullRefresh)
FlushQueuedButtonRefreshes = P:Def("Engine:FlushQueuedButtonRefreshes", FlushQueuedButtonRefreshes)
FlushCooldownAndCountRefresh = P:Def("Engine:FlushCooldownAndCountRefresh", FlushCooldownAndCountRefresh)
FlushBroadRefresh = P:Def("Engine:FlushBroadRefresh", FlushBroadRefresh)
Engine.FlushRuntimeUpdate = P:Def("Engine:FlushRuntimeUpdate", Engine.FlushRuntimeUpdate)
Engine.UpdateProcGlow = P:Def("Engine:UpdateProcGlow", Engine.UpdateProcGlow)
Engine.RefreshProcGlowCooldowns = P:Def("Engine:RefreshProcGlowCooldowns", Engine.RefreshProcGlowCooldowns)
Engine.DispatchSpellCastVisual = P:Def("Engine:DispatchSpellCastVisual", Engine.DispatchSpellCastVisual)
Engine.Enable = P:Def("Engine:Enable", Engine.Enable)
Engine.Disable = P:Def("Engine:Disable", Engine.Disable)

UpdateButtonState = P:Def("ActionButton:UpdateState", UpdateButtonState)
UpdateButtonStateAndFlash = P:Def("ActionButton:UpdateStateAndFlash", UpdateButtonStateAndFlash)
UpdateButtonUsable = P:Def("ActionButton:UpdateUsable", UpdateButtonUsable)
UpdateButtonSpellAlert = P:Def("ActionButton:UpdateSpellAlert", UpdateButtonSpellAlert)
UpdateButtonFlash = P:Def("ActionButton:UpdateFlash", UpdateButtonFlash)
UpdateButtonProfessionQuality = P:Def("ActionButton:UpdateProfessionQuality", UpdateButtonProfessionQuality)
UpdateButtonAssistedCombat = P:Def("ActionButton:UpdateAssistedCombat", UpdateButtonAssistedCombat)
UpdateButtonCooldown = P:Def("ActionButton:UpdateCooldown", UpdateButtonCooldown)
UpdateButtonEquipped = P:Def("ActionButton:UpdateEquipped", UpdateButtonEquipped)
OnEnter = P:Def("ActionButton:OnEnter", OnEnter)
OnLeave = P:Def("ActionButton:OnLeave", OnLeave)
OnShow = P:Def("ActionButton:OnShow", OnShow)
OnHide = P:Def("ActionButton:OnHide", OnHide)
OnEvent = P:Def("ActionButton:OnEvent", OnEvent)
PostClick = P:Def("ActionButton:PostClick", PostClick)

Engine.RegisterButtonRangeCheck = P:Def("Engine:RegisterButtonRangeCheck", Engine.RegisterButtonRangeCheck)
Engine.UnregisterButtonRangeCheck = P:Def("Engine:UnregisterButtonRangeCheck", Engine.UnregisterButtonRangeCheck)
Engine.ClearButton = P:Def("Engine:ClearButton", Engine.ClearButton)
Engine.UpdateCount = P:Def("Engine:UpdateCount", Engine.UpdateCount)
Engine.OnEvent = P:Def("Engine:OnEvent", Engine.OnEvent)
