local _, ns = ...
local Skins = ns.BlizzardSkins
local trainerServiceRows = setmetatable({}, { __mode = "k" })

local function RepaintTrainerServiceRow(row)
  if not trainerServiceRows[row] then return end
  ns.Theme.ApplyFont(row.name, "body")
  ns.Theme.ApplyFont(row.subText, "body")
end

local function InstallTrainerRow(row)
  if row.buttonContext == "ButtonContext_TrainerUICategory" then
    ns.Theme.ApplyFont(row.Label, "body")
    return
  end

  if not trainerServiceRows[row] then
    trainerServiceRows[row] = true
    Skins.IconButton(row, row.icon, true)
    Skins.Selection(row.selectedTex, 0.08)
    row.selectedTex:SetDrawLayer("BACKGROUND", 1)
    row.name:SetDrawLayer("OVERLAY", 2)
    row.subText:SetDrawLayer("OVERLAY", 2)
  end
  RepaintTrainerServiceRow(row)
end

Skins.Register("Blizzard_TrainerUI", "ClassTrainerFrame", {
  shell = Skins.Shell,
  install = function(frame)
    Skins.Chrome(frame.bottomInset)
    Skins.Hide(ClassTrainerFrameMoneyBg)
    Skins.Dropdown(frame.FilterDropdown)
    Skins.Button(ClassTrainerTrainButton, true)
    Skins.ScrollBar(frame.ScrollBar)
    Skins.Bar(ClassTrainerStatusBar)
    Skins.Font(ClassTrainerStatusBar.rankText)
    Skins.Hide(ClassTrainerStatusBarLeft)
    Skins.Hide(ClassTrainerStatusBarRight)
    Skins.Hide(ClassTrainerStatusBarMiddle)
    InstallTrainerRow(frame.skillStepButton)
    Skins.ScrollRows(frame.ScrollBox, InstallTrainerRow, RepaintTrainerServiceRow)
    Skins.Hook(_G, "ClassTrainerFrame_InitServiceButton", RepaintTrainerServiceRow)
  end,
  onShow = function(frame)
    InstallTrainerRow(frame.skillStepButton)
    Skins.ScrollRows(frame.ScrollBox, InstallTrainerRow, RepaintTrainerServiceRow)
  end,
})
