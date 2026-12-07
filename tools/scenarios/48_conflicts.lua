-- Handled conflicts (cross-addon conflict protocol 1): the automatic yields to the companion addons, the player's
-- choice with other addons (asked once, nothing changed before the answer), the API entries, /wwt conflicts and the
-- once-per-character chat line.
local World = require("world")

local function FakeMBS(shows)
    local state = { shows = shows }
    state.api = {
        version = 2,
        ShowsBankCountTooltip = function() return state.shows end,
        GetItemCounts = function() return 0, nil end,
    }
    return state
end

-- EllesmereUI's roll list: its options entry (Cfg) hands out the live settings table.
local function FakeEUI(cfg)
    local state = { cfg = cfg, applied = 0 }
    state.global = {
        _LootRolls = {
            Cfg = function() return state.cfg end,
            Suppressed = function() return state.cfg.enabled == true end,
            Apply = function() state.applied = state.applied + 1 end,
        },
    }
    return state
end

local function FakeAuctionator(on)
    local state = { on = on }
    state.global = { Config = {
        Options = { AUCTION_TOOLTIPS = "auction_tooltips" },
        Get = function(option) return option == "auction_tooltips" and state.on end,
    } }
    return state
end

local function me(w, globals, saved, char)
    return w:addClient({ name = "Monra", class = "MAGE", globals = globals, savedVariables = saved, charVariables = char })
end

local function find(list, feature)
    for _, e in ipairs(list) do
        if e.feature == feature then
            return e
        end
    end
    return nil
end

local function chat(c)
    return World.chatText(c, 1)
end

local function count(text, needle)
    local n, from = 0, 1
    while true do
        local at = text:find(needle, from, true)
        if not at then
            return n
        end
        n, from = n + 1, at + #needle
    end
end

return {
    -- ----- the API -----
    { "the API publishes conflictProtocol 1 and GetHandledConflicts with only the protocol's fields", function(w, t)
        local mbs = FakeMBS(true)
        local c = me(w, { MonraBagSystemAPI = mbs.api })
        local api = c.env.WhoWonThatAPI
        t.eq(api.conflictProtocol, 1, "protocol version")
        local a, b = api.GetHandledConflicts(), api.GetHandledConflicts()
        t.ok(a ~= b, "a new array on every call")
        t.eq(#a, 1, "one entry: the bank count")
        local e = a[1]
        t.eq(e.feature, "tooltip.bankCount")
        t.eq(e.owner, "MonraBagSystem")
        t.eq(e.off, "WhoWonThat")
        t.eq(e.auto, true)
        t.ok(type(e.note) == "string" and e.note ~= "", "a note")
        local keys = 0
        for _ in pairs(e) do
            keys = keys + 1
        end
        t.eq(keys, 5, "feature, owner, off, auto, note")
    end },
    { "alone: no entries, nothing yields, /wwt conflicts says so", function(w, t)
        local c = me(w)
        t.eq(#c.env.WhoWonThatAPI.GetHandledConflicts(), 0)
        for _, f in ipairs({ "tooltip.bankCount", "roll.buttons", "roll.window", "tooltip.itemValue" }) do
            t.eq(c.ns.Conflicts.Yields(f), false, f)
        end
        c.slash("/wwt conflicts")
        t.has(chat(c), "Handled conflicts:")
        t.has(chat(c), "None: no other addon does what Who Won That does.")
    end },

    -- ----- the companion addons: automatic, both ways -----
    { "MBS bank line: yields while MBS shows its own, comes back when MBS turns it off", function(w, t)
        local mbs = FakeMBS(true)
        local c = me(w, { MonraBagSystemAPI = mbs.api })
        t.eq(c.ns.Conflicts.Yields("tooltip.bankCount"), true, "MBS shows it: ours is off")
        mbs.shows = false
        t.eq(c.ns.Conflicts.Yields("tooltip.bankCount"), false, "MBS option off: ours is back")
        t.eq(find(c.env.WhoWonThatAPI.GetHandledConflicts(), "tooltip.bankCount"), nil, "and no entry")
        mbs.api.ShowsBankCountTooltip = function() error("MBS broke") end
        t.eq(c.ns.Conflicts.Yields("tooltip.bankCount"), false, "an erroring MBS: ours stays")
    end },
    { "QTP party quest progress: an entry while QTP is there, none without it", function(w, t)
        local c = me(w, { QuestTrackerProAPI = { IsReady = function() return true end } })
        local e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "tooltip.partyQuestProgress")
        t.ok(e ~= nil, "listed")
        t.eq(e and e.owner, "QuestTrackerPro")
        t.eq(e and e.off, "WhoWonThat")
        t.eq(e and e.auto, true)
        c.env.QuestTrackerProAPI = nil
        t.eq(find(c.env.WhoWonThatAPI.GetHandledConflicts(), "tooltip.partyQuestProgress"), nil, "QTP gone")
    end },
    { "the chat line comes once per character, not on the next login, and again on a new character", function(w, t)
        local mbs = FakeMBS(true)
        local a = me(w, { MonraBagSystemAPI = mbs.api })
        a.advance(8)
        local line = "Bank count in item tooltips is off in Who Won That: Monra Bag System does it already."
        t.eq(count(chat(a), line), 1, "told once")
        t.has(chat(a), "/wwt conflicts")
        t.eq(a.ns.db.conflictSig, "tooltip.bankCount>MonraBagSystem", "the signature is saved")
        a.advance(30)
        t.eq(count(chat(a), line), 1, "not repeated in the session")
        local saved, char = a.reload()
        local again = me(w, { MonraBagSystemAPI = mbs.api }, saved, char)
        again.advance(8)
        t.eq(count(chat(again), line), 0, "not repeated on the next login")
        local saved2 = again.reload()
        local alt = w:addClient({ name = "Altie", class = "PRIEST", globals = { MonraBagSystemAPI = mbs.api },
            savedVariables = saved2 })
        alt.advance(8)
        t.eq(count(chat(alt), line), 1, "a new character is told (the signature is not in the template)")
    end },

    -- ----- other addons: the player's choice -----
    { "EllesmereUI roll buttons: asked once; until then its roll list keeps them; the answer is applied", function(w, t)
        local eui = FakeEUI({ enabled = true, showRollList = false, showWinner = false })
        local c = me(w, { EllesmereUI = eui.global })
        t.eq(c.ns.Conflicts.Yields("roll.buttons"), true, "default: EllesmereUI's list keeps the game's roll route")
        t.eq(eui.cfg.enabled, true, "nothing of theirs changed before the answer")
        local e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "roll.buttons")
        t.eq(e and e.owner, "EllesmereUIQoL")
        t.eq(e and e.auto, true, "the default, not a choice")
        c.advance(8)
        local win = c.ns.Conflicts.Window()
        t.ok(win ~= nil and win:IsShown(), "the choice window opened")
        t.eq(c.ns.db.conflictAsked.rollButtons_eui, true, "remembered as asked")
        -- pick Who Won That in the window, then Apply
        local row = win.rows[1]
        row.us:GetScript("OnClick")(row.us)
        win.apply:GetScript("OnClick")(win.apply)
        t.eq(c.ns.db.conflictChoice.rollButtons_eui, "us")
        t.eq(eui.cfg.enabled, false, "their roll list is off")
        t.eq(c.ns.accountDB.conflictMarks.rollButtons_eui, true, "their old value is kept")
        e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "roll.buttons")
        t.eq(e and e.owner, "WhoWonThat")
        t.eq(e and e.off, "EllesmereUIQoL")
        t.eq(e and e.auto, false, "the player's choice")
        t.eq(c.ns.Conflicts.Yields("roll.buttons"), false, "ours run")
        -- changed back
        t.eq(c.ns.Conflicts.Choose("rollButtons_eui", "them"), true, "needs a reload")
        t.eq(eui.cfg.enabled, true, "their old value is back")
        t.eq(c.ns.accountDB.conflictMarks.rollButtons_eui, nil)
        t.eq(c.ns.Conflicts.Yields("roll.buttons"), true)
        e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "roll.buttons")
        t.eq(e and e.owner, "EllesmereUIQoL")
        t.eq(e and e.auto, false)
    end },
    { "the question is not asked again on the next login, and the choice is applied at load", function(w, t)
        local eui = FakeEUI({ enabled = true })
        local a = me(w, { EllesmereUI = eui.global })
        a.advance(8)
        t.ok(a.ns.Conflicts.Window() ~= nil, "asked the first time")
        a.ns.Conflicts.Window():Hide() -- closed without an answer: the default stays
        t.eq(a.ns.db.conflictChoice, nil, "no answer saved")
        local saved, char = a.reload()
        local b = me(w, { EllesmereUI = eui.global }, saved, char)
        b.advance(8)
        t.eq(b.ns.Conflicts.Window(), nil, "not asked again")
        t.eq(eui.cfg.enabled, true, "still nothing changed")
        b.ns.Conflicts.Choose("rollButtons_eui", "us")
        eui.cfg.enabled = true -- another character (or EllesmereUI's options) turned it on again
        local saved2, char2 = b.reload()
        me(w, { EllesmereUI = eui.global }, saved2, char2)
        t.eq(eui.cfg.enabled, false, "this character's choice is applied again at login")
    end },
    { "/wwt conflicts lists the choice and /wwt conflicts choose opens the window", function(w, t)
        local eui = FakeEUI({ enabled = true })
        local c = me(w, { EllesmereUI = eui.global })
        c.ns.db.conflictAsked = { rollButtons_eui = true, rollResults_eui = true }
        c.slash("/wwt conflicts")
        t.has(chat(c), "Roll buttons (Need / Greed / Pass): done by EllesmereUI, Who Won That steps aside (default, not chosen yet).")
        t.has(chat(c), "/wwt conflicts choose")
        c.slash("/wwt conflicts choose")
        t.ok(c.ns.Conflicts.Window() ~= nil and c.ns.Conflicts.Window():IsShown(), "window open")
    end },
    { "ElvUI roll bars: the choice turns its per-character option off and back", function(w, t)
        local engine = { private = { general = { lootRoll = true } } }
        local c = me(w, { ElvUI = { engine } })
        t.eq(c.ns.Conflicts.Yields("roll.buttons"), true, "default: ElvUI keeps them")
        c.ns.Conflicts.Choose("rollButtons_elvui", "us")
        t.eq(engine.private.general.lootRoll, false)
        t.eq(c.ns.db.conflictMarks.rollButtons_elvui, true, "kept per character")
        c.ns.Conflicts.Choose("rollButtons_elvui", "them")
        t.eq(engine.private.general.lootRoll, true)
    end },
    { "roll window (core): never turned off unasked; 'them' leaves roll results to EllesmereUI, 'us' turns theirs off", function(w, t)
        local eui = FakeEUI({ enabled = true, showRollList = true, showWinner = true })
        local c = me(w, { EllesmereUI = eui.global })
        t.eq(c.ns.Conflicts.Yields("roll.window"), false, "undecided: the roll window stays")
        local filter = c.filters.CHAT_MSG_LOOT and c.filters.CHAT_MSG_LOOT[1]
        local rollLine = "Brakk has selected Greed for: |cff1eff00|Hitem:3001::::::::|h[Gloves]|h|r"
        if filter then
            t.eq(filter(c.env.ChatFrame1, "CHAT_MSG_LOOT", rollLine) and true or false, true, "game roll line hidden")
        end
        c.ns.Conflicts.Choose("rollResults_eui", "them")
        t.eq(c.ns.Conflicts.Yields("roll.window"), true, "left to EllesmereUI")
        if filter then
            t.eq(filter(c.env.ChatFrame1, "CHAT_MSG_LOOT", rollLine) and true or false, false,
                "the game's roll lines stay in chat while ours is off")
        end
        local e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "roll.window")
        t.eq(e and e.owner, "EllesmereUIQoL")
        t.eq(e and e.auto, false)
        c.ns.Conflicts.Choose("rollResults_eui", "us")
        t.eq(eui.cfg.showRollList, false, "their roll list popup is off")
        t.eq(eui.cfg.showWinner, false)
        t.ok(eui.applied > 0, "EllesmereUI re-applied its settings")
        t.eq(c.ns.Conflicts.Yields("roll.window"), false)
        c.ns.Conflicts.Choose("rollResults_eui", "them")
        t.eq(eui.cfg.showRollList, true, "given back")
        t.eq(eui.cfg.showWinner, true)
    end },
    { "Auctionator tooltip values: ours stays until the player leaves them to Auctionator", function(w, t)
        local auc = FakeAuctionator(true)
        local c = me(w, { Auctionator = auc.global })
        t.eq(c.ns.Conflicts.Yields("tooltip.itemValue"), false, "undecided: our line stays")
        c.ns.Conflicts.Choose("itemValue_auctionator", "them")
        t.eq(c.ns.Conflicts.Yields("tooltip.itemValue"), true, "left to Auctionator")
        local e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "tooltip.itemValue")
        t.eq(e and e.owner, "Auctionator")
        auc.on = false
        t.eq(c.ns.Conflicts.Yields("tooltip.itemValue"), false, "its tooltip option off: ours is back")
        auc.on = true
        c.ns.Conflicts.Choose("itemValue_auctionator", "us")
        t.eq(c.ns.Conflicts.Yields("tooltip.itemValue"), false)
        t.eq(auc.on, true, "Auctionator's own setting is never touched (it serves every tooltip)")
    end },
    { "the choices are not copied to a new character", function(w, t)
        local eui = FakeEUI({ enabled = true })
        local a = me(w, { EllesmereUI = eui.global })
        a.ns.Conflicts.Choose("rollButtons_eui", "them")
        a.advance(8)
        local saved = a.reload()
        local alt = w:addClient({ name = "Altie", class = "PRIEST", globals = { EllesmereUI = eui.global },
            savedVariables = saved })
        t.eq(alt.ns.db.conflictChoice, nil, "no choice")
        t.eq(alt.ns.db.conflictAsked, nil, "not marked as asked")
    end },
    { "the Integrations page shows the same list under Handled conflicts", function(w, t)
        local mbs = FakeMBS(true)
        local c = me(w, { MonraBagSystemAPI = mbs.api })
        local page
        for _, sub in ipairs(c.settings.subcategories) do
            if sub.name == "Integrations" then
                page = sub.frame
            end
        end
        t.ok(page ~= nil, "the page is registered")
        page:GetScript("OnShow")(page)
        t.has(page.conflicts:GetText(), "Bank count in item tooltips: done by Monra Bag System")
        mbs.shows = false
        page:GetScript("OnShow")(page)
        t.has(page.conflicts:GetText(), "None: no other addon does what Who Won That does.")
    end },
}
