-- The wishlist (alert when a wished item drops or its roll starts) and the opt-in auto roll rules (Greed or Pass
-- after a 10 second countdown, never Need).
local World = require("world")

local CHEAP, PRICEY, PLATE, WISHED = 2001, 2002, 2003, 2004
local GEM, OLD_GLOVES, WORN_GLOVES, RING, WORN_RING, RECIPE = 2005, 2006, 2007, 2008, 2009, 2010
local CLOSE_GLOVES = 2011
local MAIL = 2012
local CRATE = 2013

local function link(id, name)
    return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or "Item") .. "]|h|r"
end

local ITEMS = {
    [CHEAP] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 500,
        stats = { ITEM_MOD_INTELLECT_SHORT = 3 } },
    [PRICEY] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 90000,
        stats = { ITEM_MOD_INTELLECT_SHORT = 9 } },
    [PLATE] = { classID = 4, subClassID = 4, equipLoc = "INVTYPE_CHEST", sellPrice = 90000,
        stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
    [WISHED] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 500,
        stats = { ITEM_MOD_INTELLECT_SHORT = 3 } },
    [GEM] = { classID = 3, subClassID = 0, ilvl = 60 },
    [OLD_GLOVES] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 40, sellPrice = 90000,
        stats = { ITEM_MOD_INTELLECT_SHORT = 3 } },
    [WORN_GLOVES] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 55 },
    [RING] = { classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER", ilvl = 50, sellPrice = 90000 },
    [WORN_RING] = { classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER", ilvl = 58 },
    [RECIPE] = { classID = 9, subClassID = 0, ilvl = 60 },
    [MAIL] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_CHEST", sellPrice = 90000,
        stats = { ITEM_MOD_INTELLECT_SHORT = 8 } },
    [CRATE] = { classID = 15, subClassID = 0 }, -- (the crate's real item class does not matter: found by name)
    [CLOSE_GLOVES] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 41, sellPrice = 90000 },
}

local function group(w, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = saved })
    local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    return me
end

-- what the addon rolled for us, as a list of roll types
local function rolled(c)
    local kinds = {}
    for _, r in ipairs(c.rolledOn) do
        kinds[#kinds + 1] = r.kind
    end
    return kinds
end

local function wait(w, seconds)
    for _ = 1, seconds do
        w:advance(1)
    end
end

return {
    { "auto rolls are off until turned on: nothing is rolled for you", function(w, t)
        local me = group(w)
        t.eq(me.ns.db.autoGreedBelow, 0)
        t.eq(me.ns.db.autoUnusable, "off")
        me.startRoll(1, link(CHEAP), 60)
        me.startRoll(2, link(PLATE), 60)
        wait(w, 20)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.errors, 0)
    end },

    { "a cheap item gets Greed only after the 10 second countdown, an expensive one never", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 60)
        me.startRoll(2, link(PRICEY, "Fine Gloves"), 60)
        wait(w, 8)
        t.eq(#me.rolledOn, 0, "still counting down")
        wait(w, 4)
        t.eq(#me.rolledOn, 1)
        t.eq(me.rolledOn[1].id, 1)
        t.eq(me.rolledOn[1].kind, 2, "Greed")
        t.has(World.chatText(me, 1), "Cheap Gloves")
        wait(w, 20)
        t.eq(#me.rolledOn, 1, "the expensive item is left to the player")
        t.eq(#me.errors, 0)
    end },

    { "the countdown on the Greed button counts down second by second", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 60)
        local function shown()
            return tonumber((World.screen(me) .. "\n"):match("%[Button%] (%d+)\n"))
        end
        wait(w, 1)
        w:advance(0.5) -- read mid-second, away from the moment a number changes
        local first = shown()
        t.ok(first and first >= 8 and first <= 10, "a number on the button: " .. tostring(first))
        wait(w, 3)
        t.eq(shown(), first - 3, "three seconds later")
        wait(w, 3)
        t.eq(shown(), first - 6)
        t.eq(#me.rolledOn, 0, "not rolled while counting")
    end },
    { "an item the class would not use: Pass when chosen", function(w, t)
        local me = group(w, { autoUnusable = "pass" })
        me.startRoll(1, link(PLATE, "Plate Chest"), 60)
        wait(w, 12)
        t.eq(rolled(me)[1], 0, "Pass")
    end },

    { "mail for a mage gets Greed, even with intellect on it", function(w, t)
        local me = group(w, { autoUnusable = "greed" })
        me.startRoll(1, link(MAIL, "Mail Chest"), 60)
        wait(w, 12)
        t.eq(rolled(me)[1], 2, "Greed")
        t.has(World.chatText(me, 1), "your class would not use it")
    end },
    { "bind on pickup mail for a mage gets Greed and the bind prompt is confirmed for you", function(w, t)
        local me = group(w, { autoUnusable = "greed" })
        me.startRoll(1, link(MAIL, "Grip of Fear"), 60, { bop = true })
        wait(w, 15)
        t.eq(rolled(me)[1], 2, "Greed")
        t.eq(#me.confirmed, 1, "confirmed once")
        t.eq(me.confirmed[1].kind, 2)
        t.eq(#me.errors, 0)
    end },

    { "junk: a Waylaid Supplies crate gets Greed", function(w, t)
        local me = group(w, { autoJunk = true })
        me.startRoll(1, link(CRATE, "Waylaid Supplies: Copper Bars"), 60)
        wait(w, 12)
        t.eq(rolled(me)[1], 2, "Greed")
        t.has(World.chatText(me, 1), "supply crate")
    end },

    { "a Waylaid Supplies crate is left to you while junk is off", function(w, t)
        local me = group(w, { autoGreedBelow = 0 })
        me.startRoll(1, link(CRATE, "Waylaid Supplies: Copper Bars"), 60)
        wait(w, 12)
        t.eq(#me.rolledOn, 0)
    end },
    { "an item the class would not use: Greed when chosen, never Need", function(w, t)
        local me = group(w, { autoUnusable = "greed" })
        me.startRoll(1, link(PLATE, "Plate Chest"), 60)
        wait(w, 12)
        t.eq(rolled(me)[1], 2, "Greed")
        for _, kind in ipairs(rolled(me)) do
            t.ok(kind ~= 1, "never Need")
        end
    end },

    { "junk: a gem and gear below what you wear get Greed, a recipe and an empty slot are left to you", function(w, t)
        local me = group(w, { autoJunk = true })
        me.equipped[10] = link(WORN_GLOVES)
        me.equipped[11] = link(WORN_RING) -- the second ring slot is empty: any ring fills it
        me.startRoll(1, link(GEM, "Shiny Gem"), 60)
        me.startRoll(2, link(OLD_GLOVES, "Old Gloves"), 60)
        me.startRoll(3, link(RING, "Low Ring"), 60)
        me.startRoll(4, link(RECIPE, "Recipe"), 60)
        me.startRoll(5, link(CLOSE_GLOVES, "Close Gloves"), 60)
        wait(w, 15)
        local ids = {}
        for _, r in ipairs(me.rolledOn) do
            ids[r.id] = r.kind
        end
        t.eq(ids[1], 2, "the gem: Greed")
        t.eq(ids[2], 2, "the lower gloves: Greed")
        t.eq(ids[3], nil, "a ring slot is empty")
        t.eq(ids[4], nil, "a recipe is left to the player")
        t.eq(ids[5], nil, "only 14 item levels lower: not junk")
        t.has(World.chatText(me, 1), "item level 40, you wear 55")
        t.eq(#me.errors, 0)
    end },

    { "junk is off by default", function(w, t)
        local me = group(w)
        t.eq(me.ns.db.autoJunk, false)
        me.equipped[10] = link(WORN_GLOVES)
        me.startRoll(1, link(GEM), 60)
        me.startRoll(2, link(OLD_GLOVES), 60)
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
    end },

    { "a cheap bind on pickup item your class can use never gets an auto Greed", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.startRoll(1, link(CHEAP), 60, { bop = true })
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
    end },

    { "a short roll leaves no time for a countdown: the player decides", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.startRoll(1, link(CHEAP), 3)
        wait(w, 5)
        t.eq(#me.rolledOn, 0)
    end },

    { "a wished item: an alert with a sound, and no auto roll on it", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.ns.Wishlist.Toggle(WISHED)
        t.ok(me.ns.Wishlist.Has(link(WISHED)), "on the list")
        local sounds = me.sounds or 0
        me.startRoll(1, link(WISHED, "Wished Gloves"), 60)
        w:advance(1)
        t.has(World.chatText(me, 1), "Wishlist item")
        t.ok((me.sounds or 0) > sounds, "a sound played")
        wait(w, 15)
        t.eq(#me.rolledOn, 0, "the wishlist keeps auto rolls away")
        me.ns.Wishlist.Toggle(WISHED)
        t.ok(not me.ns.Wishlist.Has(link(WISHED)), "Alt-click again takes it off")
        t.eq(#me.errors, 0)
    end },

    { "a Pawn upgrade is never auto rolled, even with Pawn's own arrows hidden", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(l) return { Link = l } end
        me.env.PawnIsItemAnUpgrade = function(it)
            if it.Link:find(tostring(CHEAP), 1, true) then
                return { { ScaleName = "Frost", PercentUpgrade = 0.05 } }
            end
            return nil
        end
        me.env.PawnCommon = { ShowItemLevelUpgrades = false }
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 60)
        me.startRoll(2, link(WISHED, "Other Gloves"), 60)
        wait(w, 15)
        t.eq(#me.rolledOn, 1, "only the item Pawn calls no upgrade")
        t.eq(me.rolledOn[1] and me.rolledOn[1].id, 2)
        t.eq(#me.errors, 0)
    end },

    { "while Pawn cannot tell yet, nothing is auto rolled", function(w, t)
        local me = group(w, { autoGreedBelow = 20 })
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(l) return { Link = l } end
        me.env.PawnIsItemAnUpgrade = function() error("Pawn is still reading your gear") end
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 60)
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.errors, 0)
    end },

    { "the wishlist belongs to one character", function(w, t)
        local me = group(w)
        me.ns.Wishlist.Toggle(WISHED)
        local keys = {}
        for key in pairs(me.ns.accountDB.wishlist) do
            keys[#keys + 1] = key
        end
        t.eq(#keys, 1)
        t.ok(keys[1]:find("^Monra%-") ~= nil, "stored under name-realm")
        t.eq(me.ns.Wishlist.Count(), 1)
    end },

    { "the gear in the loot book opens the settings, and the book steps under them", function(w, t)
        local me = group(w)
        me.slash("/wwt book")
        w:advance(1)
        local book = me.env.WhoWonThatLootBook
        t.ok(book and book.gear, "the book has a gear button")
        book.gear:GetScript("OnClick")(book.gear)
        t.ok(me.openedCategory ~= nil, "the addon's settings opened")
        t.eq(#me.errors, 0)
    end },
}
