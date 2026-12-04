-- With "Auto Greed on items worth less than" set, no rule Greeds an item worth that much or more: not the junk rule
-- (materials, gems, much lower item level) and not the rule for gear your class would not use.
local World = require("world")

local CHEAP_GEM, PRICEY_GEM, PRICEY_CLOTH, PRICEY_MAIL, CHEAP_MAIL, PRICEY_OLD, NO_VALUE_GEM =
    4101, 4102, 4103, 4104, 4105, 4106, 4107

local function link(id, name)
    return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or "Item") .. "]|h|r"
end

local ITEMS = {
    [CHEAP_GEM] = { classID = 3, subClassID = 0, ilvl = 60, sellPrice = 500 },
    [PRICEY_GEM] = { classID = 3, subClassID = 0, ilvl = 60, sellPrice = 90000 },
    [NO_VALUE_GEM] = { classID = 3, subClassID = 0, ilvl = 60 },
    [PRICEY_CLOTH] = { classID = 7, subClassID = 5, ilvl = 60, sellPrice = 90000 },
    [PRICEY_MAIL] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_CHEST", sellPrice = 90000,
        stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
    [CHEAP_MAIL] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_CHEST", sellPrice = 500,
        stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
    [PRICEY_OLD] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 20, sellPrice = 90000,
        stats = { ITEM_MOD_INTELLECT_SHORT = 3 } },
    [4199] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 60 },
}

local function group(w, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = saved,
        equipped = { [10] = link(4199, "Worn Gloves") } })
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

local function rolledIds(c)
    local ids = {}
    for _, r in ipairs(c.rolledOn) do
        ids[r.id] = r.kind
    end
    return ids
end

return {
    { "junk worth more than the set value is left to the player", function(w, t)
        local me = group(w, { autoGreedBelow = 20, autoJunk = true })
        me.startRoll(1, link(CHEAP_GEM, "Malachite"), 60)
        me.startRoll(2, link(PRICEY_GEM, "Star Ruby"), 60)
        me.startRoll(3, link(PRICEY_CLOTH, "Runecloth Bolt"), 60)
        me.startRoll(4, link(PRICEY_OLD, "Old Gloves"), 60)
        me.startRoll(5, link(NO_VALUE_GEM, "Plain Stone"), 60)
        wait(w, 15)
        local ids = rolledIds(me)
        t.eq(ids[1], 2, "cheap gem: Greed")
        t.eq(ids[2], nil, "expensive gem: left to you")
        t.eq(ids[3], nil, "expensive material: left to you")
        t.eq(ids[4], nil, "expensive old gear: left to you")
        t.eq(ids[5], 2, "a gem with no known value: Greed")
        t.eq(#me.errors, 0)
    end },

    { "gear your class cannot use worth more than the set value gets no Greed", function(w, t)
        local me = group(w, { autoGreedBelow = 20, autoUnusable = "greed" })
        me.startRoll(1, link(PRICEY_MAIL, "Heavy Mail"), 60)
        me.startRoll(2, link(CHEAP_MAIL, "Rusty Mail"), 60)
        wait(w, 15)
        local ids = rolledIds(me)
        t.eq(ids[1], nil, "expensive: left to you")
        t.eq(ids[2], 2, "cheap: Greed")
        t.eq(#me.errors, 0)
    end },

    { "with no value set the other rules work as before", function(w, t)
        local me = group(w, { autoGreedBelow = 0, autoJunk = true, autoUnusable = "greed" })
        me.startRoll(1, link(PRICEY_GEM, "Star Ruby"), 60)
        me.startRoll(2, link(PRICEY_MAIL, "Heavy Mail"), 60)
        wait(w, 15)
        local ids = rolledIds(me)
        t.eq(ids[1], 2)
        t.eq(ids[2], 2)
        t.eq(#me.errors, 0)
    end },
}
