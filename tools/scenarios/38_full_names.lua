-- WoW Forever names carry a surname: the roll window, the board and the summary show the whole name.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local HELM = item(51, "Lion Helm", "a335ee")

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE", surname = "Greytusk" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR", surname = "Stonefist" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s })
    w:enterInstance({ me, b, s }, DUNGEON)
    return me
end

return {
    { "the roll and its winner show first name and surname", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local d = w:drop(1, HELM):roll("Brakk", "need", 70):roll("Seluna", "greed", 20)
        w:advance(0.5)
        t.has(World.screen(me), "Brakk | Stonefist", "the surname on a second line")
        d:roll("Monra", "pass"):finish("Brakk")
        w:advance(4)
        t.has(World.screen(me), "Brakk Stonefist wins!")
        t.lacks(World.screen(me), "Stonefist-", "no realm")
        t.eq(#me.errors, 0)
    end },

    { "a roll opened before anyone chose already shows the surnames of the group", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        me.startRoll(1, HELM, 60)
        w:advance(0.3)
        t.has(World.screen(me), "Brakk | Stonefist", "UnitName gives the surname, no need to wait for a pick")
        t.has(World.screen(me), "Monra | Greytusk")
        w:drop(1, HELM):roll("Brakk", "need", 70)
        w:advance(0.5)
        t.has(World.screen(me), "Brakk | Stonefist")
        t.eq(select(2, World.screen(me):gsub("Brakk", "")), 1, "one row for Brakk")
    end },

    { "the board shows the surname of a player who has won nothing yet", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        w:drop(1, HELM):roll("Brakk", "need", 70):roll("Monra", "pass"):roll("Seluna", "pass"):finish("Brakk")
        w:advance(30)
        t.has(World.screen(me), "Monra | Greytusk")
    end },
}
