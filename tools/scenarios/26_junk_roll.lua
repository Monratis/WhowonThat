-- Regression: the loot history once gave every Greed roller the same junk number (29345282) before the real
-- rolls. It was taken as everyone's roll, so all rows showed TIE and the real rolls became "extra rolls".
local World = require("world")
local item = World.item

local DEADMINES = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local JUNK = 29345282

local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        local f = me.env.WhoWonThatRollWindow
        local tick = f and f:IsShown() and f:GetScript("OnUpdate")
        if tick then tick(f, 0.05) end
    end
end

return {
    { "a junk roll number from the loot history is ignored, not shown as a tie", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local s = w:addClient({ name = "Seluna", class = "PRIEST" })
        w:formGroup({ me, b, s }, "instance")
        w:enterInstance({ me, b, s }, DEADMINES)
        w:encounter(1, "Glubtok")

        local d = w:drop(1, item(43, "Ranger Leggings"))
        d:roll("Monra", "greed", JUNK):roll("Brakk", "greed", JUNK):roll("Seluna", "greed", JUNK)
        frames(w, me, 20)
        d:roll("Monra", "greed", 81):roll("Brakk", "greed", 75):roll("Seluna", "greed", 94)
        d:finish("Seluna")
        frames(w, me, 140)

        local screen = World.screen(me)
        t.lacks(screen, tostring(JUNK))
        t.lacks(screen, "TIE")
        t.lacks(screen, "\194\187", "no tie-break arrow")
        t.has(screen, "94")
        t.eq(#me.errors, 0)
    end },
}
