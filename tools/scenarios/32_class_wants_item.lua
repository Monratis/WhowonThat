-- Being able to use a stat is not wanting the item: a hunter takes intellect for mana, but an intellect and spell
-- power orb or staff is a caster's item and gets the auto Greed for items your class would not use.
local World = require("world")

-- Stat choices follow Icy Veins' WoW Forever stat priority pages for every spec.
local ORB, STAFF, MAIL, INT_MAIL, PLAIN_ORB = 3201, 3202, 3203, 3204, 3205
local STR_PLATE, CASTER_PLATE, AGI_LEATHER, INT_LEATHER, CASTER_LEATHER = 3206, 3207, 3208, 3209, 3210
local STR_INT_MAIL, AGI_MAIL, STR_MAIL, CASTER_CLOTH, AGI_CLOTH = 3211, 3212, 3213, 3214, 3215
local HEAL_CLOTH, STAM_RING, AGI_INT_LEATHER, CASTER_MAIL, HEAL_PLATE = 3216, 3217, 3218, 3219, 3220

local function link(id, name)
    return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or "Item") .. "]|h|r"
end

local CASTER_STATS = { ITEM_MOD_INTELLECT_SHORT = 8, ITEM_MOD_SPELL_POWER_SHORT = 12 }
local ITEMS = {
    [ORB] = { classID = 4, subClassID = 0, equipLoc = "INVTYPE_HOLDABLE", stats = CASTER_STATS },
    [STAFF] = { classID = 2, subClassID = 10, equipLoc = "INVTYPE_2HWEAPON", stats = CASTER_STATS },
    [MAIL] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_CHEST",
        stats = { ITEM_MOD_AGILITY_SHORT = 8, ITEM_MOD_INTELLECT_SHORT = 6 } },
    [INT_MAIL] = { classID = 4, subClassID = 3, equipLoc = "INVTYPE_CHEST",
        stats = { ITEM_MOD_INTELLECT_SHORT = 6 } },
    [PLAIN_ORB] = { classID = 4, subClassID = 0, equipLoc = "INVTYPE_HOLDABLE",
        stats = { ITEM_MOD_STAMINA_SHORT = 6 } },
}
local function armor(id, subClassID, stats)
    ITEMS[id] = { classID = 4, subClassID = subClassID, equipLoc = "INVTYPE_CHEST", stats = stats }
end
local CLOTH, LEATHER, MAIL_ARMOR, PLATE = 1, 2, 3, 4
armor(STR_PLATE, PLATE, { ITEM_MOD_STRENGTH_SHORT = 10 })
armor(CASTER_PLATE, PLATE, CASTER_STATS)
armor(HEAL_PLATE, PLATE, { ITEM_MOD_INTELLECT_SHORT = 8, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 20 })
armor(AGI_LEATHER, LEATHER, { ITEM_MOD_AGILITY_SHORT = 10 })
armor(INT_LEATHER, LEATHER, { ITEM_MOD_INTELLECT_SHORT = 10 })
armor(CASTER_LEATHER, LEATHER, CASTER_STATS)
armor(AGI_INT_LEATHER, LEATHER, { ITEM_MOD_AGILITY_SHORT = 8, ITEM_MOD_INTELLECT_SHORT = 6 })
armor(STR_INT_MAIL, MAIL_ARMOR, { ITEM_MOD_STRENGTH_SHORT = 8, ITEM_MOD_INTELLECT_SHORT = 8 })
armor(AGI_MAIL, MAIL_ARMOR, { ITEM_MOD_AGILITY_SHORT = 10 })
armor(STR_MAIL, MAIL_ARMOR, { ITEM_MOD_STRENGTH_SHORT = 10 })
armor(CASTER_MAIL, MAIL_ARMOR, CASTER_STATS)
armor(CASTER_CLOTH, CLOTH, CASTER_STATS)
armor(AGI_CLOTH, CLOTH, { ITEM_MOD_AGILITY_SHORT = 10, ITEM_MOD_STRENGTH_SHORT = 5 })
armor(HEAL_CLOTH, CLOTH, { ITEM_MOD_INTELLECT_SHORT = 8, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 20 })
ITEMS[STAM_RING] = { classID = 4, subClassID = 0, equipLoc = "INVTYPE_FINGER",
    stats = { ITEM_MOD_STAMINA_SHORT = 10 } }

-- Would the class use the item? { class, item, expected, why }
local CLASS_CASES = {
    { "HUNTER", AGI_MAIL, true, "agility is the hunter's stat" },
    { "HUNTER", AGI_INT_LEATHER, true, "agility with intellect (Careful Aim)" },
    { "HUNTER", INT_MAIL, true, "intellect alone: a maybe, never blamed" },
    { "HUNTER", CASTER_MAIL, false, "intellect with spell power is a caster's" },
    { "HUNTER", STR_MAIL, false, "strength does nothing for a hunter" },
    { "HUNTER", STR_PLATE, false, "plate is too heavy" },
    { "WARRIOR", STR_PLATE, true, "strength plate" },
    { "WARRIOR", CASTER_PLATE, false, "spell power plate is a paladin's" },
    { "WARRIOR", HEAL_PLATE, false, "healing plate is a paladin's" },
    { "WARRIOR", AGI_LEATHER, true, "agility helps a warrior" },
    { "WARRIOR", INT_LEATHER, false, "intellect does nothing for a warrior" },
    { "ROGUE", AGI_LEATHER, true, "agility leather" },
    { "ROGUE", AGI_INT_LEATHER, true, "agility with a stray intellect" },
    { "ROGUE", CASTER_LEATHER, false, "caster leather" },
    { "ROGUE", INT_LEATHER, false, "intellect leather" },
    { "PALADIN", CASTER_PLATE, true, "protection and retribution take spell power and intellect" },
    { "PALADIN", HEAL_PLATE, true, "holy" },
    { "PALADIN", STR_PLATE, true, "strength plate" },
    { "PALADIN", AGI_LEATHER, true, "retribution takes agility" },
    { "SHAMAN", STR_INT_MAIL, true, "enhancement: strength and intellect" },
    { "SHAMAN", CASTER_MAIL, true, "elemental" },
    { "SHAMAN", AGI_MAIL, true, "agility alone: a maybe for enhancement" },
    { "DRUID", AGI_LEATHER, true, "feral" },
    { "DRUID", CASTER_LEATHER, true, "balance" },
    { "DRUID", HEAL_CLOTH, true, "restoration" },
    { "MAGE", CASTER_CLOTH, true, "caster cloth" },
    { "MAGE", HEAL_CLOTH, true, "intellect with healing: a maybe" },
    { "MAGE", AGI_CLOTH, false, "agility and strength cloth" },
    { "MAGE", AGI_LEATHER, false, "leather is too heavy" },
    { "WARLOCK", ORB, true, "caster orb" },
    { "PRIEST", HEAL_CLOTH, true, "healer cloth" },
    { "PRIEST", STAM_RING, true, "stamina only: anyone" },
    { "HUNTER", STAM_RING, true, "stamina only: anyone" },
}

-- Does the item fit this spec (talent group in talent window order)? { class, spec, item, expected, why }
local SPEC_CASES = {
    { "HUNTER", 3, CASTER_MAIL, false, "survival is a melee hunter, still not a caster" },
    { "HUNTER", 1, AGI_INT_LEATHER, true, "beast mastery" },
    { "PALADIN", 2, CASTER_PLATE, true, "protection scales with spell power" },
    { "PALADIN", 3, CASTER_PLATE, true, "retribution's Holy Shock build" },
    { "PALADIN", 1, STR_PLATE, false, "holy has no use for strength" },
    { "PALADIN", 3, HEAL_PLATE, true, "intellect gives retribution spell power (Champion of the Light)" },
    { "WARRIOR", 1, CASTER_PLATE, false, "arms has no use for spell power" },
    { "SHAMAN", 2, STR_INT_MAIL, true, "enhancement" },
    { "SHAMAN", 2, CASTER_MAIL, true, "enhancement's Fire Nova uses spell power: a maybe" },
    { "SHAMAN", 2, AGI_MAIL, true, "agility alone: a maybe" },
    { "SHAMAN", 3, STR_MAIL, false, "restoration has no use for strength" },
    { "SHAMAN", 1, STR_INT_MAIL, true, "elemental takes the intellect" },
    { "DRUID", 2, AGI_LEATHER, true, "feral" },
    { "DRUID", 2, CASTER_LEATHER, false, "feral has no use for spell power" },
    { "DRUID", 2, INT_LEATHER, false, "feral has no use for intellect" },
    { "DRUID", 1, AGI_LEATHER, false, "balance has no use for agility" },
    { "DRUID", 3, HEAL_CLOTH, true, "restoration" },
    { "PRIEST", 3, CASTER_CLOTH, true, "shadow" },
    { "PRIEST", 3, HEAL_CLOTH, true, "intellect with healing: a maybe for shadow" },
}

local function hunter(w)
    local me = w:addClient({ name = "Monra", class = "HUNTER", items = ITEMS,
        savedVariables = { autoUnusable = "greed" } })
    local other = w:addClient({ name = "Brakk", class = "MAGE", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    return me
end

local function rolledById(c)
    local ids = {}
    for _, r in ipairs(c.rolledOn) do
        ids[r.id] = r.kind
    end
    return ids
end

return {
    { "a hunter: caster orb and staff get Greed, agility mail is left to the player", function(w, t)
        local me = hunter(w)
        me.startRoll(1, link(ORB, "Caster Orb"), 60)
        me.startRoll(2, link(STAFF, "Caster Staff"), 60)
        me.startRoll(3, link(MAIL, "Hunter Mail"), 60)
        me.startRoll(4, link(INT_MAIL, "Intellect Mail"), 60)
        me.startRoll(5, link(PLAIN_ORB, "Stamina Orb"), 60)
        for _ = 1, 15 do
            w:advance(1)
        end
        local ids = rolledById(me)
        t.eq(ids[1], 2, "the orb: Greed")
        t.eq(ids[2], 2, "the staff: Greed")
        t.eq(ids[3], nil, "agility mail is a hunter's")
        t.eq(ids[4], nil, "intellect-only mail is a maybe: left to the player")
        t.eq(ids[5], 2, "a held in off-hand item is never a hunter's")
        t.has(World.chatText(me, 1), "your class would not use it")
        t.eq(#me.errors, 0)
    end },

    { "a caster orb gets Greed even when Pawn calls it an upgrade for the hunter", function(w, t)
        local me = hunter(w)
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(l) return { Link = l } end
        me.env.PawnIsItemAnUpgrade = function()
            return { { ScaleName = "Beast Mastery", PercentUpgrade = 100 } } -- the off hand is empty
        end
        me.startRoll(1, link(ORB, "Caster Orb"), 60)
        me.startRoll(2, link(MAIL, "Hunter Mail"), 60)
        for _ = 1, 15 do
            w:advance(1)
        end
        local ids = rolledById(me)
        t.eq(ids[1], 2, "the orb: Greed")
        t.eq(ids[2], nil, "a real upgrade is still left to the player")
        t.eq(#me.errors, 0)
    end },

    { "below the value: gear you would never wear gets Greed, even bind on pickup and marked by Pawn", function(w, t)
        local me = w:addClient({ name = "Monra", class = "HUNTER", items = ITEMS,
            savedVariables = { autoGreedBelow = 20 } })
        local other = w:addClient({ name = "Brakk", class = "MAGE", items = ITEMS })
        w:formGroup({ me, other })
        w:advance(1)
        for _, id in ipairs({ ORB, MAIL, STR_PLATE }) do
            ITEMS[id].sellPrice = 500
        end
        ITEMS[AGI_MAIL].sellPrice = 90000
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(l) return { Link = l } end
        me.env.PawnIsItemAnUpgrade = function() return { { ScaleName = "Beast Mastery", PercentUpgrade = 100 } } end
        me.startRoll(1, link(ORB, "Caster Orb"), 60, { bop = true })
        me.startRoll(2, link(MAIL, "Hunter Mail"), 60)
        me.startRoll(3, link(STR_PLATE, "Plate"), 60, { bop = true })
        me.startRoll(4, link(CASTER_MAIL, "Pricey Caster Mail"), 60)
        for _ = 1, 15 do
            w:advance(1)
        end
        local ids = rolledById(me)
        t.eq(ids[1], 2, "a caster orb under the value: Greed, the bind confirmed")
        t.eq(ids[2], nil, "cheap, but a hunter's upgrade: left to the player")
        t.eq(ids[3], 2, "plate a hunter cannot wear: Greed")
        t.eq(ids[4], nil, "no known value: left to the player")
        t.eq(#me.confirmed, 2, "both binds confirmed")
        t.has(World.chatText(me, 1), "Caster Orb")
        t.eq(#me.errors, 0)
    end },

    { "below the value: gear for another spec than yours gets Greed, your own spec's is kept", function(w, t)
        local me = w:addClient({ name = "Monra", class = "SHAMAN", items = ITEMS,
            savedVariables = { autoGreedBelow = 20 } })
        local other = w:addClient({ name = "Brakk", class = "MAGE", items = ITEMS })
        w:formGroup({ me, other })
        w:advance(1)
        me.ns.specs.Monra = 3 -- restoration
        ITEMS[STR_MAIL].sellPrice, ITEMS[HEAL_CLOTH].sellPrice = 500, 500
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(l) return { Link = l } end
        me.env.PawnIsItemAnUpgrade = function() return { { ScaleName = "Restoration", PercentUpgrade = 0.1 } } end
        me.startRoll(1, link(STR_MAIL, "Strength Mail"), 60, { bop = true })
        me.startRoll(2, link(HEAL_CLOTH, "Healer Robe"), 60)
        for _ = 1, 15 do
            w:advance(1)
        end
        local ids = rolledById(me)
        t.eq(ids[1], 2, "strength mail for a restoration shaman: Greed")
        t.eq(ids[2], nil, "a healer's upgrade is left to the player")
        t.eq(#me.errors, 0)
    end },

    { "a caster orb is still a mage's own item", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS,
            savedVariables = { autoUnusable = "greed" } })
        local other = w:addClient({ name = "Brakk", class = "HUNTER", items = ITEMS })
        w:formGroup({ me, other })
        w:advance(1)
        me.startRoll(1, link(ORB, "Caster Orb"), 60)
        for _ = 1, 15 do
            w:advance(1)
        end
        t.eq(#me.rolledOn, 0)
        t.ok(me.ns.CanClassUse("MAGE", link(ORB)), "a mage wants it")
        t.ok(not me.ns.CanClassUse("HUNTER", link(ORB)), "a hunter does not")
        t.ok(not me.ns.CanClassUse("WARRIOR", link(STAFF)), "nor a warrior")
        t.ok(me.ns.CanClassUse("SHAMAN", link(STAFF)), "a shaman does")
    end },

    { "every class: which items it would use, per WoW Forever stat priorities", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        for _, case in ipairs(CLASS_CASES) do
            local class, item, expected, why = case[1], case[2], case[3], case[4]
            t.eq(me.ns.CanClassUse(class, link(item)), expected, class .. " " .. item .. ": " .. why)
        end
        t.eq(#me.errors, 0)
    end },

    { "every hybrid spec: which items fit it", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS })
        for _, case in ipairs(SPEC_CASES) do
            local class, spec, item, expected, why = case[1], case[2], case[3], case[4], case[5]
            t.eq(me.ns.FitsSpec(class, spec, link(item)), expected,
                class .. " spec " .. spec .. " " .. item .. ": " .. why)
        end
        t.eq(#me.errors, 0)
    end },}
