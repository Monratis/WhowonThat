-- Who Won That: dungeon loot summary: runs, roster and recorded wins.
local _, ns = ...

local DropKey, IsSelfSender, ItemIDOf, STATE_INFO = ns.DropKey, ns.IsSelfSender, ns.ItemIDOf, ns.STATE_INFO
local ShortName, UsableName = ns.ShortName, ns.UsableName

local SUMMARY_MAX_DROPS = 200     -- bound for one run's list
local SUMMARY_MAX_PLAYERS = 60    -- bound for one run's roster (a raid plus replacements)
local SUMMARY_LATE_RECORD = 90    -- seconds after leaving the instance in which finished rolls still count

local function PlainNumber(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end

-- id, name, type of the dungeon / raid you are in, or nil outside of one
local function InstanceRunInfo()
    if not GetInstanceInfo then
        return nil
    end
    local ok, name, instanceType, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
    if not ok or (issecretvalue and issecretvalue(instanceType)) then
        return nil
    end
    if instanceType ~= "party" and instanceType ~= "raid" then
        return nil
    end
    local display = UsableName(name) and name or "Dungeon"
    local id = PlainNumber(instanceID) and instanceID or display
    return id, display, instanceType
end

local function NewRun(id, name, instanceType)
    return { id = id, name = name, instanceType = instanceType, startTime = GetTime(), drops = {}, roster = {},
        rosterCount = 0, seen = {} }
end

-- Adds a player to the run's roster (keyed by the short name) and returns the entry, or nil.
local function AddRosterName(run, full, class)
    if not UsableName(full) or #full > 64 then
        return nil
    end
    local short = ShortName(full)
    local key = short:match("^(%S+)") or short
    local p = run.roster[key]
    if not p then
        -- Older saved runs may still hold a surname ("First Last") in their roster key: match by first word.
        for k, e in pairs(run.roster) do
            if (k:match("^(%S+)") or k) == key then
                p = e
                break
            end
        end
    end
    if not p then
        if run.rosterCount >= SUMMARY_MAX_PLAYERS then
            return nil
        end
        run.rosterCount = run.rosterCount + 1
        p = { full = full, short = key, order = run.rosterCount }
        run.roster[key] = p
    else
        p.full = ns.FullerName(p.full, full)
    end
    if not p.class and UsableName(class) then
        p.class = class
    end
    return p
end

-- Everyone in the group is added to the run (players who leave stay listed, so the board shows the whole run).
local function SnapshotRoster(run)
    if not run or not UnitName then
        return
    end
    local units = { "player" }
    if IsInRaid and IsInRaid() and GetNumGroupMembers then
        local n = math.min(GetNumGroupMembers() or 0, 40)
        for i = 1, n do
            units[#units + 1] = "raid" .. i
        end
    else
        for i = 1, 4 do
            units[#units + 1] = "party" .. i
        end
    end
    for _, unit in ipairs(units) do
        if not UnitExists or UnitExists(unit) then
            local full = ns.UnitFullName(unit)
            if full then
                local okc, _, class = pcall(UnitClass, unit)
                local p = AddRosterName(run, full, okc and class or nil)
                if p and (unit == "player" or (UnitIsUnit and UnitIsUnit(unit, "player"))) then
                    p.isSelf = true
                end
            end
        end
    end
end

local function VisibleCount(run, mineOnly)
    if not mineOnly then
        return #run.drops
    end
    local n = 0
    for _, d in ipairs(run.drops) do
        if d.player.isSelf then
            n = n + 1
        end
    end
    return n
end

local function RefreshSummaryWindow(run)
    if ns.summaryFrame and ns.summaryFrame:IsShown() and ns.summaryShowing == run and ns.RenderSummary then
        ns.RenderSummary()
    end
    if ns.LootBook then
        ns.LootBook.Refresh() -- an open loot book shows the new item too
    end
end

local function Quality(link)
    if not UsableName(link) then
        return 1
    end
    local q = ns.ItemQualityColorRaw and select(4, ns.ItemQualityColorRaw(link))
    return PlainNumber(q) and q or 1
end

-- A long raid can loot more than the list holds (trash greens add up): a full list makes room by dropping its oldest
-- item of the lowest quality, as long as that is not better than the new one, so the last bosses' loot still shows.
local function MakeRoom(run, item)
    if #run.drops < SUMMARY_MAX_DROPS then
        return true
    end
    local worst, worstQ
    for i, d in ipairs(run.drops) do
        local q = Quality(d.item)
        if not worstQ or q < worstQ then
            worst, worstQ = i, q
        end
    end
    if not worst or worstQ > Quality(item) then
        return false
    end
    table.remove(run.drops, worst)
    return true
end

-- A finished drop with a winner: remembered for the run's summary. encounterID / lootListKey (loot history
-- only) keep the same drop from being counted twice.
local function RecordWin(info, encounterID, lootListKey)
    local run = ns.summaryRun
    if not run or type(info) ~= "table" or info.allPassed == true then
        return
    end
    local dropKey = DropKey(encounterID, lootListKey)
    if dropKey and run.seen[dropKey] then
        return
    end
    if run.left and GetTime() - (run.leftAt or 0) > SUMMARY_LATE_RECORD then
        return -- outside of the instance for a while: not loot of this run
    end
    local winner, item = info.winner, info.itemHyperlink
    if type(winner) ~= "table" or not UsableName(winner.playerName) then
        return
    end
    if not UsableName(item) or #item > 512 or not ItemIDOf(item) or not MakeRoom(run, item) then
        return
    end
    local p = AddRosterName(run, winner.playerName, winner.playerClass)
    if not p then
        return
    end
    if not p.class and UnitClass then
        local ok, _, class = pcall(UnitClass, p.full)
        if not (ok and UsableName(class)) then
            ok, _, class = pcall(UnitClass, p.short)
        end
        if ok and UsableName(class) then
            p.class = class
        end
    end
    local flaggedSelf = not (issecretvalue and issecretvalue(winner.isSelf)) and winner.isSelf == true
    if flaggedSelf or IsSelfSender(winner.playerName) then
        p.isSelf = true
    end
    local st = PlainNumber(winner.state) and STATE_INFO[winner.state] or nil
    -- winner.kind: an item handed out without a roll ("master", src/MasterLoot.lua)
    run.drops[#run.drops + 1] = { item = item, player = p, kind = winner.kind or (st and st.kind), tag = st and st.tag,
        roll = ns.RollNumber(winner.roll), boss = ns.RunLog.DropBoss(run, encounterID),
        at = time and time() or nil }
    if dropKey then
        run.seen[dropKey] = true
    end
    run.lastRecordAt = GetTime()
    RefreshSummaryWindow(run)
end

-- ===== shared with the other files =====
ns.AddRosterName, ns.InstanceRunInfo, ns.NewRun, ns.PlainNumber = AddRosterName, InstanceRunInfo, NewRun, PlainNumber
ns.SUMMARY_LATE_RECORD = SUMMARY_LATE_RECORD
ns.RecordWin, ns.RefreshSummaryWindow, ns.SnapshotRoster, ns.VisibleCount = RecordWin, RefreshSummaryWindow, SnapshotRoster, VisibleCount
