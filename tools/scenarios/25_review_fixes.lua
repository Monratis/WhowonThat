-- Regression scenarios for review fixes: boss names in non-Latin client languages, a cheap item whose price
-- arrives during the roll, a one-hander against a worn two-hander, a second Dire Maul wing, the announcement
-- queue after leaving and rejoining a group, and the board after the group is gone.
local World = require("world")
local item = World.item

local DM_EAST = { name = "Dire Maul", id = 429, type = "party", mapID = 239, encounters = { { id = 343, name = "Zevrim" } } }
local DM_WEST = { name = "Dire Maul", id = 429, type = "party", mapID = 236, encounters = { { id = 350, name = "Tendris" } } }

return {
    { "boss names in Cyrillic, Korean or Chinese stay apart", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        local Simple = c.ns.DungeonBook.Simple
        t.ok(Simple("Эдвин ВанКлиф") ~= nil, "a Cyrillic name keeps its letters")
        t.ok(Simple("Эдвин ВанКлиф") ~= Simple("Мутанус Пожиратель"), "two Cyrillic bosses differ")
        t.ok(Simple("에드윈 밴클리프") ~= Simple("변이체 무타누스"), "two Korean bosses differ")
        t.eq(Simple("Edwin VanCleef's!"), "edwin vancleefs", "English names read as before")
        t.eq(Simple("!!! 123"), nil, "nothing left = no name")
        t.eq(#c.errors, 0)
    end },

    { "a drop whose price turns out cheap during the roll still finishes in the roll window", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { minValueSilver = 20 } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:encounter(100, "Hogger")
        local price
        me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return price end } } }
        local d = w:drop(100, item(31, "Late Price Sword")):roll("Brakk", "need", 80)
        w:advance(1)
        t.has(World.screen(me), "Late Price Sword", "shown while the price is unknown")
        price = 500 -- 5 silver: below the limit
        me.ns.ItemPrice(item(31, "Late Price Sword"), true)
        w:advance(61) -- past the remembered value
        d:roll("Monra", "greed", 30):finish("Brakk")
        w:advance(1)
        w:drop(100, item(32, "Next Helm")):roll("Brakk", "need", 50):finish("Brakk")
        for _ = 1, 40 do w:advance(1) end
        t.lacks(World.screen(me), "Late Price Sword", "the cheap drop does not hold up the window")
        t.eq(#me.errors + #b.errors, 0)
    end },

    { "a one-hander counts as junk next to a much better two-hander with an empty off hand", function(w, t)
        local staff = "|cff0070dd|Hitem:3001::::::::60:::::|h[Big Staff]|h|r"
        local dagger = "|cff1eff00|Hitem:3002::::::::60:::::|h[Old Dagger]|h|r"
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { autoJunk = true },
            equipped = { [16] = staff } })
        me.items[3001] = { classID = 2, subClassID = 10, equipLoc = "INVTYPE_2HWEAPON", ilvl = 60 }
        me.items[3002] = { classID = 2, subClassID = 15, equipLoc = "INVTYPE_WEAPON", ilvl = 30 }
        local roll = me.ns.AutoRoll.Decide(dagger, { [7] = true })
        t.eq(roll, 2, "Greed on the old one-hander")
        t.eq(#me.errors, 0)
    end },

    { "entering another Dire Maul wing starts a new run", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { summary = "everyone" } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:enterInstance({ me, b }, DM_EAST)
        local first = me.ns.summaryRun
        t.eq(first and first.wing, "dire maul east", "the first run knows its wing")
        w:enterInstance({ me, b }, DM_WEST)
        local second = me.ns.summaryRun
        t.ok(second ~= first, "a new run for the other wing")
        t.eq(second and second.wing, "dire maul west")
        w:enterInstance({ me, b }, DM_WEST)
        t.ok(me.ns.summaryRun == second, "the same wing goes on with its run")
        t.eq(#me.errors + #b.errors, 0)
    end },

    { "rolls after leaving the group do not land on the old run's board", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = true } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:enterInstance({ me, b }, DM_EAST)
        w:encounter(343, "Zevrim")
        w:drop(343, item(41, "Dungeon Ring")):roll("Brakk", "need", 70):finish("Brakk")
        w:advance(20)
        local run = me.ns.summaryRun
        t.eq(run and #run.drops, 1, "the drop is in the run")
        t.eq(run and run.board and #run.board, 1, "the dungeon win is on the run's board")
        local board = run.board -- leaving packs the run into the log; this is the table the window held
        w:enterInstance({ me, b }, nil)
        w:leaveGroup(me)
        w:advance(100) -- past the short window in which late rolls still count
        t.eq(me.ns.summaryRun, nil, "the run ended with the group")
        me.slash("/wwt window")
        w:drop(343, item(42, "Open World Boots")):roll("Monra", "need", 60):finish("Monra")
        w:advance(20)
        t.eq(#board, 1, "the old run's board did not get the new win")
        t.eq(#me.errors, 0)
    end },
    { "a roll that finishes just after leaving the group still counts for the dungeon", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { summary = "everyone" } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:enterInstance({ me, b }, DM_EAST)
        w:encounter(343, "Zevrim")
        w:drop(343, item(41, "Dungeon Ring")):roll("Brakk", "need", 70):finish("Brakk")
        w:advance(20)
        local run = me.ns.summaryRun
        w:enterInstance({ me, b }, nil)
        w:leaveGroup(me)
        w:advance(1)
        w:drop(343, item(42, "Late Boots")):roll("Monra", "need", 60):finish("Monra")
        w:advance(3)
        t.eq(#run.drops, 2, "the late win is in the dungeon's summary")
        w:advance(100)
        t.eq(me.ns.summaryRun, nil, "the run is filed afterwards")
        t.eq(#me.errors, 0)
    end },
}
