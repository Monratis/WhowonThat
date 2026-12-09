-- A full 40-player raid: a loot-heavy boss, the bursts of events a raid sends, and the addon traffic of many copies.
local World = require("world")
local item = World.item

local CLASSES = { "WARRIOR", "MAGE", "PRIEST", "ROGUE", "DRUID", "HUNTER", "WARLOCK", "PALADIN" }

-- Our player in a raid of 40 (only ours runs the addon), inside a raid instance.
local function raid(w)
    local me = w:addClient({ name = "Ren", class = "SHAMAN" })
    local members = {}
    for i = 1, 39 do
        members[i] = { name = "Raider" .. i, class = CLASSES[i % #CLASSES + 1] }
    end
    me.group = { members = members, raid = true, list = { me }, leader = "Ren" }
    me.instance = { name = "Molten Core", id = 409, type = "raid", mapID = 409 }
    me.fire("PLAYER_ENTERING_WORLD", false, false)
    me.fire("GROUP_ROSTER_UPDATE")
    w:advance(1)
    return me, members
end

-- advances time and runs the roll buttons' OnUpdate, the way the game draws frames
local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        local f = me.env.WhoWonThatRollButtons
        local tick = f and f:IsShown() and f:GetScript("OnUpdate")
        if tick then tick(f, 0.05) end
    end
end

-- roll IDs of the roll button rows on screen
local function rowIDs(me)
    local ids = {}
    for _, f in ipairs(me.frames) do
        if f.buttons and f:IsVisible() and f.buttons[1].entry then
            ids[#ids + 1] = f.buttons[1].entry.id
        end
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

local function needButton(me, id)
    for _, f in ipairs(me.frames) do
        if f.def and f.def.type == 1 and f.entry and f.entry.id == id and f:IsVisible() then return f end
    end
end

local function versionsSent(c, from)
    local n = 0
    for i = from or 1, #c.addonMessages do
        if c.addonMessages[i].text:find("^V:") then
            n = n + 1
        end
    end
    return n
end

return {
    { "a loot-heavy raid boss: every drop rolls, nothing breaks, other players' loot lines stay in chat", function(w, t)
        local me = raid(w)
        w:encounter(663, "Lucifron")
        local drops = {}
        for k = 1, 8 do
            drops[k] = w:drop(663, item(16800 + k, "Raid Epic " .. k, "a335ee"))
        end
        for k = 1, 8 do
            for i = 1, 39 do
                drops[k]:roll("Raider" .. i, i % 3 == 0 and "pass" or "need", (i * 7 + k) % 100 + 1)
            end
            drops[k]:roll("Ren", "greed", 50)
        end
        -- the rest of the raid keeps looting trash meanwhile
        for i = 1, 200 do
            local text = string.format(me.env.LOOT_ITEM, "Raider" .. (i % 39 + 1), item(5000 + i, "Trash " .. i))
            local hidden = me.chatHidden("CHAT_MSG_LOOT", me.env.ChatFrame1, text)
            t.ok(not hidden, "another player's loot line is not hidden")
            me.fire("CHAT_MSG_LOOT", text)
        end
        for k = 1, 8 do
            drops[k]:finish("Raider" .. k)
        end
        w:advance(60)
        t.eq(#me.errors, 0)
        local screen = World.screen(me)
        t.has(screen, "Raid Epic")
        -- the game's own roll lines went into the window, not the chat
        for _, line in ipairs(World.rawLines(me, 1)) do
            t.lacks(line, "has selected Need")
        end
    end },

    { "a burst of raid roster events is read once at once and once after it, and a late joiner still counts", function(w, t)
        local me, members = raid(w)
        t.ok(me.ns.summaryRun ~= nil, "the raid is a run")
        local calls = 0
        local unitExists = me.env.UnitExists
        me.env.UnitExists = function(...)
            calls = calls + 1
            return unitExists(...)
        end
        w:advance(2)
        calls = 0
        for i = 1, 60 do
            if i == 30 then
                members[39] = { name = "Latecomer", class = "MAGE" }
            end
            me.fire("GROUP_ROSTER_UPDATE")
        end
        t.ok(calls < 60 * 41, "the burst is not read 60 times over (" .. calls .. " unit checks)")
        w:advance(2)
        t.ok(me.ns.summaryRun.roster["Latecomer"] ~= nil, "the player who joined during the burst is in the roster")
        t.eq(#me.errors, 0)
    end },

    { "an older copy in a raid hears about the newer version from one member, not from all of them", function(w, t)
        local old = w:addClient({ name = "Oldie", class = "MAGE", toc = { Version = "1.0.0" } })
        local newer = {}
        for i = 1, 6 do
            newer[i] = w:addClient({ name = "Newer" .. i, class = "PRIEST", toc = { Version = "9.9.9" } })
        end
        local all = { old }
        for _, c in ipairs(newer) do all[#all + 1] = c end
        w:formGroup(all, "raid")
        w:advance(70) -- everyone said their version on joining; the 60 second limit is over
        t.has(World.chatText(old, 1), "A newer version (9.9.9)")
        local marks = {}
        for i, c in ipairs(newer) do marks[i] = #c.addonMessages + 1 end
        w:deliverAddon(old, { prefix = "WWT", text = "V:1.0.0", channel = "RAID" }) -- the old copy speaks again
        w:advance(10)
        local replies = 0
        for i, c in ipairs(newer) do replies = replies + versionsSent(c, marks[i]) end
        t.eq(replies, 1, "one reply for the whole raid")
        for _, c in ipairs(all) do t.eq(#c.errors, 0) end
    end },

    { "more rolls than rows at once: the rest wait as +N and each takes the next free row, none is lost", function(w, t)
        local me = raid(w)
        w:advance(0.1)
        t.ok(me.closedEvents.START_LOOT_ROLL, "the game's popups are closed: the buttons are the only way to roll")
        for id = 1, 11 do
            me.startRoll(id, item(17000 + id, "Raid Drop " .. id, "0070dd"), id == 10 and 2 or 60)
        end
        t.eq(rowIDs(me), "1,2,3,4,5,6,7,8", "eight rows on screen")
        local more = me.env.WhoWonThatRollButtons.more
        t.eq(World.plain(more:GetText()), "+3", "three rolls waiting")
        me.endRoll(11) -- a waiting roll that ends (everyone passed) just leaves the line
        t.eq(World.plain(more:GetText()), "+2")
        frames(w, me, 50) -- roll 10 runs out while it waits
        local need = needButton(me, 1)
        need:GetScript("OnClick")(need)
        t.eq(me.rolledOn[1] and me.rolledOn[1].id, 1)
        frames(w, me, 30)
        t.eq(rowIDs(me), "2,3,4,5,6,7,8,9", "roll 9 took the free row")
        t.eq(World.plain(more:GetText()), "", "nothing waits: roll 10 ran out")
        me.endRoll(2)
        frames(w, me, 2)
        t.eq(rowIDs(me), "3,4,5,6,7,8,9", "roll 10 ran out while waiting and is not shown")
        need = needButton(me, 9)
        need:GetScript("OnClick")(need)
        t.eq(me.rolledOn[2] and me.rolledOn[2].id, 9, "the roll that waited can be rolled on")
        t.eq(#me.errors, 0)
    end },

    { "a long raid fills the summary: the newest boss loot still gets in, trash greens make room", function(w, t)
        local me = raid(w)
        local run = me.ns.summaryRun
        local function win(key, link)
            me.ns.RecordWin({ itemHyperlink = link, winner = { playerName = "Raider1-Testrealm", playerClass = "WARRIOR",
                state = 0, roll = 50 } }, 1, key)
        end
        for k = 1, 200 do
            win(k, item(20000 + k, "Trash Green " .. k, "1eff00"))
        end
        t.eq(#run.drops, 200, "the list is full")
        win(201, item(19019, "Final Boss Epic", "a335ee"))
        t.eq(#run.drops, 200, "still bounded")
        t.eq(run.drops[#run.drops].item:match("%[(.-)%]"), "Final Boss Epic", "the boss epic is in")
        t.eq(run.drops[1].item:match("%[(.-)%]"), "Trash Green 2", "the oldest green made room")
        win(202, item(3000, "Grey Junk", "9d9d9d"))
        t.eq(run.drops[#run.drops].item:match("%[(.-)%]"), "Final Boss Epic", "a grey item does not push out a green")
        t.eq(#me.errors, 0)
    end },
}
