local _, ns = ...
local Skins = ns.BlizzardSkins

Skins.Register("Blizzard_Communities", "CommunitiesFrame.GuildMemberDetailFrame", {
  repaint = function(frame)
    Skins.UseTextureBackdrop(frame)
    Skins.UseTextureBackdrop(frame.NoteBackground)
    Skins.UseTextureBackdrop(frame.OfficerNoteBackground)
    Skins.UseTextureBackdrop(frame.RemoveButton)
    Skins.UseTextureBackdrop(frame.GroupInviteButton)
    Skins.UseTextureBackdrop(frame.RankDropdown)
    Skins.UseTextureBackdrop(frame.CloseButton)

    Skins.Panel(frame)
    Skins.Texts(frame)
    Skins.Apply(frame, {
      Panel = { "NoteBackground", "OfficerNoteBackground" },
      Button = { "RemoveButton", "GroupInviteButton" },
      Dropdown = { "RankDropdown" },
    })
    ns.KeyboardNavigation.RegisterFrame(frame.CloseButton, "button", "close")
    Skins.Arrow(frame.CloseButton, "×")
  end,
})
