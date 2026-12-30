local _, ns = ...
if not ns.Client.IsForever then return end

local P = ns.Pleebug:DropIn({})
local FrameUtil = ns.FrameUtil
local MOVER_KEY = "FlightTimer"
local BAR_WIDTH, BAR_HEIGHT = 250, 20
local DEFAULT_Y = -105
local BASE_FLIGHT_SPEED = 30.4
local ADVENTURE_TREE_ID = 1188
local FREQUENT_FLIER_NODE_ID = 110300
local driver = CreateFrame("Frame")
local timeText, destinationText, bar
local ticker, flight
local hooked, enabled
local mover
local taxiNodes, taxiOrigin, taxiPreview
local hookedTaxiButtons = 0

local function GetFlightTimerPoint()
  local position = ns.Addon.db.profile.quality.flightTimerPosition
  return "TOP", UIParent, "TOP", position and position.x or 0, position and position.y or DEFAULT_Y
end

local function ApplyFlightTimerPosition()
  if not bar then return end
  bar:ClearAllPoints()
  bar:SetPoint(GetFlightTimerPoint())
end

local function RegisterFlightTimerMover()
  mover = FrameUtil:EnsureGhostMover(MOVER_KEY, {
    label = "Flight Path Timer",
    moduleKey = "convenience",
    moduleLabel = "Convenience",
    optionsString = "Quality,interfaceTab",
    isAvailable = function()
      return enabled
    end,
    shouldShow = function()
      return enabled and ns.Flags.IsEditing
    end,
    getSize = function()
      if enabled then return BAR_WIDTH, BAR_HEIGHT end
    end,
    getPoint = GetFlightTimerPoint,
    savePosition = function(frame)
      local x, y = FrameUtil.GetPointOffsetsForFrame(frame, "TOP")
      ns.Addon.db.profile.quality.flightTimerPosition = { x = x, y = y }
      ApplyFlightTimerPosition()
    end,
    resetPosition = function()
      ns.Addon.db.profile.quality.flightTimerPosition = nil
      ApplyFlightTimerPosition()
      FrameUtil:RefreshGhostMover(MOVER_KEY)
    end,
  })
end

local function GetFlightSpeed()
  return ns.Addon.db.global.taxiFlightSpeed or BASE_FLIGHT_SPEED
end

local function GetSpeedMultiplier()
  local configID = C_Traits.GetConfigIDByTreeID(ADVENTURE_TREE_ID)
  if issecretvalue(configID) or not configID then return 1 end
  local node = C_Traits.GetNodeInfo(configID, FREQUENT_FLIER_NODE_ID)
  if issecretvalue(node) or not node then return 1 end
  local rank = node.activeRank
  return not issecretvalue(rank) and rank > 0 and 1.2 or 1
end

local function GetDirectedTime(times, fromID, toID)
  local destinations = times and times[fromID]
  return destinations and destinations[toID]
end

local function GetRecordedDuration(times, measured, fromID, toID, multiplier)
  local seconds = GetDirectedTime(measured, fromID, toID) or GetDirectedTime(times, fromID, toID)
  if not seconds then seconds = GetDirectedTime(times, toID, fromID) end
  if type(seconds) == "table" then return seconds.baseSeconds / multiplier end
  return seconds
end

local function GetTaxiNodes()
  local mapID = GetTaxiMapID()
  if issecretvalue(mapID) or not mapID or mapID == 0 then return end

  local nodes = C_TaxiMap.GetAllTaxiNodes(mapID)
  if issecretvalue(nodes) or not nodes then return end
  local nodeBySlot, originID = {}
  for _, node in ipairs(nodes) do
    local slot, id, state = node.slotIndex, node.nodeID, node.state
    if not issecretvalue(slot) and not issecretvalue(id) and not issecretvalue(state) then
      nodeBySlot[slot] = id
      if state == Enum.FlightPathState.Current then originID = id end
    end
  end
  return nodeBySlot, originID
end

local function GetRouteTiming(slot, nodes, route, recorded, measured)
  local exact = GetRecordedDuration(recorded, measured, route.origin, route.destination, route.multiplier)
  if exact then return exact end
  local hops = route.hops
  if hops < 1 then return end

  local duration = (recorded or measured) and 0
  local distance = 0
  for hop = 1, hops do
    local fromSlot, toSlot = TaxiGetNodeSlot(slot, hop, true), TaxiGetNodeSlot(slot, hop, false)
    if issecretvalue(fromSlot) or issecretvalue(toSlot) then return end
    local fromID, toID = nodes[fromSlot], nodes[toSlot]
    if duration then
      local seconds = GetRecordedDuration(recorded, measured, fromID, toID, route.multiplier)
      duration = seconds and duration + seconds
    end
    if distance then
      local destinations = ns.FlightPathDistances[fromID]
      local yards = destinations and destinations[toID]
      distance = yards and distance + yards
    end
    if not duration and not distance then return end
  end

  if duration then return duration end
  return nil, distance
end

local function EstimateFlightRoute(slot, nodes, origin, route)
  route.destination = nodes[slot]
  local hops = GetNumRoutes(slot)
  route.hops = not issecretvalue(hops) and hops or 0
  if not origin and route.hops > 0 then
    local firstSlot = TaxiGetNodeSlot(slot, 1, true)
    if not issecretvalue(firstSlot) then origin = nodes[firstSlot] end
  end
  route.origin = origin

  local tag = UnitFactionGroup("player")
  local recorded = not issecretvalue(tag) and ns.RecordedFlightTimes[tag]
  local saved = ns.Addon.db.global.taxiFlightTimes
  local measured = recorded and saved and saved[tag]
  route.multiplier = GetSpeedMultiplier()
  route.duration, route.distance = GetRouteTiming(slot, nodes, route, recorded, measured)
  if route.distance then
    route.duration = route.distance / (GetFlightSpeed() * route.multiplier)
  end
  if recorded and origin and origin ~= route.destination
    and not GetDirectedTime(recorded, origin, route.destination)
    and not GetDirectedTime(measured, origin, route.destination) then
    route.faction = tag
  end
end

local function AddFlightTimeToTooltip(button)
  if not enabled or GameTooltip:IsForbidden() or not GameTooltip:IsOwned(button) then return end

  local slot = button:GetID()
  if issecretvalue(slot) then return end
  local state = TaxiNodeGetType(slot)
  if issecretvalue(state) or state ~= "REACHABLE" then return end

  if not taxiNodes or not taxiNodes[slot] then taxiNodes, taxiOrigin = GetTaxiNodes() end
  if not taxiNodes or not taxiNodes[slot] then return end

  local route = { slot = slot }
  EstimateFlightRoute(slot, taxiNodes, taxiOrigin, route)
  if route.duration then
    taxiPreview = route
    GameTooltip_AddNormalLine(GameTooltip, "Estimated flight time: " .. SecondsToClock(math.ceil(route.duration)))
    GameTooltip:Show()
  end
end

-- Blizzard creates taxi buttons as the map first needs them and never discards them.
local function HookTaxiButtons()
  for index = hookedTaxiButtons + 1, NUM_TAXI_BUTTONS do
    _G["TaxiButton" .. index]:HookScript("OnEnter", AddFlightTimeToTooltip)
    hookedTaxiButtons = index
  end
end

local function SaveFlightTime(sample, elapsed)
  local global = ns.Addon.db.global
  local times = global.taxiFlightTimes or {}
  global.taxiFlightTimes = times
  local routes = times[sample.faction] or {}
  times[sample.faction] = routes
  local destinations = routes[sample.origin] or {}
  routes[sample.origin] = destinations
  destinations[sample.destination] = { baseSeconds = math.floor(elapsed * sample.multiplier + 0.5) }
end

local function EndFlight(landed)
  if ticker then
    ticker:Cancel()
    ticker = nil
  end
  if landed and flight and flight.started and not flight.early then
    local elapsed = GetTime() - flight.started
    if flight.faction and elapsed >= 1 then SaveFlightTime(flight, elapsed) end
    if flight.distance and elapsed > 0 then
      local speed = GetFlightSpeed()
      local observedSpeed = flight.distance / (elapsed * flight.multiplier)
      if observedSpeed >= speed * 0.7 and observedSpeed <= speed * 1.4 then
        ns.Addon.db.global.taxiFlightSpeed = speed + (observedSpeed - speed) * 0.15
      end
    end
  end
  flight = nil
  if bar then bar:Hide() end
end

local function RefreshFlight()
  local onTaxi = UnitOnTaxi("player")
  if issecretvalue(onTaxi) then return end
  local now = GetTime()
  if not onTaxi then
    if flight.started then
      EndFlight(true)
    elseif now - flight.selected >= 5 then
      EndFlight(false)
    end
    return
  end

  if not flight.started then
    flight.started = now
    bar:Show()
  end
  if not flight.duration or flight.early then
    bar:SetValue(0)
    timeText:SetText("Arrival unknown")
    return
  end

  local remaining = math.max(0, flight.duration - (now - flight.started))
  bar:SetValue(remaining)
  timeText:SetText(SecondsToClock(math.ceil(remaining)))
end

local function ApplyFlightTimerColors()
  local colors = ns.Theme.GetColors()
  bar:SetStatusBarTexture(ns.Theme.GetBarTexture())
  bar:SetStatusBarColor(unpack(colors.accent))
  ns.Theme.SetSquareBackdrop(bar, { bg = colors.background, border = colors.border }, 1)
end

function ns.RefreshFlightTimerTheme()
  if bar then ApplyFlightTimerColors() end
end

local function StartFlight(slot)
  if flight then return end
  if not bar then
    bar = CreateFrame("StatusBar", nil, UIParent, "BackdropTemplate")
    bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
    ApplyFlightTimerPosition()
    bar:Hide()
    ApplyFlightTimerColors()
    destinationText = bar:CreateFontString(nil, "OVERLAY")
    destinationText:SetPoint("LEFT", 6, 0)
    destinationText:SetWidth(145)
    destinationText:SetJustifyH("LEFT")
    ns.Theme.ApplyFont(destinationText, "body")
    timeText = bar:CreateFontString(nil, "OVERLAY")
    timeText:SetPoint("RIGHT", -6, 0)
    ns.Theme.ApplyFont(timeText, "body")
  end

  flight = { selected = GetTime() }
  local destination = slot and TaxiNodeName(slot)
  if slot then
    local nodes, current = GetTaxiNodes()
    if taxiNodes and taxiNodes[slot] and (not nodes or not nodes[slot] or not current) then
      nodes, current = taxiNodes, taxiOrigin
    end
    if nodes and nodes[slot] then
      EstimateFlightRoute(slot, nodes, current, flight)
      -- The taxi map can close before the departure hook runs.
      if not flight.duration and taxiPreview and taxiPreview.slot == slot
        and taxiPreview.origin == flight.origin and taxiPreview.destination == flight.destination then
        taxiPreview.selected = flight.selected
        flight = taxiPreview
      end
    end
    taxiNodes, taxiOrigin, taxiPreview = nil, nil, nil
  end

  bar:SetMinMaxValues(0, flight.duration or 1)
  destinationText:SetText(not issecretvalue(destination) and destination ~= "" and destination or "Flight path")
  ticker = C_Timer.NewTicker(0.25, RefreshFlight)
  RefreshFlight()
end

RefreshFlight = P:Def("RefreshFlight", RefreshFlight)
StartFlight = P:Def("StartFlight", StartFlight)
EstimateFlightRoute = P:Def("EstimateFlightRoute", EstimateFlightRoute)

driver:SetScript("OnEvent", function(_, event)
  if event == "TAXIMAP_OPENED" then
    taxiNodes, taxiOrigin = GetTaxiNodes()
    taxiPreview = nil
    return
  elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_DEAD" then
    taxiNodes, taxiOrigin, taxiPreview = nil, nil, nil
    EndFlight(false)
    return
  end
  local onTaxi = UnitOnTaxi("player")
  if issecretvalue(onTaxi) then return end
  if event == "PLAYER_CONTROL_GAINED" then
    if not onTaxi and flight and flight.started then EndFlight(true) end
  elseif onTaxi then
    StartFlight()
  elseif flight then
    EndFlight(false)
  end
end)

function ns.ApplyFlightTimer(active)
  if active then ApplyFlightTimerPosition() end
  if enabled == active then return end
  enabled = active
  if mover then
    FrameUtil:RefreshGhostMover(MOVER_KEY)
  elseif active then
    RegisterFlightTimerMover()
  end

  if not active then
    driver:UnregisterAllEvents()
    taxiNodes, taxiOrigin, taxiPreview = nil, nil, nil
    EndFlight(false)
    return
  end

  if not hooked then
    TaxiFrame:HookScript("OnShow", HookTaxiButtons)
    HookTaxiButtons()
    hooksecurefunc("TakeTaxiNode", function(slot)
      if enabled and not issecretvalue(slot) then StartFlight(slot) end
    end)
    hooksecurefunc("TaxiRequestEarlyLanding", function()
      if flight then
        flight.early = true
        if flight.started then RefreshFlight() end
      end
    end)
    hooked = true
  end

  driver:RegisterEvent("PLAYER_CONTROL_GAINED")
  driver:RegisterEvent("PLAYER_ENTERING_WORLD")
  driver:RegisterEvent("PLAYER_LEAVING_WORLD")
  driver:RegisterEvent("PLAYER_DEAD")
  driver:RegisterEvent("TAXIMAP_OPENED")
  local onTaxi = UnitOnTaxi("player")
  if not issecretvalue(onTaxi) and onTaxi then StartFlight() end
end
