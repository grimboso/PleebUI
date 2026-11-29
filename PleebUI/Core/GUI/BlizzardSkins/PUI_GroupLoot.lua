local _, ns = ...
local Skins = ns.BlizzardSkins
local GroupLoot = {}
ns.GroupLootSkins = GroupLoot
local scales = setmetatable({}, { __mode = "k" })

local function ScaleRollFrame(frame, factor)
  local base = scales[frame] or frame:GetScale()
  if issecretvalue(base) then return end
  scales[frame] = base
  ns.BlizzardWindowControls.SetScale(frame, base * factor)
end

function GroupLoot.SetScale(factor)
  if not GroupLootContainer then return end
  if ns.Client.IsForever and InputUtil.IsGamepadUIEnabled() then return end
  if factor == 1 and not scales[GroupLootContainer] then return end
  ScaleRollFrame(GroupLootContainer, factor)
  for index = 1, 4 do
    ScaleRollFrame(_G["GroupLootFrame" .. index], factor)
  end
end

local function RaiseRollTimer(frame)
  -- This unprotected status bar is lowered by Blizzard's OnShow below our shell.
  local level = frame:GetFrameLevel()
  if not issecretvalue(level) then frame.Timer:SetFrameLevel(level + 1) end
end

local function RefreshRollColors(frame)
  local accent = ns.Theme.GetColors().accent
  frame.Timer:SetStatusBarColor(accent[1], accent[2], accent[3], accent[4])
end

local rollAnchor
local hasRollPosition = false
local activeDrag
local nativeRollAnchors = setmetatable({}, { __mode = "k" })
local rollLayoutQueued = false

local function StopRollDragging(control)
  if activeDrag ~= control then return end
  rollAnchor:StopMovingOrSizing()
  control:UnregisterEvent("PLAYER_REGEN_DISABLED")
  activeDrag = nil
end

local function ApplyRollPosition()
  if InCombatLockdown() then
    rollAnchor:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  if hasRollPosition and (not ns.Client.IsForever or not InputUtil.IsGamepadUIEnabled()) then
    -- Keep Blizzard's slot order and spacing around our movable origin.
    for _, frame in pairs(GroupLootContainer.rollFrames) do
      local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
      if not issecretvalue(point) and not issecretvalue(relativeTo) and not issecretvalue(relativePoint)
        and not issecretvalue(x) and not issecretvalue(y) and relativeTo == GroupLootContainer then
        if ns.BlizzardWindowControls.SetAnchor(frame, point, rollAnchor, relativePoint, x, y, true) then
          nativeRollAnchors[frame] = { point, relativeTo, relativePoint, x, y }
        end
      end
    end
  else
    for frame, anchor in pairs(nativeRollAnchors) do
      local _, relativeTo = frame:GetPoint(1)
      if not issecretvalue(relativeTo) then
        if relativeTo ~= rollAnchor
          or ns.BlizzardWindowControls.SetAnchor(frame, anchor[1], anchor[2], anchor[3], anchor[4], anchor[5], true) then
          nativeRollAnchors[frame] = nil
        end
      end
    end
  end
end

local function QueueRollPosition(container)
  if container ~= GroupLootContainer or not hasRollPosition or rollLayoutQueued then return end
  rollLayoutQueued = true
  C_Timer.After(0, function()
    rollLayoutQueued = false
    ApplyRollPosition()
  end)
end

local function ResetRollPosition()
  if not hasRollPosition then return end
  if activeDrag then StopRollDragging(activeDrag) end
  hasRollPosition = false
  ApplyRollPosition()
end

local function InstallRollDragging(frame)
  if not rollAnchor then
    rollAnchor = CreateFrame("Frame", nil, UIParent)
    rollAnchor:SetSize(1, 1)
    rollAnchor:SetMovable(true)
    rollAnchor:SetClampedToScreen(true)
    rollAnchor:SetDontSavePosition(true)
    rollAnchor:SetScript("OnEvent", function(self, event)
      self:UnregisterEvent(event)
      ApplyRollPosition()
    end)
    Skins.Hook(_G, "GroupLootContainer_Update", QueueRollPosition)
    EventRegistry:RegisterCallback("EditMode.Enter", ResetRollPosition, rollAnchor)
    EventRegistry:RegisterCallback("EditMode.SavedLayouts", ResetRollPosition, rollAnchor)
    ns.FrameUtil.RegisterEditModeParticipant("LootRollDragging", {
      OnEditModeChanged = function(_, active)
        if active then ResetRollPosition() end
      end,
    })
  end

  local drag = CreateFrame("Frame", nil, frame)
  drag:SetAllPoints(frame.Name)
  local level = frame:GetFrameLevel()
  if not issecretvalue(level) then drag:SetFrameLevel(level + 5) end
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function(control)
    if InCombatLockdown() or ns.Flags.IsEditing or EditModeManagerFrame:IsEditModeActive()
      or (ns.Client.IsForever and InputUtil.IsGamepadUIEnabled()) then return end
    if activeDrag then StopRollDragging(activeDrag) end
    if not hasRollPosition then
      rollAnchor:ClearAllPoints()
      rollAnchor:SetPoint("BOTTOM", GroupLootContainer, "BOTTOM", 0, 0)
      hasRollPosition = true
    end
    activeDrag = control
    control:RegisterEvent("PLAYER_REGEN_DISABLED")
    rollAnchor:StartMoving()
    ApplyRollPosition()
  end)
  drag:SetScript("OnDragStop", StopRollDragging)
  drag:SetScript("OnMouseUp", StopRollDragging)
  drag:SetScript("OnHide", StopRollDragging)
  drag:SetScript("OnEvent", StopRollDragging)
end

local function InstallRoll(frame)
  Skins.Panel(frame)
  Skins.Icon(frame.IconFrame.Icon)
  ns.Theme.ApplyFont(frame.Name, "body")
  ns.Theme.ApplyFont(frame.IconFrame.Count, "tiny")
  Skins.Bar(frame.Timer)
  RaiseRollTimer(frame)
  frame:HookScript("OnShow", RaiseRollTimer)
  RefreshRollColors(frame)
  InstallRollDragging(frame)
  -- Need/Greed/Transmog/Pass glyphs, eligibility and roll animations stay native.
end

for index = 1, 4 do
  Skins.Register("Blizzard_UIPanels_Game", "GroupLootFrame" .. index, {
    install = InstallRoll,
    manageControls = false,
    onTheme = RefreshRollColors,
  })
end
