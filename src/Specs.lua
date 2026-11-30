-- Which talent spec each group member plays, so a Need roll can be checked against the spec as well as the class.
-- Forever has one talent tree per class, split into three groups (Arms / Fury / Protection); the spec is the
-- group with the most points spent, numbered 1-3 from left to right as the talent window shows them.
-- Members learn each other's spec in two ways, both needing no other addon on our side:
--   "S:<1-3>" on our own hidden WWT prefix, sent by every copy of this addon in the group;
--   LibSpecialization's "LibSpec" prefix: that library (inside EllesmereUI, MaxDps and others) announces the
--   spec of everyone who runs it, as the talent group's ID.
-- Everything from other players is untrusted: checked by pattern and range, secret values skipped, table bounded.
local _, ns = ...
local CanClassUse, FitsSpec, ShortName, UsableName = ns.CanClassUse, ns.FitsSpec, ns.ShortName, ns.UsableName

local LIBSPEC_PREFIX = "LibSpec"
-- Forever's talent group IDs as LibSpecialization sends them -> spec number (left to right in the class's tree)
local LIBSPEC_GROUP = {
    [11650] = 1, [11657] = 2, [11670] = 3, -- Warrior: Arms, Fury, Protection
    [11486] = 1, [11541] = 2, [11559] = 3, -- Paladin: Holy, Protection, Retribution
    [11372] = 1, [11371] = 2, [11370] = 3, -- Hunter: Beast Mastery, Marksmanship, Survival
    [11580] = 1, [11573] = 2, [11572] = 3, -- Rogue: Assassination, Combat, Subtlety
    [11608] = 1, [11615] = 2, [11622] = 3, -- Priest: Discipline, Holy, Shadow
    [11326] = 1, [11363] = 2, [11362] = 3, -- Shaman: Elemental, Enhancement, Restoration
    [11582] = 1, [11594] = 2, [11601] = 3, -- Mage: Arcane, Fire, Frost
    [11629] = 1, [11636] = 2, [11637] = 3, -- Warlock: Affliction, Demonology, Destruction
    [11328] = 1, [11347] = 2, [11340] = 3, -- Druid: Balance, Feral, Restoration
}
local MAX_SPECS = 60      -- names remembered; the table is emptied when full (a group has at most 40)
local SEND_DELAY = 5      -- seconds after a group or talent change before ours is sent (changes come in bursts)
local SEND_INTERVAL = 10  -- seconds between two messages of ours

ns.specs = {}             -- [short name] = spec number 1-3, as last heard
local specCount = 0
local ownSpec             -- our own spec number, read from the talents; nil before talents (under level 10)
local lastSent, sendQueued = -SEND_INTERVAL, false

local function Call(f, ...)
    if type(f) ~= "function" then
        return nil
    end
    local ok, a = pcall(f, ...)
    return ok and a or nil
end

-- Our own spec from the talents, read the way the game's talent window does: the active spec group's build,
-- its tree, the tree's groups and the points spent in each. Nil when there is nothing to read.
local function ReadOwnSpec()
    local info, traits = C_SpecializationInfo, C_Traits
    if not (info and traits) then
        return nil
    end
    local specGroup = Call(info.GetActiveSpecGroup)
    local configID = specGroup and Call(info.GetCombatConfigIDForSpecGroup, specGroup)
    configID = configID or (C_ClassTalents and Call(C_ClassTalents.GetActiveConfigID))
    local config = configID and Call(traits.GetConfigInfo, configID)
    local treeID = type(config) == "table" and type(config.treeIDs) == "table" and config.treeIDs[1]
    local groups = treeID and Call(traits.GetGroupDisplayInfoByTreeID, treeID)
    if type(groups) ~= "table" or #groups == 0 then
        return nil
    end
    local ids = {}
    for _, g in ipairs(groups) do
        ids[#ids + 1] = g.groupID
    end
    local spent = {}
    for _, g in ipairs(Call(traits.GetGroupCurrencyInfo, configID, ids) or {}) do
        local currency = type(g) == "table" and type(g.currencyInfos) == "table" and g.currencyInfos[1]
        if currency and type(currency.spent) == "number" then
            spent[g.traitNodeGroupID] = currency.spent
        end
    end
    table.sort(groups, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
    local best, bestSpent = nil, 0
    for position, g in ipairs(groups) do
        local points = spent[g.groupID] or 0
        if position <= 3 and points > bestSpent then -- a tie keeps the leftmost group
            best, bestSpent = position, points
        end
    end
    return best
end

local function Remember(name, spec)
    if ns.specs[name] == nil then
        if specCount >= MAX_SPECS then
            wipe(ns.specs)
            specCount = 0
        end
        specCount = specCount + 1
    end
    ns.specs[name] = spec
end

local function SendSpec()
    sendQueued = false
    local channel = ns.GroupChannel()
    if not (ownSpec and channel) then
        return
    end
    local now = GetTime()
    if now - lastSent < SEND_INTERVAL then
        sendQueued = true
        C_Timer.After(SEND_INTERVAL - (now - lastSent) + 0.1, SendSpec)
        return
    end
    if ns.SendComm("S:" .. ownSpec, channel) then
        lastSent = now
    end
end

local function SendSpecSoon()
    if not sendQueued and C_Timer and C_Timer.After then
        sendQueued = true
        C_Timer.After(SEND_DELAY, SendSpec)
    end
end

local function RefreshOwn()
    local name = UnitName and UnitName("player")
    ownSpec = ReadOwnSpec()
    if UsableName(name) and ownSpec then
        Remember(ShortName(name), ownSpec)
    end
end

local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

local function OnAddonMessage(prefix, text, channel, sender)
    if issecretvalue and issecretvalue(prefix) then
        return
    end
    -- every addon's messages come here (in a raid: boss mods and the like, many per second): only ours are read
    if prefix ~= "WWT" and prefix ~= LIBSPEC_PREFIX then
        return
    end
    if issecretvalue and (issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender)) then
        return
    end
    if type(text) ~= "string" or #text > 255 or not GROUP_CHANNELS[channel] or not UsableName(sender) then
        return
    end
    if #sender > 64 or ns.IsSelfSender(sender) then
        return
    end
    local spec
    if prefix == "WWT" then
        spec = tonumber(text:match("^S:([123])$"))
    elseif prefix == LIBSPEC_PREFIX then
        spec = LIBSPEC_GROUP[tonumber(text:match("^(%d%d%d%d%d),") or "")]
    end
    if not spec then
        return
    end
    local short = ShortName(sender)
    local name = short:match("^(%S+)") or short
    if ns.specs[name] == nil then
        SendSpecSoon() -- someone new: they have not heard ours yet
    end
    Remember(name, spec)
end

-- Spec number 1-3 of a member (short name), or nil when unknown.
local function SpecOf(name)
    if type(name) ~= "string" then
        return nil
    end
    local short = ShortName(name)
    return ns.specs[short:match("^(%S+)") or short] or nil
end

-- True for a Need roll the class can use but the player's current spec would not, like strength gloves for a
-- restoration shaman. Unknown spec: false. Not called for ninja loot, which is the stronger flag.
local function OffSpec(name, classFile, item)
    local spec = SpecOf(name)
    return spec ~= nil and CanClassUse(classFile, item) and not FitsSpec(classFile, spec, item)
end

local events = {
    CHAT_MSG_ADDON = function(...) OnAddonMessage(...) end,
    GROUP_ROSTER_UPDATE = function() if ns.GroupChannel() then SendSpecSoon() end end,
    PLAYER_ENTERING_WORLD = function()
        RefreshOwn()
        if ns.GroupChannel() then SendSpecSoon() end
    end,
}
local function OnTalentsChanged()
    local before = ownSpec
    RefreshOwn()
    if ownSpec ~= before and ns.GroupChannel() then
        SendSpecSoon()
    end
end
events.TRAIT_CONFIG_UPDATED, events.ACTIVE_COMBAT_CONFIG_CHANGED = OnTalentsChanged, OnTalentsChanged
events.PLAYER_TALENT_UPDATE = OnTalentsChanged

-- Called once at login, after the WWT prefix is registered. Events this client does not know are skipped.
local function Start()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, LIBSPEC_PREFIX)
    end
    RefreshOwn()
    local f = CreateFrame("Frame")
    for event in pairs(events) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event, ...) events[event](...) end)
end

-- ===== shared with the other files =====
ns.Specs = { Start = Start, SpecOf = SpecOf, OffSpec = OffSpec }
