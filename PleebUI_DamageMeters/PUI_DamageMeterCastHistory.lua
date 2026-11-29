local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
if not ns.Client.IsForever then return end

local DamageMeters = ns.Modules.DamageMeters
local Theme = ns.Theme
local CastHistory = {}
ns.DamageMeterCastHistory = CastHistory

local ROW_COUNT = 8
local driver = CreateFrame("Frame")
local panel, rows
local names, textures, times = {}, {}, {}
local count, latest = 0, 0

local function CreatePanel()
  panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  panel:SetSize(200, 28 + ROW_COUNT * 20)
  panel:SetClampedToScreen(true)
  panel:SetFrameStrata("MEDIUM")
  Theme.SetSquareBackdrop(panel, { bg = { 0.05, 0.05, 0.05, 0.92 }, border = Theme.GetColors().border }, 1)
  local title = panel:CreateFontString(nil, "OVERLAY")
  title:SetPoint("TOPLEFT", 8, -6)
  Theme.ApplyFont(title, "body")
  title:SetText("Cast history")
  rows = {}
  for index = 1, ROW_COUNT do
    local icon = panel:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("TOPLEFT", 8, -25 - (index - 1) * 20)
    local name = panel:CreateFontString(nil, "OVERLAY")
    name:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    name:SetWidth(125)
    name:SetJustifyH("LEFT")
    Theme.ApplyFont(name, "body")
    local time = panel:CreateFontString(nil, "OVERLAY")
    time:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
    time:SetPoint("TOP", icon, "TOP", 0, -1)
    Theme.ApplyFont(time, "tiny")
    rows[index] = { icon = icon, name = name, time = time }
  end
end

function CastHistory:Refresh()
  if not driver:IsEventRegistered("UNIT_SPELLCAST_SUCCEEDED") then return end
  if not DamageMeters.db.profile.visible then
    if panel then panel:Hide() end
    return
  end
  local anchor
  for _, window in ipairs(DamageMeters.windows or {}) do
    if window.frame:IsShown() then
      anchor = window.frame
      break
    end
  end
  if not panel then CreatePanel() end
  panel:ClearAllPoints()
  if anchor then
    local left = anchor:GetLeft()
    if left and left > panel:GetWidth() + 6 then
      panel:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
    else
      panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    end
  else
    panel:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -28, 160)
  end
  panel:Show()

  self:PaintRows()
end

function CastHistory:PaintRows()
  if not panel or not panel:IsShown() then return end
  for index, row in ipairs(rows) do
    local slot = (latest - index) % ROW_COUNT + 1
    if index <= count then
      row.icon:SetTexture(textures[slot])
      row.name:SetText(names[slot] or "Unknown spell")
      row.time:SetText(times[slot])
    else
      row.icon:SetTexture(nil)
      row.name:SetText(index == 1 and "No casts yet" or "")
    end
    row.time:SetShown(index <= count)
  end
end

function CastHistory:SetEnabled(enabled)
  if enabled == driver:IsEventRegistered("UNIT_SPELLCAST_SUCCEEDED") then return end
  if not enabled then
    driver:UnregisterAllEvents()
    count, latest = 0, 0
    wipe(names)
    wipe(textures)
    wipe(times)
    if panel then panel:Hide() end
    return
  end
  driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  self:Refresh()
end

driver:SetScript("OnEvent", function(_, _, _, _, spellID)
  if issecretvalue(spellID) or type(spellID) ~= "number" then return end
  latest = latest % ROW_COUNT + 1
  count = math.min(count + 1, ROW_COUNT)
  names[latest] = C_Spell.GetSpellName(spellID)
  textures[latest] = C_Spell.GetSpellTexture(spellID)
  times[latest] = date("%H:%M:%S")
  CastHistory:PaintRows()
end)
