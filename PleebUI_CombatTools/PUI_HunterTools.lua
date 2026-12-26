local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local HunterTools = Addon:NewModule("HunterTools", "NumyAceEvent-3.0")
ns.Modules.HunterTools = HunterTools

local P = select(1, ns.Pleebug:DropIn(HunterTools, { name = "Modules.HunterTools" }))

local _G = _G
local C_Secrets = _G.C_Secrets
local C_Spell = _G.C_Spell
local C_SpellBook = _G.C_SpellBook
local CreateFrame = _G.CreateFrame
local Enum = _G.Enum
local InCombatLockdown = _G.InCombatLockdown
local STANDARD_TEXT_FONT = _G.STANDARD_TEXT_FONT
local UIParent = _G.UIParent
local UnitClass = _G.UnitClass
local math_floor = _G.math.floor
local tonumber = _G.tonumber
local type = _G.type

local FrameUtil = ns.FrameUtil
local GetPetHappiness = ns.Client.IsForever and _G.C_PetInfo and _G.C_PetInfo.GetPetHappiness

local EMERGENCY_SALVE_SPELL_ID = 459517
local FEIGN_DEATH_SPELL_ID = 5384

local SALVE_CANDIDATES = {
  includeDispelTypes = {
    Poison = true,
    Disease = true,
  },
}

local SALVE_TEMPLATE_NAMES = { "PUI_AuraApplicationDurationTemplate" }

local PET_HAPPINESS_MOVER = "hunter_pet_happiness"
local PET_HAPPINESS_DEFAULT_Y = -145
local PET_HAPPINESS_ATLASES = { "UI-PetMad", "UI-PetNeutral", "UI-PetHappiness" }
local PetHappinessFrame

local SalveAnchor
local SalveContainer
local SalveButton
local SalveCooldownGate
local SalvePreview
local SalveDirty = false
local EmergencySalveSpellDirty = true
local EmergencySalveKnown = false

local function Clamp(value, minimum, maximum)
  value = tonumber(value) or minimum
  if value < minimum then return minimum end
  if value > maximum then return maximum end
  return value
end

local function NormalizeColor(color, r, g, b, a)
  if type(color) ~= "table" then
    color = {}
  end

  color.r = tonumber(color.r) or r
  color.g = tonumber(color.g) or g
  color.b = tonumber(color.b) or b
  color.a = tonumber(color.a)
  if color.a == nil then color.a = a end

  return color
end

local function NormalizeDB()
  local profile = Addon.db.profile
  profile.hunterTools = profile.hunterTools or {}

  local db = profile.hunterTools
  if db.enabled == nil then db.enabled = true end
  if db.emergencySalveEnabled == nil then db.emergencySalveEnabled = true end
  db.emergencySalveFontSize = Clamp(db.emergencySalveFontSize or 42, 16, 80)
  db.emergencySalveColor = NormalizeColor(db.emergencySalveColor, 1, 0.35, 0.10, 1)
  db.emergencySalveAnchor = db.emergencySalveAnchor or {}
  db.emergencySalveAnchor.x = tonumber(db.emergencySalveAnchor.x) or 0
  db.emergencySalveAnchor.y = tonumber(db.emergencySalveAnchor.y) or 220

  if GetPetHappiness then
    if db.petHappinessEnabled == nil then db.petHappinessEnabled = true end
    if db.petHappinessWarningEnabled == nil then db.petHappinessWarningEnabled = false end
    if db.petHappinessWarningThreshold ~= 2 then db.petHappinessWarningThreshold = 1 end
    db.petHappinessSize = Clamp(db.petHappinessSize or 20, 12, 64)
    db.petHappinessAnchor = db.petHappinessAnchor or {}
    db.petHappinessAnchor.x = tonumber(db.petHappinessAnchor.x) or 0
    db.petHappinessAnchor.y = tonumber(db.petHappinessAnchor.y) or PET_HAPPINESS_DEFAULT_Y
  end

  return db
end

HunterTools.EnsureConfigDefaults = NormalizeDB

local function IsHunter()
  local _, class = UnitClass("player")
  return class == "HUNTER"
end

local function IsPetHappinessActive()
  local db = Addon.db.profile.hunterTools
  return HunterTools:IsEnabled() and db.enabled == true
    and (db.petHappinessEnabled == true or db.petHappinessWarningEnabled == true)
end

local function RefreshPetHappiness()
  if not PetHappinessFrame then return end

  local db = Addon.db.profile.hunterTools
  local happiness
  if IsPetHappinessActive() then
    if ns.Flags.IsEditing then
      if FrameUtil.IsMoverPreviewVisible(PET_HAPPINESS_MOVER) then
        happiness = db.petHappinessWarningEnabled == true and db.petHappinessWarningThreshold or 3
      end
    else
      local _, isHunterPet = _G.HasPetUI()
      if isHunterPet then
        happiness = GetPetHappiness()
      end
    end
  end

  local atlas = PET_HAPPINESS_ATLASES[happiness]
  local icon = PetHappinessFrame.icon
  if db.petHappinessEnabled == true and atlas then
    if icon.puiAtlas ~= atlas then
      icon:SetAtlas(atlas)
      icon.puiAtlas = atlas
    end
    icon:Show()
  else
    icon:Hide()
  end
  PetHappinessFrame.warning:SetShown(
    db.petHappinessWarningEnabled == true and atlas ~= nil and happiness <= db.petHappinessWarningThreshold
  )
end
RefreshPetHappiness = P:Def("RefreshPetHappiness", RefreshPetHappiness)

local function LayoutPetHappiness(frame)
  local db = Addon.db.profile.hunterTools
  local anchor = db.petHappinessAnchor
  frame:SetSize(db.petHappinessSize, db.petHappinessSize)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", anchor.x, anchor.y)

  local warning = frame.warning
  warning:ClearAllPoints()
  if db.petHappinessEnabled == true then
    warning:SetPoint("TOP", frame, "BOTTOM", 0, -4)
  else
    warning:SetPoint("CENTER", frame, "CENTER")
  end
end

local function ApplyPetHappinessWarningFont(warning)
  local path = _G.GameFontHighlightLarge:GetFont()
  ns.Theme.SetRuntimeFont(warning, path, ns.Theme.ResolveFontSize(20, "qualityOfLife"), "OUTLINE")
end

local function EnsurePetHappinessFrame()
  if PetHappinessFrame then return end

  local frame = CreateFrame("Frame", nil, UIParent)
  PetHappinessFrame = frame
  frame:SetScript("OnEvent", RefreshPetHappiness)
  local icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon = icon
  icon:SetAllPoints()
  icon:Hide()

  local warning = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  frame.warning = warning
  ApplyPetHappinessWarningFont(warning)
  warning:SetText("Feed Pet")
  warning:SetTextColor(1, 0.82, 0)
  warning:Hide()
  LayoutPetHappiness(frame)

  FrameUtil:RegisterMover(PET_HAPPINESS_MOVER, frame, {
    label = "Pet happiness",
    moduleKey = "hunterTools",
    moduleLabel = "Hunter Tools",
    isAvailable = IsPetHappinessActive,
    onPreviewVisibilityChanged = function()
      if ns.Flags.IsEditing then RefreshPetHappiness() end
    end,
    optionsString = "CombatTools,combatTab",
    smartSnap = {
      family = "positionOnly",
      isRuntimeActive = IsPetHappinessActive,
    },
    savePosition = function()
      local x, y = FrameUtil.GetMoverOffsets(frame)
      local anchor = Addon.db.profile.hunterTools.petHappinessAnchor
      anchor.x = math_floor((x or 0) + 0.5)
      anchor.y = math_floor((y or 0) + 0.5)
    end,
    resetPosition = function()
      local anchor = Addon.db.profile.hunterTools.petHappinessAnchor
      anchor.x, anchor.y = 0, PET_HAPPINESS_DEFAULT_Y
      LayoutPetHappiness(frame)
    end,
  })
end

local function RefreshEmergencySalveKnown()
  if not IsHunter() then
    EmergencySalveKnown = false
    EmergencySalveSpellDirty = false
    return
  end

  if InCombatLockdown() then
    EmergencySalveSpellDirty = true
    return
  end

  EmergencySalveKnown = C_SpellBook.IsSpellKnown(
    EMERGENCY_SALVE_SPELL_ID,
    Enum.SpellBookSpellBank.Player
  ) == true

  EmergencySalveSpellDirty = false
end

local function ApplySalveAnchor()
  if not SalveAnchor then
    return
  end

  local anchor = NormalizeDB().emergencySalveAnchor

  SalveAnchor:ClearAllPoints()
  SalveAnchor:SetPoint("CENTER", UIParent, "CENTER", anchor.x, anchor.y)
end

local function SaveSalvePosition(frame)
  local db = NormalizeDB()
  local x, y = FrameUtil.GetMoverOffsets(frame)

  db.emergencySalveAnchor.x = math_floor((x or 0) + 0.5)
  db.emergencySalveAnchor.y = math_floor((y or 0) + 0.5)
end

local function EnsureSalveAnchor()
  if SalveAnchor then
    return SalveAnchor
  end

  local frame = CreateFrame(
    "Frame",
    "PleebUI_EmergencySalveAnchor",
    UIParent
  )

  SalveAnchor = frame

  frame:SetSize(360, 72)
  frame:SetFrameStrata("LOW")
  frame:SetFrameLevel(1)
  frame:EnableMouse(false)

  ApplySalveAnchor()

  FrameUtil:RegisterMover("hunter_emergency_salve", frame, {
    label = "Emergency Salve",
    moduleKey = "hunterTools",
    moduleLabel = "Hunter Tools",
    isAvailable = IsHunter,
    onPreviewVisibilityChanged = function(visible)
      HunterTools:OnEditModeChanged(visible)
    end,
    optionsString = "CombatTools,combatTab",
    smartSnap = {
      family = "positionOnly",
      isRuntimeActive = function()
        local db = NormalizeDB()
        return db.enabled == true and db.emergencySalveEnabled == true
      end,
    },

    savePosition = function()
      SaveSalvePosition(frame)
    end,

    resetPosition = function()
      local db = NormalizeDB()

      db.emergencySalveAnchor.x = 0
      db.emergencySalveAnchor.y = 220

      ApplySalveAnchor()
    end,
  })

  return frame
end

local function RefreshSalveCooldown()
  if not SalveCooldownGate then
    return
  end

  local db = Addon.db.profile.hunterTools
  if not HunterTools:IsEnabled()
    or db.enabled ~= true
    or db.emergencySalveEnabled ~= true
    or EmergencySalveKnown ~= true
  then
    SalveCooldownGate:SetAlpha(0)
    return
  end

  local duration = C_Spell.GetSpellCooldownDuration(FEIGN_DEATH_SPELL_ID, true)
  if duration then
    SalveCooldownGate:SetAlphaFromBoolean(duration:IsZero(), 1, 0)
  else
    SalveCooldownGate:SetAlpha(0)
  end
end

local function ApplySalveVisual(frame, text, icon)
  local db = NormalizeDB()
  local size = db.emergencySalveFontSize
  local color = db.emergencySalveColor

  text:ClearAllPoints()
  text:SetPoint("CENTER", frame, "CENTER", 18, 0)
  ns.Theme.SetRuntimeFont(
    text,
    STANDARD_TEXT_FONT,
    ns.Theme.ResolveFontSize(size, "qualityOfLife"),
    "OUTLINE"
  )
  text:SetTextColor(color.r, color.g, color.b, color.a)

  icon:SetTexture(C_Spell.GetSpellTexture(FEIGN_DEATH_SPELL_ID))
  icon:ClearAllPoints()
  icon:SetPoint("RIGHT", text, "LEFT", -10, 0)
  icon:SetSize(size + 8, size + 8)
end

local function StyleEmergencySalveButton(initializing)
  if not SalveButton then
    return
  end

  if initializing ~= true
    and C_Secrets.ShouldAurasBeSecret() == true
  then
    SalveDirty = true
    return
  end

  if initializing == true then
    local anchor = EnsureSalveAnchor()

    SalveButton:ClearAllPoints()
    SalveButton:SetAllPoints(anchor)
    SalveButton:SetFrameStrata(anchor:GetFrameStrata())
    SalveButton:SetFrameLevel(anchor:GetFrameLevel() + 5)
    SalveButton:EnableMouse(false)

    SalveButton.PUIIcon:Hide()
    SalveButton.PUIApplicationBase:Hide()
    SalveButton.PUIApplicationBar:Hide()
    SalveButton.PUIApplicationHolder:Hide()
    SalveButton.PUIDurationBar:Hide()
    SalveButton.PUIDurationTextHolder:Hide()
    SalveButton.PUIDurationCooldown:Hide()
  end

  local text = SalveButton.__puiSalveText
  if not text then
    text = SalveButton:CreateFontString(
      nil,
      "OVERLAY",
      "GameFontHighlightLarge"
    )

    SalveButton.__puiSalveText = text
    text:SetJustifyH("CENTER")
    text:SetText("FEIGN")
  end

  local icon = SalveButton.__puiSalveIcon
  if not icon then
    icon = SalveButton:CreateTexture(nil, "ARTWORK")
    SalveButton.__puiSalveIcon = icon
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end

  ApplySalveVisual(SalveButton, text, icon)
end

local function EnsureSalvePreview()
  if SalvePreview then
    return SalvePreview
  end

  local anchor = EnsureSalveAnchor()
  local preview = CreateFrame("Frame", nil, anchor)
  SalvePreview = preview

  preview:SetAllPoints(anchor)
  preview:SetFrameStrata("HIGH")
  preview:SetFrameLevel(1005)
  preview:EnableMouse(false)

  local text = preview:CreateFontString(
    nil,
    "OVERLAY",
    "GameFontHighlightLarge"
  )
  preview.text = text
  text:SetJustifyH("CENTER")
  text:SetText("FEIGN")

  local icon = preview:CreateTexture(nil, "ARTWORK")
  preview.icon = icon
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  preview:Hide()
  return preview
end

local function RefreshSalvePreview(show)
  if show == true then
    local preview = EnsureSalvePreview()
    ApplySalveVisual(preview, preview.text, preview.icon)
    preview:Show()
    return
  end

  if SalvePreview then
    SalvePreview:Hide()
  end
end

local function EnsureSalveContainer()
  if SalveContainer then
    return SalveContainer
  end

  local anchor = EnsureSalveAnchor()
  SalveCooldownGate = CreateFrame("Frame", nil, UIParent)
  SalveCooldownGate:SetAllPoints(anchor)
  RefreshSalveCooldown()

  local container = CreateFrame("AuraContainer", nil, SalveCooldownGate, "CustomAuraContainerTemplate")
  SalveContainer = container
  container:SetSize(1, 1)
  container:SetUnit("player")
  container:SetEnabled(false)
  container:Hide()

  container:AddAuraSlot(
    "emergency_salve",
    "HARMFUL",
    {
      candidateFilters = SALVE_CANDIDATES,
      templateNames = SALVE_TEMPLATE_NAMES,

      initializeFrame = function(button)
        SalveButton = button
        StyleEmergencySalveButton(true)
      end,
    }
  )

  return container
end

local function RefreshEmergencySalve()
  RefreshSalveCooldown()
  local db = NormalizeDB()

  local active = db.enabled == true
    and db.emergencySalveEnabled == true
    and IsHunter()
    and EmergencySalveKnown == true

  if C_Secrets.ShouldAurasBeSecret() == true then
    SalveDirty = true
    return
  end

  if not active then
    SalveDirty = false

    if SalveContainer then
      SalveContainer:SetEnabled(false)
      SalveContainer:Hide()
    end

    return
  end

  if not SalveContainer and InCombatLockdown() then
    SalveDirty = true
    return
  end

  SalveDirty = false

  local container = EnsureSalveContainer()
  container:SetEnabled(true)
  container:Show()

  StyleEmergencySalveButton()
  container:UpdateAllAuras()
end

local function RefreshEventRegistration()
  HunterTools:UnregisterAllEvents()

  if not IsHunter() then
    return
  end

  local db = NormalizeDB()
  local salveActive = db.enabled == true
    and db.emergencySalveEnabled == true

  if salveActive then
    HunterTools:RegisterEvent("SPELL_UPDATE_COOLDOWN", "OnHunterEvent")
    HunterTools:RegisterEvent("PLAYER_ENTERING_WORLD", "OnHunterEvent")
    HunterTools:RegisterEvent("PLAYER_TALENT_UPDATE", "OnHunterEvent")
    HunterTools:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", "OnHunterEvent")
    HunterTools:RegisterEvent("SPELLS_CHANGED", "OnHunterEvent")
    HunterTools:RegisterEvent("TRAIT_CONFIG_UPDATED", "OnHunterEvent")
    HunterTools:RegisterEvent("TRAIT_CONFIG_LIST_UPDATED", "OnHunterEvent")
  end

  if SalveDirty then
    HunterTools:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", "OnHunterEvent")
  end

  if SalveDirty
    or (
      db.enabled == true
      and db.emergencySalveEnabled == true
      and EmergencySalveSpellDirty
    )
  then
    HunterTools:RegisterEvent("PLAYER_REGEN_ENABLED", "OnHunterEvent")
  end
end

function HunterTools:ApplyRuntimeSettings()
  if not IsHunter() then return end
  NormalizeDB()
  RefreshEmergencySalveKnown()
  RefreshEmergencySalve()
  if GetPetHappiness then
    local happinessActive = IsPetHappinessActive()
    if happinessActive then
      if PetHappinessFrame then
        LayoutPetHappiness(PetHappinessFrame)
      else
        EnsurePetHappinessFrame()
      end
      PetHappinessFrame:RegisterUnitEvent("UNIT_HAPPINESS", "pet")
      PetHappinessFrame:RegisterUnitEvent("UNIT_PET", "player")
      PetHappinessFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    elseif PetHappinessFrame then
      PetHappinessFrame:UnregisterAllEvents()
    end
    if PetHappinessFrame then
      FrameUtil.SetMoverSuppressed(PET_HAPPINESS_MOVER, not happinessActive)
      RefreshPetHappiness()
    end
  end
  RefreshEventRegistration()

  if ns.Flags.IsEditing then
    self:OnEditModeChanged(true)
  end
end

function HunterTools:RefreshFonts()
  StyleEmergencySalveButton()
  if PetHappinessFrame then
    ApplyPetHappinessWarningFont(PetHappinessFrame.warning)
  end

  if SalvePreview then
    ApplySalveVisual(SalvePreview, SalvePreview.text, SalvePreview.icon)
  end

  if SalveDirty then
    RefreshEventRegistration()
  end
end

function HunterTools:OnEditModeChanged(enable)
  if not IsHunter() then return end
  local db = NormalizeDB()
  local showSalvePreview = enable == true
    and self:IsEnabled()
    and db.enabled == true
    and db.emergencySalveEnabled == true
    and FrameUtil.IsMoverPreviewVisible("hunter_emergency_salve")

  if showSalvePreview then
    EnsureSalveAnchor()
    FrameUtil.SetMoverSuppressed("hunter_emergency_salve", false)
    RefreshSalvePreview(true)
  else
    RefreshSalvePreview(false)

    if SalveAnchor then
      FrameUtil.SetMoverSuppressed("hunter_emergency_salve", true)
    end
  end
end

function HunterTools:OnHunterEvent(event)
  if event == "SPELL_UPDATE_COOLDOWN" then
    RefreshSalveCooldown()
    return
  end

  if event == "ADDON_RESTRICTION_STATE_CHANGED" then
    if C_Secrets.ShouldAurasBeSecret() ~= true then
      RefreshEmergencySalve()
    end

    RefreshEventRegistration()
    return
  end

  if event == "PLAYER_REGEN_ENABLED" then
    if EmergencySalveSpellDirty then
      RefreshEmergencySalveKnown()
    end

    RefreshEmergencySalve()
    RefreshEventRegistration()
    return
  end

  if event == "PLAYER_ENTERING_WORLD" then
    RefreshEmergencySalveKnown()
    RefreshEmergencySalve()
    return
  end

  if event == "PLAYER_TALENT_UPDATE"
    or event == "PLAYER_SPECIALIZATION_CHANGED"
    or event == "TRAIT_CONFIG_UPDATED"
    or event == "TRAIT_CONFIG_LIST_UPDATED"
    or event == "SPELLS_CHANGED"
  then
    RefreshEmergencySalveKnown()
    RefreshEmergencySalve()
  end
end

function HunterTools:GetOptions()
  local function ToggleOption(name, key, order)
    return {
      type = "toggle",
      name = name,
      order = order,

      get = function()
        return NormalizeDB()[key] == true
      end,

      set = function(_, value)
        NormalizeDB()[key] = value == true
        HunterTools:ApplySettings()
      end,
    }
  end

  local function RangeOption(
    name,
    key,
    minimum,
    maximum,
    order
  )
    return {
      type = "range",
      name = name,
      order = order,
      min = minimum,
      max = maximum,
      step = 1,

      get = function()
        return NormalizeDB()[key]
      end,

      set = function(_, value)
        NormalizeDB()[key] = Clamp(
          value,
          minimum,
          maximum
        )

        HunterTools:ApplySettings()
      end,
    }
  end

  local function ColorOption(name, key, order)
    return {
      type = "color",
      name = name,
      order = order,
      hasAlpha = true,

      get = function()
        local color = NormalizeDB()[key]
        return color.r, color.g, color.b, color.a
      end,

      set = function(_, r, g, b, a)
        NormalizeDB()[key] = NormalizeColor(
          {
            r = r,
            g = g,
            b = b,
            a = a,
          },
          1,
          1,
          1,
          1
        )

        HunterTools:ApplySettings()
      end,
    }
  end

  local function MasterDisabled()
    return NormalizeDB().enabled ~= true
  end
  local showWarning = ToggleOption("Show Feign warning", "emergencySalveEnabled", 20)
  showWarning.disabled = MasterDisabled
  local warning = ns.OptionsSchema.BuildTextGroup("Warning", 20, {
    fontSize = RangeOption("Font size", "emergencySalveFontSize", 16, 80, 50),
    textColor = ColorOption("Text color", "emergencySalveColor", 70),
  })
  warning.disabled = MasterDisabled

  local options = {
    type = "group", name = GetPetHappiness and "Hunter Tools" or "Emergency Salve",
    inline = true, order = 40, arg = { puiExplicit = true },
    args = {
      feature = {
        type = "group", name = "Feature", inline = true, order = 10,
        args = {
          enabled = ToggleOption("Enable", "enabled", 10),
          showWarning = showWarning,
        },
      },
      warning = warning,
    },
  }
  if GetPetHappiness then
    options.args.warning.name = "Emergency Salve warning"
    local showHappiness = ToggleOption("Show pet happiness", "petHappinessEnabled", 10)
    local iconSize = RangeOption("Icon size", "petHappinessSize", 12, 64, 20)
    iconSize.disabled = function()
      local db = NormalizeDB()
      return db.enabled ~= true or db.petHappinessEnabled ~= true
    end
    options.args.petHappiness = {
      type = "group", name = "Pet happiness", inline = true, order = 30,
      disabled = MasterDisabled,
      args = {
        showHappiness = showHappiness,
        iconSize = iconSize,
        showWarning = ToggleOption("Show Feed Pet warning", "petHappinessWarningEnabled", 30),
        warningThreshold = {
          type = "select",
          name = "Warn when",
          order = 40,
          values = { [1] = "Unhappy only", [2] = "Content or unhappy" },
          disabled = function()
            local db = NormalizeDB()
            return db.enabled ~= true or db.petHappinessWarningEnabled ~= true
          end,
          get = function()
            return NormalizeDB().petHappinessWarningThreshold
          end,
          set = function(_, value)
            NormalizeDB().petHappinessWarningThreshold = value
            HunterTools:ApplySettings()
          end,
        },
      },
    }
  end
  return options
end

function HunterTools:OnInitialize()
  if not IsHunter() then
    self:SetEnabledState(false)
    return
  end
  NormalizeDB()
  _G.PleebUIAPI:RegisterPlugin("PleebUI_HunterTools", {
    name = "Hunter Tools",
  }):RegisterEditModeParticipant("runtime", {
    order = 30,
    onChanged = function(enable)
      self:OnEditModeChanged(enable)
      RefreshPetHappiness()
    end,
  })

end

function HunterTools:ApplySettings()
  ns.CombatToolsRuntime:Request(self, "ApplyRuntimeSettings")
end

function HunterTools:OnEnable()
  self:ApplySettings()
end

function HunterTools:OnDisable()
  ns.CombatToolsRuntime:Cancel(self)
  self:UnregisterAllEvents()
  RefreshSalvePreview(false)
  if PetHappinessFrame then
    PetHappinessFrame:UnregisterAllEvents()
    FrameUtil.SetMoverSuppressed(PET_HAPPINESS_MOVER, true)
    PetHappinessFrame.icon:Hide()
    PetHappinessFrame.warning:Hide()
  end

  if SalveCooldownGate then
    SalveCooldownGate:SetAlpha(0)
  end

  if SalveAnchor then
    FrameUtil.SetMoverSuppressed("hunter_emergency_salve", true)
  end

  if SalveContainer then
    SalveContainer:SetEnabled(false)
    SalveContainer:Hide()
  end
end

HunterTools.ApplySettings =
  P:Def("HunterTools:ApplySettings", HunterTools.ApplySettings)

HunterTools.RefreshFonts =
  P:Def("HunterTools:RefreshFonts", HunterTools.RefreshFonts)

HunterTools.OnEditModeChanged =
  P:Def("HunterTools:OnEditModeChanged", HunterTools.OnEditModeChanged)

HunterTools.OnHunterEvent =
  P:Def("HunterTools:OnHunterEvent", HunterTools.OnHunterEvent)

HunterTools.GetOptions =
  P:Def("HunterTools:GetOptions", HunterTools.GetOptions)

HunterTools.OnInitialize =
  P:Def("HunterTools:OnInitialize", HunterTools.OnInitialize)

HunterTools.OnEnable =
  P:Def("HunterTools:OnEnable", HunterTools.OnEnable)

HunterTools.OnDisable =
  P:Def("HunterTools:OnDisable", HunterTools.OnDisable)

HunterTools.ApplyRuntimeSettings = P:Def("HunterTools:ApplyRuntimeSettings", HunterTools.ApplyRuntimeSettings)
