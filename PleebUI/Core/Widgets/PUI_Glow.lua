local _, ns = ...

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

local WHITE_TEXTURE = [[Interface\Buttons\WHITE8X8]]
local SHINE_DOT_TEXTURE = [[Interface\Artifacts\Artifacts]]
local SHINE_DOT_COORDS = { 0.8115234375, 0.9169921875, 0.8798828125, 0.9853515625 }
local PROC_LOOP_ATLAS = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
local PROC_BURST_ATLAS = "UI-HUD-ActionBar-Proc-Start-Flipbook"
local PIXEL_EDGE_TEXTURES = 10
local PIXEL_PERIOD = 4
local AUTOCAST_SIZES = { 7, 6, 5, 4 }
local AUTOCAST_PERIOD = 4
local PROC_DURATION = 1
local PROC_PADDING = 8
local PROC_CAP = 0.3
local PROC_BURST_DURATION = 0.7
local PROC_BURST_SCALE = 150 / 42 / 1.4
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
}

local DESIGN_RANGES = {
  speed = { 1, 0.25, 3 },
  size = { 1, 0.8, 1.5 },
  lines = { 8, 2, 16 },
  length = { 12, 2, 40 },
  thickness = { 2, 1, 8 },
  dots = { 8, 2, 12 },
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

-- Releases without Pulse and Shine reset unknown styles to None. Those styles are saved as PIXEL,
-- with the real style in the design, so these releases still show a glow.
function Glow.ResolveStyle(style, design)
  if style == "PIXEL" and type(design) == "table" and STYLE_VALUES[design.style] then
    return design.style
  end
  return style
end

function Glow.StoreStyle(style, design)
  if style == "PULSE" or style == "SHINE" then
    design = design or {}
    design.style = style
    return "PIXEL", design
  end
  if design then
    design.style = nil
  end
  return style, design
end

function Glow.UsesBlizzardColor(style, design)
  return Glow.ResolveStyle(style, design) == "PROC" and design ~= nil and design.blizzardColor == true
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

local function ConfigureFlipbook(flipbook)
  flipbook:SetFlipBookRows(6)
  flipbook:SetFlipBookColumns(5)
  flipbook:SetFlipBookFrames(30)
  flipbook:SetFlipBookFrameWidth(0)
  flipbook:SetFlipBookFrameHeight(0)
end

local function CreateProcTexture(parent, atlas, textures)
  local texture = parent:CreateTexture(nil, "ARTWORK", nil, 7)
  texture:SetAtlas(atlas)
  texture:SetBlendMode("ADD")
  textures[#textures + 1] = texture
  return texture
end

local function CreateProcLoop(texture)
  local group = texture:CreateAnimationGroup()
  group:SetLooping("REPEAT")
  local flipbook = group:CreateAnimation("FlipBook")
  ConfigureFlipbook(flipbook)
  return { group = group, flipbook = flipbook }
end

local function CreateProcSlices(parent, atlas, textures)
  local slices = {}
  for index = 1, 3 do
    local clip = CreateFrame("Frame", nil, parent)
    clip:SetClipsChildren(true)
    local holder = CreateFrame("Frame", nil, clip)
    holder:SetAllPoints(clip)
    slices[index] = { clip = clip, texture = CreateProcTexture(holder, atlas, textures) }
  end
  return slices
end

local function CreateProc(root)
  local frame = CreateStyleFrame(root)
  local loopFrame = CreateStyleFrame(frame)
  local textures = {}
  local full = CreateProcTexture(loopFrame, PROC_LOOP_ATLAS, textures)
  local slices = CreateProcSlices(loopFrame, PROC_LOOP_ATLAS, textures)
  local fullLoops = { CreateProcLoop(full) }
  local sliceLoops, sliceGroups = {}, {}
  local groups = { fullLoops[1].group }
  for index = 1, 3 do
    sliceLoops[index] = CreateProcLoop(slices[index].texture)
    sliceGroups[index] = sliceLoops[index].group
    groups[#groups + 1] = sliceGroups[index]
  end

  return {
    frame = frame,
    loopFrame = loopFrame,
    full = full,
    fullLoops = fullLoops,
    fullGroups = { fullLoops[1].group },
    slices = slices,
    sliceLoops = sliceLoops,
    sliceGroups = sliceGroups,
    groups = groups,
    textures = textures,
  }
end

-- The loop stays hidden until the burst has finished.
local function CreateProcBurst(proc)
  local frame = CreateStyleFrame(proc.frame)
  frame:SetAlpha(0)
  local slices = CreateProcSlices(frame, PROC_BURST_ATLAS, proc.textures)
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
    ConfigureFlipbook(flipbook)
    animations[index + 2] = flipbook
  end

  proc.burstSlices = slices
  proc.burstAnimations = animations
  proc.burstGroup = group
  proc.fullBurstGroups = { proc.fullGroups[1], group }
  proc.sliceBurstGroups = { proc.sliceGroups[1], proc.sliceGroups[2], proc.sliceGroups[3], group }
  proc.groups[#proc.groups + 1] = group
end

-- The proc art has a transparent margin that grows when it is stretched, which pulls the glow
-- inward on bars. The ends keep their proportions and only the middle of the art is stretched.
local function LayoutProcSlices(slices, frame, width, height, artSize, cap)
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

local function ConfigureProc(proc, width, height, design)
  local burst = not (design and design.burst == false)
  proc.hasBurst = burst
  if burst and not proc.burstGroup then
    CreateProcBurst(proc)
  end

  local speed = GetDesignNumber(design, "speed")
  local shortSide = math_min(width, height)
  local artSize = (shortSide + PROC_PADDING * 2) * GetDesignNumber(design, "size")
  local sliced = width ~= height
  proc.full:SetShown(not sliced)
  for index = 1, 3 do
    proc.slices[index].clip:SetShown(sliced)
  end

  if sliced then
    LayoutProcSlices(proc.slices, proc.frame, width, height, artSize, PROC_CAP)
  else
    local padding = (artSize - shortSide) / 2
    proc.full:ClearAllPoints()
    proc.full:SetPoint("TOPLEFT", proc.frame, "TOPLEFT", -padding, padding)
    proc.full:SetPoint("BOTTOMRIGHT", proc.frame, "BOTTOMRIGHT", padding, -padding)
  end

  if burst then
    LayoutProcSlices(
      proc.burstSlices,
      proc.frame,
      width,
      height,
      artSize * PROC_BURST_SCALE,
      0.5 - (0.5 - PROC_CAP) / PROC_BURST_SCALE
    )
    for _, animation in ipairs(proc.burstAnimations) do
      animation:SetDuration(PROC_BURST_DURATION / speed)
    end
  end

  local desaturated = not (design and design.blizzardColor == true)
  for _, texture in ipairs(proc.textures) do
    texture:SetDesaturated(desaturated)
  end
  local loopGroups = sliced and proc.sliceGroups or proc.fullGroups
  for _, loop in ipairs(sliced and proc.sliceLoops or proc.fullLoops) do
    loop.flipbook:SetDuration(PROC_DURATION / speed)
  end
  return burst and (sliced and proc.sliceBurstGroups or proc.fullBurstGroups) or loopGroups, loopGroups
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
  PULSE = { create = CreatePulse, configure = ConfigurePulse, setColor = SetPulseColor },
  SHINE = { create = CreateSweep, configure = ConfigureSweep, setColor = SetSweepColor },
}

-- Whether the aura is active can be secret, so the aura button starts and stops these groups itself.
local function SetAuraGroups(glow, groups)
  if glow.auraGroups == groups then
    return
  end

  local auraButton = glow.auraButton
  if glow.auraGroups then
    for _, group in ipairs(glow.auraGroups) do
      auraButton:RemoveAuraShownAnimation(group)
    end
  end
  glow.auraGroups = groups
  if groups then
    for _, group in ipairs(groups) do
      auraButton:AddAuraShownAnimation(group)
    end
  end
end

function Glow.Configure(glow, width, height, style, color, design, thickness)
  width = math_max(1, tonumber(width) or 1)
  height = math_max(1, tonumber(height) or 1)
  design = type(design) == "table" and design or nil
  style = Glow.ResolveStyle(style, design)
  glow.style = style

  for name, parts in pairs(glow.styles) do
    for _, group in ipairs(parts.groups) do
      group:Stop()
    end
    parts.frame:SetAlpha(name == style and 1 or 0)
  end

  local builder = STYLE_BUILDERS[style]
  if not builder then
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

  for _, group in ipairs(loopGroups or auraGroups) do
    group:Play()
  end
end

-- Aura buttons play the burst themselves. Other frames call this when their effect starts.
function Glow.PlayBurst(glow)
  local proc = glow.styles.PROC
  if glow.style == "PROC" and proc.hasBurst then
    proc.burstGroup:Play()
  end
end

function Glow.Create(button, width, height, style, color, design, thickness)
  local root = CreateFrame("Frame", nil, button)
  root:SetAllPoints(button)
  root:SetFrameLevel(button:GetFrameLevel() + 8)
  root:EnableMouse(false)
  local glow = {
    auraButton = button.AddAuraShownAnimation and button or nil,
    root = root,
    styles = {},
  }
  Glow.Configure(glow, width, height, style, color, design, thickness)
  return glow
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
    local design = context.GetDesign() or {}
    design[key] = value
    context.SetDesign(design)
  end

  local function AddRange(suffix, key, name, styles, offset, step, isPercent, desc)
    local range = DESIGN_RANGES[key]
    args[prefix .. suffix] = {
      type = "range",
      name = name,
      desc = desc,
      order = order + offset,
      min = range[2],
      max = range[3],
      step = step,
      isPercent = isPercent,
      arg = { puiGlowDesign = true },
      hidden = HiddenUnless(styles),
      get = function()
        return GetDesignNumber(context.GetDesign(), key)
      end,
      set = function(_, value)
        SetValue(key, value)
      end,
    }
  end

  local function AddToggle(suffix, key, name, styles, offset, default, desc)
    args[prefix .. suffix] = {
      type = "toggle",
      name = name,
      desc = desc,
      order = order + offset,
      arg = { puiGlowDesign = true },
      hidden = HiddenUnless(styles),
      get = function()
        local design = context.GetDesign()
        if design and design[key] ~= nil then
          return design[key] == true
        end
        return default
      end,
      set = function(_, value)
        SetValue(key, value == true)
      end,
    }
  end

  args[prefix .. "Opacity"] = {
    type = "range",
    name = "Glow opacity",
    order = order + 0.01,
    min = 0.1,
    max = 1,
    step = 0.05,
    isPercent = true,
    arg = { puiGlowDesign = true },
    hidden = HiddenUnless(STYLE_VALUES),
    get = function()
      local color = context.GetColor()
      return tonumber(color[4] or color.a) or 1
    end,
    set = function(_, value)
      local color = context.GetColor()
      context.SetColor({ color[1] or color.r, color[2] or color.g, color[3] or color.b, value })
    end,
  }
  AddRange("Speed", "speed", "Glow speed", STYLE_VALUES, 0.02, 0.05, true)

  AddRange("Size", "size", "Glow size", { PROC = true }, 0.03, 0.05, true)
  AddToggle("Burst", "burst", "Start burst", { PROC = true }, 0.04, true,
    "Play a burst when the buff appears. Not shown in bar previews.")
  AddToggle("BlizzardColor", "blizzardColor", "Use Blizzard's glow color", { PROC = true }, 0.05, false)

  AddRange("Lines", "lines", "Number of lines", { PIXEL = true }, 0.03, 1, nil, "More lines sit closer together.")
  AddRange("Length", "length", "Line length", { PIXEL = true }, 0.04, 1)
  AddRange("Thickness", "thickness", "Glow thickness", { PIXEL = true, PULSE = true }, 0.05, 1)
  if context.SetThickness then
    local thickness = args[prefix .. "Thickness"]
    thickness.get = context.GetThickness
    thickness.set = function(_, value) context.SetThickness(value) end
  end
  AddToggle("Border", "border", "Dark edge", { PIXEL = true }, 0.06, true, "Show a dark edge behind the lines.")

  AddRange("Dots", "dots", "Number of dots", { AUTOCAST = true }, 0.03, 1, nil, "More dots sit closer together.")
  AddRange("DotSize", "dotSize", "Dot size", { AUTOCAST = true }, 0.04, 0.05, true)
end

local P = select(1, ns.Pleebug:DropIn(Glow, { name = "Core.Glow" }))
Glow.Create = P:Def("Glow.Create", Glow.Create)
Glow.Configure = P:Def("Glow.Configure", Glow.Configure)
