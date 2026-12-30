local ns = select(2, ...)
local Addon = ns.Addon
local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local type = _G.type
local tonumber = _G.tonumber
local pairs = _G.pairs
local ipairs = _G.ipairs
local next = _G.next
local math_min = _G.math.min
local math_max = _G.math.max
local FrameUtil = ns.FrameUtil
local EditMode = ns.EditMode
local MoversByKey = EditMode.MoversByKey
local MoversList = EditMode.MoversList
local EnableDrag = EditMode.EnableDrag
local SelectedEntries = EditMode.SelectedEntries
local MoverRound = EditMode.MoverRound
local GetMoverChromeStrata = EditMode.GetMoverChromeStrata
local SetEditModeVisualColors = EditMode.SetEditModeVisualColors
local QueueMoverLayeringRefresh = EditMode.QueueMoverLayeringRefresh
local ClearFrameSnapFeedback = EditMode.ClearFrameSnapFeedback
local SchedulePendingSmartSnapRelayouts = EditMode.SchedulePendingSmartSnapRelayouts
local ClearSmartSnapCandidate = EditMode.ClearSmartSnapCandidate
local SmartSnapQuickSettingsExpanded = EditMode.SmartSnapQuickSettingsExpanded
local RefreshMoverPresentation = EditMode.RefreshMoverPresentation
local EnsureSelectionSurface = EditMode.EnsureSelectionSurface

local ShowOverlay

local overlayFrame
local overlayFade
local overlayFadeAlpha

local function EnsureDimmer()
  if overlayFrame then
    return overlayFrame
  end

  local frame = CreateFrame("Frame", "PUI_EditModeDimmer", UIParent)
  overlayFrame = frame
  FrameUtil._dimmer = frame
  frame:SetFrameStrata("BACKGROUND")
  frame:SetFrameLevel(0)
  frame:SetAllPoints(UIParent)
  frame:EnableMouse(false)
  frame:SetAlpha(0)
  frame:Hide()

  local texture = frame:CreateTexture(nil, "BACKGROUND")
  texture:SetAllPoints()
  texture:SetColorTexture(0, 0, 0, 1)

  overlayFade = frame:CreateAnimationGroup()
  overlayFadeAlpha = overlayFade:CreateAnimation("Alpha")
  overlayFadeAlpha:SetDuration(0.35)
  overlayFadeAlpha:SetSmoothing("IN_OUT")
  overlayFade:SetScript("OnFinished", function()
    frame:SetAlpha(frame._puiTargetAlpha)
    if frame._puiTargetAlpha == 0 then
      frame:Hide()
    end
  end)
  return frame
end

function FrameUtil._RefreshDimmerAlpha()
  if overlayFrame and overlayFrame:IsShown() then
    if overlayFade:IsPlaying() then
      overlayFade:Stop()
    end
    local alpha = FrameUtil._disableDimming and 0 or (FrameUtil._dimAlpha or 0.7)
    overlayFrame._puiTargetAlpha = alpha
    overlayFrame:SetAlpha(alpha)
    if alpha == 0 then
      overlayFrame:Hide()
    end
  end
end

local function PlayDimmerFade(show)
  local frame = EnsureDimmer()
  local startingAlpha = frame:IsShown() and frame:GetAlpha() or 0
  if overlayFade:IsPlaying() then
    overlayFade:Stop()
  end

  local targetAlpha = show and (FrameUtil._dimAlpha or 0.7) or 0
  frame._puiTargetAlpha = targetAlpha
  if startingAlpha == targetAlpha then
    frame:SetAlpha(targetAlpha)
    frame:SetShown(targetAlpha > 0)
    return
  end

  frame:SetAlpha(startingAlpha)
  frame:Show()
  overlayFadeAlpha:SetFromAlpha(startingAlpha)
  overlayFadeAlpha:SetToAlpha(targetAlpha)
  overlayFade:Play()
end

local function SetMoverEditSessionHidden(entry, hidden)
  if not entry then
    return false
  end

  hidden = hidden == true
  if hidden == (entry._editSessionHidden == true) then
    return false
  end

  entry._editSessionHidden = hidden and true or nil

  local frame = entry.frame
  if frame and frame.__puiEditMoverHelper then
    if hidden then
      entry._editSessionHelperAlpha = frame:GetAlpha()
      frame:SetAlpha(0)
    elseif entry._editSessionHelperAlpha ~= nil then
      frame:SetAlpha(entry._editSessionHelperAlpha)
      entry._editSessionHelperAlpha = nil
    end
  end

  return true
end

local function RefreshMoverEditSessionVisibility(entry)
  if not entry then
    return false
  end

  local visible = ns.Flags.IsEditing
    and not entry._suppressed
    and not entry._editSessionHidden
    and not entry._presetHidden

  if entry.frame.__puiHeaderMoverHelper then
    visible = visible and entry.frame.__puiEditMoverAvailable == true
  end

  if entry._ghostManaged then
    visible = visible and entry._ghostVisible and true or false
  end

  ShowOverlay(entry, visible)
  EnableDrag(entry, visible)

  if entry.frame and entry.frame.__puiEditMoverHelper then
    FrameUtil.SetMoverFrameVisible(entry.frame, visible, true)
  end

  if not visible and entry.nudgeGroup then
    entry.nudgeGroup:Hide()
  end

  local previewVisible = ns.Flags.IsEditing == true and FrameUtil.IsMoverPreviewVisible(entry.key)
  if entry._previewVisible ~= previewVisible then
    local wasInitialized = entry._previewVisible ~= nil
    entry._previewVisible = previewVisible
    local callback = entry.opts.onPreviewVisibilityChanged
    if type(callback) == "function" and (wasInitialized or ns.Flags.IsEditing) then
      callback(previewVisible, entry.frame, entry.key)
    end
    if ns.TestMode:IsActive() then
      ns.TestMode:QueuePreviewRefresh()
    end
  end

  return visible
end

function FrameUtil.ApplyMoverVisibilityPreset()
  for _, entry in ipairs(MoversList) do
    entry._presetHidden = not FrameUtil.IsMoverVisibleInPreset(entry)
    local visible = RefreshMoverEditSessionVisibility(entry)
    if not visible then
      ClearSmartSnapCandidate(entry)
      if FrameUtil._IsMoverSelected(entry) then
        FrameUtil._RemoveMoverSelection(entry)
      end
    end
  end

  if ns.Flags.IsEditing then
    ns.EditModeQuickSettings:Hide()
    FrameUtil._RefreshSelectionVisuals()
    ns.TestMode:QueuePreviewRefresh()
    ns.TestMode:QueueToolbarRefresh()
  end
end

function FrameUtil.HideMoverForEditSession(key)
  local entry = MoversByKey[key]
  if not entry or not ns.Flags.IsEditing then
    return
  end

  if not SetMoverEditSessionHidden(entry, true) then
    return
  end

  ClearSmartSnapCandidate(entry)
  RefreshMoverEditSessionVisibility(entry)

  if FrameUtil._IsMoverSelected(entry) then
    FrameUtil._RemoveMoverSelection(entry)
  end

  ns.TestMode:RefreshEditControlButtons()
  ns.EditModeQuickSettings:Hide()
end

function FrameUtil.HideSelectedMoversForEditSession()
  if not ns.Flags.IsEditing then
    return
  end

  local keys = {}
  for entry in pairs(SelectedEntries) do
    keys[#keys + 1] = entry.key
  end

  for _, key in ipairs(keys) do
    FrameUtil.HideMoverForEditSession(key)
  end
end

function FrameUtil.HideUnselectedMoversForEditSession()
  if not ns.Flags.IsEditing or not next(SelectedEntries) then
    return
  end

  for _, entry in ipairs(MoversList) do
    local hidden = SelectedEntries[entry] ~= true

    if SetMoverEditSessionHidden(entry, hidden) and hidden then
      ClearSmartSnapCandidate(entry)
    end

    RefreshMoverEditSessionVisibility(entry)
  end

  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil.ShowAllMoversForEditSession()
  if not ns.Flags.IsEditing then
    return
  end

  for _, entry in ipairs(MoversList) do
    SetMoverEditSessionHidden(entry, false)
    RefreshMoverEditSessionVisibility(entry)
  end

  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil.SetMoverSuppressed(key, suppressed)
  local entry = MoversByKey[key]
  if not entry then
    return
  end

  entry._suppressed = suppressed == true or nil
  local visible = RefreshMoverEditSessionVisibility(entry)

  if not visible and FrameUtil._IsMoverSelected(entry) then
    FrameUtil._RemoveMoverSelection(entry)
  end
end

local function ShowEditDialog(show)
  if not show then
    if FrameUtil._coordinatePanel then
      FrameUtil._coordinatePanel:Hide()
    end
    return
  end
  local popup = FrameUtil.EnsureEditCoordinates()
  local db = FrameUtil._GetEditModeDB()
  if FrameUtil._coordinateProfile ~= db then
    FrameUtil._coordinateProfile = db
    local saved = db.coordinates or {}
    popup:ClearAllPoints()
    popup:SetPoint("CENTER", UIParent, "CENTER", saved.x or 0, saved.y or 160)
  end
  FrameUtil._UpdateNudgeUI(EditMode.SelectedEntry)
end

function FrameUtil.SetEditDimmingDisabled(disabled)
  FrameUtil._disableDimming = disabled == true
  FrameUtil._GetEditModeDB().disableDimming = FrameUtil._disableDimming
  if ns.Flags.IsEditing then
    if FrameUtil._disableDimming then
      PlayDimmerFade(false)
    else
      PlayDimmerFade(true)
    end
  end
end

function FrameUtil.SetEditDimAlpha(value)
  local alpha = tonumber(value) or 0.7
  FrameUtil._dimAlpha = math_min(1, math_max(0, alpha))
  FrameUtil._GetEditModeDB().dimAlpha = FrameUtil._dimAlpha
  FrameUtil._RefreshDimmerAlpha()
end

function FrameUtil.SetCompactMovers(enabled)
  FrameUtil._compactMovers = enabled == true
  FrameUtil._GetEditModeDB().compactMovers = FrameUtil._compactMovers
  FrameUtil._RefreshSelectionVisuals()
end

function FrameUtil.SetEditFrameSnap(enabled)
  FrameUtil._snapToFrame = enabled == true
  FrameUtil._GetEditModeDB().snapToFrame = FrameUtil._snapToFrame
  if not FrameUtil._snapToFrame then ClearFrameSnapFeedback() end
end

function FrameUtil.SetEditGridSnap(enabled)
  FrameUtil._snapToGrid = enabled == true
  FrameUtil._GetEditModeDB().snapToGrid = FrameUtil._snapToGrid
end

function FrameUtil.GetEditSessionHiddenMoverCount()
  local count = 0
  for _, entry in ipairs(MoversList) do
    if entry._editSessionHidden then
      count = count + 1
    end
  end
  return count
end

local function GetOverlayInsets(entry)
  local insets = entry and entry.opts and entry.opts.overlayInsets

  if type(insets) == "function" then
    local left, right, top, bottom = insets(entry.frame, entry)
    return
      MoverRound(left),
      MoverRound(right),
      MoverRound(top),
      MoverRound(bottom)
  end

  if type(insets) == "table" then
    return
      MoverRound(insets.left),
      MoverRound(insets.right),
      MoverRound(insets.top),
      MoverRound(insets.bottom)
  end

  return 0, 0, 0, 0
end

local function SyncOverlay(entry, overlay)
  local frame = entry and entry.frame
  local left, right, top, bottom = GetOverlayInsets(entry)

  overlay:ClearAllPoints()
  overlay:SetPoint("TOPLEFT", frame, "TOPLEFT", -left, top)
  overlay:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", right, -bottom)
end

local function EnsureOverlay(entry)
  if entry.overlay then
    -- Keep label + font in sync if the entry changed
    entry.overlay._labelFS:SetText(entry.label)
    FrameUtil.ApplyGlobalEditFont(entry.overlay._labelFS)
    SyncOverlay(entry, entry.overlay)
    if entry.chrome then
      SyncOverlay(entry, entry.chrome)
    end
    return entry.overlay
  end

  local o = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  o:SetFrameStrata(GetMoverChromeStrata())
  o:SetFrameLevel(1000)

  -- Edit Mode routes all mover input through this overlay.
  o:EnableMouse(false)
  o:SetClampedToScreen(true)

  local visual = o
  if entry.opts and entry.opts.overlayBelowFrame == true then
    visual = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    visual:SetFrameStrata("HIGH")
    visual:SetFrameLevel(190)
    visual:EnableMouse(false)
    entry.chrome = visual
  end

  visual:SetBackdrop({
    bgFile   = "Interface/ChatFrame/ChatFrameBackground",
    edgeFile = "Interface/ChatFrame/ChatFrameBackground",
    edgeSize = 2,
  })
  SetEditModeVisualColors(visual, 0.16, 0.82)

  -- Centered label: starts from GameFontHighlightLarge, then we apply
  -- outline + shadow and finally the global /pui font on top.
  local labelFS = visual:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  labelFS:SetPoint("CENTER", visual, "CENTER", 0, 0)
  labelFS:SetJustifyH("CENTER")
  labelFS:SetJustifyV("MIDDLE")
  labelFS:SetText(entry.label)

  local font, size = labelFS:GetFont()
  ns.Theme.SetRuntimeFont(labelFS, font, size, "OUTLINE")
  local textColor = ns.Theme.GetColors().text
  labelFS:SetTextColor(textColor[1], textColor[2], textColor[3], textColor[4])
  labelFS:SetShadowColor(0, 0, 0, 1)
  labelFS:SetShadowOffset(1, -1)

  FrameUtil.ApplyGlobalEditFont(labelFS)

  o._labelFS = labelFS

  local function Sync()
    SyncOverlay(entry, o)
    if entry.chrome then
      SyncOverlay(entry, entry.chrome)
    end
  end

  Sync()
  o:SetScript("OnShow",  Sync)
  o:SetScript("OnEvent", Sync)
  o:RegisterEvent("UI_SCALE_CHANGED")
  o:SetScript("OnSizeChanged", QueueMoverLayeringRefresh)

  entry.overlay = o
  o:SetScript("OnEnter", function()
    entry._editHovered = true
    RefreshMoverPresentation(entry)
  end)
  o:SetScript("OnLeave", function()
    entry._editHovered = nil
    RefreshMoverPresentation(entry)
  end)
  o:SetScript("OnHide", function()
    entry._editHovered = nil
    RefreshMoverPresentation(entry)
  end)
  RefreshMoverPresentation(entry)
  return o
end

ShowOverlay = function(entry, show)
  local o = EnsureOverlay(entry)

  if show then
    SyncOverlay(entry, o)
    if entry.chrome then
      SyncOverlay(entry, entry.chrome)
    end
  end

  o:SetShown(show and true or false)
  QueueMoverLayeringRefresh()
  if entry.chrome then
    entry.chrome:SetShown(show and true or false)
  end
end

function FrameUtil.SetKeyboardMovementEnabled(enable, noPersist)
  enable = not not enable

  if type(noPersist) == "table" then
    noPersist = not not noPersist.noPersist
  else
    noPersist = not not noPersist
  end

  FrameUtil._keyboardMoveEnabled = enable

  if not noPersist then
    FrameUtil._GetEditModeDB().keyboardMoveEnabled = enable
  end

  ns.KeyboardNavigation.RefreshWindows()
  ns.TestMode:QueueToolbarRefresh()
end

function FrameUtil.RegisterEditModeParticipant(key, participant, order)
  if type(key) ~= "string"
    or key == ""
    or type(participant) ~= "table"
    or type(participant.OnEditModeChanged) ~= "function"
  then
    return false
  end

  ns.Registry.EditModeParticipants[key] = {
    key = key,
    order = tonumber(order) or 50,
    participant = participant,
  }

  if ns.Flags.IsEditing then
    participant:OnEditModeChanged(true)
  end

  return true
end

function FrameUtil.UnregisterEditModeParticipant(key)
  local registration = key and ns.Registry.EditModeParticipants[key] or nil
  if not registration then
    return false
  end

  if ns.Flags.IsEditing then
    registration.participant:OnEditModeChanged(false)
  end

  ns.Registry.EditModeParticipants[key] = nil
  return true
end

local function GetSortedEditModeParticipants()
  local participants = {}

  for _, registration in pairs(ns.Registry.EditModeParticipants) do
    participants[#participants + 1] = registration
  end

  _G.table.sort(participants, function(first, second)
    if first.order == second.order then
      return first.key < second.key
    end
    return first.order < second.order
  end)

  return participants
end

function FrameUtil.OnEditModeChanged(enable)
  FrameUtil.ClearEditHistory()
  enable = not not enable

  if not enable then
    if FrameUtil._selectionSurface then
      FrameUtil._selectionSurface:Hide()
    end
    ns.TestMode:SetActive(false, "edit-mode")
  end

  if enable then
    FrameUtil.SelectGroupMoverVisibilitySet()
  end

  local participants = GetSortedEditModeParticipants()
  for index = 1, #participants do
    participants[index].participant:OnEditModeChanged(enable)
  end

  FrameUtil._InitEditModeConfig()
  FrameUtil:RefreshAllGhostMovers()
  FrameUtil.RefreshMoverLayering()

  for _, entry in ipairs(MoversList) do
    if not enable then
      SetMoverEditSessionHidden(entry, false)
    end

    entry._presetHidden = not FrameUtil.IsMoverVisibleInPreset(entry)
    RefreshMoverEditSessionVisibility(entry)
  end

  if not enable then
    _G.wipe(SmartSnapQuickSettingsExpanded)
    ns.EditModeQuickSettings:Hide()
    FrameUtil._ClearSelection()
    ClearSmartSnapCandidate(nil)
    ClearFrameSnapFeedback()
    FrameUtil.ShowGrid(false)
  end

  if enable then
    PlayDimmerFade(not FrameUtil._disableDimming)

    ShowEditDialog(true)
    EnsureSelectionSurface():SetShown(true)
    ns.KeyboardNavigation.RefreshWindows()
  else
    PlayDimmerFade(false)

    ShowEditDialog(false)
    if FrameUtil._coordinatePanel then
      FrameUtil._coordinatePanel:Hide()
    end

    if FrameUtil._keyboardMoveTempSession then
      FrameUtil._keyboardMoveTempSession = nil
      FrameUtil.SetKeyboardMovementEnabled(FrameUtil._GetEditModeDB().keyboardMoveEnabled == true, true)
    else
      ns.KeyboardNavigation.RefreshWindows()
    end
  end

  if enable then
    ns.TestMode:SetActive(true, "edit-mode")
    FrameUtil._coordinatePanel:SetParent(ns.TestMode.toolbar)
    FrameUtil._RefreshSelectionVisuals()
  end
end

function Addon:IsEditMode()
  return ns.Flags.IsEditing
end

function Addon:SetEditMode(enable, keyboardOverride)
  enable = not not enable

  if enable == ns.Flags.IsEditing then
    if enable and keyboardOverride == true and not InCombatLockdown() then
      FrameUtil._keyboardMoveTempSession = true
      FrameUtil.SetKeyboardMovementEnabled(true, true)
    end
    return
  end

  if enable and InCombatLockdown() then
    self:Print("|cffff4444[PUI]|r Cannot enable Edit Mode while in combat.")
    return
  end

  if enable and self:IsBlizzardEditModeActive() then
    self:Print("|cffff4444[PUI]|r Cannot enable Edit Mode while Blizzard Edit Mode is active.")
    return
  end

  if enable then
    FrameUtil._InitEditModeConfig()
    if keyboardOverride ~= true and self:GetGlobalOptionsDB().editModeInputExplained ~= true then
      self:ShowEditModeInputChoice()
      return
    end
    if self._EditModeInputChoice then self._EditModeInputChoice:Hide() end
    FrameUtil._keyboardMoveTempSession = keyboardOverride == true or nil
    FrameUtil.SetKeyboardMovementEnabled(keyboardOverride == true or FrameUtil._GetEditModeDB().keyboardMoveEnabled == true, true)
  end

  ns.Flags.IsEditing = enable

  if enable then
    self:Print("Edit Mode |cff00ff00ON|r")
  else
    self:Print("Edit Mode |cffff0000OFF|r")
  end

  FrameUtil.OnEditModeChanged(enable)
end

do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_REGEN_DISABLED")
  f:RegisterEvent("PLAYER_REGEN_ENABLED")
  f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
      if ns.Flags.IsEditing then
        Addon:SetEditMode(false)
      end
      return
    end

    ns.KeyboardNavigation.RefreshWindows()
    SchedulePendingSmartSnapRelayouts()
  end)
end

SLASH_PUIEDITMODEKEYBOARD1 = "/pek"
SlashCmdList["PUIEDITMODEKEYBOARD"] = function()
  Addon:SetEditMode(true, true)
end

local P = ns.Pleebug:DropIn({}, { name = "EditMode" })
SyncOverlay = P:Def("SyncOverlay", SyncOverlay)
EnsureOverlay = P:Def("EnsureOverlay", EnsureOverlay)
FrameUtil.ApplyMoverVisibilityPreset = P:Def("FrameUtil.ApplyMoverVisibilityPreset", FrameUtil.ApplyMoverVisibilityPreset)
FrameUtil.OnEditModeChanged = P:Def("FrameUtil.OnEditModeChanged", FrameUtil.OnEditModeChanged)

EditMode.SetMoverEditSessionHidden = SetMoverEditSessionHidden
EditMode.RefreshMoverEditSessionVisibility = RefreshMoverEditSessionVisibility
EditMode.SyncOverlay = SyncOverlay
EditMode.EnsureOverlay = EnsureOverlay
