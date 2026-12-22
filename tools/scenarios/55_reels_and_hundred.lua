-- The number drum (never delaying the result) and the banner for anybody's roll of 100.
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
        frames(w, me, 100)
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
            local text = h.at and h.sub:GetText() or ""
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
    { "both effects can be switched off", function(w, t)
        local me = party(w)[1]
        me.ns.db.rollReels, me.ns.db.rollHundred = false, false
        roll(w, me, 40, 100)
        t.eq(me.env.WhoWonThatRollWindow.hundred.at, nil)
        for _, row in ipairs(rows(me)) do
            t.eq(row.drumAt, nil)
            t.ok(not row.goldOn, "no gold row")
            t.eq(row.num:GetAlpha(), 1)
        end
        t.eq(#me.errors, 0)
    end },
    { "the settings pictures draw real rows", function(w, t)
        local me = party(w)[1]
        local parent = me.env.CreateFrame("Frame", nil, me.env.UIParent)
        for _, kind in ipairs({ "reels", "hundred" }) do
            for _, on in ipairs({ true, false }) do
                local holder, height = me.ns.RollSamplePicture(parent, 200, kind, on)
                t.ok(height > 0, kind .. " has a height")
                local tick = holder:GetScript("OnUpdate")
                if tick then
                    tick(holder, 0.1)
                    tick(holder, 0.7)
                end
            end
        end
        t.eq(#me.errors, 0)
    end },
}
