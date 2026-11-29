local _, ns = ...
local Skins = ns.BlizzardSkins
local Options = ns.BlizzardSkinOptions
local Theme = ns.Theme
local mapSkin
local navArtwork = { "InsetBorderBottomLeft", "InsetBorderBottomRight", "InsetBorderBottom",
  "InsetBorderLeft", "InsetBorderRight" }
local navOverlayTileFileID = 516764 -- Interface\HelpFrame\CS_HelpTextures_Tile

local function HideButtonArt(button)
  Skins.Hide(button:GetNormalTexture())
  Skins.Hide(button:GetPushedTexture())
  Skins.Hide(button:GetDisabledTexture())
end

local function StripMapButton(button)
  HideButtonArt(button)
  for _, region in ipairs({ button:GetRegions() }) do
    if region:IsObjectType("Texture") then
      local atlas = region:GetAtlas()
      if not issecretvalue(atlas) and atlas == "MapCornerShadow-Right" then Skins.Hide(region) end
    end
  end
  Skins.Selection(button:GetHighlightTexture(), 0.12)
end

local function SkinMapButton(button, text, atlas)
  StripMapButton(button)
  Skins.Surface(button, true, false, true)
  if atlas then
    local icon = button:CreateTexture(nil, "OVERLAY")
    icon:SetAtlas(atlas, true)
    icon:SetPoint("CENTER")
    return
  end
  local glyph = button:CreateFontString(nil, "OVERLAY")
  glyph:SetPoint("CENTER")
  Skins.Font(glyph, "button")
  glyph:SetText(text)
end

local function PositionNavigation(frame, nav)
  if InCombatLockdown() then return end
  if ns.Client.IsForever and InputUtil.IsGamepadUIEnabled() then return end
  local protected, restricted = nav:IsProtected(), nav:IsAnchoringRestricted()
  if not canaccessallvalues(protected, restricted) or protected or restricted then return end
  local count = nav:GetNumPoints()
  if issecretvalue(count) then return end
  for i = 1, count do
    local point, relative, relativePoint, x, y = nav:GetPoint(i)
    if canaccessallvalues(point, relative, relativePoint, x, y) and relative == frame.TitleCanvasSpacerFrame then
      -- These are the vertical offsets Blizzard assigns in both map states.
      if (point == "TOPLEFT" and y == -25) or (point == "BOTTOMRIGHT" and y == 9) then
        nav:SetPoint(point, relative, relativePoint, x, y - 4)
      end
    end
  end
end

local function PaintNavigation(skin)
  local nav, plate = skin.nav, skin.crumbPlate
  if nav:IsForbidden() then return end
  local colors = Theme.GetColors()
  local last
  for _, button in ipairs(nav.navList) do
    if not skin.crumbs[button] then
      skin.crumbs[button] = true
      button:HookScript("OnClick", skin.queuePaint)
    end
    HideButtonArt(button)
    Skins.Hide(button.arrowUp)
    Skins.Hide(button.arrowDown)
    Skins.Selection(button:GetHighlightTexture(), 0.10)
    Skins.Selection(button.selected, 0.14)
    local label = button:GetFontString()
    if label then label:SetTextColor(unpack(colors.text)) end
    local shown = button:IsShown()
    if not issecretvalue(shown) and shown then last = button end
  end

  if not last then
    local overflow = nav.overflowButton
    local shown = overflow:IsShown()
    if not issecretvalue(shown) and shown then last = overflow end
  end
  plate:SetShown(last ~= nil)
  if not last then return end
  plate:ClearAllPoints()
  plate:SetPoint("TOPLEFT", nav, "TOPLEFT")
  plate:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT")
  plate:SetPoint("RIGHT", last, "RIGHT", 8, 0)
  plate:SetColorTexture(unpack(colors.control))
end

local function PaintMapTheme()
  Skins.RefreshQuestLogTheme()
  if not mapSkin then return end
  mapSkin.header:SetColorTexture(unpack(Theme.GetColors().control))
  mapSkin.queuePaint()
end

local function InstallMapSkin(frame)
  local border, nav = frame.BorderFrame, frame.NavBar
  local function StripMapArt()
    Skins.Chrome(border, true)
    Skins.Hide(border.PortraitContainer)
    for _, key in ipairs(navArtwork) do Skins.Hide(nav[key]) end
    -- The stock tile is anonymous. Identify it without hiding the whole overlay frame.
    for _, region in ipairs({ nav.overlay:GetRegions() }) do
      if region:IsObjectType("Texture") then
        local fileID = region:GetTextureFileID()
        if not issecretvalue(fileID) and fileID == navOverlayTileFileID then
          Skins.Hide(region)
        end
      end
    end
  end
  StripMapArt()
  Skins.Surface(frame, false, false, true)
  Skins.Font(border.TitleContainer.TitleText, "title")

  local header = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(25)

  local crumbPlate = nav:CreateTexture(nil, "BACKGROUND", nil, -6)
  local paintQueued, stripQueued
  local function QueueMapPaint()
    if paintQueued then return end
    paintQueued = true
    C_Timer.After(0, function()
      if not frame:IsForbidden() and not nav:IsForbidden() then
        if stripQueued then StripMapArt() end
        PositionNavigation(frame, nav)
        PaintNavigation(mapSkin)
      end
      paintQueued, stripQueued = false, false
    end)
  end
  mapSkin = {
    header = header, nav = nav, crumbPlate = crumbPlate,
    crumbs = setmetatable({}, { __mode = "k" }), queuePaint = QueueMapPaint,
  }
  local function QueueShellPaint()
    stripQueued = true
    QueueMapPaint()
  end
  frame:HookScript("OnShow", QueueShellPaint)
  frame:HookScript("OnSizeChanged", QueueMapPaint)
  hooksecurefunc("NavBar_AddButton", function(bar)
    if bar == nav then QueueMapPaint() end
  end)
  hooksecurefunc("NavBar_Reset", function(bar)
    if bar == nav then QueueMapPaint() end
  end)
  PaintMapTheme()

  SkinMapButton(border.CloseButton, "×")
  local buttons = border.MaximizeMinimizeFrame
  SkinMapButton(buttons.MaximizeButton, nil, "UI-QuestTrackerButton-Secondary-Expand")
  SkinMapButton(buttons.MinimizeButton, nil, "UI-QuestTrackerButton-Secondary-Collapse")
  if frame.SidePanelToggle then
    SkinMapButton(frame.SidePanelToggle.CloseButton, "‹")
    SkinMapButton(frame.SidePanelToggle.OpenButton, "›")
  end

  local controls = CreateFrame("Frame", nil, UIParent)
  controls:Hide()
  controls:SetAllPoints(frame)
  local strata, level = border:GetFrameStrata(), border:GetFrameLevel()
  if not issecretvalue(strata) then controls:SetFrameStrata(strata) end
  if not issecretvalue(level) then controls:SetFrameLevel(level) end
  ns.BlizzardWindowControls.Install(frame, nil, "WorldMapFrame", controls)
end

local function InstallWorldMap(frame)
  -- Load-on-demand can run inside the native map-opening path.
  C_Timer.After(0, function()
    if frame:IsForbidden() then return end
    if Options.IsEnabled("WorldMapFrame") then InstallMapSkin(frame) end
    if Options.IsEnabled("QuestMapFrame") then
      local questLog = frame.QuestLog
      if not questLog:IsForbidden() then Skins.InstallQuestLog(questLog) end
    end
  end)
end

Skins.Register("Blizzard_WorldMap", "WorldMapFrame", {
  relatedWindow = "QuestMapFrame",
  install = InstallWorldMap,
  onTheme = PaintMapTheme,
  installOnLoad = true,
  manageControls = false,
})
