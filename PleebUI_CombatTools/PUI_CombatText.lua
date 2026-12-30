local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local CombatText = {}
ns.CombatText = CombatText

local GetQ = ns.QualityAPI.GetDB
local displays = {}

function CombatText.SetFont(text, size)
  ns.Theme.SetRuntimeFont(
    text,
    ns.OptionsUtil.FetchFontPath(nil, true),
    ns.Theme.ResolveFontSize(size, "qualityOfLife"),
    "OUTLINE"
  )
end

function CombatText.AddLine(parent)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  text:SetPoint("CENTER", parent, "CENTER")
  text:SetJustifyH("CENTER")
  text:SetJustifyV("MIDDLE")
  parent.lines = parent.lines or {}
  parent.lines[#parent.lines + 1] = text
  return text
end

local function ApplyAnchor(frame)
  local anchor = GetQ()[frame.options.anchorKey]
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", anchor.x, anchor.y)
end

local function SetFontSize(frame, size)
  frame.fontSize = size
  for index = 1, #frame.lines do CombatText.SetFont(frame.lines[index], size) end
end

-- A movable line of text. Its position and font size are saved in the convenience settings.
-- options: name, template, width, height, moverKey, label, description, optionsTab, anchorKey, defaults,
--   sizeKey, minSize, maxSize, isAvailable, defaultVisibility, smartSnap, onPreviewVisibilityChanged
function CombatText.Create(options)
  local frame = CreateFrame("Frame", options.name, UIParent, options.template)
  frame.options = options
  frame.ApplyAnchor = ApplyAnchor
  frame.SetFontSize = SetFontSize
  frame:SetSize(options.width, options.height)
  frame:SetFrameStrata("LOW")
  frame:SetFrameLevel(1)
  frame:EnableMouse(false)
  frame.text = CombatText.AddLine(frame)
  frame:SetFontSize(GetQ()[options.sizeKey])
  frame:ApplyAnchor()
  displays[#displays + 1] = frame

  ns.FrameUtil:RegisterMover(options.moverKey, frame, {
    label = options.label,
    defaultVisibility = options.defaultVisibility,
    isAvailable = options.isAvailable,
    onPreviewVisibilityChanged = options.onPreviewVisibilityChanged,
    moduleKey = "quality",
    moduleLabel = "Combat Tools",
    optionsString = "CombatTools," .. options.optionsTab,
    smartSnap = options.smartSnap,
    savePosition = function()
      local x, y = ns.FrameUtil.GetMoverOffsets(frame)
      GetQ()[options.anchorKey] = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end,
    resetPosition = function()
      GetQ()[options.anchorKey] = { x = options.defaults.x, y = options.defaults.y }
      frame:ApplyAnchor()
    end,
    quickSettings = function()
      return {
        ownerKey = options.moverKey,
        title = options.label,
        description = options.description,
        controls = {
          {
            type = "slider",
            label = "Font size",
            min = options.minSize,
            max = options.maxSize,
            step = 1,
            get = function() return GetQ()[options.sizeKey] end,
            set = function(value)
              value = ns.Util.Clamp(value, options.minSize, options.maxSize)
              GetQ()[options.sizeKey] = value
              frame:SetFontSize(value)
            end,
          },
        },
      }
    end,
  })
  return frame
end

function CombatText.RefreshFonts()
  for index = 1, #displays do displays[index]:SetFontSize(displays[index].fontSize) end
end
