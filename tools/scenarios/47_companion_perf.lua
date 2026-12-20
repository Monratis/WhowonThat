-- Work the companion addons can cause: Monra Bag System prices every bag slot through WhoWonThatAPI.GetItemValue,
-- the "mbs" / "qtp" accents are read every frame by the roll prompts, and Quest Tracker Pro reports every quest log
-- update. Each must stay cheap and keep its answers right.
local World = require("world")

local HELM = 9001
local LARGE_GLOWING_SHARD = 11139 -- what a level 36-40 blue disenchants into
local DISENCHANT = 13262
local GEAR_FIRST = 9100 -- a bag of 20 blues of the same bracket
local CRUEL_BARB = 5191 -- Edwin VanCleef's sword in the loot book

local function gearItems()
    local items = { [HELM] = { name = "Trade Helm", quality = 3, ilvl = 40, classID = 4, sellPrice = 5000, bindType = 2 } }
    for i = 0, 19 do
        items[GEAR_FIRST + i] = { name = "Blue " .. i, quality = 3, ilvl = 40, classID = 4, sellPrice = 100, bindType = 2 }
    end
    return items
end

-- An Auctionator stand-in that counts its lookups and can report a database update.
local function auctionator(c, prices)
    local state = { asked = {}, updates = {} }
    local function lookup(_, link)
        local id = tonumber(tostring(link):match("item:(%d+)")) or link
        state.asked[id] = (state.asked[id] or 0) + 1
        return prices[id]
    end
    c.env.Auctionator = { API = { v1 = {
        GetAuctionPriceByItemLink = lookup,
        RegisterForDBUpdate = function(_, fn) state.updates[#state.updates + 1] = fn end,
    } } }
    function state.update()
        for _, fn in ipairs(state.updates) do
            fn()
        end
    end
    return state
end

-- A companion API whose GetTheme counts its calls and builds new tables each time, like the real ones.
local function companion(accent)
    local state = { themeHooks = {}, accent = accent, reads = 0 }
    state.api = {
        version = 2,
        GetTheme = function()
            state.reads = state.reads + 1
            return { accent = { state.accent[1], state.accent[2], state.accent[3], 1 } }
        end,
        OnThemeChanged = function(fn) state.themeHooks[#state.themeHooks + 1] = fn end,
    }
    function state.change(r, g, b)
        state.accent = { r, g, b }
        for _, fn in ipairs(state.themeHooks) do
            pcall(fn)
        end
    end
    return state
end

return {
    { "GetItemValue asked per bag slot: the price addon is read once per item, then remembered", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = gearItems() })
        me.advance(1)
        local ah = auctionator(me, { [HELM] = 30000 })
        local api = me.env.WhoWonThatAPI
        for _ = 1, 50 do
            local value, source = api.GetItemValue("item:" .. HELM)
            t.eq(value, 30000)
            t.eq(source, "auction")
        end
        t.eq(ah.asked[HELM], 1, "one lookup for fifty asks")
        t.eq(api.FormatMoney(30000), me.ns.FormatMoney(30000))
        t.eq(#me.errors, 0)
    end },

    { "an Auctionator scan drops the remembered prices at once", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = gearItems() })
        me.advance(1)
        local prices = { [HELM] = 30000 }
        local ah = auctionator(me, prices)
        local api = me.env.WhoWonThatAPI
        t.eq((api.GetItemValue("item:" .. HELM)), 30000)
        t.eq(#ah.updates, 1, "registered for Auctionator's updates once")
        prices[HELM] = 45000
        t.eq((api.GetItemValue("item:" .. HELM)), 30000, "still the remembered price")
        ah.update()
        t.eq((api.GetItemValue("item:" .. HELM)), 45000, "the new scan right away")
        api.GetItemValue("item:" .. HELM)
        t.eq(#ah.updates, 1, "not registered again")
        t.eq(#me.errors, 0)
    end },

    { "an enchanter's bag of gear asks for each disenchant material once, values unchanged", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = gearItems() })
        me.spells[DISENCHANT] = true
        me.advance(1)
        local ah = auctionator(me, { [LARGE_GLOWING_SHARD] = 20000 })
        local api = me.env.WhoWonThatAPI
        local first
        for i = 0, 19 do
            local value, source = api.GetItemValue("item:" .. (GEAR_FIRST + i))
            t.eq(source, "disenchant")
            first = first or value
            t.eq(value, first, "the same bracket, the same value")
        end
        t.ok(first and first > 100, "worth more than its vendor price")
        t.eq(ah.asked[LARGE_GLOWING_SHARD], 1, "the shard's price read once for twenty items")
        me.advance(61)
        api.GetItemValue("item:" .. GEAR_FIRST)
        t.eq(ah.asked[LARGE_GLOWING_SHARD], 2, "read again once the remembered price is old")
        t.eq(#me.errors, 0)
    end },

    { "the followed accent is read once per second, not per call, and follows changes at once", function(w, t)
        for _, case in ipairs({ { "mbs", "MonraBagSystemAPI" }, { "qtp", "QuestTrackerProAPI" } }) do
            local other = companion({ 0.8, 0.3, 0.9 })
            local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { accent = case[1] },
                globals = { [case[2]] = other.api } })
            me.advance(1)
            t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "cc4de6", case[1] .. ": the companion's color")
            local before = other.reads
            for _ = 1, 100 do
                me.ns.Theme.Accent()
            end
            t.eq(other.reads, before, case[1] .. ": a hundred frames' asks answered from memory")
            other.change(0.2, 0.6, 1)
            t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "3399ff", case[1] .. ": the change shows at once")
            other.accent = { 1, 0, 0 } -- changed without telling: seen within a second
            me.advance(1.1)
            t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "ff0000", case[1] .. ": an unreported change after a second")
            t.eq(#me.errors, 0)
        end
    end },

    { "the followed accent of a missing companion is gold, and choosing another accent is immediate", function(w, t)
        local other = companion({ 0.8, 0.3, 0.9 })
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { accent = "mbs" },
            globals = { MonraBagSystemAPI = other.api } })
        me.advance(1)
        t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "cc4de6")
        me.ns.db.accent = "custom"
        me.ns.db.accentCustom = "00ff00"
        t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "00ff00", "not the kept companion color")
        local none = w:addClient({ name = "Seluna", class = "PRIEST", savedVariables = { accent = "qtp" } })
        none.advance(1)
        t.eq(none.ns.HexOf({ none.ns.Theme.Accent() }), none.ns.HexOf(none.ns.COLORS.gold))
        t.eq(#me.errors + #none.errors, 0)
    end },

    { "a burst of Monra - Quest Buddy quest log updates redraws the open loot book once", function(w, t)
        local hooks, needAsks = {}, 0
        local qtp = {
            version = 1,
            IsReady = function() return true end,
            GetItemQuestInfo = function() return nil end,
            GetDungeonQuests = function() return { counts = { total = 0 }, quests = {} } end,
            GetQuestItemNeeds = function()
                needAsks = needAsks + 1
                return { { itemID = CRUEL_BARB, name = "Cruel Barb", questID = 1, questName = "Q", ful = 0, req = 1,
                    sources = { { id = 639, name = "Edwin VanCleef", boss = true } }, objects = {} } }
            end,
            OnQuestLogChanged = function(fn) hooks[#hooks + 1] = fn end,
        }
        local me = w:addClient({ name = "Monra", class = "MAGE", globals = { QuestTrackerProAPI = qtp } })
        me.advance(1)
        me.env.WhoWonThatAPI.OpenBoss("The Deadmines", "Edwin VanCleef", 639)
        me.advance(1)
        t.ok(#hooks > 0, "listening to the quest log")
        local before = needAsks
        t.ok(before > 0, "the boss page asked for the quest items")
        for _ = 1, 10 do
            for _, fn in ipairs(hooks) do
                fn()
            end
        end
        me.advance(1)
        t.eq(needAsks - before, 1, "one redraw for ten updates")
        me.ns.LootBook.Toggle() -- closed: updates only drop the answers
        before = needAsks
        for _, fn in ipairs(hooks) do
            fn()
        end
        me.advance(1)
        t.eq(needAsks, before, "no redraw while the book is closed")
        t.eq(#me.errors, 0)
    end },
}
