local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Core = ns.ActionBarsCore
local FrameUtil = ns.FrameUtil
local Theme = ns.Theme
local StatusBars = {}
local definitions = {
  {
    label = ns.Client.IsForever and "Primary Tracking Bar" or "Experience Bar",
    moverKey = "PUI_ExperienceBar",
  },
}

if ns.Client.IsForever then
  definitions[2] = {
    label = "Honor Bar",
    moverKey = "PUI_HonorBar",
  }
end

local reputationBar = {
  label = "Reputation Bar",
  moverKey = "PUI_ReputationBar",
}
definitions[#definitions + 1] = reputationBar

local containers = {}
local running = false
local shuttingDown = false
local atMaxLevel = false
local combatEvents = CreateFrame("Frame")

local logoutEvents = CreateFrame("Frame")
logoutEvents:RegisterEvent("PLAYER_LOGOUT")
logoutEvents:SetScript("OnEvent", function()
  shuttingDown = true
end)

local function GetSettings()
  return Core:GetDB().experienceBar
end

local function GetSlotPosition(slot)
  if atMaxLevel and slot.container == containers[1].container then
    return definitions[1]
  end
  return slot.definition
end

function StatusBars:IsEnabled()
  -- enabled has no default, so an explicit choice is always saved. Unset styles only the experience bar.
  local settings = GetSettings()
  return not shuttingDown
    and settings ~= nil
    and settings.enabled ~= false
end

function StatusBars:AreOtherBarsEnabled()
  if not self:IsEnabled() then return false end
  local settings = GetSettings()
  if settings.otherBars ~= nil then
    return settings.otherBars
  end
  return settings.enabled == true
end

local function IsDefinitionEnabled(definition)
  if definition == definitions[1] then
    return StatusBars:IsEnabled()
  end
  return StatusBars:AreOtherBarsEnabled()
end

local function ShouldShowMover(definition)
  if not running or not ns.Flags.IsEditing or not StatusBars:IsEnabled() then return false end
  local primary = containers[1].active
  if primary then
    if GetSlotPosition(primary) == definition then return true end
    if primary.definition == definition then return false end
  end
  if definition == definitions[1] and GetSettings().enabled == nil then
    return GameRulesUtil.CanShowExperienceBar()
  end
  return IsDefinitionEnabled(definition)
end

local function ApplyFill(slot)
  local status = slot.bar.StatusBar
  status:SetStatusBarTexture(slot.fillTexture)
  status:SetStatusBarColor(slot.fillRed, slot.fillGreen, slot.fillBlue, slot.fillAlpha)
end

local function ApplyText(slot)
  local settings = GetSettings()
  if not settings then return end

  local bar = slot.bar
  local mode = settings.text
  if mode ~= "blizzard" then
    bar.OverlayFrame.Text:SetShown(mode == "always")
  end
end

local function HideChrome(slot)
  local container = slot.container
  local frame = container.BarFrameTexture
  local atlas = frame:GetAtlas()
  if atlas then
    slot.original.frameAtlas = atlas
    frame:SetTexture(nil)
  end
  frame:Hide()
  local dividers = container.HorizontalDividersPool
  if not dividers then return end
  for divider in dividers:EnumerateActive() do
    local texture = divider.BarDividerTexture
    if slot.dividerShown[texture] == nil then
      slot.dividerShown[texture] = texture:IsShown()
    end
    texture:Hide()
  end
end

local function UpdateTicks(slot, settings)
  if not settings.showTicks then
    if slot.ticks then
      for _, tick in ipairs(slot.ticks) do
        tick:Hide()
      end
    end
    return
  end

  local backdrop = slot.backdrop
  local pixel = ns.Pixel.GetOnePixel()
  slot.ticks = slot.ticks or {}
  for index = 1, 9 do
    local tick = slot.ticks[index]
    if not tick then
      tick = backdrop:CreateTexture(nil, "OVERLAY")
      tick:SetColorTexture(0, 0, 0, 0.55)
      slot.ticks[index] = tick
    end
    local x = ns.Pixel.Round(settings.width * index / 10)
    tick:ClearAllPoints()
    tick:SetPoint("TOPLEFT", backdrop, "TOPLEFT", x, 0)
    tick:SetPoint("BOTTOMLEFT", backdrop, "BOTTOMLEFT", x, 0)
    tick:SetWidth(pixel)
    tick:Show()
  end
end

local function ApplyPosition(bar, position)
  position.frame = bar
  Core:ApplyBarPosition(position)
  position.frame = nil
end

local function ApplyGeometry(slot)
  if shuttingDown then return end

  local bar = slot.bar
  local settings = GetSettings()
  if not settings then return end

  UpdateTicks(slot, settings)
  bar:SetSize(settings.width, settings.height)
  bar.StatusBar:SetSize(settings.width, settings.height)
  if slot.rested then
    slot.rested:SetHeight(settings.height)
  end
  ApplyPosition(bar, GetSlotPosition(slot))
  bar:UpdateTick()
end

local function ReplaceAnimationMask(status, previousMask, mask)
  local flare, levelUp = status.GainFlareAnimationTexture, status.LevelUpTexture
  flare:RemoveMaskTexture(previousMask)
  levelUp:RemoveMaskTexture(previousMask)
  flare:AddMaskTexture(mask)
  levelUp:AddMaskTexture(mask)
end

local function RestoreSlot(slot)
  local original = slot.original
  if not original then return end
  slot.original = nil

  local container, bar = slot.container, slot.bar
  local status = bar.StatusBar
  bar:ClearAllPoints()
  bar:SetPoint(unpack(original.point))
  bar:SetSize(unpack(original.size))
  status:SetSize(unpack(original.statusSize))

  local frame = container.BarFrameTexture
  -- Blizzard may have already set the atlas for the next bar in this container.
  if original.frameAtlas and not frame:GetAtlas() then
    frame:SetAtlas(original.frameAtlas)
  end
  frame:SetShown(original.frameShown)
  for texture, shown in pairs(slot.dividerShown) do
    texture:SetShown(shown)
  end
  wipe(slot.dividerShown)
  if original.backgroundAtlas then
    status.Background:SetAtlas(original.backgroundAtlas)
  end
  ReplaceAnimationMask(status, slot.animationMask, status.AnimationMask)
  status:SetStatusBarTexture(original.fill)
  status:SetStatusBarColor(unpack(original.fillColor))

  local rested = slot.rested
  if rested then
    rested:SetAtlas(original.restedAtlas)
    rested:SetHeight(original.restedHeight)
    rested:SetVertexColor(unpack(original.restedColor))
  end
  bar.OverlayFrame.Text:SetFont(unpack(original.font))
  slot.backdrop:Hide()
  slot.background:Hide()
  bar:UpdateTick()
  bar:UpdateTextVisibility()
end

local function StyleSlot(slot)
  local bar = slot.bar
  local status = bar.StatusBar
  local rested = slot.rested
  local label = bar.OverlayFrame.Text

  if not slot.original then
    local fill = status:GetStatusBarTexture()
    slot.original = {
      point = { bar:GetPoint(1) },
      size = { bar:GetSize() },
      statusSize = { status:GetSize() },
      frameShown = slot.container.BarFrameTexture:IsShown(),
      backgroundAtlas = status.Background:GetAtlas(),
      fill = fill:GetAtlas() or fill:GetTexture(),
      fillColor = { status:GetStatusBarColor() },
      font = { label:GetFont() },
    }
    status.Background:SetTexture(nil)
    if not slot.animationMask then
      local mask = status:CreateMaskTexture()
      mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      mask:SetAllPoints(status)
      slot.animationMask = mask
    end
    -- Keep gain animations clipped to the skinned bar instead of the native silhouette.
    ReplaceAnimationMask(status, status.AnimationMask, slot.animationMask)
    if rested then
      slot.original.restedAtlas = rested:GetAtlas()
      slot.original.restedHeight = rested:GetHeight()
      slot.original.restedColor = { rested:GetVertexColor() }
    end
  end

  local settings = GetSettings()
  local skin = Core:GetDB().skin
  slot.fillTexture = Theme.GetBarTexture()
  slot.fillRed, slot.fillGreen, slot.fillBlue, slot.fillAlpha = unpack(settings.fillColor)
  if not slot.backdrop then
    local backdrop = CreateFrame("Frame", nil, bar)
    backdrop:SetAllPoints(bar)
    backdrop:SetFrameLevel(bar:GetFrameLevel() + 1)
    local background = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
    background:SetAllPoints(bar)
    slot.backdrop = backdrop
    slot.background = background
  end

  HideChrome(slot)
  slot.background:SetColorTexture(unpack(skin.frameBgColor))
  Theme.ApplyStatusBarBorder(slot.backdrop, {
    thickness = skin.frameBorderSize,
    color = skin.frameBorderColor,
  })
  slot.backdrop:Show()
  slot.background:Show()
  if rested then
    rested:SetTexture(slot.fillTexture)
    rested:SetVertexColor(unpack(settings.restedColor))
  end
  label:SetFont(ns.OptionsUtil.FetchFontPath(nil, true), skin.fontSize, skin.fontOutline)
  ApplyGeometry(slot)
  ApplyFill(slot)
  if slot.updateOverlayText and settings.text == "always" then
    slot.updateOverlayText(bar)
  end
  bar:UpdateTextVisibility()
end

local function SyncContainer(record, refresh)
  if shuttingDown or not GetSettings() then return end

  local active = record.active
  local shown = record.slots[record.container:GetShownBar()]
  local wanted = running and shown and IsDefinitionEnabled(shown.definition) and shown or nil
  if active == wanted and (not wanted or not refresh) then return end
  if InCombatLockdown() then
    combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end

  -- Restore the container's shared art before styling a different bar in it.
  if active and active ~= wanted then
    RestoreSlot(active)
  end
  record.active = wanted
  if wanted then
    StyleSlot(wanted)
  end
  return active ~= wanted
end

local function AttachBar(record, bar, definition)
  local slot = { container = record.container, bar = bar, definition = definition, dividerShown = {} }
  record.slots[bar] = slot

  hooksecurefunc(bar, "UpdateTextVisibility", function()
    if shuttingDown then return end

    if slot.original then
      ApplyText(slot)
    end
  end)
  -- Blizzard can commit a pending faction texture after a reputation animation.
  hooksecurefunc(bar.StatusBar, "SetBarTexture", function(status, _, deferUntilNextLevel)
    if slot.original and not deferUntilNextLevel then
      local fill = status:GetStatusBarTexture()
      slot.original.fill = fill:GetAtlas() or fill:GetTexture()
      ApplyFill(slot)
    end
  end)
  return slot
end

local function AttachContainer(container)
  local record = { container = container, slots = {} }
  containers[#containers + 1] = record
  local barTypes = StatusTrackingBarInfo.BarsEnum
  local experience = container.bars[barTypes.Experience]
  local xpSlot = AttachBar(record, experience, definitions[1])
  xpSlot.rested = experience.ExhaustionLevelFillBar

  if ns.Client.IsForever then
    local honor = container.bars[barTypes.Honor]
    local honorSlot = AttachBar(record, honor, definitions[2])
    honorSlot.updateOverlayText = honor.UpdateOverlayFrameText
  end
  AttachBar(record, container.bars[barTypes.Reputation], reputationBar)

  hooksecurefunc(container, "ApplyPendingBarToShow", function()
    if SyncContainer(record) and ns.Flags.IsEditing and atMaxLevel and record == containers[1] then
      FrameUtil:RefreshGhostMover(definitions[2].moverKey)
      FrameUtil:RefreshGhostMover(reputationBar.moverKey)
    end
  end)

  local function PreserveChrome()
    local active = record.active
    if active and container:GetShownBar() == active.bar then
      HideChrome(active)
    end
  end

  hooksecurefunc(container, "UpdateShownState", PreserveChrome)
  if container.UpdateDividers then
    hooksecurefunc(container, "UpdateDividers", PreserveChrome)
  end

  if container.ResizeContainerBars then
    hooksecurefunc(container, "ResizeContainerBars", function()
      local active = record.active
      if not active then return end
      local bar, original = active.bar, active.original
      original.size[1], original.size[2] = bar:GetSize()
      original.statusSize[1], original.statusSize[2] = bar.StatusBar:GetSize()
      if container:GetShownBar() == bar then
        if InCombatLockdown() then
          combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
          ApplyGeometry(active)
        end
      end
    end)
  end
end

local function ApplyMoverPosition(position)
  if InCombatLockdown() then
    combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
    return false
  end

  for _, record in ipairs(containers) do
    local slot = record.active
    if slot and GetSlotPosition(slot) == position then
      ApplyPosition(slot.bar, position)
    end
  end
  return true
end

function StatusBars:Update()
  if shuttingDown or not GetSettings() then return end

  for _, record in ipairs(containers) do
    SyncContainer(record, true)
  end
  if not InCombatLockdown() then
    for _, definition in ipairs(definitions) do
      FrameUtil:RefreshGhostMover(definition.moverKey)
    end
  end
end

combatEvents:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  StatusBars:Update()
end)

function StatusBars:Refresh()
  running = true
  local manager = StatusTrackingBarManager
  if not manager then return end

  if ns.Client.IsForever then
    atMaxLevel = GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
  end

  if #containers == 0 then
    if ns.Client.IsForever then
      hooksecurefunc(manager, "UpdateBarsShown", function()
        if not running then return end
        local isMaxLevel = GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
        if atMaxLevel ~= isMaxLevel then
          atMaxLevel = isMaxLevel
          StatusBars:Update()
        end
      end)
    end
    for _, container in ipairs(manager.barContainers) do
      AttachContainer(container)
    end
    for index, definition in ipairs(definitions) do
      local moverKey = definition.moverKey
      definition.defaultPoint = function()
        local y = 30 + (index - 1) * (GetSettings().height + 6)
        return { "BOTTOM", "UIParent", "BOTTOM", 0, y }
      end
      FrameUtil:EnsureGhostMover(moverKey, {
        frameName = moverKey .. "Mover",
        label = definition.label,
        moduleKey = "actionBars",
        moduleLabel = "Action Bars",
        optionsString = "ACTIONBARS,experienceBar",
        getSize = function()
          local settings = GetSettings()
          return settings.width, settings.height
        end,
        getPoint = function()
          return Core:GetSavedPoint(definition)
        end,
        shouldShow = function()
          return ShouldShowMover(definition)
        end,
        savePosition = function(mover)
          definition.frame = mover
          Core:SaveMoverPosition(definition, mover)
          definition.frame = nil
          -- A group move saves each mover in turn, before its peers have saved their new positions.
          ApplyMoverPosition(definition)
        end,
        resetPosition = function()
          Core:GetDB().movers[moverKey] = nil
          if ApplyMoverPosition(definition) then
            FrameUtil:RefreshGhostMover(moverKey)
          end
        end,
      })
    end
  end

  self:Update()
end

function StatusBars:Disable()
  running = false
  self:Update()
end

ns.ActionStatusBars = StatusBars
Core:RegisterSubsystem("statusBars", StatusBars)
