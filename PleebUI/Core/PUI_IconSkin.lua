local ADDON_NAME, ns = ...

local Addon = ns.Addon
local IconSkin = Addon:NewModule("IconSkin", "NumyAceEvent-3.0")
ns.IconSkin = IconSkin

local Theme = ns.Theme

local DEFAULT_BORDER_COLOR = { 0.20, 0.20, 0.24, 1 }

local IconObjectState = setmetatable({}, { __mode = "k" })

local function GetIconObjectState(object)
  local state = IconObjectState[object]
  if not state then
    state = {}
    IconObjectState[object] = state
  end

  return state
end

local function ResolveIconTarget(target)
  if target:IsObjectType("Texture") then
    return target, target:GetParent()
  end

  return target.icon, target
end

function IconSkin.StripIconMasks(target, parent)
  local tex = target
  if parent == nil then
    tex, parent = ResolveIconTarget(target)
  end

  tex:SetMask("")

  while true do
    local mask = tex:GetMaskTexture(1)
    if not mask then
      break
    end
    tex:RemoveMaskTexture(mask)
    mask:Hide()
  end

  for _, region in ipairs({ parent:GetRegions() }) do
    if region:IsObjectType("MaskTexture") then
      region:Hide()
    elseif region:IsObjectType("Texture") then
      region:SetMask("")
    end
  end
end

function IconSkin.StripNineSliceAndBackdrop(frame)
  if frame.NineSlice then
    for _, region in ipairs({ frame.NineSlice:GetRegions() }) do
      if region:IsObjectType("Texture") then
        region:SetTexture(nil)
        region:Hide()
      end
    end
    frame.NineSlice:Hide()
  end

  Theme.EnsureBackdropFrame(frame):SetBackdrop(nil)
end

function IconSkin.MakeIconSquare(target, opts)
  local tex, parent = ResolveIconTarget(target)

  IconSkin.StripIconMasks(tex, parent)

  local crop = opts.crop
  tex:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
end

local InCombatLockdown = InCombatLockdown

local DEFAULT_SWIPE_TEXTURE = "Interface\\Buttons\\WHITE8X8"

function IconSkin.SquareCooldown(cd)
  if cd:IsForbidden() then
    return
  end

  local parent = cd:GetParent()
  if InCombatLockdown() and (cd:IsProtected() or parent:IsProtected()) then
    return
  end

  cd:ClearAllPoints()
  cd:SetAllPoints(parent)
  cd:SetUseCircularEdge(false)
  cd:SetSwipeTexture(DEFAULT_SWIPE_TEXTURE)
  cd:SetHideCountdownNumbers(false)
end

local _iconBorders = setmetatable({}, { __mode = "k" })

local function EnsureBorderTextures(frame, anchorRegion)

  local border = _iconBorders[frame]
  if border then
    return border
  end

  -- IMPORTANT:
  -- Use OVERLAY so borders are never buried behind icon/cooldown regions
  -- in Blizzard item templates (CooldownViewer, ActionButtons, etc).
  local function NewEdge()
    local t = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    if anchorRegion then
      t:SetSnapToPixelGrid(false)
      t:SetTexelSnappingBias(0)
    end
    t:Hide()
    return t
  end

  border = {
    top    = NewEdge(),
    bottom = NewEdge(),
    left   = NewEdge(),
    right  = NewEdge(),
  }

  _iconBorders[frame] = border
  return border
end

local function HideBorderForFrame(frame)
  local border = _iconBorders[frame]
  if not border then
    return
  end

  border.top:Hide()
  border.bottom:Hide()
  border.left:Hide()
  border.right:Hide()
end

function IconSkin.ApplySimpleBorder(target, thickness, color, placement, anchorRegion)
  local tex, frame = ResolveIconTarget(target)

  if thickness <= 0 then
    HideBorderForFrame(frame)
    return
  end

  local r, g, b, a = 1, 1, 1, 1
  if type(color) == "table" then
    -- Support both array-style {r,g,b,a} and keyed { r=, g=, b=, a= } tables.
    r = tonumber(color[1] or color.r) or 1
    g = tonumber(color[2] or color.g) or 1
    b = tonumber(color[3] or color.b) or 1
    a = tonumber(color[4] or color.a) or 1
  end

  local border = EnsureBorderTextures(frame, anchorRegion)
  local anchor = anchorRegion or tex or frame

  if placement == "outside" then
    -- Top (outside)
    border.top:ClearAllPoints()
    border.top:SetPoint("BOTTOMLEFT",  anchor, "TOPLEFT",  -thickness, 0)
    border.top:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT",  thickness, 0)
    border.top:SetHeight(thickness)
    border.top:SetColorTexture(r, g, b, a)
    border.top:Show()

    -- Bottom (outside)
    border.bottom:ClearAllPoints()
    border.bottom:SetPoint("TOPLEFT",  anchor, "BOTTOMLEFT",  -thickness, 0)
    border.bottom:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT",  thickness, 0)
    border.bottom:SetHeight(thickness)
    border.bottom:SetColorTexture(r, g, b, a)
    border.bottom:Show()

    -- Left (outside)
    border.left:ClearAllPoints()
    border.left:SetPoint("TOPRIGHT",    anchor, "TOPLEFT",    0,  thickness)
    border.left:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", 0, -thickness)
    border.left:SetWidth(thickness)
    border.left:SetColorTexture(r, g, b, a)
    border.left:Show()

    -- Right (outside)
    border.right:ClearAllPoints()
    border.right:SetPoint("TOPLEFT",    anchor, "TOPRIGHT",    0,  thickness)
    border.right:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 0, -thickness)
    border.right:SetWidth(thickness)
    border.right:SetColorTexture(r, g, b, a)
    border.right:Show()

    return border
  end

  -- Inside (default)
  -- Top
  border.top:ClearAllPoints()
  border.top:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
  border.top:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
  border.top:SetHeight(thickness)
  border.top:SetColorTexture(r, g, b, a)
  border.top:Show()

  -- Bottom
  border.bottom:ClearAllPoints()
  border.bottom:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
  border.bottom:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
  border.bottom:SetHeight(thickness)
  border.bottom:SetColorTexture(r, g, b, a)
  border.bottom:Show()

  -- Left
  border.left:ClearAllPoints()
  border.left:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
  border.left:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
  border.left:SetWidth(thickness)
  border.left:SetColorTexture(r, g, b, a)
  border.left:Show()

  -- Right
  border.right:ClearAllPoints()
  border.right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
  border.right:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
  border.right:SetWidth(thickness)
  border.right:SetColorTexture(r, g, b, a)
  border.right:Show()
  return border
end

function IconSkin.ApplyBorder(target, opts)
  if InCombatLockdown() and target:IsProtected() then
    IconSkin.QueueBorder(target, opts)
    return
  end

  local thickness = math.max(0, math.min(tonumber(opts.thickness) or 1, 8))

  if opts.enabled == false or thickness == 0 then
    local _, frame = ResolveIconTarget(target)
    HideBorderForFrame(frame)
    return
  end

  -- Thickness counts physical pixels, so borders stay visible at every UI scale.
  thickness = thickness * ns.Pixel.GetOnePixel()
  if opts.anchorRegion then
    thickness = PixelUtil.GetNearestPixelSize(thickness, opts.anchorRegion:GetEffectiveScale(), 1)
  end

  IconSkin.ApplySimpleBorder(target, thickness, opts.color or DEFAULT_BORDER_COLOR, opts.placement, opts.anchorRegion)
end

local function ApplyFontStringStyle(fs, fontPath, fontSize, flags, color, roleStyle)
  if fs:IsForbidden() then return end
  local state = GetIconObjectState(fs)

  if state.fontPath ~= fontPath
    or state.fontSize ~= fontSize
    or state.fontFlags ~= flags
  then
    state.fontPath = fontPath
    state.fontSize = fontSize
    state.fontFlags = flags
    Theme.SetRuntimeFont(fs, fontPath, fontSize, flags)
  end

  local r = color[1] or 1
  local g = color[2] or 1
  local b = color[3] or 1
  local a = color[4] or 1

  if state.textColorR ~= r
    or state.textColorG ~= g
    or state.textColorB ~= b
    or state.textColorA ~= a
  then
    state.textColorR = r
    state.textColorG = g
    state.textColorB = b
    state.textColorA = a
    fs:SetTextColor(r, g, b, a)
  end

  if not state.roleStyled then
    state.roleStyled = true
    fs:SetShadowColor(unpack(roleStyle.shadow, 1, 4))
    fs:SetShadowOffset(unpack(roleStyle.shadow, 5, 6))
    fs:SetJustifyH(roleStyle.justifyH)
    fs:SetJustifyV(roleStyle.justifyV)
  end
end

local function ResolveCooldownText(cooldown)
  if cooldown:GetObjectType() == "FontString" then
    return cooldown
  end

  local state = GetIconObjectState(cooldown)
  local cached = state.resolvedCooldownText
  if cached and not cached:IsForbidden() then
    return cached
  end

  local fontString = cooldown:GetCountdownFontString()
  state.resolvedCooldownText = fontString
  return fontString
end


local PUI_ICON_TEXT_ANCHORS = {
  TOPLEFT = "Top left",
  TOP = "Top",
  TOPRIGHT = "Top right",
  LEFT = "Left",
  CENTER = "Center",
  RIGHT = "Right",
  BOTTOMLEFT = "Bottom left",
  BOTTOM = "Bottom center",
  BOTTOMRIGHT = "Bottom right",
}

local PUI_ICON_TEXT_ANCHOR_ORDER = {
  "TOPLEFT",
  "TOP",
  "TOPRIGHT",
  "LEFT",
  "CENTER",
  "RIGHT",
  "BOTTOMLEFT",
  "BOTTOM",
  "BOTTOMRIGHT",
}

local PUI_ICON_TEXT_DEFAULT_ANCHORS = {
  cooldown = "CENTER",
  charge = "BOTTOMRIGHT",
  keybind = "TOPLEFT",
}

local PUI_CHARGE_TEXT_INSETS = {
  TOPLEFT = { 2, -2 },
  TOP = { 0, -2 },
  TOPRIGHT = { -2, -2 },
  LEFT = { 2, 0 },
  CENTER = { 0, 0 },
  RIGHT = { -2, 0 },
  BOTTOMLEFT = { 2, 2 },
  BOTTOM = { 0, 2 },
  BOTTOMRIGHT = { -2, 2 },
}

IconSkin.TextAnchorValues = PUI_ICON_TEXT_ANCHORS
IconSkin.TextAnchorOrder = PUI_ICON_TEXT_ANCHOR_ORDER

function IconSkin.GetTextAnchor(role, point)
  if PUI_ICON_TEXT_ANCHORS[point] then
    return point
  end
  return PUI_ICON_TEXT_DEFAULT_ANCHORS[role] or "CENTER"
end

function IconSkin.ResolveTextAnchor(role, point, offsetX, offsetY)
  point = IconSkin.GetTextAnchor(role, point)

  local baseX, baseY = 0, 0
  if role == "charge" then
    local inset = PUI_CHARGE_TEXT_INSETS[point]
    baseX = inset[1]
    baseY = inset[2]
  end

  return point, baseX + (tonumber(offsetX) or 0), baseY + (tonumber(offsetY) or 0)
end

function IconSkin.StyleCooldownText(cd, opts)
  if cd:IsForbidden() then return end
  local cooldownState = GetIconObjectState(cd)

  local roleStyle = Theme.ResolveIconTextRole("cooldown")
  local fontPath = ns.OptionsUtil.FetchFontPath(opts.font)
  local size = Theme.ResolveFontSize(tonumber(opts.size or roleStyle.size), opts.scope or "general")
  local flags = opts.flags or roleStyle.flags

  -- Do not inspect current FontString font data here; Midnight can return
  -- secret strings from frame APIs, and our own cached keys are enough.
  local fs = ResolveCooldownText(cd)

  if cooldownState.countdownFontPath ~= fontPath
    or cooldownState.countdownFontSize ~= size
    or cooldownState.countdownFontFlags ~= flags
  then
    cooldownState.countdownFontPath = fontPath
    cooldownState.countdownFontSize = size
    cooldownState.countdownFontFlags = flags
    cd:SetCountdownFont(fontPath, size, flags)
  end

  ApplyFontStringStyle(fs, fontPath, size, flags, opts.color or roleStyle.color, roleStyle)

  if opts.offsetX ~= nil or opts.offsetY ~= nil or opts.point ~= nil or opts.relativePoint ~= nil then
    local point, x, y = IconSkin.ResolveTextAnchor("cooldown", opts.point, opts.offsetX, opts.offsetY)
    local relativePoint = opts.relativePoint or point
    local parent = cd:GetParent()
    local fontState = GetIconObjectState(fs)
    if fontState.offsetAnchorParent ~= parent
      or fontState.offsetAnchorPoint ~= point
      or fontState.offsetAnchorRelativePoint ~= relativePoint
      or fontState.offsetAnchorX ~= x
      or fontState.offsetAnchorY ~= y
    then
      fontState.offsetAnchorParent = parent
      fontState.offsetAnchorPoint = point
      fontState.offsetAnchorRelativePoint = relativePoint
      fontState.offsetAnchorX = x
      fontState.offsetAnchorY = y
      fs:ClearAllPoints()
      fs:SetPoint(point, parent, relativePoint, x, y)
    end
  end
end


-- Safe queued font engine

local _fontQueueCooldown = setmetatable({}, { __mode = "k" })

local _borderQueue = setmetatable({}, { __mode = "k" })

function IconSkin.QueueCooldownText(cd, opts)
  _fontQueueCooldown[cd] = opts
end

function IconSkin.QueueBorder(target, opts)
  _borderQueue[target] = opts
end

function IconSkin.ProcessFontQueue()
  if InCombatLockdown() then
    return
  end

  for cd, opts in pairs(_fontQueueCooldown) do
    _fontQueueCooldown[cd] = nil
    IconSkin.StyleCooldownText(cd, opts)
  end

end
function IconSkin.ProcessBorderQueue()
  if InCombatLockdown() then
    return
  end

  for target, opts in pairs(_borderQueue) do
    _borderQueue[target] = nil
    IconSkin.ApplyBorder(target, opts)
  end
end

-- CooldownFrame_Set is a secure refresh path and must not be hooked for fonts.

function IconSkin:OnEnable()
  self:RegisterEvent("PLAYER_LOGIN",            "HandleSafeFontPulse")
  self:RegisterEvent("PLAYER_ENTERING_WORLD",   "HandleSafeFontPulse")
  self:RegisterEvent("PLAYER_REGEN_ENABLED",    "HandleSafeFontPulse")
end


function IconSkin:HandleSafeFontPulse()
  IconSkin.ProcessFontQueue()
  IconSkin.ProcessBorderQueue()
end



