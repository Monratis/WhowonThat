-- Who Won That: features another addon does too (cross-addon conflict protocol 1).
--  * Monra Bag System and Quest Tracker Pro (the author's companion addons): one owner per feature, decided by the
--    shared owner list. Who Won That leaves its copy out by itself while the owner does it, and takes it back as
--    soon as the owner is gone or its option is off. Never a question; one chat line per character the first time.
--  * Any other addon: never decided alone. The player is asked once per character who does each feature, Who Won
--    That or the other addon; until they answer, Who Won That keeps its default. The answer can be changed on the
--    Integrations page or with /wwt conflicts.
-- WhoWonThatAPI.GetHandledConflicts() hands the list in effect to other addons and conflict-checking tools.
local _, ns = ...

local L = ns.L

local C = {}
local ME = "WhoWonThat"

-- A function of another addon's API table, called safely: its first two results, or nil when it is missing or fails.
local function Call(api, fn, ...)
    if type(api) == "table" and type(api[fn]) == "function" then
        local ok, a, b = pcall(api[fn], ...)
        if ok then
            return a, b
        end
    end
    return nil
end

-- Whether an addon is loaded; true when this client cannot tell (its settings were found, so it is there).
local function Loaded(folder)
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if type(isLoaded) ~= "function" then
        return true
    end
    local ok, loaded = pcall(isLoaded, folder)
    return not ok or loaded == true or loaded == 1
end

-- ===== between the companion addons: automatic, by the owner list =====
local SIBLINGS = {
    {
        feature = "tooltip.bankCount", owner = "MonraBagSystem", ownerName = "Monra Bag System", label = "cf_bank_count",
        note = "The Loot Book leaves out its bank count while Monra Bag System's item tooltips show it.",
        active = function()
            return Call(_G.MonraBagSystemAPI, "ShowsBankCountTooltip") == true
        end,
    },
    {
        feature = "tooltip.partyQuestProgress", owner = "QuestTrackerPro", ownerName = "Quest Tracker Pro",
        label = "cf_party_quests",
        note = "Party members whose quest progress Quest Tracker Pro's item tooltip lists are not repeated.",
        active = function()
            return type(_G.QuestTrackerProAPI) == "table"
        end,
    },
}

-- ===== other addons: the player's choice =====
-- EllesmereUI's roll list settings: through its own options entry, else straight from its saved profile (read before
-- its login code, so a choice applies without a /reload).
local function EuiRolls()
    local rolls = type(_G.EllesmereUI) == "table" and _G.EllesmereUI._LootRolls
    local cfg = Call(rolls, "Cfg")
    if type(cfg) == "table" then
        return cfg
    end
    local ok, p = pcall(function()
        local db = _G.EllesmereUIDB
        return db.profiles[db.activeProfile or "Default"].addons.EllesmereUIQoL.lootRolls
    end)
    return ok and type(p) == "table" and p or nil
end

local function EuiApply()
    Call(type(_G.EllesmereUI) == "table" and _G.EllesmereUI._LootRolls, "Apply")
end

-- ElvUI's character settings (its loot roll bars are a per-character option).
local function ElvGeneral()
    local engine = type(_G.ElvUI) == "table" and _G.ElvUI[1]
    local ok, general = pcall(function() return engine.private.general end)
    return ok and type(general) == "table" and general or nil
end

local function AuctionatorConfig()
    local config = type(_G.Auctionator) == "table" and _G.Auctionator.Config
    return type(config) == "table" and type(config.Get) == "function" and type(config.Options) == "table" and config or nil
end

-- key:       stable id of the choice (saved per character);
-- feature:   the protocol's feature id (what Who Won That's code asks Yields about);
-- addon:     the other addon's folder; name: how it is shown;
-- profile:   its settings table, nil when it is not there;
-- on:        does it do the feature now;
-- save/off/restore: turn its side off when the player picks Who Won That, and give the old value back later
--            (left out when its side is shared by every tooltip and cannot be turned off for ours alone);
-- account:   its setting is shared by all characters: the old value is kept account-wide;
-- reload:    a change takes effect only after a /reload;
-- undecided: before the player answers, "them" (Who Won That's default is to step aside: only one addon can
--            take over the game's roll popups) or "both" (Who Won That's default is to keep its own);
-- ours:      is Who Won That's side on.
local EXTERNAL = {
    {
        key = "rollButtons_eui", feature = "roll.buttons", addon = "EllesmereUIQoL", name = "EllesmereUI",
        label = "cf_roll_buttons", profile = EuiRolls, account = true, reload = true, undecided = "them",
        on = function(p) return p.enabled == true end,
        save = function(p) return p.enabled end,
        off = function(p) p.enabled = false end,
        restore = function(p, v) p.enabled = v end,
        ours = function() return ns.db.rollWindow ~= false and ns.db.rollButtons ~= false end,
    },
    {
        key = "rollButtons_elvui", feature = "roll.buttons", addon = "ElvUI", name = "ElvUI",
        label = "cf_roll_buttons", profile = ElvGeneral, reload = true, undecided = "them",
        on = function(p) return p.lootRoll == true end,
        save = function(p) return p.lootRoll end,
        off = function(p) p.lootRoll = false end,
        restore = function(p, v) p.lootRoll = v end,
        ours = function() return ns.db.rollWindow ~= false and ns.db.rollButtons ~= false end,
    },
    {
        -- The roll window is what the player installed Who Won That for: never left out unasked.
        key = "rollResults_eui", feature = "roll.window", addon = "EllesmereUIQoL", name = "EllesmereUI",
        label = "cf_roll_window", profile = EuiRolls, account = true, undecided = "both", refresh = EuiApply,
        on = function(p) return p.enabled == true and (p.showRollList ~= false or p.showWinner ~= false) end,
        save = function(p) return { list = p.showRollList, winner = p.showWinner } end,
        off = function(p) p.showRollList, p.showWinner = false, false end,
        restore = function(p, v)
            if type(v) == "table" then
                p.showRollList, p.showWinner = v.list, v.winner
            end
        end,
        ours = function() return ns.db.rollWindow ~= false end,
    },
    {
        key = "itemValue_auctionator", feature = "tooltip.itemValue", addon = "Auctionator", name = "Auctionator",
        label = "cf_item_value", profile = AuctionatorConfig, undecided = "both",
        on = function(p)
            local ok, shown = pcall(p.Get, p.Options.AUCTION_TOOLTIPS)
            return ok and shown == true
        end,
        ours = function() return true end,
    },
    {
        key = "itemValue_tsm", feature = "tooltip.itemValue", addon = "TradeSkillMaster", name = "TradeSkillMaster",
        label = "cf_item_value", undecided = "both",
        profile = function() return type(_G.TSM_API) == "table" and _G.TSM_API or nil end,
        on = function() return true end,
        ours = function() return true end,
    },
}
local byKey = {}
for _, e in ipairs(EXTERNAL) do
    byKey[e.key] = e
end

-- Per character: { [key] = "us" | "them" }, and the keys already asked about.
local function Store(name)
    if type(ns.db[name]) ~= "table" then
        ns.db[name] = {}
    end
    return ns.db[name]
end

-- The other addon's values before Who Won That turned them off: account-wide for a setting all characters share.
local function Marks(e)
    local owner = e.account and ns.accountDB or ns.db
    if type(owner.conflictMarks) ~= "table" then
        owner.conflictMarks = {}
    end
    return owner.conflictMarks
end

local function ProfileOf(e)
    if not Loaded(e.addon) then
        return nil
    end
    local ok, p = pcall(e.profile)
    return ok and p or nil
end

local function TheirsOn(e, p)
    local ok, on = pcall(e.on, p)
    return ok and on == true
end

local function Choice(e)
    return ns.db and type(ns.db.conflictChoice) == "table" and ns.db.conflictChoice[e.key] or nil
end

-- Their setting for this character's choice. Returns true when it changed.
local function ApplyOne(e, p)
    if not e.off then
        return false
    end
    local marks = Marks(e)
    local before = TheirsOn(e, p)
    if Choice(e) == "us" then
        if before then
            if marks[e.key] == nil then
                local ok, v = pcall(e.save, p)
                marks[e.key] = ok and v or nil
            end
            pcall(e.off, p)
        end
    elseif marks[e.key] ~= nil then
        pcall(e.restore, p, marks[e.key])
        marks[e.key] = nil
    end
    local changed = before ~= TheirsOn(e, p)
    if changed and e.refresh then
        pcall(e.refresh)
    end
    return changed
end

-- Every choice for this character: at load (before the other addons' login code) and again at login.
function C.Apply()
    if not ns.db then
        return
    end
    for _, e in ipairs(EXTERNAL) do
        local p = ProfileOf(e)
        if p then
            ApplyOne(e, p)
        end
    end
end

-- Should Who Won That's copy of a feature stay quiet now? (Asked by the features themselves, at run time.)
function C.Yields(feature)
    if not ns.db then
        return false
    end
    for _, s in ipairs(SIBLINGS) do
        if s.feature == feature then
            local ok, on = pcall(s.active)
            if ok and on then
                return true
            end
        end
    end
    for _, e in ipairs(EXTERNAL) do
        if e.feature == feature then
            local p = ProfileOf(e)
            if p and TheirsOn(e, p) then
                local choice = Choice(e)
                if choice == "them" or (choice == nil and e.undecided == "them") then
                    return true
                end
            end
        end
    end
    return false
end

-- who: "us" or "them". Returns true when a /reload is needed.
function C.Choose(key, who)
    local e = byKey[key]
    local p = e and ProfileOf(e)
    if not p or (who ~= "us" and who ~= "them") then
        return false
    end
    Store("conflictChoice")[key] = who
    return ApplyOne(e, p) and e.reload == true
end

-- The entries in effect now, as the protocol describes them (a new table on every call).
function C.List()
    local list = {}
    if not ns.db then
        return list
    end
    for _, s in ipairs(SIBLINGS) do
        local ok, on = pcall(s.active)
        if ok and on then
            list[#list + 1] = { feature = s.feature, owner = s.owner, off = ME, auto = true, note = s.note,
                label = s.label, ownerName = s.ownerName }
        end
    end
    for _, e in ipairs(EXTERNAL) do
        local p = ProfileOf(e)
        if p then
            local choice, theirs = Choice(e), TheirsOn(e, p)
            local entry
            if choice == "us" and e.off and Marks(e)[e.key] ~= nil then
                entry = { owner = ME, off = e.addon, auto = false, ownerName = "Who Won That", offName = e.name,
                    note = e.name .. "'s copy is off on this character: the player picked Who Won That." }
            elseif theirs and choice == "them" then
                entry = { owner = e.addon, off = ME, auto = false, ownerName = e.name,
                    note = "Who Won That's copy is off: the player picked " .. e.name .. "." }
            elseif theirs and choice == nil and e.undecided == "them" then
                entry = { owner = e.addon, off = ME, auto = true, ownerName = e.name,
                    note = "Who Won That's default: it steps aside while " .. e.name .. " does it (not asked yet)." }
            end
            if entry then
                entry.feature, entry.label, entry.key = e.feature, e.label, e.key
                list[#list + 1] = entry
            end
        end
    end
    return list
end

-- External features another loaded addon has. askable: only those both sides do now and the player was never asked.
local function Open(askable)
    local list = {}
    local asked = Store("conflictAsked")
    for _, e in ipairs(EXTERNAL) do
        local p = ProfileOf(e)
        if p then
            local ok, mine = pcall(e.ours)
            local both = ok and mine and TheirsOn(e, p)
            if not askable or (both and Choice(e) == nil and not asked[e.key]) then
                list[#list + 1] = e
            end
        end
    end
    return list
end

-- One line per entry, for chat and the Integrations page.
function C.Lines()
    local lines = {}
    for _, entry in ipairs(C.List()) do
        local id = not entry.auto and "cf_line_choice" or (entry.key and "cf_line_default" or "cf_line_auto")
        lines[#lines + 1] = L(id, L(entry.label), entry.ownerName or entry.owner)
    end
    -- features both addons keep doing (the player kept both, or was not asked yet)
    for _, e in ipairs(Open(false)) do
        local p = ProfileOf(e)
        local choice = Choice(e)
        if p and TheirsOn(e, p) and (choice == nil and e.undecided == "both" or choice == "us" and not e.off) then
            lines[#lines + 1] = L("cf_line_both", L(e.label), e.name)
        end
    end
    return lines
end

function C.HasChoices()
    return #Open(false) > 0
end

-- ===== the choice window =====
local ROW = 26
local win

local function Reload()
    if C_UI and C_UI.Reload then
        C_UI.Reload()
    elseif ReloadUI then
        ReloadUI()
    end
end

local function PickButton(parent)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(110, 20)
    return b
end

local function BuildWindow()
    local f = CreateFrame("Frame", "WhoWonThatConflicts", UIParent, "BasicFrameTemplateWithInset")
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "WhoWonThatConflicts")
    end
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.title:SetPoint("TOP", 0, -5)
    f.title:SetText("Who Won That")
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOPLEFT", 16, -34)
    f.text:SetPoint("RIGHT", -16, 0)
    f.text:SetJustifyH("LEFT")
    f.rows = {}
    f.apply = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.apply:SetSize(160, 22)
    f.apply:SetPoint("BOTTOM", 0, 12)
    f.apply:SetText(L("cf_apply"))
    return f
end

-- Rows: the feature, then [Who Won That] [the other addon]; the picked side is lit and green.
local function Show(list)
    if #list == 0 or not CreateFrame then
        return
    end
    win = win or BuildWindow()
    local f = win
    local names, seen = {}, {}
    for _, e in ipairs(list) do
        if not seen[e.name] then
            seen[e.name] = true
            names[#names + 1] = e.name
        end
    end
    f.text:SetText(L("cf_ask", table.concat(names, ", "), ns.CODES.title .. "/wwt conflicts|r"))
    f:SetSize(520, 110 + #list * ROW + 40)
    local picked = {}
    for _, row in ipairs(f.rows) do
        row:Hide()
    end
    for i, e in ipairs(list) do
        local row = f.rows[i]
        if not row then
            row = CreateFrame("Frame", nil, f)
            row:SetSize(488, ROW)
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.label:SetPoint("LEFT", 0, 0)
            row.them = PickButton(row)
            row.them:SetPoint("RIGHT", 0, 0)
            row.us = PickButton(row)
            row.us:SetPoint("RIGHT", row.them, "LEFT", -4, 0)
            f.rows[i] = row
        end
        row:SetPoint("TOPLEFT", 16, -94 - (i - 1) * ROW)
        row.label:SetText(L(e.label) .. " (" .. e.name .. ")")
        local function Paint(button, text, on)
            button:SetText((on and "|cff40ff40" or "|cff909090") .. text .. "|r")
            if on then
                button:LockHighlight()
            else
                button:UnlockHighlight()
            end
        end
        local function Mark()
            Paint(row.us, "Who Won That", picked[e.key] == "us")
            Paint(row.them, e.name, picked[e.key] == "them")
        end
        -- what runs now: the saved choice, else the default
        picked[e.key] = Choice(e) or (e.undecided == "them" and "them" or "us")
        row.us:SetScript("OnClick", function() picked[e.key] = "us"; Mark() end)
        row.them:SetScript("OnClick", function() picked[e.key] = "them"; Mark() end)
        Mark()
        row:Show()
    end
    f.apply:SetScript("OnClick", function()
        local reload = false
        for _, e in ipairs(list) do
            if C.Choose(e.key, picked[e.key]) then
                reload = true
            end
        end
        f:Hide()
        if reload then
            ns.Print(L("cf_reload"))
            Reload()
        end
    end)
    f:Show()
end
C.Window = function() return win end

-- From /wwt conflicts and the Integrations page: every feature another loaded addon shares, to change the choice.
function C.OpenChoices()
    Show(Open(false))
end

-- Asked once per character: the features both sides do now that were never asked about. Waits for the setup guide
-- and for combat to end.
function C.AskUndecided()
    if not ns.db then
        return
    end
    local list = Open(true)
    if #list == 0 then
        return
    end
    if ns.db.setupDone == false or (InCombatLockdown and InCombatLockdown()) then
        if C_Timer and C_Timer.After then
            C_Timer.After(5, C.AskUndecided)
        end
        return
    end
    local asked = Store("conflictAsked")
    for _, e in ipairs(list) do
        asked[e.key] = true
    end
    Show(list)
end

-- ===== the chat line for an automatic one, once per character =====
local function SignatureSet()
    local set = {}
    if type(ns.db.conflictSig) == "string" then
        for key in ns.db.conflictSig:gmatch("[^;]+") do
            set[key] = true
        end
    end
    return set
end

function C.Notice()
    if not ns.db then
        return
    end
    local seen = SignatureSet()
    local changed = false
    for _, entry in ipairs(C.List()) do
        if entry.auto and entry.off == ME and not entry.key then
            local key = entry.feature .. ">" .. entry.owner
            if not seen[key] then
                seen[key] = true
                changed = true
                ns.Print(L("cf_notice", L(entry.label), entry.ownerName, ns.CODES.title .. "/wwt conflicts|r"))
            end
        end
    end
    if changed then
        local keys = {}
        for key in pairs(seen) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        ns.db.conflictSig = table.concat(keys, ";")
    end
end

-- /wwt conflicts: the list in chat; "/wwt conflicts choose" opens the choice window.
function C.Slash(rest)
    if rest == "choose" then
        if C.HasChoices() then
            C.OpenChoices()
        else
            ns.Print(L("cf_none"))
        end
        return
    end
    local lines = C.Lines()
    ns.Print(L("cf_title") .. ":")
    if #lines == 0 then
        ns.Print(L("cf_none"))
    end
    for _, line in ipairs(lines) do
        ns.Print("  " .. line)
    end
    if C.HasChoices() then
        ns.Print(L("cf_hint", ns.CODES.title .. "/wwt conflicts choose|r"))
    end
end

-- At login, once the other addons have started: the chat line, then the question.
function C.Start()
    C.Apply()
    if C_Timer and C_Timer.After then
        C_Timer.After(5, function() ns.SummaryCall(C.Notice) end)
        C_Timer.After(7, function() ns.SummaryCall(C.AskUndecided) end)
    else
        C.Notice()
        C.AskUndecided()
    end
end

-- ===== shared with the other files =====
C.SIBLINGS, C.EXTERNAL = SIBLINGS, EXTERNAL
ns.Conflicts = C
