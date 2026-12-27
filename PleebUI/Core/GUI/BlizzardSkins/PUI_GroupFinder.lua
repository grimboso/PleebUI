local _, ns = ...
local Skins = ns.BlizzardSkins

local rewardFrames = setmetatable({}, { __mode = "k" })

local groupFinderLayout = {
  Chrome = { "LFDParentFrame", "LFDParentFrame.Inset", "RaidFinderFrame", "RaidFinderFrame.Inset",
    "RaidFinderFrameRoleInset", "RaidFinderFrameBottomInset", "LFGListFrame.CategorySelection.Inset",
    "LFGListFrame.NothingAvailable.Inset", "LFGListFrame.SearchPanel.ResultsInset", "LFGListFrame.EntryCreation.Inset" },
  Panel = { "LFGListFrame.EntryCreation.ActivityFinder.Dialog" },
  Hide = { "LFDParentFrameRoleBackground", "LFDQueueFrameBackground", "RaidFinderFrameRoleBackground", "RaidFinderQueueFrameBackground" },
  Button = { "LFDQueueFrameFindGroupButton", "LFDQueueFrameNoLFDWhileLFRLeaveQueueButton", "RaidFinderFrameFindRaidButton",
    "LFGListFrame.CategorySelection.FindGroupButton", "LFGListFrame.CategorySelection.StartGroupButton",
    "LFGListFrame.SearchPanel.BackButton", "LFGListFrame.SearchPanel.BackToGroupButton", "LFGListFrame.SearchPanel.SignUpButton",
    "LFGListFrame.EntryCreation.ListGroupButton", "LFGListFrame.EntryCreation.CancelButton",
    "LFGListFrame.EntryCreation.ActivityFinder.Dialog.SelectButton", "LFGListFrame.EntryCreation.ActivityFinder.Dialog.CancelButton" },
  Dropdown = { "LFDQueueFrame.TypeDropdown", "RaidFinderQueueFrame.SelectionDropdown",
    "LFGListFrame.SearchPanel.FilterButton" },
  EditBox = { "LFGListFrame.SearchPanel.SearchBox", "LFGListFrame.EntryCreation.Name",
    "LFGListFrame.EntryCreation.ActivityFinder.Dialog.EntryBox", "LFGListFrame.EntryCreation.Description.EditBox" },
  StripRegions = { "LFGListFrame.EntryCreation.Description" },
  ScrollBar = { "LFDQueueFrame.Specific.ScrollBar", "LFDQueueFrame.Follower.ScrollBar",
    "LFGListFrame.SearchPanel.ScrollBar", "LFGListFrame.EntryCreation.ActivityFinder.Dialog.ScrollBar" },
}

local function RefreshGroupButtons()
  for index = 1, 4 do
    local button = GroupFinderFrame["groupButton" .. index]
    button.bg:SetAlpha(0.25)
    button:GetHighlightTexture():SetAlpha(0.12)
    ns.Theme.ApplyFont(button.name, "header")
  end
end

local function RefreshShellArtwork()
  Skins.Chrome(PVEFrame.Inset)
  Skins.Hide(PVEFrame.shadows)
  for _, key in ipairs({ "BlueBg", "TLCorner", "TRCorner", "BRCorner", "BLCorner", "LLVert", "RLVert",
    "BottomLine", "TopLine", "TopFiligree", "BottomFiligree" }) do
    Skins.Hide(_G["PVEFrame" .. key])
  end
end

local function RefreshQueueDropdown(dropdown)
  dropdown.Text:ClearAllPoints()
  dropdown.Text:SetPoint("LEFT", dropdown, "LEFT", 8, 0)
  dropdown.Text:SetPoint("RIGHT", dropdown, "RIGHT", -28, 0)
  dropdown.Arrow:ClearAllPoints()
  dropdown.Arrow:SetPoint("RIGHT", dropdown, "RIGHT", -8, 0)
end

local function RefreshRewards(parentFrame)
  if parentFrame == LFDQueueFrameRandomScrollFrameChildFrame or parentFrame == RaidFinderQueueFrameScrollFrameChildFrame then
    Skins.Hide(LFDQueueFrameBackground)
    Skins.Hide(RaidFinderQueueFrameBackground)
    Skins.Font(parentFrame.title, "header")
    Skins.Font(parentFrame.rewardsLabel, "header")
    Skins.Font(parentFrame.description)
    Skins.Font(parentFrame.rewardsDescription)
    Skins.Font(parentFrame.xpLabel)
    ns.Theme.ApplyFont(parentFrame.xpAmount, "body")
    for _, reward in ipairs({ parentFrame:GetChildren() }) do
      if reward.NameFrame and not rewardFrames[reward] then
        rewardFrames[reward] = true
        Skins.Hide(reward.NameFrame)
        local host = Skins.Surface(reward, true, true)
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", reward.Icon, "TOPRIGHT", 0, 0)
        host:SetPoint("BOTTOMRIGHT", reward, "BOTTOMRIGHT", 0, 0)
        ns.Theme.ApplyFont(reward.Name, "body")
      end
    end
  end
end

local function RefreshCategoryFonts()
  for _, button in ipairs(LFGListFrame.CategorySelection.CategoryButtons) do
    ns.Theme.ApplyFont(button:GetFontString(), "body")
  end
end

local function RefreshSearchEntryLayout(row)
  local activity = row.ActivityName
  activity:ClearAllPoints()
  activity:SetPoint("LEFT", row, "LEFT", 10, -1)
  activity:SetPoint("RIGHT", row.DataDisplay, "LEFT", -2, 0)
  activity:SetWordWrap(false)
  activity:SetMaxLines(1)
end

local function InstallGroupFinder(frame)
  RefreshShellArtwork()
  for index = 1, 3 do Skins.Tab(frame["tab" .. index]) end
  RefreshGroupButtons()
  Skins.Apply(_G, groupFinderLayout)
  for _, dropdown in ipairs({ LFDQueueFrame.TypeDropdown, RaidFinderQueueFrame.SelectionDropdown }) do
    RefreshQueueDropdown(dropdown)
    Skins.Hook(dropdown, "OnMenuAssigned", RefreshQueueDropdown)
  end
  RefreshCategoryFonts()
  local search = LFGListFrame.SearchPanel
  local refreshSize = search.SearchBox:GetHeight()
  Skins.RefreshButton(search.RefreshButton, refreshSize)
  Skins.RefreshButton(LFGListFrame.ApplicationViewer.RefreshButton, refreshSize)
  search.ScrollBar:ClearAllPoints()
  search.ScrollBar:SetPoint("TOPRIGHT", search.ResultsInset, "TOPRIGHT", -6, -8)
  search.ScrollBar:SetPoint("BOTTOMRIGHT", search.ResultsInset, "BOTTOMRIGHT", -6, 8)
  search.ScrollBox:ClearAllPoints()
  search.ScrollBox:SetPoint("TOPLEFT", search.ResultsInset, "TOPLEFT", 1, -3)
  search.ScrollBox:SetPoint("BOTTOMRIGHT", search.ScrollBar, "BOTTOMLEFT", -8, -4)
  for _, rewards in ipairs({ LFDQueueFrameRandomScrollFrameChildFrame, RaidFinderQueueFrameScrollFrameChildFrame }) do
    Skins.Surface(rewards:GetParent(), true, true)
  end
  RefreshRewards(LFDQueueFrameRandomScrollFrameChildFrame)
  RefreshRewards(RaidFinderQueueFrameScrollFrameChildFrame)
  Skins.Hook(_G, "LFGListSearchEntry_Update", RefreshSearchEntryLayout)
  search.ScrollBox:ForEachFrame(RefreshSearchEntryLayout)
  -- Blizzard owns applicant and search-result state; only text geometry changes here.
  Skins.Hook(_G, "PVEFrame_ShowLeftInset", RefreshShellArtwork)
  Skins.Hook(_G, "GroupFinderFrameButton_SetEnabled", function(button)
    ns.Theme.ApplyFont(button.name, "header")
  end)
  Skins.Hook(_G, "GroupFinderFrame_OnShow", RefreshGroupButtons)
  Skins.Hook(_G, "LFGRewardsFrame_UpdateFrame", RefreshRewards)
  Skins.Hook(_G, "LFGListCategorySelection_AddButton", function(panel, index)
    local button = panel.CategoryButtons[index]
    if button then
      ns.Theme.ApplyFont(button:GetFontString(), "body")
    end
  end)
end

Skins.Register("Blizzard_GroupFinder", "PVEFrame", {
  shell = Skins.Shell,
  install = InstallGroupFinder,
  onShow = function()
    RefreshCategoryFonts()
    RefreshShellArtwork()
    RefreshRewards(LFDQueueFrameRandomScrollFrameChildFrame)
    RefreshRewards(RaidFinderQueueFrameScrollFrameChildFrame)
  end,
})

local skinnedDungeonIcons = setmetatable({}, { __mode = "k" })

local function RefreshMythicPlus(frame)
  Skins.Hide(frame.Background)
  Skins.Panel(ChallengesFrameInset)
  local info = frame.WeeklyInfo.Child
  Skins.StripRegions(info)
  Skins.Texts(info)
  Skins.Texts(info.WeeklyChest)
  ns.Theme.ApplyFont(info.DungeonScoreInfo.Title, "header")
  ns.Theme.ApplyFont(info.DungeonScoreInfo.Score, "title")
  for _, key in ipairs({ "RuneBG", "RunesLarge", "RunesSmall", "LargeRuneGlow", "SmallRuneGlow" }) do
    info[key]:SetTexture(nil)
  end
  if frame.DungeonIcons then
    for _, dungeon in ipairs(frame.DungeonIcons) do
      if not skinnedDungeonIcons[dungeon] then
        Skins.StripRegions(dungeon, { [dungeon.Icon] = true })
        Skins.Surface(dungeon, true)
        Skins.Icon(dungeon.Icon)
        Skins.Texts(dungeon)
        skinnedDungeonIcons[dungeon] = true
      end
    end
  end
  Skins.StripRegions(frame.SeasonChangeNoticeFrame)
  Skins.Texts(frame.SeasonChangeNoticeFrame)
  Skins.Button(frame.SeasonChangeNoticeFrame.Leave)
end

Skins.Register("Blizzard_ChallengesUI", "ChallengesFrame", {
  repaint = function(frame)
    RefreshMythicPlus(frame)
    Skins.Hook(frame, "Update", function()
      RefreshMythicPlus(frame)
    end)
  end,
})

Skins.Register("Blizzard_ChallengesUI", "ChallengesKeystoneFrame", {
  repaint = function(frame)
    -- Reset and the insertion animations restore alpha; remove their artwork itself.
    for _, region in ipairs({ frame:GetRegions() }) do
      if region:IsObjectType("Texture") then region:SetTexture(nil) end
    end
    Skins.StripRegions(frame)
    Skins.Texts(frame)
    Skins.Button(frame.StartButton)
    ns.Theme.WidgetSkins.CloseButton(frame.CloseButton)
    frame.KeystoneSlot.Texture:RemoveMaskTexture(frame.KeystoneSlot.CircleMask)
    Skins.IconButton(frame.KeystoneSlot, frame.KeystoneSlot.Texture)
  end,
})

local pvpLayout = {
  Hide = { "HonorFrame.BonusFrame.WorldBattlesTexture", "HonorFrame.BonusFrame.ShadowOverlay",
    "ConquestFrame.RatedBGTexture", "ConquestFrame.ShadowOverlay", "TrainingGroundsFrame.BonusTrainingGroundList.WorldBattlesTexture",
    "TrainingGroundsFrame.BonusTrainingGroundList.ShadowOverlay", "PlunderstormFrame.Background", "PVPQueueFrame.HonorInset.Background" },
  Panel = { "PlunderstormFrame.Inset", "PVPQueueFrame.HonorInset" },
  Dropdown = { "HonorFrame.TypeDropdown", "TrainingGroundsFrame.TypeDropdown" },
  Button = { "HonorFrame.QueueButton", "ConquestFrame.JoinButton", "TrainingGroundsFrame.QueueButton", "PlunderstormFrame.StartQueue",
    "PVPQueueFrame.HonorInset.PlunderstormPanel.PlunderstoreButton" },
  ScrollBar = { "HonorFrame.SpecificScrollBar", "TrainingGroundsFrame.SpecificTrainingGroundList.ScrollBar" },
}

local function SkinActivity(button)
  Skins.IconButton(button, button.Icon)
  Skins.Hide(button.Anchor)
  if button.NormalTexture then
    button.NormalTexture:SetTexture(nil)
  end
  Skins.Selection(button.SelectedTexture)
  Skins.Texts(button)
end

Skins.Register("Blizzard_PVPUI", "PVPQueueFrame", {
  repaint = function(frame)
    Skins.Apply(_G, pvpLayout)
    for index = 1, 5 do
      local button = frame["CategoryButton" .. index]
      button.Background:SetAlpha(0.25)
      button:GetHighlightTexture():SetAlpha(0.12)
      ns.Theme.ApplyFont(button.Name, "header")
    end
    for _, key in ipairs({ "RatedSoloShuffle", "RatedBGBlitz", "Arena2v2", "Arena3v3", "RatedBG" }) do
      SkinActivity(ConquestFrame[key])
    end
    for _, key in ipairs({ "RandomBGButton", "RandomEpicBGButton", "Arena1Button", "BrawlButton", "BrawlButton2" }) do
      SkinActivity(HonorFrame.BonusFrame[key])
    end
    for _, key in ipairs({ "RandomTrainingGroundBGButton", "RandomTrainingGroundArenaButton" }) do
      SkinActivity(TrainingGroundsFrame.BonusTrainingGroundList[key])
    end
    for _, key in ipairs({ "CasualPanel", "RatedPanel", "PlunderstormPanel", "TrainingGroundsPanel" }) do
      Skins.Texts(frame.HonorInset[key])
    end
    Skins.ScrollRows(HonorFrame.SpecificScrollBox, SkinActivity)
    Skins.ScrollRows(TrainingGroundsFrame.SpecificTrainingGroundList.ScrollBox, SkinActivity)
  end,
})

Skins.Register("Blizzard_PVPUI", "PVPQueueFrame.NewSeasonPopup", {
  repaint = function(popup)
    Skins.StripRegions(popup)
    Skins.Texts(popup)
    Skins.Button(popup.Leave)
  end,
})

local function RefreshRoleCheck(popup)
  Skins.Panel(popup)
  Skins.Font(popup.Text, "header")
  Skins.Apply(_G, {
    Button = { "LFDRoleCheckPopupAcceptButton", "LFDRoleCheckPopupDeclineButton" },
    Font = { "LFDRoleCheckPopupDescriptionText", "LFDRoleCheckPopupDescriptionSubText" },
  })
  for _, role in ipairs({ "Tank", "Healer", "DPS" }) do
    local button = _G["LFDRoleCheckPopupRoleButton" .. role]
    Skins.Surface(button, true)
    Skins.CheckBox(button.checkButton)
  end
end

Skins.Register("Blizzard_GroupFinder", "LFDRoleCheckPopup", {
  repaint = RefreshRoleCheck,
})

local function RefreshDungeonReady(dialog)
  Skins.Panel(dialog)
  Skins.Apply(dialog, {
    Hide = { "background", "bottomArt", "instanceInfo.underline" },
    Button = { "enterButton", "leaveButton" },
    Font = { "label", "instanceInfo.name", "instanceInfo.statusText" },
  })
  Skins.Apply(_G, {
    Font = { "LFGDungeonReadyDialogYourRoleDescription", "LFGDungeonReadyDialogRoleLabel",
      "LFGDungeonReadyDialogRandomInProgressFrameStatusText", "LFGDungeonReadyDialogRewardsFrameLabel" },
  })
  ns.Theme.WidgetSkins.CloseButton(LFGDungeonReadyDialogCloseButton)
  for _, region in ipairs({ dialog.randomInProgress:GetRegions() }) do
    if region:IsObjectType("Texture") then Skins.Hide(region) end
  end
end

Skins.Register("Blizzard_GroupFinder", "LFGDungeonReadyDialog", {
  repaint = function(dialog)
    RefreshDungeonReady(dialog)
    Skins.Hook(_G, "LFGDungeonReadyPopup_Update", function()
      RefreshDungeonReady(dialog)
    end)
  end,
})

Skins.Register("Blizzard_GroupFinder", "LFGDungeonReadyStatus", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.Font(LFGDungeonReadyStatusLabel, "header")
    ns.Theme.WidgetSkins.CloseButton(LFGDungeonReadyStatusCloseButton)
  end,
})

Skins.Register("Blizzard_GroupFinder", "PVPReadyDialog", {
  repaint = function(dialog)
    Skins.Panel(dialog)
    Skins.Apply(dialog, {
      Hide = { "background", "bottomArt", "instanceInfo.underline" },
      Button = { "enterButton", "leaveButton" },
      Font = { "label", "roleDescription", "roleLabel", "instanceInfo.name", "instanceInfo.statusText" },
    })
    ns.Theme.WidgetSkins.CloseButton(PVPReadyDialogCloseButton)
  end,
})

Skins.Register("Blizzard_GroupFinder", "LFGReadyCheckPopup", {
  shell = Skins.Panel,
  install = function(popup)
    Skins.Font(popup.Text, "header")
    Skins.Button(popup.YesButton)
    Skins.Button(popup.NoButton)
  end,
})

Skins.Register("Blizzard_GroupFinder", "LFGListApplicationDialog", {
  repaint = function(dialog)
    Skins.Panel(dialog)
    Skins.Button(dialog.SignUpButton)
    Skins.Button(dialog.CancelButton)
    Skins.StripRegions(dialog.Description)
    Skins.EditBox(dialog.Description.EditBox)
    Skins.Texts(dialog)
    for _, role in ipairs({ "TankButton", "HealerButton", "DamagerButton" }) do
      local button = dialog[role]
      Skins.Surface(button, true)
      Skins.CheckBox(button.CheckButton)
    end
  end,
})

Skins.Register("Blizzard_GroupFinder", "LFGListInviteDialog", {
  repaint = function(dialog)
    Skins.Panel(dialog)
    Skins.Button(dialog.AcceptButton)
    Skins.Button(dialog.DeclineButton)
    Skins.Button(dialog.AcknowledgeButton)
    Skins.Texts(dialog)
  end,
})

Skins.Register("Blizzard_GroupFinder", "LFGInvitePopup", {
  repaint = function(popup)
    Skins.Panel(popup)
    Skins.Apply(_G, {
      Button = { "LFGInvitePopupAcceptButton", "LFGInvitePopupDeclineButton" },
      Font = { "LFGInvitePopupText" },
    })
    for _, role in ipairs({ "Tank", "Healer", "DPS" }) do
      local button = _G["LFGInvitePopupRoleButton" .. role]
      Skins.Surface(button, true)
      Skins.CheckBox(button.checkButton)
    end
  end,
})

Skins.Register("Blizzard_FrameXML", "ReadyCheckListenerFrame", {
  shell = Skins.Panel,
  install = function(frame)
    -- ReadyCheckFrame is empty and also appears for the initiator without this child.
    Skins.Font(frame.TitleContainer.TitleText, "title")
    Skins.Font(ReadyCheckFrameText)
    Skins.Button(ReadyCheckFrameYesButton)
    Skins.Button(ReadyCheckFrameNoButton)
    ReadyCheckPortrait:ClearAllPoints()
    ReadyCheckPortrait:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    ReadyCheckPortrait:SetSize(36, 36)
  end,
  controlsFrame = function(frame)
    return frame:GetParent()
  end,
  controlsParent = function(frame)
    return frame
  end,
})

Skins.Register("Blizzard_QueueStatusFrame", "QueueStatusFrame", {
  install = Skins.Panel,
  -- Native entry formatting owns status colors, role icons, timers and measured heights.
})
