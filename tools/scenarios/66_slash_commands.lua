-- /wwt in every form: each documented command, abbreviations, odd arguments, in every situation (solo, in a
-- dungeon, mid-drop, mid-combat lockdown). The command line is typed by players: it must never raise an error.
local World = require("world")

local COMMANDS = {
    "", "options", "config", "help", "?", "test", "test show", "setup", "welcome", "summary", "book", "history",
    "window", "window reset", "demo", "demo legendary win", "demo epic", "demo nonsense words here", "minvalue",
    "minvalue 0", "minvalue 50", "minvalue 99999999", "minvalue -5", "minvalue abc", "minvalue 1.5", "conflicts",
    "price", "price |cffa335ee|Hitem:25::::::::::::::|h[Worn Shortsword]|h|r", "price |Hitem:25|h[x]|h", "price garbage",
    "OPTIONS", "Book", "  book  ", "book book book", "unknowncommand", "unknowncommand with args", "\t", "\n", "%s%d",
    "|cffff0000red|r", string.rep("x", 500), "test " .. string.rep("y", 300), "reset", "status", "version", "debug",
}

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local function runAll(me, t, label)
    for _, cmd in ipairs(COMMANDS) do
        me.errors = {}
        local ok = me.slash("/wwt " .. cmd)
        t.ok(ok ~= false, "/wwt is registered")
        me.advance(1)
        t.eq(#me.errors, 0, label .. "/wwt " .. cmd:sub(1, 40) .. ": " .. tostring(me.errors[1]))
    end
    me.advance(30)
    t.eq(#me.errors, 0, label .. "afterwards: " .. tostring(me.errors[1]))
end

return {
    { "every command form, solo", function(w, t)
        runAll(w:addClient({ name = "Monra", class = "MAGE" }), t, "")
    end },

    { "every command form, in a dungeon during a drop", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DUNGEON)
        w:encounter(1, "Glubtok")
        w:drop(1, World.item(25, "Worn Shortsword")):roll("Monra", "need", 90)
        runAll(me, t, "dungeon: ")
    end },

    { "every command form with the saved settings of an old install (nothing set)", function(w, t)
        runAll(w:addClient({ name = "Monra", class = "MAGE", savedVariables = false }), t, "fresh: ")
    end },

    { "the command is registered under both names", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        t.eq(me.env.SLASH_WHOWONTHAT1, "/wwt")
        t.ok(me.env.SLASH_WHOWONTHAT2, "a second, longer name")
        t.ok(me.slash(me.env.SLASH_WHOWONTHAT2 .. " help"))
        t.eq(#me.errors, 0)
    end },

    { "/wwt minvalue clamps, rejects text and keeps the setting a number", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        for _, v in ipairs({ "abc", "-5", "1.5", "99999999999", "" }) do
            me.slash("/wwt minvalue " .. v)
            t.eq(type(me.ns.db.minValueSilver), "number", "minValueSilver after '" .. v .. "'")
            t.ok(me.ns.db.minValueSilver >= 0, "not negative after '" .. v .. "'")
        end
    end },
}
