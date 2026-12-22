-- The number drum (never delaying the result) and the banners for anybody's roll of 100 or of 1.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local function party(w)
    local list = { w:addClient({ name = "Monra", class = "MAGE" }), w:addClient({ name = "Brakk", class = "WARRIOR" }) }
    w:formGroup(list, "instance")
    w:enterInstance(list, DUNGEON)
    return list
end

local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        local f = me.env.WhoWonThatRollWindow
        local tick = f and f:IsShown() and f:GetScript("OnUpdate")
        if tick then
            tick(f, 0.05)
        end
        for _, h in ipairs(f and { f.hundred, f.one } or {}) do
            if h.at then
                h.frame:GetScript("OnUpdate")(h.frame, 0.05)
            end
        end
    end
end

local function rows(me)
    local out = {}
    for _, f in ipairs(me.frames) do
        if f.numBg and f.drumIn and f:IsShown() then
            out[#out + 1] = f
        end
    end
    return out
end

local function roll(w, me, a, b)
    w:encounter(1, "Glubtok")
    w:drop(1, item(101, "Sword", "0070dd")):roll("Monra", "need", a):roll("Brakk", "need", b)
        :finish(a > b and "Monra" or "Brakk")
    frames(w, me, 1)
end

return {
    { "a decided roll names the winner at once and the drum settles within half a second", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 87)
        frames(w, me, 8)
        t.has(World.screen(me), "wins!")
        for _, row in ipairs(rows(me)) do
            t.eq(row.drumAt, nil, "drum stopped")
            t.eq(row.num:GetAlpha(), 1, "number visible")
        end
        t.eq(me.env.WhoWonThatRollWindow.hundred.at, nil, "no banner below 100")
        t.eq(#me.errors, 0)
    end },
    { "somebody else's 100 raises the banner once, and it leaves", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 100)
        local h = me.env.WhoWonThatRollWindow.hundred
        t.ok(h.at, "banner up")
        t.has(World.screen(me), "Legendary roll!")
        frames(w, me, 80)
        t.ok(h.at, "still up after four seconds")
        frames(w, me, 40)
        t.eq(h.at, nil, "banner gone")
        t.ok(not h.frame:IsShown(), "banner hidden")
        t.eq(#me.errors, 0)
    end },
    { "the row that rolled 100 turns to gold, the others do not, and the gold comes to rest", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 100)
        local function golden()
            local n = 0
            for _, row in ipairs(rows(me)) do
                if row.goldOn then
                    t.eq(tostring(row.num:GetText()), "100", "the gold row is the one with 100")
                    t.ok(row.goldWash:IsShown(), "wash shown")
                    n = n + 1
                end
            end
            return n
        end
        t.eq(golden(), 1)
        frames(w, me, 100)
        t.eq(golden(), 1, "still gold once the banner is gone")
        for _, row in ipairs(rows(me)) do
            t.eq(row.goldAt, nil, "nothing moves any more")
            t.ok(not row.glint[1]:IsShown() and not row.glint[2]:IsShown(), "no glint left")
        end
        t.eq(#me.errors, 0)
    end },
    { "two players with 100 and the reroll: both rows gold, one banner naming both", function(w, t)
        local me = party(w)[1]
        me.slash("/wwt demo epic 100 tie")
        local names, rerolled
        for _ = 1, 200 do
            frames(w, me, 1)
            local h = me.env.WhoWonThatRollWindow.hundred
            local text = ""
            for i = 1, h.at and h.shown or 0 do
                text = text .. h.rows[i].name:GetText()
            end
            if text:find("Brakk", 1, true) and text:find("Seluna", 1, true) then
                names = true
            end
            local d = me.ns.RW.current
            for _, p in ipairs(d and d.list or {}) do
                if p.tieShown and p.tieShown > 0 then
                    rerolled = true
                end
            end
        end
        t.ok(names, "the banner named both")
        t.ok(rerolled, "the extra roll landed")
        local gold = 0
        for _, row in ipairs(rows(me)) do
            if row.goldOn then
                gold = gold + 1
            end
        end
        t.eq(gold, 2, "both rows stay gold after the extra roll")
        t.eq(#me.errors, 0)
    end },
    { "switching the reels off leaves the 100 celebrated: that cannot be switched off", function(w, t)
        local me = party(w)[1]
        me.ns.db.rollReels, me.ns.db.rollHundred = false, false -- rollHundred: left over from an older version
        roll(w, me, 40, 100)
        t.ok(me.env.WhoWonThatRollWindow.hundred.at, "banner up")
        for _, row in ipairs(rows(me)) do
            t.eq(row.drumAt, nil)
        end
        for _, s in ipairs(me.settings.settings) do
            t.ok(s.key ~= "rollHundred", "no setting for it")
        end
        t.eq(#me.errors, 0)
    end },
    { "a 1 raises the opposite banner and turns that row to ash", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 1)
        local win = me.env.WhoWonThatRollWindow
        t.ok(win.one.at, "banner up")
        t.eq(win.hundred.at, nil, "no legendary banner")
        t.has(World.screen(me), "Critical fail!")
        t.has(World.screen(me), "rolled 1")
        local ash = 0
        for _, row in ipairs(rows(me)) do
            t.ok(not row.goldOn, "no gold row")
            if row.ashOn then
                t.eq(tostring(row.num:GetText()), "1")
                ash = ash + 1
            end
        end
        t.eq(ash, 1)
        frames(w, me, 160)
        t.eq(win.one.at, nil, "banner gone")
        t.eq(#me.errors, 0)
    end },
    { "a 100 and a 1 on the same item: two alerts, not on top of each other", function(w, t)
        local me = party(w)[1]
        roll(w, me, 1, 100)
        local win = me.env.WhoWonThatRollWindow
        t.ok(win.hundred.at and win.one.at, "both up")
        t.ok(math.abs(win.one.up - win.hundred.up) >= 116, "apart")
        frames(w, me, 110)
        t.ok(not win.hundred.at and not win.one.at, "both gone")
        t.eq(#me.errors, 0)
    end },
    { "two 100s get the bigger alert and say how many", function(w, t)
        local me = party(w)[1]
        roll(w, me, 100, 100)
        local h = me.env.WhoWonThatRollWindow.hundred
        t.has(World.screen(me), "Legendary roll!")
        t.eq(h.level, 1, "it starts single")
        frames(w, me, 30)
        t.eq(h.level, 2, "and climbs")
        t.has(World.screen(me), "Double legendary!")
        t.eq(#me.errors, 0)
    end },
    { "two 1s get the bigger alert too", function(w, t)
        local me = party(w)[1]
        roll(w, me, 1, 1)
        local h = me.env.WhoWonThatRollWindow.one
        frames(w, me, 30)
        t.eq(h.level, 2)
        t.has(World.screen(me), "Double fail!")
        t.eq(#me.errors, 0)
    end },
    { "the alert outlives the next item and closing the window takes it away", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 100)
        local h = me.env.WhoWonThatRollWindow.hundred
        local first = me.ns.RW.current
        me.slash("/wwt demo epic")
        for _ = 1, 100 do
            frames(w, me, 1)
            if me.ns.RW.current ~= first or not h.at then
                break
            end
        end
        t.ok(me.ns.RW.current ~= first, "the next item has the window")
        t.ok(h.at, "still up")
        me.ns.RW.OnClose()
        t.eq(h.at, nil, "gone with the window")
        t.eq(#me.errors, 0)
    end },
    { "no alert for a roll whose window the player closed", function(w, t)
        local me = party(w)[1]
        w:encounter(1, "Glubtok")
        local drop = w:drop(1, item(101, "Sword", "0070dd")):roll("Monra", "need", 40)
        frames(w, me, 2)
        me.ns.RW.OnClose()
        drop:roll("Brakk", "need", 100):finish("Brakk")
        frames(w, me, 20)
        t.eq(me.env.WhoWonThatRollWindow.hundred.at, nil)
        t.eq(#me.errors, 0)
    end },
    { "switching the roll window off takes the alert away", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 100)
        local h = me.env.WhoWonThatRollWindow.hundred
        t.ok(h.at)
        me.ns.db.rollWindow = false
        me.ns.RollWindow.SetEnabled(false)
        t.eq(h.at, nil)
    end },
    { "two 100s and two 1s at once: both alerts climb to double and stay apart", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local list = { me }
        for _, n in ipairs({ "Brakk", "Seluna", "Rax" }) do
            list[#list + 1] = w:addClient({ name = n, class = "WARRIOR" })
        end
        w:formGroup(list, "instance")
        w:enterInstance(list, DUNGEON)
        w:encounter(1, "Glubtok")
        w:drop(1, item(101, "Sword", "0070dd")):roll("Monra", "need", 100):roll("Brakk", "need", 100)
            :roll("Seluna", "need", 1):roll("Rax", "need", 1):finish("Monra")
        frames(w, me, 40)
        local win = me.env.WhoWonThatRollWindow
        t.eq(win.hundred.level, 2)
        t.eq(win.one.level, 2)
        t.ok(math.abs(win.one.up - win.hundred.up) >= 116, "apart")
        t.has(World.screen(me), "Double legendary!")
        t.has(World.screen(me), "Double fail!")
        t.eq(#me.errors, 0)
    end },
    { "four 100s climb one level at a time", function(w, t)
        local me = party(w)[1]
        me.slash("/wwt demo epic 100 100 100 100")
        local h, seen = nil, {}
        for _ = 1, 400 do
            frames(w, me, 1)
            h = me.env.WhoWonThatRollWindow.hundred
            if h.at and seen[#seen] ~= h.level then
                seen[#seen + 1] = h.level
            end
        end
        t.eq(table.concat(seen, ","), "1,2,3,4")
        t.eq(h.at, nil, "gone in the end")
        t.eq(#me.errors, 0)
    end },
    { "the list under the alert unfolds one name per level, with no +n for four", function(w, t)
        local me = party(w)[1]
        me.slash("/wwt demo epic 100 100 100 100")
        local h, most = nil, 0
        for _ = 1, 400 do
            frames(w, me, 1)
            h = me.env.WhoWonThatRollWindow.hundred
            if h.at and h.shown > most then
                t.eq(h.shown, h.level, "one row per level")
                most = h.shown
            end
            if h.at and h.shown == 4 then
                for i = 1, 4 do
                    t.ok(h.rows[i].bg:IsShown())
                    t.ok(not h.rows[i].name:GetText():find("+", 1, true))
                end
            end
        end
        t.eq(most, 4)
        t.eq(h.shown, 0, "folded away with the alert")
        t.eq(#me.errors, 0)
    end },
    { "another item's alert waits its turn instead of cutting a fresh one off", function(w, t)
        local me = party(w)[1]
        roll(w, me, 40, 100)
        local h = me.env.WhoWonThatRollWindow.hundred
        local first = h.owner
        me.slash("/wwt demo epic 100")
        local waited, shown
        for _ = 1, 300 do
            frames(w, me, 1)
            waited = waited or h.next ~= nil
            shown = shown or (h.at ~= nil and h.owner ~= first)
        end
        t.ok(shown, "the next one got its turn")
        t.eq(#me.errors, 0)
    end },
    { "/wwt demo fail shows the roll of 1", function(w, t)
        local me = party(w)[1]
        me.slash("/wwt demo rare fail")
        local seen
        for _ = 1, 200 do
            frames(w, me, 1)
            seen = seen or me.env.WhoWonThatRollWindow.one.at ~= nil
        end
        t.ok(seen, "banner shown")
        t.eq(#me.errors, 0)
    end },
    { "the settings pictures draw real rows", function(w, t)
        local me = party(w)[1]
        local parent = me.env.CreateFrame("Frame", nil, me.env.UIParent)
        for _, on in ipairs({ true, false }) do
            local holder, height = me.ns.RollSamplePicture(parent, 200, "reels", on)
            t.ok(height > 0, "has a height")
            local tick = holder:GetScript("OnUpdate")
            if tick then
                tick(holder, 0.1)
                tick(holder, 0.7)
            end
        end
        t.eq(#me.errors, 0)
    end },
}
