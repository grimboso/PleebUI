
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

local CapturePoints, RestorePoints = ns.Util.CapturePoints, ns.Util.RestorePoints
local CaptureGeometry, RestoreGeometry = ns.Util.CaptureGeometry, ns.Util.RestoreGeometry
local Clamp = ns.Util.Clamp
local JobQueue = ns.JobQueue

-- Blizzard frames moved into the top panel, with their original parent and geometry.
local movedRegions = {}

local function MoveRegion(region, parent)
  if not movedRegions[region] then
    movedRegions[region] = { parent = region:GetParent(), geometry = CaptureGeometry(region) }
  end
  region:SetParent(parent)
  region:ClearAllPoints()
end

local function RestoreRegion(region)
  local moved = movedRegions[region]
  if not moved then return end
  movedRegions[region] = nil
  region:SetParent(moved.parent)
  RestoreGeometry(region, moved.geometry)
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
      showAddonCompartment  = false,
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

  if ns.Client.IsForever and not foreverLayout then return end
  if InCombatLockdown() then
    QueueMinimapLayout(true)
    return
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
  RestoreGeometry(mail, original.geometry)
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

local function ApplyMinimapBorder(db)
  Theme.SetSquareBackdrop(_G.MinimapCluster.__pui_mmBorder, {
    bg = { 0, 0, 0, 0 },
    border = Theme.GetColors().border,
  }, Clamp(db.clockBoxBorderSize, 0, 16))
end

local function ApplyClockBoxBackdrops(box, db)
  Theme.SetSquareBackdrop(box, nil, Clamp(db.clockBoxBorderSize, 0, 16))
  box._puiBg:SetBackdropColor(unpack(db.clockBoxBG))
  Theme.SetSquareBackdrop(box.__pui_trackWrap, nil, 1)
  Theme.SetSquareBackdrop(box.__pui_calWrap, nil, 1)
end

-- The top panel uses the clock's font, so the size limits live here for both the layout and font refreshes.
local function ApplyPanelFont(fontString, font, flags, size, maximum)
  local applied = math.floor(Theme.ResolveFontSize(Clamp(size, 8, maximum), "minimap") + 0.5)
  Theme.SetRuntimeFont(fontString, font, applied, flags)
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

    if btn then RestoreRegion(btn) end
    local zoneBtn = cluster.ZoneTextButton
    local zoneText = _G.MinimapZoneText
    RestoreRegion(zoneBtn)
    RestoreRegion(zoneText)
    RestoreRegion(calendar)
    RestoreRegion(tracking)
    if box.__pui_trackingButtonScale then
      tracking.Button:SetScale(box.__pui_trackingButtonScale)
      box.__pui_trackingButtonScale = nil
      tracking:EnableDrawLayer("BACKGROUND")
      zoneBtn:EnableDrawLayer("BACKGROUND")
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
  ApplyPanelFont(coordsFS, coordsFont, coordsFlags, db.clockBoxCoordFontSize, 20)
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

  ApplyClockBoxBackdrops(box, db)

  -- Tracking: top-left (inside a themed wrapper so it matches Calendar).
  do
    local wrap = box.__pui_trackWrap
    wrap:ClearAllPoints()
    wrap:SetPoint("TOPLEFT", box, "TOPLEFT", pad, -pad)
    wrap:SetSize(iconSize, iconSize)

    MoveRegion(tracking, wrap)
    tracking:SetPoint("CENTER", wrap, "CENTER", 0, 0)
    tracking:SetSize(iconSize, iconSize)
    if ns.Client.IsForever then
      box.__pui_trackingButtonScale = box.__pui_trackingButtonScale or tracking.Button:GetScale()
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

    MoveRegion(calendar, wrap)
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
        geometry = CaptureGeometry(mail),
      }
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

    MoveRegion(zoneFS, box)
    MoveRegion(zoneBtn, box)
    zoneBtn:SetPoint("BOTTOM", box, "BOTTOM", 0, pad + biomeHeight)
    zoneBtn:SetWidth(box:GetWidth())
    if ns.Client.IsForever then
      zoneBtn:DisableDrawLayer("BACKGROUND")
    end

    zoneFS:SetPoint("BOTTOM", box, "BOTTOM", 0, pad + biomeHeight)
    zoneFS:SetJustifyH("CENTER")
    zoneFS:SetWidth(textWidth)
    zoneFS:SetWordWrap(false)
    zoneFS:SetMaxLines(1)
    box.__pui_zoneFS = zoneFS

    if clockFS then
      local font, _, flags = ns.Theme.GetRuntimeFont(clockFS)
      ApplyPanelFont(zoneFS, font, flags, db.zoneTextFontSize, 40)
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

    MoveRegion(btn, box)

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

local compartmentManaged

-- PleebUI either hides Blizzard's addon compartment or keeps it in the minimap's top left corner.
local function ApplyAddonCompartment(enabled)
  local compartment = _G.AddonCompartmentFrame
  if not enabled then
    if compartmentManaged then
      compartmentManaged = false
      RestoreRegion(compartment)
      compartment:UpdateDisplay()
    end
    return
  end

  if compartmentManaged == nil then
    compartment:HookScript("OnShow", function(self)
      if compartmentManaged and not MinimapModule.db.profile.showAddonCompartment then
        self:Hide()
      end
    end)
  end
  compartmentManaged = true

  if not MinimapModule.db.profile.showAddonCompartment then
    RestoreRegion(compartment)
    compartment:Hide()
    return
  end

  local map = _G.Minimap
  MoveRegion(compartment, _G.MinimapCluster)
  compartment:SetPoint("TOPLEFT", map, "TOPLEFT", 4, -4)
  compartment:SetFrameStrata(map:GetFrameStrata())
  compartment:SetFrameLevel(map:GetFrameLevel() + 60)
  compartment:UpdateDisplay()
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
  ApplyAddonCompartment(true)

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

local function SetMinimapClusterMousePassthrough(cluster, passthrough)
  JobQueue:AfterCombat("MinimapClusterMouse", function()
    if passthrough == (clusterMouseState ~= nil) then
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
  end)
end

local function ApplyMinimapMask(map)
  map:SetMaskTexture("Interface\\Buttons\\WHITE8X8")
  if ns.Client.IsForever then MinimapCompassTextureUnderlay:Hide() end
end

local function ApplyMinimapSkin(map, cluster, db)
  ApplyMinimapMask(map)
  MinimapCompassTexture:Hide()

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

  ApplyMinimapBorder(db)
  b:Show()
end

-- Simple global override so other addons know we are square
local OriginalGetMinimapShape = _G.GetMinimapShape
local function PleebUI_GetMinimapShape()
  return "SQUARE"
end

local function ApplySquareMask(db)
  local map = _G.Minimap
  local cluster = _G.MinimapCluster

  if InCombatLockdown() or (ns.Client.IsForever and not foreverLayout) then
    QueueMinimapLayout(true)
    return
  end
  layoutWanted = true
  _G.GetMinimapShape = PleebUI_GetMinimapShape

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
      JobQueue:AfterCombat("MinimapLayout", ApplyMinimapLayout)
      return
    end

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
      ApplyAddonCompartment(false)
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

  -- Blizzard also restores its own anchor on a specialization change and when it loads a layout.
  hooksecurefunc(_G.MinimapCluster, "ApplySystemAnchor", function()
    if MinimapModule.db.profile.enabled and not Addon:IsBlizzardEditModeActive() then
      QueueMinimapLayout(true)
    end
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
    ApplyAddonCompartment(false)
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
  HookMinimapEditModeReapply()
  ApplySquareMask(db)
  ApplyMinimapAnchor(db)
  RegisterMinimapMover()
end

function MinimapModule:RefreshTheme()
  ns.MinimapData.RefreshTheme()
  local cluster = _G.MinimapCluster
  local db = self.db.profile
  if not db.enabled or not cluster.__pui_mmBorder then return end
  ApplyMinimapBorder(db)
  local box = cluster.__pui_clockBox
  if box and box.__pui_calWrap then ApplyClockBoxBackdrops(box, db) end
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

  ApplyPanelFont(box.CoordsText, fontPath, flags, db.clockBoxCoordFontSize, 20)

  local zoneFS = box.__pui_zoneFS
  if not bottomZoneLayout and zoneFS then
    ApplyPanelFont(zoneFS, fontPath, flags, db.zoneTextFontSize, 40)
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
    local options = ns.OptionsUtil.NewBuilder({
      Get = function() return MinimapModule.db.profile end,
      Changed = function(_, db, key)
        AddonObj:ApplyOptionsChange("Minimap", {})
        -- Blizzard's own shape and layout only come back with a reload on this client.
        if key == "enabled" and not db.enabled and not ns.Client.IsForever then
          AddonObj:PUI_ConfirmAction({
            title = "Reload required",
            text = "Blizzard's minimap comes back after a reload.\n\nReload the UI now?",
            yesText = "Reload",
            noText = "Later",
            reloadUI = true,
          })
        end
      end,
    })
    local InlineGroup = ns.OptionsUtil.InlineGroup

    local function BucketOff(db) return not db.bucketEnabled or not db.enabled end
    local function PinnedActive(db) return not BucketOff(db) and db.pinnedAddonRows > 0 end
    local function PanelOff(db) return not db.clockBoxEnabled end
    local function CoordinatesOff(db) return not db.clockBoxEnabled or not db.clockBoxShowCoords end
    local function ZoneStyleUnavailable(db) return not db.zoneTextAtBottom and not db.clockBoxEnabled end
    local function ZoneTextOff(db) return ZoneStyleUnavailable(db) or db.hideZoneText end

    local map = {
      enabled = options:Toggle("enabled", { name = "Enable PleebUI minimap", order = 10 }),
      size = options:Range("size", { name = "Size", order = 40, min = 120, max = 800 }),
      clockBoxBorderSize = options:Range("clockBoxBorderSize", {
        name = "Border thickness", order = 50, min = 0, max = 16,
        desc = "Border thickness for both the minimap and its top panel.",
      }),
      hideTracking = options:Toggle("hideTracking", { name = "Hide tracking button", order = 70 }),
      hideCalendar = options:Toggle("hideCalendar", { name = "Hide calendar button", order = 80 }),
    }
    if not ns.Client.IsForever then
      map.hideInstanceDifficulty = options:Toggle("hideInstanceDifficulty", { name = "Hide difficulty icon", order = 90 })
      map.instanceDifficultyOffsetY = options:Range("instanceDifficultyOffsetY", {
        name = "Vertical offset", order = 100, min = -40, max = 40,
        disabled = function(db) return db.hideInstanceDifficulty end,
      })
    end

    local buttons = {
      bucketEnabled = options:Toggle("bucketEnabled", { name = "Collect addon buttons", order = 20 }),
      pinnedAddonRows = options:Select("pinnedAddonRows", {
        name = "Pinned addons", order = 25,
        desc = "Keep selected addon buttons below the minimap. Buttons that do not fit stay in the toolbox.",
        values = { [0] = "Off", [1] = "1 row", [2] = "2 rows" },
        disabled = BucketOff,
      }),
      arrangeButtons = {
        type = "toggle", name = "Arrange buttons", order = 26,
        desc = "Drag buttons between Pinned addons and the toolbox, or drag pinned buttons to change their order. You can also right-click the toolbox arrow.",
        disabled = options:Condition(function(db) return not PinnedActive(db) end),
        get = ns.MinimapData.IsArrangingButtons,
        set = function(_, value) ns.MinimapData.SetButtonArrangement(value) end,
      },
      pleebUIButtonOnMinimap = options:Toggle("pleebUIButtonOnMinimap", {
        name = "Anchor PleebUI button to minimap", order = 30,
        desc = "Pins the PleebUI button to the bottom-left corner of the minimap instead of placing it in the addon button bucket.",
        disabled = PinnedActive,
        read = function(db) return db.pleebUIButtonOnMinimap and not PinnedActive(db) end,
      }),
      hide = {
        type = "toggle", name = "Hide PleebUI button", order = 40,
        get = function() return options:GetValue("hide") == true end,
        set = function(_, value) ns.MinimapData.SetLauncherHidden(value) end,
      },
      showAddonCompartment = options:Toggle("showAddonCompartment", {
        name = "Show addon compartment", order = 50,
        desc = "Show Blizzard's addon list button in the top left corner of the minimap.",
      }),
    }

    local panel = {
      clockBoxEnabled = options:Toggle("clockBoxEnabled", { name = "Show top panel", order = 0 }),
      clockBoxHeight = options:Range("clockBoxHeight", {
        name = "Height", order = 10, min = 0, max = 60,
        desc = "Set to 0 to size the panel automatically.",
        disabled = PanelOff,
      }),
      clockBoxBG = options:Color("clockBoxBG", { name = "Background color", order = 30, disabled = PanelOff }),
    }

    local clock = {
      hideClock = options:Toggle("hideClock", { name = "Hide clock", order = 10 }),
      fontSize = options:Range("clockFontSize", {
        name = "Font size", order = 20, min = 0, max = 40,
        desc = "Set to 0 to use Blizzard's default size.",
        disabled = function(db) return db.hideClock end,
      }),
    }

    local zone = {
      zoneTextAtBottom = options:Toggle("zoneTextAtBottom", { name = "Bottom of minimap", order = 10 }),
      fontSize = options:Range("zoneTextFontSize", {
        name = "Font size", order = 20, min = 8, max = 40, disabled = ZoneTextOff,
      }),
      hideZoneText = options:Toggle("hideZoneText", {
        name = "Hide zone text", order = 30, disabled = ZoneStyleUnavailable,
      }),
    }
    if ns.Client.IsForever then
      zone.showBiomes = options:Toggle("showBiomes", { name = "Show biomes", order = 40, disabled = ZoneTextOff })
      zone.biomeFontSize = options:Range("biomeFontSize", {
        name = "Biome font size", order = 50, min = 8, max = 20,
        desc = "Long biome names shrink to fit the minimap.",
        disabled = function(db) return not db.showBiomes or ZoneTextOff(db) end,
      })
      zone.biomeNotification = options:Toggle("biomeNotification", {
        name = "Biome notification", order = 60,
        desc = "Show biomes below the zone banner when entering a zone or changing biomes.",
      })
    end

    local coordinates = {
      clockBoxShowCoords = options:Toggle("clockBoxShowCoords", {
        name = "Show coordinates", order = 10, disabled = PanelOff,
      }),
      clockBoxCoordDecimals = options:Toggle("clockBoxCoordDecimals", {
        name = "Show decimals", order = 20, disabled = CoordinatesOff,
      }),
      clockBoxCoordFontSize = options:Range("clockBoxCoordFontSize", {
        name = "Font size", order = 30, min = 8, max = 20, disabled = CoordinatesOff,
      }),
    }

    return {
      type = "group",
      name = "Minimap",
      order = 10,
      arg = { puiExplicit = true },
      args = {
        minimap = InlineGroup("Minimap", 10, map),
        buttons = InlineGroup("Addon buttons", 20, buttons),
        panel = InlineGroup("Top panel", 30, panel),
        clock = InlineGroup("Clock", 40, clock),
        zone = InlineGroup("Zone", 50, zone),
        coordinates = InlineGroup("Coordinates", 60, coordinates),
      },
    }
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
  ApplyAddonCompartment = P:Def("ApplyAddonCompartment", ApplyAddonCompartment)
  MinimapModule.RefreshTheme = P:Def("MinimapModule.RefreshTheme", MinimapModule.RefreshTheme)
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


