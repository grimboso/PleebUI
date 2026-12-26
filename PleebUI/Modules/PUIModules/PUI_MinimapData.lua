-- File: PUI_MinimapData.lua
-- Purpose:
-- 1) PleebUI minimap icon (LDB + LibDBIcon)
-- 2) PUIBucket under minimap that captures and lays out addon minimap buttons

local ADDON_NAME, ns = ...
local Addon = ns.Addon
local Theme = ns.Theme

local MinimapData = {}
ns.MinimapData = MinimapData

local LibStub = _G.LibStub
local P = select(1, ns.Pleebug:DropIn(MinimapData, { name = "Modules.MinimapData" }))
local _G = _G
local issecretvalue = _G.issecretvalue
local UIParent = UIParent
local Minimap = _G.Minimap

-- Forward declare so SetBucketEnabled() can hide/show it live.
local PUIBucket

-- Forward declare (implemented later)
local ScanMinimapChildren
local ScanLibDBIcon
local RescanButtons
local SetRescanEventsEnabled
local SetLibDBIconCallbackEnabled
local InstallExpansionLandingButtonHook
local SetForeverQueueSlotEnabled
local RefreshForeverQueueSlot
local _BucketSetExpanded

-- Runtime state changes only through SetBucketEnabled().
local _bucketEnabled
local _launcherOnMinimap
local _launcherProfile
local _launcherAnchorQueued = false
local _rescanEventFrame
local _rescanQueued = false


local function _GetMinimapProfile()
  return ns.Registry.Minimap.db.profile
end


local RestoreCapturedButtons
local LayoutButtons


local function Minimap_OnMouseUp(_, button)
  if button == "RightButton" then
    _G.MinimapCluster.Tracking.Button:OpenMenu()
  elseif button == "MiddleButton" then
    _G.GameTimeFrame:Click()
  end
end

function MinimapData.InstallMinimapClicks()
  if MinimapData.__puiMinimapClicksInstalled then
    return
  end

  MinimapData.__puiMinimapClicksInstalled = true
  -- Keep protected pings in Blizzard's native handler.
  Minimap:HookScript("OnMouseUp", Minimap_OnMouseUp)
end


-- PleebUI minimap icon via LDB + LibDBIcon
function MinimapData.SetBucketEnabled(enabled)
  local v = enabled and true or false

  if _bucketEnabled == v then
    if v then LayoutButtons() end
    return
  end

  _bucketEnabled = v
  if not v then
    if ns.Client.IsForever then SetForeverQueueSlotEnabled(false) end
    MinimapData.SetButtonArrangement(false)
    _BucketSetExpanded(false)
    SetRescanEventsEnabled(false)
    SetLibDBIconCallbackEnabled(false)

    RestoreCapturedButtons()

    if PUIBucket then
      PUIBucket.__puiPanel:Hide()
      Theme.ApplyExpandCollapseButton(PUIBucket.__puiToggle, false)
      PUIBucket:Hide()
    end
    return
  end

  if not PUIBucket then
    MinimapData.InitializePUIBucket()
  end

  PUIBucket:Show()

  SetLibDBIconCallbackEnabled(true)
  if ns.Client.IsForever then SetForeverQueueSlotEnabled(true) end

  RescanButtons()

  LayoutButtons()

  SetRescanEventsEnabled(true)
end



function MinimapData.InitializeLauncher()
  if MinimapData.__puiLauncherInitialized then
    return
  end

  local LDB = LibStub("LibDataBroker-1.1")
  local LDBIcon = LibStub("LibDBIcon-1.0")

  local iconPath = [[Interface\AddOns\PleebUI\Media\logo.tga]]

  local dataObj = LDB:NewDataObject("PleebUI", {
    type = "launcher",
    text = "PleebUI",
    icon = iconPath,
    OnClick = function(_, btn)
      if btn == "LeftButton" then
        Addon:OpenOptions()
      elseif btn == "MiddleButton" then
        _G.GameTimeFrame:Click()
      end
    end,


    OnTooltipShow = function(tt)
      tt:AddLine("PleebUI", 1, 1, 1)
      tt:AddLine("Left-click: Open Settings", 0.7, 0.7, 0.7)
      tt:AddLine("Middle-click: Calendar", 0.7, 0.7, 0.7)
    end,
  })

  LDBIcon:Register("PleebUI", dataObj, _GetMinimapProfile())
  MinimapData.__puiLauncherInitialized = true

  MinimapData.IconButton = LDBIcon:GetMinimapButton("PleebUI")
end

-- PUIBucket under minimap that captures addon minimap buttons
local captured = setmetatable({}, { __mode = "k" }) -- weak keys (frames)
local buttons  = setmetatable({}, { __mode = "v" }) -- weak values (frames)
local BTN_SIZE = 26
local BTN_PAD = 6
local MARGIN = 6
local pinnedButtons = {}
local overflowButtons = {}
local buttonsByName = {}
local pinnedMembership = {}
local _arrangingButtons = false
local dragGhost
local draggedButton
local foreverQueueSlot

local HANDLE_SIZE = 20
local TOGGLE_COLUMNS = ns.Client.IsForever and 1 or 0
local COLLAPSE_SECONDS = 20

local _bucketExpanded = false
local _bucketAutoCollapseTimer = nil


local function _BucketCancelAutoCollapse()
  if _bucketAutoCollapseTimer then
    _bucketAutoCollapseTimer:Cancel()
  end
  _bucketAutoCollapseTimer = nil
end

local function _BucketScheduleAutoCollapse()
  _BucketCancelAutoCollapse()
  if not _bucketEnabled or not _bucketExpanded or _arrangingButtons then
    return
  end
  _bucketAutoCollapseTimer = C_Timer.NewTimer(COLLAPSE_SECONDS, function()
    if PUIBucket.__puiToggle:IsMouseOver() then
      _BucketScheduleAutoCollapse()
      return
    end
    if PUIBucket.__puiAddonPanel:IsMouseOver() then
      _BucketScheduleAutoCollapse()
      return
    end
    _BucketSetExpanded(false)
  end)
end

_BucketSetExpanded = function(expanded)
  _bucketExpanded = expanded and true or false

  if not PUIBucket then
    return
  end

  if not _bucketExpanded then
    MinimapData.SetButtonArrangement(false)
  end

  if _bucketExpanded then
    RescanButtons()
  end

  PUIBucket.__puiPanel:SetShown(_bucketExpanded)
  Theme.ApplyExpandCollapseButton(PUIBucket.__puiToggle, _bucketExpanded)
  if _bucketExpanded then
    _BucketScheduleAutoCollapse()
  else
    _BucketCancelAutoCollapse()
  end

  -- Relayout (sizes and positions depend on expanded/collapsed)
  LayoutButtons()
end


local ignoreList = {
  ["GameTimeFrame"] = true,
  ["MinimapBackdrop"] = true,
  ["MiniMapWorldMapButton"] = true,
  ["MinimapZoomIn"] = true,
  ["MinimapZoomOut"] = true,
  ["MiniMapTracking"] = true,
  ["MiniMapMailFrame"] = true,
  ["MiniMapBattlefieldFrame"] = true,
  ["MinimapZoneTextButton"] = true,
  ["TimeManagerClockButton"] = true,
  ["QueueStatusButton"] = true,
  ["AddonCompartmentFrame"] = true,
  ["PleebUI_MinimapPUIBucket"] = true,
}

local ignorePatterns = {
  "^GatherMatePin%d+$",
  "^HandyNotes.*Pin$",
}

local function ShouldIgnore(frame)
  local forbidden = frame:IsForbidden()
  if issecretvalue(forbidden) then
    return true
  end
  if forbidden then
    return true
  end

  local hasSecretAspect = frame:HasAnySecretAspect()
  if issecretvalue(hasSecretAspect) then
    return true
  end
  if hasSecretAspect then
    return true
  end

  local hasSecretValues = frame:HasSecretValues()
  if issecretvalue(hasSecretValues) then
    return true
  end
  if hasSecretValues then
    return true
  end

  local anchoringSecret = frame:IsAnchoringSecret()
  if issecretvalue(anchoringSecret) then
    return true
  end
  if anchoringSecret then
    return true
  end

  local protected = frame:IsProtected()
  if issecretvalue(protected) then
    return true
  end
  if protected then
    return true
  end

  if frame == Minimap.ZoomIn
    or frame == Minimap.ZoomOut
  then
    return true
  end

  if frame == MinimapData.IconButton and _launcherOnMinimap then
    return true
  end

  local name = frame:GetName()
  if not name then return false end
  if ignoreList[name] then return true end
  for i = 1, #ignorePatterns do
    if name:match(ignorePatterns[i]) then
      return true
    end
  end
  return false
end

local function LooksLikeButton(frame)
  if ShouldIgnore(frame) then return false end
  local name = frame:GetName()
  if ns.Client.IsForever and not name and not frame:IsObjectType("Button") then return false end

  -- Fast-path: many addons use obvious names even if scripts are on subregions.
  if name and (name:find("Minimap", 1, true) or name:find("MiniMap", 1, true)) then
    if name:find("Button", 1, true) or name:find("Icon", 1, true) then
      return true
    end
  end

  local w, h = frame:GetSize()
  if w < 16 or h < 16 then return false end
  if w > 60 or h > 60 then return false end
  if math.abs(w - h) > 10 then return false end

  local hasClick = false
  if (frame:HasScript("OnClick") and frame:GetScript("OnClick")) or
     (frame:HasScript("OnMouseUp") and frame:GetScript("OnMouseUp")) or
     (frame:HasScript("OnMouseDown") and frame:GetScript("OnMouseDown")) then
    hasClick = true
  end

  if not hasClick then
    local children = { frame:GetChildren() }
    for i = 1, #children do
      local c = children[i]
      if (c:HasScript("OnClick") and c:GetScript("OnClick")) or
         (c:HasScript("OnMouseUp") and c:GetScript("OnMouseUp")) or
         (c:HasScript("OnMouseDown") and c:GetScript("OnMouseDown")) then
        hasClick = true
        break
      end
    end
  end

  return hasClick
end

local function UnfreezeButton(btn)
  if not btn.__puiFrozen then
    return
  end

  local f = btn.__puiOrigFuncs
  btn.SetPoint = f.SetPoint
  btn.ClearAllPoints = f.ClearAllPoints
  btn.SetParent = f.SetParent
  btn.SetScale = f.SetScale
  btn.SetSize = f.SetSize
  btn.SetWidth = f.SetWidth
  btn.SetHeight = f.SetHeight

  btn.__puiFrozen = nil
  btn.__puiOrigFuncs = nil
end

local function RestoreCapturedButton(btn)
  if not captured[btn] then
    return
  end

  local orig = btn.__puiOrig
  local wasShown = btn:IsShown()

  if btn.__puiArrangeOverlay then
    btn.__puiArrangeOverlay:Hide()
  end

  UnfreezeButton(btn)

  btn:SetParent(orig.parent)
  btn:ClearAllPoints()
  for _, point in ipairs(orig.points) do
    btn:SetPoint(unpack(point))
  end
  btn:SetFrameStrata(orig.strata)
  btn:SetFrameLevel(orig.level)
  btn:SetScale(orig.scale)
  btn:SetAlpha(orig.alpha)
  btn:SetSize(orig.width, orig.height)
  btn:SetHitRectInsets(unpack(orig.hitRect))
  btn:SetScript("OnDragStart", orig.onDragStart)
  btn:SetScript("OnDragStop", orig.onDragStop)
  if btn.__puiExpansionLandingBorder then
    btn.__puiExpansionLandingBorder:SetShown(orig.expansionBorderShown)
  end

  if btn == MinimapData.IconButton then
    btn:SetShown(_GetMinimapProfile().hide ~= true)
  elseif btn == _G.ExpansionLandingPageMinimapButton then
    btn:SetShown(wasShown)
  else
    btn:SetShown(orig.shown)
  end

  btn.__puiOrig = nil
  captured[btn] = nil

  for i = #buttons, 1, -1 do
    if buttons[i] == btn then
      table.remove(buttons, i)
      break
    end
  end
end

RestoreCapturedButtons = function()
  for i = #buttons, 1, -1 do
    local btn = buttons[i]
    if btn then
      RestoreCapturedButton(btn)
    else
      table.remove(buttons, i)
    end
  end

  for k in pairs(captured) do
    captured[k] = nil
  end
end


local function PUIBucket_NoOp()
end

local function FreezeButton(btn)
  if btn.__puiFrozen then return end
  btn.__puiFrozen = true

  btn.__puiOrigFuncs = {
    SetPoint = btn.SetPoint,
    ClearAllPoints = btn.ClearAllPoints,
    SetParent = btn.SetParent,
    SetScale = btn.SetScale,
    SetSize = btn.SetSize,
    SetWidth = btn.SetWidth,
    SetHeight = btn.SetHeight,
  }

  btn.SetPoint = PUIBucket_NoOp
  btn.ClearAllPoints = PUIBucket_NoOp
  btn.SetParent = PUIBucket_NoOp
  btn.SetScale = PUIBucket_NoOp
  btn.SetSize = PUIBucket_NoOp
  btn.SetWidth = PUIBucket_NoOp
  btn.SetHeight = PUIBucket_NoOp

  btn:SetFixedFrameStrata(false)
  btn:SetFixedFrameLevel(false)
end

function MinimapData.IsArrangingButtons()
  return _arrangingButtons
end

function MinimapData.SetButtonArrangement(enabled)
  _arrangingButtons = enabled == true and _bucketEnabled == true
    and _GetMinimapProfile().pinnedAddonRows > 0

  if draggedButton then
    dragGhost:StopMovingOrSizing()
    dragGhost:Hide()
    draggedButton = nil
  end

  if not _arrangingButtons then
    for i = 1, #buttons do
      local overlay = buttons[i].__puiArrangeOverlay
      if overlay then overlay:Hide() end
    end
    if PUIBucket then
      PUIBucket.__puiAddonPanel:SetBackdropBorderColor(0.12, 0.12, 0.12, 1)
      _BucketScheduleAutoCollapse()
    end
    return
  end

  _BucketCancelAutoCollapse()
  _BucketSetExpanded(true)
end

local function BeginButtonDrag(overlay)
  if not _arrangingButtons then return end

  draggedButton = overlay.__puiButton
  local x, y = GetCursorPosition()
  local scale = dragGhost:GetEffectiveScale()
  dragGhost:ClearAllPoints()
  dragGhost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
  dragGhost.Text:SetText(draggedButton.__puiBucketLabel or (draggedButton.__puiBucketKey:gsub("^LibDBIcon10_", "")))
  dragGhost:Show()
  dragGhost:StartMoving()
  _G.GameTooltip:Hide()
  _BucketCancelAutoCollapse()
end

local function FinishButtonDrag()
  if not draggedButton then return end

  local btn = draggedButton
  draggedButton = nil
  dragGhost:StopMovingOrSizing()
  dragGhost:Hide()

  local addonPanel = PUIBucket.__puiAddonPanel
  local inToolbox = PUIBucket.__puiPanel:IsShown() and PUIBucket.__puiPanel:IsMouseOver()
  local inPinned = _GetMinimapProfile().pinnedAddonRows > 0
    and addonPanel:IsShown() and addonPanel:IsMouseOver() and not inToolbox
  if not inPinned and not inToolbox then return end

  local pins = _GetMinimapProfile().pinnedAddonButtons
  local key = btn.__puiBucketKey
  for i = #pins, 1, -1 do
    if pins[i] == key then table.remove(pins, i) end
  end

  if inPinned then
    local x, y = GetCursorPosition()
    local scale = addonPanel:GetEffectiveScale()
    local cols = PUIBucket.__puiColumns
    local col = math.max(0, math.min(cols - 1,
      math.floor((x / scale - addonPanel:GetLeft() - MARGIN + BTN_PAD / 2) / (BTN_SIZE + BTN_PAD))))
    local row = math.max(0, math.min(_GetMinimapProfile().pinnedAddonRows - 1,
      math.floor((addonPanel:GetTop() - y / scale - MARGIN + BTN_PAD / 2) / (BTN_SIZE + BTN_PAD))))
    local slot = row * cols + col + 1
    if row > 0 then slot = slot - TOGGLE_COLUMNS end
    local visibleIndex = 0
    local beforeKey
    for i = 1, #pinnedButtons do
      local other = pinnedButtons[i]
      if other ~= btn then
        visibleIndex = visibleIndex + 1
        if visibleIndex == slot then
          beforeKey = other.__puiBucketKey
          break
        end
      end
    end
    local insertAt = #pins + 1
    if beforeKey then
      for i = 1, #pins do
        if pins[i] == beforeKey then insertAt = i; break end
      end
    end
    table.insert(pins, insertAt, key)
  end

  LayoutButtons()
end

local function EnsureArrangementOverlay(btn)
  if btn.__puiArrangeOverlay or not btn.__puiBucketKey then return end

  -- Addon click and tooltip scripts keep their original owner; only this overlay handles arranging.
  local overlay = CreateFrame("Button", nil, btn, "BackdropTemplate")
  btn.__puiArrangeOverlay = overlay
  overlay.__puiButton = btn
  overlay:SetAllPoints(btn)
  overlay:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  overlay:SetBackdropBorderColor(0.3, 0.7, 1, 1)
  overlay:RegisterForDrag("LeftButton")
  overlay:SetScript("OnDragStart", BeginButtonDrag)
  overlay:SetScript("OnDragStop", FinishButtonDrag)
  overlay:SetScript("OnEnter", function(self)
    _G.GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    _G.GameTooltip:AddLine(btn.__puiBucketLabel or (btn.__puiBucketKey:gsub("^LibDBIcon10_", "")), 1, 1, 1)
    _G.GameTooltip:AddLine("Drag between Pinned addons and the toolbox.", 0.7, 0.7, 0.7)
    _G.GameTooltip:AddLine("Right-click the toolbox toggle when finished.", 0.7, 0.7, 0.7)
    _G.GameTooltip:Show()
  end)
  overlay:SetScript("OnLeave", function() _G.GameTooltip:Hide() end)
  overlay:Hide()
end

local function GrabButton(btn)
  if captured[btn] then return end
  if ShouldIgnore(btn) then return end

  captured[btn] = true
  btn.__puiBucketKey = btn:GetName()

  -- Capture original state so we can restore on disable
  local pts = {}
  for i = 1, btn:GetNumPoints() do
    pts[i] = { btn:GetPoint(i) }
  end

  local w, h = btn:GetSize()

  btn.__puiOrig = {
    parent = btn:GetParent(),
    points = pts,
    strata = btn:GetFrameStrata(),
    level  = btn:GetFrameLevel(),
    scale  = btn:GetScale(),
    alpha  = btn:GetAlpha(),
    width  = w,
    height = h,
    shown  = btn:IsShown(),
    onDragStart = btn:GetScript("OnDragStart"),
    onDragStop = btn:GetScript("OnDragStop"),
    hitRect = { btn:GetHitRectInsets() },
    expansionBorderShown = btn.__puiExpansionLandingBorder and btn.__puiExpansionLandingBorder:IsShown(),
  }

  FreezeButton(btn)
  btn:SetScript("OnDragStart", nil)
  btn:SetScript("OnDragStop", nil)

  -- Reparent into panel (icons live in the expandable area)
  btn.__puiOrigFuncs.SetParent(btn, PUIBucket.__puiPanel)
  btn.__puiOrigFuncs.SetSize(btn, BTN_SIZE, BTN_SIZE)

  if btn == _G.ExpansionLandingPageMinimapButton then
    btn:SetHitRectInsets(0, 0, 0, 0)
    if btn.__puiExpansionLandingBorder then
      btn.__puiExpansionLandingBorder:Hide()
    end
  end

  buttons[#buttons + 1] = btn
  EnsureArrangementOverlay(btn)
end

if ns.Client.IsForever then
  local nativeQueueGeometry
  local reanchoringQueueButton
  local queueButtonHooked
  local queueCombatWait

  local function RefreshQueueLayout()
    if RefreshForeverQueueSlot() then LayoutButtons() end
  end

  local function DeferQueueAnchor()
    if not queueCombatWait then
      queueCombatWait = CreateFrame("Frame")
      queueCombatWait:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if RefreshForeverQueueSlot(true) then LayoutButtons() end
      end)
    end
    queueCombatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
  end

  RefreshForeverQueueSlot = function(reanchor)
    if reanchoringQueueButton or (not _bucketEnabled and not nativeQueueGeometry) then return end

    local button = _G.QueueStatusButton
    local forbidden = button:IsForbidden()
    if issecretvalue(forbidden) or forbidden then return end
    local hasSecrets = button:HasAnySecretAspect()
    if issecretvalue(hasSecrets) or hasSecrets then return end
    local protected = button:IsProtected()
    local restricted = button:IsAnchoringRestricted()
    if issecretvalue(protected) or protected or issecretvalue(restricted) or restricted then return end

    local useSlot = _bucketEnabled and button:IsInDefaultPosition() == true and not _G.EditModeManagerFrame:IsEditModeActive()
    local alreadyInSlot = nativeQueueGeometry ~= nil
    if alreadyInSlot ~= useSlot or (useSlot and reanchor) then
      if InCombatLockdown() then
        DeferQueueAnchor()
      elseif not useSlot then
        local geometry = nativeQueueGeometry
        nativeQueueGeometry = nil
        button:SetParent(geometry.parent)
        button:SetScale(geometry.scale)
        button:SetFrameStrata(geometry.strata)
        button:ApplySystemAnchor()
      else
        if not alreadyInSlot then
          -- Let the toolbox manage its own cell without replacing methods on the Blizzard button.
          if not foreverQueueSlot then
            foreverQueueSlot = CreateFrame("Frame", "PleebUI_MinimapQueueStatus", UIParent)
            foreverQueueSlot.__puiBucketLabel = _G.HUD_EDIT_MODE_GROUP_FINDER_LABEL
            foreverQueueSlot:Hide()
          end
          nativeQueueGeometry = {
            parent = button:GetParent(),
            scale = button:GetScale(),
            strata = button:GetFrameStrata(),
          }
          button:SetScale(BTN_SIZE / button:GetWidth())
          button:SetParent(foreverQueueSlot)
          button:SetFrameStrata(PUIBucket:GetFrameStrata())

          if not queueButtonHooked then
            hooksecurefunc(button, "SetPoint", function()
              if nativeQueueGeometry and RefreshForeverQueueSlot(true) then LayoutButtons() end
            end)
            queueButtonHooked = true
          end
        end
        reanchoringQueueButton = true
        button:ClearAllPoints()
        button:SetPoint("CENTER", foreverQueueSlot, "CENTER")
        reanchoringQueueButton = nil
      end
    end

    if not foreverQueueSlot then return end
    local added = _bucketEnabled and nativeQueueGeometry and not captured[foreverQueueSlot]
    if added then GrabButton(foreverQueueSlot) end
    local shown = useSlot and nativeQueueGeometry ~= nil and button:IsShown()
    if foreverQueueSlot:IsShown() ~= shown then
      foreverQueueSlot:SetShown(shown)
      return true
    end
    return added
  end

  SetForeverQueueSlotEnabled = function(enabled)
    if enabled then
      EventRegistry:RegisterCallback("QueueStatusUpdate.QueuesUpdated", RefreshQueueLayout, MinimapData)
      EventRegistry:RegisterCallback("EditMode.Enter", RefreshQueueLayout, MinimapData)
      EventRegistry:RegisterCallback("EditMode.Exit", RefreshQueueLayout, MinimapData)
    else
      EventRegistry:UnregisterCallback("QueueStatusUpdate.QueuesUpdated", MinimapData)
      EventRegistry:UnregisterCallback("EditMode.Enter", MinimapData)
      EventRegistry:UnregisterCallback("EditMode.Exit", MinimapData)
      RefreshForeverQueueSlot()
    end
  end
end

local function AnchorLauncherToMinimap()
  if not _launcherOnMinimap then
    return
  end

  local btn = MinimapData.IconButton
  btn:ClearAllPoints()
  btn:SetPoint("BOTTOMLEFT", Minimap, "BOTTOMLEFT", -2, 0)
end

local function QueueLauncherAnchor()
  if _launcherAnchorQueued then
    return
  end

  _launcherAnchorQueued = true
  C_Timer.After(0, function()
    _launcherAnchorQueued = false
    AnchorLauncherToMinimap()
  end)
end

function MinimapData.SetLauncherOnMinimap(enabled)
  local p = _GetMinimapProfile()
  local pinnedActive = p.enabled ~= false and p.bucketEnabled ~= false and p.pinnedAddonRows > 0
  local v = enabled == true and not pinnedActive

  if _launcherOnMinimap == v and _launcherProfile == p then
    if v then
      AnchorLauncherToMinimap()
      QueueLauncherAnchor()
    end
    return
  end

  local btn = MinimapData.IconButton

  if captured[btn] then
    RestoreCapturedButton(btn)
  end

  local LDBIcon = LibStub("LibDBIcon-1.0")

  if v then
    p.lock = true
  else
    p.lock = nil
  end

  LDBIcon:Refresh("PleebUI", p)

  if v then
    LDBIcon:SetButtonSize("PleebUI", BTN_SIZE)
    LDBIcon:Lock("PleebUI")

    btn:SetFrameStrata("HIGH")
    btn:SetFrameLevel(Minimap:GetFrameLevel() + 80)
  else
    LDBIcon:ResetButtonSize("PleebUI")
    LDBIcon:Unlock("PleebUI")
  end

  _launcherOnMinimap = v
  _launcherProfile = p

  if v then
    AnchorLauncherToMinimap()
    -- LibDBIcon reapplies minimapPos during login, after the launcher is created.
    QueueLauncherAnchor()
  end

  if not v and _bucketEnabled then
    GrabButton(btn)
  end

  if _bucketEnabled then
    LayoutButtons()
  end
end

function MinimapData.SetLauncherHidden(hidden)
  local profile = _GetMinimapProfile()
  profile.hide = hidden == true
  local icon = LibStub("LibDBIcon-1.0")
  if profile.hide then icon:Hide("PleebUI") else icon:Show("PleebUI") end
  if _bucketEnabled then LayoutButtons() end
end

InstallExpansionLandingButtonHook = function()
  local btn = _G.ExpansionLandingPageMinimapButton
  if btn.__puiBucketHooked then
    return
  end

  btn.__puiBucketHooked = true

  btn:HookScript("OnShow", function(self)
    if not _bucketEnabled then
      return
    end

    if not captured[self] then
      GrabButton(self)
    end

    LayoutButtons()
  end)

  btn:HookScript("OnHide", function(self)
    if _bucketEnabled and captured[self] and not self:IsShown() then
      LayoutButtons()
    end
  end)

  if btn:IsShown() and not captured[btn] then
    GrabButton(btn)
  end
end

ScanMinimapChildren = function(parent)
  -- GetChildren() is expensive; do it once, not once per index.
  local children = { parent:GetChildren() }
  local n = #children
  if n <= 0 then
    return
  end

  local expansionButton = _G.ExpansionLandingPageMinimapButton

  for i = 1, n do
    local child = children[i]
    if not captured[child]
      and LooksLikeButton(child)
      and (child ~= expansionButton or child:IsShown())
    then
      GrabButton(child)
    end
  end
end


ScanLibDBIcon = function()
  local LDBIcon = LibStub("LibDBIcon-1.0")

  local list = LDBIcon:GetButtonList()
  for i = 1, #list do
    local name = list[i]
    local btn = LDBIcon:GetMinimapButton(name)
    if btn and not captured[btn] then
      GrabButton(btn)
    end
  end
end


RescanButtons = function()
  ScanLibDBIcon()
  ScanMinimapChildren(Minimap)
  ScanMinimapChildren(_G.MinimapBackdrop)

  if ns.Client.IsForever then RefreshForeverQueueSlot() end
end


SetRescanEventsEnabled = function(enabled)
  if not _rescanEventFrame then
    _rescanEventFrame = CreateFrame("Frame")

    _rescanEventFrame:SetScript("OnEvent", function()
      if not _bucketEnabled or _rescanQueued then
        return
      end

      _rescanQueued = true

      C_Timer.After(0, function()
        _rescanQueued = false

        if not _bucketEnabled then
          return
        end

        RescanButtons()
        LayoutButtons()
      end)
    end)
  end

  if enabled then
    _rescanEventFrame:RegisterEvent("ADDON_LOADED")
    _rescanEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
  else
    _rescanEventFrame:UnregisterAllEvents()
    _rescanQueued = false
  end
end


LayoutButtons = function()
  if not _bucketEnabled then return end

  local profile = _GetMinimapProfile()
  local mmw = Minimap:GetWidth()
  local cols = math.max(1, math.floor((mmw - MARGIN * 2 + BTN_PAD) / (BTN_SIZE + BTN_PAD)))
  local pinnedRows = profile.pinnedAddonRows
  local capacity = pinnedRows > 0 and cols * pinnedRows - TOGGLE_COLUMNS or 0
  local addonPanel = PUIBucket.__puiAddonPanel
  local panel = PUIBucket.__puiPanel
  PUIBucket.__puiColumns = cols

  wipe(pinnedButtons)
  wipe(overflowButtons)
  wipe(buttonsByName)
  wipe(pinnedMembership)
  local expansionButton = _G.ExpansionLandingPageMinimapButton
  for i = 1, #buttons do
    local btn = buttons[i]
    if btn.__puiBucketKey and (btn ~= expansionButton or btn:IsShown())
      and (btn ~= foreverQueueSlot or btn:IsShown())
      and (btn ~= MinimapData.IconButton or profile.hide ~= true)
    then
      buttonsByName[btn.__puiBucketKey] = btn
    end
  end

  for i = 1, #profile.pinnedAddonButtons do
    local btn = buttonsByName[profile.pinnedAddonButtons[i]]
    if btn and not pinnedMembership[btn] and #pinnedButtons < capacity then
      pinnedButtons[#pinnedButtons + 1] = btn
      pinnedMembership[btn] = true
    end
  end

  for i = 1, #buttons do
    local btn = buttons[i]
    if not pinnedMembership[btn] and (btn ~= expansionButton or btn:IsShown())
      and (btn ~= foreverQueueSlot or btn:IsShown())
      and (btn ~= MinimapData.IconButton or profile.hide ~= true)
    then
      overflowButtons[#overflowButtons + 1] = btn
    end
  end

  local pinnedHeight = 0
  if pinnedRows > 0 then
    pinnedHeight = MARGIN * 2 + pinnedRows * BTN_SIZE + (pinnedRows - 1) * BTN_PAD
  end
  addonPanel:SetBackdropBorderColor(_arrangingButtons and 0.3 or 0.12,
    _arrangingButtons and 0.7 or 0.12, _arrangingButtons and 1 or 0.12, 1)

  local overflowTop = pinnedHeight > 0 and pinnedHeight - MARGIN or 0
  local overflowToggleColumns = pinnedRows == 0 and TOGGLE_COLUMNS or 0
  local rows = math.max(1, math.ceil((#overflowButtons + overflowToggleColumns) / cols))
  local overflowHeight = MARGIN * 2 + rows * BTN_SIZE + (rows - 1) * BTN_PAD
  if pinnedRows == 0 and not _bucketExpanded and TOGGLE_COLUMNS > 0 then
    local togglePanelSize = BTN_SIZE + MARGIN * 2
    addonPanel:SetSize(togglePanelSize, togglePanelSize)
    addonPanel:Show()
  else
    addonPanel:SetSize(mmw, _bucketExpanded and overflowTop + overflowHeight or pinnedHeight)
    addonPanel:SetShown(pinnedRows > 0 or _bucketExpanded)
  end

  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", addonPanel, "TOPLEFT", 0, -overflowTop)
  panel:SetSize(mmw, overflowHeight)
  panel:SetShown(_bucketExpanded)

  for group = 1, 2 do
    local list = group == 1 and pinnedButtons or overflowButtons
    local parent = group == 1 and addonPanel or panel
    local toggleColumns = group == 1 and TOGGLE_COLUMNS or overflowToggleColumns
    for i = 1, #list do
      local btn = list[i]
      local slot = i - 1
      if slot >= cols - toggleColumns then slot = slot + toggleColumns end
      local col = slot % cols
      local row = math.floor(slot / cols)
      btn.__puiOrigFuncs.SetParent(btn, parent)
      btn.__puiOrigFuncs.ClearAllPoints(btn)
      btn.__puiOrigFuncs.SetPoint(btn, "TOPLEFT", parent, "TOPLEFT",
        MARGIN + col * (BTN_SIZE + BTN_PAD), -(MARGIN + row * (BTN_SIZE + BTN_PAD)))
      btn:SetFrameStrata(PUIBucket:GetFrameStrata())
      btn:SetFrameLevel(parent:GetFrameLevel() + 1)
      if btn ~= expansionButton then btn:Show() end
      local overlay = btn.__puiArrangeOverlay
      if overlay then
        overlay:SetFrameStrata(btn:GetFrameStrata())
        overlay:SetFrameLevel(btn:GetFrameLevel() + 10)
        overlay:SetShown(_arrangingButtons)
      end
    end
  end
end


local function OnLibDBIconCreated(_, btn)
  -- Do not capture new buttons if the bucket is disabled
  if not _bucketEnabled then
    return
  end

  if not captured[btn] then
    GrabButton(btn)
    LayoutButtons()
  end
end

SetLibDBIconCallbackEnabled = function(enabled)
  local LDBIcon = LibStub("LibDBIcon-1.0")

  if enabled then
    if MinimapData.__puiLibDBIconCallbackRegistered then
      return
    end

    LDBIcon.RegisterCallback(MinimapData, "LibDBIcon_IconCreated", OnLibDBIconCreated)
    MinimapData.__puiLibDBIconCallbackRegistered = true
    return
  end

  if not MinimapData.__puiLibDBIconCallbackRegistered then
    return
  end

  LDBIcon.UnregisterCallback(MinimapData, "LibDBIcon_IconCreated")
  MinimapData.__puiLibDBIconCallbackRegistered = nil
end


function MinimapData.InitializePUIBucket()
  local belowMap = ns.Client.IsForever
  local parent = belowMap and Minimap or _G.MinimapCluster
  PUIBucket = CreateFrame("Frame", "PleebUI_MinimapPUIBucket", parent)
  PUIBucket:SetFrameStrata("HIGH")
  PUIBucket:SetFrameLevel(1)
  PUIBucket:SetSize(HANDLE_SIZE, HANDLE_SIZE)
  -- Keep the Forever toggle outside the minimap's mouse and zoom hit areas.
  PUIBucket:SetPoint(belowMap and "TOPRIGHT" or "BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", belowMap and 0 or -2, belowMap and -2 or 2)

  local addonPanel = CreateFrame("Frame", nil, PUIBucket, "BackdropTemplate")
  PUIBucket.__puiAddonPanel = addonPanel
  if belowMap then
    addonPanel:SetPoint("TOPRIGHT", PUIBucket, "TOPRIGHT")
  else
    addonPanel:SetPoint("TOPLEFT", Minimap, "BOTTOMLEFT")
  end
  addonPanel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
  })
  addonPanel:SetBackdropColor(0.06, 0.06, 0.06, 0.90)
  addonPanel:SetBackdropBorderColor(0.12, 0.12, 0.12, 1)

  local toggleParent = belowMap and addonPanel or PUIBucket
  local toggle = CreateFrame("Button", nil, toggleParent, "BackdropTemplate")
  PUIBucket.__puiToggle = toggle
  if belowMap then
    toggle:SetSize(HANDLE_SIZE, HANDLE_SIZE)
    local inset = MARGIN + (BTN_SIZE - HANDLE_SIZE) / 2
    toggle:SetPoint("TOPRIGHT", addonPanel, "TOPRIGHT", -inset, -inset)
  else
    toggle:SetAllPoints(PUIBucket)
  end
  toggle:SetFrameLevel(toggleParent:GetFrameLevel() + 2)
  toggle:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
  })
  toggle:SetBackdropColor(0.06, 0.06, 0.06, 0.90)
  toggle:SetBackdropBorderColor(0.12, 0.12, 0.12, 1)
  toggle:EnableMouse(true)
  toggle:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  Theme.ApplyExpandCollapseButton(toggle, false)

  toggle:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      MinimapData.SetButtonArrangement(not _arrangingButtons)
    else
      _BucketSetExpanded(not _bucketExpanded)
    end
  end)
  toggle:SetScript("OnEnter", function(self)
    _BucketCancelAutoCollapse()
    _G.GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    _G.GameTooltip:AddLine("Addon toolbox", 1, 1, 1)
    _G.GameTooltip:AddLine("Left-click: Open or close", 0.7, 0.7, 0.7)
    _G.GameTooltip:AddLine(_arrangingButtons and "Right-click: Finish arranging" or "Right-click: Arrange buttons", 0.7, 0.7, 0.7)
    _G.GameTooltip:Show()
  end)
  toggle:SetScript("OnLeave", function()
    _G.GameTooltip:Hide()
    _BucketScheduleAutoCollapse()
  end)

  dragGhost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  dragGhost:SetFrameStrata("TOOLTIP")
  dragGhost:SetSize(160, 30)
  dragGhost:SetMovable(true)
  dragGhost:EnableMouse(false)
  dragGhost:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
  dragGhost:SetBackdropColor(0.06, 0.06, 0.06, 0.95)
  dragGhost.Text = dragGhost:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  dragGhost.Text:SetPoint("LEFT", 4, 0)
  dragGhost.Text:SetPoint("RIGHT", -4, 0)
  dragGhost:Hide()

  local panel = CreateFrame("Frame", nil, addonPanel)
  PUIBucket.__puiPanel = panel

  panel:EnableMouse(true)
  panel:SetScript("OnEnter", function()
    _BucketCancelAutoCollapse()
  end)
  panel:SetScript("OnLeave", function()
    _BucketScheduleAutoCollapse()
  end)

  panel:Hide()


  InstallExpansionLandingButtonHook()
  _BucketSetExpanded(false)

end
function MinimapData.Initialize()
  local p = _GetMinimapProfile()

  MinimapData.InitializeLauncher()
  MinimapData.InstallMinimapClicks()
  if not p.pinnedAddonButtons then
    -- Seed once, outside AceDB array defaults, so removed pins stay removed after reload.
    p.pinnedAddonButtons = {
      "LibDBIcon10_PleebUI Damage Meters",
      "LibDBIcon10_PleebUI",
      "LibDBIcon10_BugSack",
      "LibDBIcon10_BigWigs",
      "LibDBIcon10_DBM",
    }
  end
  MinimapData.SetButtonArrangement(false)
  MinimapData.SetLauncherOnMinimap(p.pleebUIButtonOnMinimap == true)
  MinimapData.SetBucketEnabled(p.enabled ~= false and p.bucketEnabled ~= false)
end


  _GetMinimapProfile = P:Def("_GetMinimapProfile", _GetMinimapProfile)
  Minimap_OnMouseUp = P:Def("Minimap_OnMouseUp", Minimap_OnMouseUp)
  MinimapData.InstallMinimapClicks = P:Def("MinimapData.InstallMinimapClicks", MinimapData.InstallMinimapClicks)
  MinimapData.SetBucketEnabled = P:Def("MinimapData.SetBucketEnabled", MinimapData.SetBucketEnabled)
  MinimapData.InitializeLauncher = P:Def("MinimapData.InitializeLauncher", MinimapData.InitializeLauncher)
  MinimapData.SetLauncherOnMinimap = P:Def("MinimapData.SetLauncherOnMinimap", MinimapData.SetLauncherOnMinimap)
  MinimapData.SetLauncherHidden = P:Def("MinimapData.SetLauncherHidden", MinimapData.SetLauncherHidden)
  _BucketCancelAutoCollapse = P:Def("_BucketCancelAutoCollapse", _BucketCancelAutoCollapse)
  _BucketScheduleAutoCollapse = P:Def("_BucketScheduleAutoCollapse", _BucketScheduleAutoCollapse)
  _BucketSetExpanded = P:Def("_BucketSetExpanded", _BucketSetExpanded)
  ShouldIgnore = P:Def("ShouldIgnore", ShouldIgnore)
  LooksLikeButton = P:Def("LooksLikeButton", LooksLikeButton)
  UnfreezeButton = P:Def("UnfreezeButton", UnfreezeButton)
  RestoreCapturedButton = P:Def("RestoreCapturedButton", RestoreCapturedButton)
  RestoreCapturedButtons = P:Def("RestoreCapturedButtons", RestoreCapturedButtons)
  FreezeButton = P:Def("FreezeButton", FreezeButton)
  MinimapData.IsArrangingButtons = P:Def("MinimapData.IsArrangingButtons", MinimapData.IsArrangingButtons)
  MinimapData.SetButtonArrangement = P:Def("MinimapData.SetButtonArrangement", MinimapData.SetButtonArrangement)
  BeginButtonDrag = P:Def("BeginButtonDrag", BeginButtonDrag)
  FinishButtonDrag = P:Def("FinishButtonDrag", FinishButtonDrag)
  EnsureArrangementOverlay = P:Def("EnsureArrangementOverlay", EnsureArrangementOverlay)
  GrabButton = P:Def("GrabButton", GrabButton)
  AnchorLauncherToMinimap = P:Def("AnchorLauncherToMinimap", AnchorLauncherToMinimap)
  QueueLauncherAnchor = P:Def("QueueLauncherAnchor", QueueLauncherAnchor)
  ScanMinimapChildren = P:Def("ScanMinimapChildren", ScanMinimapChildren)
  ScanLibDBIcon = P:Def("ScanLibDBIcon", ScanLibDBIcon)
  InstallExpansionLandingButtonHook = P:Def("InstallExpansionLandingButtonHook", InstallExpansionLandingButtonHook)
  LayoutButtons = P:Def("LayoutButtons", LayoutButtons)
  OnLibDBIconCreated = P:Def("OnLibDBIconCreated", OnLibDBIconCreated)
  MinimapData.InitializePUIBucket = P:Def("MinimapData.InitializePUIBucket", MinimapData.InitializePUIBucket)
  MinimapData.Initialize = P:Def("MinimapData.Initialize", MinimapData.Initialize)


