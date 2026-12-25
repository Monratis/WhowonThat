-- Handled conflicts (cross-addon conflict protocol 1): the automatic yields to the companion addons, the player's
-- choice with other addons (asked once, nothing changed before the answer), the API entries, /wwt conflicts, and Who
-- Won That's provider for the shared "who does what" window (../MonraLibraries/Libs/MonraConflictCenter.lua): its rows, choices, the
-- once-per-character chat line and the window itself.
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

-- The shared window and its parts.
local function center(c)
    return c.env.MonraConflictCenter
end

local function window(c)
    return c.env.MonraConflictCenterFrame
end

local function shown(c)
    local f = window(c)
    return f ~= nil and f:IsShown()
end

-- The shown row of the window whose label is `label`.
local function windowRow(c, label)
    for key, r in pairs(window(c).pool) do
        if key:sub(1, 1) == "r" and r:IsShown() and r.label:GetText() == label then
            return r
        end
    end
    return nil
end

local function rowOf(c, id)
    for _, r in ipairs(c.ns.Conflicts.Rows()) do
        if r.id == id then
            return r
        end
    end
    return nil
end

local function integrationsPage(c)
    for _, sub in ipairs(c.settings.subcategories) do
        if sub.name == "Integrations" then
            return sub.frame
        end
    end
    return nil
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
        t.eq(e.owner, "MonraUIBags")
        t.eq(e.off, "WhoWonThat")
        t.eq(e.auto, true)
        t.ok(type(e.note) == "string" and e.note ~= "", "a note")
        local keys = 0
        for _ in pairs(e) do
            keys = keys + 1
        end
        t.eq(keys, 5, "feature, owner, off, auto, note")
    end },
    { "alone: no entries, nothing yields, no window at login; /wwt conflicts opens the empty window", function(w, t)
        local c = me(w)
        t.eq(#c.env.WhoWonThatAPI.GetHandledConflicts(), 0)
        for _, f in ipairs({ "tooltip.bankCount", "roll.buttons", "roll.window", "tooltip.itemValue" }) do
            t.eq(c.ns.Conflicts.Yields(f), false, f)
        end
        c.advance(8)
        t.eq(shown(c), false, "nothing to ask: no window")
        t.lacks(chat(c), "Who does what", "and no chat line")
        c.slash("/wwt conflicts list")
        t.has(chat(c), "Handled conflicts:")
        t.has(chat(c), "None: no other addon does what Monra - Who Won That does.")
        c.slash("/wwt conflicts")
        t.ok(shown(c), "the shared window opened")
        t.has(World.screen(c), "Nothing is done twice. No conflicts right now.")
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
    { "the shared chat line comes once per character, not on the next login, and again on a new character", function(w, t)
        local mbs = FakeMBS(true)
        local a = me(w, { MonraBagSystemAPI = mbs.api })
        a.advance(8)
        local line = "Bank count in item tooltips is off in Monra - Who Won That: Monra UI Bags does it already."
        t.eq(count(chat(a), line), 1, "told once")
        t.has(chat(a), "Who does what:")
        t.has(chat(a), "Type /wwt conflicts to see who does what.")
        t.eq(shown(a), false, "an automatic one opens no window")
        t.eq(a.ns.db.conflictTold["tooltip.bankCount>MonraUIBags"], true, "what was told is saved")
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
    { "EllesmereUI roll buttons: asked once in the shared window; until then its roll list keeps them", function(w, t)
        local eui = FakeEUI({ enabled = true, showRollList = false, showWinner = false })
        local c = me(w, { EllesmereUI = eui.global })
        t.eq(c.ns.Conflicts.Yields("roll.buttons"), true, "default: EllesmereUI's list keeps the game's roll route")
        t.eq(eui.cfg.enabled, true, "nothing of theirs changed before the answer")
        local e = find(c.env.WhoWonThatAPI.GetHandledConflicts(), "roll.buttons")
        t.eq(e and e.owner, "EllesmereUIQoL")
        t.eq(e and e.auto, true, "the default, not a choice")
        c.advance(5)
        t.eq(shown(c), false, "not before the center's login check")
        c.advance(3)
        t.ok(shown(c), "the shared window opened")
        t.eq(c.ns.db.conflictAsked.rollButtons_eui, true, "remembered as asked")
        local label = "Roll buttons (Need / Greed / Pass)"
        local row = windowRow(c, label)
        t.ok(row ~= nil, "the row is in the window")
        t.eq(row.us.label:GetText(), "Monra - Who Won That")
        t.eq(row.them.label:GetText(), "EllesmereUI")
        t.has(row.note:GetText(), "Until you choose, EllesmereUI does it.")
        -- pick Who Won That: applied at once
        row.us:GetScript("OnClick")(row.us)
        t.eq(c.ns.db.conflictChoice.rollButtons_eui, "us")
        t.eq(eui.cfg.enabled, false, "their roll list is off")
        t.eq(c.ns.accountDB.conflictMarks.rollButtons_eui.value, true, "their old value is kept")
        t.ok(window(c).reload:IsShown(), "the window offers the reload")
        row = windowRow(c, label)
        t.eq(row.us.selected, true, "Monra - Who Won That is lit")
        t.eq(row.again:IsShown(), true, "Ask again offered")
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
        -- Ask again: the choice is gone, the default is back
        c.ns.Conflicts.Choose("rollButtons_eui", "us")
        row = windowRow(c, label)
        row.again:GetScript("OnClick")(row.again)
        t.eq(c.ns.db.conflictChoice.rollButtons_eui, nil, "no choice")
        t.eq(eui.cfg.enabled, true, "their value is given back")
        t.eq(c.ns.accountDB.conflictMarks.rollButtons_eui, nil)
        t.eq(rowOf(c, "rollButtons_eui").choice, nil)
    end },
    { "the question is not asked again on the next login, and the choice is applied at load", function(w, t)
        local eui = FakeEUI({ enabled = true })
        local a = me(w, { EllesmereUI = eui.global })
        a.advance(8)
        t.ok(shown(a), "asked the first time")
        window(a):Hide() -- closed without an answer: the default stays
        t.eq(next(a.ns.db.conflictChoice or {}), nil, "no answer saved")
        local saved, char = a.reload()
        local b = me(w, { EllesmereUI = eui.global }, saved, char)
        b.advance(8)
        t.eq(shown(b), false, "not asked again")
        t.eq(eui.cfg.enabled, true, "still nothing changed")
        b.ns.Conflicts.Choose("rollButtons_eui", "us")
        eui.cfg.enabled = true -- another character (or EllesmereUI's options) turned it on again
        local saved2, char2 = b.reload()
        me(w, { EllesmereUI = eui.global }, saved2, char2)
        t.eq(eui.cfg.enabled, false, "this character's choice is applied again at login")
    end },
    { "/wwt conflicts list prints the list; /wwt conflicts and /wwt conflicts choose open the window", function(w, t)
        local eui = FakeEUI({ enabled = true })
        local c = me(w, { EllesmereUI = eui.global })
        c.ns.db.conflictAsked = { rollButtons_eui = true, rollResults_eui = true }
        c.slash("/wwt conflicts list")
        t.has(chat(c), "Roll buttons (Need / Greed / Pass): done by EllesmereUI, Monra - Who Won That steps aside (default, not chosen yet).")
        t.has(chat(c), "Change who does what: ")
        t.eq(shown(c), false, "the list opens no window")
        c.slash("/wwt conflicts choose")
        t.ok(shown(c), "window open")
        window(c):Hide()
        c.slash("/wwt conflicts")
        t.ok(shown(c), "window open again")
    end },
    { "ElvUI roll bars: the choice turns its per-character option off and back", function(w, t)
        local engine = { private = { general = { lootRoll = true } } }
        local c = me(w, { ElvUI = { engine } })
        t.eq(c.ns.Conflicts.Yields("roll.buttons"), true, "default: ElvUI keeps them")
        c.ns.Conflicts.Choose("rollButtons_elvui", "us")
        t.eq(engine.private.general.lootRoll, false)
        t.eq(c.ns.db.conflictMarks.rollButtons_elvui.value, true, "kept per character")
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
        t.has(rowOf(c, "itemValue_auctionator").note, "Until you choose, both do it.")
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
        t.eq(next(alt.ns.db.conflictChoice or {}), nil, "no choice")
        t.eq(next(alt.ns.db.conflictAsked or {}), nil, "not marked as asked")
    end },
    { "the Integrations page shows the counts and a button to the shared window", function(w, t)
        local mbs = FakeMBS(true)
        local c = me(w, { MonraBagSystemAPI = mbs.api })
        local page = integrationsPage(c)
        t.ok(page ~= nil, "the page is registered")
        page:GetScript("OnShow")(page)
        t.eq(page.conflicts:GetText(), "0 waiting for your answer, 0 chosen, 1 settled automatically.")
        mbs.shows = false
        page:GetScript("OnShow")(page)
        t.has(page.conflicts:GetText(), "None: no other addon does what Monra - Who Won That does.")
        t.eq(page.chooseConflicts:GetText(), "Who does what...")
        page.chooseConflicts:GetScript("OnClick")(page.chooseConflicts)
        t.ok(shown(c), "the button opens the window")
    end },

    -- ----- the provider for the shared window -----
    { "the provider is registered at load, before the center's login check", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE", login = false })
        local providers = center(c).providers
        t.eq(#providers, 3, "ours and the window's own two (addons against each other, detected ones)")
        t.eq(providers[2].folder, "~Detected")
        t.eq(providers[3].folder, "~Modules")
        local p = providers[1]
        t.eq(p.folder, "WhoWonThat")
        t.eq(p.title, "Monra - Who Won That")
        t.eq(p.command, "/wwt conflicts")
        for _, fn in ipairs({ "Rows", "Choose", "MarkAsked", "NewNotes" }) do
            t.eq(type(p[fn]), "function", fn)
        end
        t.eq(center(c):Command(), "/wwt conflicts")
    end },
    { "Rows: the choices with other addons and the automatic ones, localized", function(w, t)
        local eui = FakeEUI({ enabled = true, showRollList = false, showWinner = false })
        local mbs = FakeMBS(true)
        local c = me(w, { EllesmereUI = eui.global, MonraBagSystemAPI = mbs.api })
        local r = rowOf(c, "rollButtons_eui")
        t.eq(r.label, "Roll buttons (Need / Greed / Pass)")
        t.eq(r.us, "Monra - Who Won That")
        t.eq(r.them, "EllesmereUI")
        t.eq(r.choice, nil)
        t.eq(r.asked, false)
        t.eq(r.auto, nil)
        t.eq(rowOf(c, "rollResults_eui"), nil, "their roll results are off: no conflict, no row")
        local s = rowOf(c, "tooltip.bankCount>WhoWonThat")
        t.eq(s.auto, true)
        t.eq(s.owner, "Monra UI Bags")
        t.eq(s.note, "Monra UI Bags does it, so Monra - Who Won That leaves its own copy out.")
        c.ns.Conflicts.MarkAsked("rollButtons_eui")
        c.ns.Conflicts.MarkAsked("tooltip.bankCount") -- not a question: ignored
        t.eq(rowOf(c, "rollButtons_eui").asked, true)
        t.eq(c.ns.db.conflictAsked["tooltip.bankCount"], nil)
        t.eq(c.ns.Conflicts.Choose("rollButtons_eui", "maybe"), false, "an unknown answer is refused")
        t.eq(c.ns.Conflicts.Choose("nope", "us"), false, "an unknown row is refused")
        t.eq(c.ns.Conflicts.Choose("rollButtons_eui", "them"), false, "theirs stays on: no reload")
        t.eq(rowOf(c, "rollButtons_eui").choice, "them")
        eui.cfg.enabled = false
        t.ok(rowOf(c, "rollButtons_eui") ~= nil, "a saved choice keeps its row, to change it")
        local de = w:addClient({ name = "Hans", class = "WARRIOR", locale = "deDE",
            globals = { EllesmereUI = FakeEUI({ enabled = true }).global } })
        t.eq(rowOf(de, "rollButtons_eui").label, "Würfelknöpfe (Bedarf / Gier / Passen)")
        t.eq(rowOf(de, "rollButtons_eui").note, "Bis du wählst, macht es EllesmereUI.")
    end },
    { "the question waits while the first-use setup guide is open, then comes", function(w, t)
        local eui = FakeEUI({ enabled = true })
        local c = me(w, { EllesmereUI = eui.global }, { setupDone = false })
        t.eq(center(c):Busy(), true, "Monra - Who Won That holds the center back")
        c.advance(20)
        t.eq(shown(c), false, "no window over the guide")
        t.eq(rowOf(c, "rollButtons_eui").asked, false, "not marked as asked")
        c.ns.db.setupDone = true
        c.advance(6)
        t.ok(shown(c), "asked once the guide is done")
        t.eq(rowOf(c, "rollButtons_eui").asked, true)
    end },
    { "NewNotes: each automatic one once, the signature saved", function(w, t)
        local mbs = FakeMBS(true)
        local c = me(w, { MonraBagSystemAPI = mbs.api }, nil, nil)
        c.ns.db.conflictTold = nil
        local notes = c.ns.Conflicts.NewNotes()
        t.eq(#notes, 1)
        t.eq(notes[1], "Bank count in item tooltips is off in Monra - Who Won That: Monra UI Bags does it already.")
        t.eq(#c.ns.Conflicts.NewNotes(), 0, "told once")
        c.env.QuestTrackerProAPI = {}
        notes = c.ns.Conflicts.NewNotes()
        t.eq(#notes, 1, "only the new one")
        t.has(notes[1], "Monra - Quest Buddy")
        t.ok(c.ns.db.conflictTold["tooltip.bankCount>MonraUIBags"] and c.ns.db.conflictTold["tooltip.partyQuestProgress>QuestTrackerPro"], "both saved")
        t.eq(#c.ns.Conflicts.NewNotes(), 0)
    end },
    { "the shared window: one window for every addon's rows, in sections, one chat line", function(w, t)
        local eui = FakeEUI({ enabled = true, showRollList = false, showWinner = false })
        local mbs = FakeMBS(true)
        local c = me(w, { EllesmereUI = eui.global, MonraBagSystemAPI = mbs.api }, nil, nil)
        -- a companion addon's provider, as Monra Bag System registers it
        local mbsChoice
        center(c):Register({
            folder = "MonraUIBags", title = "Monra UI Bags", command = "/mbs conflicts",
            Rows = function()
                return { { id = "bags", label = "Bags", us = "Monra UI Bags", them = "Bagnon", choice = mbsChoice,
                    asked = true } }
            end,
            Choose = function(_, choice) mbsChoice = choice end,
            NewNotes = function() return { "MBS note." } end,
        })
        c.advance(8)
        t.ok(shown(c), "Monra - Who Won That's unasked question opened it")
        t.eq(count(chat(c), "Who does what:"), 1, "one chat line for all addons")
        t.has(chat(c), "MBS note.")
        t.has(chat(c), "Bank count in item tooltips is off in Monra - Who Won That")
        local screen = World.screen(c)
        t.has(screen, "Who does what")
        t.has(screen, "Monra UI Bags")
        t.has(screen, "Monra - Who Won That")
        t.has(screen, "Settled automatically")
        t.has(screen, "Bags")
        t.has(screen, "Roll buttons (Need / Greed / Pass)")
        t.has(screen, "Bank count in item tooltips")
        local bags = windowRow(c, "Bags")
        t.eq(bags.us.label:GetText(), "Monra UI Bags")
        t.eq(windowRow(c, "Roll buttons (Need / Greed / Pass)").us.label:GetText(), "Monra - Who Won That")
        local bank = windowRow(c, "Bank count in item tooltips")
        t.ok(bank.us == nil or not bank.us:IsShown(), "an automatic row has no buttons")
        bags.them:GetScript("OnClick")(bags.them)
        t.eq(mbsChoice, "them", "each addon's row goes to its own provider")
        t.ok(bags.them.selected, "the answer shows on the row")
        center(c):Open()
        t.ok(windowRow(c, "Bags").them.selected, "opened again: the answer shows in its addon's section")
        t.eq(next(c.ns.db.conflictChoice or {}), nil, "Monra - Who Won That's choices untouched")
        local ask, chosen, auto = center(c):Collect()
        t.eq(#ask, 1)
        t.eq(#chosen, 1)
        t.eq(#auto, 1)
    end },
}
