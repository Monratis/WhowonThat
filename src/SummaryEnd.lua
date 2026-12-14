-- Who Won That: dungeon loot summary: end-of-dungeon detection and the Summary table other files use.
local _, ns = ...

local IsSecret = ns.IsSecret
local DungeonBook, RunLog = ns.DungeonBook, ns.RunLog
local AddRosterName, HAS_HISTORY, InstanceRunInfo, NewRun = ns.AddRosterName, ns.HAS_HISTORY, ns.InstanceRunInfo, ns.NewRun
local PlainNumber, RecordWin, RefreshSummaryWindow, ShowSummarySoon = ns.PlainNumber, ns.RecordWin, ns.RefreshSummaryWindow, ns.ShowSummarySoon
local ShowSummaryWhenSafe, SnapshotRoster, SummaryCommand, UsableName = ns.ShowSummaryWhenSafe, ns.SnapshotRoster, ns.SummaryCommand, ns.UsableName

local SUMMARY_SETTLE = 8          -- seconds after the end of the dungeon before the window opens (final rolls)
local SUMMARY_MAX_WAIT = 75       -- longest wait for open rolls after the end of the dungeon
local SUMMARY_LATE_RECORD = ns.SUMMARY_LATE_RECORD
local GROUP_LEFT_SHOW_DELAY = 6   -- seconds after leaving the group before the window opens (rolls still finishing)
local endOfRunHooks = {}

-- Runs a summary handler without letting an error break the rest of the addon.
local function SummaryCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and geterrorhandler then
        geterrorhandler()(err)
    end
end

local function RegisterEndOfRun(fn)
    if type(fn) == "function" then
        endOfRunHooks[#endOfRunHooks + 1] = fn
    end
end

local function FireEndOfRun(run, encounterID)
    local info = {
        id = run.id,
        name = run.name,
        instanceType = run.instanceType,
        wing = run.wing,
        encounterID = encounterID,
    }
    for _, fn in ipairs(endOfRunHooks) do
        SummaryCall(fn, info)
    end
end

-- ----- end of the dungeon -----
-- True if the encounter is the last one the Encounter Journal lists for this instance (its final boss).
-- The journal instance is passed to EJ_GetEncounterInfoByIndex directly, so the Encounter Journal's selected
-- instance is left alone (EJ_SelectInstance would change what an open journal shows). Only if that returns
-- nothing and the journal is not open, the instance is selected as a fallback. Results are cached per instance.
local finalEncounterOf = {} -- [journalInstanceID] = dungeonEncounterID of its last journal encounter
local function LastJournalEncounter(journalID)
    local last
    for i = 1, 40 do
        local name, _, _, _, _, _, dungeonEncounterID = EJ_GetEncounterInfoByIndex(i, journalID)
        if not name then
            break
        end
        last = dungeonEncounterID
    end
    return PlainNumber(last) and last or nil
end

-- Dungeons the book does not know: only the Encounter Journal can tell the last boss. Its last entry is wrong for some
-- dungeons (optional / side bosses), so the book is asked first.
local FOREVER_FIRST_ID = 3290 -- WoW Forever's own dungeon bosses: only the book is trusted there

local function IsFinalEncounter(encounterID)
    if encounterID >= FOREVER_FIRST_ID then
        return false
    end
    if not (EJ_GetInstanceForMap and EJ_GetEncounterInfoByIndex and C_Map and C_Map.GetBestMapForUnit) then
        return false
    end
    local ok, result = pcall(function()
        local mapID = C_Map.GetBestMapForUnit("player")
        local journalID = PlainNumber(mapID) and EJ_GetInstanceForMap(mapID)
        if not PlainNumber(journalID) or journalID == 0 then
            return false
        end
        local last = finalEncounterOf[journalID]
        if not last then
            last = LastJournalEncounter(journalID)
            local journal = _G.EncounterJournal
            if not last and EJ_SelectInstance and not (journal and journal.IsShown and journal:IsShown()) then
                EJ_SelectInstance(journalID)
                last = LastJournalEncounter(journalID)
            end
            finalEncounterOf[journalID] = last
        end
        return last ~= nil and last == encounterID
    end)
    return ok and result == true
end

-- Dungeons neither the book nor the journal's last entry can settle: over once every boss the journal lists for
-- the instance is down (by fight ID or name). Needs them all, so an optional boss never ends a run too early.
local function AllJournalBossesDown(run)
    if not (EJ_GetInstanceForMap and EJ_GetEncounterInfoByIndex and C_Map and C_Map.GetBestMapForUnit) then
        return false
    end
    local ok, result = pcall(function()
        local journalID = EJ_GetInstanceForMap(C_Map.GetBestMapForUnit("player"))
        if not PlainNumber(journalID) or journalID == 0 then
            return false
        end
        local count = 0
        for i = 1, 40 do
            local name, _, _, _, _, _, dungeonEncounterID = EJ_GetEncounterInfoByIndex(i, journalID)
            if not name then
                break
            end
            count = count + 1
            local id = PlainNumber(dungeonEncounterID) and dungeonEncounterID or nil
            if not RunLog.HasKill(run, id, UsableName(name) and name or nil) then
                return false
            end
        end
        return count > 0
    end)
    return ok and result == true
end

-- Rolls that may still finish: an open roll window, a drop just recorded, or a drop of the last boss without
-- a result yet (also "no drops yet": nobody has looted the boss).
local function RollsStillOpen(run)
    if GetActiveLootRollIDs then
        local ok, ids = pcall(GetActiveLootRollIDs)
        if ok and type(ids) == "table" and #ids > 0 then
            return true
        end
    end
    if run.lastRecordAt and GetTime() - run.lastRecordAt < 4 then
        return true
    end
    local enc = run.lastEncounterID
    if enc and HAS_HISTORY and C_LootHistory.GetSortedDropsForEncounter then
        local ok, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, enc)
        if ok and type(drops) == "table" then
            if #drops == 0 then
                return true
            end
            for _, d in ipairs(drops) do
                if type(d) == "table" and not (d.winner or d.allPassed) then
                    return true
                end
            end
        end
    end
    return false
end

-- The dungeon is over (final boss, LFG reward, keystone done): open the window once the last rolls settled.
local function SummaryEnd(run, encounterID)
    if not run or run.ended or run.left then
        return
    end
    run.ended = true
    run.endTime = GetTime()
    if PlainNumber(encounterID) then
        run.lastEncounterID = encounterID
    end
    SnapshotRoster(run)
    FireEndOfRun(run, encounterID)
    if not (C_Timer and C_Timer.After) then
        ShowSummaryWhenSafe(run, true)
        return
    end
    local deadline = GetTime() + SUMMARY_MAX_WAIT
    local function Check()
        if ns.summaryRun ~= run and ns.summaryLast ~= run then
            return -- a newer run replaced it and this one had no items
        end
        local ok, open = pcall(RollsStillOpen, run)
        if ok and open and GetTime() < deadline then
            C_Timer.After(3, Check)
            return
        end
        ShowSummaryWhenSafe(run, true)
    end
    C_Timer.After(SUMMARY_SETTLE, Check)
end

-- A boss was killed. The fight ID can be missing or 0 on new WoW Forever dungeons: the boss name decides then.
local function SummaryOnEncounterEnd(encounterID, success, name)
    local run = ns.summaryRun
    if not run or run.left or IsSecret(success) then
        return
    end
    if success ~= 1 and success ~= true then
        return -- wipe
    end
    local id = PlainNumber(encounterID) and encounterID > 0 and encounterID or nil
    run.lastKillAt = GetTime()
    if id then
        run.lastEncounterID = id
    end
    RunLog.NoteKill(run, id, name)
    RunLog.EnsureIcon(run)
    local ended = DungeonBook.EndedBy(run, id, name)
    if ended == nil then
        ended = (id and IsFinalEncounter(id)) or AllJournalBossesDown(run)
    end
    if ended then
        SummaryEnd(run, id)
    end
end

-- Resolves a localized boss name from the loot history to its DungeonEncounterID via the Encounter Journal
-- (for clients where ENCOUNTER_END/BOSS_KILL did not fire and boss names differ from the English loot book).
local function JournalEncounterIDOf(bossName)
    if not (UsableName(bossName) and EJ_GetInstanceForMap and EJ_GetEncounterInfoByIndex and C_Map and C_Map.GetBestMapForUnit) then
        return nil
    end
    local ok, found = pcall(function()
        local mapID = C_Map.GetBestMapForUnit("player")
        local journalID = PlainNumber(mapID) and EJ_GetInstanceForMap(mapID)
        if not PlainNumber(journalID) or journalID == 0 then
            return nil
        end
        local target = DungeonBook.Simple(bossName)
        for i = 1, 40 do
            local jName, _, _, _, _, _, dungeonEncounterID = EJ_GetEncounterInfoByIndex(i, journalID)
            if not jName then
                break
            end
            if jName == bossName or (target and DungeonBook.Simple(jName) == target) then
                return PlainNumber(dungeonEncounterID) and dungeonEncounterID > 0 and dungeonEncounterID or nil
            end
        end
    end)
    return ok and found or nil
end

-- Loot of a boss showed up in the loot history: that boss is dead. Some fights never send their end event (or send
-- fight ID 0), so this is the dependable sign that the last boss went down. Trash loot ("Miscellaneous") has no
-- boss name and is skipped.
local function SummaryOnLootEncounter(encounterID)
    local run = ns.summaryRun
    if not run or run.left or run.ended or not PlainNumber(encounterID) then
        return
    end
    run.lootEncounters = run.lootEncounters or {}
    if run.lootEncounters[encounterID] then
        return
    end
    run.lootEncounters[encounterID] = true
    local name = ns.EncounterName(encounterID)
    if not UsableName(name) then
        return -- trash
    end
    local dungeonID = JournalEncounterIDOf(name)
    if RunLog.HasKill(run, dungeonID, name) then
        return -- already counted by the fight events
    end
    local lastKillAt = run.lastKillAt
    SummaryOnEncounterEnd(dungeonID, 1, name)
    run.lastEncounterID = encounterID -- the loot history's ID: what the wait for open rolls looks up
    run.lastKillAt = lastKillAt -- not a fight event: a death message right after it must still count
end

-- A boss died according to the combat death message (for clients where the fight events never come). Counts the
-- kill after a moment, so the fight events (if any) count first, and never counts a boss twice.
local function SummaryOnDeathMessage(text)
    local run = ns.summaryRun
    if not run or run.left or run.ended or not (C_Timer and C_Timer.After) then
        return
    end
    local boss = DungeonBook.BossOfDeathMessage(text)
    if not boss then
        return
    end
    C_Timer.After(1, function()
        if ns.summaryRun ~= run or run.left or run.ended or DungeonBook.WasKilled(run, boss)
            or RunLog.HasKill(run, nil, boss.name) then
            return
        end
        if run.lastKillAt and GetTime() - run.lastKillAt < 10 then
            return -- the fight's own event just counted a kill
        end
        local lastKillAt = run.lastKillAt
        SummaryOnEncounterEnd(nil, 1, boss.name)
        run.lastKillAt = lastKillAt -- only fight events block nearby death messages
    end)
end

-- LFG_COMPLETION_REWARD, CHALLENGE_MODE_COMPLETED, SCENARIO_COMPLETED
local function SummaryOnCompleted(event)
    local run = ns.summaryRun
    if not run or run.left then
        return
    end
    if event == "SCENARIO_COMPLETED" and run.instanceType ~= "party" then
        return
    end
    SummaryEnd(run, run.lastEncounterID)
end

-- Entering / leaving an instance (PLAYER_ENTERING_WORLD, ZONE_CHANGED_NEW_AREA).
local function SummaryOnZone()
    local id, name, instanceType = InstanceRunInfo()
    RunLog.TakeSavedRun(id) -- after a /reload: the run in progress goes on
    local run = ns.summaryRun
    RunLog.EnsureIcon(run)
    if id then
        -- same instance: back from the graveyard / a repair trip, or a zone change inside it. The wings of Dire Maul
        -- (and Stratholme) share one instance ID: another wing is a new run even when the old one never ended.
        local here = run and run.wing and RunLog.WingHere()
        local otherWing = here ~= nil and here ~= run.wing
        if run and run.id == id and not (run.ended and run.left) and not otherWing then
            RunLog.NoteWing(run)
            run.left, run.leftAt = nil, nil
            SnapshotRoster(run)
            return
        end
        if run and #run.drops > 0 then
            ns.summaryLast = run
        end
        run = RunLog.StartRun(id, name, instanceType)
        RunLog.NoteWing(run)
        SnapshotRoster(run)
    elseif run and not run.left then
        if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
            return -- released to a graveyard outside: the run goes on
        end
        run.left, run.leftAt = true, GetTime()
        -- fallback when no end of the dungeon was seen: the window opens on leaving the instance
        if not run.ended and not run.leaveShown and #run.drops > 0 then
            run.leaveShown = true
            run.endTime = run.endTime or GetTime()
            ShowSummarySoon(run, 2)
        end
    end
end

-- Leaving the group ends the run (a window not shown yet still opens), a new one starts if still inside.
local function SummaryOnGroupLeft()
    local run = ns.summaryRun
    if run and #run.drops > 0 then
        ns.summaryLast = run
        if not run.ended and not run.leaveShown then
            run.leaveShown = true
            run.endTime = run.endTime or GetTime()
            ShowSummarySoon(run, GROUP_LEFT_SHOW_DELAY)
        end
    end
    local id, name, instanceType = InstanceRunInfo()
    if run and not id and C_Timer and C_Timer.After then
        -- Rolls that finish just after the player left the party still belong to this dungeon: the run stays
        -- the live one for a short while (RecordWin still takes them in) and is filed afterwards.
        if not run.left then
            run.left, run.leftAt = true, GetTime()
        end
        C_Timer.After(SUMMARY_LATE_RECORD + 1, function()
            if ns.summaryRun == run then
                RunLog.Archive(run)
                ns.summaryRun = nil
            end
        end)
        return
    end
    if run then
        RunLog.Archive(run)
    end
    ns.summaryRun = nil
    if id then
        SnapshotRoster(RunLog.StartRun(id, name, instanceType))
    end
end

-- players joining during the run (not while outside of the instance: they were not part of it)
local function SnapshotLiveRoster()
    if ns.summaryRun and not ns.summaryRun.left then
        SnapshotRoster(ns.summaryRun)
    end
end

-- A raid sends the roster event in bursts (joins, subgroup moves, people going offline), each one a walk over up to
-- 40 members: the first of a burst is read at once, the rest become one read a moment later.
local ROSTER_COALESCE = 1
local rosterReadAt, rosterQueued = -math.huge, false
local function SummaryOnRosterUpdate()
    local now = GetTime()
    if now - rosterReadAt >= ROSTER_COALESCE or not (C_Timer and C_Timer.After) then
        rosterReadAt = now
        SnapshotLiveRoster()
    elseif not rosterQueued then
        rosterQueued = true
        C_Timer.After(ROSTER_COALESCE, function()
            rosterQueued = false
            rosterReadAt = GetTime()
            SummaryCall(SnapshotLiveRoster)
        end)
    end
end

-- A made-up run (never stored as the "last" run, so /wwt summary stays honest): for /wwt test and the setup guide.
local function SampleRun()
    local me = ns.L("sample_you")
    if UnitName then
        local ok, n = pcall(UnitName, "player")
        if ok and UsableName(n) then me = n end
    end
    local run = NewRun("sample", ns.L("sample_dungeon"), "party")
    run.endTime = run.startTime + 38 * 60 + 12
    run.artKey = "blackrock depths" -- the dungeon its items come from: the pop-up shows its icon like after a real run
    local function Player(name, class, isSelf)
        local p = AddRosterName(run, name, class)
        if p and isSelf then p.isSelf = true end
        return p
    end
    local pMe = Player(me, "MAGE", true)
    local pA = Player("Madesky", "WARRIOR")
    local pB = Player("Casandra", "PRIEST")
    local pC = Player("Naysia", "DRUID")
    local pD = Player("Santanico", "PALADIN")
    local function Link(id, color, name)
        return "|cff" .. color .. "|Hitem:" .. id .. "::::::::::::::|h[" .. name .. "]|h|r"
    end
    local function Drop(p, link, kind, roll, tag)
        if p then
            run.drops[#run.drops + 1] = { item = link, player = p, kind = kind, roll = roll, tag = tag }
        end
    end
    Drop(pMe, Link(14551, "a335ee", "Edgemaster's Handguards"), "greed", 94)
    Drop(pMe, Link(11815, "a335ee", "Hand of Justice"), "greed", 71)
    Drop(pMe, Link(13340, "0070dd", "Cape of the Black Baron"), "greed", 66)
    Drop(pB, Link(12640, "a335ee", "Lionheart Helm"), "need", 57) -- plate on a priest: shown in red
    Drop(pB, Link(11815, "0070dd", "Hand of Justice"), "need", 41)
    Drop(pA, Link(14551, "a335ee", "Edgemaster's Handguards"), "need", 88)
    Drop(pC, Link(18832, "0070dd", "Brutality Blade"), "need", 63, "OS")
    Drop(pD, Link(14551, "1eff00", "Edgemaster's Handguards"), "greed", 22)
    return run
end

ns.Summary = {
    RecordWin = RecordWin,
    Command = SummaryCommand,
    SampleRun = SampleRun,
    Refresh = function() RefreshSummaryWindow(ns.summaryShowing) end,
    OnZone = SummaryOnZone,
    OnEncounterEnd = SummaryOnEncounterEnd,
    OnLootEncounter = SummaryOnLootEncounter,
    OnDeathMessage = SummaryOnDeathMessage,
    OnCompleted = SummaryOnCompleted,
    OnGroupLeft = SummaryOnGroupLeft,
    OnRosterUpdate = SummaryOnRosterUpdate,
}

-- ===== shared with the other files =====
ns.SummaryCall = SummaryCall
ns.RegisterEndOfRun = RegisterEndOfRun
