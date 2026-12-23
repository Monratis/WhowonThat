-- Addon messages come from other players' computers, so they are untrusted: wrong prefix, wrong channel, huge or
-- malformed bodies, hostile names, floods, secret values. None may raise an error, and the addon must still do its
-- job afterwards.
local World = require("world")

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local BODIES = {
    "", "A:", "A:1:2:3", "A:1:2", "A:a:b:c", "A:99999999999:1:1", "A:-1:-1:-1", "A:1:2:3:4", "V:", "V:1", "V:1.2.3",
    "V:99999999.99999999.99999999", "V:a.b.c", "V:" .. string.rep("1.", 30), "P:", "P:;;;", "P:1,2,3", "P:0,0,0",
    "P:1,1,1;" .. string.rep("2,2,2;", 100), "P:" .. string.rep("9", 60), "S:", "S:0", "S:4", "S:1", "S:2", "S:3",
    "P:5,5,5;P:6,6,6", "\0\1\2", "%s%d%%", "|cffff0000|Hitem:1|h[x]|h|r", string.rep("A", 255), string.rep("A", 256),
    "12345,", "00000,1,2,3", "A:1:2:3\n", "V:1.2.3\0",
}
local SENDERS = { "Brakk", "Brakk-Realm", "", "x", string.rep("n", 200), "|cffff0000Evil|r", "Brakk Surname", "Монра", "名前" }
local CHANNELS = { "PARTY", "RAID", "INSTANCE_CHAT", "GUILD", "WHISPER", "SAY", "", "party", "CHANNEL" }
local PREFIXES = { "WWT", "LS", "LibSpec", "BigWigs", "", "wwt", "WWT2" }

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b }, "instance")
    w:enterInstance({ me, b }, DUNGEON)
    return me, b
end

return {
    { "every prefix x channel x body x sender is ignored or handled without an error", function(w, t)
        local me = group(w)
        local env = me.env
        for _, prefix in ipairs(PREFIXES) do
            for _, channel in ipairs(CHANNELS) do
                for _, body in ipairs(BODIES) do
                    for _, sender in ipairs(SENDERS) do
                        me.fire("CHAT_MSG_ADDON", prefix, body, channel, sender)
                    end
                end
            end
        end
        t.eq(#me.errors, 0, tostring(me.errors[1]))
        env.issecretvalue = function(v) return v ~= nil and type(v) ~= "boolean" end
        for _, body in ipairs(BODIES) do
            me.fire("CHAT_MSG_ADDON", "WWT", body, "PARTY", "Brakk")
        end
        t.eq(#me.errors, 0, "secret: " .. tostring(me.errors[1]))
    end },

    { "a flood of claims and price lists does not stop the addon", function(w, t)
        local me, b = group(w)
        me.ns.db.announce = "on"
        for i = 1, 3000 do
            me.fire("CHAT_MSG_ADDON", "WWT", ("A:%d:%d:%d"):format(i, i * 7, i * 13), "PARTY", "Flooder" .. (i % 50))
            me.fire("CHAT_MSG_ADDON", "WWT", ("P:%d,%d,%d"):format(i, i * 100, 1), "PARTY", "Flooder" .. (i % 50))
        end
        t.eq(#me.errors, 0, tostring(me.errors[1]))
        w:encounter(1, "Glubtok")
        w:drop(1, World.item(25, "Worn Shortsword")):roll("Monra", "need", 90):roll("Brakk", "need", 10):finish("Monra")
        w:advance(30)
        t.has(World.screen(me), "1 item", "the roll window shows the drop")
        t.has(World.screen(me), "90")
        t.eq(#me.errors, 0, tostring(me.errors[1]))
        t.ok(b ~= nil)
    end },

    { "messages from yourself are not read as another player's", function(w, t)
        local me = group(w)
        me.fire("CHAT_MSG_ADDON", "WWT", "V:99.0.0", "PARTY", "Monra")
        me.fire("CHAT_MSG_ADDON", "WWT", "V:99.0.0", "PARTY", "Monra-Realm")
        t.eq(#me.errors, 0)
        local printed = table.concat(me.said or {}, " ")
        t.lacks(printed, "99.0.0")
    end },
}
