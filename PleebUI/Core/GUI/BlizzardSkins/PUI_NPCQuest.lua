local _, ns = ...
local Skins = ns.BlizzardSkins
local greetingButtons = setmetatable({}, { __mode = "k" })

local function RefreshQuestGreeting()
  for button in QuestFrameGreetingPanel.titleButtonPool:EnumerateActive() do
    if not greetingButtons[button] then
      greetingButtons[button] = true
      local highlight = button:GetHighlightTexture()
      highlight:SetColorTexture(1, 1, 1, 0.08)
      highlight:SetAllPoints(button)
    end
    button.Icon:ClearAllPoints()
    button.Icon:SetPoint("LEFT", button, "LEFT", 3, 0)
    local textHeight, iconHeight = button:GetTextHeight(), button.Icon:GetHeight()
    if not issecretvalue(textHeight) and not issecretvalue(iconHeight) then
      button:SetHeight(math.max(textHeight + 2, iconHeight))
    end
  end
end

local function RefreshGreetingContrast(material, useLightText)
  QuestFrame_SetMaterial(QuestFrameGreetingPanel, material)
  QuestFrame_SetTextColor(GreetingText, material)
  QuestFrame_SetTitleTextColor(CurrentQuestsText, material)
  QuestFrame_SetTitleTextColor(AvailableQuestsText, material)
  for button in QuestFrameGreetingPanel.titleButtonPool:EnumerateActive() do
    local text = button:GetFontString()
    text:SetFixedColor(useLightText)
    if useLightText then
      QuestFrame_SetTextColor(text, material)
    else
      local font = button:GetNormalFontObject()
      if font then text:SetTextColor(font:GetTextColor()) end
    end
  end
  RefreshQuestGreeting()
end

local function RefreshProgressContrast(material, isDefaultMaterial)
  local panel = QuestFrameProgressPanel
  QuestFrame_SetMaterial(panel, material)
  if isDefaultMaterial then
    local questID = GetQuestID()
    if not issecretvalue(questID) and questID then
      local theme = C_QuestLog.GetQuestDetailsTheme(questID)
      if not issecretvalue(theme) and theme then
        local background = theme.background
        if not issecretvalue(background) and background then panel.Bg:SetAtlas(background, true) end
      end
    end
  end
  QuestFrame_SetTitleTextColor(QuestProgressTitleText, material)
  QuestFrame_SetTextColor(QuestProgressText, material)
  QuestFrame_SetTitleTextColor(QuestProgressRequiredItemsText, material)
end

local function MatchesTextColor(r, g, b, color)
  local cr, cg, cb = color:GetRGB()
  local tolerance = 1 / 255
  return math.abs(r - cr) < tolerance and math.abs(g - cg) < tolerance and math.abs(b - cb) < tolerance
end

local function RefreshObjectiveContrast(useLightText)
  local completed = QUEST_OBJECTIVE_COMPLETED_FONT_COLOR
  local completedOnDark = QUEST_OBJECTIVE_COMPLETED_FONT_COLOR_DARK_BACKGROUND
  local completedColor = useLightText and completedOnDark or completed
  local normalColor = GetMaterialTextColors(useLightText and "Stone" or "Default")
  for _, objective in ipairs(QuestInfoObjectivesFrame.Objectives) do
    local shown = objective:IsShown()
    if not issecretvalue(shown) and shown then
      local r, g, b = objective:GetTextColor()
      if not issecretvalue(r) and not issecretvalue(g) and not issecretvalue(b) and r then
        if MatchesTextColor(r, g, b, completed) or MatchesTextColor(r, g, b, completedOnDark) then
          objective:SetTextColor(completedColor:GetRGB())
        else
          objective:SetTextColor(normalColor[1], normalColor[2], normalColor[3])
        end
      end
    end
  end
  local typeShown = QuestInfoQuestType:IsShown()
  if not issecretvalue(typeShown) and typeShown then
    QuestInfoQuestType:SetTextColor(normalColor[1], normalColor[2], normalColor[3])
  end
end

local function RefreshQuestAccessibility()
  if not QuestFrame:IsShown() then return end
  local material, isDefaultMaterial = QuestFrame_GetMaterial()
  local useLightText = QuestTextContrast.UseLightText()
  if QuestFrameGreetingPanel:IsShown() then
    RefreshGreetingContrast(material, useLightText)
    return
  end
  if QuestFrameProgressPanel:IsShown() then
    RefreshProgressContrast(material, isDefaultMaterial)
    return
  end

  local questLog = QuestInfoFrame.questLog
  if issecretvalue(questLog) or questLog then return end
  for _, panel in ipairs({ QuestFrameDetailPanel, QuestFrameRewardPanel }) do
    if panel:IsShown() then QuestFrame_SetMaterial(panel, material) end
  end
  for _, text in ipairs({ QuestInfoTitleHeader, QuestInfoDescriptionHeader,
    QuestInfoObjectivesHeader, QuestInfoRewardsFrame.Header }) do
    QuestFrame_SetTitleTextColor(text, material)
  end
  for _, text in ipairs({ QuestInfoDescriptionText, QuestInfoObjectivesText, QuestInfoGroupSize,
    QuestInfoRewardText, QuestInfoTimerText, QuestInfoSpellObjectiveLearnLabel,
    QuestInfoRewardsFrame.ItemChooseText, QuestInfoRewardsFrame.ItemReceiveText,
    QuestInfoRewardsFrame.PlayerTitleText, QuestInfoRewardsFrame.QuestSessionBonusReward,
    QuestInfoRewardsFrame.XPFrame.ReceiveText }) do
    QuestFrame_SetTextColor(text, material)
  end
  for text in QuestInfoRewardsFrame.spellHeaderPool:EnumerateActive() do
    QuestFrame_SetTextColor(text, material)
  end
  RefreshObjectiveContrast(useLightText)
end

Skins.Register("Blizzard_UIPanels_Game", "QuestFrame", {
  shell = Skins.Shell,
  install = function(frame)
    QuestFramePortrait:ClearAllPoints()
    QuestFramePortrait:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    QuestFramePortrait:SetSize(36, 36)
    for _, button in ipairs({ QuestFrameAcceptButton, QuestFrameDeclineButton,
      QuestFrameCompleteButton, QuestFrameCompleteQuestButton, QuestFrameGoodbyeButton,
      QuestFrameGreetingGoodbyeButton }) do Skins.Button(button, true) end
    for _, scroll in ipairs({ QuestDetailScrollFrame, QuestProgressScrollFrame,
      QuestRewardScrollFrame, QuestGreetingScrollFrame }) do Skins.ScrollBar(scroll.ScrollBar) end
    Skins.Hide(QuestGreetingFrameHorizontalBreak)
    RefreshQuestGreeting()
    Skins.Hook(_G, "QuestFrameGreetingPanel_OnShow", RefreshQuestGreeting)
    CVarCallbackRegistry:RegisterCallback("questTextContrast", RefreshQuestAccessibility, frame)
    EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", RefreshQuestAccessibility, frame)
  end,
  onShow = RefreshQuestGreeting,
  onTheme = RefreshQuestAccessibility,
})
