local _, ns = ...
local Skins = ns.BlizzardSkins

local Notifications = {}
ns.NotificationSkins = Notifications
local registrations = {}
local installed = setmetatable({}, { __mode = "k" })
local scales = setmetatable({}, { __mode = "k" })
local baseScales = setmetatable({}, { __mode = "k" })
local containers = setmetatable({}, { __mode = "k" })
local pendingAlerts = {}
local alertRefreshQueued = false
local driver = CreateFrame("Frame")

local function ApplyScale(frame, container)
  local scale = scales[container]
  local base = baseScales[frame]
  if not scale and not base then return end
  if frame:IsForbidden() then return end
  if InCombatLockdown() then
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  if not base then
    base = frame:GetScale()
    if issecretvalue(base) then return end
    baseScales[frame] = base
  end
  ns.BlizzardWindowControls.SetScale(frame, base * (scale or 1))
end

function Notifications.SetScale(container, factor)
  scales[container] = factor ~= 1 and factor or nil
  for frame, owner in pairs(containers) do
    if owner == container then ApplyScale(frame, owner) end
  end
end

function Notifications.RegisterFrame(frame, container)
  containers[frame] = container
  ApplyScale(frame, container)
end

local function StyleAlert(entry, frame, container)
  if frame:IsForbidden() then return end
  if not installed[frame] then
    entry.install(frame)
    installed[frame] = true
  end
  entry.repaint(frame)
  Notifications.RegisterFrame(frame, container)
end

local function RefreshQueuedAlerts()
  alertRefreshQueued = false
  for frame, alert in pairs(pendingAlerts) do
    pendingAlerts[frame] = nil
    if not frame:IsForbidden() then
      local shown = frame:IsShown()
      if not issecretvalue(shown) and shown then StyleAlert(alert.entry, frame, alert.container) end
    end
  end
end

function Notifications.Register(name, label, systemName, install, repaint)
  ns.BlizzardSkinOptions.Register(name, label, "Notifications")
  registrations[#registrations + 1] = {
    name = name, system = systemName, install = install, repaint = repaint,
  }
end

local function InstallSystems()
  for _, entry in ipairs(registrations) do
    local system = _G[entry.system]
    if system and ns.BlizzardSkinOptions.IsEnabled(entry.name) then
      local alert = { entry = entry, container = system:GetAlertContainer() }
      local function QueueAlert(frame)
        pendingAlerts[frame] = alert
        if alertRefreshQueued then return end
        alertRefreshQueued = true
        C_Timer.After(0, RefreshQueuedAlerts)
      end
      Skins.Hook(system, "setUpFunction", QueueAlert)
      for frame in system.alertFramePool:EnumerateActive() do QueueAlert(frame) end
    end
  end
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self, event)
  self:UnregisterEvent(event)
  if event == "PLAYER_LOGIN" then
    InstallSystems()
  else
    for frame, container in pairs(containers) do ApplyScale(frame, container) end
  end
end)

Skins.Register("Blizzard_Communities", "CommunitiesFrame.NotificationSettingsDialog", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.StripRegions(frame.Selector)
    Skins.Texts(frame)
    Skins.Button(frame.Selector.OkayButton)
    Skins.Button(frame.Selector.CancelButton)
    Skins.Dropdown(frame.CommunitiesListDropdown)
  end,
})

Skins.Register("Blizzard_DelvesToast", "DelvesToastFrame", {
  label = "Delves assistance notifications",
  category = "Notifications",
  manageControls = false,
  install = function(frame)
    ns.NotificationSkins.RegisterFrame(frame, frame:GetAlertContainer())
    Skins.StripRegions(frame)
    Skins.Font(frame.Text)
    frame.Text:ClearAllPoints()
    frame.Text:SetPoint("LEFT", frame, "LEFT", 12, 0)
    frame.Text:SetPoint("RIGHT", frame, "RIGHT", -30, 0)
    ns.Theme.WidgetSkins.CloseButton(frame.CloseButton)
  end,
})

local function PaintLootAlert(frame)
  Skins.Hide(frame.Background)
  Skins.Hide(frame.BGAtlas)
  Skins.Hide(frame.PvPBackground)
  Skins.Hide(frame.RatedPvPBackground)
  -- Native animations change alpha; vertex alpha suppresses only ornamental flashes.
  frame.glow:SetVertexColor(1, 1, 1, 0)
  frame.shine:SetVertexColor(1, 1, 1, 0)
  frame.lootItem.Icon:SetDrawLayer("ARTWORK")
end

ns.NotificationSkins.Register("LootNotifications", "Loot and currency notifications", "LootAlertSystem",
  function(frame)
    Skins.Surface(frame)
    Skins.Font(frame.Label)
    ns.Theme.ApplyFont(frame.ItemName, "body")
    ns.Theme.ApplyFont(frame.RollValue, "tiny")
    Skins.Font(frame.lootItem.Count, "tiny")
    Skins.Icon(frame.lootItem.Icon)
  end, PaintLootAlert)

ns.NotificationSkins.Register("MoneyNotifications", "Money notifications", "MoneyWonAlertSystem",
  function(frame)
    Skins.Surface(frame)
    Skins.Font(frame.Label)
    Skins.Font(frame.Amount)
    Skins.Icon(frame.Icon)
    Skins.Hide(frame.IconBorder)
  end,
  function(frame) Skins.Hide(frame.Background) end)

ns.NotificationSkins.Register("HonorNotifications", "Honor notifications", "HonorAwardedAlertSystem",
  function(frame)
    Skins.Surface(frame)
    Skins.Font(frame.Label)
    Skins.Font(frame.Amount)
    Skins.Icon(frame.Icon)
    Skins.Hide(frame.IconBorder)
  end,
  function(frame) Skins.Hide(frame.Background) end)

ns.NotificationSkins.Register("LootUpgradeNotifications", "Item upgrade notifications", "LootUpgradeAlertSystem",
  function(frame)
    Skins.Surface(frame)
    Skins.Icon(frame.Icon)
    -- Quality colors, arrows and upgrade animations remain native.
    for _, text in ipairs({ frame.BaseQualityItemName, frame.UpgradeQualityItemName,
      frame.TitleText, frame.WhiteText, frame.WhiteText2 }) do
      ns.Theme.ApplyFont(text, "body")
    end
  end,
  function(frame) Skins.Hide(frame.Background) end)

local function InstallAchievementAlert(frame)
  Skins.Surface(frame)
  Skins.Font(frame.Unlocked, "tiny")
  Skins.Font(frame.Name)
  Skins.Icon(frame.Icon.Texture)
  Skins.Hide(frame.Icon.Overlay)
  Skins.Hide(frame.Icon.Bling)
end

local function PaintAchievementAlert(frame)
  Skins.Hide(frame.Background)
  frame.glow:SetVertexColor(1, 1, 1, 0)
  frame.shine:SetVertexColor(1, 1, 1, 0)
  Skins.Hide(frame.Icon.Overlay)
end

ns.NotificationSkins.Register("AchievementNotifications", "Achievement notifications", "AchievementAlertSystem",
  function(frame)
    InstallAchievementAlert(frame)
    Skins.Font(frame.GuildName)
  end,
  function(frame)
    PaintAchievementAlert(frame)
    ns.Theme.ApplyFont(frame.Shield.Points, "body")
  end)

ns.NotificationSkins.Register("AchievementProgressNotifications", "Achievement progress notifications", "CriteriaAlertSystem",
  InstallAchievementAlert, PaintAchievementAlert)

local function InstallCollectionAlert(frame)
  Skins.Surface(frame)
  Skins.Font(frame.Label)
  Skins.Font(frame.Name)
  Skins.Icon(frame.Icon)
end

local function PaintCollectionAlert(frame)
  Skins.Hide(frame.Background)
  frame.glow:SetVertexColor(1, 1, 1, 0)
  frame.shine:SetVertexColor(1, 1, 1, 0)
end

ns.NotificationSkins.Register("MountNotifications", "Mount notifications", "NewMountAlertSystem", InstallCollectionAlert, PaintCollectionAlert)
ns.NotificationSkins.Register("PetNotifications", "Pet notifications", "NewPetAlertSystem", InstallCollectionAlert, PaintCollectionAlert)
ns.NotificationSkins.Register("ToyNotifications", "Toy notifications", "NewToyAlertSystem", InstallCollectionAlert, PaintCollectionAlert)
ns.NotificationSkins.Register("CosmeticNotifications", "Appearance notifications", "NewCosmeticAlertFrameSystem", InstallCollectionAlert, PaintCollectionAlert)
ns.NotificationSkins.Register("WarbandSceneNotifications", "Campsite notifications", "NewWarbandSceneAlertSystem", InstallCollectionAlert, PaintCollectionAlert)

local function InstallProfessionAlert(frame)
  Skins.StripRegions(frame, { [frame.Icon] = true, [frame.glow] = true, [frame.shine] = true })
  Skins.Font(frame.Title, "tiny")
  Skins.Font(frame.Name)
end

local function PaintProfessionAlert(frame)
  frame.glow:SetVertexColor(1, 1, 1, 0)
  frame.shine:SetVertexColor(1, 1, 1, 0)
end

ns.NotificationSkins.Register("RecipeNotifications", "Recipe notifications", "NewRecipeLearnedAlertSystem", InstallProfessionAlert, PaintProfessionAlert)
ns.NotificationSkins.Register("ProfessionUnlockNotifications", "Profession unlock notifications", "SkillLineSpecsUnlockedAlertSystem", InstallProfessionAlert, PaintProfessionAlert)

ns.NotificationSkins.Register("DungeonNotifications", "Dungeon completion notifications", "DungeonCompletionAlertSystem",
  function(frame)
    Skins.Surface(frame)
    Skins.Font(frame.completionText, "tiny")
    Skins.Font(frame.instanceName)
    Skins.Icon(frame.dungeonTexture)
  end,
  function(frame)
    Skins.Hide(frame.raidArt)
    Skins.Hide(frame.dungeonArt)
    frame.shine:SetVertexColor(1, 1, 1, 0)
    frame.glowFrame.glow:SetVertexColor(1, 1, 1, 0)
  end)

ns.NotificationSkins.Register("QuestNotifications", "World quest completion notifications", "WorldQuestCompleteAlertSystem",
  function(frame)
    Skins.Surface(frame)
    Skins.Font(frame.ToastText, "tiny")
    Skins.Font(frame.QuestName)
    Skins.Icon(frame.QuestTexture)
  end,
  function(frame)
    Skins.Hide(frame.ToastBackground)
    frame.shine:SetVertexColor(1, 1, 1, 0)
  end)
