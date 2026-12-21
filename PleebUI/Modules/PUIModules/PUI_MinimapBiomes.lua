local _, ns = ...
if not ns.Client.IsForever then return end

local MinimapModule = ns.Registry.Minimap
local Theme = ns.Theme
local P = ns.Pleebug:DropIn({})
local row, banner, label, animation
local active, current
local rowSize, rowWidth, rowFont

local function DrawRow()
  if not row then return end
  if not current or not rowSize then
    row:Hide()
    return
  end
  row:SetFont(rowFont, rowSize, "OUTLINE")
  row:SetTextScale(1)
  row:SetText(current.text)
  local width = row:GetUnboundedStringWidth()
  if canaccessvalue(width) and width > rowWidth then
    row:SetTextScale(rowWidth / width)
  end
  row:Show()
end
DrawRow = P:Def("DrawRow", DrawRow)

local function HideBanner()
  if animation then
    animation:Stop()
    banner:Hide()
  end
end
HideBanner = P:Def("HideBanner", HideBanner)

local function Announce()
  if not banner then
    banner = CreateFrame("Frame", nil, UIParent)
    banner:SetFrameStrata("MEDIUM")
    banner:SetSize(512, 24)
    label = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("TOP")
    label:SetShadowOffset(1, -1)
    animation = banner:CreateAnimationGroup()
    local appear = animation:CreateAnimation("Alpha")
    appear:SetOrder(1)
    appear:SetFromAlpha(0)
    appear:SetToAlpha(1)
    appear:SetDuration(0.3)
    local fade = animation:CreateAnimation("Alpha")
    fade:SetOrder(2)
    fade:SetStartDelay(2.5)
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.6)
    animation:SetScript("OnFinished", function() banner:Hide() end)
  end
  animation:Stop()
  banner:ClearAllPoints()
  banner:SetPoint("TOP", ns.Biomes.BannerAnchor(), "BOTTOM", 0, -6)
  label:SetText(current.text)
  banner:Show()
  animation:Play()
end
Announce = P:Def("Announce", Announce)

local function UpdateMinimapBiome(location, changed, zoneEvent)
  current = location
  if changed then DrawRow() end
  if not zoneEvent then return end
  if current and ns.Biomes.bannerEnabled then
    Announce()
  else
    HideBanner()
  end
end
UpdateMinimapBiome = P:Def("UpdateMinimapBiome", UpdateMinimapBiome)

function MinimapModule:StopBiomes()
  if not active then return end
  active, rowSize = nil, nil
  ns.Biomes.Unsubscribe(UpdateMinimapBiome)
  ns.Biomes.bannerEnabled, current = nil, nil
  if row then row:Hide() end
  HideBanner()
end
MinimapModule.StopBiomes = P:Def("MinimapModule:StopBiomes", MinimapModule.StopBiomes)

function MinimapModule:ConfigureBiomes()
  local db = self.db.profile
  local show = db.showBiomes and not db.hideZoneText and (db.zoneTextAtBottom or db.clockBoxEnabled)
  if not show and not db.biomeNotification then
    self:StopBiomes()
    return
  end
  if not active then
    active = true
    current = ns.Biomes.Subscribe(UpdateMinimapBiome, true)
  end
  ns.Biomes.bannerEnabled = db.biomeNotification
  if not db.biomeNotification then HideBanner() end
  rowSize = show and math.floor(Theme.ResolveFontSize(db.biomeFontSize, "minimap") + 0.5) or nil
  if not show and row then row:Hide() end
end
MinimapModule.ConfigureBiomes = P:Def("MinimapModule:ConfigureBiomes", MinimapModule.ConfigureBiomes)

function MinimapModule:LayoutBiomeRow(parent, bottom, width)
  if not rowSize or self.db.profile.zoneTextAtBottom ~= bottom then return 0 end
  if not row then
    row = parent:CreateFontString(nil, "OVERLAY")
    row:SetJustifyH("CENTER")
    row:SetWordWrap(false)
    row:SetMaxLines(1)
  end
  row:SetParent(parent)
  row:ClearAllPoints()
  row:SetPoint("BOTTOM", parent, "BOTTOM", 0, bottom and 4 or 2)
  rowWidth = width
  row:SetWidth(width)
  rowFont = ns.LSM:Fetch("font", Theme.GetFont(), true)
  DrawRow()
  return rowSize + 3
end
MinimapModule.LayoutBiomeRow = P:Def("MinimapModule:LayoutBiomeRow", MinimapModule.LayoutBiomeRow)

function MinimapModule:RefreshBiomeFont()
  if not rowSize then return false end
  local size = math.floor(Theme.ResolveFontSize(self.db.profile.biomeFontSize, "minimap") + 0.5)
  if size ~= rowSize then
    rowSize = size
    return true
  end
  rowFont = ns.LSM:Fetch("font", Theme.GetFont(), true)
  DrawRow()
  return false
end
MinimapModule.RefreshBiomeFont = P:Def("MinimapModule:RefreshBiomeFont", MinimapModule.RefreshBiomeFont)
