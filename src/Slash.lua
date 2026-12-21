-- Who Won That: test and the /wwt command.
local _, ns = ...

local L = ns.L
local HAS_HISTORY, Parse, Print = ns.HAS_HISTORY, ns.Parse, ns.Print
local SummaryCall = ns.SummaryCall

local function Help()
    Print(L("help_settings"))
    Print(L("help_open"))
    Print(L("help_options"))
    Print(L("help_help"))
    Print(L("help_test"))
    Print(L("help_setup"))
    Print(L("help_summary"))
    Print(L("help_book"))
    Print(L("help_window"))
    Print(L("help_demo"))
    Print(L("help_minvalue"))
    Print(L("help_conflicts"))
end

-- Introduces the roll window once to a player who updated from a version without it (new players meet it in the
-- setup guide).
local function WindowIntro()
    ns.db.windowHintSeen = true
    if ns.db.rollWindow then
        Print(L("welcome_window", ns.CODES.title .. "/wwt|r"))
        SummaryCall(ns.RollWindow.Demo)
    end
end

-- The /wwt test show: every window the addon has, one after the other, the way a dungeon brings them. The roll
-- buttons first (if this client uses them), then a roll you win in the roll window (its toast follows on its own)
-- with two more items rolled at the same time (the queue strip beside the window lists all three, and they play
-- after it), then the end-of-dungeon pop-up, and its summary window if the pop-up was not clicked by then.
local DEMO_STEPS = { buttons = 0, roll = 1.5, more = { 1.8, 2.1 }, popup = 28, window = 34 }
local DEMO_MORE = { "rare", "uncommon" } -- the items rolled together with the first one
local demoToken = 0

local function PlayDemo()
    demoToken = demoToken + 1 -- a new /wwt test drops the steps of the one before
    local token = demoToken
    local run = ns.Summary.SampleRun()
    local function At(seconds, fn)
        local function Step()
            if token == demoToken then
                SummaryCall(fn)
            end
        end
        if seconds > 0 and C_Timer and C_Timer.After then
            C_Timer.After(seconds, Step)
        else
            Step()
        end
    end
    At(DEMO_STEPS.buttons, ns.LootFrames.Demo)
    At(DEMO_STEPS.roll, function() ns.RollWindow.Demo("epic win") end)
    for i, quality in ipairs(DEMO_MORE) do
        At(DEMO_STEPS.more[i], function() ns.RollWindow.Demo(quality) end)
    end
    At(DEMO_STEPS.popup, function() ns.ShowSummaryButton(run) end)
    At(DEMO_STEPS.window, function()
        local btn = ns.summaryBtn
        if btn and btn:IsShown() and btn.run == run then
            ns.OpenSummary(run)
        end
    end)
end

-- /wwt test: builds sample messages from the game's REAL strings (LOOT_ROLL_*), checks that the addon recognizes
-- them (needed to hide the game's roll lines and for the fallback without loot history), then plays the demo.
local function RunTest()
    Print(string.format("TEST: loot history (C_LootHistory): %s", HAS_HISTORY and "YES" or "NO"))
    local item = "|cffffffff|Hitem:25::::::::::::::|h[Worn Shortsword]|h|r"
    local function pl(n)
        return "|Hplayer:" .. n .. "-Testrealm:1|h[" .. n .. "]|h"
    end
    local cases = {
        { "LOOT_ROLL_NEED", { pl("Brakk"), item } },
        { "LOOT_ROLL_GREED", { pl("Seluna"), item } },
        { "LOOT_ROLL_PASSED", { pl("Morv"), item } },
        { "LOOT_ROLL_ROLLED_NEED", { 74, item, pl("Brakk") } },
        { "LOOT_ROLL_ROLLED_GREED", { 55, item, pl("Seluna") } },
        { "LOOT_ROLL_WON", { pl("Brakk"), item } },
    }
    local unpackFn = unpack or table.unpack
    local problems = 0
    for _, c in ipairs(cases) do
        local name, args = c[1], c[2]
        local fmt = _G[name]
        if type(fmt) ~= "string" then
            problems = problems + 1
            Print(ns.CODES.bad .. "MISSING|r global string " .. name .. " (renamed in this game version?)")
        else
            -- Forever strings have extra fields: fill them in ("1" fits both %s and %d)
            local needed = 0
            for idx in fmt:gmatch("%%(%d+)%$") do
                needed = math.max(needed, tonumber(idx))
            end
            needed = math.max(needed, (select(2, fmt:gsub("%%[sd]", ""))))
            local filled = {}
            for i = 1, math.max(needed, #args) do
                filled[i] = args[i] ~= nil and args[i] or "1"
            end
            local ok, msg = pcall(string.format, fmt, unpackFn(filled))
            if not ok then
                problems = problems + 1
                Print(ns.CODES.bad .. "ERROR|r formatting " .. name .. ": " .. tostring(msg)
                    .. " | text: " .. fmt:gsub("|", "||"))
            else
                local parsed = Parse(msg)
                local rollOK = type(args[1]) ~= "number" or (parsed and parsed.roll == args[1])
                if parsed and parsed.item and rollOK then
                    Print(string.format(ns.CODES.good .. "OK|r %s -> %s", name, parsed.kind))
                else
                    problems = problems + 1
                    Print(ns.CODES.bad .. "NOT RECOGNIZED|r " .. name .. ": " .. msg:gsub("|", "||"))
                end
            end
        end
    end

    for _, line in ipairs(ns.AutoRoll.Diagnose()) do
        local ok, text = line[1], line[2]
        if ok == false then
            problems = problems + 1
            Print(ns.CODES.bad .. text .. "|r")
        else
            Print(text)
        end
    end

    Print(problems == 0 and L("test_ok") or L("test_problems", problems))
    Print(L("test_demo"))
    PlayDemo()
end

-- Opens Esc > Options > AddOns > Who Won That. Returns false if the panel is unavailable.
local function OpenPanel()
    if MonraHub and MonraHub.OpenAt then return MonraHub:OpenAt("WhoWonThat") end
    if ns.settingsCategory and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(ns.settingsCategory:GetID())
        return true
    end
    return false
end

local function HandleSlash(input)
    local cmd = ((input or ""):match("^%s*(%S*)") or ""):lower()
    if cmd == "" and ns.db.rollWindow ~= false and ns.InstanceRunInfo() then
        -- plain /wwt (and the minimap button) in a dungeon or raid: the roll window, where the loot is
        SummaryCall(ns.RollWindow.Open)
    elseif cmd == "" or cmd == "options" or cmd == "config" then
        -- elsewhere, and /wwt options anywhere: the settings panel
        if not OpenPanel() then
            Print(L("no_panel"))
        end
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "setup" or cmd == "welcome" then
        ns.ShowSetup()
    elseif cmd == "summary" then
        SummaryCall(ns.Summary.Command)
    elseif cmd == "book" or cmd == "history" then
        SummaryCall(ns.LootBook.Toggle)
    elseif cmd == "window" then
        if ((input or ""):match("^%s*%S+%s+(%S+)") or ""):lower() == "reset" then
            SummaryCall(ns.RollWindow.ResetPos)
        else
            SummaryCall(ns.RollWindow.Toggle)
        end
    elseif cmd == "demo" then
        local arg = (input or ""):match("^%s*%S+%s+(.-)%s*$") -- e.g. "legendary win"
        if ns.LootFrames and ns.LootFrames.Demo then
            SummaryCall(ns.LootFrames.Demo, arg) -- the roll buttons bar too, with that quality when one is named
        end
        SummaryCall(ns.RollWindow.Demo, arg)
    elseif cmd == "price" then
        local link = (input or ""):match("(|c[^|]*|Hitem:.-|h%[.-%]|h|r)") or (input or ""):match("(|Hitem:.-|h%[.-%]|h)")
        if not link then
            Print(L("help_price"))
        else
            local report = ns.PriceReport(link)
            if not ns.HasPriceSource() then -- the vendor (and disenchant) lines come without one
                Print(L("min_value_missing"))
            end
            for _, r in ipairs(report) do
                Print(r.name .. ": " .. (r.price and ns.FormatMoney(r.price) or L("price_none")))
            end
        end
    elseif cmd == "conflicts" then
        SummaryCall(ns.Conflicts.Slash, ((input or ""):match("^%s*%S+%s+(%S+)") or ""):lower())
    elseif cmd == "minvalue" then
        if not ns.SetMinValue((input or ""):match("^%s*%S+%s+(%S+)")) then
            Print(L("help_minvalue"))
        end
    else
        Help()
    end
end

-- ===== shared with the other files =====
ns.HandleSlash = HandleSlash
ns.WindowIntro, ns.OpenPanel = WindowIntro, OpenPanel
