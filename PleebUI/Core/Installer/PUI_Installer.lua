local _, ns = ...

local Addon = ns.Addon
local Theme = ns.Theme
local Content = ns.InstallerContent
local OptionsTooltip = LibStub("AceConfigDialog-3.0").tooltip
local LibKeyBound = LibStub("LibKeyBound-1.0")
local InCombatLockdown = _G.InCombatLockdown
local wizardFrame
local currentPage = 1
local accessibilityOpen = false
local pages = {}
local sections = {}
local RefreshPage
local ShowInstaller
local math_max = math.max
local DEFAULT_WIDTH, DEFAULT_HEIGHT = 1320, 940
local MIN_WIDTH, MIN_HEIGHT = 850, 560

local function GetWindowDB()
  local pui = Addon.db.global.pui
  pui.installerWindow = pui.installerWindow or {}
  return pui.installerWindow
end

local function SaveWindowGeometry(frame)
  frame:StopMovingOrSizing()
  local db = GetWindowDB()
  db.width, db.height = frame:GetWidth(), frame:GetHeight()
  local x, y = frame:GetCenter()
  db.offsetX = x - UIParent:GetWidth() / frame:GetScale() * 0.5
  db.offsetY = y - UIParent:GetHeight() / frame:GetScale() * 0.5
end

local function RestoreWindowGeometry(frame)
  local db = GetWindowDB()
  local screenWidth = UIParent:GetWidth() / frame:GetScale()
  local screenHeight = UIParent:GetHeight() / frame:GetScale()
  local maxWidth, maxHeight = screenWidth - 24, screenHeight - 24
  local width = math.min(maxWidth, math.max(MIN_WIDTH, db.width or DEFAULT_WIDTH))
  local height = math.min(maxHeight, math.max(MIN_HEIGHT, db.height or DEFAULT_HEIGHT))
  frame:SetResizeBounds(math.min(MIN_WIDTH, maxWidth), math.min(MIN_HEIGHT, maxHeight), maxWidth, maxHeight)
  frame:SetSize(width, height)
  local maxX, maxY = math.max(0, (screenWidth - width) * 0.5), math.max(0, (screenHeight - height) * 0.5)
  local x = math.max(-maxX, math.min(maxX, db.offsetX or 0))
  local y = math.max(-maxY, math.min(maxY, db.offsetY or 0))
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function SetStatus(message)
  if wizardFrame then wizardFrame.Status:SetText(message or "") end
end

local CombatReadabilityChanges

local function SetCombatReadabilityValue(target, key, value, owner)
  if target[key] == value then
    return
  end

  CombatReadabilityChanges[#CombatReadabilityChanges + 1] = {
    target = target,
    key = key,
    previous = rawget(target, key),
    applied = value,
    owner = owner,
  }

  target[key] = value
end

local function SetCombatReadabilityOutline(target, key, owner)
  SetCombatReadabilityValue(target, key .. "UseGlobal", nil, owner)
  SetCombatReadabilityValue(target, key, "THICKOUTLINE", owner)
end

local function ApplyCombatReadabilityTextConfig(text, nameSize, healthSize, powerSize, owner)
  if type(text) ~= "table" then
    return
  end

  if nameSize then
    SetCombatReadabilityValue(
      text, "sizeName", math_max(tonumber(text.sizeName) or 0, nameSize), owner
    )
  end

  if healthSize then
    SetCombatReadabilityValue(
      text, "sizeHealth", math_max(tonumber(text.sizeHealth) or 0, healthSize), owner
    )
  end

  if powerSize then
    SetCombatReadabilityValue(
      text, "sizePower", math_max(tonumber(text.sizePower) or 0, powerSize), owner
    )
  end

  SetCombatReadabilityOutline(text, "outline", owner)
  SetCombatReadabilityOutline(text, "nameOutline", owner)
  SetCombatReadabilityOutline(text, "healthOutline", owner)
  SetCombatReadabilityOutline(text, "powerOutline", owner)
end

local function ApplyCombatReadabilityPRDText(text, size)
  if type(text) ~= "table" then
    return
  end

  SetCombatReadabilityValue(
    text, "size", math_max(tonumber(text.size) or 0, size), "prd"
  )
  SetCombatReadabilityOutline(text, "flags", "prd")
end

local function ApplyCombatReadabilityPRDStyle(style)
  if type(style) ~= "table" then
    return
  end

  SetCombatReadabilityValue(
    style, "borderSize", math_max(tonumber(style.borderSize) or 0, 2), "prd"
  )

  if type(style.bgColor) == "table" then
    SetCombatReadabilityValue(
      style.bgColor,
      4,
      math_max(tonumber(style.bgColor[4]) or 0, 0.85),
      "prd"
    )
  end
end

local COMBAT_READABILITY_MODULES = { "UnitFrames", "PartyFrames", "RaidFrames", "PRD" }

local function GetCombatReadabilityProfile(moduleName)
  if not moduleName then return Addon.db.profile end
  local module = ns.Modules[moduleName]
  return module and module.db.profile
end

-- A saved undo cannot keep the changed tables themselves, only the way to them.
local function AddCombatReadabilityPaths(settings, moduleName, path, changesByTarget, saved)
  for _, change in ipairs(changesByTarget[settings] or {}) do
    saved[change] = {
      module = moduleName, path = { unpack(path) }, key = change.key,
      previous = change.previous, applied = change.applied, owner = change.owner,
    }
  end
  for key, value in pairs(settings) do
    if type(value) == "table" then
      path[#path + 1] = key
      AddCombatReadabilityPaths(value, moduleName, path, changesByTarget, saved)
      path[#path] = nil
    end
  end
end

local function SaveCombatReadabilityUndo(changes)
  local changesByTarget, saved = {}, {}
  for _, change in ipairs(changes) do
    local list = changesByTarget[change.target] or {}
    changesByTarget[change.target] = list
    list[#list + 1] = change
  end

  local pui = Addon.db.profile.pui
  -- Changes from an earlier run stay first, because undo works backward.
  local undo = pui.combatReadabilityUndo or {}
  pui.combatReadabilityUndo = nil
  AddCombatReadabilityPaths(Addon.db.profile, nil, {}, changesByTarget, saved)
  for _, moduleName in ipairs(COMBAT_READABILITY_MODULES) do
    local profile = GetCombatReadabilityProfile(moduleName)
    if profile then AddCombatReadabilityPaths(profile, moduleName, {}, changesByTarget, saved) end
  end
  for _, change in ipairs(changes) do
    undo[#undo + 1] = saved[change]
  end
  pui.combatReadabilityUndo = undo
end

-- Returns the settings table of a change that can still be undone.
local function GetCombatReadabilityTarget(change)
  local target = GetCombatReadabilityProfile(change.module)
  for _, key in ipairs(change.path) do
    if type(target) ~= "table" then return nil end
    target = rawget(target, key)
  end
  return type(target) == "table" and target[change.key] == change.applied and target or nil
end

function Addon:CanUndoCombatReadabilityPreset()
  for _, change in ipairs(self.db.profile.pui.combatReadabilityUndo or {}) do
    if GetCombatReadabilityTarget(change) then return true end
  end
  return false
end

function Addon:UndoCombatReadabilityPreset()
  if InCombatLockdown() or not self:CanUndoCombatReadabilityPreset() then
    return false
  end

  local pui = self.db.profile.pui
  local changes = pui.combatReadabilityUndo
  pui.combatReadabilityUndo = nil

  local affected = {}

  for i = #changes, 1, -1 do
    local change = changes[i]

    local target = GetCombatReadabilityTarget(change)
    if target then
      target[change.key] = change.previous
      affected[change.owner] = true
    end
  end

  if affected.unitFrames and ns.Modules.UnitFrames then
    ns.Modules.UnitFrames:SafeRefresh("text")
  end

  local groupedModules = {
    {
      module = ns.Modules.PartyFrames,
      textOwner = "partyText",
      auraOwner = "partyAuras",
    },
    {
      module = ns.Modules.RaidFrames,
      textOwner = "raidText",
      auraOwner = "raidAuras",
    },
  }

  for i = 1, #groupedModules do
    local group = groupedModules[i]

    if group.module and affected[group.textOwner] then
      group.module:SafeRefresh("text")
    end

    if group.module and affected[group.auraOwner] then
      group.module:RefreshAuraDisplay()
    end
  end

  if affected.prd and ns.Modules.PRD then
    local PRD = ns.Modules.PRD
    PRD:InvalidateRuntimeConfig()
    PRD:RequestRefresh({
      health = true,
      primary = true,
      secondaryAppearance = true,
      text = true,
      secondaryText = true,
      layout = true,
      outerBorder = true,
    })
  end

  local Cooldowns = ns.Modules.CooldownManager

  if affected.spellBars and Cooldowns then
    ns.PCMCustomBars.CooldownBars:Rebuild()
  end

  if affected.chargeBars and Cooldowns then
    ns.PCMCustomBars.ChargeBars:Rebuild()
  end

  if affected.buffBars and Cooldowns then
    ns.Modules.PCM_BB.RebuildCustomBars()
  end

  ns.OptionsLifecycle.RefreshModel()
  SetStatus("Combat readability settings restored.")
  return true
end

function Addon:ApplyCombatReadabilityPreset()
  if InCombatLockdown() then
    SetStatus("Combat readability cannot be applied during combat.")
    return false
  end

  CombatReadabilityChanges = {}

  local UF = ns.Modules.UnitFrames
  if UF then
    local ufDB = UF.db.profile

    SetCombatReadabilityValue(ufDB.text, "shortenValues", true, "unitFrames")
    ApplyCombatReadabilityTextConfig(ufDB.text, 16, 16, 14, "unitFrames")

    for _, cfg in pairs(ufDB.units) do
      if type(cfg) == "table" then
        ApplyCombatReadabilityTextConfig(cfg.text, 16, 16, 14, "unitFrames")
      end
    end

    UF:SafeRefresh("text")
  end
  local groupedModules = {
    {
      module = ns.Modules.PartyFrames,
      textOwner = "partyText",
      auraOwner = "partyAuras",
    },
    {
      module = ns.Modules.RaidFrames,
      textOwner = "raidText",
      auraOwner = "raidAuras",
    },
  }

  for i = 1, #groupedModules do
    local group = groupedModules[i]
    local module = group.module

    if module then
      local profile = module.db.profile

      ApplyCombatReadabilityTextConfig(
        profile.text, 14, 14, 12, group.textOwner
      )

      if type(profile.auras) == "table" then
        SetCombatReadabilityValue(
          profile.auras,
          "buffIconSize",
          math_max(tonumber(profile.auras.buffIconSize) or 0, 20),
          group.auraOwner
        )
        SetCombatReadabilityValue(
          profile.auras,
          "debuffIconSize",
          math_max(tonumber(profile.auras.debuffIconSize) or 0, 20),
          group.auraOwner
        )
      end

      module:SafeRefresh("text")
      module:RefreshAuraDisplay()
    end
  end

  local PRD = ns.Modules.PRD
  if PRD then
    local db = PRD.db.profile

    ApplyCombatReadabilityPRDText(db.health and db.health.text, 16)
    ApplyCombatReadabilityPRDStyle(db.health and db.health.style)
    ApplyCombatReadabilityPRDText(db.primary and db.primary.text, 16)
    ApplyCombatReadabilityPRDStyle(db.primary and db.primary.style)

    local _, classToken = UnitClass("player")
    local resources = ns.PRDSecondary:GetResourceOptionsForClass(classToken) or {}
    for i = 1, #resources do
      local settings = ns.PRDSecondary:GetResourceSettings(db, resources[i].key)
      if settings then
        ApplyCombatReadabilityPRDText(settings.text, 16)
        ApplyCombatReadabilityPRDStyle(settings.style)
      end
    end

    local text = db.text
    if type(text) == "table" then
      if type(text.health) == "table" then
        ApplyCombatReadabilityPRDText(text.health.left, 16)
        ApplyCombatReadabilityPRDText(text.health.right, 16)
      end
      if type(text.primary) == "table" then
        ApplyCombatReadabilityPRDText(text.primary.left, 16)
        ApplyCombatReadabilityPRDText(text.primary.right, 16)
      end
      ApplyCombatReadabilityPRDText(text.secondary, 16)
    end

    PRD:InvalidateRuntimeConfig()
    PRD:RequestRefresh({
      health = true,
      primary = true,
      secondaryAppearance = true,
      text = true,
      secondaryText = true,
      layout = true,
      outerBorder = true,
    })
  end

  local Cooldowns = ns.Modules.CooldownManager
  local BuffBars = ns.Modules.PCM_BB

  if Cooldowns then
    local spellBars = Cooldowns:GetSpellBarsDB()
    for _, cfg in pairs(spellBars) do
      if type(cfg) == "table" then
        SetCombatReadabilityValue(
          cfg, "fontSize", math_max(tonumber(cfg.fontSize) or 0, 16), "spellBars"
        )
        SetCombatReadabilityOutline(cfg, "fontOutline", "spellBars")

        Cooldowns.NormalizeCustomTrackerPresentation(cfg, "cooldown")

        if cfg.presentation == "BUTTON" then
          SetCombatReadabilityValue(
            cfg.icon, "fontSize",
            math_max(tonumber(cfg.icon.fontSize) or 0, 16),
            "spellBars"
          )
          SetCombatReadabilityValue(
            cfg.icon, "countFontSize",
            math_max(tonumber(cfg.icon.countFontSize) or 0, 16),
            "spellBars"
          )
          SetCombatReadabilityValue(
            cfg.icon, "outline", "THICKOUTLINE", "spellBars"
          )
        end
      end
    end
    ns.PCMCustomBars.CooldownBars:Rebuild()

    local chargeBars = Cooldowns:GetCooldownStackBarsDB() or {}
    for _, cfg in pairs(chargeBars) do
      if type(cfg) == "table" then
        SetCombatReadabilityValue(
          cfg, "fontSize", math_max(tonumber(cfg.fontSize) or 0, 16), "chargeBars"
        )
        SetCombatReadabilityOutline(cfg, "fontOutline", "chargeBars")

        Cooldowns.NormalizeCustomTrackerPresentation(cfg, "charge")

        if cfg.presentation == "BUTTON" then
          SetCombatReadabilityValue(
            cfg.icon, "fontSize",
            math_max(tonumber(cfg.icon.fontSize) or 0, 16),
            "chargeBars"
          )
          SetCombatReadabilityValue(
            cfg.icon, "countFontSize",
            math_max(tonumber(cfg.icon.countFontSize) or 0, 16),
            "chargeBars"
          )
          SetCombatReadabilityValue(
            cfg.icon, "outline", "THICKOUTLINE", "chargeBars"
          )
        end
      end
    end
    ns.PCMCustomBars.ChargeBars:Rebuild()

    local buffBars = BuffBars.GetStackBarsDB() or {}
    for _, cfg in pairs(buffBars) do
      if type(cfg) == "table" then
        SetCombatReadabilityValue(
          cfg, "fontSize", math_max(tonumber(cfg.fontSize) or 0, 16), "buffBars"
        )
        SetCombatReadabilityOutline(cfg, "outline", "buffBars")
        SetCombatReadabilityValue(
          cfg, "durationCountFontSize",
          math_max(tonumber(cfg.durationCountFontSize) or 0, 16),
          "buffBars"
        )
        SetCombatReadabilityOutline(cfg, "durationOutline", "buffBars")

        Cooldowns.NormalizeCustomTrackerPresentation(cfg, cfg.kind)

        if cfg.presentation == "BUTTON" then
          SetCombatReadabilityValue(
            cfg.icon, "fontSize",
            math_max(tonumber(cfg.icon.fontSize) or 0, 16),
            "buffBars"
          )
          SetCombatReadabilityValue(
            cfg.icon, "countFontSize",
            math_max(tonumber(cfg.icon.countFontSize) or 0, 16),
            "buffBars"
          )
          SetCombatReadabilityValue(
            cfg.icon, "outline", "THICKOUTLINE", "buffBars"
          )
        end
      end
    end
    BuffBars.RebuildCustomBars()
  end

  local changes = CombatReadabilityChanges
  CombatReadabilityChanges = nil

  if #changes > 0 then
    SaveCombatReadabilityUndo(changes)

    SetStatus("Combat readability applied. Undo is available in Accessibility.")
  else
    SetStatus("Combat readability settings are already applied.")
  end

  return true
end

local PAGE_DEFINITIONS = {
  { "welcome", "Welcome", nil, "Meet PleebUI and choose comfortable text, controls, and accessibility settings." },
  { "profiles", "Profiles", nil, "Choose where to save your settings and which setup chapters to include." },
  { "modules", "Choose modules", nil, "Choose which PleebUI addons load for this profile. Disabled modules keep their settings." },
  { "appearance", "Appearance", nil, "Adjust fonts, scale, colors, and combat readability." },
  { "navigation", "Find settings", nil, "Learn how to use setup, find full settings, and return to the same page." },
  { "unitframes", "Unit frames", "frames", "Configure player, target, focus, pet, and boss frames." },
  { "group", "Group frames", "frames", "Set up party and raid layouts and their indicators." },
  { "auras", "Auras", "frames", "Explore buffs, debuffs, tracked effects, and dispel indicators." },
  { "bars", "Action bars", "frames", "Choose button layouts, visibility, pet and stance bars, and keybinds." },
  { "prd", "Resource Display", "combat", "Set up the Resource Display: health, primary power, and the resource stack." },
  { "spec", "Specialization", "combat", "Explore resources and tracked effects for your current class and specialization." },
  { "cooldowns", "Cooldowns", "combat", "Configure Cooldown Manager icons, buff icons, and buff bars." },
  { "trackerCooldown", "Custom cooldowns", "combat", "Try independent cooldown buttons and bars, then optionally create a tracker." },
  { "trackerStacks", "Effect trackers", "combat", "Try custom aura-stack and effect-duration trackers." },
  { "trackerCharges", "Charge trackers", "combat", "Compare available charges and recharge progress in custom buttons and bars." },
  { "utility", "Items & utility", "combat", "Choose consumables, trinkets, racials, battle resurrection, and bloodlust displays." },
  { "meters", "Damage meters", "interface", "Explore meter windows, session choices, and basic sizing." },
  { "everyday", "Interface", "interface", "Discover chat, minimap, player buffs, bags, window skins, and skyriding settings." },
  { "convenience", "Convenience", "convenience", "Choose optional automation, cursor helpers, movement reminders, and combat warnings." },
  { "arrange", "Arrange UI", "arrange", "Practice moving frames and undoing changes before opening real Edit Mode." },
  { "review", "Review", nil, "Review saved features, custom trackers, and remaining setup actions." },
  { "ready", "Finish", nil, "Save your setup and keep useful shortcuts for future customization." },
}

local function Onboarding()
  return Addon.db.profile.pui.onboarding
end

local PAGE_MODULES = {
  unitframes = { "PleebUI_UnitFrames" },
  group = { "PleebUI_UnitFrames" },
  auras = { "PleebUI_UnitFrames" },
  bars = { "PleebUI_ActionBars" },
  prd = { "PleebUI_PRD" },
  spec = { "PleebUI_PRD" },
  cooldowns = { "PleebUI_CooldownManager" },
  trackerCooldown = { "PleebUI_CooldownManager" },
  trackerStacks = { "PleebUI_CooldownManager" },
  trackerCharges = { "PleebUI_CooldownManager" },
  utility = { "PleebUI_CooldownManager", "PleebUI_CombatTools" },
  meters = { "PleebUI_DamageMeters" },
}

local function UsesSelectedModule(pageKey)
  local modules = PAGE_MODULES[pageKey]
  if not modules then return true end
  local enabled = Addon.db.profile.childAddons
  for _, addonName in ipairs(modules) do
    if enabled[addonName] then return true end
  end
  return false
end

local function BuildRoute(target)
  wipe(pages)
  currentPage = 1
  for _, definition in ipairs(PAGE_DEFINITIONS) do
    if definition[1] == target
      or (not definition[3] or sections[definition[3]] ~= false) and UsesSelectedModule(definition[1])
    then
      pages[#pages + 1] = definition
      if definition[1] == target then currentPage = #pages end
    end
  end
end

local function SelectPage(index)
  accessibilityOpen = false
  currentPage = math.max(1, math.min(#pages, index))
  Onboarding().installerPage = pages[currentPage][1]
  RefreshPage()
  ns.KeyboardNavigation.FocusRegion(wizardFrame, 2)
end

local function Navigate(id)
  BuildRoute(id)
  SelectPage(currentPage)
end

local function RequireReload()
  Onboarding().installerReload = true
  Content.pendingReload = true
end

local returnFromOptions
local returnFromEditMode
local externalReturn
local externalCallbacks = {}

local function ClearExternalReturn()
  if not externalReturn then return end
  if externalReturn.kind == "keybinds" then
    LibKeyBound.UnregisterCallback(externalCallbacks, "LIBKEYBOUND_DISABLED")
  else
    EventRegistry:UnregisterCallback("CooldownViewerSettings.OnHide", externalCallbacks)
  end
  externalReturn = nil
end

local function ResumeExternalSetup()
  local request = externalReturn
  C_Timer.After(0, function()
    if not request or externalReturn ~= request then return end
    ClearExternalReturn()
    ShowInstaller()
  end)
end

local function OpenKeybinds()
  if InCombatLockdown() then SetStatus("Open keybind mode after combat ends.") return end
  ClearExternalReturn()
  wizardFrame:Hide()
  externalReturn = { kind = "keybinds" }
  LibKeyBound.RegisterCallback(externalCallbacks, "LIBKEYBOUND_DISABLED", ResumeExternalSetup)
  LibKeyBound:Activate()
end

local function OpenTrackedSpells()
  if InCombatLockdown() then SetStatus("Open tracked spell settings after combat ends.") return end
  ClearExternalReturn()
  wizardFrame:Hide()
  externalReturn = { kind = "trackedSpells" }
  EventRegistry:RegisterCallback("CooldownViewerSettings.OnHide", ResumeExternalSetup, externalCallbacks)
  if not CooldownViewerSettings:IsShown() then CooldownViewerSettings:TogglePanel() end
end
local function OpenEditMode()
  if InCombatLockdown() then SetStatus("Open Edit Mode after combat ends.") return end
  wizardFrame:Hide()
  returnFromEditMode = true
  Addon:SetEditMode(true)
end

ns.FrameUtil.RegisterEditModeParticipant("PleebUIInstallerReturn", {
  OnEditModeChanged = function(_, enabled)
    if not enabled and returnFromEditMode then
      returnFromEditMode = nil
      C_Timer.After(0, function() ShowInstaller() end)
    end
  end,
}, 100)

local function OpenOptions(path)
  if InCombatLockdown() then SetStatus("Open settings after combat ends.") return end
  wizardFrame:Hide()
  Addon:OpenOptions(path, false, true)
  local optionsFrame = Addon._OptionsWindow
  returnFromOptions = true
  if not optionsFrame.__puiInstallerReturnHook then
    optionsFrame.__puiInstallerReturnHook = true
    optionsFrame:HookScript("OnHide", function()
      if not returnFromOptions then return end
      returnFromOptions = nil
      C_Timer.After(0, function()
        if not optionsFrame:IsShown() then ShowInstaller() end
      end)
    end)
  end
end

local function OpenTracker(draft)
  if InCombatLockdown() then SetStatus("Create trackers after combat ends.") return end
  wizardFrame:Hide()
  ns.PCMCustomTrackerInstaller:Open(function()
    ShowInstaller()
  end, draft, true)
end

local function MarkSetupDone()
  local db = Onboarding()
  db.installComplete = true
  db.installVersion = ns.InstallFlowVersion
  Addon.db.global.installed = true
  ns.Flags.FirstRunPending = false
end

local function Finish(reload)
  if InCombatLockdown() then SetStatus("Finish setup after combat ends.") return end
  local db = Onboarding()
  MarkSetupDone()
  reload = reload or db.installerReload == true or Addon:ChildAddonProfileNeedsReload()
  db.installerReload = nil
  wizardFrame:Hide()
  if reload then Addon:ApplyChildAddonProfile() end
end

local function LayoutChrome(frame)
  if frame.__puiInstallerLayout then return end
  frame.__puiInstallerLayout = true
  local guideHeight = ns.KeyboardNavigation.GetGuideHeight(frame)
  local rowHeight = math.max(38, Theme.GetOptionsPointerTargetSize(34), Theme.GetOptionsFontHeight("button") * 2 + 12)
  local available = math.max(1, frame:GetWidth() - 44)
  local rows = { {} }
  local used = 0
  for _, button in ipairs(frame.FooterControls) do
    if button:IsShown() then
      local width = math.min(available, math.max(100, math.ceil(button:GetFontString():GetUnboundedStringWidth()) + 28))
      if used > 0 and used + width > available then rows[#rows + 1] = {}; used = 0 end
      rows[#rows][#rows[#rows] + 1] = { button = button, width = width, x = used }
      used = used + width + 12
    end
  end
  for index, row in ipairs(rows) do
    for _, entry in ipairs(row) do
      local button = entry.button
      button:ClearAllPoints()
      button:SetSize(entry.width, rowHeight)
      button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 22 + (button == frame.Next and available - entry.width or entry.x),
        22 + (#rows - index) * (rowHeight + 8))
    end
  end
  local footerHeight = 22 + #rows * (rowHeight + 8)
  frame.KeyboardGuideSettings.bottom = footerHeight + 8
  local statusHeight = Theme.GetOptionsFontHeight("body") * 2 + 12
  frame.Status:SetHeight(statusHeight)
  frame.Status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 265, footerHeight + guideHeight + 8)
  frame.Status:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, footerHeight + guideHeight + 8)
  frame.Progress:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 24, footerHeight + guideHeight + 8)
  local bottom = footerHeight + statusHeight + guideHeight + 20
  frame.Sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, bottom)
  frame.Scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -44, bottom)
  local titleHeight = math.max(60, Theme.GetOptionsFontHeight("title", 20) * 2 + 12)
  frame.Title:SetHeight(titleHeight)
  frame.Scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 265, -titleHeight - 32)
  frame.Accessibility:SetSize(math.max(155, math.ceil(frame.Accessibility:GetFontString():GetUnboundedStringWidth()) + 28), rowHeight)
  frame.Help:SetSize(math.max(80, math.ceil(frame.Help:GetFontString():GetUnboundedStringWidth()) + 28), rowHeight)
  frame.Title:SetPoint("TOPRIGHT", frame.Help, "TOPLEFT", -12, 0)
  frame.ResizeGrip:SetSize(Theme.GetOptionsPointerTargetSize(18), Theme.GetOptionsPointerTargetSize(18))
  frame.__puiInstallerLayout = nil
end

local function ApplyWindowTheme(frame)
  local colors = Theme.GetColors()
  local background = colors.background
  Theme.SetSquareBackdrop(frame, {
    bg = { background[1], background[2], background[3], 1 },
    border = colors.border,
  }, Theme.GetEdgeSize())
  Theme.SetSquareBackdrop(frame.Sidebar, { bg = colors.control, border = colors.border }, Theme.GetEdgeSize())
  Theme.ApplyFont(frame.Title, "title", 20)
  Theme.ApplyFont(frame.Status, "body", 12)
  Theme.ApplyFont(frame.Progress, "body", 12)
  for _, button in ipairs(frame.Buttons) do
    Theme.WidgetSkins.UIButton(button)
    button:SetHeight(Theme.GetOptionsPointerTargetSize(34))
  end
end

local function RefreshChrome(frame)
  Content.pendingReload = Onboarding().installerReload == true or Addon:ChildAddonProfileNeedsReload()
  ApplyWindowTheme(frame)
  frame:SetScale(math.min(Theme.GetOptionsUIScale(), UIParent:GetWidth() / (MIN_WIDTH + 24), UIParent:GetHeight() / (MIN_HEIGHT + 24)))
  RestoreWindowGeometry(frame)
  Content.Relayout()
  frame.Next:SetText(accessibilityOpen and "Return to setup" or pages[currentPage][1] == "welcome" and "Start setup" or currentPage == #pages and (Content.pendingReload and "Finish and reload" or "Finish setup") or "Continue")
  LayoutChrome(frame)
  ns.KeyboardNavigation.RefreshWindows()
end

local profileCallbacks = {}
function profileCallbacks:Changed()
  if not wizardFrame or not wizardFrame:IsShown() then return end
  Content.Suspend(wizardFrame.Content)
  C_Timer.After(0, function()
    if wizardFrame:IsShown() then Content.Invalidate(); ShowInstaller() end
  end)
end

RefreshPage = function()
  local frame = wizardFrame
  local definition = pages[currentPage]
  Content.pendingReload = Onboarding().installerReload == true or Addon:ChildAddonProfileNeedsReload()
  frame.Title:SetText(definition[2])
  frame.Progress:SetText(string.format("%d / %d", currentPage, #pages))
  frame.Status:SetText("")
  frame.Previous:SetEnabled(currentPage > 1)
  frame.Next:SetText(definition[1] == "welcome" and "Start setup" or currentPage == #pages and (Content.pendingReload and "Finish and reload" or "Finish setup") or "Continue")
  frame.Skip:SetShown(currentPage < #pages and definition[3] ~= nil)
  for index, button in ipairs(frame.PageButtons) do
    local page = pages[index]
    button:SetShown(page ~= nil)
    if page then
      button:SetText(string.format("%02d. %s", index, page[2]))
      button.selected = index == currentPage
      button:SetEnabled(index ~= currentPage)
    end
  end
  local rowHeight = math.max(Theme.GetOptionsPointerTargetSize(38), Theme.GetOptionsFontHeight("button") * 2 + 12)
  for index, button in ipairs(frame.PageButtons) do
    button:GetFontString():SetWidth(math.max(1, frame.SidebarCanvas:GetWidth() - 16))
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", frame.SidebarCanvas, "TOPLEFT", 0, -(index - 1) * (rowHeight + 4))
    button:SetPoint("TOPRIGHT", frame.SidebarCanvas, "TOPRIGHT", 0, -(index - 1) * (rowHeight + 4))
    button:SetHeight(rowHeight)
  end
  frame.SidebarCanvas:SetHeight(#pages * (rowHeight + 4))
  if accessibilityOpen then
    frame.Title:SetText("Accessibility")
    frame.Progress:SetText("Help and readability")
    frame.Previous:SetEnabled(true)
    frame.Next:SetText("Return to setup")
    frame.Skip:Hide()
  end
  Content.Show(frame.Content, accessibilityOpen and "accessibility" or definition[1])
  frame.Scroll:SetVerticalScroll(0)
  LayoutChrome(frame)
  ns.KeyboardNavigation.RefreshWindows()
end

local function BuildFrame()
  local frame = CreateFrame("Frame", "PleebUIOnboardingFrame", UIParent, "BackdropTemplate")
  frame:Hide()
  frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
  frame:SetPoint("CENTER")
  frame:SetClampedToScreen(true)
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetToplevel(true)
  frame.__puiOwnedApp = "PleebUI"
  frame.__puiOptionsTooltipOwner = true
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:SetResizable(true)
  frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", SaveWindowGeometry)
  frame.Buttons, frame.PageButtons = {}, {}
  local function Text(parent)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text.__puiOptionsFontOwned = true
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    return text
  end
  local function Button(parent, title, width, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 34)
    button:SetText(title)
    button:SetScript("OnClick", callback)
    ns.KeyboardNavigation.RegisterFrame(button, "button", "installer" .. title)
    frame.Buttons[#frame.Buttons + 1] = button
    return button
  end
  frame.Title = Text(frame)
  frame.Title:SetPoint("TOPLEFT", frame, "TOPLEFT", 265, -22)
  frame.Title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -240, -22)
  frame.Title:SetHeight(60)
  frame.Sidebar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  frame.Sidebar:SetPoint("TOPLEFT", 12, -18)
  frame.Sidebar:SetPoint("BOTTOMLEFT", 12, 116)
  frame.Sidebar:SetWidth(235)
  local function Scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    Theme.WidgetSkins.Scrollbar(scroll.ScrollBar)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 48)))
    end)
    return scroll
  end
  frame.SidebarScroll = Scroll(frame.Sidebar)
  frame.SidebarScroll.__puiKeyboardAutoScroll = false
  frame.SidebarScroll:SetPoint("TOPLEFT", 6, -6)
  frame.SidebarScroll:SetPoint("BOTTOMRIGHT", -28, 6)
  frame.SidebarCanvas = CreateFrame("Frame", nil, frame.SidebarScroll)
  frame.SidebarCanvas:SetSize(195, 1000)
  frame.SidebarScroll:SetScrollChild(frame.SidebarCanvas)
  for index = 1, #PAGE_DEFINITIONS do
    local button = Button(frame.SidebarCanvas, PAGE_DEFINITIONS[index][2], 195, function() SelectPage(index) end)
    button:GetFontString():SetWordWrap(true)
    button:GetFontString():SetJustifyH("LEFT")
    button:SetScript("OnEnter", function(self)
      local page = pages[index]
      if not page then return end
      OptionsTooltip:SetOwner(self, "ANCHOR_RIGHT")
      OptionsTooltip:SetText(string.format("%02d. %s", index, page[2]))
      OptionsTooltip:AddLine(page[4], 1, 1, 1, true)
      OptionsTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
      if OptionsTooltip:GetOwner() == button then OptionsTooltip:Hide() end
    end)
    button:HookScript("OnHide", function(self)
      if OptionsTooltip:GetOwner() == self then OptionsTooltip:Hide() end
    end)
    ns.KeyboardNavigation.RegisterFrame(button, "list", "installerPage" .. PAGE_DEFINITIONS[index][1], frame.SidebarCanvas)
    frame.PageButtons[index] = button
  end
  frame.Scroll = Scroll(frame)
  frame.Scroll:SetPoint("TOPLEFT", 265, -92)
  frame.Scroll:SetPoint("BOTTOMRIGHT", -44, 116)
  local canvas = CreateFrame("Frame", nil, frame.Scroll)
  canvas:SetSize(830, 1000)
  frame.Scroll:SetScrollChild(canvas)
  frame.Canvas = canvas
  ns.InstallerSettings.SetCallbacks({
    requireReload = RequireReload,
    changed = function() RefreshChrome(frame) end,
  })
  frame.Content = Content.Create(canvas, {
    status = SetStatus, navigate = Navigate, requireReload = RequireReload,
    openHelp = function() ns.KeyboardNavigation.ToggleHelp(frame) end,
    openOptions = OpenOptions, openTracker = OpenTracker, openEditMode = OpenEditMode,
    openKeybinds = OpenKeybinds, openTrackedSpells = OpenTrackedSpells,
    resize = function(height) canvas:SetHeight(height + 24) end,
    refreshTheme = function() RefreshChrome(frame) end,
    changedRoute = function()
      local target = pages[currentPage][1]
      Onboarding().installerMode = "custom"
      Onboarding().installerSections = sections
      BuildRoute(target)
      RefreshPage()
    end,
    changedModules = function()
      local scroll = frame.Scroll:GetVerticalScroll()
      BuildRoute(pages[currentPage][1])
      RefreshPage()
      frame.Scroll:SetVerticalScroll(scroll)
    end,
  })
  frame.Content:SetPoint("TOPLEFT", canvas, "TOPLEFT")
  frame.Content:SetPoint("TOPRIGHT", canvas, "TOPRIGHT")
  frame.Scroll:SetScript("OnSizeChanged", function(_, width)
    canvas:SetWidth(math.max(480, width - 4))
    Content.Relayout(frame.Content)
  end)
  frame.Status = Text(frame)
  frame.Status:SetPoint("BOTTOMLEFT", 265, 82)
  frame.Status:SetPoint("BOTTOMRIGHT", -30, 82)
  frame.Status:SetHeight(30)
  frame.Progress = Text(frame)
  frame.Progress:SetPoint("BOTTOMLEFT", 24, 84)
  frame.Progress:SetWidth(200)
  frame.Previous = Button(frame, "Back", 110, function()
    if accessibilityOpen then accessibilityOpen = false; RefreshPage() else SelectPage(currentPage - 1) end
  end)
  frame.Previous:SetPoint("BOTTOMLEFT", 18, 22)
  frame.Save = Button(frame, "Save and exit", 145, function()
    MarkSetupDone()
    frame:Hide()
    Addon:QueueChildAddonProfileCheck()
  end)
  frame.Save:SetPoint("LEFT", frame.Previous, "RIGHT", 12, 0)
  frame.Skip = Button(frame, "Skip section", 140, function()
    local chapter = pages[currentPage][3]
    local target = currentPage + 1
    if chapter then
      while target < #pages and pages[target][3] == chapter do target = target + 1 end
    end
    SelectPage(target)
  end)
  frame.Skip:SetPoint("LEFT", frame.Save, "RIGHT", 12, 0)
  frame.Next = Button(frame, "Continue", 180, function()
    if accessibilityOpen then accessibilityOpen = false; RefreshPage()
    elseif currentPage == #pages then Finish(false) else SelectPage(currentPage + 1) end
  end)
  frame.Next:SetPoint("BOTTOMRIGHT", -22, 22)
  frame.Accessibility = Button(frame, "Accessibility", 155, function()
    accessibilityOpen = not accessibilityOpen
    RefreshPage()
    ns.KeyboardNavigation.FocusRegion(frame, 2)
  end)
  frame.Accessibility:SetPoint("TOPRIGHT", -60, -23)
  frame.Help = Button(frame, "Help", 80, function() ns.KeyboardNavigation.ToggleHelp(frame) end)
  frame.Help:SetPoint("RIGHT", frame.Accessibility, "LEFT", -8, 0)
  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function()
    frame:Hide()
    Addon:QueueChildAddonProfileCheck()
  end)
  Theme.WidgetSkins.CloseButton(close)
  ns.KeyboardNavigation.RegisterFrame(close, "button", "installerClose")
  local grip = CreateFrame("Button", nil, frame)
  frame.ResizeGrip = grip
  grip:SetSize(18, 18)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  local texture = grip:CreateTexture(nil, "OVERLAY")
  texture:SetAllPoints(grip)
  texture:SetAtlas("damagemeters-scalehandle")
  grip:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then frame:StartSizing("BOTTOMRIGHT") end end)
  grip:SetScript("OnMouseUp", function() SaveWindowGeometry(frame) end)
  frame:SetScript("OnHide", function()
    SaveWindowGeometry(frame)
    frame:UnregisterAllEvents()
    for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do Addon.db.UnregisterCallback(profileCallbacks, event) end
    ns.InstallerPreview.Deactivate()
    Content.Hide(frame.Content)
  end)
  frame:SetScript("OnShow", function()
    Addon:QueueChildAddonProfileCheck()
    for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do Addon.db.RegisterCallback(profileCallbacks, event, "Changed") end
    frame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    frame:RegisterEvent("PLAYER_TALENT_UPDATE")
    frame:RegisterEvent("SPELLS_CHANGED")
    frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("PLAYER_LOGOUT")
    ns.InstallerPreview.Activate()
  end)
  frame:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGOUT" then SaveWindowGeometry(frame); return end
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then return end
    if event == "PLAYER_REGEN_DISABLED" then
      Content.Suspend(frame.Content)
      SetStatus("Setup is paused during combat. Your place and choices are kept.")
    elseif not InCombatLockdown() then
      Content.Invalidate(frame.Content)
      RefreshPage()
    end
  end)
  frame.FooterControls = { frame.Previous, frame.Save, frame.Skip, frame.Next }
  frame.KeyboardGuideSettings = { bottom = 62,
    text = "Ctrl+Tab Areas · Tab Next control · Enter Select · F1 Help",
    layout = function() LayoutChrome(frame) end,
  }
  frame:HookScript("OnSizeChanged", function() LayoutChrome(frame); ns.KeyboardNavigation.RefreshWindows() end)
  ns.KeyboardNavigation.BindWindow(frame, false, function()
    frame:Hide()
    Addon:QueueChildAddonProfileCheck()
  end, nil, function(key, keyboardInput)
    if key == "TAB" and IsControlKeyDown() then
      Content.HandleKey(frame.Content, "GLOBAL_MOUSE_DOWN", false)
      return false
    end
    return Content.HandleKey(frame.Content, key, keyboardInput)
  end)
  ns.KeyboardNavigation.SetRegions(frame, { frame.Sidebar, frame.Content, frame.Content.Settings, frame })
  ns.KeyboardNavigation.AttachGuide(frame, frame.KeyboardGuideSettings)
  table.insert(UISpecialFrames, frame:GetName())
  return frame
end

ShowInstaller = function()
  ClearExternalReturn()
  local db = Onboarding()
  sections = db.installerSections or {}
  Content.sections = sections
  BuildRoute(db.installerPage)
  returnFromOptions = nil
  returnFromEditMode = nil
  if Addon._OptionsWindow then Addon._OptionsWindow:Hide() end
  wizardFrame = wizardFrame or BuildFrame()
  RefreshChrome(wizardFrame)
  wizardFrame:Show()
  wizardFrame:Raise()
  wizardFrame.Canvas:SetWidth(math.max(480, wizardFrame.Scroll:GetWidth() - 4))
  RefreshPage()
  if InCombatLockdown() then Content.Suspend(wizardFrame.Content) end
end

SLASH_PUI_INSTALL1 = "/install"
SLASH_PUI_INSTALL2 = "/instal"
SlashCmdList.PUI_INSTALL = ShowInstaller

function Addon:IsInstallWizardPending()
  local db = Onboarding()
  return db.installComplete ~= true or (tonumber(db.installVersion) or 0) < ns.InstallFlowVersion
end

function Addon:ShowInstallWizard(force)
  if force or self:IsInstallWizardPending() then ShowInstaller() end
end

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
loginFrame:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  if InCombatLockdown() then self:RegisterEvent("PLAYER_REGEN_ENABLED") return end
  if Addon.db.global.onboarding.movementReminderPromptPending and ns.Modules.MovementWarning then
    ns.Modules.MovementWarning:ShowEnablePrompt(function()
      if Addon:IsInstallWizardPending() then ShowInstaller() end
    end)
  elseif Addon:IsInstallWizardPending() then
    ShowInstaller()
  end
end)
