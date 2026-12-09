-- Many copies of the addon in one raid: every drop is announced once, two copies of one item are each announced,
-- and the addon channel stays within reason.
local World = require("world")
local item = World.item

local CLASSES = { "WARRIOR", "MAGE", "PRIEST", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN" }

local function raid(w, n)
    local list = {}
    for i = 1, n do
        list[i] = w:addClient({ name = "Raider" .. i, class = CLASSES[i % #CLASSES + 1],
            savedVariables = { announce = "all" } })
    end
    w:formGroup(list, "raid")
    w:advance(10) -- the version messages of joining are over
    w:encounter(663, "Lucifron")
    return list
end

local function linesAbout(w, name)
    local n = 0
    for _, m in ipairs(w.chatLog or {}) do
        if m.text:find("[" .. name .. "]", 1, true) then n = n + 1 end
    end
    return n
end

local function addonCount(list)
    local n = 0
    for _, c in ipairs(list) do n = n + #c.addonMessages end
    return n
end

return {
    { "15 copies in a raid: each drop is announced once, a doubled item twice", function(w, t)
        local list = raid(w, 15)
        local before = addonCount(list)
        local names = { "Helm of Wrath", "Choker of Enlightenment", "Robe of Volatile Power", "Felheart Gloves",
            "Helm of Wrath" } -- the last one: a second copy of the first
        local drops = {}
        for k, name in ipairs(names) do
            local id = name == "Helm of Wrath" and 16963 or (16900 + k)
            drops[k] = w:drop(663, item(id, name, "a335ee"))
        end
        for k, d in ipairs(drops) do
            for i = 1, 15 do
                d:roll("Raider" .. i, (i + k) % 4 == 0 and "pass" or "need", (i * 13 + k * 7) % 100 + 1)
            end
        end
        for k, d in ipairs(drops) do
            d:finish("Raider" .. k)
        end
        w:advance(40)
        t.eq(linesAbout(w, "Choker of Enlightenment"), 1, "one line for one drop")
        t.eq(linesAbout(w, "Robe of Volatile Power"), 1)
        t.eq(linesAbout(w, "Felheart Gloves"), 1)
        t.eq(linesAbout(w, "Helm of Wrath"), 2, "two copies: two lines")
        local traffic = addonCount(list) - before
        t.ok(traffic <= 5 * 3, "the addon channel stays quiet (" .. traffic .. " messages for 5 drops)")
        for _, c in ipairs(list) do t.eq(#c.errors, 0) end
    end },

    { "Master Loot in a raid: a joke /roll 1000 first does not shut out everyone's /roll", function(w, t)
        local list = {}
        for i = 1, 6 do
            list[i] = w:addClient({ name = "Raider" .. i, class = CLASSES[i % #CLASSES + 1] })
        end
        w:formGroup(list, "raid", { method = 2, looter = "Raider1" })
        w:advance(8)
        local me = list[2]
        w:deliverChat(list[1], { channel = "RAID", text = "roll for " .. item(16800, "Onslaught Girdle", "a335ee") })
        w:advance(0.5)
        local d = me.ns.RW.current
        t.ok(d ~= nil and d.mlRoll, "the item is up")
        list[3].nextRoll = 999
        list[3].env.RandomRoll(1, 1000) -- the joke comes first
        w:advance(0.3)
        for i = 4, 6 do
            list[i].nextRoll = 10 * i
            list[i].env.RandomRoll(1, 100)
            w:advance(0.3)
        end
        t.eq(d.rollHigh, 100, "the range most players roll in")
        t.eq(#d.list, 3, "the three real rolls count")
        t.eq(d.players.Raider3, nil, "the joke roll is not on the item")
        t.eq(d.players.Raider6.roll, 60)
        for _, c in ipairs(list) do t.eq(#c.errors, 0) end
    end },

    { "Master Loot in a raid: an assistant calling for a roll puts the item up, other links of theirs stay chat", function(w, t)
        local list = {}
        for i = 1, 5 do
            list[i] = w:addClient({ name = "Raider" .. i, class = CLASSES[i % #CLASSES + 1] })
        end
        w:formGroup(list, "raid", { method = 2, looter = "Raider1" })
        for _, c in ipairs(list) do c.group.assistants = { Raider2 = true } end
        w:advance(8)
        local me = list[4]
        local RW = me.ns.RW
        -- an assistant just linking an item: no roll
        w:deliverChat(list[2], { channel = "RAID", text = "who has " .. item(16801, "Arcanist Belt", "a335ee") .. "?" })
        w:advance(0.5)
        t.ok(RW.current == nil, "a plain link from an assistant is just chat")
        -- an ordinary member asking for a roll: no roll either
        w:deliverChat(list[3], { channel = "RAID", text = "roll " .. item(16802, "Arcanist Bindings", "a335ee") })
        w:advance(0.5)
        t.ok(RW.current == nil, "a member who is not an assistant cannot put items up")
        -- the assistant calls the roll
        w:deliverChat(list[2], { channel = "RAID", text = item(16803, "Arcanist Boots", "a335ee") .. " /roll" })
        w:advance(0.5)
        t.ok(RW.current ~= nil and RW.current.mlRoll, "the assistant's roll call puts the item up")
        t.has(World.screen(me), "Arcanist Boots")
        list[5].nextRoll = 64
        list[5].env.RandomRoll(1, 100)
        w:advance(0.5)
        t.eq(RW.current.players.Raider5 and RW.current.players.Raider5.roll, 64, "the /roll lands on it")
        -- a raid warning from the assistant is a roll call even without the word
        me.fire("CHAT_MSG_RAID_WARNING", item(16804, "Arcanist Crown", "a335ee"), "Raider2-" .. list[2].realm:gsub("%s", ""))
        w:advance(0.5)
        t.ok(RW.current and RW.current.item:find("Arcanist Crown", 1, true), "a raid warning puts the item up")
        for _, c in ipairs(list) do t.eq(#c.errors, 0) end
    end },
}
