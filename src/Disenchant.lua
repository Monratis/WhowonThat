-- Who Won That: what an item gives when it is disenchanted, so a soulbound item (which cannot go to the auction
-- house) can be valued by its materials. The table is the classic one for items up to level 60 (WoW Forever's
-- items): by quality, weapon or armor and item level, each result with its chance and its usual amount.
local _, ns = ...

local IsSecret = ns.IsSecret
local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local LESSER_MAGIC, GREATER_MAGIC, LESSER_ASTRAL, GREATER_ASTRAL = 10938, 10939, 10998, 11082
local LESSER_MYSTIC, GREATER_MYSTIC, LESSER_NETHER, GREATER_NETHER = 11134, 11135, 11174, 11175
local LESSER_ETERNAL, GREATER_ETERNAL = 16202, 16203
local SMALL_GLIMMERING, LARGE_GLIMMERING, SMALL_GLOWING, LARGE_GLOWING = 10978, 11084, 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT, SMALL_BRILLIANT, LARGE_BRILLIANT = 11177, 11178, 14343, 14344
local NEXUS = 20725

local DISENCHANT_SPELL = 13262
local WEAPON, ARMOR = 2, 4

-- { highest item level of the bracket, { material, chance %, fewest, most }, ... }; the last bracket also covers
-- anything above it
local UNCOMMON_ARMOR = {
    { 15, { STRANGE, 80, 1, 2 }, { LESSER_MAGIC, 20, 1, 2 } },
    { 20, { STRANGE, 75, 2, 3 }, { GREATER_MAGIC, 20, 1, 2 }, { SMALL_GLIMMERING, 5, 1, 1 } },
    { 25, { STRANGE, 75, 4, 6 }, { LESSER_ASTRAL, 15, 1, 2 }, { SMALL_GLIMMERING, 10, 1, 1 } },
    { 30, { SOUL, 75, 1, 2 }, { GREATER_ASTRAL, 20, 1, 2 }, { LARGE_GLIMMERING, 5, 1, 1 } },
    { 35, { SOUL, 75, 2, 5 }, { LESSER_MYSTIC, 20, 1, 2 }, { SMALL_GLOWING, 5, 1, 1 } },
    { 40, { VISION, 75, 1, 2 }, { GREATER_MYSTIC, 20, 1, 2 }, { LARGE_GLOWING, 5, 1, 1 } },
    { 45, { VISION, 75, 2, 5 }, { LESSER_NETHER, 20, 1, 2 }, { SMALL_RADIANT, 5, 1, 1 } },
    { 50, { DREAM, 75, 1, 2 }, { GREATER_NETHER, 20, 1, 2 }, { LARGE_RADIANT, 5, 1, 1 } },
    { 55, { DREAM, 75, 2, 6 }, { LESSER_ETERNAL, 20, 1, 2 }, { SMALL_BRILLIANT, 5, 1, 1 } },
    { 60, { ILLUSION, 75, 1, 2 }, { GREATER_ETERNAL, 20, 1, 2 }, { LARGE_BRILLIANT, 5, 1, 1 } },
    { 65, { ILLUSION, 75, 2, 5 }, { GREATER_ETERNAL, 20, 2, 3 }, { LARGE_BRILLIANT, 5, 1, 1 } },
}
local UNCOMMON_WEAPON = {
    { 15, { LESSER_MAGIC, 80, 1, 2 }, { STRANGE, 20, 1, 2 } },
    { 20, { GREATER_MAGIC, 75, 1, 2 }, { STRANGE, 20, 2, 3 }, { SMALL_GLIMMERING, 5, 1, 1 } },
    { 25, { GREATER_MAGIC, 75, 1, 2 }, { STRANGE, 15, 4, 6 }, { SMALL_GLIMMERING, 10, 1, 1 } },
    { 30, { GREATER_MAGIC, 75, 1, 2 }, { SOUL, 20, 1, 2 }, { LARGE_GLIMMERING, 5, 1, 1 } },
    { 35, { LESSER_MYSTIC, 75, 1, 2 }, { SOUL, 20, 2, 5 }, { SMALL_GLOWING, 5, 1, 1 } },
    { 40, { GREATER_MYSTIC, 75, 1, 2 }, { VISION, 20, 1, 2 }, { LARGE_GLOWING, 5, 1, 1 } },
    { 45, { LESSER_NETHER, 75, 1, 2 }, { VISION, 20, 2, 5 }, { SMALL_RADIANT, 5, 1, 1 } },
    { 50, { GREATER_NETHER, 75, 1, 2 }, { DREAM, 20, 1, 2 }, { LARGE_RADIANT, 5, 1, 1 } },
    { 55, { LESSER_ETERNAL, 75, 1, 2 }, { DREAM, 20, 2, 5 }, { SMALL_BRILLIANT, 5, 1, 1 } },
    { 60, { GREATER_ETERNAL, 75, 1, 2 }, { ILLUSION, 20, 1, 2 }, { LARGE_BRILLIANT, 5, 1, 1 } },
    { 65, { GREATER_ETERNAL, 75, 2, 3 }, { ILLUSION, 20, 2, 5 }, { LARGE_BRILLIANT, 5, 1, 1 } },
}
local RARE = {
    { 25, { SMALL_GLIMMERING, 100, 1, 1 } },
    { 30, { LARGE_GLIMMERING, 100, 1, 1 } },
    { 35, { SMALL_GLOWING, 100, 1, 1 } },
    { 40, { LARGE_GLOWING, 100, 1, 1 } },
    { 45, { SMALL_RADIANT, 100, 1, 1 } },
    { 50, { LARGE_RADIANT, 100, 1, 1 } },
    { 55, { SMALL_BRILLIANT, 100, 1, 1 } },
    { 92, { LARGE_BRILLIANT, 99.5, 1, 1 }, { NEXUS, 0.5, 1, 1 } },
}
local EPIC = {
    { 45, { SMALL_RADIANT, 100, 2, 4 } },
    { 50, { LARGE_RADIANT, 100, 2, 4 } },
    { 55, { SMALL_BRILLIANT, 100, 2, 4 } },
    { 60, { NEXUS, 100, 1, 1 } },
    { 92, { NEXUS, 33, 1, 1 }, { NEXUS, 67, 2, 2 } },
}

local function TableFor(quality, classID)
    if quality == 2 then
        return classID == WEAPON and UNCOMMON_WEAPON or UNCOMMON_ARMOR
    elseif quality == 3 then
        return RARE
    elseif quality == 4 then
        return EPIC
    end
    return nil
end

-- The results of disenchanting an item as { { itemID, share }, ... }, where share is the expected amount per
-- disenchant (chance times the average count). nil for items that cannot be disenchanted (not a green, blue or
-- purple weapon or armor) or whose data the client has not loaded yet.
local function DisenchantResults(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(link) ~= "string" or not getInfo then
        return nil
    end
    local ok, _, _, quality, itemLevel, _, _, _, _, _, _, _, classID = pcall(getInfo, link)
    if not ok or type(quality) ~= "number" or type(itemLevel) ~= "number"
        or (classID ~= WEAPON and classID ~= ARMOR) then
        return nil
    end
    local brackets = TableFor(quality, classID)
    if not brackets then
        return nil
    end
    local chosen = brackets[#brackets]
    for _, bracket in ipairs(brackets) do
        if itemLevel <= bracket[1] then
            chosen = bracket
            break
        end
    end
    local results = {}
    for i = 2, #chosen do
        local material, chance, fewest, most = chosen[i][1], chosen[i][2], chosen[i][3], chosen[i][4]
        results[#results + 1] = { material, chance / 100 * (fewest + most) / 2 }
    end
    return results
end

-- True when this character knows Disenchant (has Enchanting). Only a plain "yes" counts: an older-style answer of 0,
-- or a table or string from another addon's replacement of these calls, must not give every character a disenchant
-- value (that once showed a 70 silver green as worth 2 gold).
-- Asked for every item that is priced (a bag addon prices each slot), so no list of the checks is built per call.
local function Knows(known)
    if type(known) ~= "function" then
        return false
    end
    local ok, yes = pcall(known, DISENCHANT_SPELL)
    return ok and not IsSecret(yes) and (yes == true or yes == 1)
end

local function CanDisenchant()
    return Knows(C_SpellBook and C_SpellBook.IsSpellKnown) or Knows(_G.IsPlayerSpell) or Knows(_G.IsSpellKnown)
end

-- ===== shared with the other files =====
ns.CanDisenchant, ns.DisenchantResults = CanDisenchant, DisenchantResults
