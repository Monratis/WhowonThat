-- Regression: the loot history and the game's roll lines in chat once gave junk numbers (29345282, 30329345) before
-- the real rolls. Taken as rolls, they made every row show TIE, turned the real rolls into "extra rolls" and showed
-- up on the board.
local World = require("world")
local item = World.item

local DEADMINES = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local JUNK = 29345282
local ARROW = "\194\187" -- the tie-break marker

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
        t.lacks(screen, ARROW, "no tie-break arrow")
        t.has(screen, "94")
        t.eq(#me.errors, 0)
    end },

    { "a junk roll number in the game's chat line does not reach the roll or the board", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DEADMINES)
        w:encounter(1, "Glubtok")

        local link = item(43, "Ranger Leggings")
        local pl = "|Hplayer:Brakk-" .. me.realm:gsub("%s", "") .. ":1|h[Brakk]|h"
        local d = w:drop(1, link):roll("Brakk", "greed", 50)
        me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ROLL_ROLLED_GREED, 30329345, link, pl))
        me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ROLL_ROLLED_GREED, 50, link, pl))
        d:finish("Brakk")
        frames(w, me, 140)
        w:advance(30)

        local screen = World.screen(me)
        t.lacks(screen, "30329345")
        t.lacks(screen, ARROW, "no tie-break arrow")
        t.eq(#me.errors, 0)
    end },

    { "the loot history link's number in roll lines is not taken as everyone's roll (a false tie)", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local s = w:addClient({ name = "Seluna", class = "PRIEST" })
        -- the Midnight engine's roll lines start with a link to the drop's loot history entry
        me.env.LOOT_ROLL_GREED = "|HlootHistory:%d|h[Loot]|h: %s has selected Greed for: %s"
        me.env.LOOT_ROLL_ROLLED_GREED = "|HlootHistory:%d|h[Loot]|h: Greed Roll - %d for %s by %s"
        w:formGroup({ me, b, s }, "instance")
        w:enterInstance({ me, b, s }, DEADMINES)
        w:encounter(1, "Glubtok")

        local link = item(43, "Ranger Leggings")
        local function pl(who) return "|Hplayer:" .. who .. "-" .. me.realm:gsub("%s", "") .. ":1|h[" .. who .. "]|h" end
        local d = w:drop(1, link)
        local rolls = { Monra = 81, Brakk = 75, Seluna = 94 }
        -- the history entries without the simulator's own (old-style) chat lines
        for _, who in ipairs({ "Monra", "Brakk", "Seluna" }) do
            d.order[#d.order + 1] = who
            d.rolls[who] = { state = 3 }
            w:syncDrop(d, "history")
            me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ROLL_GREED, 77, pl(who), link))
        end
        for _, who in ipairs({ "Monra", "Brakk", "Seluna" }) do
            d.rolls[who].value = rolls[who]
            w:syncDrop(d, "history")
            me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ROLL_ROLLED_GREED, 77, rolls[who], link, pl(who)))
        end
        d:finish("Seluna")
        frames(w, me, 140)

        local screen = World.screen(me)
        t.has(screen, "94")
        t.lacks(screen, "77", "the history entry number")
        t.lacks(screen, "TIE")
        t.lacks(screen, ARROW, "no tie-break arrow")
        t.eq(#me.errors, 0)
    end },
}
