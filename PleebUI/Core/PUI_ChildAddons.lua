local _, ns = ...

local Addon = ns.Addon
local ChildAddons = {
  "PleebUI_ActionBars",
  "PleebUI_DamageMeters",
  "PleebUI_PRD",
  "PleebUI_CooldownManager",
  "PleebUI_UnitFrames",
  "PleebUI_PlayerBuffs",
  "PleebUI_CombatTools",
  "PleebUI_Chat",
}
local OptionsSections = {
  PleebUI_ActionBars = { key = "ACTIONBARS", name = "Action bars", order = 30 },
  PleebUI_DamageMeters = { key = "DamageMeters", order = 55, meta = { preview = false } },
  PleebUI_PRD = { key = "PRD", order = 40, meta = { preview = false } },
  PleebUI_CooldownManager = { key = "CooldownManager", order = 50 },
  PleebUI_UnitFrames = { key = "unitframes", order = 40 },
  PleebUI_PlayerBuffs = { key = "PLAYER_BUFFS", order = 32 },
  PleebUI_CombatTools = { key = "CombatTools", order = 80 },
  PleebUI_Chat = { key = "Chat", order = 60 },
}
local ProfileCheckHost = CreateFrame("Frame")
ProfileCheckHost:Hide()
local ReloadPromptCallback
local ReloadPromptRequested
local SessionAddonStates = {}
local ChildAddonLabels = {
  PleebUI_ActionBars = "Action Bars",
  PleebUI_DamageMeters = "Damage Meters",
  PleebUI_PRD = "Resource Display",
  PleebUI_CooldownManager = "Cooldown Manager",
  PleebUI_UnitFrames = "Unit Frames",
  PleebUI_PlayerBuffs = "Player Buffs",
  PleebUI_CombatTools = "Combat Tools",
  PleebUI_Chat = "Chat",
}
local ChildAddonDescriptions = {
  PleebUI_ActionBars = "Your action, pet and stance bars, with keybind mode.",
  PleebUI_DamageMeters = "Damage, healing and other combat numbers in movable windows.",
  PleebUI_PRD = "Your health, power and class resources together near your character.",
  PleebUI_CooldownManager = "Your cooldowns and buffs as icons and bars, plus trackers you make yourself.",
  PleebUI_UnitFrames = "Player, target, focus, pet, boss, party and raid frames, with auras and cast bars.",
  PleebUI_PlayerBuffs = "Your own buffs and debuffs, with adjustable icon sizes.",
  PleebUI_CombatTools = "Cursor ring, crosshair, combat timer, warnings, battle resurrection and bloodlust.",
  PleebUI_Chat = "Chat window styling, timestamps and clickable web links.",
}

function Addon:GetChildAddonChoices()
  local choices = {}
  for _, addonName in ipairs(ChildAddons) do
    choices[#choices + 1] = {
      name = addonName,
      label = ChildAddonLabels[addonName],
      description = ChildAddonDescriptions[addonName],
      installed = C_AddOns.DoesAddOnExist(addonName),
      enabled = self.db.profile.childAddons[addonName] == true,
    }
  end
  return choices
end

function Addon:MigrateChildAddonProfiles(saved)
  if not saved or saved.global and saved.global.childAddonProfileMigrationVersion == 1 then return end
  local character = UnitNameUnmodified("player")
  for _, profile in pairs(saved.profiles or {}) do
    if profile.childAddons == nil then
      local enabled = {}
      for _, addonName in ipairs(ChildAddons) do
        enabled[addonName] = not C_AddOns.DoesAddOnExist(addonName)
          or C_AddOns.GetAddOnEnableState(addonName, character) ~= Enum.AddOnEnableState.None
      end
      profile.childAddons = enabled
    end
  end
end

local function SaveProfileAddonStates()
  local enabled = Addon.db.profile.childAddons
  local character = UnitNameUnmodified("player")
  for _, addonName in ipairs(ChildAddons) do
    if C_AddOns.DoesAddOnExist(addonName) then
      if enabled[addonName] then
        C_AddOns.EnableAddOn(addonName, character)
      else
        C_AddOns.DisableAddOn(addonName, character)
      end
    end
  end
end

function Addon:ChildAddonProfileNeedsReload()
  local enabled = self.db.profile.childAddons
  local character = UnitNameUnmodified("player")
  for _, addonName in ipairs(ChildAddons) do
    if C_AddOns.DoesAddOnExist(addonName) then
      local active = C_AddOns.GetAddOnEnableState(addonName, character) ~= Enum.AddOnEnableState.None
      if active ~= enabled[addonName]
        or SessionAddonStates[addonName] ~= nil and SessionAddonStates[addonName] ~= enabled[addonName] then
        return true
      end
    end
  end
  return false
end

local function SyncSavedAddonListToProfile()
  if AddonList.save ~= true then return end

  local enabled = Addon.db.profile.childAddons
  local character = UnitNameUnmodified("player")
  for _, addonName in ipairs(ChildAddons) do
    if C_AddOns.DoesAddOnExist(addonName) then
      enabled[addonName] = C_AddOns.GetAddOnEnableState(addonName, character) ~= Enum.AddOnEnableState.None
    end
  end

  Addon:QueueChildAddonProfileCheck()
end

local function DismissReloadPrompt()
  ProfileCheckHost:UnregisterEvent("PLAYER_REGEN_DISABLED")
  local dialog = Addon._PUIConfirmDialog
  if ReloadPromptCallback and dialog and dialog._onYes == ReloadPromptCallback then
    dialog:Hide()
    dialog._onYes, dialog._onNo = nil, nil
  end
  ReloadPromptCallback, ReloadPromptRequested = nil, nil
end

local function ShowReloadPrompt(text, requested)
  DismissReloadPrompt()
  ReloadPromptCallback = function()
    DismissReloadPrompt()
    SaveProfileAddonStates()
  end
  ReloadPromptRequested = requested
  Addon:PUI_ConfirmAction({
    title = "Reload required",
    text = text,
    yesText = "Apply and reload",
    noText = "Later",
    reloadUI = true,
    onYes = ReloadPromptCallback,
    onNo = DismissReloadPrompt,
  })
end

function Addon:ApplyChildAddonProfile()
  ShowReloadPrompt("Your changes need a reload to take effect.\n\nApply them and reload the UI?", true)
end

-- Applies the profile's addon choices in the same reload, so the two popups never replace each other.
function Addon:ShowProfileReloadOffer(offer)
  DismissReloadPrompt()
  ReloadPromptCallback = function()
    DismissReloadPrompt()
    SaveProfileAddonStates()
    offer.apply()
  end
  ReloadPromptRequested = true
  self:PUI_ConfirmAction({
    title = offer.title,
    text = offer.text,
    yesText = offer.yesText,
    noText = offer.noText,
    reloadUI = true,
    onYes = ReloadPromptCallback,
    onNo = function()
      DismissReloadPrompt()
      Addon:QueueChildAddonProfileCheck()
    end,
  })
end

local function IsRequestedPromptShown()
  local dialog = Addon._PUIConfirmDialog
  return ReloadPromptRequested and dialog:IsShown() and dialog._onYes == ReloadPromptCallback
end

local function CheckProfileAddons()
  ProfileCheckHost:Hide()
  if not IsLoggedIn() or IsRequestedPromptShown() then return end
  DismissReloadPrompt()
  if _G.PleebUIOnboardingFrame and _G.PleebUIOnboardingFrame:IsShown() then return end
  if not Addon:ChildAddonProfileNeedsReload() then
    ProfileCheckHost:UnregisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  if InCombatLockdown() then
    ProfileCheckHost:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  ShowReloadPrompt("This profile requires a reload to function properly.\n\nApply this profile's addon choices and reload the UI?")
  ProfileCheckHost:RegisterEvent("PLAYER_REGEN_DISABLED")
end

function Addon:QueueChildAddonProfileCheck()
  ProfileCheckHost:Show()
end

ProfileCheckHost:SetScript("OnUpdate", CheckProfileAddons)
ProfileCheckHost:SetScript("OnEvent", function(self, event)
  self:UnregisterEvent(event)
  if event == "PLAYER_LOGIN" then
    local character = UnitNameUnmodified("player")
    for _, addonName in ipairs(ChildAddons) do
      if C_AddOns.DoesAddOnExist(addonName) then
        SessionAddonStates[addonName] = C_AddOns.GetAddOnEnableState(addonName, character) ~= Enum.AddOnEnableState.None
      end
    end
    hooksecurefunc(C_AddOns, "SaveAddOns", SyncSavedAddonListToProfile)
  end
  self:Show()
end)
ProfileCheckHost:RegisterEvent("PLAYER_LOGIN")

local function SetChildAddonEnabled(addonName, enabled)
  if InCombatLockdown() then return end

  Addon.db.profile.childAddons[addonName] = enabled
  Addon:ApplyChildAddonProfile()
end

function Addon:GetChildAddonControl(addonName)
  return {
    type = "group", name = function() return "" end, inline = true, hidden = false, order = -10,
    arg = { puiExplicit = true },
    args = { disableAddon = {
      type = "execute", name = "Disable addon and reload", order = 10,
      desc = "Disable " .. ChildAddonLabels[addonName] .. " for this profile and reload the UI. Your settings are kept.",
      disabled = InCombatLockdown,
      func = function() SetChildAddonEnabled(addonName, false) end,
    } },
  }
end

local function CreateDisabledPage(addonName, isBlocked)
  local cacheKey = "__puiDisabled" .. addonName
  local function RefreshEnableButton(panel)
    panel.enableButton:SetEnabled(not isBlocked())
  end

  return function(host)
    local panel = host[cacheKey]
    if not panel then
      panel = CreateFrame("Frame", nil, host)
      panel:Hide()
      panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      panel.text.__puiOptionsFontOwned = true
      panel.text:SetPoint("CENTER", panel, "CENTER", 0, 22)
      panel.text:SetText("Addon disabled")
      local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
      button:SetText("Enable addon and reload")
      button:SetPoint("TOP", panel.text, "BOTTOM", 0, -16)
      button:SetScript("OnClick", function() SetChildAddonEnabled(addonName, true) end)
      panel.enableButton = button
      panel:SetScript("OnShow", function(self)
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        RefreshEnableButton(self)
      end)
      panel:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
      end)
      panel:SetScript("OnEvent", RefreshEnableButton)
      host[cacheKey] = panel
    end

    panel:SetParent(host)
    panel:ClearAllPoints()
    panel:SetAllPoints(host)
    local colors = ns.Theme.GetColors()
    ns.Theme.SetSquareBackdrop(panel, { bg = colors.disabledControl, border = colors.disabledBorder }, ns.Theme.GetEdgeSize())
    ns.Theme.ApplyFont(panel.text, "body", 14)
    local text = colors.disabledText
    panel.text:SetTextColor(text[1], text[2], text[3], text[4])
    panel:SetAlpha(1)
    ns.Theme.WidgetSkins.UIButton(panel.enableButton)
    panel.enableButton:SetSize(
      math.max(250, math.ceil(panel.enableButton:GetFontString():GetUnboundedStringWidth()) + 30),
      ns.Theme.GetOptionsPointerTargetSize(34)
    )
    RefreshEnableButton(panel)
    return panel
  end
end

-- A loaded child addon replaces its section here with its own settings.
local function RegisterDisabledSection(addonName)
  local label = ChildAddonLabels[addonName]
  local section = OptionsSections[addonName]
  local name = section.name or label
  local function IsBlocked()
    return InCombatLockdown() or not C_AddOns.DoesAddOnExist(addonName)
  end

  local provider = {}
  function provider:GetOptions()
    return {
      type = "group",
      name = name,
      arg = { puiExplicit = true },
      args = {
        disabled = {
          type = "description",
          name = "|cff808080Addon disabled|r",
          order = 1,
        },
        enableAddon = {
          type = "execute",
          name = "Enable addon and reload",
          desc = "Enable " .. label .. " for this profile and reload the UI. Your settings are kept.",
          order = 2,
          disabled = IsBlocked,
          func = function() SetChildAddonEnabled(addonName, true) end,
        },
      },
    }
  end

  local record = Addon:RegisterOptionsSection(section.key, function()
    return provider
  end, section.order, name, nil, section.meta)
  record.resolveOptionsPath = function()
    return { section.key }
  end
  local build = CreateDisabledPage(addonName, IsBlocked)
  record.customPage = { ownsHeader = true, build = build, refresh = build }
end

for _, addonName in ipairs(ChildAddons) do
  RegisterDisabledSection(addonName)
end
