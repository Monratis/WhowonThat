-- /wwt test plays every window one after the other: the roll buttons (with an auto roll), a roll you win in the
-- roll window and its toast (with two more items rolled at once, listed in the queue strip), the end-of-dungeon
-- pop-up, then its summary window.
local World = require("world")

local function solo(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    w:advance(0.1)
    return me
end

local function shown(me, name)
    local f = me.env[name]
    return f ~= nil and f:IsVisible()
end

-- advances time and runs the OnUpdate of the addon's animated frames, the way the game draws frames
local function frames(w, me, seconds)
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do
        w:advance(0.05)
        for _, name in ipairs({ "WhoWonThatRollWindow", "WhoWonThatLootToast", "WhoWonThatRollButtons" }) do
            local f = me.env[name]
            local tick = f and f:IsShown() and f:GetScript("OnUpdate")
            if tick then tick(f, 0.05) end
        end
    end
end

local function demoButton(me, rollType, id)
    for _, f in ipairs(me.frames) do
        if f.def and f.def.type == rollType and f.entry and f.entry.id == id then return f end
    end
end

return {
    { "the whole show plays every variant in order without errors", function(w, t)
        local me = solo(w)
        me.slash("/wwt test")
        t.has(World.chatText(me, 1), "TEST finished")
        t.ok(shown(me, "WhoWonThatRollButtons"), "the roll buttons come first")
        t.has(World.screen(me), "Blackened Defias Armor")
        frames(w, me, 3)
        t.ok(shown(me, "WhoWonThatRollWindow"), "then the roll window")
        t.has(World.screen(me), "Ruined Pelt")
        local seen = {}
        for _ = 1, 140 do
            frames(w, me, 1)
            local screen = World.screen(me)
            if screen:find("Legendary roll!", 1, true) then seen.hundred = true end
            if screen:find("Thunderfury", 1, true) then seen.legendary = true end
            local d = me.ns.RW.current
            if d and d.allPassed then seen.passed = true end
            if d and d.master then seen.master = true end
            for _, p in ipairs(d and d.list or {}) do
                if p.tieRolls then seen.tie = true end
            end
            local strip = 0
            for _, f in ipairs(me.frames) do
                if f.needMark and f.drop and f:IsVisible() then strip = strip + 1 end
            end
            if strip == 3 then seen.queue = true end
            if shown(me, "WhoWonThatLootToast") then seen.toast = true end
        end
        for _, key in ipairs({ "hundred", "legendary", "passed", "master", "tie", "queue", "toast" }) do
            t.ok(seen[key], key .. " was shown")
        end
        t.ok(me.ns.summaryBtn and me.ns.summaryBtn:IsVisible() or me.ns.summaryFrame and me.ns.summaryFrame:IsVisible(),
            "then the pop-up")
        frames(w, me, 8)
        t.ok(me.ns.summaryFrame and me.ns.summaryFrame:IsVisible(), "then the summary window")
        t.eq(#me.errors, 0)
    end },

    { "closing the window stops the show", function(w, t)
        local me = solo(w)
        me.slash("/wwt demo epic")
        frames(w, me, 3)
        me.ns.RW.OnClose()
        frames(w, me, 30)
        t.ok(not shown(me, "WhoWonThatRollWindow"), "the window stays closed")
        t.eq(#me.errors, 0)
    end },

    { "the demo's auto roll counts down and picks Greed, nothing is rolled", function(w, t)
        local me = solo(w)
        me.slash("/wwt test")
        frames(w, me, 5.5) -- picked at 5 s, the row shows it for a moment
        t.has(World.screen(me), "Greed")
        t.eq(#me.rolledOn, 0)
        frames(w, me, 10)
        t.ok(not shown(me, "WhoWonThatRollButtons"), "the demo rows leave when their time is up")
    end },

    { "clicking a demo button shows the pick without rolling", function(w, t)
        local me = solo(w)
        me.slash("/wwt test")
        local need = demoButton(me, 1, -1)
        t.ok(need ~= nil, "a Need button on the demo row")
        need:GetScript("OnClick")(need)
        t.eq(#me.rolledOn, 0)
        t.ok(need.entry.chosenAt ~= nil, "the row shows the pick")
    end },

    { "a second /wwt test drops the first one's steps", function(w, t)
        local me = solo(w)
        me.slash("/wwt test")
        frames(w, me, 140)
        me.ns.summaryBtn:Hide()
        me.slash("/wwt test")
        frames(w, me, 8) -- the first show's window step falls here and is dropped
        t.ok(not (me.ns.summaryFrame and me.ns.summaryFrame:IsVisible()), "no summary window from the old show")
        t.eq(#me.errors, 0)
    end },
}
