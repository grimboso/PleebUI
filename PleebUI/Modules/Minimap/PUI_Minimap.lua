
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
local layoutWanted, layoutQueued
local QueueMinimapLayout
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
  local defaults = {
    profile = {
      enabled               = true,
      size                  = 200,      -- square width/height

      -- Position is stored as TOPRIGHT offsets (20px from top-right by default).
      x                     = -20,
      y                     = -20,

      -- Minimap-attached element toggles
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
  }
  if ns.Client.IsForever then
    defaults.profile.showBiomes = true
    defaults.profile.biomeFontSize = 11
    defaults.profile.biomeNotification = true
  end
  self.db = Addon.db:RegisterNamespace("Minimap", defaults)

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
local function _SyncMinimapCompositeBounds(db)
  local cluster = _G.MinimapCluster
  local map = _G.Minimap
  local base = cluster.__pui_baseSize

  -- Reserve space for the top box in the cluster, so Blizzard Edit Mode and the mover cover it.
  local extraH = db.clockBoxEnabled and cluster.__pui_lastBoxHeight or 0

  cluster:SetSize(base, base + extraH)
  if foreverLayout then
    foreverHolder:SetSize(base, base + extraH)
    map:SetSize(base, base)
    return
  end

  local container = cluster.MinimapContainer
  container:SetSize(base, base)
  container:ClearAllPoints()

  if extraH > 0 then
    container:SetPoint("BOTTOM", cluster, "BOTTOM", 0, 0)
  else
    container:SetPoint("CENTER", cluster, "CENTER", 0, 0)
  end

  map:SetSize(base, base)
  map:ClearAllPoints()
  map:SetPoint("CENTER", container, "CENTER", 0, 0)
end

local function ApplyMinimapInstanceDifficultyPosition(db)
  local map = _G.Minimap
  local diff = _G.MinimapCluster.InstanceDifficulty

  diff:ClearAllPoints()
  diff:SetPoint("TOPRIGHT", map, "TOPRIGHT", 0, math.floor(db.instanceDifficultyOffsetY))
  diff:SetFrameStrata(map:GetFrameStrata())
  diff:SetFrameLevel(map:GetFrameLevel() + 60)
end

local ApplyExpansionLandingButton

local function ReapplyExpansionLandingButton()
  local db = MinimapModule.db.profile
  if db.enabled == false then
    return
  end

  C_Timer.After(0, function()
    ApplyExpansionLandingButton(db)
  end)
end

local function HookExpansionLandingButton(btn)
  if not btn.__pui_expansionLandingHooked then
    btn.__pui_expansionLandingHooked = true
    hooksecurefunc(btn, "UpdateIcon", ReapplyExpansionLandingButton)
  end
end

local function StyleExpansionLandingButton(btn)
  btn:SetScale(1)
  btn:SetSize(31, 31)
  btn:EnableMouse(true)
  btn:RegisterForClicks("AnyUp")
  btn:SetHitRectInsets(0, 0, 0, 0)

  local icon = btn:GetNormalTexture()
  if icon then
    icon:ClearAllPoints()
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -6)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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
  local btn = _G.ExpansionLandingPageMinimapButton

  HookExpansionLandingButton(btn)

  local x = db.pleebUIButtonOnMinimap == true and 34 or 2

  btn:SetParent(map)
  btn:ClearAllPoints()
  btn:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", x, 2)
  StyleExpansionLandingButton(btn)

  btn:SetFrameStrata(map:GetFrameStrata())
  btn:SetFrameLevel(map:GetFrameLevel() + 70)
end

local function ApplyMinimapAnchor(db)
  local cluster = _G.MinimapCluster

  if ns.Client.IsForever then
    if not foreverLayout then return end
    if InCombatLockdown() then
      QueueMinimapLayout(true)
      return
    end
  end

  local x = db.x
  local y = db.y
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
  -- Blizzard loads the clock on demand during login.
  if not btn then
    return
  end

  local fs = _G.TimeManagerClockTicker
  btn.__pui_clockFS = fs

  if not btn.__pui_clockFont then
    local font, size, flags = fs:GetFont()
    btn.__pui_clockFont = {
      font = font,
      size = size,
      flags = flags,
    }
  end

  local configuredSize = math.floor(db.clockFontSize + 0.5)
  local original = btn.__pui_clockFont
  local baseSize = configuredSize > 0 and configuredSize or original.size
  local appliedSize = Theme.ResolveFontSize(baseSize, "minimap")
  if btn.__pui_clockFontAppliedSize == appliedSize then
    return
  end

  ns.Theme.SetRuntimeFont(fs, original.font, appliedSize, original.flags)
  btn.__pui_clockFontAppliedSize = appliedSize
end

local function _EnsureClockBox()
  -- Parent to the cluster, which shares the minimap's scale. Any other parent makes the box wider than the map.
  local parent = _G.MinimapCluster
  if parent.__pui_clockBox then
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

local function ApplyHybridMinimapMask()
  -- Hybrid minimap (world map overlay) also needs a square mask
  local HybridMinimap = _G.HybridMinimap
  if HybridMinimap then
    HybridMinimap.CircleMask:SetTexture("Interface\\Buttons\\WHITE8X8")
    HybridMinimap.MapCanvas:SetUseMaskTexture(true)
  end
end

function MinimapModule:OnMinimapPlayerEvent(event)
  if event == "PLAYER_ENTERING_WORLD" and self.db.profile.enabled then
    ApplyHybridMinimapMask()
  end
  self:RefreshCoordinateUpdates()
end

function MinimapModule:RefreshCoordinateUpdates()
  local box = _G.MinimapCluster.__pui_clockBox
  if not box then
    return
  end

  local db = self.db.profile
  -- Coordinates need a repeating timer, so it never runs in keystones or raid combat.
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
  local mail = _G.MinimapCluster.IndicatorFrame.MailFrame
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

local dayNightLayout, dayNightHooked
local dayNightScale = 0.5
local panelPadding = 2

local function AnchorDayNight(indicator, box)
  indicator:SetScale(dayNightLayout.scale * dayNightScale)
  indicator:ClearAllPoints()
  local inset = panelPadding / dayNightScale
  indicator:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -inset, inset)
end

local function LayoutDayNight(cluster, box)
  local indicator = cluster.DielFrame

  if not box then
    if dayNightLayout then
      indicator:SetScale(dayNightLayout.scale)
      RestorePoints(indicator, dayNightLayout.points)
      indicator:SetFrameStrata(dayNightLayout.strata)
      indicator:SetFrameLevel(dayNightLayout.level)
      dayNightLayout = nil
    end
    return 0
  end

  if not dayNightLayout then
    dayNightLayout = {
      scale = indicator:GetScale(),
      points = CapturePoints(indicator),
      strata = indicator:GetFrameStrata(),
      level = indicator:GetFrameLevel(),
    }
  end
  if not dayNightHooked then
    dayNightHooked = true
    -- Blizzard resets both the anchor and the inverse container scale in Edit Mode.
    hooksecurefunc(cluster, "SetEditModeScale", function()
      if not dayNightLayout then return end
      dayNightLayout.scale = indicator:GetScale()
      dayNightLayout.points = CapturePoints(indicator)
      if InCombatLockdown() then
        QueueMinimapLayout(layoutWanted)
      else
        AnchorDayNight(indicator, cluster.__pui_clockBox)
      end
    end)
  end
  indicator:SetFrameStrata(box:GetFrameStrata())
  indicator:SetFrameLevel(box:GetFrameLevel() + 20)
  AnchorDayNight(indicator, box)
  return indicator:GetWidth() * dayNightScale
end

local function ApplyClockCoordsBox(db, restore)
  local map = _G.Minimap
  local cluster = _G.MinimapCluster
  local tracking = cluster.Tracking
  local calendar = _G.GameTimeFrame
  local btn = _G.TimeManagerClockButton
  local box = cluster.__pui_clockBox
  if not box then
    if restore then return end
    box = _EnsureClockBox()
  end

  local enableBox = not restore and db.clockBoxEnabled
  local showCoords = db.clockBoxShowCoords
  local showClock = not db.hideClock

  if not enableBox then
    if ns.Client.IsForever then LayoutDayNight(cluster, nil) end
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
    end

    local zoneBtn = cluster.ZoneTextButton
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
    end

    local zoneText = _G.MinimapZoneText
    if zoneText.__pui_zoneTextOrig then
      local o = zoneText.__pui_zoneTextOrig
      zoneText:SetParent(o.parent)
      zoneText:ClearAllPoints()
      if o.p1 then
        zoneText:SetPoint(o.p1, o.relTo, o.p2, o.x, o.y)
      end
      if ns.Client.IsForever then zoneText:SetWidth(o.width) end
      zoneText.__pui_zoneTextOrig = nil
    end

    -- Restore Tracking + Calendar if we previously boxed them.
    if tracking.__pui_trackOrig then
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
    end

    if calendar.__pui_calOrig then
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
    end

    if box.__pui_trackWrap then box.__pui_trackWrap:Hide() end
    if box.__pui_calWrap then box.__pui_calWrap:Hide() end

    -- When top box is NOT enabled, do not touch clock/tracking/calendar/zone at all.
    -- But we must ensure Zone Text is visible again if we previously hid it while boxed.
    zoneBtn:Show()
    zoneBtn:SetAlpha(1)
    zoneText:Show()
    zoneText:SetAlpha(1)

    cluster.__pui_lastBoxHeight = 0
    return
  end

  -- Anchor OUTSIDE the minimap: box spans the minimap width and grows upward.
  box:ClearAllPoints()
  box:SetPoint("BOTTOMLEFT", map, "TOPLEFT", 0, 0)
  box:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, 0)

  -- Ensure the box renders above the minimap.
  box:SetFrameStrata(map:GetFrameStrata())
  box:SetFrameLevel(map:GetFrameLevel() + 50)

  -- Apply backdrop via Theme (border size from DB, bg color/alpha from DB).
  Theme.SetSquareBackdrop(box, nil, math.max(0, math.min(16, db.clockBoxBorderSize)))
  box._puiBg:SetBackdropColor(unpack(db.clockBoxBG))

  local pad = panelPadding
  local mail = cluster.IndicatorFrame.MailFrame
  local showTracking = not db.hideTracking
  local showCalendar = not db.hideCalendar
  local clockFS = btn and btn.__pui_clockFS

  -- Coords FS (top-right).
  local coordsFS = box.CoordsText
  coordsFS:ClearAllPoints()
  coordsFS:SetPoint("TOPRIGHT", box, "TOPRIGHT", -pad, -pad)
  coordsFS:SetJustifyH("RIGHT")

  local coordsFont, _, coordsFlags = ns.Theme.GetRuntimeFont(clockFS or _G.GameFontNormalSmall)
  local coordsSize = math.max(8, math.min(20, db.clockBoxCoordFontSize))
  ns.Theme.SetRuntimeFont(coordsFS, coordsFont, math.floor(Theme.ResolveFontSize(coordsSize, "minimap") + 0.5), coordsFlags)
  coordsFS:SetShown(showCoords)

  -- Normalize small button sizing for Tracking/Calendar.
  local clockTextSize = 12
  if clockFS then
    clockTextSize = select(2, clockFS:GetFont())
  end
  local iconSize = Pixel.Round(math.max(12, math.min(18, clockTextSize + 4)))

  -- Wrappers to give BOTH Tracking and Calendar consistent Theme borders.
  if not box.__pui_trackWrap then
    box.__pui_trackWrap = CreateFrame("Frame", nil, box)
    box.__pui_trackWrap:EnableMouse(false)
  end
  if not box.__pui_calWrap then
    box.__pui_calWrap = CreateFrame("Frame", nil, box)
    box.__pui_calWrap:EnableMouse(false)
  end

  Theme.SetSquareBackdrop(box.__pui_trackWrap, nil, 1)
  Theme.SetSquareBackdrop(box.__pui_calWrap, nil, 1)

  -- Tracking: top-left (inside a themed wrapper so it matches Calendar).
  do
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
    tracking:SetSize(iconSize, iconSize)
    if ns.Client.IsForever then
      tracking:DisableDrawLayer("BACKGROUND")
      tracking.Button:SetScale(iconSize / tracking.Button:GetWidth())
    end

    if showTracking then
      wrap:Show()
      tracking:Show()
    else
      tracking:Hide()
      wrap:Hide()
    end
  end

  -- Calendar: next to tracking (inside a themed wrapper so it matches Tracking).
  do
    local wrap = box.__pui_calWrap
    wrap:ClearAllPoints()

    if showTracking then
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

    if ns.Client.IsForever then
      calendar:SetScale(iconSize / calendar:GetWidth())
    else
      calendar:SetSize(iconSize, iconSize)
    end

    if showCalendar then
      wrap:Show()
      calendar:Show()
    else
      calendar:Hide()
      wrap:Hide()
    end
  end

  do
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

  local textWidth
  local biomeHeight = 0
  if ns.Client.IsForever then
    local dayNightWidth = LayoutDayNight(cluster, box)
    local inset = math.max(iconSize, dayNightWidth) + pad * 2
    textWidth = math.max(1, cluster.__pui_baseSize - 2 * inset)
    biomeHeight = MinimapModule:LayoutBiomeRow(box, false, textWidth)
  else
    textWidth = math.max(1, box:GetWidth() - pad * 2)
  end
  do
    local zoneBtn = cluster.ZoneTextButton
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
        width = ns.Client.IsForever and zoneFS:GetWidth() or nil,
        p1 = p1, relTo = relTo, p2 = p2, x = x, y = y,
      }
    end

    zoneBtn:SetParent(box)
    zoneBtn:ClearAllPoints()
    zoneBtn:SetPoint("BOTTOM", box, "BOTTOM", 0, pad + biomeHeight)
    zoneBtn:SetWidth(box:GetWidth())
    if ns.Client.IsForever then
      zoneBtn:DisableDrawLayer("BACKGROUND")
    end

    zoneFS:SetParent(box)
    zoneFS:ClearAllPoints()
    zoneFS:SetPoint("BOTTOM", box, "BOTTOM", 0, pad + biomeHeight)
    zoneFS:SetJustifyH("CENTER")
    zoneFS:SetWidth(textWidth)
    zoneFS:SetWordWrap(false)
    zoneFS:SetMaxLines(1)
    box.__pui_zoneFS = zoneFS

    if clockFS then
      local font, _, flags = ns.Theme.GetRuntimeFont(clockFS)
      local size = math.max(8, math.min(32, db.zoneTextFontSize))
      ns.Theme.SetRuntimeFont(zoneFS, font, math.floor(Theme.ResolveFontSize(size, "minimap") + 0.5), flags)
      zoneFS:SetTextColor(clockFS:GetTextColor())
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
    clockFS:ClearAllPoints()
    clockFS:SetPoint("TOP", btn, "TOP", 0, 0)
    clockFS:SetJustifyH("CENTER")

    -- Ensure the clock button itself is tall enough for the chosen font size.
    btn:SetHeight(math.ceil(clockFS:GetStringHeight() + 0.5))

    if showClock then
      btn:Show()
    else
      btn:Hide()
    end
  end


  local h = db.clockBoxHeight
  if h <= 0 then
    local thClock = clockFS and clockFS:GetStringHeight() or 0
    local thZone = db.zoneTextAtBottom and 0 or box.__pui_zoneFS:GetStringHeight()

    h = math.ceil((thClock + thZone) + 6)
  end
  h = h + biomeHeight
  box:SetHeight(h)
  cluster.__pui_lastBoxHeight = h
  _SyncMinimapCompositeBounds(db)

  box:SetScript("OnUpdate", nil)
  box.__pui_coordDecimals = db.clockBoxCoordDecimals ~= false
  MinimapModule:RefreshCoordinateUpdates()

  box:Show()
end

local function ApplyAddonCompartmentVisibility(enabled)
  local compartment = _G.AddonCompartmentFrame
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
  local font = ns.OptionsUtil.FetchFontPath(nil, true)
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
  local biomeHeight = ns.Client.IsForever and MinimapModule:LayoutBiomeRow(map, true, _G.MinimapCluster.__pui_baseSize - 48) or 0
  zoneText:SetPoint("BOTTOM", map, "BOTTOM", 0, 4 + biomeHeight)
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
  if not ns.Client.IsForever then
    cluster.InstanceDifficulty:SetShown(not db.hideInstanceDifficulty)
    if not db.hideInstanceDifficulty then
      ApplyMinimapInstanceDifficultyPosition(db)
    end
  end

  if db.clockBoxEnabled then
    ApplyMinimapClockFont(db)
  end
  ApplyClockCoordsBox(db)

  cluster.Tracking:SetShown(not db.hideTracking)
  _G.GameTimeFrame:SetShown(not db.hideCalendar)
  ApplyExpansionLandingButton(db)

  if not db.clockBoxEnabled then
    local clock = _G.TimeManagerClockButton
    if clock then clock:SetShown(not db.hideClock) end
    return
  end

  if not db.hideZoneText then
    local map = _G.Minimap
    local zoneButton = cluster.ZoneTextButton
    zoneButton:SetFrameLevel(map:GetFrameLevel() + 50)
    zoneButton:SetFrameStrata(map:GetFrameStrata())
  end
end


local clusterMouseState
local clusterMouseAfterCombat

local function SetMinimapClusterMousePassthrough(cluster, passthrough)
  if clusterMouseAfterCombat then
    clusterMouseAfterCombat:Unregister()
    clusterMouseAfterCombat = nil
  end
  if passthrough == (clusterMouseState ~= nil) then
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

local function ApplyMinimapMask(map)
  map:SetMaskTexture("Interface\\Buttons\\WHITE8X8")
  if ns.Client.IsForever then MinimapCompassTextureUnderlay:Hide() end
end

local function ApplyMinimapSkin(map, cluster, db)
  ApplyMinimapMask(map)
  MinimapCompassTexture:Hide()

  local edge = math.max(0, math.min(16, db.clockBoxBorderSize))
  local b = cluster.__pui_mmBorder
  if not b then
    -- The Forever border follows the rendered map's visibility.
    b = CreateFrame("Frame", nil, ns.Client.IsForever and map or cluster)
    b.__puiUseTextureBackdrop = ns.Client.IsForever
    cluster.__pui_mmBorder = b
  end
  b:SetFrameStrata(map:GetFrameStrata())
  b:SetFrameLevel(map:GetFrameLevel() + 40)

  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", map, "TOPLEFT", 0, 0)
  b:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", 0, 0)

  Theme.SetSquareBackdrop(b, {
    bg = { 0, 0, 0, 0 },
    border = Theme.GetColors().border,
  }, edge)
  b:Show()
end

local function ApplySquareMask(db)
  local map = _G.Minimap
  local cluster = _G.MinimapCluster

  if ns.Client.IsForever then
    if not foreverLayout or InCombatLockdown() then
      QueueMinimapLayout(true)
      return
    end
    layoutWanted = true
  end

  map:SetHitRectInsets(0, 0, 0, 0)

  if MinimapModule:IsEnabled() then
    SetMinimapClusterMousePassthrough(cluster, true)
  end

  -- Cluster is layout-driven. The most stable way to make *all attached widgets*
  -- move with the minimap is to keep a base size and scale the whole cluster.
  local base = cluster.__pui_baseSize
  if not base then
    -- Fit the tracking and calendar buttons side by side, with a small gap.
    local buttons = cluster.Tracking:GetWidth() + _G.GameTimeFrame:GetWidth() + 8
    base = math.floor(math.max(map:GetWidth(), buttons, 200) + 0.5)
    cluster.__pui_baseSize = base
  end

  local scale = db.size / base
  cluster:SetScale(scale)
  if foreverLayout then foreverHolder:SetScale(scale) end

  _SyncMinimapCompositeBounds(db)

  MinimapBackdrop:Hide()
  ApplyMinimapSkin(map, cluster, db)

  ApplyHybridMinimapMask()
  ApplyMinimapElementHides(db)
  ApplyBottomZoneText(map, db)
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

RegisterMinimapMover = function()
  if ns.Client.IsForever and not foreverLayout then return end
  local mm = foreverLayout and foreverHolder or _G.MinimapCluster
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

  FrameUtil:EnsureGhostMover("Minimap", {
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
end

local ApplyMinimapLayout
do
  local combatWait = CreateFrame("Frame")
  local compassShown, configHooked

  local function CaptureZoomButton(button)
    return {
      button = button,
      points = CapturePoints(button),
      level = button:GetFrameLevel(),
      mouseClicks = button:IsMouseClickEnabled(),
      mouseMotion = button:IsMouseMotionEnabled(),
    }
  end

  ApplyMinimapLayout = function()
    layoutQueued = false
    local map, cluster = _G.Minimap, _G.MinimapCluster

    if ns.Client.IsForever and layoutWanted and compassShown == nil then
      compassShown = MinimapCompassTexture:IsShown()
      if not configHooked then
        configHooked = true
        hooksecurefunc(cluster, "UpdateMinimapConfig", function()
          if compassShown ~= nil then ApplyMinimapMask(map) end
        end)
      end
    end

    if InCombatLockdown() then
      -- A combat reload can skin the map before its protected layout is available.
      if layoutWanted then ApplyMinimapSkin(map, cluster, MinimapModule.db.profile) end
      combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
      return
    end
    combatWait:UnregisterAllEvents()

    if not layoutWanted then
      if not ns.Client.IsForever then return end
      if compassShown == nil then return end
      MinimapCompassTexture:SetShown(compassShown)
      compassShown = nil
      if cluster.__pui_mmBorder then cluster.__pui_mmBorder:Hide() end
      if not foreverLayout then
        cluster:UpdateMinimapConfig()
        return
      end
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
      map:SetHitRectInsets(unpack(previous.hitInsets))
      foreverHolder:Hide()
      cluster.__pui_baseSize = nil
      MinimapBackdrop:SetShown(previous.backdropShown)
      cluster:UpdateMinimapConfig()
      SetMinimapClusterMousePassthrough(cluster, false)
      if _G.GetMinimapShape == PleebUI_GetMinimapShape then
        _G.GetMinimapShape = OriginalGetMinimapShape
      end
      FrameUtil:RefreshGhostMover("Minimap")
      return
    end

    if ns.Client.IsForever and not foreverLayout then
      if not foreverHolder then
        foreverHolder = CreateFrame("Frame", nil, UIParent)
        cluster:HookScript("OnShow", function()
          if foreverLayout then foreverHolder:Show() end
        end)
        cluster:HookScript("OnHide", function()
          if foreverLayout then foreverHolder:Hide() end
        end)
      end

      foreverLayout = {
        parent = map:GetParent(),
        map = CaptureGeometry(map),
        cluster = CaptureGeometry(cluster),
        hitInsets = { map:GetHitRectInsets() },
        backdropShown = MinimapBackdrop:IsShown(),
        zoomHitAreaPoints = CapturePoints(map.ZoomHitArea),
        zoomButtons = { CaptureZoomButton(map.ZoomIn), CaptureZoomButton(map.ZoomOut) },
      }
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

  QueueMinimapLayout = function(wanted)
    layoutWanted = wanted
    if layoutQueued then return end
    layoutQueued = true
    C_Timer.After(0, ApplyMinimapLayout)
  end

  combatWait:SetScript("OnEvent", function()
    combatWait:UnregisterAllEvents()
    QueueMinimapLayout(layoutWanted)
  end)
end

function MinimapModule:OnEditModeChanged(enable)
  if enable and self.db.profile.enabled then
    RegisterMinimapMover()
  else
    FrameUtil:RefreshGhostMover("Minimap")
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
  _CancelClockCoordinateTicker(cluster.__pui_clockBox)
  if ns.Client.IsForever then
    MinimapModule:StopBiomes()
    QueueMinimapLayout(false)
  else
    layoutWanted = false
    SetMinimapClusterMousePassthrough(cluster, false)
    RestoreBottomZoneText()
    RestoreMinimapMailLayout()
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

  if ns.Client.IsForever then self:ConfigureBiomes() end
  ApplySquareMask(db)
  ApplyMinimapAnchor(db)
  RegisterMinimapMover()
end

function MinimapModule:RefreshFonts()
  local db = self.db.profile
  if not db.enabled then
    return
  end

  if ns.Client.IsForever and self:RefreshBiomeFont() then
    QueueMinimapLayout(true)
    return
  end

  ApplyMinimapClockFont(db)
  if bottomZoneLayout and db.zoneTextAtBottom then
    ApplyBottomZoneFont(_G.MinimapZoneText, db)
  end

  local box = _G.MinimapCluster.__pui_clockBox
  if not box then
    return
  end

  local btn = _G.TimeManagerClockButton
  local fontPath, _, flags = ns.Theme.GetRuntimeFont(btn and btn.__pui_clockFS or _G.GameFontNormalSmall)

  local coordsSize = math.max(8, math.min(20, db.clockBoxCoordFontSize))
  ns.Theme.SetRuntimeFont(
    box.CoordsText,
    fontPath,
    math.floor(Theme.ResolveFontSize(coordsSize, "minimap") + 0.5),
    flags
  )

  local zoneFS = box.__pui_zoneFS
  if not bottomZoneLayout and zoneFS then
    local zoneSize = math.max(8, math.min(32, db.zoneTextFontSize))
    ns.Theme.SetRuntimeFont(
      zoneFS,
      fontPath,
      math.floor(Theme.ResolveFontSize(zoneSize, "minimap") + 0.5),
      flags
    )
  end
end

function MinimapModule:OnEnable()
  ns.MinimapData.Initialize()

  self:RegisterEvent("PLAYER_MAP_CHANGED", "RefreshCoordinateUpdates")
  self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnMinimapPlayerEvent")
  self:RegisterEvent("PLAYER_REGEN_DISABLED", "OnMinimapPlayerEvent")
  self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnMinimapPlayerEvent")
  self:RegisterEvent("CHALLENGE_MODE_START", "RefreshCoordinateUpdates")
  self:RegisterEvent("CHALLENGE_MODE_COMPLETED", "RefreshCoordinateUpdates")
  self:RegisterEvent("CHALLENGE_MODE_RESET", "RefreshCoordinateUpdates")

  if not self.db.profile.enabled then
    return
  end

  if ns.Client.IsForever then self:ConfigureBiomes() end
  -- Apply the saved layout during login, before a combat reload can enter lockdown.
  layoutWanted = true
  ApplyMinimapLayout()
  HookMinimapEditModeReapply()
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

  if not ns.Client.IsForever and _G.GetMinimapShape == PleebUI_GetMinimapShape then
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
                return db.bucketEnabled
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
    if ns.Client.IsForever then
      zone.showBiomes = {
        type = "toggle", name = "Show biomes", order = 40,
        disabled = text.zoneTextFontSize.disabled,
        get = function() return db.showBiomes end,
        set = function(_, value) db.showBiomes = value; Refresh() end,
      }
      zone.biomeFontSize = {
        type = "range", name = "Biome font size", order = 50, min = 8, max = 20, step = 1,
        desc = "Long biome names shrink to fit the minimap.",
        disabled = function() return not db.showBiomes or text.zoneTextFontSize.disabled() end,
        get = function() return db.biomeFontSize end,
        set = function(_, value) db.biomeFontSize = value; Refresh() end,
      }
      zone.biomeNotification = {
        type = "toggle", name = "Biome notification", order = 60,
        desc = "Show biomes below the zone banner when entering a zone or changing biomes.",
        get = function() return db.biomeNotification end,
        set = function(_, value) db.biomeNotification = value; Refresh() end,
      }
    end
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
  _SyncMinimapCompositeBounds = P:Def("_SyncMinimapCompositeBounds", _SyncMinimapCompositeBounds)
  ApplyMinimapInstanceDifficultyPosition = P:Def("ApplyMinimapInstanceDifficultyPosition", ApplyMinimapInstanceDifficultyPosition)
  ReapplyExpansionLandingButton = P:Def("ReapplyExpansionLandingButton", ReapplyExpansionLandingButton)
  HookExpansionLandingButton = P:Def("HookExpansionLandingButton", HookExpansionLandingButton)
  StyleExpansionLandingButton = P:Def("StyleExpansionLandingButton", StyleExpansionLandingButton)
  ApplyExpansionLandingButton = P:Def("ApplyExpansionLandingButton", ApplyExpansionLandingButton)
  ApplyMinimapAnchor = P:Def("ApplyMinimapAnchor", ApplyMinimapAnchor)
  ApplyMinimapClockFont = P:Def("ApplyMinimapClockFont", ApplyMinimapClockFont)
  _EnsureClockBox = P:Def("_EnsureClockBox", _EnsureClockBox)
  _ClockBox_UpdateCoords = P:Def("_ClockBox_UpdateCoords", _ClockBox_UpdateCoords)
  _CancelClockCoordinateTicker = P:Def("_CancelClockCoordinateTicker", _CancelClockCoordinateTicker)
  MinimapModule.OnMinimapPlayerEvent = P:Def("MinimapModule.OnMinimapPlayerEvent", MinimapModule.OnMinimapPlayerEvent)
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


