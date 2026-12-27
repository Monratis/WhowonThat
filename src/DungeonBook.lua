-- Who Won That: dungeon book. Knows the last boss of each dungeon, so the end of a run can be recognized by the boss
-- fight ID or, when the game reports ID 0 or none (new WoW Forever dungeons), by the boss name or the combat death
-- message. Fight IDs of the classic dungeons: warcraft.wiki.gg "DungeonEncounterID" (CC BY-SA 4.0); the WoW Forever
-- IDs were read from the game itself.
local _, ns = ...

local PlainString = ns.PlainString
-- { instance name, last boss name, fight ID, ... }. Names are lowercase letters and spaces only (see Simple); the
-- instance name has no leading "the". "family" marks wings that share one instance name prefix.
local LAST_BOSSES = {
    { "deadmines", "edwin vancleef", 167, 2747 },
    { "wailing caverns", "mutanus the devourer", 592 },
    { "shadowfang keep", "archmage arugal", 471, 2755 },
    { "blackfathom deeps", "akumai", 226, 2767, 2910 },
    { "gnomeregan", "mekgineer thermaplugg", 382 },
    { "razorfen kraul", "charlga razorflank", 443, 2778 },
    { "scarlet monastery", "bloodmage thalnos", 445, family = true },
    { "scarlet monastery", "arcanist doan", 447, family = true },
    { "scarlet monastery", "herod", 448, family = true },
    { "scarlet monastery", "high inquisitor whitemane", 450, family = true },
    { "razorfen downs", "amnennar the coldbringer", 437, 2785 },
    { "uldaman", "archaedas", 554 },
    { "zulfarrak", "chief ukorz sandscalp", 600 },
    { "maraudon", "princess theradras", 429 },
    { "sunken temple", "shade of eranikus", 493, 3584 },
    { "blackrock depths", "emperor dagran thaurissan", 245 },
    { "blackrock spire", "overlord wyrmthalak", 275, family = true },
    { "blackrock spire", "general drakkisath", 280, 3069, family = true },
    { "dire maul", "alzzin the wildshaper", 346, family = true },
    { "dire maul", "prince tortheldrin", 361, family = true },
    { "dire maul", "king gordok", 368, family = true },
    { "scholomance", "darkmaster gandling", 463 },
    { "stratholme", "balnazzar", 478, family = true },
    { "stratholme", "baron rivendare", 484, family = true },
    -- WoW Forever dungeons; order = their place among the classic ones (by level), as in BOSS_SETS
    { "alcaz prison", "blazeroar", 3409, order = 14.5 },
    { "blackmaw hold", "varrox bleakhoof", 3334, order = 18.5 },
    { "city of dalaran", "shade of the archmage", 3303, order = 4.6 },
    { "excavation site wetlands", "relic guardian", 3482, order = 4.5 },
    { "hall of thanes", "durgen dirgehammer", 3496, order = 0.6 },
    { "kroldok stronghold", "overlord mugg", 3451, order = 11.5 },
    { "ruins of lordaeron", "rathmael", 3354, order = 0.7 },
    { "drowned city", "minloth the serpent", 3479, order = 10.5 },
    { "shapers terrace", "nanaya", 3502, order = 22.5 },
}

-- Dungeons with no single last boss: over when every boss of the set is down.
-- { instance name, { boss name, fight ID, ... }, ... }; order = its place among LAST_BOSSES (by level).
local BOSS_SETS = {
    { "ragefire chasm", order = 0.5, { "oggleflint", 430, 2732 }, { "taragaman the hungerer", 431, 2733 },
        { "jergosh the invoker", 432, 2734 }, { "bazzalan", 433, 2735 } },
    { "stockade", order = 3.5, { "targorr the dread", 2756 }, { "kam deepfury", 2757 }, { "hamhock", 2758 },
        { "dextren ward", 2759 }, { "bazil thredd", 2760 } },
}

local function Simple(str)
    if not PlainString(str) then
        return nil
    end
    -- Only ASCII punctuation, digits and control characters go: %a knows ASCII letters only, so "[^%a%s]" would
    -- wipe every Cyrillic, Korean or Chinese name to "" and make all bosses of those clients look the same.
    local s = str:lower():gsub("[%p%c%d]", ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    return s ~= "" and s or nil
end

-- Boss objects, found by fight ID or name. A boss of a set carries the list of its set.
local LAST_BY_ID, LAST_BY_NAME, SET_BY_ID, SET_BY_NAME = {}, {}, {}, {}
local KNOWN_INSTANCES, KNOWN_FAMILIES = {}, {}
local ORDER = {} -- [instance name] = place in the dungeon list of the loot book (by level, like the journal)

for i, entry in ipairs(LAST_BOSSES) do
    ORDER[entry[1]] = ORDER[entry[1]] or entry.order or i
    local boss = { name = entry[2], instance = entry[1] }
    LAST_BY_NAME[boss.name] = boss
    for j = 3, #entry do
        LAST_BY_ID[entry[j]] = boss
    end
    if entry.family then
        KNOWN_FAMILIES[entry[1]] = true
    else
        KNOWN_INSTANCES[entry[1]] = true
    end
end

-- The book lists the two halves of Blackrock Spire apart, and their names do not start with the dungeon's own.
ORDER["lower blackrock spire"] = ORDER["blackrock spire"]
ORDER["upper blackrock spire"] = ORDER["blackrock spire"]

for _, set in ipairs(BOSS_SETS) do
    KNOWN_INSTANCES[set[1]] = true
    ORDER[set[1]] = set.order
    local members = {}
    for i = 2, #set do
        local boss = { name = set[i][1], members = members, instance = set[1] }
        members[#members + 1] = boss
        SET_BY_NAME[boss.name] = boss
        for j = 2, #set[i] do
            SET_BY_ID[set[i][j]] = boss
        end
    end
end

-- True if the run is in a dungeon this book knows (then a kill that is not its end is simply not the end).
local function KnowsInstance(instanceName)
    local name = Simple(instanceName)
    name = name and name:gsub("^the ", "")
    if not name then
        return false
    end
    if KNOWN_INSTANCES[name] then
        return true
    end
    for family in pairs(KNOWN_FAMILIES) do
        if name:find(family, 1, true) == 1 then
            return true
        end
    end
    return false
end

-- Place of a dungeon in the loot book's list (wings of one dungeon sit together); nil for dungeons not in the book.
local function Order(instanceName)
    local name = Simple(instanceName)
    name = name and name:gsub("^the ", "")
    if not name then
        return nil
    end
    if ORDER[name] then
        return ORDER[name]
    end
    for family in pairs(KNOWN_FAMILIES) do
        if name:find(family, 1, true) == 1 then
            return ORDER[family]
        end
    end
    return nil
end

local function BossOf(encounterID, name)
    name = Simple(name)
    return (encounterID and (LAST_BY_ID[encounterID] or SET_BY_ID[encounterID]))
        or (name and (LAST_BY_NAME[name] or SET_BY_NAME[name]))
end

-- The dungeon (in this book's lowercase form) a boss fight belongs to: names differ by client language, IDs do not.
local function InstanceOf(encounterID)
    local boss = encounterID and (LAST_BY_ID[encounterID] or SET_BY_ID[encounterID])
    return boss and boss.instance
end

-- Notes a boss kill in the run and answers: true = this kill finishes the dungeon, false = it does not,
-- nil = the book does not know the dungeon (the caller falls back to its other checks).
local function EndedBy(run, encounterID, name)
    local boss = BossOf(encounterID, name)
    if boss and not boss.members then
        return true
    end
    if boss then
        run.killedBosses = run.killedBosses or {}
        run.killedBosses[boss.name] = true -- by name: the run is saved, and saved tables cannot be keys
        for _, member in ipairs(boss.members) do
            if not run.killedBosses[member.name] then
                return false
            end
        end
        return true
    end
    if KnowsInstance(run.name) then
        return false
    end
    return nil
end

local function WasKilled(run, boss)
    return type(run.killedBosses) == "table" and run.killedBosses[boss.name] == true
end

-- The boss named in a combat death message ("Edwin VanCleef dies.", "You have slain Edwin VanCleef!"), if it is a
-- boss the book tracks. The patterns come from the game's own strings, so it works in any language as long as
-- the boss name the client prints is the English one.
local deathPatterns
local function MessagePattern(format)
    if type(format) ~= "string" then
        return nil
    end
    -- positional "%1$s" (some locales) becomes "%s" first: escaping "$" before would hide it from this match
    local plain = format:gsub("%%%d%$s", "%%s")
    local escaped = plain:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    return "^" .. escaped:gsub("%%s", "(.+)") .. "$"
end

local function BossOfDeathMessage(text)
    if not PlainString(text) then
        return nil
    end
    deathPatterns = deathPatterns or { MessagePattern(_G.UNITDIESOTHER), MessagePattern(_G.SELFKILLOTHER) }
    for _, pattern in pairs(deathPatterns) do
        local name = text:match(pattern)
        if name then
            return BossOf(nil, name)
        end
    end
    return nil
end

-- ===== shared with the other files =====
ns.DungeonBook = { EndedBy = EndedBy, WasKilled = WasKilled, BossOfDeathMessage = BossOfDeathMessage, Order = Order, Simple = Simple,
    InstanceOf = InstanceOf }
