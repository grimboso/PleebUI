local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local CustomIcons = {}
ns.PCMCustomIcons = CustomIcons

local UIParent = UIParent
local GameTooltip = GameTooltip
local C_Timer = C_Timer
local C_Secrets = C_Secrets
local Presentation = ns.Presentation
local AuraSlotDriver = ns.AuraSlotDriver
local AuraWidget = ns.AuraWidget
local Glow = ns.Glow
local BarWidget = ns.BarWidget
local IconSkin = ns.IconSkin
local FrameUtil = ns.FrameUtil
local Round = ns.Pixel.Round

local records = {}
local pendingAuraTracks = {}
local pendingAuraStyles = {}
local retiredCandidates = { includeSpellIDs = { [0] = true } }
local BLIZZARD_BORDER_TEXTURE = "Interface\\Buttons\\UI-Quickslot2"
local EDIT_MODE_PREVIEW_ALPHA = 0.5

local CopyColor = ns.Util.CopyColor
local CopyValue = ns.Util.CopyValue
local UnpackColor = ns.Util.UnpackColor
local Clamp = ns.Util.Clamp
local SpellSetsMatch = ns.PCMPresentation.SpellSetsMatch

local function ApplyTextAnchor(fontString, parent, point, x, y)
  fontString:ClearAllPoints()
  fontString:SetPoint(point, parent, point, x, y)
end

local function ApplyFont(fontString, parent, icon, count)
  local baseSize = count and icon.countFontSize or icon.fontSize
  local scale = count and icon.countTextScale or icon.durationTextScale
  local point = count and icon.countTextAnchor or icon.durationTextAnchor
  local x = count and icon.countTextX or icon.durationTextX
  local y = count and icon.countTextY or icon.durationTextY

  ns.Theme.SetRuntimeFont(fontString, ns.OptionsUtil.FetchFontPath(icon.font), baseSize * scale / 100, icon.outline)
  fontString:SetTextColor(UnpackColor(count and icon.countTextColor or icon.durationTextColor))
  fontString:SetShadowColor(0, 0, 0, 1)
  fontString:SetShadowOffset(1, -1)
  ApplyTextAnchor(fontString, parent, point, x, y)
end

local function ApplyAnchor(frame, icon, defaultY)
  local pos = icon.pos
  frame:ClearAllPoints()
  if pos.point then
    frame:SetPoint(pos.point, UIParent, pos.relPoint, Round(pos.x), Round(pos.y))
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, Round(defaultY))
  end
end

local function SaveAnchor(frame, icon)
  local x, y = FrameUtil.GetMoverOffsets(frame)
  icon.pos.point = "CENTER"
  icon.pos.rel = "UIParent"
  icon.pos.relPoint = "CENTER"
  icon.pos.x = Round(x)
  icon.pos.y = Round(y)
end

local function SetTooltip(frame, record)
  frame:EnableMouse(record.icon.showTooltip == true)
  frame:SetScript("OnEnter", record.icon.showTooltip == true and function(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(record.spellID)
    GameTooltip:Show()
  end or nil)
  frame:SetScript("OnLeave", record.icon.showTooltip == true and function()
    GameTooltip:Hide()
  end or nil)
end

local function ApplyChrome(frame, icon)
  local background = frame.__puiCustomIconBackground
  if not background then
    background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(frame)
    frame.__puiCustomIconBackground = background
  end

  local blizzardBorder = frame.__puiCustomIconBlizzardBorder
  if not blizzardBorder then
    blizzardBorder = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    blizzardBorder:SetTexture(BLIZZARD_BORDER_TEXTURE)
    blizzardBorder:SetPoint("TOPLEFT", frame, "TOPLEFT", -12, 12)
    blizzardBorder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 12, -12)
    frame.__puiCustomIconBlizzardBorder = blizzardBorder
  end

  background:SetColorTexture(UnpackColor(icon.backgroundColor))
  if icon.chromeStyle == "BLIZZARD" then
    BarWidget.ApplyBorder(frame, 0, { 0, 0, 0, 0 })
    blizzardBorder:Show()
  elseif icon.chromeStyle == "SQUARE" then
    BarWidget.ApplyBorder(frame, 1, CopyColor(icon.borderColor))
    blizzardBorder:Hide()
  else
    BarWidget.ApplyBorder(frame, icon.borderSize, CopyColor(icon.borderColor))
    blizzardBorder:Hide()
  end
end

local function ApplyIconCrop(texture, icon)
  if icon.chromeStyle == "SQUARE" then
    texture:SetTexCoord(0, 1, 0, 1)
  else
    texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
end

local function StopStateGlow(record)
  if record.stateGlow then
    Glow.Hide(record.stateGlow)
  end
end

local function ApplyStateGlow(record, active)
  if record.kind == "aura" or record.runtimeEnabled ~= true or not record.parts.frame:IsShown() then
    StopStateGlow(record)
    return
  end

  local icon = record.icon
  local style, color, design = icon.readyGlowStyle, icon.readyGlowColor, icon.readyGlowDesign
  if active == true then
    style, color, design = icon.cooldownGlowStyle, icon.cooldownGlowColor, icon.cooldownGlowDesign
  end
  if style == "NONE" then
    StopStateGlow(record)
    return
  end

  if not record.stateGlow then
    record.stateGlow = Glow.Attach(record.parts.frame, 8)
  end
  Glow.Show(record.stateGlow, style, color, design)
end

local function GetContextAlpha(record)
  if ns.PCMCustomBars.IsHiddenByRules(record.cfg) then
    return 0
  end
  if record.icon.combatOnly == true and not record.inCombat then
    return record.icon.outOfCombatAlpha / 100
  end
  return 1
end

-- Aura buttons are not children of the icon, so an icon hidden by its settings switches its slots off.
local function SetAuraSlotActive(record, slotKey, active)
  record.activeSlots[slotKey] = active == true
  if record[slotKey] then
    AuraSlotDriver:SetSlotActive(record[slotKey], active == true and not record.contextHidden)
  end
end

local function UpdateContext(record)
  local alpha = GetContextAlpha(record)
  record.contextAlpha = alpha
  local hidden = alpha <= 0
  if record.contextHidden ~= hidden then
    record.contextHidden = hidden
    for slotKey, active in pairs(record.activeSlots) do
      SetAuraSlotActive(record, slotKey, active)
    end
  end
end

local BuildQuickSettings
BuildQuickSettings = function(record, moverFrame)
  local icon = record.icon
  local chargeKind = record.kind == "charge"
  local controls = {}

  local function RefreshStyle()
    CustomIcons:RefreshStyle(record.key)
  end

  local function RefreshPanel()
    C_Timer.After(0, function()
      if ns.Flags.IsEditing == true then
        ns.EditModeQuickSettings:Refresh(
          record.moverKey,
          moverFrame,
          function(frame)
            return BuildQuickSettings(record, frame)
          end
        )
      end
    end)
  end

  controls[#controls + 1] = {
    type = "slider",
    label = "Button size",
    min = 20,
    max = 96,
    step = 1,
    commitOnRelease = true,
    get = function() return icon.size end,
    set = function(value)
      icon.size = value
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "select",
    label = "Show icon",
    values = chargeKind and {
      ALWAYS = "Always",
      ACTIVE = "While recharging",
      INACTIVE = "At full charges",
    } or {
      ALWAYS = "Always",
      ACTIVE = "While cooling down",
      INACTIVE = "While ready",
    },
    sorting = { "ALWAYS", "ACTIVE", "INACTIVE" },
    get = function() return icon.visibility end,
    set = function(value)
      icon.visibility = value
      RefreshStyle()
      RefreshPanel()
    end,
  }

  controls[#controls + 1] = {
    type = "toggle",
    label = "Only show in combat",
    get = function() return icon.combatOnly == true end,
    set = function(value)
      icon.combatOnly = value == true
      RefreshStyle()
      RefreshPanel()
    end,
  }

  if icon.combatOnly == true then
    controls[#controls + 1] = {
      type = "slider",
      label = "Out-of-combat opacity",
      min = 0,
      max = 100,
      step = 1,
      get = function() return icon.outOfCombatAlpha end,
      set = function(value)
        icon.outOfCombatAlpha = Round(value)
        RefreshStyle()
      end,
    }
  end

  if icon.visibility ~= "ACTIVE" then
    controls[#controls + 1] = {
      type = "slider",
      label = chargeKind and "Full-charge opacity" or "Ready opacity",
      min = 0,
      max = 100,
      step = 1,
      get = function() return icon.readyAlpha end,
      set = function(value)
        icon.readyAlpha = Round(value)
        RefreshStyle()
      end,
    }
    controls[#controls + 1] = {
      type = "toggle",
      label = chargeKind and "Grayscale at full charges" or "Grayscale while ready",
      get = function() return icon.desaturateReady == true end,
      set = function(value)
        icon.desaturateReady = value == true
        RefreshStyle()
      end,
    }
  end

  if icon.visibility ~= "INACTIVE" then
    controls[#controls + 1] = {
      type = "slider",
      label = chargeKind and "Recharging opacity" or "Cooldown opacity",
      min = 0,
      max = 100,
      step = 1,
      get = function() return icon.onCooldownAlpha end,
      set = function(value)
        icon.onCooldownAlpha = Round(value)
        RefreshStyle()
      end,
    }
    controls[#controls + 1] = {
      type = "toggle",
      label = chargeKind and "Grayscale while recharging" or "Grayscale on cooldown",
      get = function() return icon.desaturateCooldown == true end,
      set = function(value)
        icon.desaturateCooldown = value == true
        RefreshStyle()
      end,
    }
  end

  controls[#controls + 1] = {
    type = "select",
    label = "Timer display",
    tooltip = "Tracks how long the buff remains active, then shows the spell cooldown or charge recharge. Choose cooldown or recharge only to skip buff duration.",
    values = { AUTOMATIC = "Buff duration while active", COOLDOWN = chargeKind and "Recharge only" or "Spell cooldown only" },
    sorting = { "AUTOMATIC", "COOLDOWN" },
    get = function() return icon.activeAuraEnabled == true and "AUTOMATIC" or "COOLDOWN" end,
    set = function(value)
      icon.activeAuraEnabled = value == "AUTOMATIC"
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "toggle",
    label = "Show timer swipe",
    get = function() return icon.showSwipe == true end,
    set = function(value)
      icon.showSwipe = value == true
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "toggle",
    label = "Show countdown",
    get = function() return icon.showDuration == true end,
    set = function(value)
      icon.showDuration = value == true
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "select",
    label = "Icon style",
    values = {
      PLEEBUI = "PleebUI",
      SQUARE = "Square",
      BLIZZARD = "Blizzard",
    },
    sorting = { "PLEEBUI", "SQUARE", "BLIZZARD" },
    get = function() return icon.chromeStyle end,
    set = function(value)
      icon.chromeStyle = value
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "slider",
    label = "Border size",
    min = 0,
    max = 8,
    step = 1,
    get = function() return icon.borderSize end,
    set = function(value)
      icon.borderSize = Round(value)
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "slider",
    label = "Countdown font size",
    min = 8,
    max = 28,
    step = 1,
    get = function() return icon.fontSize end,
    set = function(value)
      icon.fontSize = Round(value)
      RefreshStyle()
    end,
  }

  controls[#controls + 1] = {
    type = "toggle",
    label = "Show tooltip",
    get = function() return icon.showTooltip == true end,
    set = function(value)
      icon.showTooltip = value == true
      RefreshStyle()
    end,
  }

  return {
    ownerKey = record.moverKey,
    title = record.label,
    description = "Live custom icon settings.",
    controls = controls,
  }
end

local function LayoutPips(record)
  local count = record.pipCount
  local size = record.icon.size
  local gap = 1
  local width = (size - ((count - 1) * gap)) / count
  for index = 1, count do
    local pip = record.parts.pips[index]
    pip:ClearAllPoints()
    pip:SetPoint("BOTTOMLEFT", record.parts.frame, "BOTTOMLEFT", (index - 1) * (width + gap), 0)
    pip:SetSize(width, 3)
  end
  record.pipGeometryCount = count
  record.pipGeometryIconSize = size
end

local function RegisterMover(record)
  local key = record.moverKey
  local frame = record.parts.frame

  local function SavePosition(movedFrame)
    SaveAnchor(movedFrame, record.icon)
    ApplyAnchor(frame, record.icon, record.defaultY)
  end

  FrameUtil:EnsureGhostMover(key, {
    label = record.label,
    optionsString = record.optionsString,
    moduleKey = "pcm",
    moduleLabel = "Cooldown Manager",
    groupKey = "customIcons",
    groupLabel = "Custom Icons",
    onPreviewVisibilityChanged = function()
      CustomIcons:RefreshVisibility(record.key, record.inCombat)
    end,
    useOverlayDrag = true,
    liveFrame = function() return frame end,
    shouldShow = function()
      return record.cfg.enabled ~= false
        and record.cfg.presentation == "BUTTON"
        and record.runtimeEnabled == true
    end,
    savePosition = SavePosition,
    onDragStop = function()
      FrameUtil:RefreshGhostMover(key)
    end,
    quickSettings = record.kind ~= "aura" and function(moverFrame)
      return BuildQuickSettings(record, moverFrame)
    end or nil,
    smartSnap = {
      family = "pcmCustomButtons",
      syncAxis = "BOTH",
      syncDesignLabel = "Sync visibility",
      getSizeState = function()
        return { size = record.icon.size }
      end,
      copySizeFrom = function(sourceEntry)
        local getSizeState = sourceEntry.opts.smartSnap.getSizeState
        if not getSizeState then
          return
        end

        local size = Clamp(Round(getSizeState(sourceEntry.frame, sourceEntry.key).size), 20, 96)
        if record.icon.size == size then
          return
        end

        record.icon.size = size
        frame:SetSize(size, size)

        if record.pipCount then
          LayoutPips(record)
        end

        FrameUtil:RefreshGhostMover(key)
      end,
      getDesign = function()
        return {
          visibility = record.icon.visibility,
          combatOnly = record.icon.combatOnly == true,
          outOfCombatAlpha = record.icon.outOfCombatAlpha,
          rules = CopyValue(record.cfg.visibilityRules),
        }
      end,
      applyDesign = function(design)
        record.icon.visibility = design.visibility
        record.icon.combatOnly = design.combatOnly
        record.icon.outOfCombatAlpha = design.outOfCombatAlpha
        record.cfg.visibilityRules = CopyValue(design.rules)
        ns.PCMCustomBars.UpdateRuleEvents()

        if record.rebuild then
          record.rebuild()
        else
          CustomIcons:RefreshVisibility(record.key, record.inCombat)
        end
        FrameUtil:RefreshGhostMover(key)
      end,
    },
  })
  FrameUtil:RefreshGhostMover(key)
end

local function EnsureRecord(key)
  local record = records[key]
  if record then return record end
  local parts = Presentation.Create("PCMIcon", UIParent, {
    name = "PleebUI_PCM_CustomIcon_" .. tostring(key):gsub("[^%w]", "_"),
  })
  parts.frame.__puiCustomIconBackground = parts.background
  record = { key = key, parts = parts, runtimeEnabled = false, activeSlots = {} }
  records[key] = record
  return record
end

local function ApplyPlacement(record)
  record.parts.frame:SetParent(UIParent)
  ApplyAnchor(record.parts.frame, record.icon, record.defaultY)
  RegisterMover(record)
end

local function ApplyBaseStyle(record)
  local icon = record.icon
  local parts = record.parts
  local frame = parts.frame
  StopStateGlow(record)
  Presentation.Apply("PCMIcon", parts, {
    size = icon.size,
    borderSize = icon.borderSize,
    borderColor = icon.borderColor,
    backgroundColor = icon.backgroundColor,
    cooldownFont = {
      font = icon.font,
      size = icon.fontSize * icon.durationTextScale / 100,
      flags = icon.outline,
      color = icon.durationTextColor,
    },
    chargeFont = {
      font = icon.font,
      size = icon.countFontSize * icon.countTextScale / 100,
      flags = icon.outline,
      color = icon.countTextColor,
    },
    skipVisibility = true,
  })
  ApplyChrome(frame, icon)
  ApplyIconCrop(parts.icon, icon)
  parts.icon:SetShown(record.kind ~= "aura" or icon.visibility == "ALWAYS")
  if record.kind == "aura" then
    parts.icon:SetDesaturated(icon.desaturateReady == true)
  end
  parts.cooldown:SetDrawSwipe(icon.showSwipe == true)
  parts.cooldown:SetDrawEdge(icon.showSwipe == true)
  parts.cooldown:SetHideCountdownNumbers(icon.showDuration ~= true)
  IconSkin.StyleCooldownText(parts.cooldown, {
    font = icon.font,
    size = icon.fontSize * icon.durationTextScale / 100,
    flags = icon.outline,
    color = icon.durationTextColor,
    point = icon.durationTextAnchor,
    relativePoint = icon.durationTextAnchor,
    offsetX = icon.durationTextX,
    offsetY = icon.durationTextY,
  })
  ApplyFont(parts.chargeText, frame, icon, true)
  parts.chargeText:SetShown(icon.showCount == true and record.kind == "charge")
  parts.cooldownText:Hide()
  parts.keybindText:Hide()
  SetTooltip(frame, record)
  ApplyPlacement(record)
end

local function EnsurePips(record, maximum)
  local parts = record.parts
  parts.pips = parts.pips or {}
  local count = record.icon.showPips and maximum or 0
  record.pipCount = count

  if record.pipGeometryCount == count and record.pipGeometryIconSize == record.icon.size then
    return
  end

  for index = 1, count do
    local pip = parts.pips[index]
    if not pip then
      pip = CreateFrame("StatusBar", nil, parts.frame)
      pip:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
      pip:SetStatusBarColor(0.25, 0.75, 1, 1)
      pip:SetMinMaxValues(index - 1, index)
      parts.pips[index] = pip
    end
    pip:Show()
  end
  for index = count + 1, #parts.pips do parts.pips[index]:Hide() end
  LayoutPips(record)
end

local function FeedPips(record, value)
  for index = 1, record.pipCount or 0 do record.parts.pips[index]:SetValue(value) end
end

local function ResolveCueGlow(record)
  local style, design = record.cfg.activeGlowStyle, record.cfg.buffGlowDesign
  if style == "NONE" then
    style, design = record.icon.activeAuraGlowStyle, record.icon.activeAuraGlowDesign
  end
  if style == "NONE" then
    style = "PIXEL"
  end
  return style, design
end

local function ResolveButtonAuraSpellIDs(record, cueOnly)
  local cfg = record.cfg
  local icon = record.icon

  local enabled = cueOnly and cfg.buffGlowEnabled == true
    or not cueOnly and icon.activeAuraEnabled == true
  if not enabled then return nil end

  local spellID = tonumber(cfg.buffGlowSpellID or cfg.trackedSpellID)
  if not spellID then return nil end

  if cfg.buffGlowSource == "CUSTOM" and cfg.buffGlowSpellID then
    return { [spellID] = true }
  end

  local spellIDs = {}
  ns.PCMCatalog:AddAuraCandidates(spellIDs, spellID)
  if record.kind ~= "aura"
    and (cfg.buffGlowSpellID == nil or tonumber(cfg.buffGlowSpellID) == tonumber(cfg.trackedSpellID))
  then
    local baseSpellID = C_Spell.GetBaseSpell(spellID)
    if not issecretvalue(baseSpellID) and type(baseSpellID) == "number" and baseSpellID > 0 then
      ns.PCMCatalog:AddAuraCandidates(spellIDs, baseSpellID)
    end
    if record.spellID then ns.PCMCatalog:AddAuraCandidates(spellIDs, record.spellID) end
  end
  return spellIDs
end

local function ConfigureRefreshGlow(button, parts, icon, enabled)
  parts.refreshGlow = Glow.ConfigureRefresh(
    parts.refreshGlow,
    button,
    icon.size,
    icon.size,
    enabled and icon.refreshGlowStyle or "NONE",
    icon.refreshGlowColor,
    icon.refreshGlowDesign
  )
end

local function ConfigureActiveAuraParts(record, button, parts, initializing)
  local icon = record.icon
  AuraWidget.BindApplicationDurationButton(button, parts)
  button:ClearAllPoints()
  button:SetAllPoints(record.parts.frame)
  button:SetFrameStrata(record.parts.frame:GetFrameStrata())
  button:SetFrameLevel(record.parts.frame:GetFrameLevel() + 6)
  button:EnableMouse(false)

  local glowStyle = icon.activeAuraEnabled == true and icon.activeAuraGlowStyle or "NONE"
  local glowDesign = icon.activeAuraGlowDesign
  local glowColor = CopyColor(icon.activeAuraGlowColor)
  if initializing == true then
    parts.activeAuraGlow = Glow.Create(
      button,
      icon.size,
      icon.size,
      glowStyle,
      glowColor,
      glowDesign,
      record.cfg.buffGlowThickness
    )
  elseif parts.activeAuraGlow then
    Glow.Configure(
      parts.activeAuraGlow,
      icon.size,
      icon.size,
      glowStyle,
      glowColor,
      glowDesign,
      record.cfg.buffGlowThickness
    )
  end

  ConfigureRefreshGlow(button, parts, icon, icon.activeAuraEnabled == true)

  if icon.activeAuraEnabled == true then
    AuraWidget.ConfigureIcon(parts)
    ApplyIconCrop(parts.icon, icon)
    parts.icon:SetAllPoints(button)
    parts.icon:SetDesaturated(icon.activeAuraDesaturate == true)
    if icon.showSwipe == true or icon.showDuration == true then
      AuraWidget.ConfigureDurationCooldown(parts)
      parts.durationCooldown:SetAllPoints(button)
      parts.durationCooldown:SetReverse(true)
      parts.durationCooldown:SetSwipeColor(0, 0, 0, 0.72)
      parts.durationCooldown:SetDrawSwipe(icon.showSwipe == true)
      parts.durationCooldown:SetDrawEdge(icon.showSwipe == true)
      parts.durationCooldown:SetHideCountdownNumbers(icon.showDuration ~= true)
      IconSkin.StyleCooldownText(parts.durationCooldown, {
        font = icon.font,
        size = icon.fontSize * icon.durationTextScale / 100,
        flags = icon.outline,
        color = icon.durationTextColor,
        point = icon.durationTextAnchor,
        relativePoint = icon.durationTextAnchor,
        offsetX = icon.durationTextX,
        offsetY = icon.durationTextY,
      })
    else
      AuraWidget.DisableDurationCooldown(parts)
    end
  else
    AuraWidget.DisableIcon(parts)
    AuraWidget.DisableDurationCooldown(parts)
  end

  button:SetAlpha(icon.activeAuraEnabled == true and icon.activeAuraAlpha / 100 or 1)
end

local function ConfigureActiveAuraTrack(record)
  if record.kind == "aura" then
    return
  end
  if record.runtimeEnabled ~= true or record.icon.activeAuraEnabled ~= true then
    pendingAuraTracks[record] = nil
    if next(pendingAuraTracks) == nil then
      ns.PCMRuntime:SetSubscriberEnabled("CustomIconAuraTracks", false)
    end
    SetAuraSlotActive(record, "activeAuraSlot", false)
    return
  end

  if ns.PCMRuntime:IsAuraRestricted() then
    pendingAuraTracks[record] = true
    ns.PCMRuntime:SetSubscriberEnabled("CustomIconAuraTracks", true)
    return
  end
  pendingAuraTracks[record] = nil
  if next(pendingAuraTracks) == nil then
    ns.PCMRuntime:SetSubscriberEnabled("CustomIconAuraTracks", false)
  end

  local spellIDs = ResolveButtonAuraSpellIDs(record, false)
  if not spellIDs or next(spellIDs) == nil then
    SetAuraSlotActive(record, "activeAuraSlot", false)
    return
  end

  if not record.activeAuraSlot then
    record.activeAuraSlot = AuraSlotDriver:CreateSlot("player", "HELPFUL|PLAYER", {
      candidateFilters = { includeSpellIDs = spellIDs },
      templateNames = { "PUI_AuraApplicationDurationTemplate" },
      initializeFrame = function(button)
        record.activeAuraParts = {}
        ConfigureActiveAuraParts(record, button, record.activeAuraParts, true)
      end,
    })
    record.activeAuraSpellIDs = spellIDs
  else
    if not SpellSetsMatch(record.activeAuraSpellIDs, spellIDs) then
      AuraSlotDriver:SetSlotCandidates(record.activeAuraSlot, { includeSpellIDs = spellIDs })
      record.activeAuraSpellIDs = spellIDs
    end
    if record.activeAuraParts and C_Secrets.ShouldAurasBeSecret() ~= true then
      ConfigureActiveAuraParts(record, record.activeAuraParts.button, record.activeAuraParts)
    end
  end
  SetAuraSlotActive(record, "activeAuraSlot", true)
end

local function ConfigureCueAuraParts(record, button, parts, initializing)
  AuraWidget.BindApplicationDurationButton(button, parts)
  button:ClearAllPoints()
  button:SetAllPoints(record.parts.frame)
  button:SetFrameStrata(record.parts.frame:GetFrameStrata())
  button:SetFrameLevel(record.parts.frame:GetFrameLevel() + 7)
  button:EnableMouse(false)
  AuraWidget.DisableIcon(parts)
  AuraWidget.DisableDurationCooldown(parts)
  AuraWidget.DisableDurationText(parts)
  AuraWidget.DisableDurationBar(parts)
  AuraWidget.DisableApplicationCount(parts)
  AuraWidget.DisableApplicationBar(parts)

  local size = record.icon.size
  local style, design = ResolveCueGlow(record)
  local color = CopyColor(record.cfg.buffGlowColor)
  if initializing == true then
    parts.cueGlow = Glow.Create(button, size, size, style, color,
      design, record.cfg.buffGlowThickness)
  elseif parts.cueGlow then
    Glow.Configure(parts.cueGlow, size, size, style, color,
      design, record.cfg.buffGlowThickness)
  end

  button:SetAlpha(1)
end

local function ConfigureCueAuraTrack(record)
  if record.runtimeEnabled ~= true then
    SetAuraSlotActive(record, "cueAuraSlot", false)
    return
  end

  local useSeparateCue = record.kind == "aura"
    and record.icon.visibility ~= "INACTIVE"
    and record.cfg.buffGlowEnabled == true
    and tonumber(record.cfg.buffGlowSpellID) ~= nil
  if not useSeparateCue then
    SetAuraSlotActive(record, "cueAuraSlot", false)
    return
  end

  local spellIDs = ResolveButtonAuraSpellIDs(record, true)
  if not spellIDs or next(spellIDs) == nil then
    SetAuraSlotActive(record, "cueAuraSlot", false)
    return
  end
  if SpellSetsMatch(record.auraCandidateSpellIDs, spellIDs) then
    SetAuraSlotActive(record, "cueAuraSlot", false)
    return
  end

  if not record.cueAuraSlot then
    if ns.PCMRuntime:IsAuraRestricted() then
      pendingAuraStyles[record] = true
      return
    end
    record.cueAuraSlot = AuraSlotDriver:CreateSlot("player", "HELPFUL|PLAYER", {
      candidateFilters = { includeSpellIDs = spellIDs },
      templateNames = { "PUI_AuraApplicationDurationTemplate" },
      initializeFrame = function(button)
        record.cueAuraParts = {}
        ConfigureCueAuraParts(record, button, record.cueAuraParts, true)
      end,
    })
    record.cueAuraSpellIDs = spellIDs
  else
    if not SpellSetsMatch(record.cueAuraSpellIDs, spellIDs) then
      AuraSlotDriver:SetSlotCandidates(record.cueAuraSlot, { includeSpellIDs = spellIDs })
      record.cueAuraSpellIDs = spellIDs
    end
    if record.cueAuraParts and C_Secrets.ShouldAurasBeSecret() ~= true then
      ConfigureCueAuraParts(record, record.cueAuraParts.button, record.cueAuraParts, false)
    else
      pendingAuraStyles[record] = true
    end
  end
  SetAuraSlotActive(record, "cueAuraSlot", true)
end

local function ApplyStateVisibility(record, active)
  local icon = record.icon
  local visible = record.runtimeEnabled == true and not record.contextHidden
  if visible and icon.visibility == "ACTIVE" then
    visible = active == true
  elseif visible and icon.visibility == "INACTIVE" then
    visible = active ~= true
  end

  local alpha = active == true and icon.onCooldownAlpha / 100 or icon.readyAlpha / 100
  if record.contextHidden or icon.combatOnly == true and not record.inCombat then
    alpha = record.contextAlpha
  end

  if ns.Flags.IsEditing == true
    and record.runtimeEnabled == true
    and FrameUtil.IsMoverPreviewVisible(record.moverKey)
  then
    visible = true
    alpha = math.max(alpha, EDIT_MODE_PREVIEW_ALPHA)
  elseif alpha <= 0 then
    visible = false
  end

  if record.stateVisible ~= visible then
    record.stateVisible = visible
    record.parts.frame:SetShown(visible)
  end
  if record.stateAlpha ~= alpha then
    record.stateAlpha = alpha
    record.parts.frame:SetAlpha(alpha)
  end

  local mouseEnabled = ns.Flags.IsEditing ~= true
    and visible
    and alpha > 0
    and icon.showTooltip == true
  if record.stateMouseEnabled ~= mouseEnabled then
    record.stateMouseEnabled = mouseEnabled
    record.parts.frame:EnableMouse(mouseEnabled)
  end

  local desaturated = active == true and icon.desaturateCooldown == true
    or active ~= true and icon.desaturateReady == true
  if record.stateDesaturated ~= desaturated then
    record.stateDesaturated = desaturated
    record.parts.icon:SetDesaturated(desaturated)
  end

  record.active = active == true
  ApplyStateGlow(record, active)
end

function CustomIcons:Configure(key, cfg, options)
  local record = EnsureRecord(key)
  record.cfg = cfg
  record.icon = cfg.icon
  record.kind = options.kind
  record.label = options.label
  record.optionsString = options.optionsString
  record.moverKey = options.moverKey
  record.defaultY = options.defaultY
  record.spellID = options.spellID
  record.inCombat = options.inCombat == true
  record.runtimeEnabled = cfg.enabled ~= false and cfg.presentation == "BUTTON"
  UpdateContext(record)
  record.stateVisible = nil
  record.stateAlpha = nil
  record.stateMouseEnabled = nil
  record.stateDesaturated = nil
  record.cooldownShown = nil
  record.chargeTextShown = nil
  record.parts.icon:SetTexture(options.texture)
  ApplyBaseStyle(record)
  ConfigureActiveAuraTrack(record)
  if record.kind ~= "aura" then
    ConfigureCueAuraTrack(record)
  end
  if not record.runtimeEnabled then
    record.parts.frame:Hide()
  end
  return record
end

function CustomIcons:UpdateSpellIdentity(key, spellID)
  local record = records[key]
  if not record or not record.runtimeEnabled then return end
  local changed = record.spellID ~= spellID
  record.spellID = spellID
  record.parts.icon:SetTexture(ns.PCMRuntime.GetDisplayedSpellTexture(spellID))
  if changed then ConfigureActiveAuraTrack(record) end
end

function CustomIcons:UpdateCooldown(key, duration, active)
  local record = records[key]
  if not record or not record.runtimeEnabled then return end
  local cooldown = record.parts.cooldown
  local cooldownShown = record.icon.showSwipe == true or record.icon.showDuration == true
  if record.cooldownShown ~= cooldownShown then
    record.cooldownShown = cooldownShown
    cooldown:SetShown(cooldownShown)
    if not cooldownShown then
      cooldown:Clear()
    end
  end
  if cooldownShown then
    cooldown:SetCooldownFromDurationObject(duration, true)
  end
  if active ~= nil then
    ApplyStateVisibility(record, active)
  end
end

function CustomIcons:UpdateCharge(key, duration, currentCharges, maximum, active)
  local record = records[key]
  if not record or not record.runtimeEnabled then return end
  local cooldown = record.parts.cooldown
  if not issecretvalue(currentCharges) and currentCharges == nil then
    cooldown:Clear()
    record.parts.chargeText:SetText("")
    FeedPips(record, 0)
    StopStateGlow(record)
    record.parts.frame:Hide()
    record.stateVisible = nil
    return
  end
  local cooldownShown = record.icon.showSwipe == true or record.icon.showDuration == true
  if record.cooldownShown ~= cooldownShown then
    record.cooldownShown = cooldownShown
    cooldown:SetShown(cooldownShown)
    if not cooldownShown then
      cooldown:Clear()
    end
  end
  if cooldownShown then
    if active == true then
      cooldown:SetCooldownFromDurationObject(duration, true)
    else
      cooldown:Clear()
    end
  end

  local chargeTextShown = record.icon.showCount == true
  if record.chargeTextShown ~= chargeTextShown then
    record.chargeTextShown = chargeTextShown
    record.parts.chargeText:SetShown(chargeTextShown)
  end
  if chargeTextShown then record.parts.chargeText:SetText(currentCharges) end
  EnsurePips(record, maximum)
  FeedPips(record, currentCharges)
  ApplyStateVisibility(record, active)
end

-- Lua can't check for a missing aura in combat, so the layout hides the icon instead. The invisible
-- aura button fills the clip frame and pushes the icon out of it. Without the aura the button is
-- hidden and takes no space. The clip frame is larger than the icon to leave room for its glow.
local function AnchorMissingIcon(record, button)
  local icon = record.icon
  local owner = record.parts.frame
  local missing = record.missingParts
  if not missing then
    local clip = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
    clip:SetPoint("CENTER", owner, "CENTER")
    clip:SetClipsChildren(true)
    local slider = CreateFrame("Frame", nil, clip, "DisableUntrustedLayoutScriptsTemplate")
    local frame = CreateFrame("Frame", nil, slider, "DisableUntrustedLayoutScriptsTemplate")
    frame:SetPoint("CENTER", slider, "CENTER")
    local texture = frame:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints(frame)
    missing = { clip = clip, slider = slider, frame = frame, icon = texture }
    record.missingParts = missing
  end

  local size = icon.size
  local clipSize = size * 3
  missing.clip:SetSize(clipSize, clipSize)
  button:SetCollapsesLayout(true)
  button:SetSize(clipSize, clipSize)
  button:SetPoint("LEFT", missing.clip, "LEFT")
  missing.slider:SetSize(clipSize, clipSize)
  missing.slider:ClearAllPoints()
  missing.slider:SetPoint("LEFT", button, "RIGHT")

  missing.frame:SetSize(size, size)
  missing.icon:SetTexture(record.parts.icon:GetTexture())
  missing.icon:SetDesaturated(icon.desaturateReady == true)
  ApplyIconCrop(missing.icon, icon)
  ApplyChrome(missing.frame, icon)

  local color = CopyColor(icon.readyGlowColor)
  if missing.glow then
    Glow.Configure(missing.glow, size, size, icon.readyGlowStyle, color, icon.readyGlowDesign)
  elseif icon.readyGlowStyle ~= "NONE" then
    missing.glow = Glow.Create(missing.frame, size, size, icon.readyGlowStyle, color, icon.readyGlowDesign)
  end
end

local function ConfigureAuraParts(record, button, parts, initializing)
  local icon = record.icon
  local showsMissing = icon.visibility == "INACTIVE"
  AuraWidget.BindApplicationDurationButton(button, parts)
  parts.applicationThresholdParent = record.parts.frame
  parts.durationCooldown:SetHideCountdownNumbers(true)
  parts.durationCooldown:SetReverse(true)
  parts.durationCooldown:SetSwipeColor(0, 0, 0, 0.72)
  button:ClearAllPoints()
  if showsMissing then
    AnchorMissingIcon(record, button)
  else
    button:SetCollapsesLayout(false)
    button:SetAllPoints(record.parts.frame)
  end
  button:SetFrameStrata(record.parts.frame:GetFrameStrata())
  button:SetFrameLevel(record.parts.frame:GetFrameLevel() + 2)
  ApplyChrome(button, icon)

  local glowStyle = icon.activeAuraGlowStyle
  local glowDesign = icon.activeAuraGlowDesign
  local glowColor = CopyColor(icon.activeAuraGlowColor)
  if glowStyle == "NONE"
    and record.cfg.buffGlowEnabled == true
    and (record.cfg.buffGlowSpellID == nil or record.cfg.buffGlowSpellID == tonumber(record.cfg.trackedSpellID))
  then
    glowStyle, glowDesign = ResolveCueGlow(record)
    glowColor = CopyColor(record.cfg.buffGlowColor)
  end
  if initializing == true then
    parts.activeAuraGlow = Glow.Create(
      button,
      icon.size,
      icon.size,
      glowStyle,
      glowColor,
      glowDesign,
      record.cfg.buffGlowThickness
    )
  elseif parts.activeAuraGlow then
    Glow.Configure(
      parts.activeAuraGlow,
      icon.size,
      icon.size,
      glowStyle,
      glowColor,
      glowDesign,
      record.cfg.buffGlowThickness
    )
  end

  ConfigureRefreshGlow(button, parts, icon, true)

  AuraWidget.ConfigureIcon(parts)
  ApplyIconCrop(parts.icon, icon)
  if icon.showSwipe == true then
    AuraWidget.ConfigureDurationCooldown(parts)
    parts.durationCooldown:SetDrawEdge(true)
  else
    AuraWidget.DisableDurationCooldown(parts)
  end
  if icon.showDuration == true then
    ApplyFont(parts.durationText, button, icon, false)
    AuraWidget.ConfigureDurationText(parts, BarWidget.GetDurationFormatter())
  else
    AuraWidget.DisableDurationText(parts)
  end

  if record.auraKind == "stack" and icon.showCount == true then
    parts.applicationFormatter = parts.applicationFormatter or C_StringUtil.CreateNumericRuleFormatter()
    if not parts.applicationFormatterReady then
      parts.applicationFormatter:AddBreakpoint({ threshold = 0, format = "%.0f" })
      parts.applicationFormatterReady = true
    end
    ApplyFont(parts.applicationText, button, icon, true)
    AuraWidget.ConfigureApplicationCount(parts, parts.applicationFormatter)
  else
    AuraWidget.DisableApplicationCount(parts)
  end

  if record.auraKind == "stack" and icon.showStackStrip == true then
    parts.applicationBar:ClearAllPoints()
    parts.applicationBar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
    parts.applicationBar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    parts.applicationBar:SetHeight(3)
    parts.applicationBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    local classColor = RAID_CLASS_COLORS[select(2, UnitClass("player"))]
    local color = record.cfg.useClassColor ~= false and classColor or record.cfg.barColor
    parts.applicationBar:SetStatusBarColor(UnpackColor(color, { 0.25, 0.75, 1, 1 }))
    parts.applicationThresholdAlpha = icon.activeAuraAlpha / 100
    AuraWidget.ConfigureApplicationThresholds(
      parts,
      record.cfg.stackColorThresholds,
      "Interface\\Buttons\\WHITE8x8",
      "HORIZONTAL",
      false,
      classColor,
      record.maximum
    )
    AuraWidget.ConfigureApplicationBar(
      parts,
      record.maximum,
      Enum.StatusBarInterpolation.Immediate
    )
  else
    AuraWidget.DisableApplicationBar(parts)
  end

  parts.icon:SetAllPoints(button)
  parts.icon:SetDesaturated(icon.activeAuraDesaturate == true)
  parts.durationCooldown:SetAllPoints(button)
  parts.durationTextHolder:SetAllPoints(button)
  parts.applicationHolder:SetAllPoints(button)
  button:SetTooltipAnchorPoint("ANCHOR_RIGHT", 0, 0)
  button:SetMouseMotionEnabled(icon.showTooltip == true and not showsMissing)
  button:SetMouseClickEnabled(false)
  button:SetAlpha(showsMissing and 0 or icon.activeAuraAlpha / 100)
end

local function ConfigureGroundIcon(record)
  local icon = record.icon
  local glowStyle = icon.activeAuraGlowStyle
  local glowDesign = icon.activeAuraGlowDesign
  local glowColor = CopyColor(icon.activeAuraGlowColor)
  if glowStyle == "NONE"
    and record.cfg.buffGlowEnabled == true
    and (record.cfg.buffGlowSpellID == nil or record.cfg.buffGlowSpellID == tonumber(record.cfg.trackedSpellID))
  then
    glowStyle, glowDesign = ResolveCueGlow(record)
    glowColor = CopyColor(record.cfg.buffGlowColor)
  end
  if record.groundDuration == nil then glowStyle = "NONE" end
  local parts = record.groundParts
  if not parts then
    local button = CreateFrame("Frame", nil, record.parts.frame, "PUI_AuraApplicationDurationTemplate")
    parts = AuraWidget.BindApplicationDurationButton(button)
    record.groundParts = parts
    parts.durationBinding = BarWidget.CreateDurationBinding(parts.durationText)
    parts.durationCooldown:SetScript("OnCooldownDone", function()
      ns.PCMCustomDurationSource:Expire(record)
    end)
    parts.activeAuraGlow = Glow.Create(button, icon.size, icon.size,
      glowStyle, glowColor, glowDesign, record.cfg.buffGlowThickness)
    button:Hide()
  else
    Glow.Configure(parts.activeAuraGlow, icon.size, icon.size,
      glowStyle, glowColor, glowDesign, record.cfg.buffGlowThickness)
  end
  parts.groundGlowColor = glowColor
  local button = parts.button
  button:SetAllPoints(record.parts.frame)
  button:SetFrameStrata(record.parts.frame:GetFrameStrata())
  button:SetFrameLevel(record.parts.frame:GetFrameLevel() + 2)
  ApplyChrome(button, icon)
  SetTooltip(button, record)
  parts.icon:SetAllPoints(button)
  parts.icon:SetTexture(record.parts.icon:GetTexture())
  ApplyIconCrop(parts.icon, icon)
  parts.icon:SetDesaturated(icon.activeAuraDesaturate == true)
  parts.icon:Show()
  parts.durationCooldown:SetAllPoints(button)
  parts.durationCooldown:SetReverse(true)
  parts.durationCooldown:SetSwipeColor(0, 0, 0, 0.72)
  parts.durationCooldown:SetDrawSwipe(icon.showSwipe == true)
  parts.durationCooldown:SetDrawEdge(icon.showSwipe == true)
  parts.durationCooldown:SetHideCountdownNumbers(true)
  parts.durationCooldown:Show()
  parts.durationTextHolder:SetAllPoints(button)
  parts.durationTextHolder:SetFrameLevel(parts.durationCooldown:GetFrameLevel() + 2)
  parts.durationTextHolder:SetShown(icon.showDuration == true)
  ApplyFont(parts.durationText, button, icon, false)
  button:SetAlpha(icon.activeAuraAlpha / 100)
  if record.groundDuration then
    parts.durationBinding:SetDuration(record.groundDuration)
    if icon.showDuration then parts.durationBinding:Enable() else parts.durationBinding:Disable() end
  end
end

local function ClearGroundIcon(record)
  record.groundSelected = false
  record.groundDuration = nil
  local parts = record.groundParts
  if not parts then return end
  parts.button:Hide()
  parts.durationCooldown:Clear()
  parts.durationBinding:Disable()
  parts.durationText:SetText("")
  Glow.Configure(parts.activeAuraGlow, record.icon.size, record.icon.size,
    "NONE", parts.groundGlowColor)
end

local function RefreshAuraDurationSource(record, duration, useAura)
  record.groundSelected = not useAura
  record.groundDuration = duration
  if not useAura then ConfigureGroundIcon(record) end
  local parts = record.groundParts
  if parts then
    parts.button:SetShown(duration ~= nil)
    if duration then
      parts.durationCooldown:SetCooldownFromDurationObject(duration, true)
    else
      parts.durationCooldown:Clear()
      parts.durationBinding:Disable()
      parts.durationText:SetText("")
      Glow.Configure(parts.activeAuraGlow, record.icon.size, record.icon.size,
        "NONE", parts.groundGlowColor)
    end
  end
  SetAuraSlotActive(record, "auraSlot", useAura)
  CustomIcons:RefreshVisibility(record.key, record.inCombat)
end

function CustomIcons:ConfigureAura(key, cfg, options)
  local record = self:Configure(key, cfg, {
    kind = "aura",
    label = options.label,
    optionsString = options.optionsString,
    moverKey = options.moverKey,
    defaultY = options.defaultY,
    spellID = options.spellID,
    texture = options.texture,
    inCombat = options.inCombat,
  })
  record.auraKind = options.auraKind
  record.maximum = options.maximum
  record.auraCandidateSpellIDs = options.candidateSpellIDs
  record.rebuild = options.rebuild
  StopStateGlow(record)
  if not record.runtimeEnabled then
    ns.PCMCustomDurationSource:Detach(record)
    ClearGroundIcon(record)
    SetAuraSlotActive(record, "auraSlot", false)
    return
  end

  record.parts.cooldown:Hide()
  record.parts.chargeText:Hide()
  if cfg.icon.visibility ~= "ALWAYS" then
    record.parts.icon:Hide()
    record.parts.background:SetColorTexture(0, 0, 0, 0)
    BarWidget.ApplyBorder(record.parts.frame, 0, { 0, 0, 0, 0 })
    if record.parts.frame.__puiCustomIconBlizzardBorder then
      record.parts.frame.__puiCustomIconBlizzardBorder:Hide()
    end
    record.parts.frame:EnableMouse(false)
  end

  if not record.auraSlot or record.auraUnit ~= options.unit then
    SetAuraSlotActive(record, "auraSlot", false)
    record.auraUnit = options.unit
    record.auraParts = nil
    record.auraSlot = AuraSlotDriver:CreateSlot(options.unit, options.filter, {
      candidateFilters = { includeSpellIDs = options.candidateSpellIDs },
      templateNames = { "PUI_AuraApplicationDurationTemplate" },
      initializeFrame = function(button)
        record.auraParts = {}
        ConfigureAuraParts(record, button, record.auraParts, true)
      end,
    })
  else
    AuraSlotDriver:SetSlotFilter(record.auraSlot, options.filter)
    AuraSlotDriver:SetSlotCandidates(record.auraSlot, { includeSpellIDs = options.candidateSpellIDs })
    if record.auraParts and C_Secrets.ShouldAurasBeSecret() ~= true then
      ConfigureAuraParts(record, record.auraParts.button, record.auraParts)
    else
      pendingAuraStyles[record] = true
    end
  end
  AuraWidget.ConfigureApplicationThresholdSource(
    "CooldownManager",
    record.auraParts,
    record.auraSlot,
    options.candidateSpellIDs
  )
  if options.auraKind == "duration" then
    ns.PCMCustomDurationSource:Attach(record, cfg, options.candidateSpellIDs, RefreshAuraDurationSource)
  else
    ns.PCMCustomDurationSource:Detach(record)
    ClearGroundIcon(record)
    SetAuraSlotActive(record, "auraSlot", true)
  end
  ConfigureCueAuraTrack(record)
  self:RefreshVisibility(key, record.inCombat)
  return record
end

function CustomIcons:RefreshStyle(key)
  local record = records[key]
  if not record or record.runtimeEnabled ~= true then
    return
  end

  ApplyBaseStyle(record)
  if record.groundParts then ConfigureGroundIcon(record) end
  if record.kind == "charge" and record.pipCount then
    EnsurePips(record, record.pipCount)
  end
  ConfigureActiveAuraTrack(record)
  if record.kind ~= "aura" then
    ConfigureCueAuraTrack(record)
  end
  self:RefreshVisibility(key, record.inCombat)
end

function CustomIcons:RefreshVisibility(key, inCombat)
  local record = records[key]
  if not record then return end
  record.inCombat = inCombat == true
  UpdateContext(record)
  if record.kind == "aura" then
    local contextAlpha = record.contextAlpha
    local visible = record.runtimeEnabled and contextAlpha > 0
    local baseAlpha = record.icon.visibility ~= "ACTIVE"
      and contextAlpha * record.icon.readyAlpha / 100 or contextAlpha
    local showsMissing = record.icon.visibility == "INACTIVE"
    if record.missingParts then
      record.missingParts.clip:SetShown(showsMissing)
    end
    if record.groundDuration ~= nil then
      baseAlpha = contextAlpha
      visible = visible and not showsMissing
    elseif record.groundSelected and record.icon.visibility == "ACTIVE" then
      visible = false
    end
    record.parts.icon:SetShown(record.icon.visibility == "ALWAYS" and record.groundDuration == nil)
    record.parts.frame:SetShown(visible)
    record.parts.frame:SetAlpha(baseAlpha)
    record.parts.frame:EnableMouse(
      visible and baseAlpha > 0 and record.icon.visibility == "ALWAYS" and record.icon.showTooltip == true
    )
  else
    ApplyStateVisibility(record, record.active)
  end
end

function CustomIcons:RefreshAllVisibility()
  for key, record in pairs(records) do
    if record.runtimeEnabled == true then
      self:RefreshVisibility(key, record.inCombat)
    end
  end
end

local function RestyleAura(record)
  if not record.runtimeEnabled then return end
  if record.groundParts then ConfigureGroundIcon(record) end
  if record.auraParts then
    ConfigureAuraParts(record, record.auraParts.button, record.auraParts)
  end
  ConfigureCueAuraTrack(record)
end

function CustomIcons:RefreshAuraStyle(key)
  local record = records[key]
  if not record then return end
  if ns.PCMRuntime:IsAuraRestricted() then
    pendingAuraStyles[record] = true
  else
    RestyleAura(record)
  end
end

function CustomIcons:FlushAuraStyles()
  if ns.PCMRuntime:IsAuraRestricted() then return end
  local flushing = pendingAuraStyles
  pendingAuraStyles = {}
  for record in pairs(flushing) do
    RestyleAura(record)
  end
end

function CustomIcons:Release(key)
  local record = records[key]
  if not record then return end
  record.runtimeEnabled = false
  pendingAuraStyles[record] = nil
  pendingAuraTracks[record] = nil
  if next(pendingAuraTracks) == nil then
    ns.PCMRuntime:SetSubscriberEnabled("CustomIconAuraTracks", false)
  end
  ns.PCMCustomDurationSource:Detach(record)
  ClearGroundIcon(record)
  StopStateGlow(record)
  if record.auraSlot then
    AuraSlotDriver:SetSlotCandidates(record.auraSlot, retiredCandidates)
    SetAuraSlotActive(record, "auraSlot", false)
  end
  if record.activeAuraSlot then
    AuraSlotDriver:SetSlotCandidates(record.activeAuraSlot, retiredCandidates)
    SetAuraSlotActive(record, "activeAuraSlot", false)
  end
  if record.cueAuraSlot then
    AuraSlotDriver:SetSlotCandidates(record.cueAuraSlot, retiredCandidates)
    SetAuraSlotActive(record, "cueAuraSlot", false)
  end
  record.parts.cooldown:Clear()
  record.parts.frame:Hide()
  FrameUtil:RefreshGhostMover(record.moverKey)
end

function CustomIcons:Delete(key)
  local record = records[key]
  if not record then return end
  self:Release(key)
  FrameUtil.ClearSmartSnapForKey(record.moverKey)
  FrameUtil:UnregisterMover(record.moverKey)
  records[key] = nil
end

ns.PCMRuntime:RegisterSubscriber("CustomIconAuraTracks", {
  OnLifecycleEvent = function(event)
    if event ~= "PLAYER_REGEN_ENABLED" and event ~= "ADDON_RESTRICTION_STATE_CHANGED" then return end
    if ns.PCMRuntime:IsAuraRestricted() then return end
    for record in pairs(pendingAuraTracks) do
      pendingAuraTracks[record] = nil
      if record.runtimeEnabled then ConfigureActiveAuraTrack(record) end
    end
    ns.PCMRuntime:SetSubscriberEnabled("CustomIconAuraTracks", false)
  end,
})

ns.PCMCatalog:RegisterListener(CustomIcons, function()
  for _, record in pairs(records) do
    if record.runtimeEnabled then
      ConfigureActiveAuraTrack(record)
      ConfigureCueAuraTrack(record)
    end
  end
end)

local P = select(1, ns.Pleebug:DropIn(CustomIcons, { name = "PCM", bucket = "CustomIcons" }))
CustomIcons.Configure = P:Def("CustomIcons:Configure", CustomIcons.Configure)
CustomIcons.UpdateSpellIdentity = P:Def("CustomIcons:UpdateSpellIdentity", CustomIcons.UpdateSpellIdentity)
CustomIcons.UpdateCooldown = P:Def("CustomIcons:UpdateCooldown", CustomIcons.UpdateCooldown)
CustomIcons.UpdateCharge = P:Def("CustomIcons:UpdateCharge", CustomIcons.UpdateCharge)
CustomIcons.ConfigureAura = P:Def("CustomIcons:ConfigureAura", CustomIcons.ConfigureAura)
CustomIcons.RefreshStyle = P:Def("CustomIcons:RefreshStyle", CustomIcons.RefreshStyle)
CustomIcons.RefreshVisibility = P:Def("CustomIcons:RefreshVisibility", CustomIcons.RefreshVisibility)
CustomIcons.RefreshAllVisibility = P:Def("CustomIcons:RefreshAllVisibility", CustomIcons.RefreshAllVisibility)
RestyleAura = P:Def("RestyleAura", RestyleAura)
CustomIcons.RefreshAuraStyle = P:Def("CustomIcons:RefreshAuraStyle", CustomIcons.RefreshAuraStyle)
CustomIcons.FlushAuraStyles = P:Def("CustomIcons:FlushAuraStyles", CustomIcons.FlushAuraStyles)
CustomIcons.Release = P:Def("CustomIcons:Release", CustomIcons.Release)
CustomIcons.Delete = P:Def("CustomIcons:Delete", CustomIcons.Delete)
