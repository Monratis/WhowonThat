-- Integration with Quest Tracker Pro (QuestTrackerProAPI): quest roll protection, quest markers & tooltips,
-- Loot Book Quests tab & filter, end-of-run callbacks, theme accent sync, and Integrations entry.
local World = require("world")
local item = World.item

local QUEST_STARTER = 2874 -- An Unsent Letter
local QUEST_DONE_ITEM = 10441 -- Glowing Shard
local QUEST_OBJ_ITEM = 5881 -- Head of Kelris
local NORMAL_CHEAP = 25001

local ITEMS = {
    [QUEST_STARTER] = { classID = 15, subClassID = 0, sellPrice = 100 },
    [QUEST_DONE_ITEM] = { classID = 15, subClassID = 0, sellPrice = 100 },
    [QUEST_OBJ_ITEM] = { classID = 12, subClassID = 0, sellPrice = 0 },
    [NORMAL_CHEAP] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 200 },
}

local function attachQTP(c, opts)
    opts = opts or {}
    local state = { openedQuest = nil, pointedQuest = nil, themeHooks = {}, questHooks = {}, questStatus = opts.status or "available" }
    c.env.QuestTrackerProAPI = {
        version = 1,
        IsReady = function() return true end,
        IsBossNPC = function(npcID) return npcID == 99999 end,
        GetItemQuestInfo = function(id)
            if id == QUEST_STARTER then
                return { startsQuest = { id = 373, name = "The Unsent Letter", level = 22, fits = true, status = state.questStatus } }
            elseif id == QUEST_DONE_ITEM then
                return { startsQuest = { id = 6981, name = "The Glowing Shard", level = 25, fits = true, status = "done" } }
            elseif id == QUEST_OBJ_ITEM then
                return {
                    neededBySelf = { { questID = 1201, title = "Blackfathom Villainy", text = "Head of Kelris: 0/1", ful = 0, req = 1 } },
                    neededByParty = { { name = "Brakk", questID = 1201, title = "Blackfathom Villainy", ful = 0, req = 1 } },
                }
            end
            return nil
        end,
        GetDungeonQuests = function(key)
            if key == "deadmines" then
                return {
                    minLevel = 17, maxLevel = 26,
                    counts = { total = 2, inLog = 1, available = 1, done = 0, upgrades = 1 },
                    quests = {
                        { id = 166, name = "The Defias Brotherhood", level = 22, minLevel = 18, status = "in_log",
                            giverName = "Gryan Stoutmantle", turnInInside = false, upgradeText = "+14%",
                            rewards = { { itemID = 2041, upgrade = true } } },
                        { id = 373, name = "The Unsent Letter", level = 22, minLevel = 16, status = "available",
                            giverName = "Edwin VanCleef", turnInInside = false, rewards = {} },
                    },
                }
            end
            return { counts = { total = 0, inLog = 0, available = 0, done = 0, upgrades = 0 }, quests = {} }
        end,
        GetQuestItemNeeds = function()
            return { { itemID = QUEST_OBJ_ITEM, name = "Head of Kelris", questID = 1201,
                questName = "Blackfathom Villainy", ful = 0, req = 1,
                sources = { { id = 639, name = "Edwin VanCleef", boss = true, rateText = "100%" } }, objects = {} } }
        end,
        PointToQuestItem = function(itemID, npcID) state.pointedItem, state.pointedNpc = itemID, npcID end,
        OpenQuestDetails = function(qid) state.openedQuest = qid end,
        PointToQuest = function(qid) state.pointedQuest = qid end,
        GetTheme = function() return { id = "slate", accent = { 0.25, 0.85, 0.45, 1 } } end,
        OnThemeChanged = function(fn) state.themeHooks[#state.themeHooks + 1] = fn end,
        OnQuestLogChanged = function(fn) state.questHooks[#state.questHooks + 1] = fn end,
        IsToastShown = function() return false end,
        RepositionToasts = function() end,
    }
    return state
end

local function wait(w, seconds)
    for _ = 1, seconds do
        w:advance(1)
    end
end

return {
    { "WhoWonThatAPI exposes wishlist, dungeon loot, values, theme, and end-of-run hooks", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        w:advance(1)
        local api = me.env.WhoWonThatAPI
        t.ok(type(api) == "table" and api.version == 1, "WhoWonThatAPI present")
        me.ns.Wishlist.Toggle(5191, item(5191, "Cruel Barb"))
        t.eq(api.IsWished(5191), true, "IsWished sees toggled wishlist item")
        t.eq(api.IsBossNPC(639), true, "IsBossNPC recognizes Edwin VanCleef")
        local dl = api.GetDungeonLoot("The Deadmines")
        t.ok(dl and dl.key == "deadmines" and #dl.bosses > 0, "GetDungeonLoot returns Deadmines bosses")
        local bw = api.GetBossWishlist(639)
        t.ok(bw and #bw == 1 and bw[1].id == 5191, "GetBossWishlist returns Cruel Barb for VanCleef")
        local ended = nil
        api.RegisterEndOfRun(function(info) ended = info end)
        w:enterInstance({ me }, { name = "The Deadmines", id = 36, type = "party", mapID = 291 })
        me.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1)
        t.ok(ended and ended.name == "The Deadmines", "RegisterEndOfRun fires on final boss kill")
        t.eq(#me.errors, 0)
    end },

    { "AutoRoll protects items starting an unfinished quest or needed for active quest, allows done quest", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS,
            savedVariables = { autoGreedBelow = 50, autoJunk = true } })
        local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
        local qstate = attachQTP(me)
        w:formGroup({ me, other })
        w:advance(1)

        me.startRoll(1, item(QUEST_STARTER, "An Unsent Letter"), 60)
        me.startRoll(2, item(QUEST_OBJ_ITEM, "Head of Kelris"), 60)
        me.startRoll(3, item(NORMAL_CHEAP, "Cheap Gloves"), 60)
        me.startRoll(4, item(QUEST_DONE_ITEM, "Glowing Shard"), 60)
        wait(w, 12)

        local rolledIds = {}
        for _, r in ipairs(me.rolledOn) do
            rolledIds[r.id] = r.kind
        end
        t.eq(rolledIds[1], nil, "Unfinished quest starter is protected from auto-roll")
        t.eq(rolledIds[2], nil, "Active quest objective item is protected from auto-roll")
        t.eq(rolledIds[3], 2, "Normal cheap item still auto-greeded")
        t.eq(rolledIds[4], 2, "Already-completed quest starter is not needlessly held back")
        t.eq(#me.errors, 0)
    end },

    { "Roll buttons and tooltip show quest context and party quest need", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
        attachQTP(me)
        w:formGroup({ me, other })
        w:advance(1)

        me.startRoll(1, item(QUEST_OBJ_ITEM, "Head of Kelris"), 60)
        w:advance(0.2)
        local screen = World.screen(me, true)
        t.has(screen, "{ActiveQuestIcon}", "Roll button shows active quest icon for needed item")

        -- Hover the roll button slot
        local slotBtn
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f.rollID == 1 and f:GetScript("OnEnter") then
                slotBtn = f
                break
            end
        end
        t.ok(slotBtn ~= nil, "Found roll button slot")
        if slotBtn then
            slotBtn:GetScript("OnEnter")(slotBtn)
            local tip = table.concat(me.env.GameTooltip._lines or {}, "\n")
            t.has(tip, "Needed for quest", "Tooltip shows active quest need")
            t.has(tip, "Brakk (0/1)", "Tooltip shows party member quest progress")

            -- QTP's own item tooltip already lists Brakk's progress ("Name 0/1" in class colours): no second line.
            local gt = me.env.GameTooltip
            local SetHyperlink, SetLootRollItem, NumLines, GetName = gt.SetHyperlink, gt.SetLootRollItem, gt.NumLines, gt.GetName
            local function withQTP(orig)
                return function(self, ...)
                    if orig then orig(self, ...) end
                    self._lines[#self._lines + 1] = "      |cffc79c6eBrakk|r 0/1"
                end
            end
            gt.SetHyperlink, gt.SetLootRollItem = withQTP(SetHyperlink), withQTP(SetLootRollItem)
            gt.NumLines = function(self) return #self._lines end
            gt.GetName = function() return "GameTooltip" end
            for i = 1, 30 do
                me.env["GameTooltipTextLeft" .. i] = { GetText = function() return gt._lines[i] end }
            end
            gt._lines = {}
            slotBtn:GetScript("OnEnter")(slotBtn)
            tip = table.concat(gt._lines, "\n")
            t.has(tip, "|cffc79c6eBrakk|r 0/1", "QTP's line is there")
            t.lacks(tip, "Brakk (0/1)", "no second party line when QTP shows it")
            gt.SetHyperlink, gt.SetLootRollItem, gt.NumLines, gt.GetName = SetHyperlink, SetLootRollItem, NumLines, GetName
        end
        t.eq(#me.errors, 0)
    end },

    { "Loot Book shows Quests tab, dungeon quest counts, and opens quest details on click", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        local qstate = attachQTP(me)
        w:advance(1)

        me.slash("/wwt book")
        w:advance(0.2)
        local home = World.screen(me)
        t.has(home, "1 to take", "Dungeon card shows how many quests you can still take")
        t.has(home, "1 in log", "Dungeon card shows how many of its quests are in your log")
        t.has(home, "1 upgrades", "Dungeon card shows quest reward upgrade count")

        -- Open Deadmines directly via WhoWonThatAPI.OpenDungeon
        me.env.WhoWonThatAPI.OpenDungeon("The Deadmines")
        w:advance(0.2)
        local book = me.env.WhoWonThatLootBook
        t.ok(book and book.tabQuests and book.tabQuests:IsVisible(), "Quests tab visible when QTP is loaded")
        book.tabQuests:GetScript("OnClick")(book.tabQuests, "LeftButton")
        w:advance(0.2)
        local qscreen = World.screen(me)
        t.has(qscreen, "The Defias Brotherhood", "Quests tab lists dungeon quest")
        t.has(qscreen, "Gryan Stoutmantle", "Quests tab lists quest giver")

        -- Click the quest row to open QTP Quest Details
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f:IsVisible() and f.quest and f.quest.id == 166 then
                f:GetScript("OnClick")(f, "LeftButton")
                break
            end
        end
        t.eq(qstate.openedQuest, 166, "Clicking quest row opens QTP Quest Details")
        t.has(qscreen, "In your log (1)", "Quests tab groups the quests in your log under a heading")
        t.has(qscreen, "You can take (1)", "Quests tab groups the quests you can take under a heading")
        t.ok(qscreen:find("In your log %(1%)") < qscreen:find("You can take %(1%)"), "Quests in the log come first")
        t.eq(#me.errors, 0)
    end },

    { "Loot Book marks bosses that drop a quest item you need and opens them from QTP", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        local qstate = attachQTP(me)
        w:advance(1)
        me.env.WhoWonThatAPI.OpenDungeon("The Deadmines")
        w:advance(0.2)
        local bosses = World.screen(me)
        t.has(bosses, "Quest: Head of Kelris 0/1", "Boss row names the quest item it drops for you")

        me.env.WhoWonThatAPI.OpenBoss("The Deadmines", "Edwin VanCleef", 639)
        w:advance(0.2)
        local page = World.screen(me)
        t.has(page, "Your quests need from this boss", "Boss page has a quest item section")
        t.has(page, "for: Blackfathom Villainy", "Quest item row names its quest")
        local row
        for _, f in ipairs(me.frames) do
            if f._kind == "Button" and f:IsVisible() and f.need then
                row = f
                break
            end
        end
        t.ok(row ~= nil, "Found the quest item row")
        if row then
            row:GetScript("OnClick")(row, "LeftButton")
            t.eq(qstate.openedQuest, 1201, "Click opens the quest in QTP")
            me.env.IsAltKeyDown = function() return true end
            row:GetScript("OnClick")(row, "LeftButton")
            me.env.IsAltKeyDown = function() return false end
            t.eq(qstate.pointedItem, QUEST_OBJ_ITEM, "Alt-click asks QTP for a waypoint to the item")
            t.eq(qstate.pointedNpc, 639, "... to this boss")
        end
        t.eq(#me.errors, 0)
    end },

    { "Without QTP the Quests tab suggests installing it", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        w:advance(1)
        me.env.WhoWonThatAPI.OpenDungeon("The Deadmines")
        w:advance(0.2)
        local book = me.env.WhoWonThatLootBook
        t.ok(book and book.tabQuests and book.tabQuests:IsVisible(), "Quests tab is there without QTP too")
        book.tabQuests:GetScript("OnClick")(book.tabQuests, "LeftButton")
        w:advance(0.2)
        t.has(World.screen(me), "install Monra - Quest Buddy", "Quests tab suggests Monra - Quest Buddy")
        t.eq(#me.errors, 0)
    end },

    { "Accent 'qtp' syncs color from QuestTrackerProAPI and Integrations lists QTP", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        attachQTP(me)
        w:advance(1)
        me.ns.db.accent = "qtp"
        local r, g, b = me.ns.Theme.Accent()
        t.eq(me.ns.HexOf({ r, g, b }), "40d973", "Accent 'qtp' resolves to QTP's green accent")

        local active = false
        for _, grp in ipairs(me.ns.Integrations.GROUPS) do
            for _, entry in ipairs(grp.entries) do
                if entry.name == "Monra - Quest Buddy" then
                    active = entry.active()
                end
            end
        end
        t.eq(active, true, "Integrations reports Monra - Quest Buddy active")
        t.eq(#me.errors, 0)
    end },
}
