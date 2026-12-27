-- Who Won That
-- Shows loot rolls live in a small roll window instead of the game's roll lines in chat, keeps a dungeon loot
-- summary and can announce results to the group.
-- Settings: Esc > Options > AddOns > Who Won That, or /wwt

local _, ns = ...

-- Event data can be a "secret" value that addon code may not read or compare. issecretvalue is looked up on each
-- call, not cached, so a client without it simply has no secrets.
local function IsSecret(...)
    if not issecretvalue then
        return false
    end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then
            return true
        end
    end
    return false
end

local function PlainString(v)
    return type(v) == "string" and not IsSecret(v)
end

local function PlainNumber(v)
    return type(v) == "number" and not IsSecret(v)
end

local DEFAULTS = {
    byBoss = true,      -- always on: the boss name in announcements
    flagUnusable = true, -- always on: red X on Need rolls for armor the class cannot wear
    announce = "off",   -- send results to party / instance chat: "off" or "all" (an old "mine" becomes "all" on load)
    detail = "all",     -- how much an announcement says: "winner", "rolls" (winner + Need/Greed) or "all" (also passes)
    announceQ1 = true,  -- announce poor and common (grey / white) items
    announceQ2 = true,  -- announce uncommon (green) items
    announceQ3 = true,  -- announce rare (blue) items
    announceQ4 = true,  -- announce epic (purple) items
    announceQ5 = true,  -- announce legendary (orange) and better items
    announceRaid = "same", -- in a raid: "same" (the party settings above), "off" or "all" (the raid settings below)
    detailRaid = "all", -- how much a raid announcement says, like detail
    raidQ1 = true,      -- in a raid: announce poor and common items
    raidQ2 = true,      -- in a raid: announce uncommon items
    raidQ3 = true,      -- in a raid: announce rare items
    raidQ4 = true,      -- in a raid: announce epic items
    raidQ5 = true,      -- in a raid: announce legendary and better items
    showValues = true,  -- show item values: the best of auction price (with a price addon), vendor and disenchant value
    sharePrices = true, -- tell the group (and use what it tells us) the newest Auctionator scan of items that drop
    minValueSilver = 20, -- with a price addon: items worth less than this many silver are not shown or announced (0 = off)
    language = "auto",  -- language of settings and messages: "auto" (the game's language) or a locale such as "deDE"
    summary = "everyone", -- loot summary window at the end of a dungeon: "off", "mine" (only my items) or "everyone"
    rollWindow = true,  -- the roll window: live rolls and, between them, what the group has won
    rollWinFade = 10,   -- seconds a result stays in the roll window before it fades (0 = it never fades on its own)
    chatLine = true,    -- one short line in your own chat per result; clicking its item replays the roll
    chatTab = 0,        -- the chat window for that line: 0 = the tab open at that moment
    soundWin = "default", -- sound of your win (MonraSounds id; "default" = the addon's own, "off" = none)
    soundLose = "default", -- sound of a roll you did not win ("off" also silences the coins of an item you passed)
    rollReels = true,    -- the roll window's numbers turn like slot machine reels
    rollFates = true,    -- a roll of 100 or of 1: the gold or ash row and its alert
    rollButtonsBelow = false, -- the roll buttons under the item and its countdown bar, in two rows
    rollTint = "soft", -- the item's quality colour on the roll button rows: "off" | "soft" | "strong"
    rollButtons = true, -- Need / Greed / Pass at the roll window instead of the game's roll frames
    accent = "gold",    -- highlight color of the windows: a preset from ns.ACCENTS, "ui" (the UI's accent) or "custom"
    theme = "own",       -- the windows' colours: "own", "monra_follow" (as Monra Addons) or a shared theme's id
    accentCustom = "ffcc40", -- the player's own accent color ("rrggbb"), used while accent is "custom"
    letterIcons = false, -- Need / Greed shown as the letters N / G instead of the dice and coin icons
    minimapButton = true, -- the button at the minimap (opens the loot book)
    minimapAngle = 215, -- where around the minimap the button sits, in degrees
    autoUnusable = "greed", -- auto roll on items your class would not use (ninja loot): "off", "greed" or "pass"
    autoGreedBelow = 100, -- auto Greed on items worth less than this many silver (0 = off); never auto Need
    autoJunk = true,    -- auto Greed on materials, gems, consumables and gear below the item level you wear
    autoMarkedJunk = "greed", -- with Monra UI: auto roll on items marked as junk there: "off", "greed" or "pass"
    autoRunes = "greed", -- auto roll on scourgestones and dark / demonic runes: "off", "greed" or "pass"
    autoDelay = 20,     -- seconds the countdown on a button runs before an auto roll is made
    masterLootAlert = true, -- warn when the group turns Master Loot on or off (and on joining a group that uses it)
}

local PRIORITY = { win = 1, de = 2, greed = 3, need = 4, pass = 5, other = 6 }
-- Forever (Midnight engine) has a loot history with structured roll data (C_LootHistory) - the main data source.
-- Chat text parsing is only used to hide the raw lines and as a fallback.
local HAS_HISTORY = (C_LootHistory ~= nil and C_LootHistory.GetSortedInfoForDrop ~= nil)
local STALE_SECONDS = 180

local entries = {}  -- {pattern, kinds, kind, wonType, self, prio}
local entriesBuilt = false
local items = {}    -- [itemLink] = { time = t, players = { [name] = { type, roll } } }

-- Prints to a chat frame the way Blizzard does: AddMessage(text, r, g, b, id).
-- The full argument list matters - addons hooking AddMessage (e.g. EllesmereUIChat)
-- read the 5th argument (chatTypeID) and raise "bad argument #5" without it.
local function Emit(frame, text, chatType)
    local info = ChatTypeInfo and (ChatTypeInfo[chatType] or ChatTypeInfo.SYSTEM)
    if info then
        frame:AddMessage(text, info.r, info.g, info.b, info.id)
    else
        frame:AddMessage(text, 1, 1, 1, 0)
    end
end

local function Print(msg, frame)
    Emit(frame or DEFAULT_CHAT_FRAME, ns.CODES.brand .. "Monra - Who Won That:|r " .. msg, "SYSTEM")
end

-- Turns a Blizzard format string (e.g. "%s won: %s") into a language-independent Lua pattern
-- with captures. Returns the pattern and the list of captured field types ("s", "d", or "id" for a number inside a
-- link such as "|HlootHistory:%d|h": the game's roll lines start with one, and its number is a loot history entry,
-- not a roll - taken as one, it showed numbers like 30329345 on the board).
local function Compile(fmt)
    local kinds = {}
    local p = fmt:gsub("%%%%", "\3")
    p = p:gsub("()%%(%d*)%$?([sd])", function(at, _, t)
        if t == "d" and p:sub(1, at - 1):find("|H[%w_]+:$") then
            t = "id"
        end
        kinds[#kinds + 1] = t
        return t == "s" and "\1" or "\2"
    end)
    p = p:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    p = p:gsub("\1", "(.+)")
    p = p:gsub("\2", "(%%d+)")
    p = p:gsub("\3", "%%%%")
    return "^" .. p .. "$", kinds
end

-- Classifies a message by the name of its global string (e.g. LOOT_ROLL_ROLLED_NEED).
local function ClassifyName(name)
    if name:find("WON") or name:find("ALL_PASSED") then
        return "win"
    end
    if name:find("TRANSMOG") then
        return "other" -- Transmog rolls are intentionally not supported
    end
    if name:find("DISENCHANT") or name:find("_DE$") or name:find("_DE_") then
        return "de"
    end
    if name:find("GREED") then
        return "greed"
    end
    if name:find("NEED") then
        return "need"
    end
    if name:find("PASS") then
        return "pass"
    end
    return "other"
end

local function WonType(name)
    if name:find("DISENCHANT") or name:find("_DE$") or name:find("_DE_") then return "de" end
    if name:find("GREED") then return "greed" end
    if name:find("NEED") then return "need" end
    return nil
end

local function BuildEntries()
    wipe(entries)
    for name, text in pairs(_G) do
        if type(name) == "string" and PlainString(text)
            and name:find("^LOOT_ROLL_") and not name:find("INELIGIBLE", 1, true) and text:find("%%") then
            local pattern, kinds = Compile(text)
            -- skip patterns that would match every message
            if pattern ~= "^(.+)$" and pattern ~= "^$" then
                local kind = ClassifyName(name)
                local literal = #(text:gsub("%%%d*%$?[sd]", ""))
                entries[#entries + 1] = {
                    literal = literal,
                    pattern = pattern,
                    kinds = kinds,
                    kind = kind,
                    name = name,
                    wonType = (kind == "win") and WonType(name) or nil,
                    allPassed = name:find("ALL_PASSED") ~= nil,
                    self = (name:find("_SELF") or name:find("YOU_")) and true or false,
                    prio = PRIORITY[kind],
                }
            end
        end
    end
    -- wins before rolls ("everyone passed" also matches the "X passed" pattern),
    -- and within a group the patterns with the most literal text first, because the generic
    -- "%s won: %s" would also match "You won: %s" and "%s won: %s (Need - 74)"
    table.sort(entries, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        if a.literal ~= b.literal then return a.literal > b.literal end
        return a.name < b.name
    end)
end

-- Returns the full player name ("Name-Realm", if the client provides it) and the short name.
-- Blizzard messages contain a link |Hplayer:Name-Realm:...|h[Name]|h; the full name comes from it.
local function PlayerInfo(raw)
    if not raw then return nil end
    local full = raw:match("|Hplayer:([^:|]+)")
    local short = raw:match("|h%[(.-)%]|h")
    if full then
        return full, short or (full:match("^([^%-]+)") or full)
    end
    return raw, (raw:match("^([^%-]+)") or raw)
end

local function SelfInfo()
    local name = UnitName("player")
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
    if realm and realm ~= "" then
        realm = realm:gsub("%s", "")
        return name .. "-" .. realm, name
    end
    return name, name
end

-- A loot roll result, or nil. The loot history and the game's roll lines in chat sometimes report a junk number
-- (seen: 29345282, 30329345) before the real roll; taken as the roll, it made every player look tied and showed up
-- on the board.
local function RollNumber(v)
    if not PlainNumber(v) then
        return nil
    end
    return (v >= 1 and v <= 100 and v % 1 == 0) and v or nil
end

-- Returns a table {kind, item, player, roll, wonType, allPassed}, or nil if the message is not a roll.
local function ParseFresh(msg)
    if not entriesBuilt then
        entriesBuilt = true
        BuildEntries() -- built lazily, on the first loot message
    end
    for i = 1, #entries do
        local e = entries[i]
        -- one match per pattern and no table for a miss: every loot line goes through this loop
        -- (the game's roll strings have at most four fields)
        local c1, c2, c3, c4, c5 = msg:match(e.pattern)
        if c1 then
            local caps = { c1, c2, c3, c4, c5 }
            local r = { kind = e.kind, wonType = e.wonType, allPassed = e.allPassed }
            for j = 1, #e.kinds do
                local c = caps[j]
                if c then
                    if e.kinds[j] == "d" then
                        local roll = RollNumber(tonumber(c))
                        if roll then
                            r.roll = roll
                        end
                    elseif e.kinds[j] == "s" then -- ("id", the loot history link's number, is not used)
                        if c:find("|Hitem:") then
                            r.item = r.item or c
                        elseif not r.player then
                            r.player, r.short = PlayerInfo(c)
                        end
                    end
                end
            end
            if e.self then
                r.player, r.short = SelfInfo()
            end
            return r
        end
    end
    return nil
end

-- One loot message is read by the chat filter (once per chat window) and then by the roll window or the chat
-- fallback, and most loot lines run through every pattern without a match: the last answer is kept. Callers only
-- read the result, so sharing it is safe.
local lastMsg, lastParsed = nil, nil
local function Parse(msg)
    if msg ~= lastMsg then
        lastMsg, lastParsed = msg, ParseFresh(msg)
    end
    return lastParsed
end

-- The name of chat window i while the player has it (shown, or a tab in the dock), else nil.
local function ChatWindowName(i)
    local frame = _G["ChatFrame" .. i]
    local info = FCF_GetChatWindowInfo or GetChatWindowInfo
    if not (info and frame and frame.AddMessage) or frame == COMBATLOG then
        return nil
    end
    local ok, name, _, _, _, _, _, shown, _, docked = pcall(info, i)
    if ok and PlainString(name) and name ~= "" and (shown and shown ~= 0 or docked) then
        return name
    end
end

-- The chat windows a result line can go to, for the setting's list: { { index, name }, ... }
local function ChatWindows()
    local list = {}
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local name = ChatWindowName(i)
        if name then
            list[#list + 1] = { i, name }
        end
    end
    return list
end

-- The tab the player has open right now (never the combat log).
local function ActiveChat()
    local chat = SELECTED_CHAT_FRAME
    if type(chat) == "table" and chat.AddMessage and chat ~= COMBATLOG then
        return chat
    end
    return DEFAULT_CHAT_FRAME
end

-- Where our own result lines go: the window picked in the settings, else (none picked, or that one is closed) the
-- tab the player has open. The combat log is no place for them.
local function OpenChat()
    local pick = ns.db and ns.db.chatTab or 0
    if pick > 0 and ChatWindowName(pick) then
        return _G["ChatFrame" .. pick]
    end
    return ActiveChat()
end

-- The line the game adds when an item reaches your bags ("You receive loot: [item].", stacked or pushed forms).
local RECEIVE_STRINGS = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
    "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }
local receivePatterns = nil

local function ReceivedItem(msg)
    if not receivePatterns then
        receivePatterns = {}
        for _, name in ipairs(RECEIVE_STRINGS) do
            local text = _G[name]
            if PlainString(text) and text:find("%%") then
                receivePatterns[#receivePatterns + 1] = (Compile(text))
            end
        end
    end
    for _, pattern in ipairs(receivePatterns) do
        local item = msg:match(pattern)
        if item and item:find("|Hitem:", 1, true) then
            return item
        end
    end
    return nil
end

-- The item link of a "You receive loot" line: loot you picked up, not an item pushed to you (a quest reward, mail).
local lootPatterns = nil

local function LootedItem(msg)
    if not lootPatterns then
        lootPatterns = {}
        for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
            local text = _G[name]
            if PlainString(text) and text:find("%%") then
                lootPatterns[#lootPatterns + 1] = (Compile(text))
            end
        end
    end
    for _, pattern in ipairs(lootPatterns) do
        local text = msg:match(pattern)
        local item = text and text:match("|c[^|]*|Hitem:.-|h%[.-%]|h|r")
        if item then
            return item
        end
    end
    return nil
end

-- Loot history drops already matched to a "You receive loot" line: each win hides one line only, so the same item
-- looted again later still shows.
local claimedWins = {}

-- True when the loot history says you won this item in a roll (a drop not matched to a line yet), and claims it.
local function ClaimOwnWin(item)
    local id = item:match("|Hitem:(%d+)")
    local history = C_LootHistory
    if not (id and HAS_HISTORY and history.GetAllEncounterInfos and history.GetSortedDropsForEncounter) then
        return false
    end
    local encounters = history.GetAllEncounterInfos()
    for _, enc in ipairs(type(encounters) == "table" and encounters or {}) do
        local encID = enc.encounterID
        local drops = not IsSecret(encID) and encID and history.GetSortedDropsForEncounter(encID)
        for _, drop in ipairs(type(drops) == "table" and drops or {}) do
            local link, winner = drop.itemHyperlink, drop.winner
            local key = tostring(encID) .. ":" .. tostring(drop.lootListID or drop.lootListKey)
            if PlainString(link) and link:match("|Hitem:(%d+)") == id
                and not drop.allPassed and type(winner) == "table" and winner.isSelf == true and not claimedWins[key] then
                claimedWins[key] = true
                return true
            end
        end
    end
    return false
end

-- Roll results left to another addon (Conflicts.lua): the game's own lines stay in chat.
local function YieldsRolls()
    return ns.Conflicts ~= nil and ns.Conflicts.Yields("roll.window")
end

-- Your own roll win: the roll window writes its own line about it, so the game's "You receive loot" line goes.
-- The filter is asked once per chat window for the same line: the answer is kept per line.
local lastReceiveLine, lastReceiveHide = nil, false
local function HideReceivedWin(msg, lineID)
    if ns.db.chatLine == false then
        return false
    end
    local line = PlainNumber(lineID) and lineID or msg
    if line == lastReceiveLine then
        return lastReceiveHide
    end
    local item = ReceivedItem(msg)
    local skipped = item and ns.RollWindow and ns.RollWindow.Skipped and ns.RollWindow.Skipped(item)
    lastReceiveLine = line
    lastReceiveHide = item ~= nil and not skipped and not YieldsRolls() and ClaimOwnWin(item)
    return lastReceiveHide
end

-- Chat filter: while the roll window is on, the game's own roll lines (who picked Need / Greed / Pass, rolled,
-- won) are hidden in every chat window; the window shows them. Other loot messages stay, except the "You receive
-- loot" line for an item you won in a roll (see HideReceivedWin).
local function Filter(_, _, msg, ...)
    if not (ns.db and ns.db.rollWindow) or not PlainString(msg) then
        return false
    end
    local p = Parse(msg)
    if p ~= nil then
        -- roll results left to another addon (Conflicts.lua): the game's own lines stay in chat. Asked only for a
        -- line that would be hidden: in a raid most loot lines are other players' loot, seen once per chat window.
        return p.kind ~= "other" and not YieldsRolls()
    end
    return HideReceivedWin(msg, (select(10, ...)))
end

-- Class color: the user's custom palette if they use one, otherwise Blizzard's standard class colors.
local function ClassColor(classFile)
    if not classFile then
        return nil
    end
    -- user-defined palettes: the "ClassColors" addon, then EllesmereUI
    if type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS[classFile] then
        return CUSTOM_CLASS_COLORS[classFile]
    end
    if type(EllesmereUI) == "table" and EllesmereUI.GetRawClassColor then
        local c = EllesmereUI.GetRawClassColor(classFile)
        if c then
            return c
        end
    end
    -- nothing installed: Blizzard's standard class colors
    return RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
end

-- ===== shared with the other files =====
ns.ClassColor, ns.DEFAULTS, ns.Emit, ns.OpenChat = ClassColor, DEFAULTS, Emit, OpenChat
ns.Filter, ns.HAS_HISTORY, ns.Parse, ns.Print = Filter, HAS_HISTORY, Parse, Print
ns.RollNumber, ns.STALE_SECONDS, ns.items = RollNumber, STALE_SECONDS, items
ns.ActiveChat, ns.ChatWindows = ActiveChat, ChatWindows
ns.CompileFormat = Compile -- a game format string as a Lua pattern (src/MasterLoot.lua)
ns.LootedItem = LootedItem -- (src/Drops.lua: loot picked up alone in a dungeon)
ns.IsSecret, ns.PlainString, ns.PlainNumber = IsSecret, PlainString, PlainNumber
