-- The roll window's polish: a lit edge and sheen on every rolled bar, a dark plate under each number, nothing of
-- that on a pass; the quality line along the top and the spark at the end of the timer while the roll is open.
local World = require("world")
local item = World.item

local function rows(c)
    local list = {}
    for _, f in ipairs(c.frames) do
        if f.numBg and f:IsShown() then
            list[f.name:GetText()] = f
        end
    end
    return list
end

return {
    { "a rolled bar gets its edge, sheen and number plate; a pass gets none", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):roll("Monra", "pass"):finish("Brakk")
        w:advance(6)
        local r = rows(me)
        t.ok(r.Brakk and r.Monra, "both players have a row")
        t.ok(r.Brakk.cap:IsShown() and r.Brakk.sheen:IsShown(), "the winner's bar is lit")
        t.ok(r.Brakk.numBg:IsShown(), "a plate under the winner's number")
        t.ok(not r.Monra.numBg:IsShown(), "no plate for a pass")
        t.ok(not r.Monra.cap:IsShown(), "no bar for a pass")
        local rp = me.env.WhoWonThatRollWindow.rollPane
        t.ok(not rp.timerSpark:IsShown(), "no timer spark once the roll is over")
    end },
    { "while the roll is open the timer carries its spark", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 74)
        w:advance(0.5)
        local rp = me.env.WhoWonThatRollWindow.rollPane
        t.ok(rp.timerSpark:IsShown(), "the spark rides the timer")
        t.ok(rp.topL:IsShown() and rp.topR:IsShown(), "the quality line along the top")
    end },
}
