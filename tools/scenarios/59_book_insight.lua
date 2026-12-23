-- The loot book's boss page and Stats tab: the slot and "what is for me" filters of a boss's loot, and the numbers of a
-- dungeon (your share, who wins the most, the bosses).
local World = require("world")
local item = World.item

local DUNGEON = { name = "The Deadmines", id = 36, type = "party", mapID = 10, journalID = 63, encounters = {} }
local CAPE = item(5193, "Cape of the Brotherhood", "0070dd") -- armor (a cloak)
local BARB = item(5191, "Cruel Barb", "0070dd")              -- a weapon
local ITEMS = {
    [5193] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_CLOAK" },
    [5191] = { classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON" },
}

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = { rollWindow = false } })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
    w:formGroup({ me, b }, "instance")
    return me, b
end

-- One run: `winner` wins `link` from VanCleef (fight 167 ends the Deadmines), then the group leaves.
local function run(w, me, b, winner, link, roll)
    w:enterInstance({ me, b }, DUNGEON)
    w:encounter(167, "Edwin VanCleef")
    w:drop(167, link):roll(winner, "need", roll or 60):finish(winner)
    w:advance(2)
    for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
    w:advance(90)
    w:enterInstance({ me, b }, nil)
    w:advance(2)
end

local function clickText(c, needle, exact)
    local function Same(text)
        text = World.plain(text or "")
        if exact then return text == needle end
        return text:find(needle, 1, true) ~= nil
    end
    for _, f in ipairs(c.frames) do
        if f._kind == "Button" and f:IsVisible() and f:GetScript("OnClick") then
            local hit = Same(f._text)
            for _, ch in ipairs(f._children) do
                if ch._kind == "FontString" and ch._shown and Same(ch._text) then
                    hit = true
                end
            end
            if hit then
                f:GetScript("OnClick")(f, "LeftButton")
                return true
            end
        end
    end
    error("no button with '" .. needle .. "' on screen:\n" .. World.screen(c))
end

local function bossPage(w)
    local me, b = group(w)
    run(w, me, b, "Monra", CAPE, 90)
    run(w, me, b, "Brakk", BARB, 40)
    run(w, me, b, "Brakk", BARB, 33)
    me.slash("/wwt book")
    clickText(me, "Deadmines")
    clickText(me, "Edwin VanCleef")
    return me
end

return {
    { "a boss's items are told apart by slot kind", function(w, t)
        local me = group(w)
        local I = me.ns.BookInsight
        t.eq((I.Kind(5193)), "armor")
        t.eq((I.Kind(5191)), "weapon")
        t.eq((I.Kind(99999)), nil, "an item the game does not know has no kind")
    end },

    { "the slot filter keeps one kind of loot and a second click on All brings the rest back", function(w, t)
        local me = bossPage(w)
        local page = World.screen(me)
        t.has(page, "Cape of the Brotherhood")
        clickText(me, "Weapons")
        page = World.screen(me)
        t.lacks(page, "Cape of the Brotherhood")
        t.eq(me.ns.BookInsight.Slot(), "weapon")
        clickText(me, "Jewelry")
        t.has(World.screen(me), "No loot matches these filters.")
        clickText(me, "Armor")
        page = World.screen(me)
        t.has(page, "Cape of the Brotherhood")
        t.lacks(page, "Cruel Barb")
        clickText(me, "All", true)
        t.has(World.screen(me), "Cruel Barb")
        t.eq(me.ns.BookInsight.Slot(), "all")
    end },

    { "Won by me shows only your wins, and the button turns it off again", function(w, t)
        local me = bossPage(w)
        clickText(me, "Won by me")
        local page = World.screen(me)
        t.has(page, "Cape of the Brotherhood")
        t.lacks(page, "Cruel Barb")
        clickText(me, "Won by me")
        t.has(World.screen(me), "Cruel Barb")
    end },

    { "Usable by me leaves out what your class cannot wear", function(w, t)
        local me = bossPage(w)
        clickText(me, "Usable by me")
        t.eq(me.ns.BookInsight.Only(), "usable")
        t.has(World.screen(me), "Cape of the Brotherhood") -- a mage wears a cloak
    end },

    { "the boss page's heading names the fight's numbers", function(w, t)
        local me = bossPage(w)
        local page = World.screen(me)
        t.has(page, "Edwin VanCleef")
        t.has(page, "Killed in 3 of 3 runs")
        t.has(page, "1 yours")
    end },

    { "the Stats tab: your share, the winners and the bosses", function(w, t)
        local me = bossPage(w)
        clickText(me, "Stats")
        local page = World.screen(me)
        t.has(page, "Items dropped")
        t.has(page, "Won by you")
        t.has(page, "Your share")
        t.has(page, "33%")
        t.has(page, "Who wins the most")
        t.has(page, "Brakk")
        t.has(page, "Edwin VanCleef")
        t.has(page, "Best roll")
    end },

    { "the Stats tab of a dungeon you have not played says what it needs", function(w, t)
        local me = group(w)
        me.slash("/wwt book")
        clickText(me, "Ragefire Chasm")
        clickText(me, "Stats")
        t.has(World.screen(me), "Play this dungeon")
    end },

    { "stats count the drought: runs since your last win, newest first", function(w, t)
        local me, b = group(w)
        run(w, me, b, "Monra", CAPE, 90)
        run(w, me, b, "Brakk", BARB, 40)
        run(w, me, b, "Brakk", BARB, 33)
        local s = me.ns.BookInsight.Dungeon({ runs = me.ns.RunLog.List() })
        t.eq(s.drought, 2)
        t.eq(s.mine, 1)
        t.eq(s.items, 3)
        t.eq(s.list[1].name, "Brakk")
        t.eq(s.best, 90)
    end },

    { "with Quest Buddy the boss page shows the boss's spot on the dungeon map", function(w, t)
        local me, b = group(w)
        local asked
        me.env.QuestTrackerProAPI = { GetBossMap = function(npc, name)
            asked = { npc, name }
            return { dungeon = "The Deadmines", floor = 2, floorName = "Ironclad Cove", x = 0.61, y = 0.45, tip = "Captain's cabin",
                mode = "tiles", picW = 1002, picH = 668, files = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } }
        end }
        run(w, me, b, "Monra", CAPE, 90)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        clickText(me, "Edwin VanCleef")
        t.has(World.screen(me), "Ironclad Cove")
        t.eq(asked[1], 639, "asked by the boss's NPC id")
        t.eq(asked[2], "Edwin VanCleef")
    end },

    { "without Quest Buddy, or when it does not know the boss, there is no map", function(w, t)
        local me = bossPage(w)
        t.lacks(World.screen(me), "Ironclad Cove")
        me.env.QuestTrackerProAPI = { GetBossMap = function() return nil end }
        me.ns.LootBook.Refresh()
        t.has(World.screen(me), "Edwin VanCleef")
        me.env.QuestTrackerProAPI = { GetBossMap = function() error("boom") end }
        me.ns.LootBook.Refresh()
        t.has(World.screen(me), "Edwin VanCleef", "an error in the other addon changes nothing")
    end },

    { "the strip of boss faces switches bosses without going back to the list", function(w, t)
        local me = bossPage(w)
        t.has(World.screen(me), "Killed in 3 of 3 runs")
        local hit
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f:IsVisible() and f.tipName == "Cookie" then hit = f end
        end
        t.ok(hit, "a face for Cookie")
        hit:GetScript("OnClick")(hit, "LeftButton")
        local page = World.screen(me)
        t.has(page, "Cookie")
        t.has(page, "Killed in 0 of 3 runs") -- Cookie was never killed in these runs
    end },

    { "All loot lists the whole dungeon by boss, under the same filters and a search by name", function(w, t)
        local me = bossPage(w)
        clickText(me, "All loot")
        local page = World.screen(me)
        t.has(page, "Edwin VanCleef")
        t.has(page, "Rhahk'Zor")
        t.has(page, "Cape of the Brotherhood")
        clickText(me, "Weapons")
        page = World.screen(me)
        t.lacks(page, "Cape of the Brotherhood")
        t.has(page, "Cruel Barb")
        clickText(me, "All", true)
        me.ns.BookData.view.lootSearch = "cape"
        me.ns.LootBook.Refresh()
        page = World.screen(me)
        t.has(page, "Cape of the Brotherhood")
        t.lacks(page, "Cruel Barb")
        me.ns.BookData.view.lootSearch = "zzzz"
        me.ns.LootBook.Refresh()
        t.has(World.screen(me), "No loot matches these filters.")
    end },

    { "the Bosses list has a row for all the loot", function(w, t)
        local me = group(w)
        run(w, me, select(2, (table.unpack or unpack)(w.clients)), "Monra", CAPE, 90)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        clickText(me, "All the loot of this dungeon")
        t.has(World.screen(me), "Edwin VanCleef")
    end },

    { "a saved Upgrades filter with nobody scoring hides nothing", function(w, t)
        local me = bossPage(w)
        me.ns.BookData.view.only = "upgrades"
        me.ns.LootBook.Refresh()
        local page = World.screen(me)
        t.has(page, "Cape of the Brotherhood")
        t.lacks(page, "No loot matches these filters.")
    end },

    { "new upgrade scores make the book ask again", function(w, t)
        local me = bossPage(w)
        me.ns.BookData.pawnTried["item:1"] = true
        me.ns.UpgradesReset()
        t.eq(me.ns.BookData.pawnTried["item:1"], nil)
    end },

    { "the filters are kept with the character", function(w, t)
        local me = bossPage(w)
        clickText(me, "Weapons")
        clickText(me, "Won by me")
        t.eq(me.ns.db.bookFilter.slot, "weapon")
        t.eq(me.ns.db.bookFilter.only, "mine")
        clickText(me, "Won by me")
        t.eq(me.ns.db.bookFilter.only, nil)
        clickText(me, "All", true)
        t.eq(me.ns.db.bookFilter, nil)
    end },
}
