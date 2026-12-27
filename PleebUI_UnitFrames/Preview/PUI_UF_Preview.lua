local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local P = ns.Pleebug:DropIn({})
local _G = _G
local CreateFrame = _G.CreateFrame
local C_Timer = _G.C_Timer
local ipairs = _G.ipairs
local math_max = _G.math.max
local math_min = _G.math.min
local pairs = _G.pairs
local Theme = ns.Theme
local Shared = ns.UFPreviewShared
local AURA_MANAGER_UNITS = Shared.AURA_MANAGER_UNITS
local UNIT_FRAME_PREVIEW_CLASS_TOKENS = Shared.UNIT_FRAME_PREVIEW_CLASS_TOKENS
local StopAuraPreviewDrag = Shared.StopAuraPreviewDrag
local SyncAuraPreviewControls = Shared.SyncAuraPreviewControls
local BuildAuraPreviewDisplay = Shared.BuildAuraPreviewDisplay
local BuildPartyAuraPreviewPositions = Shared.BuildPartyAuraPreviewPositions
local BuildRaidAuraPreviewPositions = Shared.BuildRaidAuraPreviewPositions
local CopyPreviewPath = Shared.CopyPreviewPath
local BeginAuraPreviewIconPool = Shared.BeginAuraPreviewIconPool
local GetAuraManagerPathSelection = Shared.GetAuraManagerPathSelection
local GetAuraManagerPreviewContext = Shared.GetAuraManagerPreviewContext
local BeginAuraPreviewFramePool = Shared.BeginAuraPreviewFramePool
local GetPreviewScale = Shared.GetPreviewScale
local BuildAuraPreviewFrame = Shared.BuildAuraPreviewFrame
local CopyAuraPreviewContext = Shared.CopyAuraPreviewContext
local RenderInlineGroupedPreview = Shared.RenderInlineGroupedPreview
local BeginUnitFrameOverviewCardPool = Shared.BeginUnitFrameOverviewCardPool
local HideAuraManagerPreviewControls = Shared.HideAuraManagerPreviewControls
local RenderUnitFrameOverviewGallery = Shared.RenderUnitFrameOverviewGallery
local BeginAuraPreviewDisplayPool = Shared.BeginAuraPreviewDisplayPool
local ApplyAuraManagerPreviewSelection = Shared.ApplyAuraManagerPreviewSelection
local UpdateUnitFramePreviewMode = Shared.UpdateUnitFramePreviewMode
local StopDispelPreviewCycle = Shared.StopDispelPreviewCycle
local StartDispelPreviewCycle = Shared.StartDispelPreviewCycle
local RenderCastbarSettingsPreview = Shared.RenderCastbarSettingsPreview
local EnsureAuraManagerPreviewControls = Shared.EnsureAuraManagerPreviewControls
local SyncPreviewPan = Shared.SyncPreviewPan
local Preview = ns.UFPreview

local RenderAuraManagerPreview

RenderAuraManagerPreview = function(box, addon, path)
  StopDispelPreviewCycle(box)
  box.__puiDispelPreviewEntries = nil

  local samples = box.__puiSettingsCastbarSamples
  if samples then
    for _, bar in pairs(samples) do
      bar:Hide()
    end
  end

  BeginAuraPreviewFramePool(box)
  BeginAuraPreviewIconPool(box)
  BeginAuraPreviewDisplayPool(box)
  BeginUnitFrameOverviewCardPool(box)

  box.__puiAuraPreviewAddon = addon
  box.__puiAuraPreviewPath = CopyPreviewPath(path)
  box.__puiAuraPreviewDisplays = {}

  if UpdateUnitFramePreviewMode(box, path) then
    box.__puiAuraPreviewContext = nil
    box.__puiAuraPreviewSelectedID = nil
    HideAuraManagerPreviewControls(box)
    RenderUnitFrameOverviewGallery(box, addon)
    return
  end

  local context = GetAuraManagerPreviewContext(path)

  context.box = box
  context.addon = addon
  context.supportsAuraManager = AURA_MANAGER_UNITS[context.unitKey] == true
    and not context.dispelPreview
  context.allowDrag = context.supportsAuraManager

  box.__puiAuraPreviewContext = context
  box.__puiAuraPreviewSelectedID = context.selectedID

  if RenderCastbarSettingsPreview(box, context) then
    box:SetTitle("Cast-bar preview")
    box:SetDescription("A static cast sample with a long spell name and target. Enable the cast bar to see it here.")
    HideAuraManagerPreviewControls(box)
    return
  end

  SyncAuraPreviewControls(box, context)

  local renderContext = context

  if context.grouped and not context.partyPetPreview then
    renderContext = RenderInlineGroupedPreview(box, addon, context)
  else
    BuildAuraPreviewFrame(box, box.__puiPreviewStage, context)
    box.__puiPreviewContentWidth = context.rawWidth * context.scale
    box.__puiPreviewContentHeight = context.rawHeight * context.scale

    for index, display in ipairs(ns.UFAuraFilters.GetSortedDisplays(context.displays)) do
      local previewDisplay = BuildAuraPreviewDisplay(box, context, display, index)
      if previewDisplay then
        box.__puiAuraPreviewDisplays[#box.__puiAuraPreviewDisplays + 1] = previewDisplay
      end
    end
  end

  box.__puiAuraPreviewContext = renderContext
  SyncPreviewPan(box, context)

  ApplyAuraManagerPreviewSelection(box, renderContext.selectedID)

  if context.dispelPreview then
    StartDispelPreviewCycle(box)
  end
end

function Preview.HandleUnitFrameOptionsPathChanged(addon, _optionsFrame, shell, path)
  if not Preview.IsUnitFramesOptionsPath(path) then
    return
  end

  local context = GetAuraManagerPreviewContext(path)
  local selectedID = GetAuraManagerPathSelection(path)

  if selectedID and context.displays[selectedID] then
    context.selectionDB.selectedCustomDisplayID = selectedID
  end

  local box = shell and shell.__puiAuraManagerPreviewBox
  if not (box and box:GetParent() == shell.previewHost) then
    return
  end

  RenderAuraManagerPreview(box, addon, path)
end

function Preview.RefreshAuraManagerPreview()
  if Preview.__puiAuraManagerRefreshQueued then
    return
  end

  Preview.__puiAuraManagerRefreshQueued = true

  C_Timer.After(0, function()
    Preview.__puiAuraManagerRefreshQueued = nil

    local optionsFrame = ns.Addon._OptionsWindow
    local shell = optionsFrame and optionsFrame.__puiPageShell
    local box = shell and shell.__puiAuraManagerPreviewBox

    if not (optionsFrame and optionsFrame:IsShown()
      and box
      and box:GetParent() == shell.previewHost
      and shell.previewDock:IsShown())
    then
      return
    end

    local path = ns._PUIActiveOptionsPath
    if not Preview.IsUnitFramesOptionsPath(path) then
      path = box.__puiAuraPreviewPath
    end

    if Preview.IsUnitFramesOptionsPath(path) then
      RenderAuraManagerPreview(box, box.__puiAuraPreviewAddon, path)
    end
  end)
end

function Preview.RegisterAuraManagerDisplayCreator(callback)
  Preview.AuraManagerDisplayCreator = callback
end

function Preview.RegisterAuraManagerVisibilityCommitter(callback)
  Preview.AuraManagerVisibilityCommitter = callback
end

function Preview.RegisterAuraManagerPositionCommitter(callback)
  Preview.AuraManagerPositionCommitter = callback
end

function Preview.BuildUnitFramePreview(addon, optionsFrame, shell, path)
  local previewHost = shell.previewHost
  local box = shell.__puiAuraManagerPreviewBox

  if box then
    if box:GetParent() ~= previewHost then
      box:SetParent(previewHost)
    end
  else
    box = ns.PreviewBox.Create(previewHost)
    box.description:SetMaxLines(2)
    box.__puiPreviewStage = CreateFrame("Frame", nil, box:GetCanvas())
    box.__puiPreviewStage:SetAllPoints(box:GetCanvas())
    shell.__puiAuraManagerPreviewBox = box
  end

  local boxLevel = previewHost:GetFrameLevel() + 1
  local canvas = box:GetCanvas()

  box:SetFrameStrata(previewHost:GetFrameStrata())
  box:SetFrameLevel(boxLevel)

  if box._puiBg then
    box._puiBg:SetFrameStrata(box:GetFrameStrata())
    box._puiBg:SetFrameLevel(math_max(0, boxLevel - 1))
  end

  box:ClearAllPoints()
  box:SetAllPoints(previewHost)
  UpdateUnitFramePreviewMode(box, path)

  canvas:SetFrameStrata(box:GetFrameStrata())
  canvas:SetFrameLevel(boxLevel + 1)
  box.__puiPreviewStage:SetFrameLevel(boxLevel + 1)

  if canvas._puiBg then
    canvas._puiBg:SetFrameStrata(canvas:GetFrameStrata())
    canvas._puiBg:SetFrameLevel(boxLevel)
  end

  canvas:SetClipsChildren(true)
  box:Show()

  EnsureAuraManagerPreviewControls(box)

  box.__puiAuraPreviewOptionsFrame = optionsFrame
  RenderAuraManagerPreview(box, addon, path)

  return true
end

function Preview.BuildInstallerPreview(host, owner, path)
  local box = owner.installerBox
  if not box then
    box = CreateFrame("Frame", nil, host)
    box.canvas = CreateFrame("Frame", nil, box)
    box.canvas:SetAllPoints(box)
    box.canvas:SetClipsChildren(true)
    function box:GetCanvas() return self.canvas end
    box.__puiPreviewStage = box.canvas
    owner.installerBox = box
  end
  box:SetParent(host)
  box:ClearAllPoints()
  box:SetAllPoints(host)
  box:SetFrameStrata(host:GetFrameStrata())
  box:SetFrameLevel(host:GetFrameLevel() + 1)
  box.canvas:SetFrameLevel(box:GetFrameLevel() + 1)
  box:Show()
  BeginAuraPreviewFramePool(box)
  BeginAuraPreviewIconPool(box)

  local context = GetAuraManagerPreviewContext(path)
  context.installer = true
  context.selectedID = GetAuraManagerPathSelection(path)
  if context.selectedID then
    context.auraDB = CopyTable(context.auraDB)
    context.auraDB.enabled = true
    context.displays = context.auraDB.customDisplays
    context.displays[context.selectedID].enabled = true
  end
  context.supportsAuraManager = false
  context.allowDrag = false
  local width, height = ns.UFStyle.ResolveFrameSize(context.frameDB)
  local canvas = box:GetCanvas()
  local availableWidth = math_max(1, canvas:GetWidth() - 32)
  local availableHeight = math_max(1, canvas:GetHeight() - 80)
  local scale = math_min(GetPreviewScale(1), availableWidth / math_max(40, width), availableHeight / math_max(12, height))
  local positions
  if context.grouped then
    local dimensions
    if context.unitKey == "raid" then
      dimensions = { BuildRaidAuraPreviewPositions(box, context.frameDB, 2, 3, scale) }
    else
      dimensions = { BuildPartyAuraPreviewPositions(box, context.frameDB, 3, scale) }
    end
    scale = scale * math_min(1, availableWidth / dimensions[4], availableHeight / dimensions[5])
    if context.unitKey == "raid" then
      positions = BuildRaidAuraPreviewPositions(box, context.frameDB, 2, 3, scale)
    else
      positions = BuildPartyAuraPreviewPositions(box, context.frameDB, 3, scale)
    end
  else
    positions = { {} }
  end
  context.previewZoom = scale * Theme.GetOptionsUIScale()
  for index, position in ipairs(positions) do
    local sample = CopyAuraPreviewContext(context)
    sample.previewX, sample.previewY = position.x, position.y
    sample.previewName = context.grouped and ("Member " .. index) or "Sample unit"
    sample.previewHealth = 73 - (index - 1) * 7
    if context.grouped then sample.previewClassToken = UNIT_FRAME_PREVIEW_CLASS_TOKENS[index] end
    BuildAuraPreviewFrame(box, canvas, sample)
    if context.selectedID then
      local display = context.displays[context.selectedID]
      if display then BuildAuraPreviewDisplay(box, sample, display, index) end
    end
  end
  return box
end

function Preview.PLAYER_REGEN_DISABLED()
  local optionsFrame = ns.Addon._OptionsWindow
  local shell = optionsFrame and optionsFrame.__puiPageShell
  local box = shell and shell.__puiAuraManagerPreviewBox

  if box and box.__puiAuraPreviewDragState then
    StopAuraPreviewDrag(box.__puiAuraPreviewDragState.previewDisplay.control, false)
  end
end
RenderAuraManagerPreview = P:Def("RenderAuraManagerPreview", RenderAuraManagerPreview)
Preview.HandleUnitFrameOptionsPathChanged = P:Def("Preview:HandleUnitFrameOptionsPathChanged", Preview.HandleUnitFrameOptionsPathChanged)
Preview.RefreshAuraManagerPreview = P:Def("Preview:RefreshAuraManagerPreview", Preview.RefreshAuraManagerPreview)
Preview.RegisterAuraManagerDisplayCreator = P:Def("Preview:RegisterAuraManagerDisplayCreator", Preview.RegisterAuraManagerDisplayCreator)
Preview.RegisterAuraManagerVisibilityCommitter = P:Def("Preview:RegisterAuraManagerVisibilityCommitter", Preview.RegisterAuraManagerVisibilityCommitter)
Preview.RegisterAuraManagerPositionCommitter = P:Def("Preview:RegisterAuraManagerPositionCommitter", Preview.RegisterAuraManagerPositionCommitter)
Preview.BuildUnitFramePreview = P:Def("Preview:BuildUnitFramePreview", Preview.BuildUnitFramePreview)
Preview.BuildInstallerPreview = P:Def("Preview:BuildInstallerPreview", Preview.BuildInstallerPreview)
Preview.PLAYER_REGEN_DISABLED = P:Def("Preview:PLAYER_REGEN_DISABLED", Preview.PLAYER_REGEN_DISABLED)

local EventFrame = CreateFrame("Frame")
EventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
EventFrame:SetScript("OnEvent", function()
  Preview.PLAYER_REGEN_DISABLED()
end)

Shared.RenderAuraManagerPreview = RenderAuraManagerPreview
