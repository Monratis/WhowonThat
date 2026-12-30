-- Who Won That: the roll window: drop queue, roll resolution, ties and events.
-- Frame construction, animations and rendering live in src/RollWindowUI.lua (shared via ns.RW).
local _, ns = ...

local PlainString = ns.PlainString
local L = ns.L
local PlainNumber, ROLL_STATE, STATE_INFO = ns.PlainNumber, ns.ROLL_STATE, ns.STATE_INFO
local UsableName, RollFX = ns.UsableName, ns.RollFX
local RW = ns.RW
local After, Sound, ClassText, Play = RW.After, RW.Sound, RW.ClassText, RW.Play
local RenderRoll, RenderBoard, StartAnimating = RW.RenderRoll, RW.RenderBoard, RW.StartAnimating
local EnsureWindow, ShowWindow, HideWindow, SetMode = RW.EnsureWindow, RW.ShowWindow, RW.HideWindow, RW.SetMode
local FlashRow, Rarity = RW.FlashRow, RW.Rarity
local MUTED = RW.MUTED

local SPIN = 0.7            -- seconds a reel decelerates to its landing number
-- the final contender's solo suspense spin depends on the item (src/RollFX.lua)
local PHOTO_FINISH = 3      -- a win by this many points or less is called a photo finish
local REVEAL_GAP = 0.38     -- seconds between two numbers landing
local RAID_GAP = 0.18       -- 12+ numbers arriving together (rapid raid cascade)
local FAST_GAP = 0.22       -- cap when more drops are waiting in the queue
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
-- It lives in the run (ns.summaryRun.board), which is saved, so a /reload keeps the board.
local results = {}      -- finished wins for the board: { item, full, short, class, isSelf, kind, tag, roll }
local resultsRun        -- ns.summaryRun the results belong to
local rollTimers = {}   -- [itemID] = { endsAt, duration } from START_LOOT_ROLL (only items we may roll on)
local userClosed        -- run the player closed the window for: the board stays away until the next run
local pinned = false    -- opened with /wwt window: the board stays even outside an instance
local chatSeq, demoSeq, replaySeq = 0, 0, 0
local showToken = 0     -- the running show of every variant (/wwt demo); a new number stops it
local history = {}      -- finished drops the chat lines point to, oldest first

RW.queue = queue
RW.results = results
RW.rollTimers = rollTimers

local Advance, Idle, Retire
local Early = {}  -- a roll shown from its very start: the window opens at START_LOOT_ROLL, reels spin at once
local Follow = {} -- several rolls at once: the window shows the drops the game has already decided first
Follow.chosen = nil -- the drop the player clicked in the queue strip: it stays on screen until it is over
local Tie = {}    -- two best numbers alike: the game rolls again for those players, the window shows that extra roll
Tie.PAUSE = 0.4          -- seconds the tie is on screen before the game's extra roll starts spinning
Tie.SPIN = SPIN          -- the extra roll spins like any other number
Tie.ARROW = " \194\187"  -- " »" between the tied number and the extra roll (in every game font)
Tie.FROM_MAX = 2         -- earlier numbers shown left of the extra roll; a longer chain starts with ".."
RW.TieSpin = Tie.SPIN

-- Off as well while the player gave roll results to another addon's roll list (feature roll.window, Conflicts.lua).
local function Enabled()
    return ns.db ~= nil and ns.db.rollWindow ~= false and not ns.Conflicts.Yields("roll.window")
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
        results = run.board
        RW.results = results
        userClosed = nil
    elseif not run and resultsRun then
        -- the run ended with the group: later rolls (open world) must not land on its saved board
        resultsRun = nil
        results = {}
        RW.results = results
    end
end

-- One player, one key: WoW Forever characters carry a surname ("Monra Greytusk"), and names may carry "-Realm".
-- The first word is the key that joins the group, the rolls and the wins of one player; the whole name
-- (p.full) is what is shown.
local function ShortName(full)
    local name = ns.ShortName(full)
    return name:match("^(%S+)") or name
end

local function Close()
    local win = RW.Win()
    userClosed = RunKey()
    showToken = showToken + 1
    pinned = false
    for _, d in ipairs(queue) do
        d.dismissed = true -- the rolls already running stay away; the next new roll opens the window again
    end
    if win then
        win.placing = false
    end
    if RW.StopBanners then
        RW.StopBanners()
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
    -- the same number: the game's extra rolls decide, each one once both have landed on screen (an extra roll can
    -- tie again, then the next one decides)
    for i = 1, math.min(a.tieShown or 0, b.tieShown or 0) do
        if a.tieRolls[i] ~= b.tieRolls[i] then
            return a.tieRolls[i] > b.tieRolls[i]
        end
    end
    return a.order < b.order
end

-- A player whose landed number shares the best place with someone else's (the game then rolls again for them),
-- or who already got that extra roll.
function Tie.Tied(d, p)
    if not (p.shown and Rolls(p)) then
        return false
    end
    if p.tieRolls then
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

-- When the player's next extra roll starts spinning, or nil if none is still to land.
function Tie.Next(p)
    return p.tieAt and p.tieAt[(p.tieShown or 0) + 1]
end

-- An extra roll is still to land (or still spinning).
function Tie.Pending(d)
    for _, p in ipairs(d.list) do
        if Tie.Next(p) then
            return true
        end
    end
    return false
end

-- Every number of a player, first roll and extra rolls: "55 » 40 » 91".
function Tie.Text(p)
    local text = tostring(p.roll)
    for _, n in ipairs(p.tieRolls or {}) do
        text = text .. Tie.ARROW .. " " .. n
    end
    return text
end

-- What a tied row shows at `now`: the earlier numbers left of the number box ("55 »", or nil without an extra
-- roll), and the extra roll in the box (nil while it spins). The next extra roll takes the box once it spins.
function Tie.View(p, now)
    local shown = p.tieShown or 0
    local level = shown
    local nextAt = Tie.Next(p)
    if nextAt and (shown == 0 or now >= nextAt) then
        level = shown + 1
    end
    if level == 0 then
        return nil, nil
    end
    local parts = { p.roll }
    for i = 1, level - 1 do
        parts[#parts + 1] = p.tieRolls[i]
    end
    local first = math.max(1, #parts - Tie.FROM_MAX + 1)
    local from = first > 1 and ".." .. Tie.ARROW or ""
    for i = first, #parts do
        from = from .. (from == "" and "" or " ") .. parts[i] .. Tie.ARROW
    end
    return from, level <= shown and p.tieRolls[level] or nil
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

RW.Enabled = Enabled
RW.CheckRun = CheckRun
RW.ShortName = ShortName
RW.OnClose = Close
RW.PickDrop = function(d) Follow.Pick(d) end
RW.Rolls = Rolls
RW.Better = Better
RW.Leader = Leader
RW.DisplayOrder = DisplayOrder
RW.IdleSpin = Early.IdleSpin
RW.TieTied = Tie.Tied
RW.TiePending = Tie.Pending
RW.TieNext = Tie.Next
RW.TieView = Tie.View

-- ===== the flow of one drop =====
local function ItemLinkBody(link)
    return type(link) == "string" and link:match("|H(item:[^|]+)|h") or nil
end

-- One short line in your own chat: the item, who won it and with which roll. Written once the winner is shown in
-- the window, so the chat never gives the result away before the numbers land.
local function ChatLine(d)
    local chat = ns.OpenChat()
    if d.replay or not (ns.db and ns.db.chatLine ~= false) or not chat then
        return
    end
    local w = d.winner
    local text
    if d.master then
        local by = ns.MasterLoot.Link()
        text = w.isSelf and L("chat_ml_you", d.item, by)
            or L("chat_ml", d.item, ClassText(ns.DisplayName(w.full), w.class), by)
        if w.roll then
            text = text .. " " .. MUTED .. "(/roll " .. w.roll .. ")|r"
        end
    elseif d.allPassed or not w then
        text = L("chat_passed", d.item)
    else
        text = w.isSelf and L("chat_you_won", d.item) or L("chat_won", d.item, ClassText(ns.DisplayName(w.full), w.class))
        if w.st and w.roll then
            local kind = w.st.kind == "greed" and L("chat_greed") or (w.st.tag and L("chat_need_os") or L("chat_need"))
            text = text .. " " .. MUTED .. "(" .. kind .. " " .. Tie.Text(w) .. ")|r"
        end
    end
    ns.Emit(chat, ns.CODES.brand .. "WWT|r " .. text, "SYSTEM")
    if #history >= MAX_HISTORY then
        table.remove(history, 1)
    end
    history[#history + 1] = d
end

local function Celebrate(d)
    if d.retired then
        return
    end
    if d ~= current then
        d.celebrateAt = nil -- the player switched to another item: the result plays in full once this one is back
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
            if p.row and p.row:IsShown() then
                if tier.power > 0 then
                    FlashRow(p.row, look.fr, look.fg, look.fb)
                end
                Play(p.row.crownPop)
                if tier.sweep then
                    p.row.sweepStart = d.celebratedAt + 0.1
                end
            end
            if look.price and look.band >= 1 then
                d.countAt = d.celebratedAt + 0.3
            end
            if tier.edge then
                Rarity.EdgeOn(d)
            end
            StartAnimating()
            Rarity.ResultSound(d)
        end
    end
    if p and p.isSelf and not d.allPassed and not d.replay and not d.master and ns.LootFrames then
        ns.LootFrames.Toast(d.item, look, p.st, p.roll)
    end
    Follow.Hold(d)
end

-- How long a result stays on screen before the window moves on.
local function HoldTime(d)
    local fade = FadeAfter()
    local hold = fade > 0 and fade or HOLD_NO_FADE
    if #queue > 1 then
        hold = math.min(hold, HOLD_BUSY)
    end
    return hold + d.look.tier.hold
end

-- The result stays a while, then the drop leaves. A drop the player switched away from in the meantime stays in
-- the queue and gets its full time again when it is back on screen (see Advance).
function Follow.Hold(d)
    After(HoldTime(d), function()
        if d.retired then
            return
        end
        if d == current then
            Retire(d)
        else
            d.heldAway = true
        end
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
    local chosen = Follow.chosen
    if chosen and not chosen.retired then
        return chosen
    end
    Follow.chosen = nil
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
    if not d or d.done or d == Follow.chosen or Spinning(d) then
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

-- A click on an item in the queue strip: that roll takes the window at once (a number still spinning on the one
-- it leaves keeps landing in the background and shows when that one comes back) and stays until it is over.
function Follow.Pick(d)
    if not d or d.retired or d == current then
        return
    end
    Follow.chosen = d
    d.dismissed = false
    if current then
        Follow.Leave(current)
    end
    Advance()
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

-- The game has decided: so every number lands at once and only the
-- finale plays. Landings already scheduled find the drop settled and add nothing.
local function SettleNow(d)
    if d.instant then
        return
    end
    d.instant = true
    local now = GetTime()
    for _, p in ipairs(d.list) do
        if Rolls(p) then
            p.revealAt = p.revealAt or now
            p.shown = true
            p.suspense = nil
        end
        if p.tieRolls then
            p.tieShown = #p.tieRolls
        end
    end
    d.lastLanding, d.nextLand = now, now
    d.leader = Leader(d)
    if d.suspenseOn then
        Rarity.SuspenseOn(d, false)
    end
end

local function Settle(d, p)
    if d.retired or d.instant then
        return
    end
    p.shown = true
    local leader = Leader(d)
    local before = d.leader
    local newLeader = leader == p and before ~= nil and before ~= p
    local firstLeader = leader == p and before == nil and Rolls(p)
    d.leader = leader
    local win = RW.Win()
    if d == current and win and p.row then
        p.row.fillFrom = p.row.fillW
        if Rolls(p) then
            p.row.fxStart = GetTime()
        end
    end
    local redrawn = false
    if p.suspense then
        redrawn = d.suspenseOn and d.look and d.look.tier.dim and d == current
        Rarity.SuspenseOn(d, false)
    end
    if d == current and win then
        if not redrawn then
            RenderRoll()
        end
        if p.row and p.row:IsShown() then
            Play(p.row.numPop)
            if Rolls(p) then
                p.row.fxStart = p.row.fxStart or GetTime()
                StartAnimating()
            end
            if newLeader then
                FlashRow(p.row, 1, 1, 1) -- overtaken: the new leader lights up
            elseif firstLeader then
                FlashRow(p.row) -- first number on the board sets the bar to beat
            end
        end
        if newLeader and before.isSelf and before.row and before.row:IsShown() then
            FlashRow(before.row, 1, 0.2, 0.15) -- you lost the lead: your row flashes red
        end
        if #d.list <= 10 then
            Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        end
        Follow.Switch()
    end
end

-- True when `p` is genuinely still in the race against other contenders (not an uncontested solo roll, not an
-- off-spec Need behind a main-spec Need, and visible in the window when a raid caps rows).
local function CanSuspense(d, p)
    local sameRank, sameOrBetter, bestOtherRank = 0, 0, math.huge
    for _, q in ipairs(d.list) do
        if Rolls(q) and q ~= p then
            if q.st.rank < bestOtherRank then
                bestOtherRank = q.st.rank
            end
            if q.st.rank == p.st.rank then
                sameRank = sameRank + 1
            end
            if q.st.rank <= p.st.rank then
                sameOrBetter = sameOrBetter + 1
            end
        end
    end
    return sameRank > 0 and p.st.rank <= bestOtherRank and (sameOrBetter < 12 or p.isSelf)
end

-- Numbers that arrived since the last call start spinning immediately and land in a shuffled order (never sorted
-- weakest-to-winner, so the winner can land early, mid-way, or steal the lead last). Off-spec rolls behind
-- main-spec rolls land earlier so any final suspense belongs to the real showdown.
local function ScheduleReveals(d)
    if d.instant then -- a number that arrives after the result is shown at once
        for _, p in ipairs(d.list) do
            if Rolls(p) and not p.shown then
                p.revealAt, p.shown = GetTime(), true
            end
        end
        d.leader = Leader(d)
        return
    end
    local fresh = {}
    for _, p in ipairs(d.list) do
        if Rolls(p) and not p.revealAt then
            fresh[#fresh + 1] = p
        end
    end
    if #fresh == 0 then
        return
    end
    if #fresh > 1 then
        for i = #fresh, 2, -1 do
            local j = math.random(i)
            fresh[i], fresh[j] = fresh[j], fresh[i]
        end
        local order = {}
        for i, p in ipairs(fresh) do
            order[p] = i
        end
        table.sort(fresh, function(a, b)
            if a.st.rank ~= b.st.rank then
                return a.st.rank > b.st.rank
            end
            return order[a] < order[b]
        end)
    end
    local gap = #fresh >= 12 and RAID_GAP or REVEAL_GAP
    if #queue > 2 then
        gap = math.min(gap, FAST_GAP)
    end
    local now = GetTime()
    local allIn = Follow.AllIn(d)
    for i, p in ipairs(fresh) do
        p.revealAt = now
        local prev = d.nextLand or 0
        p.suspense = allIn and i == #fresh and #queue <= 2 and CanSuspense(d, p)
        local lockAt, landAt
        if p.suspense then
            lockAt = math.max(now, prev) -- solo suspense starts right as the previous reel lands
            landAt = lockAt + d.look.tier.spin
        else
            landAt = math.max(now + SPIN, prev + gap)
            lockAt = math.max(now, landAt - SPIN)
        end
        p.lockAt = lockAt
        p.landAt = landAt
        p.spin = math.max(0.1, landAt - lockAt)
        d.nextLand = landAt
        d.lastLanding = math.max(d.lastLanding or 0, landAt)
        After(landAt - now, function()
            Settle(d, p)
        end)
    end
end

-- Extra roll number `level` lands: the tie is settled on screen (or ties again, and the next one spins).
function Tie.Settle(d, p, level)
    if d.retired or d.instant then
        return
    end
    p.tieShown = math.max(p.tieShown or 0, level)
    d.leader = Leader(d)
    local win = RW.Win()
    if d == current and win then
        RenderRoll()
        if p.row and p.row:IsShown() then
            Play(p.row.numPop)
            if d.leader == p then
                p.row.fxStart = GetTime()
                StartAnimating()
                FlashRow(p.row, 1, 1, 1)
            end
        end
        Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    end
end

-- Extra rolls that arrived since the last call: once every number of the drop has landed and the tie has been
-- on screen a moment, they spin one after another; a tie again in the extra rolls waits for the round before it.
function Tie.Schedule(d)
    if d.instant then -- an extra roll that arrives after the result is shown at once
        for _, p in ipairs(d.list) do
            if p.tieRolls then
                p.tieShown = #p.tieRolls
            end
        end
        return
    end
    local now = GetTime()
    d.tieRoundEnd = d.tieRoundEnd or {}
    local level = 1
    while true do
        local any = false
        for _, p in ipairs(d.list) do
            p.tieAt = p.tieAt or {}
            if p.tieRolls and p.tieRolls[level] and p.revealAt and not p.tieAt[level] then
                any = true
                d.tieBase = d.tieBase or d.lastLanding or 0 -- the first numbers' landing, before any extra roll
                local after = level == 1 and d.tieBase or (d.tieRoundEnd[level - 1] or 0)
                local t = math.max(now, after + Tie.PAUSE, d.nextTie or 0)
                p.tieAt[level] = t
                d.nextTie = t + REVEAL_GAP
                d.tieRoundEnd[level] = math.max(d.tieRoundEnd[level] or 0, t + Tie.SPIN)
                d.lastLanding = math.max(d.lastLanding or 0, t + Tie.SPIN)
                local landed = level
                After(t - now, function()
                    if d == current and not d.retired and not d.instant then
                        RenderRoll() -- the number before it moves left of the box ("55 » 40 »")
                        StartAnimating()
                    end
                end)
                After(t + Tie.SPIN - now, function()
                    Tie.Settle(d, p, landed)
                end)
            elseif p.tieRolls and p.tieRolls[level] then
                any = true
            end
        end
        if not any then
            break
        end
        level = level + 1
    end
    if d == current and Tie.Pending(d) then
        StartAnimating()
    end
end

local function Present(d)
    -- demos (/wwt demo) and replays from the chat line exist to be watched: they always keep their reels
    if d.done and not d.demo and not d.replay then
        SettleNow(d)
    end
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
    if d.heldAway then
        d.heldAway = nil
        Follow.Hold(d)
    end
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

local function AddResult(d, noRender)
    local p = d.winner
    if d.demo then
        return
    end
    CheckRun()
    if d.allPassed or not p then
        return
    end
    if #results >= MAX_RESULTS then
        table.remove(results, 1)
    end
    results[#results + 1] = { item = d.item, full = p.full, short = p.short, class = p.class, isSelf = p.isSelf,
        kind = p.st and p.st.kind, tag = p.st and p.st.tag, roll = p.roll }
    if not noRender and RW.Mode() == "board" and not current then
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
    local d = { key = key, item = item, itemID = ns.ItemIDOf(item), players = {}, list = {}, demo = demo,
        seenAt = GetTime() }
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
    local changed = {}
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
                        p.histRoll = roll
                    else
                        changed[#changed + 1] = { p = p, roll = roll }
                    end
                end
                if r.isWinner == true then
                    d.winner = p
                end
            end
        end
    end
    -- A new number for a player who already has one: weighed only once every first number of this update is in,
    -- so the order of the players in the update cannot hide the tie it breaks.
    for _, c in ipairs(changed) do
        Tie.FromHistory(d, c.p, c.roll)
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
    -- with the window switched off the result line still works on its own
    local chatOnly = not demo and finished and ns.db ~= nil and ns.db.rollWindow == false
        and ns.db.chatLine ~= false and not ns.Conflicts.Yields("roll.window")
    if not (demo or chatOnly or Enabled()) or type(info) ~= "table" then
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
    if chatOnly then
        Remember(key, false)
        if not Skipped(item) then
            d = { key = key, item = item, itemID = ns.ItemIDOf(item), players = {}, list = {}, seenAt = GetTime() }
            Merge(d, info, true)
            ChatLine(d)
        end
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
        if not demo then
            showToken = showToken + 1 -- a real roll: the show makes room
        end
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

-- Master Loot: an item the master looter took or handed to someone ("X receives loot" in chat). Nobody rolled, so
-- the window shows it at once with who got it; the board counts it like a win. An item the loot history already
-- showed as a roll for the same player is not shown twice.
local MASTER_ST = { kind = "master", rank = 0 }
local MASTER_SAME = 120 -- seconds within which a loot history drop of the same item and player is the same item

local function ShownAsRoll(itemID, short)
    local now = GetTime()
    local function Same(d)
        return not d.master and d.itemID == itemID and d.winner and d.winner.short == short
            and now - (d.seenAt or now) <= MASTER_SAME
    end
    for _, d in ipairs(queue) do
        if Same(d) then
            return true
        end
    end
    for _, d in ipairs(history) do
        if Same(d) then
            return true
        end
    end
    return false
end

local masterSeq = 0
local ROLL_ST = { kind = "roll", rank = 1 } -- a /roll for an item the master looter put up
local masterActive -- the item put up last: the /rolls that come in are for it

-- An item put up for /roll that the master looter has not handed out yet.
local function OpenMasterRoll(itemID)
    for _, d in ipairs(queue) do
        if d.mlRoll and not d.done and not d.retired and d.itemID == itemID then
            return d
        end
    end
    return nil
end

-- The master looter (or the leader) put an item up in chat: the window shows it at once and the /rolls land on it.
-- `high`: the top of the roll range the message asked for ("/roll 10"), or nil for the range of the first /roll.
local function MasterAnnounce(item, high)
    if not Enabled() or not UsableName(item) or #item > 512 or not ns.ItemIDOf(item) or Skipped(item) then
        return
    end
    local d = OpenMasterRoll(ns.ItemIDOf(item))
    if not d then
        masterSeq = masterSeq + 1
        d = NewDrop("masterroll:" .. masterSeq, item)
        d.master, d.mlRoll = true, true
    end
    if high then
        d.rollLow, d.rollHigh, d.rangeNamed = 1, high, true
    end
    masterActive = d
    d.dismissed = false
    if current ~= d then
        Follow.Pick(d) -- what the group rolls on right now takes the window
    end
end

local MasterRoll

-- A /roll in another range than the item's, when the message named none: kept aside. The range most players roll in
-- wins, so one joke "/roll 1000" before everyone's "/roll" cannot shut the real rolls out (in a raid someone will).
local function MasterOtherRange(d, full, class, isSelf, roll, low, high)
    local key = low .. "-" .. high
    d.otherRolls = d.otherRolls or {}
    local list = d.otherRolls[key]
    if not list then
        list = {}
        d.otherRolls[key] = list
    end
    local short = ShortName(full)
    for _, r in ipairs(list) do
        if r.short == short then
            return -- the first roll of each player counts
        end
    end
    if #list >= MAX_ROLLERS then
        return
    end
    list[#list + 1] = { full = full, short = short, class = class, isSelf = isSelf, roll = roll }
    if #list <= #d.list then
        return
    end
    -- this range has more players now: it becomes the item's, the rolls so far go aside
    local old = {}
    for _, p in ipairs(d.list) do
        old[#old + 1] = { full = p.full, short = p.short, class = p.class, isSelf = p.isSelf, roll = p.roll }
    end
    d.otherRolls[d.rollLow .. "-" .. d.rollHigh] = old
    d.otherRolls[key] = nil
    d.players, d.list = {}, {}
    d.rollLow, d.rollHigh = low, high
    for _, r in ipairs(list) do
        MasterRoll(r.full, r.class, r.isSelf, r.roll, low, high)
    end
end

-- A /roll of a group member while an item is up: the first one of each player counts, in the range the item asks
-- for (the one the message named, else the one most players roll in: usually 1-100, sometimes "/roll 10").
function MasterRoll(full, class, isSelf, roll, low, high)
    local d = masterActive
    if not d or d.done or d.retired or not UsableName(full) or not PlainNumber(roll) then
        return
    end
    if not d.rollHigh then
        d.rollLow, d.rollHigh = low, high
    elseif low ~= d.rollLow or high ~= d.rollHigh then
        if not d.rangeNamed then
            MasterOtherRange(d, full, class, isSelf, roll, low, high)
        end
        return -- a roll for something else
    end
    local short = ShortName(full)
    local p = d.players[short]
    if p and p.roll then
        return
    end
    if not p then
        if #d.list >= MAX_ROLLERS then
            return
        end
        p = { full = full, short = short, order = #d.list + 1 }
        d.players[short] = p
        d.list[#d.list + 1] = p
    end
    p.class, p.isSelf, p.st, p.roll, p.rollTop = class, isSelf == true, ROLL_ST, roll, high
    if current == d then
        Present(d)
    elseif current then
        RenderRoll() -- the queue strip's count
    end
end

-- The dice in the window: rolls for you in the item's range, once.
local function RollForMaster(d)
    if not d.mlRoll or d.done or d.iRolled or not RandomRoll then
        return
    end
    d.iRolled = true
    pcall(RandomRoll, d.rollLow or 1, d.rollHigh or 100)
end
RW.RollForMaster = RollForMaster

local function MasterLooted(item, full, class, isSelf)
    if not Enabled() or not UsableName(item) or not ns.ItemIDOf(item) or not UsableName(full) or Skipped(item) then
        return false
    end
    local short = ShortName(full)
    if ShownAsRoll(ns.ItemIDOf(item), short) then
        return false
    end
    -- the item was put up for /roll: the one who got it wins that roll
    local open = OpenMasterRoll(ns.ItemIDOf(item))
    if open then
        local p = open.players[short]
        if not p then
            p = { full = full, short = short, class = class, isSelf = isSelf == true, order = #open.list + 1,
                st = MASTER_ST }
            open.players[short] = p
            open.list[#open.list + 1] = p
        end
        open.winner, open.done = p, true
        if masterActive == open then
            masterActive = nil
        end
        AddResult(open)
        if current == open then
            Present(open)
        elseif current then
            RenderRoll()
            Follow.Later()
        else
            Advance()
        end
        return true
    end
    masterSeq = masterSeq + 1
    local d = NewDrop("master:" .. masterSeq, item)
    local p = { full = full, short = short, class = class, isSelf = isSelf == true, order = 1, st = MASTER_ST }
    d.players[short], d.list[1] = p, p
    d.master, d.done, d.winner = true, true, p
    AddResult(d)
    if current then
        RenderRoll() -- the "+N" counter and the queue strip
        Follow.Later()
    else
        Advance()
    end
    return true
end

-- Alone in a dungeon or raid (src/Drops.lua): an item went to your bags without a roll. There is nothing to watch, so
-- the board lists it and the loot message says what it is worth.
local function SoloLooted(item, full, class)
    if not Enabled() or Skipped(item) then
        return
    end
    AddResult({ item = item, winner = { full = full, short = ShortName(full), class = class, isSelf = true } }, true)
    if not current then
        Idle()
    end
    if ns.LootFrames then
        ns.LootFrames.Looted(item)
    end
end

-- Plays a finished drop again from the start (a click on its chat line): a copy, so the board does not count it
-- twice.
local function Replay(old)
    if old.replaying and not old.replaying.retired then
        return -- already on screen or waiting
    end
    replaySeq = replaySeq + 1
    local d = NewDrop("replay:" .. replaySeq, old.item, true)
    d.replay = true
    for _, o in ipairs(old.list) do
        local p = { full = o.full, short = o.short, order = o.order, class = o.class, isSelf = o.isSelf,
            st = o.st, roll = o.roll, rollTop = o.rollTop, tieRolls = o.tieRolls, out = o.out }
        d.players[p.short] = p
        d.list[#d.list + 1] = p
        if o == old.winner then
            d.winner = p
        end
    end
    d.done, d.allPassed, d.master = true, old.allPassed, old.master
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

-- The numbers of a player as far as they are known: the chat's when it has seen more (it sees an extra roll equal
-- to the number before it, which the loot history cannot show), else the loot history's.
function Tie.Chain(p)
    local chain = { p.roll }
    for _, n in ipairs(p.tieRolls or {}) do
        chain[#chain + 1] = n
    end
    if p.chatRolls and #p.chatRolls >= #chain then
        return p.chatRolls
    end
    return chain
end

-- The loot history changed the number of a player. The game rolls again only for the players tied for the best
-- place, so only then is it an extra roll; otherwise the history corrected a number that is not on screen yet
-- (one already shown stays, a TIE badge on a player who never tied was worse).
function Tie.FromHistory(d, p, roll)
    -- only a change counts: after the chat has caught an extra roll, the history still reports its older number
    if roll == p.histRoll then
        return
    end
    p.histRoll = roll
    local chain = Tie.Chain(p)
    if roll == chain[#chain] then
        return
    end
    if Tie.CanTie(d, p) then
        p.tieRolls = p.tieRolls or {}
        p.tieRolls[#p.tieRolls + 1] = roll
    elseif not p.tieRolls and not p.shown and not p.revealAt then
        p.roll = roll
    end
end

-- The game's own "Need Roll - 55 for [item] by X" lines (hidden in chat while the window is on). Further such
-- lines for the same player and item are the extra rolls after a tie; they are caught here too, in case the loot
-- history keeps only one number per player. Returns true when the player got a new extra roll.
function Tie.FromChat(d, p, n)
    if not p.chatRolls then
        p.chatRolls = { n }
        return false
    end
    p.chatRolls[#p.chatRolls + 1] = n
    local known = p.tieRolls and #p.tieRolls or 0
    if #p.chatRolls - 1 <= known then
        return false
    end
    -- the chat saw every line: its first number is the real first roll (the history may already hold the extra
    -- roll as the player's number, even one on screen, or the row would read "87 » 87")
    p.roll = p.chatRolls[1]
    p.tieRolls = p.tieRolls or {}
    for i = 2, #p.chatRolls do
        p.tieRolls[i - 1] = p.chatRolls[i]
    end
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

-- True if this player's latest number ties for the best place on `d` (so a next number is a tie-break). Two
-- players are compared number by number, as far as both are known: a player whose extra roll has not come yet
-- still counts as tied.
function Tie.CanTie(d, p)
    local mine = Tie.Chain(p)
    if not (#mine > 0 and p.st and p.st.kind ~= "pass" and not p.out) then
        return false
    end
    local same = false
    for _, q in ipairs(d.list) do
        if q ~= p and q.st and q.st.kind ~= "pass" and not q.out then
            if q.st.rank < p.st.rank then
                return false
            end
            local theirs = Tie.Chain(q)
            if q.st.rank == p.st.rank and #theirs > 0 then
                local diff = 0
                for i = 1, math.min(#mine, #theirs) do
                    if mine[i] ~= theirs[i] then
                        diff = theirs[i] > mine[i] and 1 or -1
                        break
                    end
                end
                if diff > 0 then
                    return false
                elseif diff == 0 then
                    same = true
                end
            end
        end
    end
    return same
end

function Tie.Join(d)
    local now = GetTime()
    for _, p in ipairs(d.list) do
        if not p.chatRolls then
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
    if not Enabled() or not PlainString(msg) then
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
            if not p.chatRolls then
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
    if current and current.dismissed then
        Follow.Pick(d) -- the window was closed on the last one: a new roll brings it back
    elseif current then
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
        if RW.StopBanners then
            RW.StopBanners()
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

-- /wwt demo [quality] [win] [100] [fail] [tie] [pass] [ml]: a made-up roll with you and four others, so the window can be seen (and placed) any
-- time. The quality (poor .. legendary, or 0 .. 5) picks the sample item; "win" lets you win it,
-- "100" makes the winning number 100, "fail" has somebody roll a 1 (twice: two of them), "tie" makes two best numbers alike, "pass" has everyone pass, "ml" is a
-- Master Loot /roll.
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
    local quality, youWin, hundred, tie, passed, master = 4, false, 0, false, false, false
    local fail = 0
    for word in tostring(args or ""):lower():gmatch("%S+") do
        if word == "win" then
            youWin = true
        elseif word == "100" then
            hundred = math.min(hundred + 1, 4)
        elseif word == "fail" then
            fail = math.min(fail + 1, 2)
        elseif word == "tie" then
            tie = true
        elseif word == "pass" then
            passed = true
        elseif word == "ml" then
            master = true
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
    best.roll = hundred > 0 and 100 or math.random(top + 1, 100) -- the ninja (or you, with "win") always wins
    if tie then
        best.roll = math.max(best.roll, top + 1)
    end
    -- "tie", or "100" said more than once: that many share the best number and go to extra rolls
    local level = { best }
    for _, i in ipairs({ 1, 5, 4 }) do
        if #level < math.max(hundred, tie and 2 or 1) and cast[i] ~= best then
            level[#level + 1] = cast[i]
            cast[i][3], cast[i].roll = S.NeedMainSpec, best.roll
        end
    end
    local ones = 0
    for _, i in ipairs({ 5, 1, 4, 2, 3 }) do
        local c = cast[i]
        if ones < fail and c ~= best and c.roll ~= best.roll then
            c[3], c.roll, ones = S.NeedMainSpec, 1, ones + 1
        end
    end
    if passed then
        for _, c in ipairs(cast) do
            c[3], c.roll = S.Pass, nil
        end
        best = nil
    end
    local function Info(chosen, rolled, finished)
        local list = {}
        for i, c in ipairs(cast) do
            list[i] = { playerName = c[1], playerClass = c[2], isSelf = c[4] == true,
                state = i <= chosen and c[3] or S.NoRoll, roll = rolled and c.roll or nil,
                isWinner = finished and c == best }
        end
        return { itemHyperlink = item, rollInfos = list, allPassed = finished and passed }
    end
    userClosed = nil
    if master then
        -- an item the master looter put up: the group's /roll numbers come in one by one
        local d = NewDrop(key, item, true)
        d.master, d.mlRoll, d.rollLow, d.rollHigh, d.rangeNamed = true, true, 1, 100, true
        if current then
            RenderRoll()
        else
            Advance()
        end
        for i, c in ipairs(cast) do
            After(0.5 * i, function()
                if d.retired then
                    return
                end
                local roll = c.roll or math.random(1, 14)
                local p = { full = c[1], short = ShortName(c[1]), order = i, class = c[2], isSelf = c[4] == true,
                    st = ROLL_ST, roll = roll, rollTop = 100 }
                d.players[p.short], d.list[i] = p, p
                if c == best then
                    d.winner = p
                end
                if current == d then
                    Present(d)
                end
            end)
        end
        After(0.5 * #cast + 1.8, function()
            if not d.retired then
                d.done = true
                if current == d then
                    Present(d)
                end
            end
        end)
        return
    end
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
        local drop = known[key]
        if #level > 1 and drop then -- the extra rolls of the tied players: the winner's is the highest
            for i, c in ipairs(level) do
                local p = drop.players[ShortName(c[1])]
                if p then
                    p.tieRolls = { i == 1 and 80 or 40 - i * 8 }
                end
            end
        end
        Update(key, Info(#cast, true, true), true, true)
    end)
end

-- /wwt demo without words (and /wwt test): every variant of the roll window, one after the other. Each entry:
-- the demo words (several: items rolled at the same time) and the seconds it has the screen.
local SHOW = {
    { { "poor" }, 9 }, { { "common" }, 9 }, { { "uncommon" }, 10 }, { { "rare" }, 11 }, { { "epic win" }, 12 },
    { { "legendary" }, 15 }, { { "rare 100" }, 12 }, { { "epic 100 tie" }, 14 }, { { "rare fail" }, 12 }, { { "rare fail fail" }, 12 }, { { "epic 100 tie fail fail" }, 14 },
    { { "uncommon pass" }, 8 },
    { { "rare ml" }, 10 }, { { "epic win", "rare", "uncommon" }, 24 },
}

-- Plays the whole show; returns the seconds it takes.
local function Show()
    showToken = showToken + 1
    local token = showToken
    local at = 0
    for i, step in ipairs(SHOW) do
        local function Play()
            if token ~= showToken then
                return
            end
            local old = {}
            for _, d in ipairs(queue) do
                if d.demo then
                    old[#old + 1] = d
                end
            end
            for n, words in ipairs(step[1]) do
                ns.Print(L("demo_step", i, #SHOW, "/wwt demo " .. words))
                Demo(words)
                if n == 1 then
                    for _, d in ipairs(old) do
                        Retire(d)
                    end
                end
            end
        end
        if at == 0 then
            Play()
        else
            After(at, Play)
        end
        at = at + step[2]
    end
    return at
end

-- one sample roll asked for by itself ends a running show
local function OneDemo(args)
    showToken = showToken + 1
    Demo(args)
end

-- A price from the group arrived: windows that are already open were drawn with the old one, so draw them again.
local function OnPricesChanged()
    if not RW.Win() then
        return
    end
    if RW.Mode() == "roll" and current then
        RenderRoll()
    elseif RW.Mode() == "board" then
        RenderBoard()
    end
end

-- ===== shared with the other files =====
ns.RollWindow = {
    OnPricesChanged = OnPricesChanged,
    OnProgress = OnProgress, OnFinished = OnFinished, OnStartRoll = OnStartRoll, OnRollGone = OnRollGone, OnZone = OnZone,
    OnChatLoot = Tie.OnChatLoot, Skipped = Skipped,
    SoloLooted = SoloLooted, MasterLooted = MasterLooted, MasterAnnounce = MasterAnnounce, MasterRoll = MasterRoll,
    SetEnabled = SetEnabled, Open = Open, Toggle = Toggle, ResetPos = ResetPos, Demo = OneDemo, Show = Show,
    StopBanners = RW.StopBanners,
}
-- used by Movers.lua
ns.EnsureRollWindow, ns.RollWindowPreview, ns.PlaceRollWindow = EnsureWindow, Preview, RW.Place
ns.StoreRollWinPos, ns.ClearRollWinPos = RW.StorePos, RW.ClearPos
ns.ItemLabel = RW.ItemLabel -- used by LootFrames.lua
ns.ROLL_WINDOW_W = RW.DEFAULT_W
