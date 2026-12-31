local _, ns = ...
local Addon = ns.Addon
local BarWidget = ns.BarWidget
local FrameUtil = ns.FrameUtil
local Round = ns.Pixel.Round
local Dragonriding = Addon:NewModule("Dragonriding", "NumyAceEvent-3.0")
ns.Modules.Dragonriding = Dragonriding
ns.Registry.Modules.Dragonriding = Dragonriding

local P = ns.Pleebug:DropIn(Dragonriding, { name = "Modules.Dragonriding" })

local MOVER_KEY = "Dragonriding"
local WIDTH_FIELD = { name = "Width", min = 120, max = 800 }
local HEIGHT_FIELD = { name = "Height", min = 6, max = 60 }
local BLANK_TEXTURE = "Interface\\Buttons\\WHITE8x8"
local VIGOR_SPELL_ID = 372608
local SECOND_WIND_SPELL_ID = 425782
local WHIRLING_SURGE_SPELL_ID = 361584
local SPEED_UPDATE_INTERVAL = 0.25
local EASE_OUT = Enum.StatusBarInterpolation.ExponentialEaseOut
local ELAPSED = Enum.StatusBarTimerDirection.ElapsedTime

local function SeedDB(root)
  root.dragonriding = root.dragonriding or {}
  local db = root.dragonriding

  if db.enabled == nil then db.enabled = true end
  if db.width == nil then db.width = 300 end
  if db.height == nil then db.height = 20 end
  if db.texture == nil then db.texture = "Pleebar" end
  if db.showSegments == nil then db.showSegments = true end
  if db.segmentThickness == nil then db.segmentThickness = 2 end
  if db.showVigorText == nil then db.showVigorText = true end
  if db.showSpeedText == nil then db.showSpeedText = true end

  if db.point == nil then db.point = "CENTER" end
  if db.relativeTo == nil then db.relativeTo = "UIParent" end
  if db.relativePoint == nil then db.relativePoint = "CENTER" end
  if db.x == nil then db.x = 0 end
  if db.y == nil then db.y = 350 end

  db.barColor = db.barColor or { 0.2, 0.8, 1.0, 1.0 }
  db.bgColor = db.bgColor or { 0.08, 0.08, 0.08, 0.85 }
  db.borderColor = db.borderColor or { 0, 0, 0, 1 }

  if db.swEnabled == nil then db.swEnabled = true end
  if db.swHeight == nil then db.swHeight = 8 end
  if db.swGap == nil then db.swGap = 2 end
  db.swColor = db.swColor or { 1.0, 0.8, 0.2, 1.0 }

  if db.wsEnabled == nil then db.wsEnabled = true end
  db.wsColor = db.wsColor or { 0.65, 0.45, 1.0, 1.0 }

  return db
end

local seededDB

local function GetDB()
  local root = Addon.db.profile
  if not seededDB or root.dragonriding ~= seededDB then seededDB = SeedDB(root) end
  return seededDB
end

-- frame is the vigor bar. The other two bars hang below it and are hidden with it.
local frame, vigorBar, secondWindBar, surgeBar, vigorText, speedText
-- The mover stays visible in Edit Mode while the bars are hidden.
local mover
local gliding = false
local speedTicker
local spellEventsRegistered = false

local function CreateBar(parent)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar.background = bar:CreateTexture(nil, "BACKGROUND")
  bar.background:SetAllPoints(bar)
  bar.border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
  bar.border:SetPoint("TOPLEFT", -1, 1)
  bar.border:SetPoint("BOTTOMRIGHT", 1, -1)
  bar.border:SetBackdrop({ edgeFile = BLANK_TEXTURE, edgeSize = 1 })
  return bar
end

local function StyleBar(bar, db, color, texture)
  bar:SetStatusBarTexture(texture)
  bar:SetStatusBarColor(unpack(color))
  bar.background:SetColorTexture(unpack(db.bgColor))
  bar.border:SetBackdropBorderColor(unpack(db.borderColor))
end

-- Full charges fill the bar itself. A second bar behind the last full charge shows the one that recharges.
local function CreateChargeBar(parent, spellID, emptyCharges)
  local bar = CreateBar(parent)
  bar.spellID = spellID
  bar.maxCharges = emptyCharges
  bar.emptyCharges = emptyCharges
  bar.markers = {}
  bar.recharge = CreateFrame("StatusBar", nil, bar)
  bar.recharge:SetFrameLevel(bar:GetFrameLevel())
  bar.recharge:Hide()
  return bar
end

local function LayoutCharges(bar)
  local db = GetDB()
  local width, height = bar:GetSize()
  local segmentWidth = width / math.max(1, bar.maxCharges)
  local thickness = Round(math.max(1, db.segmentThickness))
  local markerCount = db.showSegments and bar.maxCharges - 1 or 0

  for index = 1, math.max(markerCount, #bar.markers) do
    local marker = bar.markers[index]
    if not marker then
      marker = bar:CreateTexture(nil, "ARTWORK", nil, 3)
      marker:SetColorTexture(0, 0, 0, 0.75)
      bar.markers[index] = marker
    end
    marker:SetShown(index <= markerCount)
    marker:ClearAllPoints()
    marker:SetPoint("LEFT", bar, "LEFT", Round(index * segmentWidth - thickness * 0.5), 0)
    marker:SetSize(thickness, height)
  end

  local fill = bar:GetStatusBarTexture()
  bar.recharge:ClearAllPoints()
  bar.recharge:SetPoint("LEFT", fill, "RIGHT")
  bar.recharge:SetPoint("TOP", bar, "TOP")
  bar.recharge:SetPoint("BOTTOM", bar, "BOTTOM")
  bar.recharge:SetWidth(Round(segmentWidth))
end
LayoutCharges = P:Def("LayoutCharges", LayoutCharges)

local function StyleChargeBar(bar, db, color, texture)
  StyleBar(bar, db, color, texture)
  bar.recharge:SetStatusBarTexture(texture)
  bar.recharge:SetStatusBarColor(unpack(color))
  LayoutCharges(bar)
end

-- Returns the current charges, which can be a secret value.
local function RefreshCharges(bar)
  local charges = C_Spell.GetSpellCharges(bar.spellID)
  local current, maxCharges = 0, bar.emptyCharges
  if charges then
    current, maxCharges = charges.currentCharges, charges.maxCharges
  end
  if bar.maxCharges ~= maxCharges then
    bar.maxCharges = maxCharges
    LayoutCharges(bar)
  end

  bar:SetMinMaxValues(0, math.max(1, maxCharges))
  bar:SetValue(current)

  local duration = charges and charges.isActive and C_Spell.GetSpellChargeDuration(bar.spellID)
  if duration then
    bar.recharge:SetMinMaxValues(0, 1)
    bar.recharge:SetTimerDuration(duration, EASE_OUT, ELAPSED)
  end
  bar.recharge:SetShown(duration ~= nil and duration ~= false)
  return current
end
RefreshCharges = P:Def("RefreshCharges", RefreshCharges)

local function RefreshVigor()
  local current = RefreshCharges(vigorBar)
  vigorText:SetFormattedText("%d/%d", current, vigorBar.maxCharges)
end

local function RefreshSecondWind()
  if not GetDB().swEnabled then return end
  RefreshCharges(secondWindBar)
  secondWindBar:SetShown(secondWindBar.maxCharges > 0)
end

local function RefreshSurge()
  if not GetDB().wsEnabled then return end
  local duration = C_Spell.GetSpellCooldownDuration(WHIRLING_SURGE_SPELL_ID, true)
  if duration then
    surgeBar:SetMinMaxValues(0, 1)
    surgeBar:SetTimerDuration(duration, EASE_OUT, ELAPSED)
  else
    BarWidget.StopTimerBar(surgeBar)
    surgeBar:SetValue(1, EASE_OUT)
  end
end
RefreshSurge = P:Def("RefreshSurge", RefreshSurge)

local function RefreshSpeed()
  local _, _, speed = C_PlayerInfo.GetGlidingInfo()
  speedText:SetFormattedText("%d%%", math.floor(math.max(0, speed) * 14.285 + 0.5))
end
RefreshSpeed = P:DefCallback("RefreshSpeed", RefreshSpeed)

local function SetSpeedTicking(want)
  if want and not speedTicker then
    speedTicker = C_Timer.NewTicker(SPEED_UPDATE_INTERVAL, RefreshSpeed)
  elseif speedTicker and not want then
    speedTicker:Cancel()
    speedTicker = nil
  end
end

local function SetSpellEvents(want)
  if want == spellEventsRegistered then return end
  spellEventsRegistered = want
  if want then
    Dragonriding:RegisterEvent("SPELL_UPDATE_CHARGES", "OnChargesChanged")
    Dragonriding:RegisterEvent("SPELL_UPDATE_COOLDOWN", "OnCooldownChanged")
  else
    Dragonriding:UnregisterEvent("SPELL_UPDATE_CHARGES")
    Dragonriding:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
  end
end

local function IsPreviewing()
  return ns.Flags.IsEditing and FrameUtil.IsMoverPreviewVisible(MOVER_KEY)
end

local function AnchorMover()
  local db = GetDB()
  mover:ClearAllPoints()
  mover:SetPoint(db.point, _G[db.relativeTo] or UIParent, db.relativePoint, db.x, db.y)
end

local function ApplyStyle()
  local db = GetDB()
  local width, height = Round(db.width), Round(db.height)
  local gap, smallHeight = Round(math.max(0, db.swGap)), Round(math.max(1, db.swHeight))
  local texture = BarWidget.ResolveStatusBarTexture(db.texture)

  frame:SetSize(width, height)
  frame:ClearAllPoints()
  if IsPreviewing() then
    -- The mover is being dragged, so the bars follow it.
    frame:SetPoint("CENTER", mover, "CENTER")
  else
    frame:SetPoint(db.point, _G[db.relativeTo] or UIParent, db.relativePoint, Round(db.x), Round(db.y))
    AnchorMover()
  end

  vigorText:SetShown(db.showVigorText)
  speedText:SetShown(db.showSpeedText)
  vigorBar:SetSize(width, height)
  StyleChargeBar(vigorBar, db, db.barColor, texture)

  local lowest, moverHeight = frame, height
  if db.swEnabled then
    secondWindBar:ClearAllPoints()
    secondWindBar:SetPoint("TOPLEFT", lowest, "BOTTOMLEFT", 0, -gap)
    secondWindBar:SetSize(width, smallHeight)
    StyleChargeBar(secondWindBar, db, db.swColor, texture)
    lowest, moverHeight = secondWindBar, moverHeight + gap + smallHeight
  else
    secondWindBar:Hide()
  end
  if db.wsEnabled then
    surgeBar:ClearAllPoints()
    surgeBar:SetPoint("TOPLEFT", lowest, "BOTTOMLEFT", 0, -gap)
    surgeBar:SetSize(width, smallHeight)
    StyleBar(surgeBar, db, db.wsColor, texture)
    surgeBar:Show()
    moverHeight = moverHeight + gap + smallHeight
  else
    surgeBar:Hide()
  end
  mover:SetSize(width, moverHeight)
end
ApplyStyle = P:Def("ApplyStyle", ApplyStyle)

local function SavePosition(movedFrame)
  local db = GetDB()
  db.point, db.relativeTo, db.relativePoint = "CENTER", "UIParent", "CENTER"
  db.x, db.y = FrameUtil.GetMoverOffsets(movedFrame)
end

local function BuildQuickSettings()
  local db = GetDB()
  local function Slider(key, field)
    return {
      type = "slider", field = field,
      get = function() return db[key] end,
      set = function(value)
        db[key] = math.floor(value)
        ApplyStyle()
      end,
    }
  end
  return {
    ownerKey = MOVER_KEY,
    title = "Skyriding",
    description = "Live Skyriding bar settings.",
    controls = {
      Slider("width", WIDTH_FIELD),
      Slider("height", HEIGHT_FIELD),
      {
        type = "statusbar", label = "Texture",
        values = ns.OptionsUtil.BuildStatusbarValues(false),
        get = function() return db.texture end,
        set = function(value)
          db.texture = value
          ApplyStyle()
        end,
      },
    },
  }
end

local function CreateFrames()
  frame = CreateFrame("Frame", "PUI_DragonridingFrame", UIParent)
  frame:SetFrameStrata("LOW")
  frame:SetFrameLevel(1)
  frame:SetClampedToScreen(true)
  frame:Hide()

  vigorBar = CreateChargeBar(frame, VIGOR_SPELL_ID, 6)
  vigorBar:SetPoint("CENTER", frame, "CENTER")
  vigorText = vigorBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  vigorText:SetPoint("LEFT", vigorBar, "LEFT", 4, 0)
  speedText = vigorBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  speedText:SetPoint("RIGHT", vigorBar, "RIGHT", -4, 0)

  secondWindBar = CreateChargeBar(frame, SECOND_WIND_SPELL_ID, 0)
  surgeBar = CreateBar(frame)

  mover = CreateFrame("Frame", "PUI_DragonridingMover", UIParent, "BackdropTemplate")
  mover.__puiEditMoverHelper = true
  mover:SetFrameStrata("HIGH")
  mover:SetClampedToScreen(true)
  local background = mover:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(mover)
  background:SetColorTexture(0, 0, 0, 0.35)
  mover:Hide()

  AnchorMover()
  ApplyStyle()
end
CreateFrames = P:Def("CreateFrames", CreateFrames)

local function RefreshState()
  local enabled = GetDB().enabled
  local blizzardEditing = Addon:IsBlizzardEditModeActive()
  gliding = enabled and not blizzardEditing and C_PlayerInfo.GetGlidingInfo()
  SetSpellEvents(gliding)
  if blizzardEditing and mover then mover:Hide() end

  local shown = gliding or (enabled and not blizzardEditing and IsPreviewing())
  if not shown then
    SetSpeedTicking(false)
    if frame then frame:Hide() end
    return
  end

  if not frame then CreateFrames() end
  frame:Show()
  RefreshVigor()
  RefreshSecondWind()
  RefreshSurge()
  RefreshSpeed()
  SetSpeedTicking(gliding and GetDB().showSpeedText)
end
RefreshState = P:Def("RefreshState", RefreshState)

function Dragonriding:OnChargesChanged()
  RefreshVigor()
  RefreshSecondWind()
end

function Dragonriding:OnCooldownChanged(_, spellID, baseSpellID)
  if spellID == nil or spellID == WHIRLING_SURGE_SPELL_ID or baseSpellID == WHIRLING_SURGE_SPELL_ID then
    RefreshSurge()
  end
end

function Dragonriding:Refresh()
  if GetDB().enabled then
    self:RegisterEvent("PLAYER_IS_GLIDING_CHANGED", RefreshState, self)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", RefreshState, self)
  else
    self:UnregisterEvent("PLAYER_IS_GLIDING_CHANGED")
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
  end
  if ns.Flags.IsEditing then self:EnsureMover() end
  if frame then ApplyStyle() end
  RefreshState()
end

function Dragonriding:OnEnable()
  self:Refresh()
end

function Dragonriding:OnDisable()
  self:UnregisterEvent("PLAYER_IS_GLIDING_CHANGED")
  self:UnregisterEvent("PLAYER_ENTERING_WORLD")
  gliding = false
  SetSpellEvents(false)
  SetSpeedTicking(false)
  if frame then
    frame:Hide()
    mover:Hide()
  end
end

-- Without the bars there is nothing to move, so a disabled display has no mover.
function Dragonriding:EnsureMover()
  local enabled = GetDB().enabled
  if not frame then
    if not enabled then return end
    CreateFrames()
  end

  if not self.moverRegistered then
    self.moverRegistered = true
    FrameUtil:RegisterMover(MOVER_KEY, mover, {
      label = "Skyriding",
      moduleKey = "skyriding",
      moduleLabel = "Skyriding",
      defaultVisibility = { Party = false, Raid = false },
      isAvailable = function() return GetDB().enabled end,
      onPreviewVisibilityChanged = function() Dragonriding:Refresh() end,
      useOverlayDrag = true,
      optionsString = "Dragonriding",
      smartSnap = {
        family = "positionOnly",
        isRuntimeActive = function() return GetDB().enabled end,
      },
      savePosition = SavePosition,
      onDragStop = ApplyStyle,
      resetPosition = function()
        local db = GetDB()
        db.point, db.relativeTo, db.relativePoint = "CENTER", "UIParent", "CENTER"
        db.x, db.y = 0, 350
        AnchorMover()
        ApplyStyle()
      end,
      quickSettings = BuildQuickSettings,
    })
  end
  FrameUtil.SetMoverFrameVisible(mover, enabled and ns.Flags.IsEditing)
end

function Dragonriding:SetMoversVisible()
  if frame then self:EnsureMover() end
  self:Refresh()
end

local function BuildOptions()
  local options = ns.OptionsUtil.NewBuilder({
    Get = GetDB,
    Changed = function() Addon:ApplyOptionsChange("Dragonriding", {}) end,
  })
  local InlineGroup = ns.OptionsUtil.InlineGroup
  local function SegmentsOff(db) return not db.showSegments end
  local function SmallBarsOff(db) return not db.swEnabled and not db.wsEnabled end

  return {
    type = "group",
    name = "Skyriding",
    order = 30,
    arg = { puiExplicit = true },
    args = {
      general = InlineGroup("Behaviour", 10, {
        enabled = options:Toggle("enabled", { name = "Enable skyriding bar", order = 10 }),
        swEnabled = options:Toggle("swEnabled", { name = "Show Second Wind", order = 20 }),
        wsEnabled = options:Toggle("wsEnabled", { name = "Show Whirling Surge", order = 30 }),
        showVigorText = options:Toggle("showVigorText", { name = "Show vigor text", order = 40 }),
        showSpeedText = options:Toggle("showSpeedText", { name = "Show speed text", order = 50 }),
      }),
      vigor = InlineGroup("Vigor bar", 20, {
        width = options:Range("width", { field = WIDTH_FIELD, order = 10 }),
        height = options:Range("height", { field = HEIGHT_FIELD, order = 20 }),
        texture = options:Texture("texture", { name = "Texture", order = 30 }),
        barColor = options:Color("barColor", { name = "Color", order = 40 }),
        showSegments = options:Toggle("showSegments", { name = "Show segments", order = 50 }),
        segmentThickness = options:Range("segmentThickness", {
          name = "Segment thickness", order = 60, min = 1, max = 6, disabled = SegmentsOff,
        }),
      }),
      secondary = InlineGroup("Secondary bars", 50, {
        swHeight = options:Range("swHeight", { name = "Height", order = 20, min = 4, max = 16, disabled = SmallBarsOff }),
        swGap = options:Range("swGap", { name = "Spacing", order = 30, min = 0, max = 10, disabled = SmallBarsOff }),
        swColor = options:Color("swColor", {
          name = "Second Wind color", order = 40, disabled = function(db) return not db.swEnabled end,
        }),
        wsColor = options:Color("wsColor", {
          name = "Whirling Surge color", order = 70, disabled = function(db) return not db.wsEnabled end,
        }),
      }),
    },
  }
end
BuildOptions = P:Def("BuildOptions", BuildOptions)

_G.PleebUIAPI:RegisterPlugin("PleebUI_Skyriding", {
  name = "Skyriding",
}):RegisterEditModeParticipant("runtime", {
  order = 140,
  onChanged = function()
    Dragonriding:SetMoversVisible()
  end,
})

Addon:RegisterOptionsSection("Dragonriding", function()
  return { GetOptions = BuildOptions }
end, 30, "Skyriding", nil, {
  preview = false,
})
