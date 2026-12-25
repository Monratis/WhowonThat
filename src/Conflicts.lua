-- Who Won That: what it does that other addons do too. Deciding, asking, turning theirs off and giving it back is
-- Monra - Libraries' job (MonraConflicts); here are only our features, the rules about other addons and our saved
-- fields. /wwt conflicts opens the shared "who does what" window.
local _, ns = ...

local L = ns.L

local C = {}
local ME = "WhoWonThat"

-- A function of another addon's API table, called safely.
local function Call(api, fn, ...)
    if type(api) == "table" and type(api[fn]) == "function" then
        local ok, a, b = pcall(api[fn], ...)
        if ok then
            return a, b
        end
    end
    return nil
end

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
        key = "rollButtons_gw2", feature = "roll.buttons", addon = "GW2_UI", name = "GW2 UI", suite = "lootroll",
        label = "cf_roll_buttons", account = true, undecided = "them",
        ours = function() return ns.db.rollWindow ~= false and ns.db.rollButtons ~= false end,
    },
    {
        key = "rollButtons_tukui", feature = "roll.buttons", addon = "Tukui", name = "Tukui", suite = "lootroll",
        label = "cf_roll_buttons", undecided = "them",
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
    {
        key = "itemValue_auctioneer", feature = "tooltip.itemValue", addon = "Auc-Advanced", name = "Auctioneer",
        label = "cf_item_value", undecided = "both",
        profile = function() return type(_G.AucAdvanced) == "table" and _G.AucAdvanced or nil end,
        on = function() return true end,
        ours = function() return true end,
    },
}
local LABELS = { ["tooltip.bankCount"] = "cf_bank_count", ["tooltip.partyQuestProgress"] = "cf_party_quests",
    ["roll.buttons"] = "cf_roll_buttons", ["roll.window"] = "cf_roll_window", ["tooltip.itemValue"] = "cf_item_value" }

local FEATURES, RULES = {}, {}
for feature, key in pairs(LABELS) do
    FEATURES[feature] = { label = function() return L(key) end }
end
for _, e in ipairs(EXTERNAL) do
    FEATURES[e.feature].on = function()
        local ok, on = pcall(e.ours)
        return ok and on
    end
    local rule = {
        id = e.key, feature = e.feature, addon = e.addon, name = e.name, profile = e.profile,
        on = function(p) return e.on(p) == true end,
        save = e.save, off = e.off, restore = e.restore, refresh = e.refresh, reload = e.reload,
        perCharacter = not e.account,
        undecided = e.undecided == "them" and "yield" or "both",
    }
    -- a whole interface: its switches come from MonraSuites; without them the rule is left out
    if not e.suite then
        RULES[#RULES + 1] = rule
    elseif MonraSuites and MonraSuites.Rule(e.addon, e.suite, rule) then
        e.profile, e.on = rule.profile, rule.on
        RULES[#RULES + 1] = rule
    end
end

local VIEW = { choices = "conflictChoice", asked = "conflictAsked", told = "conflictTold", marks = "conflictMarks",
    center = "centerStore", migrated = "conflictMigrated" }
local ACCOUNT_VIEW = { marks = "conflictMarks", migrated = "conflictMigrated" }

local provider = MonraConflicts:New({
    folder = ME, title = "Monra - Who Won That", command = "/wwt conflicts",
    store = function() return ns.db and MonraConflicts.View(ns.db, VIEW) end,
    accountStore = function() return ns.accountDB and MonraConflicts.View(ns.accountDB, ACCOUNT_VIEW) end,
    -- what this character was told already, saved before the engine as "feature>owner;..."
    migrate = function(store)
        local told = {}
        for key in tostring(ns.db.conflictSig or ""):gmatch("[^;]+") do told[key] = true end
        store.told, ns.db.conflictSig = told, nil
    end,
    -- the login line and question wait while the first-use setup guide is open
    busy = function() return ns.db ~= nil and ns.db.setupDone == false end,
    features = FEATURES,
    rules = RULES,
    strings = {
        autoNote = function(owner) return L("cf_auto_note", owner) end,
        newNote = function(label, _, owner) return L("cf_notice", label, owner) end,
        yieldNote = function(name) return L("cf_default_them", name) end,
        bothNote = function() return L("cf_default_both") end,
        offNote = function() return nil end,
        coreNote = function() return nil end,
        manualHint = function() return nil end,
    },
})

function C.Apply() provider:Apply() end
-- Should Who Won That's copy of a feature stay quiet now? (Asked by the features themselves, at run time.)
function C.Yields(feature) return provider:Yields(feature) end
function C.Rows() return provider:Rows() end
function C.MarkAsked(key) provider:MarkAsked(key) end
function C.NewNotes() return provider:NewNotes() end
-- The entries in effect now, as GetHandledConflicts() hands them out (a new table on every call).
function C.List() return provider:Handled() end

-- who: "us", "them", or nil to ask again (their old value comes back). Returns true when a /reload is needed.
function C.Choose(key, who)
    if who ~= nil and who ~= "us" and who ~= "them" then
        return false
    end
    return provider:Choose(key, who)
end

-- One line per entry, for /wwt conflicts list.
function C.Lines()
    local lines = {}
    for _, entry in ipairs(provider:Handled()) do
        local other = entry.owner == ME and entry.off or entry.owner
        local rule
        for _, r in ipairs(provider.rules) do
            if r.addon == other and r.feature == entry.feature then rule = r end
        end
        local id = not entry.auto and "cf_line_choice" or (rule and "cf_line_default" or "cf_line_auto")
        lines[#lines + 1] = L(id, provider:Label(entry.feature), provider:Name(entry.owner))
    end
    -- features both addons keep doing (the player kept both, or was not asked yet)
    for _, rule in ipairs(provider.rules) do
        local state, theirs = provider:State(rule)
        if state == "both" or state == "ask" and theirs and rule.undecided ~= "yield" then
            lines[#lines + 1] = L("cf_line_both", provider:RuleLabel(rule), rule.name)
        end
    end
    return lines
end

function C.OpenCenter() MonraConflictCenter:Open() end

-- The Integrations page: how many rows the window has, per section.
function C.Summary()
    local ask, chosen, auto = MonraConflictCenter:Collect()
    if #ask + #chosen + #auto == 0 then
        return L("cf_none")
    end
    return L("cf_summary", #ask, #chosen, #auto)
end

-- Whether /wwt conflicts has anything about another addon to offer.
local function AnyExternal()
    for _, rule in ipairs(provider.rules) do
        if provider:State(rule) then return true end
    end
    return false
end

-- /wwt conflicts (and /wwt conflicts choose) opens the window; /wwt conflicts list prints the list in chat.
function C.Slash(rest)
    if rest ~= "list" then
        C.OpenCenter()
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
    if AnyExternal() then
        ns.Print(L("cf_hint", ns.CODES.title .. "/wwt conflicts|r"))
    end
end

-- ===== shared with the other files =====
C.EXTERNAL = EXTERNAL
ns.Conflicts = C
