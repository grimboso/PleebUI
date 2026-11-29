local _, ns = ...

local Addon = ns.Addon
local Theme = ns.Theme
local OptionsUtil = ns.OptionsUtil
local Skin = {}
ns.ChatBubbleSkin = Skin

local events = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE",
  "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE",
  "CHAT_MSG_MONSTER_PARTY", "CHAT_MSG_MONSTER_WHISPER",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
}
local chromeKeys = {
  "Center", "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
  "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Tail",
}
local driver = CreateFrame("Frame")
local states = setmetatable({}, { __mode = "k" })
local modified = setmetatable({}, { __mode = "k" })
local config, fontPath, scanTimer
local scanning = false
local scanPasses = 0

local function Settings()
  return Addon.db.profile.blizzardFonts.chatBubbles
end

local function GetHolder(bubble)
  if bubble:IsForbidden() or bubble:IsProtected() then return end
  local holder = bubble:GetChildren()
  if holder and not holder:IsForbidden() and not holder:IsProtected() then
    return holder
  end
end

local function RestoreChrome(state)
  if not state.chrome then return end
  for texture, alpha in pairs(state.chrome) do
    texture:SetAlpha(alpha)
  end
  state.chrome = nil
  state.fill:Hide()
  for _, edge in ipairs(state.edges) do edge:Hide() end
end

local function RestoreFont(state, label)
  if not state.font then return end
  label:SetFont(unpack(state.font))
  state.font = nil
end

local function ApplyChrome(state, holder, label)
  if not state.chrome then
    local chrome = {}
    for _, key in ipairs(chromeKeys) do
      local texture = holder[key]
      if not texture then return end
      local alpha = texture:GetAlpha()
      if issecretvalue(alpha) then return end
      chrome[texture] = alpha
    end
    state.chrome = chrome
    for texture in pairs(chrome) do texture:SetAlpha(0) end
  end

  if not state.fill then
    state.fill = holder:CreateTexture(nil, "BACKGROUND", nil, 0)
    state.edges = {}
    for i = 1, 4 do
      state.edges[i] = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
    end
  end

  local fill = state.fill
  local color = config.backgroundColor
  fill:ClearAllPoints()
  fill:SetPoint("TOPLEFT", label, "TOPLEFT", -config.paddingX, config.paddingY)
  fill:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", config.paddingX, -config.paddingY)
  fill:SetColorTexture(color[1], color[2], color[3], config.backgroundOpacity)
  fill:SetShown(config.background)

  local top, bottom, left, right = unpack(state.edges)
  local size = config.borderSize
  top:SetPoint("TOPLEFT", fill, "TOPLEFT")
  top:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
  top:SetHeight(size)
  bottom:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  bottom:SetHeight(size)
  left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
  left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
  left:SetWidth(size)
  right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
  right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
  right:SetWidth(size)
  color = config.borderColor
  for _, edge in ipairs(state.edges) do
    edge:SetColorTexture(color[1], color[2], color[3], 1)
    edge:SetShown(config.border)
  end
end

local function ApplyFont(state, label)
  if not fontPath then
    RestoreFont(state, label)
    return
  end
  local original = state.font
  if not original then
    local file, size, flags = label:GetFont()
    if issecretvalue(file) or issecretvalue(size) or issecretvalue(flags) or not file then return end
    original = { file, size, flags }
  end
  if label:SetFont(fontPath, math.max(1, original[2] + config.sizeOffset), config.flags) then
    state.font = original
  end
end

local function UpdateBubble(bubble, restore)
  local holder = GetHolder(bubble)
  local label = holder and holder.String
  if not label then return end
  local state = states[bubble]
  if not state then
    state = {}
    states[bubble] = state
  end
  if restore or not config.skinEnabled then
    RestoreChrome(state)
  else
    ApplyChrome(state, holder, label)
  end
  if restore then
    RestoreFont(state, label)
  else
    ApplyFont(state, label)
  end
  modified[bubble] = (state.chrome or state.font) and true or nil
end

local function DiscoverBubbles()
  for _, bubble in ipairs(C_ChatBubbles.GetAllChatBubbles()) do
    local state = states[bubble]
    if not modified[bubble] or (config.skinEnabled and not state.chrome) then
      UpdateBubble(bubble, false)
    end
  end
end

local function StopScan()
  if not scanTimer then return end
  scanTimer:Cancel()
  scanTimer = nil
end

local function Refresh(discoverNow)
  config = Settings()
  local wanted = config.skinEnabled or config.enabled
  local inInstance = IsInInstance()
  local discover = wanted and not inInstance
  fontPath = config.enabled and OptionsUtil.FetchFontPath(config.font, config.useGlobalFont) or nil

  if discover ~= scanning then
    scanning = discover
    discoverNow = discover
    for _, event in ipairs(events) do
      if scanning then driver:RegisterEvent(event) else driver:UnregisterEvent(event) end
    end
  end
  if not discover then StopScan() end
  for bubble in pairs(modified) do UpdateBubble(bubble, not discover) end
  if wanted or next(modified) then
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
  else
    driver:UnregisterEvent("PLAYER_ENTERING_WORLD")
  end
  if discover and discoverNow then DiscoverBubbles() end
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    driver:UnregisterEvent("PLAYER_LOGIN")
    Refresh(true)
  elseif not IsInInstance() then
    scanPasses = 2
    if scanTimer then return end
    -- The engine can finish creating a bubble after the chat event dispatch.
    DiscoverBubbles()
    scanTimer = C_Timer.NewTicker(0.02, function()
      if IsInInstance() then
        StopScan()
        return
      end
      DiscoverBubbles()
      scanPasses = scanPasses - 1
      if scanPasses == 0 then StopScan() end
    end)
  end
end)

hooksecurefunc(Addon, "StaggeredUpdateAll", function(_, flags)
  if IsLoggedIn() and flags and flags.profile then
    Theme.SeedBlizzardFontsDB(Addon.db.profile)
    Refresh(true)
  end
end)

hooksecurefunc(Theme, "RefreshAppliedFonts", function()
  if not scanning or not config.enabled or not config.useGlobalFont or IsInInstance() then return end
  local path = OptionsUtil.FetchFontPath(config.font, true)
  if path == fontPath then return end
  fontPath = path
  for bubble in pairs(modified) do
    local holder = GetHolder(bubble)
    if holder and holder.String then ApplyFont(states[bubble], holder.String) end
  end
end)

local function SetOption(info, value)
  Settings()[info[#info]] = value
  Refresh()
end

local function GetOption(info)
  return Settings()[info[#info]]
end

local function GetColor(info)
  return unpack(GetOption(info))
end

local function SetColor(info, r, g, b)
  SetOption(info, { r, g, b })
end

function Skin:GetOptions()
  local standardFont = Theme.STANDARD_FONT_KEY
  local function GetFontValues()
    local values = { [standardFont] = "Blizzard font", [""] = "Use global font" }
    for key, name in pairs(Theme.BuildGlobalFontList()) do values[key] = name end
    return values
  end
  return {
    type = "group", name = "Chat bubbles", order = 20, inline = true,
    get = GetOption, set = SetOption,
    args = {
      skinEnabled = {
        type = "toggle", name = "Skin chat bubble background and border", order = 1, width = "full",
        desc = "Changes the background and border of chat bubbles outside instances.",
      },
      background = { type = "toggle", name = "Show background", order = 2 },
      backgroundColor = { type = "color", name = "Background color", order = 3, get = GetColor, set = SetColor },
      backgroundOpacity = { type = "range", name = "Background opacity", order = 4, min = 0, max = 1, step = 0.05, isPercent = true },
      paddingX = { type = "range", name = "Horizontal padding", order = 5, min = 0, max = 32, step = 1 },
      paddingY = { type = "range", name = "Vertical padding", order = 6, min = 0, max = 32, step = 1 },
      border = { type = "toggle", name = "Show border", order = 7 },
      borderColor = { type = "color", name = "Border color", order = 8, get = GetColor, set = SetColor },
      borderSize = { type = "range", name = "Border thickness", order = 9, min = 1, max = 6, step = 1 },
      font = {
        type = "select", name = "Font", order = 10, dialogControl = "LSM30_Font", values = GetFontValues,
        desc = "Applies outside instances, including when the bubble background uses Blizzard's style.",
        get = function()
          local cfg = Settings()
          if not cfg.enabled then return standardFont end
          return cfg.useGlobalFont and "" or cfg.font
        end,
        set = function(_, value)
          local cfg = Settings()
          cfg.enabled = value ~= standardFont
          cfg.useGlobalFont = value == ""
          cfg.font = cfg.enabled and not cfg.useGlobalFont and value or nil
          Refresh()
        end,
      },
    },
  }
end
