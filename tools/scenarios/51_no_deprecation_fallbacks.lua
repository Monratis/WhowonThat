-- Forever keeps old globals (SendChatMessage, IsEncounterInProgress, RaidNotice_AddMessage, ChatFrame_*,
-- IsPlayerSpell) only while the loadDeprecationFallbacks CVar is on. With it off, every feature must still work
-- through the calls that stay (C_ChatInfo, C_InstanceEncounter, RaidWarningUtil, ChatFrameUtil, C_SpellBook).
local World = require("world")
local item = World.item

local DISENCHANT = 13262
local WISHED = 2004
local DEADMINES = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local GONE = { "SendChatMessage", "IsEncounterInProgress", "RaidNotice_AddMessage", "ChatFrame_AddMessageEventFilter",
    "ChatFrame_SendTell", "ChatEdit_InsertLink", "IsPlayerSpell", "IsSpellKnown" }

local function client(w, name, class, saved)
    return w:addClient({ name = name, class = class, savedVariables = saved, deprecationFallbacks = false })
end

return {
    { "the simulated client really has none of the deprecated globals", function(w, t)
        local me = client(w, "Monra", "MAGE")
        for _, name in ipairs(GONE) do
            t.eq(me.env[name], nil, name .. " is gone")
        end
    end },

    { "the roll chat filter is registered and the announcement is sent", function(w, t)
        local me = client(w, "Monra", "MAGE", { announce = "all" })
        local b = client(w, "Brakk", "WARRIOR")
        w:formGroup({ me, b })
        w:advance(1)
        t.ok(me.filters.CHAT_MSG_LOOT and #me.filters.CHAT_MSG_LOOT > 0, "loot chat filter added")
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):roll("Monra", "need", 20):finish("Brakk")
        w:advance(14)
        t.has(table.concat(World.said(me), " "), "Worn Shortsword", "the result went to the group")
        t.eq(#me.errors, 0)
    end },

    { "a wished item still gets the alert in the middle of the screen", function(w, t)
        local me = client(w, "Monra", "MAGE")
        local b = client(w, "Brakk", "WARRIOR")
        w:formGroup({ me, b })
        w:advance(1)
        me.items[WISHED] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 500 }
        local link = "|cff1eff00|Hitem:" .. WISHED .. "::::::::60:::::|h[Wished Gloves]|h|r"
        me.ns.Wishlist.Toggle(WISHED)
        me.startRoll(1, link, 60)
        w:advance(1)
        t.eq(#me.raidNotices, 1, "one raid warning line")
        t.has(me.raidNotices[1] or "", "Wished Gloves")
        t.eq(#me.errors, 0)
    end },

    { "the end-of-run button waits for the boss fight to end", function(w, t)
        local me = client(w, "Monra", "MAGE", { summary = "everyone" })
        local b = client(w, "Brakk", "WARRIOR")
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DEADMINES)
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Monra", "need", 90):roll("Brakk", "pass"):finish("Monra")
        me.inEncounter = true
        for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
        w:advance(20)
        local sb = me.env.WhoWonThatSummaryButton
        t.ok(not (sb and sb:IsShown()), "hidden while an encounter is in progress")
        me.inEncounter = false
        w:advance(5)
        sb = me.env.WhoWonThatSummaryButton
        t.ok(sb and sb:IsShown(), "shown once the encounter is over")
        t.eq(#me.errors, 0)
    end },

    { "an enchanter is still recognized", function(w, t)
        local me = client(w, "Monra", "MAGE")
        t.ok(not me.ns.CanDisenchant(), "no Enchanting yet")
        me.spells[DISENCHANT] = true
        t.ok(me.ns.CanDisenchant(), "Disenchant known through C_SpellBook")
    end },
}
