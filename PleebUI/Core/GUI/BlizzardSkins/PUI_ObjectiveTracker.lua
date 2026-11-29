local _, ns = ...
local Skins, Theme, Pixel = ns.BlizzardSkins, ns.Theme, ns.Pixel

local tracker, backdrop
local modules = setmetatable({}, { __mode = "k" })
local headers = setmetatable({}, { __mode = "k" })
local styledText = setmetatable({}, { __mode = "k" })
local styledBlocks = setmetatable({}, { __mode = "k" })
local styledButtons = setmetatable({}, { __mode = "k" })
local styledBars = setmetatable({}, { __mode = "k" })
local pendingModules, pendingBlocks = {}, {}
local barArtwork = { "BorderLeft", "BorderMid", "BorderRight", "BarFrame", "BarFrame2", "BarFrame3" }

local function ApplyFont(text, role)
  if issecretvalue(text) or not text or styledText[text] then return end
  Theme.ApplyFont(text, role)
  styledText[text] = true
end

local function TintButton(button, color)
  for _, region in ipairs({ button:GetRegions() }) do
    if region:IsObjectType("Texture") then
      region:SetDesaturated(true)
      region:SetVertexColor(unpack(color))
    end
  end
end

local function ExpandHeaderHitRect(header)
  local button = header.MinimizeButton
  local restricted, protected = button:IsAnchoringRestricted(), button:IsProtected()
  if issecretvalue(restricted) or restricted or issecretvalue(protected) or protected then return end
  local width, height = header:GetSize()
  local buttonWidth, buttonHeight = button:GetSize()
  if not canaccessallvalues(width, height, buttonWidth, buttonHeight) then return end
  if width <= 0 or buttonWidth <= 0 then return end
  local reserved = buttonWidth
  local filter = header.FilterButton
  if filter then
    local shown = filter:IsShown()
    if issecretvalue(shown) then return end
    if shown then
      local filterWidth = filter:GetWidth()
      if issecretvalue(filterWidth) then return end
      reserved = reserved + filterWidth + 2
    end
  end
  local horizontal = math.max(0, width - reserved)
  local vertical = math.max(0, (height - buttonHeight) / 2)
  -- The native button handles clicks across the title.
  button:SetHitRectInsets(-horizontal, 0, -vertical, -vertical)
end

local function RefreshHeader(header, isMaster, repaint)
  if header:IsForbidden() then return end
  local divider = headers[header]
  local colors = Theme.GetColors()
  if not divider then
    for _, region in ipairs({ header:GetRegions() }) do
      if region:IsObjectType("Texture") then region:SetTexture("") end
    end
    ApplyFont(header.Text, "header")
    divider = tracker:CreateTexture(nil, "OVERLAY")
    divider:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 7, 0)
    divider:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -1, 0)
    headers[header] = divider
    repaint = true
  end
  local shown, alpha = header:IsVisible(), header:GetAlpha()
  if canaccessallvalues(shown, alpha) then divider:SetShown(shown and alpha > 0) end
  if repaint then
    Pixel.Height(divider, Theme.GetEdgeSize())
    divider:SetColorTexture(unpack(colors.accent))
    header.Text:SetTextColor(unpack(colors.accent))
    local button = header.MinimizeButton
    if isMaster then
      local collapsed = tracker:IsCollapsed()
      if not issecretvalue(collapsed) then
        local atlas = collapsed and "UI-QuestTrackerButton-Secondary-Expand" or "UI-QuestTrackerButton-Secondary-Collapse"
        button:GetNormalTexture():SetAtlas(atlas, true)
        button:GetPushedTexture():SetAtlas(atlas .. "-Pressed", true)
      end
    end
    TintButton(button, colors.accent)
    if header.FilterButton then TintButton(header.FilterButton, colors.text) end
  end
  ExpandHeaderHitRect(header)
end

local function SkinTrackerItem(button, icon)
  if styledButtons[button] or button:IsForbidden() then return end
  styledButtons[button] = true
  button:GetNormalTexture():SetTexture("")
  button:GetPushedTexture():SetTexture("")
  Skins.Selection(button:GetHighlightTexture(), 0.20)
  Skins.Icon(icon)
end

local function SkinTrackerBar(wrapper)
  local bar = wrapper.Bar
  if styledBars[bar] or bar:IsForbidden() then return end
  styledBars[bar] = true
  for _, key in ipairs(barArtwork) do
    local texture = bar[key]
    if texture then texture:SetTexture("") end
  end
  bar:SetStatusBarTexture(Theme.GetBarTexture())
  Skins.Surface(bar, true, false, true)
  ApplyFont(bar.Label, "body")
  ApplyFont(wrapper.Label, "body")
end

local function SkinTrackerBlock(block)
  if not styledBlocks[block] then
    for _, region in ipairs({ block:GetRegions() }) do
      if region:IsObjectType("FontString") then
        ApplyFont(region, "body")
      elseif region:IsObjectType("Texture") then
        region:SetTexture("")
      end
    end
    styledBlocks[block] = true
  end
  local lines = block.usedLines
  if not issecretvalue(lines) and lines then
    for _, line in pairs(lines) do
      if not issecretvalue(line) and not line:IsForbidden() then
        ApplyFont(line.Text, "body")
        ApplyFont(line.Dash, "body")
      end
    end
  end
  local regions = block.addedRegions
  if not issecretvalue(regions) and regions then
    for region in pairs(regions) do
      if not issecretvalue(region) and not region:IsForbidden() then
        local template, bar = region.template, region.Bar
        if not issecretvalue(template) and template == "QuestObjectiveItemButtonTemplate" then
          SkinTrackerItem(region, region.icon)
        elseif not issecretvalue(bar) and bar and bar:IsObjectType("StatusBar") then
          SkinTrackerBar(region)
        end
      end
    end
  end
  local spellButton = block.SpellButton
  if not issecretvalue(spellButton) and spellButton then SkinTrackerItem(spellButton, spellButton.Icon) end
end

local function RefreshBackdrop()
  local visible, alpha = tracker.Header:IsVisible(), tracker:GetEffectiveAlpha()
  if not canaccessallvalues(visible, alpha) then return end
  if not visible or alpha <= 0 then
    backdrop:Hide()
    return
  end
  local ordered = tracker.modules
  if issecretvalue(ordered) then return end
  for i = #ordered, 1, -1 do
    local module = ordered[i]
    if not issecretvalue(module) and not module:IsForbidden() then
      local shown = module:IsShown()
      if not issecretvalue(shown) and shown then
        backdrop:SetAlpha(alpha)
        backdrop:SetPoint("BOTTOM", module, "BOTTOM", 0, -5)
        backdrop:Show()
        return
      end
    end
  end
  backdrop:Hide()
end

local driver = CreateFrame("Frame")
local queued, masterDirty
local function FlushTrackerSkin()
  queued = false
  if tracker:IsForbidden() then return end
  RefreshBackdrop()
  if InCombatLockdown() then
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  RefreshHeader(tracker.Header, true, masterDirty)
  masterDirty = false
  for module, repaint in pairs(pendingModules) do
    pendingModules[module] = nil
    if not module:IsForbidden() then RefreshHeader(module.Header, false, repaint) end
  end
  for block, module in pairs(pendingBlocks) do
    pendingBlocks[block] = nil
    if not block:IsForbidden() then
      local owner = block.parentModule
      if not issecretvalue(owner) and owner == module then SkinTrackerBlock(block) end
    end
  end
end

local function QueueTrackerSkin()
  if queued then return end
  queued = true
  C_Timer.After(0, FlushTrackerSkin)
end

driver:SetScript("OnEvent", function(self, event)
  if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
  QueueTrackerSkin()
end)

local function ObserveTrackerModule(module)
  if modules[module] or module:IsForbidden() or not module.Header then return end
  modules[module] = true
  pendingModules[module] = true
  Skins.Hook(module, "Update", function()
    -- A module update runs inside the container's layout pass.
    pendingModules[module] = pendingModules[module] or false
    QueueTrackerSkin()
  end)
  Skins.Hook(module.Header, "SetCollapsed", function()
    pendingModules[module] = true
    QueueTrackerSkin()
  end)

  if module == ScenarioObjectiveTracker or module == UIWidgetObjectiveTracker then
    QueueTrackerSkin()
    return
  end
  Skins.Hook(module, "AddBlock", function(_, block)
    if issecretvalue(block) then return end
    pendingBlocks[block] = module
    QueueTrackerSkin()
  end)
  module:EnumerateActiveBlocks(function(block)
    if not issecretvalue(block) then pendingBlocks[block] = module end
  end)
  QueueTrackerSkin()
end

local function RefreshTrackerTheme()
  masterDirty = true
  for module in pairs(modules) do pendingModules[module] = true end
  QueueTrackerSkin()
end

Skins.Register("Blizzard_ObjectiveTracker", "ObjectiveTrackerFrame", {
  manageControls = false,
  installOnLoad = true,
  install = function(frame)
    tracker = frame
    backdrop = CreateFrame("Frame", nil, UIParent)
    backdrop:Hide()
    -- Quest icons sit to the left of the tracker, and item buttons can extend past its right edge.
    backdrop:SetPoint("TOPLEFT", frame, "TOPLEFT", -17, 2)
    backdrop:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 12, 2)
    local strata, level = frame:GetFrameStrata(), frame:GetFrameLevel()
    if not issecretvalue(strata) then backdrop:SetFrameStrata(strata) end
    if not issecretvalue(level) then backdrop:SetFrameLevel(math.max(0, level - 1)) end
    Skins.Surface(backdrop, false, false, true)
    Skins.Hide(frame.NineSlice)
    for _, region in ipairs({ frame:GetRegions() }) do
      if region:IsObjectType("Texture") then region:SetTexture("") end
    end
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED",
      "SCENARIO_UPDATE", "SCENARIO_CRITERIA_UPDATE", "TRACKED_ACHIEVEMENT_LIST_CHANGED",
      "TRACKED_RECIPE_UPDATE", "SUPER_TRACKING_CHANGED" }) do
      driver:RegisterEvent(event)
    end
    frame:HookScript("OnShow", QueueTrackerSkin)
    frame:HookScript("OnHide", QueueTrackerSkin)
    Skins.Hook(frame, "SetAlpha", QueueTrackerSkin)
    Skins.Hook(frame.Header, "SetCollapsed", function()
      masterDirty = true
      QueueTrackerSkin()
    end)
    Skins.Hook(frame, "AddModule", function(_, module)
      if not issecretvalue(module) and not modules[module] then
        C_Timer.After(0, function() ObserveTrackerModule(module) end)
      end
    end)
    for _, module in ipairs(frame.modules) do ObserveTrackerModule(module) end
    RefreshTrackerTheme()
  end,
  onTheme = RefreshTrackerTheme,
})
