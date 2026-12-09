-- Fitting in: the windows take the look of the player's UI addon and stay on a small screen.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" }, { id = 2, name = "Cookie" } } }

local ELV_FONT = "Interface\\AddOns\\ElvUI\\Media\\Fonts\\PTSansNarrow.ttf"

local function elvui(env)
    env.ElvUI = { {
        media = { normFont = ELV_FONT, rgbvaluecolor = { r = 0.1, g = 0.6, b = 0.9 } },
        db = { general = { fontStyle = "OUTLINE" } },
    } }
end

-- a finished dungeon run with two wins, then the summary window opened
local function summary(w, setup)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    if setup then
        setup(me.env)
    end
    w:formGroup({ me, b }, "instance")
    w:enterInstance({ me, b }, DUNGEON)
    w:encounter(2, "Cookie")
    w:drop(2, item(12640, "Lionheart Helm")):roll("Monra", "need", 90):finish("Monra")
    w:drop(2, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
    w:advance(10)
    me.slash("/wwt summary")
    w:advance(2)
    return me, me.env.WhoWonThatSummaryFrame
end

return {
    { "under ElvUI the summary window uses ElvUI's font with its outline", function(w, t)
        local me, fr = summary(w, elvui)
        t.ok(fr and fr:IsShown(), "the summary window must be open")
        t.has(World.screen(me), "2 items")
        local font = fr.sub._font
        t.ok(font ~= nil, "the subtitle must get the UI's font")
        t.eq(font[1], ELV_FONT)
        t.eq(font[3], "OUTLINE")
    end },

    { "under Blizzard's look the summary window keeps the game's fonts", function(w, t)
        local me, fr = summary(w)
        t.ok(fr and fr:IsShown(), "the summary window must be open")
        t.has(World.screen(me), "2 items")
        t.eq(fr.sub._font, nil)
    end },

    { "a raid on a small screen: the roll window shows what fits and counts the rest", function(w, t)
        local list = { w:addClient({ name = "Monra", class = "MAGE" }) }
        for i = 1, 9 do
            list[#list + 1] = w:addClient({ name = "Raider" .. i, class = "WARRIOR" })
        end
        local me = list[1]
        w:formGroup(list, "raid")
        me.env.UIParent._h = 316 -- room for 8 player rows (24 px each)
        w:encounter(100, "Hogger")
        local d = w:drop(100, item(25, "Worn Shortsword"))
        d:roll("Monra", "need", 99)
        for i = 1, 9 do
            d:roll("Raider" .. i, "need", 90 - i)
        end
        d:finish("Monra")
        w:advance(15) -- every number has landed (spinning ones sort below the landed ones)
        local screen = World.screen(me)
        t.has(screen, "Raider7")
        t.lacks(screen, "Raider8") -- the two lowest rolls are left out
        t.lacks(screen, "Raider9")
        t.has(screen, "+2")
        local f = me.env.WhoWonThatRollWindow
        t.ok(f:GetHeight() <= 316, "the window must fit the screen, height " .. tostring(f:GetHeight()))
    end },
}
