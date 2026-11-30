-- Regression scenarios for bug fixes: Edit Mode movable locks, close race with rollWinFade = 0, same-itemID ties,
-- RunLog unresumed clock/duration, rapid boss death messages, Forever surnames, LootBook pool/Pawn state,
-- Announce queue abort and SendComm return checking, LootFrames item refresh, showValues vs limits, Setup leaks.
local World = require("world")
local item = World.item

local DEADMINES = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" }, { id = 2, name = "Cookie" } } }
local RFC = { name = "Ragefire Chasm", id = 389, type = "party", mapID = 213, journalID = 226,
    encounters = { { id = 430, name = "Oggleflint" } } }
local EPOCH = 1764400000

local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        local f = me.env.WhoWonThatRollWindow
        local tick = f and f:IsShown() and f:GetScript("OnUpdate")
        if tick then tick(f, 0.05) end
    end
end

local function rolled(me, who, value, link)
    local pl = "|Hplayer:" .. who .. "-" .. me.realm:gsub("%s", "") .. ":1|h[" .. who .. "]|h"
    me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ROLL_ROLLED_NEED, value, link, pl))
end

local function clickText(c, needle)
    for _, f in ipairs(c.frames) do
        if f._kind == "Button" and f:IsVisible() and f:GetScript("OnClick") then
            local hit = World.plain(f._text or ""):find(needle, 1, true)
            for _, ch in ipairs(f._children) do
                if ch._kind == "FontString" and ch._shown and World.plain(ch._text):find(needle, 1, true) then
                    hit = true
                end
            end
            if hit then
                f:GetScript("OnClick")(f, "LeftButton")
                return true
            end
        end
    end
    error("no visible button matching '" .. needle .. "'")
end

return {
    { "RollWindow and SummaryButton stay draggable after SetMovable(false) from Edit Mode", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = true } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DEADMINES)

        me.slash("/wwt window")
        local rw = me.env.WhoWonThatRollWindow
        t.ok(rw, "roll window created")
        rw:SetMovable(false)
        rw:GetScript("OnDragStart")(rw)
        t.eq(rw._movable, true, "RollWindow restored movable before dragging")
        rw:GetScript("OnDragStop")(rw)

        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Monra", "need", 90):finish("Monra")
        for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
        w:advance(20)
        local sb = me.env.WhoWonThatSummaryButton
        t.ok(sb and sb:IsShown(), "summary button visible")
        sb:SetMovable(false)
        sb:GetScript("OnDragStart")(sb)
        t.eq(sb._movable, true, "SummaryButton restored movable before dragging")
        sb:GetScript("OnDragStop")(sb)
        t.eq(#me.errors, 0)
    end },

    { "closing RollWindow during fadeout with rollWinFade = 0 keeps it closed", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollWinFade = 0 } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:encounter(1, "Hogger")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 80):roll("Monra", "pass"):finish("Brakk")
        frames(w, me, 40)
        local rw = me.env.WhoWonThatRollWindow
        t.ok(rw and rw:IsShown(), "roll window opened")
        rw.close:GetScript("OnClick")(rw.close)
        -- Advance across the 0.3s fadeout while the drop retires into Idle().
        frames(w, me, 40)
        w:advance(5)
        t.ok(not rw:IsShown(), "roll window stayed closed instead of reopening in Idle()")
        t.eq(#me.errors, 0)
    end },

    { "simultaneous drops with the same itemID do not cause a false tie-break", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local s = w:addClient({ name = "Seluna", class = "PRIEST" })
        w:formGroup({ me, b, s }, "instance")
        w:enterInstance({ me, b, s }, DEADMINES)
        w:encounter(1, "Glubtok")

        local link = item(30, "Twin Ring")
        local d1 = w:drop(1, link):roll("Brakk", "need", 80):roll("Monra", "need", 50):roll("Seluna", "pass")
        rolled(me, "Brakk", 80, link)
        rolled(me, "Monra", 50, link)
        local d2 = w:drop(1, link):roll("Brakk", "need", 40):roll("Monra", "need", 95):roll("Seluna", "pass")
        rolled(me, "Brakk", 40, link)
        rolled(me, "Monra", 95, link)

        d1:finish("Brakk")
        d2:finish("Monra")
        frames(w, me, 140)
        local screen = World.screen(me)
        t.lacks(screen, "\194\187", "no bogus tie-break marker on screen")
        t.lacks(screen, "TIE")
        t.lacks(World.chatText(me, 1), "\194\187")
        t.eq(#me.errors, 0)
    end },

    { "RunLog preserves unresumed savedGT on logout outside and archives with real duration", function(w, t)
        local c1 = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = false }, epoch = EPOCH })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ c1, b }, "instance")
        w:enterInstance({ c1, b }, DEADMINES)
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(180)
        local saved = c1.reload()
        t.ok(saved.runLog and saved.runLog.live, "live run saved")
        local origGT = saved.runLog.live.savedGT
        t.ok(origGT and origGT >= 175, "savedGT recorded inside run")

        -- Log in outside while fresh window is open, then immediately log out: old savedGT must stay intact.
        local c2 = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved, epoch = EPOCH + 240 })
        t.eq(c2.ns.summaryRun, nil, "unresumed while zone is not yet settled")
        local saved2 = c2.reload()
        t.eq(saved2.runLog.live.savedGT, origGT, "Stamp did not overwrite unresumed savedGT with new session GetTime()")

        -- Log in after RESUME_WINDOW expires: archived duration uses savedGT - startTime (~180s).
        local c3 = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved2, epoch = EPOCH + 4000 })
        w:advance(1)
        local runs = c3.ns.RunLog.List()
        t.eq(#runs, 1, "expired run archived")
        local dur = runs[1].duration
        t.ok(dur and dur >= 175 and dur < 1000, "archived duration preserved (~180s, got " .. tostring(dur) .. ")")
        t.eq(#c3.errors, 0)
    end },

    { "rapid boss death messages within 10 seconds all register without encounter events", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = false } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, RFC)
        w:encounter(430, "Oggleflint")
        w:drop(430, item(12640, "Lionheart Helm")):roll("Monra", "need", 90):finish("Monra")
        w:advance(2)
        me.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Oggleflint dies.")
        w:advance(2)
        me.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Taragaman the Hungerer dies.")
        w:advance(2)
        me.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Jergosh the Invoker dies.")
        w:advance(2)
        me.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Bazzalan dies.")
        w:advance(30)
        t.eq(#me.ns.summaryRun.kills, 4, "all four bosses counted despite <10s spacing")
        t.has(World.screen(me), "Ragefire")
        t.eq(#me.errors, 0)
    end },

    { "Forever surnames merge cleanly in Specs and SummaryData", function(w, t)
        local me = w:addClient({ name = "Monra", surname = "Greytusk", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = false } })
        local b = w:addClient({ name = "Brakk", surname = "Ironjaw", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DEADMINES)
        -- Simulate LibSpec / WWT spec message with a surname attached to the sender.
        me.fire("CHAT_MSG_ADDON", "WWT", "S:3", "PARTY", "Brakk Ironjaw-Stormwind")
        w:advance(1)
        t.eq(me.ns.Specs.SpecOf("Brakk Ironjaw"), 3)
        t.eq(me.ns.Specs.SpecOf("Brakk"), 3)

        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Monra", "need", 90):finish("Monra")
        w:advance(6)
        local roster = me.ns.summaryRun.roster
        t.ok(roster["Monra"] ~= nil, "roster keyed by base name")
        t.eq(roster["Monra"].isSelf, true, "self recognized even with Forever surname")
        t.eq(roster["Monra Greytusk"], nil, "no split surname roster entry")
        t.eq(#me.errors, 0)
    end },

    { "LootBook Run rows do not inherit wishable from Boss table rows", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summary = "everyone", rollWindow = false } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DEADMINES)
        w:encounter(1, "Glubtok")
        local link = item(25, "Worn Shortsword")
        w:drop(1, link):roll("Brakk", "need", 74):finish("Brakk")
        for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
        w:advance(2)
        w:enterInstance({ me, b }, nil)
        w:advance(2)

        me.slash("/wwt book")
        clickText(me, "Deadmines")
        clickText(me, "Rhahk'Zor")
        -- Populate pooled TableRow first, then switch to Run view ItemRow and verify Alt-click does not wish.
        me.env.WhoWonThatLootBook.back:GetScript("OnClick")(me.env.WhoWonThatLootBook.back, "LeftButton")
        clickText(me, "My runs")
        clickText(me, "Brakk")
        me.env.IsAltKeyDown = function() return true end
        clickText(me, "Worn Shortsword")
        t.eq(me.ns.Wishlist.Has(link), false, "Run view row is read-only and did not toggle wishlist")
        -- GET_ITEM_INFO_RECEIVED on home page without Pawn must not error.
        me.fire("GET_ITEM_INFO_RECEIVED", 25, true)
        t.eq(#me.errors, 0)
    end },

    { "Announce clears queued drops on leaving group and retries guild version when SendComm fails", function(w, t)
        local attempts = 0
        local guildClient = w:addClient({ name = "Monra", class = "MAGE", login = false })
        guildClient.env.IsInGuild = function() return true end
        local origSend = guildClient.env.C_ChatInfo.SendAddonMessage
        guildClient.env.C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
            if channel == "GUILD" and type(text) == "string" and text:find("^V:") then
                attempts = attempts + 1
                if attempts == 1 then
                    return false
                end
            end
            return origSend(prefix, text, channel, target)
        end
        guildClient.login()
        w:advance(14) -- first attempt at t=12 fails and schedules +20s retry
        t.eq(attempts, 1)
        w:advance(22) -- retry at t=32 succeeds
        t.eq(attempts, 2, "guild version retried after SendAddonMessage returned false")

        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { announce = "all" } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR", savedVariables = { announce = "off" } })
        w:formGroup({ me, b })
        w:encounter(100, "Hogger")
        -- Only the winner announces when Brakk has addon off: Monra wins both and queues 2 drops.
        w:drop(100, item(25, "Worn Shortsword")):roll("Monra", "need", 80):finish("Monra")
        w:drop(100, item(26, "Worn Axe")):roll("Monra", "need", 90):finish("Monra")
        w:advance(2) -- drop 1 announced; wait until after its claim window starts sending, or cancel mid-queue
        local sentBeforeLeave = #me.sent
        w:formGroup({ me }) -- leave group immediately
        me.fire("GROUP_ROSTER_UPDATE")
        w:advance(15)
        t.eq(#me.sent, sentBeforeLeave, "queued announcements cancelled on leaving group")
        t.eq(me.ns.pendingCount, 0, "pending drops cleared on leaving group")
        t.eq(#me.errors, 0)
    end },

    { "showValues off still respects minValueSilver and autoGreedBelow, and open roll rows refresh item values", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { showValues = false, minValueSilver = 20, autoGreedBelow = 20 } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:encounter(100, "Hogger")
        me.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 500 end } } }
        -- Cheap item filtered out of RollWindow despite showValues = false.
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 80):finish("Brakk")
        w:advance(2)
        t.lacks(World.screen(me), "Worn Shortsword", "minValueSilver active with showValues = false")
        -- Cheap item still auto-greeded despite showValues = false.
        local cheap = "|cff1eff00|Hitem:2001::::::::60:::::|h[Cheap Gloves]|h|r"
        me.items[2001] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 500 }
        me.startRoll(1, cheap, 60)
        for _ = 1, 12 do w:advance(1) end
        t.eq(#me.rolledOn, 1, "autoGreedBelow active with showValues = false")

        -- Open roll button row refreshes its price when GET_ITEM_INFO_RECEIVED arrives.
        local p = w:addClient({ name = "Seluna", class = "PRIEST",
            savedVariables = { showValues = true, rollButtons = true } })
        p.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(caller, link)
            return p.items[2002] and 50000 or nil
        end } } }
        w:advance(1) -- let PLAYER_LOGIN's C_Timer(0, Apply) suppress default popups
        local delayed = "|cff1eff00|Hitem:2002::::::::60:::::|h[Delayed Belt]|h|r"
        p.startRoll(2, delayed, 60)
        w:advance(1)
        t.lacks(World.screen(p), "5g", "price not shown before item info arrives")
        p.items[2002] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_WAIST", sellPrice = 500 }
        p.fire("GET_ITEM_INFO_RECEIVED", 2002, true)
        t.has(World.screen(p), "5g", "row value refreshed on GET_ITEM_INFO_RECEIVED")
        t.eq(#me.errors + #p.errors, 0)
    end },

    { "Setup language rebuild avoids leaking restyle hooks and sample summary drag preserves summaryPos", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE",
            savedVariables = { summaryPos = { point = "CENTER", relPoint = "CENTER", x = 111, y = 222 } } })
        c.slash("/wwt setup")
        w:advance(1)
        -- Switch language twice (triggers Rebuild) then change accent and restyle.
        clickText(c, "Deutsch")
        clickText(c, "English")
        c.ns.db.accent = "custom"
        c.ns.db.customAccent = { r = 0.2, g = 0.8, b = 0.9 }
        c.ns.Theme.Restyle()

        -- Advance to Summary step (step 5) so the sample summary opens beside Setup, then simulate dragging it.
        for _ = 1, 4 do clickText(c, "Next") end
        w:advance(0.2)
        local sf = c.ns.summaryFrame
        t.ok(sf and sf:IsShown(), "sample summary opened beside Setup")
        sf:GetScript("OnDragStart")(sf)
        sf:GetScript("OnDragStop")(sf)
        t.eq(c.ns.db.summaryPos.x, 111, "sample summary drag left real summaryPos intact")
        t.eq(#c.errors, 0)
    end },
}
