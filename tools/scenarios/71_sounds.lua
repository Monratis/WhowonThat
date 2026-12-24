-- The player's pick of the win / loss sound (Monra - Libraries' MonraSounds, faked here).
local function setup(w, win, lose)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local picks = {}
    me.env.MonraSounds = { Play = function(id) picks[#picks + 1] = id end,
        Choices = function() return { { "default", "Default" }, { "off", "Off" } } end }
    me.ns.db.soundWin, me.ns.db.soundLose = win, lose
    return me, picks
end

return {
    { "the loss sound gets the player's pick; off silences the coins of a passed item too", function(w, t)
        local me, picks = setup(w, "chest", "off")
        me.ns.RollFX.LoseSound(true)
        t.ok(picks[1] == "off", "the pick goes to the library")
        local sounds = me.sounds or 0
        me.ns.RollFX.LoseSound(false)
        t.ok((me.sounds or 0) == sounds, "no coins")
        me.ns.RollFX.WinSound(1)
        t.ok(picks[#picks] == "chest", "the win pick")
    end },
    { "without the library the addon's own sounds play", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.env.MonraSounds = nil
        local sounds = me.sounds or 0
        me.ns.RollFX.WinSound(1)
        me.ns.RollFX.LoseSound(true)
        t.ok((me.sounds or 0) == sounds + 2, "two sounds")
    end },
}
