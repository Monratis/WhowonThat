-- Who Won That: the loot book. A dungeon journal for your own runs. The front page shows every dungeon as a picture
-- card (in level order, also the ones you have not played); a dungeon's page has two tabs: Bosses (what each boss
-- can drop, who of your groups won it and how often it dropped) and My runs (your saved runs, and in one who won what).
local _, ns = ...

local ClassColor, DungeonBook, FormatDuration, KindIcon = ns.ClassColor, ns.DungeonBook, ns.FormatDuration, ns.KindIcon
local LABEL_COLOR, MakeDetailRow, MatchFont, MUTED_B = ns.LABEL_COLOR, ns.MakeDetailRow, ns.MatchFont, ns.MUTED_B
local MUTED_G, MUTED_R, SetClassColor, SetClassIcon = ns.MUTED_G, ns.MUTED_R, ns.SetClassColor, ns.SetClassIcon
local ItemTexture, StyleItemBorder, Accent, Gradient = ns.ItemTexture, ns.StyleItemBorder, ns.SummaryAccent, ns.Gradient
local MakeTile, AddEdges = ns.MakeTile, ns.AddEdges
local SUMMARY_DOT, SUMMARY_PAD = ns.SUMMARY_DOT, ns.SUMMARY_PAD
local LootTable, BookArt, Simple = ns.LootTable, ns.BookArt, ns.DungeonBook.Simple

local BOOK_FRAME_NAME = "WhoWonThatLootBook"
local BOOK_WIDTH, BOOK_HEIGHT = 720, 572
local HEADER = 58                                          -- the book's own header: emblem, title, close button
local TOP = HEADER + 10                                    -- below the header and its rule
local FOOT = 34                                            -- the strip under every list: the settings gear at the
                                                           -- right, a run's star and numbers at the left
local EMBLEM = "Interface\\AddOns\\WhoWonThat\\emblem.tga" -- the icon without its dark background
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"                  -- the game's book and journal face (Latin letters only)
local LATIN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true,
    ptBR = true }
local INNER_WIDTH = BOOK_WIDTH - 2 * SUMMARY_PAD - 8       -- width of the rows in a list panel
local CARD_GAP = 10
local CARD_WIDTH = (INNER_WIDTH - CARD_GAP) / 2
local CARD_HEIGHT = 112
local BANNER_HEIGHT = 84                                   -- the dungeon's picture on its page
local MAIN_TOP = TOP + BANNER_HEIGHT + 34                  -- the list of a dungeon's page, under the banner and tabs
local BOSS_ROW, RUN_ROW, ITEM_ROW, HEAD_ROW = 48, 38, 24, 22
local FACE = 38                                            -- a boss's portrait in its row
local TILE, TILE_GAP = 28, 3                               -- the item tiles of a boss's row
local TILES = 11                                           -- tiles shown in a boss's row; more give "+N"
local PAWN_ARROW = "Interface\\AddOns\\Pawn\\Textures\\UpgradeArrow"
local WISH_STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" -- the wishlist mark (a gold star)
local WON_X = 440                                          -- where the "won by" column of an item row starts
local FILTER_HEIGHT = 26                                   -- the search and filter bar of the front page
local CHIP_HEIGHT = 22                                     -- a filter button inside its group
local FILTERS = { { id = "all", text = "book_filter_all" }, { id = "played", text = "book_filter_played" },
    { id = "new", text = "book_filter_new" }, { id = "favorites", text = "book_filter_favorites" },
    { id = "upgrades", text = "book_filter_upgrades" }, { id = "quests", text = "book_filter_quests" } }
local UPGRADE_GREEN = ns.CODES.good
local SEARCH_DELAY = 0.25 -- seconds after the last key before the search runs
local UPGRADE_MIN = 0.20 -- the book counts an item as an upgrade from this Pawn gain on (item level alone: never)
local GOLD_R, GOLD_G, GOLD_B = ns.RGB("title")
local PARCH_R, PARCH_G, PARCH_B = ns.RGB("parch")   -- names of dungeons not played yet
local SOFT_R, SOFT_G, SOFT_B = ns.RGB("text")       -- secondary text on pictures (bright: the art behind is busy)
local FADED_R, FADED_G, FADED_B = ns.RGB("dim")     -- names on cards of dungeons with nothing for you
local OUT_R, OUT_G, OUT_B = ns.RGB("bad")          -- a level range you are outside of
local OUT_COLOR = ns.CODES.bad                     -- the same color inside a text
local STAR_FILE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" -- the star of a favorite run

local book          -- the window, made on first use
local cards, content -- scroll children: the front page's cards and a dungeon page's list
-- level: "home", or a page of view.dungeon: "bosses", "boss" (view.boss), "runs" or "run" (view.run)
local view = { level = "home" } -- also filter ("all", "played", "new", "favorites", "upgrades") and search
local trail = {}    -- pages Back leads to, newest last
local Render        -- draws everything (defined below the pages)

-- ----- reused widgets -----
local pools = {}
local function Take(kind, make)
    local p = pools[kind]
    if not p then
        p = { list = {}, used = 0 }
        pools[kind] = p
    end
    p.used = p.used + 1
    local w = p.list[p.used]
    if not w then
        w = make()
        p.list[p.used] = w
    end
    w:ClearAllPoints()
    w:Show()
    return w
end

local function ReleaseAll()
    for _, p in pairs(pools) do
        for i = 1, #p.list do
            p.list[i]:Hide()
        end
        p.used = 0
    end
end

local function Text(parent, template)
    local fs = MatchFont(parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall"))
    fs:SetWordWrap(false)
    return fs
end

local function MakeBand()
    return content:CreateTexture(nil, "BACKGROUND")
end

local function MakeLabel()
    return Text(content)
end

local function Highlight(b, alpha)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    local function Paint()
        hl:SetColorTexture(Accent())
        hl:SetAlpha(alpha)
    end
    Paint()
    ns.Theme.OnRestyle(Paint)
end

local function SetTab(tab, active)
    local r, g, b = Accent()
    tab.line:SetColorTexture(r, g, b, 1)
    tab.line:SetShown(active)
    if active then
        tab.label:SetTextColor(1, 1, 1)
    else
        tab.label:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end
    tab:SetWidth(math.max(60, (tab.label:GetStringWidth() or 0) + 24))
end

-- A filter button of the front page, one of a joined group: the chosen one is filled with the accent color.
local function SetChip(chip, active)
    local r, g, b = Accent()
    chip.fill:SetColorTexture(r, g, b, 0.24)
    chip.fill:SetShown(active)
    if active then
        chip.label:SetTextColor(1, 1, 1)
    else
        chip.label:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end
    chip:SetWidth(math.max(48, (chip.label:GetStringWidth() or 0) + 22))
end

local function OnClickOpen(self)
    if self.open then
        self.open()
    end
end

-- a clickable row of the runs list: title on the left, a note on the right, a second line under the title
local function MakeNavRow()
    local b = CreateFrame("Button", nil, content)
    Highlight(b, 0.1)
    b.title = Text(b, "GameFontHighlight")
    b.title:SetJustifyH("LEFT")
    b.note = Text(b)
    b.note:SetPoint("RIGHT", -8, 0)
    b.note:SetJustifyH("RIGHT")
    b.note:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    b.line = Text(b)
    b.line:SetJustifyH("LEFT")
    b:SetScript("OnClick", OnClickOpen)
    return b
end

local function Band(y, h, r, g, b, a)
    local t = Take("band", MakeBand)
    t:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    t:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
    t:SetHeight(h)
    t:SetColorTexture(r, g, b, a)
end

local function Zebra(y, h, i)
    if i % 2 == 0 then
        Band(y, h, 1, 1, 1, 0.03)
    end
end

-- a muted text in the main list (own pool: these get a width the other labels do not reset)
local function Label(text, x, y, width, justify)
    local fs = Take("label", MakeLabel)
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    fs:SetWidth(width)
    fs:SetWordWrap(false)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetText(text)
    fs:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    return fs
end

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
        if ra and rb and ra ~= rb then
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
            local b = { name = boss[1], npc = boss.npc, look = boss.look, items = {}, simple = Simple(boss[1]) or "" }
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

-- Pawn's arrow and gain when the item would be a real upgrade for you (UPGRADE_MIN or more on a Pawn scale), else
-- nil (also without Pawn or with the option off).
local function BigUpgrade(link)
    local gain = link and ns.UpgradeGain(link)
    return gain and gain >= UPGRADE_MIN and ns.UpgradeMarker(link) or nil
end

local function PawnOn()
    return ns.PawnReady() or false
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
local onPawnDone -- set below the book: redraws it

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
    if type(level) ~= "number" or (issecretvalue and issecretvalue(level)) or level < 1 then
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

-- ----- navigation -----
-- Opens a page of the chosen dungeon. A tab or another dungeon starts over; a page opened from a page remembers it.
local function Go(level, key, remember)
    if remember then
        trail[#trail + 1] = { level = view.level, run = view.run, boss = view.boss }
    else
        trail = {}
    end
    view.level = level
    if level == "run" then
        view.run = key
    elseif level == "boss" then
        view.boss = key
    end
    Render()
end

local function ChooseDungeon(name)
    view.dungeon = name
    Go("bosses")
end

local UP = { run = "runs", boss = "bosses", runs = "home", bosses = "home", quests = "home" }
local function Back()
    local last = table.remove(trail)
    if last then
        view.level, view.run, view.boss = last.level, last.run, last.boss
    else
        view.level = UP[view.level] or view.level
    end
    Render()
end

-- The star in front of a run: lit for a favorite, faint otherwise; a click turns it on or off.
local function MakeStarButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.tex:SetTexture(STAR_FILE)
    b:SetScript("OnClick", function(self)
        if self.run then
            ns.RunLog.SetFavorite(self.run, not Favorite(self.run))
            Render(true)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if GameTooltip and self.run then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.L(Favorite(self.run) and "book_unfavorite" or "book_favorite"), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

local function SetStar(b, run)
    b.run = run
    local on = Favorite(run)
    b.tex:SetDesaturated(not on)
    b.tex:SetAlpha(on and 1 or 0.3)
end

-- ----- the front page: a card per dungeon -----
local function MakeCard()
    local b = CreateFrame("Button", nil, cards)
    b:SetSize(CARD_WIDTH, CARD_HEIGHT)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.art = b:CreateTexture(nil, "BORDER")
    b.art:SetPoint("TOPLEFT", 1, -1)
    b.art:SetPoint("BOTTOMRIGHT", -1, 1)
    b.shade = b:CreateTexture(nil, "ARTWORK") -- darkens the top, where the name is
    b.shade:SetPoint("TOPLEFT", 1, -1)
    b.shade:SetPoint("TOPRIGHT", -1, -1)
    b.shade:SetHeight(44)
    b.shade:SetColorTexture(1, 1, 1, 1)
    Gradient(b.shade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.85)
    b.foot = b:CreateTexture(nil, "ARTWORK")
    b.foot:SetPoint("BOTTOMLEFT", 1, 1)
    b.foot:SetPoint("BOTTOMRIGHT", -1, 1)
    b.foot:SetHeight(40)
    b.foot:SetColorTexture(1, 1, 1, 1)
    Gradient(b.foot, "VERTICAL", 0, 0, 0, 0.88, 0, 0, 0, 0)
    b.line = b:CreateTexture(nil, "OVERLAY") -- a thin accent line under a dungeon you played
    b.line:SetPoint("BOTTOMLEFT", 1, 1)
    b.line:SetPoint("BOTTOMRIGHT", -1, 1)
    b.line:SetHeight(2)
    AddEdges(b, "OVERLAY", 1, 1, 1, 0.08) -- a faint frame keeps dark pictures apart from the dark panel
    b.hover = AddEdges(b, "HIGHLIGHT", 1, 1, 1, 0.9) -- the accent frame under the mouse (colored when drawn)
    local lift = b:CreateTexture(nil, "HIGHLIGHT")
    lift:SetPoint("TOPLEFT", 1, -1)
    lift:SetPoint("BOTTOMRIGHT", -1, 1)
    lift:SetColorTexture(1, 1, 1, 0.05)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b.name:SetPoint("TOPLEFT", 14, -12)
    b.name:SetPoint("RIGHT", -90, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.name:SetShadowOffset(1, -1)
    b.name:SetShadowColor(0, 0, 0, 1)
    b.level = Text(b)
    b.level:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    b.level:SetShadowOffset(1, -1)
    b.level:SetShadowColor(0, 0, 0, 1)
    b.runs = Text(b)
    b.runs:SetPoint("TOPRIGHT", -14, -15)
    b.runs:SetShadowOffset(1, -1)
    b.runs:SetShadowColor(0, 0, 0, 1)
    b.info = Text(b)
    b.info:SetPoint("BOTTOMLEFT", 14, 11)
    b.info:SetPoint("RIGHT", -14, 0)
    b.info:SetJustifyH("LEFT")
    b.info:SetShadowOffset(1, -1)
    b.info:SetShadowColor(0, 0, 0, 1)
    b:SetScript("OnClick", OnClickOpen)
    return b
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
        return nil -- no Quest Tracker Pro, or an older one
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

-- The dungeon pictures are big files: on the first open, loading every card's at once made the game stutter. Only
-- the cards in view (and a row above and below) get theirs; the rest as the list is scrolled to them. A card keeps
-- its picture while it shows the same dungeon.
function Defer.ShowArt()
    local p = pools.card
    if not (book and p) then
        return
    end
    local scroll = book.homeScroll
    local top = scroll:GetVerticalScroll() or 0
    local h = scroll:GetHeight() or 0
    if h <= 0 then
        h = BOOK_HEIGHT
    end
    local r, g, b = Accent()
    for i = 1, p.used do
        local card = p.list[i]
        local y = math.floor((i - 1) / 2) * (CARD_HEIGHT + CARD_GAP)
        if card.pictured ~= true and y + 2 * CARD_HEIGHT >= top and y <= top + h + CARD_HEIGHT then
            local e = card.artOf
            card.pictured = BookArt.SetDungeonArt(card.art, e.name, e.key, (CARD_WIDTH - 2) / (CARD_HEIGHT - 2))
            card.art:SetShown(card.pictured)
            if not card.pictured then
                card.bg:SetColorTexture(r * 0.25, g * 0.25, b * 0.25, 0.9)
            end
        end
    end
end

local function RenderHome(list)
    local r, g, b = Accent()
    local shown = Filtered(list)
    for i, f in ipairs(shown) do
        local e = f.e
        local card = Take("card", MakeCard)
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", cards, "TOPLEFT", col * (CARD_WIDTH + CARD_GAP), -row * (CARD_HEIGHT + CARD_GAP))
        if card.artOf == nil or card.artOf.name ~= e.name or card.artOf.key ~= e.key then
            card.pictured = nil -- another dungeon on this card: its picture comes once the card is in view
            card.art:Hide()
        end
        card.artOf = e
        if card.pictured ~= false then
            card.bg:SetColorTexture(0, 0, 0, 0.6)
        end
        local outOfRange = OutOfRange(e)
        -- nothing for you here (wrong level, or Pawn found no upgrade): a grey picture; not played yet: a dimmer one
        card.faded = outOfRange or f.noUpgrades
        card.art:SetDesaturated(card.faded)
        card.art:SetAlpha(card.faded and 0.35 or #e.runs == 0 and 0.75 or 1)
        card.name:SetText(e.name)
        if card.faded then
            card.name:SetTextColor(FADED_R, FADED_G, FADED_B)
        elseif #e.runs > 0 then
            card.name:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
        else
            card.name:SetTextColor(PARCH_R, PARCH_G, PARCH_B)
        end
        card.level:SetText(LevelText(e) or "")
        if outOfRange then
            card.level:SetTextColor(OUT_R, OUT_G, OUT_B)
        else
            card.level:SetTextColor(SOFT_R, SOFT_G, SOFT_B)
        end
        card.runs:SetText(#e.runs > 0 and ns.L("book_tab_runs", #e.runs) or "")
        card.runs:SetTextColor(r, g, b)
        for _, edge in ipairs(card.hover) do
            edge:SetColorTexture(r, g, b, 0.9)
        end
        if f.matched then
            card.info:SetText(f.matched) -- what the search found in this dungeon
            card.info:SetTextColor(r, g, b)
        else
            local upgrades = ""
            if f.upgrades > 0 then
                upgrades = SUMMARY_DOT .. UPGRADE_GREEN .. ns.L("book_upgrades", f.upgrades) .. "|r"
            elseif f.noUpgrades then
                upgrades = SUMMARY_DOT .. ns.L("book_no_upgrades")
            end
            local qstr = ""
            local qc = f.quests and f.quests.counts
            if qc and (qc.total or 0) > 0 then
                local openQ = (qc.inLog or 0) + (qc.available or 0)
                if openQ > 0 then
                    -- at a glance: how many you can still take here and how many you carry already
                    local parts = {}
                    if (qc.available or 0) > 0 then
                        parts[#parts + 1] = QUEST_AVAIL_ICON .. ns.CODES.caution .. ns.L("book_quests_take", qc.available) .. "|r"
                    end
                    if (qc.inLog or 0) > 0 then
                        parts[#parts + 1] = QUEST_ICON .. ns.L("book_quests_in_log", qc.inLog)
                    end
                    qstr = SUMMARY_DOT .. table.concat(parts, " ")
                    if (qc.upgrades or 0) > 0 then
                        qstr = qstr .. " " .. UPGRADE_GREEN .. "(" .. ns.L("book_upgrades", qc.upgrades) .. ")|r"
                    end
                else
                    qstr = SUMMARY_DOT .. ns.CODES.dim .. ns.L("book_quests_done") .. "|r"
                end
            end
            card.info:SetText(ns.L("book_card", #BossList(e), MyWins(e.runs)) .. upgrades .. qstr)
            card.info:SetTextColor(SOFT_R, SOFT_G, SOFT_B)
        end
        card.line:SetColorTexture(r, g, b, 1)
        card.line:SetShown(#e.runs > 0 and not card.faded)
        card.open = function() ChooseDungeon(e.name) end
    end
    book.noMatch:SetShown(#shown == 0)
    -- the filter buttons, joined in one group at the right; "Upgrades" only while Pawn can answer, "Quests" with QTP
    local x, qtp = 2, QTPReady()
    for _, chip in ipairs(book.filters) do
        local shown = (chip.filter ~= "upgrades" or PawnOn()) and (chip.filter ~= "quests" or qtp)
        chip:SetShown(shown)
        if shown then
            SetChip(chip, (view.filter or "all") == chip.filter)
            chip:ClearAllPoints()
            chip:SetPoint("LEFT", book.chips, "LEFT", x, 0)
            x = x + chip:GetWidth()
        end
    end
    book.chips:SetWidth(x + 2)
    local rows = math.ceil(#shown / 2)
    cards:SetHeight(math.max(rows * (CARD_HEIGHT + CARD_GAP), 1))
end

-- ----- the main list: Bosses tab -----
-- A boss's row: face, name, a line about its loot; on the right the items it can drop, each with its tooltip.
local function MakeBossRow()
    local b = CreateFrame("Button", nil, content)
    Highlight(b, 0.1)
    b.ring = b:CreateTexture(nil, "BACKGROUND", nil, 1) -- a dark disc behind the face, also when there is none
    b.ring:SetSize(FACE + 4, FACE + 4)
    b.ring:SetPoint("LEFT", 6, 0)
    b.ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    b.ring:SetVertexColor(0, 0, 0, 0.7)
    b.face = b:CreateTexture(nil, "ARTWORK")
    b.face:SetSize(FACE, FACE)
    b.face:SetPoint("CENTER", b.ring, "CENTER")
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.name:SetPoint("TOPLEFT", FACE + 18, -9)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.name:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    b.note = Text(b)
    b.note:SetPoint("BOTTOMLEFT", FACE + 18, 9)
    b.note:SetJustifyH("LEFT")
    b.note:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    b.more = Text(b)
    b.more:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    b:SetScript("OnClick", OnClickOpen)
    return b
end

-- An item tile of a boss's row; Pawn's arrow in its corner when the item would be an upgrade for you, a star in
-- the other corner when it is on your wishlist (Alt-click).
local function MakeBossTile()
    local t = MakeTile(content, TILE, book and book.styled)
    t.up = t:CreateTexture(nil, "OVERLAY", nil, 2)
    t.up:SetSize(12, 12)
    t.up:SetPoint("TOPLEFT", -2, 2)
    t.up:SetTexture(PAWN_ARROW)
    t.wish = t:CreateTexture(nil, "OVERLAY", nil, 3)
    t.wish:SetSize(13, 13)
    t.wish:SetPoint("TOPRIGHT", 3, 3)
    t.wish:SetTexture(WISH_STAR)
    t.wishable = true
    return t
end

local function RenderBosses(e)
    local y = 0
    local bosses = BossList(e)
    local pawn = PawnOn()
    for i, boss in ipairs(bosses) do
        Zebra(y, BOSS_ROW, i)
        local row = Take("boss", MakeBossRow)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetSize(INNER_WIDTH, BOSS_ROW)
        row:EnableMouse(true)
        row.face:SetShown(BookArt.SetBossFace(row.face, e.name, e.key, boss.name, boss.npc, boss.look))
        local stats = BossStats(e.runs, boss.name, boss.items, bosses)
        local all = {}
        for _, id in ipairs(boss.items) do all[#all + 1] = id end
        for _, id in ipairs(stats.extra) do all[#all + 1] = id end
        local shown = math.min(#all, #all > TILES and TILES - 1 or TILES) -- leave room for "+N"
        local upgrades = 0
        for k = 1, #all do
            local id = all[k]
            local seen = stats.items[id] and stats.items[id].link
            local link = ItemLink(id, seen)
            local up = pawn and BigUpgrade(link)
            if up then
                upgrades = upgrades + 1
            end
            if k <= shown then
                local tile = Take("bossTile", MakeBossTile)
                tile:SetPoint("RIGHT", row, "RIGHT", -(8 + (shown - k) * (TILE + TILE_GAP)), 0)
                tile:SetFrameLevel(row:GetFrameLevel() + 2) -- above the row, so the tile gets the mouse
                tile.link = link or ("item:" .. id)
                tile.icon:SetTexture(ItemTexture(tile.link))
                StyleItemBorder(tile, tile.link)
                tile.up:SetShown(up ~= nil and up ~= false)
                tile.wish:SetShown(ns.Wishlist.Has(id))
            end
        end
        local tilesLeft = INNER_WIDTH - 8 - shown * (TILE + TILE_GAP)
        row.more:ClearAllPoints()
        if #all > shown then
            row.more:SetPoint("RIGHT", row, "LEFT", tilesLeft - 4, 0)
            row.more:SetText("+" .. (#all - shown))
            row.more:Show()
            tilesLeft = tilesLeft - 28
        else
            row.more:Hide()
        end
        -- a boss that drops an item one of your quests needs: marked, and the item named first
        local questItems = BossQuestItems(boss)
        local questNote = ""
        if #questItems > 0 then
            local names = {}
            for _, q in ipairs(questItems) do
                names[#names + 1] = NeedText(q.need)
            end
            questNote = ns.CODES.caution .. ns.L("book_boss_quest_items", table.concat(names, ", ")) .. "|r" .. SUMMARY_DOT
            local cr, cg, cb = ns.RGB("caution")
            Band(y, BOSS_ROW, cr, cg, cb, 0.08)
        end
        row.name:SetPoint("RIGHT", row, "LEFT", tilesLeft - 8, 0)
        row.name:SetText((#questItems > 0 and (QUEST_ICON .. " ") or "") .. boss.name)
        row.note:SetPoint("RIGHT", row, "LEFT", tilesLeft - 8, 0)
        row.note:SetText(questNote
            .. (upgrades > 0 and (UPGRADE_GREEN .. ns.L("book_upgrades", upgrades) .. "|r" .. SUMMARY_DOT) or "")
            .. ns.L("book_boss_note", #all, stats.kills))
        row.open = function() Go("boss", boss.name) end
        y = y + BOSS_ROW
    end
    if #bosses == 0 then
        local none = Label(ns.L("book_no_bosses"), 8, 10, INNER_WIDTH - 16)
        none:SetWordWrap(true)
        y = 48
    end
    return y
end

-- An item row of the summary window, with columns spread over the book's wider list.
local function MakeItemRow()
    local row = MakeDetailRow(content, book and book.styled)
    -- The item's tooltip, plus how many you already have from Monra Bag System: in the bags (live) and in the bank
    -- (from its last bank visit; no line when it has none). Nothing when you have none, or that addon is missing,
    -- cannot tell (an older version) or fails. (Kept inside: this file's main chunk is at Lua's limit of locals.)
    row:SetScript("OnEnter", function(self)
        ns.ItemButtonEnter(self)
        local api, link = _G.MonraBagSystemAPI, self.link
        if not (GameTooltip and type(api) == "table" and type(api.GetItemCounts) == "function" and type(link) == "string") then
            return
        end
        local id = tonumber(link:match("item:(%d+)"))
        local ok, bags, bank = false, nil, nil
        if id then
            ok, bags, bank = pcall(api.GetItemCounts, id)
        end
        bags, bank = type(bags) == "number" and bags or 0, type(bank) == "number" and bank or nil
        -- Monra Bag System adds its own "In Bank: X" line to every item tooltip when that option is on: no second one.
        if ok and bank and type(api.ShowsBankCountTooltip) == "function" then
            local okShows, shows = pcall(api.ShowsBankCountTooltip)
            if okShows and shows == true then
                bank = nil
            end
        end
        if not ok or (bags == 0 and (bank or 0) == 0) then
            return
        end
        GameTooltip:AddLine(ns.L("book_in_bags", bags), MUTED_R, MUTED_G, MUTED_B)
        if bank then
            GameTooltip:AddLine(ns.L("book_in_bank", bank), MUTED_R, MUTED_G, MUTED_B)
        end
        GameTooltip:Show()
    end)
    row.item:SetWidth(WON_X - 40)
    row.cls:ClearAllPoints()
    row.cls:SetPoint("LEFT", WON_X, 0)
    row.winner:ClearAllPoints()
    row.winner:SetPoint("LEFT", WON_X + 18, 0)
    row.winner:SetWidth(150)
    return row
end

-- One item of a boss: the item, who won it (you first), and in how many of the boss's kills it dropped.
local function TableRow(id, s, kills, y, i)
    if s and s.mine > 0 then
        local r, g, b = Accent()
        Band(y, ITEM_ROW, r, g, b, 0.08)
    else
        Zebra(y, ITEM_ROW, i)
    end
    local row = Take("item", MakeItemRow)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    row:SetWidth(INNER_WIDTH)
    local link = ItemLink(id, s and s.link)
    row.link = link or ("item:" .. id)
    row.wishable = true -- Alt-click: wishlist
    row.icon:SetTexture(ItemTexture(row.link))
    StyleItemBorder(row, row.link)
    local upgrade = BigUpgrade(link)
    local qMark, qKind = ns.QuestItemMarker(id)
    local marks = (ns.Wishlist.Has(id) and (ns.Wishlist.STAR .. " ") or "")
        .. (qMark and (qMark .. " ") or "")
        .. (upgrade and (upgrade .. " ") or "")
    local qDone = qKind == "done" and (ns.CODES.dim .. " (" .. ns.L("quest_done_tag") .. ")|r") or ""
    row.item:SetText(link and (marks .. link .. qDone) or ns.L("book_loading"))
    if s and s.mine > 0 then
        row.winner:SetText(ns.L("book_you") .. (s.mine > 1 and (" x" .. s.mine) or ""))
        SetClassColor(row.winner, s.me.class)
        SetClassIcon(row.cls, s.me.class)
    elseif s and s.winner then
        row.winner:SetText(s.winner.short)
        SetClassColor(row.winner, s.winner.class)
        SetClassIcon(row.cls, s.winner.class)
    else
        row.winner:SetText("")
        row.cls:Hide()
    end
    row.roll:SetText(kills > 0 and ((s and s.dropped or 0) .. "/" .. kills) or ns.CODES.dim .. "-|r")
    return y + ITEM_ROW
end

-- A quest item the boss drops for you (from Quest Tracker Pro): the item, how many you have, the quest it is for.
-- Click: the quest in Quest Tracker Pro (what to look for, where); Alt-click: a waypoint to the boss.
local function MakeNeedRow()
    local b = CreateFrame("Button", nil, content)
    Highlight(b, 0.1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ITEM_ROW - 4, ITEM_ROW - 4)
    b.icon:SetPoint("LEFT", 8, 0)
    b.text = Text(b)
    b.text:SetPoint("LEFT", ITEM_ROW + 10, 0)
    b.text:SetPoint("RIGHT", -8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
        local qtp = _G.QuestTrackerProAPI
        local n = self.need
        if not (n and type(qtp) == "table") then
            return
        end
        if IsAltKeyDown and IsAltKeyDown() and type(qtp.PointToQuestItem) == "function" then
            pcall(qtp.PointToQuestItem, n.itemID, self.npc)
        elseif type(qtp.OpenQuestDetails) == "function" then
            pcall(qtp.OpenQuestDetails, n.questID)
        end
    end)
    b:SetScript("OnEnter", function(self)
        local n = self.need
        if not (n and GameTooltip) then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. n.itemID)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("quest_needed", n.questName or "?"), 1, 0.82, 0, true)
        GameTooltip:AddLine(ns.L("book_need_tip_click"), 0.4, 1, 0.4, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

local function NeedRow(q, npc, y, i)
    Zebra(y, ITEM_ROW, i)
    local row = Take("needRow", MakeNeedRow)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    row:SetSize(INNER_WIDTH, ITEM_ROW)
    row.need, row.npc = q.need, npc
    row.icon:SetTexture(ItemTexture("item:" .. q.need.itemID))
    local rate = q.source and type(q.source.rateText) == "string" and ("  " .. ns.CODES.dim .. q.source.rateText .. "|r")
        or ""
    row.text:SetText(QUEST_ICON .. " " .. ns.CODES.caution .. NeedText(q.need) .. "|r" .. rate .. SUMMARY_DOT
        .. ns.L("book_need_for", q.need.questName or "?"))
    return y + ITEM_ROW
end

local function RenderBoss(e)
    local items, npc, look = {}, nil, nil
    for _, boss in ipairs(BossList(e)) do
        if SameBoss(boss.name, view.boss) then
            items, npc, look = boss.items, boss.npc, boss.look
        end
    end
    local stats = BossStats(e.runs, view.boss, items, BossList(e))
    local r, g, b = Accent()
    Band(0, BOSS_ROW, r, g, b, 0.1)
    local head = Take("boss", MakeBossRow) -- the boss's row of the list as the page's heading
    head:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    head:SetSize(INNER_WIDTH, BOSS_ROW)
    head:EnableMouse(false)
    head.face:SetShown(BookArt.SetBossFace(head.face, e.name, e.key, view.boss, npc, look))
    head.more:Hide()
    head.name:SetPoint("RIGHT", head, "RIGHT", -8, 0)
    head.name:SetText(view.boss)
    head.note:SetPoint("RIGHT", head, "RIGHT", -8, 0)
    head.note:SetText(ns.L("book_killed_in", stats.kills, #e.runs))
    head.open = nil
    local y = BOSS_ROW + 2
    -- first what your quests need from this boss
    local questItems = BossQuestItems({ name = view.boss, npc = npc })
    if #questItems > 0 then
        Band(y, HEAD_ROW, 0, 0, 0, 0.4)
        Label(ns.L("book_need_head"), 8, y + 5, INNER_WIDTH - 16):SetTextColor(ns.RGB("caution"))
        y = y + HEAD_ROW
        for i, q in ipairs(questItems) do
            y = NeedRow(q, npc, y, i)
        end
        y = y + 6
    end
    Label(ns.L("book_col_item"), 32, y + 5, 200)
    Label(ns.L("book_col_won"), WON_X, y + 5, 150)
    Label(ns.L("book_col_dropped"), INNER_WIDTH - 96, y + 5, 90, "RIGHT")
    y = y + HEAD_ROW
    for i, id in ipairs(items) do
        y = TableRow(id, stats.items[id], stats.kills, y, i)
    end
    if #stats.extra > 0 then
        Band(y + 4, HEAD_ROW, 0, 0, 0, 0.4)
        Label(ns.L("book_seen"), 8, y + 9, INNER_WIDTH - 16):SetTextColor(r, g, b)
        y = y + 4 + HEAD_ROW
        for i, id in ipairs(stats.extra) do
            y = TableRow(id, stats.items[id], stats.kills, y, i)
        end
    end
    if #items == 0 and #stats.extra == 0 then
        Label(ns.L("book_no_table"), 8, y + 8, INNER_WIDTH - 16):SetWordWrap(true)
        y = y + 48
    end
    return y
end

-- ----- the main list: Quests tab (when Quest Tracker Pro is loaded) -----
local QUEST_ROW, QUEST_TILES = 44, 4

local function MakeQuestRow()
    local b = CreateFrame("Button", nil, content)
    Highlight(b, 0.1)
    b.chip = Text(b)
    b.chip:SetPoint("LEFT", 8, 0)
    b.chip:SetWidth(28)
    b.chip:SetJustifyH("CENTER")
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.name:SetPoint("TOPLEFT", 42, -7)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.sub = Text(b)
    b.sub:SetPoint("BOTTOMLEFT", 42, 7)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b.sub:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    b:SetScript("OnClick", function(self)
        local qtp = self.quest and _G.QuestTrackerProAPI
        if type(qtp) ~= "table" then
            return
        end
        if IsAltKeyDown and IsAltKeyDown() and type(qtp.PointToQuest) == "function" then
            pcall(qtp.PointToQuest, self.quest.id)
        elseif type(qtp.OpenQuestDetails) == "function" then
            pcall(qtp.OpenQuestDetails, self.quest.id)
        end
    end)
    b:SetScript("OnEnter", function(self)
        local q = self.quest
        if not (q and GameTooltip) then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(q.name or ("#" .. tostring(q.id)), 1, 0.82, 0)
        if q.giverName then
            GameTooltip:AddLine(ns.L("book_quest_giver", q.giverName), 1, 1, 1, true)
        end
        if q.prereqName then
            GameTooltip:AddLine(ns.L("book_quest_prereq", q.prereqName), 1, 0.55, 0.38, true)
        end
        if q.turnInInside then
            GameTooltip:AddLine(ns.L("book_quest_inside"), 0.40, 1, 0.45)
        end
        if q.upgradeText then
            GameTooltip:AddLine(q.upgradeText, 0.40, 1, 0.45)
        end
        for _, n in ipairs(type(q.needItems) == "table" and q.needItems or {}) do
            GameTooltip:AddLine(NeedText(n) .. (n.from and (" - " .. ns.L("book_need_from", n.from)) or ""),
                1, 0.82, 0.30, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ns.L("book_quest_tip_click"), 0.4, 1, 0.4, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

local function QuestStatusText(q)
    if q.status == "complete" then
        return ns.CODES.good .. ns.L("book_quest_complete") .. "|r"
    elseif q.status == "in_log" then
        return ns.CODES.text .. ns.L("book_quest_in_log") .. "|r"
    elseif q.status == "available" then
        return ns.CODES.caution .. ns.L("book_quest_available") .. "|r"
    elseif q.status == "prereq" then
        return ns.CODES.near .. ns.L("book_quest_prereq", q.prereqName or "?") .. "|r"
    elseif q.status == "locked" then
        return ns.CODES.bad .. ns.L("book_quest_locked", q.minLevel or 0) .. "|r"
    end
    return ns.CODES.dim .. ns.L("book_quest_done") .. "|r"
end

-- The Quests tab's groups, in this order: what to do first on top, what is out of reach or done at the bottom.
local QUEST_GROUPS = {
    { status = "complete", text = "book_qgroup_complete", color = "good" },
    { status = "in_log", text = "book_qgroup_in_log", color = "text" },
    { status = "available", text = "book_qgroup_available", color = "caution" },
    { status = "prereq", text = "book_qgroup_prereq", color = "near" },
    { status = "locked", text = "book_qgroup_locked", color = "bad" },
    { status = "done", text = "book_qgroup_done", color = "dim" },
}

-- Without Quest Tracker Pro: what the tab would show, and where to get it.
local function RenderQuestsAd()
    local r, g, b = Accent()
    Band(0, 96, r, g, b, 0.08)
    local head = Label(ns.L("book_qtp_ad_title"), 12, 12, INNER_WIDTH - 24)
    head:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    local body = Label(ns.L("book_qtp_ad"), 12, 34, INNER_WIDTH - 24)
    body:SetWordWrap(true)
    body:SetTextColor(SOFT_R, SOFT_G, SOFT_B)
    return 104
end

-- A quest's second line: its state, and for one in your log the items still to get and who drops them.
local function QuestSubText(q)
    local parts = { QuestStatusText(q) }
    if q.status == "in_log" and type(q.needItems) == "table" and #q.needItems > 0 then
        for _, n in ipairs(q.needItems) do
            parts[#parts + 1] = ns.CODES.caution .. NeedText(n) .. "|r"
                .. (n.from and (" " .. ns.L("book_need_from", n.from)) or "")
        end
    elseif q.giverName and q.status ~= "done" then
        parts[#parts + 1] = ns.L("book_quest_giver", q.giverName)
    end
    if q.turnInInside and q.status ~= "done" then
        parts[#parts + 1] = ns.CODES.good .. ns.L("book_quest_inside") .. "|r"
    end
    return table.concat(parts, SUMMARY_DOT)
end

local RenderQuestRow

local function RenderQuests(e)
    if not QTPReady() then
        return RenderQuestsAd()
    end
    local qd = DungeonQuests(e)
    local list = qd and qd.quests or {}
    if #list == 0 then
        local none = Label(ns.L("book_quests_none"), 8, 10, INNER_WIDTH - 16)
        none:SetWordWrap(true)
        return 48
    end
    local y = 0
    for _, group in ipairs(QUEST_GROUPS) do
        local members = {}
        for _, q in ipairs(list) do
            if q.status == group.status then
                members[#members + 1] = q
            end
        end
        if #members > 0 then
            local cr, cg, cb = ns.RGB(group.color)
            Band(y + (y > 0 and 4 or 0), HEAD_ROW, cr, cg, cb, 0.12)
            y = y + (y > 0 and 4 or 0)
            Label(ns.L(group.text, #members), 8, y + 5, INNER_WIDTH - 16):SetTextColor(cr, cg, cb)
            y = y + HEAD_ROW
            for i, q in ipairs(members) do
                y = RenderQuestRow(q, y, i)
            end
        end
    end
    return y
end

RenderQuestRow = function(q, y, i)
    do
        Zebra(y, QUEST_ROW, i)
        local row = Take("questRow", MakeQuestRow)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetSize(INNER_WIDTH, QUEST_ROW)
        row.quest = q
        row.chip:SetText((q.level and q.level > 0) and tostring(q.level) or "-")
        if q.status == "done" then
            row.chip:SetTextColor(FADED_R, FADED_G, FADED_B)
            row.name:SetTextColor(FADED_R, FADED_G, FADED_B)
        elseif q.status == "complete" then
            row.chip:SetTextColor(ns.RGB("good"))
            row.name:SetTextColor(ns.RGB("good"))
        elseif q.status == "in_log" or q.status == "available" then
            row.chip:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
            row.name:SetTextColor(1, 1, 1)
        else
            row.chip:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
            row.name:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
        end
        local rewards = q.rewards or {}
        local shown = math.min(#rewards, QUEST_TILES)
        for k = 1, shown do
            local r = rewards[k]
            local tile = Take("questTile", MakeBossTile)
            tile:SetPoint("RIGHT", row, "RIGHT", -(8 + (shown - k) * (TILE + TILE_GAP)), 0)
            tile:SetFrameLevel(row:GetFrameLevel() + 2)
            local link = ItemLink(r.itemID)
            tile.link = link or ("item:" .. r.itemID)
            tile.wishable = false
            tile.icon:SetTexture(r.tex or ItemTexture(tile.link))
            StyleItemBorder(tile, tile.link)
            tile.up:SetShown(r.upgrade == true)
            tile.wish:SetShown(false)
        end
        local rightEdge = INNER_WIDTH - 8 - shown * (TILE + TILE_GAP)
        row.name:SetPoint("RIGHT", row, "LEFT", rightEdge - 8, 0)
        local icon = (q.status == "available" and (QUEST_AVAIL_ICON .. " "))
            or ((q.status == "in_log" or q.status == "complete") and (QUEST_ICON .. " ")) or ""
        row.name:SetText(icon .. (q.name or ("#" .. q.id))
            .. (q.upgradeText and ("  " .. UPGRADE_GREEN .. q.upgradeText .. "|r") or ""))
        row.sub:SetPoint("RIGHT", row, "LEFT", rightEdge - 8, 0)
        row.sub:SetText(QuestSubText(q))
        y = y + QUEST_ROW
    end
    return y
end

-- ----- the main list: My runs tab -----
local function RenderRuns(e)
    if #e.runs == 0 then
        Label(ns.L("book_no_runs"), 8, 10, INNER_WIDTH - 16):SetWordWrap(true)
        return 40
    end
    local y = 0
    for i, run in ipairs(e.runs) do
        Zebra(y, RUN_ROW, i)
        local row = Take("nav", MakeNavRow)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetSize(INNER_WIDTH, RUN_ROW)
        local star = Take("star", function() return MakeStarButton(content) end)
        star:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -(y + 4))
        star:SetFrameLevel(row:GetFrameLevel() + 2) -- above the row, so the click goes to the star
        SetStar(star, run)
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT", 28, -5)
        row.title:SetPoint("RIGHT", row.note, "LEFT", -8, 0)
        row.title:SetText(FormatDate(run.startedAt) .. SUMMARY_DOT .. FormatDuration(ns.RunLog.Duration(run)))
        row.title:SetTextColor(1, 1, 1)
        local mine = MyWins({ run })
        row.note:SetText(ns.Count("items", #run.drops) .. (mine > 0 and (SUMMARY_DOT .. ns.L("book_mine", mine)) or ""))
        row.line:ClearAllPoints()
        row.line:SetPoint("BOTTOMLEFT", 28, 5)
        row.line:SetPoint("RIGHT", -8, 0)
        row.line:SetText(Party(run))
        row.line:Show()
        row.open = function() Go("run", run) end
        y = y + RUN_ROW
    end
    return y
end

local function ItemRow(d, y, i)
    if d.player.isSelf then
        local r, g, b = Accent()
        Band(y, ITEM_ROW, r, g, b, 0.08)
    else
        Zebra(y, ITEM_ROW, i)
    end
    local row = Take("item", MakeItemRow)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    row:SetWidth(INNER_WIDTH)
    row.link = d.item
    row.wishable = nil -- pooled with TableRow: runs are read-only history, not wishlist tables
    row.icon:SetTexture(ItemTexture(d.item))
    StyleItemBorder(row, d.item)
    row.item:SetText(d.item)
    row.winner:SetText(d.player.short)
    SetClassColor(row.winner, d.player.class)
    SetClassIcon(row.cls, d.player.class)
    local roll = (d.kind and KindIcon(d.kind) or "")
        .. (d.tag and (" |cff" .. (LABEL_COLOR[d.kind] or "aaaaaa") .. d.tag .. "|r") or "")
        .. (ns.RollNumber(d.roll) and (" " .. d.roll) or "")
    row.roll:SetText(roll ~= "" and roll or ns.CODES.dim .. "-|r")
    return y + ITEM_ROW
end

-- A boss heading of a run: a click opens what that boss can drop.
local function MakeHeadButton()
    local b = CreateFrame("Button", nil, content)
    Highlight(b, 0.1)
    b.name = Text(b)
    b.name:SetPoint("LEFT", 8, 0)
    b.clock = Text(b)
    b.clock:SetPoint("RIGHT", -8, 0)
    b.clock:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    b:SetScript("OnClick", function(self)
        if self.boss then
            Go("boss", self.boss, true)
        end
    end)
    return b
end

local function RenderRun()
    local run = view.run
    local y = 0
    for _, s in ipairs(Sections(run)) do
        Band(y, HEAD_ROW, 0, 0, 0, 0.4)
        local head = Take("head", MakeHeadButton)
        head:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        head:SetSize(INNER_WIDTH, HEAD_ROW)
        head.boss = s.boss -- "Other loot" (no boss) opens nothing
        head:EnableMouse(s.boss ~= nil)
        head.name:SetText(s.boss or ns.L("boss_other"))
        head.name:SetTextColor(Accent())
        head.clock:SetText(type(s.at) == "number" and date and date("%H:%M", s.at) or "")
        y = y + HEAD_ROW
        if #s.drops == 0 then
            Label(ns.L("book_nothing"), 32, y + 6, 200)
            y = y + ITEM_ROW
        end
        for i, d in ipairs(s.drops) do
            y = ItemRow(d, y, i)
        end
        y = y + 4
    end
    return y
end

-- The run is still known (it may have been dropped from the history since the page was opened).
local function Known(run)
    for _, r in ipairs(ns.RunLog.List()) do
        if r == run then
            return true
        end
    end
    return false
end

-- ----- the whole window -----
-- keepScroll: redraw in place (a star clicked, an item's data arrived), not a new page.
Render = function(keepScroll)
    if not book then
        return
    end
    ReleaseAll()
    local list = Dungeons()
    local e = view.level ~= "home" and Find(list, view.dungeon)
    if not e then
        view.level, trail = "home", {}
    end
    local home = view.level == "home"
    book.home:SetShown(home)
    book.bar:SetShown(home)
    book.page:SetShown(not home)
    book.star:Hide()
    book.count:SetText("")
    book.back:SetShown(not home)
    book.emblem:SetShown(home)
    if home then
        RenderHome(list)
        if not keepScroll then
            book.homeScroll:SetVerticalScroll(0)
        end
        Defer.ShowArt()
        return
    end
    if view.level == "run" and not (view.run and Known(view.run)) then
        view.level = "runs"
    end

    local pictured = BookArt.SetDungeonArt(book.banner, e.name, e.key, (BOOK_WIDTH - 2 * SUMMARY_PAD) / BANNER_HEIGHT)
    book.banner:SetShown(pictured)
    book.title:SetText(e.name)
    local qtp = QTPReady()
    local qd = qtp and DungeonQuests(e) or nil
    local levels = LevelText(e)
    if levels and OutOfRange(e) then
        levels = OUT_COLOR .. levels .. "|r"
    end
    book.info:SetText((levels and (levels .. SUMMARY_DOT) or "") .. ns.L("book_info", #BossList(e), #e.runs,
        MyWins(e.runs)))
    book.tabRuns.label:SetText(ns.L("book_tab_runs", #e.runs))
    -- the Quests tab is always there: without Quest Tracker Pro it says what that addon would add here
    local qc = qd and qd.counts
    local openQ = qc and ((qc.inLog or 0) + (qc.available or 0)) or 0
    book.tabQuests.label:SetText(openQ > 0 and ns.L("book_tab_quests_n", openQ) or ns.L("book_tab_quests"))
    local onBosses = view.level == "bosses" or view.level == "boss"
    local onQuests = view.level == "quests"
    SetTab(book.tabBosses, onBosses)
    SetTab(book.tabRuns, not onBosses and not onQuests)
    SetTab(book.tabQuests, onQuests)

    local h
    if onQuests then
        h = RenderQuests(e)
    elseif view.level == "boss" then
        h = RenderBoss(e)
    elseif view.level == "runs" then
        h = RenderRuns(e)
    elseif view.level == "run" then
        h = RenderRun()
        SetStar(book.star, view.run)
        book.star:Show()
        book.count:SetText(FormatDate(view.run.startedAt) .. SUMMARY_DOT .. ns.Count("items", #view.run.drops)
            .. SUMMARY_DOT .. ns.Count("players", view.run.rosterCount) .. SUMMARY_DOT
            .. FormatDuration(ns.RunLog.Duration(view.run)))
    else
        view.level = "bosses"
        h = RenderBosses(e)
    end
    content:SetHeight(math.max(h, 1))
    if not keepScroll then
        book.scroll:SetVerticalScroll(0)
    end
end

-- A list panel (the summary window's look) moved to the given place; returns its scroll frame.
local function Panel(fr, chrome, place)
    local scroll = chrome.MakeListPanel(fr)
    local panel = scroll:GetParent()
    panel:ClearAllPoints()
    place(panel)
    return scroll
end

local function Scrolling(scroll, child)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, (child:GetHeight() or 0) - (self:GetHeight() or 0))
        local v = (self:GetVerticalScroll() or 0) - delta * 30
        self:SetVerticalScroll(math.min(math.max(v, 0), max))
    end)
end

local function MakeTab(fr, text, onClick)
    local tab = CreateFrame("Button", nil, fr)
    tab:SetHeight(24)
    tab.label = Text(tab)
    tab.label:SetPoint("CENTER", 0, 1)
    tab.label:SetText(text)
    tab.line = tab:CreateTexture(nil, "ARTWORK")
    tab.line:SetPoint("BOTTOMLEFT")
    tab.line:SetPoint("BOTTOMRIGHT")
    tab.line:SetHeight(2)
    Highlight(tab, 0.08)
    tab:SetScript("OnClick", onClick)
    return tab
end

-- A flat search box: a dark well with a faint frame (the accent while typing), a magnifier and a hint text.
local function MakeFlatSearchBox(parent)
    local box = CreateFrame("EditBox", nil, parent)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    local edges = AddEdges(box, "BORDER", 1, 1, 1, 0.12)
    local glass = box:CreateTexture(nil, "ARTWORK")
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 7, 0)
    pcall(glass.SetTexture, glass, "Interface\\Common\\UI-Searchbox-Icon")
    glass:SetVertexColor(MUTED_R, MUTED_G, MUTED_B)
    box:SetTextInsets(26, 8, 0, 0)
    box:SetFontObject("GameFontHighlightSmall")
    MatchFont(box)
    local hint = Text(box)
    hint:SetPoint("LEFT", 26, 0)
    hint:SetPoint("RIGHT", -8, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText(ns.L("book_search"))
    hint:SetTextColor(MUTED_R, MUTED_G, MUTED_B, 0.8)
    local function Refresh(self)
        local focused = self.HasFocus and self:HasFocus()
        hint:SetShown(not focused and (self:GetText() or "") == "")
        local r, g, b, a = 1, 1, 1, 0.12
        if focused then
            r, g, b = Accent()
            a = 0.8
        end
        for _, edge in ipairs(edges) do
            edge:SetColorTexture(r, g, b, a)
        end
    end
    box:SetScript("OnEditFocusGained", Refresh)
    box:SetScript("OnEditFocusLost", Refresh)
    box:HookScript("OnTextChanged", Refresh)
    return box
end

-- The search box of the front page: the game's search box under the Blizzard dialog look, else a flat one that
-- matches the UI addon's panels.
local function MakeSearchBox(parent, styled)
    local ok, box = false, nil
    if styled then
        ok, box = pcall(CreateFrame, "EditBox", nil, parent, "SearchBoxTemplate")
    end
    if not ok or not box then
        box = MakeFlatSearchBox(parent)
    end
    box:SetSize(250, FILTER_HEIGHT - 2)
    box:SetPoint("LEFT", parent, "LEFT", 0, 0)
    box:SetAutoFocus(false)
    if type(box.Instructions) == "table" and box.Instructions.SetText then
        box.Instructions:SetText(ns.L("book_search"))
    end
    -- the search goes through every item of every dungeon: it runs once typing pauses, not on each key
    local typed = 0
    box:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        if text == (view.search or "") then
            return
        end
        view.search = text
        if not (C_Timer and C_Timer.After) then
            Render()
            return
        end
        typed = typed + 1
        local mine = typed
        C_Timer.After(SEARCH_DELAY, function()
            if mine == typed then
                Render()
            end
        end)
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return box
end

-- Back: an arrow button in the header, where the emblem is on the front page (the game's "previous page" arrow),
-- with its name as tooltip.
local function MakeBackButton(fr, anchor)
    local b = CreateFrame("Button", nil, fr)
    b:SetSize(28, 28)
    b:SetPoint("CENTER", anchor, "CENTER")
    b:SetFrameLevel(fr:GetFrameLevel() + 10)
    pcall(b.SetNormalTexture, b, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    pcall(b.SetPushedTexture, b, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
    pcall(b.SetHighlightTexture, b, "Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", Back)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.L("book_back"), 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

-- The book's header: its emblem (the Back arrow takes its place on a dungeon's page), the name in the game's
-- journal face, the addon's name under it, and a fine rule in the accent color across the window. title: the name
-- (default: the book's); the setup guide wears the same header.
local function MakeHeader(fr, title)
    local glow = fr:CreateTexture(nil, "BORDER")
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("TOPRIGHT", -1, -1)
    glow:SetHeight(HEADER)
    local rule = fr:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -HEADER)
    rule:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -SUMMARY_PAD, -HEADER)
    rule:SetHeight(1)
    local function Paint()
        local r, g, b = Accent()
        Gradient(glow, "VERTICAL", r, g, b, 0, r, g, b, 0.08)
        Gradient(rule, "HORIZONTAL", r, g, b, 0.7, r, g, b, 0.05)
    end
    Paint()
    ns.Theme.OnRestyle(Paint) -- a new accent color in the settings

    fr.emblem = fr:CreateTexture(nil, "ARTWORK")
    fr.emblem:SetSize(50, 50)
    fr.emblem:SetPoint("LEFT", fr, "TOPLEFT", SUMMARY_PAD, -(HEADER / 2) - 1)
    pcall(fr.emblem.SetTexture, fr.emblem, EMBLEM)

    local name = fr:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    -- the journal face only has Latin letters: both the game's language (names) and the chosen one must be Latin
    local chosen = ns.db and ns.db.language ~= "auto" and ns.db.language or nil
    if GetLocale and LATIN[GetLocale()] and (not chosen or LATIN[chosen]) then
        pcall(name.SetFont, name, TITLE_FONT, 22, "")
    end
    name:SetPoint("TOP", fr, "TOP", 0, -10) -- the name and the addon's name under it, centered over the book
    name:SetText(title or ns.L("book_title"))
    name:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    name:SetShadowOffset(1, -1)
    name:SetShadowColor(0, 0, 0, 1)
    local sub = Text(fr)
    sub:SetPoint("TOP", name, "BOTTOM", 0, -2)
    sub:SetText("Who Won That")
    sub:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
end

-- The group the filter buttons sit in: a dark well with a faint frame, as wide as its buttons (set by RenderHome).
local function MakeChipGroup(parent)
    local group = CreateFrame("Frame", nil, parent)
    group:SetHeight(CHIP_HEIGHT + 4)
    group:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    local bg = group:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    AddEdges(group, "BORDER", 1, 1, 1, 0.12)
    return group
end

local function MakeChip(group, text, onClick)
    local chip = CreateFrame("Button", nil, group)
    chip:SetHeight(CHIP_HEIGHT)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints()
    local hover = chip:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.06)
    chip.label = Text(chip)
    chip.label:SetPoint("CENTER", 0, 0)
    chip.label:SetText(text)
    chip:SetScript("OnClick", onClick)
    return chip
end

-- The game's settings window shares the book's strata: while it is open from the gear, the book steps one strata
-- down so the settings show on top of it, and steps back up once they close. Only our own frame changes.
local settingsHooked = false
local function OpenSettingsOnTop()
    local panel = _G.SettingsPanel
    if not (ns.OpenPanel and ns.OpenPanel()) then
        ns.Print(ns.L("book_settings_missing"))
        return
    end
    if not (book and panel and panel.HookScript) then
        return
    end
    book:SetFrameStrata("MEDIUM")
    if not settingsHooked then
        settingsHooked = true
        panel:HookScript("OnHide", function()
            if book then
                book:SetFrameStrata("HIGH")
            end
        end)
    end
end

-- A gear in the bottom right corner, under the lists: opens the addon's settings over the book.
local GEAR_ATLAS, GEAR_FILE = "GM-icon-settings", "Interface\\Buttons\\UI-OptionsButton"
local function MakeSettingsButton(fr)
    local b = CreateFrame("Button", nil, fr)
    b:SetSize(26, 26)
    b:SetFrameLevel(fr:GetFrameLevel() + 10) -- above the page frames that cover the whole book, so it gets the click
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local ok = icon.SetAtlas and pcall(icon.SetAtlas, icon, GEAR_ATLAS)
    if not ok or (icon.GetAtlas and not icon:GetAtlas()) then
        icon:SetTexture(GEAR_FILE)
    end
    icon:SetVertexColor(0.85, 0.85, 0.85)
    b:SetScript("OnEnter", function(self)
        icon:SetVertexColor(1, 1, 1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(ns.L("book_settings"), 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        icon:SetVertexColor(0.85, 0.85, 0.85)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    b:SetScript("OnClick", OpenSettingsOnTop)
    b:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -SUMMARY_PAD, (FOOT - 26) / 2)
    return b
end

local function CreateBook()
    local chrome = ns.SummaryChrome
    local fr
    if BackdropTemplateMixin then
        local ok, f = pcall(CreateFrame, "Frame", BOOK_FRAME_NAME, UIParent, "BackdropTemplate")
        if ok then
            fr = f
        end
    end
    fr = fr or CreateFrame("Frame", BOOK_FRAME_NAME, UIParent)
    fr:SetSize(BOOK_WIDTH, BOOK_HEIGHT)
    fr:SetFrameStrata("HIGH")
    fr:SetClampedToScreen(true)
    fr:SetMovable(true)
    fr:EnableMouse(true)
    fr:RegisterForDrag("LeftButton")
    fr:SetScript("OnDragStart", fr.StartMoving)
    fr:SetScript("OnDragStop", fr.StopMovingOrSizing)
    fr:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    fr:Hide()

    -- same look as the summary window: the dialog under Blizzard's UI, the UI addon's panel under a flat one
    local themed = ns.Theme ~= nil and ns.Theme.IsFlat()
    fr.styled = not themed and fr.SetBackdrop ~= nil and chrome.DecorateDialog(fr) ~= nil
    if not fr.styled then
        chrome.DecorateFlat(fr, themed)
    end
    MakeHeader(fr)

    -- the front page: a filter bar (search box, filter buttons) over the dungeon cards
    local bar = CreateFrame("Frame", nil, fr)
    bar:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -TOP)
    bar:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -SUMMARY_PAD, -TOP)
    bar:SetHeight(FILTER_HEIGHT)
    fr.search = MakeSearchBox(bar, fr.styled)
    fr.chips = MakeChipGroup(bar)
    fr.filters = {}
    for _, f in ipairs(FILTERS) do
        local label = (f.id == "favorites" and ("|T" .. STAR_FILE .. ":11:11|t ") or "") .. ns.L(f.text)
        local chip = MakeChip(fr.chips, label, function()
            view.filter = f.id
            Render()
        end)
        chip.filter = f.id
        fr.filters[#fr.filters + 1] = chip -- placed by RenderHome, which leaves out the ones not shown
    end
    local homeScroll = Panel(fr, chrome, function(p)
        p:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -(TOP + FILTER_HEIGHT + 8))
        p:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -SUMMARY_PAD, FOOT)
    end)
    cards = CreateFrame("Frame", nil, homeScroll)
    cards:SetSize(INNER_WIDTH, 1)
    Scrolling(homeScroll, cards)
    pcall(homeScroll.HookScript, homeScroll, "OnVerticalScroll", Defer.ShowArt)
    pcall(homeScroll.HookScript, homeScroll, "OnMouseWheel", Defer.ShowArt)
    fr.home, fr.homeScroll, fr.bar = homeScroll:GetParent(), homeScroll, bar
    fr.noMatch = Text(fr.home)
    fr.noMatch:SetPoint("TOP", fr.home, "TOP", 0, -24)
    fr.noMatch:SetText(ns.L("book_no_match"))
    fr.noMatch:SetTextColor(MUTED_R, MUTED_G, MUTED_B)

    -- a dungeon's page: its picture with the name on it, the tabs, the list
    local page = CreateFrame("Frame", nil, fr)
    page:SetAllPoints()
    fr.page = page
    local back = page:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -TOP)
    back:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -SUMMARY_PAD, -TOP)
    back:SetHeight(BANNER_HEIGHT)
    back:SetColorTexture(0, 0, 0, 0.5)
    fr.banner = page:CreateTexture(nil, "BORDER")
    fr.banner:SetAllPoints(back)
    local shade = page:CreateTexture(nil, "ARTWORK") -- keeps the name readable on any picture
    shade:SetAllPoints(back)
    shade:SetColorTexture(1, 1, 1, 1)
    Gradient(shade, "HORIZONTAL", 0, 0, 0, 0.85, 0, 0, 0, 0)
    fr.title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    fr.title:SetPoint("LEFT", back, "LEFT", 16, 8)
    fr.title:SetPoint("RIGHT", back, "RIGHT", -16, 0)
    fr.title:SetJustifyH("LEFT")
    fr.title:SetWordWrap(false)
    fr.title:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    fr.info = Text(page)
    fr.info:SetPoint("TOPLEFT", fr.title, "BOTTOMLEFT", 0, -6)

    fr.tabBosses = MakeTab(page, ns.L("book_tab_bosses"), function() Go("bosses") end)
    fr.tabBosses:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -(TOP + BANNER_HEIGHT + 6))
    fr.tabRuns = MakeTab(page, "", function() Go("runs") end)
    fr.tabRuns:SetPoint("LEFT", fr.tabBosses, "RIGHT", 4, 0)
    fr.tabQuests = MakeTab(page, ns.L("book_tab_quests"), function() Go("quests") end)
    fr.tabQuests:SetPoint("LEFT", fr.tabRuns, "RIGHT", 4, 0)

    local scroll = Panel(page, chrome, function(p)
        p:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -MAIN_TOP)
        p:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -SUMMARY_PAD, FOOT)
    end)
    fr.pagePanel = scroll:GetParent()
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(INNER_WIDTH, 1)
    Scrolling(scroll, content)
    fr.scroll = scroll

    fr.star = MakeStarButton(fr)
    fr.star:SetPoint("BOTTOMLEFT", SUMMARY_PAD + 2, (FOOT - 16) / 2)
    fr.count = Text(fr)
    fr.count:SetPoint("LEFT", fr.star, "RIGHT", 4, 0)
    fr.count:SetTextColor(MUTED_R, MUTED_G, MUTED_B)

    -- the header's X (and Esc) close the book: no second Close button at the bottom
    local function Close()
        fr:Hide()
    end
    fr.back = MakeBackButton(fr, fr.emblem)
    local x
    if fr.styled then
        local ok, b = pcall(CreateFrame, "Button", nil, fr, "UIPanelCloseButton")
        x = ok and b or nil
    elseif ns.Theme then
        x = ns.Theme.CloseButton(fr)
    end
    if x then
        x:SetPoint("RIGHT", fr, "TOPRIGHT", -(SUMMARY_PAD - 2), -(HEADER / 2) - 1)
        x:SetScript("OnClick", Close)
    end
    fr.gear = MakeSettingsButton(fr)
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, BOOK_FRAME_NAME) -- Esc closes it
    end
    return fr
end

-- Background work of the book (a block of its own: the file is near Lua's limit of 200 locals).
do
    -- Redraw the open book (soon, once for a burst of events).
    local redrawSoon = false
    local function RedrawSoon()
        if redrawSoon or not (book and book:IsShown()) or not (C_Timer and C_Timer.After) then
            return
        end
        redrawSoon = true
        C_Timer.After(0.3, function()
            redrawSoon = false
            if book and book:IsShown() then
                Render(true)
            end
        end)
    end
    BookArt.OnFaceLearned(RedrawSoon)
    onPawnDone = RedrawSoon
    Defer.RedrawSoon = RedrawSoon -- also for Quest Tracker Pro's quest log changes (see OnQuestChanged)

    -- Ahead of the first open: the loot of the dungeons in your level range is loaded and Pawn is asked about it in the
    -- background, so their cards show their upgrades right away. Again a little after your gear changes (Pawn forgets
    -- its answers then). Only these few dungeons: the rest is asked when the book opens.
    local WARM_DELAY, WARM_RETRIES = 20, 3 -- seconds after login (and between tries while Pawn sets itself up)
    local warmPending = false
    local function WarmUpgrades(tries)
        if not PawnOn() then
            if tries > 0 and C_Timer and C_Timer.After then
                C_Timer.After(WARM_DELAY, function() WarmUpgrades(tries - 1) end)
            end
            return
        end
        for _, e in ipairs(Dungeons()) do
            if e.minLevel and not OutOfRange(e) then
                CountUpgrades(e, true)
            end
        end
    end

    local function WarmSoon(delay, tries)
        if warmPending or not (C_Timer and C_Timer.After) then
            return
        end
        warmPending = true
        C_Timer.After(delay, function()
            warmPending = false
            WarmUpgrades(tries)
        end)
    end

    -- An item the book asked the game for has arrived; your gear changed (Pawn compares against what you wear; its
    -- answers are reset on the same event, so the redraw comes after).
    local events = CreateFrame("Frame")
    pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
    pcall(events.RegisterEvent, events, "GET_ITEM_INFO_RECEIVED")
    pcall(events.RegisterEvent, events, "PLAYER_EQUIPMENT_CHANGED")
    events:SetScript("OnEvent", function(_, event, itemID)
        if event == "PLAYER_LOGIN" then
            WarmSoon(WARM_DELAY, WARM_RETRIES)
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            wipe(pawnTried) -- Pawn forgot its answers: ask again
            RedrawSoon()
            WarmSoon(2, 0)
        elseif type(itemID) == "number" and not (issecretvalue and issecretvalue(itemID)) and asked[itemID] then
            asked[itemID] = false
            local urgent = pawnUrgent[itemID]
            pawnUrgent[itemID] = nil
            local shown = book and book:IsShown()
            if not shown or (view.level == "home" and not (view.search and view.search ~= "")) then
                -- the front page shows no item, only upgrade counts: hundreds of items arrive after the first open, and
                -- redrawing every card for each burst stuttered; Pawn is asked about the item instead and the book
                -- redraws as its answers come in
                if PawnOn() then
                    local link = ItemLink(itemID)
                    if link then
                        pawnTried[link] = nil
                        AskPawnLater(link, urgent)
                    end
                end
            else
                wipe(pawnTried) -- an item Pawn could not answer without its data may now be answered
                RedrawSoon()
            end
        end
    end)
end

-- Quest Tracker Pro's windows the book must not cover: its tracker and its quest details.
local QTP_WINDOWS = { "QuestTrackerProDetailsFrame", "QuestTrackerProFrame" }

-- Whether two frames overlap on screen.
local function Overlap(a, b)
    local as, bs = a:GetEffectiveScale(), b:GetEffectiveScale()
    local al, ar, ab, at = a:GetLeft(), a:GetRight(), a:GetBottom(), a:GetTop()
    local bl, br, bb, bt = b:GetLeft(), b:GetRight(), b:GetBottom(), b:GetTop()
    if not (al and ar and ab and at and bl and br and bb and bt) then
        return false
    end
    return al * as < br * bs and ar * as > bl * bs and ab * as < bt * bs and at * as > bb * bs
end

-- On opening, the book moves beside an open Quest Tracker Pro window it would cover, on the side with more room
-- (the screen edge keeps it on screen). Only when that window is shown; a book dragged elsewhere stays there.
local function AvoidQTP()
    for _, name in ipairs(QTP_WINDOWS) do
        local other = _G[name]
        if type(other) == "table" and other.IsShown and other:IsShown() and Overlap(book, other) then
            -- everything in the book's own units (offsets of SetPoint are in them)
            local toBook = other:GetEffectiveScale() / book:GetEffectiveScale()
            local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale() / book:GetEffectiveScale()
            local left, right = other:GetLeft() * toBook, other:GetRight() * toBook
            local _, cy = book:GetCenter()
            book:ClearAllPoints()
            if left >= screenW - right then
                book:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", left - 8, cy)
            else
                book:SetPoint("LEFT", UIParent, "BOTTOMLEFT", right + 8, cy)
            end
            return
        end
    end
end

local function Show()
    if not book then
        local ok, fr = pcall(CreateBook)
        if not ok then
            if geterrorhandler then
                geterrorhandler()(fr)
            end
            return
        end
        book = fr
    end
    Render()
    book:Show()
    AvoidQTP()
end

-- Opens the book on one run's page (the end-of-dungeon pop-up); Back leads to that dungeon's runs.
local function ShowRun(run)
    if type(run) ~= "table" then
        return Show()
    end
    view.level, view.dungeon, view.run = "run", EntryName(run), run
    trail = {}
    Show()
end

-- Opens the book directly to a dungeon's Bosses page when found (used by companion addons).
local function OpenDungeon(instanceName)
    if type(instanceName) == "string" and instanceName ~= "" then
        local key = LootTable.KeyOf(instanceName)
        local target = Simple(instanceName)
        for _, e in ipairs(Dungeons()) do
            if (key and e.key == key) or (target and (Simple(e.name) == target or (e.key and Simple(e.key) == target))) then
                view.level, view.dungeon = "bosses", e.name
                trail = {}
                Show()
                return
            end
        end
    end
    Show()
end

-- Opens the book on one boss's page (a quest item it drops, from Quest Tracker Pro); Back leads to its dungeon.
-- Without that boss in the book: the dungeon's Bosses page.
local function OpenBoss(instanceName, bossName, npcID)
    OpenDungeon(instanceName)
    local e = view.level == "bosses" and Find(Dungeons(), view.dungeon)
    if not e then
        return
    end
    local target = type(bossName) == "string" and Simple(bossName)
    for _, boss in ipairs(BossList(e)) do
        if (npcID and boss.npc == npcID) or (target and Simple(boss.name) == target) then
            Go("boss", boss.name)
            return
        end
    end
end

-- Quest Tracker Pro reports every quest log update, often several in a row (each kill or loot of a quest item):
-- the answers are dropped at once, the open book is redrawn once for the burst.
local function OnQuestChanged()
    wipe(questCache)
    needCache = nil
    if book and book:IsShown() then
        if C_Timer and C_Timer.After then
            Defer.RedrawSoon()
        else
            Render(true)
        end
    end
end

-- /wwt book
local function Toggle()
    if book and book:IsShown() then
        book:Hide()
    else
        Show()
    end
end

-- ===== shared with the other files =====
ns.BookHeader, ns.BOOK_HEADER = MakeHeader, HEADER -- the setup guide wears the book's header
ns.LootBook = { Toggle = Toggle, Show = Show, ShowRun = ShowRun, OpenDungeon = OpenDungeon, OpenBoss = OpenBoss,
    OnQuestChanged = OnQuestChanged, Refresh = function() if book and book:IsShown() then Render(true) end end }
