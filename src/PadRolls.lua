-- Who Won That: the roll buttons with a controller (WoW Forever's Gamepad style). Our rows stay, the game's own
-- controller roll window is kept out of sight and Controller Forever's stands down.
-- While a roll is up, Select picks the rows: D-pad up / down the item, A Need, X Greed, B Pass,
-- Select again gives the buttons back. Until then A / B / X stay yours. Bindings cannot change in a fight, so
-- a fight gives them back and a roll is picked after it.
-- No roll by accident: a choice is pressed twice (the second not at once), one roll gives the buttons back, and so do
-- a pick left alone, a game menu or question, and a row that changed under the pick.
local _, ns = ...
local L = ns.L
local Theme = ns.Theme

local PadRolls = {}
ns.PadRolls = PadRolls

-- pad button -> roll type (0 pass, 1 need, 2 greed)
local ROLLS = { PAD1 = 1, PAD3 = 2, PAD2 = 0 }

local holder, homeParent, owner, tab
local buttons = {}
local focused, index, bound = false, 1, nil
local armed -- the choice pressed once: { id, type, at }
local pickedId, lastInput = nil, 0
local TWICE_MIN, TWICE_MAX, IDLE = 0.35, 4, 10 -- seconds
local ASKING = { "GameMenuFrame", "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
    "ReadyCheckFrame" }

-- The game's controller roll window out of sight (or back). Only while it is hidden and out of a fight: showing or
-- moving it otherwise would run the game's controller code as us. True when it is out of the way.
function PadRolls.Hold(on)
    local game = _G.GamepadGroupLootRollFrame
    if not game then return on end
    if not holder then
        if not on then return false end
        holder = CreateFrame("Frame")
        holder:Hide()
    end
    local held = game:GetParent() == holder
    if held == on or InCombatLockdown() or (not held and game:IsShown()) then return held end
    if on then
        homeParent = game:GetParent()
        game:SetParent(holder)
    else
        game:SetParent(homeParent or UIParent)
    end
    return game:GetParent() == holder
end

-- The rows still waiting for your pick, oldest first.
local function Open()
    local list = {}
    for _, e in ipairs(ns.RollEntries()) do
        if not e.chosenAt and not e.demo then list[#list + 1] = e end
    end
    return list
end

local function ButtonOf(e, rollType)
    for _, b in ipairs(e and e.row.buttons or {}) do
        if b.def.type == rollType and b:IsShown() and b.usable then return b end
    end
end

local function Drop()
    focused, armed, pickedId = false, nil, nil
end

-- The first press only marks the choice; the same press again makes it.
local function Roll(rollType)
    local e = Open()[index]
    local b = ButtonOf(e, rollType)
    if not b or e.id ~= pickedId then return end
    local now = GetTime()
    lastInput = now
    if not (armed and armed.id == e.id and armed.type == rollType and now - armed.at <= TWICE_MAX) then
        armed = { id = e.id, type = rollType, at = now }
    elseif now - armed.at >= TWICE_MIN then
        Drop() -- one roll, then the buttons are the player's again
        b:Click("LeftButton")
    end
end

local function Move(step)
    index, armed, lastInput = index + step, nil, GetTime()
    local e = Open()[math.max(1, math.min(index, #Open()))]
    pickedId = e and e.id
end

local function Button(key, action)
    local name = "WhoWonThatPad" .. key
    local b = buttons[key]
    if not b then
        b = CreateFrame("Button", name, UIParent)
        b:Hide()
        b:SetScript("OnClick", action)
        buttons[key] = b
    end
    return name
end

local Sync

local function Bind(mode)
    if mode == bound or InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    bound = mode
    if not mode then return end
    local function set(key, action)
        SetOverrideBindingClick(owner, true, key, Button(key, action))
    end
    set("PADBACK", function()
        if focused then
            Drop()
        else
            focused, armed, lastInput = true, nil, GetTime()
            local e = Open()[index]
            pickedId = e and e.id
        end
        Sync()
    end)
    if mode ~= "focus" then return end
    for key, rollType in pairs(ROLLS) do
        set(key, function() Roll(rollType) Sync() end)
    end
    for _, key in ipairs({ "PADDUP", "PADLSTICKUP" }) do
        set(key, function() Move(1) Sync() end)
    end
    for _, key in ipairs({ "PADDDOWN", "PADLSTICKDOWN" }) do
        set(key, function() Move(-1) Sync() end)
    end
end

local KEY_OF = {}
for key, rollType in pairs(ROLLS) do KEY_OF[rollType] = key end

-- What to press, written on each button of the picked row (and nowhere while nothing is picked).
local function Mark(picked)
    for _, e in ipairs(ns.RollEntries()) do
        for _, b in ipairs(e.row.buttons) do
            local key = e == picked and b.usable and KEY_OF[b.def.type]
            local pad = _G.MonraGamepad
            if pad and pad.MarkButton then pad.MarkButton(b, key or nil) end
        end
    end
end

-- A gold frame round the picked row, and one round the choice waiting for its second press.
local EDGES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
    { "TOPRIGHT", "BOTTOMRIGHT" } }
local rings = {}
local function Frame(name, row, r, g, b)
    local ring = rings[name]
    if not ring then
        ring = CreateFrame("Frame", nil, UIParent)
        rings[name] = ring
        ring:SetFrameStrata("DIALOG")
        for i, at in ipairs(EDGES) do
            local line = ring:CreateTexture(nil, "OVERLAY")
            line:SetColorTexture(r, g, b, 1)
            line:SetPoint(at[1])
            line:SetPoint(at[2])
            if i <= 2 then line:SetHeight(3) else line:SetWidth(3) end
        end
    end
    ring:ClearAllPoints()
    if row then -- outside what it frames, so it covers no letter
        local out = name == "choice" and 4 or 0
        ring:SetPoint("TOPLEFT", row, "TOPLEFT", -out, out)
        ring:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", out, -out)
    end
    ring:SetShown(row and true or false)
end

-- What to press, on a tab of the rows' own look sitting on the topmost one (they grow upwards, past the prompt's box).
local TAB_H = 26
local function Glyph(key, name)
    local pad = _G.MonraGamepad
    if pad and pad.ButtonGlyph then
        local text, picture = pad.ButtonGlyph(key, 20)
        if picture then return text end
    end
    return name
end
local function Tab(prompt)
    if not tab then
        tab = CreateFrame("Frame", nil, prompt, "BackdropTemplate")
        tab:SetHeight(TAB_H)
        Theme.Panel(tab)
        tab.text = tab:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(tab.text, 13, true)
        tab.text:SetPoint("CENTER", 0, 0)
        tab.text:SetTextColor(ns.RGB("text"))
    end
    local all = ns.RollEntries()
    local top = all[#all] and all[#all].row or prompt
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMRIGHT", top, "TOPRIGHT", 0, -1) -- its bottom edge shared with the row's top one
    local text = ("%s  %s"):format(Glyph("PADBACK", "Select"), L(focused and "pad_back" or "pad_choose"))
    if focused and #Open() > 1 then -- which of them: the player's choice
        text = ("%s %s  %s      %s"):format(Glyph("PADDUP", "D-pad"), Glyph("PADDDOWN", ""), L("pad_item"), text)
    end
    local choice = armed and Open()[index]
    local button = choice and ButtonOf(choice, armed.type)
    if button then -- pressed once: what the second press does
        local key = KEY_OF[armed.type]
        local word = armed.type == 1 and "NEED" or armed.type == 2 and "GREED" or "PASS"
        text = L("pad_again"):format(Glyph(key, ({ PAD1 = "A", PAD2 = "B", PAD3 = "X" })[key]), L(word))
    end
    Frame("choice", button, 0.3, 1, 0.3)
    tab.text:SetText(text)
    tab:SetWidth(math.ceil(tab.text:GetStringWidth()) + 28)
    tab:SetShown(bound ~= nil)
end

-- What the picked item is: its tooltip while the pick lasts. Never takes the tooltip back from something else
-- that is showing one, and only ever hides its own.
local tipSlot, tipId
local function Tip(e)
    local slot = e and e.row.slot
    local mine = tipSlot and GameTooltip and GameTooltip:GetOwner() == tipSlot
    if not slot then
        if mine then GameTooltip:Hide() end
        tipSlot, tipId = nil, nil
    elseif slot ~= tipSlot or e.id ~= tipId or not GameTooltip:IsShown() then
        tipSlot, tipId = slot, e.id
        ns.RowTooltip(e.row)
    end
end

local function Show(e)
    local prompt = _G.WhoWonThatRollButtons
    if not prompt then return end
    Tab(prompt)
    Mark(focused and e or nil)
    Frame("row", focused and e and e.row or nil, 1, 0.82, 0)
    Tip(focused and e or nil)
end

function Sync()
    local list = ns.RollButtonsActive() and Open() or {}
    index = math.max(1, math.min(index, #list))
    if focused then
        -- left alone, or the rows changed under the pick: the buttons go back rather than land on another item
        local e = list[index]
        if not e or e.id ~= pickedId or GetTime() - lastInput > IDLE then Drop() end
    end
    if armed and GetTime() - armed.at > TWICE_MAX then armed = nil end
    for _, name in ipairs(ASKING) do -- the game is asking something: its buttons, not ours
        local window = _G[name]
        if window and window:IsShown() then
            Drop()
            list = {}
        end
    end
    if MonraPopup and MonraPopup.Asking and MonraPopup.Asking() then -- our own questions too
        Drop()
        list = {}
    end
    Bind(#list > 0 and (focused and "focus" or "offer") or nil)
    Show(list[index])
end
PadRolls.Sync = Sync

-- Controller Forever draws roll windows of its own and knows nothing of ours: while ours are wanted, its are off.
local function ClaimFromControllerForever()
    local loot = _G.ControllerForever and _G.ControllerForever.LootRoll
    if not (loot and loot.isOn) then return end
    local theirs = loot.isOn
    loot.isOn = function()
        if ns.RollButtonsWanted() then return false end
        return theirs()
    end
end

owner = CreateFrame("Frame")
owner:RegisterEvent("PLAYER_LOGIN")
owner:RegisterEvent("PLAYER_REGEN_DISABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        ClaimFromControllerForever()
    else
        -- the last moment before the lockdown
        Drop()
        Bind(nil)
        Show(nil)
    end
end)

local elapsed = 0
owner:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + (dt or 0)
    if elapsed < 0.1 then return end
    elapsed = 0
    if ns.db and SetOverrideBindingClick then Sync() end
end)
