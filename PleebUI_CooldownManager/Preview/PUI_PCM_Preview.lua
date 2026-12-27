local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace
local _G = _G
local GetTime = _G.GetTime
local IsMouseButtonDown = _G.IsMouseButtonDown
local pairs = _G.pairs
local string_format = _G.string.format
local tostring = _G.tostring
local type = _G.type
local math_ceil = _G.math.ceil
local math_floor = _G.math.floor
local math_max = _G.math.max
local math_min = _G.math.min
local PreviewBox = ns.PreviewBox
local PCMPresentation = ns.PCMPresentation
local Glow = ns.Glow
local IconSettings = ns.PCMIconSettings
local Round = ns.Pixel.Round
local DB = ns.PCM_DBExports
local P = ns.Pleebug:DropIn({})
local Clamp = ns.Util.Clamp
local UnpackColor = ns.Util.UnpackColor
local Shared = ns.PCMPreviewShared
local PCMPreviewBoxes = Shared.PCMPreviewBoxes
local VIEWERS = Shared.VIEWERS
local PREVIEW_PANEL_BY_TAB = Shared.PREVIEW_PANEL_BY_TAB
local PCMPreview_ConfigureGlow = Shared.ConfigureGlow
local PCMPreview_HideGlow = Shared.HideGlow
local PCMPreview_ConfigureRefreshGlow = Shared.ConfigureRefreshGlow
local PCMPreview_UpdateCueGlow = Shared.UpdateCueGlow
local PCMPreview_CancelOrderDrag = Shared.CancelOrderDrag
local PCMPreview_UpdateOrderDrag = Shared.UpdateOrderDrag
local PCMPreview_FinishOrderDrag = Shared.FinishOrderDrag
local PCMPreview_CreatePanel = Shared.CreatePanel
local PCMPreview_ConfigureViewerPanel = Shared.ConfigureViewerPanel
local PCMPreview_ConfigureBuffIconPanel = Shared.ConfigureBuffIconPanel
local PCMPreview_ConfigureBuffBarPanel = Shared.ConfigureBuffBarPanel
local PCMPreview_ConfigureCustomPanel = Shared.ConfigureCustomPanel
local PCMPreview_ConfigureConsumablesPanel = Shared.ConfigureConsumablesPanel
local PCMPreview = ns.PCMPreview

local function PCMPreview_EnsureContents(box)
  local canvas = box:GetCanvas()
  local panels = {
    essential = PCMPreview_CreatePanel(
      box,
      canvas,
      "essential",
      "Essential cooldowns"
    ),
    utility = PCMPreview_CreatePanel(
      box,
      canvas,
      "utility",
      "Utility cooldowns"
    ),
    buffs = PCMPreview_CreatePanel(
      box,
      canvas,
      "buffs",
      "Buff icons"
    ),
    buffBars = PCMPreview_CreatePanel(
      box,
      canvas,
      "buffBars",
      "Buff bars"
    ),
    consumables = PCMPreview_CreatePanel(
      box,
      canvas,
      "consumables",
      "Consumable Tracker"
    ),
    custom = PCMPreview_CreatePanel(
      box,
      canvas,
      "custom",
      "Custom trackers"
    ),
  }

  panels.essential.__puiPCMPreviewIcons = {}
  panels.utility.__puiPCMPreviewIcons = {}
  panels.buffs.__puiPCMPreviewIcons = {}
  panels.buffBars.__puiPCMPreviewBars = {}
  panels.consumables.__puiPCMPreviewIcons = {}
  panels.custom.__puiPCMPreviewBars = {}
  panels.custom.__puiPCMPreviewIcons = {}

  box.__puiPCMPreviewPanels = panels
  box.__puiPCMPreviewPanelKey = "essential"
end

local function PCMPreview_Layout(box)
  local canvas = box:GetCanvas()
  local panels = box.__puiPCMPreviewPanels
  local width = math_max(1, canvas:GetWidth())
  local activePanel = panels[box.__puiPCMPreviewPanelKey]

  for _, panel in pairs(panels) do
    panel:ClearAllPoints()
    panel:SetShown(panel == activePanel)
  end

  activePanel:SetAllPoints(canvas)

  box.__puiPCMPreviewCanvasWidth = Round(width)
end

local function PCMPreview_Configure(box)
  local canvas = box:GetCanvas()

  if canvas:GetWidth() < 10 or canvas:GetHeight() < 10 then
    return
  end

  PCMPreview_Layout(box)

  local panels = box.__puiPCMPreviewPanels
  local panelKey = box.__puiPCMPreviewPanelKey

  if panelKey == "essential" then
    PCMPreview_ConfigureViewerPanel(box, panels.essential, VIEWERS[1], DB.GetPCMRoot())
  elseif panelKey == "utility" then
    PCMPreview_ConfigureViewerPanel(box, panels.utility, VIEWERS[2], DB.GetPCMRoot())
  elseif panelKey == "buffs" then
    PCMPreview_ConfigureBuffIconPanel(box, panels.buffs, DB.GetProfileBuffsDB(), DB.GetPCMRoot())
  elseif panelKey == "buffBars" then
    PCMPreview_ConfigureBuffBarPanel(box, panels.buffBars, DB.GetStyleDB())
  elseif panelKey == "consumables" then
    PCMPreview_ConfigureConsumablesPanel(box, panels.consumables)
  elseif panelKey == "custom" then
    PCMPreview_ConfigureCustomPanel(box, panels.custom)
  end
end

local function PCMPreview_UpdateIcon(icon, phase)
  local previewState = icon.__puiPCMPreviewState
  if icon.__puiPCMPreviewStateViewerKey then
    previewState = IconSettings:GetPreviewState(icon.__puiPCMPreviewStateViewerKey)
  end
  local gcdActive = previewState == "GCD"
  local duration = gcdActive and 1.5 or icon.__puiPCMPreviewDuration
  local elapsed = (phase + icon.__puiPCMPreviewPhaseOffset) % duration
  local remaining = math_max(0, duration - elapsed)
  local autoCooldownActive = elapsed < duration * 0.8
  local auraElapsed = (phase + icon.__puiPCMPreviewPhaseOffset) % 12
  local autoAuraActive = previewState == nil
    and icon.__puiPCMPreviewAutoAura == true
    and auraElapsed >= 8
  local auraActive = previewState == "AURA"
    or (previewState == nil
      and (icon.__puiPCMPreviewAuraMode == true or autoAuraActive))
  if icon.__puiPCMPreviewResolvedSwipe and icon.__puiPCMPreviewAuraMode ~= true then
    auraActive = false
  end
  local cooldownActive = previewState == "COOLDOWN"
    or (previewState == nil and autoCooldownActive and not auraActive)

  local swipe = icon.__puiPCMPreviewResolvedSwipe
  if swipe then
    local color = auraActive and swipe.durationColor or swipe.cooldownColor
    local edge = swipe.cooldownEdge
    local edgeColor = swipe.cooldownEdgeColor
    local reverse = swipe.reverse
    if auraActive then
      edge = swipe.durationEdge
      edgeColor = swipe.durationEdgeColor
      reverse = swipe.durationReverse
    elseif gcdActive then
      color = swipe.gcdColor
      edge = swipe.gcdEdge
      edgeColor = swipe.gcdEdgeColor
    elseif icon.__puiPCMPreviewAbilityCapability == "CHARGE" then
      edge = swipe.rechargeEdge
    end
    local r, g, b, a = UnpackColor(color, { 0, 0, 0, 0.8 })
    icon.cooldown:SetSwipeColor(r, g, b, a)
    icon.cooldown:SetDrawEdge(edge)
    local er, eg, eb, ea = UnpackColor(edgeColor, { 1, 1, 1, 1 })
    icon.cooldown:SetEdgeColor(er, eg, eb, ea)
    icon.cooldown:SetReverse(reverse)
  end

  if icon.__puiPCMPreviewCooldownSwipeEnabled ~= nil then
    local showSwipe = false
    if auraActive then
      showSwipe = icon.__puiPCMPreviewDurationSwipeEnabled
    elseif gcdActive then
      showSwipe = swipe.showGCD
    elseif cooldownActive then
      showSwipe = icon.__puiPCMPreviewCooldownSwipeEnabled
    end
    icon.cooldown:SetShown(showSwipe)
    icon.__puiPCMPreviewCooldownEnabled = showSwipe
  end

  if icon.__puiPCMPreviewCooldownTextEnabled ~= nil then
    icon.cooldownText:SetShown(
      auraActive and icon.__puiPCMPreviewDurationTextEnabled
        or (cooldownActive or gcdActive) and icon.__puiPCMPreviewCooldownTextEnabled
        or false
    )
  end

  local alpha
  local saturation
  if auraActive then
    alpha = icon.__puiPCMPreviewAuraAlpha or 1
    saturation = icon.__puiPCMPreviewAuraSaturation
  elseif cooldownActive then
    alpha = icon.__puiPCMPreviewCooldownAlpha or 1
    saturation = icon.__puiPCMPreviewCooldownSaturation
  else
    alpha = icon.__puiPCMPreviewReadyAlpha or 1
    saturation = icon.__puiPCMPreviewReadySaturation
  end
  icon.frame:SetAlpha(alpha)
  icon.icon:SetDesaturation(
    saturation == nil and 0 or 1 - Clamp(saturation, 0, 1)
  )

  if icon.__puiPCMPreviewCooldownEnabled then
    local cycle = math_floor(
      (phase + icon.__puiPCMPreviewPhaseOffset) / duration
    )

    if cycle ~= icon.__puiPCMPreviewCooldownCycle then
      icon.__puiPCMPreviewCooldownCycle = cycle
      icon.cooldown:SetCooldown(GetTime() - elapsed, duration)
    end
  end

  if icon.cooldownText:IsShown() then
    icon.cooldownText:SetText(tostring(math_ceil(remaining)))
  end

  if icon.chargeText:IsShown() then
    local charge = math_floor(elapsed / math_max(1, duration / 3)) + 1
    icon.chargeText:SetText(tostring(math_min(3, charge)))
  end

  local glowState = auraActive and "AURA" or cooldownActive and "COOLDOWN" or "READY"
  if glowState ~= icon.__puiPCMPreviewGlowState then
    icon.__puiPCMPreviewGlowState = glowState
    local style
    local color
    local design
    local thickness
    if glowState == "AURA" then
      style = icon.__puiPCMPreviewAuraGlowStyle
      color = icon.__puiPCMPreviewAuraGlowColor
      design = icon.__puiPCMPreviewAuraGlowDesign
      thickness = icon.__puiPCMPreviewAuraGlowThickness
    elseif glowState == "COOLDOWN" then
      style = icon.__puiPCMPreviewCooldownGlowStyle
      color = icon.__puiPCMPreviewCooldownGlowColor
      design = icon.__puiPCMPreviewCooldownGlowDesign
    else
      style = icon.__puiPCMPreviewReadyGlowStyle
      color = icon.__puiPCMPreviewReadyGlowColor
      design = icon.__puiPCMPreviewReadyGlowDesign
    end

    PCMPreview_ConfigureGlow(
      icon,
      icon.frame,
      math_max(1, icon.frame:GetWidth()),
      math_max(1, icon.frame:GetHeight()),
      style or "NONE",
      color,
      design,
      thickness
    )
    if icon.__puiPCMPreviewGlow then
      Glow.PlayBurst(icon.__puiPCMPreviewGlow)
    end

    local refresh = glowState == "AURA" and icon.__puiPCMPreviewRefreshSource or nil
    PCMPreview_ConfigureRefreshGlow(
      icon,
      icon.frame,
      refresh and refresh.refreshGlowStyle or "NONE",
      refresh and refresh.refreshGlowColor,
      refresh and refresh.refreshGlowDesign
    )
  end
  PCMPreview_UpdateCueGlow(icon, phase)
end

local function PCMPreview_UpdateDurationVisuals(bar, phase, duration, elapsed)
  local progress = elapsed / duration
  local remaining = math_max(0, duration - elapsed)
  local status = bar.__puiPCMPreviewDurationStatus
  local text = bar.__puiPCMPreviewDurationText

  if status then
    status:SetMinMaxValues(0, 1)
    status:SetValue(
      bar.__puiPCMPreviewDurationDrain and (1 - progress) or progress
    )
  end

  if text and text:IsShown() then
    text:SetText(string_format("%.0f", remaining))
  end

  if bar.__puiPCMPreviewDurationIcon then
    local cycle = math_floor(
      (phase + bar.__puiPCMPreviewPhaseOffset) / duration
    )

    if cycle ~= bar.__puiPCMPreviewDurationCycle then
      bar.__puiPCMPreviewDurationCycle = cycle
      bar.durationCooldown:SetCooldown(GetTime() - elapsed, duration)
    end

    if bar.durationIconText:IsShown() then
      bar.durationIconText:SetText(string_format("%.0f", remaining))
    end
  end
end

local function PCMPreview_UpdateBar(bar, phase)
  if not bar.frame:IsShown() then
    return
  end

  local mode = bar.__puiPCMPreviewMode

  PCMPreview_UpdateCueGlow(bar, phase)
  if bar.__puiPCMPreviewCustomGlowEnabled or bar.__puiPCMPreviewRefreshGlowEnabled then
    local glowElapsed = (
      phase + bar.__puiPCMPreviewPhaseOffset
    ) % 8
    if bar.__puiPCMPreviewCustomGlowEnabled then
      bar.__puiPCMPreviewGlow.root:SetShown(glowElapsed < 3)
    end
    if bar.__puiPCMPreviewRefreshGlowEnabled then
      bar.__puiPCMPreviewRefresh.__puiPCMPreviewGlow.root:SetShown(glowElapsed < 3)
    end
  elseif not bar.__puiPCMPreviewCueEnabled then
    PCMPreview_HideGlow(bar)
  end

  if mode == "charge" then
    local maxCharges = bar.__puiPCMPreviewMaxCharges
    local rechargeDuration = bar.__puiPCMPreviewChargeDuration
    local spendDuration = bar.__puiPCMPreviewChargeSpendDuration
    local spendPhase = (maxCharges + 1) * spendDuration
    local cycleDuration = spendPhase + maxCharges * rechargeDuration
    local cycleElapsed = (
      phase + bar.__puiPCMPreviewPhaseOffset
    ) % cycleDuration
    local currentCharges
    local activeSlot
    local rechargeProgress = 0

    if cycleElapsed < spendPhase then
      local spendStep = math_floor(cycleElapsed / spendDuration)
      currentCharges = math_max(0, maxCharges - spendStep)
    else
      local rechargeElapsed = cycleElapsed - spendPhase
      local completedCharges = math_min(
        maxCharges,
        math_floor(rechargeElapsed / rechargeDuration)
      )

      currentCharges = completedCharges

      if completedCharges < maxCharges then
        activeSlot = completedCharges + 1
        rechargeProgress = (
          rechargeElapsed - completedCharges * rechargeDuration
        ) / rechargeDuration
      end
    end

    PCMPresentation.ApplyChargeCount(
      bar.chargePresentation,
      currentCharges
    )

    for index = 1, maxCharges do
      local slot = bar.chargeSlots[index]
      local isRecharging = index == activeSlot
      slot.rechargeBar:SetShown(isRecharging)

      if isRecharging then
        slot.rechargeBar:SetMinMaxValues(0, 1)
        slot.rechargeBar:SetValue(
          bar.__puiPCMPreviewChargeDrain
            and (1 - rechargeProgress)
            or rechargeProgress
        )
      end
    end

    local rechargingSlot = activeSlot and bar.chargeSlots[activeSlot]
    PCMPresentation.AnchorChargeTimerText(
      bar.chargePresentation,
      bar.__puiPCMPreviewChargeConfig,
      activeSlot ~= nil,
      rechargingSlot and rechargingSlot.rechargeBar
    )

    local chargeText = bar.chargePresentation.timerText
    if bar.__puiPCMPreviewChargeConfig.showText ~= false and activeSlot then
      local remaining = rechargeDuration * (1 - rechargeProgress)
      chargeText:SetText(string_format("%.0f", remaining))
      chargeText:Show()
    else
      chargeText:SetText("")
      chargeText:Hide()
    end

    return
  end

  local duration = bar.__puiPCMPreviewDuration
  local elapsed = (phase + bar.__puiPCMPreviewPhaseOffset) % duration
  local progress = elapsed / duration
  local remaining = math_max(0, duration - elapsed)

  if mode == "duration" then
    PCMPreview_UpdateDurationVisuals(bar, phase, duration, elapsed)
  elseif mode == "cooldown" then
    bar.status:SetMinMaxValues(0, 1)
    bar.status:SetValue(
      bar.__puiPCMPreviewDrain and (1 - progress) or progress
    )
    bar.valueText:SetText(string_format("%.0f", remaining))
  elseif mode == "stack" then
    local maxStacks = bar.__puiPCMPreviewMaxStacks
    local stepDuration = 0.6
    local step = math_floor(
      (phase + bar.__puiPCMPreviewPhaseOffset) / stepDuration
    )
    local cycleLength = math_max(1, maxStacks * 2)
    local cycleStep = step % cycleLength
    local stacks = cycleStep <= maxStacks
      and cycleStep
      or cycleLength - cycleStep

    for index = 1, maxStacks do
      local fillIndex = bar.__puiPCMPreviewStackReverse and (maxStacks - index + 1) or index
      bar.stackSegments[index]:SetValue(fillIndex <= stacks and 1 or 0)
    end

    if bar.valueText:IsShown() then
      bar.valueText:SetText(tostring(stacks))
    end

    PCMPreview_UpdateDurationVisuals(bar, phase, duration, elapsed)
  end
end

local function PCMPreview_UpdateAnimation(box)
  local phase = box.__puiPCMPreviewPhase or 0
  local panels = box.__puiPCMPreviewPanels
  local panelKey = box.__puiPCMPreviewPanelKey

  if panelKey == "essential"
    or panelKey == "utility"
    or panelKey == "buffs"
    or panelKey == "consumables"
  then
    local panel = panels[panelKey]
    local icons = panel.__puiPCMPreviewIcons
    local count = panel.__puiPCMPreviewVisibleIconCount or 0

    for index = 1, count do
      PCMPreview_UpdateIcon(icons[index], phase)
    end
    return
  end

  if panelKey == "buffBars" then
    local bars = panels.buffBars.__puiPCMPreviewBars
    for index = 1, #bars do
      PCMPreview_UpdateBar(bars[index], phase)
    end
    return
  end

  if panelKey == "custom" then
    local panel = panels.custom
    local barCount = panel.__puiPCMPreviewVisibleBarCount or 0
    local iconCount = panel.__puiPCMPreviewVisibleIconCount or 0

    for index = 1, barCount do
      PCMPreview_UpdateBar(panel.__puiPCMPreviewBars[index], phase)
    end

    for index = 1, iconCount do
      PCMPreview_UpdateIcon(panel.__puiPCMPreviewIcons[index], phase)
    end
  end
end

local function PCMPreview_OnUpdate(box, elapsed)
  if box.__puiPCMOrderDrag then
    -- The preview frame owns release detection because the dragged button moves.
    if IsMouseButtonDown("LeftButton") then
      PCMPreview_UpdateOrderDrag(box)
    else
      PCMPreview_FinishOrderDrag(box)
    end
  end
  box.__puiPCMPreviewPhase = (box.__puiPCMPreviewPhase or 0) + elapsed
  box.__puiPCMPreviewAnimationElapsed =
    (box.__puiPCMPreviewAnimationElapsed or 0) + elapsed

  if box.__puiPCMPreviewAnimationElapsed >= 0.05 then
    box.__puiPCMPreviewAnimationElapsed = 0
    PCMPreview_UpdateAnimation(box)
  end
end

function PCMPreview.RefreshBox(box)
  if not box:IsVisible() then
    return
  end

  PCMPreview_CancelOrderDrag(box)
  PCMPreview_Configure(box)
  PCMPreview_UpdateAnimation(box)
end

function PCMPreview.Refresh()
  for box in pairs(PCMPreviewBoxes) do
    PCMPreview.RefreshBox(box)
  end
end

function PCMPreview.Build(addon, frame, shell, path)
  local previewHost = shell.previewHost
  local box = frame.__puiPCMPreviewBox

  if not box then
    box = PreviewBox.Create(previewHost)
    frame.__puiPCMPreviewBox = box

    box:SetTitle("Cooldown Manager preview")
    box:SetDescription(
      "100% zoom matches the in-game widget size. Click an icon to open its settings."
    )

    PCMPreview_EnsureContents(box)
    box:SetScript("OnUpdate", PCMPreview_OnUpdate)
    box:HookScript("OnHide", PCMPreview_CancelOrderDrag)

    local canvas = box:GetCanvas()
    canvas:HookScript("OnSizeChanged", function()
      local panelKey = box.__puiPCMPreviewPanelKey
      if (panelKey == "essential" or panelKey == "utility")
        and box.__puiPCMPreviewCanvasWidth
      then
        return
      end

      PCMPreview.RefreshBox(box)
    end)

    PCMPreviewBoxes[box] = true
  end

  local activeTab = type(path) == "table"
    and path[1] == "CooldownManager"
    and (path[2] == "groups" and path[3] or path[2])
    or "overview"
  local previewState = shell:GetPreviewState()
  if type(previewState.pcmZooms) ~= "table" then
    previewState.pcmZooms = {}
  end

  local panelKey = PREVIEW_PANEL_BY_TAB[activeTab]
  if not panelKey then
    local groups = ns.PCMGroupManager:GetGroups()
    local group = groups.byID[activeTab]
    if group then
      if group.defaultViewerKey == "UtilityCooldownViewer" then
        panelKey = "utility"
      elseif group.defaultViewerKey == "BuffIconCooldownViewer" then
        panelKey = "buffs"
      elseif group.kind == "BAR" then
        panelKey = "buffBars"
      else
        panelKey = "essential"
      end
    end
  end
  box.__puiPCMPreviewPanelKey = panelKey or "essential"
  box.__puiPCMPreviewGroupID = activeTab
  box.__puiPCMPreviewState = previewState

  for key, panel in pairs(box.__puiPCMPreviewPanels) do
    local zoom = Clamp(previewState.pcmZooms[key] or 1, 0.25, 2)

    panel.__puiPCMPreviewZoom = zoom
    panel.__puiPCMPreviewZoomControl:SetZoom(zoom)
  end

  box:SetParent(previewHost)

  local previewToggle = frame.__puiPreviewToggleButton
  local titleRightInset = previewToggle and previewToggle:IsShown()
    and (previewToggle:GetWidth() + 28) or 14

  box.title:ClearAllPoints()
  box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -12)
  box.title:SetPoint("TOPRIGHT", box, "TOPRIGHT", -titleRightInset, -12)

  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", previewHost, "TOPLEFT", 0, 0)
  box:SetPoint("TOPRIGHT", previewHost, "TOPRIGHT", 0, 0)
  box:SetPoint("BOTTOMRIGHT", previewHost, "BOTTOMRIGHT", 0, 0)

  local boxLevel = previewHost:GetFrameLevel() + 1
  local canvas = box:GetCanvas()

  box:SetFrameStrata(previewHost:GetFrameStrata())
  box:SetFrameLevel(boxLevel)

  if box._puiBg then
    box._puiBg:SetFrameStrata(box:GetFrameStrata())
    box._puiBg:SetFrameLevel(math_max(0, boxLevel - 1))
  end

  canvas:SetFrameStrata(box:GetFrameStrata())
  canvas:SetFrameLevel(boxLevel + 1)

  if canvas._puiBg then
    canvas._puiBg:SetFrameStrata(canvas:GetFrameStrata())
    canvas._puiBg:SetFrameLevel(boxLevel)
  end

  canvas:SetClipsChildren(true)

  box.__puiPCMPreviewAddon = addon
  box:Show()
  PCMPreview.RefreshBox(box)

  return true
end
PCMPreview_EnsureContents = P:Def("EnsureContents", PCMPreview_EnsureContents)
PCMPreview_Layout = P:Def("Layout", PCMPreview_Layout)
PCMPreview_Configure = P:Def("Configure", PCMPreview_Configure)
PCMPreview_UpdateIcon = P:Def("UpdateIcon", PCMPreview_UpdateIcon)
PCMPreview_UpdateDurationVisuals = P:Def("UpdateDurationVisuals", PCMPreview_UpdateDurationVisuals)
PCMPreview_UpdateBar = P:Def("UpdateBar", PCMPreview_UpdateBar)
PCMPreview_UpdateAnimation = P:Def("UpdateAnimation", PCMPreview_UpdateAnimation)
PCMPreview_OnUpdate = P:Def("OnUpdate", PCMPreview_OnUpdate)
PCMPreview.Build = P:Def("Build", PCMPreview.Build)
