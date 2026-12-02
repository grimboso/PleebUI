
-- File: PUI_Minimap.lua
-- Purpose:
--   - Apply a simple square mask to the minimap.
--   - Optionally resize the minimap.
--   - Hide Blizzard's circular borders so the whole thing is square.
--   - Override GetMinimapShape() so button placements use a square layout.
--   - Provide an Edit Mode mover for the minimap anchor.


local ADDON_NAME, ns = ...



local Addon     = ns.Addon

local FrameUtil = ns.FrameUtil
local Theme     = ns.Theme
local Pixel     = ns.Pixel

local MinimapModule = Addon:NewModule("Minimap", "NumyAceEvent-3.0")
ns.Registry.Minimap = MinimapModule

local foreverLayout, foreverHolder
local foreverLayoutWanted, foreverLayoutQueued
local QueueForeverLayout
local RegisterMinimapMover

local function CapturePoints(frame)
  local points = {}
  for index = 1, frame:GetNumPoints() do points[index] = { frame:GetPoint(index) } end
  return points
end

local function RestorePoints(frame, points)
  frame:ClearAllPoints()
  for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
end

local function CaptureGeometry(frame)
  local width, height = frame:GetSize()
  return { points = CapturePoints(frame), width = width, height = height, scale = frame:GetScale() }
end

local function RestoreGeometry(frame, geometry)
  frame:SetScale(geometry.scale)
  frame:SetSize(geometry.width, geometry.height)
  RestorePoints(frame, geometry.points)
end


local P = select(1, ns.Pleebug:DropIn(MinimapModule, { name = "Modules.Minimap" }))



function MinimapModule:OnInitialize()
  self.db = Addon.db:RegisterNamespace("Minimap", {
    profile = {
      enabled               = true,
      size                  = 200,      -- square width/height

      -- Position is stored as TOPRIGHT offsets (20px from top-right by default).
      x                     = -20,
      y                     = -20,
      dayNightX             = -4,
      dayNightY             = -4,


      -- Minimap-attached element toggles
      hideBorderTop         = false,
      hideInstanceDifficulty= false,
      instanceDifficultyOffsetY = 0,
      hideTracking          = false,
      hideClock             = false,
      clockFontSize         = 20,        -- default = 20 (0 = Blizzard default)
      hideCalendar          = false,
      hideZoneText          = false,
      zoneTextFontSize      = 14,
      zoneTextAtBottom      = false,

      -- Clock/Coords top box
      clockBoxEnabled       = true,
      clockBoxShowCoords    = true,
      clockBoxHeight        = 36,        -- default = 36 (0 = auto)
      clockBoxBorderSize    = 2,
      clockBoxBG            = { 0, 0, 0, 0.55 }, -- r,g,b,a
      clockBoxCoordDecimals = true,
      clockBoxCoordFontSize = 10,

      -- PleebUI minimap launcher icon (LibDBIcon)
      hide                  = false,
      minimapPos            = 220,

      -- Minimap button bucket (PUI_MinimapData.lua)
      bucketEnabled         = true,
      pinnedAddonRows       = 1,
      pleebUIButtonOnMinimap= false,

    },
  })


  ns.MinimapData.Initialize()
  _G.PleebUIAPI:RegisterPlugin("PleebUI_Minimap", {
    name = "Minimap",
  }):RegisterEditModeParticipant("runtime", {
    order = 10,
    onChanged = function(enable)
      self:OnEditModeChanged(enable)
    end,
  })
end


-- Helpers
-- Track the last computed top box height so we can reserve space in MinimapCluster
-- (keeps Blizzard Edit Mode happy and makes the mover cover the box).
local function _SetLastBoxHeight(boxHeight)
  local cluster = _G.MinimapCluster
  if not cluster or cluster:IsForbidden() then
    return
  end

  local bh = tonumber(boxHeight) or 0
  if bh < 0 then bh = 0 end
  cluster.__pui_lastBoxHeight = bh
end

local function _SyncMinimapCompositeBounds(db)
  local cluster = _G.MinimapCluster
  local map = _G.Minimap
  if not cluster or cluster:IsForbidden() or not map or map:IsForbidden() then
    return
  end

  local base = tonumber(cluster.__pui_baseSize)
  if not base or base <= 0 then
    return
  end

  local boxOn = db and db.clockBoxEnabled == true

  local boxH = 0
  if boxOn then
    boxH = tonumber(cluster.__pui_lastBoxHeight) or 0
    if boxH < 0 then boxH = 0 end
  end

  local btH = 0
  if not boxOn and not db.hideBorderTop and cluster.BorderTop and cluster.BorderTop.GetHeight then
    btH = tonumber(cluster.BorderTop:GetHeight()) or 0
    if btH < 0 then btH = 0 end
  end

  local extraH = boxOn and boxH or btH
  cluster:SetSize(base, base + extraH)
  if foreverLayout then
    foreverHolder:SetSize(base, base + extraH)
    map:SetSize(base, base)
    return
  end

  local container = cluster.MinimapContainer
  if container then
    container:SetSize(base, base)
    container:ClearAllPoints()

    if extraH > 0 then
      container:SetPoint("BOTTOM", cluster, "BOTTOM", 0, 0)
    else
      container:SetPoint("CENTER", cluster, "CENTER", 0, 0)
    end
  end

  map:SetSize(base, base)
  map:ClearAllPoints()

  if container then
    map:SetPoint("CENTER", container, "CENTER", 0, 0)
  elseif extraH > 0 then
    map:SetPoint("BOTTOM", cluster, "BOTTOM", 0, 0)
  else
    map:SetPoint("CENTER", cluster, "CENTER", 0, 0)
  end
end

local function ApplyMinimapInstanceDifficultyPosition(db)
  local cluster = _G.MinimapCluster
  local map = _G.Minimap
  if not cluster or cluster:IsForbidden() or not map or map:IsForbidden() then
    return
  end

  local diff = cluster.InstanceDifficulty
  if not diff or (diff.IsForbidden and diff:IsForbidden()) then
    return
  end

  local y = math.floor(tonumber(db and db.instanceDifficultyOffsetY) or 0)

  diff:ClearAllPoints()
  diff:SetPoint("TOPRIGHT", map, "TOPRIGHT", 0, y)

  local strata = (map.GetFrameStrata and map:GetFrameStrata()) or "MEDIUM"
  if diff.SetFrameStrata then
    diff:SetFrameStrata(strata)
  end
  if diff.SetFrameLevel and map.GetFrameLevel then
    diff:SetFrameLevel((map:GetFrameLevel() or 0) + 60)
  end
end

local ApplyExpansionLandingButton

local function GetExpansionLandingButton()
  local btn = _G.ExpansionLandingPageMinimapButton
  if btn and btn.IsForbidden and btn:IsForbidden() then
    return nil
  end
  return btn
end

local function ReapplyExpansionLandingButton()
  local db = MinimapModule.db.profile
  if db.enabled == false then
    return
  end

  C_Timer.After(0, function()
    ApplyExpansionLandingButton(db)
  end)
end

local function HookExpansionLandingButton()
  local btn = GetExpansionLandingButton()
  if btn and btn.UpdateIcon and not btn.__pui_expansionLandingHooked then
    btn.__pui_expansionLandingHooked = true
    hooksecurefunc(btn, "UpdateIcon", ReapplyExpansionLandingButton)
  end
end

local function StyleExpansionLandingButton(btn)
  if not btn then
    return
  end

  btn:SetScale(1)
  btn:SetSize(31, 31)
  btn:EnableMouse(true)

  if btn.RegisterForClicks then
    btn:RegisterForClicks("AnyUp")
  end

  if btn.SetHitRectInsets then
    btn:SetHitRectInsets(0, 0, 0, 0)
  end

  local icon = btn:GetNormalTexture()
  if icon then
    icon:ClearAllPoints()
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -6)
    if icon.SetTexCoord then
      icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
  end

  if not btn.__puiExpansionLandingBorder then
    btn.__puiExpansionLandingBorder = btn:CreateTexture(nil, "BACKGROUND")
    btn.__puiExpansionLandingBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  end

  local border = btn.__puiExpansionLandingBorder
  border:ClearAllPoints()
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
  border:Show()
end

ApplyExpansionLandingButton = function(db)
  if db.bucketEnabled ~= false then
    return
  end

  local map = _G.Minimap
  local btn = GetExpansionLandingButton()
  if not map or map:IsForbidden() or not btn then
    return
  end

  HookExpansionLandingButton()

  if not btn.__pui_expLandingOrig then
    local p1, relTo, p2, x, y = btn:GetPoint(1)
    btn.__pui_expLandingOrig = {
      parent = btn:GetParent(),
      p1 = p1,
      relTo = relTo,
      p2 = p2,
      x = x,
      y = y,
    }
  end

  local x = db.pleebUIButtonOnMinimap == true and 34 or 2

  btn:SetParent(map)
  btn:ClearAllPoints()
  btn:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", x, 2)
  StyleExpansionLandingButton(btn)

  if btn.SetFrameStrata and map.GetFrameStrata then
    btn:SetFrameStrata(map:GetFrameStrata() or "MEDIUM")
  end
  if btn.SetFrameLevel and map.GetFrameLevel then
    btn:SetFrameLevel((map:GetFrameLevel() or 0) + 70)
  end
end

local function ApplyMinimapAnchor(db)
  local cluster = _G.MinimapCluster
  if cluster:IsForbidden() then
    return
  end

  if ns.Client.IsForever then
    if not foreverLayout then return end
    if InCombatLockdown() then
      QueueForeverLayout(true)
      return
    end
  end

  local x = db.x or 0
  local y = db.y or 0
  if foreverLayout then
    foreverHolder:ClearAllPoints()
    foreverHolder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
  end

  -- Keep stock widgets aligned with the map and the clock box.
  cluster:ClearAllPoints()
  cluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
end

local function ApplyMinimapClockFont(db)
  local btn = _G.TimeManagerClockButton
  local fs = _G.TimeManagerClockTicker
  if not btn or btn:IsForbidden() or not fs then
    return
  end

  btn.__pui_clockFS = fs

  if not btn.__pui_clockFont then
    local font, size, flags = fs:GetFont()
    btn.__pui_clockFont = {
      font = font,
      size = size,
      flags = flags,
    }
  end

  local configuredSize = tonumber(db and db.clockFontSize) or 0
  if configuredSize > 0 then
    configuredSize = math.floor(configuredSize + 0.5)
  else
    configuredSize = 0
  end

  local original = btn.__pui_clockFont
  if not original or not original.font or not original.size then
    return
  end

  local baseSize = configuredSize > 0 and configuredSize or original.size
  local appliedSize = Theme.ResolveFontSize(baseSize, "minimap")
  if btn.__pui_clockFontAppliedSize == appliedSize then
    return
  end

  ns.Theme.SetRuntimeFont(fs, original.font, appliedSize, original.flags)
  btn.__pui_clockFontAppliedSize = appliedSize
end

local function _GetMinimapAnchorFrame()
  local cluster = _G.MinimapCluster
  if cluster and not cluster:IsForbidden() then
    -- IMPORTANT:
    -- Parent the top box to MinimapCluster (same scale space as the minimap).
    -- Parenting to __pui_moverRoot can desync scale vs MinimapCluster:SetScale(),
    -- causing the top box to appear wider than the minimap.
    return cluster
  end
  return UIParent
end

local function _ResolveClockButton()
  local btn = _G.TimeManagerClockButton
  if not btn or btn:IsForbidden() then
    return nil
  end
  return btn
end

local function _EnsureClockBox()
  local parent = _GetMinimapAnchorFrame()
  local map = _G.Minimap
  if not parent or not map or map:IsForbidden() then
    return nil
  end

  if parent.__pui_clockBox and not parent.__pui_clockBox:IsForbidden() then
    return parent.__pui_clockBox
  end

  local box = CreateFrame("Frame", nil, parent)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      _G.GameTimeFrame:Click()
    end
  end)
  box.CoordsText = box:CreateFontString(nil, "OVERLAY")
  box.CoordsText:SetJustifyH("LEFT")

  parent.__pui_clockBox = box
  return box
end

local function _ClockBox_UpdateCoords(box)
  if not box or not box.CoordsText then
    return
  end

  local worldMap = _G.WorldMapFrame
  local mapID = worldMap and worldMap:IsVisible() and worldMap:GetMapID()
    or MapUtil.GetDisplayableMapForPlayer()
  local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
  if not position then
    local playerMapID = C_Map.GetBestMapForUnit("player")
    if playerMapID and playerMapID ~= mapID then
      position = C_Map.GetPlayerMapPosition(playerMapID, "player")
    end
  end

  if not position then
    if box.__pui_prevCoordX ~= nil then
      box.CoordsText:SetText("")
    end
    box.__pui_prevCoordX = nil
    box.__pui_prevCoordY = nil
    box.__pui_prevCoordDecimals = nil
    return
  end

  local showDecimals = box.__pui_coordDecimals ~= false
  local x, y = position:GetXY()
  x, y = x * 100, y * 100
  if not showDecimals then
    x, y = Round(x), Round(y)
  end

  if box.__pui_prevCoordX == x and box.__pui_prevCoordY == y and box.__pui_prevCoordDecimals == showDecimals then
    return
  end

  box.__pui_prevCoordX = x
  box.__pui_prevCoordY = y
  box.__pui_prevCoordDecimals = showDecimals
  box.CoordsText:SetFormattedText(showDecimals and "%.1f, %.1f" or "%d, %d", x, y)
end

local function _CancelClockCoordinateTicker(box)
  if not box or not box.__pui_coordTicker then
    return
  end

  box.__pui_coordTicker:Cancel()
  box.__pui_coordTicker = nil
end

function MinimapModule:RefreshCoordinateUpdates()
  local cluster = _G.MinimapCluster
  local box = cluster and cluster.__pui_clockBox
  if not box then
    return
  end

  local db = self.db.profile
  local inInstance, instanceType = IsInInstance()
  local paused = C_ChallengeMode.IsChallengeModeActive()
    or (inInstance and instanceType == "raid" and InCombatLockdown())

  if not self:IsEnabled() or not db.enabled or not db.clockBoxEnabled or not db.clockBoxShowCoords or paused then
    _CancelClockCoordinateTicker(box)
    return
  end

  if not box.__pui_coordTicker then
    box.__pui_coordTicker = C_Timer.NewTicker(1, function()
      _ClockBox_UpdateCoords(box)
    end)
  end
  _ClockBox_UpdateCoords(box)
end

local function RestoreMinimapMailLayout()
  local cluster = _G.MinimapCluster
  local indicator = cluster and cluster.IndicatorFrame
  local mail = indicator and indicator.MailFrame
  if not mail or mail:IsForbidden() then return end
  local original = mail.__pui_mailOrig
  if not original then return end

  mail.__pui_mailOrig = nil
  mail.ignoreInLayout = original.ignoreInLayout
  mail:SetFrameStrata(original.strata)
  mail:SetFrameLevel(original.level)
  if ns.Client.IsForever then
    RestoreGeometry(mail, original.geometry)
  else
    mail:SetScale(original.scale)
    RestorePoints(mail, original.points)
  end
  mail:GetParent():Layout()
end

local function ApplyClockCoordsBox(db, restore)
  local map = _G.Minimap
  if not map or map:IsForbidden() then
    return
  end

  local btn = _ResolveClockButton()
  local box
  if restore then
    box = _G.MinimapCluster.__pui_clockBox
  else
    box = _EnsureClockBox()
  end
  if not box then
    return
  end

  local enableBox = not restore and db.clockBoxEnabled
  local showCoords = db.clockBoxShowCoords and true or false
  local showClock = db.hideClock ~= true

  if not enableBox then
    RestoreMinimapMailLayout()
    _CancelClockCoordinateTicker(box)
    if restore and not box:IsShown() then return end
    box:Hide()
    box:SetScript("OnUpdate", nil)

    -- Restore clock to its original parent/anchor if we previously moved it.
    if btn and btn.__pui_clockOrig then
      local o = btn.__pui_clockOrig
      btn:SetParent(o.parent)
      btn:ClearAllPoints()
      if o.p1 then
        btn:SetPoint(o.p1, o.relTo, o.p2, o.x, o.y)
      end
      btn.__pui_clockBoxed = nil
    end

    local zoneBtn = _G.MinimapCluster.ZoneTextButton
    if zoneBtn.__pui_zoneOrig then
      local o = zoneBtn.__pui_zoneOrig
      zoneBtn:SetParent(o.parent)
      zoneBtn:ClearAllPoints()
      if o.p1 then
        zoneBtn:SetPoint(o.p1, o.relTo, o.p2, o.x, o.y)
      end
      if ns.Client.IsForever then
        zoneBtn:SetWidth(o.width)
        zoneBtn:EnableDrawLayer("BACKGROUND")
        zoneBtn.__pui_zoneOrig = nil
      end
      zoneBtn.__pui_zoneBoxed = nil
    end

    local zoneText = _G.MinimapZoneText
    if zoneText.__pui_zoneTextOrig then
      local o = zoneText.__pui_zoneTextOrig
      zoneText:SetParent(o.parent)
      zoneText:ClearAllPoints()
      if o.p1 then
        zoneText:SetPoint(o.p1, o.relTo, o.p2, o.x, o.y)
      end
      zoneText.__pui_zoneTextOrig = nil
    end

    -- Restore Tracking + Calendar if we previously boxed them.
    local cluster = _G.MinimapCluster
    local tracking = (cluster and cluster.Tracking) or nil
    local calendar = _G.GameTimeFrame

    if tracking and not (tracking.IsForbidden and tracking:IsForbidden()) and tracking.__pui_trackOrig then
      local o = tracking.__pui_trackOrig
      tracking:SetParent(o.parent)
      tracking:ClearAllPoints()
      if o.p1 then
        tracking:SetPoint(o.p1, o.relTo, o.p2, o.x, o.y)
      end
      if ns.Client.IsForever then
        tracking:SetSize(o.width, o.height)
        tracking.Button:SetScale(o.buttonScale)
        tracking:EnableDrawLayer("BACKGROUND")
        tracking.__pui_trackOrig = nil
      end
      tracking.__pui_trackBoxed = nil
    end

    if calendar and not (calendar.IsForbidden and calendar:IsForbidden()) and calendar.__pui_calOrig then
      local o = calendar.__pui_calOrig
      calendar:SetParent(o.parent)
      calendar:ClearAllPoints()
      if o.p1 then
        calendar:SetPoint(o.p1, o.relTo, o.p2, o.x, o.y)
      end
      if ns.Client.IsForever then
        calendar:SetScale(o.scale)
        calendar.__pui_calOrig = nil
      end
      calendar.__pui_calBoxed = nil
    end

    if box.__pui_trackWrap then box.__pui_trackWrap:Hide() end
    if box.__pui_calWrap then box.__pui_calWrap:Hide() end

    -- When top box is NOT enabled, do not touch clock/tracking/calendar/zone at all.
    -- But we must ensure Zone Text is visible again if we previously hid it while boxed.
    local cluster = _G.MinimapCluster
    local zbtn = (cluster and cluster.ZoneTextButton) or nil
    local zt = _G.MinimapZoneText

    if zbtn and not (zbtn.IsForbidden and zbtn:IsForbidden()) then
      zbtn:Show()
      if zbtn.SetAlpha then zbtn:SetAlpha(1) end
    end
    if zt and zt.Show then
      zt:Show()
      if zt.SetAlpha then zt:SetAlpha(1) end
    end

    _SetLastBoxHeight(0)
    return
  end

  -- Anchor OUTSIDE the minimap: box spans the minimap width and grows upward.
  box:ClearAllPoints()
  box:SetPoint("BOTTOMLEFT", map, "TOPLEFT", 0, 0)
  box:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, 0)

  -- Ensure the box renders above the minimap.
  local strata = (map.GetFrameStrata and map:GetFrameStrata()) or "MEDIUM"
  if box.SetFrameStrata then
    box:SetFrameStrata(strata)
  end
  if box.SetFrameLevel and map.GetFrameLevel then
    box:SetFrameLevel((map:GetFrameLevel() or 0) + 50)
  end

  -- Apply backdrop via Theme (border size from DB, bg color/alpha from DB).
  local edge = tonumber(db.clockBoxBorderSize) or 1
  if edge < 0 then edge = 0 end
  if edge > 16 then edge = 16 end

  Theme.SetSquareBackdrop(box, nil, edge)

  local bgFrame = box._puiBg or box
  local c = db.clockBoxBG or { 0, 0, 0, 0.55 }
  if bgFrame and bgFrame.SetBackdropColor then
    bgFrame:SetBackdropColor(c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0.55)
  end

  local pad = 2

  -- Resolve optional buttons we want inside the box.
  local cluster = _G.MinimapCluster
  local tracking = (cluster and cluster.Tracking) or nil
  local calendar = _G.GameTimeFrame
  local mail = cluster and cluster.IndicatorFrame.MailFrame

  if tracking and tracking.IsForbidden and tracking:IsForbidden() then
    tracking = nil
  end
  if calendar and calendar.IsForbidden and calendar:IsForbidden() then
    calendar = nil
  end
  if mail and mail.IsForbidden and mail:IsForbidden() then
    mail = nil
  end

  local showTracking = tracking and db.hideTracking ~= true
  local showCalendar = calendar and db.hideCalendar ~= true

  -- Coords FS (top-right).
  local coordsFS = box.CoordsText
  if coordsFS then
    coordsFS:ClearAllPoints()
    coordsFS:SetPoint("TOPRIGHT", box, "TOPRIGHT", -pad, -pad)
    if coordsFS.SetJustifyH then
      coordsFS:SetJustifyH("RIGHT")
    end
  end

  if coordsFS and coordsFS.SetFont then
    local f, s, fl = nil, nil, nil

    if btn and btn.__pui_clockFS and btn.__pui_clockFS.GetFont then
      f, s, fl = ns.Theme.GetRuntimeFont(btn.__pui_clockFS)
    end

    if (not f or not s) and _G.GameFontNormalSmall and _G.GameFontNormalSmall.GetFont then
      f, s, fl = _G.GameFontNormalSmall:GetFont()
    end

    if f and s then
      local want = tonumber(db.clockBoxCoordFontSize) or 12
      if want < 8 then want = 8 end
      if want > 20 then want = 20 end
      local appliedSize = Theme.ResolveFontSize(want, "minimap")
      ns.Theme.SetRuntimeFont(coordsFS, f, math.floor(appliedSize + 0.5), fl)
    end
  end

  if coordsFS then
    if showCoords then
      coordsFS:Show()
    else
      coordsFS:Hide()
    end
  end

  -- Normalize small button sizing for Tracking/Calendar.
  local _btnFontSize = nil
  if btn and btn.__pui_clockFS and btn.__pui_clockFS.GetFont then
    local _, s = btn.__pui_clockFS:GetFont()
    _btnFontSize = tonumber(s)
  end
  local iconSizeBase = math.max(12, ((_btnFontSize or 12) + 4))
  if iconSizeBase > 18 then
    iconSizeBase = 18
  end
  local iconSize = Pixel.Round(iconSizeBase)

  -- Wrappers to give BOTH Tracking and Calendar consistent Theme borders.
  if not box.__pui_trackWrap or box.__pui_trackWrap:IsForbidden() then
    box.__pui_trackWrap = CreateFrame("Frame", nil, box)
    box.__pui_trackWrap:EnableMouse(false)
  end
  if not box.__pui_calWrap or box.__pui_calWrap:IsForbidden() then
    box.__pui_calWrap = CreateFrame("Frame", nil, box)
    box.__pui_calWrap:EnableMouse(false)
  end

  Theme.SetSquareBackdrop(box.__pui_trackWrap, nil, 1)
  Theme.SetSquareBackdrop(box.__pui_calWrap, nil, 1)

  -- Tracking: top-left (inside a themed wrapper so it matches Calendar).
  if tracking then
    local wrap = box.__pui_trackWrap
    wrap:ClearAllPoints()
    wrap:SetPoint("TOPLEFT", box, "TOPLEFT", pad, -pad)
    wrap:SetSize(iconSize, iconSize)

    if not tracking.__pui_trackOrig then
      local p1, relTo, p2, x, y = tracking:GetPoint(1)
      tracking.__pui_trackOrig = {
        parent = tracking:GetParent(),
        p1 = p1, relTo = relTo, p2 = p2, x = x, y = y,
      }
      if ns.Client.IsForever then
        local original = tracking.__pui_trackOrig
        original.width, original.height = tracking:GetSize()
        original.buttonScale = tracking.Button:GetScale()
      end
    end

    tracking:SetParent(wrap)
    tracking:ClearAllPoints()
    tracking:SetPoint("CENTER", wrap, "CENTER", 0, 0)
    tracking.__pui_trackBoxed = true
    if tracking.SetSize then
      tracking:SetSize(iconSize, iconSize)
    end
    if ns.Client.IsForever then
      tracking:DisableDrawLayer("BACKGROUND")
      tracking.Button:SetScale(iconSize / tracking.Button:GetWidth())
    elseif tracking.Icon and tracking.Icon.SetAllPoints then
      tracking.Icon:SetAllPoints(tracking)
    end

    if showTracking then
      wrap:Show()
      tracking:Show()
    else
      tracking:Hide()
      wrap:Hide()
    end
  elseif box.__pui_trackWrap then
    box.__pui_trackWrap:Hide()
  end

  -- Calendar: next to tracking (inside a themed wrapper so it matches Tracking).
  if calendar then
    local wrap = box.__pui_calWrap
    wrap:ClearAllPoints()

    if tracking and showTracking and box.__pui_trackWrap and box.__pui_trackWrap:IsShown() then
      wrap:SetPoint("LEFT", box.__pui_trackWrap, "RIGHT", pad, 0)
    else
      wrap:SetPoint("TOPLEFT", box, "TOPLEFT", pad, -pad)
    end

    wrap:SetSize(iconSize, iconSize)

    if not calendar.__pui_calOrig then
      local p1, relTo, p2, x, y = calendar:GetPoint(1)
      calendar.__pui_calOrig = {
        parent = calendar:GetParent(),
        p1 = p1, relTo = relTo, p2 = p2, x = x, y = y,
        scale = ns.Client.IsForever and calendar:GetScale() or nil,
      }
    end

    calendar:SetParent(wrap)
    calendar:ClearAllPoints()
    calendar:SetPoint("CENTER", wrap, "CENTER", 0, 0)
    calendar.__pui_calBoxed = true

    if ns.Client.IsForever then
      calendar:SetScale(iconSize / calendar:GetWidth())
    else
      if calendar.SetSize then
        calendar:SetSize(iconSize, iconSize)
      end

      local nt = calendar.GetNormalTexture and calendar:GetNormalTexture()
      if nt and nt.SetAllPoints then
        nt:SetAllPoints(calendar)
      end
      local pt = calendar.GetPushedTexture and calendar:GetPushedTexture()
      if pt and pt.SetAllPoints then
        pt:SetAllPoints(calendar)
      end
      local ht = calendar.GetHighlightTexture and calendar:GetHighlightTexture()
      if ht and ht.SetAllPoints then
        ht:SetAllPoints(calendar)
      end
    end

    if showCalendar then
      wrap:Show()
      calendar:Show()
    else
      calendar:Hide()
      wrap:Hide()
    end
  elseif box.__pui_calWrap then
    box.__pui_calWrap:Hide()
  end

  if mail then
    if not mail.__pui_mailOrig then
      local original = {
        strata = mail:GetFrameStrata(),
        level = mail:GetFrameLevel(),
        ignoreInLayout = mail.ignoreInLayout,
      }
      if ns.Client.IsForever then
        original.geometry = CaptureGeometry(mail)
      else
        original.points = CapturePoints(mail)
        original.scale = mail:GetScale()
      end
      mail.__pui_mailOrig = original
      -- The native mail update lays out the indicator row after setting visibility.
      local indicator = mail:GetParent()
      indicator:MarkIgnoreInLayout(mail)
      if not ns.Client.IsForever then indicator:Layout() end
    end

    mail:ClearAllPoints()
    mail:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", pad, pad)
    mail:SetFrameStrata(box:GetFrameStrata())
    mail:SetFrameLevel(box:GetFrameLevel() + 20)
    mail:SetScale(iconSize / mail:GetWidth())
  end

  do
    local zoneBtn = _G.MinimapCluster.ZoneTextButton
    local zoneFS = _G.MinimapZoneText

    if not zoneBtn.__pui_zoneOrig then
      local p1, relTo, p2, x, y = zoneBtn:GetPoint(1)
      zoneBtn.__pui_zoneOrig = {
        parent = zoneBtn:GetParent(),
        p1 = p1, relTo = relTo, p2 = p2, x = x, y = y,
        width = ns.Client.IsForever and zoneBtn:GetWidth() or nil,
      }
    end

    if not zoneFS.__pui_zoneTextOrig then
      local p1, relTo, p2, x, y = zoneFS:GetPoint(1)
      zoneFS.__pui_zoneTextOrig = {
        parent = zoneFS:GetParent(),
        p1 = p1, relTo = relTo, p2 = p2, x = x, y = y,
      }
    end

    zoneBtn:SetParent(box)
    zoneBtn:ClearAllPoints()
    zoneBtn:SetPoint("BOTTOM", box, "BOTTOM", 0, pad)
    zoneBtn:SetWidth(box:GetWidth() or 1)
    if ns.Client.IsForever then
      zoneBtn:DisableDrawLayer("BACKGROUND")
    end

    zoneFS:SetParent(box)
    zoneFS:ClearAllPoints()
    zoneFS:SetPoint("BOTTOM", box, "BOTTOM", 0, pad)
    zoneFS:SetJustifyH("CENTER")
    zoneFS:SetWidth(math.max(1, box:GetWidth() - (pad * 2)))
    zoneFS:SetWordWrap(false)
    zoneFS:SetMaxLines(1)
    box.__pui_zoneFS = zoneFS

    if btn and btn.__pui_clockFS then
      local f, s, fl = ns.Theme.GetRuntimeFont(btn.__pui_clockFS)
      if f and s then
        local want = tonumber(db.zoneTextFontSize) or 14
        if want < 8 then want = 8 end
        if want > 32 then want = 32 end
        local appliedSize = Theme.ResolveFontSize(want, "minimap")
        ns.Theme.SetRuntimeFont(zoneFS, f, math.floor(appliedSize + 0.5), fl)
      end

      local r, g, b, a = btn.__pui_clockFS:GetTextColor()
      zoneFS:SetTextColor(r or 1, g or 1, b or 1, a or 1)
    end

    if db.hideZoneText == true then
      zoneFS:Hide()
      zoneBtn:Hide()
    else
      zoneFS:Show()
      zoneFS:SetAlpha(1)
      zoneBtn:Show()
      zoneBtn:SetAlpha(1)
    end
  end

  -- Clock: after tracking/calendar, and before coords (or right aligned if coords hidden).
  if btn then

    if not btn.__pui_clockOrig then
      local p1, relTo, p2, x, y = btn:GetPoint(1)
      btn.__pui_clockOrig = {
        parent = btn:GetParent(),
        p1 = p1, relTo = relTo, p2 = p2, x = x, y = y,
      }
    end

    btn:SetParent(box)
    btn:ClearAllPoints()

    -- Clock: centered at the top of the box.
    btn:SetPoint("TOP", box, "TOP", 0, -pad)


    -- Anchor clock text to TOP with 2px padding (prevents "centered text" height assumptions).
    if btn.__pui_clockFS and btn.__pui_clockFS.ClearAllPoints and btn.__pui_clockFS.SetPoint then
      btn.__pui_clockFS:ClearAllPoints()
      btn.__pui_clockFS:SetPoint("TOP", btn, "TOP", 0, 0)
      if btn.__pui_clockFS.SetJustifyH then
        btn.__pui_clockFS:SetJustifyH("CENTER")
      end
    end

    -- Ensure the clock button itself is tall enough for the chosen font size.
    if btn.__pui_clockFS and btn.__pui_clockFS.GetStringHeight and btn.SetHeight then
      local th = btn.__pui_clockFS:GetStringHeight() or 0
      btn:SetHeight(math.ceil(th + 0.5))
    end

    if showClock then
      btn:Show()
    else
      btn:Hide()
    end
  end


  local h = tonumber(db.clockBoxHeight) or 0
  if h <= 0 then
    local thClock = 0
    local thZone = 0

    if btn and btn.__pui_clockFS and btn.__pui_clockFS.GetStringHeight then
      thClock = btn.__pui_clockFS:GetStringHeight() or 0
    end

    if not db.zoneTextAtBottom then
      local zfs = box.__pui_zoneFS
      if zfs and zfs.GetStringHeight then
        thZone = zfs:GetStringHeight() or 0
      end
    end

    h = math.ceil((thClock + thZone) + 6)
  end
  box:SetHeight(h)
  _SetLastBoxHeight(h)
  _SyncMinimapCompositeBounds(db)

  box:SetScript("OnUpdate", nil)
  box.__pui_coordDecimals = db.clockBoxCoordDecimals ~= false
  MinimapModule:RefreshCoordinateUpdates()

  box:Show()
end

local function ApplyAddonCompartmentVisibility(enabled)
  local compartment = _G.AddonCompartmentFrame
  if not compartment or compartment:IsForbidden() then
    return
  end

  if enabled then
    if not compartment.__pui_hideHooked then
      compartment.__pui_hideHooked = true
      compartment:HookScript("OnShow", function(self)
        if MinimapModule:IsEnabled() and MinimapModule.db.profile.enabled then
          self:Hide()
        end
      end)
    end
    compartment:Hide()
  elseif compartment.__pui_hideHooked then
    compartment:UpdateDisplay()
  end
end

local bottomZoneLayout

local function ApplyBottomZoneFont(zoneText, db)
  local font = ns.LSM:Fetch("font", Theme.GetFont(), true)
  local size = math.floor(Theme.ResolveFontSize(db.zoneTextFontSize, "minimap") + 0.5)
  -- Clear the runtime font registration so the global Slug refresh skips this label.
  Theme.RestoreRuntimeFont(zoneText, font, size, "")
  zoneText:SetHeight(size + 2)
end

local function RestoreBottomZoneText()
  local layout = bottomZoneLayout
  if not layout then return end
  bottomZoneLayout = nil

  local zoneText = _G.MinimapZoneText
  zoneText:SetParent(layout.parent)
  zoneText:SetSize(layout.width, layout.height)
  RestorePoints(zoneText, layout.points)
  Theme.RestoreRuntimeFont(zoneText, unpack(layout.font, 1, 3))
  zoneText:SetJustifyH(layout.justify)
  zoneText:SetWordWrap(layout.wrap)
  zoneText:SetMaxLines(layout.lines)
  zoneText:SetShadowOffset(unpack(layout.shadow))
  zoneText:SetShown(layout.textShown)
  _G.MinimapCluster.ZoneTextButton:SetShown(layout.buttonShown)
end

local function ApplyBottomZoneText(map, db)
  if not db.zoneTextAtBottom then return end

  local zoneButton = _G.MinimapCluster.ZoneTextButton
  local zoneText = _G.MinimapZoneText
  bottomZoneLayout = {
    parent = zoneText:GetParent(),
    points = CapturePoints(zoneText),
    width = zoneText:GetWidth(),
    height = zoneText:GetHeight(),
    font = { zoneText:GetFont() },
    justify = zoneText:GetJustifyH(),
    wrap = zoneText:CanWordWrap(),
    lines = zoneText:GetMaxLines(),
    shadow = { zoneText:GetShadowOffset() },
    textShown = zoneText:IsShown(),
    buttonShown = zoneButton:IsShown(),
  }

  zoneText:SetParent(map)
  zoneButton:Hide()
  zoneText:ClearAllPoints()
  zoneText:SetPoint("BOTTOM", map, "BOTTOM", 0, 4)
  zoneText:SetWidth(math.max(1, map:GetWidth() - 12))
  zoneText:SetJustifyH("CENTER")
  zoneText:SetWordWrap(false)
  zoneText:SetMaxLines(1)
  zoneText:SetShadowOffset(0, 0)
  ApplyBottomZoneFont(zoneText, db)
  zoneText:SetShown(not db.hideZoneText)
end

local function ApplyMinimapElementHides(db)
  RestoreBottomZoneText()
  ApplyAddonCompartmentVisibility(true)

  local cluster = _G.MinimapCluster
  local boxOn = (db and db.clockBoxEnabled) and true or false

  -- BorderTop is mutually exclusive with our top box:
  -- - box enabled: hide BorderTop
  -- - box disabled: show BorderTop (default behavior)
  if cluster and not cluster:IsForbidden() and cluster.BorderTop then
    local bt = cluster.BorderTop
    local map = _G.Minimap

    if boxOn then
      bt:Hide()
    else
      bt:SetShown(db.hideBorderTop ~= true)

      -- Force it to be above the minimap visually.
      if map and not map:IsForbidden() then
        bt:SetParent(map)
        bt:ClearAllPoints()
        bt:SetPoint("BOTTOMLEFT", map, "TOPLEFT", 0, 0)
        bt:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, 0)

        local strata = (map.GetFrameStrata and map:GetFrameStrata()) or "MEDIUM"
        if bt.SetFrameStrata then
          bt:SetFrameStrata(strata)
        end
        if bt.SetFrameLevel and map.GetFrameLevel then
          bt:SetFrameLevel((map:GetFrameLevel() or 0) + 60)
        end
      end
    end
  end

  if cluster and not cluster:IsForbidden() and cluster.InstanceDifficulty then
    if db.hideInstanceDifficulty then
      cluster.InstanceDifficulty:Hide()
    else
      cluster.InstanceDifficulty:Show()
      ApplyMinimapInstanceDifficultyPosition(db)
    end
  end

  if not boxOn then
    ApplyClockCoordsBox(db)
    if cluster and not cluster:IsForbidden() and cluster.Tracking then
      cluster.Tracking:SetShown(db.hideTracking ~= true)
    end
    if _G.GameTimeFrame then _G.GameTimeFrame:SetShown(db.hideCalendar ~= true) end
    local clock = _ResolveClockButton()
    if clock then clock:SetShown(db.hideClock ~= true) end
    ApplyExpansionLandingButton(db)
    return
  end

  -- Top box enabled: apply our custom box behavior.
  if cluster and not cluster:IsForbidden() then
    if cluster.Tracking then
      cluster.Tracking:SetShown(db.hideTracking ~= true)
    end
  end

  ApplyMinimapClockFont(db)
  ApplyClockCoordsBox(db)

  if _G.GameTimeFrame then
    _G.GameTimeFrame:SetShown(db.hideCalendar ~= true)
  end

  ApplyExpansionLandingButton(db)

  do
    local zt = _G.MinimapZoneText
    local zbtn = (cluster and cluster.ZoneTextButton) or nil

    if db.hideZoneText then
      if zt then zt:Hide() end
      if zbtn then zbtn:Hide() end
    else
      if zbtn then
        zbtn:Show()
        if zbtn.SetAlpha then zbtn:SetAlpha(1) end

        local map = _G.Minimap
        if map and map.GetFrameLevel and zbtn.SetFrameLevel then
          zbtn:SetFrameLevel((map:GetFrameLevel() or 0) + 50)
        end
        if map and map.GetFrameStrata and zbtn.SetFrameStrata then
          zbtn:SetFrameStrata(map:GetFrameStrata() or "LOW")
        end
      end

      if zt then
        zt:Show()
        if zt.SetAlpha then zt:SetAlpha(1) end
      end
    end
  end

end


local dayNightBlizzardLayout
local dayNightScaleHooked
local dayNightMoverKey = "MinimapDayNight"

local function ApplyDayNightPosition(indicator, db)
  indicator:ClearAllPoints()
  indicator:SetPoint("TOPRIGHT", _G.Minimap, "TOPRIGHT", db.dayNightX, db.dayNightY)
end

local function UpdateDayNightPosition(enabled)
  local cluster = _G.MinimapCluster
  local indicator = cluster and cluster.DielFrame
  if not indicator or indicator:IsForbidden() then
    return
  end

  if enabled then
    if not dayNightBlizzardLayout then
      dayNightBlizzardLayout = {
        anchor = { indicator:GetPoint(1) },
        strata = indicator:GetFrameStrata(),
        level = indicator:GetFrameLevel(),
      }
    end

    local map = _G.Minimap
    local box = cluster.__pui_clockBox
    local level = math.max(map:GetFrameLevel(), cluster.__pui_mmBorder:GetFrameLevel())
    if box and box:IsShown() then
      level = math.max(level, box:GetFrameLevel())
    end
    indicator:SetFrameStrata(map:GetFrameStrata())
    indicator:SetFrameLevel(level + 1)
    if not dayNightScaleHooked then
      dayNightScaleHooked = true
      hooksecurefunc(cluster, "SetEditModeScale", function()
        if dayNightBlizzardLayout then
          dayNightBlizzardLayout.anchor = { indicator:GetPoint(1) }
          ApplyDayNightPosition(indicator, MinimapModule.db.profile)
          FrameUtil:RefreshGhostMover(dayNightMoverKey)
        end
      end)
    end
    ApplyDayNightPosition(indicator, MinimapModule.db.profile)
  elseif dayNightBlizzardLayout then
    indicator:ClearAllPoints()
    indicator:SetPoint(unpack(dayNightBlizzardLayout.anchor, 1, 5))
    indicator:SetFrameStrata(dayNightBlizzardLayout.strata)
    indicator:SetFrameLevel(dayNightBlizzardLayout.level)
    dayNightBlizzardLayout = nil
  end

  FrameUtil:RefreshGhostMover(dayNightMoverKey)
end

local clusterMouseState
local clusterMouseAfterCombat

local function SetMinimapClusterMousePassthrough(cluster, passthrough)
  if clusterMouseAfterCombat then
    clusterMouseAfterCombat:Unregister()
    clusterMouseAfterCombat = nil
  end
  if passthrough == (clusterMouseState ~= nil) or not cluster or cluster:IsForbidden() then
    return
  end

  if InCombatLockdown() then
    clusterMouseAfterCombat = EventRegistry:RegisterFrameEventAndCallbackWithHandle("PLAYER_REGEN_ENABLED", function()
      SetMinimapClusterMousePassthrough(cluster, passthrough)
    end)
    return
  end

  if passthrough then
    clusterMouseState = {
      clicks = cluster:IsMouseClickEnabled(),
      motion = cluster:IsMouseMotionEnabled(),
    }
    -- The cluster refits its children on show and can cover world space.
    cluster:EnableMouse(false)
  else
    cluster:SetMouseClickEnabled(clusterMouseState.clicks)
    cluster:SetMouseMotionEnabled(clusterMouseState.motion)
    clusterMouseState = nil
  end
end

local function ApplySquareMask(db)
  local map = _G.Minimap
  if not map or map:IsForbidden() then
    return
  end

  local cluster = _G.MinimapCluster

  if ns.Client.IsForever then
    if not foreverLayout or InCombatLockdown() then
      QueueForeverLayout(true)
      return
    end
    foreverLayoutWanted = true
  end

  -- Square mask (must be on the real Minimap)
  map:SetMaskTexture("Interface\\Buttons\\WHITE8X8")
  map:SetHitRectInsets(0, 0, 0, 0)


  -- Optional size tweak
  local size = db.size or 200

  -- Resize the visible container (Cluster) AND the real Minimap.
  if cluster and not cluster:IsForbidden() then
    if MinimapModule:IsEnabled() then
      SetMinimapClusterMousePassthrough(cluster, true)
    end
    -- Cluster is layout-driven. The most stable way to make *all attached widgets*
    -- move with the minimap is to keep a base size and scale the whole cluster.
    local base = cluster.__pui_baseSize
    if not base then
      local natural = 0

      -- Try to match the natural Blizzard top row width so Tracking + BorderTop + Calendar line up with the map.
      if cluster.BorderTop and cluster.BorderTop.GetWidth then
        natural = tonumber(cluster.BorderTop:GetWidth()) or 0
      end

      local tw = 0
      if cluster.Tracking and cluster.Tracking.GetWidth then
        tw = tonumber(cluster.Tracking:GetWidth()) or 0
      end

      local cw = 0
      local cal = _G.GameTimeFrame
      if cal and not (cal.IsForbidden and cal:IsForbidden()) and cal.GetWidth then
        cw = tonumber(cal:GetWidth()) or 0
      end

      if (tw > 0) and (cw > 0) then
        -- Add a small cushion so the two buttons don't feel squeezed.
        natural = math.max(natural, tw + cw + 8)
      end

      base = math.floor(math.max((map:GetWidth() or 200), natural, 200) + 0.5)
      if base <= 0 then base = 200 end
      cluster.__pui_baseSize = base
    end

    local scale = (tonumber(size) or base) / base
    if scale <= 0 then scale = 1 end

    cluster:SetScale(scale)
    if foreverLayout then foreverHolder:SetScale(scale) end
    cluster.__pui_effectiveSize = tonumber(size) or base

    _SyncMinimapCompositeBounds(db)
  else
    map:SetSize(size, size)
  end




  -- Hide round Blizzard art so it does not clash with the square map
  _G.MinimapBackdrop:Hide()
  _G.MinimapCompassTexture:Hide()

  -- Hybrid minimap (world map overlay) also needs a square mask
  local HybridMinimap = _G.HybridMinimap
  if HybridMinimap and HybridMinimap.MapCanvas and HybridMinimap.CircleMask then
    HybridMinimap.CircleMask:SetTexture("Interface\\Buttons\\WHITE8X8")
    HybridMinimap.MapCanvas:SetUseMaskTexture(true)
  end

  -- Minimap border (same border sizing as the top box).
  do
    local edge = tonumber(db and db.clockBoxBorderSize) or 1
    if edge < 0 then edge = 0 end
    if edge > 16 then edge = 16 end

    local cluster = _G.MinimapCluster
    local map = _G.Minimap
    if cluster and map and not cluster:IsForbidden() and not map:IsForbidden() then
      local b = cluster.__pui_mmBorder
      if not b then
        -- The Forever border follows the rendered map's visibility.
        b = CreateFrame("Frame", nil, ns.Client.IsForever and map or cluster)
        b.__puiUseTextureBackdrop = ns.Client.IsForever
        cluster.__pui_mmBorder = b
      end
      b:SetFrameStrata((map.GetFrameStrata and map:GetFrameStrata()) or "MEDIUM")
      if b.SetFrameLevel and map.GetFrameLevel then
        b:SetFrameLevel((map:GetFrameLevel() or 0) + 40)
      end

      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", map, "TOPLEFT", 0, 0)
      b:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", 0, 0)

      Theme.SetSquareBackdrop(b, {
        bg = { 0, 0, 0, 0 },
        border = Theme.GetColors().border,
      }, edge)
      b:Show()
    end
  end

  ApplyMinimapElementHides(db)
  ApplyBottomZoneText(map, db)
  UpdateDayNightPosition(true)
end


-- Simple global override so other addons know we are square
local OriginalGetMinimapShape = _G.GetMinimapShape
local function PleebUI_GetMinimapShape()
  return "SQUARE"
end

local function GetMinimapMoverGeometry(minimapCluster)
  local left = minimapCluster:GetLeft()
  local right = minimapCluster:GetRight()
  local top = minimapCluster:GetTop()
  local bottom = minimapCluster:GetBottom()

  if left and right and top and bottom then
    local scale = minimapCluster:GetScale() or 1
    local uiLeft = UIParent:GetLeft() or 0
    local uiBottom = UIParent:GetBottom() or 0
    return
      (right - left) * scale,
      (top - bottom) * scale,
      (left * scale) - uiLeft,
      (bottom * scale) - uiBottom
  end

  local width, height = minimapCluster:GetSize()
  return width, height
end

local function RegisterDayNightMover(minimapMover)
  if not dayNightBlizzardLayout then
    return
  end

  local cluster = _G.MinimapCluster
  local indicator = cluster.DielFrame
  local map = _G.Minimap
  local function IsAvailable()
    return dayNightBlizzardLayout ~= nil
  end

  FrameUtil:EnsureGhostMover(dayNightMoverKey, {
    label = "Day/night indicator",
    moduleKey = "minimap",
    moduleLabel = "Minimap",
    optionsString = "Minimap",
    liveFrame = indicator,
    isAvailable = IsAvailable,
    smartSnap = { family = "positionOnly", isRuntimeActive = IsAvailable },
    getSize = function()
      local scale = indicator:GetEffectiveScale() / UIParent:GetEffectiveScale()
      return indicator:GetWidth() * scale, indicator:GetHeight() * scale
    end,
    getPoint = function()
      return "TOPRIGHT", indicator, "TOPRIGHT", 0, 0
    end,
    shouldShow = function()
      return IsAvailable() and ns.Flags.IsEditing == true
    end,
    savePosition = function(mover)
      local right, top = mover:GetRight(), mover:GetTop()
      local mapRight, mapTop = map:GetRight(), map:GetTop()
      if not (right and top and mapRight and mapTop) then
        return
      end

      local uiScale = UIParent:GetEffectiveScale()
      local mapScale = map:GetEffectiveScale() / uiScale
      mapRight, mapTop = mapRight * mapScale, mapTop * mapScale

      -- The map mover can reach its new position before the live map in a group drag.
      if minimapMover:IsShown() then
        local _, _, left, bottom = GetMinimapMoverGeometry(foreverLayout and foreverHolder or cluster)
        local moverLeft, moverBottom = minimapMover:GetLeft(), minimapMover:GetBottom()
        if left and bottom and moverLeft and moverBottom then
          mapRight = mapRight + moverLeft - left - (UIParent:GetLeft() or 0)
          mapTop = mapTop + moverBottom - bottom - (UIParent:GetBottom() or 0)
        end
      end

      local scale = indicator:GetEffectiveScale() / uiScale
      local db = MinimapModule.db.profile
      db.dayNightX = (right - mapRight) / scale
      db.dayNightY = (top - mapTop) / scale
      ApplyDayNightPosition(indicator, db)
    end,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(dayNightMoverKey)
    end,
    resetPosition = function()
      local db = MinimapModule.db.profile
      db.dayNightX, db.dayNightY = -4, -4
      ApplyDayNightPosition(indicator, db)
      FrameUtil:RefreshGhostMover(dayNightMoverKey)
    end,
  })
end

RegisterMinimapMover = function()
  if ns.Client.IsForever and not foreverLayout then return end
  local mm = foreverLayout and foreverHolder or _G.MinimapCluster
  if mm:IsForbidden() then
    return
  end

  local function GetDB()
    return MinimapModule.db.profile
  end

  local function SavePosition(mover)
    local db = GetDB()
    local scale = mm:GetScale() or 1
    db.x = Pixel.Round(((mover:GetRight() or UIParent:GetRight()) - UIParent:GetRight()) / scale)
    db.y = Pixel.Round(((mover:GetTop() or UIParent:GetTop()) - UIParent:GetTop()) / scale)
    ApplyMinimapAnchor(db)
  end

  local minimapMover = FrameUtil:EnsureGhostMover("Minimap", {
    frameName = "PleebUI_MinimapGhostMover",
    label = "Minimap",
    moduleKey = "minimap",
    moduleLabel = "Minimap",
    liveFrame = mm,
    useOverlayDrag = true,
    smartSnap = {
      family = "positionOnly",
      isRuntimeActive = function()
        local db = GetDB()
        return MinimapModule:IsEnabled() and db.enabled ~= false
      end,
    },
    getSize = function()
      return GetMinimapMoverGeometry(mm)
    end,
    getPoint = function()
      local _, _, left, bottom = GetMinimapMoverGeometry(mm)
      if left and bottom then
        return "BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom
      end

      local db = GetDB()
      return "TOPRIGHT", UIParent, "TOPRIGHT", db.x or -20, db.y or -20
    end,
    shouldShow = function()
      local db = GetDB()
      return MinimapModule:IsEnabled()
        and db.enabled ~= false
        and ns.Flags.IsEditing == true
    end,
    savePosition = SavePosition,
    onDragStop = function()
      FrameUtil:RefreshGhostMover("Minimap")
    end,
    resetPosition = function()
      local db = GetDB()
      db.x = -20
      db.y = -20
      ApplyMinimapAnchor(db)
      FrameUtil:RefreshGhostMover("Minimap")
    end,
    optionsString = "Minimap",
    quickSettings = function()
      local db = GetDB()
      return {
        ownerKey = "Minimap",
        title = "Minimap",
        description = "Live minimap settings.",
        controls = {
          {
            type = "slider",
            label = "Size",
            min = 120,
            max = 800,
            step = 1,
            get = function()
              return tonumber(db.size) or 200
            end,
            set = function(value)
              db.size = math.floor(tonumber(value) or 200)
              ApplySquareMask(db)
              ApplyMinimapAnchor(db)
              FrameUtil:RefreshGhostMover("Minimap")
            end,
          },
          {
            type = "slider",
            label = "Border size",
            min = 0,
            max = 16,
            step = 1,
            get = function()
              return tonumber(db.clockBoxBorderSize) or 2
            end,
            set = function(value)
              db.clockBoxBorderSize = math.floor(tonumber(value) or 2)
              ApplySquareMask(db)
            end,
          },
        },
      }
    end,
  })
  RegisterDayNightMover(minimapMover)
end

if ns.Client.IsForever then
  local combatWait = CreateFrame("Frame")

  local function CaptureZoomButton(button)
    return {
      button = button,
      points = CapturePoints(button),
      level = button:GetFrameLevel(),
      mouseClicks = button:IsMouseClickEnabled(),
      mouseMotion = button:IsMouseMotionEnabled(),
    }
  end

  local function ApplyForeverLayout()
    foreverLayoutQueued = false
    if InCombatLockdown() then
      combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
      return
    end
    combatWait:UnregisterAllEvents()

    local map, cluster = _G.Minimap, _G.MinimapCluster
    if not map or not cluster or map:IsForbidden() or cluster:IsForbidden() then return end

    if not foreverLayoutWanted then
      if not foreverLayout then return end
      UpdateDayNightPosition(false)
      ApplyAddonCompartmentVisibility(false)
      RestoreBottomZoneText()
      ApplyClockCoordsBox(MinimapModule.db.profile, true)
      local previous = foreverLayout
      foreverLayout = nil
      map:SetParent(previous.parent)
      RestoreGeometry(map, previous.map)
      RestoreGeometry(cluster, previous.cluster)
      RestorePoints(map.ZoomHitArea, previous.zoomHitAreaPoints)
      for _, zoom in ipairs(previous.zoomButtons) do
        RestorePoints(zoom.button, zoom.points)
        zoom.button:SetFrameLevel(zoom.level)
        zoom.button:SetMouseClickEnabled(zoom.mouseClicks)
        zoom.button:SetMouseMotionEnabled(zoom.mouseMotion)
      end
      if previous.header then
        local header = cluster.BorderTop
        header:SetParent(previous.header.parent)
        RestoreGeometry(header, previous.header.geometry)
        header:SetFrameStrata(previous.header.strata)
        header:SetFrameLevel(previous.header.level)
        header:SetShown(previous.header.shown)
      end
      map:SetHitRectInsets(unpack(previous.hitInsets))
      foreverHolder:Hide()
      cluster.__pui_baseSize = nil
      cluster.__pui_effectiveSize = nil
      if cluster.__pui_mmBorder then cluster.__pui_mmBorder:Hide() end
      MinimapBackdrop:SetShown(previous.backdropShown)
      MinimapCompassTexture:SetShown(previous.compassShown)
      cluster:UpdateMinimapConfig()
      SetMinimapClusterMousePassthrough(cluster, false)
      if _G.GetMinimapShape == PleebUI_GetMinimapShape then
        _G.GetMinimapShape = OriginalGetMinimapShape
      end
      FrameUtil:RefreshGhostMover("Minimap")
      return
    end

    if not foreverLayout then
      if not foreverHolder then
        foreverHolder = CreateFrame("Frame", nil, UIParent)
        cluster:HookScript("OnShow", function()
          if foreverLayout then foreverHolder:Show() end
        end)
        cluster:HookScript("OnHide", function()
          if foreverLayout then foreverHolder:Hide() end
        end)
        hooksecurefunc(cluster, "UpdateMinimapConfig", function()
          if foreverLayout then map:SetMaskTexture("Interface\\Buttons\\WHITE8X8") end
        end)
      end

      foreverLayout = {
        parent = map:GetParent(),
        map = CaptureGeometry(map),
        cluster = CaptureGeometry(cluster),
        hitInsets = { map:GetHitRectInsets() },
        backdropShown = MinimapBackdrop:IsShown(),
        compassShown = MinimapCompassTexture:IsShown(),
        zoomHitAreaPoints = CapturePoints(map.ZoomHitArea),
        zoomButtons = { CaptureZoomButton(map.ZoomIn), CaptureZoomButton(map.ZoomOut) },
      }
      local header = cluster.BorderTop
      if header then
        foreverLayout.header = {
          parent = header:GetParent(),
          geometry = CaptureGeometry(header),
          strata = header:GetFrameStrata(),
          level = header:GetFrameLevel(),
          shown = header:IsShown(),
        }
      end
      map:SetParent(foreverHolder)
      map:SetScale(1)
      map:ClearAllPoints()
      map:SetPoint("BOTTOM", foreverHolder, "BOTTOM", 0, 0)

      local zoomLevel = map:GetFrameLevel() + 10
      local zoomIn, zoomOut = map.ZoomIn, map.ZoomOut
      map.ZoomHitArea:ClearAllPoints()
      map.ZoomHitArea:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -2, 2)
      zoomOut:ClearAllPoints()
      zoomOut:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -4, 4)
      zoomIn:ClearAllPoints()
      zoomIn:SetPoint("BOTTOMRIGHT", zoomOut, "TOPRIGHT", 0, 3)
      for _, zoom in ipairs(foreverLayout.zoomButtons) do
        zoom.button:SetFrameLevel(zoomLevel)
        zoom.button:EnableMouse(true)
      end

      foreverHolder:SetShown(cluster:IsShown())
    end

    local db = MinimapModule.db.profile
    _G.GetMinimapShape = PleebUI_GetMinimapShape
    ApplySquareMask(db)
    ApplyMinimapAnchor(db)
    RegisterMinimapMover()
    FrameUtil:RefreshGhostMover("Minimap")
    FrameUtil.RefreshSmartSnapRuntimeLayout("Minimap")
  end

  QueueForeverLayout = function(wanted)
    foreverLayoutWanted = wanted
    if foreverLayoutQueued then return end
    foreverLayoutQueued = true
    C_Timer.After(0, ApplyForeverLayout)
  end

  combatWait:SetScript("OnEvent", function()
    combatWait:UnregisterAllEvents()
    QueueForeverLayout(foreverLayoutWanted)
  end)
end

function MinimapModule:OnEditModeChanged(enable)
  if enable and self.db.profile.enabled then
    RegisterMinimapMover()
  else
    FrameUtil:RefreshGhostMover("Minimap")
    FrameUtil:RefreshGhostMover(dayNightMoverKey)
  end
end

-- Edit Mode can re-apply Blizzard's MinimapCluster layout when exiting,
-- which resets our saved anchor. Re-apply on exit/hide.
local function HookMinimapEditModeReapply()
  if MinimapModule.__pui_editModeHooked then return end
  MinimapModule.__pui_editModeHooked = true

  local function ReapplyNextFrame()
    if not MinimapModule.db.profile.enabled then return end

    if Addon:IsBlizzardEditModeActive() then
      return
    end

    C_Timer.After(0, function()
      if Addon:IsBlizzardEditModeActive() then
        return
      end

      local db = MinimapModule.db.profile
      if not db.enabled then
        return
      end

      ApplySquareMask(db)
      ApplyMinimapAnchor(db)
      FrameUtil:RefreshGhostMover("Minimap")
      FrameUtil.RefreshSmartSnapRuntimeLayout("Minimap")
    end)
  end

  EventRegistry:RegisterCallback("EditMode.Exit", function()
    ReapplyNextFrame()
  end)
end


local function StopMinimapLayout()
  local cluster = _G.MinimapCluster
  _CancelClockCoordinateTicker(cluster and cluster.__pui_clockBox)
  if ns.Client.IsForever then
    QueueForeverLayout(false)
  else
    SetMinimapClusterMousePassthrough(cluster, false)
    RestoreBottomZoneText()
    RestoreMinimapMailLayout()
    UpdateDayNightPosition(false)
    ApplyAddonCompartmentVisibility(false)
  end
end

function MinimapModule:RefreshFromOptions(flags)
  local db = self.db.profile

  ns.MinimapData.Initialize()

  if not db.enabled then
    StopMinimapLayout()
    return
  end

  ApplySquareMask(db)
  ApplyMinimapAnchor(db)
  RegisterMinimapMover()
end

function MinimapModule:RefreshFonts()
  local db = self.db.profile
  if not db.enabled then
    return
  end

  ApplyMinimapClockFont(db)

  if bottomZoneLayout and db.zoneTextAtBottom then
    ApplyBottomZoneFont(_G.MinimapZoneText, db)
  end

  local cluster = _G.MinimapCluster
  local box = cluster and cluster.__pui_clockBox
  if not box then
    return
  end

  local btn = _ResolveClockButton()
  local sourceFontString = btn and btn.__pui_clockFS or _G.GameFontNormalSmall
  if not sourceFontString or not sourceFontString.GetFont then
    return
  end

  local fontPath, _, flags = ns.Theme.GetRuntimeFont(sourceFontString)
  if not fontPath then
    return
  end

  local coordsFS = box.CoordsText
  if coordsFS and coordsFS.SetFont then
    local baseSize = tonumber(db.clockBoxCoordFontSize) or 12
    if baseSize < 8 then baseSize = 8 end
    if baseSize > 20 then baseSize = 20 end

    ns.Theme.SetRuntimeFont(
      coordsFS,
      fontPath,
      math.floor(Theme.ResolveFontSize(baseSize, "minimap") + 0.5),
      flags or ""
    )
  end

  local zoneFS = box.__pui_zoneFS
  if not bottomZoneLayout and zoneFS and zoneFS.SetFont then
    local baseSize = tonumber(db.zoneTextFontSize) or 14
    if baseSize < 8 then baseSize = 8 end
    if baseSize > 32 then baseSize = 32 end

    ns.Theme.SetRuntimeFont(
      zoneFS,
      fontPath,
      math.floor(Theme.ResolveFontSize(baseSize, "minimap") + 0.5),
      flags or ""
    )
  end
end

function MinimapModule:OnEnable()
  ns.MinimapData.Initialize()

  self:RegisterEvent("PLAYER_MAP_CHANGED", "RefreshCoordinateUpdates")
  self:RegisterEvent("PLAYER_ENTERING_WORLD", "RefreshCoordinateUpdates")
  self:RegisterEvent("PLAYER_REGEN_DISABLED", "RefreshCoordinateUpdates")
  self:RegisterEvent("PLAYER_REGEN_ENABLED", "RefreshCoordinateUpdates")
  self:RegisterEvent("CHALLENGE_MODE_START", "RefreshCoordinateUpdates")
  self:RegisterEvent("CHALLENGE_MODE_COMPLETED", "RefreshCoordinateUpdates")
  self:RegisterEvent("CHALLENGE_MODE_RESET", "RefreshCoordinateUpdates")

  if not self.db.profile.enabled then
    return
  end

  ApplySquareMask(self.db.profile)
  ApplyMinimapAnchor(self.db.profile)
  RegisterMinimapMover()
  HookMinimapEditModeReapply()


  -- Only override once
  if not ns.Client.IsForever and _G.GetMinimapShape ~= PleebUI_GetMinimapShape then
    _G.GetMinimapShape = PleebUI_GetMinimapShape
  end

end

function MinimapModule:OnDisable()
  StopMinimapLayout()
  ns.MinimapData.SetBucketEnabled(false)
  self:UnregisterEvent("PLAYER_MAP_CHANGED")
  self:UnregisterEvent("PLAYER_ENTERING_WORLD")
  self:UnregisterEvent("PLAYER_REGEN_DISABLED")
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  self:UnregisterEvent("CHALLENGE_MODE_START")
  self:UnregisterEvent("CHALLENGE_MODE_COMPLETED")
  self:UnregisterEvent("CHALLENGE_MODE_RESET")

  if not ns.Client.IsForever and _G.GetMinimapShape == PleebUI_GetMinimapShape and OriginalGetMinimapShape then
    _G.GetMinimapShape = OriginalGetMinimapShape
  end
end


local function MinimapProvider(AddonObj)
  local provider = {}

  function provider:GetOptions()
    local db = MinimapModule.db.profile

    local function Refresh()
      AddonObj:ApplyOptionsChange("Minimap", {})
    end

    local options = {
      type = "group",
      name = "Minimap",
      order = 10,
      args = {
        general = {
          type = "group",
          name = "General",
          order = 10,
          inline = true,
          args = {
            enabled = {
              type = "toggle",
              name = "Enable PleebUI minimap",
              order = 10,
              get = function()
                return db.enabled and true or false
              end,
              set = function(_, v)
                db.enabled = not not v
                Refresh()
              end,
            },
            bucketEnabled = {
              type = "toggle",
              name = "Collect addon buttons",
              order = 20,
              get = function()
                return db.bucketEnabled ~= false
              end,
              set = function(_, v)
                db.bucketEnabled = not not v
                Refresh()
              end,
            },
            pleebUIButtonOnMinimap = {
              type = "toggle",
              name = "Anchor PleebUI button to minimap",
              desc = "Pins the PleebUI button to the bottom-left corner of the minimap instead of placing it in the addon button bucket.",
              order = 30,
              disabled = function()
                return db.enabled ~= false and db.bucketEnabled ~= false and db.pinnedAddonRows > 0
              end,
              get = function()
                return db.pleebUIButtonOnMinimap == true
                  and not (db.enabled ~= false and db.bucketEnabled ~= false and db.pinnedAddonRows > 0)
              end,
              set = function(_, v)
                db.pleebUIButtonOnMinimap = not not v
                Refresh()
              end,
            },
            size = {
              type = "range",
              name = "Minimap size",
              min = 120,
              max = 800,
              step = 1,
              order = 40,
              get = function()
                return tonumber(db.size) or 200
              end,
              set = function(_, v)
                db.size = math.floor(tonumber(v) or 200)
                Refresh()
              end,
            },
            clockBoxEnabled = {
              type = "toggle",
              name = "Show top panel",
              order = 50,
              get = function()
                return db.clockBoxEnabled and true or false
              end,
              set = function(_, v)
                db.clockBoxEnabled = not not v
                Refresh()
              end,
            },
          },
        },
        difficulty = {
          type = "group",
          name = "Difficulty icon",
          order = 20,
          inline = true,
          args = {
            hideInstanceDifficulty = {
              type = "toggle",
              name = "Hide difficulty icon",
              order = 10,
              get = function()
                return not not db.hideInstanceDifficulty
              end,
              set = function(_, v)
                db.hideInstanceDifficulty = not not v
                Refresh()
              end,
            },
            instanceDifficultyOffsetY = {
              type = "range",
              name = "Vertical offset",
              min = -40,
              max = 40,
              step = 1,
              order = 20,
              disabled = function()
                return db.hideInstanceDifficulty == true
              end,
              get = function()
                return tonumber(db.instanceDifficultyOffsetY) or 0
              end,
              set = function(_, v)
                db.instanceDifficultyOffsetY = math.floor(tonumber(v) or 0)
                Refresh()
              end,
            },
          },
        },
        topPanelText = {
          type = "group",
          name = "Top panel text",
          order = 30,
          inline = true,
          disabled = function()
            return db.clockBoxEnabled ~= true
          end,
          args = {
            clockFontSize = {
              type = "range",
              name = "Clock text size",
              desc = "Set to 0 to use Blizzard's default size.",
              min = 0,
              max = 40,
              step = 1,
              order = 10,
              get = function()
                return tonumber(db.clockFontSize) or 0
              end,
              set = function(_, v)
                db.clockFontSize = math.floor(tonumber(v) or 0)
                Refresh()
              end,
            },
            zoneTextFontSize = {
              type = "range",
              name = "Zone text size",
              min = 8,
              max = 40,
              step = 1,
              order = 20,
              get = function()
                return tonumber(db.zoneTextFontSize) or 12
              end,
              set = function(_, v)
                db.zoneTextFontSize = math.floor(tonumber(v) or 12)
                Refresh()
              end,
            },
            hideZoneText = {
              type = "toggle",
              name = "Hide zone text",
              order = 30,
              get = function()
                return db.hideZoneText and true or false
              end,
              set = function(_, v)
                db.hideZoneText = not not v
                Refresh()
              end,
            },
          },
        },
        coordinates = {
          type = "group",
          name = "Coordinates",
          order = 40,
          inline = true,
          disabled = function()
            return db.clockBoxEnabled ~= true
          end,
          args = {
            clockBoxShowCoords = {
              type = "toggle",
              name = "Show coordinates",
              order = 10,
              get = function()
                return db.clockBoxShowCoords and true or false
              end,
              set = function(_, v)
                db.clockBoxShowCoords = not not v
                Refresh()
              end,
            },
            clockBoxCoordDecimals = {
              type = "toggle",
              name = "Show decimals",
              order = 20,
              disabled = function()
                return db.clockBoxShowCoords ~= true
              end,
              get = function()
                return db.clockBoxCoordDecimals ~= false
              end,
              set = function(_, v)
                db.clockBoxCoordDecimals = not not v
                Refresh()
              end,
            },
            clockBoxCoordFontSize = {
              type = "range",
              name = "Coordinate text size",
              min = 8,
              max = 20,
              step = 1,
              order = 30,
              disabled = function()
                return db.clockBoxShowCoords ~= true
              end,
              get = function()
                return tonumber(db.clockBoxCoordFontSize) or 12
              end,
              set = function(_, v)
                db.clockBoxCoordFontSize = math.floor(tonumber(v) or 12)
                Refresh()
              end,
            },
          },
        },
        topPanelAppearance = {
          type = "group",
          name = "Top panel appearance",
          order = 50,
          inline = true,
          disabled = function()
            return db.clockBoxEnabled ~= true
          end,
          args = {
            clockBoxHeight = {
              type = "range",
              name = "Panel height",
              desc = "Set to 0 to size the panel automatically.",
              min = 0,
              max = 60,
              step = 1,
              order = 10,
              get = function()
                return tonumber(db.clockBoxHeight) or 0
              end,
              set = function(_, v)
                db.clockBoxHeight = math.floor(tonumber(v) or 0)
                Refresh()
              end,
            },
            clockBoxBorderSize = {
              type = "range",
              name = "Border size",
              min = 0,
              max = 16,
              step = 1,
              order = 20,
              get = function()
                return tonumber(db.clockBoxBorderSize) or 1
              end,
              set = function(_, v)
                db.clockBoxBorderSize = math.floor(tonumber(v) or 1)
                Refresh()
              end,
            },
            clockBoxBG = {
              type = "color",
              name = "Background color",
              order = 30,
              hasAlpha = true,
              get = function()
                local c = db.clockBoxBG or { 0, 0, 0, 0.55 }
                return c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 0.55
              end,
              set = function(_, r, g, b, a)
                db.clockBoxBG = { r, g, b, a }
                Refresh()
              end,
            },
          },
        },
      },
    }
    local source = options.args
    local function HideToggle(label, key, order)
      return {
        type = "toggle", name = label, order = order,
        get = function() return db[key] == true end,
        set = function(_, value) db[key] = value; Refresh() end,
      }
    end
    local map = source.general.args
    local buttons = {
      bucketEnabled = map.bucketEnabled,
      pleebUIButtonOnMinimap = map.pleebUIButtonOnMinimap,
      pinnedAddonRows = {
        type = "select", name = "Pinned addons", order = 25,
        desc = "Keep selected addon buttons below the minimap. Buttons that do not fit stay in the toolbox.",
        values = { [0] = "Off", [1] = "1 row", [2] = "2 rows" },
        disabled = function() return db.bucketEnabled == false or db.enabled == false end,
        get = function() return db.pinnedAddonRows end,
        set = function(_, value) db.pinnedAddonRows = value; Refresh() end,
      },
      arrangeButtons = {
        type = "toggle", name = "Arrange buttons", order = 26,
        desc = "Drag buttons between Pinned addons and the toolbox, or drag pinned buttons to change their order. You can also right-click the toolbox arrow.",
        disabled = function()
          return db.bucketEnabled == false or db.enabled == false or db.pinnedAddonRows == 0
        end,
        get = ns.MinimapData.IsArrangingButtons,
        set = function(_, value) ns.MinimapData.SetButtonArrangement(value) end,
      },
      hide = {
        type = "toggle", name = "Hide PleebUI button", order = 40,
        get = function() return db.hide == true end,
        set = function(_, value)
          ns.MinimapData.SetLauncherHidden(value)
        end,
      },
    }
    map.bucketEnabled, map.pleebUIButtonOnMinimap = nil, nil
    local panel = source.topPanelAppearance.args
    panel.clockBoxEnabled = map.clockBoxEnabled
    panel.clockBoxEnabled.order = 0
    map.clockBoxEnabled = nil
    map.clockBoxBorderSize = panel.clockBoxBorderSize
    map.clockBoxBorderSize.name = "Border thickness"
    map.clockBoxBorderSize.desc = "Border thickness for both the minimap and its top panel."
    map.clockBoxBorderSize.order = 50
    panel.clockBoxBorderSize = nil
    panel.clockBoxHeight.name = "Height"
    panel.clockBoxHeight.disabled = function() return db.clockBoxEnabled ~= true end
    panel.clockBoxBG.disabled = panel.clockBoxHeight.disabled
    map.hideBorderTop = HideToggle("Hide Blizzard top border", "hideBorderTop", 60)
    map.hideBorderTop.disabled = function() return db.clockBoxEnabled == true end
    map.hideTracking = HideToggle("Hide tracking button", "hideTracking", 70)
    map.hideCalendar = HideToggle("Hide calendar button", "hideCalendar", 80)
    for key, option in pairs(source.difficulty.args) do
      option.order = option.order + 80
      map[key] = option
    end
    map.size.name = "Size"
    local text = source.topPanelText.args
    text.clockFontSize.name, text.zoneTextFontSize.name = "Font size", "Font size"
    text.clockFontSize.order, text.zoneTextFontSize.order = 20, 20
    local clock = { hideClock = HideToggle("Hide clock", "hideClock", 10), fontSize = text.clockFontSize }
    clock.fontSize.disabled = function() return db.hideClock == true end
    local function ZoneStyleUnavailable()
      return not db.zoneTextAtBottom and not db.clockBoxEnabled
    end
    text.hideZoneText.disabled = ZoneStyleUnavailable
    text.zoneTextFontSize.disabled = function()
      return ZoneStyleUnavailable() or db.hideZoneText == true
    end
    local zone = {
      zoneTextAtBottom = {
        type = "toggle", name = "Bottom of minimap", order = 10,
        get = function() return db.zoneTextAtBottom end,
        set = function(_, value)
          db.zoneTextAtBottom = value
          Refresh()
        end,
      },
      hideZoneText = text.hideZoneText,
      fontSize = text.zoneTextFontSize,
    }
    source.coordinates.args.clockBoxCoordFontSize.name = "Font size"
    source.coordinates.order = 60
    options.arg = { puiExplicit = true }
    options.args = {
      minimap = { type = "group", name = "Minimap", inline = true, order = 10, args = map },
      buttons = { type = "group", name = "Addon buttons", inline = true, order = 20, args = buttons },
      panel = { type = "group", name = "Top panel", inline = true, order = 30, args = panel },
      clock = { type = "group", name = "Clock", inline = true, order = 40, args = clock },
      zone = { type = "group", name = "Zone", inline = true, order = 50, args = zone },
      coordinates = source.coordinates,
    }
    return options
  end

  return provider
end

  MinimapModule.OnInitialize = P:Def("MinimapModule.OnInitialize", MinimapModule.OnInitialize)
  _SetLastBoxHeight = P:Def("_SetLastBoxHeight", _SetLastBoxHeight)
  _SyncMinimapCompositeBounds = P:Def("_SyncMinimapCompositeBounds", _SyncMinimapCompositeBounds)
  ApplyMinimapInstanceDifficultyPosition = P:Def("ApplyMinimapInstanceDifficultyPosition", ApplyMinimapInstanceDifficultyPosition)
  GetExpansionLandingButton = P:Def("GetExpansionLandingButton", GetExpansionLandingButton)
  ReapplyExpansionLandingButton = P:Def("ReapplyExpansionLandingButton", ReapplyExpansionLandingButton)
  HookExpansionLandingButton = P:Def("HookExpansionLandingButton", HookExpansionLandingButton)
  StyleExpansionLandingButton = P:Def("StyleExpansionLandingButton", StyleExpansionLandingButton)
  ApplyExpansionLandingButton = P:Def("ApplyExpansionLandingButton", ApplyExpansionLandingButton)
  ApplyMinimapAnchor = P:Def("ApplyMinimapAnchor", ApplyMinimapAnchor)
  ApplyMinimapClockFont = P:Def("ApplyMinimapClockFont", ApplyMinimapClockFont)
  _GetMinimapAnchorFrame = P:Def("_GetMinimapAnchorFrame", _GetMinimapAnchorFrame)
  _ResolveClockButton = P:Def("_ResolveClockButton", _ResolveClockButton)
  _EnsureClockBox = P:Def("_EnsureClockBox", _EnsureClockBox)
  _ClockBox_UpdateCoords = P:Def("_ClockBox_UpdateCoords", _ClockBox_UpdateCoords)
  _CancelClockCoordinateTicker = P:Def("_CancelClockCoordinateTicker", _CancelClockCoordinateTicker)
  MinimapModule.RefreshCoordinateUpdates = P:Def("MinimapModule.RefreshCoordinateUpdates", MinimapModule.RefreshCoordinateUpdates)
  ApplyClockCoordsBox = P:Def("ApplyClockCoordsBox", ApplyClockCoordsBox)
  ApplyAddonCompartmentVisibility = P:Def("ApplyAddonCompartmentVisibility", ApplyAddonCompartmentVisibility)
  ApplyMinimapElementHides = P:Def("ApplyMinimapElementHides", ApplyMinimapElementHides)
  ApplySquareMask = P:Def("ApplySquareMask", ApplySquareMask)
  PleebUI_GetMinimapShape = P:Def("PleebUI_GetMinimapShape", PleebUI_GetMinimapShape)
  GetMinimapMoverGeometry = P:Def("GetMinimapMoverGeometry", GetMinimapMoverGeometry)
  RegisterMinimapMover = P:Def("RegisterMinimapMover", RegisterMinimapMover)
  MinimapModule.OnEditModeChanged = P:Def("MinimapModule.OnEditModeChanged", MinimapModule.OnEditModeChanged)
  HookMinimapEditModeReapply = P:Def("HookMinimapEditModeReapply", HookMinimapEditModeReapply)
  MinimapModule.RefreshFromOptions = P:Def("MinimapModule.RefreshFromOptions", MinimapModule.RefreshFromOptions)
  MinimapModule.RefreshFonts = P:Def("MinimapModule.RefreshFonts", MinimapModule.RefreshFonts)
  MinimapModule.OnEnable = P:Def("MinimapModule.OnEnable", MinimapModule.OnEnable)
  MinimapModule.OnDisable = P:Def("MinimapModule.OnDisable", MinimapModule.OnDisable)
  MinimapProvider = P:Def("MinimapProvider", MinimapProvider)


-- Keep the key as "Minimap" so existing movers/openOptions calls still work.
Addon:RegisterOptionsSection("Minimap", MinimapProvider, 70, "Minimap", nil, {
  preview = false,
})


