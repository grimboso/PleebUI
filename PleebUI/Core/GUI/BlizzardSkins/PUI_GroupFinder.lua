local _, ns = ...
local Skins = ns.BlizzardSkins
local rewardFrames = setmetatable({}, { __mode = "k" })

local layout = {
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
  Skins.Apply(_G, layout)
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
