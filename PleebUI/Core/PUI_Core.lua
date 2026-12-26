local ADDON_NAME, ns = ...

_G.C_AddOns.LoadAddOn("Blizzard_AuraContainer")

ns.Name = ADDON_NAME
ns.LSM = LibStub("LibSharedMedia-3.0")
ns.Modules = {}

ns.Registry = {
  Modules = {},
  Options = {},
  Movers = {},
  Plugins = {},
  Widgets = {},
  EditModeParticipants = {},
  TestModeParticipants = {},
  TestModeControls = {},
}

ns.Flags = {
  IsEditing = false,
  FirstRunPending = true,
  OptionsReady = false,
}

ns.InstallFlowVersion = 2

local AceAddon = LibStub("AceAddon-3.0")
local AceDB = LibStub("AceDB-3.0")
local AceSerializer = LibStub("AceSerializer-3.0")
local LibDeflate = LibStub("LibDeflate")
local LibDualSpec = LibStub("LibDualSpec-1.0")
ns.Pleebug = LibStub("LibPleebug-1")

ns.Pixel = {}

local Addon = AceAddon:NewAddon(ADDON_NAME, "NumyAceEvent-3.0")
ns.Addon = Addon
Addon.ModuleNamespace = ns

function Addon:Print()
  -- Temporarily suppress addon messages while isolating incoming-whisper taint.
end

function Addon:PUI_ResetAndReload(resetFn)
  if InCombatLockdown() then
    self:Print("Cannot reset while in combat.")
    return false
  end

  self:PUI_ConfirmResetAndReload({
    title = "Reset Profile",
    text = "Reset the current profile to defaults?\n\nThis will reload the UI.",
    yesText = "Reset + Reload",
    resetFn = resetFn,
  })

  return true
end

function Addon:Slash_PUI(input)
  local command = (input:match("^%s*(%S+)") or ""):lower()

  if command == "" then
    self:OpenOptions()
    return
  end

  if command == "test" then
    if InCombatLockdown() then
      self:Print("Cannot toggle test mode while in combat.")
      return
    end

    self:SetEditMode(not self:IsEditMode())
    return
  end

  if command == "install" or command == "instal" or command == "setup" then
    self:ShowInstallWizard(true)
    return
  end

  self:OpenOptions()
end

SLASH_PCM1 = "/cd"
SLASH_PCM2 = "/cdm"
function SlashCmdList.PCM()
  if not InCombatLockdown() then
    CooldownViewerSettings:TogglePanel()
  end
end

SLASH_PUI1 = "/pui"
function SlashCmdList.PUI(message)
  Addon:Slash_PUI(message)
end

SLASH_PUI_TEST1 = "/test"
SLASH_PUI_TEST2 = "/puitest"
function SlashCmdList.PUI_TEST()
  Addon:Slash_PUI("test")
end

SLASH_PLEEBUI_EDIT1 = "/pe"
function SlashCmdList.PLEEBUI_EDIT()
  Addon:SetEditMode(not Addon:IsEditMode())
end

SLASH_PLEEBUI_DEBUG1 = "/puidbg"
function SlashCmdList.PLEEBUI_DEBUG()
  Addon:Slash_PUIDBG()
end

SLASH_PUI_KEYBIND1 = "/kb"
function SlashCmdList.PUI_KEYBIND()
  LibStub("LibKeyBound-1.0"):Toggle()
end

local DB_DEFAULTS = {
  profile = {
    debug          = false,
    childAddons = { ["*"] = true },

    blizzardFonts = {
      chatBubbles = {
        skinEnabled = false,
        background = true,
        backgroundColor = { 0.08, 0.06, 0.12 },
        backgroundOpacity = 0.8,
        paddingX = 12,
        paddingY = 7,
        border = true,
        borderColor = { 0.75, 0.71, 0.83 },
        borderSize = 1,
      },
    },
    movementWarning = {
      enabled = false,
      x = 0,
      y = 50,
      spells = {},
      reminders = {},
    },
    pui = {
      schemaVersion = 6,

      onboarding = {
        schemaVersion = 0,
        installComplete = false,
        installVersion = 0,
      },

      media = {
        iconTextGlobalFont  = "FiraSans Heavy",
        iconTextGlobalFlags = "OUTLINE",
        runtimeFontSlug     = true,
        runtimeFontSlugNoticePending = false,
        fontSizeOffset      = 0,
        fontSizeScopes = {
          general         = true,
          options         = true,
          unitFrames      = true,
          actionBars      = true,
          cooldownManager = true,
          resourceDisplay = true,
          playerBuffs     = true,
          minimap         = true,
          qualityOfLife   = true,
        },
      },

      options = {
        puiOptionsFontSize = 14,
        optionsScale       = 1.0,
        optionsFontSlug    = false,
        largerPointerTargets = false,

        skin = {
          widgetRowBackgrounds = true,
        },
      },


      -- Blizzard status tracking bars (XP / Rep / etc) mover anchor
      trackingBars = {
        point    = "BOTTOM",
        relPoint = "BOTTOM",
        x        = 0,
        y        = 160,
        scale    = 1.0,
      },
    },
  },


  char = {
    onboarding = {
      schemaVersion = 0,
      installComplete = false,
      installVersion = 0,
    },
  },

  global = {
    reloadCount = 0,
    installed   = false,
    blizzardEditModeNoticeDismissed = false,
    runtimeFontSlugMigrationVersion = 0,
    schemaVersion = 6,
    whatsNew = {
      disabled = false,
      lastSeenRelease = "1.0",
    },
    onboarding = {
      schemaVersion = 0,
      installComplete = false,
      installVersion = 0,
      movementReminderPromptPending = false,
    },
    pui = {
      options = {
        useCustomUIScale = true,
        UIScale = 0.533333333333333,
      },
    },
  },
}




-- Character profile helpers

local function PUI_GetCharKey()
  local name = UnitName("player") or "Unknown"
  local realm = GetNormalizedRealmName() or GetRealmName() or "Unknown"
  return name .. "-" .. realm
end

local function PUI_EnsureProfileExists(db, profileName)
  if type(db.profiles[profileName]) ~= "table" then
    db.profiles[profileName] = {}
  end
end

function Addon:EnsureAndApplyCharacterProfile()
  local db = self.db
  local profileName = db.char.characterProfileName
  local dualSpecDB = db:GetNamespace("LibDualSpec-1.0")
  local dualSpecConfigured = dualSpecDB.char.enabled == true

  if type(profileName) ~= "string" or profileName == "" or profileName == "Default" then
    profileName = PUI_GetCharKey()
    db.char.useCharacterProfiles = true
    db.char.characterProfileName = profileName
    self.__puiCreatedCharacterProfile = true
  end

  PUI_EnsureProfileExists(db, profileName)

  if not dualSpecConfigured and db:GetCurrentProfile() ~= profileName then
    db:SetProfile(profileName)
  end
end

function Addon:GetInstallerExistingProfiles()
  local db = self.db
  local values = {}
  local order = {}
  local currentProfile = db:GetCurrentProfile()
  local profiles = db:GetProfiles({})
  table.sort(profiles)

  for i = 1, #profiles do
    local profileName = profiles[i]
    if profileName ~= "Default" and profileName ~= currentProfile then
      values[profileName] = profileName
      order[#order + 1] = profileName
    end
  end

  return values, order
end

function Addon:ActivateExistingProfile(profileName)
  local db = self.db

  if InCombatLockdown() then
    return false, "Profiles cannot be changed during combat."
  end

  if type(profileName) ~= "string" or profileName == "" then
    return false, "Select an existing profile."
  end

  if profileName == "Default" then
    return false, "The Default profile cannot be selected from the installer."
  end

  if profileName == db:GetCurrentProfile() then
    return false, "That profile is already active."
  end

  local profiles = db:GetProfiles({})
  local exists = false

  for i = 1, #profiles do
    if profiles[i] == profileName then
      exists = true
      break
    end
  end

  if not exists then
    return false, "The selected profile no longer exists."
  end

  db.char.useCharacterProfiles = true
  db.char.characterProfileName = profileName
  db:SetProfile(profileName)

  return true
end

function Addon:OnProfileChanged(event, db, newProfile)
  self.__puiCombatReadabilityUndo = nil
  local root = db or self.db

  if newProfile == "Default" and not root:IsDualSpecEnabled() and not root.__puiRedirectingDefaultProfile then
    local profileName = PUI_GetCharKey()

    root.__puiRedirectingDefaultProfile = true
    root.char = root.char or {}
    root.char.useCharacterProfiles = true
    root.char.characterProfileName = profileName
    PUI_EnsureProfileExists(root, profileName)
    root:SetProfile(profileName)
    root.__puiRedirectingDefaultProfile = nil
    return
  end

  if not root:IsDualSpecEnabled() then
    root.char = root.char or {}
    root.char.useCharacterProfiles = true

    if type(newProfile) == "string" and newProfile ~= "" then
      root.char.characterProfileName = newProfile
    else
      root.char.characterProfileName = root:GetCurrentProfile()
    end
  end

  ns.FrameUtil.BeginProfileTransition()
  self:EnsureSchema()
  local onboarding = self.db.profile.pui.onboarding
  ns.Flags.FirstRunPending = onboarding.installComplete ~= true
    or (tonumber(onboarding.installVersion) or 0) < ns.InstallFlowVersion
  self:StaggeredUpdateAll({ profile = true, profileChanged = true, movers = true, layout = true, options = true, theme = true, fonts = true })
end

function Addon:OnProfileCopied(event, db, sourceProfile)
  self.__puiCombatReadabilityUndo = nil
  ns.FrameUtil.BeginProfileTransition()
  self:EnsureSchema()
  self:StaggeredUpdateAll({ profile = true, profileCopied = true, movers = true, layout = true, options = true, theme = true, fonts = true })
end

function Addon:OnProfileReset(event, db)
  self.__puiCombatReadabilityUndo = nil
  ns.FrameUtil.BeginProfileTransition()
  self:EnsureSchema()
  self:StaggeredUpdateAll({ profile = true, profileReset = true, movers = true, layout = true, options = true, theme = true, fonts = true })
end

function Addon:OnNewProfile(event, db)
  self.__puiCombatReadabilityUndo = nil
  ns.FrameUtil.BeginProfileTransition()
  self:EnsureSchema()

  local onboarding = self.db.profile.pui.onboarding
  onboarding.installComplete = false
  onboarding.installVersion = 0
  ns.Flags.FirstRunPending = true

  self:StaggeredUpdateAll({ profile = true, profileNew = true, movers = true, layout = true, options = true, theme = true, fonts = true })

  C_Timer.After(0, function()
    if Addon:IsInstallWizardPending() then
      Addon:ShowInstallWizard(false)
    end
  end)
end

local function _PUI_InstallCopyProfileConfirm(db)
  if db.__puiCopyProfileConfirmInstalled then
    return
  end

  db.__puiCopyProfileConfirmInstalled = true
  db.__puiOriginalCopyProfile = db.__puiOriginalCopyProfile or db.CopyProfile

  db.CopyProfile = function(dbObj, profileName, skipConfirm, ...)
    if skipConfirm then
      return dbObj.__puiOriginalCopyProfile(dbObj, profileName, ...)
    end

    if type(profileName) ~= "string" or profileName == "" then
      return dbObj.__puiOriginalCopyProfile(dbObj, profileName, ...)
    end

    if dbObj:GetCurrentProfile() == profileName then
      return
    end

    Addon:PUI_ConfirmAction({
      title = "Copy Profile",
      text = "This will overwrite the settings",
      yesText = ACCEPT,
      noText = CANCEL,
      onYes = function()
        dbObj:CopyProfile(profileName, true)
      end,
    })
  end
end


local PUI_SCHEMA_VERSION = 6

local function _PUI_EnsureTable(parent, key)
  if not parent then return nil end
  local v = parent[key]
  if type(v) ~= "table" then
    v = {}
    parent[key] = v
  end
  return v
end

function Addon:EnsureSchema()
  local g = self.db.global or {}
  self.db.global = g

  local p = self.db.profile

  self:ApplyImportedProfileSettings()

  _PUI_EnsureTable(p, "blizzardFonts")

  local pui = _PUI_EnsureTable(p, "pui")
  local profileOnboarding = _PUI_EnsureTable(pui, "onboarding")
  local puiMedia = _PUI_EnsureTable(pui, "media")
  local puiOptions = _PUI_EnsureTable(pui, "options")
  _PUI_EnsureTable(puiOptions, "skin")
  local globalPUI = _PUI_EnsureTable(g, "pui")
  local globalOptions = _PUI_EnsureTable(globalPUI, "options")

  if (tonumber(profileOnboarding.schemaVersion) or 0) < 1 then
    local legacyOnboarding = self.db.char and self.db.char.onboarding
    local legacyComplete = self.__puiCreatedCharacterProfile ~= true
      and (type(legacyOnboarding) == "table"
        and legacyOnboarding.installComplete == true
        or self.db.global.installed == true)

    profileOnboarding.installComplete = legacyComplete
    profileOnboarding.installVersion = legacyComplete and ns.InstallFlowVersion or 0
    profileOnboarding.schemaVersion = 1
  end

  if puiMedia.iconTextGlobalFont == nil or puiMedia.iconTextGlobalFont == "" then
    puiMedia.iconTextGlobalFont = "FiraSans Heavy"
  end
  if puiMedia.iconTextGlobalFlags == nil or puiMedia.iconTextGlobalFlags == "" then
    puiMedia.iconTextGlobalFlags = "OUTLINE"
  end

  puiMedia.fontSizeOffset = tonumber(puiMedia.fontSizeOffset) or 0
  if puiMedia.fontSizeOffset < -5 then puiMedia.fontSizeOffset = -5 end
  if puiMedia.fontSizeOffset > 10 then puiMedia.fontSizeOffset = 10 end

  local fontSizeScopes = _PUI_EnsureTable(puiMedia, "fontSizeScopes")
  if fontSizeScopes.general == nil then fontSizeScopes.general = true end
  if fontSizeScopes.options == nil then fontSizeScopes.options = true end
  if fontSizeScopes.unitFrames == nil then fontSizeScopes.unitFrames = true end
  if fontSizeScopes.actionBars == nil then fontSizeScopes.actionBars = true end
  if fontSizeScopes.cooldownManager == nil then fontSizeScopes.cooldownManager = true end
  if fontSizeScopes.resourceDisplay == nil then fontSizeScopes.resourceDisplay = true end
  if fontSizeScopes.playerBuffs == nil then fontSizeScopes.playerBuffs = true end
  if fontSizeScopes.minimap == nil then fontSizeScopes.minimap = true end
  if fontSizeScopes.qualityOfLife == nil then fontSizeScopes.qualityOfLife = true end

  puiOptions.uiTheme = "modern"

  if puiOptions.puiOptionsFontSize == nil then
    puiOptions.puiOptionsFontSize = 14
  end
  if puiOptions.optionsScale == nil or tonumber(puiOptions.optionsScale) == nil or tonumber(puiOptions.optionsScale) <= 0 then
    puiOptions.optionsScale = 1.0
  end
  local storedGlobalUseCustomUIScale = rawget(globalOptions, "useCustomUIScale")
  local storedGlobalUIScale = rawget(globalOptions, "UIScale")

  if type(storedGlobalUseCustomUIScale) ~= "boolean" then
    globalOptions.useCustomUIScale = true
  end
  if type(storedGlobalUIScale) ~= "number" or storedGlobalUIScale <= 0 then
    globalOptions.UIScale = 0.533333333333333
  end

  -- PCM roots (Core owns schema + defaults)
  local cm = _PUI_EnsureTable(p, "cooldownManager")
  if cm.enabled == nil then cm.enabled = true end

  -- Required subtables used by runtime + options
  local cmStyle = _PUI_EnsureTable(cm, "style")
  _PUI_EnsureTable(cmStyle, "buffBar")
  local cmBorders = _PUI_EnsureTable(cm, "borders")
  local cmEffects = _PUI_EnsureTable(cm, "effects")
  _PUI_EnsureTable(cm, "flags")
  _PUI_EnsureTable(cm, "viewerSwipes")
  _PUI_EnsureTable(cm, "iconSettings")
  _PUI_EnsureTable(cm, "count")
  cm.editModeSettings = nil

  -- Borders structure + defaults
  local bModule  = _PUI_EnsureTable(cmBorders, "module")
  local bViewer  = _PUI_EnsureTable(cmBorders, "viewer")
  local bBuffBar = _PUI_EnsureTable(cmBorders, "buffBar")

  if cmBorders.enabled == nil then cmBorders.enabled = true end
  if bModule.enabled == nil then bModule.enabled = true end
  if bViewer.enabled == nil then bViewer.enabled = true end
  if bBuffBar.enabled == nil then bBuffBar.enabled = true end

  -- Style defaults (so Options never has to seed)
  if cmStyle.bgColor == nil then cmStyle.bgColor = { 0, 0, 0, 0.65 } end
  if cmStyle.headerTextColor == nil then cmStyle.headerTextColor = { 1, 1, 1, 1 } end
  if cmStyle.moduleTitleColor == nil then cmStyle.moduleTitleColor = { 1, 1, 1, 1 } end
  if cmStyle.viewerTitleColor == nil then cmStyle.viewerTitleColor = { 1, 1, 1, 1 } end
  if cmStyle.iconBgColor == nil then cmStyle.iconBgColor = { 0, 0, 0, 0.35 } end
  if cmStyle.buffBarBgColor == nil then cmStyle.buffBarBgColor = { 0, 0, 0, 0.5 } end
  if cmStyle.buffBarUseClassColor == nil then cmStyle.buffBarUseClassColor = true end
  if cmStyle.buffBarTextColor == nil then cmStyle.buffBarTextColor = { 1, 1, 1, 1 } end

  -- Effects defaults
  if cmEffects.hideEssential == nil then cmEffects.hideEssential = false end
  if cmEffects.hideUtility == nil then cmEffects.hideUtility = false end

  -- PCM Buffs root + minimal structure used by Options/runtimes
  local pb = _PUI_EnsureTable(p, "pcmBuffs")
  local pbStyle = _PUI_EnsureTable(pb, "style")

  _PUI_EnsureTable(pbStyle, "viewerSizes")
  _PUI_EnsureTable(pbStyle, "viewerSpacing")
  _PUI_EnsureTable(pbStyle, "viewerColumns")
  local pbViewerGrowth = _PUI_EnsureTable(pbStyle, "viewerGrowth")

  if pbStyle.iconSize == nil then pbStyle.iconSize = 36 end
  if pbStyle.iconSpacing == nil then pbStyle.iconSpacing = 1 end
  if pbViewerGrowth.BuffIconCooldownViewer == nil then pbViewerGrowth.BuffIconCooldownViewer = "CENTER" end

  pui.schemaVersion = PUI_SCHEMA_VERSION

  -- PCM Toggles (Core owns defaults)
  local t = _PUI_EnsureTable(p, "pcmToggles")
  if t.essentials == nil then t.essentials = true end
  if t.utility     == nil then t.utility     = true end
  if t.buffIcons   == nil then t.buffIcons   = true end
  if t.buffBars    == nil then t.buffBars    = true end
  if t.customProcs == nil then t.customProcs = true end

  -- Custom Cooldowns: preserve data, never delete; ensure containers exist
  local cc = _PUI_EnsureTable(p, "customCooldowns")
  _PUI_EnsureTable(cc, "trackers")


  g.schemaVersion = PUI_SCHEMA_VERSION
end

function Addon:GetMediaDB()
  return self.db.profile.pui.media
end

function Addon:GetOptionsDB()
  return self.db.profile.pui.options
end

function Addon:GetGlobalOptionsDB()
  return self.db.global.pui.options
end

local PUI_PROFILE_EXPORT_PREFIX = "PUI-PROFILE:"
local PUI_PROFILE_FORMAT = "PleebUIProfile"
local PUI_PROFILE_FORMAT_VERSION = 2

local function _PUI_CloneProfileData(value, seen)
  local valueType = type(value)
  if valueType == "nil" then
    return nil
  end
  if valueType ~= "table" then
    if valueType == "string" or valueType == "number" or valueType == "boolean" then
      return value
    end
    return nil
  end

  seen = seen or {}
  if seen[value] then
    return seen[value]
  end

  local out = {}
  seen[value] = out

  for key, child in pairs(value) do
    local clonedKey = _PUI_CloneProfileData(key, seen)
    local clonedValue = _PUI_CloneProfileData(child, seen)
    if clonedKey ~= nil and clonedValue ~= nil then
      out[clonedKey] = clonedValue
    end
  end

  return out
end

ns.CloneProfileData = _PUI_CloneProfileData

local PUI_PROFILE_SHARED_FIELDS = {
  char = {
    pcmRendererMigrationVersion = "number",
    pcmViewerTooltips = {
      EssentialCooldownViewer = "boolean",
      UtilityCooldownViewer = "boolean",
      BuffIconCooldownViewer = "boolean",
      BuffBarCooldownViewer = "boolean",
    },
    pcmViewerHideWhenInactive = {
      BuffIconCooldownViewer = "boolean",
      BuffBarCooldownViewer = "boolean",
    },
  },
  global = {
    pui = {
      options = {
        useCustomUIScale = "boolean",
        UIScale = "number",
        colorPalette = "table",
      },
      optionsWindow = {
        optionsWindowWidth = "number",
        optionsWindowHeight = "number",
        offsetX = "number",
        offsetY = "number",
      },
    },
    whatsNew = {
      disabled = "boolean",
    },
  },
}

local function _PUI_CopySharedProfileSettings(source, target, fields)
  for key, expected in pairs(fields) do
    local value = source[key]
    if type(expected) == "table" then
      if type(value) == "table" then
        if type(target[key]) ~= "table" then
          target[key] = {}
        end
        _PUI_CopySharedProfileSettings(value, target[key], expected)
      end
    elseif type(value) == expected then
      target[key] = _PUI_CloneProfileData(value)
    end
  end
end

function Addon:ApplyImportedProfileSettings()
  local profile = self.db.profile
  local settings = profile.__puiPendingImportSettings
  if type(settings) ~= "table" then
    return
  end

  _PUI_CopySharedProfileSettings(settings, self.db, PUI_PROFILE_SHARED_FIELDS)
  profile.__puiPendingImportSettings = nil

  local globalPUI = settings.global and settings.global.pui
  if globalPUI and globalPUI.optionsWindow then
    self._puiImportedOptionsWindow = _PUI_CloneProfileData(globalPUI.optionsWindow)
  end
end

local function _PUI_TrimProfileName(value)
  value = type(value) == "string" and value or ""
  return strtrim(value)
end

local function _PUI_GetSafeProfileName(db, requestedName, fallbackName)
  local profiles = db.profiles
  local baseName = _PUI_TrimProfileName(requestedName)

  if baseName == "" then
    baseName = _PUI_TrimProfileName(fallbackName)
  end
  if baseName == "" then
    baseName = "Imported Profile"
  end

  if type(profiles[baseName]) ~= "table" then
    return baseName
  end

  local index = 2
  local candidate = baseName .. " " .. tostring(index)
  while type(profiles[candidate]) == "table" do
    index = index + 1
    candidate = baseName .. " " .. tostring(index)
  end

  return candidate
end

local function _PUI_GetCurrentProfileName(db)
  local name = db:GetCurrentProfile()
  if type(name) == "string" and name ~= "" then
    return name
  end

  return "Profile"
end

local function _PUI_GetRootProfileExportData(db)
  local data = _PUI_CloneProfileData(db.profile)
  if type(data) ~= "table" then
    data = {}
  end

  return data
end

local function _PUI_GetNamespaceProfileExportData(db, profileName)
  local out = {}

  local rawNamespaces = db.sv.namespaces
  if type(rawNamespaces) == "table" then
    for namespaceName, namespaceStore in pairs(rawNamespaces) do
      local namespaceProfiles = type(namespaceStore) == "table" and namespaceStore.profiles or nil
      local namespaceProfile = type(namespaceProfiles) == "table" and namespaceProfiles[profileName] or nil
      if type(namespaceProfile) == "table" then
        out[namespaceName] = _PUI_CloneProfileData(namespaceProfile)
      end
    end
  end

  local liveNamespaces = db.children
  if type(liveNamespaces) == "table" then
    for namespaceName, namespaceDB in pairs(liveNamespaces) do
      if out[namespaceName] == nil and type(namespaceDB) == "table" and type(namespaceDB.profile) == "table" then
        out[namespaceName] = _PUI_CloneProfileData(namespaceDB.profile)
      end
    end
  end

  return out
end

local function _PUI_SetNamespaceProfileImportData(db, profileName, namespaceData)
  if type(namespaceData) ~= "table" then
    return
  end

  db.sv = db.sv or {}
  db.sv.namespaces = db.sv.namespaces or {}

  for namespaceName, data in pairs(namespaceData) do
    if type(namespaceName) == "string" and type(data) == "table" then
      db.sv.namespaces[namespaceName] = db.sv.namespaces[namespaceName] or {}
      db.sv.namespaces[namespaceName].profiles = db.sv.namespaces[namespaceName].profiles or {}
      db.sv.namespaces[namespaceName].profiles[profileName] = _PUI_CloneProfileData(data)
    end
  end
end

function Addon:ExportCurrentProfile()
  local db = self.db

  local profileName = _PUI_GetCurrentProfileName(db)
  local sharedSettings = {}
  _PUI_CopySharedProfileSettings(db, sharedSettings, PUI_PROFILE_SHARED_FIELDS)
  local options = sharedSettings.global.pui.options
  options.colorPalette = options.colorPalette or { recent = {}, favorites = {} }
  local width, height, x, y = self:GetOptionsWindowGeometry()
  sharedSettings.global.pui.optionsWindow = {
    optionsWindowWidth = width,
    optionsWindowHeight = height,
    offsetX = x,
    offsetY = y,
  }

  local payload = {
    format = PUI_PROFILE_FORMAT,
    formatVersion = PUI_PROFILE_FORMAT_VERSION,
    addon = ADDON_NAME,
    profileName = profileName,
    exportedAt = date("!%Y-%m-%dT%H:%M:%SZ"),
    data = {
      profile = _PUI_GetRootProfileExportData(db),
      namespaces = _PUI_GetNamespaceProfileExportData(db, profileName),
      sharedSettings = sharedSettings,
    },
  }

  local serialized = AceSerializer:Serialize(payload)
  local compressed = LibDeflate:CompressDeflate(serialized, { level = 9 })
  local encoded = compressed and LibDeflate:EncodeForPrint(compressed) or nil
  if not encoded or encoded == "" then
    return nil, "Failed to encode profile."
  end

  return PUI_PROFILE_EXPORT_PREFIX .. encoded
end

function Addon:ImportProfileString(text, targetProfileName, applyNow)
  if applyNow and InCombatLockdown() then
    return false, "Profiles cannot be imported and activated during combat."
  end

  text = type(text) == "string" and text or ""
  text = text:gsub("%s+", "")
  if text == "" then
    return false, "Import string is empty."
  end
  if text:sub(1, #PUI_PROFILE_EXPORT_PREFIX) == PUI_PROFILE_EXPORT_PREFIX then
    text = text:sub(#PUI_PROFILE_EXPORT_PREFIX + 1)
  end

  local decoded = LibDeflate:DecodeForPrint(text)
  if not decoded then
    return false, "Failed to decode profile string."
  end

  local decompressed = LibDeflate:DecompressDeflate(decoded)
  if not decompressed then
    return false, "Failed to decompress profile string."
  end

  local ok, payload = AceSerializer:Deserialize(decompressed)
  if not ok or type(payload) ~= "table" then
    return false, "Failed to deserialize profile."
  end
  if payload.format ~= PUI_PROFILE_FORMAT
    or (payload.formatVersion ~= 1 and payload.formatVersion ~= PUI_PROFILE_FORMAT_VERSION)
    or type(payload.data) ~= "table"
  then
    return false, "Imported profile is not supported."
  end

  local db = self.db
  local profiles = db.profiles

  local importedRoot = payload.data.profile
  if type(importedRoot) ~= "table" then
    return false, "Imported profile data is invalid."
  end

  if payload.formatVersion == PUI_PROFILE_FORMAT_VERSION and type(payload.data.sharedSettings) ~= "table" then
    return false, "Imported shared settings are invalid."
  end

  local profileName = _PUI_GetSafeProfileName(db, targetProfileName, payload.profileName)
  local importedProfile = _PUI_CloneProfileData(importedRoot)
  importedProfile.__puiPendingImportSettings = nil
  if payload.formatVersion == PUI_PROFILE_FORMAT_VERSION then
    local settings = {}
    _PUI_CopySharedProfileSettings(payload.data.sharedSettings, settings, PUI_PROFILE_SHARED_FIELDS)
    importedProfile.__puiPendingImportSettings = settings
  end

  profiles[profileName] = importedProfile
  _PUI_SetNamespaceProfileImportData(db, profileName, payload.data.namespaces)

  if applyNow then
    db:SetProfile(profileName)
  else
    self:EnsureSchema()
    self:RequestUpdate("Options", { options = true })
  end

  return true, profileName
end



function Addon:OnInitialize()
  local saved = _G.PleebUIDB
  if saved and (not saved.global or (saved.global.runtimeFontSlugMigrationVersion or 0) < 1) then
    for _, profile in pairs(saved.profiles or {}) do
      local pui = _PUI_EnsureTable(profile, "pui")
      local media = _PUI_EnsureTable(pui, "media")
      -- Preserve the previous default before AceDB applies the new one.
      if media.runtimeFontSlug == nil then
        media.runtimeFontSlug = false
      end
      media.runtimeFontSlugNoticePending = true
    end
  end

  self:MigrateChildAddonProfiles(saved)
  self.db = AceDB:New("PleebUIDB", DB_DEFAULTS, "Default")
  self.db.global.childAddonProfileMigrationVersion = 1
  self.db.global.runtimeFontSlugMigrationVersion = 1
  ns.DB = self.db
  self.ActionBarsDB = self.db:RegisterNamespace("ActionBars", ns.ActionBarsDefaults)
  self.DamageMetersDB = self.db:RegisterNamespace("DamageMeters", ns.DamageMetersDefaults)
  self.PRDDB = self.db:RegisterNamespace("PRD", ns.PRDDefaults)
  self.UnitFramesDB = self.db:RegisterNamespace("UnitFrames", { profile = CopyTable(ns.UFDefaults.Profile) })
  self.PartyFramesDB = self.db:RegisterNamespace("PartyFrames", ns.UFDefaults.GetPartyDefaults())
  self.RaidFramesDB = self.db:RegisterNamespace("RaidFrames", ns.UFDefaults.GetRaidDefaults())
  self.CastBarDB = self.db:RegisterNamespace("CastBar", ns.CastBarDefaults)
  self.ChatLinksDB = self.db:RegisterNamespace("ChatLinks", ns.ChatDefaults)

  ns.Flags.OptionsDebug = self.db.profile.debug == true
  ns.Flags.__puiBlizzardEditModeActive = ns.Flags.__puiBlizzardEditModeActive or false

  function Addon:IsBlizzardEditModeActive()
    if ns.Flags.__puiBlizzardEditModeActive then
      return true
    end

    local em = _G.EditModeManagerFrame
    if em then
      return em:IsEditModeActive() and true or false
    end

    return false
  end

  if not ns.Flags.__puiBlizzardEditModeCallbacksInstalled then
    ns.Flags.__puiBlizzardEditModeCallbacksInstalled = true

    local blizzardEditModeNoticeScale

    StaticPopupDialogs["PUI_BLIZZARD_EDIT_MODE_NOTICE"] = {
      text = "|cffffd200Moving PleebUI elements|r\n\nTo move and arrange PleebUI frames, open PleebUI Edit Mode by typing /pe.",
      button1 = OKAY,
      button2 = "Don't show again",
      AnchorDialogFrame = function(popup)
        popup:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
      end,
      OnShow = function(popup)
        blizzardEditModeNoticeScale = popup:GetScale()
        popup:SetScale(blizzardEditModeNoticeScale * 2.5)
      end,
      OnHide = function(popup)
        popup:SetScale(blizzardEditModeNoticeScale)
      end,
      OnButton1 = function()
        return false
      end,
      OnButton2 = function()
        Addon.db.global.blizzardEditModeNoticeDismissed = true
      end,
      selectCallbackByIndex = true,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
    }

    local function _PUI_OnBlizzardEditModeEnter()
      ns.Flags.__puiBlizzardEditModeActive = true
      if Addon:IsEditMode() then
        Addon:SetEditMode(false)
      end
      if not Addon.db.global.blizzardEditModeNoticeDismissed then
        StaticPopup_Show("PUI_BLIZZARD_EDIT_MODE_NOTICE")
      end
    end

    local function _PUI_OnBlizzardEditModeExit()
      ns.Flags.__puiBlizzardEditModeActive = false
      StaticPopup_Hide("PUI_BLIZZARD_EDIT_MODE_NOTICE")
    end

    EventRegistry:RegisterCallback("EditMode.Enter", _PUI_OnBlizzardEditModeEnter)
    EventRegistry:RegisterCallback("EditMode.Exit", _PUI_OnBlizzardEditModeExit)
  end

  self:EnsureSchema()
  ns.Theme.SeedBlizzardFontsDB(self.db.profile)

  LibDualSpec:EnhanceDatabase(self.db, ADDON_NAME)
  _PUI_InstallCopyProfileConfirm(self.db)

  self:EnsureAndApplyCharacterProfile()
  self:EnsureSchema()

  self.db.RegisterCallback(self, "OnProfileChanged", "OnProfileChanged")
  self.db.RegisterCallback(self, "OnProfileCopied",  "OnProfileCopied")
  self.db.RegisterCallback(self, "OnProfileReset",   "OnProfileReset")
  self.db.RegisterCallback(self, "OnNewProfile",     "OnNewProfile")

  ns.AceHooks.Install()
  ns.BlizzardSkins.InstallStaticPopupHook()

  local odb = self.db.profile.pui.options
  local os = tonumber(odb.optionsScale)
  if not os or os <= 0 then
    odb.optionsScale = 1.0
  end

  local previousReloadCount = tonumber(self.db.global.reloadCount) or 0
  local onboarding = self.db.global.onboarding

  if previousReloadCount == 0 and self.db.global.installed ~= true then
    onboarding.movementReminderPromptPending = true
  end

  if (tonumber(onboarding.schemaVersion) or 0) < 1 then
    onboarding.installComplete = self.db.global.installed == true or previousReloadCount > 0
    onboarding.installVersion = onboarding.installComplete and 1 or 0
    onboarding.schemaVersion = 1
    self.db.global.installed = onboarding.installComplete
  end

  local characterOnboarding = self.db.char.onboarding
  if (tonumber(characterOnboarding.schemaVersion) or 0) < 1 then
    if self.__puiCreatedCharacterProfile then
      characterOnboarding.installComplete = false
      characterOnboarding.installVersion = 0
    else
      characterOnboarding.installComplete = onboarding.installComplete == true
      characterOnboarding.installVersion = characterOnboarding.installComplete and 1 or 0
    end

    characterOnboarding.schemaVersion = 1
  end

  local profileOnboarding = self.db.profile.pui.onboarding
  ns.Flags.FirstRunPending = profileOnboarding.installComplete ~= true
    or (tonumber(profileOnboarding.installVersion) or 0) < ns.InstallFlowVersion

  self.db.global.reloadCount = previousReloadCount + 1
  self:Print("PleebUI loaded. Reload count: " .. self.db.global.reloadCount)
  self:Print("Settings: /pui")
  self:Print("Edit Mode: /pe")
  self._db_ref      = self.db
  self._profile_ref = self.db.profile

  ns.Modules.Quality:ApplyAll()

  ns.MinimapData.Initialize()
end

local runtimeFontSlugNotice
local runtimeFontSlugNoticeSeen = setmetatable({}, { __mode = "k" })
local runtimeFontSlugWorldEntered = false

local function RefreshRuntimeFontSlugNotice()
  local frame = runtimeFontSlugNotice
  if not frame or not frame:IsShown() then return end

  local enabled = Addon:GetMediaDB().runtimeFontSlug == true
  frame.toggle:SetText(enabled and "Disable SLUG" or "Enable SLUG")
  frame.toggle:SetEnabled(not InCombatLockdown())
  frame.status:SetText("Runtime text: " .. (enabled and "SLUG enabled" or "SLUG disabled")
    .. (InCombatLockdown() and "\nYou can compare rendering again after combat." or ""))
  local font = ns.LSM:Fetch("font", ns.Theme.GetFont())
  local size = ns.Theme.ResolveFontSize(16, "general")
  frame.demoOn:SetFont(font, size, "OUTLINE, SLUG")
  frame.demoOff:SetFont(font, size, "OUTLINE")
  frame:Layout()
end

local function CreateRuntimeFontSlugNotice()
  local Theme = ns.Theme
  local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  frame:Hide()
  frame:SetSize(620, 420)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:SetResizable(true)
  frame:SetResizeBounds(460, 300)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  Theme.WidgetSkins.Frame(frame)

  local function CreateText(parent, role, text)
    local label = parent:CreateFontString(nil, "OVERLAY")
    if role then
      label.__puiOptionsFontOwned = true
      Theme.ApplyFont(label, role)
    else
      label:SetFont(ns.LSM:Fetch("font", Theme.GetFont()), Theme.ResolveFontSize(16, "general"), "OUTLINE")
    end
    local color = Theme.GetColors().text
    label:SetTextColor(color[1], color[2], color[3], color[4])
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    label:SetWordWrap(true)
    label:SetText(text)
    return label
  end

  frame.title = CreateText(frame, "title", "SLUG rendering in PleebUI")
  frame.title:SetPoint("TOPLEFT", 20, -20)
  frame.title:SetPoint("TOPRIGHT", -20, -20)

  local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
  frame.scroll = scroll
  local content = CreateFrame("Frame", nil, scroll)
  scroll:SetScrollChild(content)
  frame.body = CreateText(content, "body",
    "SLUG draws text with smooth edges so letters stay clear at different sizes. Compare the samples below and choose what looks best to you.")
  frame.body:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
  frame.body:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)

  frame.demoOnTitle = CreateText(content, "header", "SLUG on")
  frame.demoOffTitle = CreateText(content, "header", "SLUG off")
  local sample = "The quick brown fox\nHealth 123,456 / 78%"
  frame.demoOn = CreateText(content, nil, sample)
  frame.demoOff = CreateText(content, nil, sample)

  frame.status = CreateText(frame, "body", "")

  local checkbox = LibStub("AceGUI-3.0"):Create("PUI_Checkbox")
  ns.AceHooks.TakeOwnership(checkbox)
  checkbox.frame:SetParent(frame)
  checkbox.__puiWrapLabel = true
  checkbox:SetLabel("Don't show this again")
  checkbox:SetValue(false)
  checkbox.frame:Show()
  frame.dismiss = checkbox

  local function CreateButton(text, point, x)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetPoint(point, frame, point, x, 20)
    button:SetText(text)
    Theme.WidgetSkins.UIButton(button)
    return button
  end

  frame.toggle = CreateButton("Enable SLUG", "BOTTOMLEFT", 20)
  frame.toggle:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    local media = Addon:GetMediaDB()
    media.runtimeFontSlug = media.runtimeFontSlug ~= true
    Addon:RefreshIconFonts()
    Addon:RequestUpdate("Options", { options = true })
  end)

  frame.save = CreateButton("Save and Close", "BOTTOMRIGHT", -20)
  frame.save:SetScript("OnClick", function()
    Addon:GetMediaDB().runtimeFontSlugNoticePending = not checkbox:GetValue()
    frame:Hide()
  end)

  local function LayoutContent()
    local width = math.max(1, scroll:GetWidth())
    content:SetWidth(width)
    local columnWidth = math.max(1, (width - 20) * 0.5)
    local titleTop = frame.body:GetStringHeight() + 20
    frame.demoOnTitle:ClearAllPoints()
    frame.demoOnTitle:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -titleTop)
    frame.demoOnTitle:SetWidth(columnWidth)
    frame.demoOffTitle:ClearAllPoints()
    frame.demoOffTitle:SetPoint("TOPLEFT", content, "TOPLEFT", columnWidth + 20, -titleTop)
    frame.demoOffTitle:SetWidth(columnWidth)
    local sampleTop = titleTop + math.max(frame.demoOnTitle:GetStringHeight(), frame.demoOffTitle:GetStringHeight()) + 8
    frame.demoOn:ClearAllPoints()
    frame.demoOn:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -sampleTop)
    frame.demoOn:SetWidth(columnWidth)
    frame.demoOff:ClearAllPoints()
    frame.demoOff:SetPoint("TOPLEFT", content, "TOPLEFT", columnWidth + 20, -sampleTop)
    frame.demoOff:SetWidth(columnWidth)
    local contentHeight = sampleTop + math.max(frame.demoOn:GetStringHeight(), frame.demoOff:GetStringHeight()) + 4
    content:SetHeight(contentHeight)
    local overflow = math.max(0, contentHeight - scroll:GetHeight())
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), overflow))
    scroll:UpdateScrollChildRect()
    return contentHeight
  end

  function frame:Layout(fitContent)
    local width = self:GetWidth() - 40
    local buttonHeight = math.max(34, self.toggle:GetFontString():GetStringHeight() + 18,
      self.save:GetFontString():GetStringHeight() + 18)
    self.toggle:SetSize((width - 12) * 0.5, buttonHeight)
    self.save:SetSize((width - 12) * 0.5, buttonHeight)
    checkbox:SetWidth(width)
    checkbox:SetHeight(math.max(32, checkbox.text:GetStringHeight() + 12))
    checkbox.frame:ClearAllPoints()
    checkbox.frame:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 20, 32 + buttonHeight)
    local statusBottom = 44 + buttonHeight + checkbox.frame:GetHeight()
    self.status:ClearAllPoints()
    self.status:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 20, statusBottom)
    self.status:SetWidth(width)
    self.status:SetHeight(self.status:GetStringHeight())
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", self, "TOPLEFT", 20, -36 - self.title:GetStringHeight())
    scroll:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -46, statusBottom + self.status:GetHeight() + 12)
    local contentHeight = LayoutContent()
    if fitContent then
      local height = 36 + self.title:GetStringHeight() + contentHeight + statusBottom + self.status:GetHeight() + 12
      self:SetHeight(math.min(self.maxHeight, math.max(300, math.ceil(height))))
      LayoutContent()
    end
  end

  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(18, 18)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  local texture = grip:CreateTexture(nil, "OVERLAY")
  texture:SetAllPoints(grip)
  texture:SetAtlas("damagemeters-scalehandle")
  grip:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then frame:StartSizing("BOTTOMRIGHT") end
  end)
  grip:SetScript("OnMouseUp", function() frame:StopMovingOrSizing() end)
  frame.resizeGrip = grip
  frame:SetScript("OnSizeChanged", function(self) self:Layout() end)
  scroll:SetScript("OnSizeChanged", LayoutContent)
  Theme.WidgetSkins.Scrollbar(scroll.ScrollBar)

  frame:SetScript("OnShow", function(self)
    self:RegisterEvent("PLAYER_REGEN_DISABLED")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    RefreshRuntimeFontSlugNotice()
  end)
  frame:SetScript("OnHide", function(self)
    self:StopMovingOrSizing()
    self:UnregisterAllEvents()
  end)
  frame:SetScript("OnEvent", RefreshRuntimeFontSlugNotice)
  ns.KeyboardNavigation.BindWindow(frame, false, function() frame:Hide() end)
  return frame
end

function Addon:ShowRuntimeFontSlugNotice()
  local media = self:GetMediaDB()
  if runtimeFontSlugNotice then runtimeFontSlugNotice:Hide() end
  if not runtimeFontSlugWorldEntered or InCombatLockdown() or self:IsInstallWizardPending()
    or media.runtimeFontSlugNoticePending ~= true or runtimeFontSlugNoticeSeen[media] then
    return
  end

  runtimeFontSlugNotice = runtimeFontSlugNotice or CreateRuntimeFontSlugNotice()
  local frame = runtimeFontSlugNotice
  frame.dismiss:SetValue(false)
  local maxWidth, maxHeight = UIParent:GetWidth() / frame:GetScale() - 24, UIParent:GetHeight() / frame:GetScale() - 24
  frame.maxHeight = maxHeight
  frame:SetResizeBounds(math.min(460, maxWidth), math.min(300, maxHeight), maxWidth, maxHeight)
  frame:SetSize(math.min(frame:GetWidth(), maxWidth), math.min(frame:GetHeight(), maxHeight))
  frame.scroll:SetVerticalScroll(0)
  runtimeFontSlugNoticeSeen[media] = true
  frame:Show()
  frame:Layout(true)
  frame:Raise()
end

function Addon:ApplyFontSettings()
  local media = self.db.profile.pui.media

  ns.Theme.RefreshFontSizeOffsetCache()

  local fontKey = media.iconTextGlobalFont
  if fontKey and fontKey ~= "" then
    ns.Theme.SetIconTextGlobalFont(fontKey)
  end

  local flags = media.iconTextGlobalFlags
  if flags and flags ~= "" then
    ns.Theme.SetIconTextGlobalFlags(flags)
  end

  ns.Theme.RefreshAppliedFonts()
end

function Addon:RefreshIconFonts(atWorldEntry, profileRefresh)
  if not profileRefresh then
    self:ApplyFontSettings()
    if ns.Modules.UnitFrames then
      ns.UFRuntime:Request(ns.Modules.UnitFrames, "SafeRefresh", "text")
    end
    if ns.Modules.PartyFrames then
      ns.UFRuntime:Request(ns.Modules.PartyFrames, "RefreshText")
    end
    if ns.Modules.RaidFrames then
      ns.UFRuntime:Request(ns.Modules.RaidFrames, "RefreshText")
    end
    if ns.Modules.CastBar then
      ns.UFRuntime:Request(ns.Modules.CastBar, "RefreshFromProfile")
    end
    if ns.Modules.PRD then
      ns.Modules.PRD:RefreshIconFonts()
    end
    if ns.ActionBarsCore then
      ns.ActionBarsCore:RefreshAll({ fonts = true })
    end
    if ns.Modules.CooldownManager then
      ns.Modules.CooldownManager:RefreshIconFonts()
    end
  end
  if not atWorldEntry and ns.Modules.ChatLinks then
    ns.Modules.ChatLinks:RefreshFonts()
  end
  if ns.Modules.PlayerBuffs then
    ns.Modules.PlayerBuffs:RefreshFonts()
  end
  if ns.Modules.HunterTools then
    ns.Modules.HunterTools:RefreshFonts()
  end
  if ns.Modules.MovementWarning then
    ns.Modules.MovementWarning:RefreshFonts()
  end
  ns.Registry.Minimap:RefreshFonts()
  if ns.Modules.CombatQuality then
    ns.Modules.CombatQuality:RefreshFonts()
  end
  ns.Theme.RefreshRuntimeFonts()
  RefreshRuntimeFontSlugNotice()
end

Addon:RegisterEvent("PLAYER_ENTERING_WORLD", function()
  Addon:RefreshIconFonts(true)
  if not runtimeFontSlugWorldEntered then
    runtimeFontSlugWorldEntered = true
    Addon:ShowRuntimeFontSlugNotice()
  end
end)




Addon._puiUpdateBus = Addon._puiUpdateBus or {
  targets = {},
  scheduled = false,
  deferredSoft = {},
}

local PUIProfileUpdateFrame = CreateFrame("Frame")
PUIProfileUpdateFrame:Hide()

local PUI_PROFILE_UPDATE_TARGETS = {
  "ActionBar",
  "PartyFrames",
  "RaidFrames",
  "Dragonriding",
  "Minimap",
  "ChatLinks",
  "UnitFrames",
  "CastBar",
  "CooldownManager",
  "PlayerBuffs",
  "HunterTools",
  "MovementWarning",
  "PRD",
  "DamageMeters",
  "CharacterSheet",
  "Bags",
  "TestMode",
  "Options",
}

local PUI_SOFT_UPDATE_TARGETS = {
  "UnitFrames",
  "CastBar",
  "CooldownManager",
  "PRD",
}

local PUI_THEME_UPDATE_TARGETS = {
  "ChatLinks",
  "CooldownManager",
  "PlayerBuffs",
  "PRD",
  "DamageMeters",
  "CharacterSheet",
  "Bags",
  "TestMode",
}

local function _PUI_UB_MergeFlags(dst, flags)
  if type(flags) == "string" then
    dst[flags] = true
    return
  end
  if type(flags) ~= "table" then return end

  for k, v in pairs(flags) do
    if type(k) == "number" then
      if type(v) == "string" then
        dst[v] = true
      end
    else
      if v then dst[k] = true end
    end
  end
end

local function _PUI_UB_ApplySoftTarget(target, flags)
  local module = ns.Modules[target]
  if module then
    if target == "UnitFrames" or target == "CastBar" then
      ns.UFRuntime:Request(module, "SoftRebuild", flags)
    else
      module:SoftRebuild(flags)
    end
  end
end

local function _PUI_UB_RequestSoftTarget(ub, target, flags)
  if InCombatLockdown() then
    local deferred = ub.deferredSoft[target]
    if not deferred then
      deferred = {}
      ub.deferredSoft[target] = deferred
    end

    _PUI_UB_MergeFlags(deferred, flags)
    return
  end

  _PUI_UB_ApplySoftTarget(target, flags)
end

function Addon:RequestThemeUpdates()
  for index = 1, #PUI_THEME_UPDATE_TARGETS do
    self:RequestUpdate(PUI_THEME_UPDATE_TARGETS[index], { theme = true })
  end
end

function Addon:_RunStaggeredUpdateStep(step, flags)
  flags = flags or {}

  if step == "ApplyScale" then
    self.FrameScale:ApplyUIScaleFromProfile()
    local window = self._puiImportedOptionsWindow
    if window then
      self._puiImportedOptionsWindow = nil
      self:ApplyOptionsUIScale()
      self:SetOptionsWindowGeometry(window.optionsWindowWidth, window.optionsWindowHeight, window.offsetX, window.offsetY)
    end
  elseif step == "ApplyQuality" then
    ns.Modules.Quality:ApplyAll()
  elseif step == "ApplyFonts" then
    if flags.fonts == true then
      self:ApplyFontSettings()
    end
  elseif step == "RefreshFonts" then
    if flags.fonts == true then
      self:RefreshIconFonts(nil, flags.profile == true)
    end
  else
    self:_FlushUpdateBus({ [step] = flags })
  end
end

function Addon:_RunNextStaggeredUpdate()
  local st = self._puiStaggeredUpdate
  if not st or st.running ~= true then
    return
  end

  if st.nextFlags then
    local nextFlags = st.nextFlags
    _PUI_UB_MergeFlags(nextFlags, st.flags)
    st.running = false
    self:StaggeredUpdateAll(nextFlags)
    return
  end

  local step = table.remove(st.queue, 1)
  if not step then
    st.running = false
    st.flags = nil
    st.queue = {}
    if ns.Modules.CooldownManager then
      ns.Modules.CooldownManager:FinishProfileTransition()
    end
    ns.FrameUtil.CompleteProfileTransition()
    self:ShowRuntimeFontSlugNotice()
    return
  end

  self:_RunStaggeredUpdateStep(step, st.flags or {})
  PUIProfileUpdateFrame:Show()
end

PUIProfileUpdateFrame:SetScript("OnUpdate", function(frame)
  frame:Hide()
  Addon:_RunNextStaggeredUpdate()
end)

function Addon:StaggeredUpdateAll(flags)
  if flags and flags.profile == true then
    self:QueueChildAddonProfileCheck()

    local unitFrames = ns.Modules.UnitFrames
    if unitFrames then
      unitFrames:EnsureConfigDefaults(unitFrames.db.profile)
    end

    local hunterTools = ns.Modules.HunterTools
    if hunterTools and hunterTools:IsEnabled() then
      hunterTools:EnsureConfigDefaults()
    end
  end

  if runtimeFontSlugNotice then runtimeFontSlugNotice:Hide() end
  local st = self._puiStaggeredUpdate
  if not st then
    self._puiStaggeredUpdate = { queue = {}, running = false, flags = nil, nextFlags = nil }
    st = self._puiStaggeredUpdate
  end

  if st.running == true then
    st.nextFlags = st.nextFlags or {}
    _PUI_UB_MergeFlags(st.nextFlags, flags)
    return
  end

  st.queue = {}
  st.flags = {}
  st.nextFlags = nil
  st.running = true

  _PUI_UB_MergeFlags(st.flags, flags)

  if st.flags.profile == true then
    if ns.Modules.CooldownManager then
      ns.Modules.CooldownManager:BeginProfileTransition()
    end
  end

  st.queue[#st.queue + 1] = "ApplyScale"
  st.queue[#st.queue + 1] = "ApplyFonts"
  st.queue[#st.queue + 1] = "ApplyQuality"
  for index = 1, #PUI_PROFILE_UPDATE_TARGETS do
    st.queue[#st.queue + 1] = PUI_PROFILE_UPDATE_TARGETS[index]
  end
  st.queue[#st.queue + 1] = "RefreshFonts"

  self:_RunNextStaggeredUpdate()
end

function Addon:RequestUpdate(target, flags)
  local ub = self._puiUpdateBus
  local targetFlags = ub.targets[target]
  if not targetFlags then
    targetFlags = {}
    ub.targets[target] = targetFlags
  end

  _PUI_UB_MergeFlags(targetFlags, flags)

  if ub.scheduled then return end
  ub.scheduled = true

  C_Timer.After(0, function()
    Addon:_FlushUpdateBus()
  end)
end

function Addon:_FlushUpdateBus(targets)
  local ub = self._puiUpdateBus
  if not ub then return end

  if not targets then
    targets = ub.targets
    ub.targets = {}
    ub.scheduled = false
  end

  local flags = targets.ActionBar
  if flags and ns.ActionBarsCore then
    ns.ActionBarsCore:RefreshAll({ full = true, profile = true })
  end

  local partyFrames = ns.Modules.PartyFrames
  flags = targets.PartyFrames
  if flags and partyFrames then
    ns.UFRuntime:Request(partyFrames, "Refresh")
  end

  local raidFrames = ns.Modules.RaidFrames
  flags = targets.RaidFrames
  if flags and raidFrames then
    ns.UFRuntime:Request(raidFrames, "Refresh")
  end

  local dragonriding = ns.Modules.Dragonriding
  flags = targets.Dragonriding
  if flags then
    dragonriding:Refresh()
  end

  local minimap = ns.Registry.Minimap
  flags = targets.Minimap
  if flags then
    minimap:RefreshFromOptions(flags)
  end

  local chatLinks = ns.Modules.ChatLinks
  flags = targets.ChatLinks
  if flags and chatLinks then
    if flags.theme == true then
      chatLinks:RefreshTheme()
    else
      chatLinks:OnProfileChanged(flags)
    end
  end

  local unitFrames = ns.Modules.UnitFrames
  flags = targets.UnitFrames
  if flags and unitFrames then
    ns.UFRuntime:Request(unitFrames, "ApplySettings", flags)

    if flags.profile ~= true and (flags.layout == true or flags.movers == true) then
      _PUI_UB_RequestSoftTarget(ub, "UnitFrames", flags)
    end
  end

  flags = targets.CastBar
  if flags
    and (flags.profile == true or flags.layout == true or flags.movers == true)
  then
    _PUI_UB_RequestSoftTarget(ub, "CastBar", flags)
  end

  local cooldownManager = ns.Modules.CooldownManager
  flags = targets.CooldownManager
  if flags and cooldownManager then
    cooldownManager:ApplySettings(flags)

    if flags.profile == true or flags.layout == true or flags.movers == true then
      _PUI_UB_RequestSoftTarget(ub, "CooldownManager", flags)
    end
  end

  local playerBuffs = ns.Modules.PlayerBuffs
  flags = targets.PlayerBuffs
  if flags and playerBuffs then
    playerBuffs:ApplySettings(flags)
  end

  local hunterTools = ns.Modules.HunterTools
  flags = targets.HunterTools
  if flags and hunterTools then
    hunterTools:ApplySettings(flags)
  end

  flags = targets.MovementWarning
  if flags and ns.Modules.MovementWarning then
    ns.Modules.MovementWarning:ApplySettings()
  end

  local prd = ns.Modules.PRD
  flags = targets.PRD
  if flags and prd then
    prd:ApplySettings(flags)

    if flags.profile == true or flags.layout == true or flags.movers == true then
      _PUI_UB_RequestSoftTarget(ub, "PRD", flags)
    end
  end

  local damageMeters = ns.Modules.DamageMeters
  flags = targets.DamageMeters
  if flags and damageMeters then
    if flags.profile == true then
      damageMeters:ApplyProfile()
    elseif flags.theme == true then
      damageMeters:RefreshTheme()
    end
  end

  local characterSheet = ns.Registry.CharacterSheet
  flags = targets.CharacterSheet
  if flags then
    characterSheet:RefreshTheme()
  end

  local bags = ns.Registry.Bags
  flags = targets.Bags
  if flags then
    bags:RefreshTheme()
  end

  local testMode = ns.TestMode
  flags = targets.TestMode
  if flags then
    testMode:RefreshTheme()
  end

  flags = targets.Options
  if flags and flags.options == true then
    self:RefreshOpenOptions()
  end
end

local startupLayoutPending = false

local function CompleteStartupLayout()
  startupLayoutPending = not ns.FrameUtil:CompleteStartupLayout()
  if not startupLayoutPending then
    Addon:UnregisterEvent("LOADING_SCREEN_DISABLED")
  end
end

Addon:RegisterEvent("LOADING_SCREEN_DISABLED", CompleteStartupLayout)

Addon:RegisterEvent("PLAYER_REGEN_ENABLED", function()
  Addon.FrameScale:ApplyPendingUIScale()
  if not runtimeFontSlugNotice or not runtimeFontSlugNotice:IsShown() then
    Addon:ShowRuntimeFontSlugNotice()
  end

  if startupLayoutPending then
    CompleteStartupLayout()
  end

  local ub = Addon._puiUpdateBus
  local deferredSoft = ub and ub.deferredSoft
  if not deferredSoft or not next(deferredSoft) then
    return
  end

  ub.deferredSoft = {}

  for index = 1, #PUI_SOFT_UPDATE_TARGETS do
    local target = PUI_SOFT_UPDATE_TARGETS[index]
    local flags = deferredSoft[target]
    if flags then
      _PUI_UB_ApplySoftTarget(target, flags)
    end
  end
end)


local PUI_OPTIONS_SECTION_UX = {
  UITheme = {
    label = "UI Settings",
    order = 15,
    meta = {
      navDescription = "UI scale, colors, fonts, and options layout.",
      pageTitle = "UI Settings",
      pageDescription = "Set UI scale, PleebUI colors, fonts, and options layout.",
      pageHelp = "These settings apply throughout PleebUI.",
    },
  },
  unitframes = {
    label = "Unit Frames",
    order = 20,
    meta = {
      navDescription = "Player, target, party, raid, auras, text, and layout.",
      pageTitle = "Unit Frames",
      pageDescription = "Configure the frames that show unit health, power, casts, auras, roles, and status indicators.",
      pageHelp = "Use Overview first, then tune Player, Target, Party, and Raid separately.",
    },
  },
  PLAYER_BUFFS = {
    label = "Player Buffs",
    order = 25,
    meta = {
      navDescription = "Player buff and debuff appearance.",
      pageTitle = "Player Buffs",
      pageDescription = "Configure player buffs and debuffs.",
      pageHelp = "Set icon size, text, borders, and position.",
    },
  },
  PRD = {
    label = "Resource Display",
    order = 30,
    meta = {
      navDescription = "Personal health, power, class resources, and text.",
      pageTitle = "Personal Resource Display",
      pageDescription = "Configure your personal resource display, including health, primary power, secondary power, and class-specific resources.",
      pageHelp = "Set the layout first, then refine text, colors, and class-specific resource behavior.",
    },
  },
  ACTIONBARS = {
    label = "Action Bars",
    order = 40,
    meta = {
      navDescription = "Bar layout, buttons, text, and visibility.",
      pageTitle = "Action Bars",
      pageDescription = "Set action bar layout, appearance, text, and visibility.",
      pageHelp = "Set shared defaults in Overview, then override individual bars as needed.",
    },
  },
  CooldownManager = {
    label = "Cooldown Manager",
    order = 50,
    meta = {
      navDescription = "Cooldown icons, buff icons, buff bars, and custom bars.",
      pageTitle = "Cooldown Manager",
      pageDescription = "Style Cooldown Manager viewers and create custom bars.",
      pageHelp = "Choose a viewer or custom bar from the tabs above.",
    },
  },
  Chat = {
    label = "Chat",
    order = 60,
    meta = {
      navDescription = "Chat appearance, formatting, fade, and history.",
      pageTitle = "Chat",
      pageDescription = "Set chat appearance, formatting, fade, and behavior.",
      pageHelp = "PleebUI Chat is disabled when another supported chat addon owns the frame.",
    },
  },
  Minimap = {
    label = "Minimap",
    order = 70,
    meta = {
      navDescription = "Minimap appearance, buttons, clock, and data.",
      pageTitle = "Minimap",
      pageDescription = "Set minimap appearance, buttons, clock, and data.",
      pageHelp = "Button collection and the top panel can be configured separately.",
    },
  },
  Dragonriding = {
    label = "Skyriding",
    order = 75,
    meta = {
      navDescription = "Vigor, speed, second wind, and alerts.",
      pageTitle = "Skyriding",
      pageDescription = "Set the skyriding display and alerts.",
      pageHelp = "The display appears while skyriding.",
    },
  },

  CombatTools = {
    label = "Combat Tools",
    order = 80,
    meta = {
      navDescription = "Warnings, reminders, timers, cursor, and group tools.",
      pageTitle = "Combat Tools",
      pageDescription = "Set up combat warnings, reminders, and group tools.",
      pageHelp = "Use /pe to move the displays.",
    },
  },
  Quality = {
    label = "Convenience",
    order = 90,
    meta = {
      navDescription = "Loot, merchants, invites, and interface helpers.",
      pageTitle = "Convenience",
      pageDescription = "Set up automation and small everyday helpers.",
      pageHelp = "Each helper can be turned on separately.",
    },
  },
  Profiles = {
    label = "Profiles",
    order = 100,
    meta = {
      navDescription = "Switch, copy, reset, import, and export.",
      pageTitle = "Profiles",
      pageDescription = "Manage profiles for different characters or setups.",
      pageHelp = "Switching profiles updates every PleebUI module.",
    },
  },
}

local function PUI_CopyOptionsMeta(src)
  local out = {}
  if type(src) ~= "table" then
    return out
  end

  for key, value in pairs(src) do
    if type(value) == "table" then
      out[key] = PUI_CopyOptionsMeta(value)
    else
      out[key] = value
    end
  end

  return out
end

local function PUI_MergeOptionsMeta(base, override)
  local out = PUI_CopyOptionsMeta(base)

  if type(override) == "table" then
    for key, value in pairs(override) do
      if type(value) == "table" then
        out[key] = PUI_CopyOptionsMeta(value)
      else
        out[key] = value
      end
    end
  end

  return out
end

function Addon:RegisterOptionsSection(key, factory, order, label, parentKey, meta)
  local ux = PUI_OPTIONS_SECTION_UX[key]
  local finalMeta = PUI_MergeOptionsMeta(meta, ux and ux.meta)

  local record = {
    key       = key,
    name      = (ux and ux.label) or label or key,
    label     = (ux and ux.label) or label or key,
    order     = (ux and ux.order) or order or 50,
    factory   = factory,

    -- Optional: parent category key (for nav indentation)
    parentKey = parentKey,
    meta      = finalMeta,
  }

  ns.Registry.Options[key] = record
  return record
end

function Addon:UnregisterOptionsSection(key)
  local record = key and ns.Registry.Options[key] or nil
  if not record then
    return nil
  end

  ns.Registry.Options[key] = nil
  return record
end

