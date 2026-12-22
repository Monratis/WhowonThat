-- The setup guide: shown once to a brand new player (nothing saved yet), never sprung on a player who updates, and
-- remembered as done only once it was really shown and closed.
local World = require("world")

local DELAY = 4 -- seconds after login before it opens

local function guide(c)
    return c.env.WhoWonThatSetup
end

local function open(c)
    local f = guide(c)
    return f ~= nil and f:IsVisible()
end

-- the button (or tile) in the guide showing this text
local function find(frame, text)
    for _, ch in ipairs(frame._children) do
        if ch._kind ~= "FontString" and ch._kind ~= "Texture" then
            local label = ch._text
            for _, fs in ipairs(ch._children) do
                if fs._kind == "FontString" and fs._text ~= "" then label = label .. fs._text end
            end
            if World.plain(label) == text and ch:IsVisible() then return ch end
            local found = find(ch, text)
            if found then return found end
        end
    end
end

local function click(c, text)
    local b = find(guide(c), text)
    assert(b, "no visible button: " .. text)
    b:GetScript("OnClick")(b, "LeftButton")
end

local function newPlayer(w, spec)
    spec = spec or {}
    spec.name, spec.class = spec.name or "Monra", spec.class or "MAGE"
    spec.savedVariables = false
    return w:addClient(spec)
end

return {
    { "a brand new player gets the guide a moment after login", function(w, t)
        local c = newPlayer(w)
        t.eq(c.ns.db.setupDone, false)
        w:advance(DELAY - 1)
        t.ok(not open(c), "not right at login")
        w:advance(2)
        t.ok(open(c), "open after the delay")
        t.has(World.screen(c), "Welcome to Monra - Who Won That!")
        t.has(World.screen(c), "Step 1 of 8")
        t.eq(#c.errors, 0)
    end },

    { "a player updating from an older version is not interrupted", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { announce = "all", hintSeen = true, windowHintSeen = true } })
        t.eq(c.ns.db.setupDone, true)
        t.eq(c.ns.db.hintSeen, nil, "the old first-run flag is cleaned up")
        w:advance(DELAY + 2)
        t.ok(not open(c), "no guide")
    end },

    { "a /reload before it opened keeps it pending", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY - 2)
        local saved, char = c.reload()
        t.eq(char.setupDone, false)
        local again = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved, charVariables = char })
        w:advance(DELAY + 1)
        t.ok(open(again), "shown after the reload")
    end },

    { "a /reload while it is open keeps it pending", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        t.ok(open(c))
        local _, char = c.reload()
        guide(c):Hide() -- the UI going away
        t.eq(char.setupDone, false)
    end },

    { "closing it in any way marks it done, and that survives a reload", function(w, t)
        for _, how in ipairs({ "Skip", "X" }) do
            local c = newPlayer(w, { name = "P" .. how })
            w:advance(DELAY + 1)
            if how == "Skip" then
                click(c, "Skip")
            else
                guide(c):Hide() -- the X and Escape hide the frame
            end
            t.ok(not open(c), how .. " closes it")
            t.eq(c.ns.db.setupDone, true, how)
            t.eq(c.ns.db.windowHintSeen, true, how)
            local saved, char = c.reload()
            local again = w:addClient({ name = "P" .. how, class = "MAGE", savedVariables = saved, charVariables = char })
            w:advance(DELAY + 2)
            t.ok(not open(again), how .. ": not again after a reload")
        end
    end },

    { "Next walks the steps, Finish closes it on the last one", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        for n = 2, 8 do
            click(c, "Next >")
            t.has(World.screen(c), "Step " .. n .. " of 8")
        end
        t.has(World.screen(c), "All set!")
        click(c, "Finish")
        t.ok(not open(c))
        t.eq(c.ns.db.setupDone, true)
        t.eq(#c.errors, 0)
    end },

    { "the roll window step plays a sample roll", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        local demos = 0
        local demo = c.ns.RollWindow.Demo
        c.ns.RollWindow.Demo = function(...) demos = demos + 1; return demo(...) end
        click(c, "Next >")
        w:advance(1)
        t.has(World.screen(c), "Show the roll window")
        t.eq(demos, 1)
        click(c, "Next >")
        click(c, "< Back")
        t.eq(demos, 2, "again when coming back to it")
        t.eq(#c.errors, 0)
    end },

    { "a choice in the guide is saved and does what the panel does", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        click(c, "5") -- the step bar: Group chat
        t.has(World.screen(c), "Group chat")
        click(c, "All results")
        t.eq(c.ns.db.announce, "all")
        click(c, "Winner only")
        t.eq(c.ns.db.detail, "winner")
        t.lacks(World.screen(c), "Seluna", "the sample line follows the detail")
        click(c, "1")
        click(c, "Deutsch")
        t.eq(c.ns.db.language, "deDE")
        t.has(World.screen(c), "Willkommen bei Monra - Who Won That!")
        t.eq(#c.errors, 0)
    end },

    { "in combat at login it waits until combat ends", function(w, t)
        local c = newPlayer(w)
        c.combat = true
        w:advance(DELAY * 3)
        t.ok(not open(c), "not during combat")
        c.combat = false
        w:advance(DELAY + 1)
        t.ok(open(c), "after combat")
    end },

    { "/wwt setup opens it again for a player who is done", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE" })
        c.slash("/wwt setup")
        t.ok(open(c))
        t.has(World.screen(c), "Step 1 of 8")
    end },
    { "the roll buttons step shows the buttons as they will look", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        click(c, "3")
        local function letters() return ((World.screen(c) .. "\n"):find("%[Button%] N\n")) ~= nil end
        t.ok(not letters(), "dice and coin by default")
        click(c, "Letters N / G instead of Need / Greed icons")
        t.eq(c.ns.db.letterIcons, true)
        t.ok(letters(), "the sample buttons show N")
        t.has(World.screen(c), "Auto roll in 20 s", "auto Greed below 1 gold is on from the start")
        click(c, "Auto Greed on junk (materials, gems, much lower item level)")
        t.has(World.screen(c), "Auto roll in 20 s: Greed", "the default delay")
        t.ok((World.screen(c) .. "\n"):find("%[Button%][^\n]-%f[%d]20%f[%D]"), "20 on the Greed button")
        w:advance(3.5)
        t.has(World.screen(c), "Auto roll in 17 s: Greed", "it counts down in the preview")
        t.ok((World.screen(c) .. "\n"):find("%[Button%][^\n]-%f[%d]17%f[%D]"), "17 on the Greed button")
        w:advance(17)
        t.has(World.screen(c), "Auto roll in 20 s: Greed", "and starts again from the top")
        click(c, "10 s")
        t.eq(c.ns.db.autoDelay, 10)
        w:advance(1)
        t.ok(World.screen(c):find("Auto roll in %d+ s: Greed") and not World.screen(c):find("Auto roll in 1[1-9] s"),
            "the preview follows the new delay")
        t.eq(#c.errors, 0)
    end },

    { "the group chat step shows the line the group would read", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        click(c, "5")
        t.has(World.screen(c), "Nothing is sent to other players.")
        click(c, "All results")
        local screen = World.screen(c)
        t.has(screen, "[Party] Monra: <Who Won That> [Lionheart Helm] - won by")
        t.has(screen, "Brakk:74")
        t.has(screen, "Morv", "passes are named with Everyone's rolls")
        click(c, "Winner only")
        t.lacks(World.screen(c), "Morv")
        t.eq(#c.errors, 0)
    end },

    { "the summary step opens a sample summary next to the guide, closed with the step", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        click(c, "6")
        local fr = c.ns.summaryFrame
        t.ok(fr and fr:IsVisible(), "sample summary open")
        t.eq(c.ns.summaryShowing.id, "sample")
        click(c, "Off")
        t.ok(not fr:IsVisible(), "Off hides it")
        click(c, "Everyone")
        t.ok(fr:IsVisible())
        click(c, "Next >")
        t.ok(not fr:IsVisible(), "leaving the step closes it")
        t.ok(c.ns.summaryLast == nil, "the sample is not the last dungeon")
        t.eq(#c.errors, 0)
    end },

    { "the addons step recommends Pawn and GearQuest when they are missing", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        click(c, "7")
        local screen = World.screen(c)
        t.has(screen, "Recommended")
        t.has(screen, "Pawn")
        t.has(screen, "GearQuest Forever")
        t.has(screen, "CurseForge")
        t.eq(#c.errors, 0)
    end },

    { "the new look choices are picked from cards and saved", function(w, t)
        local c = newPlayer(w)
        w:advance(DELAY + 1)
        click(c, "4")
        t.has(World.screen(c), "Roll buttons: the look")
        click(c, "Under the bar")
        t.eq(c.ns.db.rollButtonsBelow, true)
        click(c, "Strong")
        t.eq(c.ns.db.rollTint, "strong")
        click(c, "3")
        w:advance(1)
        t.eq(#c.errors, 0)
    end },
}
