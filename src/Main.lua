-- Who Won That: event frame, slash command registration and event routing.
local ADDON, ns = ...

local ApplyDetail, DEFAULTS, Filter = ns.ApplyDetail, ns.DEFAULTS, ns.Filter
local HAS_HISTORY, HandleSlash, InAnyGroup, MarkExistingDrops = ns.HAS_HISTORY, ns.HandleSlash, ns.InAnyGroup, ns.MarkExistingDrops
local OnAddonMessage, OnDropUpdate, OnGroupChat = ns.OnAddonMessage, ns.OnDropUpdate, ns.OnGroupChat
local OnGroupRosterUpdate, OnLoot, RegisterComm, RegisterPanel = ns.OnGroupRosterUpdate, ns.OnLoot, ns.RegisterComm, ns.RegisterPanel
local SendVersionSoon, SummaryCall, UpdateGroupEvents = ns.SendVersionSoon, ns.SummaryCall, ns.UpdateGroupEvents
local addFilter = ns.addFilter

-- Settings are per character (WhoWonThatCharDB, ns.db); WhoWonThatDB (ns.accountDB) keeps what the whole account
-- shares: the run history, the wishlists (by character), boss looks, the newest version heard of, and the template a
-- new character's settings start from (the last settings used on any character).
local ACCOUNT_KEYS = { runLog = true, wishlist = true, bossLooks = true, bossLevels = true, newestVersion = true, charTemplate = true,
    conflictMarks = true }
-- Kept by each character alone, never handed to a new character through the template: the answers about features
-- another addon does too, and which of those this character was told about (see Conflicts.lua).
local CHARACTER_ONLY = { conflictChoice = true, conflictAsked = true, conflictSig = true, conflictMarks = true,
    conflictTold = true, conflictMigrated = true }

local function CopyTable(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = type(v) == "table" and CopyTable(v) or v
    end
    return out
end

-- Only the settings of a table (account data left out), as a deep copy.
local function SettingsOf(t)
    local out = {}
    for k, v in pairs(t) do
        if not ACCOUNT_KEYS[k] and not CHARACTER_ONLY[k] then
            out[k] = type(v) == "table" and CopyTable(v) or v
        end
    end
    return out
end

local function LoadSettings()
    if type(WhoWonThatDB) ~= "table" then
        WhoWonThatDB = {}
    end
    local account = WhoWonThatDB
    -- before 4.20 the settings were saved per account, next to the shared data: they become the template
    if type(account.charTemplate) ~= "table" then
        account.charTemplate = SettingsOf(account)
    end
    for k in pairs(account) do
        if not ACCOUNT_KEYS[k] then
            account[k] = nil
        end
    end
    if type(WhoWonThatCharDB) ~= "table" or next(WhoWonThatCharDB) == nil then
        WhoWonThatCharDB = CopyTable(account.charTemplate)
    end
    ns.accountDB, ns.db = account, WhoWonThatCharDB
end

local f = ns.eventFrame
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        -- First use = nothing saved yet, on this character or the account. Read before the defaults below fill the
        -- table, or every player would look like an old one. A new alt starts from the account's template (see
        -- LoadSettings), so it does not count as a new player.
        local firstUse = (type(WhoWonThatDB) ~= "table" or next(WhoWonThatDB) == nil)
            and (type(WhoWonThatCharDB) ~= "table" or next(WhoWonThatCharDB) == nil)
        LoadSettings()
        -- The setup guide is for new players; players updating from a version before it already set things up
        -- (they can open it with /wwt setup). Stays false until the guide was really shown and closed.
        if type(ns.db.setupDone) ~= "boolean" then
            ns.db.setupDone = not firstUse
        end
        -- Only a missing setting, or one of the wrong type (a hand-edited file, a very old version) that would break
        -- its control in the panel, gets the default: everything else the player chose is kept as it is.
        for k, v in pairs(DEFAULTS) do
            if type(ns.db[k]) ~= type(v) then
                ns.db[k] = v
            end
        end
        -- leftovers of old test versions: no longer used, so they do not stay in the saved file
        -- (and the settings of the chat block, which the roll window replaced in 4.10)
        for _, k in ipairs({ "boot", "mainLoaded", "debug", "schema", "transmog", "errors", "strings", "colors",
            "frame", "format", "hideOthers", "classColors", "header", "hideWhenAnnounced", "layout", "chatBlock", "hintSeen",
            "rolls", "need", "greed", "de", "pass", "wins" }) do
            ns.db[k] = nil
        end
        -- the "Only my wins" announce mode was removed; saved "mine" becomes "all" (accepted by the author:
        -- such players opted into announcing, and duplicates are prevented by the coordination)
        if ns.db.announce == "mine" then
            ns.db.announce = "all"
        elseif ns.db.announce ~= "all" then
            ns.db.announce = "off"
        end
        if ns.db.summary ~= "off" and ns.db.summary ~= "mine" and ns.db.summary ~= "everyone" then
            ns.db.summary = DEFAULTS.summary
        end
        if ns.db.autoUnusable ~= "off" and ns.db.autoUnusable ~= "greed" and ns.db.autoUnusable ~= "pass" then
            ns.db.autoUnusable = DEFAULTS.autoUnusable
        end
        if ns.db.autoMarkedJunk ~= "off" and ns.db.autoMarkedJunk ~= "greed" and ns.db.autoMarkedJunk ~= "pass" then
            ns.db.autoMarkedJunk = DEFAULTS.autoMarkedJunk
        end
        if ns.db.autoRunes ~= "off" and ns.db.autoRunes ~= "greed" and ns.db.autoRunes ~= "pass" then
            ns.db.autoRunes = DEFAULTS.autoRunes
        end
        if type(ns.db.autoGreedBelow) ~= "number" or ns.db.autoGreedBelow < 0 then
            ns.db.autoGreedBelow = 0
        end
        -- 4.24.4 turned auto Greed below 1 gold on by default: players who still had it at the old default (off)
        -- get it once; anyone who turns it off again keeps it off.
        if ns.db.cheapGreedOn ~= true then
            if ns.db.autoGreedBelow == 0 then
                ns.db.autoGreedBelow = DEFAULTS.autoGreedBelow
            end
            ns.db.cheapGreedOn = true
        end
        -- 4.27.2: the same once more for everyone still on 0 (players who updated while the first one-time switch
        -- did not reach them, or who never saw the setting); turning it off afterwards sticks.
        if ns.db.cheapGreedDefault ~= true then
            if ns.db.autoGreedBelow == 0 then
                ns.db.autoGreedBelow = DEFAULTS.autoGreedBelow
            end
            ns.db.cheapGreedDefault = true
        end
        -- 4.27.3: auto Greed on items your class cannot use and on junk is on by default; players still on the
        -- old defaults (off) get it once, a later choice sticks.
        if ns.db.autoDefaultsOn ~= true then
            if ns.db.autoUnusable == "off" then
                ns.db.autoUnusable = DEFAULTS.autoUnusable
            end
            ns.db.autoJunk = true
            ns.db.autoDefaultsOn = true
        end
        -- 4.29.19.16: the roll on scourgestones and runes is on by default; players still on the old default (off,
        -- 4.29.19.15) get it once, a later choice sticks.
        if ns.db.autoRunesDefault ~= true then
            if ns.db.autoRunes == "off" then
                ns.db.autoRunes = DEFAULTS.autoRunes
            end
            ns.db.autoRunesDefault = true
        end
        if type(ns.db.autoDelay) ~= "number" or ns.db.autoDelay < 3 or ns.db.autoDelay > 60 then
            ns.db.autoDelay = DEFAULTS.autoDelay
        end
        if ns.db.summaryPos ~= nil and type(ns.db.summaryPos) ~= "table" then
            ns.db.summaryPos = nil
        end
        if ns.db.summaryBtnPos ~= nil and type(ns.db.summaryBtnPos) ~= "table" then
            ns.db.summaryBtnPos = nil
        end
        if ns.db.rollWinPos ~= nil and type(ns.db.rollWinPos) ~= "table" then
            ns.db.rollWinPos = nil
        end
        -- the roll window had its own size (Ctrl + mouse wheel): gone. Its saved place was in that size's units.
        if ns.db.rollWinScale ~= nil then
            local k, p = tonumber(ns.db.rollWinScale), ns.db.rollWinPos
            if k and p and type(p.x) == "number" and type(p.y) == "number" then p.x, p.y = p.x * k, p.y * k end
            ns.db.rollWinScale = nil
        end
        if ns.db.rollBtnPos ~= nil and type(ns.db.rollBtnPos) ~= "table" then
            ns.db.rollBtnPos = nil
        end
        if ns.db.toastPos ~= nil and type(ns.db.toastPos) ~= "table" then
            ns.db.toastPos = nil
        end
        SummaryCall(ns.RunLog.Init) -- the saved run in progress and the run history
        ApplyDetail()
        -- no switches in the panel for these: always the intended behavior
        ns.db.byBoss, ns.db.flagUnusable = true, true
        SummaryCall(ns.Conflicts.Apply) -- the player's choices about other addons, before their own login code
        RegisterPanel()
        RegisterComm() -- addon message prefix "WWT" (skipped quietly if the API is missing)
        ns.Specs.Start() -- group members' talent specs, for the off-spec flag
        ns.SharedPrices.Start() -- the newest auction scans in the group
        f:UnregisterEvent("ADDON_LOADED") -- only ours is needed; stop hearing about every other addon
    elseif event == "PLAYER_LOGIN" then
        f:UnregisterEvent("PLAYER_LOGIN")
        -- seen in game: login arrived with no settings loaded, so load them now
        if not ns.db then f:GetScript("OnEvent")(f, "ADDON_LOADED", ADDON) end
        if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
            -- entry in the minimap addon menu: the loot book, like the minimap button
            AddonCompartmentFrame:RegisterAddon({
                text = "Monra - Who Won That",
                icon = "Interface/AddOns/WhoWonThat/icon.tga",
                notCheckable = true,
                func = function() SummaryCall(ns.LootBook.Toggle) end,
            })
        end
        SummaryCall(ns.Conflicts.Apply) -- the choices again, now that the other addons have started (the shared window asks and tells)
        ns.RegisterMovers() -- after every addon has loaded, so the UI addons' mover screens exist
        SummaryCall(ns.MinimapButton.Apply)
        ns.RemindNewerVersion() -- a newer version heard of in an earlier session
        if ns.commReady then
            ns.StartVersionCheck() -- tells the guild which version we run, so an outdated copy can notice
        end
        if not ns.db.setupDone then
            ns.ShowSetupSoon() -- first use: the setup guide (it also introduces the roll window)
        elseif not ns.db.windowHintSeen and C_Timer and C_Timer.After then
            C_Timer.After(4, function()
                if not ns.db.windowHintSeen then
                    ns.WindowIntro()
                end
            end)
        end
        if addFilter then
            addFilter("CHAT_MSG_LOOT", Filter)
        end
        if HAS_HISTORY then
            MarkExistingDrops()
            if C_Timer and C_Timer.After then
                C_Timer.After(3, MarkExistingDrops) -- the history is sometimes ready only a moment after login
            end
            f:RegisterEvent("LOOT_HISTORY_UPDATE_DROP")
        end
        -- without the loot history: rolls are assembled from chat; with it: the roll window watches for the
        -- extra roll the game makes after a tie
        f:RegisterEvent("CHAT_MSG_LOOT")
        UpdateGroupEvents() -- to see announcements made by other players (only when announcing)
        ns.wasInGroup = InAnyGroup()
        f:RegisterEvent("GROUP_ROSTER_UPDATE") -- leaving a group resets the announcement state
        if ns.commReady then
            f:RegisterEvent("CHAT_MSG_ADDON") -- claims and version messages of other members' addons
        end
        -- dungeon summary window: instance runs and the end of a dungeon (PLAYER_ENTERING_WORLD also sends the
        -- version message when already grouped: login, /reload). Events this client does not know are skipped
        -- (RegisterEvent raises an error for an unknown event).
        for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_END",
            "BOSS_KILL", "CHAT_MSG_COMBAT_HOSTILE_DEATH", "LFG_COMPLETION_REWARD", "CHALLENGE_MODE_COMPLETED", "SCENARIO_COMPLETED",
            "START_LOOT_ROLL", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_LOGOUT",
            "PARTY_LOOT_METHOD_CHANGED" }) do
            pcall(f.RegisterEvent, f, ev)
        end
        SummaryCall(ns.Summary.OnZone)
        SummaryCall(ns.RollWindow.OnZone)
        local qtp = _G.QuestTrackerProAPI
        if type(qtp) == "table" then
            if type(qtp.OnThemeChanged) == "function" then
                pcall(qtp.OnThemeChanged, function()
                    SummaryCall(ns.Theme.ForgetFollowed) -- the kept companion accent is out of date
                    if ns.db and ns.db.accent == "qtp" then
                        SummaryCall(ns.Theme.Restyle)
                        SummaryCall(ns.Summary.Refresh)
                        SummaryCall(ns.LootBook.Refresh)
                    end
                end)
            end
            if type(qtp.OnQuestLogChanged) == "function" then
                pcall(qtp.OnQuestLogChanged, function()
                    if ns.LootBook and ns.LootBook.OnQuestChanged then
                        SummaryCall(ns.LootBook.OnQuestChanged)
                    end
                end)
            end
        end
        -- Monra Bag System's accent, followed live while the "mbs" accent is chosen (a loop back through its own
        -- "Who Won That" accent ends in Theme's resolving guard and the restyle guard)
        local mbs = _G.MonraBagSystemAPI
        if type(mbs) == "table" and type(mbs.OnThemeChanged) == "function" then
            pcall(mbs.OnThemeChanged, function()
                SummaryCall(ns.Theme.ForgetFollowed)
                if ns.db and ns.db.accent == "mbs" then
                    SummaryCall(ns.Theme.Restyle)
                    SummaryCall(ns.Summary.Refresh)
                    SummaryCall(ns.LootBook.Refresh)
                end
            end)
        end
    elseif event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" or event == "CHAT_MSG_RAID"
        or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_INSTANCE_CHAT"
        or event == "CHAT_MSG_INSTANCE_CHAT_LEADER" then
        OnGroupChat(arg1, arg2)
    elseif event == "CHAT_MSG_ADDON" then
        OnAddonMessage(arg1, arg2, arg3, arg4) -- prefix, text, channel, sender
    elseif event == "PLAYER_ENTERING_WORLD" then
        if ns.commReady and InAnyGroup() then
            SendVersionSoon()
        end
        SummaryCall(ns.Summary.OnZone)
        SummaryCall(ns.RollWindow.OnZone) -- after the summary, which starts the run the board belongs to
        SummaryCall(ns.MasterLoot.OnEnteringWorld, arg1) -- isInitialLogin
    elseif event == "PARTY_LOOT_METHOD_CHANGED" then
        SummaryCall(ns.MasterLoot.OnChanged)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        SummaryCall(ns.Summary.OnZone)
        SummaryCall(ns.RollWindow.OnZone)
    elseif event == "START_LOOT_ROLL" then
        SummaryCall(ns.RollWindow.OnStartRoll, arg1, arg2) -- rollID, rollTime
        SummaryCall(ns.SharedPrices.OnRoll, arg1)
    elseif event == "ENCOUNTER_END" then
        SummaryCall(ns.Summary.OnEncounterEnd, arg1, arg5, arg2) -- encounterID, name, difficultyID, groupSize, success
    elseif event == "BOSS_KILL" then
        -- backup: on some dungeons ENCOUNTER_END never fires (same kill twice is harmless, the run ends once)
        SummaryCall(ns.Summary.OnEncounterEnd, arg1, 1, arg2) -- encounterID, name
    elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
        SummaryCall(ns.Summary.OnDeathMessage, arg1)
    elseif event == "LFG_COMPLETION_REWARD" or event == "CHALLENGE_MODE_COMPLETED" or event == "SCENARIO_COMPLETED" then
        SummaryCall(ns.Summary.OnCompleted, event)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local grouped = ns.wasInGroup
        OnGroupRosterUpdate()
        if grouped and not ns.wasInGroup then
            SummaryCall(ns.Summary.OnGroupLeft)
        else
            SummaryCall(ns.Summary.OnRosterUpdate)
        end
        SummaryCall(ns.MasterLoot.OnRoster)
    elseif event == "PLAYER_LOGOUT" then
        SummaryCall(ns.RunLog.Stamp) -- also on /reload: the saved run can pick up where it was
        ns.accountDB.charTemplate = SettingsOf(ns.db) -- a new character starts from these settings
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        SummaryCall(ns.SnapPixelLines) -- the flat edges stay one screen pixel thick at the new scale
    elseif event == "LOOT_HISTORY_UPDATE_DROP" then
        OnDropUpdate(arg1, arg2)
    elseif event == "CHAT_MSG_LOOT" then
        SummaryCall(ns.OnSoloLoot, arg1)
        if HAS_HISTORY then
            SummaryCall(ns.RollWindow.OnChatLoot, arg1)
        else
            OnLoot(arg1)
        end
    end
end)

SLASH_WHOWONTHAT1 = "/wwt"
SLASH_WHOWONTHAT2 = "/whowonthat"
SlashCmdList["WHOWONTHAT"] = function(input)
    if ns.db then
        HandleSlash(input)
    end
end

-- Public read/integration bridge for companion addons (e.g. Quest Tracker Pro).
_G.WhoWonThatAPI = {
    version = 1,
    conflictProtocol = 1,
    -- The features another addon does too and who does them now (a new array on every call):
    -- { feature, owner, off, auto, note } (owner / off = addon folder names; auto = false when the player chose).
    GetHandledConflicts = function()
        local out = {}
        if ns.Conflicts then
            for _, e in ipairs(ns.Conflicts.List()) do
                out[#out + 1] = { feature = e.feature, owner = e.owner, off = e.off, auto = e.auto, note = e.note }
            end
        end
        return out
    end,
    IsWished = function(item)
        return ns.Wishlist and ns.Wishlist.Has(item) or false
    end,
    GetWishlist = function()
        return ns.Wishlist and ns.Wishlist.ListCopy and ns.Wishlist.ListCopy() or {}
    end,
    OnWishlistChanged = function(fn)
        if ns.Wishlist and ns.Wishlist.OnChange then
            ns.Wishlist.OnChange(fn)
        end
    end,
    GetDungeonLoot = function(instanceName)
        return ns.LootTable and ns.LootTable.DungeonInfo and ns.LootTable.DungeonInfo(instanceName) or nil
    end,
    GetBossWishlist = function(npcID)
        if type(npcID) ~= "number" or not (ns.LootTable and ns.Wishlist) then
            return nil
        end
        local items = ns.LootTable.Boss(nil, npcID)
        if not items then
            return nil
        end
        local out
        for _, id in ipairs(items) do
            if ns.Wishlist.Has(id) then
                local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local ok, name, link = pcall(getInfo or function() end, id)
                if not (ok and type(name) == "string") and C_Item and C_Item.RequestLoadItemDataByID then
                    pcall(C_Item.RequestLoadItemDataByID, id)
                end
                out = out or {}
                out[#out + 1] = { id = id, name = ok and name or nil, link = ok and link or nil }
            end
        end
        return out
    end,
    IsBossNPC = function(npcID)
        return ns.LootTable and ns.LootTable.IsBossNPC and ns.LootTable.IsBossNPC(npcID) or false
    end,
    OpenDungeon = function(instanceName)
        if ns.LootBook and ns.LootBook.OpenDungeon then
            SummaryCall(ns.LootBook.OpenDungeon, instanceName)
        elseif ns.LootBook and ns.LootBook.Show then
            SummaryCall(ns.LootBook.Show)
        end
    end,
    -- The Loot Book on a boss's page (or its dungeon's, when the book does not know that boss).
    OpenBoss = function(instanceName, bossName, npcID)
        if ns.LootBook and ns.LootBook.OpenBoss then
            SummaryCall(ns.LootBook.OpenBoss, instanceName, bossName, npcID)
        elseif ns.LootBook and ns.LootBook.Show then
            SummaryCall(ns.LootBook.Show)
        end
    end,
    GetItemValue = function(link)
        if ns.ItemPrice then
            return ns.ItemPrice(link, true)
        end
        return nil
    end,
    FormatMoney = function(copper)
        return ns.FormatMoney and ns.FormatMoney(copper) or tostring(copper or 0)
    end,
    RegisterEndOfRun = function(fn)
        if ns.RegisterEndOfRun then
            ns.RegisterEndOfRun(fn)
        end
    end,
    GetTheme = function()
        if ns.Theme then
            local r, g, b = ns.Theme.Accent()
            local fp, ff = ns.Theme.FontInfo()
            return { kind = ns.Theme.Kind(), accent = { r, g, b, 1 }, fontPath = fp, fontFlags = ff }
        end
        return nil
    end,
    OnThemeChanged = function(fn)
        if ns.Theme and ns.Theme.OnRestyle and type(fn) == "function" then
            ns.Theme.OnRestyle(fn)
        end
    end,
    IsSummaryButtonShown = function()
        return ns.summaryBtn ~= nil and ns.summaryBtn:IsShown() == true
    end,
}
