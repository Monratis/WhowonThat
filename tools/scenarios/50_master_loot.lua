-- Master Loot alert: a card at the top of the screen, a sound and a chat line when the group turns Master Loot on
-- or off, and as soon as the player joins a group that uses it. A /reload stays quiet.
local World = require("world")

local MASTER, GROUP = 2, 3
local item = World.item

-- a Master Loot group: Brakk leads and hands out the loot
local function mlGroup(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local r = w:addClient({ name = "Rax", class = "ROGUE" })
    w:formGroup({ b, me, r }, "party", { method = MASTER, looter = "Brakk" })
    w:advance(8) -- the card is gone
    return me, b, r
end

local function say(w, from, text)
    w:deliverChat(from, { channel = "PARTY", text = text })
    w:advance(0.2)
end

-- the game's "X receives loot" line on every client
local function receives(w, who, link)
    for _, c in ipairs(w.clients) do
        local text = c.name == who and ("You receive loot: " .. link .. ".") or (who .. " receives loot: " .. link .. ".")
        c.fire("CHAT_MSG_LOOT", text)
    end
    w:advance(0.1)
end

local function card(c)
    for _, f in ipairs(c.frames) do
        if f.stripe and f.title and f.sub and f:IsShown() then
            return f
        end
    end
end

return {
    { "turned on and off: a card and a chat line each time", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        t.ok(card(me) == nil, "nothing while the group rolls")
        w:setLootMethod(MASTER, "Brakk")
        local c = card(me)
        t.ok(c ~= nil, "a card when Master Loot goes on")
        t.has(c.title:GetText(), "Master Loot is ON")
        t.has(c.sub:GetText(), "Brakk hands out the loot")
        t.has(World.chatText(me, 1), "[Master Loot] is ON")
        t.has(World.chatText(b, 1), "You hand out the loot", "the master looter is told it is them")
        w:advance(9)
        t.ok(card(me) == nil, "the card fades on its own")
        w:setLootMethod(GROUP)
        c = card(me)
        t.ok(c ~= nil, "a card when it goes off")
        t.has(c.title:GetText(), "Master Loot is OFF")
        t.has(c.sub:GetText(), "Group Loot")
        t.eq(#me.errors, 0)
    end },
    { "every other change by the leader is told too: method, master looter, threshold", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local r = w:addClient({ name = "Rax", class = "ROGUE" })
        w:formGroup({ b, me, r })
        w:setLootMethod(0) -- Free for All
        local c = card(me)
        t.ok(c ~= nil, "a card for a change without Master Loot")
        t.has(c.title:GetText(), "Loot method: Free for All")
        t.has(c.sub:GetText(), "was Group Loot")
        t.lacks(c.title:GetText() .. c.sub:GetText(), "Loot: ", "the game's own label is not doubled")
        t.has(World.chatText(me, 1), "Loot method: Free for All")
        c:GetScript("OnMouseUp")(c, "LeftButton")
        t.lacks(table.concat(me.env.GameTooltip._lines or {}, " "), "/roll", "no Master Loot help on this card")
        w:advance(9)
        w:setLootThreshold(3)
        t.ok(card(me) == nil, "the threshold does not matter in Free for All")
        w:setLootMethod(GROUP)
        w:advance(9)
        w:setLootThreshold(4)
        c = card(me)
        t.ok(c ~= nil, "a card for a new threshold")
        t.has(c.title:GetText(), "Loot threshold: Epic")
        t.has(c.sub:GetText(), "was Rare")
        w:setLootMethod(MASTER, "Brakk")
        w:advance(9)
        w:setLootMethod(MASTER, "Rax")
        c = card(me)
        t.ok(c ~= nil, "a card when another player hands out the loot")
        t.has(c.sub:GetText(), "Rax hands out the loot")
        w:advance(9)
        me.fire("PARTY_LOOT_METHOD_CHANGED")
        t.ok(card(me) == nil, "nothing changed: no card")
        t.eq(#me.errors, 0)
    end },
    { "joining a group that uses Master Loot is told at once", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "party", { method = MASTER, looter = "Brakk" })
        t.ok(card(me) ~= nil, "a card right after joining")
        t.has(World.chatText(me, 1), "Brakk hands out the loot")
    end },
    { "joining a rolling group, a repeated event or a /reload: no alert", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        me.fire("PARTY_LOOT_METHOD_CHANGED")
        t.lacks(World.chatText(me, 1), "Master Loot", "nothing changed: nothing said")
        local r = w:addClient({ name = "Rax", class = "ROGUE", login = false })
        w:formGroup({ me, b, r }, "party", { method = MASTER, looter = "Brakk" })
        r.fire("PLAYER_LOGIN")
        r.fire("PLAYER_ENTERING_WORLD", false, true) -- a /reload in a Master Loot group
        w:advance(0)
        t.lacks(World.chatText(r, 1), "Master Loot", "a /reload stays quiet")
    end },
    { "the setting turns it off", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { masterLootAlert = false } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:setLootMethod(MASTER, "Brakk")
        t.ok(card(me) == nil, "no card")
        t.lacks(World.chatText(me, 1), "Master Loot", "no chat line")
    end },
    { "an item put up for /roll: the window shows it, the rolls, and who got it", function(w, t)
        local me, b, r = mlGroup(w)
        local sword = item(500, "Master Sword", "a335ee")
        say(w, b, sword .. " /roll")
        local RW = me.ns.RW
        t.ok(RW.current and RW.current.item == sword, "the item takes the window")
        t.has(World.screen(me), "type /roll")
        local rp = me.env.WhoWonThatRollWindow.rollPane
        t.ok(rp.dice:IsShown(), "the dice to roll")
        me.nextRoll = 42
        rp.dice:GetScript("OnClick")(rp.dice)
        t.ok(not rp.dice:IsShown(), "one roll only")
        r.nextRoll = 77
        r.env.RandomRoll(1, 100)
        r.env.RandomRoll(1, 100) -- a second roll does not count
        w:advance(3)
        local d = RW.current
        t.eq(#d.list, 2, "both rolls on the item")
        t.eq(d.players.Rax.roll, 77)
        t.eq(d.players.Monra.roll, 42)
        receives(w, "Rax", sword)
        w:advance(2)
        t.ok(d.celebrated, "the winner is shown")
        t.has(World.screen(me), "Rax got it")
        t.has(World.chatText(me, 1), "went to")
        w:advance(15)
        t.eq(#RW.queue, 0, "the window moves on once it is handed out")
        t.eq(#me.errors, 0)
    end },
    { "/roll 10: the dice and the rolls use that range", function(w, t)
        local me, b, r = mlGroup(w)
        local ring = item(501, "Small Ring", "0070dd")
        say(w, b, "roll 10 for " .. ring)
        local d = me.ns.RW.current
        t.eq(d.rollHigh, 10, "the range from the message")
        r.nextRoll = 55
        r.env.RandomRoll(1, 100) -- not this item's range
        r.env.RandomRoll(1, 10)
        w:advance(2)
        t.eq(#d.list, 1, "only the 1-10 roll counts")
        t.ok(d.players.Rax.roll <= 10)
        local rolled
        me.env.RandomRoll = function(low, high) rolled = { low, high } end
        local rp = me.env.WhoWonThatRollWindow.rollPane
        rp.dice:GetScript("OnClick")(rp.dice)
        t.eq(rolled and rolled[2], 10, "the dice rolls 1-10")
    end },
    { "a replay from chat keeps the /roll range: a 1 of 10 is no critical fail", function(w, t)
        local me, b = mlGroup(w)
        local ring = item(501, "Small Ring", "0070dd")
        say(w, b, "roll 10 for " .. ring)
        me.nextRoll = 1
        me.env.RandomRoll(1, 10)
        w:advance(2)
        receives(w, "Monra", ring)
        w:advance(30)
        me.env.SetItemRef(ring:match("|H(item:[^|]+)|h"), ring, "LeftButton")
        w:advance(3)
        local d = me.ns.RW.current
        t.ok(d and d.replay, "the replay is on screen")
        t.eq(d.players.Monra.rollTop, 10, "the range is kept")
        t.lacks(World.screen(me), "Critical fail")
        t.eq(#me.errors, 0)
    end },
    { "only the master looter or the leader puts items up", function(w, t)
        local me, _, r = mlGroup(w)
        say(w, r, item(502, "Shiny Thing", "0070dd") .. " anyone?")
        t.ok(me.ns.RW.current == nil, "a link from someone else is just chat")
    end },
    { "an item handed out without a roll is shown with who got it", function(w, t)
        local me = mlGroup(w)
        local helm = item(503, "Helm", "a335ee")
        receives(w, "Monra", helm)
        w:advance(1)
        t.has(World.screen(me), "You got it")
        t.has(World.chatText(me, 1), "You got")
    end },
    { "the loot method line goes to the tab the player has open, whatever tab the results use", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", selectedChat = 3, savedVariables = { chatTab = 1 } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ b, me })
        w:setLootMethod(MASTER, "Brakk")
        t.has(table.concat(World.chat(me, 3), " "), "is ON", "in the open tab")
        t.lacks(table.concat(World.chat(me, 1), " "), "is ON", "not in the general tab")
        t.eq(#me.errors, 0)
    end },
    { "the Master Loot word in chat and the card explain it", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ b, me })
        w:setLootMethod(MASTER, "Brakk")
        t.has(table.concat(World.chat(me, 1), " "), "|Haddon:WhoWonThat:masterloot|h", "the word is a link")
        me.env.SetItemRef("addon:WhoWonThat:masterloot", "[Master Loot]", "LeftButton")
        local function tip() return table.concat(me.env.GameTooltip._lines, " ") end
        t.has(tip(), "hands out the loot", "the link explains it")
        me.env.GameTooltip:ClearLines()
        local c = card(me)
        c:GetScript("OnMouseUp")(c, "LeftButton")
        t.has(tip(), "/roll", "the card explains it too")
        t.ok(not c:IsShown(), "and goes away")
    end },
    { "the queue strip on Master Loot items: how many rolled, and your own roll on the icon", function(w, t)
        local me, b, r = mlGroup(w)
        local sword, ring = item(510, "Sword", "a335ee"), item(511, "Ring", "0070dd")
        say(w, b, sword .. " " .. ring .. " /roll")
        local RW = me.ns.RW
        t.eq(#RW.queue, 2, "both items up")
        t.eq(RW.current.item, ring, "the last one put up is on screen")
        -- rolls go to the item put up last (the ring); then the leader puts the sword up again
        say(w, b, sword .. " /roll")
        t.eq(RW.current.item, sword)
        me.nextRoll = 33
        me.env.RandomRoll(1, 100)
        r.nextRoll = 60
        r.env.RandomRoll(1, 100)
        w:advance(2)
        RW.PickDrop(RW.queue[2]) -- look at the ring
        local line
        for _, f in ipairs(me.frames) do
            if f.needMark and f.drop and f.drop.item == sword and f:IsVisible() then line = f end
        end
        t.ok(line ~= nil, "the sword has a line")
        t.eq(line.need:GetText(), "2", "two have rolled")
        t.ok(not line.greed:IsShown(), "no Greed count under Master Loot")
        t.ok(line.mine:IsShown(), "your dice on the icon")
        t.eq(line.mineNum:GetText(), "33", "and your number")
        line:GetScript("OnEnter")(line)
        local tip = table.concat(me.env.GameTooltip._lines, " ")
        t.has(tip, "/roll (2)", "the tooltip lists who rolled")
        t.eq(#me.errors, 0)
    end },
}
