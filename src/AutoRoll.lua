-- Who Won That: optional auto roll rules for the roll buttons. Every rule is off until the player turns it on.
--  * Cheap items: Greed on items worth less than a set value (needs an item value: a price addon or a vendor price).
--  * Items your class would not use (the ones a Need would flag as ninja loot): Greed or Pass.
--  * Junk: materials, gems and consumables (often with no known value), Forever's supply crates (Waylaid Supplies),
--    and gear at least JUNK_ILVL_GAP item levels below what you wear in every slot it fits: Greed.
-- The addon never rolls Need for you. An auto roll waits AUTO_DELAY seconds with a countdown on its button, so the
-- player can still pick by hand; the countdown is drawn and fired by LootFrames. Items on the wishlist, Pawn
-- upgrades and a Greed on a bind on pickup item (it would ask to bind) are always left to the player.
local _, ns = ...

local L = ns.L
local UsableName = ns.UsableName

local GREED, PASS = 2, 0
local AUTO_DELAY = 10 -- seconds the player has to choose before the auto roll

-- Item classes that are never worn: consumables, gems, reagents, trade goods, item enhancements. Recipes and
-- miscellaneous (mounts, pets) are not here: a player may well want to Need those.
local MATERIAL_CLASS = { [0] = true, [3] = true, [5] = true, [7] = true, [8] = true }

-- WoW Forever's supply crates (filled with materials for Merchant's Favor and supply reputation), by the words in
-- their names as an English client shows them (the way Mastercraft finds them). Not "Supply Crate": that matches
-- unrelated quest items.
local CRATE_WORDS = { "waylaid supplies", "supply shipment" }

local function IsCrate(link)
    local name = link:match("|h%[(.-)%]|h")
    if not name then
        return false
    end
    name = name:lower()
    for _, word in ipairs(CRATE_WORDS) do
        if name:find(word, 1, true) then
            return true
        end
    end
    return false
end

-- How many item levels below your gear an item has to be to count as junk: a few levels mean little next to its
-- stats, so only a clear gap does.
local JUNK_ILVL_GAP = 15

-- The equipment slots an item can go into (by its equip location). Shirts and tabards are left out: their item
-- level says nothing.
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local function MyClass()
    if not UnitClass then
        return nil
    end
    local _, class = UnitClass("player")
    return type(class) == "string" and class or nil
end

local function ItemLevel(link)
    local detailed = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if detailed then
        local ok, level = pcall(detailed, link)
        if ok and type(level) == "number" and level > 0 then
            return level
        end
    end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo then
        local ok, _, _, _, level = pcall(getInfo, link)
        if ok and type(level) == "number" and level > 0 then
            return level
        end
    end
    return nil
end

-- The item's class and equip location, or nil while the client does not know it.
local function ItemKind(link)
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then
        return nil
    end
    local ok, _, _, _, equipLoc, _, classID = pcall(getInfo, link)
    if not ok or type(classID) ~= "number" then
        return nil
    end
    return classID, equipLoc
end

local MAIN_HAND, OFF_HAND = 16, 17

-- The item in a slot. An empty off hand next to a two-hander counts as that two-hander: a one-handed item would
-- replace it, so the off hand is not really free.
local function WornLink(slot)
    local ok, worn = pcall(GetInventoryItemLink, "player", slot)
    if ok and type(worn) == "string" then
        return worn
    end
    if slot == OFF_HAND then
        local okMain, main = pcall(GetInventoryItemLink, "player", MAIN_HAND)
        if okMain and type(main) == "string" and select(2, ItemKind(main)) == "INVTYPE_2HWEAPON" then
            return main
        end
    end
    return nil
end

-- The lowest item level you wear among the slots the item fits, or nil when one of them is empty (anything
-- fills an empty slot) or its level is not known yet.
local function WornLevel(slots)
    if not GetInventoryItemLink then
        return nil
    end
    local lowest
    for _, slot in ipairs(slots) do
        local worn = WornLink(slot)
        local level = worn and ItemLevel(worn) or nil
        if not level then
            return nil
        end
        lowest = (not lowest or level < lowest) and level or lowest
    end
    return lowest
end

-- Why the item is junk for you (a reason for the chat line), or nil when it is not or the client cannot tell yet.
local function JunkReason(link)
    if IsCrate(link) then
        return L("auto_why_crate")
    end
    local classID, equipLoc = ItemKind(link)
    if not classID then
        return nil
    end
    if MATERIAL_CLASS[classID] then
        return L("auto_why_material")
    end
    local slots = SLOTS[equipLoc]
    if not slots then
        return nil
    end
    local level, worn = ItemLevel(link), WornLevel(slots)
    if level and worn and worn - level >= JUNK_ILVL_GAP then
        return L("auto_why_lower", level, worn)
    end
    return nil
end

-- The roll an active rule picks for this item (GREED or PASS) and why, or nil to leave it to the player.
-- info: what GetLootRollItemInfo gave (5 = bind on pickup, 7 = can Greed).
local function Decide(link, info)
    local db = ns.db
    if not (db and UsableName(link) and type(info) == "table") then
        return nil
    end
    if ns.Wishlist.Has(link) or ns.MaybeUpgrade(link) then
        return nil
    end
    local canGreed = info[7] == true and info[5] ~= true
    local unusable = db.autoUnusable
    if unusable == "greed" or unusable == "pass" then
        local class = MyClass()
        if class and not ns.CanClassUse(class, link) then
            if unusable == "pass" then
                return PASS, L("auto_why_unusable")
            elseif canGreed then
                return GREED, L("auto_why_unusable")
            end
        end
    end
    if db.autoJunk and canGreed then
        local why = JunkReason(link)
        if why then
            return GREED, why
        end
    end
    local below = tonumber(db.autoGreedBelow) or 0
    if below > 0 and canGreed then
        local price = ns.ItemPrice(link, true)
        if price and price < below * 100 then
            return GREED, L("auto_why_cheap", ns.FormatMoney(below * 100))
        end
    end
    return nil
end

-- Any rule on at all (nothing to check otherwise).
local function Active()
    local db = ns.db
    return db ~= nil and ((tonumber(db.autoGreedBelow) or 0) > 0 or db.autoJunk == true
        or db.autoUnusable == "greed" or db.autoUnusable == "pass")
end

-- ===== shared with the other files =====
ns.AutoRoll = { Decide = Decide, Active = Active, DELAY = AUTO_DELAY }
