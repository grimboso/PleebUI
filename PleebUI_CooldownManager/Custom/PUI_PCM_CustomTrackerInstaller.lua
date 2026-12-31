local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace

local Addon = ns.Addon
local Cooldowns = ns.Modules.CooldownManager
local Theme = ns.Theme
local OptionsUtil = ns.OptionsUtil
local AceHooks = ns.AceHooks
local AceGUI = LibStub("AceGUI-3.0")

local Installer = {}
ns.PCMCustomTrackerInstaller = Installer

local frame
local controls
local draft
local page = 1
local previewState = "COOLDOWN"
local previewTimer
local SchedulePreviewAdvance
local closeCallback
local createdTrackerKey
local requireAvailableSpell
local PREVIEW_SECONDS = 3
local WINDOW_WIDTH = 1220
local WINDOW_HEIGHT = 570
local CONTENT_WIDTH = 540
local guideSettings

local PAGES = {
  "Button or bar",
  "What to track",
  "Spell",
  "Look (optional)",
  "When to show it (optional)",
  "Active glow (optional)",
}
local SPELL_PAGE = 3
local MAX_SPELL_ID = 2147483647

local GLOW_STYLES = {
  NONE = "None",
  PROC = "Proc",
  PIXEL = "Pixel",
  AUTOCAST = "Autocast",
}

local GLOW_ORDER = { "NONE", "PROC", "PIXEL", "AUTOCAST" }

local CopyColor = ns.Util.CopyColor

local function NewDraft()
  return {
    presentation = "BUTTON",
    kind = "cooldown",
    auraTrackMode = "automatic",
    durationSource = "automatic",
    spellID = nil,
    maximum = 3,
    autoMaximum = true,
    width = 250,
    height = 25,
    orientation = "horizontal",
    fillDirection = "RIGHT",
    barMode = "fill",
    texture = "Pleebar",
    showText = true,
    showBarIcon = true,
    combatOnly = false,
    showOnlyWhenActive = false,
    showOnlyWhenMissing = false,
    showReady = true,
    showCooldown = true,
    showActive = true,
    customGlowEnabled = false,
    customGlowThickness = 2,
    readyAlpha = 100,
    cooldownAlpha = 100,
    activeAlpha = 100,
    desaturateReady = false,
    desaturateCooldown = false,
    desaturateActive = false,
    readyGlowStyle = "NONE",
    cooldownGlowStyle = "NONE",
    activeGlowStyle = "PROC",
    activeAuraSource = "CDM",
    activeAuraSpellID = nil,
    activeAuraHideViewerIcon = false,
    addColorShift = false,
    hideViewerIcon = false,
    icon = {
      size = 40,
      group = 0,
      visibility = "ALWAYS",
      combatOnly = false,
      outOfCombatAlpha = 0,
      readyAlpha = 100,
      onCooldownAlpha = 100,
      desaturateReady = false,
      desaturateCooldown = false,
      showSwipe = true,
      showDuration = true,
      showCount = true,
      showPips = false,
      showStackStrip = true,
      showTooltip = true,
      readyGlowStyle = "NONE",
      cooldownGlowStyle = "NONE",
      activeAuraEnabled = true,
      activeAuraAlpha = 100,
      activeAuraDesaturate = false,
      activeAuraGlowStyle = "PROC",
      readyGlowColor = { 0.25, 0.75, 1, 1 },
      cooldownGlowColor = { 1, 0.55, 0.1, 1 },
      activeAuraGlowColor = { 1, 0.55, 0.1, 1 },
    },
  }
end

function Installer:CreateDraft(kind)
  local value = NewDraft()
  value.kind = kind
  return value
end

local function GetSpellLabel(spellID)
  local name = C_Spell.GetSpellName(spellID)
  if not name then return "Spell " .. spellID end
  return string.format("|T%s:16:16:0:0|t %s (%d)", C_Spell.GetSpellTexture(spellID) or 134400, name, spellID)
end

local function GetSpellProblem(spellID)
  if not spellID then return "Choose a spell to create this tracker." end
  if not C_Spell.DoesSpellExist(spellID) then
    return "There is no spell with ID " .. spellID .. ". Check the number, or choose a spell from the list."
  end
end

function Installer:GetDraftChoices(value)
  local values, sorting, available = Cooldowns:GetCustomBarSpellDropdown(
    (value.kind == "stack" or value.kind == "duration") and "aura" or "cooldown")
  if value.kind == "charge" then
    local eligible = {}
    for _, entry in ipairs(ns.PCMAbilityCatalog:GetEntries()) do
      if entry.hasCharges == true then
        eligible[tostring(entry.chargeSpellID)] = true
        eligible[tostring(entry.staticDisplaySpellID)] = true
        eligible[tostring(entry.spellID)] = true
      end
    end
    local filteredValues, filteredSorting = { none = "Demonstration only" }, { "none" }
    for _, id in ipairs(sorting) do
      if eligible[id] then filteredValues[id] = values[id]; filteredSorting[#filteredSorting + 1] = id end
    end
    values, sorting = filteredValues, filteredSorting
  end
  local key = value.spellID and tostring(value.spellID)
  local canCreate = key ~= nil and values[key] ~= nil and available[key] == true
  if key and not values[key] then
    values[key] = GetSpellLabel(value.spellID)
    sorting[#sorting + 1] = key
  end
  local reason = GetSpellProblem(value.spellID)
  if not reason and not canCreate then
    reason = "You can't track this spell right now. Check your specialization, talents and tracked spells, or choose another spell."
  end
  return values, sorting, canCreate, reason
end

local function ShowsMissing()
  return draft.showOnlyWhenMissing and (draft.kind == "duration" or draft.kind == "stack")
end

local function DefaultPreviewState()
  if draft.kind == "charge" then
    return "RECHARGING"
  elseif draft.kind == "duration" or draft.kind == "stack" then
    return "ACTIVE"
  end
  return "COOLDOWN"
end

local function PreviewStates()
  if draft.kind == "duration" or draft.kind == "stack" then
    return { "ACTIVE", "INACTIVE" }
  end
  return { draft.kind == "charge" and "RECHARGING" or "COOLDOWN", "READY", "ACTIVE" }
end

local function PreviewStateLabel(state)
  if state == "ACTIVE" then
    return draft.kind == "duration" and draft.durationSource == "ground"
      and (ns.PCMCustomDurationSource.sourceValues.ground .. " active") or "Aura active"
  end
  if state == "READY" then return draft.kind == "charge" and "Full charges" or "Ready" end
  if state == "RECHARGING" then return "Recharging" end
  if state == "INACTIVE" then
    return draft.kind == "duration" and draft.durationSource == "ground"
      and (ns.PCMCustomDurationSource.sourceValues.ground .. " inactive") or "Aura inactive"
  end
  return "On cooldown"
end

local function ApplyPreviewState(state)
  if not frame or not draft then return end
  previewState = state
  frame.PreviewState:SetText(PreviewStateLabel(state))
  ns.PCMPreview.RenderInstallerDraft(frame.PreviewHost, draft, state)
  SchedulePreviewAdvance()
end

local function PreviewChanged(state)
  ApplyPreviewState(state or previewState)
end

local function NextPreviewState()
  local states = PreviewStates()
  local nextIndex = 1
  for index = 1, #states do
    if states[index] == previewState then
      nextIndex = index % #states + 1
      break
    end
  end
  ApplyPreviewState(states[nextIndex])
end

SchedulePreviewAdvance = function()
  if previewTimer then
    previewTimer:Cancel()
    previewTimer = nil
  end

  if not frame or not frame:IsShown() or not draft or not ns.OptionsMotion.IsEnabled() then
    return
  end

  previewTimer = C_Timer.NewTimer(PREVIEW_SECONDS, function()
    previewTimer = nil
    if frame:IsShown() and draft and ns.OptionsMotion.IsEnabled() then
      NextPreviewState()
    end
  end)
end

local function StopPreviewAdvance()
  if previewTimer then
    previewTimer:Cancel()
    previewTimer = nil
  end
end

local function ButtonWidth(widget, minimum)
  return math.max(minimum, math.ceil(widget.text:GetUnboundedStringWidth()) + 44)
end

local function ControlWidth()
  return Theme.GetOptionsWidgetColumns(CONTENT_WIDTH) > 1 and 235 or 490
end

local function AddHeading(text)
  local widget = AceGUI:Create("PUI_Heading")
  widget:SetText(text)
  widget:SetFullWidth(true)
  controls:AddChild(widget)
end

local function AddDescription(text)
  local widget = AceGUI:Create("PUI_Label")
  widget:SetText(text)
  widget:SetFullWidth(true)
  controls:AddChild(widget)
end

local function AddButton(text, callback)
  local widget = AceGUI:Create("PUI_Button")
  widget:SetUserData("keyboardKey", text)
  widget:SetText(text)
  widget:SetWidth(ButtonWidth(widget, 190))
  widget:SetCallback("OnClick", callback)
  controls:AddChild(widget)
  return widget
end

local function AddCheckbox(label, value, callback, state)
  local widget = AceGUI:Create("PUI_Checkbox")
  widget:SetUserData("keyboardKey", label)
  widget:SetLabel(label)
  widget:SetValue(value == true)
  widget:SetWidth(ControlWidth())
  widget:SetCallback("OnValueChanged", function(_, _, checked)
    callback(checked == true)
    PreviewChanged(state)
  end)
  controls:AddChild(widget)
  return widget
end

local function AddSlider(label, value, minimum, maximum, step, callback, state)
  local widget = AceGUI:Create("PUI_Slider")
  widget:SetUserData("keyboardKey", label)
  widget:SetLabel(label)
  local opacity = label:lower():find("opacity", 1, true) ~= nil
  widget:SetIsPercent(opacity)
  if opacity then
    widget:SetSliderValues(0, 1, step / 100)
    widget:SetValue(value / 100)
  else
    widget:SetSliderValues(minimum, maximum, step)
    widget:SetValue(value)
  end
  widget:SetWidth(ControlWidth())
  widget:SetCallback("OnValueChanged", function(_, _, selected)
    callback(opacity and selected * 100 or selected)
    PreviewChanged(state)
  end)
  controls:AddChild(widget)
  return widget
end

local function AddSizeSlider(label, field, value, callback)
  AddSlider(label, value, field.min, field.max, 1, function(selected) callback(math.floor(selected + 0.5)) end)
end

local function AddDropdown(label, values, sorting, value, callback, state)
  local widget = AceGUI:Create("PUI_Dropdown")
  widget:SetUserData("keyboardKey", label)
  widget:SetLabel(label)
  widget:SetList(values, sorting)
  widget:SetValue(value)
  widget:SetWidth(ControlWidth())
  widget:SetCallback("OnValueChanged", function(_, _, selected)
    callback(selected)
    PreviewChanged(state)
  end)
  controls:AddChild(widget)
  return widget
end

local function AddItemTooltips(dropdown, values)
  local hovered

  local function HideTooltip()
    if hovered and GameTooltip:GetOwner() == hovered then GameTooltip:Hide() end
  end

  for _, item in dropdown.pullout:IterateItems() do
    local key = item.userdata.value
    if key ~= "none" then
      item:SetCallback("OnEnter", function(widget)
        hovered = widget.frame
        GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
        GameTooltip:SetText(values[key])
        GameTooltip:Show()
      end)
      item:SetCallback("OnLeave", HideTooltip)
    end
  end
  -- Closing the list can hide a hovered row without an OnLeave.
  dropdown:SetCallback("OnClosed", HideTooltip)
end

local function AddEditBox(label, value, callback, state)
  local widget = AceGUI:Create("PUI_EditBox")
  widget:SetUserData("keyboardKey", label)
  widget:SetLabel(label)
  widget:SetText(value or "")
  widget:SetWidth(ControlWidth())
  widget:SetCallback("OnEnterPressed", function(_, _, entered)
    callback(entered)
    PreviewChanged(state)
  end)
  controls:AddChild(widget)
  return widget
end

local function AddColor(label, color, callback, state)
  local widget = AceGUI:Create("ColorPicker")
  widget:SetUserData("keyboardKey", label)
  widget:SetLabel(label)
  widget:SetHasAlpha(true)
  local rgba = CopyColor(color, { 1, 0.55, 0.1, 1 })
  widget:SetColor(rgba[1], rgba[2], rgba[3], rgba[4])
  widget:SetWidth(ControlWidth())
  widget:SetCallback("OnValueChanged", function(_, _, red, green, blue, alpha)
    callback({ red, green, blue, alpha or 1 })
    PreviewChanged(state)
  end)
  controls:AddChild(widget)
  return widget
end

local function BuildStatusbarList()
  local values = OptionsUtil.BuildStatusbarValues(false)
  local sorting = {}
  for key in pairs(values) do
    sorting[#sorting + 1] = key
  end
  table.sort(sorting, function(a, b)
    return tostring(values[a]) < tostring(values[b])
  end)
  return values, sorting
end

local function CreateWindowButton(parent, text, callback)
  local widget = AceGUI:Create("PUI_Button")
  widget:SetText(text)
  widget:SetCallback("OnClick", callback)
  widget.frame:SetParent(parent)
  widget.frame:Show()
  AceHooks.TakeOwnership(widget)
  return widget
end

local function SetPage(newPage)
  page = math.max(1, math.min(#PAGES, newPage))
  frame.PageTitle:SetText(string.format("Step %d of %d — %s", page, #PAGES, PAGES[page]))
  local keepFocus = page == frame.renderedPage
  frame.renderedPage = page
  controls:ReleaseChildren()
  controls:SetScroll(0)
  local spellValues, spellOrder, availabilityReason
  local canCreate
  if requireAvailableSpell then
    spellValues, spellOrder, canCreate, availabilityReason = Installer:GetDraftChoices(draft)
  else
    availabilityReason = GetSpellProblem(draft.spellID)
    canCreate = availabilityReason == nil
  end

  if page == 1 then
    AddHeading("Button or bar")
    AddDescription("A button is a square icon with a timer. A bar fills or drains over time. You can make one of each for the same spell.")
    AddButton("Button", function()
      draft.presentation = "BUTTON"
      PreviewChanged(DefaultPreviewState())
      SetPage(2)
    end)
    AddButton("Bar", function()
      draft.presentation = "BAR"
      draft.showOnlyWhenMissing = false
      PreviewChanged(DefaultPreviewState())
      SetPage(2)
    end)
    AddButton("Start over", function()
      draft = NewDraft()
      PreviewChanged(DefaultPreviewState())
      SetPage(1)
    end)
  elseif page == 2 then
    AddHeading("What to track")
    AddButton("Spell cooldown", function() draft.kind = "cooldown" PreviewChanged(DefaultPreviewState()) SetPage(SPELL_PAGE) end)
    AddDescription("Shows when a spell is ready again.")
    AddButton("Charge cooldown", function() draft.kind = "charge" PreviewChanged(DefaultPreviewState()) SetPage(SPELL_PAGE) end)
    AddDescription("For spells with charges. Shows how many you have and when the next one is ready.")
    AddButton("Aura stacks", function() draft.kind = "stack" draft.maximum = 3 PreviewChanged(DefaultPreviewState()) SetPage(SPELL_PAGE) end)
    AddDescription("Counts the stacks of a buff or debuff.")
    AddButton("Effect duration", function() draft.kind = "duration" PreviewChanged(DefaultPreviewState()) SetPage(SPELL_PAGE) end)
    AddDescription("Shows how long a buff, debuff, ground effect, totem or summon lasts.")
  elseif page == SPELL_PAGE then
    AddHeading("Spell")
    AddDescription("Choose a spell from the list, or type its spell ID and press Enter. You can then create the tracker, or continue to change how it looks.")
    local listKind = (draft.kind == "cooldown" or draft.kind == "charge") and "cooldown" or "aura"
    local values, sorting
    if requireAvailableSpell then values, sorting = spellValues, spellOrder
    else values, sorting = Cooldowns:GetCustomBarSpellDropdown(listKind) end
    values.none = "-- Select --"
    local selectedKey = draft.spellID and tostring(draft.spellID)
    if selectedKey and not values[selectedKey] then
      values[selectedKey] = GetSpellLabel(draft.spellID)
      sorting[#sorting + 1] = selectedKey
    end
    local tracked = AddDropdown("Tracked spell", values, sorting, selectedKey or "none", function(value)
      draft.spellID = value ~= "none" and tonumber(value) or nil
      SetPage(SPELL_PAGE)
    end, "ACTIVE")
    AddItemTooltips(tracked, values)

    local spellID = AceGUI:Create("PUI_EditBox")
    spellID:SetUserData("keyboardKey", "Spell ID")
    spellID:SetLabel("Spell ID")
    spellID:SetText(draft.spellID and tostring(draft.spellID) or "")
    spellID:SetWidth(ControlWidth())
    spellID:SetCallback("OnEnterPressed", function(_, _, value)
      value = tonumber(value)
      draft.spellID = value and value > 0 and value <= MAX_SPELL_ID and value == math.floor(value) and value or nil
      PreviewChanged("ACTIVE")
      SetPage(SPELL_PAGE)
    end)
    controls:AddChild(spellID)
    if draft.spellID and availabilityReason then AddDescription(availabilityReason) end

    if draft.kind == "duration" then
      local source = AddDropdown("Duration source", ns.PCMCustomDurationSource.sourceValues,
        { "automatic", "ground", "aura" }, draft.durationSource, function(value)
          draft.durationSource = value
          SetPage(SPELL_PAGE)
        end, "ACTIVE")
      source:SetFullWidth(true)
      source:SetCallback("OnEnter", function(widget)
        GameTooltip:SetOwner(widget.frame, "ANCHOR_RIGHT")
        GameTooltip:SetText("Duration source")
        GameTooltip:AddLine(ns.PCMCustomDurationSource.sourceHelp, 1, 1, 1, true)
        GameTooltip:Show()
      end)
      source:SetCallback("OnLeave", function(widget)
        if GameTooltip:GetOwner() == widget.frame then GameTooltip:Hide() end
      end)
      if not source.__puiDurationSourceTooltipHooked then
        source.__puiDurationSourceTooltipHooked = true
        source.frame:HookScript("OnHide", function(owner)
          if GameTooltip:GetOwner() == owner then GameTooltip:Hide() end
        end)
      end
    end
    if draft.kind == "stack" or (draft.kind == "duration" and draft.durationSource ~= "ground") then
      AddDropdown("Track aura on", {
        automatic = "Automatic",
        player_buff = "Player buff",
        target_debuff = "Target debuff",
      }, { "automatic", "player_buff", "target_debuff" }, draft.auraTrackMode, function(value)
        draft.auraTrackMode = value
      end, "ACTIVE")
    end

    if draft.kind == "stack" then
      AddCheckbox("Detect maximum stacks", draft.autoMaximum, function(value)
        draft.autoMaximum = value
        SetPage(SPELL_PAGE)
      end, "ACTIVE")
      if draft.autoMaximum then
        AddDescription("Uses the buff's own maximum, or " .. draft.maximum .. " stacks if the game does not give one.")
      else
        AddSlider("Maximum stacks", draft.maximum, 2, 30, 1, function(value) draft.maximum = math.floor(value + 0.5) end, "ACTIVE")
      end
    end
  elseif page == 4 then
    AddHeading(draft.presentation == "BUTTON" and "Button style" or "Bar style")
    AddDescription("Watch the preview while you change these. Use /pe to move the tracker once it is created.")
    if draft.presentation == "BUTTON" then
      local timedState = draft.kind == "charge" and "RECHARGING"
        or (draft.kind == "duration" or draft.kind == "stack") and "ACTIVE"
        or "COOLDOWN"
      AddSizeSlider("Button size", ns.PCMFields.customIconSize, draft.icon.size, function(value) draft.icon.size = value end)
      AddCheckbox("Show timer swipe", draft.icon.showSwipe, function(value) draft.icon.showSwipe = value end, timedState)
      AddCheckbox("Show countdown", draft.icon.showDuration, function(value) draft.icon.showDuration = value end, timedState)
      AddCheckbox("Show tooltips", draft.icon.showTooltip, function(value) draft.icon.showTooltip = value end)
      if draft.kind == "charge" or draft.kind == "stack" then
        AddCheckbox(draft.kind == "charge" and "Show charge count" or "Show stack count", draft.icon.showCount, function(value) draft.icon.showCount = value end, draft.kind == "charge" and "RECHARGING" or "ACTIVE")
      end
      if draft.kind == "charge" then
        AddCheckbox("Show charge pips", draft.icon.showPips, function(value) draft.icon.showPips = value end, "RECHARGING")
      end
    else
      local fields = ns.PCMFields.customBars[draft.kind]
      AddSizeSlider("Bar width", fields.width, draft.width, function(value) draft.width = value end)
      AddSizeSlider("Bar height", fields.height, draft.height, function(value) draft.height = value end)
      AddDropdown("Orientation", {
        horizontal = "Horizontal",
        vertical = "Vertical",
      }, { "horizontal", "vertical" }, draft.orientation, function(value)
        draft.orientation = value == "vertical" and "vertical" or "horizontal"
        draft.fillDirection = draft.orientation == "vertical" and "UP" or "RIGHT"
        PreviewChanged(DefaultPreviewState())
        SetPage(4)
      end)
      AddDropdown("Fill direction", draft.orientation == "vertical" and {
        UP = "Up",
        DOWN = "Down",
      } or {
        LEFT = "Left",
        RIGHT = "Right",
      }, draft.orientation == "vertical" and { "UP", "DOWN" } or { "LEFT", "RIGHT" }, draft.fillDirection, function(value)
        draft.fillDirection = value
      end)
      AddDropdown("Timer fill", {
        fill = "Fill as time passes",
        drain = "Drain as time runs out",
      }, { "fill", "drain" }, draft.barMode, function(value) draft.barMode = value == "drain" and "drain" or "fill" end)
      local textures, textureOrder = BuildStatusbarList()
      AddDropdown("Bar texture", textures, textureOrder, draft.texture, function(value) draft.texture = value end)
      AddCheckbox("Show text", draft.showText, function(value) draft.showText = value end)
      AddCheckbox("Show icon beside bar", draft.showBarIcon, function(value) draft.showBarIcon = value end)
    end
    if draft.kind == "stack" then
      AddCheckbox("Add color shift", draft.addColorShift, function(value) draft.addColorShift = value end, "ACTIVE")
      AddDescription("Changes the color at a number of stacks. You can choose the number and color once the tracker is created.")
    end
  elseif page == 5 then
    AddHeading("When to show it")
    AddDescription("The preview shows what you change. Set an opacity to 0% to hide the tracker in that state.")
    AddCheckbox("Only show in combat", draft.combatOnly, function(value) draft.combatOnly = value end)
    if draft.kind == "cooldown" or draft.kind == "charge" then
      AddHeading(draft.kind == "charge" and "At full charges" or "While ready")
      AddCheckbox(draft.kind == "charge" and "Show at full charges" or "Show while ready", draft.showReady, function(value) draft.showReady = value end, "READY")
      AddSlider(draft.kind == "charge" and "Full-charge opacity" or "Ready opacity", draft.readyAlpha, 0, 100, 1, function(value) draft.readyAlpha = value end, "READY")
      AddCheckbox(draft.kind == "charge" and "Grayscale at full charges" or "Grayscale while ready", draft.desaturateReady, function(value) draft.desaturateReady = value end, "READY")
      AddDropdown(draft.kind == "charge" and "Full-charge glow" or "Ready glow", GLOW_STYLES, GLOW_ORDER, draft.readyGlowStyle, function(value) draft.readyGlowStyle = value end, "READY")

      AddHeading(draft.kind == "charge" and "While recharging" or "While on cooldown")
      AddCheckbox(draft.kind == "charge" and "Show while recharging" or "Show while on cooldown", draft.showCooldown, function(value) draft.showCooldown = value end, draft.kind == "charge" and "RECHARGING" or "COOLDOWN")
      AddSlider(draft.kind == "charge" and "Recharging opacity" or "On cooldown opacity", draft.cooldownAlpha, 0, 100, 1, function(value) draft.cooldownAlpha = value end, draft.kind == "charge" and "RECHARGING" or "COOLDOWN")
      AddCheckbox(draft.kind == "charge" and "Grayscale while recharging" or "Grayscale on cooldown", draft.desaturateCooldown, function(value) draft.desaturateCooldown = value end, draft.kind == "charge" and "RECHARGING" or "COOLDOWN")
      AddDropdown(draft.kind == "charge" and "Recharging glow" or "On cooldown glow", GLOW_STYLES, GLOW_ORDER, draft.cooldownGlowStyle, function(value) draft.cooldownGlowStyle = value end, draft.kind == "charge" and "RECHARGING" or "COOLDOWN")

      AddHeading("While its buff is active")
      if draft.presentation == "BUTTON" then
        AddDropdown("Timer display", {
          AUTOMATIC = "Buff duration while active",
          COOLDOWN = draft.kind == "charge" and "Recharge only" or "Spell cooldown only",
        }, { "AUTOMATIC", "COOLDOWN" }, draft.showActive and "AUTOMATIC" or "COOLDOWN", function(value)
          draft.showActive = value == "AUTOMATIC"
          if not draft.showActive then draft.customGlowEnabled = false end
        end, "ACTIVE")
      else
        AddCheckbox("Show while aura is active", draft.showActive, function(value)
          draft.showActive = value
          if not value then draft.customGlowEnabled = false end
        end, "ACTIVE")
      end
      AddDescription("The buff timer comes first, then the spell's cooldown or recharge. You can choose the buff on the next step.")
    else
      draft.showActive = true
      if draft.presentation == "BUTTON" then
        AddDropdown("Show icon", {
          ALWAYS = "Always",
          ACTIVE = "While aura is active",
          INACTIVE = "While aura is missing",
        }, { "ALWAYS", "ACTIVE", "INACTIVE" },
          draft.showOnlyWhenMissing and "INACTIVE" or draft.showOnlyWhenActive and "ACTIVE" or "ALWAYS",
          function(value)
            draft.showOnlyWhenActive = value == "ACTIVE"
            draft.showOnlyWhenMissing = value == "INACTIVE"
            previewState = draft.showOnlyWhenMissing and "INACTIVE" or "ACTIVE"
            SetPage(5)
          end)
      else
        AddCheckbox("Show only while active", draft.showOnlyWhenActive, function(value) draft.showOnlyWhenActive = value end, "ACTIVE")
      end
      if draft.kind == "stack" then
        AddCheckbox("Hide tracked aura in Buff Icons", draft.hideViewerIcon, function(value) draft.hideViewerIcon = value end)
      end
      AddSlider("Inactive opacity", draft.readyAlpha, 0, 100, 1, function(value) draft.readyAlpha = value end, "INACTIVE")
      AddCheckbox("Grayscale while inactive", draft.desaturateReady, function(value) draft.desaturateReady = value end, "INACTIVE")
      if ShowsMissing() then
        AddDropdown("Missing glow", GLOW_STYLES, GLOW_ORDER, draft.readyGlowStyle, function(value) draft.readyGlowStyle = value end, "INACTIVE")
      end
    end
    if not ShowsMissing() then
      AddSlider("Active opacity", draft.activeAlpha, 0, 100, 1, function(value) draft.activeAlpha = value end, "ACTIVE")
      AddCheckbox("Grayscale while active", draft.desaturateActive, function(value) draft.desaturateActive = value end, "ACTIVE")
    end
  elseif page == 6 and ShowsMissing() then
    AddHeading("Active glow")
    AddDescription("This icon only shows while the aura is missing, so there is no active glow. You can choose a missing glow on the previous step.")
  elseif page == 6 then
    AddHeading("Active glow")
    AddDescription("Makes the tracker glow while its buff or effect is active.")

    local buffSource
    local cdmBuff
    local customBuff
    local glowStyle
    local glowThickness
    local glowColor
    local hideViewerIcon

    local function RefreshActiveAuraControls()
      local activeDisabled = draft.showActive ~= true
      local glowDisabled = draft.customGlowEnabled ~= true

      if buffSource then
        buffSource:SetDisabled(activeDisabled)
      end
      if cdmBuff then
        cdmBuff:SetDisabled(activeDisabled or draft.activeAuraSource == "CUSTOM")
      end
      if customBuff then
        customBuff:SetDisabled(activeDisabled or draft.activeAuraSource ~= "CUSTOM")
      end

      glowStyle:SetDisabled(glowDisabled)
      glowThickness:SetDisabled(glowDisabled)
      glowColor:SetDisabled(glowDisabled)
      hideViewerIcon:SetDisabled(glowDisabled)
    end

    if draft.kind == "cooldown" or draft.kind == "charge" then
      buffSource = AddDropdown("Active buff source", {
        CDM = "Cooldown Manager buff",
        CUSTOM = "Custom player buff",
      }, { "CDM", "CUSTOM" }, draft.activeAuraSource, function(value)
        draft.activeAuraSource = value == "CUSTOM" and "CUSTOM" or "CDM"
        draft.activeAuraSpellID = nil

        if cdmBuff then
          cdmBuff:SetValue("none")
        end
        if customBuff then
          customBuff:SetText("")
        end

        RefreshActiveAuraControls()
      end, "ACTIVE")

      local values, sorting = Cooldowns:GetCustomBarSpellDropdown("aura")
      AddDescription("Leave the buff empty to use the one from the tracked spell.")

      cdmBuff = AddDropdown("Cooldown Manager buff", values, sorting, draft.activeAuraSpellID and tostring(draft.activeAuraSpellID) or "none", function(value)
        draft.activeAuraSpellID = value ~= "none" and tonumber(value) or nil
      end, "ACTIVE")

      customBuff = AddEditBox("Custom buff spell ID", draft.activeAuraSpellID and tostring(draft.activeAuraSpellID) or "", function(value)
        local spellID = tonumber(value)
        draft.activeAuraSpellID = spellID and spellID > 0 and math.floor(spellID) or nil
      end, "ACTIVE")
    end

    AddCheckbox("Glow while active", draft.customGlowEnabled, function(value)
      draft.customGlowEnabled = value
      if value then
        draft.showActive = true
      end
      RefreshActiveAuraControls()
    end, "ACTIVE")

    glowStyle = AddDropdown("Glow style", GLOW_STYLES, GLOW_ORDER, draft.activeGlowStyle, function(value)
      draft.activeGlowStyle = value
    end, "ACTIVE")

    glowThickness = AddSlider("Glow thickness", draft.customGlowThickness, 1, 8, 1, function(value)
      draft.customGlowThickness = math.floor(value + 0.5)
    end, "ACTIVE")

    glowColor = AddColor("Glow color", draft.icon.activeAuraGlowColor, function(color)
      draft.icon.activeAuraGlowColor = color
    end, "ACTIVE")

    hideViewerIcon = AddCheckbox("Hide active buff in Buff Icons", draft.activeAuraHideViewerIcon, function(value)
      draft.activeAuraHideViewerIcon = value
    end, "ACTIVE")

    RefreshActiveAuraControls()
  end

  frame.Previous:SetDisabled(page <= 1)
  frame.Next:SetDisabled(page >= #PAGES)
  frame.Finish.frame:SetShown(page >= SPELL_PAGE)
  if availabilityReason and page > SPELL_PAGE then AddDescription(availabilityReason) end
  frame.Finish:SetDisabled(not canCreate)
  ApplyPreviewState(previewState)
  if keepFocus then
    ns.KeyboardNavigation.QueueRestore()
  else
    ns.KeyboardNavigation.FocusRegion(frame, 1)
  end
end

local function CreatePreview(parent)
  local host = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  host:SetWidth(600)
  parent.PreviewHost = host

  local title = host:CreateFontString(nil, "OVERLAY")
  title.__puiOptionsFontOwned = true
  title:SetPoint("TOP", host, "TOP", 0, -18)
  Theme.ApplyFont(title, "title")
  title:SetText("Live preview")
  parent.PreviewTitle = title

  local state = host:CreateFontString(nil, "OVERLAY")
  state.__puiOptionsFontOwned = true
  state:SetPoint("TOP", title, "BOTTOM", 0, -8)
  Theme.ApplyFont(state, "body")
  parent.PreviewState = state
end

local function LayoutWindow(window)
  -- Button rows reserve empty label space above the visible button.
  local discard = window.Discard
  local footerTop = 22 + discard.frame:GetHeight() - Theme.GetWidgetRowGeometry(discard).controlTop
  local guideHeight = ns.KeyboardNavigation.GetGuideHeight(window)
  guideSettings.bottom = footerTop + 6

  local top = math.max(86, math.ceil(50 + window.Title:GetStringHeight() + window.PageTitle:GetStringHeight()))
  local bottom = footerTop + 12 + guideHeight
  controls.frame:ClearAllPoints()
  controls.frame:SetPoint("TOPLEFT", window, "TOPLEFT", 24, -top)
  controls.frame:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -620, bottom)
  controls:SetWidth(CONTENT_WIDTH)
  controls:SetHeight(WINDOW_HEIGHT - top - bottom)

  local host = window.PreviewHost
  host:ClearAllPoints()
  host:SetPoint("TOPRIGHT", window, "TOPRIGHT", -24, -top - 2)
  host:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -24, math.max(92, bottom))
end

local function RefreshWindow(window)
  local colors = Theme.GetColors()
  for text, role in pairs({
    [window.Title] = "title", [window.PageTitle] = "body",
    [window.PreviewTitle] = "title", [window.PreviewState] = "body",
  }) do
    Theme.ApplyFont(text, role)
    text:SetTextColor(colors.text[1], colors.text[2], colors.text[3], colors.text[4])
  end
  for _, widget in ipairs({ window.Previous, window.Discard, window.Next, window.Finish }) do
    widget:SetWidth(ButtonWidth(widget, 160))
  end
  LayoutWindow(window)

  local scale = math.min(Theme.GetOptionsUIScale(),
    UIParent:GetWidth() / (WINDOW_WIDTH + 24), UIParent:GetHeight() / (WINDOW_HEIGHT + 24))
  if math.abs(window:GetScale() - scale) > 0.001 then
    window:SetScale(scale)
    window:ClearAllPoints()
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

local function ApplyWindowSkin(window)
  Theme.WidgetSkins.Frame(window)

  local colors = Theme.GetColors()
  local background = colors.background
  Theme.SetSquareBackdrop(window, {
    bg = { background[1], background[2], background[3], 1 },
    border = colors.border,
  })
  Theme.WidgetSkins.Frame(window.PreviewHost)
end

local function BuildFrame()
  local window = CreateFrame("Frame", "PleebUI_PCM_CustomTrackerInstaller", UIParent, "BackdropTemplate")
  window:Hide()
  window:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
  window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  window:SetFrameStrata("FULLSCREEN_DIALOG")
  window:SetFrameLevel(180)
  window:SetClampedToScreen(true)
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", window.StopMovingOrSizing)

  local title = window:CreateFontString(nil, "OVERLAY")
  title.__puiOptionsFontOwned = true
  title:SetPoint("TOPLEFT", window, "TOPLEFT", 24, -20)
  Theme.ApplyFont(title, "title")
  title:SetText("Create custom tracker")
  window.Title = title

  local pageTitle = window:CreateFontString(nil, "OVERLAY")
  pageTitle.__puiOptionsFontOwned = true
  pageTitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)
  Theme.ApplyFont(pageTitle, "body")
  window.PageTitle = pageTitle

  local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -6, -6)
  close:SetScript("OnClick", function() window:Hide() end)
  Theme.WidgetSkins.CloseButton(close)
  ns.KeyboardNavigation.RegisterFrame(close, "button", "trackerCreatorClose")

  controls = AceGUI:Create("ScrollFrame")
  controls:SetLayout("Flow")
  controls.frame:SetParent(window)
  AceHooks.TakeOwnership(controls)
  controls.frame:Show()

  local previous = CreateWindowButton(window, "Previous", function()
    SetPage(page - 1)
  end)
  previous.frame:ClearAllPoints()
  window.Previous = previous

  local discard = CreateWindowButton(window, "Discard draft", function()
    draft = nil
    page = 1
    window:Hide()
  end)
  discard.frame:ClearAllPoints()
  discard.frame:SetPoint("BOTTOM", window, "BOTTOM", 0, 22)
  window.Discard = discard

  previous.frame:SetPoint("RIGHT", discard.frame, "LEFT", -12, 0)

  local nextButton = CreateWindowButton(window, "Next", function()
    SetPage(page + 1)
  end)
  nextButton.frame:ClearAllPoints()
  nextButton.frame:SetPoint("LEFT", discard.frame, "RIGHT", 12, 0)
  window.Next = nextButton

  local finish = CreateWindowButton(window, "Create tracker", function()
    if InCombatLockdown() then return end
    if requireAvailableSpell then
      local _, _, available = Installer:GetDraftChoices(draft)
      if not available then SetPage(page) return end
    end
    local key = ns.PCM_CreateCustomTrackerFromDraft(draft)
    if key then
      local returnToCustomTrackerPage = closeCallback ~= nil
      createdTrackerKey = key
      draft = nil
      page = 1
      window:Hide()

      if returnToCustomTrackerPage then return end

      C_Timer.After(0, function()
        local path = { "CooldownManager", "customTrackers" }
        path[3] = key
        if not Addon:NavigateOpenOptionsPath(path) then
          Addon:OpenOptions(path, false, true)
        end
      end)
    end
  end)
  finish.frame:ClearAllPoints()
  finish.frame:SetPoint("LEFT", nextButton.frame, "RIGHT", 12, 0)
  window.Finish = finish

  CreatePreview(window)
  window:SetScript("OnShow", function()
    window:RegisterEvent("PLAYER_REGEN_DISABLED")
    window:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    window:RegisterEvent("PLAYER_TALENT_UPDATE")
    window:RegisterEvent("SPELLS_CHANGED")
  end)
  window:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then return end
    if event == "PLAYER_REGEN_DISABLED" then window:Hide()
    elseif requireAvailableSpell and not InCombatLockdown() then SetPage(page) end
  end)
  window:SetScript("OnHide", function()
    window.renderedPage = nil
    window:UnregisterAllEvents()
    StopPreviewAdvance()
    ns.PCMPreview.HideInstallerDraft(window.PreviewHost)

    local callback = closeCallback
    local key = createdTrackerKey
    closeCallback = nil
    requireAvailableSpell = nil
    createdTrackerKey = nil
    if callback then
      C_Timer.After(0, function()
        callback(key)
      end)
    end
  end)

  guideSettings = { layout = function() LayoutWindow(window) end }
  LayoutWindow(window)
  ns.KeyboardNavigation.BindWindow(window, false, function() window:Hide() end)
  ns.KeyboardNavigation.SetRegions(window, { controls.frame, window })
  ns.KeyboardNavigation.AttachGuide(window, guideSettings)

  -- UISpecialFrames would also close the options window behind this one.
  window:EnableKeyboard(true)
  window:SetPropagateKeyboardInput(true)
  window:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then return end
    self:SetPropagateKeyboardInput(key ~= "ESCAPE")
    if key == "ESCAPE" then self:Hide() end
  end)
  return window
end

function Installer:Open(onClose, initialDraft, checkAvailability)
  if InCombatLockdown() then return end
  if not draft then
    draft = initialDraft and CopyTable(initialDraft) or NewDraft()
    page = 1
  end
  closeCallback = onClose
  requireAvailableSpell = checkAvailability == true
  frame = frame or BuildFrame()
  ApplyWindowSkin(frame)
  RefreshWindow(frame)
  frame:Show()
  frame:Raise()
  previewState = DefaultPreviewState()
  SetPage(page)
  ns.KeyboardNavigation.HandleKey("TAB", true)
end

function Installer:HasDraft()
  return draft ~= nil
end

function Installer:RefreshTheme()
  if frame then
    ApplyWindowSkin(frame)
    RefreshWindow(frame)
    controls:DoLayout()
  end
end

function Addon:HandleOptionsPathOpened(path)
  if not path or path[1] ~= "CooldownManager" or path[2] ~= "customTrackers" then
    return
  end

  if Installer:HasDraft() then
    C_Timer.After(0, function()
      Installer:Open()
    end)
  end
end
