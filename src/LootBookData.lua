-- Who Won That: the loot book's data. Which dungeons there are and what of them you have seen, what each boss can
-- drop and who of your groups won it, which items are upgrades for you (Pawn is asked in the background), the front
-- page's search and filters, and the dungeon quests from Quest Tracker Pro. Drawn by src/LootBook.lua.
local _, ns = ...

local ClassColor, DungeonBook, LootTable, Simple = ns.ClassColor, ns.DungeonBook, ns.LootTable, ns.DungeonBook.Simple
local PlainNumber = ns.PlainNumber

local UPGRADE_MIN = 0.20 -- the book counts an item as an upgrade from this Pawn gain on (item level alone: never)

-- level: "home", or a page of view.dungeon: "bosses", "boss" (view.boss), "runs" or "run" (view.run)
local view = { level = "home" } -- also filter ("all", "played", "new", "favorites", "upgrades") and search

local function Colored(p)
    local c = p.class and ClassColor(p.class)
    if not c then
        return p.short
    end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
        math.floor(c.b * 255 + 0.5), p.short)
end

local function FormatDate(t)
    return ns.RunLog.FormatDate(t)
end

local function ItemID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function SameBoss(a, b)
    local sa = Simple(a)
    return sa ~= nil and sa == Simple(b)
end

-- ----- data -----
-- The loot table's key of a dungeon you played: by its name, or (other client languages) by a kill's fight ID.
local function TableKey(runs)
    for _, run in ipairs(runs) do
        local key = LootTable.KeyOfRun(run)
        if key then
            return key
        end
    end
    return nil
end

-- The front page entry a run belongs to: its name. Wings the game calls by one name (Dire Maul, Stratholme) are
-- told apart by where the run was or its bosses, and get the wing's name.
local function EntryName(run)
    local wing = LootTable.KeyOfRun(run)
    return LootTable.IsWing(wing) and LootTable.NameOf(wing) or run.name
end

-- Every dungeon of the front page: the ones with saved runs and the ones the loot table knows, in level order
-- (dungeons neither book knows: by name, last). { name, key = loot table key, runs = { newest first } }
local function Dungeons()
    local list, byName, byKey = {}, {}, {}
    for _, run in ipairs(ns.RunLog.List()) do
        local name = EntryName(run)
        local e = byName[name]
        if not e then
            e = { name = name, runs = {} }
            byName[name] = e
            list[#list + 1] = e
        end
        e.runs[#e.runs + 1] = run
    end
    for _, e in ipairs(list) do
        e.key = TableKey(e.runs)
        if e.key then
            byKey[e.key] = true
        end
    end
    local rank = {}
    for i, d in ipairs(LootTable.List()) do
        rank[d.key] = i
        if not byKey[d.key] then
            list[#list + 1] = { name = d.name, key = d.key, runs = {} }
        end
    end
    for _, e in ipairs(list) do
        e.order = DungeonBook.Order(e.key or e.name)
        e.minLevel, e.maxLevel = LootTable.LevelRange(e.key)
    end
    table.sort(list, function(a, b)
        if (a.order ~= nil) ~= (b.order ~= nil) then
            return a.order ~= nil
        end
        if a.order and a.order ~= b.order then
            return a.order < b.order
        end
        local ra, rb = rank[a.key or ""], rank[b.key or ""]
        if (ra ~= nil) ~= (rb ~= nil) then
            return ra ~= nil -- (one order for all three kinds, or the sort is not a sort)
        end
        if ra and ra ~= rb then
            return ra < rb -- wings of one dungeon in the table's order
        end
        return a.name < b.name
    end)
    return list
end

local function Find(list, name)
    for _, e in ipairs(list) do
        if e.name == name then
            return e
        end
    end
    return nil
end

local function Favorite(run)
    return ns.RunLog.IsFavorite(run)
end

local function KilledIn(run, boss)
    for _, k in ipairs(run.kills or {}) do
        if SameBoss(k.name, boss) then
            return true
        end
    end
    for _, d in ipairs(run.drops) do
        if SameBoss(d.boss, boss) then
            return true
        end
    end
    return false
end

-- The dungeon's bosses in kill order: { name, items = { itemID, ... } }: the loot table's, then (English client,
-- where the names match) bosses killed in your runs that the table does not list.
-- The loot table's bosses of a dungeon never change: built once per key. Callers only read the entries.
local tableBosses = {} -- [loot table key] = { { name, npc, look, items, simple }, ... }
local function TableBosses(key)
    local list = tableBosses[key]
    if not list then
        list = {}
        for _, boss in ipairs(LootTable.Dungeon(key) or {}) do
            local b = { name = boss[1], npc = boss.npc, look = boss.look, level = boss.level, rare = boss.rare, items = {}, simple = Simple(boss[1]) or "" }
            for i = 2, #boss do
                b.items[#b.items + 1] = boss[i]
            end
            list[#list + 1] = b
        end
        tableBosses[key] = list
    end
    return list
end

local function BuildBossList(e)
    local list, have = {}, {}
    for _, b in ipairs(e.key and TableBosses(e.key) or {}) do
        list[#list + 1] = b
        have[b.simple] = true
    end
    local english = not GetLocale or (GetLocale() or ""):sub(1, 2) == "en"
    if #list > 0 and not english then
        return list -- the game's boss names would not match the table's English ones and show up twice
    end
    for i = #e.runs, 1, -1 do -- oldest run first, so new bosses come in the order of their first kill
        for _, k in ipairs(e.runs[i].kills or {}) do
            local key = k.name and Simple(k.name)
            if key and not have[key] then
                have[key] = true
                list[#list + 1] = { name = k.name, items = {} }
            end
        end
    end
    return list
end

-- One draw of the front page asks for every dungeon's bosses up to three times (upgrade count, search, card):
-- kept on the entry, which Dungeons() builds anew for each draw, so new runs are always seen.
local function BossList(e)
    e.bossList = e.bossList or BuildBossList(e)
    return e.bossList
end

-- What the runs saw of one boss: kills = runs it died in; per item ID: runs it dropped in, my wins, the last winner.
-- Items of this boss that dropped but are not in `items` go to `extra`.
-- `bosses` is the dungeon's boss list: an item two bosses can drop (Scarlet Leggings in Scarlet Monastery) only
-- counts here when the drop was not noted for the other boss.
local function BossStats(runs, boss, items, bosses)
    local listed = {}
    for _, id in ipairs(items) do
        listed[id] = true
    end
    local function OtherBoss(name)
        if not name or SameBoss(name, boss) then
            return false
        end
        for _, b in ipairs(bosses) do
            if SameBoss(b.name, name) then
                return true
            end
        end
        return false
    end
    local stats = { kills = 0, items = {}, extra = {} }
    for _, run in ipairs(runs) do
        if KilledIn(run, boss) then
            stats.kills = stats.kills + 1
        end
        local inRun = {}
        for _, d in ipairs(run.drops) do
            local id = ItemID(d.item)
            if id and ((listed[id] and not OtherBoss(d.boss)) or SameBoss(d.boss, boss)) then
                local s = stats.items[id]
                if not s then
                    s = { dropped = 0, mine = 0, link = d.item }
                    stats.items[id] = s
                    if not listed[id] then
                        stats.extra[#stats.extra + 1] = id
                    end
                end
                if not inRun[id] then
                    inRun[id] = true
                    s.dropped = s.dropped + 1
                end
                if d.player.isSelf then
                    s.mine = s.mine + 1
                    s.me = d.player
                end
                s.winner = s.winner or d.player -- runs are newest first: the first winner met is the last one
            end
        end
    end
    return stats
end

-- Items the book asked the game for: true while it waits, false once the answer came (also "no such item"). Each
-- item is asked for once per session, so an item the client does not have cannot make the book redraw forever.
local asked = {}

-- The item's link when the game has it loaded; otherwise asks for it once (its arrival redraws the book).
local function ItemLink(id, seen)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, link = false, nil, nil
    if getInfo then
        ok, _, link = pcall(getInfo, id) -- also starts loading the item when the client does not have it
    end
    if ok and type(link) == "string" then
        return link
    end
    if asked[id] == nil then
        asked[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
    end
    return seen
end

-- The arrow and gain when the item would be a real upgrade for you (UPGRADE_MIN or more on a Pawn scale, or by
-- Quest Buddy's weights when those are the ones scoring), else nil (also without either or with the option off).
local function BigUpgrade(link)
    local gain = link and ns.UpgradeGain(link)
    return gain and gain >= UPGRADE_MIN and ns.UpgradeMarker(link) or nil
end

local function PawnOn()
    return ns.UpgradesReady() or false
end

-- Pawn is slow to answer (it reads each item's tooltip) and the front page counts upgrades over every dungeon's
-- loot, over a thousand items: asking all of them at once froze the game. Items Pawn has not answered yet are
-- asked a few per frame in the background, never during a fight. Dungeons in your level range go first, so the
-- cards that matter are right soonest; the open book redraws now and then while answers come in, and once at the
-- end (a dungeon is faded only once every item of it has an answer).
local PAWN_PER_FRAME = 6
local pawnFirst, pawnLater = { head = 1, tail = 0 }, { head = 1, tail = 0 } -- links waiting, oldest first
local pawnTried = {} -- [link] = true once asked (until new item data or gear)
local pawnUrgent = {} -- [item ID] = true: an item of a dungeon in your range, still loading when it was counted
local pawnWorker, pawnRedrawAt
local onPawnDone -- redraws the book (set by src/LootBook.lua through SetPawnDone)

local function PopPawn(q)
    if q.head > q.tail then
        q.head, q.tail = 1, 0
        return nil
    end
    local link = q[q.head]
    q[q.head] = nil
    q.head = q.head + 1
    return link
end

local function PawnStep(self)
    if InCombatLockdown and InCombatLockdown() then
        return -- Pawn's tooltip reading would cost frames in a fight: wait for its end
    end
    for _ = 1, PAWN_PER_FRAME do
        local link = PopPawn(pawnFirst) or PopPawn(pawnLater)
        if not link then
            self:Hide()
            pawnRedrawAt = nil
            if onPawnDone then
                onPawnDone()
            end
            return
        end
        BigUpgrade(link)
    end
    local now = GetTime and GetTime()
    if now and onPawnDone then
        if not pawnRedrawAt then
            pawnRedrawAt = now + 1 -- redraws the open book at most once a second
        elseif now >= pawnRedrawAt then
            pawnRedrawAt = now + 1 -- redraws the open book at most once a second
            onPawnDone()
        end
    end
end

-- first: the item belongs to a dungeon in your level range and is asked before the others.
local function AskPawnLater(link, first)
    if pawnTried[link] or not CreateFrame then
        return
    end
    pawnTried[link] = true
    local q = first and pawnFirst or pawnLater
    q.tail = q.tail + 1
    q[q.tail] = link
    if not pawnWorker then
        pawnWorker = CreateFrame("Frame")
        pawnWorker:SetScript("OnUpdate", PawnStep)
    end
    pawnWorker:Show()
end

-- Pawn's arrow for a loot table item, and whether Pawn has answered for it; an item Pawn has not answered yet
-- counts as none for now and is asked in the background.
local function KnownUpgradeOf(id, seen, first)
    local link = ItemLink(id, seen)
    if not link then
        if first then
            pawnUrgent[id] = true -- asked first once its data arrives
        end
        return nil, false
    end
    if ns.UpgradeAnswered(link) then
        return BigUpgrade(link), true
    end
    AskPawnLater(link, first)
    return nil, false
end

-- How many items of the dungeon's loot table would be upgrades for you (0 without Pawn), as far as Pawn has
-- answered yet; and true once Pawn has answered for every item (only then does 0 mean "nothing for you").
local function CountUpgrades(e, first)
    if not PawnOn() then
        return 0, false
    end
    local seen = {}
    for _, run in ipairs(e.runs) do
        for _, d in ipairs(run.drops) do
            local id = ItemID(d.item)
            if id then
                seen[id] = d.item
            end
        end
    end
    local n, all, any = 0, true, false
    for _, boss in ipairs(BossList(e)) do
        for _, id in ipairs(boss.items) do
            local arrow, answered = KnownUpgradeOf(id, seen[id], first)
            if arrow then
                n = n + 1
            end
            all = all and answered
            any = true
        end
    end
    return n, all and any
end

-- The player's level, or nil when the game does not tell it.
local function PlayerLevel()
    local level = UnitLevel and UnitLevel("player")
    if not PlainNumber(level) or level < 1 then
        return nil
    end
    return level
end

-- True when you are below or above the dungeon's level range.
local function OutOfRange(e)
    local level = e.minLevel and PlayerLevel()
    return level ~= nil and (level < e.minLevel or level > e.maxLevel)
end

-- "Level 17-24", or nil for a dungeon whose range the book does not know.
local function LevelText(e)
    return e.minLevel and ns.L("book_levels", e.minLevel, e.maxLevel) or nil
end

-- The run's loot by boss, in the order the bosses died; drops of no boss (trash) last as "Other loot".
local function Sections(run)
    local list, by = {}, {}
    local function Section(name)
        local key = name:lower()
        local s = by[key]
        if not s then
            s = { boss = name, drops = {} }
            by[key] = s
            list[#list + 1] = s
        end
        return s
    end
    for _, k in ipairs(run.kills or {}) do
        if k.name then
            Section(k.name).at = k.at
        end
    end
    local other = { drops = {} }
    for _, d in ipairs(run.drops) do
        local s = d.boss and Section(d.boss) or other
        s.drops[#s.drops + 1] = d
        s.at = s.at or d.at
    end
    if #other.drops > 0 then
        list[#list + 1] = other
    end
    return list
end

-- The others in the run, class-colored, in the order they joined.
local function Party(run)
    local players = {}
    for _, p in pairs(run.roster) do
        if not p.isSelf then
            players[#players + 1] = p
        end
    end
    table.sort(players, function(a, b) return (a.order or 0) < (b.order or 0) end)
    local names = {}
    for i, p in ipairs(players) do
        names[i] = Colored(p)
    end
    return table.concat(names, ", ")
end

local function MyWins(runs)
    local n = 0
    for _, run in ipairs(runs) do
        for _, d in ipairs(run.drops) do
            if d.player.isSelf then
                n = n + 1
            end
        end
    end
    return n
end

-- The name of an item: from the game when it has it loaded, else from a link seen in a run.
-- Through ItemLink: an item still loading is asked for, so the search runs again when its name arrives.
local function ItemName(id, link)
    local known = ItemLink(id, link)
    return type(known) == "string" and known:match("%[(.-)%]") or nil
end

-- What of the dungeon matches the search text (lowercase): true for its name, else "Boss" or "Boss: Item"; nil if
-- nothing does.
local function Match(e, text)
    if e.name:lower():find(text, 1, true) then
        return true
    end
    local seen = {}
    for _, run in ipairs(e.runs) do
        for _, d in ipairs(run.drops) do
            local id = ItemID(d.item)
            if id then
                seen[id] = d.item
            end
        end
    end
    for _, boss in ipairs(BossList(e)) do
        if boss.name:lower():find(text, 1, true) then
            return boss.name
        end
        for _, id in ipairs(boss.items) do
            local name = ItemName(id, seen[id])
            if name and name:lower():find(text, 1, true) then
                return boss.name .. ": " .. name
            end
        end
    end
    for id, link in pairs(seen) do
        local name = ItemName(id, link)
        if name and name:lower():find(text, 1, true) then
            return name
        end
    end
    return nil
end

-- Upgrade counts of the dungeons outside your level range are made in the background, one dungeon per frame, after
-- the book has opened: counting every dungeon at once asked the game for some nine hundred items in one frame and
-- made the first open stutter. The front page shows the last count meanwhile, and redraws when a count changed.
local Defer = { queue = {}, head = 1, tail = 0, result = {}, changed = false }

function Defer.Count(e)
    local n, all = CountUpgrades(e, not OutOfRange(e))
    local k = e.key or e.name
    local old = Defer.result[k]
    if not old or old[1] ~= n or old[2] ~= all then
        Defer.result[k] = { n, all }
        Defer.changed = true
    end
    return n, all
end

function Defer.Step(self)
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    if Defer.head > Defer.tail then
        self:Hide()
        Defer.queue, Defer.head, Defer.tail = {}, 1, 0
        if Defer.changed and onPawnDone then
            Defer.changed = false
            onPawnDone()
        end
        return
    end
    local e = Defer.queue[Defer.head]
    Defer.queue[Defer.head] = nil
    Defer.head = Defer.head + 1
    Defer.Count(e)
end

-- Forgets the dungeons still waiting: each draw of the front page queues its own (Dungeons() builds new entries).
function Defer.Reset()
    Defer.queue, Defer.head, Defer.tail = {}, 1, 0
end

-- The dungeon's upgrade count: at once when `now` (a dungeon in your range, a search, the Upgrades filter), else
-- the last count while a fresh one is made in the background.
function Defer.Of(e, now)
    if now or not PawnOn() or not CreateFrame then
        return Defer.Count(e)
    end
    Defer.tail = Defer.tail + 1
    Defer.queue[Defer.tail] = e
    if not Defer.worker then
        Defer.worker = CreateFrame("Frame")
        Defer.worker:SetScript("OnUpdate", Defer.Step)
    end
    Defer.worker:Show()
    local r = Defer.result[e.key or e.name]
    if r then
        return r[1], r[2]
    end
    return 0, false
end

local function HasFavorite(e)
    for _, run in ipairs(e.runs) do
        if Favorite(run) then
            return true
        end
    end
    return false
end

local questCache = {} -- [name] = result from QuestTrackerProAPI.GetDungeonQuests (or false)

local function QTPReady()
    local qtp = _G.QuestTrackerProAPI
    if type(qtp) ~= "table" or type(qtp.GetDungeonQuests) ~= "function" then
        return false
    end
    if type(qtp.IsReady) ~= "function" then
        return true
    end
    local ok, ready = pcall(qtp.IsReady)
    return ok and ready == true
end

local function DungeonQuests(e)
    if not QTPReady() then
        return nil
    end
    local cacheKey = e.key or e.name
    if questCache[cacheKey] ~= nil then
        return questCache[cacheKey] or nil
    end
    local ok, data = pcall(_G.QuestTrackerProAPI.GetDungeonQuests, e.key, e.name)
    local res = (ok and type(data) == "table") and data or false
    questCache[cacheKey] = res
    if res and not e.minLevel and type(res.minLevel) == "number" and type(res.maxLevel) == "number" then
        e.minLevel, e.maxLevel = res.minLevel, res.maxLevel
    end
    return res or nil
end

-- The quest items your log still needs (from Quest Tracker Pro), asked once until the quest log changes.
local needCache
local function QuestItemNeeds()
    local qtp = QTPReady() and _G.QuestTrackerProAPI
    if not (qtp and type(qtp.GetQuestItemNeeds) == "function") then
        return nil -- no Monra - Quest Buddy, or an older one
    end
    if needCache == nil then
        local ok, list = pcall(qtp.GetQuestItemNeeds)
        needCache = (ok and type(list) == "table") and list or false
    end
    return needCache or nil
end

-- The quest items a boss drops for you: { { need = entry of QuestItemNeeds, source = that boss's source } }.
local function BossQuestItems(boss)
    local out = {}
    local target = Simple(boss.name)
    for _, need in ipairs(QuestItemNeeds() or {}) do
        for _, src in ipairs(need.sources or {}) do
            if (boss.npc and src.id == boss.npc) or (target and Simple(src.name) == target) then
                out[#out + 1] = { need = need, source = src }
                break
            end
        end
    end
    return out
end

local QUEST_ICON = "|TInterface\\GossipFrame\\ActiveQuestIcon:0|t"
local QUEST_AVAIL_ICON = "|TInterface\\GossipFrame\\AvailableQuestIcon:0|t"

-- "Item 1/3": a quest item and how many you have.
local function NeedText(n)
    return string.format("%s %d/%d", n.name or ("#" .. tostring(n.itemID)), n.ful or 0, n.req or 1)
end

-- The dungeons the filter buttons and the search box let through, each with what matched the search.
local function Filtered(list)
    local text = view.search and view.search:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    local qtp = QTPReady()
    local out = {}
    Defer.Reset()
    for _, e in ipairs(list) do
        local filter = view.filter
        if filter == "upgrades" and not PawnOn() then
            filter = "all" -- Pawn gone or the option turned off since the button was clicked
        elseif filter == "quests" and not qtp then
            filter = "all"
        end
        local upgrades, allAnswered = Defer.Of(e, filter == "upgrades" or text ~= "" or not OutOfRange(e))
        local qd = qtp and DungeonQuests(e) or nil
        local qc = qd and qd.counts
        local openQuests = qc and ((qc.inLog or 0) + (qc.available or 0)) or 0
        local pass = filter == "played" and #e.runs > 0 or filter == "new" and #e.runs == 0
            or filter == "favorites" and HasFavorite(e) or filter == "upgrades" and upgrades > 0
            or filter == "quests" and openQuests > 0
            or filter == nil or filter == "all"
        local matched = pass and (text == "" or Match(e, text))
        if matched then
            out[#out + 1] = { e = e, matched = matched ~= true and matched or nil, upgrades = upgrades,
                noUpgrades = allAnswered and upgrades == 0, quests = qd }
        end
    end
    return out
end

-- The book redraws itself when Pawn has answered (src/LootBook.lua sets this when it loads).
local function SetPawnDone(fn)
    onPawnDone = fn
end

-- Quest Tracker Pro's quest data changed: ask it again on the next draw.
local function ForgetQuests()
    wipe(questCache)
    needCache = nil
end

-- ===== shared with the other files =====
ns.BookData = {
    view = view, asked = asked, pawnTried = pawnTried, pawnUrgent = pawnUrgent, Defer = Defer,
    SetPawnDone = SetPawnDone, ForgetQuests = ForgetQuests,
    AskPawnLater = AskPawnLater, BigUpgrade = BigUpgrade, BossList = BossList, BossQuestItems = BossQuestItems,
    BossStats = BossStats, CountUpgrades = CountUpgrades, DungeonQuests = DungeonQuests,
    Dungeons = Dungeons, EntryName = EntryName, Favorite = Favorite, Filtered = Filtered, Find = Find,
    FormatDate = FormatDate, ItemLink = ItemLink, LevelText = LevelText, MyWins = MyWins, NeedText = NeedText,
    OutOfRange = OutOfRange, Party = Party, PawnOn = PawnOn, QTPReady = QTPReady, SameBoss = SameBoss,
    Sections = Sections, QUEST_ICON = QUEST_ICON, QUEST_AVAIL_ICON = QUEST_AVAIL_ICON,
}
