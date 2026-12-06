-- A tie for the best roll: the game rolls again for the tied players; the window shows the tie and that extra roll.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s }, "instance")
    w:enterInstance({ me, b, s }, DUNGEON)
    return me
end

-- advances time and runs the roll window's OnUpdate, the way the game draws frames
local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        local f = me.env.WhoWonThatRollWindow
        local tick = f and f:IsShown() and f:GetScript("OnUpdate")
        if tick then tick(f, 0.05) end
    end
end

-- the game's "Need Roll - 55 for [item] by X" line
local function rolled(me, who, value, link)
    local pl = "|Hplayer:" .. who .. "-" .. me.realm:gsub("%s", "") .. ":1|h[" .. who .. "]|h"
    me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ROLL_ROLLED_NEED, value, link, pl))
end

return {
    { "the loot history gives the extra roll: the tie, then 55 >> 87, and the winner after it", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local d = w:drop(1, item(30, "Tied Helm")):roll("Brakk", "need", 55):roll("Monra", "need", 55)
            :roll("Seluna", "pass")
        frames(w, me, 60)
        local screen = World.screen(me)
        local _, ties = screen:gsub("TIE", "")
        t.eq(ties, 2, "both tied rows have the badge")
        d:roll("Brakk", "need", 87):roll("Monra", "need", 23)
        frames(w, me, 10)
        t.has(World.screen(me), "Tie! Extra roll...")
        d:finish("Brakk")
        frames(w, me, 120)
        screen = World.screen(me)
        t.has(screen, "55 \194\187")
        t.has(screen, "87")
        t.has(screen, "Brakk wins")
        t.has(screen, "Lost the tie-break")
        t.has(World.chatText(me, 1), "55 \194\187 87")
        t.eq(#me.errors, 0)
    end },

    { "only the chat shows the extra roll: it is caught there and decides the winner", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local link = item(31, "Tied Ring")
        local d = w:drop(1, link):roll("Brakk", "need", 40):roll("Monra", "need", 40):roll("Seluna", "pass")
        rolled(me, "Brakk", 40, link)
        rolled(me, "Monra", 40, link)
        frames(w, me, 60)
        rolled(me, "Brakk", 12, link)
        rolled(me, "Monra", 90, link)
        d:finish("Monra")
        frames(w, me, 140)
        local screen = World.screen(me)
        t.has(screen, "You won it!")
        t.has(screen, "40 \194\187")
        t.has(screen, "90")
        t.eq(#me.errors, 0)
    end },

    { "no tie when the same numbers are not the best ones", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        w:drop(1, item(32, "Plain Boots")):roll("Brakk", "need", 30):roll("Monra", "need", 30)
            :roll("Seluna", "need", 70):finish("Seluna")
        frames(w, me, 120)
        local screen = World.screen(me)
        t.lacks(screen, "TIE")
        t.lacks(screen, "\194\187")
        t.eq(#me.errors, 0)
    end },

    { "the extra roll ties again: a second extra roll decides, 55 >> 40 >> 91", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local d = w:drop(1, item(33, "Twice Tied Cloak")):roll("Brakk", "need", 55):roll("Monra", "need", 55)
            :roll("Seluna", "pass")
        frames(w, me, 60)
        d:roll("Brakk", "need", 40):roll("Monra", "need", 40)
        frames(w, me, 40)
        d:roll("Brakk", "need", 91):roll("Monra", "need", 12)
        d:finish("Brakk")
        frames(w, me, 200)
        local screen = World.screen(me)
        t.has(screen, "Brakk wins")
        t.has(screen, "Lost the tie-break")
        t.has(screen, "40 \194\187")
        t.has(screen, "91")
        t.has(World.chatText(me, 1), "55 \194\187 40 \194\187 91")
        t.eq(#me.errors, 0)
    end },

    { "an extra roll equal to the tie is seen in chat, and the next one decides", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local link = item(34, "Stubborn Gloves")
        local d = w:drop(1, link):roll("Brakk", "need", 40):roll("Monra", "need", 40):roll("Seluna", "pass")
        rolled(me, "Brakk", 40, link)
        rolled(me, "Monra", 40, link)
        frames(w, me, 60)
        rolled(me, "Brakk", 70, link)
        rolled(me, "Monra", 70, link)
        rolled(me, "Brakk", 5, link)
        rolled(me, "Monra", 99, link)
        d:finish("Monra")
        frames(w, me, 200)
        t.has(World.screen(me), "You won it!")
        t.has(World.chatText(me, 1), "40 \194\187 70 \194\187 99")
        t.eq(#me.errors, 0)
    end },

    { "a changed number of a player who is not tied is no tie-break", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local d = w:drop(1, item(35, "Plain Bracers")):roll("Brakk", "need", 30):roll("Monra", "need", 60)
            :roll("Seluna", "pass")
        frames(w, me, 60)
        d:roll("Brakk", "need", 45)
        d:finish("Monra")
        frames(w, me, 120)
        local screen = World.screen(me)
        t.has(screen, "You won it!")
        t.lacks(screen, "TIE")
        t.lacks(screen, "\194\187")
        t.lacks(World.chatText(me, 1), "\194\187")
        t.eq(#me.errors, 0)
    end },
}
