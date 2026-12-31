local _, ns = ...
local PUI_OptionsProfiler = select(1, ns.Pleebug:DropIn({}))

local Schema = {}
ns.OptionsSchema = Schema

local RULES = {}
local GROUPS = {}

local function DefineGroup(key, name, order)
  GROUPS[key] = { name = name, order = order }
end
DefineGroup = PUI_OptionsProfiler:Def("DefineGroup", DefineGroup)


DefineGroup("text", "Text", 40)
DefineGroup("name", "Name", 10)
DefineGroup("castTime", "Cast time", 40)
DefineGroup("countdown", "Countdown", 50)
DefineGroup("charges", "Charges", 60)
DefineGroup("stacks", "Stacks", 70)
DefineGroup("counts", "Counts", 80)
DefineGroup("keybinds", "Keybinds", 90)
DefineGroup("macroName", "Macro name", 100)
DefineGroup("border", "Border", 40)
DefineGroup("iconBorder", "Icon border", 41)
DefineGroup("backdropBorder", "Backdrop border", 42)
DefineGroup("outerBorder", "Outer border", 43)
DefineGroup("slotBorder", "Slot border", 48)
DefineGroup("ready", "Ready", 10)
DefineGroup("inactive", "Inactive", 20)
DefineGroup("cooldown", "On cooldown", 30)
DefineGroup("recharging", "Recharging", 40)
DefineGroup("auraActive", "Aura active", 50)
DefineGroup("fadeIn", "Fade in", 70)
DefineGroup("fadeOut", "Fade out", 80)
DefineGroup("size", "Size", 10)
DefineGroup("arrangement", "Arrangement", 20)
DefineGroup("icon", "Icon", 30)
DefineGroup("buffIcons", "Buff icons", 31)
DefineGroup("debuffIcons", "Debuff icons", 32)
DefineGroup("buttons", "Buttons", 30)
DefineGroup("bar", "Bar", 35)
DefineGroup("background", "Background", 36)
DefineGroup("swipe", "Swipe", 30)
DefineGroup("visibility", "Visibility", 30)
DefineGroup("unitTooltips", "Unit tooltips", 10)
DefineGroup("castTarget", "Cast target", 45)
DefineGroup("minimap", "Minimap", 30)
DefineGroup("barOpacity", "Bar", 10)
DefineGroup("hidden", "Hidden", 65)
DefineGroup("unavailable", "Unavailable", 66)
DefineGroup("outOfCombat", "Out of combat", 67)

local function DefineControl(group, label, order, names)
  for index = 1, #names do
    RULES[names[index]] = { group = group, label = label, order = order }
  end
end
DefineControl = PUI_OptionsProfiler:Def("DefineControl", DefineControl)


DefineControl("text", "Font", 40, { "Font" })
DefineControl("text", "Font size", 50, { "Font size", "Text size" })
DefineControl("text", "Use global font", 30, { "Use global font" })
DefineControl("text", "Use custom font", 35, { "Custom font" })
DefineControl("text", "Outline", 60, { "Outline" })
DefineControl("text", "Text color", 70, { "Text color" })
DefineControl("text", "Center text", 25, { "Center text" })
DefineControl("text", "Format", 20, { "Timestamp format" })
DefineControl("text", "Show text", 10, { "Show text" })
DefineControl("unitTooltips", "Show tooltips", 10, { "Show unit tooltips" })
DefineControl("size", "Width", 10, { "Width", "Frame width" })
DefineControl("size", "Height", 20, { "Height" })
DefineControl("arrangement", "Orientation", 10, { "Orientation" })
DefineControl("arrangement", "Growth direction", 20, { "Growth direction" })
DefineControl("arrangement", "Spacing", 30, { "Spacing" })
DefineControl("icon", "Size", 20, { "Icon size" })
DefineControl("icon", "Spacing", 30, { "Icon spacing" })
DefineControl("buffIcons", "Size", 20, { "Buff icon size" })
DefineControl("debuffIcons", "Size", 20, { "Debuff icon size" })
DefineControl("buttons", "Size", 20, { "Button size" })
DefineControl("buttons", "Spacing", 30, { "Button spacing" })
DefineControl("bar", "Width", 10, { "Bar width" })
DefineControl("bar", "Height", 20, { "Bar height" })
DefineControl("bar", "Spacing", 30, { "Bar spacing" })
DefineControl("minimap", "Size", 20, { "Minimap size" })
DefineControl("bar", "Texture", 40, { "Bar texture" })
DefineControl("bar", "Color", 50, { "Bar color" })
DefineControl("barOpacity", "Opacity", 10, { "Bar opacity" })
DefineControl("background", "Color", 20, { "Background color", "Slot background color" })
DefineControl("swipe", "Color", 20, { "Swipe color" })
DefineControl("visibility", "Opacity", 20, { "Opacity" })
DefineControl("visibility", "Only show in combat", 10, { "Only show in combat" })
DefineControl("visibility", "Show on mouseover", 15, { "Show on mouseover" })
DefineControl("visibility", "Hide in combat", 11, { "Hide in combat" })
DefineControl("visibility", "Hide out of combat", 12, { "Hide out of combat" })
DefineControl("visibility", "Hide when inactive", 13, { "Hide when inactive" })
DefineControl("hidden", "Opacity", 10, { "Hidden opacity" })
DefineControl("unavailable", "Opacity", 10, { "Unavailable opacity" })
DefineControl("outOfCombat", "Opacity", 10, { "Out-of-combat opacity" })

DefineControl("countdown", "Font size", 50, { "Countdown font size" })
DefineControl("countdown", "Text color", 70, { "Countdown color" })
DefineControl("counts", "Font size", 50, { "Count font size" })
DefineControl("counts", "Text color", 70, { "Count color" })
DefineControl("keybinds", "Font size", 50, { "Keybind font size" })
DefineControl("macroName", "Font size", 50, { "Macro font size" })
DefineControl("countdown", "Font", 40, { "Countdown font", "Timer font" })
DefineControl("castTarget", "Maximum width", 110, { "Max target width" })
DefineControl("castTime", "Show text", 10, { "Show cast time" })
DefineControl("countdown", "Horizontal offset", 90, { "Countdown X" })
DefineControl("countdown", "Vertical offset", 100, { "Countdown Y" })
DefineControl("counts", "Horizontal offset", 90, { "Count X" })
DefineControl("counts", "Vertical offset", 100, { "Count Y" })
DefineControl("countdown", "Anchor point", 80, { "Countdown anchor" })
DefineControl("counts", "Anchor point", 80, { "Count anchor" })
DefineControl("countdown", "Scale", 55, { "Countdown scale" })
DefineControl("counts", "Scale", 55, { "Count scale" })
DefineControl("name", "Maximum width", 110, { "Max spell name width" })
DefineControl("countdown", "Show countdown", 10, { "Show cooldown text", "Show cooldown countdown", "Show duration text", "Show duration countdown" })
DefineControl("recharging", "Show countdown", 10, { "Recharge countdown", "Show recharge time" })
DefineControl("charges", "Show count", 10, { "Show charge count", "Show charges" })
DefineControl("counts", "Show count", 10, { "Show counts" })
DefineControl("stacks", "Show count", 10, { "Show stack count", "Show buff stacks", "Show stacks" })
DefineControl("macroName", "Show text", 10, { "Show macro name" })
DefineControl("name", "Show text", 10, { "Show spell name" })

DefineControl("border", "Thickness", 10, { "Border thickness" })
DefineControl("border", "Color", 20, { "Border color" })
DefineControl("iconBorder", "Color", 20, { "Icon border color" })
DefineControl("backdropBorder", "Thickness", 10, { "Backdrop border size" })
DefineControl("backdropBorder", "Color", 20, { "Backdrop border color" })
DefineControl("outerBorder", "Color", 20, { "Outer border color" })
DefineControl("slotBorder", "Thickness", 10, { "Slot border thickness" })
DefineControl("slotBorder", "Color", 20, { "Slot border color" })
DefineControl("border", "Placement", 30, { "Border placement" })
DefineControl("ready", "Opacity", 10, { "Ready opacity" })
DefineControl("inactive", "Opacity", 10, { "Inactive opacity" })
DefineControl("cooldown", "Opacity", 10, { "On cooldown opacity" })
DefineControl("auraActive", "Opacity", 10, { "Active aura opacity" })
DefineControl("fadeIn", "Opacity", 30, { "Fade-in opacity" })
DefineControl("fadeOut", "Duration (seconds)", 20, { "Fade-out time (seconds)" })
DefineControl("fadeOut", "Opacity", 30, { "Fade-out opacity" })

local SECTION_NAMES = {
  ["General Settings"] = "General", ["General settings"] = "General",
  ["Features"] = "General",
  ["Font Settings"] = "Text",
  ["Bar Design"] = "Appearance", ["Bar Size & Layout"] = "Layout",
  ["Timers & Swipes"] = "Timers and swipes",
  ["Visibility & behavior"] = "Visibility",
  ["Cooldown text"] = "Countdown", ["Duration text"] = "Countdown",
  ["Timer text"] = "Countdown", ["Charge text"] = "Charges",
  ["Stack text"] = "Stacks", ["Button settings"] = "Icon",
  ["When on CD"] = "On cooldown", ["When Active"] = "Aura active",
  ["When active"] = "Aura active", ["When ready"] = "Ready",
  ["When recharging"] = "Recharging", ["When inactive"] = "Inactive",
  ["At full charges"] = "Full charges", ["State opacity"] = "Visibility",
  ["Name text"] = "Name", ["Keybind text"] = "Keybinds",
  ["Text and border"] = "Layout and appearance",
  ["Icon size"] = "Icons",
  ["Player buffs"] = "General",
  ["Top panel appearance"] = "Layout and appearance",
  ["Typography"] = "Text", ["Shared typography"] = "Shared font settings", ["Fade"] = "Visibility",
  ["Text and fonts"] = "Text", ["Font settings"] = "Text",
  ["Position and layout"] = "Layout",
  ["Button appearance"] = "Border", ["Box border"] = "Outer border",
  ["Swipes and timers"] = "Timers and swipes",
}
local SECTION_ORDER = {
  General = 10, Layout = 20, Appearance = 25,
  ["Layout and appearance"] = 20, Visibility = 30, Text = 40,
  ["Timers and swipes"] = 50, Glow = 60, Advanced = 90,
}
local UNIT_FRAME_SECTION_ORDER = {
  General = 10, ["Layout and appearance"] = 20, Text = 30,
  Auras = 40, Dispels = 45, ["Cast bar"] = 50,
  ["Instant cast bar"] = 51, ["Empower cast bar"] = 52,
  Visibility = 60, Indicators = 70,
  Portrait = 80, Pet = 90, ["Target of Target"] = 90,
  ["Focus Target"] = 90, ["Party Pets"] = 90, ["Boss Stack Info"] = 90,
}
local TEXT_CONTEXTS = {
  Text = true, Font = true, Fonts = true, Typography = true, Message = true, Timer = true,
  Name = true, Health = true, Power = true, Warning = true,
  ["Missing pet"] = true, ["Dead pet"] = true, ["Idle warning"] = true,
  Clock = true, Coordinates = true, ["Zone text"] = true,
  ["Chat text"] = true, Tabs = true, Input = true,
  ["Top panel text"] = true,
  ["Bar font"] = true, ["Shared font settings"] = true, ["Spell name"] = true, ["Cast time"] = true,
  Countdown = true, ["Duration countdown"] = true, Charges = true,
  Stacks = true, Counts = true, ["Charges / stacks"] = true, Keybinds = true,
  ["Keybind text"] = true, ["Macro text"] = true, ["Macro name"] = true,
}

local function HasContext(context, name)
  return context[name] == true
    or name == "Name" and context["Spell name"] == true
    or name == "Charges" and context["Charges / stacks"] == true
    or name == "Stacks" and context["Charges / stacks"] == true
    or name == "Counts" and context["Charges / stacks"] == true
    or name == "Countdown" and context["Duration countdown"] == true
    or name == "Keybinds" and context["Keybind text"] == true
end
HasContext = PUI_OptionsProfiler:Def("HasContext", HasContext)


local INLINE_NAMES = {
  core = "General", frameLayout = "Size and layout", indicators = "Indicators",
  textures = "Textures", sorting = "Sorting", groupLayout = "Raid groups",
  layout = "Layout", visibility = "Visibility", dispelIndicator = "Dispel indicator",
  roleSetup = "Role order", topLine = "General", pages = "Settings",
}

local INHERITED_FIELDS = { "get", "set", "func", "handler", "disabled", "hidden", "confirm", "validate", "arg" }

local function EvaluateCondition(condition, info)
  local value = condition.value
  if type(value) == "function" then return value(info) end
  if type(value) == "string" then return condition.handler[value](condition.handler, info) end
  return value
end
EvaluateCondition = PUI_OptionsProfiler:Def("EvaluateCondition", EvaluateCondition)


local function EvaluateDisabledReason(reason, info)
  if type(reason) == "function" then return reason(info) end
  return reason
end
EvaluateDisabledReason = PUI_OptionsProfiler:Def("EvaluateDisabledReason", EvaluateDisabledReason)


function Schema.GetDisabledReason(user)
  if user.appName ~= "PleebUI" or not user.options or not user.path then return end
  local node = user.options
  local handler = node.handler
  local reason = node.disabled ~= nil and type(node.arg) == "table" and node.arg.puiDisabledReason or nil
  local info = {}
  for index, key in ipairs(user.path) do
    local pluginOption
    if node.plugins then
      for _, plugin in pairs(node.plugins) do
        if plugin[key] then
          pluginOption = plugin[key]
          break
        end
      end
    end
    node = pluginOption or node.args[key]
    handler = node.handler or handler
    info[index] = key
    if node.disabled ~= nil then
      reason = type(node.arg) == "table" and node.arg.puiDisabledReason or nil
    end
  end
  info[0], info.appName, info.options = user.appName, user.appName, user.options
  info.option, info.arg, info.handler = user.option, user.option.arg, handler
  info.type, info.uiType, info.uiName = user.option.type, "dialog", "AceConfigDialog-3.0"
  return EvaluateDisabledReason(reason, info)
end
Schema.GetDisabledReason = PUI_OptionsProfiler:Def("Schema.GetDisabledReason", Schema.GetDisabledReason)


-- Shortcuts are selected by the owning builder, never inferred from labels.
function Schema.BuildCommonSettings(source, definitions)
  local args = {}
  for index, definition in ipairs(definitions) do
    local node, inherited = source, {}
    local conditions = { hidden = {}, disabled = {} }
    for _, key in ipairs(definition.path) do
      for _, field in ipairs(INHERITED_FIELDS) do
        if node[field] ~= nil then
          inherited[field] = node[field]
          if conditions[field] then
            conditions[field][#conditions[field] + 1] = { value = node[field], handler = node.handler or inherited.handler,
              reason = type(node.arg) == "table" and node.arg.puiDisabledReason or nil }
          end
        end
      end
      node = node.args[key]
    end
    local shortcut = {}
    for field, value in pairs(node) do shortcut[field] = value end
    for field, value in pairs(inherited) do
      if shortcut[field] == nil then shortcut[field] = value end
    end
    for field, parents in pairs(conditions) do
      if node[field] ~= nil then
        parents[#parents + 1] = { value = node[field], handler = node.handler or inherited.handler,
          reason = type(node.arg) == "table" and node.arg.puiDisabledReason or nil }
      end
      if #parents > 0 then
        shortcut[field] = PUI_OptionsProfiler:DefCallback("Schema.BuildCommonSettings > ", function(info)
          for _, condition in ipairs(parents) do
            if EvaluateCondition(condition, info) then return true end
          end
          return false
        end)
      end
    end
    if #conditions.disabled > 0 then
      local arg = {}
      if type(shortcut.arg) == "table" then
        for key, value in pairs(shortcut.arg) do arg[key] = value end
      elseif shortcut.arg ~= nil then
        -- Non-table args belong to the original getter/setter contract.
        arg = nil
      end
      if arg then
        arg.puiDisabledReason = PUI_OptionsProfiler:DefCallback("Schema.BuildCommonSettings > arg.puiDisabledReason", function(info)
          for _, condition in ipairs(conditions.disabled) do
            if EvaluateCondition(condition, info) then return EvaluateDisabledReason(condition.reason, info) end
          end
        end)
        shortcut.arg = arg
      end
    end
    shortcut.name, shortcut.order = definition.label, index * 10
    args[definition.path[#definition.path]] = shortcut
  end
  return { type = "group", name = "Common settings", inline = true, order = 80,
    arg = { puiExplicit = true }, args = args }
end
Schema.BuildCommonSettings = PUI_OptionsProfiler:Def("Schema.BuildCommonSettings", Schema.BuildCommonSettings)


-- Providers can return the same table after their GUI cache is invalidated.
local APPLIED_GROUPS = setmetatable({}, { __mode = "k" })

local function ArrangeGroup(group, context, groupKey)
  if APPLIED_GROUPS[group] then return end
  APPLIED_GROUPS[group] = true
  local name = group.name
  local inheritedText = context.text
  local nextContext = {}
  for key, value in pairs(context) do nextContext[key] = value end
  nextContext.explicit = context.explicit or type(group.arg) == "table" and group.arg.puiExplicit
  if type(name) == "string" then
    if name == "" or name == " " then
      name = INLINE_NAMES[groupKey] or "General"
    else
      name = SECTION_NAMES[name] or name
      if name == "Behavior" then name = "Behaviour" end
    end
    group.name = name
    nextContext[name] = true
    nextContext.text = inheritedText or TEXT_CONTEXTS[name] == true
  end

  local args = group.args
  if type(args) ~= "table" then return end
  local additions, removals = {}, {}
  for key, option in pairs(args) do
    if option.type == "group" then
      ArrangeGroup(option, nextContext, key)
    elseif option.type ~= "description" and option.type ~= "header" and type(option.name) == "string" then
      local oldName = option.name
      local preserveRowOrder = option.width == "relative" and type(option.relWidth) == "number" and option.relWidth < 1
      local rule = RULES[oldName]
      if rule and rule.group == "buttons" and nextContext.moduleKey == "CooldownManager" then
        rule = { group = "icon", label = rule.label, order = rule.order }
      end
      if rule then
        local definition = GROUPS[rule.group]
        local inContext = HasContext(nextContext, definition.name)
          or rule.group == "text" and nextContext.text
          or rule.group == "size" and (nextContext.Bar or nextContext.Buttons or nextContext.Icon)
        option.name = inContext and rule.label or nextContext.explicit and oldName or rule.label
        if not preserveRowOrder and (inContext or not nextContext.explicit) then option.order = rule.order end
        if not inContext and not nextContext.explicit then
          local groupKey = "puiStyle_" .. rule.group
          local bucket = additions[groupKey] or args[groupKey]
          if not bucket then
            bucket = { type = "group", name = definition.name, order = definition.order, inline = true, args = {} }
            additions[groupKey] = bucket
          end
          bucket.args[key] = option
          removals[#removals + 1] = key
          APPLIED_GROUPS[bucket] = true
        end
      elseif not preserveRowOrder then
        if oldName == "Horizontal offset" then option.order = 90
        elseif oldName == "Vertical offset" then option.order = 100
        elseif oldName == "Anchor point" then option.order = 80
        elseif option.type == "toggle" and oldName:match("^Enable") then
          option.order = (tonumber(option.order) or 0) / 100
        elseif option.type == "toggle" and oldName:match("^Show") then
          option.order = 1 + (tonumber(option.order) or 0) / 100
        elseif option.type == "execute" and (tonumber(option.order) or 0) < 900 then
          option.order = 900 + (tonumber(option.order) or 0)
        end
      end
      if option.type == "range" and option.name:lower():find("opacity", 1, true) then
        if option.max == 1 then
          option.isPercent = true
        elseif option.min == 0 and option.max == 100 and type(option.get) == "function" and type(option.set) == "function" then
          local getter, setter = option.get, option.set
          option.min, option.max, option.step, option.isPercent = 0, 1, (option.step or 1) / 100, true
          if option.softMin then option.softMin = option.softMin / 100 end
          if option.softMax then option.softMax = option.softMax / 100 end
          option.get = PUI_OptionsProfiler:DefCallback("ArrangeGroup > option.get", function(info) return getter(info) / 100 end)
          option.set = PUI_OptionsProfiler:DefCallback("ArrangeGroup > option.set", function(info, value) setter(info, value * 100) end)
        end
      end
    end
  end
  for index = 1, #removals do args[removals[index]] = nil end
  for key, bucket in pairs(additions) do args[key] = bucket end

  local sectionOrder = nextContext.moduleKey == "unitframes" and UNIT_FRAME_SECTION_ORDER or SECTION_ORDER
  local sectionCount = 0
  for _, option in pairs(args) do
    if option.type == "group" and not option.inline and sectionOrder[option.name] then
      sectionCount = sectionCount + 1
    end
  end
  if sectionCount > 1 then
    for _, option in pairs(args) do
      if option.type == "group" and not option.inline and sectionOrder[option.name] then
        option.order = sectionOrder[option.name]
      end
    end
  end
end
ArrangeGroup = PUI_OptionsProfiler:Def("ArrangeGroup", ArrangeGroup)


local function EnsureInlineGroups(group)
  if type(group.args) ~= "table" then return end
  local loose, firstOrder = {}, 1000
  local noticesOnly, noticeGroup, noticeGroupKey = true, nil, nil
  for key, option in pairs(group.args) do
    if option.type == "group" then
      EnsureInlineGroups(option)
      if option.inline and option.hidden == nil and type(option.args) == "table"
        and (not noticeGroup or (tonumber(option.order) or 50) < (tonumber(noticeGroup.order) or 50)
          or (tonumber(option.order) or 50) == (tonumber(noticeGroup.order) or 50) and key < noticeGroupKey) then
        noticeGroup, noticeGroupKey = option, key
      end
    elseif not group.inline then
      loose[key] = option
      if option.type ~= "description" and option.type ~= "header" then noticesOnly = false end
      firstOrder = math.min(firstOrder, tonumber(option.order) or 50)
    end
  end
  if next(loose) then
    if noticesOnly and noticeGroup then
      for key in pairs(loose) do
        if noticeGroup.args[key] then noticeGroup = nil; break end
      end
    end
    if noticesOnly and noticeGroup then
      for key, option in pairs(loose) do
        noticeGroup.args[key] = option
        group.args[key] = nil
      end
      return
    end
    for key in pairs(loose) do group.args[key] = nil end
    group.args.puiControls = {
      type = "group", name = group.name == "General" and "Feature" or group.name,
      inline = true, order = firstOrder, args = loose,
    }
  end
end
EnsureInlineGroups = PUI_OptionsProfiler:Def("EnsureInlineGroups", EnsureInlineGroups)


local ORDERED_GROUPS = setmetatable({}, { __mode = "k" })

local function OrderInlineControls(group)
  if type(group.args) ~= "table" then return end
  local controls = {}
  for key, option in pairs(group.args) do
    if option.type == "group" then
      OrderInlineControls(option)
    elseif group.inline then
      controls[#controls + 1] = { key = key, option = option }
    end
  end
  if not group.inline or ORDERED_GROUPS[group] then return end
  ORDERED_GROUPS[group] = true
  -- Preserve deliberately arranged rows and adjacent source/color controls.
  for _, item in ipairs(controls) do
    if item.option.width == "half" or item.option.width == "third"
      or item.option.width == "relative" and type(item.option.relWidth) == "number" and item.option.relWidth < 1
      or type(item.option.width) == "number" and item.option.width < 1 then return end
  end
  local function Phase(option)
    local name = type(option.name) == "string" and option.name or ""
    if option.type == "toggle" and name:match("^Enable") then return 0 end
    if option.type == "toggle" and (name:match("^Show")
      or name:match("^Hide") or name:match("^Only ") or name:match("^Allow ")) then return 1 end
    if option.type == "execute" and (name:match("^Reset") or name:match("^Delete")) then return 3 end
    return 2
  end
  Phase = PUI_OptionsProfiler:DefCallback("OrderInlineControls > Phase", Phase)

  table.sort(controls, PUI_OptionsProfiler:DefCallback("OrderInlineControls > table.sort", function(a, b)
    local ap, bp = Phase(a.option), Phase(b.option)
    if ap ~= bp then return ap < bp end
    local ao, bo = tonumber(a.option.order) or 50, tonumber(b.option.order) or 50
    if ao ~= bo then return ao < bo end
    return a.key < b.key
  end))
  for index, item in ipairs(controls) do item.option.order = index * 10 end
end
OrderInlineControls = PUI_OptionsProfiler:Def("OrderInlineControls", OrderInlineControls)


function Schema.Apply(options, moduleKey)
  ArrangeGroup(options, { moduleKey = moduleKey })
  EnsureInlineGroups(options)
  OrderInlineControls(options)
end
Schema.Apply = PUI_OptionsProfiler:Def("Schema.Apply", Schema.Apply)


-- Builders supply the text role and its controls; this template only names and orders properties.
function Schema.BuildTextGroup(name, order, args)
  local properties = {
    showText = { "Show text", 10 }, hideNameText = { "Hide text", 10 },
    hideHealthText = { "Hide text", 10 }, mode = { "Format", 20 },
    useCustomFont = { "Override shared font settings", 30 },
    useGlobalFont = { "Use global font", 35 }, font = { "Font", 40 },
    fontSize = { "Font size", 50 }, outline = { "Outline", 60 },
    nameTextColor = { "Text color", 70 }, healthTextColor = { "Text color", 70 },
    powerTextColor = { "Text color", 70 }, textColor = { "Text color", 70 },
    useCustomPosition = { "Override shared position", 75 },
    anchor = { "Anchor point", 80 }, offsetX = { "Horizontal offset", 90 },
    offsetY = { "Vertical offset", 100 }, resetSection = { "Reset text settings", 900 },
  }
  for key, definition in pairs(properties) do
    local option = args[key]
    if option then option.name, option.order = definition[1], definition[2] end
  end
  return { type = "group", name = name, order = order, inline = true, arg = { puiExplicit = true }, args = args }
end
Schema.BuildTextGroup = PUI_OptionsProfiler:Def("Schema.BuildTextGroup", Schema.BuildTextGroup)
