local _, ns = ...
local Skins = ns.BlizzardSkins

local layout = {
  Chrome = { "CommunitiesList", "GuildBenefitsFrame", "GuildDetailsFrame", "MemberList.ColumnDisplay",
    "CommunitiesList.InsetFrame", "Chat.InsetFrame", "MemberList.InsetFrame", "GuildBenefitsFrame.Perks",
    "GuildBenefitsFrame.Rewards", "GuildDetailsFrame.Info", "GuildDetailsFrame.News", "InvitationFrame.InsetFrame",
    "ClubFinderInvitationFrame.InsetFrame", "TicketFrame.InsetFrame" },
  Hide = { "CommunitiesList.FilligreeOverlay", "CommunitiesList.TopFiligree", "CommunitiesList.BottomFiligree",
    "MemberList.WatermarkFrame", "ChatEditBox.Mid" },
  Button = { "InviteButton", "GuildLogButton", "CommunitiesControlFrame.GuildControlButton",
    "CommunitiesControlFrame.GuildRecruitmentButton", "CommunitiesControlFrame.CommunitiesSettingsButton",
    "InvitationFrame.AcceptButton", "InvitationFrame.DeclineButton", "ClubFinderInvitationFrame.AcceptButton",
    "ClubFinderInvitationFrame.DeclineButton", "ClubFinderInvitationFrame.ApplyButton", "TicketFrame.AcceptButton", "TicketFrame.DeclineButton",
    "GuildDetailsFrame.Info.EditMOTDButton", "GuildDetailsFrame.Info.EditDetailsButton", "GuildDetailsFrame.News.SetFiltersButton" },
  EditBox = { "ChatEditBox" },
  Dropdown = { "StreamDropdown", "CommunitiesListDropdown", "GuildMemberListDropdown", "CommunityMemberListDropdown" },
  CheckBox = { "MemberList.ShowOfflineButton" },
  ScrollBar = { "CommunitiesList.ScrollBar", "Chat.ScrollBar", "MemberList.ScrollBar", "GuildBenefitsFrame.Perks.ScrollBar",
    "GuildBenefitsFrame.Rewards.ScrollBar", "GuildDetailsFrame.News.ScrollBar", "GuildDetailsFrame.Info.DetailsFrame.ScrollBar" },
}

local function LayoutCommunities(frame)
  local minimized = frame.MaximizeMinimizeFrame:IsMinimized()
  if issecretvalue(minimized) then return end
  local chat = frame.Chat
  if not minimized then
    chat:SetPoint("BOTTOMRIGHT", frame.MemberList, "BOTTOMLEFT", -32, 40)
    frame.StreamDropdown:ClearAllPoints()
    frame.StreamDropdown:SetPoint("BOTTOMLEFT", chat.MessageFrame, "TOPLEFT", 0, 5)
    frame.StreamDropdown:SetSize(160, 26)
  end
  chat.ScrollBar:ClearAllPoints()
  chat.ScrollBar:SetPoint("TOPLEFT", chat.MessageFrame, "TOPRIGHT", 4, 0)
  chat.ScrollBar:SetPoint("BOTTOMLEFT", chat.MessageFrame, "BOTTOMRIGHT", 4, 0)
  local edit = frame.ChatEditBox
  edit:ClearAllPoints()
  edit:SetPoint("TOPLEFT", chat.MessageFrame, "BOTTOMLEFT", 0, -6)
  edit:SetPoint("TOPRIGHT", chat.MessageFrame, "BOTTOMRIGHT", 0, -6)
  edit:SetHeight(minimized and 24 or 28)
  edit:SetTextInsets(8, 8, 0, 0)

  local offline = frame.MemberList.ShowOfflineButton
  local _, fontSize = offline.Text:GetFont()
  if not issecretvalue(fontSize) then
    local size = math.max(16, fontSize)
    offline:SetSize(size, size)
    offline:SetHitRectInsets(-4, -4, -4, -4)
    offline.Text:ClearAllPoints()
    offline.Text:SetPoint("LEFT", offline, "RIGHT", 6, 0)
  end
end

local function InstallPortrait(frame)
  local container = frame.PortraitContainer
  container.portrait:SetAlpha(0)
  local overlay = frame.PortraitOverlay
  overlay:SetFrameLevel(container:GetFrameLevel() + 1)
  overlay:SetAlpha(1)
  local portrait = overlay.Portrait
  portrait:RemoveMaskTexture(overlay.CircleMask)
  portrait:ClearAllPoints()
  portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
  portrait:SetSize(36, 36)
  for _, texture in ipairs({ overlay.TabardBackground, overlay.TabardBorder }) do
    texture:ClearAllPoints()
    texture:SetAllPoints(portrait)
  end
  overlay.TabardEmblem:ClearAllPoints()
  overlay.TabardEmblem:SetPoint("CENTER", portrait, "CENTER")
  overlay.TabardEmblem:SetSize(34, 38)
end


local function SkinRewardRow(row)
  Skins.Hide(row.Background)
  Skins.Surface(row, true, true)
  Skins.Icon(row.Icon)
  Skins.Texts(row)
end

local function SkinMemberRow(row)
  Skins.Hide(row:GetNormalTexture())
  Skins.Surface(row, true, true)
  local highlight = row:GetHighlightTexture()
  highlight:SetColorTexture(1, 1, 1, 0.08)
  for _, region in ipairs({ row:GetRegions() }) do
    if region:IsObjectType("FontString") then ns.Theme.ApplyFont(region, "body") end
  end
  ns.Theme.ApplyFont(row.NameFrame.Name, "body")
  if row.ProfessionHeader then
    Skins.Hide(row.ProfessionHeader.Left)
    Skins.Hide(row.ProfessionHeader.Middle)
    Skins.Hide(row.ProfessionHeader.Right)
    ns.Theme.ApplyFont(row.ProfessionHeader.Name, "body")
  end
end

local function SkinNewsRow(row)
  Skins.Hide(row.header)
  Skins.Surface(row, true, true)
  Skins.Texts(row)
end

local function RefreshFactionBar(frame)
  local accent = ns.Theme.GetColors().accent
  frame.GuildBenefitsFrame.FactionFrame.Bar.Progress:SetVertexColor(accent[1], accent[2], accent[3], accent[4])
end

local function RefreshCommunities(frame)
  if ns.Client.IsForever then
    local memberDetail = frame.GuildMemberDetailFrame
    memberDetail:ClearAllPoints()
    memberDetail:SetPoint("TOPLEFT", frame.ChatTab, "TOPRIGHT", 6, -40)
  end
  Skins.Shell(frame)
  Skins.Apply(frame, layout)
  InstallPortrait(frame)
  LayoutCommunities(frame)
  Skins.Hook(frame, "SetDisplayMode", LayoutCommunities)
  Skins.Hook(frame.MaximizeMinimizeFrame, "Maximize", function() LayoutCommunities(frame) end)
  Skins.Hook(frame.MaximizeMinimizeFrame, "Minimize", function() LayoutCommunities(frame) end)
  for _, pane in ipairs({ frame.CommunitiesList, frame.GuildBenefitsFrame, frame.GuildBenefitsFrame.Perks,
    frame.GuildDetailsFrame, frame.MemberList.ColumnDisplay }) do
    for _, region in ipairs({ pane:GetRegions() }) do
      if region:IsObjectType("Texture") then Skins.Hide(region) end
    end
    Skins.Surface(pane, false, true)
  end
  for _, pane in ipairs({ frame.Chat.MessageFrame, frame.GuildBenefitsFrame.Perks, frame.GuildBenefitsFrame.Rewards }) do
    Skins.Surface(pane, true, true)
  end

  local faction = frame.GuildBenefitsFrame.FactionFrame
  local bar = faction.Bar

  for _, texture in ipairs({ bar.Left, bar.Middle, bar.Right, bar.BG, bar.Shadow }) do
    Skins.Hide(texture)
  end

  Skins.Surface(bar, true)

  bar.Progress:ClearAllPoints()
  bar.Progress:SetPoint("LEFT", bar, "LEFT", 1, 0)
  bar.Progress:SetHeight(bar:GetHeight() - 2)
  bar.Progress:SetTexture(ns.Theme.GetBarTexture())

  RefreshFactionBar(frame)

  Skins.Font(faction.Label)
  Skins.Font(bar.Label)

  for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab" }) do
    local tab = frame[key]
    for _, region in ipairs({ tab:GetRegions() }) do
      if region:IsObjectType("Texture") and region ~= tab.Icon and region ~= tab.IconOverlay
        and region ~= tab:GetCheckedTexture() and region ~= tab:GetHighlightTexture() then
        Skins.Hide(region)
      end
    end
    Skins.IconButton(tab, tab.Icon)
    Skins.Selection(tab:GetCheckedTexture())
  end
  Skins.ScrollRows(frame.GuildBenefitsFrame.Perks.ScrollBox, SkinRewardRow)
  Skins.ScrollRows(frame.GuildBenefitsFrame.Rewards.ScrollBox, SkinRewardRow)
  Skins.ScrollRows(frame.MemberList.ScrollBox, SkinMemberRow)
  Skins.ScrollRows(frame.GuildDetailsFrame.News.ScrollBox, SkinNewsRow)
end

Skins.Register("Blizzard_Communities", "CommunitiesFrame", {
  install = RefreshCommunities,
  onTheme = RefreshFactionBar,
})

Skins.Register("Blizzard_Communities", "CommunitiesSettingsDialog", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.Apply(frame, {
      Hide = { "BG", "IconPreviewRing" },
      Icon = { "IconPreview" },
      Button = { "ChangeAvatarButton", "Accept", "Delete", "Cancel" },
      StripRegions = { "Description", "MessageOfTheDay" },
      EditBox = { "NameEdit", "ShortNameEdit", "Description.EditBox", "MessageOfTheDay.EditBox", "MinIlvlOnly.EditBox" },
      Dropdown = { "ClubFocusDropdown", "LookingForDropdown", "LanguageDropdown" },
      CheckBox = { "CrossFactionToggle.CheckButton", "ShouldListClub.Button", "AutoAcceptApplications.Button",
        "MaxLevelOnly.Button", "MinIlvlOnly.Button" },
    })
  end,
})

Skins.Register("Blizzard_Communities", "CommunitiesAvatarPickerDialog", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.StripRegions(frame.Selector)
    Skins.Button(frame.Selector.OkayButton)
    Skins.Button(frame.Selector.CancelButton)
    Skins.ScrollBar(frame.ScrollBar)
    Skins.ScrollRows(frame.ScrollBox, function(button)
      Skins.IconButton(button, button.Icon)
      Skins.Selection(button.Selected)
    end)
  end,
})

Skins.Register("Blizzard_Communities", "CommunitiesFrame.EditStreamDialog", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.Hide(frame.BG)
    Skins.Texts(frame)
    Skins.Apply(frame, {
      StripRegions = { "Description" },
      EditBox = { "NameEdit", "Description.EditBox" },
      CheckBox = { "TypeCheckbox" },
      Button = { "Accept", "Delete", "Cancel" },
    })
  end,
})

local function LayoutSearch(options)
  local edit, button = options.SearchBox, options.Search
  edit:ClearAllPoints()
  edit:SetPoint("RIGHT", options.DpsRoleFrame, "RIGHT", 150, 14)
  edit:SetSize(150, 24)
  edit:SetTextInsets(26, 8, 0, 0)
  edit.Instructions:ClearAllPoints()
  edit.Instructions:SetPoint("LEFT", edit, "LEFT", 26, 0)
  edit.Instructions:SetPoint("RIGHT", edit, "RIGHT", -8, 0)
  Skins.PositionSearchIcon(edit)
  button:ClearAllPoints()
  button:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -6)
  button:SetPoint("TOPRIGHT", edit, "BOTTOMRIGHT", 0, -6)
  button:SetHeight(24)
end

local function SkinClubCard(card)
  Skins.Chrome(card)
  Skins.Surface(card, true)
  Skins.Texts(card)
  Skins.Hide(card.CardBackground)
  Skins.Hide(card.GuildBannerBackground)
  Skins.Hide(card.GuildBannerShadow)
  Skins.Hide(card.GuildBannerBorder)
  Skins.Hide(card.LogoBorder)
  if card.CommunityLogo then
    card.CommunityLogo:RemoveMaskTexture(card.CircleMask)
    Skins.Icon(card.CommunityLogo)
  end
  if card.RequestJoin:IsObjectType("Button") then Skins.Button(card.RequestJoin) end
  if card:IsObjectType("Button") then Skins.IconButton(card) end
end

local function RefreshClubFinder(frame)
  Skins.Panel(frame)
  Skins.Apply(frame, {
    Panel = { "InsetFrame", "OptionsList", "GuildCards", "CommunityCards", "PendingGuildCards", "PendingCommunityCards" },
    EditBox = { "OptionsList.SearchBox" },
    Dropdown = { "OptionsList.ClubFilterDropdown", "OptionsList.ClubSizeDropdown", "OptionsList.SortByDropdown" },
    Button = { "OptionsList.Search" },
    ScrollBar = { "CommunityCards.ScrollBar", "PendingCommunityCards.ScrollBar" },
    Tab = { "ClubFinderSearchTab", "ClubFinderPendingTab" },
  })
  LayoutSearch(frame.OptionsList)
  Skins.Hook(frame.OptionsList, "SetupGuildFinderOptions", LayoutSearch)
  Skins.Hook(frame.OptionsList, "SetupCommunityFinderOptions", LayoutSearch)
  for _, key in ipairs({ "GuildCards", "PendingGuildCards" }) do
    local cards = frame[key]
    Skins.Arrow(cards.PreviousPage, "<")
    Skins.Arrow(cards.NextPage, ">")
    for _, cardKey in ipairs({ "FirstCard", "SecondCard", "ThirdCard" }) do SkinClubCard(cards[cardKey]) end
  end
  Skins.ScrollRows(frame.CommunityCards.ScrollBox, SkinClubCard)
  Skins.ScrollRows(frame.PendingCommunityCards.ScrollBox, SkinClubCard)
end

Skins.Register("Blizzard_Communities", "CommunitiesFrame.GuildFinderFrame", {
  repaint = RefreshClubFinder,
})
Skins.Register("Blizzard_Communities", "CommunitiesFrame.CommunityFinderFrame", {
  repaint = RefreshClubFinder,
})

Skins.Register("Blizzard_Communities", "CommunitiesFrame.RecruitmentDialog", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.Hide(frame.BG)
    Skins.Texts(frame)
    Skins.Apply(frame, {
      StripRegions = { "RecruitmentMessageFrame", "RecruitmentMessageFrame.RecruitmentMessageInput" },
      EditBox = { "RecruitmentMessageFrame.RecruitmentMessageInput.EditBox", "MinIlvlOnly.EditBox" },
      Dropdown = { "ClubFocusDropdown", "LookingForDropdown", "LanguageDropdown" },
      CheckBox = { "ShouldListClub.Button", "MaxLevelOnly.Button", "MinIlvlOnly.Button" },
      Button = { "Accept", "Cancel" },
    })
  end,
})

Skins.Register("Blizzard_Communities", "CommunitiesFrame.GuildMemberDetailFrame", {
  repaint = function(frame)
    Skins.UseTextureBackdrop(frame)
    Skins.UseTextureBackdrop(frame.NoteBackground)
    Skins.UseTextureBackdrop(frame.OfficerNoteBackground)
    Skins.UseTextureBackdrop(frame.RemoveButton)
    Skins.UseTextureBackdrop(frame.GroupInviteButton)
    Skins.UseTextureBackdrop(frame.RankDropdown)
    Skins.UseTextureBackdrop(frame.CloseButton)

    Skins.Panel(frame)
    Skins.Texts(frame)
    Skins.Apply(frame, {
      Panel = { "NoteBackground", "OfficerNoteBackground" },
      Button = { "RemoveButton", "GroupInviteButton" },
      Dropdown = { "RankDropdown" },
    })
    ns.KeyboardNavigation.RegisterFrame(frame.CloseButton, "button", "close")
    Skins.Arrow(frame.CloseButton, "×")
  end,
})

Skins.Register("Blizzard_Communities", "CommunitiesGuildLogFrame", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.Panel(frame.Container)
    Skins.ScrollBar(frame.Container.ScrollFrame.ScrollBar)
    for _, child in ipairs({ frame:GetChildren() }) do
      if child:IsObjectType("Button") then
        if child:GetFontString() then
          Skins.Button(child)
        else
          ns.Theme.WidgetSkins.CloseButton(child)
        end
      end
    end
  end,
})

Skins.Register("Blizzard_Communities", "CommunitiesGuildTextEditFrame", {
  repaint = function(frame)
    Skins.Panel(frame)
    Skins.Panel(frame.Container)
    Skins.ScrollBar(frame.Container.ScrollFrame.ScrollBar)
    for _, child in ipairs({ frame:GetChildren() }) do
      if child:IsObjectType("Button") then
        if child:GetFontString() then
          Skins.Button(child)
        else
          ns.Theme.WidgetSkins.CloseButton(child)
        end
      end
    end
  end,
})
