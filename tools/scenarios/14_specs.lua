-- Group members' talent specs: read from our own talents, sent as "S:<1-3>" on the WWT prefix, and heard from
-- LibSpecialization's "LibSpec" prefix; a Need roll the class can use but the spec would not is off-spec.
local World = require("world")
local STR, INT, HEAL = 3001, 3002, 3003
local ITEMS = {
    [STR] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_HAND", stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
    [INT] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_HAND", stats = { ITEM_MOD_INTELLECT_SHORT = 8 } },
    [HEAL] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", stats = { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 20 } },
}
local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[Item]|h|r" end

-- A talent tree of three groups with these points spent (left to right), the way Forever's client reports it.
local function talents(env, points)
    env.C_SpecializationInfo = {
        GetActiveSpecGroup = function() return 1 end,
        GetCombatConfigIDForSpecGroup = function() return 77 end,
    }
    env.C_Traits = {
        GetConfigInfo = function() return { treeIDs = { 5 } } end,
        GetGroupDisplayInfoByTreeID = function()
            return { { groupID = 30, orderIndex = 2 }, { groupID = 10, orderIndex = 0 }, { groupID = 20, orderIndex = 1 } }
        end,
        GetGroupCurrencyInfo = function()
            return {
                { traitNodeGroupID = 10, currencyInfos = { { spent = points[1] } } },
                { traitNodeGroupID = 20, currencyInfos = { { spent = points[2] } } },
                { traitNodeGroupID = 30, currencyInfos = { { spent = points[3] } } },
            }
        end,
    }
end

local function shaman(w, points)
    local s = w:addClient({ name = "Thrall", class = "SHAMAN", items = ITEMS, login = false })
    if points then talents(s.env, points) end
    s.login()
    return s
end

return {
    { "a spec's stats: strength is off-spec for a restoration shaman, fine for enhancement", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        local fits = c.ns.FitsSpec
        t.eq(fits("SHAMAN", 3, link(STR)), false)
        t.eq(fits("SHAMAN", 2, link(STR)), true)
        t.eq(fits("SHAMAN", 3, link(HEAL)), true)
        t.eq(fits("SHAMAN", 1, link(HEAL)), false)
        t.eq(fits("SHAMAN", nil, link(STR)), true)
        t.eq(c.ns.CanClassUse("WARRIOR", link(HEAL)), false) -- healing gear is no warrior's
    end },
    { "our own spec is the talent group with the most points, and the group hears it", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        local s = shaman(w, { 5, 0, 21 })
        t.eq(s.ns.Specs.SpecOf("Thrall"), 3)
        w:formGroup({ me, s })
        w:advance(6)
        t.eq(me.ns.Specs.SpecOf("Thrall"), 3)
        t.eq(me.ns.Specs.OffSpec("Thrall", "SHAMAN", link(STR)), true)
        t.eq(me.ns.Specs.OffSpec("Thrall", "SHAMAN", link(INT)), false)
    end },
    { "no talents spent: no spec, nothing is called off-spec", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        local s = shaman(w, { 0, 0, 0 })
        w:formGroup({ me, s })
        w:advance(6)
        t.eq(me.ns.Specs.SpecOf("Thrall"), nil)
        t.eq(me.ns.Specs.OffSpec("Thrall", "SHAMAN", link(STR)), false)
    end },
    { "LibSpecialization's message gives the spec of a player without this addon", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        me.fire("CHAT_MSG_ADDON", "LibSpec", "11363,BkQAAAAAAAAAAAAAAAAAAAAAAA", "PARTY", "Thrall-Testrealm")
        t.eq(me.ns.Specs.SpecOf("Thrall"), 2)
        t.eq(me.ns.Specs.OffSpec("Thrall", "SHAMAN", link(STR)), false)
        me.fire("CHAT_MSG_ADDON", "LibSpec", "99999,x", "PARTY", "Jaina-Testrealm")
        me.fire("CHAT_MSG_ADDON", "WWT", "S:7", "PARTY", "Jaina-Testrealm")
        me.fire("CHAT_MSG_ADDON", "WWT", "S:1", "WHISPER", "Jaina-Testrealm")
        t.eq(me.ns.Specs.SpecOf("Jaina"), nil) -- unknown group, a spec out of range and a whisper are ignored
    end },
    { "an off-spec Need shows in the summary in yellow, ninja loot stays red", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS,
            savedVariables = { summary = "everyone", rollWindow = false } })
        local s = shaman(w, { 0, 0, 30 })
        w:formGroup({ me, s }, "instance")
        w:advance(6)
        w:enterInstance({ me, s }, { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
            encounters = { { id = 1, name = "Glubtok" } } })
        w:encounter(1, "Glubtok")
        w:drop(1, link(STR)):roll("Thrall", "need", 70):finish("Thrall")
        for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
        w:advance(30)
        me.ns.summaryDetails = true -- the list view, where each win has its own row
        me.ns.OpenSummary(me.ns.summaryLast or me.ns.summaryRun)
        local screen = World.screen(me)
        t.has(screen, "off-spec")
        t.lacks(screen, "ninja loot")
    end },
}
