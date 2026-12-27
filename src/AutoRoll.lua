-- Who Won That: optional auto roll rules for the roll buttons. Every rule is off until the player turns it on.
--  * Cheap items: Greed on items worth less than a set value (needs an item value: a price addon or a vendor price).
--  * Items your class would not use (the ones a Need would flag as ninja loot): Greed or Pass.
--  * Junk: every gem (Malachite, Tiger's Eye...), material and consumable (often with no known value), poor quality
--    and miscellaneous odds and ends, Forever's supply crates (Waylaid Supplies), and gear at least JUNK_ILVL_GAP item
--    levels below what you wear in every slot it fits: Greed.
--  * Items marked as junk in Monra Bag System (only with that addon): Greed or Pass.
--  * Scourgestones and Dark / Demonic Runes (RUNES below): Greed or Pass, whatever they are worth.
-- The addon never rolls Need for you. An auto roll waits Delay() seconds (a setting) with a countdown on its button,
-- so the player can still pick by hand; the countdown is drawn and fired by LootFrames. Items on the wishlist are always
-- left to the player, and so are recipes for a profession you have and do not know yet, and Pawn upgrades, unless you would never wear the item (wrong class or spec). A Greed on a bind on pickup item (the game asks to bind) is only made for
-- junk that is not gear, for gear you would never wear and for items marked as junk in Monra Bag System: binding those
-- costs nothing; LootFrames confirms it.
local _, ns = ...

local PlainString = ns.PlainString
local L = ns.L
local UsableName = ns.UsableName

local GREED, PASS = 2, 0
local MIN_DELAY, MAX_DELAY = 3, 60 -- the range of the auto roll delay setting, in seconds

-- Item classes that are never worn: consumables, gems, reagents, trade goods, item enhancements. Recipes are not
-- here: a player may well want to Need those.
local MATERIAL_CLASS = { [0] = true, [3] = true, [5] = true, [7] = true, [8] = true }
-- Miscellaneous items are junk too (odds and ends, reagents, holiday items), except companion pets and mounts.
local MISC_CLASS = 15
local MISC_KEEP = { [2] = true, [5] = true }
local POOR = 0 -- quality of grey items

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

-- What the "runes" rule names, by item ID: Minion's, Invader's and Corruptor's Scourgestone, Demonic Rune, Dark Rune.
local RUNES = { [12840] = true, [12841] = true, [12843] = true, [12662] = true, [20520] = true }

-- The roll the rule makes ("greed" or "pass") for this item, or nil.
local function RuneRule(link)
    local choice = ns.db and ns.db.autoRunes
    if (choice == "greed" or choice == "pass") and RUNES[tonumber(link:match("|Hitem:(%d+)")) or 0] then
        return choice
    end
    return nil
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

-- The item's class, equip location and subclass, or nil while the client does not know it.
local function ItemKind(link)
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then
        return nil
    end
    local ok, _, _, _, equipLoc, _, classID, subClassID = pcall(getInfo, link)
    if not ok or type(classID) ~= "number" then
        return nil
    end
    return classID, equipLoc, subClassID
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

-- Gems, materials, crates and other odds and ends that are never worn: junk whatever their value, and safe to
-- bind. Gives the reason for the chat line, or nil.
local function OddsAndEnds(link, quality, classID, subClassID)
    if IsCrate(link) then
        return L("auto_why_crate")
    elseif MATERIAL_CLASS[classID] then
        return L("auto_why_material")
    elseif quality == POOR or (classID == MISC_CLASS and not MISC_KEEP[subClassID]) then
        return L("auto_why_junk")
    end
    return nil
end

-- Gear at least JUNK_ILVL_GAP item levels below what you wear in every slot it fits: the reason, or nil.
local function LowerGear(link, equipLoc)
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

-- An item someone could wear (Pawn's opinion only matters for these). Unknown items count as gear, to be safe.
local function IsGear(classID, equipLoc)
    return not classID or (type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE")
end

-- Recipe item subclasses and the skill line (profession) each one teaches. Books (subclass 0) belong to none.
local RECIPE_CLASS = 9
local RECIPE_SKILL = {
    [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185, [6] = 171, [7] = 129, [8] = 333, [9] = 356, [10] = 755,
    [11] = 773,
}

-- True when you have the profession with this skill line. Unknown (no profession API, or the game gives no skill
-- line numbers): true, to be safe.
local function HasProfession(skillLine)
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return true
    end
    local ok, list = pcall(function() return { GetProfessions() } end)
    if not ok then
        return true
    end
    local listed, readable = false, false
    for i = 1, 6 do -- the list has holes (a missing second profession), so it is walked by position
        if list[i] then
            listed = true
            local done, _, _, _, _, _, _, id = pcall(GetProfessionInfo, list[i])
            if done and type(id) == "number" then
                readable = true
                if id == skillLine then
                    return true
                end
            end
        end
    end
    return listed and not readable
end

-- True when the item's tooltip says "Already known".
local function RecipeKnown(link)
    local tip = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    local ok, data = false, nil
    if tip then
        ok, data = pcall(tip, link)
    end
    if not (ok and type(data) == "table" and type(data.lines) == "table") then
        return false -- the tooltip is not there yet: treated as not known, which keeps the recipe for the player
    end
    local known = _G.ITEM_SPELL_KNOWN or "Already known"
    for _, line in ipairs(data.lines) do
        local text = type(line) == "table" and line.leftText
        if PlainString(text) and text == known then
            return true
        end
    end
    return false
end

-- Monra Bag System's junk: items the player marked as junk there (and its greys). Asked at roll time only, through
-- its public API; false when the addon is missing or its answer fails.
local function MarkedJunk(link)
    local api = _G.MonraBagSystemAPI
    if type(api) ~= "table" or type(api.IsJunk) ~= "function" then
        return false
    end
    local ok, junk = pcall(api.IsJunk, link)
    return ok and junk == true
end

-- The roll the Monra Bag System junk rule makes ("greed" or "pass"), or nil while it is off.
local function MarkedJunkRule()
    local choice = ns.db and ns.db.autoMarkedJunk
    return (choice == "greed" or choice == "pass") and choice or nil
end

-- The rule's setting is offered with Monra Bag System loaded, or once the player chose something other than the
-- default (it is on by default, so "on" alone says nothing about a choice).
local function MarkedJunkOffered()
    if type(_G.MonraBagSystemAPI) == "table" then
        return true
    end
    local choice = ns.db and ns.db.autoMarkedJunk
    return choice ~= nil and choice ~= ns.DEFAULTS.autoMarkedJunk
end

-- A recipe for a profession you have, that you do not know yet: worth more to you than its price says.
local function WantedRecipe(link, classID, subClassID)
    local skillLine = classID == RECIPE_CLASS and RECIPE_SKILL[subClassID]
    return skillLine and HasProfession(skillLine) and not RecipeKnown(link) or false
end

-- True when you would never wear the item: your class does not use it, or its stats are for another spec than
-- yours (strength gloves for a restoration shaman). Unknown class or spec never counts.
local function NeverWorn(link, class)
    if not class then
        return false
    end
    if not ns.CanClassUse(class, link) then
        return true
    end
    local spec = UnitName and ns.Specs.SpecOf(UnitName("player"))
    return spec ~= nil and not ns.FitsSpec(class, spec, link)
end

-- The roll an active rule picks for this item (GREED or PASS) and why, or nil to leave it to the player. A third
-- value true marks the player's own choice (junk marked in Monra Bag System), which the value limit does not hold back.
-- info: what GetLootRollItemInfo gave (5 = bind on pickup, 7 = can Greed).
local function Pick(link, info)
    local db = ns.db
    if not (db and UsableName(link) and type(info) == "table") then
        return nil
    end
    if ns.Wishlist.Has(link) then
        return nil
    end
    -- The player named these items: the value limit does not hold the Greed back. A quest that needs one only stops
    -- a Pass, as a Greed still goes after it.
    local rune = RuneRule(link)
    if rune == "greed" and info[7] == true then
        return GREED, L("auto_why_runes"), true
    end
    if ns.QuestItemProtects(link) then
        return nil
    end
    if rune == "pass" then
        return PASS, L("auto_why_runes")
    end
    local classID, equipLoc, subClassID = ItemKind(link)
    if WantedRecipe(link, classID, subClassID) then
        return nil -- however cheap: you can learn it
    end
    local mayGreed = info[7] == true
    local canGreed = mayGreed and info[5] ~= true
    local class = MyClass()
    -- Checked before Pawn: Pawn values every stat on your scale a little (intellect for a hunter), so a caster orb
    -- in an empty off hand looks like an upgrade to it, though your class would never pick it.
    local unusable = db.autoUnusable
    if (unusable == "greed" or unusable == "pass") and class and not ns.CanClassUse(class, link) then
        if unusable == "pass" then
            return PASS, L("auto_why_unusable")
        elseif mayGreed then
            -- also bind on pickup: gear your class cannot use is only worth its vendor price to you
            return GREED, L("auto_why_unusable")
        end
    end
    -- An item you would never wear is no upgrade whatever Pawn says, and binding it costs nothing: it is only worth
    -- its price to you, so the cheap rule may take it even bind on pickup.
    local neverWorn = IsGear(classID, equipLoc) and NeverWorn(link, class)
    if neverWorn then
        canGreed = mayGreed
    elseif IsGear(classID, equipLoc) and ns.MaybeUpgrade(link) then
        -- Pawn gives no firm "no" for a gem or a material, which would hold back every auto roll on them
        return nil
    end
    -- The player's own word in Monra Bag System comes before the guesses below: Pass is honored even where a junk
    -- rule would Greed, and a Greed binds nothing the player wants (it is junk to them, so it may bind on pickup).
    local marked = MarkedJunkRule()
    if marked and MarkedJunk(link) then
        if marked == "pass" then
            return PASS, L("auto_why_marked")
        elseif mayGreed then
            return GREED, L("auto_why_marked"), true
        end
    end
    if db.autoJunk and mayGreed then
        local why = OddsAndEnds(link, info[4], classID, subClassID)
        if why then
            return GREED, why
        end
        why = canGreed and LowerGear(link, equipLoc)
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

-- With a value set, no rule Greeds an item worth that much or more: an expensive material, or gear your class
-- cannot use, is left to the player. An item with no known value cannot be over it (most materials have none).
local function OverValue(link)
    local below = tonumber(ns.db.autoGreedBelow) or 0
    if below <= 0 then
        return false
    end
    local price = ns.ItemPrice(link, true)
    return price ~= nil and price >= below * 100
end

local function Decide(link, info)
    local rollType, why, chosen = Pick(link, info)
    if rollType == GREED and not chosen and OverValue(link) then
        return nil
    end
    return rollType, why
end

-- What /wwt test prints about recipes: the professions the game reports, whether the tooltip can say "Already
-- known", and what would happen to each recipe in your bags. Lines are { ok, text }.
local MAX_BAG_RECIPES = 8

local function Professions()
    local found = {}
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
        return nil
    end
    local ok, list = pcall(function() return { GetProfessions() } end)
    for i = 1, ok and 6 or 0 do
        if list[i] then
            local done, name, _, _, _, _, _, id = pcall(GetProfessionInfo, list[i])
            if done then
                found[#found + 1] = { name = name, id = id }
            end
        end
    end
    return found
end

local function BagLinks()
    local links = {}
    local slots, link = C_Container and C_Container.GetContainerNumSlots, C_Container and C_Container.GetContainerItemLink
    if not (slots and link) then
        return links
    end
    for bag = 0, 4 do
        for slot = 1, slots(bag) or 0 do
            local ok, item = pcall(link, bag, slot)
            if ok and PlainString(item) then
                links[#links + 1] = item
            end
        end
    end
    return links
end

local function Diagnose()
    local lines = {}
    local professions = Professions()
    if not professions then
        lines[#lines + 1] = { false, "TEST: profession API (GetProfessions): NO, recipes are always left to you" }
    else
        local names = {}
        for _, p in ipairs(professions) do
            names[#names + 1] = tostring(p.name) .. " (" .. tostring(p.id) .. ")"
        end
        local numbered = true -- the game must give a skill line number for each, or recipes are always kept
        for _, p in ipairs(professions) do
            numbered = numbered and type(p.id) == "number"
        end
        lines[#lines + 1] = { numbered, "TEST: professions: " .. (#names > 0 and table.concat(names, ", ") or "none") }
    end
    local tip = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    lines[#lines + 1] = { tip ~= nil, string.format("TEST: tooltip API (C_TooltipInfo.GetHyperlink): %s, known text: \"%s\"",
        tip and "YES" or "NO", tostring(_G.ITEM_SPELL_KNOWN or "Already known")) }
    local shown = 0
    for _, link in ipairs(BagLinks()) do
        local classID, _, subClassID = ItemKind(link)
        if classID == RECIPE_CLASS and shown < MAX_BAG_RECIPES then
            shown = shown + 1
            local skillLine = RECIPE_SKILL[subClassID]
            local verdict
            if not skillLine then
                verdict = "book, not tied to a profession"
            elseif not HasProfession(skillLine) then
                verdict = "profession " .. skillLine .. " not yours: only worth its price"
            elseif RecipeKnown(link) then
                verdict = "already known: only worth its price"
            else
                verdict = "you have the profession and do not know it: kept for you"
            end
            lines[#lines + 1] = { nil, "TEST: recipe " .. link .. ": " .. verdict }
        end
    end
    if shown == 0 then
        lines[#lines + 1] = { nil, "TEST: no recipes in your bags to check" }
    end
    return lines
end

-- Seconds the player has to choose before an auto roll (the countdown on its button).
local function Delay()
    local s = ns.db and tonumber(ns.db.autoDelay)
    if not s then
        return ns.DEFAULTS.autoDelay
    end
    return math.max(MIN_DELAY, math.min(MAX_DELAY, s))
end

-- Any rule on at all (nothing to check otherwise).
local function Active()
    local db = ns.db
    return db ~= nil and ((tonumber(db.autoGreedBelow) or 0) > 0 or db.autoJunk == true
        or db.autoUnusable == "greed" or db.autoUnusable == "pass"
        or db.autoRunes == "greed" or db.autoRunes == "pass"
        or (MarkedJunkRule() ~= nil and type(_G.MonraBagSystemAPI) == "table"))
end

-- ===== shared with the other files =====
ns.AutoRoll = { Decide = Decide, Active = Active, Diagnose = Diagnose, Delay = Delay, MarkedJunkOffered = MarkedJunkOffered }
