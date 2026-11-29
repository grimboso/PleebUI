local _, ns = ...
local Skins = ns.BlizzardSkins
local isForever = ns.Client.IsForever

local function RepaintGossipRow(row)
  if not isForever then
    local text = row.GreetingText or (row:IsObjectType("Button") and row:GetFontString())
    if not text then return end
  end
  if row:IsObjectType("Button") then
    row.Icon:ClearAllPoints()
    row.Icon:SetPoint("LEFT", row, "LEFT", 3, 0)
    if isForever then return end
    local textHeight, iconHeight = row:GetTextHeight(), row.Icon:GetHeight()
    if not issecretvalue(textHeight) and not issecretvalue(iconHeight) then
      row:SetHeight(math.max(textHeight, iconHeight) + 10)
    end
  end
end

local function InstallGossipRow(row)
  if isForever and (row:IsForbidden() or not row:IsObjectType("Button")) then return end
  RepaintGossipRow(row)
  if row:IsObjectType("Button") then
    local highlight = row:GetHighlightTexture()
    highlight:SetColorTexture(1, 1, 1, 0.08)
    highlight:SetAllPoints(row)
    if not isForever then Skins.Hook(row, "Resize", RepaintGossipRow) end
  end
end

local function RefreshGossipLayout(frame)
  local scrollBox = frame.GreetingPanel.ScrollBox
  scrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
  Skins.ScrollRows(scrollBox, InstallGossipRow, RepaintGossipRow)
end

local function ConfigureGossipLayout(frame)
  local view = frame.GreetingPanel.ScrollBox:GetView()
  view:SetPadding(4, 4, 0, 0, 4)
  -- Blizzard measures hidden template instances, separate from the visible rows.
  view:SetElementExtentCalculator(function(_, elementData)
    local greeting = elementData.greetingTextFrame
    if greeting then
      greeting.GreetingText:SetText(elementData.text)
      RepaintGossipRow(greeting)
      local height = greeting.GreetingText:GetHeight()
      if issecretvalue(height) then return height end
      return height + 10
    end
    local button = elementData.titleOptionButton or elementData.availableQuestButton or elementData.activeQuestButton
    if button then
      button:Setup(elementData.info)
      RepaintGossipRow(button)
      return button:GetHeight()
    end
    return 16
  end)
  RefreshGossipLayout(frame)
end

Skins.Register("Blizzard_UIPanels_Game", "GossipFrame", {
  install = function(frame)
    Skins.Shell(frame)
    frame.Background:SetAlpha(1)
    Skins.Button(frame.GreetingPanel.GoodbyeButton, true)
    Skins.ScrollBar(frame.GreetingPanel.ScrollBar)
    if isForever then
      -- Measuring quest rows calls into Blizzard's shared quest cache.
      Skins.ScrollRows(frame.GreetingPanel.ScrollBox, InstallGossipRow, false)
      return
    end
    Skins.Hook(frame, "UpdateScrollBox", ConfigureGossipLayout)
    Skins.Hook(frame, "UpdateTheme", RefreshGossipLayout)
    EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", function()
      if frame:IsShown() then RefreshGossipLayout(frame) end
    end, frame)
    ConfigureGossipLayout(frame)
  end,
  onShow = not isForever and RefreshGossipLayout or nil,
  onTheme = not isForever and RefreshGossipLayout or nil,
})
