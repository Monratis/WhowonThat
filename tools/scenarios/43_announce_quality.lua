-- Announcements limited to chosen item qualities, and separate announcement settings for a raid.
local World = require("world")
local item = World.item

local GREEN, BLUE, EPIC = "1eff00", "0070dd", "a335ee"

-- Me alone with two group mates who do not run the addon's announcements, so every line is mine.
local function group(w, kind, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved })
    local a = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local b = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, a, b }, kind)
    w:encounter(100, "Hogger")
    return me
end

local function drop(w, id, name, color)
    w:drop(100, item(id, name, color)):roll("Brakk", "need", 74):roll("Seluna", "greed", 55)
        :roll("Monra", "pass"):finish("Brakk")
end

local function sentText(c)
    local parts = {}
    for _, m in ipairs(c.sent) do parts[#parts + 1] = m.text end
    return table.concat(parts, "\n")
end

return {
    { "a new player in a party: the winner of an epic is announced, a cheap blue is not", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", notable = true })
        local a = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local b = w:addClient({ name = "Seluna", class = "PRIEST" })
        w:formGroup({ me, a, b }, "party")
        w:encounter(100, "Hogger")
        t.eq(me.ns.db.announce, "off", "the optional announcement stays off")
        drop(w, 32, "Blue Helm", BLUE)
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        local said = sentText(me)
        t.has(said, "Epic Sword")
        t.lacks(said, "Blue Helm")
        t.has(said, "WWT: Brakk won ")
        t.has(said, " - Need 74")
        t.lacks(said, "{rt")
        t.eq(#me.sent, 1)
    end },

    { "only the checked qualities are announced", function(w, t)
        local me = group(w, "party", { announce = "all", announceQ2 = false, announceQ3 = false })
        drop(w, 31, "Green Boots", GREEN)
        drop(w, 32, "Blue Helm", BLUE)
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        local said = sentText(me)
        t.lacks(said, "Green Boots")
        t.lacks(said, "Blue Helm")
        t.has(said, "Epic Sword")
    end },

    { "an unchecked quality is still shown in the roll window", function(w, t)
        local me = group(w, "party", { announce = "all", announceQ2 = false })
        drop(w, 31, "Green Boots", GREEN)
        w:advance(2)
        t.has(World.screen(me), "Green Boots")
        w:advance(28)
        t.lacks(sentText(me), "Green Boots")
    end },

    { "the panel's one quality choice reads and writes the five saved switches", function(w, t)
        local me = group(w, "party", { announce = "all", announceQ2 = false })
        local choice = me.settings.proxies.WWT_ANNOUNCEQ
        t.eq(choice.get(), 1, "a saved set with a gap is shown by its lowest quality")
        t.eq(me.ns.db.announceQ2, false, "and is kept until another choice is made")
        choice.set(3)
        t.eq(choice.get(), 3)
        for slot = 1, 5 do t.eq(me.ns.db["announceQ" .. slot], slot >= 3, "announceQ" .. slot) end
        choice.set(6)
        t.eq(choice.get(), 6)
        t.eq(me.ns.db.announceQ5, false)
    end },

    { "a raid follows the party settings by default", function(w, t)
        local me = group(w, "raid", { announce = "all", announceQ2 = false })
        drop(w, 31, "Green Boots", GREEN)
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        local said = sentText(me)
        t.lacks(said, "Green Boots")
        t.has(said, "Epic Sword")
        t.eq(me.sent[1].channel, "RAID")
    end },

    { "raid off: nothing is posted in a raid", function(w, t)
        local me = group(w, "raid", { announce = "all", announceRaid = "off" })
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        t.count(me.sent, 0)
    end },

    { "raid off does not silence a party", function(w, t)
        local me = group(w, "party", { announce = "all", announceRaid = "off" })
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        t.has(sentText(me), "Epic Sword")
    end },

    { "raid own settings: its own qualities and detail, the party ones do not matter", function(w, t)
        local me = group(w, "raid", { announce = "off", announceRaid = "all", detailRaid = "winner",
            raidQ1 = false, raidQ2 = false, raidQ3 = false })
        drop(w, 32, "Blue Helm", BLUE)
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        local said = sentText(me)
        t.lacks(said, "Blue Helm")
        t.has(said, "Epic Sword")
        t.has(said, "Brakk")
        t.lacks(said, "Seluna") -- winner only
    end },

    { "party detail still applies in a party while the raid has its own", function(w, t)
        local me = group(w, "party", { announce = "all", detail = "all", announceRaid = "all", detailRaid = "winner" })
        drop(w, 33, "Epic Sword", EPIC)
        w:advance(30)
        t.has(sentText(me), "Seluna")
    end },

    { "a hand-edited raid mode or detail goes back to the default", function(w, t)
        local me = group(w, "party", { announceRaid = "bogus", detailRaid = "everything" })
        t.eq(me.ns.db.announceRaid, "same")
        t.eq(me.ns.db.detailRaid, "all")
    end },
}
