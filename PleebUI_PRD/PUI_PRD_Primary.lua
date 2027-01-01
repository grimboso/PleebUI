-- File: PUI_PRD_Primary.lua


local ns = LibStub("AceAddon-3.0"):GetAddon("PleebUI").ModuleNamespace


local Theme             = ns.Theme
local Presentation      = ns.Presentation
local M                 = ns.Modules.PRD
local Unpack            = unpack
local UnpackColor       = ns.Util.UnpackColor
local _PUI_PRD_GetNativeBarText
local _PUI_PRD_ApplyNativeTextConfig
local _PUI_PRD_RefreshNativeTextMouseover
local nativeMouseSetter
if ns.Client.IsRetail122 then
  nativeMouseSetter = "SetAllowTargeting"
elseif not ns.Client.IsForever and Enum.EditModePersonalResourceDisplaySetting.AllowMouseoverThrough ~= nil then
  -- 12.1.7 fallback: remove this branch when 12.1.7 support ends.
  nativeMouseSetter = "SetAllowMouseoverThrough"
end

-- Keep PleebUI bookkeeping off Blizzard-owned PRD objects; their native power/text paths can receive secret values.
local _PUI_PRD_NativeBarState = setmetatable({}, { __mode = "k" })
local _PUI_PRD_NativeRegionState = setmetatable({}, { __mode = "k" })
local _PUI_PRD_NativeFontState = setmetatable({}, { __mode = "k" })
local _PUI_PRD_NativePresentation = setmetatable({}, { __mode = "k" })
local _PUI_PRD_NativeMouseoverHooks = setmetatable({}, { __mode = "k" })

local function _PUI_PRD_GetBarState(bar)
  local state = _PUI_PRD_NativeBarState[bar]
  if not state then
    state = {}
    _PUI_PRD_NativeBarState[bar] = state
  end
  return state
end

local function _PUI_PRD_GetRegionState(region)
  local state = _PUI_PRD_NativeRegionState[region]
  if not state then
    state = {}
    _PUI_PRD_NativeRegionState[region] = state
  end
  return state
end


local P = ns.Pleebug:DropIn({}, { name = "PRD_Primary" })
local _, PLAYER_CLASS = UnitClass("player")


local function _PUI_ShouldApply()
  return M.db.profile.enabled and M:IsEnabled()
end

local function _PUI_PrimaryEnabled()
  return M.db.profile.hidePrimary ~= true
end

local function _PUI_GetStyleForBackdrop(self, key)
  return self:GetBarAppearance(key == "healthBox" and "health" or "primary").style
end


local function _PUI_GetNativeBarOwner(self, role)
  if role == "health" then
    return self.health, "healthBox"
  end

  return self.primary, "primaryBox"
end

local function _PUI_ApplyNativeBarGeometry(self, bar, role)
  local owner, key = _PUI_GetNativeBarOwner(self, role)
  local style = _PUI_GetStyleForBackdrop(self, key)
  local inset = self:GetBarBorderThickness(style, owner)

  if bar:GetParent() ~= owner then
    bar:SetParent(owner)
  end

  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", owner, "TOPLEFT", inset, -inset)
  bar:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -inset, inset)

  return owner
end

local function _PUI_ApplyBackdropStyle(self, target, bg, border, key)
  local st = _PUI_GetStyleForBackdrop(self, key)
  local r, g, b, a = UnpackColor(st.bgColor)
  local thickness = self:GetBarBorderThickness(st, target)
  local borderColor = st.borderColor
  local br, bgc, bb, ba = UnpackColor(borderColor)

  local prev = bg.__puiStyleVals
  if prev
    and prev.r == r
    and prev.g == g
    and prev.b == b
    and prev.a == a
    and prev.th == thickness
    and prev.br == br
    and prev.bgc == bgc
    and prev.bb == bb
    and prev.ba == ba
  then
    return
  end

  if not prev then
    prev = {}
    bg.__puiStyleVals = prev
  end

  prev.r = r
  prev.g = g
  prev.b = b
  prev.a = a
  prev.th = thickness
  prev.br = br
  prev.bgc = bgc
  prev.bb = bb
  prev.ba = ba

  bg:SetColorTexture(r, g, b, a)
  self:ApplyBarBorder(border, thickness, borderColor)
end

local function _EnsurePUIBackdrop(self, target, key)
  self._puiBackdrops = self._puiBackdrops or {}

  local bg = self._puiBackdrops[key]

  if not bg then
    bg = target:CreateTexture(nil, "BACKGROUND", nil, 0)
    self._puiBackdrops[key] = bg
  end

  bg:ClearAllPoints()
  bg:SetAllPoints(target)

  local border = bg._puiBorderFrame
  if not border then
    border = CreateFrame("Frame", nil, target)
    border:EnableMouse(false)
    bg._puiBorderFrame = border
  elseif border:GetParent() ~= target then
    border:SetParent(target)
  end

  border:ClearAllPoints()
  border:SetAllPoints(target)
  border:SetFrameStrata(target:GetFrameStrata())
  border:SetFrameLevel(target:GetFrameLevel() + 20)

  _PUI_ApplyBackdropStyle(self, target, bg, border, key)

  bg:Show()
  border:Show()

  return bg
end

local function _PUI_PRD_EnsurePrimaryTickOverlay(self)
  local owner = self.primary
  local overlay = self._puiPrimaryTickOverlay
  if not overlay then
    overlay = CreateFrame("Frame", nil, owner)
    overlay:EnableMouse(false)
    self._puiPrimaryTickOverlay = overlay
    self._puiPrimaryTickTextures = {}
  elseif overlay:GetParent() ~= owner then
    overlay:SetParent(owner)
  end

  overlay:SetFrameStrata(owner:GetFrameStrata())
  overlay:SetFrameLevel(owner:GetFrameLevel() + 10)
  return overlay
end

-- Returns nil when the spell is not known, is free right now or does not use the power on the bar.
local function _PUI_PRD_GetSpellTickValue(entry, powerType)
  local spellID = C_Spell.GetOverrideSpell(entry.spellID)
  if not C_SpellBook.IsSpellKnownOrInSpellBook(entry.spellID)
    and not C_SpellBook.IsSpellKnownOrInSpellBook(spellID)
  then
    return nil
  end

  for _, cost in ipairs(C_Spell.GetSpellPowerCost(spellID) or {}) do
    if cost.type == powerType and cost.minCost > 0
      and (cost.requiredAuraID == 0 or cost.hasRequiredAura)
    then
      return cost.minCost
    end
  end
  return nil
end

-- The cost is saved as the value, so the tick keeps a place when it is read without its spell.
function M.GetPrimaryTickValue(entry, powerType)
  if not entry.spellID then
    return entry.value
  end

  local value = _PUI_PRD_GetSpellTickValue(entry, powerType)
  entry.value = value or entry.value
  return value
end

-- Shared by the live bar and the preview. Ticks above the maximum are left out.
function M.LayoutPrimaryTicks(overlay, textures, config, maximum, width, autoHeight)
  local shown = 0
  if config and config.enabled == true and maximum and maximum > 0 and width > 0 then
    local _, powerType = M:GetPrimaryResourceKey()
    for index = 1, #config.entries do
      local entry = config.entries[index]
      local value = M.GetPrimaryTickValue(entry, powerType)

      if value and value >= 0 and value <= maximum then
        shown = shown + 1

        local tick = textures[shown]
        if not tick then
          tick = overlay:CreateTexture(nil, "OVERLAY", nil, 7)
          textures[shown] = tick
        end

        local height = entry.height or 0
        tick:ClearAllPoints()
        tick:SetSize(
          ns.Pixel.Round(ns.Util.Clamp(entry.width or 2, 1, 50)),
          height <= 0 and autoHeight or ns.Pixel.Round(ns.Util.Clamp(height, 1, 50))
        )
        tick:SetPoint("CENTER", overlay, "LEFT", ns.Pixel.Round(width * value / maximum), 0)
        tick:SetColorTexture(UnpackColor(entry.color))
        tick:Show()
      end
    end
  end

  for index = shown + 1, #textures do
    textures[index]:Hide()
  end
  overlay:SetShown(shown > 0)
end

-- Costs change with talents and buffs. Only bars with a tick that follows a spell listen for that.
local function _PUI_PRD_UpdateSpellTickEvents(self, tickConfig)
  local values
  if self._puiRuntimeStarted and tickConfig then
    local _, powerType = self:GetPrimaryResourceKey()
    for index, entry in ipairs(tickConfig.entries) do
      if entry.spellID then
        values = values or {}
        values[index] = M.GetPrimaryTickValue(entry, powerType) or false
      end
    end
  end

  self._puiSpellTickValues = values
  if values then
    self:RegisterEvent("SPELL_UPDATE_USABLE", "OnSpellTickCostChanged")
    self:RegisterEvent("SPELLS_CHANGED", "OnSpellTickCostChanged")
  else
    self:UnregisterEvent("SPELL_UPDATE_USABLE")
    self:UnregisterEvent("SPELLS_CHANGED")
  end
end

function M:OnSpellTickCostChanged()
  local resourceSettings = self:GetPrimaryResourceSettings()
  local _, powerType = self:GetPrimaryResourceKey()
  local entries = resourceSettings and resourceSettings.ticks.entries or {}
  for index, value in pairs(self._puiSpellTickValues) do
    local entry = entries[index]
    if not entry or not entry.spellID or (M.GetPrimaryTickValue(entry, powerType) or false) ~= value then
      self:RefreshPrimaryTicks()
      ns.PRDPreview.MarkDirty()
      return
    end
  end
end

function M:RefreshPrimaryTicks()
  local owner = self.primary
  local resourceSettings = self:GetPrimaryResourceSettings()
  local tickConfig = resourceSettings and resourceSettings.ticks
  local shown = self.db.profile.hidePrimary ~= true and tickConfig and tickConfig.enabled == true
  _PUI_PRD_UpdateSpellTickEvents(self, shown and tickConfig or nil)

  if not shown then
    if self._puiPrimaryTickOverlay then
      self._puiPrimaryTickOverlay:Hide()
    end
    return
  end

  local inset = self:GetBarBorderThickness(self:GetBarAppearance("primary").style, owner)
  local overlay = _PUI_PRD_EnsurePrimaryTickOverlay(self)
  overlay:ClearAllPoints()
  overlay:SetPoint("TOPLEFT", owner, "TOPLEFT", inset, -inset)
  overlay:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -inset, inset)
  M.LayoutPrimaryTicks(
    overlay,
    self._puiPrimaryTickTextures,
    tickConfig,
    self:GetPrimaryTickMaximum(tickConfig),
    math.max(0, owner:GetWidth() - inset * 2),
    math.max(1, owner:GetHeight() - inset * 2)
  )
end

local function _PUI_PRD_HideNativeAnonymousBackground(bar)
  local statusTexture = bar:GetStatusBarTexture()
  local count = select("#", bar:GetRegions())

  for i = 1, count do
    local region = select(i, bar:GetRegions())

    if region:IsObjectType("Texture")
      and region ~= statusTexture
      and region ~= bar.myHealPrediction
      and region ~= bar.otherHealPrediction
      and region ~= bar.totalAbsorb
      and region ~= bar.totalAbsorbOverlay
      and region ~= bar.myHealAbsorb
      and region ~= bar.myHealAbsorbLeftShadow
      and region ~= bar.myHealAbsorbRightShadow
      and region ~= bar.overAbsorbGlow
      and region ~= bar.overHealAbsorbGlow
      and region ~= bar.ManaCostPredictionBar
    then
      region:Hide()
      region:SetAlpha(0)
      region:SetTexture(nil)
    end
  end
end

local function _PUI_PRD_GetNativeBarConfig(self, role)
  if role == "health" then
    return self.db.profile.health
  end

  return self.__puiEffectivePrimarySkin or self.db.profile.primary
end

local function _PUI_PRD_GetClassColor()
  return RAID_CLASS_COLORS[PLAYER_CLASS]:GetRGBA()
end

local function _PUI_PRD_ApplyNativeBarTexture(self, bar, role)
  local cfg = self:GetBarAppearance(role)

  bar:SetStatusBarTexture(ns.BarWidget.ResolveStatusBarTexture(cfg.texture))

  local sbtex = bar:GetStatusBarTexture()
  sbtex:SetHorizTile(false)
  sbtex:SetVertTile(false)
  if cfg.squareTexture ~= false then
    sbtex:SetTexCoord(0, 1, 0, 1)
  end
  sbtex:SetDrawLayer("ARTWORK", 1)
end

local function _PUI_PRD_ApplyNativeBarColor(bar, cfg)
  local mode = cfg.colorMode
  local state = _PUI_PRD_GetBarState(bar)

  if not state.defaultStatusBarColor then
    state.defaultStatusBarColor = { bar:GetStatusBarColor() }
  end

  if mode == "CUSTOM" then
    state.forcedStatusBarColor = true
    bar:SetStatusBarColor(UnpackColor(cfg.customColor))
  elseif mode == "CLASS" then
    state.forcedStatusBarColor = true
    bar:SetStatusBarColor(_PUI_PRD_GetClassColor())
  elseif mode == "TEXTURE" then
    state.forcedStatusBarColor = true
    bar:SetStatusBarColor(1, 1, 1, 1)
  elseif state.forcedStatusBarColor then
    state.forcedStatusBarColor = nil
    bar:SetStatusBarColor(Unpack(state.defaultStatusBarColor))
  end
end

local function _PUI_PRD_SetRegionColor(region, r, g, b, a)
  local state = _PUI_PRD_GetRegionState(region)

  if not state.defaultColor then
    state.defaultColor = { region:GetVertexColor() }
  end

  if r then
    state.forcedColor = true
    region:SetVertexColor(r, g, b, a)
  elseif state.forcedColor then
    state.forcedColor = nil
    region:SetVertexColor(Unpack(state.defaultColor))
  end
end

local function _PUI_PRD_GetEffectTint(cfg)
  local mode = cfg.colorMode

  if mode == "CUSTOM" then
    return UnpackColor(cfg.customColor)
  elseif mode == "CLASS" then
    return _PUI_PRD_GetClassColor()
  elseif mode == "TEXTURE" then
    return 1, 1, 1, 1
  end

  return nil
end

local function _PUI_PRD_ApplyNativeBarEffects(self, bar, role, cfg)
  local tex = ns.BarWidget.ResolveStatusBarTexture(self:GetBarAppearance(role).texture)
  local r, g, b, a = _PUI_PRD_GetEffectTint(cfg)
  local regions

  if role == "health" then
    regions = {
      bar.myHealPrediction,
      bar.otherHealPrediction,
      bar.myHealAbsorb,
      bar.totalAbsorb,
    }
  else
    regions = {
      bar.ManaCostPredictionBar,
    }
  end

  for i = 1, #regions do
    regions[i]:SetTexture(tex)
    _PUI_PRD_SetRegionColor(regions[i], r, g, b, a)
  end
end

local PRDBarPresentation = {}

function M.ResolveTextFont(config)
  local flags = Theme.GetOutlineFlags(config, "flags")
  local size = ns.Util.Clamp(config.size, 6, 72)
  return ns.OptionsUtil.FetchFontPath(config.font, config.useGlobalFont), flags, Theme.ResolveFontSize(size, "resourceDisplay")
end

local function _PUI_PRD_CreatePreviewBar(parent)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetFrameLevel(parent:GetFrameLevel() + 2)
  frame:EnableMouse(true)

  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(frame)

  local status = CreateFrame("StatusBar", nil, frame)
  status:SetFrameLevel(frame:GetFrameLevel() + 1)
  status:SetMinMaxValues(0, 1)
  status:SetValue(1)

  local iconFrame = CreateFrame("Frame", nil, frame)
  iconFrame:SetFrameLevel(frame:GetFrameLevel() + 2)
  iconFrame:Hide()

  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(iconFrame)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  local textHolder = CreateFrame("Frame", nil, frame)
  textHolder:SetAllPoints(status)
  textHolder:SetFrameLevel(frame:GetFrameLevel() + 30)

  local leftText = textHolder:CreateFontString(nil, "OVERLAY")
  leftText:SetJustifyH("LEFT")

  local rightText = textHolder:CreateFontString(nil, "OVERLAY")
  rightText:SetJustifyH("RIGHT")

  local centerText = textHolder:CreateFontString(nil, "OVERLAY")
  centerText:SetJustifyH("CENTER")

  return {
    frame = frame,
    background = background,
    status = status,
    iconFrame = iconFrame,
    icon = icon,
    leftText = leftText,
    rightText = rightText,
    centerText = centerText,
    preview = true,
  }
end

local function _PUI_PRD_GetNativePresentation(bar, role)
  local instance = _PUI_PRD_NativePresentation[bar]
  if instance then
    instance.role = role
    return instance
  end

  instance = {
    frame = bar,
    status = bar,
    role = role,
    preview = false,
  }
  _PUI_PRD_NativePresentation[bar] = instance
  return instance
end

function PRDBarPresentation.Create(parent)
  return _PUI_PRD_CreatePreviewBar(parent)
end

function PRDBarPresentation.BindDataProvider(instance, provider)
  instance.provider = provider
end

function PRDBarPresentation.ApplyStyle(instance, state)
  if instance.preview ~= true then
    local bar = instance.status
    local role = state.role
    local cfg = state.config
    local owner, boxKey = _PUI_GetNativeBarOwner(M, role)

    _EnsurePUIBackdrop(M, owner, boxKey)
    _PUI_PRD_ApplyNativeBarTexture(M, bar, role)
    _PUI_PRD_HideNativeAnonymousBackground(bar)
    _PUI_PRD_ApplyNativeBarColor(bar, cfg)
    _PUI_PRD_ApplyNativeBarEffects(M, bar, role, cfg)
    _PUI_PRD_ApplyNativeTextConfig(M, bar, role)
    return
  end

  local appearance = state.appearance
  local style = appearance.style
  local borderSize = M:GetBarBorderThickness(style, instance.frame)
  local borderColor = style.borderColor
  local texture = ns.BarWidget.ResolveStatusBarTexture(appearance.texture)

  instance.background:SetColorTexture(UnpackColor(style.bgColor))
  M:ApplyBarBorder(instance.frame, borderSize, borderColor)
  instance.status:SetStatusBarTexture(texture)
  instance.status:SetStatusBarColor(UnpackColor(state.color))

  local statusTexture = instance.status:GetStatusBarTexture()
  statusTexture:SetHorizTile(false)
  statusTexture:SetVertTile(false)
  statusTexture:SetTexCoord(0, 1, 0, 1)

  local path, flags, size = M.ResolveTextFont(state.textConfig)
  local texts = { instance.leftText, instance.rightText, instance.centerText }
  for index = 1, #texts do
    local text = texts[index]
    ns.Theme.SetRuntimeFont(text, path, size, flags)
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
  end
end

function PRDBarPresentation.ApplyGeometry(instance, state)
  if instance.preview ~= true then
    local role = state.role
    if InCombatLockdown() and instance.status:IsProtected() then
      M._puiNativeGeometryRefresh = M._puiNativeGeometryRefresh or {}
      M._puiNativeGeometryRefresh[role] = true
    else
      _PUI_ApplyNativeBarGeometry(M, instance.status, role)
    end
    return
  end

  local frame = instance.frame
  local inset = M:GetBarBorderThickness(state.appearance.style, frame)
  local iconSpellID = state.iconSpellID

  frame:SetSize(state.width, state.height)
  instance.iconFrame:ClearAllPoints()
  instance.status:ClearAllPoints()

  if iconSpellID then
    local height = math.max(1, frame:GetHeight() - inset * 2)
    instance.iconFrame:SetSize(height, height)
    instance.iconFrame:SetPoint("LEFT", frame, "LEFT", inset, 0)
    instance.icon:SetTexture(C_Spell.GetSpellTexture(iconSpellID) or "Interface\\Icons\\INV_Misc_QuestionMark")
    instance.iconFrame:Show()

    instance.status:SetPoint("TOPLEFT", instance.iconFrame, "TOPRIGHT", state.iconGap, 0)
    instance.status:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
  else
    instance.iconFrame:Hide()
    instance.status:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    instance.status:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
  end

  instance.leftText:ClearAllPoints()
  instance.leftText:SetPoint("LEFT", instance.status, "LEFT", 4, 0)
  instance.leftText:SetPoint("RIGHT", instance.status, "CENTER", -2, 0)
  instance.rightText:ClearAllPoints()
  instance.rightText:SetPoint("LEFT", instance.status, "CENTER", 2, 0)
  instance.rightText:SetPoint("RIGHT", instance.status, "RIGHT", -4, 0)
  instance.centerText:ClearAllPoints()
  instance.centerText:SetPoint("CENTER", instance.status, "CENTER", 0, 0)
end

function PRDBarPresentation.ApplyVisibility(instance, state)
  if state.skipVisibility == true then
    return
  end

  local visible = state.visible ~= false
  instance.frame:SetShown(visible)
  if not visible then
    return
  end

  if instance.preview ~= true then
    return
  end

  local provider = instance.provider
  local maximum = Presentation.Read(provider, "maximum", 100, instance, state)

  instance.status:SetMinMaxValues(Presentation.Read(provider, "minimum", 0, instance, state), maximum)
  instance.status:SetValue(Presentation.Read(provider, "value", maximum, instance, state))
  instance.leftText:SetText(Presentation.Read(provider, "leftText", "", instance, state))
  instance.rightText:SetText(Presentation.Read(provider, "rightText", "", instance, state))
  instance.centerText:SetText(Presentation.Read(provider, "centerText", "", instance, state))
end

function PRDBarPresentation.Release(instance)
  instance.provider = nil
  instance.frame:Hide()
  instance.frame:ClearAllPoints()
end

Presentation.Register("PRDBar", PRDBarPresentation)

function M:ApplyNativeBarSkin(bar, role)
  local instance = _PUI_PRD_GetNativePresentation(bar, role)
  Presentation.Apply("PRDBar", instance, {
    role = role,
    config = _PUI_PRD_GetNativeBarConfig(self, role),
    skipVisibility = true,
  })

  if bar:GetFrameLevel() < 2 then
    bar:SetFrameLevel(2)
  end

  local state = _PUI_PRD_GetBarState(bar)
  state.skinnedOnce = true
  state.skinnedRole = role
end




local function _OnSetupHealthBar(frame)
  if not _PUI_ShouldApply() then return end

  local bar = frame.HealthBarsContainer.healthBar
  M.blizz = M.blizz or {}
  M.blizz.health = bar
  local changed = (M.healthBar ~= bar)
  M.healthBar = bar

  local state = _PUI_PRD_NativeBarState[bar]
  if (not changed)
    and state
    and state.skinnedOnce == true
    and state.skinnedRole == "health"
    and not M.__puiHealthTextureDirty
  then
    return
  end

  if not InCombatLockdown() then
    M:MountHealthBar()
  else
    M:ApplyNativeBarSkin(bar, "health")
  end

  M.__puiHealthTextureDirty = false
end

local function _OnSetupPowerBar(frame)
  if not _PUI_ShouldApply() then return end
  if not _PUI_PrimaryEnabled() then return end

  local bar = frame.PowerBar
  M.blizz = M.blizz or {}
  M.blizz.primary = bar

  local changed = (M.primaryBar ~= bar)
  M.primaryBar = bar

  local state = _PUI_PRD_NativeBarState[bar]
  if (not changed)
    and state
    and state.skinnedOnce == true
    and state.skinnedRole == "primary"
    and not M.__puiPrimaryTextureDirty
  then
    return
  end

  if not InCombatLockdown() then
    M:MountPrimaryBar()
  else
    M:ApplyNativeBarSkin(bar, "primary")
  end

  M.__puiPrimaryTextureDirty = false
end

local function _OnSetupClassBar()
  if not _PUI_ShouldApply() then return end
  M:SetBlizzardSecondaryShown(not M.secondaryCustomEnabled)
end

function M:HookBlizzardSetupOnce()
  if self.__puiPRDSetupHooked then
    return
  end
  self.__puiPRDSetupHooked = true

  local frame = PersonalResourceDisplayFrame
  hooksecurefunc(frame, "SetupHealthBar", _OnSetupHealthBar)
  hooksecurefunc(frame, "SetupPowerBar", _OnSetupPowerBar)
  hooksecurefunc(frame, "SetupClassBar", _OnSetupClassBar)
  if nativeMouseSetter then
    hooksecurefunc(frame, nativeMouseSetter, function(nativeFrame)
      if _PUI_ShouldApply() then
        _PUI_PRD_RefreshNativeTextMouseover(nativeFrame.healthbar)
        _PUI_PRD_RefreshNativeTextMouseover(nativeFrame.PowerBar)
      end
      -- Applying an Edit Mode layout turns the hidden secure button's mouse back on.
      if ns.Client.IsRetail122 and M._puiBlizzardRootGhosted then
        M:SetBlizzardRootGhosted(true)
      end
    end)
  end
end


local function _StoreOriginalBarLayout(self, key, bar)
  self._puiOriginalLayout = self._puiOriginalLayout or {}
  if self._puiOriginalLayout[key]
    and self._puiOriginalLayout[key].bar == bar
  then
    return
  end

  local rec = { bar = bar }
  rec.parent = bar:GetParent()
  rec.points = {}
  rec.textures = {}

  for i = 1, bar:GetNumPoints() do
    rec.points[i] = { bar:GetPoint(i) }
  end

  local function CaptureRegions(frame)
    for i = 1, select("#", frame:GetRegions()) do
      local region = select(i, frame:GetRegions())
      if region:IsObjectType("Texture") then
        rec.textures[#rec.textures + 1] = {
          texture = region,
          atlas = region:GetAtlas(),
          file = region:GetTexture(),
          alpha = region:GetAlpha(),
          shown = region:IsShown(),
          vertexColor = { region:GetVertexColor() },
          texCoord = { region:GetTexCoord() },
        }
      end
    end
  end

  CaptureRegions(bar)
  CaptureRegions(rec.parent)

  rec.statusBarTexture = bar:GetStatusBarTexture():GetTexture()
  rec.statusBarColor = { bar:GetStatusBarColor() }

  self._puiOriginalLayout[key] = rec
end

local function _RestoreOriginalBarLayout(self, key, bar)
  local rec = self._puiOriginalLayout and self._puiOriginalLayout[key]
  if not rec or rec.bar ~= bar then
    return
  end

  bar:SetParent(rec.parent)
  bar:ClearAllPoints()
  for i = 1, #rec.points do
    bar:SetPoint(Unpack(rec.points[i]))
  end

  bar:SetStatusBarTexture(rec.statusBarTexture)
  bar:SetStatusBarColor(Unpack(rec.statusBarColor))

  for i = 1, #rec.textures do
    local state = rec.textures[i]
    local texture = state.texture

    if state.atlas then
      texture:SetAtlas(state.atlas)
    else
      texture:SetTexture(state.file)
    end

    texture:SetVertexColor(Unpack(state.vertexColor))
    texture:SetTexCoord(Unpack(state.texCoord))
    texture:SetAlpha(state.alpha)
    texture:SetShown(state.shown)

    _PUI_PRD_NativeRegionState[texture] = nil
  end

  local nativeState = _PUI_PRD_NativeBarState[bar]
  if nativeState and nativeState.originalMouseMotionEnabled ~= nil
    and bar:IsMouseMotionEnabled() ~= nativeState.originalMouseMotionEnabled
  then
    bar:EnableMouseMotion(nativeState.originalMouseMotionEnabled)
  end

  _PUI_PRD_NativeBarState[bar] = nil
  _PUI_PRD_NativePresentation[bar] = nil

  local centerText, leftText, rightText = _PUI_PRD_GetNativeBarText(bar)
  if nativeState and nativeState.originalTextAlpha then
    local alpha = nativeState.originalTextAlpha
    centerText:SetAlpha(alpha[1])
    leftText:SetAlpha(alpha[2])
    rightText:SetAlpha(alpha[3])
  end
  _PUI_PRD_NativeFontState[centerText] = nil
  _PUI_PRD_NativeFontState[leftText] = nil
  _PUI_PRD_NativeFontState[rightText] = nil

  bar:Show()
end

-- Runs before the bars are moved for the first time, so they can go back when the display is turned off.
function M:StoreBlizzardBars()
  _StoreOriginalBarLayout(self, "health", self.blizz.health)
  _StoreOriginalBarLayout(self, "primary", self.blizz.primary)
end

function M:RestoreBlizzardBars()
  if InCombatLockdown() then
    self._puiNativeRestorePending = true
    return false
  end

  self:AcquireBlizzardFrames()

  _RestoreOriginalBarLayout(self, "health", self.blizz.health)
  _RestoreOriginalBarLayout(self, "primary", self.blizz.primary)

  self._puiOriginalLayout = nil
  self._puiNativeRestorePending = nil
  return true
end


function M:MountPrimaryBar()
  if not _PUI_PrimaryEnabled() then
    if self.PrimaryText then
      self.PrimaryText:SetText("")
      self.PrimaryText:Hide()
    end
    return
  end

  local bar = self.blizz.primary
  self.primaryBar = bar -- store reference for text overlays

  _StoreOriginalBarLayout(self, "primary", bar)

  bar:Show()
  self:RefreshPrimaryTexture()
end

function M:MountHealthBar()
  local bar = self.blizz.health
  self.healthBar = bar

  -- Snapshot original layout once so we can restore on disable
  _StoreOriginalBarLayout(self, "health", bar)

  bar:Show()
  self:RefreshHealthTexture()
end

local function _EnsureFontSet(fs, cfg)
  local fontPath, fontFlags, fontSize = M.ResolveTextFont(cfg)
  local sig = fontPath .. "|" .. fontSize .. "|" .. fontFlags
  if _PUI_PRD_NativeFontState[fs] ~= sig then
    _PUI_PRD_NativeFontState[fs] = sig
    ns.Theme.SetRuntimeFont(fs, fontPath, fontSize, fontFlags)
  end
end

_PUI_PRD_GetNativeBarText = function(bar)
  return bar.TextString, bar.LeftText, bar.RightText
end

local function _PUI_PRD_TextModeAlpha(bar, mode)
  if mode == "ALWAYS" then
    return 1
  end

  if mode == "MOUSEOVER" then
    local state = _PUI_PRD_NativeBarState[bar]
    return state and state.textMouseover and 1 or 0
  end

  return 0
end

local function _PUI_PRD_UpdateNativeTextAlpha(bar)
  local state = _PUI_PRD_NativeBarState[bar]
  local cfg = state and state.nativeTextConfig
  if not cfg then
    return
  end

  local _, leftText, rightText = _PUI_PRD_GetNativeBarText(bar)

  leftText:SetAlpha(_PUI_PRD_TextModeAlpha(bar, cfg.leftVisibility))
  rightText:SetAlpha(_PUI_PRD_TextModeAlpha(bar, cfg.rightVisibility))
end

_PUI_PRD_RefreshNativeTextMouseover = function(bar)
  local state = _PUI_PRD_NativeBarState[bar]
  local cfg = state and state.nativeTextConfig
  if not cfg then
    return
  end

  state.textMouseover = false
  if (cfg.leftVisibility == "MOUSEOVER" or cfg.rightVisibility == "MOUSEOVER") and bar:IsMouseMotionEnabled() then
    local isOver = bar:IsMouseOver()
    state.textMouseover = not issecretvalue(isOver) and isOver == true
  end
  _PUI_PRD_UpdateNativeTextAlpha(bar)
end

local function _PUI_PRD_InstallNativeTextMouseover(bar, enabled)
  local state = _PUI_PRD_GetBarState(bar)
  if not nativeMouseSetter and state.originalMouseMotionEnabled == nil then
    state.originalMouseMotionEnabled = bar:IsMouseMotionEnabled()
  end

  if not InCombatLockdown() then
    if not _PUI_PRD_NativeMouseoverHooks[bar] then
      bar:HookScript("OnEnter", function(nativeBar)
        local active = _PUI_PRD_NativeBarState[nativeBar]
        if _PUI_ShouldApply() and active and active.nativeTextConfig then
          active.textMouseover = true
          _PUI_PRD_UpdateNativeTextAlpha(nativeBar)
        end
      end)
      bar:HookScript("OnLeave", function(nativeBar)
        local active = _PUI_PRD_NativeBarState[nativeBar]
        if _PUI_ShouldApply() and active and active.nativeTextConfig then
          active.textMouseover = false
          _PUI_PRD_UpdateNativeTextAlpha(nativeBar)
        end
      end)
      _PUI_PRD_NativeMouseoverHooks[bar] = true
    end

    if not nativeMouseSetter then
      local mouseMotionEnabled = enabled == true or state.originalMouseMotionEnabled == true
      if bar:IsMouseMotionEnabled() ~= mouseMotionEnabled then
        bar:EnableMouseMotion(mouseMotionEnabled)
      end
    end
  end

  _PUI_PRD_RefreshNativeTextMouseover(bar)
end

local function _PUI_PRD_ConfigureNativeTextRegion(fs, cfg, alpha)
  _EnsureFontSet(fs, cfg)
  fs:SetDrawLayer("OVERLAY", 7)
  fs:SetJustifyV("MIDDLE")
  fs:SetAlpha(alpha)
end

local function _PUI_PRD_PointNativeText(bar, fs, point, relativePoint, x, y, justify)
  fs:ClearAllPoints()
  fs:SetPoint(point, bar, relativePoint, x, y)
  fs:SetJustifyH(justify)
end

local function _PUI_PRD_ApplyNativeTextAnchors(bar, cfg)
  local text, leftText, rightText = _PUI_PRD_GetNativeBarText(bar)
  local showLeft = M:IsNativeTextVisible(cfg.leftVisibility)
  local showRight = M:IsNativeTextVisible(cfg.rightVisibility)
  local centered = cfg.centerText == true

  _PUI_PRD_PointNativeText(bar, text, "CENTER", "CENTER", 0, 0, "CENTER")

  if centered then
    if showLeft and showRight then
      _PUI_PRD_PointNativeText(bar, leftText, "RIGHT", "CENTER", -2, 0, "RIGHT")
      _PUI_PRD_PointNativeText(bar, rightText, "LEFT", "CENTER", 2, 0, "LEFT")
    elseif showLeft then
      _PUI_PRD_PointNativeText(bar, leftText, "CENTER", "CENTER", 0, 0, "CENTER")
      _PUI_PRD_PointNativeText(bar, rightText, "RIGHT", "RIGHT", -2, 0, "RIGHT")
    elseif showRight then
      _PUI_PRD_PointNativeText(bar, leftText, "LEFT", "LEFT", 2, 0, "LEFT")
      _PUI_PRD_PointNativeText(bar, rightText, "CENTER", "CENTER", 0, 0, "CENTER")
    else
      _PUI_PRD_PointNativeText(bar, leftText, "LEFT", "LEFT", 2, 0, "LEFT")
      _PUI_PRD_PointNativeText(bar, rightText, "RIGHT", "RIGHT", -2, 0, "RIGHT")
    end
  else
    _PUI_PRD_PointNativeText(bar, leftText, "LEFT", "LEFT", 2, 0, "LEFT")
    _PUI_PRD_PointNativeText(bar, rightText, "RIGHT", "RIGHT", -2, 0, "RIGHT")
  end
end

_PUI_PRD_ApplyNativeTextConfig = function(self, bar, key)
  if not bar then
    return false
  end

  local cfg, appearanceText
  if key == "primary" then
    local resourceSettings = self:GetPrimaryResourceSettings()
    if not resourceSettings then
      return false
    end
    cfg = resourceSettings.text
    appearanceText = cfg
  else
    cfg = self.db.profile.text[key]
    appearanceText = self:GetBarAppearance(key).text
  end
  local text, leftText, rightText = _PUI_PRD_GetNativeBarText(bar)
  local leftMode = cfg.leftVisibility
  local rightMode = cfg.rightVisibility
  local left = cfg.left
  local right = cfg.right
  local usesMouseover = leftMode == "MOUSEOVER" or rightMode == "MOUSEOVER"

  local state = _PUI_PRD_GetBarState(bar)
  if not state.originalTextAlpha then
    state.originalTextAlpha = {
      text:GetAlpha(),
      leftText:GetAlpha(),
      rightText:GetAlpha(),
    }
  end
  state.nativeTextConfig = cfg
  _PUI_PRD_InstallNativeTextMouseover(bar, usesMouseover)

  local sig = table.concat({
    key,
    leftMode,
    rightMode,
    cfg.centerText and "1" or "0",
    left.font or "",
    left.size,
    left.flags or "",
    left.useGlobalFont and "1" or "0",
    right.font or "",
    right.size,
    right.flags or "",
    right.useGlobalFont and "1" or "0",
    appearanceText.font or "",
    appearanceText.size,
    Theme.GetOutlineFlags(appearanceText, "flags"),
    appearanceText.useGlobalFont and "1" or "0",
  }, "|")

  if state.nativeTextSig == sig then
    _PUI_PRD_UpdateNativeTextAlpha(bar)
    return M:IsNativeTextVisible(leftMode) or M:IsNativeTextVisible(rightMode)
  end

  state.nativeTextSig = sig

  _PUI_PRD_ConfigureNativeTextRegion(text, appearanceText, 0)
  _PUI_PRD_ConfigureNativeTextRegion(leftText, appearanceText, _PUI_PRD_TextModeAlpha(bar, leftMode))
  _PUI_PRD_ConfigureNativeTextRegion(rightText, appearanceText, _PUI_PRD_TextModeAlpha(bar, rightMode))
  _PUI_PRD_ApplyNativeTextAnchors(bar, cfg)

  return M:IsNativeTextVisible(leftMode) or M:IsNativeTextVisible(rightMode)
end

function M:EnsurePrimaryTextFrames()
  local healthOwner  = self.healthBar
  local primaryOwner = _PUI_PrimaryEnabled() and self.primaryBar or nil

  if healthOwner then
    self.HealthText, self.HealthLeftText, self.HealthRightText = _PUI_PRD_GetNativeBarText(healthOwner)
  else
    self.HealthText, self.HealthLeftText, self.HealthRightText = nil, nil, nil
  end

  if primaryOwner then
    self.PrimaryText, self.PrimaryLeftText, self.PrimaryRightText = _PUI_PRD_GetNativeBarText(primaryOwner)
  else
    self.PrimaryText, self.PrimaryLeftText, self.PrimaryRightText = nil, nil, nil
  end
end

function M:ApplyTextSettings()
  self:EnsurePrimaryTextFrames()

  if _PUI_PrimaryEnabled() then
    _PUI_PRD_ApplyNativeTextConfig(self, self.primaryBar, "primary")
  end

  _PUI_PRD_ApplyNativeTextConfig(self, self.healthBar, "health")
end

function M:InvalidateTextCache()
  if self.healthBar then
    _PUI_PRD_GetBarState(self.healthBar).nativeTextSig = nil
  end
  if self.primaryBar then
    _PUI_PRD_GetBarState(self.primaryBar).nativeTextSig = nil
  end
  self:ApplyTextSettings()
end


  _PUI_ShouldApply = P:Def("_PUI_ShouldApply", _PUI_ShouldApply)
  _PUI_GetStyleForBackdrop = P:Def("_PUI_GetStyleForBackdrop", _PUI_GetStyleForBackdrop)
  _PUI_GetNativeBarOwner = P:Def("_PUI_GetNativeBarOwner", _PUI_GetNativeBarOwner)
  _PUI_ApplyNativeBarGeometry = P:Def("_PUI_ApplyNativeBarGeometry", _PUI_ApplyNativeBarGeometry)
  _PUI_ApplyBackdropStyle = P:Def("_PUI_ApplyBackdropStyle", _PUI_ApplyBackdropStyle)
  _EnsurePUIBackdrop = P:Def("_EnsurePUIBackdrop", _EnsurePUIBackdrop)
  _PUI_PRD_EnsurePrimaryTickOverlay = P:Def("_PUI_PRD_EnsurePrimaryTickOverlay", _PUI_PRD_EnsurePrimaryTickOverlay)
  M.LayoutPrimaryTicks = P:Def("LayoutPrimaryTicks", M.LayoutPrimaryTicks)
  M.RefreshPrimaryTicks = P:Def("RefreshPrimaryTicks", M.RefreshPrimaryTicks)
  M.OnSpellTickCostChanged = P:Def("OnSpellTickCostChanged", M.OnSpellTickCostChanged)
  _PUI_PRD_HideNativeAnonymousBackground = P:Def("_PUI_PRD_HideNativeAnonymousBackground", _PUI_PRD_HideNativeAnonymousBackground)
  _PUI_PRD_GetNativeBarConfig = P:Def("_PUI_PRD_GetNativeBarConfig", _PUI_PRD_GetNativeBarConfig)
  _PUI_PRD_GetClassColor = P:Def("_PUI_PRD_GetClassColor", _PUI_PRD_GetClassColor)
  _PUI_PRD_ApplyNativeBarTexture = P:Def("_PUI_PRD_ApplyNativeBarTexture", _PUI_PRD_ApplyNativeBarTexture)
  _PUI_PRD_ApplyNativeBarColor = P:Def("_PUI_PRD_ApplyNativeBarColor", _PUI_PRD_ApplyNativeBarColor)
  _PUI_PRD_SetRegionColor = P:Def("_PUI_PRD_SetRegionColor", _PUI_PRD_SetRegionColor)
  _PUI_PRD_GetEffectTint = P:Def("_PUI_PRD_GetEffectTint", _PUI_PRD_GetEffectTint)
  _PUI_PRD_ApplyNativeBarEffects = P:Def("_PUI_PRD_ApplyNativeBarEffects", _PUI_PRD_ApplyNativeBarEffects)
  M.ApplyNativeBarSkin = P:Def("ApplyNativeBarSkin", M.ApplyNativeBarSkin)
  _OnSetupHealthBar = P:Def("_OnSetupHealthBar", _OnSetupHealthBar)
  _OnSetupPowerBar = P:Def("_OnSetupPowerBar", _OnSetupPowerBar)
  _OnSetupClassBar = P:Def("_OnSetupClassBar", _OnSetupClassBar)
  M.HookBlizzardSetupOnce = P:Def("HookBlizzardSetupOnce", M.HookBlizzardSetupOnce)
  _StoreOriginalBarLayout = P:Def("_StoreOriginalBarLayout", _StoreOriginalBarLayout)
  _RestoreOriginalBarLayout = P:Def("_RestoreOriginalBarLayout", _RestoreOriginalBarLayout)
  M.StoreBlizzardBars = P:Def("StoreBlizzardBars", M.StoreBlizzardBars)
  M.RestoreBlizzardBars = P:Def("RestoreBlizzardBars", M.RestoreBlizzardBars)
  M.MountPrimaryBar = P:Def("MountPrimaryBar", M.MountPrimaryBar)
  M.MountHealthBar = P:Def("MountHealthBar", M.MountHealthBar)
  M.ResolveTextFont = P:Def("ResolveTextFont", M.ResolveTextFont)
  _EnsureFontSet = P:Def("_EnsureFontSet", _EnsureFontSet)
  _PUI_PRD_GetNativeBarText = P:Def("_PUI_PRD_GetNativeBarText", _PUI_PRD_GetNativeBarText)
  _PUI_PRD_ConfigureNativeTextRegion = P:Def("_PUI_PRD_ConfigureNativeTextRegion", _PUI_PRD_ConfigureNativeTextRegion)
  _PUI_PRD_PointNativeText = P:Def("_PUI_PRD_PointNativeText", _PUI_PRD_PointNativeText)
  _PUI_PRD_ApplyNativeTextAnchors = P:Def("_PUI_PRD_ApplyNativeTextAnchors", _PUI_PRD_ApplyNativeTextAnchors)
  _PUI_PRD_ApplyNativeTextConfig = P:Def("_PUI_PRD_ApplyNativeTextConfig", _PUI_PRD_ApplyNativeTextConfig)
  M.EnsurePrimaryTextFrames = P:Def("EnsurePrimaryTextFrames", M.EnsurePrimaryTextFrames)
  M.ApplyTextSettings = P:Def("ApplyTextSettings", M.ApplyTextSettings)
  M.InvalidateTextCache = P:Def("InvalidateTextCache", M.InvalidateTextCache)

