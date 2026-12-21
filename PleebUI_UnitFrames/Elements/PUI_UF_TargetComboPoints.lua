local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local class = UnitClassBase("player")
local Combo = { supported = class == "ROGUE" or class == "DRUID" }
ns.UFTargetComboPoints = Combo
if not Combo.supported then return end

local P = ns.Pleebug:DropIn(Combo)
local POINTS = 5
local SIZE = 6
local GAP = 2

local function Paint(bar, points)
  if issecretvalue(points) or not points or points == 0 then
    bar:Hide()
    return
  end

  local r, g, b = unpack(ns.Theme.GetColors().accent)
  for index, pip in ipairs(bar.pips) do
    pip:SetColorTexture(r, g, b, index <= points and 1 or 0.25)
  end
  bar:Show()
end

local function CreateBar(frame)
  local bar = CreateFrame("Frame", nil, frame)
  bar:SetSize(SIZE, POINTS * SIZE + (POINTS - 1) * GAP)
  bar:SetPoint("RIGHT", frame, "LEFT", -3, 0)
  bar.pips = {}
  for index = 1, POINTS do
    local pip = bar:CreateTexture(nil, "ARTWORK")
    pip:SetSize(SIZE, SIZE)
    pip:SetPoint("BOTTOM", 0, (index - 1) * (SIZE + GAP))
    bar.pips[index] = pip
  end
  return bar
end

local function Refresh(bar, event, _, powerToken)
  if event == "UNIT_POWER_UPDATE" and (issecretvalue(powerToken) or powerToken ~= "COMBO_POINTS") then return end
  Paint(bar, GetComboPoints("player", "target"))
end

Refresh = P:Def("Refresh", Refresh)

local function Stop(frame)
  local bar = frame.__puiTargetComboPoints
  if bar then
    bar:UnregisterAllEvents()
    bar:Hide()
  end
end

local function Start(frame)
  local bar = frame.__puiTargetComboPoints
  if not bar or not bar.enabled or not frame:IsVisible() then return end
  bar:RegisterEvent("PLAYER_TARGET_CHANGED")
  bar:RegisterEvent("COMBO_TARGET_CHANGED")
  bar:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
  bar:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
  Refresh(bar)
end

function Combo.Configure(frame, enabled)
  local bar = frame.__puiTargetComboPoints
  if enabled and not bar then
    bar = CreateBar(frame)
    frame.__puiTargetComboPoints = bar
    bar:SetScript("OnEvent", Refresh)
    frame:HookScript("OnShow", Start)
    frame:HookScript("OnHide", Stop)
  end
  if not bar or bar.enabled == enabled then return end
  bar.enabled = enabled
  if enabled then Start(frame) else Stop(frame) end
end

function Combo.Preview(frame, enabled)
  local bar = frame.__puiPreviewComboPoints
  if enabled then
    if not bar then
      bar = CreateBar(frame)
      frame.__puiPreviewComboPoints = bar
    end
    Paint(bar, 3)
  elseif bar then
    bar:Hide()
  end
end
