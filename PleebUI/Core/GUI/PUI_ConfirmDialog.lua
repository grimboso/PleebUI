local _, ns = ...
local PUI_OptionsProfiler = ns.Pleebug:DropIn({})
local Addon = ns.Addon

local function _PUI_RefreshConfirmDialogSkin(f)
  ns.Theme.WidgetSkins.Frame(f)
  local acceptButton = f._reloadButton and f._reloadButton:IsShown() and f._reloadButton or f._btnYes
  ns.Theme.WidgetSkins.UIButton(acceptButton)
  ns.Theme.WidgetSkins.UIButton(f._btnNo)

  local colors = ns.Theme.GetColors()
  local tr, tg, tb, ta = ns.Util.UnpackColor(colors.text)

  ns.Theme.ApplyFont(f._title, "title", 18)
  f._title:SetTextColor(tr, tg, tb, ta)

  ns.Theme.ApplyFont(f._msg, "body", 12)
  f._msg:SetTextColor(tr, tg, tb, ta)
end
_PUI_RefreshConfirmDialogSkin = PUI_OptionsProfiler:Def("_PUI_RefreshConfirmDialogSkin", _PUI_RefreshConfirmDialogSkin)

local function _PUI_StopConfirmCountdown(dialog)
  if dialog._countdown then
    dialog._countdown:Cancel()
    dialog._countdown = nil
  end
  dialog._timeLeft = nil
end
_PUI_StopConfirmCountdown = PUI_OptionsProfiler:Def("_PUI_StopConfirmCountdown", _PUI_StopConfirmCountdown)

local function _PUI_IsConfirmCheckboxTicked(dialog)
  if dialog._checkboxText then
    return dialog._checkbox:GetValue() == true
  end
end

local function _PUI_DeclineConfirmation(dialog)
  _PUI_StopConfirmCountdown(dialog)
  dialog:Hide()
  local decline = dialog._onNo
  dialog._onYes, dialog._onNo = nil, nil
  if decline then decline(_PUI_IsConfirmCheckboxTicked(dialog)) end
end
_PUI_DeclineConfirmation = PUI_OptionsProfiler:Def("_PUI_DeclineConfirmation", _PUI_DeclineConfirmation)

local function _PUI_ApplyConfirmation(dialog)
  _PUI_StopConfirmCountdown(dialog)
  local accept = dialog._onYes
  dialog._onYes, dialog._onNo = nil, nil
  if accept then accept(_PUI_IsConfirmCheckboxTicked(dialog)) end
end

local function _PUI_CreateConfirmReloadButton(dialog)
  local button = CreateFrame("Button", "PleebUIConfirmReloadButton", dialog, "UIPanelButtonTemplate,InsecureActionButtonTemplate")
  button:SetAllPoints(dialog._btnYes)
  button:EnableMouse(true)
  button:RegisterForClicks("AnyUp")
  button:SetAttribute("useOnKeyDown", false)
  button:SetAttribute("type", "macro")
  button:SetAttribute("macrotext", "/reload")

  -- Apply settings before Blizzard processes the hardware click's reload action.
  button:SetScript("PreClick", function()
    _PUI_ApplyConfirmation(dialog)
  end)
  button:SetScript("PostClick", function()
    dialog:Hide()
  end)

  -- Clicking this button from Lua taints the macro, so Enter and Space need real bindings while it has focus.
  button._keyboardActions = {
    usesClickBinding = true,
    focus = function()
      SetOverrideBindingClick(button, true, "ENTER", button:GetName())
      SetOverrideBindingClick(button, true, "SPACE", button:GetName())
    end,
    blur = function()
      ClearOverrideBindings(button)
    end,
  }
  return button
end

local function _PUI_ConfigureConfirmCheckbox(dialog, text)
  dialog._checkboxText = text
  local checkbox = dialog._checkbox
  if not text then
    if checkbox then checkbox.frame:Hide() end
    return
  end

  if not checkbox then
    checkbox = LibStub("AceGUI-3.0"):Create("PUI_Checkbox")
    ns.AceHooks.TakeOwnership(checkbox)
    checkbox.frame:SetParent(dialog)
    checkbox.frame:SetPoint("BOTTOMLEFT", dialog, "BOTTOMLEFT", 16, 48)
    checkbox:SetWidth(388)
    dialog._checkbox = checkbox
  end
  checkbox:SetLabel(text)
  checkbox:SetValue(false)
  checkbox.frame:Show()
end
_PUI_ConfigureConfirmCheckbox = PUI_OptionsProfiler:Def("_PUI_ConfigureConfirmCheckbox", _PUI_ConfigureConfirmCheckbox)

local function _PUI_SetConfirmMessage(f, inCombat)
  local text = f._text
  if f._timeLeft then
    text = text .. "\n\n" .. f._timeoutText:format(f._timeLeft)
  end
  if inCombat and f._reloadUI and f._onYes then
    text = text .. "\n\nThese changes can't be applied during combat. The button unlocks when combat ends."
  end
  f._msg:SetText(text)
end
_PUI_SetConfirmMessage = PUI_OptionsProfiler:Def("_PUI_SetConfirmMessage", _PUI_SetConfirmMessage)

local function _PUI_RefreshConfirmDialog(f, inCombat)
  local showReloadButton = f._reloadUI and not inCombat
  if showReloadButton and not f._reloadButton then
    f._reloadButton = _PUI_CreateConfirmReloadButton(f)
  end
  if f._reloadButton then
    f._reloadButton:SetShown(showReloadButton)
  end
  f._btnYes:SetShown(not showReloadButton)
  -- Pending changes may touch protected frames, so only a plain reload stays available in combat.
  local reloadLocked = f._reloadUI and f._onYes ~= nil
  f._btnYes:SetEnabled(not reloadLocked)

  local acceptButton = showReloadButton and f._reloadButton or f._btnYes
  acceptButton:SetText(f._yesText)

  _PUI_SetConfirmMessage(f, inCombat)

  _PUI_RefreshConfirmDialogSkin(f)
  if showReloadButton then
    ns.KeyboardNavigation.RegisterFrame(acceptButton, "button", "button", nil, nil, nil, acceptButton._keyboardActions)
  end
  local checkboxHeight = f._checkboxText and 36 or 0
  f:SetHeight(math.max(190, math.ceil(f._msg:GetStringHeight()) + 110 + checkboxHeight))
end
_PUI_RefreshConfirmDialog = PUI_OptionsProfiler:Def("_PUI_RefreshConfirmDialog", _PUI_RefreshConfirmDialog)

local function _PUI_CreateConfirmDialog()

  local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  f:SetSize(420, 190)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(9999)
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)

  ns.Theme.WidgetSkins.Frame(f)

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
  title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -16)
  title:SetJustifyH("LEFT")
  f._title = title

  local msg = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  msg:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
  msg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -56)
  msg:SetJustifyH("LEFT")
  msg:SetJustifyV("TOP")
  msg:SetWordWrap(true)
  f._msg = msg

  local btnYes = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  btnYes:SetSize(140, 24)
  btnYes:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
  f._btnYes = btnYes
  ns.Theme.WidgetSkins.UIButton(btnYes)

  local btnNo = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  btnNo:SetSize(140, 24)
  btnNo:SetPoint("RIGHT", btnYes, "LEFT", -10, 0)
  f._btnNo = btnNo
  ns.Theme.WidgetSkins.UIButton(btnNo)

  -- Wire clicks once (no re-SetScript each open)
  btnYes:SetScript("OnClick", function()
    if f._reloadUI then
      -- The game can refuse a reload requested after other work in the same click.
      ReloadUI()
      return
    end
    f:Hide()
    _PUI_ApplyConfirmation(f)
  end)

  btnNo:SetScript("OnClick", PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > btnNo.SetScript OnClick", function()
    _PUI_DeclineConfirmation(f)
  end))

  f:SetScript("OnEvent", PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > f.SetScript OnEvent", function(self, event)
    _PUI_RefreshConfirmDialog(self, event == "PLAYER_REGEN_DISABLED")
  end))
  f:SetScript("OnHide", PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > f.SetScript OnHide", function(self)
    self:UnregisterAllEvents()
  end))

  f:Hide()
  ns.KeyboardNavigation.BindWindow(f, false, PUI_OptionsProfiler:DefCallback("_PUI_CreateConfirmDialog > ns.KeyboardNavigation.BindWindow", function() f._btnNo:Click("LeftButton") end))
  return f
end
_PUI_CreateConfirmDialog = PUI_OptionsProfiler:Def("_PUI_CreateConfirmDialog", _PUI_CreateConfirmDialog)

local function _PUI_GetConfirmDialog()
  if not Addon._PUIConfirmDialog then
    Addon._PUIConfirmDialog = _PUI_CreateConfirmDialog()
  end
  return Addon._PUIConfirmDialog
end
_PUI_GetConfirmDialog = PUI_OptionsProfiler:Def("_PUI_GetConfirmDialog", _PUI_GetConfirmDialog)

-- With checkboxText the dialog also shows a checkbox. onYes and onNo receive whether it is ticked.
function Addon:PUI_ConfirmAction(opts)
  opts = opts or {}

  local f = _PUI_GetConfirmDialog()

  -- Asking the same timed question again only restarts its countdown.
  if f._countdown and f._onNo ~= opts.onNo then
    _PUI_DeclineConfirmation(f)
  end
  _PUI_StopConfirmCountdown(f)

  f._onYes = opts.onYes
  f._onNo  = opts.onNo
  f._reloadUI = opts.reloadUI == true
  f._text = opts.text or ""
  f._yesText = opts.yesText or YES
  if opts.timeout then
    f._timeLeft = opts.timeout
    f._timeoutText = opts.timeoutText
    f._countdown = C_Timer.NewTicker(1, PUI_OptionsProfiler:DefCallback("Addon.PUI_ConfirmAction > C_Timer.NewTicker", function()
      f._timeLeft = f._timeLeft - 1
      if f._timeLeft <= 0 then
        _PUI_DeclineConfirmation(f)
      else
        _PUI_SetConfirmMessage(f, InCombatLockdown())
      end
    end))
  end

  _PUI_ConfigureConfirmCheckbox(f, opts.checkboxText)
  f._title:SetText(opts.title or "Confirm")
  f._btnNo:SetText(opts.noText or CANCEL)

  f:UnregisterAllEvents()
  if f._reloadUI then
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
  _PUI_RefreshConfirmDialog(f, InCombatLockdown())

  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:Show()
  f:Raise()
  ns.KeyboardNavigation.HandleKey("TAB", true)
end
Addon.PUI_ConfirmAction = PUI_OptionsProfiler:Def("Addon.PUI_ConfirmAction", Addon.PUI_ConfirmAction)

function Addon:PUI_ConfirmResetAndReload(opts)
  local title = opts.title or "Reset"
  local text  = opts.text or "Reset settings to defaults?\n\nThis will reload the UI."

  self:PUI_ConfirmAction({
    title   = title,
    text    = text,
    yesText = opts.yesText or "Reset + Reload",
    noText  = opts.noText or CANCEL,
    reloadUI = true,
    onYes   = opts.resetFn,
  })
end
Addon.PUI_ConfirmResetAndReload = PUI_OptionsProfiler:Def("Addon.PUI_ConfirmResetAndReload", Addon.PUI_ConfirmResetAndReload)
