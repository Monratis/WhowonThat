-- Who Won That: the loot book. A dungeon journal for your own runs. The front page shows every dungeon as a picture
-- card (in level order, also the ones you have not played); a dungeon's page has two tabs: Bosses (what each boss
-- can drop, who of your groups won it and how often it dropped; a boss's page shows its model and the loot with
-- filters by slot and by what is for you), My runs (your saved runs, and in one who won what) and Stats (the numbers
-- of the dungeon: your share of the loot, your drought, who wins the most).
local _, ns = ...

local FormatDuration, KindIcon = ns.FormatDuration, ns.KindIcon
local LABEL_COLOR, MakeDetailRow, MUTED_B = ns.LABEL_COLOR, ns.MakeDetailRow, ns.MUTED_B
local MUTED_G, MUTED_R, SetClassColor, SetClassIcon = ns.MUTED_G, ns.MUTED_R, ns.SetClassColor, ns.SetClassIcon
local ItemTexture, StyleItemBorder, Gradient = ns.ItemTexture, ns.StyleItemBorder, ns.Gradient
local MakeTile, AddEdges = ns.MakeTile, ns.AddEdges
local SUMMARY_DOT, SUMMARY_PAD = ns.SUMMARY_DOT, ns.SUMMARY_PAD
local LootTable, BookArt, Simple = ns.LootTable, ns.BookArt, ns.DungeonBook.Simple
local BD, BW = ns.BookData, ns.BookWidgets
local Accent = BW.Accent
local Insight = ns.BookInsight
local view, asked, pawnTried, pawnUrgent, Defer = BD.view, BD.asked, BD.pawnTried, BD.pawnUrgent, BD.Defer
local AskPawnLater, BigUpgrade, BossList, BossQuestItems = BD.AskPawnLater, BD.BigUpgrade, BD.BossList, BD.BossQuestItems
local BossStats, CountUpgrades, DungeonQuests = BD.BossStats, BD.CountUpgrades, BD.DungeonQuests
local Dungeons, EntryName, Favorite, Filtered, Find = BD.Dungeons, BD.EntryName, BD.Favorite, BD.Filtered, BD.Find
local FormatDate, ItemLink, LevelText, MyWins, NeedText = BD.FormatDate, BD.ItemLink, BD.LevelText, BD.MyWins, BD.NeedText
local OutOfRange, Party, PawnOn, QTPReady, SameBoss = BD.OutOfRange, BD.Party, BD.PawnOn, BD.QTPReady, BD.SameBoss
local Sections, QUEST_ICON, QUEST_AVAIL_ICON = BD.Sections, BD.QUEST_ICON, BD.QUEST_AVAIL_ICON
local HEADER, TOP, FOOT, FILTER_HEIGHT = BW.HEADER, BW.TOP, BW.FOOT, BW.FILTER_HEIGHT
local Text, Highlight, SetTab, SetChip, Panel = BW.Text, BW.Highlight, BW.SetTab, BW.SetChip, BW.Panel
local Scrolling, MakeTab, MakeSearchBox, MakeBackButton = BW.Scrolling, BW.MakeTab, BW.MakeSearchBox, BW.MakeBackButton
local MakeHeader, MakeChipGroup, MakeChip = BW.MakeHeader, BW.MakeChipGroup, BW.MakeChip

local BOOK_FRAME_NAME = "WhoWonThatLootBook"
local BOOK_WIDTH, BOOK_HEIGHT = 720, 572
local BOOK_SCALE = 1.2                                     -- reads at the size of Monra Addons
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
local SLOT_X = 304                                         -- the slot column of a boss's items
local ILVL_X = 264                                         -- and the item level column before it
local FILTERS = { { id = "all", text = "book_filter_all" }, { id = "played", text = "book_filter_played" },
    { id = "new", text = "book_filter_new" }, { id = "favorites", text = "book_filter_favorites" },
    { id = "upgrades", text = "book_filter_upgrades" }, { id = "quests", text = "book_filter_quests" } }
local UPGRADE_GREEN = ns.CODES.good
local GOLD_R, GOLD_G, GOLD_B = ns.RGB("title")
local PARCH_R, PARCH_G, PARCH_B = ns.RGB("parch")   -- names of dungeons not played yet
local SOFT_R, SOFT_G, SOFT_B = ns.RGB("text")       -- secondary text on pictures (bright: the art behind is busy)
local FADED_R, FADED_G, FADED_B = ns.RGB("dim")     -- names on cards of dungeons with nothing for you
local OUT_R, OUT_G, OUT_B = ns.RGB("bad")          -- a level range you are outside of
local OUT_COLOR = ns.CODES.bad                     -- the same color inside a text
local STAR_FILE = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" -- the star of a favorite run

local book          -- the window, made on first use
local cards, content -- scroll children: the front page's cards and a dungeon page's list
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

local function MakeBand()
    return content:CreateTexture(nil, "BACKGROUND")
end

local function MakeLabel()
    return Text(content)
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
    if not ns.Brush.On() then
        t:SetColorTexture(r, g, b, a)
    elseif r + g + b == 0 then -- a section's heading
        ns.Brush.Head(t, 0.28)
    elseif a < 0.05 then -- every other line
        ns.Brush.Ink(t, 0.5)
    else -- a line in someone's colour
        ns.Brush.Wash(t, r, g, b, math.min(1, a * 3.5))
    end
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

-- ----- navigation -----
-- With a controller the book keeps its place: B returns to the line the player opened.
local padHome -- the card the player opened a dungeon from
local function PadIndex()
    local nav = book and book.gamepadNav
    return nav and nav.GetIndex and nav.GetIndex() or nil
end

-- Opens a page of the chosen dungeon. A tab or another dungeon starts over; a page opened from a page remembers it.
local function Go(level, key, remember)
    if remember then
        trail[#trail + 1] = { level = view.level, run = view.run, boss = view.boss, focus = PadIndex() }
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
    padHome = PadIndex()
    view.dungeon = name
    Go("bosses")
end

local UP = { run = "runs", boss = "bosses", loot = "bosses", runs = "home", bosses = "home", quests = "home", stats = "home" }
local function Back()
    local last = table.remove(trail)
    if last then
        view.level, view.run, view.boss = last.level, last.run, last.boss
    else
        view.level = UP[view.level] or view.level
    end
    Render()
    local at = last and last.focus or (view.level == "home" and padHome)
    if at and book and book.gamepadNav and book.gamepadNav.SetIndex then
        book.gamepadNav.SetIndex(at)
    end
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
    AddEdges(b, "OVERLAY", BW.LINE[1], BW.LINE[2], BW.LINE[3], 0.4) -- a thin gold frame, as in Monra Addons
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
            card.info:SetText(ns.L(#BossList(e) == 1 and "book_card_one" or "book_card", #BossList(e), MyWins(e.runs)) .. upgrades .. qstr)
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
    b.rare = BookArt.MakeRareFrame(b, b.face, FACE)
    b.level = BookArt.MakeLevelBadge(b)
    b.level:SetPoint("CENTER", b.ring, "BOTTOMRIGHT", -4, 6)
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
    if #bosses > 0 then -- one row for all the loot of the dungeon at once, with the filters
        local count = 0
        for _, boss in ipairs(bosses) do
            count = count + #boss.items
        end
        local row = Take("nav", MakeNavRow)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetSize(INNER_WIDTH, RUN_ROW - 6)
        row.title:ClearAllPoints()
        row.title:SetPoint("LEFT", 12, 0)
        row.title:SetPoint("RIGHT", row.note, "LEFT", -8, 0)
        row.title:SetText(ns.L("book_all_loot_row"))
        row.title:SetTextColor(Accent())
        row.note:SetText(ns.Count("items", count))
        row.line:Hide()
        row.open = function() Go("loot") end
        y = y + RUN_ROW - 6
    end
    for i, boss in ipairs(bosses) do
        Zebra(y, BOSS_ROW, i)
        local row = Take("boss", MakeBossRow)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetSize(INNER_WIDTH, BOSS_ROW)
        row:EnableMouse(true)
        row.face:SetShown(BookArt.SetBossFace(row.face, e.name, e.key, boss.name, boss.npc, boss.look))
        BookArt.SetLevelBadge(row.level, boss.npc, boss.level, boss.rare)
        row.rare:SetShown(boss.rare == true)
        if boss.rare and not BookArt.BossLevel(boss.npc, boss.level) then
            row.level:Hide() -- the frame says it; no "?" on it
        end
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
        -- Monra Bag System owns the bank count: while its own "In Bank: X" line is in every item tooltip, no second one
        -- (feature tooltip.bankCount, Conflicts.lua).
        if ok and bank and ns.Conflicts.Yields("tooltip.bankCount") then
            bank = nil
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
    row.ilvl = Text(row) -- the boss page's item level column
    row.ilvl:SetPoint("LEFT", ILVL_X, 0)
    row.ilvl:SetWidth(34)
    row.ilvl:SetJustifyH("RIGHT")
    row.ilvl:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    row.slot = Text(row) -- the boss page's slot column (a run's page has none)
    row.slot:SetPoint("LEFT", SLOT_X, 0)
    row.slot:SetWidth(WON_X - SLOT_X - 6)
    row.slot:SetJustifyH("LEFT")
    row.slot:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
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
    row.item:SetWidth(ILVL_X - 36)
    row.slot:SetText(Insight.SlotText(id))
    row.slot:Show()
    local level = Insight.Level(id)
    row.ilvl:SetText(level and tostring(level) or "")
    row.ilvl:Show()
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

local Extra = {} -- the boss page's header and filter bar, the Stats tab (a block of their own below)

local function RenderBoss(e)
    local items, npc, look, level, rare = {}, nil, nil, nil, nil
    for _, boss in ipairs(BossList(e)) do
        if SameBoss(boss.name, view.boss) then
            items, npc, look, level, rare = boss.items, boss.npc, boss.look, boss.level, boss.rare
        end
    end
    local stats = BossStats(e.runs, view.boss, items, BossList(e))
    local r, g, b = Accent()
    local y = Extra.BossHeader(e, view.boss, npc, look, stats, level, rare)
    y = Extra.Strip(e, y, view.boss)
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
    y = Extra.FilterBar(y)
    Label(ns.L("book_col_item"), 32, y + 5, 200)
    Label(ns.L("book_col_ilvl"), ILVL_X, y + 5, 34, "RIGHT")
    Label(ns.L("book_col_slot"), SLOT_X, y + 5, 120)
    Label(ns.L("book_col_won"), WON_X, y + 5, 150)
    Label(ns.L("book_col_dropped"), INNER_WIDTH - 96, y + 5, 90, "RIGHT")
    y = y + HEAD_ROW
    local pawn = PawnOn()
    local function Shows(id)
        return Extra.Shows(stats, id, pawn, "")
    end
    local n, total = 0, #items + #stats.extra
    for _, id in ipairs(items) do
        if Shows(id) then
            n = n + 1
            y = TableRow(id, stats.items[id], stats.kills, y, n)
        end
    end
    local first = true
    for _, id in ipairs(stats.extra) do
        if Shows(id) then
            if first then
                first = false
                Band(y + 4, HEAD_ROW, 0, 0, 0, 0.4)
                Label(ns.L("book_seen"), 8, y + 9, INNER_WIDTH - 16):SetTextColor(r, g, b)
                y = y + 4 + HEAD_ROW
            end
            n = n + 1
            y = TableRow(id, stats.items[id], stats.kills, y, n)
        end
    end
    if total == 0 then
        Label(ns.L("book_no_table"), 8, y + 8, INNER_WIDTH - 16):SetWordWrap(true)
        y = y + 48
    elseif n == 0 then
        Label(ns.L("book_filter_empty"), 8, y + 10, INNER_WIDTH - 16)
        y = y + 40
    end
    return y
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

-- All the loot of the dungeon in one list, by boss, under the same filters (and a search by name).
local function RenderLoot(e)
    local y = Extra.Strip(e, 0, nil)
    y = Extra.SearchRow(y)
    y = Extra.FilterBar(y)
    local r, g, b = Accent()
    Label(ns.L("book_col_item"), 32, y + 5, 200)
    Label(ns.L("book_col_ilvl"), ILVL_X, y + 5, 34, "RIGHT")
    Label(ns.L("book_col_slot"), SLOT_X, y + 5, 120)
    Label(ns.L("book_col_won"), WON_X, y + 5, 150)
    Label(ns.L("book_col_dropped"), INNER_WIDTH - 96, y + 5, 90, "RIGHT")
    y = y + HEAD_ROW
    local needle = (view.lootSearch or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local bosses, pawn, n = BossList(e), PawnOn(), 0
    for _, boss in ipairs(bosses) do
        local stats = BossStats(e.runs, boss.name, boss.items, bosses)
        local ids = {}
        for _, id in ipairs(boss.items) do
            ids[#ids + 1] = id
        end
        for _, id in ipairs(stats.extra) do
            ids[#ids + 1] = id
        end
        local shown = {}
        for _, id in ipairs(ids) do
            if Extra.Shows(stats, id, pawn, needle) then
                shown[#shown + 1] = id
            end
        end
        if #shown > 0 then
            Band(y, HEAD_ROW, 0, 0, 0, 0.4)
            local head = Take("head", MakeHeadButton)
            head:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            head:SetSize(INNER_WIDTH, HEAD_ROW)
            head.boss = boss.name
            head:EnableMouse(true)
            head.name:SetText(boss.name)
            head.name:SetTextColor(r, g, b)
            head.clock:SetText(ns.Count("items", #shown))
            y = y + HEAD_ROW
            for _, id in ipairs(shown) do
                n = n + 1
                y = TableRow(id, stats.items[id], stats.kills, y, n)
            end
        end
    end
    if n == 0 then
        Label(ns.L(#bosses == 0 and "book_no_bosses" or "book_filter_empty"), 8, y + 10, INNER_WIDTH - 16)
        y = y + 40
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
    row.item:SetWidth(WON_X - 40)
    row.slot:Hide()
    row.ilvl:Hide()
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

-- ----- the boss page's header and filter bar, and the Stats tab -----
-- (a block of its own: this file's main chunk is near Lua's limit of 200 locals.) Their frames live in the list and
-- are made on first use; Extra.Hide puts them away when another page is drawn.
do
    local BOSS_HEAD, MODEL_W, BAR_HEIGHT = 120, 150, 30
    local MAP_W, MAP_H = 214, BOSS_HEAD - 16 -- the piece of the dungeon map at the right of the heading
    local MAP_ZOOM = 0.4                     -- how much of the map's width it shows
    local TILE_H = 62
    local head, bar, search

    local function MakeBossHead()
        local h = {}
        h.shade = content:CreateTexture(nil, "BACKGROUND") -- a dark plate with a glow of the accent behind the model
        h.shade:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        h.shade:SetSize(INNER_WIDTH, BOSS_HEAD)
        if not ns.Brush.Ink(h.shade, 0.9) then
            h.shade:SetColorTexture(0, 0, 0, 0.42)
        end
        h.glow = content:CreateTexture(nil, "BORDER")
        h.glow:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        h.glow:SetSize(INNER_WIDTH * 0.6, BOSS_HEAD)
        h.glow:SetColorTexture(1, 1, 1, 1)
        h.line = content:CreateTexture(nil, "ARTWORK")
        h.line:SetPoint("BOTTOMLEFT", h.shade, "BOTTOMLEFT", 0, 0)
        h.line:SetPoint("BOTTOMRIGHT", h.shade, "BOTTOMRIGHT", 0, 0)
        h.line:SetHeight(2)
        h.face = content:CreateTexture(nil, "ARTWORK") -- the journal's picture of the boss when there is no model
        h.face:SetSize(72, 72)
        local ok, m = pcall(CreateFrame, "PlayerModel", nil, content)
        if ok and m and m.SetDisplayInfo then
            h.model = m
            m:SetSize(MODEL_W, BOSS_HEAD - 10)
            m:EnableMouse(true) -- drag to turn the boss around
            m:SetScript("OnMouseDown", function(self, button)
                if button == "LeftButton" and GetCursorPosition then
                    self.dragX = GetCursorPosition()
                end
            end)
            m:SetScript("OnMouseUp", function(self) self.dragX = nil end)
            m:SetScript("OnHide", function(self) self.dragX = nil end)
            m:SetScript("OnUpdate", function(self)
                if self.dragX then
                    local x = GetCursorPosition()
                    self.facing = (self.facing or 0) + (x - self.dragX) * 0.012
                    self.dragX = x
                    pcall(self.SetFacing, self, self.facing)
                end
            end)
        end
        h.map = CreateFrame("Frame", nil, content) -- the boss's place on the dungeon map (from Quest Tracker Pro)
        h.map:SetSize(MAP_W, MAP_H)
        h.map:SetClipsChildren(true)
        h.map:EnableMouse(true)
        h.mapBack = h.map:CreateTexture(nil, "BACKGROUND")
        h.mapBack:SetAllPoints()
        h.mapBack:SetColorTexture(0.05, 0.04, 0.03, 1)
        h.page = CreateFrame("Frame", nil, h.map)
        h.tiles = {}
        for i = 1, 12 do
            h.tiles[i] = h.page:CreateTexture(nil, "ARTWORK")
        end
        h.single = h.page:CreateTexture(nil, "ARTWORK")
        h.top = CreateFrame("Frame", nil, h.map) -- over the pictures (a child frame draws above its parent's textures)
        h.top:SetAllPoints(h.map)
        h.top:SetFrameLevel(h.page:GetFrameLevel() + 2)
        h.ring = h.top:CreateTexture(nil, "OVERLAY", nil, 1)
        h.ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        h.ring:SetSize(18, 18)
        h.ring:SetVertexColor(0, 0, 0, 0.85)
        h.pin = h.top:CreateTexture(nil, "OVERLAY", nil, 2)
        h.pin:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        h.pin:SetSize(11, 11)
        h.pin:SetVertexColor(1, 0.25, 0.2, 1)
        h.mapShade = h.top:CreateTexture(nil, "OVERLAY", nil, 0)
        h.mapShade:SetPoint("BOTTOMLEFT", 0, 0)
        h.mapShade:SetPoint("BOTTOMRIGHT", 0, 0)
        h.mapShade:SetHeight(22)
        h.mapShade:SetColorTexture(0, 0, 0, 0.6)
        h.mapName = Text(h.top)
        h.mapName:SetPoint("BOTTOMLEFT", 6, 4)
        h.mapName:SetPoint("RIGHT", h.top, "RIGHT", -6, 0)
        h.mapName:SetJustifyH("LEFT")
        h.mapName:SetTextColor(1, 1, 1)
        AddEdges(h.top, "BORDER", 1, 1, 1, 0.25)
        h.map:SetScript("OnEnter", function(self)
            if self.info and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText(self.info.dungeon or "", 1, 0.82, 0)
                GameTooltip:AddLine(self.info.floorName or ns.L("book_map_floor", self.info.floor or 1), 1, 1, 1)
                if type(self.info.tip) == "string" and self.info.tip ~= "" then
                    GameTooltip:AddLine(self.info.tip, 0.8, 0.8, 0.8, true)
                end
                if self.info.credit then
                    GameTooltip:AddLine(self.info.credit, 0.6, 0.6, 0.6, true)
                end
                GameTooltip:Show()
            end
        end)
        h.map:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        h.name = content:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        h.name:SetJustifyH("LEFT")
        h.name:SetWordWrap(false)
        h.name:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
        h.note = Text(content)
        h.note:SetJustifyH("LEFT")
        h.desc = Text(content)
        h.desc:SetWordWrap(true)
        h.desc:SetJustifyH("LEFT")
        h.desc:SetJustifyV("TOP")
        h.desc:SetTextColor(SOFT_R, SOFT_G, SOFT_B)
        h.hit = CreateFrame("Frame", nil, content) -- the whole text on hover
        h.hit:EnableMouse(true)
        h.hit:SetScript("OnEnter", function(self)
            if self.text and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.text, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        h.hit:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        return h
    end

    -- Quest Tracker Pro knows the dungeon routes: where the boss stands, and the floor's picture.
    local function BossMap(npc, name)
        local api = _G.QuestTrackerProAPI
        if not (type(api) == "table" and type(api.GetBossMap) == "function") then
            return nil
        end
        local ok, info = pcall(api.GetBossMap, npc, name)
        if ok and type(info) == "table" and type(info.files) == "table" and type(info.x) == "number"
            and type(info.y) == "number" then
            return info
        end
        return nil
    end

    -- A piece of the floor around the boss, the boss marked: the picture is laid out as the dungeon map does (4 x 3
    -- tiles of 256, 3 x 2 big ones, or one picture), scaled so MAP_ZOOM of its width fits, and moved so the boss is
    -- in the middle (kept inside the picture at the edges).
    local function DrawMap(h, info)
        local picW, picH = info.picW or 1002, info.picH or 668
        local scale = MAP_W / (MAP_ZOOM * picW)
        local pw, ph = picW * scale, picH * scale
        local ox = math.max(MAP_W - pw, math.min(0, MAP_W / 2 - info.x * pw))
        local oy = math.max(MAP_H - ph, math.min(0, MAP_H / 2 - info.y * ph))
        h.page:ClearAllPoints()
        h.page:SetPoint("TOPLEFT", h.map, "TOPLEFT", ox, -oy)
        h.page:SetSize(pw, ph)
        for _, tex in ipairs(h.tiles) do
            tex:Hide()
        end
        h.single:Hide()
        if info.mode == "single" then
            h.single:ClearAllPoints()
            h.single:SetAllPoints(h.page)
            h.single:SetTexture(info.files[1])
            h.single:SetTexCoord(0, info.texRight or 1, 0, info.texBottom or 1)
            h.single:Show()
        elseif info.mode == "fan" then
            for i = 1, math.min(6, #info.files) do
                local tex = h.tiles[i]
                local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT", h.page, "TOPLEFT", col * pw / 3, -row * ph / 2)
                tex:SetSize(pw / 3, ph / 2)
                tex:SetTexture(info.files[i])
                tex:SetTexCoord(0, 1, 0, 1)
                tex:Show()
            end
        else
            for i = 1, math.min(12, #info.files) do
                local tex = h.tiles[i]
                local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
                local tw, th = math.min(256, picW - col * 256), math.min(256, picH - row * 256)
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT", h.page, "TOPLEFT", col * 256 * scale, -row * 256 * scale)
                tex:SetSize(tw * scale, th * scale)
                tex:SetTexture(info.files[i])
                tex:SetTexCoord(0, tw / 256, 0, th / 256)
                tex:Show()
            end
        end
        local px, py = ox + info.x * pw, -(oy + info.y * ph)
        h.ring:ClearAllPoints()
        h.ring:SetPoint("CENTER", h.map, "TOPLEFT", px, py)
        h.pin:ClearAllPoints()
        h.pin:SetPoint("CENTER", h.map, "TOPLEFT", px, py)
        h.mapName:SetText(info.floorName or ns.L("book_map_floor", info.floor or 1))
        h.map.info = info
    end

    -- The page's heading: the boss's model (or picture), its name, how it went for you and the journal's words on the
    -- fight. Returns the y under it.
    function Extra.BossHeader(e, name, npc, look, stats, level, rare)
        head = head or MakeBossHead()
        local r, g, b = Accent()
        head.shade:Show()
        Gradient(head.glow, "HORIZONTAL", r * 0.22, g * 0.22, b * 0.22, 1, 0, 0, 0, 0) -- (dark accent, not a faint one)
        head.glow:Show()
        ns.Brush.Fill(head.line, r, g, b, 0.9)
        if ns.Brush.On() then head.line:SetHeight(5) end
        head.line:Show()
        local display, text = BookArt.BossInfo(e.name, e.key, name, npc, look)
        local modelOn = false
        if head.model and display then
            head.model:ClearAllPoints()
            head.model:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -5)
            if head.modelOf ~= display then
                head.modelOf, head.model.facing = display, 0.45
            end
            modelOn = pcall(head.model.SetDisplayInfo, head.model, display)
            if modelOn then
                pcall(head.model.SetFacing, head.model, head.model.facing or 0.45)
            end
        end
        if head.model then
            head.model:SetShown(modelOn)
        end
        head.face:ClearAllPoints()
        head.face:SetPoint("CENTER", content, "TOPLEFT", 6 + MODEL_W / 2, -BOSS_HEAD / 2)
        local faced = not modelOn and BookArt.SetBossFace(head.face, e.name, e.key, name, npc, look)
        head.face:SetShown(faced)
        local x = (modelOn or faced) and (MODEL_W + 22) or 22 -- no picture of the boss: the text takes its place
        local mapInfo = BossMap(npc, name)
        local w = INNER_WIDTH - x - 14 - (mapInfo and (MAP_W + 14) or 0)
        head.name:ClearAllPoints()
        head.name:SetPoint("TOPLEFT", content, "TOPLEFT", x, text and -16 or -(BOSS_HEAD / 2 - 24))
        head.name:SetWidth(w)
        head.name:SetText(name)
        head.name:Show()
        head.level = head.level or BookArt.MakeLevelBadge(content)
        head.level:SetSize(28, 28)
        head.level:SetFrameLevel((head.model and head.model:GetFrameLevel() or content:GetFrameLevel()) + 3)
        head.level:ClearAllPoints()
        head.level:SetPoint("BOTTOMLEFT", content, "TOPLEFT", 8, -(BOSS_HEAD - 6))
        BookArt.SetLevelBadge(head.level, npc, level, rare)
        local mine = 0
        for _, s in pairs(stats.items) do
            mine = mine + s.mine
        end
        head.note:ClearAllPoints()
        head.note:SetPoint("TOPLEFT", head.name, "BOTTOMLEFT", 0, -5)
        head.note:SetText(ns.L("book_killed_in", stats.kills, #e.runs) .. (mine > 0 and (SUMMARY_DOT .. ns.L("book_mine", mine)) or ""))
        head.note:SetTextColor(r, g, b)
        head.note:Show()
        head.desc:ClearAllPoints()
        head.desc:SetPoint("TOPLEFT", head.note, "BOTTOMLEFT", 0, -9)
        head.desc:SetSize(w, BOSS_HEAD - 78)
        head.desc:SetText(text or "")
        head.desc:Show()
        if mapInfo then
            head.map:ClearAllPoints()
            head.map:SetPoint("TOPRIGHT", content, "TOPRIGHT", -8, -8)
            DrawMap(head, mapInfo)
            head.map:Show()
        else
            head.map.info = nil
            head.map:Hide()
        end
        head.hit:ClearAllPoints()
        head.hit:SetAllPoints(head.desc)
        head.hit.text = text
        head.hit:SetShown(text ~= nil)
        return BOSS_HEAD + 6
    end

    local function MakeBar()
        local f = CreateFrame("Frame", nil, content)
        f:SetSize(INNER_WIDTH, BAR_HEIGHT)
        f.slots = MakeChipGroup(f)
        f.slots:ClearAllPoints()
        f.slots:SetPoint("LEFT", f, "LEFT", 0, 0)
        f.slotChips = {}
        for _, id in ipairs(Insight.SLOTS) do
            local chip = MakeChip(f.slots, ns.L("book_slot_" .. id), function()
                Insight.SetSlot(id)
                Render(true)
            end)
            chip.value = id
            f.slotChips[#f.slotChips + 1] = chip
        end
        f.onlys = MakeChipGroup(f)
        f.onlyChips = {}
        for _, id in ipairs(Insight.ONLY) do
            if id ~= "all" then
                local chip = MakeChip(f.onlys, ns.L("book_only_" .. id), function()
                    Insight.SetOnly(id) -- a second click turns it off
                    Render(true)
                end)
                chip.value = id
                f.onlyChips[#f.onlyChips + 1] = chip
            end
        end
        return f
    end

    local function PlaceChips(group, chips, active, shown)
        local x = 2
        for _, chip in ipairs(chips) do
            local on = shown == nil or shown(chip)
            chip:SetShown(on)
            if on then
                SetChip(chip, active == chip.value)
                chip:ClearAllPoints()
                chip:SetPoint("LEFT", group, "LEFT", x, 0)
                x = x + chip:GetWidth()
            end
        end
        group:SetWidth(x + 2)
    end

    -- The slot buttons at the left, "what is for you" at the right; returns the y under them.
    function Extra.FilterBar(y)
        bar = bar or MakeBar()
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + 2))
        PlaceChips(bar.slots, bar.slotChips, Insight.Slot())
        local pawn = PawnOn()
        PlaceChips(bar.onlys, bar.onlyChips, Insight.Only(), function(chip) return chip.value ~= "upgrades" or pawn end)
        bar:Show()
        return y + BAR_HEIGHT + 6
    end

    function Extra.Hide()
        if head then
            head.shade:Hide()
            head.glow:Hide()
            head.line:Hide()
            head.name:Hide()
            head.note:Hide()
            head.desc:Hide()
            head.face:Hide()
            head.hit:Hide()
            head.map:Hide()
            if head.level then
                head.level:Hide()
            end
            if head.model then
                head.model:Hide()
            end
        end
        if bar then
            bar:Hide()
        end
        -- hiding the search box takes the keyboard from it: a redraw of the same list while typing keeps it shown
        if search and view.level ~= "loot" then
            search:Hide()
        end
    end

    -- Whether an item shows under the filters and the search (`needle`: lower case text from the item's name).
    function Extra.Shows(stats, id, pawn, needle)
        local seen = stats.items[id]
        local link = ItemLink(id, seen and seen.link)
        if needle ~= "" then
            local name = link and link:match("%[(.-)%]")
            if not (name and name:lower():find(needle, 1, true)) then
                return false
            end
        end
        -- a saved "Upgrades" filter with nobody scoring (its button is hidden) does not filter
        if not Insight.Filtering() or (Insight.Only() == "upgrades" and not pawn and Insight.Slot() == "all") then
            return true
        end
        local upgrade = Insight.Only() == "upgrades" and (not pawn or BigUpgrade(link)) or nil
        return Insight.Pass(id, link, seen, upgrade)
    end

    -- A search box for the dungeon's loot (made once; the typed text is view.lootSearch).
    function Extra.SearchRow(y)
        if not search then
            search = CreateFrame("Frame", nil, content)
            search:SetSize(INNER_WIDTH, FILTER_HEIGHT)
            search.box = MakeSearchBox(search, book.styled, function() Render(true) end, "lootSearch", "book_search_loot")
        end
        search:ClearAllPoints()
        search:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + 2))
        if (search.box:GetText() or "") ~= (view.lootSearch or "") then
            search.box:SetText(view.lootSearch or "")
        end
        search:Show()
        return y + FILTER_HEIGHT + 6
    end

    -- The strip of boss faces (and "All loot" before them) at the top of a boss's page and of the all-loot list:
    -- another boss is one click away, without going back to the list.
    local STRIP = 34
    local function MakeStripButton()
        local b = CreateFrame("Button", nil, content)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0, 0, 0, 0.55)
        b.face = b:CreateTexture(nil, "ARTWORK")
        b.face:SetPoint("TOPLEFT", 3, -3)
        b.face:SetPoint("BOTTOMRIGHT", -3, 3)
        b.num = Text(b)
        b.num:SetPoint("CENTER")
        b.edges = AddEdges(b, "OVERLAY", 1, 1, 1, 0.15)
        local lift = b:CreateTexture(nil, "HIGHLIGHT")
        lift:SetAllPoints()
        lift:SetColorTexture(1, 1, 1, 0.12)
        b:SetScript("OnClick", OnClickOpen)
        b:SetScript("OnEnter", function(self)
            if self.tipName and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:SetText(self.tipName, 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        return b
    end

    local function Paint(b, selected)
        local r, g, bl = Accent()
        for _, edge in ipairs(b.edges) do
            if selected then
                edge:SetColorTexture(r, g, bl, 1)
            else
                edge:SetColorTexture(1, 1, 1, 0.15)
            end
        end
        b.bg:SetColorTexture(selected and r * 0.25 or 0, selected and g * 0.25 or 0, selected and bl * 0.25 or 0, 0.55)
        b.face:SetAlpha(selected and 1 or 0.7)
        b.num:SetTextColor(selected and 1 or MUTED_R, selected and 1 or MUTED_G, selected and 1 or MUTED_B)
    end

    function Extra.Strip(e, y, current)
        local all = Take("strip", MakeStripButton)
        all:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        all:SetSize(88, STRIP)
        all.face:Hide()
        all.num:SetText(ns.L("book_all_loot"))
        all.tipName = ns.L("book_all_loot_row")
        all.open = function() Go("loot") end
        Paint(all, current == nil)
        local x = 92
        for i, boss in ipairs(BossList(e)) do
            if x + STRIP > INNER_WIDTH then -- more bosses than a row holds
                x, y = 0, y + STRIP + 4
            end
            local b = Take("strip", MakeStripButton)
            b:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
            b:SetSize(STRIP, STRIP)
            local faced = BookArt.SetBossFace(b.face, e.name, e.key, boss.name, boss.npc, boss.look)
            b.face:SetShown(faced)
            b.num:SetText(faced and "" or tostring(i))
            b.tipName = boss.name
            b.open = function() Go("boss", boss.name) end
            Paint(b, current ~= nil and SameBoss(boss.name, current))
            x = x + STRIP + 4
        end
        return y + STRIP + 8
    end

    -- ----- the Stats tab -----
    local function MakeStatTile()
        local t = CreateFrame("Frame", nil, content)
        t.bg = t:CreateTexture(nil, "BACKGROUND")
        t.bg:SetAllPoints()
        if not ns.Brush.Ink(t.bg, 0.95) then
            t.bg:SetColorTexture(0, 0, 0, 0.35)
        end
        t.top = t:CreateTexture(nil, "ARTWORK")
        t.top:SetPoint("TOPLEFT", 0, 0)
        t.top:SetPoint("TOPRIGHT", 0, 0)
        t.top:SetHeight(2)
        AddEdges(t, "BORDER", 1, 1, 1, 0.08)
        t.num = t:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        t.num:SetPoint("TOPLEFT", 12, -11)
        t.num:SetJustifyH("LEFT")
        t.cap = Text(t)
        t.cap:SetPoint("BOTTOMLEFT", 12, 9)
        t.cap:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
        return t
    end

    local function MakeBar2()
        return content:CreateTexture(nil, "ARTWORK")
    end

    local function Heading(text, y)
        Band(y, HEAD_ROW, 0, 0, 0, 0.4)
        Label(text, 8, y + 5, INNER_WIDTH - 16):SetTextColor(Accent())
        return y + HEAD_ROW
    end

    local function Pair(name, value, y, i, color)
        Zebra(y, ITEM_ROW, i)
        Label(name, 8, y + 5, INNER_WIDTH / 2)
        local v = Label(value, INNER_WIDTH / 2 - 8, y + 5, INNER_WIDTH / 2, "RIGHT")
        if color then
            v:SetTextColor(color())
        else
            v:SetTextColor(1, 1, 1)
        end
        return y + ITEM_ROW
    end

    function Extra.RenderStats(e)
        if #e.runs == 0 then
            Label(ns.L("book_stats_none"), 8, 10, INNER_WIDTH - 16):SetWordWrap(true)
            return 48
        end
        local s = Insight.Dungeon(e)
        local r, g, b = Accent()
        local y = 0
        -- four big numbers
        local share = s.items > 0 and math.floor(100 * s.mine / s.items + 0.5) or 0
        local tiles = { { s.runs, "book_stat_runs" }, { s.items, "book_stat_items" }, { s.mine, "book_stat_mine" },
            { share .. "%", "book_stat_share" } }
        local gap = 8
        local w = (INNER_WIDTH - 3 * gap) / 4
        for i, t in ipairs(tiles) do
            local tile = Take("statTile", MakeStatTile)
            tile:SetPoint("TOPLEFT", content, "TOPLEFT", (i - 1) * (w + gap), 0)
            tile:SetSize(w, TILE_H)
            ns.Brush.Fill(tile.top, r, g, b, 0.9)
            if ns.Brush.On() then tile.top:SetHeight(5) end
            tile.num:SetText(t[1])
            tile.num:SetTextColor(i >= 3 and GOLD_R or 1, i >= 3 and GOLD_G or 1, i >= 3 and GOLD_B or 1)
            tile.cap:SetText(ns.L(t[2]))
        end
        y = TILE_H + 12

        -- luck and pace
        y = Heading(ns.L("book_stat_head_luck"), y)
        local i = 0
        local function Row(name, value, color)
            i = i + 1
            y = Pair(name, value, y, i, color)
        end
        local caution = function() return ns.RGB("caution") end
        if s.mine == 0 then
            Row(ns.L("book_stat_drought"), s.drought .. SUMMARY_DOT .. ns.L("book_stat_no_win"), s.drought >= 3 and caution or nil)
        else
            Row(ns.L("book_stat_drought"), tostring(s.drought), s.drought >= 5 and caution or nil)
        end
        Row(ns.L("book_stat_epics"), tostring(s.epics))
        Row(ns.L("book_stat_need"), tostring(s.needs))
        if s.best then
            Row(ns.L("book_stat_best"), s.best .. SUMMARY_DOT .. s.bestItem)
        end
        if s.average then
            Row(ns.L("book_stat_average"), FormatDuration(s.average))
            Row(ns.L("book_stat_fastest"), FormatDuration(s.fastest))
        end
        y = y + 8

        -- who wins the most: you and the party, as bars
        local rows = {}
        if s.mine > 0 then
            rows[#rows + 1] = { name = ns.L("book_you"), n = s.mine, me = true }
        end
        for k = 1, math.min(#s.list, 6) do
            rows[#rows + 1] = s.list[k]
        end
        table.sort(rows, function(a, c)
            if a.n ~= c.n then
                return a.n > c.n
            end
            return a.me == true and c.me ~= true
        end)
        if #rows > 0 then
            y = Heading(ns.L("book_stat_head_winners"), y)
            local most = rows[1].n
            local BAR_X, BAR_W = 150, INNER_WIDTH - 150 - 60
            for k, row in ipairs(rows) do
                Zebra(y, ITEM_ROW, k)
                local name = Label(row.name, 8, y + 5, 136)
                if row.me then
                    name:SetTextColor(r, g, b)
                else
                    SetClassColor(name, row.class)
                end
                local bar2 = Take("bar", MakeBar2)
                bar2:SetPoint("TOPLEFT", content, "TOPLEFT", BAR_X, -(y + 6))
                bar2:SetSize(math.max(3, BAR_W * row.n / most), ITEM_ROW - 12)
                local cc = not row.me and row.class and ns.ClassColor(row.class)
                if row.me then
                    ns.Brush.Bar(bar2, r, g, b, 0.85)
                elseif cc then
                    ns.Brush.Bar(bar2, cc.r, cc.g, cc.b, 0.8)
                else
                    ns.Brush.Bar(bar2, r, g, b, 0.45)
                end
                Label(tostring(row.n), BAR_X + BAR_W + 6, y + 5, 46, "RIGHT"):SetTextColor(1, 1, 1)
                y = y + ITEM_ROW
            end
            y = y + 8
        end

        -- every boss: kills, what dropped, what was yours
        local bosses = BossList(e)
        if #bosses > 0 then
            y = Heading(ns.L("book_stat_head_bosses"), y)
            local COL = { INNER_WIDTH - 250, INNER_WIDTH - 170, INNER_WIDTH - 90 }
            Label(ns.L("book_col_kills"), COL[1], y + 4, 70, "RIGHT")
            Label(ns.L("book_col_dropped"), COL[2], y + 4, 70, "RIGHT")
            Label(ns.L("book_col_yours"), COL[3], y + 4, 70, "RIGHT")
            y = y + HEAD_ROW - 2
            for k, boss in ipairs(bosses) do
                local st = BossStats(e.runs, boss.name, boss.items, bosses)
                local dropped, mine = 0, 0
                for _, it in pairs(st.items) do
                    dropped, mine = dropped + it.dropped, mine + it.mine
                end
                Zebra(y, ITEM_ROW, k)
                Label(boss.name, 8, y + 5, COL[1] - 16):SetTextColor(1, 1, 1)
                Label(tostring(st.kills), COL[1], y + 5, 70, "RIGHT")
                Label(tostring(dropped), COL[2], y + 5, 70, "RIGHT")
                local yours = Label(tostring(mine), COL[3], y + 5, 70, "RIGHT")
                if mine > 0 then
                    yours:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
                end
                y = y + ITEM_ROW
            end
        end
        return y + 4
    end
end

-- ----- the whole window -----
-- keepScroll: redraw in place (a star clicked, an item's data arrived), not a new page.
Render = function(keepScroll)
    if not book then
        return
    end
    ReleaseAll()
    Extra.Hide()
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
        Defer.PadPage(not keepScroll)
        return
    end
    if view.level == "run" and not (view.run and Known(view.run)) then
        view.level = "runs"
    end

    local compact = view.level == "boss" or view.level == "loot"
    local pictured = BookArt.SetDungeonArt(book.banner, e.name, e.key, (BOOK_WIDTH - 2 * SUMMARY_PAD) / BANNER_HEIGHT)
    book.banner:SetShown(pictured and not compact)
    book.bannerBack:SetShown(not compact)
    book.bannerShade:SetShown(not compact)
    book.title:SetShown(not compact)
    book.info:SetShown(not compact)
    book.crumb:SetShown(compact)
    book.crumb:SetText(e.name)
    book.tabBosses:ClearAllPoints()
    book.tabBosses:SetPoint("TOPLEFT", book, "TOPLEFT", SUMMARY_PAD, -(TOP + (compact and 4 or BANNER_HEIGHT + 6)))
    book.pagePanel:ClearAllPoints()
    book.pagePanel:SetPoint("TOPLEFT", book, "TOPLEFT", SUMMARY_PAD, -(compact and (TOP + 34) or MAIN_TOP))
    book.pagePanel:SetPoint("BOTTOMRIGHT", book, "BOTTOMRIGHT", -SUMMARY_PAD, FOOT)
    book.title:SetText(e.name)
    local qtp = QTPReady()
    local qd = qtp and DungeonQuests(e) or nil
    local levels = LevelText(e)
    if levels and OutOfRange(e) then
        levels = OUT_COLOR .. levels .. "|r"
    end
    book.info:SetText((levels and (levels .. SUMMARY_DOT) or "") .. ns.L(#BossList(e) == 1 and "book_info_one" or "book_info", #BossList(e), #e.runs,
        MyWins(e.runs)))
    book.tabRuns.label:SetText(ns.L("book_tab_runs", #e.runs))
    -- the Quests tab is always there: without Quest Tracker Pro it says what that addon would add here
    local qc = qd and qd.counts
    local openQ = qc and ((qc.inLog or 0) + (qc.available or 0)) or 0
    book.tabStats.label:SetText(ns.L("book_tab_stats"))
    book.tabQuests.label:SetText(openQ > 0 and ns.L("book_tab_quests_n", openQ) or ns.L("book_tab_quests"))
    local onBosses = view.level == "bosses" or view.level == "boss" or view.level == "loot"
    local onQuests = view.level == "quests"
    local onStats = view.level == "stats"
    SetTab(book.tabBosses, onBosses)
    SetTab(book.tabRuns, not onBosses and not onQuests and not onStats)
    SetTab(book.tabStats, onStats)
    SetTab(book.tabQuests, onQuests)

    local h
    if onQuests then
        h = RenderQuests(e)
    elseif onStats then
        h = Extra.RenderStats(e)
    elseif view.level == "boss" then
        h = RenderBoss(e)
    elseif view.level == "loot" then
        h = RenderLoot(e)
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
    Defer.PadPage(not keepScroll)
end

-- ----- with a controller -----
do
    local TABS = { "bosses", "runs", "stats", "quests" }
    local TAB_OF = { boss = "bosses", loot = "bosses", run = "runs" }

    local function Step(list, current, delta)
        for i, value in ipairs(list) do
            if value == current then return list[(i - 1 + delta) % #list + 1] end
        end
        return list[1]
    end

    -- LB / RB: the filters on the front page, the bosses on a boss's page, else the tabs of the dungeon.
    function Defer.PadTab(delta)
        if view.level == "home" then
            local ids = {}
            for _, chip in ipairs(book.filters) do
                if chip:IsShown() then ids[#ids + 1] = chip.filter end
            end
            view.filter = Step(ids, view.filter or "all", delta)
            Render()
        elseif view.level == "boss" then
            local e = Find(Dungeons(), view.dungeon)
            local names = {}
            for _, boss in ipairs(e and BossList(e) or {}) do names[#names + 1] = boss.name end
            if #names > 0 then
                view.boss = Step(names, view.boss, delta)
                Render()
            end
        else
            Go(Step(TABS, TAB_OF[view.level] or view.level, delta))
        end
    end

    local function Inside(widget, list)
        local p = widget:GetParent()
        while p do
            if p == list then return true end
            p = p:GetParent()
        end
        return false
    end

    local marked = {}
    local function Mark(widget, key, point, x)
        _G.MonraGamepad.MarkButton(widget, key, { point = point, x = x, y = 0, size = 22 })
        marked[#marked + 1] = widget
    end

    -- The buttons that drive the page, drawn on what they drive; a new page starts on its first line.
    function Defer.PadPage(fromTop)
        local pad = _G.MonraGamepad
        if not (book and pad and pad.MarkButton) then return end
        for i = #marked, 1, -1 do
            pad.MarkButton(marked[i], nil)
            marked[i] = nil
        end
        if not (pad.IsGamepadStyle and pad.IsGamepadStyle()) then return end
        if view.level == "home" then
            local first, last
            for _, chip in ipairs(book.filters) do
                if chip:IsShown() then first, last = first or chip, chip end
            end
            if first then
                Mark(first, "PADLSHOULDER", "LEFT", -12)
                Mark(last, "PADRSHOULDER", "RIGHT", 12)
            end
        else
            Mark(book.tabBosses, "PADLSHOULDER", "LEFT", -4)
            Mark(book.tabQuests, "PADRSHOULDER", "RIGHT", 12)
            Mark(book.back, "PAD2", "BOTTOMRIGHT", -2)
        end
        local nav = book.gamepadNav
        if not (fromTop and nav and nav.SetIndex and pad.Collect and book:IsShown()) then return end
        local list = view.level == "home" and book.homeScroll or book.scroll
        for i, widget in ipairs(pad.Collect(book)) do
            if Inside(widget, list) then
                nav.SetIndex(i)
                return
            end
        end
        nav.SetIndex(1)
    end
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
    fr:SetPoint("CENTER", UIParent, "CENTER", 0, 16)
    fr:Hide()

    -- same look as the summary window: the dialog under Blizzard's UI, the UI addon's panel under a flat one
    local themed = ns.Theme ~= nil and ns.Theme.IsFlat()
    local hub = not themed and BW.DecorateHub(fr)
    fr.styled = not hub and not themed and fr.SetBackdrop ~= nil and chrome.DecorateDialog(fr) ~= nil
    if not (hub or fr.styled) then
        chrome.DecorateFlat(fr, themed)
    end
    ns.Brush.Dress(fr)
    MakeHeader(fr)

    -- the front page: a filter bar (search box, filter buttons) over the dungeon cards
    local bar = CreateFrame("Frame", nil, fr)
    bar:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -TOP)
    bar:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -SUMMARY_PAD, -TOP)
    bar:SetHeight(FILTER_HEIGHT)
    fr.search = MakeSearchBox(bar, fr.styled, function() Render() end)
    fr.chips = MakeChipGroup(bar)
    fr.filters = {}
    for _, f in ipairs(FILTERS) do
        local label = (f.id == "favorites" and ("|T" .. STAR_FILE .. ":11:11|t ") or "") .. ns.L(f.text)
        local chip = MakeChip(fr.chips, label, function()
            view.filter = f.id
            Render()
        end)
        chip.filter = f.id
        chip.padSkip = true -- LB / RB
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
    fr.bannerBack = back
    fr.banner = page:CreateTexture(nil, "BORDER")
    fr.banner:SetAllPoints(back)
    local shade = page:CreateTexture(nil, "ARTWORK") -- keeps the name readable on any picture
    fr.bannerShade = shade
    shade:SetAllPoints(back)
    shade:SetColorTexture(1, 1, 1, 1)
    Gradient(shade, "HORIZONTAL", 0, 0, 0, 0.85, 0, 0, 0, 0)
    fr.title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    fr.title:SetPoint("LEFT", back, "LEFT", 16, 8)
    fr.title:SetPoint("RIGHT", back, "RIGHT", -16, 0)
    fr.title:SetJustifyH("LEFT")
    fr.title:SetWordWrap(false)
    pcall(fr.title.SetFontObject, fr.title, BW.HEADING_FONT)
    fr.title:SetTextColor(BW.HEADING[1], BW.HEADING[2], BW.HEADING[3])
    fr.info = Text(page)
    fr.info:SetPoint("TOPLEFT", fr.title, "BOTTOMLEFT", 0, -6)

    fr.tabBosses = MakeTab(page, ns.L("book_tab_bosses"), function() Go("bosses") end)
    fr.tabBosses:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -(TOP + BANNER_HEIGHT + 6))
    fr.tabRuns = MakeTab(page, "", function() Go("runs") end)
    fr.tabRuns:SetPoint("LEFT", fr.tabBosses, "RIGHT", 4, 0)
    fr.tabStats = MakeTab(page, ns.L("book_tab_stats"), function() Go("stats") end)
    fr.tabStats:SetPoint("LEFT", fr.tabRuns, "RIGHT", 4, 0)
    fr.tabQuests = MakeTab(page, ns.L("book_tab_quests"), function() Go("quests") end)
    fr.tabQuests:SetPoint("LEFT", fr.tabStats, "RIGHT", 4, 0)
    -- on a boss's page and in the all-loot list the picture of the dungeon folds away (its name moves to the tab row):
    -- the room goes to the loot
    fr.crumb = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fr.crumb:SetPoint("RIGHT", fr, "TOPRIGHT", -SUMMARY_PAD - 2, -(TOP + 14))
    fr.crumb:SetJustifyH("RIGHT")
    fr.crumb:SetTextColor(GOLD_R, GOLD_G, GOLD_B)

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
    fr.back = MakeBackButton(fr, fr.emblem, Back)
    fr.back.padSkip = true -- B
    for _, tab in ipairs({ fr.tabBosses, fr.tabRuns, fr.tabStats, fr.tabQuests }) do
        tab.padSkip = true -- LB / RB
    end
    local x = BW.HubClose(fr) or (ns.Theme and ns.Theme.CloseButton(fr))
    if x then
        x:SetPoint("RIGHT", fr, "TOPRIGHT", -(SUMMARY_PAD - 2), -(HEADER / 2))
        x:SetScript("OnClick", Close)
        x.padSkip = true -- B closes the book
    end
    fr.gear = MakeSettingsButton(fr)
    if fr.gear then fr.gear.padSkip = true end -- an empty page must not leave A on it: Monra Addons has the settings
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, BOOK_FRAME_NAME) -- Esc closes it
    end
    if type(_G.MonraGamepad) == "table" and type(_G.MonraGamepad.AttachNav) == "function" then
        local hints = _G.MonraGamepad.CreatePromptBar and _G.MonraGamepad.CreatePromptBar(fr, {
            { key = "LB/RB", label = "Tabs / filter / boss" },
            { key = "LT/RT", label = "Scroll" },
            { key = "A", label = "Select" },
            { key = "B", label = "Back" },
        }, { height = 32, below = true })
        if hints and hub then
            hints:ClearAllPoints()
            hints:SetPoint("TOPLEFT", fr, "BOTTOMLEFT", 0, 1)
            hints:SetPoint("TOPRIGHT", fr, "BOTTOMRIGHT", 0, 1)
            AddEdges(hints, "BORDER", BW.LINE[1], BW.LINE[2], BW.LINE[3], 0.75)
        end
        fr.gamepadNav = _G.MonraGamepad.AttachNav(fr, {
            auto = true, -- cards, rows, tabs and filters: D-pad and A
            promptBar = hints,
            onTab = function(delta) Defer.PadTab(delta) end,
            onPage = function(delta)
                local sc = (fr.home and fr.home:IsShown() and fr.homeScroll) or fr.scroll
                local wheel = sc and sc:GetScript("OnMouseWheel")
                if wheel then wheel(sc, -delta * 4) end
            end,
            onCancel = function()
                if fr.back:IsShown() then Back() else Close() end
            end,
        })
    end
    if MonraScale then
        -- (room for the pad's hints under the window)
        MonraScale.Register(fr, { fit = true, reserve = 80, own = function() return BOOK_SCALE end })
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
    BD.SetPawnDone(RedrawSoon)
    Defer.RedrawSoon = RedrawSoon -- also for Monra - Quest Buddy's quest log changes (see OnQuestChanged)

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
    -- Quest Buddy scores anew (level, talents, another scorer): ask about every item again (set by Upgrades.lua)
    ns.UpgradesReset = function()
        wipe(pawnTried)
        RedrawSoon()
        WarmSoon(2, 0)
    end
    events:SetScript("OnEvent", function(_, event, itemID)
        if event == "PLAYER_LOGIN" then
            WarmSoon(WARM_DELAY, WARM_RETRIES)
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            wipe(pawnTried) -- Pawn forgot its answers: ask again
            RedrawSoon()
            WarmSoon(2, 0)
        elseif ns.PlainNumber(itemID) and asked[itemID] then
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
    Defer.PadPage(true)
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
        local found
        for _, e in ipairs(Dungeons()) do
            if (key and e.key == key) or (target and (Simple(e.name) == target or (e.key and Simple(e.key) == target))) then
                found = e
                break
            end
        end
        -- The name of a dungeon listed by its wings: the wing the player stands in, else the first one.
        local family = not found and LootTable.FamilyOf(instanceName)
        if family then
            local here = ns.RunLog.WingHere()
            for _, e in ipairs(Dungeons()) do
                if e.key and LootTable.Family(e.key) == family and (not found or e.key == here) then
                    found = e
                end
            end
        end
        if found then
            view.level, view.dungeon = "bosses", found.name
            trail = {}
        end
    end
    Show()
end

-- The key of the dungeon or wing whose table lists the NPC, for clients that name the boss in their own language.
local function KeyOfNPC(npcID)
    for _, d in ipairs(npcID and LootTable.List() or {}) do
        for _, boss in ipairs(LootTable.Dungeon(d.key)) do
            if boss.npc == npcID then
                return d.key
            end
        end
    end
end

-- Opens the book on one boss's page (a quest item it drops, from Quest Tracker Pro); Back leads to its dungeon.
-- Without that boss in the book: the dungeon's Bosses page.
local function OpenBoss(instanceName, bossName, npcID)
    -- the game names a dungeon of wings as a whole: the boss tells which one
    local wing = KeyOfNPC(npcID) or type(bossName) == "string" and LootTable.KeyOfBoss(nil, bossName)
    OpenDungeon(LootTable.IsWing(wing) and wing or instanceName)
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
    BD.ForgetQuests()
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
ns.LootBook = { Toggle = Toggle, Show = Show, ShowRun = ShowRun, OpenDungeon = OpenDungeon, OpenBoss = OpenBoss,
    OnQuestChanged = OnQuestChanged, Refresh = function() if book and book:IsShown() then Render(true) end end }
