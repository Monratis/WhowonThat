-- Who Won That: loot history data shared by the roll window, the summary and the announcements
-- (roll states, class checks for ninja loot, boss names).
local _, ns = ...

-- ===== Main data source: Blizzard loot history (LOOT_HISTORY_UPDATE_DROP event) =====
local ROLL_STATE = (Enum and Enum.EncounterLootDropRollState)
    or { NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5 }
local STATE_INFO = {
    [ROLL_STATE.NeedMainSpec] = { kind = "need", label = "roll_need", rank = 1 },
    [ROLL_STATE.NeedOffSpec] = { kind = "need", label = "roll_need_os", tag = "OS", rank = 2 },
    [ROLL_STATE.Greed] = { kind = "greed", label = "roll_greed", rank = 3 },
    [ROLL_STATE.Pass] = { kind = "pass", label = "roll_pass", rank = 4 },
    -- NoRoll: the player has not chosen yet - skipped
}
-- Need MS first, then Need OS, then Greed; inside a type by roll (like the game decides the winner)
local function RollOrder(a, b)
    if a.st.rank ~= b.st.rank then return a.st.rank < b.st.rank end
    local ra, rb = ns.RollNumber(a.r.roll) or -1, ns.RollNumber(b.r.roll) or -1
    if ra ~= rb then return ra > rb end
    return a.r.playerName < b.r.playerName
end
local printedDrops = {} -- [encounterID][lootListKey] = true (nested: no string building per event)
ns.printedCount = 0

local function ShortName(full)
    return (full:match("^([^%-]+)") or full)
end

-- player name usable for display (plain text, not a "secret" value)
local function UsableName(v)
    return type(v) == "string" and v ~= "" and not (issecretvalue and issecretvalue(v))
end

-- Client icons
local KIND_ICON = {
    need = "|TInterface\\Buttons\\UI-GroupLoot-Dice-Up:14:14:0:0|t",
    greed = "|TInterface\\Buttons\\UI-GroupLoot-Coin-Up:14:14:0:0|t",
    pass = "|TInterface\\Buttons\\UI-GroupLoot-Pass-Up:14:14:0:0|t",
}

-- Roll type colors: Need warm orange, Greed light blue, Pass grey
local LABEL_COLOR = { need = ns.HexOf(ns.COLORS.need), greed = ns.HexOf(ns.COLORS.greed), pass = ns.HexOf(ns.COLORS.pass) }

-- With the "letters" setting Need and Greed show as a colored N and G: the dice and the coin are easy to mix up
-- at a glance. Pass keeps its icon.
local KIND_LETTER = { need = "N", greed = "G" }

-- The letter for a roll type while the setting is on, or nil (then the icon is used).
local function KindLetter(kind)
    return ns.db and ns.db.letterIcons and KIND_LETTER[kind] or nil
end

-- The roll type as an inline chat/text marker: the letter or the icon.
local function KindIcon(kind)
    local letter = KindLetter(kind)
    if letter then
        return "|cff" .. LABEL_COLOR[kind] .. letter .. "|r"
    end
    return KIND_ICON[kind] or ""
end

-- Ninja icon (the game's stealth icon, cropped to its picture) flags ninja loot: a Need roll on an item that is
-- not for the player's class. The path is also used by the loot summary window.
local NINJA_ICON_PATH = "Interface\\Icons\\Ability_Stealth"
local ICON_NINJA = "|T" .. NINJA_ICON_PATH .. ":14:14:0:0:64:64:5:59:5:59|t"
-- the same icon in yellow: an item the class can use, but not in the spec the player plays now
local ICON_OFFSPEC = "|T" .. NINJA_ICON_PATH .. ":14:14:0:0:64:64:5:59:5:59:255:210:64|t"

-- Name of the encounter (boss) a drop belongs to, from the game's loot history. Nil if unknown.
local function EncounterName(encounterID)
    if not encounterID or not C_LootHistory or not C_LootHistory.GetInfoForEncounter then
        return nil
    end
    local info = C_LootHistory.GetInfoForEncounter(encounterID)
    if type(info) ~= "table" then
        return nil
    end
    local name = info.encounterName
    if type(name) ~= "string" or name == "" or (issecretvalue and issecretvalue(name)) then
        return nil
    end
    -- "Miscellaneous" is the game's catch-all for loot that is not from a boss: no "Loot from:" for it,
    -- the block simply shows the item (same as when there is no boss data)
    if name == "Miscellaneous" or name == _G.MISCELLANEOUS then
        return nil
    end
    return name, tostring(encounterID) .. ":" .. tostring(info.startTime)
end

-- Heaviest armor each class can wear: 1 cloth, 2 leather, 3 mail, 4 plate.
local ARMOR_CAP = {
    PRIEST = 1, MAGE = 1, WARLOCK = 1,
    ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2,
    HUNTER = 3, SHAMAN = 3, EVOKER = 3,
    WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
}
local SHIELD_CLASSES = { WARRIOR = true, PALADIN = true, SHAMAN = true }
-- Weapon types (item subclass) each class can never learn on Forever. Weapon subclasses: 0/1 axe 1H/2H,
-- 2 bow, 3 gun, 4/5 mace 1H/2H, 6 polearm, 7/8 sword 1H/2H, 10 staff, 13 fist, 15 dagger, 16 thrown,
-- 18 crossbow, 19 wand. Classes not listed (and druid polearms, which changed between versions) are never flagged.
local function Set(...)
    local t = {}
    for _, v in ipairs({ ... }) do t[v] = true end
    return t
end
local CASTER_NO_WEAPON = Set(0, 1, 2, 3, 4, 5, 6, 8, 13, 16, 18)
local NO_WEAPON = {
    WARRIOR = Set(19),
    PALADIN = Set(2, 3, 10, 13, 15, 16, 18, 19),
    HUNTER = Set(4, 5, 19),
    ROGUE = Set(1, 5, 6, 8, 10, 19), -- one-handed axes are fine: Forever gave rogues axes
    PRIEST = Set(0, 1, 2, 3, 5, 6, 7, 8, 13, 16, 18),
    SHAMAN = Set(2, 3, 6, 7, 8, 16, 18, 19),
    MAGE = CASTER_NO_WEAPON, WARLOCK = CASTER_NO_WEAPON,
    DRUID = Set(0, 1, 2, 3, 7, 8, 16, 18, 19),
}
-- Classes that cannot dual-wield, so an off-hand-only weapon is no use to them.
local NO_OFFHAND_WEAPON = Set("PALADIN", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID")
-- Relics belong to one class each (armor subclass): 7 libram, 8 idol, 9 totem.
local RELIC_CLASS = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }

-- True when the class clearly cannot equip the item: armor heavier than it can wear, a shield, a weapon type it
-- never learns, an off-hand weapon without dual wield, another class's relic. Anything uncertain (jewelry,
-- unknown items or classes) is not reported.
local function CannotWear(classFile, item)
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then
        return false
    end
    local _, _, _, equipLoc, _, classID, subClassID = getInfo(item)
    if classID == 2 and NO_WEAPON[classFile] then
        return NO_WEAPON[classFile][subClassID] == true
            or (equipLoc == "INVTYPE_WEAPONOFFHAND" and NO_OFFHAND_WEAPON[classFile] == true)
    end
    if classID ~= 4 or type(subClassID) ~= "number" or equipLoc == "INVTYPE_CLOAK" then
        return false
    end
    if RELIC_CLASS[subClassID] then
        return ARMOR_CAP[classFile] ~= nil and RELIC_CLASS[subClassID] ~= classFile
    end
    if subClassID == 6 then -- shield
        return SHIELD_CLASSES[classFile] ~= true
    end
    local cap = ARMOR_CAP[classFile]
    return cap ~= nil and subClassID >= 1 and subClassID <= 4 and subClassID > cap
end

-- Stats that make an item worth having, as short keys: str, agi, int, ap (attack power), rap (ranged attack
-- power), feralAp, sp (spell damage) and heal (healing). Stamina, spirit, armor and resistances help everyone and
-- never decide anything. Forever uses classic-style stats, so hybrids use far more than one primary stat.
-- Specs are listed in the order of the class's talent groups (left to right in the talent window). A spec's list
-- says what that spec wants; the class wants everything any of its specs wants. Both stay broad on purpose: a
-- wrong flag blames a player who did nothing wrong.
local function Stats(list)
    local t = {}
    for key in list:gmatch("%a+") do t[key] = true end
    return t
end
local CASTER, HEALER = Stats("int sp"), Stats("int sp heal")
local SPEC_STATS = {
    WARRIOR = { Stats("str agi ap rap"), Stats("str agi ap rap"), Stats("str agi ap rap") },
    PALADIN = { HEALER, Stats("str agi int ap sp"), Stats("str agi ap") },
    HUNTER = { Stats("agi int ap rap"), Stats("agi int ap rap"), Stats("agi int ap rap") },
    ROGUE = { Stats("str agi ap rap"), Stats("str agi ap rap"), Stats("str agi ap rap") },
    PRIEST = { HEALER, HEALER, CASTER },
    SHAMAN = { CASTER, Stats("str agi int ap sp"), HEALER },
    MAGE = { CASTER, CASTER, CASTER },
    WARLOCK = { CASTER, CASTER, CASTER },
    DRUID = { CASTER, Stats("str agi ap feralAp"), HEALER },
}
local CLASS_STATS = {}
for classFile, specs in pairs(SPEC_STATS) do
    local all = {}
    for _, wanted in ipairs(specs) do
        for key in pairs(wanted) do all[key] = true end
    end
    CLASS_STATS[classFile] = all
end

-- The game's stat names and GearQuest's names for the stats above (a stat may count as two: GearQuest's
-- "damageDone" is spell damage and healing at once).
local GAME_STAT_KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_INTELLECT_SHORT = "int",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feralAp", ITEM_MOD_SPELL_POWER_SHORT = "sp",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
}
local GEARQUEST_STAT_KEYS = {
    str = { "str" }, agi = { "agi" }, int = { "int" }, ap = { "ap" }, rap = { "rap" }, feralAp = { "feralAp" },
    sp = { "sp" }, heal = { "heal" }, damageDone = { "sp", "heal" }, spArcane = { "sp" }, spFire = { "sp" },
    spFrost = { "sp" }, spShadow = { "sp" }, spNature = { "sp" }, spHoly = { "sp" },
}

-- Item stats the GearQuest Forever addon keeps for many items ({ str = 10, ... } by item ID), read only when that
-- addon is installed. Its data addon loads on demand, so it is asked to load once.
local function GearQuestStats(item)
    local itemID = tonumber(item:match("item:(%d+)"))
    local gearQuest = _G.GearQuest
    if not (itemID and type(gearQuest) == "table") then
        return nil
    end
    if not (type(gearQuest.Data) == "table" and gearQuest.Data.itemStats) then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then
            pcall(load, "GearQuestForever_ItemStats")
        end
    end
    local stats = type(gearQuest.Data) == "table" and type(gearQuest.Data.itemStats) == "table"
        and gearQuest.Data.itemStats[itemID]
    return type(stats) == "table" and stats or nil
end

-- The stats that make an item worth having, as { str = true, ... }: from the game's own item stats, or from
-- GearQuest's data when the client has none yet; nil when neither can tell, which never flags anything.
-- The second result is true when the answer came from the game itself (final: it will not change).
local function ReadMainStats(item)
    local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
    if getStats then
        local ok, t = pcall(getStats, item)
        if ok and type(t) == "table" and next(t) ~= nil then
            local found = {}
            for key, amount in pairs(t) do
                local short = GAME_STAT_KEYS[key]
                if short and type(amount) == "number" and amount > 0 then
                    found[short] = true
                end
            end
            return found, true
        end
    end
    local known = GearQuestStats(item)
    if known then
        local found = {}
        for key, shorts in pairs(GEARQUEST_STAT_KEYS) do
            if type(known[key]) == "number" and known[key] > 0 then
                for _, short in ipairs(shorts) do found[short] = true end
            end
        end
        return found
    end
    return nil
end

-- An item's stats never change, and the roll window and the summary ask about the same items on every redraw
-- (several times per row): the game's answers are kept. GearQuest's stand-in and nil (the item is not loaded
-- yet) are asked again next time, so the game's own stats win once they arrive.
local STATS_MAX = 500
local statsMemory, statsCount = {}, 0
local function MainStats(item)
    local stats = statsMemory[item]
    if stats == nil then
        local final
        stats, final = ReadMainStats(item)
        if final then
            if statsCount >= STATS_MAX then
                statsMemory, statsCount = {}, 0
            end
            statsMemory[item], statsCount = stats, statsCount + 1
        end
    end
    return stats
end

-- True when the item has stats that matter and none of them is in `wanted`. Unknown stats, or an item with
-- none of them (rings and trinkets with only stamina), are never reported.
local function NoWantedStat(wanted, item)
    local stats = wanted and MainStats(item)
    if not stats or next(stats) == nil then
        return false
    end
    for short in pairs(stats) do
        if wanted[short] then
            return false
        end
    end
    return true
end

-- False when this class would not use the item: it cannot wear it, or none of its stats is for the class.
-- Anything uncertain returns true. A Need roll on such an item is flagged as ninja looting.
local function CanClassUse(classFile, item)
    if type(classFile) ~= "string" or type(item) ~= "string" then
        return true
    end
    return not (CannotWear(classFile, item) or NoWantedStat(CLASS_STATS[classFile], item))
end

-- False when the class can use the item, but not in this spec (talent group 1-3): its stats are all for
-- another spec, like strength gloves for a restoration shaman. Unknown spec or stats return true.
local function FitsSpec(classFile, spec, item)
    local specs = type(classFile) == "string" and SPEC_STATS[classFile]
    if not (specs and specs[spec] and type(item) == "string") then
        return true
    end
    return not NoWantedStat(specs[spec], item)
end

-- ===== shared with the other files =====
ns.CanClassUse, ns.FitsSpec, ns.EncounterName, ns.LABEL_COLOR = CanClassUse, FitsSpec, EncounterName, LABEL_COLOR
ns.KindIcon, ns.KindLetter = KindIcon, KindLetter
ns.ICON_NINJA, ns.ICON_OFFSPEC, ns.NINJA_ICON_PATH, ns.ROLL_STATE, ns.RollOrder = ICON_NINJA, ICON_OFFSPEC, NINJA_ICON_PATH, ROLL_STATE, RollOrder
ns.STATE_INFO, ns.ShortName, ns.UsableName, ns.printedDrops = STATE_INFO, ShortName, UsableName, printedDrops
