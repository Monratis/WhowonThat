-- Group announcements and addon-to-addon coordination: several clients, all running the addon.
local World = require("world")
local item = World.item

local function group(w, announceFlags)
    local names = { { "Monra", "MAGE" }, { "Brakk", "WARRIOR" }, { "Seluna", "PRIEST" } }
    local list = {}
    for i, n in ipairs(names) do
        list[i] = w:addClient({ name = n[1], class = n[2],
            savedVariables = { announce = announceFlags[i] and "all" or "off" } })
    end
    w:formGroup(list)
    w:encounter(100, "Hogger")
    return list[1], list[2], list[3]
end

local function lootBlock(w, winner)
    local d = w:drop(100, item(25, "Worn Shortsword"))
    d:roll("Brakk", "need", 74):roll("Seluna", "greed", 55):roll("Monra", "pass")
    d:finish(winner)
    return d
end

local function itemLines(c)
    local n = 0
    for _, m in ipairs(c.sent) do if m.text:find("Worn Shortsword", 1, true) then n = n + 1 end end
    return n
end

return {
    { "announce off: nothing is sent to the group", function(w, t)
        local me, brakk = group(w, { false, false, false })
        lootBlock(w, "Brakk")
        w:advance(20)
        t.count(me.sent, 0)
        t.count(brakk.sent, 0)
    end },

    { "Auctionator: an item worth under 20 silver is neither announced nor shown", function(w, t)
        local _, brakk = group(w, { true, true, true })
        brakk.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 1999 end } } }
        lootBlock(w, "Brakk")
        w:advance(2)
        t.lacks(World.screen(brakk), "Worn Shortsword")
        w:advance(18)
        t.eq(itemLines(brakk), 0, "cheap item stays out of the group chat")
    end },

    { "Auctionator: a cheap item is not shown with announce off either", function(w, t)
        local me = group(w, { false, false, false })
        me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 40 end } } }
        lootBlock(w, "Brakk")
        w:advance(2)
        t.lacks(World.screen(me), "Worn Shortsword")
    end },

    { "the minimum value option sets the limit, 0 turns it off", function(w, t)
        local me = group(w, { false, false, false })
        me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 5000 end } } }
        me.env.WhoWonThatDB.minValueSilver = 80 -- 5000 copper = 50 silver: below the limit
        lootBlock(w, "Brakk")
        w:advance(2)
        t.lacks(World.screen(me), "Worn Shortsword")
        me.env.WhoWonThatDB.minValueSilver = 0
        w:drop(100, item(26, "Worn Dagger")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(2)
        t.has(World.screen(me), "Worn Dagger")
    end },

    { "/wwt minvalue sets the limit, clamps it and rejects text", function(w, t)
        local me = group(w, { false, false, false })
        me.slash("/wwt minvalue 35")
        t.eq(me.env.WhoWonThatDB.minValueSilver, 35)
        me.slash("/wwt minvalue 99999")
        t.eq(me.env.WhoWonThatDB.minValueSilver, 200)
        me.slash("/wwt minvalue 0")
        t.eq(me.env.WhoWonThatDB.minValueSilver, 0)
        me.slash("/wwt minvalue abc")
        t.eq(me.env.WhoWonThatDB.minValueSilver, 0)
    end },

    { "Auctionator: an item worth 20 silver or more is announced", function(w, t)
        local _, brakk = group(w, { true, true, true })
        brakk.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 2000 end } } }
        lootBlock(w, "Brakk")
        w:advance(20)
        t.eq(itemLines(brakk), 1)
    end },

    { "only the winner's addon announces when everyone has it on", function(w, t)
        local me, brakk, seluna = group(w, { true, true, true })
        lootBlock(w, "Brakk")
        w:advance(20)
        t.eq(itemLines(brakk), 1, "winner announces once")
        t.eq(itemLines(me), 0, "others stay quiet")
        t.eq(itemLines(seluna), 0, "others stay quiet")
        t.has(brakk.sent[1].text, "Worn Shortsword")
        t.eq(brakk.sent[1].channel, "PARTY")
    end },

    { "the claim message cancels the others at once", function(w, t)
        local me, brakk = group(w, { true, true, false })
        lootBlock(w, "Brakk")
        w:advance(3)
        local claims = 0
        for _, m in ipairs(brakk.addonMessages) do if m.text:match("^A:100:%d+:25$") then claims = claims + 1 end end
        t.eq(claims, 1, "claim sent by the winner")
        w:advance(20)
        t.eq(itemLines(me), 0, "Monra does not announce a drop that was claimed")
    end },

    { "winner without the addon: another member's addon steps in", function(w, t)
        local me, _, seluna = group(w, { true, false, true })
        lootBlock(w, "Brakk")
        w:advance(30)
        t.eq(itemLines(me) + itemLines(seluna), 1, "exactly one of them announces")
    end },

    { "chat lockdown (encounter): nothing is sent, the roll window still shows it", function(w, t)
        local me, brakk = group(w, { true, true, false })
        for _, c in ipairs({ me, brakk }) do c.locked = true end
        lootBlock(w, "Brakk")
        w:advance(3)
        t.has(World.screen(me), "Worn Shortsword")
        w:advance(27)
        t.count(brakk.sent, 0)
    end },

    { "everyone passed is announced once", function(w, t)
        local me, brakk, seluna = group(w, { true, true, true })
        local d = w:drop(100, item(25, "Worn Shortsword"))
        d:roll("Brakk", "pass"):roll("Seluna", "pass"):roll("Monra", "pass"):allPassed()
        w:advance(30)
        t.eq(itemLines(me) + itemLines(brakk) + itemLines(seluna), 1)
    end },

    { "leaving the group stops announcements", function(w, t)
        local me, brakk = group(w, { true, true, false })
        w:leaveGroup(brakk)
        lootBlock(w, "Brakk")
        w:advance(30)
        t.count(brakk.sent, 0)
    end },

    { "version notice: an older copy hears about a newer one once", function(w, t)
        local a = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        b.toc.Version = "9.9.9" -- Brakk "runs" a newer version
        w:formGroup({ a, b })
        a.fire("CHAT_MSG_ADDON", "WWT", "V:9.9.9", "PARTY", "Brakk-Testrealm")
        a.fire("CHAT_MSG_ADDON", "WWT", "V:9.9.9", "PARTY", "Brakk-Testrealm")
        w:advance(1)
        local text = World.chatText(a, 1)
        t.has(text, "A newer version (9.9.9)")
        local n = select(2, text:gsub("A newer version", ""))
        t.eq(n, 1, "notice printed once")
    end },

    { "version notice: a newer version heard of is remembered for later logins", function(w, t)
        local a = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ a, b })
        a.fire("CHAT_MSG_ADDON", "WWT", "V:9.9.9", "PARTY", "Brakk-Testrealm")
        local saved = a.reload()
        t.eq(saved.newestVersion, "9.9.9")
        -- next session, alone: the reminder comes without anyone to hear it from
        local a2 = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved })
        w:advance(10)
        local text = World.chatText(a2, 1)
        t.has(text, "A newer version (9.9.9)")
        t.eq(select(2, text:gsub("A newer version", "")), 1, "reminder printed once")
        -- after updating, the remembered version is forgotten and nothing is printed
        local saved2 = a2.reload()
        local a3 = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved2, toc = { Version = "9.9.9" } })
        w:advance(10)
        t.lacks(World.chatText(a3, 1), "A newer version")
        t.eq(saved2.newestVersion, nil)
    end },
}
