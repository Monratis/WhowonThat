-- Regression scenarios for 4.22.5 review fixes: localized loot-encounter ID resolution, SummaryButton preview
-- width/restyle, trailing non-roll number guard, GetBossWishlist preloading, full-surname self check,
-- and SummaryWindow setupSample cleanup.
local World = require("world")
local item = World.item

return {
    { "SummaryOnLootEncounter resolves localized boss to journal dungeonEncounterID", function(w, t)
        local DEADMINES = { name = "Todesminen", id = 36, type = "party", mapID = 10, journalID = 63,
            encounters = { { id = 167, name = "Edwin van Cleef" } } }
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = false } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DEADMINES)
        -- Only loot history reports the boss (no ENCOUNTER_END / BOSS_KILL), with a localized name.
        w:encounter(900, "Edwin van Cleef")
        w:drop(900, item(5193, "Cape of the Brotherhood")):roll("Monra", "need", 90):finish("Monra")
        w:advance(30)
        t.ok(me.ns.summaryRun and me.ns.summaryRun.ended == true, "dungeon ended via journal encounterID lookup")
        t.eq(#me.errors, 0)
    end },

    { "SummaryButton ShowPlacementPreview shrinks back from widened item width", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = false } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
            encounters = { { id = 167, name = "Edwin VanCleef" } } })
        w:encounter(1, "Edwin VanCleef")
        w:drop(1, item(19019, "Thunderfury, Blessed Blade of the Windseeker")):roll("Monra", "need", 95):finish("Monra")
        me.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1)
        w:advance(20)
        local btn = me.env.WhoWonThatSummaryButton
        t.ok(btn and btn:GetWidth() > me.ns.SUMMARY_BTN_W, "button widened for long item name")
        btn:Hide()
        me.ns.ShowPlacementPreview()
        t.eq(btn:GetWidth(), me.ns.SUMMARY_BTN_W, "placement preview reset to default width")
        me.ns.Theme.Restyle()
        t.eq(#me.errors, 0)
    end },

    { "Core.Parse ignores trailing out-of-range numbers after a valid roll", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            globals = { LOOT_ROLL_ROLLED_NEED = "%d roll for %s by %s (id %d)" } })
        local parsed = me.ns.Parse("74 roll for " .. item(25, "Worn Shortsword") .. " by |Hplayer:Brakk-Testrealm:1|h[Brakk]|h (id 999999)")
        t.ok(parsed ~= nil, "message parsed")
        t.eq(parsed.roll, 74, "valid roll preserved despite trailing junk %d")
        t.eq(#me.errors, 0)
    end },

    { "WhoWonThatAPI.GetBossWishlist requests uncached item data", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.ns.Wishlist.Toggle(5193)
        local requested = {}
        me.env.C_Item.RequestLoadItemDataByID = function(id) requested[id] = true end
        local res = me.env.WhoWonThatAPI.GetBossWishlist(639) -- Edwin VanCleef
        t.ok(type(res) == "table" and #res == 1, "returned wished boss item")
        t.eq(requested[5193], true, "requested item data load for uncached item")
        t.eq(#me.errors, 0)
    end },

    { "IsSelfSender does not confuse two players with surnames sharing a first name", function(w, t)
        local me = w:addClient({ name = "Monra Greytusk", class = "MAGE" })
        t.eq(me.ns.IsSelfSender("Monra Greytusk-Testrealm"), true, "matches identical full name")
        t.eq(me.ns.IsSelfSender("Monra Sunweaver-Testrealm"), false, "rejects different surname when both are known")
        -- Forever where UnitName drops the surname still matches.
        local foreverMe = w:addClient({ name = "Monra", surname = "Greytusk", class = "MAGE" })
        t.eq(foreverMe.ns.IsSelfSender("Monra Greytusk-Testrealm"), true)
        t.eq(#me.errors + #foreverMe.errors, 0)
    end },

    { "OpenSummary clears setupSample when opening a real run", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.slash("/wwt setup")
        w:advance(0.5)
        me.env.WhoWonThatSetup:Go(5)
        w:advance(0.2)
        t.ok(me.ns.summaryFrame and me.ns.summaryFrame.setupSample == true, "setupSample active on step 5")
        me.ns.OpenSummary({ id = 36, name = "Deadmines", roster = {}, rosterCount = 0, drops = {}, kills = {}, startTime = 1 })
        t.eq(me.ns.summaryFrame.setupSample, nil, "setupSample cleared on real run")
        t.eq(#me.errors, 0)
    end },
}
