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
        t.has(screen, "DE")
        t.lacks(screen, "vendor")
    end },

    { "bound item without Enchanting: the vendor price", function(w, t)
        local me = run(w, { prices = { [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "50s")
        t.has(screen, "vendor")
    end },

    { "bound item: the vendor price wins when the materials are cheaper", function(w, t)
        local me = run(w, { enchanter = true, prices = { [LARGE_GLOWING_SHARD] = 1000 } })
        t.has(World.screen(me), "vendor")
    end },

    { "tradable item: the auction price when it is the highest", function(w, t)
        local me = run(w, { enchanter = true, item = CLOAK, name = "Trade Cloak",
            prices = { [CLOAK] = 30000, [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "3g")
        t.lacks(screen, "DE")
        t.lacks(screen, "vendor")
    end },

    { "tradable item: the disenchant value when it beats the auction price", function(w, t)
        local me = run(w, { enchanter = true, item = CLOAK, name = "Trade Cloak",
            prices = { [CLOAK] = 10000, [LARGE_GLOWING_SHARD] = 20000 } })
        local screen = World.screen(me)
        t.has(screen, "2g")
        t.has(screen, "DE")
    end },

    { "tradable item: the vendor price when it beats the auction price", function(w, t)
        local me = run(w, { item = CLOAK, name = "Trade Cloak", prices = { [CLOAK] = 2000 } })
        local screen = World.screen(me)
        t.has(screen, "50s")
        t.has(screen, "vendor")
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
}
