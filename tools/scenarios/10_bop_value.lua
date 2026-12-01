-- An item is worth the most it can bring: its auction house price, its vendor price, or (for an enchanter) what its
-- disenchant materials sell for. A bind on pickup item has no auction house price.
local World = require("world")
local item = World.item

local HELM, CLOAK = 9001, 9002
local LARGE_GLOWING_SHARD = 11139 -- what a level 36-40 blue disenchants into
local DISENCHANT = 13262

-- prices: [itemID] = copper at the auction house
local function run(w, opts)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = opts.sv or {} })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b })
    me.items[HELM] = { name = "Bound Helm", quality = 3, ilvl = 40, classID = 4, sellPrice = 5000, bindType = 1 }
    me.items[CLOAK] = { name = "Trade Cloak", quality = 3, ilvl = 40, classID = 4, sellPrice = 5000, bindType = 2 }
    if opts.enchanter then
        me.spells[DISENCHANT] = true
    end
    local prices = opts.prices or {}
    me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, link)
        return prices[tonumber(link:match("item:(%d+)"))]
    end } } }
    w:encounter(100, "Hogger")
    w:drop(100, item(opts.item or HELM, opts.name or "Bound Helm")):roll("Brakk", "need", 74):finish("Brakk")
    w:advance(4)
    return me
end

return {
    { "bound item, enchanter: the disenchant value when the materials sell for more", function(w, t)
        local me = run(w, { enchanter = true, prices = { [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "2g")
        t.lacks(screen, "50s", "not the vendor price")
    end },

    { "bound item without Enchanting: the vendor price", function(w, t)
        local me = run(w, { prices = { [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "50s")
        t.lacks(screen, "2g", "no disenchant value without Enchanting")
    end },

    { "bound item: the vendor price wins when the materials are cheaper", function(w, t)
        local me = run(w, { enchanter = true, prices = { [LARGE_GLOWING_SHARD] = 1000 } })
        local screen = World.screen(me)
        t.has(screen, "50s")
        t.lacks(screen, "10s", "the cheaper disenchant value")
    end },

    { "tradable item: the auction price when it is the highest", function(w, t)
        local me = run(w, { enchanter = true, item = CLOAK, name = "Trade Cloak",
            prices = { [CLOAK] = 30000, [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "3g")
        t.lacks(screen, "2g")
        t.lacks(screen, "50s")
    end },

    { "tradable item: the disenchant value when it beats the auction price", function(w, t)
        local me = run(w, { enchanter = true, item = CLOAK, name = "Trade Cloak",
            prices = { [CLOAK] = 10000, [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "2g")
        t.lacks(screen, "1g", "not the lower auction price")
    end },

    { "tradable item: the vendor price when it beats the auction price", function(w, t)
        local me = run(w, { item = CLOAK, name = "Trade Cloak", prices = { [CLOAK] = 2000 } })
        local screen = World.screen(me)
        t.has(screen, "50s")
        t.lacks(screen, "20s", "not the lower auction price")
    end },

    { "a cheap bound item is not hidden by the minimum value", function(w, t)
        local me = run(w, { sv = { minValueSilver = 100 } })
        t.has(World.screen(me), "Bound Helm")
    end },

    { "a tradable item is hidden when even its best value is below the minimum", function(w, t)
        local me = run(w, { sv = { minValueSilver = 100 }, item = CLOAK, name = "Trade Cloak",
            prices = { [CLOAK] = 2000 } })
        t.lacks(World.screen(me), "Trade Cloak")
    end },

    { "a tradable item stays when its vendor price reaches the minimum", function(w, t)
        local me = run(w, { sv = { minValueSilver = 40 }, item = CLOAK, name = "Trade Cloak",
            prices = { [CLOAK] = 2000 } })
        t.has(World.screen(me), "Trade Cloak")
    end },

    { "where room is short a value leaves out the copper, then the silver", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollWinWidth = 220 } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
            encounters = { { id = 1, name = "Glubtok" } } })
        me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 12345678 end } } }
        w:encounter(1, "Glubtok")
        w:drop(1, item(CLOAK, "Trade Cloak")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(3)
        t.has(World.screen(me), "1234g 56s", "the roll header has room for gold and silver")
        w:advance(30)
        local board = World.screen(me)
        t.has(board, "1234g", "the board row shows the gold")
        t.lacks(board, "56s", "but not the silver and copper")
    end },
    { "no Enchanting: a junk answer from the spell checks (0, a table) gives no disenchant value", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        me.items[HELM] = { name = "Bound Helm", quality = 3, ilvl = 40, classID = 4, sellPrice = 5000, bindType = 1 }
        me.env.IsPlayerSpell = function() return 0 end   -- an older-style "no"
        me.env.IsSpellKnown = function() return {} end   -- another addon's replacement
        me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, link)
            return link:find("item:" .. LARGE_GLOWING_SHARD, 1, true) and 20000 or nil
        end } } }
        w:encounter(100, "Hogger")
        w:drop(100, item(HELM, "Bound Helm")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(4)
        local screen = World.screen(me)
        t.has(screen, "50s", "the vendor price")
        t.lacks(screen, "2g", "no disenchant value")
    end },
}
