-- Who Won That: saved dungeon runs. The run in progress lives in the saved variables, so a /reload (or a quick
-- relog) inside the same dungeon picks it up again instead of starting from nothing, and finished runs are kept
-- as a history (the loot book): what dropped, from which boss, who won it and when.
--
-- The history can grow for years (favorites are never removed), so it is stored packed: one short line of text
-- per player, boss kill and drop instead of nested tables, and a run is unpacked only when something reads it
-- (the loot book), each on its own, so one damaged entry can never break the addon or the others.
local _, ns = ...

local IsSecret = ns.IsSecret
local NewRun, UsableName = ns.NewRun, ns.UsableName

local RUNS_PER_DUNGEON = 5      -- ordinary finished runs kept per dungeon; favorites are kept for good
local MAX_KILLS = 40            -- boss kills noted per run
local RESUME_WINDOW = 30 * 60   -- a run saved longer ago than this (seconds) is never picked up again
local KILL_ATTRIBUTION = 90     -- seconds after a kill in which a drop of unknown origin counts as that boss's loot
local PACK_VERSION = 1
-- Run fields measured with GetTime(): that clock restarts with the computer, so they are shifted on resume.
local CLOCK_FIELDS = { "startTime", "endTime", "leftAt", "lastKillAt", "lastRecordAt" }
local FIELD, LINE = "|", "\n"   -- separators of the packed text (never part of a name; links are split first)

local function Now()
    return time and time() or 0
end

local function Log()
    local db = ns.accountDB
    if type(db.runLog) ~= "table" then
        db.runLog = {}
    end
    local log = db.runLog
    if type(log.runs) ~= "table" then
        log.runs = {}
    end
    return log
end

-- ----- packing -----
-- Splits text at a separator, keeping empty fields; with `max`, the last field takes the rest of the text.
local function Split(text, sep, max)
    local out, from = {}, 1
    while true do
        local i = (not max or #out < max - 1) and text:find(sep, from, true)
        if not i then
            out[#out + 1] = text:sub(from)
            return out
        end
        out[#out + 1] = text:sub(from, i - 1)
        from = i + #sep
    end
end

-- An item link without its fixed parts: "a335ee|12640::::|Lionheart Helm". The item part is kept whole, so the
-- rebuilt link is exactly the game's (chat accepts only well-formed links). Unusual links are kept as they are.
local function PackLink(link)
    local color, item, name = link:match("^|c([^|]+)|Hitem:([^|]+)|h%[(.*)%]|h|r$")
    if not color or name:find(LINE, 1, true) then
        return "=" .. link
    end
    color = color:match("^ff(%x%x%x%x%x%x)$") or ("!" .. color)
    return color .. FIELD .. item .. FIELD .. name
end

local function UnpackLink(text)
    if text:sub(1, 1) == "=" then
        return text:sub(2)
    end
    local f = Split(text, FIELD, 3)
    if #f < 3 or f[2] == "" then
        return nil
    end
    local color = f[1]:sub(1, 1) == "!" and f[1]:sub(2) or ("ff" .. f[1])
    return "|c" .. color .. "|Hitem:" .. f[2] .. "|h[" .. f[3] .. "]|h|r"
end

local KIND_CODE = { need = "N", greed = "G", de = "D", pass = "P" }
local CODE_KIND = { N = "need", G = "greed", D = "de", P = "pass" }

local function Num(v)
    return type(v) == "number" and tostring(math.floor(v + 0.5)) or ""
end

local function PackRun(run)
    local start = run.startedAt
    local roster, players, index = {}, {}, {}
    for _, p in pairs(run.roster) do
        players[#players + 1] = p
    end
    table.sort(players, function(a, b) return (a.order or 0) < (b.order or 0) end)
    for i, p in ipairs(players) do
        index[p] = i
        roster[i] = table.concat({ p.short, p.full ~= p.short and p.full or "", p.class or "", p.isSelf and "1" or "" }, FIELD)
    end
    local bosses, bossIndex = {}, {}
    local function Boss(name)
        if not name then
            return ""
        end
        local key = name:lower()
        if not bossIndex[key] then
            bosses[#bosses + 1] = name
            bossIndex[key] = #bosses
        end
        return tostring(bossIndex[key])
    end
    local kills = {}
    for _, k in ipairs(run.kills or {}) do
        kills[#kills + 1] = table.concat({ Boss(k.name), Num(k.id), Num(k.at and k.at - start) }, FIELD)
    end
    local drops = {}
    for _, d in ipairs(run.drops) do
        if index[d.player] then
            drops[#drops + 1] = table.concat({ index[d.player], d.kind and (KIND_CODE[d.kind] or d.kind) or "",
                d.tag or "", Num(ns.RollNumber(d.roll)), Boss(d.boss), Num(d.at and d.at - start), PackLink(d.item) }, FIELD)
        end
    end
    local icon = run.icon
    return { v = PACK_VERSION, id = run.id, n = run.name, t = run.instanceType, s = start,
        d = math.floor(run.duration + 0.5), r = table.concat(roster, LINE), b = table.concat(bosses, LINE),
        k = table.concat(kills, LINE), x = table.concat(drops, LINE), uf = run.userFavorite, e = run.epic, w = run.wing,
        ic = icon and icon.file, icc = icon and icon.coords and table.concat(icon.coords, ",") }
end

local function Lines(text)
    if type(text) ~= "string" or text == "" then
        return {}
    end
    return Split(text, LINE)
end

local function UnpackRun(e)
    if type(e) ~= "table" or e.v ~= PACK_VERSION or not UsableName(e.n) or type(e.s) ~= "number" then
        return nil
    end
    local start = e.s
    local run = { id = e.id, name = e.n, instanceType = e.t, startTime = 0, startedAt = start,
        duration = tonumber(e.d) or 0, archived = true, roster = {}, rosterCount = 0, drops = {}, kills = {},
        userFavorite = e.uf, epic = e.e, wing = type(e.w) == "string" and e.w or nil, packed = e }
    if e.ic then
        local coords
        if type(e.icc) == "string" then
            coords = {}
            for c in e.icc:gmatch("[^,]+") do
                coords[#coords + 1] = tonumber(c) or 0
            end
        end
        run.icon = { file = e.ic, coords = coords and #coords == 4 and coords or nil }
    end
    local players = {}
    for i, line in ipairs(Lines(e.r)) do
        local f = Split(line, FIELD, 4)
        if UsableName(f[1]) then
            local p = { short = f[1], full = (f[2] ~= nil and f[2] ~= "") and f[2] or f[1], order = i,
                class = (f[3] ~= nil and f[3] ~= "") and f[3] or nil, isSelf = f[4] == "1" or nil }
            players[i] = p
            run.roster[p.short] = p
            run.rosterCount = run.rosterCount + 1
        end
    end
    local bosses = Lines(e.b)
    for _, line in ipairs(Lines(e.k)) do
        local f = Split(line, FIELD, 3)
        local at = tonumber(f[3] or "")
        run.kills[#run.kills + 1] = { name = bosses[tonumber(f[1]) or 0], id = tonumber(f[2] or ""),
            at = at and start + at }
    end
    for _, line in ipairs(Lines(e.x)) do
        local f = Split(line, FIELD, 7)
        local p = players[tonumber(f[1]) or 0]
        local item = f[7] and UnpackLink(f[7])
        if p and item then
            local at = tonumber(f[6] or "")
            run.drops[#run.drops + 1] = { player = p, kind = CODE_KIND[f[2]] or (f[2] ~= "" and f[2] or nil),
                tag = f[3] ~= "" and f[3] or nil, roll = tonumber(f[4] or ""), boss = bosses[tonumber(f[5]) or 0],
                at = at and start + at, item = item }
        end
    end
    return run
end

-- Unpacked runs, built on first use. Keyed by the packed entry, so each is unpacked once.
local unpacked = setmetatable({}, { __mode = "k" })

-- The history, newest first. A damaged entry is skipped (left in the file untouched) instead of raising an error.
local function History()
    local list = {}
    for _, e in ipairs(Log().runs) do
        local run = unpacked[e]
        if run == nil then
            local ok, r = pcall(UnpackRun, e)
            run = ok and r or false
            unpacked[e] = run
        end
        if run then
            list[#list + 1] = run
        end
    end
    return list
end

-- ----- favorites and keeping the history small -----
-- Epic or better, from the link's quality (|cnIQ4: or the epic / legendary / artifact color), else the item info.
local EPIC_COLORS = { a335ee = true, ff8000 = true, e6cc80 = true, ["00ccff"] = true }
local function IsEpic(link)
    local q = tonumber(link:match("|cnIQ(%d+):"))
    if q then
        return q >= 4
    end
    local color = link:match("^|c%x%x(%x%x%x%x%x%x)")
    if color then
        return EPIC_COLORS[color:lower()] == true
    end
    if GetItemInfo then
        local ok, _, _, quality = pcall(GetItemInfo, link)
        return ok and type(quality) == "number" and quality >= 4
    end
    return false
end

-- You won an epic (or better) in the run: it becomes a favorite on its own.
local function HasMyEpic(run)
    for _, d in ipairs(run.drops) do
        if d.player.isSelf and IsEpic(d.item) then
            return true
        end
    end
    return false
end

-- Favorites stay in the loot book for good. The player's own choice (the star) wins over the epic rule.
local function IsFavorite(run)
    if run.userFavorite ~= nil then
        return run.userFavorite == true
    end
    if run.archived then
        return run.epic == true
    end
    return HasMyEpic(run)
end

local function SetFavorite(run, on)
    run.userFavorite = on and true or false
    if run.packed then
        run.packed.uf = run.userFavorite
    end
end

local function PackedFavorite(e)
    if e.uf ~= nil then
        return e.uf == true
    end
    return e.e == true
end

-- Keeps the newest RUNS_PER_DUNGEON ordinary runs of each dungeon, plus every favorite (works on packed entries,
-- so nothing has to be unpacked for it). Wings that share one instance (Dire Maul, Stratholme) count apart.
local function Prune(entries)
    local kept, count = {}, {}
    for _, e in ipairs(entries) do
        local key = type(e.w) == "string" and e.w or tostring(e.id or e.n)
        count[key] = count[key] or 0
        -- a run Init could not pack stays in the file and takes no slot from the runs that can be shown
        if type(e.drops) == "table" or PackedFavorite(e) then
            kept[#kept + 1] = e
        elseif count[key] < RUNS_PER_DUNGEON then
            count[key] = count[key] + 1
            kept[#kept + 1] = e
        end
    end
    return kept
end

-- ----- the live run -----
-- Saved variables store every reference to a table as its own copy: each drop's winner is tied back to the
-- run's roster entry, so a class or name learned later shows on every drop again. A broken run is dropped.
local function Relink(run)
    if type(run) ~= "table" or type(run.drops) ~= "table" or type(run.roster) ~= "table"
        or not UsableName(run.name) or type(run.startTime) ~= "number" then
        return nil
    end
    local drops = {}
    for _, d in ipairs(run.drops) do
        local short = type(d) == "table" and type(d.player) == "table" and d.player.short
        local p = type(short) == "string" and run.roster[short]
        if type(p) == "table" and UsableName(d.item) then
            d.player = p
            drops[#drops + 1] = d
        end
    end
    run.drops = drops
    run.rosterCount = type(run.rosterCount) == "number" and run.rosterCount or 0
    run.seen = type(run.seen) == "table" and run.seen or {}
    run.kills = type(run.kills) == "table" and run.kills or {}
    return run
end

-- Files a finished run in the history (newest first). Runs where nothing dropped and no boss died are not kept.
local function Archive(run)
    local log = Log()
    if log.live == run then
        log.live = nil
    end
    if type(run) ~= "table" or run.archived or run.id == "sample" then
        return
    end
    if #run.drops == 0 and #(run.kills or {}) == 0 then
        return
    end
    run.archived = true
    local ended = run.endTime or run.leftAt
    if not ended then
        if run == ns.summaryRun then
            ended = GetTime()
        else
            -- Unresumed runs hold timestamps from an older GetTime() clock: use their latest point on that clock.
            local last = math.max(run.lastRecordAt or -1, run.lastKillAt or -1)
            ended = run.savedGT or (last >= 0 and last) or GetTime()
        end
    end
    run.duration = run.duration or math.max(0, ended - run.startTime)
    run.startedAt = run.startedAt or (Now() - run.duration)
    run.epic = HasMyEpic(run) or nil
    if not run.wing and ns.LootTable then
        -- not seen on the map (older client data, or no map): the bosses tell the wing; kept for the pruning
        local key = ns.LootTable.KeyOfRun(run)
        run.wing = ns.LootTable.IsWing(key) and key or nil
    end
    run.board, run.luck, run.seen, run.killedBosses, run.savedGT, run.savedAt = nil, nil, nil, nil, nil, nil
    local ok, entry = pcall(PackRun, run)
    if not ok then
        return -- never worth an error: the run just is not kept
    end
    run.packed = entry
    unpacked[entry] = run
    table.insert(log.runs, 1, entry)
    log.runs = Prune(log.runs)
end

local function Init()
    local log = Log()
    local runs = {}
    for _, e in ipairs(log.runs) do
        if type(e) == "table" then
            if type(e.drops) == "table" then
                -- a run saved unpacked (4.13.0 test builds): packed now
                local run = Relink(e)
                local ok, entry = false, nil
                if run then
                    ok, entry = pcall(PackRun, run)
                end
                -- the old run is given up only for an entry the book can read back
                if ok and UnpackRun(entry) then
                    entry.e = HasMyEpic(run) or nil
                    runs[#runs + 1] = entry
                else
                    runs[#runs + 1] = e
                end
            else
                runs[#runs + 1] = e
            end
        end
    end
    log.runs = Prune(runs)
    log.live = Relink(log.live)
    local live = log.live
    ns.summaryLast = (live and #live.drops > 0) and live or nil
end

-- A new run becomes the live one; the run it replaces goes to the history.
local function StartRun(id, name, instanceType)
    if ns.summaryRun then
        Archive(ns.summaryRun)
    end
    local log = Log()
    if log.live then
        Archive(log.live) -- saved before a reload and not picked up again
    end
    local run = NewRun(id, name, instanceType)
    run.startedAt = Now()
    run.kills = {}
    log.live = run
    ns.summaryRun = run
    return run
end

-- GetTime() went on (a /reload) or restarted (a new session): the run's own times move with it.
local function Rebase(run)
    if type(run.savedGT) ~= "number" or type(run.savedAt) ~= "number" then
        return
    end
    local shift = GetTime() - (run.savedGT + (Now() - run.savedAt))
    if math.abs(shift) > 5 then
        for _, k in ipairs(CLOCK_FIELDS) do
            if type(run[k]) == "number" then
                run[k] = run[k] + shift
            end
        end
    end
end

-- Settles the run saved by the last session, on each zone check until done: back in the same dungeon soon after
-- it was saved = the same run goes on; anywhere else it is filed in the history. id = the instance we are in.
local function TakeSavedRun(id)
    local log = Log()
    local run = log.live
    if not run or ns.summaryRun then
        return
    end
    local fresh = type(run.savedAt) == "number" and math.abs(Now() - run.savedAt) < RESUME_WINDOW
    if id == nil and fresh then
        return -- maybe not in the world yet (login): the next zone check decides
    end
    if fresh and id == run.id and not (run.ended and run.left) then
        Rebase(run)
        run.savedGT, run.savedAt = nil, nil
        ns.summaryRun = run
        return
    end
    Archive(run)
end

-- PLAYER_LOGOUT (also on /reload): the live run remembers both clocks, so its times can be shifted on resume.
local function Stamp()
    local run = ns.db and Log().live
    if run and run == ns.summaryRun then
        run.savedGT, run.savedAt = GetTime(), Now()
    end
end

-- ----- bosses -----
-- The death message path names bosses in lowercase: "edwin vancleef" -> "Edwin Vancleef".
local function Capitalized(name)
    if name:lower() ~= name then
        return name
    end
    return (name:gsub("(%a)([%w']*)", function(first, rest) return first:upper() .. rest end))
end

-- True if the run already noted this kill (by fight ID or boss name).
local function HasKill(run, encounterID, name)
    for _, k in ipairs(run.kills or {}) do
        if (encounterID and k.id == encounterID) or (name and k.name and k.name:lower() == name:lower()) then
            return true
        end
    end
    return false
end

-- The wing of a dungeon whose wings the game calls by one name (Dire Maul, Stratholme), from the map the player
-- stands on; noted once, at the first place inside that tells it.
-- The wing the player stands in, or nil when the map does not tell (or the dungeon has no such wings).
local function WingHere()
    if not (C_Map and C_Map.GetBestMapForUnit and ns.LootTable) then
        return nil
    end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    return ok and ns.LootTable.WingOfMap(mapID) or nil
end

local function NoteWing(run)
    if not run or run.wing or run.archived or ns.InstanceRunInfo() ~= run.id then
        return -- only inside the run's own instance: the map of another place says nothing about it
    end
    run.wing = WingHere()
end

-- A boss died in the run. Several events can report the same kill: it is noted once.
local function NoteKill(run, encounterID, name)
    if not UsableName(name) then
        name = nil
    end
    if not (run and (encounterID or name)) then
        return
    end
    NoteWing(run)
    run.kills = run.kills or {}
    name = name and Capitalized(name)
    if not HasKill(run, encounterID, name) and #run.kills < MAX_KILLS then
        run.kills[#run.kills + 1] = { id = encounterID, name = name, at = Now(), gt = GetTime() }
    end
end

-- The boss a drop came from: the loot history's encounter, else (no loot history) the boss killed just before.
local function DropBoss(run, encounterID)
    if encounterID ~= nil then
        local ok, name = pcall(ns.EncounterName, encounterID)
        return ok and UsableName(name) and name or nil
    end
    local last = run.kills and run.kills[#run.kills]
    if last and last.name and type(last.gt) == "number" and GetTime() - last.gt < KILL_ATTRIBUTION then
        return last.name
    end
    return nil
end

-- When a boss died in the run (wall clock), or nil.
local function KillTime(run, bossName)
    for _, k in ipairs(run.kills or {}) do
        if k.name and bossName and k.name:lower() == bossName:lower() then
            return k.at
        end
    end
    return nil
end

-- ----- reading -----
-- Every run the loot book can show, newest first: the live run (once something dropped or a boss died) and the
-- history.
local function RunList()
    local list = {}
    if not ns.db then
        return list
    end
    local function AddLive(run)
        if run and not run.archived and (#run.drops > 0 or #(run.kills or {}) > 0) and list[1] ~= run then
            list[#list + 1] = run
        end
    end
    AddLive(ns.summaryRun)
    AddLive(Log().live) -- saved before a reload and not settled yet
    for _, run in ipairs(History()) do
        list[#list + 1] = run
    end
    return list
end

local function FormatDate(t)
    return (date and type(t) == "number") and date("%d.%m %H:%M", t) or "?"
end

local function RunDuration(run)
    return run.duration or ((run.endTime or GetTime()) - run.startTime)
end

-- ----- the dungeon's picture -----
-- Its group finder icon when the game says which group finder dungeon this is, else the middle of its Encounter
-- Journal button. Read once while inside and kept in the run (so the book has it later).
local LFG_ICON_PATH = "Interface\\LFGFrame\\LFGIcon-"

local function LfgIcon()
    if not (GetInstanceInfo and GetLFGDungeonInfo) then
        return nil
    end
    local ok, _, _, _, _, _, _, _, _, _, lfgID = pcall(GetInstanceInfo)
    if not (ok and type(lfgID) == "number") or IsSecret(lfgID) or lfgID <= 0 then
        return nil
    end
    local okInfo, _, _, _, _, _, _, _, _, _, _, texture = pcall(GetLFGDungeonInfo, lfgID)
    if not okInfo or IsSecret(texture) then
        return nil
    end
    if type(texture) == "number" and texture > 0 then
        return { file = texture }
    end
    if UsableName(texture) then
        return { file = texture:find("\\", 1, true) and texture or (LFG_ICON_PATH .. texture) }
    end
    return nil
end

local function JournalIcon()
    if not (EJ_GetInstanceInfo and EJ_GetInstanceForMap and C_Map and C_Map.GetBestMapForUnit) then
        return nil
    end
    local ok, image = pcall(function()
        local journalID = EJ_GetInstanceForMap(C_Map.GetBestMapForUnit("player"))
        if type(journalID) ~= "number" or journalID == 0 then
            return nil
        end
        return select(4, EJ_GetInstanceInfo(journalID)) -- buttonImage1: a 174 x 96 picture in a 256 x 128 file
    end)
    if ok and (type(image) == "number" or UsableName(image)) then
        return { file = image, coords = { 0.152, 0.527, 0, 0.75 } } -- its middle square
    end
    return nil
end

local function EnsureIcon(run)
    if run and not run.icon and not run.archived and ns.InstanceRunInfo() == run.id then
        run.icon = LfgIcon() or JournalIcon()
    end
    return run and run.icon
end

-- ===== shared with the other files =====
ns.RunLog = {
    Init = Init, Archive = Archive, StartRun = StartRun, TakeSavedRun = TakeSavedRun, Stamp = Stamp,
    NoteKill = NoteKill, NoteWing = NoteWing, WingHere = WingHere, HasKill = HasKill, DropBoss = DropBoss, KillTime = KillTime, List = RunList,
    IsFavorite = IsFavorite, SetFavorite = SetFavorite, EnsureIcon = EnsureIcon,
    FormatDate = FormatDate, Duration = RunDuration,
}
