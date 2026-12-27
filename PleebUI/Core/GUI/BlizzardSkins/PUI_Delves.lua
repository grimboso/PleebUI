local _, ns = ...
local Skins = ns.BlizzardSkins
local Theme = ns.Theme

local function InstallOption(row)
  Theme.ApplyFont(row.Name, "body")
end

local function InstallSlot(slot)
  -- Native rings and label colors distinguish locked, empty and selected curios.
  Theme.ApplyFont(slot.Label, "body")
  Theme.ApplyFont(slot.Value, "body")
  local list = slot.OptionsList
  list:SetFrameStrata("HIGH")
  Skins.Hide(list.Top)
  Skins.Hide(list.Middle)
  Skins.Hide(list.Bottom)
  Skins.Surface(list)
  Skins.ScrollRows(list.ScrollBox, InstallOption, false)
end

Skins.Register("Blizzard_DelvesCompanionConfiguration", "DelvesCompanionConfigurationFrame", {
  label = "Delves companion",
  category = "Delves",
  shell = Skins.Panel,
  install = function(frame)
    Theme.WidgetSkins.CloseButton(frame.CloseButton)
    Skins.Hide(frame.CompanionInfoFrame.InfoFrameShadow)
    Skins.Hide(_G.CompanionInfoGLine)
    Skins.Font(frame.CompanionInfoFrame.CompanionName, "header")
    Skins.Font(frame.CompanionInfoFrame.CompanionDescription)
    Theme.ApplyFont(frame.CompanionLevelFrame.CompanionLevel, "header")
    Skins.Button(frame.CompanionConfigShowAbilitiesButton)
    local slots = frame.CompanionSlots
    InstallSlot(slots.CompanionCombatRoleSlot)
    InstallSlot(slots.CompanionFlavorSlot)
    InstallSlot(slots.CompanionCombatTrinketSlot)
    InstallSlot(slots.CompanionUtilityTrinketSlot)
  end,
})

local abilities = setmetatable({}, { __mode = "k" })

local function InstallAbilities(frame)
  for _, button in ipairs(frame.buttons) do
    if not abilities[button] then
      abilities[button] = true
      -- Blizzard owns unlock colors, ranks and the new-ability indicator.
      Theme.ApplyFont(button.Name, "body")
      Theme.ApplyFont(button.UnlockCondition, "tiny")
      Theme.ApplyFont(button.Rank, "tiny")
      Skins.Icon(button.Icon)
    end
  end
end

Skins.Register("Blizzard_DelvesCompanionConfiguration", "DelvesCompanionAbilityListFrame", {
  label = "Delves companion abilities",
  category = "Delves",
  shell = Skins.Shell,
  install = function(frame)
    Skins.Hide(frame.CompanionAbilityListBackground)
    Skins.Dropdown(frame.DelvesCompanionRoleDropdown)
    Skins.Paging(frame.DelvesCompanionAbilityListPagingControls)
    Skins.Hook(frame, "UpdatePaginatedButtonDisplay", InstallAbilities)
  end,
  onShow = InstallAbilities,
})

local function InstallReward(button)
  Skins.Hide(button.NameFrame)
  Skins.Icon(button.Icon)
  Theme.ApplyFont(button.Name, "body")
end

Skins.Register("Blizzard_DelvesDifficultyPicker", "DelvesDifficultyPickerFrame", {
  label = "Delves and tiered entrances",
  category = "Delves",
  shell = Skins.Panel,
  install = function(frame)
    -- Native background widgets use BACKGROUND strata; keep the shell below them.
    Skins.Surface(frame):SetFrameStrata("BACKGROUND")
    Theme.WidgetSkins.CloseButton(frame.CloseButton)
    Skins.Font(frame.Title, "header")
    Skins.Font(frame.ScenarioLabel)
    Skins.Font(frame.Description)
    Theme.ApplyFont(frame.EntranceErrorText, "body")
    Skins.Hide(frame.DividingLine)
    Skins.Dropdown(frame.Dropdown)
    Skins.Button(frame.EnterDelveButton)
    Skins.Font(frame.DelveModifiersWidgetContainer.ModifiersLabel)
    Skins.Font(frame.ChallengesContainerFrame.Title, "header")
    Theme.ApplyFont(frame.ChallengesContainerFrame.BlockingFrame.Label, "body")
    local rewards = frame.DelveRewardsContainerFrame
    Skins.Font(rewards.RewardText)
    Skins.ScrollBar(rewards.ScrollBar)
    Skins.ScrollRows(rewards.ScrollBox, InstallReward, false)
  end,
})
