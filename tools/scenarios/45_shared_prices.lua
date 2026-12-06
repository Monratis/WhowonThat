-- Auction prices shared in the group: when an item drops, the member with the newest Auctionator scan tells the
-- others, and everyone prices the item from the newest scan in the group.
local World = require("world")
local item = World.item

local HELM = 9101
local DAY0 = 1577836800                                  -- Auctionator's SCAN_DAY_0 (UTC midnight keeps the sums simple)
local TODAY = math.floor(1764400000 / 86400) - math.floor(DAY0 / 86400) -- the simulator's clock, as Auctionator's day number

-- A client whose Auctionator knows the helm: price in copper, scanned `daysAgo` days ago.
local function auctionator(client, price, daysAgo)
    local lookup = function() return price end
    client.env.Auctionator = {
        API = { v1 = { GetAuctionPriceByItemLink = lookup, GetAuctionPriceByItemID = lookup } },
        Constants = { SCAN_DAY_0 = DAY0 },
        Database = { db = { [tostring(HELM)] = { m = price, h = { [tostring(TODAY - daysAgo)] = price } } } },
    }
end

-- Monra (us) and Brakk in a party; Brakk's roll window opens on the helm, then the drop is rolled for.
local function run(w, mine, theirs, settings, theirSettings, meToo)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = settings or {} })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR", savedVariables = theirSettings or {} })
    w:formGroup({ me, b })
    local helm = item(HELM, "Shared Helm")
    me.items[HELM] = { name = "Shared Helm", quality = 3, ilvl = 40, classID = 4, sellPrice = 100 }
    b.items[HELM] = { name = "Shared Helm", quality = 3, ilvl = 40, classID = 4, sellPrice = 100 }
    auctionator(me, mine[1], mine[2])
    auctionator(b, theirs[1], theirs[2])
    w:encounter(100, "Hogger")
    b.startRoll(1, helm, 30)
    if meToo then
        me.startRoll(1, helm, 30) -- the game opens the roll for every member, so each holder of a scan may announce it
    end
    w:advance(6) -- the random wait before the announcement, then delivery
    w:drop(100, helm):roll("Brakk", "need", 74):finish("Brakk")
    w:advance(4)
    return me, b
end

local function priceMessages(client)
    local n = 0
    for _, m in ipairs(client.addonMessages) do
        if m.prefix == "WWT" and m.text:find("^P:") then n = n + 1 end
    end
    return n
end

return {
    { "a newer scan in the group replaces our older one", function(w, t)
        local me, b = run(w, { 10000, 3 }, { 50000, 0 })
        t.eq(priceMessages(b), 1)
        local screen = World.screen(me)
        t.has(screen, "5g")
        t.lacks(screen, "1g", "not our own three day old price")
    end },

    { "two scans of the same day: everyone ends on the lower price", function(w, t)
        local me, b = run(w, { 50000, 0 }, { 10000, 0 })
        t.has(World.screen(me), "1g")
        t.lacks(World.screen(me), "5g")
        t.has(World.screen(b), "1g")
        t.lacks(World.screen(b), "5g")
    end },

    { "two scans of the same day: the holder of the lower price keeps it", function(w, t)
        local me, b = run(w, { 10000, 0 }, { 50000, 0 }, nil, nil, true)
        t.has(World.screen(me), "1g")
        t.lacks(World.screen(me), "5g")
        t.has(World.screen(b), "1g")
        t.lacks(World.screen(b), "5g")
    end },

    { "an older scan in the group does not replace ours", function(w, t)
        local me = run(w, { 10000, 0 }, { 50000, 5 })
        local screen = World.screen(me)
        t.has(screen, "1g")
        t.lacks(screen, "5g")
    end },

    { "a price ten times off our own scan is ignored", function(w, t)
        local me = run(w, { 10000, 3 }, { 5000000, 0 })
        local screen = World.screen(me)
        t.has(screen, "1g")
        t.lacks(screen, "500g")
    end },

    { "with the option off, the group's price is not used", function(w, t)
        local me = run(w, { 10000, 3 }, { 50000, 0 }, { sharePrices = false })
        local screen = World.screen(me)
        t.has(screen, "1g")
        t.lacks(screen, "5g")
    end },

    { "with the option off on the holder's side, nothing is sent", function(w, t)
        local _, b = run(w, { 10000, 3 }, { 50000, 0 }, nil, { sharePrices = false })
        t.eq(priceMessages(b), 0)
    end },

    { "a member whose scan is the same as the one just heard stays quiet", function(w, t)
        local me, b = run(w, { 10000, 0 }, { 10000, 0 })
        t.eq(priceMessages(b), 1)
        t.eq(priceMessages(me), 0)
    end },

    { "malformed price messages are ignored without an error", function(w, t)
        local me, b = run(w, { 10000, 3 }, { 10000, 3 })
        b.env.C_ChatInfo.SendAddonMessage("WWT", "P:abc;1,2;99999999,5,5;" .. string.rep("1,1,1;", 40), "PARTY")
        b.env.C_ChatInfo.SendAddonMessage("WWT", "P:" .. string.rep("x", 300), "PARTY")
        w:advance(2)
        t.has(World.screen(me), "1g")
    end },
}
