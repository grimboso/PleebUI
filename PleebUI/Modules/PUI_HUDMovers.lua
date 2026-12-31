local _, ns = ...
local Addon, FrameUtil = ns.Addon, ns.FrameUtil
local Controls, Options = ns.BlizzardWindowControls, ns.BlizzardSkinOptions
local HUD = {}
ns.BlizzardHUD = HUD

local movers = {}
local driver = CreateFrame("Frame")
local anchorUpdateQueued = false
local lootScale = {}
local pointFactors = {
  TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
  LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
  BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
}

local function GetPosition(key)
  local positions = Addon.db.profile.pui.hudMoverPositions
  return positions and positions[key]
end

local function MigratePlayerAuraPosition(profile, key, kind)
  local auras = profile.playerBuffs
  local settings = type(auras) == "table" and auras[kind]
  local anchor = type(settings) == "table" and settings.anchor
  if type(anchor) ~= "table" then return end

  if anchor.moved == true then
    local x, y = tonumber(anchor.x), tonumber(anchor.y)
    if x and y then
      local positions = profile.pui.hudMoverPositions
      if not positions then
        positions = {}
        profile.pui.hudMoverPositions = positions
      end
      if not positions[key] then
        positions[key] = { point = "TOPRIGHT", x = x, y = y }
      end
    end
  end
  settings.anchor = nil
end

local function IsAvailable(entry)
  if entry.frame:IsForbidden() then return false end
  if not entry.editModeSystem then return true end
  local initialized = entry.frame:IsInitialized()
  return not issecretvalue(initialized) and initialized
end

local SCALE_FIELD = { quickName = "Size (%)", min = 75, max = 150, step = 5 }
local FOREVER_DEBUFF_SCALE_FIELD = { quickName = "Size (%)", min = 75, max = 500, step = 5 }

function HUD.GetScaleField(key)
  return ns.Client.IsForever and key == "PlayerDebuffs" and FOREVER_DEBUFF_SCALE_FIELD or SCALE_FIELD
end

function HUD.GetScale(key)
  local scales = Addon.db.profile.pui.hudMoverScales
  return scales and scales[key] or 1
end

local function ScaleFrame(entry, frame, factor)
  if not entry.baseScale then
    if factor == 1 then return end
    local scale = frame:GetScale()
    if issecretvalue(scale) then return end
    entry.baseScale = scale
  end
  Controls.SetScale(frame, entry.baseScale * factor)
end

local function ReadAnchor(frame, index)
  local point, relativeTo, relativePoint, x, y = frame:GetPoint(index)
  if issecretvalue(point) or issecretvalue(relativeTo) or issecretvalue(relativePoint)
    or issecretvalue(x) or issecretvalue(y) then
    return
  end
  return point, relativeTo, relativePoint, x, y
end

function HUD.GetOffsets(frame, point)
  local left, bottom, width, height = frame:GetScaledRect()
  local parentLeft, parentBottom, parentWidth, parentHeight = UIParent:GetScaledRect()
  local scale = UIParent:GetEffectiveScale()
  if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(width) or issecretvalue(height)
    or issecretvalue(parentLeft) or issecretvalue(parentBottom) or issecretvalue(parentWidth)
    or issecretvalue(parentHeight) or issecretvalue(scale) then return end
  if not left or not bottom or not width or not height
    or not parentLeft or not parentBottom or not parentWidth or not parentHeight or not scale or scale <= 0 then return end
  local factors = pointFactors[point]
  return (left - parentLeft + (width - parentWidth) * factors[1]) / scale,
    (bottom - parentBottom + (height - parentHeight) * factors[2]) / scale
end

function HUD.SavePosition(key, frame, point)
  local x, y = HUD.GetOffsets(frame, point)
  if not x then return end

  local profile = Addon.db.profile.pui
  local positions = profile.hudMoverPositions
  if not positions then
    positions = {}
    profile.hudMoverPositions = positions
  end
  local position = { point = point, x = x, y = y }
  positions[key] = position
  return position
end

local function ApplyHUDAnchor(entry, position)
  local frame = entry.frame
  local nativeAnchors = entry.nativeAnchors

  if not position then
    if not nativeAnchors then return end

    entry.applying = true
    local restored
    if #nativeAnchors == 0 then
      restored = Controls.SetAnchor(frame, nil, nil, nil, nil, nil, true)
    else
      for index, anchor in ipairs(nativeAnchors) do
        restored = Controls.SetAnchor(frame, anchor[1], anchor[2], anchor[3], anchor[4], anchor[5], true, index > 1)
        if not restored then break end
      end
    end
    if restored then entry.nativeAnchors = nil end
    entry.applying = false
    return
  end

  local frameScale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
  local count = frame:GetNumPoints()
  if issecretvalue(frameScale) or issecretvalue(parentScale) or issecretvalue(count) or frameScale <= 0 then return end
  local scale = parentScale / frameScale
  local x, y = position.x * scale, position.y * scale
  local point, relativeTo, relativePoint, oldX, oldY = ReadAnchor(frame, 1)
  if not point and count > 0 then return end
  if count == 1 and point == position.point and relativeTo == UIParent
    and relativePoint == point and math.abs(oldX - x) < 0.01 and math.abs(oldY - y) < 0.01 then
    return
  end

  if not nativeAnchors then
    nativeAnchors = {}
    for index = 1, count do
      local anchorPoint, anchorParent, anchorRelativePoint, anchorX, anchorY = ReadAnchor(frame, index)
      if not anchorPoint then return end
      if not anchorParent then
        anchorParent = frame:GetParent()
        if issecretvalue(anchorParent) then return end
      end
      nativeAnchors[index] = { anchorPoint, anchorParent, anchorRelativePoint, anchorX, anchorY }
    end
    entry.nativeAnchors = nativeAnchors
  end

  entry.applying = true
  Controls.SetAnchor(frame, position.point, UIParent, position.point, x, y, true)
  entry.applying = false
end

local QueueHUDAnchorUpdate
local function ApplyHUDAnchors()
  anchorUpdateQueued = false
  if InCombatLockdown() then
    ns.JobQueue:AfterCombat("HUDMovers", QueueHUDAnchorUpdate)
    return
  end

  if ns.Client.IsForever then
    local profile = Addon.db.profile
    MigratePlayerAuraPosition(profile, "PlayerBuffs", "buffs")
    MigratePlayerAuraPosition(profile, "PlayerDebuffs", "debuffs")
  end

  local blizzardEditing = Addon:IsBlizzardEditModeActive()
  for key, entry in pairs(movers) do
    if IsAvailable(entry) then
      local position, factor = nil, 1
      if not blizzardEditing then position, factor = GetPosition(key), HUD.GetScale(key) end
      if entry.alertContainer then
        ns.NotificationSkins.SetScale(entry.alertContainer, factor)
      elseif entry.customScale then
        ScaleFrame(entry, entry.frame, factor)
      end
      ApplyHUDAnchor(entry, position)
      if ns.Flags.IsEditing then FrameUtil:RefreshGhostMover(key) end
    end
  end
  if Options.IsEnabled("LootFrame") then
    if LootFrame and not LootFrame:IsForbidden() then
      ScaleFrame(lootScale, LootFrame, blizzardEditing and 1 or HUD.GetScale("LootFrame"))
    end
    ns.GroupLootSkins.SetScale(blizzardEditing and 1 or HUD.GetScale("GroupLootContainer"))
    ns.GroupLootSkins.ApplyPosition(not blizzardEditing and GetPosition("GroupLootContainer") or nil)
  end
end

function QueueHUDAnchorUpdate()
  if anchorUpdateQueued then return end
  anchorUpdateQueued = true
  -- Apply after Blizzard's layout and scale updates have finished.
  C_Timer.After(0, ApplyHUDAnchors)
end

function HUD.SetScale(key, value)
  local profile = Addon.db.profile.pui
  if not profile.hudMoverScales then profile.hudMoverScales = {} end
  profile.hudMoverScales[key] = value ~= 1 and value or nil
  QueueHUDAnchorUpdate()
end

local function RegisterHUDMover(key, label, entry)
  local frame = entry.frame
  local sizeFrame = entry.sizeFrame or frame
  local sample = entry.sample or sizeFrame
  movers[key] = entry

  local function IsMoverAvailable()
    return IsAvailable(entry)
  end

  local quickSettings
  if entry.customScale then
    quickSettings = function()
      return {
        ownerKey = key, title = label,
        controls = { {
          type = "slider", field = HUD.GetScaleField(key),
          get = function() return HUD.GetScale(key) * 100 end,
          set = function(value)
            HUD.SetScale(key, value / 100)
          end,
        } },
      }
    end
  end

  FrameUtil:EnsureGhostMover(key, {
    quickSettings = quickSettings,
    fallbackAnchor = entry.fallbackAnchor,
    label = label,
    moduleKey = "blizzardHUD",
    moduleLabel = "Blizzard HUD",
    liveFrame = frame,
    isAvailable = IsMoverAvailable,
    shouldShow = function()
      return ns.Flags.IsEditing and IsMoverAvailable()
    end,
    getSize = function()
      if not IsMoverAvailable() then return end
      if entry.alertContainer then
        local factor = HUD.GetScale(key)
        return entry.previewWidth * factor, entry.previewHeight * factor
      end
      local width, height = sizeFrame:GetSize()
      local sampleWidth, sampleHeight = sample:GetSize()
      local scale, sampleScale = sizeFrame:GetEffectiveScale(), sample:GetEffectiveScale()
      if issecretvalue(width) or issecretvalue(height) or issecretvalue(scale)
        or issecretvalue(sampleWidth) or issecretvalue(sampleHeight) or issecretvalue(sampleScale) then return end
      local uiScale = UIParent:GetEffectiveScale()
      if issecretvalue(uiScale) or uiScale <= 0 then return end
      return math.max(width * scale, sampleWidth * sampleScale) / uiScale,
        math.max(height * scale, sampleHeight * sampleScale) / uiScale
    end,
    getPoint = function()
      if not IsMoverAvailable() then return end
      local position = GetPosition(key)
      if position then
        return position.point, UIParent, position.point, position.x, position.y
      end

      local anchorPoint = entry.anchorPoint
      if anchorPoint then
        local x, y = HUD.GetOffsets(frame, anchorPoint)
        if x then return anchorPoint, UIParent, anchorPoint, x, y end
      end

      local point, relativeTo, relativePoint, x, y = ReadAnchor(frame, 1)
      local scale = frame:GetEffectiveScale()
      local uiScale = UIParent:GetEffectiveScale()
      if point and not issecretvalue(scale) and not issecretvalue(uiScale) and uiScale > 0 then
        scale = scale / uiScale
        return point, relativeTo, relativePoint, x * scale, y * scale
      end
    end,
    smartSnap = {
      family = "positionOnly",
      isRuntimeActive = function()
        return ns.Flags.IsEditing and IsMoverAvailable()
      end,
    },
    savePosition = function(mover)
      if not ns.Flags.IsEditing or InCombatLockdown() or not IsMoverAvailable() then return end
      local point = entry.anchorPoint or ReadAnchor(frame, 1)
      if not point and entry.fallbackAnchor then point = entry.fallbackAnchor.point end
      if not point then return end
      local position = HUD.SavePosition(key, mover, point)
      if position then ApplyHUDAnchor(entry, position) end
    end,
    resetPosition = function()
      if InCombatLockdown() or not IsMoverAvailable() then return end
      local positions = Addon.db.profile.pui.hudMoverPositions
      if not positions or not positions[key] then return end
      positions[key] = nil
      ApplyHUDAnchor(entry)
      FrameUtil:RefreshGhostMover(key)
    end,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(key)
    end,
  })

  if entry.editModeSystem then
    hooksecurefunc(frame, "ApplySystemAnchor", function()
      entry.nativeAnchors = nil
      if GetPosition(key) or HUD.GetScale(key) ~= 1 then QueueHUDAnchorUpdate() end
    end)
  end
  if not entry.editModeSystem or entry.trackNativePoints then
    hooksecurefunc(frame, "SetPoint", function()
      if not entry.applying and GetPosition(key) then
        entry.nativeAnchors = nil
        QueueHUDAnchorUpdate()
      end
    end)
  end
end

local function RegisterAlertMover(key, label, container, width, height)
  RegisterHUDMover(key, label, {
    frame = container, alertContainer = container, previewWidth = width, previewHeight = height, customScale = true,
  })
end

function HUD.RegisterProgressMover(frame)
  RegisterHUDMover("AuctionHouseMultisellProgressFrame", "Auction sale progress", {
    frame = frame, customScale = true, fallbackAnchor = { point = "BOTTOM", relativePoint = "BOTTOM", y = 128 },
  })
  QueueHUDAnchorUpdate()
end

function HUD.AddOptions(args)
  if not Options.IsEnabled("LootFrame") then return end
  for index, setting in ipairs({ { "LootFrame", "Loot window size" }, { "GroupLootContainer", "Loot roll size" } }) do
    local key, label = setting[1], setting[2]
    args[key .. "Scale"] = ns.OptionsUtil.CustomRows:Range("scale", {
      field = HUD.GetScaleField(key), name = label, order = 4 + index,
      disabled = InCombatLockdown,
      read = function() return HUD.GetScale(key) * 100 end,
      write = function(_, value) HUD.SetScale(key, value / 100) end,
    })
  end
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")

  local tracker = ObjectiveTrackerFrame
  if tracker and not tracker:IsForbidden() then
    RegisterHUDMover("ObjectiveTracker", "Objective Tracker", {
      frame = tracker, sizeFrame = tracker.Header, anchorPoint = "TOPRIGHT",
    })
  end

  if ns.Client.IsForever then
    if BuffFrame and not BuffFrame:IsForbidden() then
      -- The status tray also reanchors buffs outside Edit Mode layout updates.
      RegisterHUDMover("PlayerBuffs", "Player Buffs", {
        frame = BuffFrame, editModeSystem = true, trackNativePoints = true, customScale = true,
      })
    end
    if DebuffFrame and not DebuffFrame:IsForbidden() then
      RegisterHUDMover("PlayerDebuffs", "Player Debuffs", {
        frame = DebuffFrame, editModeSystem = true, customScale = true,
      })
    end
  end

  local timers = MirrorTimerContainer
  if timers and not timers:IsForbidden() then
    RegisterHUDMover("MirrorTimerContainer", "Timer Bars", {
      frame = timers, sample = timers.mirrorTimers[1], editModeSystem = true,
    })
  end

  local defensives = ExternalDefensivesFrame
  if defensives and not defensives:IsForbidden() then
    RegisterHUDMover("ExternalDefensivesFrame", "External Defensives", {
      frame = defensives, sample = defensives.auraFrames[1], editModeSystem = true, customScale = true,
    })
  end

  if Options.IsEnabled("Notifications") and AlertFrame then
    RegisterAlertMover("AlertFrame", "Notifications", AlertFrame, 290, 56)
  end
  if not ns.Client.IsForever and Options.IsEnabled("DelvesToastFrame") and ChatAlertFrame then
    RegisterAlertMover("ChatAlertFrame", "Delves notifications", ChatAlertFrame, 360, 80)
  end

  for _, profileEvent in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
    Addon.db.RegisterCallback(self, profileEvent, QueueHUDAnchorUpdate)
  end

  EventRegistry:RegisterCallback("EditMode.Enter", QueueHUDAnchorUpdate, self)
  EventRegistry:RegisterCallback("EditMode.Exit", QueueHUDAnchorUpdate, self)
  QueueHUDAnchorUpdate()
end)
