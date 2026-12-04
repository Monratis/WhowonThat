-- A group member outside the dungeon (or offline) cannot roll: the roll window greys them out and does not wait.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local HELM = item(51, "Lion Helm", "a335ee")

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s })
    w:enterInstance({ me, b }, DUNGEON)
    return me
end

local function member(c, name)
    for _, m in ipairs(c.group.members) do
        if m.name == name then return m end
    end
end

return {
    { "a member outside the dungeon is greyed out and not waited for", function(w, t)
        local me = group(w)
        member(me, "Seluna").mapID = 1400 -- standing outside, in the open world
        w:encounter(1, "Glubtok")
        me.startRoll(1, HELM, 60)
        w:advance(0.3)
        local screen = World.screen(me)
        t.has(screen, "Not here")
        t.has(screen, "Choosing... 0 of 2", "only the two players inside count")
        t.eq(#me.errors, 0)
    end },

    { "an offline member is greyed out too", function(w, t)
        local me = group(w)
        member(me, "Seluna").offline = true
        w:encounter(1, "Glubtok")
        me.startRoll(1, HELM, 60)
        w:advance(0.3)
        t.has(World.screen(me), "Not here")
        t.has(World.screen(me), "Choosing... 0 of 2")
    end },

    { "everyone inside: nobody is greyed out", function(w, t)
        local me = group(w)
        member(me, "Seluna").mapID = 10
        w:encounter(1, "Glubtok")
        me.startRoll(1, HELM, 60)
        w:advance(0.3)
        t.lacks(World.screen(me), "Not here")
        t.has(World.screen(me), "Choosing... 0 of 3")
    end },

    { "a pick clears it: whoever chose is clearly here", function(w, t)
        local me = group(w)
        member(me, "Seluna").mapID = 1400
        w:encounter(1, "Glubtok")
        me.startRoll(1, HELM, 60)
        w:drop(1, HELM):roll("Seluna", "need", 40)
        w:advance(0.3)
        t.lacks(World.screen(me), "Not here")
    end },
}
