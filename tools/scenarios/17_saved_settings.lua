-- What the player sets in the panel is saved and comes back unchanged after a /reload or a new login.
local World = require("world")

-- a valid choice for every panel setting, each different from the default
local CHOSEN = {
    language = "deDE", minimapButton = false, accent = "blue", accentCustom = "40c0ff",
    rollWindow = false, rollWinFade = 0, chatLine = false, chatTab = 3, rollReels = false, rollButtonsBelow = true, rollTint = "strong",
    rollButtons = false, letterIcons = true, autoUnusable = "pass", autoGreedBelow = 50,
    autoJunk = false, sharePrices = false, autoRunes = "pass", rollFates = false,
    announce = "all", detail = "rolls",
    announceQ1 = false, announceQ2 = false, announceQ3 = false, announceQ4 = false, announceQ5 = false,
    announceRaid = "all", detailRaid = "winner",
    raidQ1 = false, raidQ2 = false, raidQ3 = false, raidQ4 = false, raidQ5 = false,
    summary = "mine", showValues = false, minValueSilver = 0, masterLootAlert = false,
}

return {
    { "every setting changed in the panel survives a reload", function(w, t)
        local first = w:addClient({ name = "Monra", class = "MAGE" })
        local registered = {}
        for _, s in ipairs(first.settings.settings) do
            registered[s.key] = s
        end
        for key in pairs(registered) do
            t.ok(CHOSEN[key] ~= nil, key .. " is covered by this test (add it to CHOSEN)")
        end
        for key, value in pairs(CHOSEN) do
            t.ok(first.ns.DEFAULTS[key] ~= value, key .. " differs from its default")
            local s = registered[key]
            if s then
                s.tbl[s.key] = value -- what the game's panel does when the player changes it
            else
                first.ns.db[key] = value -- sliders: the simulator has no slider widget
            end
        end
        local saved, char = first.reload()
        local again = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved, charVariables = char })
        for key, value in pairs(CHOSEN) do
            t.eq(again.ns.db[key], value, key)
        end
        t.eq(#again.errors, 0)
    end },

    { "the panel's own controls read and write the saved table itself", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        for _, s in ipairs(c.settings.settings) do
            t.ok(s.tbl == c.env.WhoWonThatCharDB, s.key .. " is stored in WhoWonThatCharDB")
        end
    end },

    { "a setting of the wrong type falls back to its default, the rest stays", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { letterIcons = "yes", rollWinFade = "ten", chatLine = false } })
        t.eq(c.ns.db.letterIcons, false)
        t.eq(c.ns.db.rollWinFade, c.ns.DEFAULTS.rollWinFade)
        t.eq(c.ns.db.chatLine, false)
        t.eq(#c.errors, 0)
    end },
}
