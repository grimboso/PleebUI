local _, ns = ...
local Skins = ns.BlizzardSkins
local SOCIAL_FRIENDS_CARD_HEIGHT = 35
local SOCIAL_FRIENDS_SCALE = SOCIAL_FRIENDS_CARD_HEIGHT / 70
local SOCIAL_FRIENDS_TEXT_COMPENSATION = 40 / SOCIAL_FRIENDS_CARD_HEIGHT
local SOCIAL_FRIENDS_DETAIL_SCALE = 1.25 * SOCIAL_FRIENDS_TEXT_COMPENSATION
local SOCIAL_FRIENDS_ICON_SIZE = 30
local SOCIAL_FRIENDS_ICON_GAP = 7

local layout = {
  Dropdown = { "FriendsFrame.FriendsTabHeader.StatusDropdown", "FriendsFrame.FriendsTabHeader.BattlenetFrame.ContactsMenuButton" },
  Button = { "FriendsFrameAddFriendButton", "FriendsFrameSendMessageButton",
    "FriendsFrame.FriendsTabHeader.BattlenetFrame.BroadcastFrame.UpdateButton",
    "FriendsFrame.FriendsTabHeader.BattlenetFrame.BroadcastFrame.CancelButton" },
  Panel = { "FriendsFrame.FriendsTabHeader.BattlenetFrame.BroadcastFrame",
    "FriendsFrame.FriendsTabHeader.BattlenetFrame.UnavailableInfoFrame" },
  Hide = { "FriendsFrame.FriendsTabHeader.BattlenetFrame.BroadcastFrame.Border" },
  EditBox = { "FriendsFrame.FriendsTabHeader.BattlenetFrame.BroadcastFrame.EditBox" },
  ScrollBar = { "FriendsListFrame.ScrollBar", "RecentAlliesFrame.List.ScrollBar" },
  Font = { "FriendsFrame.FriendsTabHeader.BattlenetFrame.Tag", "FriendsFrame.FriendsTabHeader.BattlenetFrame.UnavailableLabel",
    "FriendsFrame.FriendsTabHeader.BattlenetFrame.UnavailableInfoFrame.Label",
    "FriendsFrame.FriendsTabHeader.BattlenetFrame.UnavailableInfoFrame.Text", "FriendsListFrame.FriendsDisabledText" },
}

local function RepaintRow(row)
  for _, region in ipairs({ row:GetRegions() }) do
    if region:IsObjectType("FontString") then ns.Theme.ApplyFont(region, "body") end
  end
  if row.CharacterData then RepaintRow(row.CharacterData) end
end

local function SkinRow(row)
  Skins.Hide(row.background)
  Skins.Hide(row.Background)
  Skins.Hide(row.BG)
  if row.AcceptButton then Skins.Button(row.AcceptButton) end
  if row.DeclineButton then Skins.Button(row.DeclineButton) end
  RepaintRow(row)
end

local function SkinFriendCard(row, background)
  -- The native scroll extent owns card height and hit targets for secure friend actions.
  background:Hide()
  local fill = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  fill:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -2)
  fill:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 2)
  fill:SetColorTexture(1, 1, 1, 0.06)

  local highlight = row:GetHighlightTexture()
  highlight:ClearAllPoints()
  highlight:SetAllPoints(fill)
  highlight:SetBlendMode("BLEND")
  Skins.Selection(highlight, 0.22)

  local edge = row:CreateTexture(nil, "BACKGROUND", nil, 2)
  edge:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
  edge:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  edge:SetHeight(1)
  Skins.Selection(edge, 0.16)
end

local function CreateGameIconPlate(parent, icon)
  local plate = parent:CreateTexture(nil, "BACKGROUND", nil, 3)
  plate:SetPoint("TOPLEFT", icon, "TOPLEFT", -3, 3)
  plate:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)
  plate:SetColorTexture(0, 0, 0, 0.28)
  return plate
end

local function SkinLegacyFriendRow(row)
  SkinRow(row)
  local icon = row.gameIcon
  if not icon then return end
  SkinFriendCard(row, row.background)

  if ns.Client.IsForever then
    local plate = CreateGameIconPlate(row, icon)
    plate:Hide()
    local function RefreshGameIconPlate()
      local shown = icon:IsShown()
      if not issecretvalue(shown) then plate:SetShown(shown) end
    end
    for _, method in ipairs({ "Show", "Hide", "SetShown" }) do
      Skins.Hook(icon, method, RefreshGameIconPlate)
    end
    RefreshGameIconPlate()
  end
end

local function PaintFriends(frame)
  Skins.Shell(frame)
  Skins.WindowTitle(frame, FriendsFrameTitleText, Skins.Surface(frame))
  Skins.Apply(_G, layout)
  if ns.Client.IsForever then
    Skins.Hide(frame.PortraitContainer)
    Skins.Hide(FriendsFrameIcon)
  end
end

Skins.Register("Blizzard_FriendsFrame", "FriendsFrame", {
  label = "Friends", category = "Windows",
  install = function(frame)
    PaintFriends(frame)
    local tabs = frame.FriendsTabHeader.TabSystem
    Skins.TabSystem(tabs)
    Skins.Hook(tabs, "AddTab", function() Skins.TabSystem(tabs) end)
    Skins.ScrollRows(FriendsListFrame.ScrollBox, SkinLegacyFriendRow, RepaintRow)
    Skins.ScrollRows(RecentAlliesFrame.List.ScrollBox, SkinRow, RepaintRow)
    local battleNet = frame.FriendsTabHeader.BattlenetFrame
    if ns.Client.IsForever then
      for _, region in ipairs({ battleNet:GetRegions() }) do
        if region:IsObjectType("Texture") then Skins.Hide(region) end
      end
      local menu = battleNet.ContactsMenuButton
      menu:SetSize(28, 28)
      menu.Icon:SetSize(16, 16)
    end
    if not ns.Client.IsRetail122 then
      local edit = battleNet.BroadcastFrame.EditBox
      for _, region in ipairs({ edit:GetRegions() }) do
        if region:IsObjectType("Texture") then Skins.Hide(region) end
      end
    end
  end,
  onTheme = PaintFriends,
})

local function PaintIgnore(frame)
  Skins.Shell(frame)
  Skins.Button(frame.UnignorePlayerButton)
  Skins.ScrollBar(frame.ScrollBar)
end

Skins.Register("Blizzard_FriendsFrame", "FriendsFrame.IgnoreListWindow", {
  install = function(frame)
    PaintIgnore(frame)
    Skins.ScrollRows(frame.ScrollBox, SkinRow, RepaintRow)
  end,
  onTheme = PaintIgnore,
})

local function PaintFriendsFriends(frame)
  Skins.Panel(frame)
  Skins.Texts(frame)
  Skins.Panel(frame.ScrollFrameBorder)
  Skins.Dropdown(frame.FriendsDropdown)
  Skins.Button(frame.SendRequestButton)
  Skins.Button(frame.CloseButton)
  Skins.ScrollBar(frame.ScrollBar)
end

Skins.Register("Blizzard_FriendsFrame", "FriendsFriendsFrame", {
  install = function(frame)
    PaintFriendsFriends(frame)
    Skins.ScrollRows(frame.ScrollBox, SkinRow, RepaintRow)
  end,
  onTheme = PaintFriendsFriends,
})

local addFriendLayout = {
  Button = { "InfoFrame.OkayButton", "EntryFrame.EditBoxContainer.AcceptButton", "EntryFrame.EditBoxContainer.CancelButton" },
  EditBox = { "EntryFrame.EditBoxContainer.NameEditBox" },
  Texts = { "InfoFrame.InfoContainer.LeftTextContainer", "InfoFrame.InfoContainer.RightTextContainer",
    "EntryFrame.TitleContainer", "EntryFrame.OptionsContainer", "EntryFrame.OptionsContainer.LeftTextContainer",
    "EntryFrame.OptionsContainer.RightTextContainer", "EntryFrame.EditBoxContainer" },
}

local function PaintAddFriend(frame)
  Skins.Shell(frame)
  Skins.Apply(frame, addFriendLayout)
  Skins.Hide(AddFriendNameEditBoxMiddle)
end

Skins.Register("Blizzard_AddFriend", "AddFriendFrame", {
  install = PaintAddFriend, onTheme = PaintAddFriend,
})

local function PaintInvite(frame)
  Skins.Panel(frame)
  Skins.Texts(frame)
  Skins.Button(frame.SendButton)
  Skins.Button(frame.CancelButton)
end

Skins.Register("Blizzard_AddFriend", "BattleNetInviteFrame", {
  install = PaintInvite, onTheme = PaintInvite,
})

do
  local socialLayout = {
    Hide = { "TopFade", "BottomFade", "PortraitContainer", "BattleNetBar.Background",
      "BattleNetBar.ControlsContainer.BattleNetBackground" },
    Dropdown = { "BattleNetBar.ControlsContainer.OnlineStatusDropdown" },
    Font = { "BattleNetBar.ControlsContainer.PersonalBattleTagDisplay.DisplayText" },
  }

  local function ReadSocialFriendTable(value)
    if not issecretvalue(value) and type(value) == "table" and canaccesstable(value) then return value end
  end

  local function SetSocialFriendIcon(row, icon)
    local data = ReadSocialFriendTable(row.elementData)
    local account = data and ReadSocialFriendTable(data.accountInfo)
    local game = account and ReadSocialFriendTable(account.gameAccountInfo)
    if not game then return false end

    local online = game.isOnline
    if issecretvalue(online) then return false end
    local program = game.clientProgram
    if online and (issecretvalue(program) or program == "") then return false end

    if not online or program == BNET_CLIENT_APP or program == BNET_CLIENT_CLNT then
      icon:SetAtlas("friends-icon-addFriend-logo-battleNet")
      icon:SetDesaturated(not online)
      icon:SetAlpha(online and 1 or 0.48)
      return true
    end

    local projectID = game.wowProjectID
    if program == BNET_CLIENT_WOW and issecretvalue(projectID) then return false end
    if program == BNET_CLIENT_WOW and projectID == WOW_PROJECT_ID then
      local classFile = game.classFilename
      if issecretvalue(classFile) or not classFile or classFile == "" then return false end
      icon:SetAtlas(GetClassAtlas(classFile))
    else
      local subIcon = game.subIcon
      if issecretvalue(subIcon) then return false end
      icon:SetTexCoord(0, 1, 0, 1)
      C_Texture.SetTitleIconTexture(icon, program, Enum.TitleIconVersion.Small, subIcon)
    end
    icon:SetDesaturated(false)
    icon:SetAlpha(1)
    return true
  end

  local function LayoutSocialFriendCard(row, icon)
    if InCombatLockdown() then
      local protected = row:IsProtected()
      if issecretvalue(protected) or protected then
        icon:SetAlpha(0)
        return
      end
    end

    local holder, friendName = row.TextHolder, row.FriendName
    local name, level, class, location = row.Name, row.Level, row.Class, row.Location
    local width, friendWidth, stateWidth = holder:GetWidth(), friendName:GetWidth(), row.StateDisplay:GetWidth()
    local hasCharacter = name:IsShown()
    local canLayout = not hasanysecretvalues(width, friendWidth, stateWidth, hasCharacter) and width > 0

    local gap = 7
    local nameWidth, levelWidth, classWidth
    if canLayout and hasCharacter then
      nameWidth = name:GetUnboundedStringWidth()
      levelWidth = level:GetUnboundedStringWidth()
      classWidth = class:GetUnboundedStringWidth()
      canLayout = not hasanysecretvalues(nameWidth, levelWidth, classWidth)
    end

    local showIcon = canLayout and SetSocialFriendIcon(row, icon)
    icon:SetShown(showIcon)
    -- Keep Blizzard's holder in place since it reserves room beside the invite button.
    row.GameIconHolder.Icon:SetShown(not showIcon)
    if not canLayout then return end

    local inset = showIcon and SOCIAL_FRIENDS_ICON_SIZE + SOCIAL_FRIENDS_ICON_GAP or 0
    width = width - inset
    local nameScale = 1.5 * SOCIAL_FRIENDS_TEXT_COMPENSATION
    local previousScale = friendName:GetTextScale()
    local maxNameWidth = math.max(1, width - stateWidth - gap)
    -- Blizzard measures the name at its current scale before placing the favorite star.
    if math.abs(nameScale - previousScale) > 0.001 then
      local scaledWidth = friendWidth * (nameScale / previousScale)
      friendName:SetTextScale(nameScale)
      friendName:SetWidth(math.max(1, math.min(scaledWidth, maxNameWidth)))
    elseif friendWidth > maxNameWidth then
      friendName:SetWidth(maxNameWidth)
    end
    friendName:ClearAllPoints()
    friendName:SetPoint("BOTTOMLEFT", holder, "LEFT", inset, 1)

    location:ClearAllPoints()
    if hasCharacter then
      -- Leave space for location even when the character or class name is long.
      local detailsWidth = math.max(1, width - 3 * gap)
      name:SetWidth(math.max(1, math.min(nameWidth, detailsWidth * 0.34)))
      name:ClearAllPoints()
      name:SetPoint("TOPLEFT", friendName, "BOTTOMLEFT", 0, -2)

      level:SetWidth(math.max(1, math.min(levelWidth, detailsWidth * 0.20)))
      level:ClearAllPoints()
      level:SetPoint("LEFT", name, "RIGHT", gap, 0)

      class:ClearAllPoints()
      class:SetWidth(math.max(1, math.min(classWidth, detailsWidth * 0.24)))
      class:SetPoint("LEFT", level, "RIGHT", gap, 0)

      location:SetPoint("TOPLEFT", class, "TOPRIGHT", gap, 0)
    else
      location:SetPoint("TOPLEFT", friendName, "BOTTOMLEFT", 0, -2)
    end
    location:SetPoint("RIGHT", holder)
  end

  local function SkinSocialFriendCard(row)
    if not row.FriendName then return end
    SkinFriendCard(row, row.Background)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(SOCIAL_FRIENDS_ICON_SIZE, SOCIAL_FRIENDS_ICON_SIZE)
    icon:SetPoint("RIGHT", row.FriendName, "LEFT", -SOCIAL_FRIENDS_ICON_GAP, 0)
    row.Name:SetTextScale(SOCIAL_FRIENDS_DETAIL_SCALE)
    row.Level:SetTextScale(SOCIAL_FRIENDS_DETAIL_SCALE)
    row.Class:SetTextScale(SOCIAL_FRIENDS_DETAIL_SCALE)
    row.Location:SetTextScale(SOCIAL_FRIENDS_DETAIL_SCALE)
    Skins.Hook(row, "LayoutScaledContent", function(card) LayoutSocialFriendCard(card, icon) end)
    LayoutSocialFriendCard(row, icon)
  end

  local function ScaleSocialFriendsList(scrollBox)
    -- Keep Blizzard's row extents and click scripts in their original layout.
    if not InCombatLockdown() then
      scrollBox:SetScale(SOCIAL_FRIENDS_SCALE)
      return
    end

    local pending = CreateFrame("Frame")
    pending:RegisterEvent("PLAYER_REGEN_ENABLED")
    pending:SetScript("OnEvent", function(self, event)
      self:UnregisterEvent(event)
      self:SetScript("OnEvent", nil)
      scrollBox:SetScale(SOCIAL_FRIENDS_SCALE)
    end)
  end

  local function ResizeSocialFilterControl(control, scale, registration)
    control:SetHeight(control:GetScaledDesiredDimension("height", 26, scale, registration))
  end

  Skins.Register("Blizzard_SocialUI", "SocialUIFrame", {
    prepareOnLoad = true,
    shell = Skins.Shell,
    install = function(frame)
      Skins.Apply(frame, socialLayout)

      local menu = frame.BattleNetBar.ControlsContainer.BattleNetMenuButton
      Skins.Button(menu)
      menu:SetSize(28, 28)
      menu.Icon:SetSize(16, 16)

      local list = frame.FriendsList
      if list then
        local filter = list.FilterBar
        Skins.Hide(list.TopDivider)
        Skins.Hide(list.BottomDivider)
        Skins.EditBox(filter.SearchBar)
        Skins.Dropdown(filter.SearchFilterDropdown)
        Skins.Button(list.ActionButton)
        local scale = TextSizeManager:GetScale()
        for _, control in ipairs({ filter.SearchBar, filter.SearchFilterDropdown }) do
          ResizeSocialFilterControl(control, scale, control)
          Skins.Hook(control, "OnTextScaleUpdated", ResizeSocialFilterControl)
        end
        ScaleSocialFriendsList(list.ScrollBox)
        Skins.ScrollRows(list.ScrollBox, SkinSocialFriendCard, nop)
      end
    end,
  })
end

if not ns.Client.IsForever then
  Skins.Register("Blizzard_SocialUI", "SocialUIFrame.IgnoreListFrame", {
    shell = Skins.Shell,
    install = function(frame)
      Skins.Button(frame.BlockButton)
      Skins.Button(frame.UnblockButton)
    end,
  })

  Skins.Register("Blizzard_SocialUI", "SocialUIFrame.BattleNetBroadcastFrame", {
    install = function(frame)
      Skins.Hide(frame.Border)
      Skins.Panel(frame)
      Skins.Font(frame.Title)
      Skins.EditBox(frame.EditBox)
      Skins.Button(frame.UpdateButton)
      Skins.Button(frame.CancelButton)
    end,
  })

  Skins.Register("Blizzard_SocialUI", "SocialUIFrame.BattleNetUnavailableNoticeFrame", {
    install = function(frame)
      Skins.Hide(frame.Border)
      Skins.Panel(frame)
      Skins.Font(frame.Header.HeaderText)
      Skins.Font(frame.Text)
    end,
  })
end
