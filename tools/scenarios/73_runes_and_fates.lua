-- The auto roll rule for scourgestones and runes, and the switch for the highlight of a roll of 100 or of 1.
local World = require("world")
local item = World.item

local CORRUPTOR, DARK_RUNE, DEMONIC, OTHER = 12843, 20520, 12662, 3001

local ITEMS = {
    [CORRUPTOR] = { classID = 12, sellPrice = 0, bop = true },
    [DARK_RUNE] = { classID = 0, sellPrice = 900000 }, -- far over the value limit of the cheap rule
    [DEMONIC] = { classID = 0, sellPrice = 900000, bop = true },
    [OTHER] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 900000 },
}

local function group(w, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = saved })
    w:formGroup({ me, w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS }) })
    w:advance(1)
    return me
end

local function rolled(w, me, ids)
    for i, id in ipairs(ids) do
        me.startRoll(i, item(id, "Item " .. id), 60, { bop = ITEMS[id].bop })
    end
    for _ = 1, 25 do
        w:advance(1)
    end
    local out = {}
    for _, r in ipairs(me.rolledOn) do
        out[r.id] = r.kind
    end
    return out
end

local IDS = { CORRUPTOR, DARK_RUNE, DEMONIC, OTHER }

return {
    { "runes rule: Greed by default", function(w, t)
        local me = group(w)
        t.eq(me.ns.db.autoRunes, "greed")
        local got = rolled(w, me, { CORRUPTOR })
        t.eq(got[1], 2)
        t.eq(#me.errors, 0)
    end },
    { "runes rule: Greed on them whatever their value, nothing else", function(w, t)
        local me = group(w, { autoRunes = "greed" })
        local got = rolled(w, me, IDS)
        t.eq(got[1], 2, "scourgestone")
        t.eq(got[2], 2, "Dark Rune")
        t.eq(got[3], 2, "Demonic Rune")
        t.eq(got[4], nil, "another item")
        t.eq(#me.errors, 0)
    end },
    { "runes rule: the old default (off) is switched on once, a later off stays", function(w, t)
        local me = group(w, { autoRunes = "off" })
        t.eq(me.ns.db.autoRunes, "greed")
        local kept = w:addClient({ name = "Kept", class = "MAGE",
            savedVariables = { autoRunes = "off", autoRunesDefault = true } })
        w:advance(1)
        t.eq(kept.ns.db.autoRunes, "off")
        t.eq(#me.errors + #kept.errors, 0)
    end },
    { "runes rule: Pass when chosen", function(w, t)
        local me = group(w, { autoRunes = "pass" })
        local got = rolled(w, me, IDS)
        t.eq(got[1], 0)
        t.eq(got[2], 0)
        t.eq(got[3], 0)
        t.eq(got[4], nil)
        t.eq(#me.errors, 0)
    end },
    { "100 and 1: no alert and no gold or ash row when switched off", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollFates = false } })
        local other = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local dungeon = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
            encounters = { { id = 1, name = "Glubtok" } } }
        w:formGroup({ me, other }, "instance")
        w:enterInstance({ me, other }, dungeon)
        w:encounter(1, "Glubtok")
        w:drop(1, item(101, "Sword", "0070dd")):roll("Monra", "need", 1):roll("Brakk", "need", 100):finish("Brakk")
        w:advance(0.05)
        local win = me.env.WhoWonThatRollWindow
        win:GetScript("OnUpdate")(win, 0.05)
        t.eq(win.hundred.at, nil)
        t.eq(win.one.at, nil)
        for _, f in ipairs(me.frames) do
            if f.numBg and f.drumIn then
                t.ok(not f.goldOn and not f.ashOn, "plain rows")
            end
        end
        t.eq(#me.errors, 0)
    end },
}
