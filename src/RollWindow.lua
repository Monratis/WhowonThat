-- Who Won That: the roll window: drop queue, roll resolution, ties, luck tracking and events.
-- Frame construction, animations and rendering live in src/RollWindowUI.lua (shared via ns.RW).
local _, ns = ...

local L = ns.L
local PlainNumber, ROLL_STATE, STATE_INFO = ns.PlainNumber, ns.ROLL_STATE, ns.STATE_INFO
local UsableName, RollFX = ns.UsableName, ns.RollFX
local RW = ns.RW
local After, Sound, ClassText, Play = RW.After, RW.Sound, RW.ClassText, RW.Play
local RenderRoll, RenderBoard, StartAnimating = RW.RenderRoll, RW.RenderBoard, RW.StartAnimating
local EnsureWindow, ShowWindow, HideWindow, SetMode = RW.EnsureWindow, RW.ShowWindow, RW.HideWindow, RW.SetMode
local FlashRow, Sparkle, Rarity = RW.FlashRow, RW.Sparkle, RW.Rarity
local MUTED = RW.MUTED

local SPIN = 0.8            -- seconds a number spins before it lands (it has been spinning since the player chose)
-- the deciding (last) number spins longer, its row pulsing: how long depends on the item (src/RollFX.lua)
local LUCK_MIN_ROLLS = 3    -- rolls a player needs before the lucky / unlucky badge can go to them
local PHOTO_FINISH = 3      -- a win by this many points or less is called a photo finish
local REVEAL_GAP = 0.4      -- seconds between two numbers landing (weakest first, the best one last)
local FAST_GAP = 0.25       -- the same while more drops are waiting
local CELEBRATE_DELAY = 0.25
local HOLD_BUSY = 2.5       -- seconds a result stays while more drops are waiting (otherwise the fade setting)
local HOLD_NO_FADE = 10     -- with fading turned off: seconds the result stays before the board takes over
local STALE_DROP = 300      -- a roll that never finishes is given up after this many seconds
local MAX_QUEUE, MAX_ROLLERS, MAX_RESULTS, MAX_KNOWN = 12, 40, 120, 300
local MAX_HISTORY = 50      -- finished drops kept so a click on their chat line can replay them

-- ===== state =====
local known = {}        -- [dropKey] = drop table, or false for an item that is not shown (ignored / cheap)
local knownCount = 0
local queue = {}        -- drops waiting to be shown, in the order the game asked for the rolls
local current           -- the drop on screen in roll mode
-- Both live in the run (ns.summaryRun.board / .luck), which is saved, so a /reload keeps the board.
local results = {}      -- finished wins for the board: { item, full, short, class, isSelf, kind, tag, roll }
local luck = {}         -- [short name] = { n = rolls, sum = total } over the run (for the Lucky / Unlucky badges)
local resultsRun        -- ns.summaryRun the results belong to
local rollTimers = {}   -- [itemID] = { endsAt, duration } from START_LOOT_ROLL (only items we may roll on)
local userClosed        -- run the player closed the window for: the board stays away until the next run
local pinned = false    -- opened with /wwt window: the board stays even outside an instance
local chatSeq, demoSeq, replaySeq = 0, 0, 0
local history = {}      -- finished drops the chat lines point to, oldest first

RW.queue = queue
RW.results = results
RW.luck = luck
RW.rollTimers = rollTimers

local Advance, Idle, Retire
local Early = {}  -- a roll shown from its very start: the window opens at START_LOOT_ROLL, reels spin at once
local Follow = {} -- several rolls at once: the window shows the drops the game has already decided first
local Tie = {}    -- two best numbers alike: the game rolls again for those players, the window shows that extra roll
Tie.PAUSE = 0.4          -- seconds the tie is on screen before the game's extra roll starts spinning
Tie.SPIN = SPIN          -- the extra roll spins like any other number
Tie.ARROW = " \194\187"  -- " »" between the tied number and the extra roll (in every game font)
RW.TieSpin = Tie.SPIN
RW.TieArrow = Tie.ARROW

local function Enabled()
    return ns.db ~= nil and ns.db.rollWindow ~= false
end

-- Seconds a result stays on screen; 0 means the window never fades away on its own.
local function FadeAfter()
    local s = ns.db and ns.db.rollWinFade
    if type(s) ~= "number" then
        return ns.DEFAULTS.rollWinFade
    end
    return math.max(0, s)
end

local function RunKey()
    local run = ns.summaryRun
    return run and (tostring(run.id) .. ":" .. tostring(run.startTime)) or "world"
end

-- A new dungeon run starts a new board.
local function CheckRun()
    local run = ns.summaryRun
    if run and run ~= resultsRun then
        resultsRun = run
        run.board = type(run.board) == "table" and run.board or {}
        run.luck = type(run.luck) == "table" and run.luck or {}
        results, luck = run.board, run.luck
        RW.results, RW.luck = results, luck
        userClosed = nil
    elseif not run and resultsRun then
        -- the run ended with the group: later rolls (open world) must not land on its saved board
        resultsRun = nil
        results, luck = {}, {}
        RW.results, RW.luck = results, luck
    end
end

-- One player, one key: WoW Forever characters carry a surname ("Monra Greytusk"), and names may carry "-Realm".
-- The first word is the key that joins the group, the rolls, the wins and the luck of one player; the whole name
-- (p.full) is what is shown.
local function ShortName(full)
    local name = ns.ShortName(full)
    return name:match("^(%S+)") or name
end

local function Close()
    local win = RW.Win()
    userClosed = RunKey()
    pinned = false
    for _, d in ipairs(queue) do
        d.dismissed = true -- the rolls already running stay away; the next new roll opens the window again
    end
    if win then
        win.placing = false
    end
    HideWindow(true)
end

-- ===== roll rules & ordering =====
local function StateOf(state)
    if not PlainNumber(state) or state == ROLL_STATE.NoRoll then
        return nil
    end
    if state == ROLL_STATE.Transmog then
        return STATE_INFO[ROLL_STATE.Greed] -- shown like Greed (WoW Forever has no transmog rolls anyway)
    end
    return STATE_INFO[state]
end

-- in the race for the item: chose Need or Greed, has a number, and is not out (see Merge)
local function Rolls(p)
    return p.st ~= nil and p.st.kind ~= "pass" and not p.out and p.roll ~= nil
end

-- best roll first: Need before Need OS before Greed, then the higher number (how the game picks the winner)
local function Better(a, b)
    if a.st.rank ~= b.st.rank then
        return a.st.rank < b.st.rank
    end
    if a.roll ~= b.roll then
        return a.roll > b.roll
    end
    -- the same number: the game's extra roll decides, once both have landed on screen
    if a.tieShown and b.tieShown and a.tieRoll ~= b.tieRoll then
        return a.tieRoll > b.tieRoll
    end
    return a.order < b.order
end

-- A player whose landed number shares the best place with someone else's (the game then rolls again for them),
-- or who already got that extra roll.
function Tie.Tied(d, p)
    if not (p.shown and Rolls(p)) then
        return false
    end
    if p.tieRoll then
        return true
    end
    local same = false
    for _, q in ipairs(d.list) do
        if q ~= p and q.shown and Rolls(q) then
            if q.st.rank < p.st.rank or (q.st.rank == p.st.rank and q.roll > p.roll) then
                return false -- someone is ahead: this tie decides nothing
            end
            if q.st.rank == p.st.rank and q.roll == p.roll then
                same = true
            end
        end
    end
    return same
end

-- The extra roll is still to land (or still spinning).
function Tie.Pending(d)
    for _, p in ipairs(d.list) do
        if p.tieRevealAt and not p.tieShown then
            return true
        end
    end
    return false
end

local function Leader(d)
    local best
    for _, p in ipairs(d.list) do
        if p.shown and Rolls(p) and (not best or Better(p, best)) then
            best = p
        end
    end
    return best
end

-- landed numbers on top (best first), then those still to land, then players still choosing, passes last
local function Group(p)
    if p.shown and Rolls(p) then
        return 1
    elseif p.away or (p.st and (p.st.kind == "pass" or p.out)) then
        return 4
    elseif p.st then
        return 2
    end
    return 3
end

local function DisplayOrder(a, b)
    local ga, gb = Group(a), Group(b)
    if ga ~= gb then
        return ga < gb
    end
    if ga == 1 then
        return Better(a, b)
    end
    return a.order < b.order
end

-- A player who chose Need or Greed but whose number the game has not given yet: the reel already spins (dimmed),
-- so the roll is under way from the first pick instead of waiting for the end.
function Early.IdleSpin(p, d)
    return not d.done and p.st ~= nil and p.st.kind ~= "pass" and not p.out and not p.roll and not p.revealAt
end

-- Every number rolled in the run counts, not only the winning ones.
local function RecordLuck(d)
    for _, p in ipairs(d.list) do
        if Rolls(p) then
            local e = luck[p.short]
            if not e then
                e = { n = 0, sum = 0 }
                luck[p.short] = e
            end
            e.n, e.sum = e.n + 1, e.sum + p.roll
        end
    end
end

-- The players with the highest and the lowest average roll (at least LUCK_MIN_ROLLS rolls, two players needed).
local function LuckBadges()
    local hi, lo, count
    count = 0
    for short, e in pairs(luck) do
        if e.n >= LUCK_MIN_ROLLS then
            count = count + 1
            local avg = e.sum / e.n
            if not hi or avg > hi.avg then
                hi = { short = short, avg = avg }
            end
            if not lo or avg < lo.avg then
                lo = { short = short, avg = avg }
            end
        end
    end
    if count < 2 or hi.avg == lo.avg then
        return nil, nil
    end
    return hi, lo
end

RW.Enabled = Enabled
RW.CheckRun = CheckRun
RW.ShortName = ShortName
RW.OnClose = Close
RW.Rolls = Rolls
RW.Better = Better
RW.Leader = Leader
RW.DisplayOrder = DisplayOrder
RW.LuckBadges = LuckBadges
RW.IdleSpin = Early.IdleSpin
RW.TieTied = Tie.Tied
RW.TiePending = Tie.Pending

-- ===== the flow of one drop =====
local function ItemLinkBody(link)
    return type(link) == "string" and link:match("|H(item:[^|]+)|h") or nil
end

-- One short line in your own chat: the item, who won it and with which roll. Written once the winner is shown in
-- the window, so the chat never gives the result away before the numbers land.
local function ChatLine(d)
    if d.replay or not (ns.db and ns.db.chatLine ~= false) or not DEFAULT_CHAT_FRAME then
        return
    end
    local w = d.winner
    local text
    if d.allPassed or not w then
        text = L("chat_passed", d.item)
    else
        text = w.isSelf and L("chat_you_won", d.item) or L("chat_won", d.item, ClassText(ns.DisplayName(w.full), w.class))
        if w.st and w.roll then
            local kind = w.st.kind == "greed" and L("chat_greed") or (w.st.tag and L("chat_need_os") or L("chat_need"))
            local roll = w.tieRoll and (w.roll .. Tie.ARROW .. " " .. w.tieRoll) or w.roll
            text = text .. " " .. MUTED .. "(" .. kind .. " " .. roll .. ")|r"
        end
    end
    ns.Emit(DEFAULT_CHAT_FRAME, ns.CODES.brand .. "WWT|r " .. text, "SYSTEM")
    if #history >= MAX_HISTORY then
        table.remove(history, 1)
    end
    history[#history + 1] = d
end

local function Celebrate(d)
    if d.retired then
        return
    end
    local wait = (d.lastLanding or 0) - GetTime()
    if wait > 0.05 then
        After(wait + CELEBRATE_DELAY, function() -- an extra roll came in late: the winner waits until it lands
            Celebrate(d)
        end)
        return
    end
    d.celebrated = true
    ChatLine(d)
    local w = d.winner
    if w and not d.allPassed and Rolls(w) then
        for _, p in ipairs(d.list) do
            if p ~= w and Rolls(p) and p.st.rank == w.st.rank and w.roll - p.roll <= PHOTO_FINISH then
                d.photoFinish = true
            end
        end
    end
    d.look = d.look or RollFX.Look(d.item)
    local look, tier = d.look, d.look.tier
    local p = d.winner
    local win = RW.Win()
    if d == current and win then
        RenderRoll()
        if p and not d.allPassed then
            local rp = win.rollPane
            d.celebratedAt = GetTime()
            if tier.burst > 0 then
                rp.burst:SetVertexColor(look.fr, look.fg, look.fb, tier.burst)
                Play(rp.burstAnim)
            end
            if p.row then
                if tier.power > 0 then
                    FlashRow(p.row, look.fr, look.fg, look.fb)
                end
                Play(p.row.crownPop)
                if tier.sparks > 0 then
                    Sparkle(p.row, tier.sparks)
                end
                Rarity.Motes(d, p.row)
                if tier.sweep then
                    p.row.sweepStart = d.celebratedAt + 0.1
                end
            end
            if look.price and look.band >= 1 then
                d.countAt = d.celebratedAt + 0.3
            end
            if tier.edge then
                After(2.6, function()
                    if current == d then
                        RollFX.ShowEdge(win.edge, false)
                    end
                end)
            end
            StartAnimating()
            Rarity.ResultSound(d)
        end
    end
    if p and p.isSelf and not d.allPassed and not d.replay and ns.LootFrames then
        ns.LootFrames.Toast(d.item, look, p.st, p.roll)
    end
    local fade = FadeAfter()
    local hold = fade > 0 and fade or HOLD_NO_FADE
    if #queue > 1 then
        hold = math.min(hold, HOLD_BUSY)
    end
    hold = hold + tier.hold
    After(hold, function()
        Retire(d)
    end)
end

-- Nobody is left to choose: everyone picked, and every Need / Greed that still counts has its number.
function Follow.AllIn(d)
    if d.done then
        return true
    end
    for _, p in ipairs(d.list) do
        if (not p.st and not p.away) or (p.st and p.st.kind ~= "pass" and not p.out and not p.roll) then
            return false
        end
    end
    return #d.list > 0
end

local function Spinning(d)
    for _, p in ipairs(d.list) do
        if p.revealAt and not p.shown then
            return true
        end
    end
    return false
end

-- The drop to show: the first one (in the order the game asked) the game has decided, so a drop someone is still
-- choosing on does not hold up the ones already decided behind it. Otherwise simply the first. (Decided, not "all
-- chose": the loot history may list only the players who have chosen so far.)
function Follow.Next()
    for _, d in ipairs(queue) do
        if d.done then
            return d
        end
    end
    return queue[1]
end

-- Takes the drop off the screen; it stays in the queue (or not, when retired) and is drawn afresh when it returns.
function Follow.Leave(d)
    current = nil
    RW.current = nil
    Rarity.ClearEffects(d)
    RW.ReleaseRollRows()
    for _, p in ipairs(d.list) do
        p.row = nil
    end
end

-- The drop on screen still waits for someone while a later one is decided: show that one now, come back later.
-- Never in the middle of a spinning number.
function Follow.Switch()
    local d = current
    if not d or d.done or Spinning(d) then
        return false
    end
    local nextDrop = Follow.Next()
    if nextDrop == d or not nextDrop.done then
        return false
    end
    Follow.Leave(d)
    Advance()
    return true
end

-- Loot history updates come in batches (one per drop): the switch is decided once the whole batch is merged, so
-- a drop handled early in the batch is not shown before an earlier decided one handled later.
function Follow.Later()
    if Follow.pending then
        return
    end
    Follow.pending = true
    After(0, function()
        Follow.pending = false
        Follow.Switch()
    end)
end

local function Settle(d, p)
    if d.retired then
        return
    end
    p.shown = true
    if p.suspense then
        Rarity.SuspenseOn(d, false)
    end
    local leader = Leader(d)
    local before = d.leader
    local newLeader = leader == p and before ~= nil and before ~= p
    d.leader = leader
    local win = RW.Win()
    if d == current and win then
        RenderRoll()
        if p.row then
            Play(p.row.numPop)
            if Rolls(p) then
                p.row.fxStart = GetTime()
                StartAnimating()
            end
            if newLeader then
                FlashRow(p.row, 1, 1, 1) -- overtaken: the new leader lights up
            end
        end
        if newLeader and before.isSelf and before.row then
            FlashRow(before.row, 1, 0.2, 0.15) -- you lost the lead: your row flashes red
        end
        if #d.list <= 10 then
            Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        end
        Follow.Switch()
    end
end

-- Numbers that arrived since the last call get their turn: weakest first, so the best number lands last.
local function ScheduleReveals(d)
    local fresh = {}
    for _, p in ipairs(d.list) do
        if Rolls(p) and not p.revealAt then
            fresh[#fresh + 1] = p
        end
    end
    if #fresh == 0 then
        return
    end
    table.sort(fresh, function(a, b) return Better(b, a) end)
    local gap = #queue > 2 and FAST_GAP or REVEAL_GAP
    local now = GetTime()
    local t = math.max(now, d.nextReveal or 0)
    -- when nobody is left to choose, the last number of this batch decides the roll: it gets the long spin
    local allIn = Follow.AllIn(d)
    for i, p in ipairs(fresh) do
        p.revealAt = t
        p.suspense = allIn and i == #fresh and #fresh > 1 and #queue <= 2
        p.spin = p.suspense and d.look.tier.spin or SPIN
        local landAt = t + p.spin
        d.lastLanding = math.max(d.lastLanding or 0, landAt)
        After(landAt - now, function()
            Settle(d, p)
        end)
        t = t + gap
    end
    d.nextReveal = t
end

-- An extra roll lands: the tie is settled on screen.
function Tie.Settle(d, p)
    if d.retired then
        return
    end
    p.tieShown = true
    d.leader = Leader(d)
    local win = RW.Win()
    if d == current and win then
        RenderRoll()
        if p.row then
            Play(p.row.numPop)
            if d.leader == p then
                FlashRow(p.row, 1, 1, 1)
            end
        end
        Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    end
end

-- Extra rolls that arrived since the last call: once every number of the drop has landed and the tie has been
-- on screen a moment, they spin one after another.
function Tie.Schedule(d)
    local now = GetTime()
    local start = math.max(now, d.lastLanding or 0) + Tie.PAUSE
    for _, p in ipairs(d.list) do
        if p.tieRoll and p.revealAt and not p.tieRevealAt then
            local t = math.max(start, d.nextTie or 0)
            p.tieRevealAt = t
            d.nextTie = t + REVEAL_GAP
            d.lastLanding = math.max(d.lastLanding or 0, t + Tie.SPIN)
            After(t + Tie.SPIN - now, function()
                Tie.Settle(d, p)
            end)
            if d == current then
                StartAnimating()
            end
        end
    end
end

local function Present(d)
    ScheduleReveals(d)
    Tie.Schedule(d)
    if d.done and not d.celebrateAt then
        local now = GetTime()
        d.celebrateAt = math.max(now, d.lastLanding or 0) + CELEBRATE_DELAY
        After(d.celebrateAt - now, function()
            Celebrate(d)
        end)
    end
    RenderRoll()
end

function Retire(d)
    if d.retired then
        return
    end
    d.retired = true
    for i = #queue, 1, -1 do
        if queue[i] == d then
            table.remove(queue, i)
        end
    end
    if current == d then
        Follow.Leave(d)
        Advance()
    elseif current then
        RenderRoll() -- the "+N" counter
    end
end

local function ShouldShowBoard()
    if not Enabled() then
        return false
    end
    if pinned then
        return true
    end
    return ns.InstanceRunInfo() ~= nil and userClosed ~= RunKey()
end

function Idle()
    local win = RW.Win()
    if not win then
        if not ShouldShowBoard() or not EnsureWindow() then
            return
        end
        win = RW.Win()
    end
    -- with fading turned off the window stays where it is once a roll opened it (the X still closes it)
    if win.placing or ShouldShowBoard() or (FadeAfter() == 0 and win:IsShown() and not win.hiding) then
        SetMode("board")
        RenderBoard()
        ShowWindow()
    else
        HideWindow(true)
    end
end

function Advance()
    local d = Follow.Next()
    if not d then
        Idle()
        return
    end
    if current == d or not EnsureWindow() then
        return
    end
    current = d
    RW.current = d
    SetMode("roll")
    Present(d)
    if not d.dismissed then
        ShowWindow()
    end
    if not d.staleCheck then
        d.staleCheck = true
        After(STALE_DROP, function()
            if not d.done then
                Retire(d) -- the loot history never reported a result for it
            end
        end)
    end
end

local function AddResult(d)
    local p = d.winner
    if d.demo then
        return
    end
    CheckRun()
    RecordLuck(d)
    if d.allPassed or not p then
        return
    end
    if #results >= MAX_RESULTS then
        table.remove(results, 1)
    end
    results[#results + 1] = { item = d.item, full = p.full, short = p.short, class = p.class, isSelf = p.isSelf,
        kind = p.st and p.st.kind, tag = p.st and p.st.tag, roll = p.roll }
    if RW.Mode() == "board" and not current then
        RenderBoard()
    end
end

local function Skipped(link)
    return (ns.IsIgnoredItem and ns.IsIgnoredItem(link)) or (ns.IsCheapItem and ns.IsCheapItem(link)) or false
end

local function Remember(key, value)
    if known[key] == nil then
        knownCount = knownCount + 1
        if knownCount > MAX_KNOWN then
            for k, v in pairs(known) do
                if v == false or v.retired then
                    known[k] = nil
                    knownCount = knownCount - 1
                end
            end
        end
    end
    known[key] = value
end

local function NewDrop(key, item, demo)
    local d = { key = key, item = item, itemID = ns.ItemIDOf(item), players = {}, list = {}, demo = demo }
    d.look = RollFX.Look(item)
    if #queue >= MAX_QUEUE then
        Retire(queue[#queue] ~= current and queue[#queue] or queue[1]) -- a flood: the newest waiting one goes
    end
    queue[#queue + 1] = d
    Remember(key, d)
    return d
end

-- A group member who cannot roll on this drop: offline, or outside the instance we are in (the game gives such a
-- player no roll). Unknown positions count as here, so nobody is greyed out on a guess.
local function UnitAway(unit)
    local okc, online = pcall(UnitIsConnected, unit)
    if okc and online == false then
        return true
    end
    local oki, inside = pcall(IsInInstance)
    if not (oki and inside == true and C_Map and C_Map.GetBestMapForUnit) then
        return false
    end
    local okm, mine = pcall(C_Map.GetBestMapForUnit, "player")
    local oko, theirs = pcall(C_Map.GetBestMapForUnit, unit)
    if not (okm and oko and PlainNumber(mine) and PlainNumber(theirs)) or mine == theirs then
        return false
    end
    -- another floor of the same dungeon is a different map of the same map group
    if C_Map.GetMapGroupID then
        local okg, g1 = pcall(C_Map.GetMapGroupID, mine)
        local okh, g2 = pcall(C_Map.GetMapGroupID, theirs)
        if okg and okh and PlainNumber(g1) and g1 == g2 then
            return false
        end
    end
    return true
end

local function AwayNames()
    local away = {}
    for _, unit in ipairs(RW.GroupUnits()) do
        if unit ~= "player" and (not UnitExists or UnitExists(unit)) then
            local ok, name = pcall(UnitName, unit)
            if ok and UsableName(name) and UnitAway(unit) then
                away[name] = true
            end
        end
    end
    return away
end

-- A player who has not chosen and is not here is greyed out and does not hold the roll up; a pick clears it.
local function MarkAway(d)
    if d.demo or d.replay then
        return
    end
    local away = AwayNames()
    for _, p in ipairs(d.list) do
        p.away = not p.st and away[p.short] == true or nil
    end
end

local function Merge(d, info, finished)
    for _, r in ipairs(type(info.rollInfos) == "table" and info.rollInfos or {}) do
        if type(r) == "table" and UsableName(r.playerName) and #r.playerName <= 64 then
            local short = ShortName(r.playerName)
            local p = d.players[short]
            if not p and #d.list < MAX_ROLLERS then
                p = { full = r.playerName, short = short, order = #d.list + 1 }
                d.players[short] = p
                d.list[#d.list + 1] = p
            end
            if p then
                p.guess = nil
                p.full = ns.FullerName(p.full, r.playerName)
                if not p.class and UsableName(r.playerClass) then
                    p.class = r.playerClass
                end
                if r.isSelf == true then
                    p.isSelf = true
                end
                local st = StateOf(r.state)
                if st then
                    p.st = st
                end
                local roll = ns.RollNumber(r.roll)
                if roll then
                    if not p.roll then
                        p.roll = roll
                    elseif roll ~= p.roll and not p.tieRoll then
                        p.tieRoll = roll -- a new number after a tie: the game's extra roll
                    end
                end
                if r.isWinner == true then
                    d.winner = p
                end
            end
        end
    end
    if finished then
        d.done = true
        d.allPassed = info.allPassed == true
        local w = info.winner
        if not d.winner and type(w) == "table" and UsableName(w.playerName) then
            d.winner = d.players[ShortName(w.playerName)]
        end
    end
    -- Once anyone chose Need, the game does not roll for Greed at all: those players are out of the race at once
    -- (dimmed like a pass), instead of waiting for a number that never comes.
    local anyNeed = false
    for _, p in ipairs(d.list) do
        if p.st and p.st.kind == "need" then
            anyNeed = true
        end
    end
    for _, p in ipairs(d.list) do
        p.out = anyNeed and p.st ~= nil and p.st.kind == "greed" and p ~= d.winner
    end
    MarkAway(d)
    Tie.Join(d)
end

-- A drop opened from START_LOOT_ROLL (before the loot history knew it) waiting for its loot history drop.
function Early.Adopt(key, item)
    local id = ns.ItemIDOf(item)
    for _, d in ipairs(queue) do
        if d.provisional and not d.retired and d.itemID == id then
            d.provisional = nil
            d.key = key
            Remember(key, d)
            return d
        end
    end
    return nil
end

-- The group members shown while the roll waits for its first pick leave once the loot history names the players.
function Early.DropGuesses(d)
    local keep = {}
    for _, p in ipairs(d.list) do
        if p.guess then
            d.players[p.short] = nil
        else
            keep[#keep + 1] = p
        end
    end
    if #keep == #d.list then
        return
    end
    d.list = keep
    if current == d and RW.Win() then
        RW.ReleaseRollRows()
        for _, p in ipairs(d.list) do
            p.row = nil
        end
    end
end

-- Every change of a drop comes through here (loot history updates while rolling, and the final result).
local function Update(key, info, finished, demo)
    if not (demo or Enabled()) or type(info) ~= "table" then
        return
    end
    local item = info.itemHyperlink
    if not UsableName(item) or #item > 512 or not ns.ItemIDOf(item) then
        return
    end
    local d = known[key]
    if d == false or (d and d.done) then
        return
    end
    if not d and not demo then
        d = Early.Adopt(key, item)
    end
    if not d then
        if not demo and Skipped(item) then
            Remember(key, false)
            return
        end
        d = NewDrop(key, item, demo)
    end
    Merge(d, info, finished)
    Early.DropGuesses(d)
    if finished then
        AddResult(d)
    end
    if current == d then
        Present(d)
    elseif current then
        RenderRoll() -- the "+N" counter
        Follow.Later()
    else
        Advance()
    end
end

-- Plays a finished drop again from the start (a click on its chat line): a copy, so the board and the luck
-- numbers do not count it twice.
local function Replay(old)
    if old.replaying and not old.replaying.retired then
        return -- already on screen or waiting
    end
    replaySeq = replaySeq + 1
    local d = NewDrop("replay:" .. replaySeq, old.item, true)
    d.replay = true
    for _, o in ipairs(old.list) do
        local p = { full = o.full, short = o.short, order = o.order, class = o.class, isSelf = o.isSelf,
            st = o.st, roll = o.roll, tieRoll = o.tieRoll, out = o.out }
        d.players[p.short] = p
        d.list[#d.list + 1] = p
        if o == old.winner then
            d.winner = p
        end
    end
    d.done, d.allPassed = true, old.allPassed
    old.replaying = d
    if current then
        RenderRoll() -- the "+N" counter; it comes after the roll on screen
    else
        Advance()
    end
end

-- A plain click on an item link anywhere in chat: if one of our result lines named that item, its roll is played
-- again. The game still opens its item tooltip as usual (a hook, not a replacement).
local function OnItemRef(link, _, button)
    if type(link) ~= "string" or not link:find("^item:") or (button and button ~= "LeftButton") then
        return
    end
    if (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
        or (IsAltKeyDown and IsAltKeyDown()) then
        return -- linking, the dressing room and the like
    end
    if not Enabled() or not EnsureWindow() then
        return
    end
    for i = #history, 1, -1 do
        if ItemLinkBody(history[i].item) == link then
            Replay(history[i])
            return
        end
    end
end

if hooksecurefunc and SetItemRef then
    hooksecurefunc("SetItemRef", OnItemRef)
end

-- ===== events and commands =====
local function OnProgress(encounterID, lootListKey, info)
    local key = ns.DropKey(encounterID, lootListKey)
    if key then
        Update(key, info, false)
    end
end

local function OnFinished(info, encounterID, lootListKey)
    local key = ns.DropKey(encounterID, lootListKey)
    if not key then
        chatSeq = chatSeq + 1
        key = "chat:" .. chatSeq -- the chat fallback has no drop key
    end
    Update(key, info, true)
end

-- The game's own "Need Roll - 55 for [item] by X" lines (hidden in chat while the window is on). A second such
-- line for the same player and item is the extra roll after a tie; it is caught here too, in case the loot
-- history keeps only one number per player.
function Tie.FromChat(d, p, n)
    if not p.chatRoll then
        p.chatRoll = n
        return false
    end
    if p.tieRoll then
        return false
    end
    -- the history may already hold the extra roll as the player's number (even one already on screen): the first
    -- chat number is the real first roll, or the row would read "87 » 87"
    p.roll = p.chatRoll
    p.tieRoll = n
    return true
end

-- Chat lines can come before the loot history (handled a moment later) has put the player in the drop: their
-- numbers wait here, for a minute at most, and join the player when the drop names them (see Merge).
Tie.early = {} -- ["itemID:name"] = { at = time, numbers }
Tie.earlyCount = 0

function Tie.Keep(id, short, n)
    local now = GetTime()
    if Tie.earlyCount >= 100 then
        wipe(Tie.early)
        Tie.earlyCount = 0
    end
    local key = id .. ":" .. short
    local e = Tie.early[key]
    if not e or now - e.at > 60 then
        e = { at = now }
        Tie.early[key] = e
        Tie.earlyCount = Tie.earlyCount + 1
    end
    e[#e + 1] = n
end

-- True if this player already has a number that ties for the best place on `d` (so a second roll is a tie-break).
function Tie.CanTie(d, p)
    if p.tieRoll then
        return false
    end
    local myRoll = p.chatRoll or p.roll
    if not (myRoll and p.st and p.st.kind ~= "pass" and not p.out) then
        return false
    end
    local same = false
    for _, q in ipairs(d.list) do
        if q ~= p and q.st and q.st.kind ~= "pass" and not q.out then
            local qRoll = q.chatRoll or q.roll
            if q.st.rank < p.st.rank or (q.st.rank == p.st.rank and qRoll and qRoll > myRoll) then
                return false
            end
            if q.st.rank == p.st.rank and qRoll == myRoll then
                same = true
            end
        end
    end
    return same
end

function Tie.Join(d)
    local now = GetTime()
    for _, p in ipairs(d.list) do
        if not p.chatRoll then
            local key = tostring(d.itemID) .. ":" .. p.short
            local e = Tie.early[key]
            if e and #e > 0 then
                if now - e.at <= 60 then
                    Tie.FromChat(d, p, table.remove(e, 1))
                else
                    Tie.early[key] = nil
                    Tie.earlyCount = math.max(0, Tie.earlyCount - 1)
                end
            end
        end
    end
    for _, p in ipairs(d.list) do
        local key = tostring(d.itemID) .. ":" .. p.short
        local e = Tie.early[key]
        if e then
            if now - e.at <= 60 and #e > 0 and Tie.CanTie(d, p) then
                Tie.FromChat(d, p, table.remove(e, 1))
            end
            if #e == 0 or now - e.at > 60 then
                Tie.early[key] = nil
                Tie.earlyCount = math.max(0, Tie.earlyCount - 1)
            end
        end
    end
end

function Tie.OnChatLoot(msg)
    if not Enabled() or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then
        return
    end
    local r = ns.Parse(msg)
    if not (r and r.item and r.short and PlainNumber(r.roll) and (r.kind == "need" or r.kind == "greed")) then
        return
    end
    local id, short = ns.ItemIDOf(r.item), ShortName(r.short)
    if not id then
        return
    end
    local best, tieTarget
    for _, d in ipairs(queue) do
        local p = d.players[short]
        if p and d.itemID == id and not d.retired and not d.celebrated then
            if not p.chatRoll then
                best = best or d
                if d.item == r.item then
                    best = d
                    break
                end
            elseif not tieTarget and Tie.CanTie(d, p) then
                tieTarget = d
            end
        end
    end
    -- Two copies of one item: a number for the second copy must not pass for the tie-break of the first. The game
    -- rolls the tie only after everyone rolled, so the tie wins only when its drop is complete.
    local target = best
    if tieTarget and (not best or Follow.AllIn(tieTarget)) then
        target = tieTarget
    end
    if target then
        local p = target.players[short]
        if Tie.FromChat(target, p, r.roll) and current == target then
            Present(target)
        end
        return
    end
    Tie.Keep(id, short, r.roll)
end

-- A roll we may roll on opens the window at once, before anyone has chosen: the drop is shown from the roll's own
-- item link with the group waiting, and joined to the loot history's drop for the same item as soon as it reports.
function Early.OpenFromRoll(rollID, link)
    local key = "roll:" .. rollID
    if not Enabled() or known[key] ~= nil or Skipped(link) then
        return
    end
    local d = NewDrop(key, link)
    d.provisional = true
    for _, unit in ipairs(RW.GroupUnits()) do
        local full, name = ns.UnitFullName(unit)
        local okc, _, class = pcall(UnitClass, unit)
        if full and not d.players[name] and #d.list < MAX_ROLLERS then
            local p = { full = full, short = name, order = #d.list + 1, guess = true,
                class = okc and UsableName(class) and class or nil, isSelf = unit == "player" }
            d.players[name] = p
            d.list[#d.list + 1] = p
        end
    end
    MarkAway(d)
    if current then
        RenderRoll() -- the "+N" counter
    else
        Advance()
    end
end

-- START_LOOT_ROLL: the game's own countdown for an item we may roll on (rollTime in milliseconds).
local function OnStartRoll(rollID, rollTime)
    if not (PlainNumber(rollID) and PlainNumber(rollTime) and rollTime > 0 and GetLootRollItemLink) then
        return
    end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    local id = ok and UsableName(link) and ns.ItemIDOf(link)
    if not id then
        return
    end
    local now = GetTime()
    for k, t in pairs(rollTimers) do
        if t.endsAt < now then
            rollTimers[k] = nil
        end
    end
    local seconds = rollTime > 1000 and rollTime / 1000 or rollTime
    rollTimers[id] = { endsAt = now + seconds, duration = seconds }
    Early.OpenFromRoll(rollID, link)
end

-- The roll ended (CANCEL_LOOT_ROLL). A drop opened from it that the loot history never reported is given up after
-- a moment, so it cannot hold up the window.
local function OnRollGone(rollID)
    local d = PlainNumber(rollID) and known["roll:" .. rollID]
    if d and d.provisional then
        After(8, function()
            if d.provisional then
                Retire(d)
            end
        end)
    end
end

local function OnZone()
    CheckRun()
    if not current then
        Idle()
    end
end

local function SetEnabled(on)
    if on then
        OnZone()
    else
        -- the drop on screen goes last: retiring it moves on to the next one, which should be gone by then
        for i = #queue, 1, -1 do
            if queue[i] ~= current then
                Retire(queue[i])
            end
        end
        if current then
            Retire(current)
        end
        HideWindow(false)
    end
end

-- Brings the window up and keeps it up (the board between rolls): /wwt and the minimap button in a dungeon or raid.
local function Open()
    if not EnsureWindow() then
        return
    end
    userClosed, pinned = nil, true
    for _, d in ipairs(queue) do
        d.dismissed = false
    end
    if current then
        SetMode("roll")
        RenderRoll()
    else
        SetMode("board")
        RenderBoard()
    end
    ShowWindow()
end

-- /wwt window
local function Toggle()
    local win = EnsureWindow()
    if win and win:IsShown() and not win.placing then
        Close()
    else
        Open()
    end
end

local function ResetPos()
    local win = RW.Win()
    if win and win.moverOwned then
        ns.Print(L("mover_reset_ui"))
        return
    end
    RW.ClearPos()
    ns.Print(L("rw_pos_reset"))
end

-- Layout editors: show the window while they are open so it can be placed.
local function Preview(on)
    local win = EnsureWindow()
    if not win then
        return nil
    end
    if on then
        win.placing = true
        if not current then
            SetMode("board")
            RenderBoard()
        end
        ShowWindow()
    else
        win.placing = false
        if not current and not ShouldShowBoard() then
            HideWindow(false)
        end
    end
    return win
end

-- /wwt demo [quality] [win]: a made-up roll with you and four others, so the window can be seen (and placed) any
-- time. The quality (poor .. legendary, or 0 .. 5) picks the sample item; "win" lets you win it.
local function Demo(args)
    local DEMO_ITEMS = { -- [quality] = sample item
        [0] = "|cff9d9d9d|Hitem:4865::::::::::::::|h[Ruined Pelt]|h|r",
        [1] = "|cffffffff|Hitem:2589::::::::::::::|h[Linen Cloth]|h|r",
        [2] = "|cff1eff00|Hitem:10400::::::::::::::|h[Blackened Defias Leggings]|h|r",
        [3] = "|cff0070dd|Hitem:10399::::::::::::::|h[Blackened Defias Armor]|h|r",
        [4] = "|cffa335ee|Hitem:12640::::::::::::::|h[Lionheart Helm]|h|r",
        [5] = "|cffff8000|Hitem:19019::::::::::::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r",
    }
    DEMO_ITEMS.words = { poor = 0, grey = 0, gray = 0, common = 1, white = 1, uncommon = 2, green = 2, rare = 3,
        blue = 3, epic = 4, purple = 4, legendary = 5, orange = 5 }
    local quality, youWin = 4, false
    for word in tostring(args or ""):lower():gmatch("%S+") do
        if word == "win" then
            youWin = true
        elseif DEMO_ITEMS.words[word] or (tonumber(word) and DEMO_ITEMS[tonumber(word)]) then
            quality = DEMO_ITEMS.words[word] or tonumber(word)
        end
    end
    local item = DEMO_ITEMS[quality]
    if not EnsureWindow() then
        return
    end
    demoSeq = demoSeq + 1
    local key = "demo:" .. demoSeq
    local me, myClass = ns.L("sample_you"), "MAGE"
    if UnitName then
        local ok, n = pcall(UnitName, "player")
        if ok and UsableName(n) then
            me = n
        end
        local okc, _, c = pcall(UnitClass, "player")
        if okc and UsableName(c) then
            myClass = c
        end
    end
    local S = ROLL_STATE
    -- Three Need, two Greed (they drop out, so the game gives them no number), and the priest wins it on Need, so
    -- the ninja loot flag shows on plate. You greed, so your own class never adds a second ninja; with "win" you
    -- need and win it instead.
    local ninja = { "Seluna", "PRIEST", S.NeedMainSpec }
    local mine = { me, myClass, youWin and S.NeedMainSpec or S.Greed, true }
    local cast = {
        { "Brakk", "WARRIOR", S.NeedMainSpec }, mine, ninja,
        { "Rax", "ROGUE", S.Greed }, { "Thorgrim", "PALADIN", S.NeedMainSpec },
    }
    local best = youWin and mine or ninja
    local used = {}
    for _, c in ipairs(cast) do
        if c[3] == S.NeedMainSpec and c ~= best then
            local n
            repeat
                n = math.random(15, 90)
            until not used[n]
            used[n] = true
            c.roll = n
        end
    end
    local top = 0
    for n in pairs(used) do
        top = math.max(top, n)
    end
    best.roll = math.random(top + 1, 100) -- the ninja (or you, with "win") always wins the demo
    local function Info(chosen, rolled, finished)
        local list = {}
        for i, c in ipairs(cast) do
            list[i] = { playerName = c[1], playerClass = c[2], isSelf = c[4] == true,
                state = i <= chosen and c[3] or S.NoRoll, roll = rolled and c.roll or nil,
                isWinner = finished and c == best }
        end
        return { itemHyperlink = item, rollInfos = list }
    end
    userClosed = nil
    Update(key, Info(0), false, true)
    local d = known[key]
    if d then
        d.demo = true
        rollTimers[ns.ItemIDOf(item)] = { endsAt = GetTime() + 8, duration = 8 }
    end
    for step = 1, #cast do
        After(0.5 * step, function()
            Update(key, Info(step), false, true)
        end)
    end
    After(0.5 * #cast + 0.8, function()
        Update(key, Info(#cast, true, true), true, true)
    end)
end

-- ===== shared with the other files =====
ns.RollWindow = {
    OnProgress = OnProgress, OnFinished = OnFinished, OnStartRoll = OnStartRoll, OnRollGone = OnRollGone, OnZone = OnZone,
    OnChatLoot = Tie.OnChatLoot,
    SetEnabled = SetEnabled, Open = Open, Toggle = Toggle, ResetPos = ResetPos, Demo = Demo,
}
-- used by Movers.lua
ns.EnsureRollWindow, ns.RollWindowPreview, ns.PlaceRollWindow = EnsureWindow, Preview, RW.Place
ns.StoreRollWinPos, ns.ClearRollWinPos = RW.StorePos, RW.ClearPos
ns.ItemLabel = RW.ItemLabel -- used by LootFrames.lua
ns.ROLL_WINDOW_W = RW.DEFAULT_W
