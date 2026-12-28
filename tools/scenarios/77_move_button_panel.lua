-- "Move pop-up button" closes the settings without HideUIPanel: from an addon it gets the game's Exit Game blocked.

return {
    { "The settings panel is closed by the game's restricted code, and left alone in a fight", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local env = me.env
        env.HideUIPanel = function() t.fail("HideUIPanel taints the game menu") end
        local panel = env.CreateFrame("Frame", "SettingsPanel")
        env.SettingsPanel = panel
        panel:Show()
        me.ns.MoveSummaryButton()
        t.ok(not panel:IsShown(), "panel closed")
        env.MonraGamepad = { IsGamepadStyle = function() return true end }
        panel:Show()
        me.ns.MoveSummaryButton()
        t.ok(panel:IsShown(), "left open with the gamepad UI")
        env.MonraGamepad = nil
        me.combat = true
        panel:Show()
        me.ns.MoveSummaryButton()
        t.ok(panel:IsShown(), "left open in a fight")
    end },
}
