local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local Addon = ns.Addon
local CombatQuality = {}
ns.Modules.CombatQuality = CombatQuality
local P = ns.Pleebug:DropIn(CombatQuality)
local GetQ = ns.QualityAPI.GetDB
local POSITION_DEFAULTS = ns.QualityAPI.PositionDefaults
local FIELDS = ns.QualityAPI.Fields
local CombatText = ns.CombatText
local Round = ns.Pixel.Round

local CombatMessage

local function StopCombatMessage()
  CombatMessage.fadeIn:Stop()
  CombatMessage.fadeOut:Stop()
  CombatMessage:SetAlpha(0)
end

local function CreateCombatMessage()
  local frame = CombatText.Create({
    name = "PleebUI_QualityCombatMsg",
    width = 360,
    height = 44,
    moverKey = "quality_combat_message",
    label = "Combat Message",
    description = "Live combat message settings.",
    optionsTab = "statusTab",
    anchorKey = "combatMessageAnchor",
    defaults = POSITION_DEFAULTS.combatMessage,
    sizeKey = "combatMessageFontSize",
    defaultVisibility = { Solo = false },
    isAvailable = function() return GetQ().combatMessage end,
  })
  frame:SetAlpha(0)

  local fadeIn = frame:CreateAnimationGroup()
  frame.fadeIn = fadeIn
  local showAlpha = fadeIn:CreateAnimation("Alpha")
  showAlpha:SetFromAlpha(0)
  showAlpha:SetToAlpha(1)
  showAlpha:SetDuration(1)
  showAlpha:SetSmoothing("IN_OUT")

  local fadeOut = frame:CreateAnimationGroup()
  frame.fadeOut = fadeOut
  local hideAlpha = fadeOut:CreateAnimation("Alpha")
  hideAlpha:SetFromAlpha(1)
  hideAlpha:SetToAlpha(0)
  hideAlpha:SetDuration(2)
  hideAlpha:SetSmoothing("IN_OUT")

  fadeIn:SetScript("OnFinished", function() fadeOut:Play() end)
  fadeOut:SetScript("OnFinished", function() frame:SetAlpha(0) end)

  frame:SetScript("OnEvent", P:Def("CombatMessage_OnEvent", function(self, event)
    StopCombatMessage()
    self.text:SetText(event == "PLAYER_REGEN_DISABLED" and "Entering Combat" or "Leaving Combat")
    fadeIn:Play()
  end))
  return frame
end

local function ApplyCombatMessage(q)
  if q.combatMessage then
    CombatMessage = CombatMessage or CreateCombatMessage()
    CombatMessage:ApplyAnchor()
    CombatMessage:SetFontSize(q.combatMessageFontSize)
    CombatMessage:RegisterEvent("PLAYER_REGEN_DISABLED")
    CombatMessage:RegisterEvent("PLAYER_REGEN_ENABLED")
  elseif CombatMessage then
    CombatMessage:UnregisterAllEvents()
    StopCombatMessage()
  end
end

local CombatTimer
local CombatTimerStart
local CombatTimerTicker
local CombatTimerLastSecond

local function ApplyCombatTimerAppearance(frame, q)
  local background = q.combatTimerBackgroundColor
  local border = q.combatTimerBorderColor
  frame:SetSize(q.combatTimerWidth, q.combatTimerHeight)
  ns.Theme.SetSquareBackdrop(frame, {
    bg = { background.r, background.g, background.b, q.combatTimerBackground and background.a or 0 },
    border = { border.r, border.g, border.b, border.a },
  }, q.combatTimerBackground and q.combatTimerBorder and q.combatTimerBorderSize or 0)
end

local function StopCombatTimer()
  CombatTimerStart = nil
  if CombatTimerTicker then
    CombatTimerTicker:Cancel()
    CombatTimerTicker = nil
  end
end

local function RefreshCombatTimerVisibility()
  if ns.Flags.IsEditing then
    local previewVisible = ns.FrameUtil.IsMoverPreviewVisible("quality_combat_timer")
    if previewVisible and not CombatTimerStart then
      CombatTimer.text:SetText("01:23")
    end
    CombatTimer:SetAlpha(previewVisible and 1 or 0)
  else
    CombatTimer:SetAlpha(CombatTimerStart and 1 or 0)
  end
end

local function CombatTimer_Update()
  local seconds = math.floor(math.max(0, GetTime() - CombatTimerStart))
  if seconds == CombatTimerLastSecond then return end
  CombatTimerLastSecond = seconds
  CombatTimer.text:SetFormattedText("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end
CombatTimer_Update = P:DefCallback("CombatTimer_Update", CombatTimer_Update)

local function CreateCombatTimer()
  local frame = CombatText.Create({
    name = "PleebUI_CombatTimer",
    template = "BackdropTemplate",
    width = GetQ().combatTimerWidth,
    height = GetQ().combatTimerHeight,
    moverKey = "quality_combat_timer",
    label = "Combat Timer",
    description = "Live combat timer settings.",
    optionsTab = "statusTab",
    anchorKey = "combatTimerAnchor",
    defaults = POSITION_DEFAULTS.combatTimer,
    sizeKey = "combatTimerFontSize",
    isAvailable = function() return GetQ().combatTimer end,
    smartSnap = { family = "positionOnly" },
    onPreviewVisibilityChanged = RefreshCombatTimerVisibility,
  })
  frame:SetScript("OnEvent", function(_, event)
    StopCombatTimer()
    if event == "PLAYER_REGEN_DISABLED" then
      CombatTimerStart = GetTime()
      CombatTimerLastSecond = nil
      CombatTimer_Update()
      CombatTimerTicker = C_Timer.NewTicker(1, CombatTimer_Update)
    end
    RefreshCombatTimerVisibility()
  end)
  return frame
end

local function ApplyCombatTimer(q)
  if q.combatTimer then
    CombatTimer = CombatTimer or CreateCombatTimer()
    CombatTimer:ApplyAnchor()
    CombatTimer:SetFontSize(q.combatTimerFontSize)
    ApplyCombatTimerAppearance(CombatTimer, q)
    CombatTimer:RegisterEvent("PLAYER_REGEN_DISABLED")
    CombatTimer:RegisterEvent("PLAYER_REGEN_ENABLED")
  elseif CombatTimer then
    CombatTimer:UnregisterAllEvents()
    StopCombatTimer()
  end
  if CombatTimer then RefreshCombatTimerVisibility() end
end

local COMBAT_WARNING_MELEE_RANGE_ITEM = 8149
local COMBAT_WARNING_RANGE_INTERVAL = 0.15

local CombatWarning
local CombatWarningRangeTicker
local CombatWarningPlayerInCombat = false
local CombatWarningRelevantContent = false
local CombatWarningMeleeSpec = false

local function CombatWarning_RefreshMeleeSpec()
  local _, classFile = UnitClass("player")

  if classFile == "DEATHKNIGHT" or classFile == "ROGUE" or classFile == "WARRIOR" then
    CombatWarningMeleeSpec = true
    return
  end

  if ns.Client.IsForever then
    CombatWarningMeleeSpec = false
    return
  end

  local specIndex = GetSpecialization()
  local specID = specIndex and GetSpecializationInfo(specIndex)
  if not specID then
    CombatWarningMeleeSpec = false
    return
  end

  if classFile == "DRUID" then
    CombatWarningMeleeSpec = specID ~= 102 and specID ~= 105
  elseif classFile == "DEMONHUNTER" then
    CombatWarningMeleeSpec = specID == 577 or specID == 581
  elseif classFile == "HUNTER" then
    CombatWarningMeleeSpec = specID ~= 253 and specID ~= 254
  elseif classFile == "PALADIN" then
    CombatWarningMeleeSpec = specID ~= 65
  elseif classFile == "SHAMAN" then
    CombatWarningMeleeSpec = specID == 263
  elseif classFile == "MONK" then
    CombatWarningMeleeSpec = specID ~= 270
  else
    CombatWarningMeleeSpec = false
  end
end

local function CombatWarning_RefreshContent()
  local _, instanceType = IsInInstance()
  CombatWarningRelevantContent = instanceType == "raid" or C_ChallengeMode.IsChallengeModeActive()
end

local function CombatWarning_StopRangeTicker()
  if CombatWarningRangeTicker then
    CombatWarningRangeTicker:Cancel()
    CombatWarningRangeTicker = nil
  end
end

local function CreateCombatWarning()
  local frame = CombatText.Create({
    name = "PleebUI_CombatWarning",
    width = 600,
    height = 80,
    moverKey = "quality_combat_warning",
    label = "Combat Warning",
    description = "No target and melee range warnings.",
    optionsTab = "combatTab",
    anchorKey = "combatWarningAnchor",
    defaults = POSITION_DEFAULTS.combatWarning,
    sizeKey = "combatWarningFontSize",
    defaultVisibility = { Solo = false },
    isAvailable = function()
      local q = GetQ()
      return q.noTargetWarning or q.notAttackingWarning
    end,
  })

  frame.text:SetTextColor(1, 0, 0, 1)
  frame.text:SetText("NO TARGET")
  frame.text:Hide()
  frame.rangeText = CombatText.AddLine(frame)
  frame.rangeText:SetTextColor(1, 0, 0, 1)
  frame.rangeText:SetText("OUT OF MELEE RANGE")
  frame.rangeText:Hide()
  return frame
end

local function CombatWarning_UpdateRange()
  local inRange = C_Item.IsItemInRange(COMBAT_WARNING_MELEE_RANGE_ITEM, "target")
  if canaccessvalue(inRange) and inRange == nil then
    CombatWarning.rangeText:SetAlpha(0)
  else
    CombatWarning.rangeText:SetAlphaFromBoolean(inRange, 0, 1)
  end
end
CombatWarning_UpdateRange = P:Def("CombatWarning_UpdateRange", CombatWarning_UpdateRange)

local function CombatWarning_Update()
  local q = GetQ()
  local active = CombatWarningPlayerInCombat and CombatWarningRelevantContent
  local hasTarget = UnitExists("target")
  local checkRange = active and hasTarget and q.notAttackingWarning
    and CombatWarningMeleeSpec and UnitCanAttack("player", "target")

  CombatWarning.text:SetShown(active and not hasTarget and q.noTargetWarning)
  if checkRange then
    if not CombatWarningRangeTicker then
      CombatWarningRangeTicker = C_Timer.NewTicker(COMBAT_WARNING_RANGE_INTERVAL, CombatWarning_UpdateRange)
    end
    CombatWarning.rangeText:Show()
    CombatWarning_UpdateRange()
  else
    CombatWarning_StopRangeTicker()
    CombatWarning.rangeText:Hide()
  end
end
CombatWarning_Update = P:Def("CombatWarning_Update", CombatWarning_Update)

local CombatWarning_OnEvent = P:Def("CombatWarning_OnEvent", function(_, event, unit)
  if event == "PLAYER_REGEN_DISABLED" then
    CombatWarningPlayerInCombat = true
  elseif event == "PLAYER_REGEN_ENABLED" then
    CombatWarningPlayerInCombat = false
  elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
    if unit and unit ~= "player" then
      return
    end
    CombatWarning_RefreshMeleeSpec()
  elseif event == "CHALLENGE_MODE_START" then
    CombatWarningRelevantContent = true
  elseif event == "CHALLENGE_MODE_COMPLETED" or event == "CHALLENGE_MODE_RESET" then
    CombatWarningRelevantContent = false
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    CombatWarningPlayerInCombat = UnitAffectingCombat("player")
    CombatWarning_RefreshContent()
  end

  CombatWarning_Update()
end)

local function ApplyCombatWarnings(q)
  if CombatWarning then
    CombatWarning:UnregisterAllEvents()
    CombatWarning_StopRangeTicker()
  end
  if not q.noTargetWarning and not q.notAttackingWarning then
    if CombatWarning then
      CombatWarning.text:Hide()
      CombatWarning.rangeText:Hide()
    end
    return
  end

  if not CombatWarning then
    CombatWarning = CreateCombatWarning()
    CombatWarning:SetScript("OnEvent", CombatWarning_OnEvent)
  end
  CombatWarning:ApplyAnchor()
  CombatWarning:SetFontSize(q.combatWarningFontSize)
  CombatWarningPlayerInCombat = UnitAffectingCombat("player")
  CombatWarning_RefreshContent()
  CombatWarning_RefreshMeleeSpec()

  CombatWarning:RegisterEvent("PLAYER_ENTERING_WORLD")
  CombatWarning:RegisterEvent("PLAYER_REGEN_DISABLED")
  CombatWarning:RegisterEvent("PLAYER_REGEN_ENABLED")
  CombatWarning:RegisterEvent("PLAYER_TARGET_CHANGED")
  CombatWarning:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  CombatWarning:RegisterEvent("CHALLENGE_MODE_START")
  CombatWarning:RegisterEvent("CHALLENGE_MODE_COMPLETED")
  CombatWarning:RegisterEvent("CHALLENGE_MODE_RESET")
  if q.notAttackingWarning then
    CombatWarning:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    CombatWarning:RegisterUnitEvent("UNIT_FACTION", "target")
    CombatWarning:RegisterUnitEvent("UNIT_TARGETABLE_CHANGED", "target")
  end
  CombatWarning_Update()
end

local CursorRing
local CursorRingScale = UIParent:GetEffectiveScale()
local CursorRingClicking = false
local CursorRingCachedShowOutline = true

local function CursorRing_SyncScale()
  CursorRingScale = UIParent:GetEffectiveScale()

  if CursorRing then
    CursorRing.__puiLastCursorX = nil
    CursorRing.__puiLastCursorY = nil
  end
end

local function CursorRing_UpdateClickOutline()
  local f = CursorRing

  CursorRingClicking = CursorRingCachedShowOutline
    and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton"))
    or false

  if f.__puiCursorRingOutlineShown ~= CursorRingClicking then
    f.__puiCursorRingOutlineShown = CursorRingClicking
    f.Outline:SetShown(CursorRingClicking)
  end
end

local function EnsureCursorRing()
  if CursorRing then return CursorRing end

  local f = CreateFrame("Frame", "PleebUI_CursorRing", UIParent)
  f:SetFrameStrata("LOW")
  f:SetFrameLevel(1)
  f:SetSize(1, 1)
  f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 0, 0)

  -- Never participate in input.
  f:EnableMouse(false)
  f:EnableMouseWheel(false)
  f:SetMouseClickEnabled(false)
  f:SetMouseMotionEnabled(false)
  f:EnableKeyboard(false)
  f:SetPropagateKeyboardInput(true)

  local texPath = [[Interface\AddOns\PleebUI\Media\Textures\Pleebring.tga]]

  f.Outline = f:CreateTexture(nil, "BACKGROUND")
  f.Outline:SetPoint("CENTER")
  f.Outline:SetTexture(texPath)
  f.Outline:Hide()

  f.Ring = f:CreateTexture(nil, "OVERLAY")
  f.Ring:SetPoint("CENTER")
  f.Ring:SetTexture(texPath)

  f:SetScript("OnEvent", function(_, event)
    if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
      CursorRing_SyncScale()
    else
      CursorRing_UpdateClickOutline()
    end
  end)

  CursorRing = f
  return f
end

local function CursorRing_Apply()
  local q = GetQ()
  local f = CursorRing

  local ringSize = Round(q.cursorRingSize)
  f:SetSize(ringSize, ringSize)
  f.Ring:SetSize(ringSize, ringSize)
  f.Ring:SetVertexColor(q.cursorRingColor.r, q.cursorRingColor.g, q.cursorRingColor.b, q.cursorRingColor.a)
  f.Ring:SetShown(q.cursorRingShowInner)

  local outSz = Round(q.cursorRingSize + q.cursorRingOutlineSize)
  f.Outline:SetSize(outSz, outSz)
  f.Outline:SetVertexColor(q.cursorRingOutlineColor.r, q.cursorRingOutlineColor.g, q.cursorRingOutlineColor.b, q.cursorRingOutlineColor.a)

  CursorRingCachedShowOutline = q.cursorRingShowOutline
end

local function CursorRing_OnUpdate()
  local f = CursorRing
  local x, y = GetCursorPosition()

  if x == f.__puiLastCursorX and y == f.__puiLastCursorY then
    return
  end

  f.__puiLastCursorX = x
  f.__puiLastCursorY = y
  f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / CursorRingScale, y / CursorRingScale)
end
CursorRing_OnUpdate = P:Def("CursorRing_OnUpdate", CursorRing_OnUpdate)

local function ApplyCursorRing(enabled)
  if not enabled and not CursorRing then return end
  local f = EnsureCursorRing()

  f:UnregisterAllEvents()

  if enabled then
    CursorRing_Apply()
    CursorRing_SyncScale()

    f.__puiCursorRingOutlineShown = nil
    f:RegisterEvent("GLOBAL_MOUSE_DOWN")
    f:RegisterEvent("GLOBAL_MOUSE_UP")
    f:RegisterEvent("UI_SCALE_CHANGED")
    f:RegisterEvent("DISPLAY_SIZE_CHANGED")
    f:SetScript("OnUpdate", CursorRing_OnUpdate)
    f:Show()

    CursorRing_OnUpdate()
    CursorRing_UpdateClickOutline()
  else
    f:SetScript("OnUpdate", nil)
    f.Outline:Hide()
    f.__puiCursorRingOutlineShown = nil
    f:Hide()
    CursorRingClicking = false
  end
end

-- Crosshair (screen center)
local Crosshair

local function EnsureCrosshair()
  if Crosshair then return Crosshair end

  local f = CreateFrame("Frame", "PleebUI_Crosshair", UIParent)
  f:SetFrameStrata("LOW")
  f:SetFrameLevel(1)
  f:SetAllPoints(UIParent)

  -- Fullscreen visual only, never capture mouse.
  f:EnableMouse(false)
  f:EnableMouseWheel(false)
  f:SetMouseClickEnabled(false)
  f:SetMouseMotionEnabled(false)

  local function MakeLine(layer)
    local t = f:CreateTexture(nil, layer)
    t:SetTexture([[Interface\Buttons\WHITE8x8]])
    t:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    return t
  end

  f.H = MakeLine("OVERLAY")
  f.V = MakeLine("OVERLAY")

  Crosshair = f
  return f
end

local function Crosshair_Apply()
  local q = GetQ()
  local f = Crosshair

  local lineLength = Round(q.crosshairLength * 2)
  local lineThickness = Round(q.crosshairThickness)

  f.H:ClearAllPoints()
  f.H:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f.H:SetSize(lineLength, lineThickness)

  f.V:ClearAllPoints()
  f.V:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f.V:SetSize(lineThickness, lineLength)

  f.H:SetVertexColor(q.crosshairColor.r, q.crosshairColor.g, q.crosshairColor.b, q.crosshairColor.a)
  f.V:SetVertexColor(q.crosshairColor.r, q.crosshairColor.g, q.crosshairColor.b, q.crosshairColor.a)
end

local function ApplyCrosshair(enabled)
  if enabled then
    EnsureCrosshair():Show()
    Crosshair_Apply()
  elseif Crosshair then
    Crosshair:Hide()
  end
end

-- Pet warning helpers
local PET_HEAL_WARN_HUNTER_SPELL_ID = 136
local PET_HEAL_WARN_WARLOCK_SPELL_ID = 755
local PET_HEAL_WARN_THROTTLE = 0.20

local PetHealWarnCurve
local PetHealWarnCurveThreshold
local PetHealWarnNextUpdate = 0
local PetHealWarnTimer

local function IsHealPetClass()
  local _, class = UnitClass("player")
  return class == "HUNTER" or class == "WARLOCK", class
end

local function GetHealPetSpellID()
  local ok, class = IsHealPetClass()
  if not ok then
    return nil
  end

  if class == "HUNTER" then
    return PET_HEAL_WARN_HUNTER_SPELL_ID
  end

  return PET_HEAL_WARN_WARLOCK_SPELL_ID
end

local function BuildPetHealWarnCurve()
  local q = GetQ()
  local threshold = q.petHealWarningThreshold / 100
  if PetHealWarnCurve and PetHealWarnCurveThreshold == threshold then
    return
  end

  local epsilon = 0.0001

  PetHealWarnCurve = C_CurveUtil.CreateColorCurve()
  PetHealWarnCurveThreshold = threshold
  PetHealWarnCurve:SetType(Enum.LuaCurveType.Step)
  PetHealWarnCurve:AddPoint(0.00, CreateColor(1, 1, 1, 1))
  PetHealWarnCurve:AddPoint(threshold, CreateColor(1, 1, 1, 1))
  PetHealWarnCurve:AddPoint(math.min(1.00, threshold + epsilon), CreateColor(1, 1, 1, 0))
  PetHealWarnCurve:AddPoint(1.00, CreateColor(1, 1, 1, 0))
end

-- Missing Pet warning (pet dead / missing + pet not attacking)
local PetWarning
local PetWarnReadyCheckActive = false

local PetWarnClasses = {
  HUNTER = true,
  WARLOCK = true,
  DEATHKNIGHT = true,
  MAGE = true,
}

local function IsPetClass()
  local _, class = UnitClass("player")
  if not (class and PetWarnClasses[class]) then
    return false
  end

  -- Mage: only warn if the player actually knows Summon Water Elemental.
  if class == "MAGE" then
    return IsPlayerSpell(31687)
  end

  if ns.Client.IsForever then
    return class == "WARLOCK" or (class == "HUNTER" and IsPlayerSpell(883))
  end

  if class == "HUNTER" or class == "DEATHKNIGHT" then
    local specIndex = GetSpecialization()
    local specID = specIndex and GetSpecializationInfo(specIndex)
    if class == "HUNTER" then
      return specID ~= 254
    end
    return specID == 252
  end

  return true
end

local function CreatePetWarning()
  local frame = CombatText.Create({
    name = "PleebUI_PetWarning",
    width = 350,
    height = 50,
    moverKey = "quality_pet_warning",
    label = "Pet Warning",
    description = "Live pet warning settings.",
    optionsTab = "combatTab",
    anchorKey = "petWarningAnchor",
    defaults = POSITION_DEFAULTS.petWarning,
    sizeKey = "petHealWarningFontSize",
    isAvailable = function() return GetQ().petWarningsEnabled and IsPetClass() end,
  })
  frame:Hide()
  return frame
end

local function PetWarn_Hide()
  if PetWarning then PetWarning:Hide() end
end

local function FormatPetWarningText(message, size, iconOnly, showIcon, icon)
  if iconOnly and icon then
    return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", tostring(icon), size, size)
  elseif showIcon and icon then
    return string.format("%s |T%s:%d:%d:0:0:64:64:5:59:5:59|t", message, tostring(icon), size, size)
  end

  return message
end

local function PetWarn_Show(message, opts)
  local f = PetWarning
  local size = opts.fontSize
  local color = opts.color
  local r = color and color.r or 1
  local g = color and color.g or 1
  local b = color and color.b or 1
  local a = color and color.a or 1
  local iconOnly = opts.iconOnly == true
  local showIcon = opts.showIcon == true
  local icon = opts.icon

  if f:IsShown()
    and f.__puiPetWarnMessage == message
    and f.__puiPetWarnFontSize == size
    and f.__puiPetWarnColorR == r
    and f.__puiPetWarnColorG == g
    and f.__puiPetWarnColorB == b
    and f.__puiPetWarnColorA == a
    and f.__puiPetWarnIconOnly == iconOnly
    and f.__puiPetWarnShowIcon == showIcon
    and f.__puiPetWarnIcon == icon
  then
    return
  end

  f.__puiPetWarnMessage = message
  f.__puiPetWarnFontSize = size
  f.__puiPetWarnColorR = r
  f.__puiPetWarnColorG = g
  f.__puiPetWarnColorB = b
  f.__puiPetWarnColorA = a
  f.__puiPetWarnIconOnly = iconOnly
  f.__puiPetWarnShowIcon = showIcon
  f.__puiPetWarnIcon = icon

  f:SetFontSize(size)
  f.text:SetTextColor(r, g, b, a)
  f.text:SetText(FormatPetWarningText(message, size, iconOnly, showIcon, icon))
  f:SetSize(f.text:GetStringWidth() + 40, f.text:GetStringHeight() + 20)
  f:SetAlpha(1)
  f:Show()
end

local function IsDragonridingActive()
  return IsMounted() and IsFlying() and IsAdvancedFlyableArea()
end

local function PetWarn_ShouldHideForDragonriding(q)
  return q.hidePetWarningWhileDragonriding and IsDragonridingActive()
end

local function PetWarn_GetPetState()
  local hasPet = UnitExists("pet")
  local petDead = hasPet and UnitIsDead("pet")
  return hasPet, petDead
end

local function PetWarn_CheckMissingPet(q, hasPet, petDead)
  if not q.missingPetWarning then
    return false
  end

  if not IsPetClass() then
    return false
  end

  local _, class = UnitClass("player")
  if class ~= "HUNTER" then
    if not hasPet or petDead then
      PetWarn_Show(petDead and "***DEAD PET***" or "***SUMMON PET***", {
        fontSize = petDead and q.petDeadWarningFontSize or q.petMissingWarningFontSize,
        color = petDead and q.petDeadWarningColor or q.petMissingWarningColor,
      })
      return true
    end
    return false
  end

  if petDead then
    if UnitAffectingCombat("player") then
      PetWarn_Show("PET DIED", {
        fontSize = q.petDeadWarningFontSize,
        color = q.petDeadWarningColor,
      })
    else
      PetWarn_Show("DEAD PET", {
        fontSize = q.petMissingWarningFontSize,
        color = q.petMissingWarningColor,
      })
    end
    return true
  end

  if not hasPet then
    PetWarn_Show(PetWarnReadyCheckActive and "NO PET" or "SUMMON PET", {
      fontSize = q.petMissingWarningFontSize,
      color = q.petMissingWarningColor,
    })
    return true
  end

  return false
end

local function PetWarn_CheckPetNotAttacking(q, hasPet, petDead)
  if not q.idlePetWarning then
    return false
  end

  if IsHealPetClass() then
    return false
  end

  if not IsPetClass() then
    return false
  end

  if not hasPet or petDead then
    return false
  end

  if not InCombatLockdown() or not UnitAffectingCombat("player") then
    return false
  end

  if not UnitExists("pettarget") and not UnitAffectingCombat("pet") then
    PetWarn_Show("***PET NOT ATTACKING***", {
      fontSize = q.petIdleWarningFontSize,
      color = q.petIdleWarningColor,
    })
    return true
  end

  return false
end

local function PetWarn_CheckHealPet(q, hasPet, petDead)
  if not q.lowHealthPetWarning or not hasPet or petDead then
    return false
  end

  local healClassOK, class = IsHealPetClass()
  if not healClassOK then
    return false
  end

  local hpColor
  if ns.Client.IsRetail122 then
    hpColor = PetHealWarnCurve:Evaluate(UnitHealthPercent("pet", true))
  else
    hpColor = UnitHealthPercent("pet", true, PetHealWarnCurve)
  end
  local icon = C_Spell.GetSpellTexture(GetHealPetSpellID())

  PetWarn_Show(q.petHealWarningText, {
    fontSize = q.petHealWarningFontSize,
    color = class == "HUNTER" and q.petLowHealthWarningColor or nil,
    showIcon = q.petHealWarningShowIcon,
    iconOnly = q.petHealWarningIconOnly,
    icon = icon,
  })

  PetWarning:SetAlpha(hpColor.a)

  return true
end

local function PetWarn_Check()
  local q = GetQ()

  if not q.petWarningsEnabled then
    PetWarn_Hide()
    return
  end

  if PetWarn_ShouldHideForDragonriding(q) then
    PetWarn_Hide()
    return
  end

  local hasPet, petDead = PetWarn_GetPetState()

  if PetWarn_CheckMissingPet(q, hasPet, petDead) then
    return
  end

  if PetWarn_CheckPetNotAttacking(q, hasPet, petDead) then
    return
  end

  if PetWarn_CheckHealPet(q, hasPet, petDead) then
    return
  end

  PetWarn_Hide()
end

local function PetWarn_CheckDelayedHealth()
  PetHealWarnTimer = nil
  PetHealWarnNextUpdate = GetTime() + PET_HEAL_WARN_THROTTLE
  PetWarn_Check()
end

local PetWarnEvents
local ApplyPetWarnings
local function EnsurePetWarnEvents()
  if PetWarnEvents then return PetWarnEvents end

  local f = CreateFrame("Frame")
  PetWarnEvents = f

  f:SetScript("OnEvent", P:Def("PetWarning_OnEvent", function(_, event)
    if event == "READY_CHECK" then
      PetWarnReadyCheckActive = true
    elseif event == "READY_CHECK_FINISHED" then
      PetWarnReadyCheckActive = false
    elseif event == "PLAYER_ENTERING_WORLD" then
      PetWarnReadyCheckActive = false
    end

    if event == "UNIT_HEALTH" then
      if PetHealWarnTimer then
        return
      end

      local now = GetTime()
      if now < PetHealWarnNextUpdate then
        -- The last health change has to be checked too, or the warning stays on a healed pet.
        PetHealWarnTimer = C_Timer.NewTimer(PetHealWarnNextUpdate - now, PetWarn_CheckDelayedHealth)
        return
      end

      PetHealWarnNextUpdate = now + PET_HEAL_WARN_THROTTLE
    end

    if event == "PLAYER_TALENT_UPDATE"
      or event == "PLAYER_SPECIALIZATION_CHANGED"
      or event == "TRAIT_CONFIG_UPDATED"
      or event == "TRAIT_CONFIG_LIST_UPDATED"
    then
      C_Timer.After(0, ApplyPetWarnings)
      return
    end

    -- The flying state can still be the old one while these events run.
    if event == "PLAYER_IS_GLIDING_CHANGED" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
      C_Timer.After(0, PetWarn_Check)
      return
    end

    PetWarn_Check()
  end))

  function f:RefreshState()
    local q = GetQ()

    self:UnregisterAllEvents()
    if PetHealWarnTimer then
      PetHealWarnTimer:Cancel()
      PetHealWarnTimer = nil
    end

    local petClass = IsPetClass()
    local healClass = IsHealPetClass()
    local needsMissing = petClass and q.missingPetWarning
    local needsIdle = petClass and not healClass and q.idlePetWarning
    local needsHealth = healClass and q.lowHealthPetWarning

    if q.petWarningsEnabled and (q.missingPetWarning or q.idlePetWarning or q.lowHealthPetWarning) then
      self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
      self:RegisterEvent("PLAYER_TALENT_UPDATE")
      self:RegisterEvent("TRAIT_CONFIG_UPDATED")
      self:RegisterEvent("TRAIT_CONFIG_LIST_UPDATED")
    end

    if q.petWarningsEnabled and (needsMissing or needsIdle or needsHealth) then
      self:RegisterEvent("PLAYER_ENTERING_WORLD")
      self:RegisterEvent("PLAYER_REGEN_DISABLED")
      self:RegisterEvent("PLAYER_REGEN_ENABLED")
      self:RegisterUnitEvent("UNIT_PET", "player")
      self:RegisterEvent("PET_BAR_UPDATE")
      if q.hidePetWarningWhileDragonriding then
        self:RegisterEvent("PLAYER_IS_GLIDING_CHANGED")
        self:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
      end

      if needsMissing then
        self:RegisterEvent("READY_CHECK")
        self:RegisterEvent("READY_CHECK_FINISHED")
      end

      if needsMissing or needsIdle then
        self:RegisterUnitEvent("UNIT_FLAGS", "pet")
      end

      if needsIdle then
        self:RegisterUnitEvent("UNIT_TARGET", "pet")
      end

      if needsMissing or needsHealth then
        self:RegisterUnitEvent("UNIT_HEALTH", "pet")
      end
    else
      PetWarnReadyCheckActive = false
      PetHealWarnNextUpdate = 0
    end
  end

  return f
end

ApplyPetWarnings = function()
  local q = GetQ()

  if q.petWarningsEnabled and (IsPetClass() or IsHealPetClass()) then
    PetWarning = PetWarning or CreatePetWarning()
    PetWarning:ApplyAnchor()
    if q.lowHealthPetWarning and IsHealPetClass() then BuildPetHealWarnCurve() end
  elseif not PetWarnEvents and not q.petWarningsEnabled then
    return
  end

  local f = EnsurePetWarnEvents()
  f:RefreshState()

  PetWarn_Check()
end

function CombatQuality:RefreshFonts()
  CombatText.RefreshFonts()
end

function CombatQuality:IsEnabled()
  return true
end

function CombatQuality:ApplyRuntimeSettings()
  local q = GetQ()
  ApplyCombatMessage(q)
  ApplyCombatTimer(q)
  ApplyCombatWarnings(q)
  ApplyPetWarnings()
  if ns.Client.IsForever then
    ns.WeaponWarnings.Apply(q)
    ns.ConsumableReminder.Apply(q)
  end
  ns.RaidUtilityModule.ApplyAll()
  ApplyCrosshair(q.crosshair)
  ApplyCursorRing(q.cursorRingShowInner or q.cursorRingShowOutline)
end
CombatQuality.ApplyRuntimeSettings = P:Def("CombatQuality.ApplyRuntimeSettings", CombatQuality.ApplyRuntimeSettings)

local QualityPreviewRoot

local function Quality_GetPreviewWarnings()
  CombatWarning_RefreshMeleeSpec()
  local warnings = { { kind = "Target warnings", slot = 4 } }
  if IsPetClass() then
    warnings[#warnings + 1] = { kind = "Missing pet", slot = 2 }
    warnings[#warnings + 1] = { kind = "Dead pet", slot = 3 }
    if IsHealPetClass() then
      warnings[#warnings + 1] = { kind = "Low pet health", slot = 1 }
    else
      warnings[#warnings + 1] = { kind = "Idle pet", slot = 1 }
    end
  end
  warnings[#warnings + 1] = { kind = "Combat message", slot = 5 }
  warnings[#warnings + 1] = { kind = "Combat timer", slot = 6 }
  return warnings
end

local function Quality_RefreshPreview(root)
  root = root or QualityPreviewRoot
  if not root or not root:IsVisible() then
    return
  end

  local q = GetQ()
  local isCursor = root.__puiQualityPreviewTab == "cursorTab"
  local isGroup = root.__puiQualityPreviewTab == "groupTab"
  local isBuff = root.__puiQualityPreviewTab == "buffTab"

  root.CombatSamples:SetShown(not isCursor and not isGroup and not isBuff)
  if ns.Client.IsForever then root.BuffSamples:SetShown(isBuff) end
  root.CursorLabel:SetShown(isCursor)
  root.CrosshairLabel:SetShown(isCursor)
  root.GroupSamples:SetShown(isGroup)
  root.PreviewHelp:SetShown(not isCursor)
  root.PreviewHelp:ClearAllPoints()
  root.PreviewHelp:SetPoint("BOTTOM", root, "BOTTOM", 0, isGroup and 42 or 8)
  root.Ring:SetShown(isCursor and q.cursorRingShowInner ~= false)
  root.ClickRing:SetShown(isCursor and q.cursorRingShowOutline ~= false)
  root.Horizontal:SetShown(isCursor and q.crosshair)
  root.Vertical:SetShown(isCursor and q.crosshair)

  if isBuff then
    root.Title:SetText("Buff reminders")
    root.PreviewHelp:SetText("Disabled reminders are dimmed")
    ns.ConsumableReminder.RefreshPreview(root.BuffSamples.consumables, q)
    ns.WeaponWarnings.RefreshPreview(root.BuffSamples.weapons, q, math.max(1, root:GetWidth() - 24))
    return
  end

  if isGroup then
    root.Title:SetText("Group tools — sample displays")
    root.PreviewHelp:SetText("Disabled tools are dimmed")
    local size = q.bresLustWidgetIconSize
    root.Bres:SetSize(size, size)
    root.Lust:SetSize(size, size)
    root.Bres:SetAlpha(q.bresWidgetEnable and 1 or 0.35)
    root.Lust:SetAlpha(q.lustWidgetEnable and 1 or 0.35)
    ns.Glow.Show(root.LustGlow, q.lustWidgetEnable and q.lustGlowStyle or "NONE", q.lustGlowColor, q.lustGlowDesign)
    root.Ready:SetAlpha(q.raidUtilityButtonsEnable and 1 or 0.35)
    root.Pull:SetAlpha(q.raidUtilityButtonsEnable and 1 or 0.35)
    root.Pull:SetText("Pull " .. q.raidUtilityPullTimerSeconds)
    return
  end

  if isCursor then
    local ringSize = q.cursorRingSize
    local extraSize = q.cursorRingOutlineSize
    local ringColor = q.cursorRingColor
    local clickColor = q.cursorRingOutlineColor
    local crosshairColor = q.crosshairColor
    local length = q.crosshairLength * 2
    local thickness = q.crosshairThickness

    root.Ring:SetSize(ringSize, ringSize)
    root.Ring:SetVertexColor(ringColor.r, ringColor.g, ringColor.b, ringColor.a)

    root.ClickRing:SetSize(ringSize + extraSize, ringSize + extraSize)
    root.ClickRing:SetVertexColor(clickColor.r, clickColor.g, clickColor.b, clickColor.a)

    root.Horizontal:SetSize(length, thickness)
    root.Vertical:SetSize(thickness, length)
    root.Horizontal:SetVertexColor(
      crosshairColor.r, crosshairColor.g, crosshairColor.b, crosshairColor.a
    )
    root.Vertical:SetVertexColor(
      crosshairColor.r, crosshairColor.g, crosshairColor.b, crosshairColor.a
    )

    root.Title:SetText("Cursor and crosshair")
    root.CursorLabel:SetText("Cursor ring")
    root.CrosshairLabel:SetText("Screen-center crosshair")
    return
  end

  local warnings = Quality_GetPreviewWarnings()
  root.Title:SetText("Combat warnings and displays")
  root.PreviewHelp:SetText("Samples use your current settings")
  local columns = 3
  local rowCount = 2
  local cellWidth = math.max(1, (root:GetWidth() - 32) / columns)
  local cellHeight = math.max(1, (root:GetHeight() - 64) / rowCount)
  for _, sample in pairs(root.samples) do sample:Hide() end
  for _, warning in ipairs(warnings) do
    local index, kind = warning.slot, warning.kind
    local sample = root.samples[index]
    if not sample then
      sample = CreateFrame("Frame", nil, root.CombatSamples)
      sample:SetSize(1, 1)
      sample.content = CreateFrame("Frame", nil, sample)
      sample.content:SetSize(1, 1)
      sample.content:SetPoint("CENTER", sample, "CENTER")
      sample.text = sample.content:CreateFontString(nil, "OVERLAY")
      sample.text:SetPoint("CENTER", sample.content, "CENTER")
      sample.text:SetJustifyH("CENTER")
      root.samples[index] = sample
    end
    local text = ""
    local size = 20
    local color = { r = 1, g = 1, b = 1, a = 1 }

    if kind == "Target warnings" then
      text = CombatWarningMeleeSpec and "NO TARGET\nOUT OF MELEE RANGE" or "NO TARGET"
      size = q.combatWarningFontSize
      color = { r = 1, g = 0, b = 0, a = 1 }
    elseif kind == "Missing pet" then
      text = "SUMMON PET"
      size = q.petMissingWarningFontSize
      color = q.petMissingWarningColor
    elseif kind == "Dead pet" then
      text = "PET DIED"
      size = q.petDeadWarningFontSize
      color = q.petDeadWarningColor
    elseif kind == "Idle pet" then
      text = "***PET NOT ATTACKING***"
      size = q.petIdleWarningFontSize
      color = q.petIdleWarningColor
    elseif kind == "Low pet health" then
      text = q.petHealWarningText
      size = q.petHealWarningFontSize
      local _, class = IsHealPetClass()
      color = class == "HUNTER"
        and q.petLowHealthWarningColor
        or { r = 1, g = 1, b = 1, a = 1 }
      local spellID = GetHealPetSpellID()
      local icon = spellID and C_Spell.GetSpellTexture(spellID) or nil
      text = FormatPetWarningText(text, size, q.petHealWarningIconOnly, q.petHealWarningShowIcon, icon)
    elseif kind == "Combat message" then
      text = "Entering Combat"
      size = q.combatMessageFontSize
    else
      text = "01:23"
      size = q.combatTimerFontSize
    end

    CombatText.SetFont(sample.text, size)
    if kind == "Combat message" or kind == "Combat timer" then
      local themeColor = ns.Theme.GetColors().text
      color = { r = themeColor[1], g = themeColor[2], b = themeColor[3], a = themeColor[4] }
    end
    sample.text:SetTextColor(
      color.r or 1, color.g or 1, color.b or 1, color.a or 1
    )
    sample.text:SetText(text)

    if kind == "Combat timer" then
      ApplyCombatTimerAppearance(sample.content, q)
    end
    sample:ClearAllPoints()
    sample:SetPoint("CENTER", root.CombatSamples, "TOPLEFT",
      16 + (index - 1) % columns * cellWidth + cellWidth / 2,
      -34 - math.floor((index - 1) / columns) * cellHeight - cellHeight / 2)
    sample:Show()
  end
end

local function Quality_BuildPreview(_, _, shell, path)
  local host = shell.previewHost

  if not shell.__puiQualityPreviewRoot then
    local root = CreateFrame("Frame", nil, host, "BackdropTemplate")
    shell.__puiQualityPreviewRoot = root
    root:EnableMouse(false)

    local title = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", root, "TOP", 0, -12)
    root.Title = title

    root.CombatSamples = CreateFrame("Frame", nil, root)
    root.CombatSamples:SetAllPoints(root)
    root.samples = {}
    if ns.Client.IsForever then
      local samples = CreateFrame("Frame", nil, root)
      samples:SetAllPoints(root)
      samples.consumables = ns.ConsumableReminder.CreatePreview(samples)
      samples.consumables:SetPoint("BOTTOM", samples, "CENTER", 0, 6)
      samples.weapons = ns.WeaponWarnings.CreatePreview(samples)
      samples.weapons:SetPoint("CENTER", samples, "CENTER", 0, -30)
      root.BuffSamples = samples
    end

    local ringTexture = [[Interface\AddOns\PleebUI\Media\Textures\Pleebring.tga]]

    root.ClickRing = root:CreateTexture(nil, "ARTWORK")
    root.ClickRing:SetTexture(ringTexture)
    root.ClickRing:SetPoint("CENTER", root, "CENTER", -100, 0)

    root.Ring = root:CreateTexture(nil, "OVERLAY")
    root.Ring:SetTexture(ringTexture)
    root.Ring:SetPoint("CENTER", root, "CENTER", -100, 0)

    root.Horizontal = root:CreateTexture(nil, "OVERLAY")
    root.Horizontal:SetTexture([[Interface\Buttons\WHITE8x8]])
    root.Horizontal:SetPoint("CENTER", root, "CENTER", 100, 0)

    root.Vertical = root:CreateTexture(nil, "OVERLAY")
    root.Vertical:SetTexture([[Interface\Buttons\WHITE8x8]])
    root.Vertical:SetPoint("CENTER", root, "CENTER", 100, 0)

    root.CursorLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    root.CursorLabel:SetPoint("BOTTOM", root, "BOTTOM", -100, 18)
    root.CrosshairLabel = root:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    root.CrosshairLabel:SetPoint("BOTTOM", root, "BOTTOM", 100, 18)
    root.PreviewHelp = root:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    root.PreviewHelp:SetPoint("BOTTOM", root, "BOTTOM", 0, 8)

    root.GroupSamples = CreateFrame("Frame", nil, root)
    root.GroupSamples:SetAllPoints(root)
    for _, sample in ipairs({
      { key = "Bres", texture = 136080, text = "Battle resurrection", time = "04:30", count = "1", x = -100 },
      { key = "Lust", texture = 136012, text = "Bloodlust", time = "00:32", x = 100 },
    }) do
      local icon = CreateFrame("Frame", nil, root.GroupSamples)
      icon:SetPoint("CENTER", root.GroupSamples, "CENTER", sample.x, 10)
      local texture = icon:CreateTexture(nil, "ARTWORK")
      texture:SetAllPoints(icon)
      texture:SetTexture(sample.texture)
      icon.icon = texture
      ns.IconSkin.MakeIconSquare(icon, { crop = 0.08 })
      ns.IconSkin.ApplyBorder(icon, { thickness = 2 })
      local timer = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      timer:SetPoint("TOP", icon, "BOTTOM", 0, -4)
      timer:SetText(sample.time)
      ns.Theme.ApplyFont(timer, "body")
      if sample.count then
        local count = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        count:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -2, -2)
        count:SetText(sample.count)
        ns.Theme.ApplyFont(count, "body")
      end
      local label = icon:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      label:SetPoint("BOTTOM", icon, "TOP", 0, 6)
      label:SetText(sample.text)
      ns.Theme.ApplyFont(label, "header")
      root[sample.key] = icon
    end
    root.LustGlow = ns.Glow.Attach(root.Lust, 8)
    for index, sample in ipairs({ { key = "Ready", text = "Ready check" }, { key = "Pull", text = "Pull 10" } }) do
      local button = CreateFrame("Button", nil, root.GroupSamples, "UIPanelButtonTemplate")
      button:SetSize(120, 24)
      button:SetPoint("BOTTOM", root.GroupSamples, "BOTTOM", (index - 1.5) * 132, 12)
      button:SetText(sample.text)
      button:EnableMouse(false)
      ns.Theme.WidgetSkins.UIButton(button)
      root[sample.key] = button
    end

    root:SetScript("OnSizeChanged", Quality_RefreshPreview)
  end

  local root = shell.__puiQualityPreviewRoot
  QualityPreviewRoot = root
  root.__puiQualityPreviewTab = path[2] or "combatTab"
  root:SetParent(host)
  root:ClearAllPoints()
  root:SetAllPoints(host)
  root:Show()

  local colors = ns.Theme.GetColors()
  ns.Theme.SetSquareBackdrop(root, {
    bg = colors.background,
    border = colors.border,
  }, ns.Theme.GetEdgeSize())

  ns.Theme.ApplyFont(root.Title, "header")
  root.Title:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])

  Quality_RefreshPreview()
  return true
end

local options = ns.OptionsUtil.NewBuilder({
  Get = GetQ,
  Changed = function()
    Addon:ApplyOptionsChange("CombatTools", {})
    Quality_RefreshPreview()
  end,
})

local function DisabledWhenOff(key)
  return function(q) return not q[key] end
end

local function DisabledWhenPetFeatureOff(key)
  return function(q) return not q.petWarningsEnabled or not q[key] end
end

local function OpacityOption(key, option)
  option.step = 0.01
  option.read = function(q) return q[key].a end
  option.write = function(q, value) q[key].a = value end
  return options:Opacity(key, option)
end

local function BuildTargetWarningOptions()
  local function MissingMeleeWarning()
    CombatWarning_RefreshMeleeSpec()
    return not CombatWarningMeleeSpec
  end

  return ns.OptionsUtil.InlineGroup("Target and range warnings", 5, {
    help = {
      type = "description", order = 1,
      name = "Only shown during combat in a raid instance or active Mythic+ key.",
    },
    noTargetWarning = options:Toggle("noTargetWarning", { name = "No target", order = 2 }),
    notAttackingWarning = options:Toggle("notAttackingWarning", {
      name = "Out of melee range", order = 3, hidden = MissingMeleeWarning,
    }),
    fontSize = options:FontSize("combatWarningFontSize", {
      field = FIELDS.combatWarningFontSize, order = 50,
      disabled = function(q)
        return not q.noTargetWarning and (MissingMeleeWarning() or not q.notAttackingWarning)
      end,
    }),
  })
end

local function BuildPetWarningOptions()
  local InlineGroup = ns.OptionsUtil.InlineGroup
  local BuildTextGroup = ns.OptionsSchema.BuildTextGroup
  local missingOff = DisabledWhenPetFeatureOff("missingPetWarning")
  local idleOff = DisabledWhenPetFeatureOff("idlePetWarning")
  local healthOff = DisabledWhenPetFeatureOff("lowHealthPetWarning")
  local function NotPetClass() return not IsPetClass() end
  local function NotHealPetClass() return not IsHealPetClass() end

  local missing = BuildTextGroup("Missing pet", 10, {
    fontSize = options:FontSize("petMissingWarningFontSize", { field = FIELDS.petMissingWarningFontSize, disabled = missingOff }),
    textColor = options:NamedColor("petMissingWarningColor", { disabled = missingOff }),
  })
  missing.hidden = NotPetClass
  local dead = BuildTextGroup("Dead pet", 15, {
    fontSize = options:FontSize("petDeadWarningFontSize", { field = FIELDS.petDeadWarningFontSize, disabled = missingOff }),
    textColor = options:NamedColor("petDeadWarningColor", { disabled = missingOff }),
  })
  dead.hidden = NotPetClass

  return InlineGroup("Pet warnings", 10, {
    petWarningsEnabled = options:Toggle("petWarningsEnabled", { name = "Show pet warnings", order = 1 }),
    hidePetWarningWhileDragonriding = options:Toggle("hidePetWarningWhileDragonriding", {
      name = "Hide while skyriding", order = 2, disabled = DisabledWhenOff("petWarningsEnabled"),
    }),
    missingPetWarning = options:Toggle("missingPetWarning", {
      name = "Show missing or dead pet", order = 3,
      hidden = NotPetClass, disabled = DisabledWhenOff("petWarningsEnabled"),
    }),
    missing = missing,
    dead = dead,
    idlePet = InlineGroup("Idle pet", 20, {
      enabled = options:Toggle("idlePetWarning", {
        name = "Show idle pet warning", order = 1, disabled = DisabledWhenOff("petWarningsEnabled"),
      }),
      size = options:FontSize("petIdleWarningFontSize", {
        field = FIELDS.petIdleWarningFontSize, order = 50, disabled = idleOff,
      }),
      color = options:NamedColor("petIdleWarningColor", { name = "Text color", order = 70, disabled = idleOff }),
    }, function() return not IsPetClass() or IsHealPetClass() end),
    lowHealth = InlineGroup("Low health", 30, {
      enabled = options:Toggle("lowHealthPetWarning", {
        name = "Show low health warning", order = 1, disabled = DisabledWhenOff("petWarningsEnabled"),
      }),
      threshold = options:Range("petHealWarningThreshold", {
        name = "Health threshold", order = 2, min = 10, max = 50, disabled = healthOff,
      }),
      showIcon = options:Toggle("petHealWarningShowIcon", { name = "Show heal icon", order = 5, disabled = healthOff }),
      iconOnly = options:Toggle("petHealWarningIconOnly", { name = "Icon only", order = 6, disabled = healthOff }),
      text = options:Input("petHealWarningText", { name = "Warning text", order = 7, disabled = healthOff }),
      size = options:FontSize("petHealWarningFontSize", {
        field = FIELDS.petHealWarningFontSize, order = 50, disabled = healthOff,
      }),
      color = options:NamedColor("petLowHealthWarningColor", {
        name = "Text color", order = 70, disabled = healthOff,
        hidden = function()
          local _, class = UnitClass("player")
          return class ~= "HUNTER"
        end,
      }),
    }, NotHealPetClass),
  }, NotPetClass)
end

local function BuildStatusOptions()
  local function BorderOff(q) return not q.combatTimerBackground or not q.combatTimerBorder end
  local backgroundOff = DisabledWhenOff("combatTimerBackground")

  return {
    combatMessages = ns.OptionsSchema.BuildTextGroup("Combat status messages", 10, {
      showText = options:Toggle("combatMessage", {
        desc = "Briefly shows Entering Combat or Leaving Combat when your combat status changes.",
      }),
      fontSize = options:FontSize("combatMessageFontSize", {
        field = FIELDS.combatMessageFontSize, disabled = DisabledWhenOff("combatMessage"),
      }),
    }),
    combatTimer = ns.OptionsSchema.BuildTextGroup("Time in combat", 20, {
      showText = options:Toggle("combatTimer", {
        desc = "Shows elapsed time in minutes and seconds while you are in combat. The timer starts again when you enter combat.",
      }),
      fontSize = options:FontSize("combatTimerFontSize", {
        field = FIELDS.combatTimerFontSize, disabled = DisabledWhenOff("combatTimer"),
      }),
      background = options:Toggle("combatTimerBackground", {
        name = "Show background", order = 110, disabled = DisabledWhenOff("combatTimer"),
      }),
      backgroundWidth = options:Range("combatTimerWidth", {
        name = "Background width", order = 120, min = 20, max = 600, disabled = backgroundOff,
      }),
      backgroundHeight = options:Range("combatTimerHeight", {
        name = "Background height", order = 130, min = 10, max = 200, disabled = backgroundOff,
      }),
      backgroundColor = options:NamedColor("combatTimerBackgroundColor", {
        name = "Background color", order = 140, disabled = backgroundOff,
      }),
      backgroundOpacity = OpacityOption("combatTimerBackgroundColor", {
        name = "Background opacity", order = 145, disabled = backgroundOff,
      }),
      border = options:Toggle("combatTimerBorder", { name = "Show border", order = 150, disabled = backgroundOff }),
      borderSize = options:BorderSize("combatTimerBorderSize", {
        order = 160, min = 1, max = 8, disabled = BorderOff,
      }),
      borderColor = options:NamedColor("combatTimerBorderColor", { name = "Border color", order = 170, disabled = BorderOff }),
      borderOpacity = OpacityOption("combatTimerBorderColor", {
        name = "Border opacity", order = 175, disabled = BorderOff,
      }),
      backgroundHelp = {
        type = "description", order = 180,
        name = "Background width and height stay fixed when the digits or font size change.",
      },
    }),
  }
end

local function BuildCursorOptions()
  local InlineGroup = ns.OptionsUtil.InlineGroup
  local innerOff = DisabledWhenOff("cursorRingShowInner")
  local clickOff = DisabledWhenOff("cursorRingShowOutline")
  local crosshairOff = DisabledWhenOff("crosshair")
  local inner = InlineGroup("Inner ring", 10, {
    shown = options:Toggle("cursorRingShowInner", { name = "Show ring", order = 10 }),
    size = options:Range("cursorRingSize", {
      name = "Size", order = 20, min = 8, max = 128,
      desc = "Base size used by both rings. It still changes the click ring when the inner ring is hidden.",
      disabled = function(q) return not q.cursorRingShowInner and not q.cursorRingShowOutline end,
    }),
    color = options:NamedColor("cursorRingColor", {
      name = "Color", order = 30, desc = "Color of the inner ring.", disabled = innerOff,
    }),
  })
  inner.arg = { puiExplicit = true }
  local click = InlineGroup("Click ring", 20, {
    shown = options:Toggle("cursorRingShowOutline", { name = "Show ring", order = 10 }),
    size = options:Range("cursorRingOutlineSize", {
      name = "Extra size", order = 20, min = 0, max = 128,
      desc = "Extra size added to the base ring size when you click.", disabled = clickOff,
    }),
    color = options:NamedColor("cursorRingOutlineColor", {
      name = "Color", order = 30, desc = "Color of the ring shown when you click.", disabled = clickOff,
    }),
  })
  click.arg = { puiExplicit = true }
  return {
    innerRing = inner,
    clickRing = click,
    crosshairSettings = InlineGroup("Crosshair", 30, {
      crosshair = options:Toggle("crosshair", { name = "Crosshair (screen center)", order = 1 }),
      crosshairLength = options:Range("crosshairLength", {
        name = "Length", order = 2, min = 2, max = 100, disabled = crosshairOff,
      }),
      crosshairThickness = options:Range("crosshairThickness", {
        name = "Thickness", order = 3, min = 1, max = 10, disabled = crosshairOff,
      }),
      crosshairColor = options:NamedColor("crosshairColor", { name = "Color", order = 4, disabled = crosshairOff }),
    }),
  }
end

local function BuildBuffOptions(playerClass)
  local function WeaponWarningsOff(q) return not ns.WeaponWarnings.IsEnabled(q) end
  local weaponBuffs = {
    enabled = options:Toggle("weaponBuffWarnings", {
      name = "Track weapon buffs per hand", order = 1, read = ns.WeaponWarnings.IsEnabled,
      desc = "Warns out of combat when a weapon is missing its poison, imbue, or temporary coating, or has 5 minutes or less left. A ready check shows the time left for 10 seconds.",
    }),
    fontSize = options:FontSize("weaponWarningFontSize", {
      field = FIELDS.weaponWarningFontSize, order = 50, disabled = WeaponWarningsOff,
    }),
  }
  if playerClass == "ROGUE" then
    weaponBuffs.stones = options:Toggle("weaponStoneWarnings", {
      name = "Also track stones", order = 2, disabled = WeaponWarningsOff,
      desc = "Reminds you about a sharpening stone or weightstone as well as a poison on each weapon.",
    })
  end

  return {
    weaponWarnings = ns.OptionsUtil.InlineGroup("Weapon buffs", 15, weaponBuffs),
    consumableReminder = ns.OptionsUtil.InlineGroup("Consumables", 16, {
      enabled = options:Toggle("consumableReminder", {
        name = "Remind me on ready checks", order = 1,
        desc = "On a ready check in a raid, shows an icon for each buff you are missing or that has 5 minutes or less left. Click it to use the item. Only includes consumables you have in your bags and can use.",
      }),
      types = options:Multiselect("types", {
        name = "Buff types",
        desc = "Untick a type to stop being reminded about it.",
        order = 2,
        values = ns.ConsumableReminder.TypeNames,
        disabled = DisabledWhenOff("consumableReminder"),
        read = ns.ConsumableReminder.IsTypeEnabled,
        write = ns.ConsumableReminder.SetTypeEnabled,
      }),
    }),
  }
end

local function BuildOptions()
  local _, playerClass = UnitClass("player")
  local warnings = {
    combatWarnings = BuildTargetWarningOptions(),
    petWarnings = BuildPetWarningOptions(),
  }
  if playerClass == "HUNTER" then
    warnings.emergencySalve = ns.Modules.HunterTools:GetOptions()
  end

  local groupTools = ns.RaidUtilityModule.BuildRaidUtilityOptions(options)
  groupTools.battleResLust = ns.RaidUtilityModule.BuildBresLustOptions(options)

  local tabs = {
    combatTab = { type = "group", name = "Warnings", order = 1, args = warnings },
    statusTab = { type = "group", name = "Timer and messages", order = 4, args = BuildStatusOptions() },
    cursorTab = { type = "group", name = "Cursor and crosshair", order = 5, args = BuildCursorOptions() },
    groupTab = { type = "group", name = "Group tools", order = 6, args = groupTools },
  }
  if ns.Client.IsForever then
    tabs.buffTab = { type = "group", name = "Buff reminders", order = 2, args = BuildBuffOptions(playerClass) }
  end
  for _, tab in pairs(tabs) do
    tab.arg = { puiExplicit = true }
    tab.args.addon = Addon:GetChildAddonControl("PleebUI_CombatTools")
  end
  return tabs
end



Addon:RegisterOptionsSection("CombatTools", function()
  return {
    GetOptions = function()
      return {
        type = "group",
        name = "Combat Tools",
        childGroups = "tab",
        args = BuildOptions(),
      }
    end,
  }
end, 80, "Combat Tools", nil, {
  allowPreview = true,
  page = {
    previewAlwaysShown = true,
    tabsBeforeHeader = true,
    previewWidth = 340,
    previewHeight = 190,
    previewPathMatches = function(path)
      return path[2] == "combatTab" or path[2] == "statusTab" or path[2] == "cursorTab" or path[2] == "groupTab"
        or path[2] == "buffTab"
    end,
    buildPreview = Quality_BuildPreview,
  },
})
