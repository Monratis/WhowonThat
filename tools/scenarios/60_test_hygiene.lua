-- Guards of the test setup itself: the simulated game must offer the same Lua as the real one (no helper that only
-- the host Lua has), and the addon must not litter the global table.
local World = require("world")

local ALLOWED_GLOBALS = {
    WhoWonThatDB = true, WhoWonThatCharDB = true, WhoWonThatAPI = true, MonraConflictCenter = true,
    MonraConflicts = true, SLASH_WHOWONTHAT1 = true, SLASH_WHOWONTHAT2 = true,
}

local function Leaks(c)
    local out = {}
    for _, g in ipairs(c.newGlobals()) do
        if not ALLOWED_GLOBALS[g] and not g:find("^WhoWonThat%u") then out[#out + 1] = g end -- named frames
    end
    return table.concat(out, " ")
end

local function Keys(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out)
    return table.concat(out, " ")
end

return {
    { "the simulated game offers only the standard library the game has", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        local env = c.env
        t.eq(Keys(env.string), "byte char find format gmatch gsub len lower match rep reverse sub upper")
        t.eq(Keys(env.os), "clock date difftime time")
        t.eq(env.utf8, nil, "no utf8 library")
        t.eq(env.io, nil, "no io")
        t.eq(env.debug, nil, "no debug")
        t.eq(env.string.pack, nil, "no string.pack")
        t.eq(env.coroutine.isyieldable, nil, "no coroutine.isyieldable")
        -- the unpack function lives in exactly one place, depending on the Lua version
        t.ok((env.unpack ~= nil) ~= (env.table.unpack ~= nil), "unpack is global on 5.1, table.unpack on 5.4")
    end },

    { "after login the addon has added only its intended globals", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        c.login()
        t.eq(Leaks(c), "", "leaked globals")
    end },

    { "using the addon (test window, book, setup, settings) does not add globals either", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        c.login()
        for _, cmd in ipairs({ "/wwt test", "/wwt book", "/wwt setup", "/wwt summary", "/wwt" }) do
            c.slash(cmd)
            c.advance(2)
        end
        t.eq(Leaks(c), "", "leaked globals")
    end },

    { "a drop with rolls does not add globals", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local you = w:addClient({ name = "Tank", class = "WARRIOR" })
        w:formGroup({ me, you }, "party", "group")
        w:enterInstance({ me, you }, { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
            encounters = { { id = 1, name = "Glubtok" } } })
        w:encounter(1, "Glubtok")
        w:drop(1, World.item(2004, "Cape", 3)):roll("Monra", "need", 90):roll("Tank", "greed", 10):finish("Monra")
        w:advance(10)
        t.eq(Leaks(me), "", "leaked globals")
    end },

    { "a number with a fraction in %d is rounded on every Lua version", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        t.eq(c.ns.L("upgrade_ilvl", 2.4), "+2 ilvl")
        t.eq(c.ns.L("upgrade_ilvl", 2.5), "+3 ilvl")
        t.eq(c.ns.L("upgrade_ilvl", 7), "+7 ilvl", "a whole number stays")
        t.eq(c.ns.Count("items", 1.6), "2 items")
    end },
}
