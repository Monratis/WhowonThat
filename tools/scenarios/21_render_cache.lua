-- Answers kept between redraws (the roll window's item header, item stats, the last parsed loot line) must still
-- change when what they depend on changes.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s }, "instance")
    w:enterInstance({ me, b, s }, DUNGEON)
    return me
end

-- advances time and runs the roll window's OnUpdate, the way the game draws frames
local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        local f = me.env.WhoWonThatRollWindow
        local tick = f and f:IsShown() and f:GetScript("OnUpdate")
        if tick then tick(f, 0.05) end
    end
end

return {
    { "the item line fills in once the item loads, and a wishlist star shows on the same drop", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        local link = item(50, "Slow Helm")
        local d = w:drop(1, link):roll("Brakk", "need", 40)
        frames(w, me, 5)
        t.ok(World.screen(me):find("33", 1, true) == nil, "no item level while the item is not loaded")
        me.items[50] = { name = "Slow Helm", quality = 3, ilvl = 33 }
        me.fire("GET_ITEM_INFO_RECEIVED", 50, true)
        frames(w, me, 5)
        local screen = World.screen(me)
        t.ok(screen:find("33", 1, true) ~= nil, "the item level shows without a new roll:\n" .. screen)
        t.lacks(World.screen(me, true), "UI-RaidTargetingIcon_1")
        me.ns.Wishlist.Toggle(link)
        d:roll("Seluna", "greed", 12)
        frames(w, me, 5)
        t.has(World.screen(me, true), "UI-RaidTargetingIcon_1")
        t.eq(#me.errors, 0)
    end },

    { "a second drop replaces the first one's header", function(w, t)
        local me = group(w)
        w:encounter(1, "Glubtok")
        w:drop(1, item(51, "First Ring")):roll("Brakk", "need", 40):roll("Monra", "pass"):roll("Seluna", "pass")
            :finish("Brakk")
        frames(w, me, 200)
        w:drop(1, item(52, "Second Ring")):roll("Brakk", "greed", 20)
        frames(w, me, 200)
        local screen = World.screen(me)
        t.has(screen, "Second Ring")
        t.lacks(screen, "First Ring")
        t.eq(#me.errors, 0)
    end },

    { "item stats are asked again until the item has loaded", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local link = item(53, "Robe of Wits")
        t.eq(me.ns.CanClassUse("WARRIOR", link), true, "unknown item: never flagged")
        me.items[53] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_CHEST", stats = { ITEM_MOD_INTELLECT_SHORT = 9 } }
        t.eq(me.ns.CanClassUse("WARRIOR", link), false, "loaded: intellect cloth is not for a warrior")
        t.eq(me.ns.CanClassUse("MAGE", link), true)
    end },

    { "turning item values off takes the value out of the roll window's header at once", function(w, t)
        local me = group(w)
        me.env.BootyBayBrokerAPI = { VERSION = 1, GetItemPrice = function() return 250000 end }
        w:encounter(1, "Glubtok")
        w:drop(1, item(56, "Pricey Helm")):roll("Brakk", "need", 40)
        frames(w, me, 5)
        t.has(World.screen(me), "25g")
        me.ns.db.showValues = false
        me.ns.SettingChanged("showValues")
        frames(w, me, 5)
        t.lacks(World.screen(me), "25g")
        t.eq(#me.errors, 0)
    end },

    { "another addon's messages are skipped, ours and LibSpec's still give the spec", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.fire("CHAT_MSG_ADDON", "D5", "S:1", "PARTY", "Thrall-Testrealm")
        t.eq(me.ns.Specs.SpecOf("Thrall"), nil, "S:1 under another prefix means nothing")
        me.fire("CHAT_MSG_ADDON", "WWT", "S:2", "PARTY", "Thrall-Testrealm")
        t.eq(me.ns.Specs.SpecOf("Thrall"), 2)
        me.fire("CHAT_MSG_ADDON", "LibSpec", "11650,x", "PARTY", "Brakk-Testrealm")
        t.eq(me.ns.Specs.SpecOf("Brakk"), 1)
        t.eq(#me.errors, 0)
    end },

    { "the summary window keeps its place when it is drawn again, and opens at the top", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local run = me.ns.Summary.SampleRun()
        local first = run.drops[1]
        for i = 1, 30 do
            run.drops[#run.drops + 1] = { item = item(600 + i, "Filler " .. i), player = first.player, kind = "greed",
                roll = i }
        end
        me.ns.OpenSummary(run)
        local scroll = me.ns.summaryFrame.scroll
        scroll:SetVerticalScroll(60)
        me.ns.RenderSummary() -- an item won while the window is open
        t.eq(scroll:GetVerticalScroll(), 60, "the place is kept")
        me.ns.summaryDetails = not me.ns.summaryDetails
        me.ns.RenderSummary()
        t.eq(scroll:GetVerticalScroll(), 0, "the other view starts at the top")
        scroll:SetVerticalScroll(80)
        me.ns.OpenSummary(run)
        t.eq(scroll:GetVerticalScroll(), 0, "opened again: from the top")
        t.eq(#me.errors, 0)
    end },

    { "the same loot line twice is read the same, and the next line is read anew", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local pl = "|Hplayer:Brakk-" .. me.realm:gsub("%s", "") .. ":1|h[Brakk]|h"
        local roll = string.format(me.env.LOOT_ROLL_ROLLED_NEED, 55, item(54, "Twice Helm"), pl)
        local pickup = "You receive loot: " .. item(55, "Rusty Hatchet") .. "."
        t.ok(me.chatHidden("CHAT_MSG_LOOT", me.env.ChatFrame1, roll), "roll line hidden")
        t.ok(me.chatHidden("CHAT_MSG_LOOT", me.env.ChatFrame2, roll), "and in the next window too")
        t.ok(not me.chatHidden("CHAT_MSG_LOOT", me.env.ChatFrame1, pickup), "a pickup still shows")
        t.ok(me.chatHidden("CHAT_MSG_LOOT", me.env.ChatFrame1, roll), "the roll line again: hidden")
        local p = me.ns.Parse(roll)
        t.eq(p.kind, "need")
        t.eq(p.roll, 55)
    end },
}
