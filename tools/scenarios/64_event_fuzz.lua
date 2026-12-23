-- Robustness: every event the addon listens for is fired with payloads the game should never send but sometimes
-- does (nothing, nil, wrong types, too many arguments) and with every value "secret" (restricted during combat
-- and in encounters). The addon may ignore the event, but must never raise an error.
local World = require("world")

local PAYLOADS = {
    {}, { false }, { 1 }, { 0 }, { -1 }, { 2 ^ 53 }, { 0 / 0 }, { math.huge }, { "" }, { "x" }, { {} },
    { 1, 2, 3, 4, 5 }, { "a", "b", "c", "d", "e" }, { 1, "x", true, {}, 5.5 }, { -1, "" }, { true, true, true },
    { "|cffa335ee|Hitem:25:::::::::::::|h[Worn Shortsword]|h|r", "Brakk", 1, 2 },
    { "Brakk-Realm", "Hello", "", "Brakk", "", 0, 0, "", 0, 0, "", 0 },
}

local function events(c)
    local seen, list = {}, {}
    for _, f in ipairs(c.frames) do
        for e in pairs(f._events) do
            if not seen[e] then seen[e] = true; list[#list + 1] = e end
        end
    end
    table.sort(list)
    return list
end

local function fuzz(c, t, label)
    local unpackFn = table.unpack or unpack
    local list = events(c)
    t.ok(#list >= 15, "the addon listens for events (" .. #list .. ")")
    for _, e in ipairs(list) do
        if e ~= "PLAYER_LOGOUT" then
            for i, p in ipairs(PAYLOADS) do
                c.errors = {}
                c.fire(e, unpackFn(p, 1, 12))
                t.eq(#c.errors, 0, label .. e .. " payload #" .. i .. ": " .. tostring(c.errors[1]))
            end
        end
    end
end

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

return {
    { "events with odd payloads: a fresh solo client", function(w, t)
        fuzz(w:addClient({ name = "Monra", class = "MAGE" }), t, "")
    end },

    { "events with odd payloads: in a group, in a dungeon, with a drop on the table", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DUNGEON)
        w:encounter(1, "Glubtok")
        w:drop(1, World.item(25, "Worn Shortsword"))
        fuzz(me, t, "")
    end },

    { "events with every value secret (combat and encounter restrictions)", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DUNGEON)
        me.env.issecretvalue = function(v) return v ~= nil and type(v) ~= "boolean" end
        fuzz(me, t, "secret: ")
    end },

    { "the fuzzed addon still works afterwards: a normal roll shows in the window", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DUNGEON)
        fuzz(me, t, "")
        w:encounter(1, "Glubtok")
        w:drop(1, World.item(25, "Worn Shortsword")):roll("Monra", "need", 90):roll("Brakk", "need", 10):finish("Monra")
        w:advance(5)
        t.has(World.screen(me), "Worn Shortsword")
        t.eq(#me.errors, 0)
    end },
}
