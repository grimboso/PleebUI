local _, ns = ...
local Skins = ns.BlizzardSkins
local Theme = ns.Theme
local styledHeaders = setmetatable({}, { __mode = "k" })
local styledQuestText = setmetatable({}, { __mode = "k" })
local refreshDetailPalette

local layout = {
  Hide = { "Background", "VerticalSeparator", "QuestsFrame.ScrollFrame.BorderFrame", "QuestsFrame.ScrollFrame.Edge",
    "QuestsFrame.ScrollFrame.Background", "QuestsFrame.ScrollFrame.Center", "QuestsFrame.ScrollFrame.Contents.Separator",
    "QuestsFrame.CampaignOverview.BorderFrame", "DetailsFrame.BorderFrame",
    "MapLegend.BorderFrame", "MapLegend.ScrollFrame.Background", "MapLegend.ScrollFrame.Center",
    "EventsFrame.BorderFrame", "EventsFrame.ScrollBox.Background", "QuestSessionManagement.BG" },
  Font = { "MapLegend.TitleText", "EventsFrame.TitleText", "QuestSessionManagement.CommandText", "QuestSessionManagement.HelpText" },
}

local function SkinStoryHeader(header)
  Skins.Hide(header.Background)
  Skins.Hide(header.TopFiligree)
  Skins.Hide(header.Divider)
  Skins.Selection(header.HighlightTexture, 0.10)
  Skins.Surface(header, true, true, true)
  Skins.Font(header.Text, "header")
  local collapse = header.CollapseButton
  if collapse then
    Skins.Surface(collapse, true, false, true)
    Skins.Selection(collapse:GetHighlightTexture(), 0.10)
  end
end

local function SkinFlatControl(control)
  for _, key in ipairs({ "Left", "Middle", "Right" }) do Skins.Hide(control[key]) end
  Skins.Surface(control, true, false, true)
end

local function SkinQuestScrollbar(scrollbar)
  if not scrollbar then return end
  local track = scrollbar.Track
  local thumb = track.Thumb
  for _, region in ipairs({ track.Begin, track.Middle, track.End, thumb.Begin, thumb.Middle, thumb.End }) do
    Skins.Hide(region)
  end
  local fill = thumb:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOP", thumb, "TOP")
  fill:SetPoint("BOTTOM", thumb, "BOTTOM")
  fill:SetWidth(4)
  Skins.Selection(fill, 0.45)
end

local function SkinQuestAction(button)
  SkinFlatControl(button)
  for _, key in ipairs({ "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do Skins.Hide(button[key]) end
  Skins.Hide(button:GetNormalTexture())
  Skins.Selection(button:GetPushedTexture(), 0.18)
  Skins.Selection(button:GetHighlightTexture(), 0.12)
  -- Keep Blizzard's enabled and disabled label colors.
  Theme.ApplyFont(button:GetFontString(), "button")
end

local function PaintSectionHeader(header)
  if header:IsForbidden() then return end
  if header.ButtonText then
    Skins.Hide(header:GetNormalTexture())
    Skins.Selection(header:GetHighlightTexture(), 0.10)
  else
    Skins.Hide(header.Background)
    Skins.Selection(header.Highlight, 0.10)
    Skins.Selection(header.SelectedHighlight, 0.16)
  end
  if styledHeaders[header] then return end
  styledHeaders[header] = true
  Skins.Surface(header, true, true, true)
  Skins.Font(header.ButtonText or header.Text, "body")
end

local function ApplyQuestListFont(text)
  if styledQuestText[text] then return end
  styledQuestText[text] = true
  -- Quest difficulty and objective state supply their own text colors.
  Theme.ApplyFont(text, "body")
end

local function SkinEventList(events)
  Skins.StripRegions(events, nil, true)
  SkinQuestScrollbar(events.ScrollBar)

  local pending, queued = {}, false
  local function QueueEventRow(row)
    pending[row] = true
    if queued then return end
    queued = true
    C_Timer.After(0, function()
      queued = false
      for entry in pairs(pending) do
        pending[entry] = nil
        if not entry:IsForbidden() then
          if entry.Highlight then
            Skins.Selection(entry.Highlight, 0.10)
          elseif entry.Background and entry.Label then
            Skins.Hide(entry.Background)
            Skins.Surface(entry, true, true, true)
            Skins.Font(entry.Label, "body")
          end
        end
      end
    end)
  end
  local box = events.ScrollBox
  ScrollUtil.AddAcquiredFrameCallback(box, function(_, row) QueueEventRow(row) end, events)
  box:ForEachFrame(QueueEventRow)
end

local function InstallQuestDetailPalette(details)
  local contents = details.ScrollFrame.Contents
  local rewards = details.RewardsFrameContainer.RewardsFrame
  local previousColors = setmetatable({}, { __mode = "k" })
  local headers = { QuestInfoTitleHeader, QuestInfoDescriptionHeader, QuestInfoObjectivesHeader }
  local body = { QuestInfoDescriptionText, QuestInfoObjectivesText, QuestInfoGroupSize,
    QuestInfoTimerText, QuestInfoQuestType, QuestInfoSpellObjectiveLearnLabel }
  local completed = { QUEST_OBJECTIVE_COMPLETED_FONT_COLOR:GetRGB() }
  local completedOnDark = { QUEST_OBJECTIVE_COMPLETED_FONT_COLOR_DARK_BACKGROUND:GetRGB() }
  completed[4], completedOnDark[4] = 1, 1

  local function ColorMatches(r, g, b, a, color)
    return math.abs(r - color[1]) < 0.005 and math.abs(g - color[2]) < 0.005
      and math.abs(b - color[3]) < 0.005 and math.abs(a - color[4]) < 0.005
  end

  local function TintSharedText(text, color, preserveCompletion)
    local r, g, b, a = text:GetTextColor()
    if not canaccessallvalues(r, g, b, a) or not r then return end
    local previous = previousColors[text]
    if not previous or not ColorMatches(r, g, b, a, previous.applied) then
      previous = { original = { r, g, b, a } }
      previousColors[text] = previous
    end
    if preserveCompletion then
      local nr, ng, nb, na = unpack(previous.original)
      if ColorMatches(nr, ng, nb, na, completed) or ColorMatches(nr, ng, nb, na, completedOnDark) then
        color = completedOnDark
      end
    end
    previous.applied = { unpack(color) }
    text:SetTextColor(unpack(color))
  end

  local function IsMapDetailText(text)
    local parent = text:GetParent()
    if issecretvalue(parent) then return end
    if parent == contents then return true end
    if parent == QuestInfoObjectivesFrame then
      local owner = parent:GetParent()
      return not issecretvalue(owner) and owner == contents
    end
    return false
  end

  local queued
  local function QueuePalette()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
      queued = false
      if details:IsForbidden() then return end
      local colors = Theme.GetColors()
      -- QuestInfo reuses its FontStrings in other panels. Release our tint when they move.
      for text, previous in pairs(previousColors) do
        if IsMapDetailText(text) == false then
          local r, g, b, a = text:GetTextColor()
          if canaccessallvalues(r, g, b, a) and r and ColorMatches(r, g, b, a, previous.applied) then
            text:SetTextColor(unpack(previous.original))
          end
          previousColors[text] = nil
        end
      end
      local visible = details:IsVisible()
      if issecretvalue(visible) or not visible then return end
      for _, text in ipairs(headers) do
        if IsMapDetailText(text) then TintSharedText(text, colors.accent) end
      end
      for _, text in ipairs(body) do
        if IsMapDetailText(text) then TintSharedText(text, colors.text) end
      end
      local objectivesParent = QuestInfoObjectivesFrame:GetParent()
      if not issecretvalue(objectivesParent) and objectivesParent == contents then
        for _, text in ipairs(QuestInfoObjectivesFrame.Objectives) do
          TintSharedText(text, colors.text, true)
        end
      end
    end)
  end

  hooksecurefunc("QuestInfo_Display", function(_, parent)
    if issecretvalue(parent) then return end
    if parent == contents or parent == rewards or next(previousColors) then QueuePalette() end
  end)
  CVarCallbackRegistry:RegisterCallback("questTextContrast", QueuePalette, details)
  Skins.Font(rewards.Label, "header")
  return QueuePalette
end

local function OffsetSideTab(tab, x, y)
  local restricted, protected = tab:IsAnchoringRestricted(), tab:IsProtected()
  if not canaccessallvalues(restricted, protected) or restricted or protected then return end
  local point, relative, relativePoint, offsetX, offsetY = tab:GetPoint(1)
  if not canaccessallvalues(point, relative, relativePoint, offsetX, offsetY) or not point then return end
  tab:SetPoint(point, relative, relativePoint, offsetX + x, offsetY + y)
  return true
end

function Skins.RefreshQuestLogTheme()
  if refreshDetailPalette then refreshDetailPalette() end
end

function Skins.InstallQuestLog(frame)
  Skins.Apply(frame, layout)
  local quests = frame.QuestsFrame
  local scroll = quests.ScrollFrame
  local search = scroll.SearchBox
  SkinFlatControl(search)
  Skins.Font(search)
  Skins.Font(search.Instructions)
  if QuestLogCount then SkinFlatControl(QuestLogCount) end

  Skins.Surface(frame, false, true, true)
  SkinStoryHeader(scroll.Contents.StoryHeader)
  SkinQuestScrollbar(scroll.ScrollBar)
  SkinQuestScrollbar(quests.CampaignOverview.ScrollFrame.ScrollBar)
  SkinQuestScrollbar(frame.MapLegend.ScrollFrame.ScrollBar)

  local details = quests.DetailsFrame
  Skins.Panel(details, true)
  Skins.Hide(details.SealMaterialBG)
  Skins.StripRegions(details.BackFrame, nil, true)
  local rewards = details.RewardsFrameContainer
  Skins.Chrome(rewards.RewardsFrame, true)
  Skins.Hide(rewards.RewardsFrame.Top)
  Skins.Hide(rewards.RewardsFrame.Bottom)
  Skins.Surface(rewards, true, true, true)
  SkinQuestAction(details.BackFrame.BackButton)
  SkinQuestAction(details.AbandonButton)
  SkinQuestAction(details.ShareButton)
  SkinQuestAction(details.TrackButton)
  SkinQuestScrollbar(details.ScrollFrame.ScrollBar)
  refreshDetailPalette = InstallQuestDetailPalette(details)
  refreshDetailPalette()

  local sideTabs = { frame.QuestsTab, frame.EventsTab, frame.MapLegendTab }
  for _, tab in ipairs(sideTabs) do
    local surface
    if ns.Client.IsForever then
      -- The gamepad UI discovers frames created under the open map during CreateFrame.
      surface = CreateFrame("Frame")
      surface:SetParent(tab)
    else
      surface = CreateFrame("Frame", nil, tab)
    end
    local level = tab:GetFrameLevel()
    if not issecretvalue(level) then surface:SetFrameLevel(math.max(0, level - 1)) end
    Skins.SideTab(tab, surface)
  end
  local function PositionSideTabs()
    if InCombatLockdown() or frame:IsForbidden() or not next(sideTabs) then return end
    if ns.Client.IsForever and InputUtil.IsGamepadUIEnabled() then return end
    local right, iconLeft = frame:GetRight(), frame.QuestsTab.Icon:GetLeft()
    if not canaccessallvalues(right, iconLeft) or not right or not iconLeft then return end
    for index, tab in pairs(sideTabs) do
      if index == 1 then
        if OffsetSideTab(tab, right - iconLeft + 1, 0) then sideTabs[index] = nil end
      elseif OffsetSideTab(tab, 0, 8) then
        sideTabs[index] = nil
      end
    end
  end
  frame:HookScript("OnShow", function() C_Timer.After(0, PositionSideTabs) end)
  PositionSideTabs()
  if frame.EventsFrame then SkinEventList(frame.EventsFrame) end

  local divider = scroll.Contents:CreateTexture(nil, "OVERLAY")
  ns.Pixel.Height(divider, Theme.GetEdgeSize())
  Skins.Selection(divider, 0.16)
  divider:Hide()
  local paintQueued = false
  local function QueueQuestListPaint()
    if paintQueued then return end
    paintQueued = true
    -- Blizzard repopulates the quest list pools during its refresh.
    C_Timer.After(0, function()
      paintQueued = false
      if frame:IsForbidden() then return end
      local visible = frame:IsVisible()
      if issecretvalue(visible) or not visible then return end
      for _, pool in ipairs({ scroll.campaignHeaderFramePool, scroll.campaignHeaderMinimalFramePool }) do
        for header in pool:EnumerateActive() do PaintSectionHeader(header) end
      end
      local first, top
      for header in scroll.headerFramePool:EnumerateActive() do
        if not header:IsForbidden() then
          PaintSectionHeader(header)
          local y = header:GetTop()
          if not issecretvalue(y) and y and (not top or y > top) then
            first, top = header, y
          end
        end
      end
      divider:SetShown(first ~= nil)
      if first then
        divider:SetPoint("BOTTOMLEFT", first, "TOPLEFT", 0, 8)
        divider:SetPoint("BOTTOMRIGHT", first, "TOPRIGHT", 0, 8)
      end
      for title in scroll.titleFramePool:EnumerateActive() do
        if not title:IsForbidden() then
          ApplyQuestListFont(title.Text)
          if title.TagText then ApplyQuestListFont(title.TagText) end
        end
      end
      for objective in scroll.objectiveFramePool:EnumerateActive() do
        if not objective:IsForbidden() then
          ApplyQuestListFont(objective.Dash)
          ApplyQuestListFont(objective.Text)
        end
      end
    end)
  end
  hooksecurefunc("QuestLogQuests_Update", QueueQuestListPaint)
  QueueQuestListPaint()
end
