local _, ns = ...
local CustomRows = ns.OptionsUtil.CustomRows

local Glow = {}
ns.Glow = Glow

local CreateFrame = CreateFrame
local CreateColor = CreateColor
local ipairs = ipairs
local tonumber = tonumber
local tostring = tostring
local type = type
local math_ceil = math.ceil
local math_floor = math.floor
local math_max = math.max
local math_min = math.min

local INHERIT_VALUE = "__INHERIT"
local WHITE_TEXTURE = [[Interface\Buttons\WHITE8X8]]
local SHINE_DOT_TEXTURE = [[Interface\Artifacts\Artifacts]]
local SHINE_DOT_COORDS = { 0.8115234375, 0.9169921875, 0.8798828125, 0.9853515625 }
local PROC_LOOP_ART = {
  atlas = "UI-HUD-ActionBar-Proc-Loop-Flipbook", blendMode = "ADD", rows = 6, columns = 5, frames = 30, frameSize = 0,
}
local PROC_BURST_ART = {
  atlas = "UI-HUD-ActionBar-Proc-Start-Flipbook", blendMode = "ADD", rows = 6, columns = 5, frames = 30, frameSize = 0,
}
-- The sheet is wider than its five columns, so the frame size has to be given.
local ANTS_ART = {
  file = [[Interface\SpellActivationOverlay\IconAlertAnts]],
  blendMode = "BLEND", rows = 5, columns = 5, frames = 22, frameSize = 48,
}
local ANTS_HALO_ART = {
  file = [[Interface\SpellActivationOverlay\IconAlert]],
  coords = { 0.0078125, 0.5078125, 0.27734375, 0.52734375 },
  blendMode = "BLEND",
}
local PIXEL_EDGE_TEXTURES = 10
local PIXEL_PERIOD = 4
local AUTOCAST_SIZES = { 7, 6, 5, 4 }
local AUTOCAST_PERIOD = 4
local PROC_DURATION = 1
local PROC_PADDING = 8
local ART_CAP = 0.3
local PROC_BURST_DURATION = 0.7
local PROC_BURST_SCALE = 150 / 42 / 1.4
local ANTS_DURATION = 0.3
local ANTS_SCALE = 1.19
local ANTS_HALO_SCALE = 1.4
local PULSE_RING_ALPHA = { 1, 0.5, 0.25, 0.1 }
local PULSE_DURATION = 0.6
local PULSE_LOW_ALPHA = 0.2
local SWEEP_DURATION = 0.9
local SWEEP_PAUSE = 0.7
local EDGE_DIRECTIONS = { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }

local STYLE_VALUES = {
  PIXEL = "Pixel glow",
  AUTOCAST = "Autocast shine",
  PROC = "Proc glow",
  PULSE = "Pulse",
  SHINE = "Shine",
  ANTS = "Action button glow",
}

Glow.REFRESH_COLOR = { 1, 0.3, 0.2, 1 }
Glow.PROC_COLOR = { 0.95, 0.95, 0.32, 1 }

local ART_STYLES = { PROC = true, ANTS = true }
-- These have no still look of their own, so calm glows show the outline of a pulse instead.
local STYLES_CALMED_AS_PULSE = { PROC = true, ANTS = true, SHINE = true }
local STYLES_SAVED_AS_PIXEL = { PULSE = true, SHINE = true, ANTS = true }

local DESIGN_RANGES = {
  speed = { 1, 0.2, 5 },
  size = { 1, 0.8, 1.5 },
  lines = { 8, 2, 16 },
  length = { 12, 2, 40 },
  thickness = { 2, 1, 8 },
  dots = { 8, 2, 16 },
  dotSize = { 1, 0.5, 2 },
}

local DESIGN_KEYS = {
  "style", "speed", "size", "burst", "blizzardColor", "lines", "length", "thickness", "border", "dots", "dotSize",
}

local function GetDesignNumber(design, key)
  local range = DESIGN_RANGES[key]
  local value = design and tonumber(design[key]) or range[1]
  return math_max(range[2], math_min(range[3], value))
end

local isCalm

-- Stays the same until a reload, so running glows never mix both looks.
function Glow.IsCalm()
  if isCalm == nil then
    isCalm = ns.Addon:GetOptionsDB().calmGlows == true
  end
  return isCalm
end

function Glow.GetStyleValues(includeNone)
  local values = {}
  for style, name in pairs(STYLE_VALUES) do
    values[style] = name
  end
  if includeNone then
    values.NONE = "None"
  end
  return values
end

-- A changed design is always a new table, so shown glows can tell by identity that it changed.
local function CopyDesign(design)
  local copy = {}
  if design then
    for key, value in pairs(design) do
      copy[key] = value
    end
  end
  return copy
end

-- Earlier releases reset unknown styles to None. Newer styles are saved as PIXEL, with the real
-- style in the design, so these releases still show a glow.
function Glow.ResolveStyle(style, design)
  if style == "PIXEL" and type(design) == "table" and STYLE_VALUES[design.style] then
    return design.style
  end
  return style
end

function Glow.StoreStyle(style, design)
  if STYLES_SAVED_AS_PIXEL[style] then
    design = CopyDesign(design)
    design.style = style
    return "PIXEL", design
  end
  if design then
    design = CopyDesign(design)
    design.style = nil
  end
  return style, design
end

function Glow.UsesBlizzardColor(style, design)
  return ART_STYLES[Glow.ResolveStyle(style, design)] == true and design ~= nil and design.blizzardColor == true
end

function Glow.GetDesignKey(design)
  if not design then
    return ""
  end
  local parts = {}
  for index, key in ipairs(DESIGN_KEYS) do
    parts[index] = tostring(design[key])
  end
  return table.concat(parts, ":")
end

local function SetTextureColor(texture, color)
  texture:SetVertexColor(color[1], color[2], color[3], color[4])
end

local function CreateStyleFrame(root)
  local frame = CreateFrame("Frame", nil, root)
  frame:SetAllPoints(root)
  return frame
end

local function AnchorOutline(edges, frame, offset, thickness)
  local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
  for index = 1, 4 do
    edges[index]:ClearAllPoints()
  end
  top:SetHeight(thickness)
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", -offset, offset)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", offset, offset)
  bottom:SetHeight(thickness)
  bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -offset, -offset)
  bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", offset, -offset)
  left:SetWidth(thickness)
  left:SetPoint("TOPLEFT", frame, "TOPLEFT", -offset, offset - thickness)
  left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -offset, thickness - offset)
  right:SetWidth(thickness)
  right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", offset, offset - thickness)
  right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", offset, thickness - offset)
end

local function CreatePixel(root)
  local frame = CreateStyleFrame(root)
  local border = {}
  for index = 1, 4 do
    border[index] = frame:CreateTexture(nil, "ARTWORK", nil, 6)
    border[index]:SetColorTexture(0.1, 0.1, 0.1, 0.8)
  end
  AnchorOutline(border, frame, 0, 1)

  local edges, groups, textures = {}, {}, {}
  for edgeIndex = 1, 4 do
    local clip = CreateFrame("Frame", nil, frame)
    clip:SetClipsChildren(true)
    local mover = CreateFrame("Frame", nil, clip)
    mover:SetAllPoints(clip)

    local edgeTextures = {}
    for textureIndex = 1, PIXEL_EDGE_TEXTURES do
      local texture = mover:CreateTexture(nil, "ARTWORK", nil, 7)
      texture:SetTexture(WHITE_TEXTURE)
      edgeTextures[textureIndex] = texture
      textures[#textures + 1] = texture
    end

    local group = mover:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local move = group:CreateAnimation("Translation")
    move:SetSmoothing("NONE")

    edges[edgeIndex] = { clip = clip, mover = mover, textures = edgeTextures, group = group, move = move }
    groups[edgeIndex] = group
  end

  return { frame = frame, border = border, edges = edges, groups = groups, textures = textures }
end

local function ConfigurePixel(pixel, width, height, design, thickness)
  local lines = math_floor(GetDesignNumber(design, "lines") + 0.5)
  local spacing = 2 * (width + height) / lines
  local duration = PIXEL_PERIOD / GetDesignNumber(design, "speed") / lines
  local length = math_min(GetDesignNumber(design, "length"), math_max(width, height))
  local showBorder = not (design and design.border == false)
  local edgeData = {
    { start = 0, len = height, vertical = true, from = "BOTTOM", point = "LEFT", dx = 0, dy = spacing },
    { start = height, len = width, vertical = false, from = "LEFT", point = "TOP", dx = spacing, dy = 0 },
    { start = height + width, len = height, vertical = true, from = "TOP", point = "RIGHT", dx = 0, dy = -spacing },
    { start = height + width + height, len = width, vertical = false, from = "RIGHT", point = "BOTTOM", dx = -spacing, dy = 0 },
  }

  for index = 1, 4 do
    pixel.border[index]:SetShown(showBorder)

    local edge = pixel.edges[index]
    local data = edgeData[index]
    local clip = edge.clip
    clip:ClearAllPoints()
    clip:SetSize(data.vertical and thickness or data.len, data.vertical and data.len or thickness)
    clip:SetPoint("CENTER", pixel.frame, data.point, 0, 0)

    local first = ((-data.start) % spacing) - spacing
    local count = math_ceil(data.len / spacing) + 2
    for textureIndex, texture in ipairs(edge.textures) do
      if textureIndex <= count then
        local at = first + (textureIndex - 1) * spacing
        texture:ClearAllPoints()
        texture:SetSize(data.vertical and thickness or length, data.vertical and length or thickness)
        if data.vertical then
          texture:SetPoint("CENTER", edge.mover, data.from, 0, data.from == "BOTTOM" and at or -at)
        else
          texture:SetPoint("CENTER", edge.mover, data.from, data.from == "LEFT" and at or -at, 0)
        end
        texture:Show()
      else
        texture:Hide()
      end
    end

    edge.move:SetOffset(data.dx, data.dy)
    edge.move:SetDuration(duration)
  end
  return pixel.groups
end

local function CreateAutocast(root)
  return { frame = CreateStyleFrame(root), entries = {}, groups = {}, textures = {}, groupsByCount = {} }
end

local function EnsureAutocastEntry(autocast, layer, index)
  local key = (index - 1) * #AUTOCAST_SIZES + layer
  local entry = autocast.entries[key]
  if entry then
    return entry
  end

  local texture = autocast.frame:CreateTexture(nil, "ARTWORK", nil, 7)
  texture:SetTexture(SHINE_DOT_TEXTURE)
  texture:SetTexCoord(SHINE_DOT_COORDS[1], SHINE_DOT_COORDS[2], SHINE_DOT_COORDS[3], SHINE_DOT_COORDS[4])
  texture:SetDesaturated(true)

  local group = texture:CreateAnimationGroup()
  group:SetLooping("REPEAT")
  local moves = {}
  for moveIndex = 1, 5 do
    local move = group:CreateAnimation("Translation")
    move:SetOrder(moveIndex)
    move:SetSmoothing("NONE")
    moves[moveIndex] = move
  end

  entry = { texture = texture, group = group, moves = moves }
  autocast.entries[key] = entry
  autocast.groups[#autocast.groups + 1] = group
  autocast.textures[#autocast.textures + 1] = texture
  return entry
end

local function AnchorOnPerimeter(texture, frame, position, width, height)
  local topRight = height + width
  local bottomRight = topRight + height
  texture:ClearAllPoints()
  if position >= bottomRight then
    texture:SetPoint("CENTER", frame, "BOTTOMRIGHT", -(position - bottomRight), 0)
  elseif position >= topRight then
    texture:SetPoint("CENTER", frame, "TOPRIGHT", 0, -(position - topRight))
  elseif position >= height then
    texture:SetPoint("CENTER", frame, "TOPLEFT", position - height, 0)
  else
    texture:SetPoint("CENTER", frame, "BOTTOMLEFT", 0, position)
  end
end

local function ConfigureOrbit(entry, position, width, height, period)
  local perimeter = 2 * (width + height)
  local lengths = { height, width, height, width }
  local leg = 1
  local into = position % perimeter
  for index = 1, 4 do
    if into < lengths[index] then
      leg = index
      break
    end
    into = into - lengths[index]
  end

  local remaining = perimeter
  local moveIndex = 1
  while remaining > 0.0001 and moveIndex <= #entry.moves do
    local distance = math_min(lengths[leg] - into, remaining)
    into = 0
    local direction = EDGE_DIRECTIONS[leg]
    local move = entry.moves[moveIndex]
    move:SetOffset(direction[1] * distance, direction[2] * distance)
    move:SetDuration(period * distance / perimeter)
    remaining = remaining - distance
    moveIndex = moveIndex + 1
    leg = leg % 4 + 1
  end

  for index = moveIndex, #entry.moves do
    entry.moves[index]:SetOffset(0, 0)
    entry.moves[index]:SetDuration(0.001)
  end
end

local function ConfigureAutocast(autocast, width, height, design)
  local dots = math_floor(GetDesignNumber(design, "dots") + 0.5)
  local dotSize = GetDesignNumber(design, "dotSize")
  local period = AUTOCAST_PERIOD / GetDesignNumber(design, "speed")
  local perimeter = 2 * (width + height)
  local groups = autocast.groupsByCount[dots]
  local buildGroups = groups == nil
  if buildGroups then
    groups = {}
    autocast.groupsByCount[dots] = groups
  end

  for index = 1, dots do
    local position = (perimeter / dots * index) % perimeter
    for layer = 1, #AUTOCAST_SIZES do
      local entry = EnsureAutocastEntry(autocast, layer, index)
      local size = AUTOCAST_SIZES[layer] * dotSize
      entry.texture:SetSize(size, size)
      AnchorOnPerimeter(entry.texture, autocast.frame, position, width, height)
      ConfigureOrbit(entry, position, width, height, period * layer)
      if buildGroups then
        groups[#groups + 1] = entry.group
      end
    end
  end
  for index, texture in ipairs(autocast.textures) do
    texture:SetShown(index <= #groups)
  end
  return groups
end

local function ConfigureFlipbook(flipbook, art)
  flipbook:SetFlipBookRows(art.rows)
  flipbook:SetFlipBookColumns(art.columns)
  flipbook:SetFlipBookFrames(art.frames)
  flipbook:SetFlipBookFrameWidth(art.frameSize)
  flipbook:SetFlipBookFrameHeight(art.frameSize)
end

local function CreateArtTexture(parent, art, textures)
  local texture = parent:CreateTexture(nil, "ARTWORK", nil, 7)
  if art.atlas then
    texture:SetAtlas(art.atlas)
  else
    texture:SetTexture(art.file)
  end
  if art.coords then
    texture:SetTexCoord(art.coords[1], art.coords[2], art.coords[3], art.coords[4])
  end
  texture:SetBlendMode(art.blendMode)
  textures[#textures + 1] = texture
  return texture
end

local function CreateArtLoop(texture, art)
  local group = texture:CreateAnimationGroup()
  group:SetLooping("REPEAT")
  local flipbook = group:CreateAnimation("FlipBook")
  ConfigureFlipbook(flipbook, art)
  return { group = group, flipbook = flipbook }
end

local function CreateArtSlices(parent, art, textures)
  local slices = {}
  for index = 1, 3 do
    local clip = CreateFrame("Frame", nil, parent)
    clip:SetClipsChildren(true)
    local holder = CreateFrame("Frame", nil, clip)
    holder:SetAllPoints(clip)
    slices[index] = { clip = clip, texture = CreateArtTexture(holder, art, textures) }
  end
  return slices
end

-- Square glows show the art whole. Bars show it in three slices.
local function CreateArtLayer(parent, art, textures)
  return {
    full = CreateArtTexture(parent, art, textures),
    slices = CreateArtSlices(parent, art, textures),
  }
end

local function AddArtLoops(layer, art)
  layer.fullLoops = { CreateArtLoop(layer.full, art) }
  layer.fullGroups = { layer.fullLoops[1].group }
  layer.sliceLoops = {}
  layer.sliceGroups = {}
  local groups = { layer.fullGroups[1] }
  for index = 1, 3 do
    layer.sliceLoops[index] = CreateArtLoop(layer.slices[index].texture, art)
    layer.sliceGroups[index] = layer.sliceLoops[index].group
    groups[#groups + 1] = layer.sliceGroups[index]
  end
  return groups
end

local function CreateProc(root)
  local frame = CreateStyleFrame(root)
  local loopFrame = CreateStyleFrame(frame)
  local textures = {}
  local loop = CreateArtLayer(loopFrame, PROC_LOOP_ART, textures)
  return {
    frame = frame,
    loopFrame = loopFrame,
    loop = loop,
    groups = AddArtLoops(loop, PROC_LOOP_ART),
    textures = textures,
  }
end

-- The loop stays hidden until the burst has finished.
local function CreateProcBurst(proc)
  local frame = CreateStyleFrame(proc.frame)
  frame:SetAlpha(0)
  local slices = CreateArtSlices(frame, PROC_BURST_ART, proc.textures)
  local group = proc.frame:CreateAnimationGroup()
  local animations = {}

  local showBurst = group:CreateAnimation("Alpha")
  showBurst:SetTarget(frame)
  showBurst:SetFromAlpha(1)
  showBurst:SetToAlpha(1)
  animations[1] = showBurst

  local hideLoop = group:CreateAnimation("Alpha")
  hideLoop:SetTarget(proc.loopFrame)
  hideLoop:SetFromAlpha(0)
  hideLoop:SetToAlpha(0)
  animations[2] = hideLoop

  for index = 1, 3 do
    local flipbook = group:CreateAnimation("FlipBook")
    flipbook:SetTarget(slices[index].texture)
    ConfigureFlipbook(flipbook, PROC_BURST_ART)
    animations[index + 2] = flipbook
  end

  proc.burstSlices = slices
  proc.burstAnimations = animations
  proc.burstGroup = group
  local fullGroups, sliceGroups = proc.loop.fullGroups, proc.loop.sliceGroups
  proc.fullBurstGroups = { fullGroups[1], group }
  proc.sliceBurstGroups = { sliceGroups[1], sliceGroups[2], sliceGroups[3], group }
  proc.groups[#proc.groups + 1] = group
end

-- The art has a transparent margin that grows when it is stretched, which pulls the glow
-- inward on bars. The ends keep their proportions and only the middle of the art is stretched.
local function LayoutArtSlices(slices, frame, width, height, artSize, cap)
  local vertical = height > width
  local padding = (artSize - math_min(width, height)) / 2
  local capSize = artSize * cap
  local middleSize = math_max(width, height) + padding * 2 - capSize * 2
  local stretchedSize = middleSize / (1 - cap * 2)
  local first, middle, last = slices[1], slices[2], slices[3]

  for index = 1, 3 do
    slices[index].clip:ClearAllPoints()
    slices[index].texture:ClearAllPoints()
  end

  first.texture:SetSize(artSize, artSize)
  last.texture:SetSize(artSize, artSize)
  middle.texture:SetPoint("CENTER", middle.clip, "CENTER", 0, 0)

  if vertical then
    first.clip:SetSize(artSize, capSize)
    first.clip:SetPoint("BOTTOM", frame, "BOTTOM", 0, -padding)
    first.texture:SetPoint("BOTTOM", first.clip, "BOTTOM", 0, 0)
    last.clip:SetSize(artSize, capSize)
    last.clip:SetPoint("TOP", frame, "TOP", 0, padding)
    last.texture:SetPoint("TOP", last.clip, "TOP", 0, 0)
    middle.clip:SetPoint("BOTTOMLEFT", first.clip, "TOPLEFT", 0, 0)
    middle.clip:SetPoint("TOPRIGHT", last.clip, "BOTTOMRIGHT", 0, 0)
    middle.texture:SetSize(artSize, stretchedSize)
  else
    first.clip:SetSize(capSize, artSize)
    first.clip:SetPoint("LEFT", frame, "LEFT", -padding, 0)
    first.texture:SetPoint("LEFT", first.clip, "LEFT", 0, 0)
    last.clip:SetSize(capSize, artSize)
    last.clip:SetPoint("RIGHT", frame, "RIGHT", padding, 0)
    last.texture:SetPoint("RIGHT", last.clip, "RIGHT", 0, 0)
    middle.clip:SetPoint("TOPLEFT", first.clip, "TOPRIGHT", 0, 0)
    middle.clip:SetPoint("BOTTOMRIGHT", last.clip, "BOTTOMLEFT", 0, 0)
    middle.texture:SetSize(stretchedSize, artSize)
  end
end

local function LayoutArtLayer(layer, frame, width, height, artSize)
  local sliced = width ~= height
  layer.full:SetShown(not sliced)
  for index = 1, 3 do
    layer.slices[index].clip:SetShown(sliced)
  end

  if sliced then
    LayoutArtSlices(layer.slices, frame, width, height, artSize, ART_CAP)
  else
    local padding = (artSize - width) / 2
    layer.full:ClearAllPoints()
    layer.full:SetPoint("TOPLEFT", frame, "TOPLEFT", -padding, padding)
    layer.full:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", padding, -padding)
  end
  return sliced
end

local function ConfigureArtLoops(layer, sliced, duration)
  for _, loop in ipairs(sliced and layer.sliceLoops or layer.fullLoops) do
    loop.flipbook:SetDuration(duration)
  end
  return sliced and layer.sliceGroups or layer.fullGroups
end

local function SetArtDesaturation(textures, design)
  local desaturated = not (design and design.blizzardColor == true)
  for _, texture in ipairs(textures) do
    texture:SetDesaturated(desaturated)
  end
end

local function ConfigureProc(proc, width, height, design)
  local burst = not (design and design.burst == false)
  proc.hasBurst = burst
  if burst and not proc.burstGroup then
    CreateProcBurst(proc)
  end

  local speed = GetDesignNumber(design, "speed")
  local artSize = (math_min(width, height) + PROC_PADDING * 2) * GetDesignNumber(design, "size")
  local sliced = LayoutArtLayer(proc.loop, proc.frame, width, height, artSize)

  if burst then
    LayoutArtSlices(
      proc.burstSlices,
      proc.frame,
      width,
      height,
      artSize * PROC_BURST_SCALE,
      0.5 - (0.5 - ART_CAP) / PROC_BURST_SCALE
    )
    for _, animation in ipairs(proc.burstAnimations) do
      animation:SetDuration(PROC_BURST_DURATION / speed)
    end
  end

  SetArtDesaturation(proc.textures, design)
  local loopGroups = ConfigureArtLoops(proc.loop, sliced, PROC_DURATION / speed)
  return burst and (sliced and proc.sliceBurstGroups or proc.fullBurstGroups) or loopGroups, loopGroups
end

local function CreateAnts(root)
  local frame = CreateStyleFrame(root)
  local textures = {}
  local halo = CreateArtLayer(frame, ANTS_HALO_ART, textures)
  local antsFrame = CreateStyleFrame(frame)
  local ants = CreateArtLayer(antsFrame, ANTS_ART, textures)
  return { frame = frame, halo = halo, ants = ants, groups = AddArtLoops(ants, ANTS_ART), textures = textures }
end

local function ConfigureAnts(ants, width, height, design)
  local size = math_min(width, height) * GetDesignNumber(design, "size")
  LayoutArtLayer(ants.halo, ants.frame, width, height, size * ANTS_HALO_SCALE)
  local sliced = LayoutArtLayer(ants.ants, ants.frame, width, height, size * ANTS_SCALE)
  SetArtDesaturation(ants.textures, design)
  return ConfigureArtLoops(ants.ants, sliced, ANTS_DURATION / GetDesignNumber(design, "speed"))
end

local function CreatePulse(root)
  local frame = CreateStyleFrame(root)
  local pulseFrame = CreateStyleFrame(frame)
  local rings = {}
  for ringIndex = 1, #PULSE_RING_ALPHA do
    local ring = {}
    for index = 1, 4 do
      ring[index] = pulseFrame:CreateTexture(nil, "ARTWORK", nil, 7)
      ring[index]:SetTexture(WHITE_TEXTURE)
    end
    rings[ringIndex] = ring
  end

  local group = pulseFrame:CreateAnimationGroup()
  group:SetLooping("BOUNCE")
  local fade = group:CreateAnimation("Alpha")
  fade:SetFromAlpha(1)
  fade:SetToAlpha(PULSE_LOW_ALPHA)
  fade:SetSmoothing("IN_OUT")
  return { frame = frame, pulseFrame = pulseFrame, rings = rings, fade = fade, groups = { group } }
end

local function ConfigurePulse(pulse, width, height, design, thickness)
  thickness = math_min(thickness, math_min(width, height) / 2)
  for ringIndex, ring in ipairs(pulse.rings) do
    AnchorOutline(ring, pulse.pulseFrame, (ringIndex - 1) * thickness, thickness)
  end
  pulse.fade:SetDuration(PULSE_DURATION / GetDesignNumber(design, "speed"))
  return pulse.groups
end

local function SetPulseColor(pulse, color)
  for ringIndex, ring in ipairs(pulse.rings) do
    for index = 1, 4 do
      ring[index]:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * PULSE_RING_ALPHA[ringIndex])
    end
  end
end

local function CreateSweep(root)
  local frame = CreateStyleFrame(root)
  frame:SetClipsChildren(true)
  local mover = CreateStyleFrame(frame)
  local halves = {}
  for index = 1, 2 do
    halves[index] = mover:CreateTexture(nil, "ARTWORK", nil, 7)
    halves[index]:SetTexture(WHITE_TEXTURE)
    halves[index]:SetBlendMode("ADD")
  end

  local group = mover:CreateAnimationGroup()
  group:SetLooping("REPEAT")
  local move = group:CreateAnimation("Translation")
  move:SetSmoothing("NONE")
  return { frame = frame, mover = mover, halves = halves, move = move, groups = { group } }
end

local function ConfigureSweep(sweep, width, height, design)
  local speed = GetDesignNumber(design, "speed")
  local vertical = height > width
  local length = math_max(width, height)
  local band = math_max(12, math_min(80, length * 0.4))
  local first, second = sweep.halves[1], sweep.halves[2]
  sweep.vertical = vertical
  first:ClearAllPoints()
  second:ClearAllPoints()

  if vertical then
    first:SetSize(width, band / 2)
    first:SetPoint("TOP", sweep.mover, "BOTTOM", 0, -band / 2)
    second:SetSize(width, band / 2)
    second:SetPoint("TOP", sweep.mover, "BOTTOM", 0, 0)
    sweep.move:SetOffset(0, length + band)
  else
    first:SetSize(band / 2, height)
    first:SetPoint("RIGHT", sweep.mover, "LEFT", -band / 2, 0)
    second:SetSize(band / 2, height)
    second:SetPoint("RIGHT", sweep.mover, "LEFT", 0, 0)
    sweep.move:SetOffset(length + band, 0)
  end
  sweep.move:SetDuration(SWEEP_DURATION / speed)
  sweep.move:SetEndDelay(SWEEP_PAUSE / speed)
  return sweep.groups
end

local function SetSweepColor(sweep, color)
  local clear = CreateColor(color[1], color[2], color[3], 0)
  local bright = CreateColor(color[1], color[2], color[3], color[4] or 1)
  local orientation = sweep.vertical and "VERTICAL" or "HORIZONTAL"
  sweep.halves[1]:SetGradient(orientation, clear, bright)
  sweep.halves[2]:SetGradient(orientation, bright, clear)
end

local STYLE_BUILDERS = {
  PIXEL = { create = CreatePixel, configure = ConfigurePixel },
  AUTOCAST = { create = CreateAutocast, configure = ConfigureAutocast },
  PROC = { create = CreateProc, configure = ConfigureProc },
  ANTS = { create = CreateAnts, configure = ConfigureAnts },
  PULSE = { create = CreatePulse, configure = ConfigurePulse, setColor = SetPulseColor },
  SHINE = { create = CreateSweep, configure = ConfigureSweep, setColor = SetSweepColor },
}

-- Whether the aura is active can be secret, so the aura button starts and stops these groups itself.
-- Refresh glows play while the aura can be refreshed without losing time.
local function SetAuraGroups(glow, groups)
  if glow.auraGroups == groups then
    return
  end

  local auraButton = glow.auraButton
  if glow.auraGroups then
    for _, group in ipairs(glow.auraGroups) do
      if glow.isRefresh then
        auraButton:RemovePandemicActiveAnimation(group)
      else
        auraButton:RemoveAuraShownAnimation(group)
      end
    end
  end
  glow.auraGroups = groups
  if groups then
    for _, group in ipairs(groups) do
      if glow.isRefresh then
        auraButton:AddPandemicActiveAnimation(group)
      else
        auraButton:AddAuraShownAnimation(group)
      end
    end
  end
end

local function PlayLoops(glow)
  if glow.loopGroups then
    for _, group in ipairs(glow.loopGroups) do
      group:Play()
    end
  end
end

function Glow.Configure(glow, width, height, style, color, design, thickness)
  width = math_max(1, tonumber(width) or 1)
  height = math_max(1, tonumber(height) or 1)
  design = type(design) == "table" and design or nil
  style = Glow.ResolveStyle(style, design)
  local calm = Glow.IsCalm()
  if calm and STYLES_CALMED_AS_PULSE[style] then
    if Glow.UsesBlizzardColor(style, design) then
      color = { Glow.PROC_COLOR[1], Glow.PROC_COLOR[2], Glow.PROC_COLOR[3], color[4] }
    end
    style = "PULSE"
  end
  glow.style = style

  for name, parts in pairs(glow.styles) do
    for _, group in ipairs(parts.groups) do
      group:Stop()
    end
    parts.frame:SetAlpha(name == style and 1 or 0)
  end

  local builder = STYLE_BUILDERS[style]
  if not builder then
    glow.loopGroups = nil
    if glow.auraButton then
      SetAuraGroups(glow, nil)
    end
    return
  end

  local parts = glow.styles[style]
  if not parts then
    parts = builder.create(glow.root)
    glow.styles[style] = parts
  end

  local range = DESIGN_RANGES.thickness
  thickness = tonumber(thickness) or GetDesignNumber(design, "thickness")
  thickness = math_max(range[2], math_min(range[3], thickness))
  local auraGroups, loopGroups = builder.configure(parts, width, height, design, thickness)
  if calm then
    auraGroups, loopGroups = nil, nil
  end
  if glow.auraButton then
    SetAuraGroups(glow, auraGroups)
  end

  if builder.setColor then
    builder.setColor(parts, color)
  else
    if Glow.UsesBlizzardColor(style, design) then
      color = { 1, 1, 1, color[4] }
    end
    for _, texture in ipairs(parts.textures) do
      SetTextureColor(texture, color)
    end
  end

  glow.loopGroups = loopGroups or auraGroups
  PlayLoops(glow)
end

-- Aura buttons play the burst themselves. Glow.Show plays it for other frames.
function Glow.PlayBurst(glow)
  local proc = glow.styles.PROC
  if glow.style == "PROC" and proc.hasBurst then
    proc.burstGroup:Play()
  end
end

local function CreateRoot(frame, levelOffset)
  local root = CreateFrame("Frame", nil, frame)
  root:SetAllPoints(frame)
  root:SetFrameLevel(frame:GetFrameLevel() + levelOffset)
  root:EnableMouse(false)
  return root
end

function Glow.Create(button, width, height, style, color, design, thickness)
  local glow = {
    auraButton = button.AddAuraShownAnimation and button or nil,
    root = CreateRoot(button, 8),
    styles = {},
  }
  if not glow.auraButton then
    glow.root:SetScript("OnShow", function()
      PlayLoops(glow)
    end)
  end
  Glow.Configure(glow, width, height, style, color, design, thickness)
  return glow
end

-- Aura buttons only. Blizzard shows the region while the aura is in its refresh window, so the
-- timing never has to be read. Returns the glow, or nil while none has been needed.
function Glow.ConfigureRefresh(glow, button, width, height, style, color, design)
  if not glow then
    if style == nil or style == "NONE" then
      return nil
    end
    glow = { auraButton = button, isRefresh = true, root = CreateRoot(button, 10), styles = {} }
    button:AddPandemicRegion(glow.root)
  end
  Glow.Configure(glow, width, height, style or "NONE", color or Glow.REFRESH_COLOR, design)
  return glow
end

local function ConfigureShownGlow(glow, width, height)
  glow.width = width
  glow.height = height
  Glow.Configure(glow, width, height, glow.savedStyle, glow.color, glow.design)
end

-- For frames that are not aura buttons. The glow follows the size of the frame and stays hidden
-- until Glow.Show.
function Glow.Attach(frame, levelOffset)
  local root = CreateRoot(frame, levelOffset)
  local glow = { frame = frame, root = root, styles = {}, color = {}, shown = false }
  root:Hide()
  -- Animations stop while their frame is hidden, also when only a parent is hidden.
  root:SetScript("OnShow", function()
    PlayLoops(glow)
  end)
  root:SetScript("OnSizeChanged", function()
    local width, height = frame:GetSize()
    if glow.shown and (glow.width ~= width or glow.height ~= height) then
      ConfigureShownGlow(glow, width, height)
    end
  end)
  return glow
end

function Glow.Hide(glow)
  if glow.shown then
    glow.shown = false
    glow.root:Hide()
  end
end

function Glow.Show(glow, style, color, design)
  if style == nil or style == "NONE" then
    Glow.Hide(glow)
    return
  end

  local r = color and tonumber(color[1] or color.r) or 1
  local g = color and tonumber(color[2] or color.g) or 1
  local b = color and tonumber(color[3] or color.b) or 1
  local a = color and tonumber(color[4] or color.a) or 1
  local current = glow.color
  local width, height = glow.frame:GetSize()
  if glow.savedStyle ~= style or glow.design ~= design
    or glow.width ~= width or glow.height ~= height
    or current[1] ~= r or current[2] ~= g or current[3] ~= b or current[4] ~= a
  then
    current[1], current[2], current[3], current[4] = r, g, b, a
    glow.savedStyle = style
    glow.design = design
    ConfigureShownGlow(glow, width, height)
  end

  if not glow.shown then
    glow.shown = true
    glow.root:Show()
    Glow.PlayBurst(glow)
  end
end

-- The duration's state can be secret, so the alpha setter has to evaluate it.
function Glow.HideDuringCooldown(glow, duration)
  if duration then
    glow.root:SetAlphaFromBoolean(duration:IsActive(), 0, 1)
  else
    glow.root:SetAlpha(1)
  end
end

-- context: GetStyle, GetDesign, SetDesign, GetColor, SetColor, and GetThickness with SetThickness
-- where the thickness has its own saved setting. GetStyle returns NONE while the glow is off.
function Glow.AddDesignOptions(args, prefix, order, context)
  local function GetStyle()
    return Glow.ResolveStyle(context.GetStyle(), context.GetDesign())
  end

  local function HiddenUnless(styles)
    return function()
      return not styles[GetStyle()]
    end
  end

  local function SetValue(key, value)
    local design = CopyDesign(context.GetDesign())
    design[key] = value
    context.SetDesign(design)
  end

  local function AddRange(suffix, key, name, styles, offset, step, isPercent, desc, read, write)
    local range = DESIGN_RANGES[key]
    args[prefix .. suffix] = CustomRows:Range(key, {
      name = name,
      desc = desc,
      order = order + offset,
      min = range[2],
      max = range[3],
      step = step,
      isPercent = isPercent,
      arg = { puiGlowDesign = true },
      hidden = HiddenUnless(styles),
      read = read or function() return GetDesignNumber(context.GetDesign(), key) end,
      write = write or function(_, value) SetValue(key, value) end,
    })
  end

  local function AddToggle(suffix, key, name, styles, offset, default, desc)
    args[prefix .. suffix] = CustomRows:Toggle(key, {
      name = name,
      desc = desc,
      order = order + offset,
      default = default,
      arg = { puiGlowDesign = true },
      hidden = HiddenUnless(styles),
      read = function()
        local design = context.GetDesign()
        return design and design[key]
      end,
      write = function(_, value) SetValue(key, value) end,
    })
  end

  args[prefix .. "Opacity"] = CustomRows:Opacity("opacity", {
    name = "Glow opacity",
    order = order + 0.01,
    min = 0.1,
    arg = { puiGlowDesign = true },
    hidden = HiddenUnless(STYLE_VALUES),
    read = function()
      local color = context.GetColor()
      return tonumber(color[4] or color.a) or 1
    end,
    write = function(_, value)
      local color = context.GetColor()
      context.SetColor({ color[1] or color.r, color[2] or color.g, color[3] or color.b, value })
    end,
  })
  AddRange("Speed", "speed", "Glow speed", STYLE_VALUES, 0.02, 0.05, true)

  AddRange("Size", "size", "Glow size", ART_STYLES, 0.03, 0.05, true)
  AddToggle("Burst", "burst", "Start burst", { PROC = true }, 0.04, true,
    "Play a burst when the glow starts. Not shown in bar previews.")
  AddToggle("BlizzardColor", "blizzardColor", "Use Blizzard's glow color", ART_STYLES, 0.05, false)

  AddRange("Lines", "lines", "Number of lines", { PIXEL = true }, 0.03, 1, nil, "More lines sit closer together.")
  AddRange("Length", "length", "Line length", { PIXEL = true }, 0.04, 1)
  AddRange("Thickness", "thickness", "Glow thickness", { PIXEL = true, PULSE = true }, 0.05, 1, nil, nil,
    context.GetThickness, context.SetThickness and function(_, value) context.SetThickness(value) end)
  AddToggle("Border", "border", "Dark edge", { PIXEL = true }, 0.06, true, "Show a dark edge behind the lines.")

  AddRange("Dots", "dots", "Number of dots", { AUTOCAST = true }, 0.03, 1, nil, "More dots sit closer together.")
  AddRange("DotSize", "dotSize", "Dot size", { AUTOCAST = true }, 0.04, 0.05, true)
end

-- Style, color and design options for a glow saved as <field>Style, <field>Color and <field>Design.
-- context: name, desc, colorName, defaultStyle, defaultColor, Get(key), Set(key, value),
-- Refresh(styleChanged) and IsHidden(). Overrides also have shared, the settings they follow while
-- unset, and sharedLabel. With keepColorRow the color stays visible, grayed out, while the glow is off.
function Glow.AddOptions(args, field, order, context)
  local styleKey, colorKey, designKey = field .. "Style", field .. "Color", field .. "Design"

  local function GetStyle()
    return context.Get(styleKey) or context.shared and "NONE" or context.defaultStyle
  end

  local function GetColor()
    return context.Get(colorKey) or context.defaultColor
  end

  local values = Glow.GetStyleValues(context.defaultStyle == "NONE")
  if context.shared then
    values[INHERIT_VALUE] = context.sharedLabel
  end

  args[styleKey] = CustomRows:Select(styleKey, {
    name = context.name,
    desc = context.desc,
    order = order,
    values = values,
    hidden = context.IsHidden,
    read = function()
      if context.shared and context.Get(styleKey) == nil then
        return INHERIT_VALUE
      end
      return Glow.ResolveStyle(GetStyle(), context.Get(designKey))
    end,
    write = function(_, value)
      if value == INHERIT_VALUE then
        context.Set(styleKey, nil)
        context.Set(colorKey, nil)
        context.Set(designKey, nil)
        context.Refresh(true)
        return
      end

      local design = context.Get(designKey)
      if context.shared and context.Get(styleKey) == nil then
        design = context.shared[designKey]
        context.Set(colorKey, context.shared[colorKey])
      end
      local style
      style, design = Glow.StoreStyle(value, design)
      context.Set(designKey, design)
      context.Set(styleKey, (style ~= "NONE" or context.shared) and style or nil)
      context.Refresh(true)
    end,
  })
  args[colorKey] = CustomRows:Color(colorKey, {
    name = context.colorName,
    order = order + 0.01,
    hidden = function()
      return context.IsHidden() or not context.keepColorRow and GetStyle() == "NONE"
    end,
    disabled = function()
      return GetStyle() == "NONE" or Glow.UsesBlizzardColor(GetStyle(), context.Get(designKey))
    end,
    read = GetColor,
    write = function(_, color)
      context.Set(colorKey, color)
      context.Refresh()
    end,
  })
  Glow.AddDesignOptions(args, field, order + 0.02, {
    GetStyle = function()
      return context.IsHidden() and "NONE" or GetStyle()
    end,
    GetDesign = function()
      return context.Get(designKey)
    end,
    SetDesign = function(design)
      context.Set(designKey, design)
      context.Refresh()
    end,
    GetColor = GetColor,
    SetColor = function(color)
      context.Set(colorKey, color)
      context.Refresh()
    end,
  })
end

local P = select(1, ns.Pleebug:DropIn(Glow, { name = "Core.Glow" }))
Glow.Create = P:Def("Glow.Create", Glow.Create)
Glow.Configure = P:Def("Glow.Configure", Glow.Configure)
Glow.ConfigureRefresh = P:Def("Glow.ConfigureRefresh", Glow.ConfigureRefresh)
Glow.Show = P:Def("Glow.Show", Glow.Show)
Glow.Hide = P:Def("Glow.Hide", Glow.Hide)
Glow.HideDuringCooldown = P:Def("Glow.HideDuringCooldown", Glow.HideDuringCooldown)
