local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local oUF = ns.oUF
local UF = ns.UnitFrames
local UFDefaults = ns.UFDefaults
local UFAuraContainers = ns.UFAuraContainers
local UFStyle = ns.UFStyle
local UFMouseover = ns.UFMouseover
local UFThreat = ns.UFThreat
local UFFrameGlow = ns.UFFrameGlow
local FrameUtil = ns.FrameUtil
local UFIndicators = ns.UFIndicators
local UFText = ns.UFText
local Range = ns.Range

local _G = _G
local UIParent = _G.UIParent
local CreateFrame = _G.CreateFrame
local C_Timer = _G.C_Timer
local InCombatLockdown = _G.InCombatLockdown
local RegisterStateDriver = _G.RegisterStateDriver
local UnregisterStateDriver = _G.UnregisterStateDriver
local IsInRaid = _G.IsInRaid
local IsInInstance = _G.IsInInstance
local GetNumGroupMembers = _G.GetNumGroupMembers
local UnitInRaid = _G.UnitInRaid
local INSTANCE_GROUP = _G.LE_PARTY_CATEGORY_INSTANCE
local UnitName = _G.UnitName
local UnitGroupRolesAssigned = _G.UnitGroupRolesAssigned
local UnitGUID = _G.UnitGUID
local issecretvalue = _G.issecretvalue
local type = _G.type
local pairs = _G.pairs
local tonumber = _G.tonumber
local math_max = _G.math.max
local math_min = _G.math.min
local table_sort = _G.table.sort
local setmetatable = _G.setmetatable

local PartyFrames = Addon:NewModule("PartyFrames", "NumyAceEvent-3.0")
local shutdownFrame = CreateFrame("Frame")
local overlayFrames = {}
local refreshOverlays
ns.Modules.PartyFrames = PartyFrames

local Pixel = ns.Pixel
local Round = Pixel.Round

local DISABLED_PET_AURAS = { enabled = false }
local DISABLED_PET_TRACKING = { enabled = false, tracks = {} }
local DISABLED_PET_PORTRAIT = { enabled = false }

local function ReadPartyProfile(_, key)
  return PartyFrames.db.profile[key]
end

local function ReadPartyPetProfile(_, key)
  local db = PartyFrames.db.profile
  local petDB = db.partyPets
  local value = petDB and petDB[key]

  if value ~= nil then
    return value
  end

  return db[key]
end

local PartyFrameConfig = setmetatable({}, { __index = ReadPartyProfile })
local PartyPetFrameConfig = setmetatable({}, { __index = ReadPartyPetProfile })

local function GetPartyGroupBy(db)
  local value = db and db.groupBy or nil
  if value ~= "NAME" and value ~= "ROLE" then
    value = "INDEX"
  end
  return value
end

local function GetPartySortDirection(db)
  return db and db.sortDir == "DESC" and "DESC" or "ASC"
end

local function ComparePartyIndex(firstFrame, secondFrame, descending)
  local firstIndex = firstFrame.partyIndex or 0
  local secondIndex = secondFrame.partyIndex or 0

  if firstIndex == secondIndex then
    return false
  end

  if descending then
    return firstIndex > secondIndex
  end

  return firstIndex < secondIndex
end

local function ComparePartyNames(firstFrame, secondFrame, descending)
  local firstName = UnitName(firstFrame.__unit)
  local secondName = UnitName(secondFrame.__unit)

  if issecretvalue(firstName) or issecretvalue(secondName) then
    return ComparePartyIndex(firstFrame, secondFrame, descending)
  end

  firstName = firstName or firstFrame.__unit or ""
  secondName = secondName or secondFrame.__unit or ""

  if firstName == secondName then
    return ComparePartyIndex(firstFrame, secondFrame, descending)
  end

  if descending then
    return firstName > secondName
  end

  return firstName < secondName
end

local function ComparePartyFrames(db, firstFrame, secondFrame)
  local groupBy = GetPartyGroupBy(db)
  local descending = GetPartySortDirection(db) == "DESC"

  if groupBy == "NAME" then
    return ComparePartyNames(firstFrame, secondFrame, descending)
  elseif groupBy == "ROLE" then
    return ComparePartyIndex(firstFrame, secondFrame, false)
  end

  return ComparePartyIndex(firstFrame, secondFrame, descending)
end

local function GetArenaRoster(db)
  if ns.Client.IsForever or db.enabled == false or db.usePartyFramesInArena ~= true then
    return
  end

  local _, instanceType = IsInInstance()
  if instanceType ~= "arena" or not IsInRaid(INSTANCE_GROUP) then
    return
  end

  local playerIndex = UnitInRaid("player", INSTANCE_GROUP)
  local size = GetNumGroupMembers(INSTANCE_GROUP)
  if not issecretvalue(playerIndex) and not issecretvalue(size)
    and type(playerIndex) == "number" and type(size) == "number"
    and playerIndex >= 1 and playerIndex <= size and size <= 5 then
    return playerIndex, size - 1
  end
end

function PartyFrames:IsUsingArenaRoster()
  return self._arenaMemberCount ~= nil
end

local function GetPartyVisibilityDriver(db)
  if PartyFrames:IsUsingArenaRoster() then
    return "[@raid1,exists] show; hide"
  end

  if ns.Client.IsForever then
    if db.hideInRaid == false then
      return db.showSolo == true and "show" or "[@party1,exists][@raid1,exists] show; hide"
    elseif db.showSolo == true then
      return "[@raid1,exists] hide; show"
    end

    return "[@raid1,exists] hide; [@party1,exists] show; hide"
  end

  if db.hideInRaid == false then
    if db.showSolo == true then
      return "show"
    end

    return "[group:party] show; [group:raid] show; hide"
  elseif db.showSolo == true then
    return "[group:raid] hide; show"
  end

  return "[group:party,nogroup:raid] show; hide"
end

local function ShouldProcessPartyGroupEvents(db)
  return db.enabled ~= false
    and (PartyFrames:IsUsingArenaRoster() or db.hideInRaid == false or not IsInRaid())
end

local function GetPartyMoverAnchorPoint(db)
  if db.orientation == "HORIZONTAL" then
    return "LEFT"
  end

  return (db.growthY or "DOWN") == "UP" and "BOTTOM" or "TOP"
end

local function ApplyAnchor(self)
  local db = PartyFrames.db.profile
  local anchor = self.anchor
  local point = db.point or "CENTER"
  local width, height = UFStyle.ResolveFrameSize(db)

  anchor:ClearAllPoints()
  Pixel.Point(anchor, point, _G[db.relativeTo or "UIParent"] or UIParent, db.relativePoint or point, db.x or 0, db.y or 0)

  FrameUtil.UpdateLinearHeaderAnchorSize(self, {
    count = db.showPlayer == true and 5 or 4,
    width = width,
    height = height,
    spacing = Round(db.spacing or 8),
    orientation = db.orientation,
  })

  FrameUtil.EnsureHeaderMover(self, "PartyFrames", "PleebUI_PartyFramesMover", anchor, db, {
    defaultPoint = point,
    defaultRelativePoint = db.relativePoint or point,
    getMoverAnchorPoint = function(_, current)
      return GetPartyMoverAnchorPoint(current)
    end,
    label = "Party Frames",
    moduleKey = "unitFrames",
    moduleLabel = "Unit Frames",
    defaultVisibility = { Solo = false, Raid = false },
    optionsString = "unitframes,party",
    overlayBelowFrame = false,
    getDB = function()
      return PartyFrames.db.profile
    end,
    smartSnap = {
      family = "positionOnly",
      isRuntimeActive = function()
        return PartyFrames:IsEnabled() and PartyFrames.db.profile.enabled ~= false
      end,
    },
    quickSettings = function()
      return ns.UnitFrameTest:OpenQuickSettings("PartyFrames")
    end,
    resetPosition = function()
      local defaults = UFDefaults.GetPartyDefaults().profile
      local current = PartyFrames.db.profile
      current.point = defaults.point
      current.relativeTo = defaults.relativeTo
      current.relativePoint = defaults.relativePoint
      current.x = defaults.x
      current.y = defaults.y
      ApplyAnchor(self)
    end,
    onDragStop = function()
      if ns.TestMode:IsActive() then
        ns.TestMode:Refresh("unitframes", "mover", "uf.partySettings")
      end
    end,
  })
end

local function BuildPartyFrameConfig(db)
  PartyFrameConfig.width = Round(db.width or 170)
  PartyFrameConfig.height = Round(db.height or 36)
  PartyFrameConfig.powerHeight = Round(db.powerHeight or 5)
  PartyFrameConfig.showPower = db.showPower ~= false and PartyFrameConfig.powerHeight > 0

  return PartyFrameConfig
end

local function BuildPartyPetFrameConfig(db, petDB)
  PartyPetFrameConfig.enabled = petDB and petDB.enabled ~= false
  PartyPetFrameConfig.width = Round((petDB and petDB.width) or 90)
  PartyPetFrameConfig.height = Round((petDB and petDB.height) or 16)
  PartyPetFrameConfig.powerHeight = Round((petDB and petDB.powerHeight) or 0)
  PartyPetFrameConfig.showPower = petDB and petDB.showPower == true and PartyPetFrameConfig.powerHeight > 0
  PartyPetFrameConfig.auras = petDB and petDB.trackAuras and db.auras or DISABLED_PET_AURAS
  PartyPetFrameConfig.tracking = petDB and petDB.trackAuras and db.tracking or DISABLED_PET_TRACKING
  PartyPetFrameConfig.portrait = DISABLED_PET_PORTRAIT

  return PartyPetFrameConfig
end

function PartyFrames:GetTestFrameConfig(isPet)
  local db = PartyFrames.db.profile

  if isPet == true then
    local petDB = db.partyPets or {}
    return BuildPartyPetFrameConfig(db, petDB), db, petDB.showPower ~= true
  end

  return BuildPartyFrameConfig(db), db, false
end

local function AnchorPartyPetFrame(pet, member, db)
  pet:ClearAllPoints()
  Pixel.Point(pet, db.anchorPoint or "TOP", member, db.relativePoint or "BOTTOM", db.x or 0, db.y or -2)
end

function PartyFrames:LayoutTestFrames(memberFrames, petFrames, memberCount)
  if InCombatLockdown() then
    return false
  end

  local db = PartyFrames.db.profile
  local anchor = self:EnsureAnchor()
  local width, height = UFStyle.ResolveFrameSize(db)
  local spacing = Round(db.spacing or 8)
  local isHorizontal = db.orientation == "HORIZONTAL"
  local growsUp = not isHorizontal and (db.growthY or "DOWN") == "UP"

  memberCount = math_min(5, math_max(1, tonumber(memberCount) or 1))

  ApplyAnchor(self)
  FrameUtil.UpdateLinearHeaderAnchorSize(self, {
    count = memberCount,
    width = width,
    height = height,
    spacing = spacing,
    orientation = db.orientation,
  })

  local positions = {}
  if GetPartyGroupBy(db) == "ROLE" then
    local orderedFrames = {}
    for index = 1, memberCount do
      orderedFrames[#orderedFrames + 1] = memberFrames[index]
    end

    table_sort(orderedFrames, function(firstFrame, secondFrame)
      local firstRank = UFDefaults.GetRoleSortRank(db.roleSortOrder, firstFrame.__puiTestSample.assignedRole)
      local secondRank = UFDefaults.GetRoleSortRank(db.roleSortOrder, secondFrame.__puiTestSample.assignedRole)
      if firstRank ~= secondRank then
        return firstRank < secondRank
      end

      return firstFrame.__puiTestSample.index < secondFrame.__puiTestSample.index
    end)

    for index, frame in ipairs(orderedFrames) do
      positions[frame] = index
    end
  end

  for index, frame in pairs(memberFrames or {}) do
    frame:SetParent(UIParent)
    frame:ClearAllPoints()

    if index <= memberCount then
      local offset = (positions[frame] or index) - 1

      if isHorizontal then
        Pixel.Point(frame, "LEFT", anchor, "LEFT", offset * (width + spacing), 0)
      elseif growsUp then
        Pixel.Point(frame, "BOTTOM", anchor, "BOTTOM", 0, offset * (height + spacing))
      else
        Pixel.Point(frame, "TOP", anchor, "TOP", 0, -offset * (height + spacing))
      end

      frame:Show()
    else
      frame:Hide()
    end
  end

  local petDB = db.partyPets or {}
  local showPets = petDB.enabled ~= false

  for index, frame in pairs(petFrames or {}) do
    local owner = memberFrames and memberFrames[index]

    frame:SetParent(UIParent)

    if showPets and index <= memberCount and owner then
      AnchorPartyPetFrame(frame, owner, petDB)
      frame:Show()
    else
      frame:ClearAllPoints()
      frame:Hide()
    end
  end

  local previewPets = showPets and petFrames or nil
  if self._petPreviewFrames ~= previewPets then
    self._petPreviewFrames = previewPets
    if self.petMover then
      FrameUtil:RefreshGhostMover("PartyPets")
    end
  end

  return true
end

local function GetPartyProfile()
  return PartyFrames.db.profile
end

local function InvalidatePartyAuraDB()
  PartyFrames._auraDBCache = nil
end

local function BuildPartyAuraDB(unit)
  local cache = PartyFrames._auraDBCache
  if not cache then
    cache = {}
    PartyFrames._auraDBCache = cache
  end

  local configUnit = type(unit) == "string" and unit:match("pet%d+$") and "partypet" or "party"
  local aDB = cache[configUnit]

  if not aDB then
    aDB = ns.UFAuraFilters.BuildGroupedAuraDB("party", GetPartyProfile(), configUnit)
    cache[configUnit] = aDB
  end

  return aDB
end

local function RegisterPartyAuraAvailabilityEvents(frame)
  frame:RegisterEvent("UNIT_AREA_CHANGED", UFAuraContainers.RefreshAvailability)
  frame:RegisterEvent("UNIT_CONNECTION", UFAuraContainers.RefreshAvailability)
  frame:RegisterEvent("UNIT_DISTANCE_CHECK_UPDATE", UFAuraContainers.RefreshAvailability)
  frame:RegisterEvent("UNIT_FLAGS", UFAuraContainers.RefreshAvailability)
  frame:RegisterEvent("UNIT_IN_RANGE_UPDATE", UFAuraContainers.RefreshAvailability)
  frame:RegisterEvent("UNIT_OTHER_PARTY_CHANGED", UFAuraContainers.RefreshAvailability)
  frame:RegisterEvent("UNIT_PHASE", UFAuraContainers.RefreshAvailability)
end

local function UpdatePartyRosterIdentity(frame, refreshElements)
  local unit = frame and frame.__unit
  if not unit then
    return false
  end

  local guid = UnitGUID(unit)
  if issecretvalue(guid) then
    return false
  end

  local rosterGUID = guid or false
  if frame.__puiRosterGUID == rosterGUID then
    return false
  end

  frame.__puiRosterGUID = rosterGUID

  if refreshElements == true and frame.__puiUF_oUFInitialized == true then
    frame:UpdateAllElements("GROUP_ROSTER_UPDATE")
  end

  return true
end

function PartyFrames:Construct_PartyFrames(frame)
  local db = PartyFrames.db.profile
  local cfg = BuildPartyFrameConfig(db)

  frame.__puiGroupKind = "party"
  frame.__puiUseClassColor = db.useClassColor ~= false

  local useRoleIndicators = frame.isChild ~= true
  local configUnit = frame.__unit == "player" and "party" or frame.__unit

  UF:ConstructUnitFrame(frame, configUnit, cfg, {
    db = db,
    groupKind = "party",
    skipPosition = true,
    useClassColor = db.useClassColor ~= false,
    roleConfigProvider = useRoleIndicators and GetPartyProfile or nil,
    roleDefaults = useRoleIndicators and UFDefaults.PartyRoleIcon or nil,
    auraDBBuilder = BuildPartyAuraDB,
  })

  UpdatePartyRosterIdentity(frame, false)
  RegisterPartyAuraAvailabilityEvents(frame)
end

function PartyFrames:Update_PartyFrames(frame)
  local db = PartyFrames.db.profile
  local cfg = BuildPartyFrameConfig(db)

  UF:RefreshUnitFrame(frame, frame.__puiConfigUnit, cfg, {
    db = db,
    groupKind = "party",
    skipPosition = true,
    useClassColor = db.useClassColor ~= false,
    auraDBBuilder = BuildPartyAuraDB,
    rangeOwner = self,
  }, "all")
end

function PartyFrames:Construct_PartyPetFrames(frame)
  local db = PartyFrames.db.profile
  local petDB = db.partyPets or {}
  local unit = frame.__unit
  local cfg = BuildPartyPetFrameConfig(db, petDB)

  frame.isChild = true
  frame.childType = "pet"
  frame.__puiGroupKind = "party"
  frame.__puiUseClassColor = db.useClassColor ~= false
  frame.__puiForceNoPower = petDB.showPower ~= true

  UF:ConstructUnitFrame(frame, unit, cfg, {
    db = db,
    groupKind = "party",
    skipPosition = true,
    useClassColor = db.useClassColor ~= false,
    forceNoPower = petDB.showPower ~= true,
    auraDBBuilder = BuildPartyAuraDB,
  })

  UpdatePartyRosterIdentity(frame, false)
  RegisterPartyAuraAvailabilityEvents(frame)
end

function PartyFrames:Update_PartyPetFrames(frame)
  local db = PartyFrames.db.profile
  local petDB = db.partyPets or {}
  local cfg = BuildPartyPetFrameConfig(db, petDB)

  frame.__puiForceNoPower = petDB.showPower ~= true

  UF:RefreshUnitFrame(frame, frame.__puiConfigUnit, cfg, {
    db = db,
    groupKind = "party",
    skipPosition = true,
    useClassColor = db.useClassColor ~= false,
    forceNoPower = petDB.showPower ~= true,
    auraDBBuilder = BuildPartyAuraDB,
    rangeOwner = self,
  }, "all")
end

function PartyFrames:RegisterStyle()
  if self.styleRegistered then
    return
  end

  self.styleRegistered = true

  oUF:RegisterStyle("PleebUI_PartyFrames", function(frame)
    frame.isChild = nil
    frame.childType = nil

    PartyFrames:Construct_PartyFrames(frame)
  end)

  oUF:RegisterStyle("PleebUI_PartyPetFrames", function(frame)
    frame.isChild = true
    frame.childType = "pet"
    frame.__puiForceNoPower = true

    PartyFrames:Construct_PartyPetFrames(frame)
  end)
end

function PartyFrames:EnsureAnchor()
  if self.anchor then
    return self.anchor
  end

  self.anchor = CreateFrame("Frame", "PleebUI_PartyFramesAnchor", UIParent)
  self.anchor:SetFrameStrata("LOW")
  Pixel.Size(self.anchor, 1, 1)
  return self.anchor
end

function PartyFrames:CreateRuntimeFrames()
  if self.partyFrames and self.partyPlayerFrame and self.petFrames then
    return
  end

  self:RegisterStyle()
  self:EnsureAnchor()

  local previousStyle = oUF:GetActiveStyle()

  self.partyFrames = self.partyFrames or {}

  oUF:SetActiveStyle("PleebUI_PartyFrames")

  for index = 1, 4 do
    if not self.partyFrames[index] then
      local frame = oUF:Spawn("party" .. index, "PleebUI_PartyFrame" .. index)
      frame.partyIndex = index + 1
      frame:SetParent(self.anchor)
      self.partyFrames[index] = frame
    end
  end

  if not self.partyPlayerFrame then
    self.partyPlayerFrame = oUF:Spawn("player", "PleebUI_PartyPlayer")
    self.partyPlayerFrame.partyIndex = 1
    self.partyPlayerFrame:SetParent(self.anchor)
  end

  self.petFrames = self.petFrames or {}

  oUF:SetActiveStyle("PleebUI_PartyPetFrames")

  for index = 1, 4 do
    if not self.petFrames[index] then
      local frame = oUF:Spawn("partypet" .. index, "PleebUI_PartyPet" .. index)
      frame:SetParent(self.anchor)
      frame.__puiForceNoPower = true
      self.petFrames[index] = frame
    end
  end

  oUF:SetActiveStyle(previousStyle)
end

local function BindPartySlot(frame, unit)
  if frame:GetAttribute("unit") ~= unit then
    frame:SetAttribute("unit", unit)
  end
end

local function BindPartyRoster(owner, playerIndex, memberCount)
  owner._arenaPlayerIndex = playerIndex
  owner._arenaMemberCount = memberCount

  -- The secure unit can change while the party slot keeps its configuration.
  for slot = 1, 4 do
    local memberUnit = "party" .. slot
    local petUnit = "partypet" .. slot
    if playerIndex then
      local raidIndex = slot < playerIndex and slot or slot + 1
      memberUnit = slot <= memberCount and "raid" .. raidIndex or nil
      petUnit = slot <= memberCount and "raidpet" .. raidIndex or nil
    end
    BindPartySlot(owner.partyFrames[slot], memberUnit)
    BindPartySlot(owner.petFrames[slot], petUnit)
  end
end

function PartyFrames:LayoutPartyFrames()
  local db = PartyFrames.db.profile
  if not self.anchor or not self.partyFrames then
    return
  end

  local width, height = UFStyle.ResolveFrameSize(db)
  local spacing = Round(db.spacing or 8)
  local isHorizontal = db.orientation == "HORIZONTAL"
  local growsUp = not isHorizontal and (db.growthY or "DOWN") == "UP"
  local frames = {}

  for index = 1, self._arenaMemberCount or 4 do
    local frame = self.partyFrames[index]
    if frame then
      frames[#frames + 1] = frame
    end
  end

  if db.showPlayer == true and self.partyPlayerFrame then
    frames[#frames + 1] = self.partyPlayerFrame
  end

  local roleRanks
  if GetPartyGroupBy(db) == "ROLE" then
    roleRanks = {}

    for _, frame in ipairs(frames) do
      local role = UnitGroupRolesAssigned(frame.__unit)
      if issecretvalue(role) then
        roleRanks = nil
        break
      end

      roleRanks[frame] = UFDefaults.GetRoleSortRank(db.roleSortOrder, role)
    end
  end

  table_sort(frames, function(firstFrame, secondFrame)
    if roleRanks then
      local firstRank = roleRanks[firstFrame]
      local secondRank = roleRanks[secondFrame]
      if firstRank ~= secondRank then
        return firstRank < secondRank
      end

      return ComparePartyIndex(firstFrame, secondFrame, false)
    end

    return ComparePartyFrames(db, firstFrame, secondFrame)
  end)

  for index = 1, #frames do
    local frame = frames[index]
    local offset = index - 1

    frame:ClearAllPoints()
    Pixel.Size(frame, width, height)

    if isHorizontal then
      Pixel.Point(frame, "LEFT", self.anchor, "LEFT", offset * (width + spacing), 0)
    elseif growsUp then
      Pixel.Point(frame, "BOTTOM", self.anchor, "BOTTOM", 0, offset * (height + spacing))
    else
      Pixel.Point(frame, "TOP", self.anchor, "TOP", 0, -offset * (height + spacing))
    end
  end
end



local function IsPartyPetMoverAvailable(owner)
  local db = owner.db.profile
  return owner:IsEnabled() and db.enabled ~= false and db.partyPets.enabled ~= false
end

function PartyFrames:EnsurePetMover()
  local function GetReferencePet()
    local previewPet = self._petPreviewFrames and self._petPreviewFrames[1]
    if previewPet and previewPet:IsShown() then
      return previewPet
    end

    return self.petFrames[1]
  end

  self.petMover = FrameUtil:EnsureGhostMover("PartyPets", {
    frameName = "PleebUI_PartyPetsMover",
    label = "Party Pets",
    moduleKey = "unitFrames",
    moduleLabel = "Unit Frames",
    defaultVisibility = { Solo = false, Raid = false },
    optionsString = "unitframes,party,partypets",
    liveFrame = GetReferencePet,
    getPoint = function(_, pet)
      return "CENTER", pet, "CENTER"
    end,
    shouldShow = function()
      return ns.Flags.IsEditing == true and IsPartyPetMoverAvailable(self)
    end,
    isAvailable = function()
      return IsPartyPetMoverAvailable(self)
    end,
    savePosition = function(mover)
      if InCombatLockdown() then return end

      local x, y = mover:GetCenter()
      local petX, petY = GetReferencePet():GetCenter()
      if not x or not petX then return end

      local petDB = self.db.profile.partyPets
      petDB.x = Round((petDB.x or 0) + x - petX)
      petDB.y = Round((petDB.y or -2) + y - petY)
      self:LayoutPetFrames()
    end,
    resetPosition = function()
      if InCombatLockdown() then return end

      local petDB = self.db.profile.partyPets
      local defaults = UFDefaults.GetPartyDefaults().profile.partyPets
      petDB.x, petDB.y = defaults.x, defaults.y
      self:LayoutPetFrames()
    end,
  })
end

function PartyFrames:LayoutPetFrames()
  local petDB = self.db.profile.partyPets
  if petDB.enabled ~= false then
    for index = 1, self._arenaMemberCount or 4 do
      local pet = self.petFrames and self.petFrames[index]
      local member = self.partyFrames and self.partyFrames[index]

      if pet and member then
        AnchorPartyPetFrame(pet, member, petDB)
      end
    end
  end

  if self._petPreviewFrames then
    local firstPet = self._petPreviewFrames[1]
    if firstPet and firstPet:IsShown() then
      for _, pet in pairs(self._petPreviewFrames) do
        if pet:IsShown() then
          local _, member = pet:GetPoint()
          AnchorPartyPetFrame(pet, member, petDB)
        end
      end
    else
      self._petPreviewFrames = nil
    end
  end

  if self.petMover then
    FrameUtil:RefreshGhostMover("PartyPets")
  elseif self.petFrames then
    self:EnsurePetMover()
  end
end

local function StopPartyFrame(frame)
  if frame:IsEnabled() then
    frame:Disable()
  end
  UF:DisableFrameRuntime(frame)
end

function PartyFrames:ConfigureChildren()
  local db = self.db.profile
  local memberCount = self._arenaMemberCount or 4

  for index = 1, 4 do
    local frame = self.partyFrames[index]
    if index <= memberCount then
      if not frame:IsEnabled() then
        frame:Enable()
      end
      self:Update_PartyFrames(frame)
    else
      StopPartyFrame(frame)
    end
  end

  local player = self.partyPlayerFrame
  if db.showPlayer == true then
    if not player:IsEnabled() then
      player:Enable()
    end
    self:Update_PartyFrames(player)
  else
    StopPartyFrame(player)
  end

  local petDB = db.partyPets
  for index = 1, 4 do
    local pet = self.petFrames[index]
    if index <= memberCount and petDB.enabled ~= false then
      if not pet:IsEnabled() then
        pet:Enable()
      end
      self:Update_PartyPetFrames(pet)
    else
      StopPartyFrame(pet)
    end
  end

  self:LayoutPartyFrames()
  self:LayoutPetFrames()
end

local function RefreshPartyFrameConfiguration(owner, frame, mode)
  local db = PartyFrames.db.profile
  local isPet = frame.childType == "pet"
  local petDB = db.partyPets or {}
  local cfg = isPet and BuildPartyPetFrameConfig(db, petDB) or BuildPartyFrameConfig(db)

  frame.__puiForceNoPower = isPet and petDB.showPower ~= true or nil

  UF:RefreshUnitFrame(frame, frame.__puiConfigUnit, cfg, {
    db = db,
    groupKind = "party",
    skipPosition = true,
    useClassColor = db.useClassColor ~= false,
    forceNoPower = isPet and petDB.showPower ~= true,
    auraDBBuilder = BuildPartyAuraDB,
    rangeOwner = owner,
  }, mode)
end

function PartyFrames:RefreshGroupLayout()
  if not ShouldProcessPartyGroupEvents(PartyFrames.db.profile) then
    return
  end

  if InCombatLockdown() then
    self.pendingGroupUpdate = true
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end

  self:LayoutPartyFrames()
end

local function StopRuntimeFrames(owner)
  if owner.anchor then
    if owner._visibilityDriver then
      UnregisterStateDriver(owner.anchor, "visibility")
      owner._visibilityDriver = nil
    end
    owner.anchor:Hide()
  end

  if owner.partyFrames then
    for _, frame in ipairs(owner.partyFrames) do
      StopPartyFrame(frame)
    end
  end
  if owner.partyPlayerFrame then
    StopPartyFrame(owner.partyPlayerFrame)
  end
  if owner.petFrames then
    for _, frame in ipairs(owner.petFrames) do
      StopPartyFrame(frame)
    end
  end

  if owner.petMover then
    FrameUtil:RefreshGhostMover("PartyPets")
  end

  if owner:IsUsingArenaRoster() then
    BindPartyRoster(owner)
    ns.Modules.RaidFrames:RefreshArenaVisibility()
  end

  owner._initialRefreshComplete = nil
  owner.pendingGroupUpdate = nil
  if #overlayFrames > 0 then
    wipe(overlayFrames)
    refreshOverlays()
  end
end

shutdownFrame:SetScript("OnEvent", function(frame, event)
  frame:UnregisterEvent(event)
  StopRuntimeFrames(PartyFrames)
end)

function PartyFrames:RefreshVisibility()
  ApplyAnchor(self)

  local visibilityDriver = GetPartyVisibilityDriver(self.db.profile)
  if self._visibilityDriver ~= visibilityDriver then
    if self._visibilityDriver then
      UnregisterStateDriver(self.anchor, "visibility")
    end

    RegisterStateDriver(self.anchor, "visibility", visibilityDriver)
    self._visibilityDriver = visibilityDriver
  end
end

local function IteratePartyMemberFrames(owner, callback)
  if owner.partyFrames then
    for index = 1, owner._arenaMemberCount or 4 do
      local frame = owner.partyFrames[index]
      if frame then
        callback(frame)
      end
    end
  end

  if owner.partyPlayerFrame and owner.partyPlayerFrame:IsEnabled() then
    callback(owner.partyPlayerFrame)
  end
end

local function ConfigurePartyRoster(owner, playerIndex, memberCount)
  local wasUsingArenaRoster = owner:IsUsingArenaRoster()
  local rosterChanged = playerIndex ~= owner._arenaPlayerIndex or memberCount ~= owner._arenaMemberCount
  if rosterChanged then
    BindPartyRoster(owner, playerIndex, memberCount)
  end

  local previousDriver = owner._visibilityDriver
  local playerWasEnabled = owner.partyPlayerFrame:IsEnabled()
  owner:RefreshVisibility()
  owner:ConfigureChildren()

  if wasUsingArenaRoster ~= owner:IsUsingArenaRoster() then
    ns.Modules.RaidFrames:RefreshArenaVisibility()
  end

  if refreshOverlays and (rosterChanged or previousDriver ~= owner._visibilityDriver
    or playerWasEnabled ~= owner.partyPlayerFrame:IsEnabled()) then
    wipe(overlayFrames)
    IteratePartyMemberFrames(owner, function(frame)
      overlayFrames[#overlayFrames + 1] = frame
    end)
    refreshOverlays()
  end
end

local function IteratePartyFrames(owner, callback)
  IteratePartyMemberFrames(owner, callback)

  if owner.petFrames then
    for index = 1, owner._arenaMemberCount or 4 do
      callback(owner.petFrames[index])
    end
  end
end

function PartyFrames:RefreshText()
  self._fontRev = (self._fontRev or 0) + 1

  IteratePartyFrames(self, function(frame)
    UFText.RefreshTextForFrame(frame, self._fontRev)
  end)
end

local function RefreshPartyAuraFrame(frame, request)
  local fullRefresh = request.display or request.filters or request.highlight
  local highlightCovered = false

  if fullRefresh then
    UFAuraContainers.RefreshFrame(frame)
  elseif request.displayRequests then
    for _, displayRequest in pairs(request.displayRequests) do
      UFAuraContainers.RefreshFrame(frame, displayRequest)

      if displayRequest.displayID == ns.UFAuraFilters.BUILT_IN_DISPLAY_IDS.DEFAULT_DEBUFF then
        highlightCovered = true
      end
    end
  end

  if (request.highlightState or request.highlightPresentation)
    and not fullRefresh
    and not highlightCovered
  then
    UFAuraContainers.RefreshHighlight(frame)
  end
end

function PartyFrames:RefreshAuraDisplay(flags)
  if not flags
    or (
      flags.highlight ~= true
      and flags.highlightState ~= true
      and flags.highlightPresentation ~= true
    )
  then
    InvalidatePartyAuraDB()
  end

  local request = self._pendingAuraRefresh
  if not request then
    request = {}
    self._pendingAuraRefresh = request
  end

  if flags and flags.highlight then
    request.highlight = true
  end

  if flags and flags.highlightState then
    request.highlightState = true
  end

  if flags and flags.highlightPresentation then
    request.highlightPresentation = true
  end

  if flags and tonumber(flags.displayID) and flags.auraChange ~= "topology" then
    request.displayRequests = request.displayRequests or {}
    local displayID = tonumber(flags.displayID)
    local previousRequest = request.displayRequests[displayID]
    local auraChange = flags.auraChange or "display"

    if previousRequest
      and (previousRequest.auraChange == "sharedAppearance" or auraChange == "sharedAppearance")
    then
      auraChange = "sharedAppearance"
    elseif previousRequest and previousRequest.auraChange ~= auraChange then
      auraChange = "display"
    end

    request.displayRequests[displayID] = {
      displayID = displayID,
      auraChange = auraChange,
      auraType = flags.auraType or (previousRequest and previousRequest.auraType),
    }
  elseif flags and flags.rebuildDB then
    request.filters = true
  elseif not flags
    or (
      flags.highlight ~= true
      and flags.highlightState ~= true
      and flags.highlightPresentation ~= true
    )
  then
    request.display = true
  end

  if self._auraRefreshScheduled then
    return
  end

  self._auraRefreshScheduled = true
  C_Timer.After(0, function()
    self._auraRefreshScheduled = nil

    if not self:IsEnabled() then
      self._pendingAuraRefresh = nil
      return
    end

    local pending = self._pendingAuraRefresh
    self._pendingAuraRefresh = nil
    if not pending then
      return
    end

    IteratePartyFrames(self, function(frame)
      RefreshPartyAuraFrame(frame, pending)
    end)
  end)
end

function PartyFrames:RefreshTextures()
  UFStyle.ResolveMedia(UF)

  IteratePartyFrames(self, function(frame)
    UFStyle.UpdateFrameStyleElement(frame)
  end)
end

function PartyFrames:RefreshMouseoverSettings()
  UFMouseover.InvalidateRuntimeConfigCache()

  IteratePartyFrames(self, function(frame)
    UFMouseover.RefreshFrame(frame)
  end)
end

function PartyFrames:RefreshTargetHighlight()
  IteratePartyFrames(self, function(frame)
    UFFrameGlow.UpdateSharedTargetHighlight(frame)
  end)
end

function PartyFrames:RefreshRoleIcons(flags)
  IteratePartyFrames(self, function(frame)
    if frame.isChild ~= true then
      UFIndicators.RefreshSharedUnitIndicators(frame, flags)
    end
  end)
end

function PartyFrames:RefreshThreat()
  IteratePartyFrames(self, function(frame)
    UFThreat.Refresh(frame)
  end)
end

function PartyFrames:RefreshColors(flags)
  local db = PartyFrames.db.profile

  IteratePartyFrames(self, function(frame)
    frame.__puiUseClassColor = db.useClassColor ~= false
    UF:RefreshFrameColors(frame, flags)
  end)
end

function PartyFrames:RefreshPowerLayout()
  local db = PartyFrames.db.profile

  IteratePartyMemberFrames(self, function(frame)
    frame.__puiUseClassColor = db.useClassColor ~= false

    UF:RefreshFramePowerLayout(frame, BuildPartyFrameConfig(db), {
      db = db,
      groupKind = "party",
    })
  end)
end

function PartyFrames:RefreshLayout()
  if InCombatLockdown() then
    UF.QueueDeferredRefresh(self, "layout")
    return
  end

  if PartyFrames.db.profile.enabled == false then
    return
  end

  ApplyAnchor(self)
  self:LayoutPartyFrames()
  self:LayoutPetFrames()
end

function PartyFrames:RefreshResizeGeometry()
  if InCombatLockdown() then
    UF.QueueDeferredRefresh(self, "resize")
    return
  end

  if PartyFrames.db.profile.enabled == false or not self.partyFrames then
    return
  end

  ApplyAnchor(self)
  self:LayoutPartyFrames()
  self:LayoutPetFrames()
end

function PartyFrames:RefreshFrames(mode)
  mode = mode or "all"

  if InCombatLockdown() then
    UF.QueueDeferredRefresh(self, mode)
    return
  end

  if PartyFrames.db.profile.enabled == false or not self.partyFrames then
    self:Refresh()
    return
  end

  IteratePartyFrames(self, function(frame)
    RefreshPartyFrameConfiguration(self, frame, mode)
  end)

  if mode == "resize" then
    self:RefreshResizeGeometry()
  end
end

function PartyFrames:SafeRefresh(mode)
  if mode == "text" then
    self:RefreshText()
    return
  elseif mode == "range" then
    Range.RefreshRangeOwnerConfig(self, PartyFrames.db.profile.range)
    return
  elseif mode == "layout" then
    self:RefreshLayout()
    return
  elseif mode == "resize" or mode == "appearance" or mode == "data" then
    self:RefreshFrames(mode)
    return
  end

  self:Refresh()
end

function PartyFrames:Refresh()
  if not self:IsEnabled() then
    return
  end

  local db = self.db.profile
  if db.enabled == false and not self._initialRefreshComplete then
    self:UnregisterAllEvents()
    return
  end

  if InCombatLockdown() then
    UF.QueueDeferredRefresh(self, "all")
    return
  end

  if db.enabled == false then
    self:UnregisterAllEvents()
    StopRuntimeFrames(self)
    return
  end

  InvalidatePartyAuraDB()
  self:CreateRuntimeFrames()
  ConfigurePartyRoster(self, GetArenaRoster(db))

  if not self._initialRefreshComplete then
    self:RegisterEvent("GROUP_ROSTER_UPDATE", "RefreshRoster")
    self:RegisterEvent("PLAYER_ROLES_ASSIGNED")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PARTY_MEMBER_ENABLE", "RefreshAuraAvailability")
    self:RegisterEvent("PARTY_MEMBER_DISABLE", "RefreshAuraAvailability")
    self._initialRefreshComplete = true
  end
end

function PartyFrames:RefreshAuraAvailability()
  if not ShouldProcessPartyGroupEvents(self.db.profile) then
    return
  end

  IteratePartyFrames(self, function(frame)
    UFAuraContainers.RefreshAvailability(frame)
  end)
end

function PartyFrames:RefreshRoster()
  local db = self.db.profile
  if db.enabled == false or not self._initialRefreshComplete or not self:IsEnabled() then
    return
  end

  local updateParty = ShouldProcessPartyGroupEvents(db)
  if not updateParty and (ns.Client.IsForever or db.usePartyFramesInArena ~= true) then
    return
  end

  if InCombatLockdown() then
    self.pendingGroupUpdate = true
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end

  local playerIndex, memberCount = GetArenaRoster(db)
  if playerIndex ~= self._arenaPlayerIndex or memberCount ~= self._arenaMemberCount then
    ConfigurePartyRoster(self, playerIndex, memberCount)
    return
  end

  if updateParty then
    IteratePartyFrames(self, function(frame)
      UpdatePartyRosterIdentity(frame, true)
    end)
    self:RefreshAuraAvailability()
    self:RefreshGroupLayout()
  end
end

function PartyFrames:PLAYER_ROLES_ASSIGNED()
  if GetPartyGroupBy(self.db.profile) == "ROLE" then
    self:RefreshGroupLayout()
  end
end

function PartyFrames:PLAYER_ENTERING_WORLD()
  if self._initialRefreshComplete ~= true then
    self.__puiDeferredRefresh = nil
    self.pendingGroupUpdate = nil
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    self:Refresh()
    return
  end

  if self:IsUsingArenaRoster()
    or (not ns.Client.IsForever and self.db.profile.usePartyFramesInArena == true)
  then
    self:RefreshRoster()
  else
    self:RefreshAuraAvailability()
    self:RefreshGroupLayout()
  end
end

function PartyFrames:PLAYER_REGEN_ENABLED()
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")

  local flushed = UF.FlushDeferredRefreshes(self, function(mode)
    self:SafeRefresh(mode)
  end)

  if flushed and not self:IsEnabled() then
    return
  end

  if self.pendingGroupUpdate then
    self.pendingGroupUpdate = nil
    self:RefreshRoster()
  end
end

function PartyFrames:OnInitialize()
  self.db = Addon.PartyFramesDB
end

function PartyFrames:StartRuntime()
  if self.db.profile.enabled == false then
    self:Refresh()
    return
  end

  self:RegisterEvent("PLAYER_ENTERING_WORLD")
  oUF:Factory(function()
    self:Refresh()
  end)
end

function PartyFrames:SetMoversVisible(show)
  if show and not ns.TestMode:IsActive() then
    self:Refresh()
  end

  if self.mover then
    FrameUtil.SetMoverFrameVisible(
      self.mover,
      show == true and self:IsEnabled() and self.db.profile.enabled ~= false
    )
  end

  if self.petMover then
    if show then
      FrameUtil:RefreshGhostMover("PartyPets")
    else
      FrameUtil.SetMoverFrameVisible(self.petMover, false)
    end
  end
end

function PartyFrames:OnEnable()
  shutdownFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
  ns.UFRuntime:ScheduleStart(self)
end

function PartyFrames:OnDisable()
  ns.UFRuntime:Cancel(self)
  self:UnregisterAllEvents()
  self.__puiDeferredRefresh = nil
  self.pendingGroupUpdate = nil
  self._pendingAuraRefresh = nil
  self._auraRefreshScheduled = nil

  if InCombatLockdown() then
    shutdownFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  else
    StopRuntimeFrames(self)
  end
end



local P = select(1, ns.Pleebug:DropIn(PartyFrames, { name = "UnitFrames.Party", trackEmbeddedEvents = true }))


  PartyFrames.Construct_PartyFrames = P:Def("PartyFrames.Construct_PartyFrames", PartyFrames.Construct_PartyFrames)
  PartyFrames.Update_PartyFrames = P:Def("PartyFrames.Update_PartyFrames", PartyFrames.Update_PartyFrames)
  PartyFrames.Construct_PartyPetFrames = P:Def("PartyFrames.Construct_PartyPetFrames", PartyFrames.Construct_PartyPetFrames)
  PartyFrames.Update_PartyPetFrames = P:Def("PartyFrames.Update_PartyPetFrames", PartyFrames.Update_PartyPetFrames)
  PartyFrames.RegisterStyle = P:Def("PartyFrames.RegisterStyle", PartyFrames.RegisterStyle)
  PartyFrames.EnsureAnchor = P:Def("PartyFrames.EnsureAnchor", PartyFrames.EnsureAnchor)
  PartyFrames.CreateRuntimeFrames = P:Def("PartyFrames.CreateRuntimeFrames", PartyFrames.CreateRuntimeFrames)
  PartyFrames.LayoutPartyFrames = P:Def("PartyFrames.LayoutPartyFrames", PartyFrames.LayoutPartyFrames)
  PartyFrames.LayoutPetFrames = P:Def("PartyFrames.LayoutPetFrames", PartyFrames.LayoutPetFrames)
  PartyFrames.GetTestFrameConfig = P:Def("PartyFrames.GetTestFrameConfig", PartyFrames.GetTestFrameConfig)
  PartyFrames.LayoutTestFrames = P:Def("PartyFrames.LayoutTestFrames", PartyFrames.LayoutTestFrames)
  PartyFrames.ConfigureChildren = P:Def("PartyFrames.ConfigureChildren", PartyFrames.ConfigureChildren)
  PartyFrames.RefreshGroupLayout = P:Def("PartyFrames.RefreshGroupLayout", PartyFrames.RefreshGroupLayout)
  PartyFrames.RefreshVisibility = P:Def("PartyFrames.RefreshVisibility", PartyFrames.RefreshVisibility)
  PartyFrames.RefreshText = P:Def("PartyFrames.RefreshText", PartyFrames.RefreshText)
  PartyFrames.RefreshAuraDisplay = P:Def("PartyFrames.RefreshAuraDisplay", PartyFrames.RefreshAuraDisplay)
  PartyFrames.RefreshTextures = P:Def("PartyFrames.RefreshTextures", PartyFrames.RefreshTextures)
  PartyFrames.RefreshMouseoverSettings = P:Def("PartyFrames.RefreshMouseoverSettings", PartyFrames.RefreshMouseoverSettings)
  PartyFrames.RefreshTargetHighlight = P:Def("PartyFrames.RefreshTargetHighlight", PartyFrames.RefreshTargetHighlight)
  PartyFrames.RefreshRoleIcons = P:Def("PartyFrames.RefreshRoleIcons", PartyFrames.RefreshRoleIcons)
  PartyFrames.RefreshThreat = P:Def("PartyFrames.RefreshThreat", PartyFrames.RefreshThreat)
  PartyFrames.RefreshColors = P:Def("PartyFrames.RefreshColors", PartyFrames.RefreshColors)
  PartyFrames.RefreshPowerLayout = P:Def("PartyFrames.RefreshPowerLayout", PartyFrames.RefreshPowerLayout)
  PartyFrames.RefreshLayout = P:Def("PartyFrames.RefreshLayout", PartyFrames.RefreshLayout)
  PartyFrames.RefreshResizeGeometry = P:Def("PartyFrames.RefreshResizeGeometry", PartyFrames.RefreshResizeGeometry)
  PartyFrames.RefreshFrames = P:Def("PartyFrames.RefreshFrames", PartyFrames.RefreshFrames)
  PartyFrames.SafeRefresh = P:Def("PartyFrames.SafeRefresh", PartyFrames.SafeRefresh)
  PartyFrames.Refresh = P:Def("PartyFrames.Refresh", PartyFrames.Refresh)
  PartyFrames.RefreshAuraAvailability = P:Def("PartyFrames.RefreshAuraAvailability", PartyFrames.RefreshAuraAvailability)
  PartyFrames.RefreshRoster = P:Def("PartyFrames.RefreshRoster", PartyFrames.RefreshRoster)
  PartyFrames.PLAYER_ROLES_ASSIGNED = P:Def("PartyFrames.PLAYER_ROLES_ASSIGNED", PartyFrames.PLAYER_ROLES_ASSIGNED)
  PartyFrames.PLAYER_ENTERING_WORLD = P:Def("PartyFrames.PLAYER_ENTERING_WORLD", PartyFrames.PLAYER_ENTERING_WORLD)
  PartyFrames.PLAYER_REGEN_ENABLED = P:Def("PartyFrames.PLAYER_REGEN_ENABLED", PartyFrames.PLAYER_REGEN_ENABLED)
  PartyFrames.OnInitialize = P:Def("PartyFrames.OnInitialize", PartyFrames.OnInitialize)
  PartyFrames.StartRuntime = P:Def("PartyFrames.StartRuntime", PartyFrames.StartRuntime)
  PartyFrames.OnEnable = P:Def("PartyFrames.OnEnable", PartyFrames.OnEnable)
  PartyFrames.SetMoversVisible = P:Def("PartyFrames.SetMoversVisible", PartyFrames.SetMoversVisible)
  PartyFrames.OnDisable = P:Def("PartyFrames.OnDisable", PartyFrames.OnDisable)
  ReadPartyProfile = P:Def("ReadPartyProfile", ReadPartyProfile)
  ReadPartyPetProfile = P:Def("ReadPartyPetProfile", ReadPartyPetProfile)
  GetPartyGroupBy = P:Def("GetPartyGroupBy", GetPartyGroupBy)
  GetPartySortDirection = P:Def("GetPartySortDirection", GetPartySortDirection)
  ComparePartyIndex = P:Def("ComparePartyIndex", ComparePartyIndex)
  ComparePartyNames = P:Def("ComparePartyNames", ComparePartyNames)
  ComparePartyFrames = P:Def("ComparePartyFrames", ComparePartyFrames)
  GetPartyVisibilityDriver = P:Def("GetPartyVisibilityDriver", GetPartyVisibilityDriver)
  ShouldProcessPartyGroupEvents = P:Def("ShouldProcessPartyGroupEvents", ShouldProcessPartyGroupEvents)
  GetPartyMoverAnchorPoint = P:Def("GetPartyMoverAnchorPoint", GetPartyMoverAnchorPoint)
  ApplyAnchor = P:Def("ApplyAnchor", ApplyAnchor)
  BuildPartyFrameConfig = P:Def("BuildPartyFrameConfig", BuildPartyFrameConfig)
  BuildPartyPetFrameConfig = P:Def("BuildPartyPetFrameConfig", BuildPartyPetFrameConfig)
  GetPartyProfile = P:Def("GetPartyProfile", GetPartyProfile)
  InvalidatePartyAuraDB = P:Def("InvalidatePartyAuraDB", InvalidatePartyAuraDB)
  BuildPartyAuraDB = P:Def("BuildPartyAuraDB", BuildPartyAuraDB)
  RegisterPartyAuraAvailabilityEvents = P:Def("RegisterPartyAuraAvailabilityEvents", RegisterPartyAuraAvailabilityEvents)
  UpdatePartyRosterIdentity = P:Def("UpdatePartyRosterIdentity", UpdatePartyRosterIdentity)
  RefreshPartyFrameConfiguration = P:Def("RefreshPartyFrameConfiguration", RefreshPartyFrameConfiguration)
  IteratePartyMemberFrames = P:Def("IteratePartyMemberFrames", IteratePartyMemberFrames)
  IteratePartyFrames = P:Def("IteratePartyFrames", IteratePartyFrames)
  RefreshPartyAuraFrame = P:Def("RefreshPartyAuraFrame", RefreshPartyAuraFrame)

local overlayAPI = _G.MiniAurasApi and _G.MiniAurasApi.v1
if overlayAPI and overlayAPI.RegisterFrameProvider then
  overlayAPI:RegisterFrameProvider({
    Name = "PleebUI Party Frames",
    GetFrames = function()
      return overlayFrames
    end,
    RegisterRefreshFrames = function(callback)
      refreshOverlays = callback
    end,
  })
end

_G.PleebUIAPI:RegisterPlugin("PleebUI_UnitFrames", {
  name = "Unit Frames",
}):RegisterEditModeParticipant("party", {
  order = 110,
  onChanged = function(enable)
    PartyFrames:SetMoversVisible(enable)
  end,
})
