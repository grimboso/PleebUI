local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local class = UnitClassBase("player")
local Extras = {
  hasFormMana = ns.Client.IsForever and class == "DRUID",
  hasTotems = ns.Client.IsForever and class == "SHAMAN",
}
ns.PRDForeverExtras = Extras

local GAP = 2
local MANA_HEIGHT = 5
local ICON_SIZE = 24
local ICON_GAP = 3
local MANA = Enum.PowerType.Mana
local TRACKER = ns.TotemTracker

local function WantsFormMana(profile)
  if not Extras.hasFormMana or profile.primary.hideAlternateMana then return false end
  local form = GetShapeshiftFormID()
  return form == DRUID_CAT_FORM or form == DRUID_BEAR_FORM
end

local function UpdateMana(bar, event, _, token)
  if event and token ~= "MANA" then return end
  if event ~= "UNIT_POWER_UPDATE" then
    bar:SetMinMaxValues(0, UnitPowerMax("player", MANA))
  end
  bar:SetValue(UnitPower("player", MANA))
end

local function CreateManaBar(parent)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar.background = bar:CreateTexture(nil, "BACKGROUND")
  bar.background:SetAllPoints()
  local color = PowerBarColor.MANA
  bar:SetStatusBarColor(color.r, color.g, color.b)
  return bar
end

local function StyleManaBar(bar, profile)
  local config = profile.primary
  bar:SetStatusBarTexture(ns.BarWidget.ResolveStatusBarTexture(config.texture))
  bar.background:SetColorTexture(unpack(config.style.bgColor))
end

local function CreateTotemRow(parent)
  local row = CreateFrame("Frame", nil, parent)
  local count = GetNumTotemSlots()
  row.icons = {}
  for slot = 1, count do
    local cell = CreateFrame("Frame", nil, row)
    cell:SetSize(ICON_SIZE, ICON_SIZE)
    cell:SetPoint("CENTER", row, "CENTER", (slot - (count + 1) / 2) * (ICON_SIZE + ICON_GAP), 0)
    local background = cell:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.08, 0.08, 0.08, 0.8)
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetAllPoints()
    cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.text:SetPoint("CENTER")
    row.icons[slot] = cell
  end
  return row
end

local function UpdateTotems(row)
  for slot, cell in ipairs(row.icons) do
    local totem = TRACKER.activeSlots[slot]
    cell.icon:SetShown(totem ~= nil)
    if totem then
      cell.icon:SetTexture(totem.icon or 134400)
      if cell.duration ~= totem.duration then
        cell.duration = totem.duration
        cell.binding:SetDuration(totem.duration)
        cell.binding:Enable()
      end
    elseif cell.duration then
      cell.duration = nil
      cell.binding:Disable()
      cell.text:SetText("")
    end
  end
end

local function StopMana()
  local bar = Extras.mana
  if bar and bar:IsShown() then
    bar:UnregisterAllEvents()
    bar:Hide()
  end
end

local function StopTotems()
  local row = Extras.totems
  if row and row:IsShown() then
    TRACKER:UnregisterListener(row)
    for _, cell in ipairs(row.icons) do
      cell.duration = nil
      cell.binding:Disable()
      cell.text:SetText("")
    end
    row:Hide()
  end
end

function Extras.Stop()
  StopMana()
  StopTotems()
end

function Extras.RefreshManaStyle(profile)
  local bar = Extras.mana
  if bar and bar:IsShown() then
    StyleManaBar(bar, profile)
  end
end

function Extras.RefreshManaVisibility(owner)
  if not Extras.hasFormMana or not owner._puiRuntimeStarted then return end
  local shown = Extras.mana ~= nil and Extras.mana:IsShown()
  if shown ~= WantsFormMana(owner.db.profile) then
    owner:ApplyLayout()
  end
end

local function AnchorRow(row, parent, point, offset, height)
  row:ClearAllPoints()
  row:SetPoint(point .. "LEFT", parent, point .. "LEFT", 0, offset)
  row:SetPoint(point .. "RIGHT", parent, point .. "RIGHT", 0, offset)
  row:SetHeight(height)
end

function Extras.Layout(owner, profile, swingHeight)
  local extraHeight = 0
  if owner._puiRuntimeStarted and Extras.hasTotems and profile.showTotems then
    local row = Extras.totems
    if not row then
      row = CreateTotemRow(owner.frame)
      row:Hide()
      for _, cell in ipairs(row.icons) do
        cell.binding = ns.BarWidget.CreateDurationBinding(cell.text)
      end
      Extras.totems = row
    end
    AnchorRow(row, owner.frame, "BOTTOM", swingHeight, ICON_SIZE)
    if not row:IsShown() then
      row:Show()
      TRACKER:RegisterListener(row, UpdateTotems, true)
    end
    extraHeight = ICON_SIZE + GAP
  else
    StopTotems()
  end

  if owner._puiRuntimeStarted and WantsFormMana(profile) then
    local bar = Extras.mana
    if not bar then
      bar = CreateManaBar(owner.frame)
      bar:Hide()
      bar:SetScript("OnEvent", UpdateMana)
      Extras.mana = bar
    end
    AnchorRow(bar, owner.frame, "BOTTOM", swingHeight + extraHeight, MANA_HEIGHT)
    StyleManaBar(bar, profile)
    if not bar:IsShown() then
      bar:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
      bar:RegisterUnitEvent("UNIT_MAXPOWER", "player")
      UpdateMana(bar)
      bar:Show()
    end
    extraHeight = extraHeight + MANA_HEIGHT + GAP
  else
    StopMana()
  end
  return extraHeight
end

function Extras.LayoutPreview(box, root, profile, offset)
  local height = 0
  if WantsFormMana(profile) then
    local bar = box.foreverMana
    if not bar then
      bar = CreateManaBar(root)
      bar:SetMinMaxValues(0, 100)
      bar:SetValue(65)
      box.foreverMana = bar
    end
    StyleManaBar(bar, profile)
    AnchorRow(bar, root, "TOP", -offset - GAP, MANA_HEIGHT)
    bar:Show()
    height = MANA_HEIGHT + GAP
  elseif box.foreverMana then
    box.foreverMana:Hide()
  end
  if Extras.hasTotems and profile.showTotems then
    local row = box.foreverTotems
    if not row then
      row = CreateTotemRow(root)
      box.foreverTotems = row
      local spells = { 8071, 5394, 3599, 8512 }
      for slot, cell in ipairs(row.icons) do
        local spellID = spells[slot]
        if spellID then
          cell.icon:SetTexture(C_Spell.GetSpellTexture(spellID))
          cell.text:SetText(tostring(12 * slot))
        end
      end
    end
    AnchorRow(row, root, "TOP", -offset - height - GAP, ICON_SIZE)
    row:Show()
    height = height + ICON_SIZE + GAP
  elseif box.foreverTotems then
    box.foreverTotems:Hide()
  end
  return height
end

local SwingTimer = {}
ns.PRDSwingTimer = SwingTimer
SwingTimer.available = ns.Client.IsForever and C_EventUtils.IsEventValid("PLAYER_SWING")

if not SwingTimer.available then return end

local PRD = ns.Modules.PRD
local oUF = ns.oUF
local SwingType = Enum.PlayerSwingType
local queuedAttackIDs = ({
  WARRIOR = { 78, 845 },
  DRUID = { 6807 },
  HUNTER = { 2973 },
})[UnitClassBase("player")]
SwingTimer.hasQueuedAttack = queuedAttackIDs ~= nil
local QUEUE_COLOR = { 1, 0.76, 0.26, 1 }
local ROWS = {
  { swingType = SwingType.MainHand, colorKey = "mainHandColor" },
  { swingType = SwingType.OffHand, colorKey = "offHandColor" },
  { swingType = SwingType.Ranged, colorKey = "rangedColor" },
}
local ROW_GAP = 2
local EVENTS = {
  "WEAPON_SLOT_CHANGED", "PLAYER_ENTERING_WORLD",
  "PLAYER_DEAD", "PLAYER_LEAVE_COMBAT", "PLAYER_REGEN_ENABLED", "STOP_AUTOREPEAT_SPELL",
}

local function PositionWindupZone(row, width)
  if row.windupFraction then
    row.windupZone:SetWidth(width * row.windupFraction)
  end
end

local function UpdateWindupZone(row, config)
  local show = config.showWindup and row.swingSeconds ~= nil
  row.windupFraction = show and math.min(1, config.windupLead / row.swingSeconds) or nil
  PositionWindupZone(row, row:GetWidth())
  row.windupZone:SetShown(show)
  row.windupEdge:SetShown(show)
end

local function PaintQueuedAttack(row, config, queued)
  row.fill:SetStatusBarColor(unpack(queued and QUEUE_COLOR or config.mainHandColor))
  if queued then
    row.background:SetColorTexture(0.60, 0.34, 0.08, 0.85)
  else
    row.background:SetColorTexture(0, 0, 0, 0.65)
  end
end

local function RefreshQueuedAttack(container)
  local queued = false
  if container.config.highlightQueuedAttack and container.queueSpellNames then
    for _, name in ipairs(container.queueSpellNames) do
      local current = C_Spell.IsCurrentSpell(name)
      if not issecretvalue(current) and current then
        queued = true
        break
      end
    end
  end
  if queued ~= container.queued then
    container.queued = queued
    PaintQueuedAttack(container.byType[SwingType.MainHand], container.config, queued)
  end
end

local function CreateRows(parent, driver, postUpdate)
  local container = CreateFrame("Frame", nil, parent)
  container:Hide()
  container.rows = {}
  container.byType = {}

  for index, definition in ipairs(ROWS) do
    local row = CreateFrame("Frame", nil, container)
    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.65)
    local fillParent = CreateFrame("Frame", nil, row)
    fillParent:SetAllPoints()
    local fill
    if driver then
      fill = driver:CreateSwingElement(definition.swingType)
      fill:SetParent(fillParent)
      fill.direction = Enum.StatusBarTimerDirection.RemainingTime
      fill.PostUpdate = postUpdate
      fill.prdRow = row
      fill.prdContainer = container
    else
      fill = CreateFrame("StatusBar", nil, fillParent)
    end
    fill:SetAllPoints()
    fill:SetFrameLevel(row:GetFrameLevel())
    fill:Hide()
    local text = fill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    row.background = background
    row.fill = fill
    row.fillParent = fillParent
    row.text = text
    if driver then
      fill.Time = text
    end
    if definition.swingType == SwingType.Ranged then
      local zone = fill:CreateTexture(nil, "ARTWORK", nil, 1)
      zone:SetPoint("TOPLEFT", fill)
      zone:SetPoint("BOTTOMLEFT", fill)
      zone:SetColorTexture(1, 0.42, 0.12, 0.48)
      local edge = fill:CreateTexture(nil, "ARTWORK", nil, 2)
      edge:SetPoint("TOPRIGHT", zone)
      edge:SetPoint("BOTTOMRIGHT", zone)
      edge:SetWidth(ns.Pixel.GetOnePixel())
      edge:SetColorTexture(1, 0.70, 0.26, 1)
      row.windupZone = zone
      row.windupEdge = edge
      zone:Hide()
      edge:Hide()
      row:SetScript("OnSizeChanged", PositionWindupZone)
    end
    container.rows[index] = row
    container.byType[definition.swingType] = row
  end
  return container
end

local function LayoutRows(container, config)
  local texture = ns.BarWidget.ResolveStatusBarTexture(config.texture)
  local font = ns.OptionsUtil.FetchFontPath(config.font)
  local rowHeight = ns.Pixel.Round(config.height)
  local height = 0
  for index, row in ipairs(container.rows) do
    row:SetShown(row.available == true)
    if row.available then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -height)
      row:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -height)
      row:SetHeight(rowHeight)
      row.fill:SetStatusBarTexture(texture)
      if row == container.byType[SwingType.MainHand] then
        PaintQueuedAttack(row, config, container.queued)
      else
        row.fill:SetStatusBarColor(unpack(config[ROWS[index].colorKey]))
      end
      PRD:ApplyBarBorder(row, PRD:GetBarBorderThickness(config, row), config.borderColor)
      row.text:SetFont(font, config.fontSize, "OUTLINE")
      row.text:SetShown(config.showCountdown)
      if row.windupZone then UpdateWindupZone(row, config) end
      height = height + rowHeight + ROW_GAP
    end
  end
  return height - ROW_GAP
end

local function ClearRow(row)
  row.swingSeconds = nil
  row.fillParent:Hide()
end

local function SetWeaponAvailability(row, speed)
  -- Attack speeds may be restricted in combat. Keep the last readable state.
  if issecretvalue(speed) then return false end
  local available = speed ~= nil and speed > 0
  if row.available == available then return false end
  row.available = available
  if not available then ClearRow(row) end
  return true
end

local function RefreshWeapons(container)
  local _, offHand, ranged = UnitAttackSpeed("player")
  local offHandChanged = SetWeaponAvailability(container.byType[SwingType.OffHand], offHand)
  local rangedChanged = SetWeaponAvailability(container.byType[SwingType.Ranged], ranged)
  return offHandChanged or rangedChanged
end

local function LayoutChangedWeapons(container)
  if container.config.detached then
    container:SetHeight(LayoutRows(container, container.config))
  else
    PRD:ApplyLayout()
  end
end

local function PostSwingUpdate(fill, event, swingType, duration)
  if event ~= "PLAYER_SWING" or issecretvalue(duration) or not duration or duration <= 0 then
    return
  end

  local row, container = fill.prdRow, fill.prdContainer
  if not row.available then
    row.available = true
    LayoutChangedWeapons(container)
  end
  row.fillParent:Show()
  if swingType == SwingType.Ranged then
    row.swingSeconds = duration
    UpdateWindupZone(row, container.config)
  elseif swingType == SwingType.MainHand and container.queued then
    RefreshQueuedAttack(container)
  end
end

local function OnEvent(container, event)
  if event == "ACTIONBAR_UPDATE_STATE" then
    RefreshQueuedAttack(container)
  elseif event == "UNIT_INVENTORY_CHANGED" or event == "UNIT_ATTACK_SPEED" or event == "PLAYER_REGEN_ENABLED" then
    if RefreshWeapons(container) then LayoutChangedWeapons(container) end
    if event == "PLAYER_REGEN_ENABLED" then RefreshQueuedAttack(container) end
  elseif event == "PLAYER_LEAVE_COMBAT" then
    ClearRow(container.byType[SwingType.MainHand])
    ClearRow(container.byType[SwingType.OffHand])
    RefreshQueuedAttack(container)
  elseif event == "STOP_AUTOREPEAT_SPELL" then
    ClearRow(container.byType[SwingType.Ranged])
  else
    for _, row in ipairs(container.rows) do
      ClearRow(row)
    end
    if RefreshWeapons(container) then LayoutChangedWeapons(container) end
    RefreshQueuedAttack(container)
  end
end

local driverStyle = "PleebUI_PRDSwingDriver"
local spawnOnCombatEnd = CreateFrame("Frame")
spawnOnCombatEnd:SetScript("OnEvent", function(frame)
  frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
  PRD:ApplyLayout()
end)

local function CreateSwingDriver()
  local previousStyle = oUF:GetActiveStyle()
  oUF:RegisterStyle(driverStyle, function(frame)
    frame.dontExpose = true
    frame:EnableMouse(false)
    frame:SetSize(1, 1)
    frame:SetPoint("TOPLEFT", UIParent)
  end)
  oUF:SetActiveStyle(driverStyle)

  -- Only this spawn skips suppression of the Blizzard player frame.
  local driver = oUF.Spawn({ DisableBlizzard = function() end }, "player", driverStyle)
  ClickCastFrames[driver] = nil
  if previousStyle then
    oUF:SetActiveStyle(previousStyle)
  end
  return driver
end

function SwingTimer.Stop()
  spawnOnCombatEnd:UnregisterEvent("PLAYER_REGEN_ENABLED")
  local container = SwingTimer.container
  if not container or not container.active then return end
  container.active = false
  container.config = nil
  container.queued = nil
  container:UnregisterAllEvents()
  container.driver:DisableElement("Swing")
  if container.stockSwingTimer and container.stockSwingTimer ~= "0" and C_CVar.GetCVar("showSwingTimer") == "0" then
    C_CVar.SetCVar("showSwingTimer", container.stockSwingTimer)
  end
  container.stockSwingTimer = nil
  container:Hide()
  for _, row in ipairs(container.rows) do
    ClearRow(row)
  end
end

function SwingTimer.Layout(parent, enabled, config)
  if not enabled then
    SwingTimer.Stop()
    return 0
  end

  local container = SwingTimer.container
  if not container then
    if InCombatLockdown() then
      spawnOnCombatEnd:RegisterEvent("PLAYER_REGEN_ENABLED")
      return 0
    end
    local driver = CreateSwingDriver()
    container = CreateRows(parent, driver, PostSwingUpdate)
    container.driver = driver
    SwingTimer.container = container
    container:SetScript("OnEvent", OnEvent)
    container.byType[SwingType.MainHand].available = true
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:AddBreakpoint({ threshold = 0, format = "%.1f" })
    for _, row in ipairs(container.rows) do
      row.fill.Time.formatter = formatter
      ClearRow(row)
    end
  end
  container.config = config
  if not container.active then
    container.active = true
    container.stockSwingTimer = C_CVar.GetCVar("showSwingTimer")
    container.driver:EnableElement("Swing")
    RefreshWeapons(container)
    FrameUtil.RegisterFrameForEvents(container, EVENTS)
    container:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    container:RegisterUnitEvent("UNIT_ATTACK_SPEED", "player")
  end
  if queuedAttackIDs and config.highlightQueuedAttack then
    if not container.queueSpellNames then
      container.queueSpellNames = {}
      for _, spellID in ipairs(queuedAttackIDs) do
        local name = C_Spell.GetSpellName(spellID)
        if not issecretvalue(name) and name then
          container.queueSpellNames[#container.queueSpellNames + 1] = name
        end
      end
    end
    container:RegisterEvent("ACTIONBAR_UPDATE_STATE")
  elseif queuedAttackIDs then
    container:UnregisterEvent("ACTIONBAR_UPDATE_STATE")
  end
  RefreshQueuedAttack(container)
  container:ClearAllPoints()
  if config.detached then
    local anchor = config.anchor
    container:SetParent(UIParent)
    container:SetPoint(anchor.point, UIParent, anchor.point, anchor.x, anchor.y)
    container:SetWidth(ns.Pixel.Round(config.width))
  else
    container:SetParent(parent)
    container:SetPoint("BOTTOMLEFT")
    container:SetPoint("BOTTOMRIGHT")
  end
  local height = LayoutRows(container, config)
  container:SetHeight(height)
  container:Show()
  return config.detached and 0 or height + ROW_GAP
end

function SwingTimer.LayoutPreview(box, root, enabled, config, offset)
  local container = box.swingTimerPreview
  if not enabled then
    if container then container:Hide() end
    return 0
  end
  if not container then
    container = CreateRows(root)
    box.swingTimerPreview = container
    for index, row in ipairs(container.rows) do
      row.available = true
      row.fill:SetMinMaxValues(0, 1)
      row.fill:SetValue(1 - index * 0.2)
      row.fill:Show()
      row.text:SetText(string.format("%.1f", 4 - index))
    end
    container.byType[SwingType.Ranged].swingSeconds = 2.5
  end
  container.queued = SwingTimer.hasQueuedAttack and config.highlightQueuedAttack
  container:SetParent(root)
  container:ClearAllPoints()
  if config.detached then
    container:SetPoint("TOP", root, "TOP", 0, -offset - ROW_GAP)
    container:SetWidth(config.width)
  else
    container:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -offset - ROW_GAP)
    container:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, -offset - ROW_GAP)
  end
  local height = LayoutRows(container, config)
  container:SetHeight(height)
  container:Show()
  return height + ROW_GAP
end
