-- The auto roll delay setting: how long the countdown on a button runs before the auto Greed (20 seconds unless
-- the player picks another value; never longer than the roll has left).
local World = require("world")

local CHEAP = 3901

local function link(id, name)
    return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or "Item") .. "]|h|r"
end

local ITEMS = {
    [CHEAP] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 500,
        stats = { ITEM_MOD_INTELLECT_SHORT = 3 } },
}

local function group(w, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = saved })
    local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    return me
end

local function wait(w, seconds)
    for _ = 1, seconds do
        w:advance(1)
    end
end

return {
    { "a fresh install waits 20 seconds before the auto Greed", function(w, t)
        -- false is not a number: the addon puts its default back, as for a new install
        local me = group(w, { autoGreedBelow = 20, autoDelay = false })
        t.eq(me.ns.db.autoDelay, 20)
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 60)
        wait(w, 18)
        t.eq(#me.rolledOn, 0, "still counting down after 18 s")
        wait(w, 4)
        t.eq(#me.rolledOn, 1)
        t.eq(me.rolledOn[1].kind, 2, "Greed")
        t.eq(#me.errors, 0)
    end },

    { "a shorter delay set by the player rolls sooner", function(w, t)
        local me = group(w, { autoGreedBelow = 20, autoDelay = 5 })
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 60)
        wait(w, 3)
        t.eq(#me.rolledOn, 0, "still counting down after 3 s")
        wait(w, 4)
        t.eq(#me.rolledOn, 1)
        t.eq(#me.errors, 0)
    end },

    { "a delay longer than the roll has left is cut short, so the Greed still gets in", function(w, t)
        local me = group(w, { autoGreedBelow = 20, autoDelay = 60 })
        me.startRoll(1, link(CHEAP, "Cheap Gloves"), 30)
        wait(w, 29)
        t.eq(#me.rolledOn, 1, "rolled before the roll ended")
        t.eq(#me.errors, 0)
    end },

    { "a saved value outside the range is put back to the default", function(w, t)
        local me = group(w, { autoDelay = 500 })
        t.eq(me.ns.db.autoDelay, 20)
        t.eq(#me.errors, 0)
    end },
}
