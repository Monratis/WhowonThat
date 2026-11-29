-- The ninja loot check: which class may Need which item. Forever uses classic-style stats, so hybrids use more
-- than one primary stat (a shaman needs strength, agility and intellect gear alike).
local World = require("world")

local STR, AGI, INT = 1001, 1002, 1003
local MAIL, PLATE, SHIELD, BOW, WAND = 1004, 1005, 1006, 1007, 1008

local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[Item]|h|r" end

local function client(w)
    return w:addClient({ name = "Monra", class = "MAGE", items = {
        [STR] = { classID = 4, subClassID = 2, equipLoc = "INVTYPE_HAND", stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
        [AGI] = { classID = 4, subClassID = 2, equipLoc = "INVTYPE_HAND", stats = { ITEM_MOD_AGILITY_SHORT = 8 } },
        [INT] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", stats = { ITEM_MOD_INTELLECT_SHORT = 8 } },
        [MAIL] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_CHEST", stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
        [PLATE] = { classID = 4, subClassID = 4, equipLoc = "INVTYPE_CHEST", stats = { ITEM_MOD_STRENGTH_SHORT = 8 } },
        [SHIELD] = { classID = 4, subClassID = 6, equipLoc = "INVTYPE_SHIELD", stats = {} },
        [BOW] = { classID = 2, subClassID = 2, equipLoc = "INVTYPE_RANGED", stats = { ITEM_MOD_AGILITY_SHORT = 5 } },
        [WAND] = { classID = 2, subClassID = 19, equipLoc = "INVTYPE_RANGEDRIGHT", stats = {} },
    } })
end

local function can(c, class, id) return c.ns.CanClassUse(class, link(id)) end

return {
    { "a shaman may Need strength, agility and intellect gear, mail and shields", function(w, t)
        local c = client(w)
        for _, id in ipairs({ STR, AGI, INT, MAIL, SHIELD }) do t.eq(can(c, "SHAMAN", id), true) end
        t.eq(can(c, "SHAMAN", PLATE), false)
        t.eq(can(c, "SHAMAN", BOW), false)
    end },
    { "druids use every primary stat, but not mail", function(w, t)
        local c = client(w)
        for _, id in ipairs({ STR, AGI, INT }) do t.eq(can(c, "DRUID", id), true) end
        t.eq(can(c, "DRUID", MAIL), false)
    end },
    { "warriors take agility, rogues strength, hunters intellect, paladins all three", function(w, t)
        local c = client(w)
        t.eq(can(c, "WARRIOR", AGI), true)
        t.eq(can(c, "WARRIOR", INT), false)
        t.eq(can(c, "ROGUE", STR), true)
        t.eq(can(c, "ROGUE", INT), false)
        t.eq(can(c, "HUNTER", INT), true)
        t.eq(can(c, "HUNTER", STR), false)
        for _, id in ipairs({ STR, AGI, INT }) do t.eq(can(c, "PALADIN", id), true) end
    end },
    { "weapon types, off-hand weapons and relics follow each class's Forever rules", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE", items = {
            [2001] = { classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON" },        -- one-hand sword
            [2002] = { classID = 2, subClassID = 0, equipLoc = "INVTYPE_WEAPONOFFHAND" }, -- off-hand axe
            [2003] = { classID = 4, subClassID = 9, equipLoc = "INVTYPE_RELIC" },         -- totem
            [2004] = { classID = 2, subClassID = 0, equipLoc = "INVTYPE_WEAPON" },        -- one-hand axe
        } })
        t.eq(can(c, "SHAMAN", 2001), false)
        t.eq(can(c, "ROGUE", 2001), true)
        t.eq(can(c, "SHAMAN", 2002), false)
        t.eq(can(c, "WARRIOR", 2002), true)
        t.eq(can(c, "SHAMAN", 2003), true)
        t.eq(can(c, "DRUID", 2003), false)
        t.eq(can(c, "ROGUE", 2004), true)
        t.eq(can(c, "SHAMAN", 2004), true)
    end },
    { "casters still get flagged for strength and agility gear", function(w, t)
        local c = client(w)
        t.eq(can(c, "PRIEST", INT), true)
        t.eq(can(c, "PRIEST", STR), false)
        t.eq(can(c, "MAGE", AGI), false)
        t.eq(can(c, "MAGE", WAND), true)
        t.eq(can(c, "WARLOCK", PLATE), false)
    end },
}
