-- Who Won That: the setup guide. A new player gets a small window that walks through the main choices one step at a
-- time (Back / Next): language, the roll window, the roll buttons and auto rolls, group chat and the dungeon summary.
-- It changes the same saved settings as the panel and runs the same actions on a change (ns.SettingChanged), so the
-- two never disagree. Each step shows what its settings change: a sample roll in the roll window, the roll buttons
-- as they will look, the line the group will read, a sample loot summary. Again any time: /wwt setup, or the button
-- in the settings.
local _, ns = ...

local L = ns.L
local AddEdges, Accent, MatchFont = ns.AddEdges, ns.SummaryAccent, ns.MatchFont
local GOLD_R, GOLD_G, GOLD_B = ns.RGB("gold")
local MUTED_R, MUTED_G, MUTED_B = ns.RGB("muted")
local SummaryCall, SettingChanged = ns.SummaryCall, ns.SettingChanged

local FRAME_NAME = "WhoWonThatSetup"
local W = 540
local PAD = 24
local HEADER = ns.BOOK_HEADER    -- the loot book's header: emblem, title, a rule
local COUNT_Y = -(HEADER + 12)  -- the "Step 2 of 6" line, under the header
local DOTS_Y = -(HEADER + 38)   -- the step bar
local TOP = HEADER + 64         -- where a step's page starts
local FOOT = 58     -- room for the buttons at the bottom
local ROW = 28      -- height of one switch or choice
local LOGIN_DELAY = 4
local ROW_BELOW_H = 64 -- one item with its buttons under the bar, on the screen (the taller layout)
local DEMO_DELAY = 0.4 -- a sample roll after a change waits this long, so a quick run of clicks plays it once

-- the sample items of the previews (the same ones the roll window's demo uses)
local ARMOR = "|cff0070dd|Hitem:10399::::::::::::::|h[Blackened Defias Armor]|h|r"
local CLOTH = "|cffffffff|Hitem:2589::::::::::::::|h[Linen Cloth]|h|r"
local HELM = "|cffa335ee|Hitem:12640::::::::::::::|h[Lionheart Helm]|h|r"

-- the language names in a font that has their letters (the game's default font has no Korean or Chinese)
local LANG_FONT = {
    koKR = "Fonts\\2002.TTF", zhCN = "Fonts\\ARKai_T.ttf", zhTW = "Fonts\\blei00d.TTF", ruRU = "Fonts\\FRIZQT___CYR.TTF",
}

local win, step, langAtStart
local escAdded = false
local leaving = false -- logging out or reloading: the guide hides with the UI, which is not closing it

local function Text(parent, template, r, g, b)
    local fs = MatchFont(parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight"))
    if r then
        fs:SetTextColor(r, g, b)
    end
    return fs
end

-- A text across the page, wrapped; moves the page's cursor below it.
local function Para(p, text, template, r, g, b, gap)
    local fs = Text(p, template, r, g, b)
    fs:SetPoint("TOPLEFT", PAD, p.y)
    fs:SetWidth(W - 2 * PAD)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    fs:SetText(text)
    p.y = p.y - math.ceil(fs:GetStringHeight() or 12) - (gap or 10)
    return fs
end

local function Heading(p, text)
    p.y = p.y - 4
    Para(p, text, "GameFontNormal", GOLD_R, GOLD_G, GOLD_B, 6)
end

-- What a control does, on hover: its name and the panel's explanation (tip may be nil: just the name).
local function Explain(owner, title, tip)
    owner:HookScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title, 1, 1, 1)
            if tip and tip ~= "" then
                GameTooltip:AddLine(tip, GOLD_R, GOLD_G, GOLD_B, true)
            end
            GameTooltip:Show()
        end
    end)
    owner:HookScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

-- Every control of a page repaints from the saved settings (after any change: one can enable another).
local function Refresh(p)
    for _, paint in ipairs(p.paints) do
        paint()
    end
end

local function Changed(p, key, value)
    ns.db[key] = value
    SettingChanged(key)
    if p.after then
        p.after(key) -- the page shows what changed (a sample roll, the sample summary)
    end
    Refresh(p)
end

local function IsOn(enabled)
    return not enabled or enabled()
end

-- A flat button with a dark fill, a faint frame and the accent fill while chosen.
local function Tile(parent, w, h, text, template)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetAllPoints()
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    b.label = Text(b, template or "GameFontHighlightSmall")
    b.label:SetPoint("CENTER")
    b.label:SetWordWrap(false)
    b.label:SetText(text)
    function b:Paint(chosen, enabled)
        local r, g, bl = Accent()
        if chosen then
            self.fill:SetColorTexture(r, g, bl, 0.45)
            self.label:SetTextColor(1, 1, 1)
        else
            self.fill:SetColorTexture(0, 0, 0, 0)
            self.label:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
        end
        self:SetAlpha(enabled == false and 0.4 or 1)
        self:EnableMouse(enabled ~= false)
    end
    return b
end

-- A dark well with a faint frame, under a group of tiles.
local function Well(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    AddEdges(frame, "BORDER", 1, 1, 1, 0.12)
end

-- A switch for a true / false setting: the game's check box under the Blizzard look, a flat one otherwise.
-- enabled: when it is greyed out (a setting that needs another one).
local function Check(p, key, label, tip, enabled)
    local b
    if p.styled then
        local ok, made = pcall(CreateFrame, "CheckButton", nil, p, "UICheckButtonTemplate")
        if ok and made then
            b = made
            b:SetSize(26, 26)
        end
    end
    if not b then
        b = CreateFrame("CheckButton", nil, p)
        b:SetSize(16, 16)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.5)
        AddEdges(b, "BORDER", 1, 1, 1, 0.3)
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b.mark:SetSize(22, 22)
        b.mark:SetPoint("CENTER")
        b.mark:SetVertexColor(Accent())
        local mark = b.mark
        ns.Theme.OnRestyle(function()
            mark:SetVertexColor(Accent())
        end)
    end
    local x = b.mark and PAD + 5 or PAD
    b:SetPoint("LEFT", p, "TOPLEFT", x, p.y - ROW / 2)
    local text = Text(b, "GameFontHighlight") -- the button's own: a click on it toggles too
    text:SetPoint("LEFT", b, "RIGHT", b.mark and 9 or 2, 0)
    text:SetWidth(W - x - PAD - 30)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetText(label)
    -- the label is part of the switch: a click on it toggles too
    b:SetHitRectInsets(0, -math.min(math.ceil(text:GetStringWidth() or 0) + 8, W - x - PAD), 0, 0)
    b:SetScript("OnClick", function()
        Changed(p, key, ns.db[key] ~= true)
    end)
    Explain(b, label, tip)
    p.paints[#p.paints + 1] = function()
        local on, usable = ns.db[key] == true, IsOn(enabled)
        b:SetChecked(on)
        if b.mark then
            b.mark:SetShown(on)
        end
        b:SetEnabled(usable)
        text:SetAlpha(usable and 1 or 0.45)
    end
    p.y = p.y - ROW
end

-- A choice: its name on the left, one tile per option on the right. options: { { value, label }, ... }
local function Choice(p, key, label, tip, options, enabled)
    local row = CreateFrame("Frame", nil, p)
    row:SetPoint("TOPLEFT", PAD, p.y)
    row:SetPoint("TOPRIGHT", -PAD, p.y)
    row:SetHeight(ROW - 2)
    row:EnableMouse(true)
    local group = CreateFrame("Frame", nil, row)
    group:SetHeight(24)
    group:SetPoint("RIGHT")
    Well(group)
    local tiles, x = {}, 2
    for i, o in ipairs(options) do
        local t = Tile(group, 10, 20, o[2])
        local w = math.max(44, math.ceil(t.label:GetStringWidth() or 0) + 20)
        t:SetWidth(w)
        t:SetPoint("LEFT", group, "LEFT", x, 0)
        x = x + w + 2
        t:SetScript("OnClick", function()
            Changed(p, key, o[1])
        end)
        tiles[i] = t
    end
    group:SetWidth(x)
    -- a long name wraps onto a second line; the row grows with it
    local text = Text(row, "GameFontHighlight")
    text:SetPoint("LEFT")
    text:SetWidth(W - 2 * PAD - x - 10)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetText(label)
    local height = math.max(ROW - 2, math.ceil(text:GetStringHeight() or 0) + 6)
    row:SetHeight(height)
    Explain(row, label, tip)
    p.paints[#p.paints + 1] = function()
        local usable = IsOn(enabled)
        for i, t in ipairs(tiles) do
            t:Paint(ns.db[key] == options[i][1], usable)
        end
        text:SetAlpha(usable and 1 or 0.45)
    end
    p.y = p.y - height - 6
end

-- The color of a swatch: its preset, the UI's accent ("ui", gold without such a UI) or the player's own color.
local function SwatchColor(id)
    for _, a in ipairs(ns.ACCENTS) do
        if a.id == id and a.rgb then
            return a.rgb[1], a.rgb[2], a.rgb[3]
        end
    end
    local r, g, b
    if id == "ui" then
        r, g, b = ns.Theme.UIAccent()
    else
        r, g, b = ns.ParseHex(ns.db.accentCustom)
    end
    if r then
        return r, g, b
    end
    return ns.RGB("gold")
end

-- The accent color as a row of color squares (eight names would not fit as tiles). "UI" marks the UI's accent;
-- the last square is the player's own color and opens the color picker.
local function AccentSwatches(p)
    local SIZE, GAP = 22, 6
    local row = CreateFrame("Frame", nil, p)
    row:SetPoint("TOPLEFT", PAD, p.y)
    row:SetPoint("TOPRIGHT", -PAD, p.y)
    row:SetHeight(ROW - 2)
    row:EnableMouse(true)
    local text = Text(row, "GameFontHighlight")
    text:SetPoint("LEFT")
    text:SetJustifyH("LEFT")
    text:SetText(L("accent"))
    Explain(row, L("accent"), L("accent_tip"))
    local squares = {}
    local x = 0
    for i = #ns.ACCENTS, 1, -1 do
        local id = ns.ACCENTS[i].id
        local b = CreateFrame("Button", nil, row)
        b:SetSize(SIZE, SIZE)
        b:SetPoint("RIGHT", row, "RIGHT", -x, 0)
        x = x + SIZE + GAP
        b.ring = b:CreateTexture(nil, "BACKGROUND")
        b.ring:SetPoint("TOPLEFT", -2, 2)
        b.ring:SetPoint("BOTTOMRIGHT", 2, -2)
        b.color = b:CreateTexture(nil, "ARTWORK")
        b.color:SetAllPoints()
        if id == "ui" or id == "custom" then
            local mark = Text(b, "GameFontHighlightSmall")
            mark:SetPoint("CENTER")
            mark:SetText(id == "ui" and "UI" or "+")
            mark:SetTextColor(0, 0, 0)
            mark:SetShadowOffset(0, 0)
        end
        b:SetScript("OnClick", function()
            if id == "custom" then
                ns.PickAccentColor()
            else
                Changed(p, "accent", id)
            end
        end)
        Explain(b, L("accent_" .. id), id == "custom" and L("accent_pick_tip") or nil)
        squares[id] = b
    end
    text:SetWidth(W - 2 * PAD - x - 10)
    -- the color picker changes the setting while it is open: the page follows it
    ns.Theme.OnRestyle(function()
        if row:IsVisible() then
            Refresh(p)
        end
    end)
    p.paints[#p.paints + 1] = function()
        for id, b in pairs(squares) do
            b.color:SetColorTexture(SwatchColor(id))
            if ns.db.accent == id then
                b.ring:SetColorTexture(1, 1, 1, 1)
            else
                b.ring:SetColorTexture(0, 0, 0, 0.6)
            end
        end
    end
    p.y = p.y - ROW - 4
end

-- A sunken box with "Preview" over it: what the page's settings look like. Returns the box; the page continues
-- under it.
local function PreviewBox(p, height)
    local label = Text(p, "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
    label:SetPoint("TOPLEFT", PAD, p.y - 4)
    label:SetText(L("setup_preview"))
    p.y = p.y - 20
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", PAD, p.y)
    box:SetPoint("TOPRIGHT", -PAD, p.y)
    box:SetHeight(height)
    Well(box)
    p.y = p.y - height - 10
    return box
end

-- A setting picked from pictures, as in the settings: its name, then one card per choice side by side, each with its
-- picture, label and note. choices: see Panel.lua (ns.PictureChoices). minHeight: room for a picture that grows when
-- another setting on the page changes.
local function Pictures(p, key, title, choices, minHeight)
    local GAP, INSET = 8, 8
    Para(p, title, "GameFontHighlight", nil, nil, nil, 6)
    local w = math.floor((W - 2 * PAD - (#choices - 1) * GAP) / #choices)
    local cards, pictureH = {}, minHeight or 0
    for i, c in ipairs(choices) do
        local card = CreateFrame("Button", nil, p)
        card:SetPoint("TOPLEFT", PAD + (i - 1) * (w + GAP), p.y)
        card:SetWidth(w)
        card.fill = card:CreateTexture(nil, "BACKGROUND")
        card.fill:SetAllPoints()
        card.edges = AddEdges(card, "BORDER", 1, 1, 1, 0.12)
        local hover = card:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.05)
        card.label = Text(card, "GameFontHighlightSmall")
        card.label:SetPoint("TOPLEFT", INSET, -6)
        card.label:SetText(c.label)
        local picture = CreateFrame("Frame", nil, card)
        picture:SetPoint("TOPLEFT", INSET, -22)
        picture:SetSize(w - 2 * INSET, 10)
        local height, repaint = c.build(picture, w - 2 * INSET)
        picture:SetHeight(height)
        card.picture, card.repaint, card.value = picture, repaint, c.value
        pictureH = math.max(pictureH, height)
        card:SetScript("OnClick", function()
            Changed(p, key, c.value)
        end)
        Explain(card, c.label, c.note)
        cards[i] = card
    end
    for _, card in ipairs(cards) do
        card:SetHeight(22 + pictureH + INSET)
    end
    p.paints[#p.paints + 1] = function()
        local r, g, b = Accent()
        for _, card in ipairs(cards) do
            local chosen = ns.db[key] == card.value
            card.fill:SetColorTexture(r, g, b, chosen and 0.18 or 0)
            for _, edge in ipairs(card.edges) do
                edge:SetColorTexture(chosen and r or 1, chosen and g or 1, chosen and b or 1, chosen and 0.9 or 0.12)
            end
            card.label:SetTextColor(chosen and 1 or MUTED_R, chosen and 1 or MUTED_G, chosen and 1 or MUTED_B)
            if card.repaint then
                card.repaint()
            end
        end
    end
    p.y = p.y - (22 + pictureH + INSET) - 10
end

---------------------------------------------------------------------------
-- The pages
---------------------------------------------------------------------------
local Pages = {}
local Rebuild -- (below: a language picked on the first page lays the guide out again in it)

-- Language: "automatic" across the page, then a tile per language, its name in its own letters.
function Pages.language(p)
    local COLS, BH, GAP = 5, 26, 4
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", PAD, p.y)
    box:SetPoint("TOPRIGHT", -PAD, p.y)
    local rows = 1 + math.ceil(#ns.LANGUAGES / COLS)
    box:SetHeight(rows * (BH + GAP) + GAP)
    Well(box)
    local BW = math.floor((W - 2 * PAD - (COLS + 1) * GAP) / COLS)
    local function Add(code, name, x, y, w)
        local t = Tile(box, w, BH, name, "GameFontHighlight")
        t:SetPoint("TOPLEFT", x, y)
        local font = LANG_FONT[code]
        if font then
            local _, size = t.label:GetFont()
            if not pcall(t.label.SetFont, t.label, font, size or 13, "") or not t.label:GetFont() then
                MatchFont(t.label)
            end
        end
        t:SetScript("OnClick", function()
            if (ns.db.language or "auto") ~= code then
                ns.db.language = code
                Rebuild()
            end
        end)
        p.paints[#p.paints + 1] = function()
            t:Paint((ns.db.language or "auto") == code)
        end
    end
    Add("auto", L("lang_auto"), GAP, -GAP, W - 2 * PAD - 2 * GAP)
    for i, lang in ipairs(ns.LANGUAGES) do
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS) + 1
        Add(lang[1], lang[2], GAP + col * (BW + GAP), -GAP - row * (BH + GAP), BW)
    end
    p.y = p.y - box:GetHeight() - 10
    Para(p, L("setup_lang_note"), "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
end

local function WindowOn()
    return ns.db.rollWindow == true
end

-- A sample roll you win (so the toast and the chat line show too), a moment after the last change.
local demoToken = 0
local function DemoSoon(delay)
    demoToken = demoToken + 1
    local mine = demoToken
    local function Play()
        if mine == demoToken and ns.db.rollWindow then
            SummaryCall(ns.RollWindow.Demo, "epic win")
        end
    end
    if delay and C_Timer and C_Timer.After then
        C_Timer.After(delay, Play)
    else
        Play()
    end
end

local REPLAY = { rollWindow = true, rollWinFade = true, chatLine = true }

function Pages.window(p)
    p.enter = function() DemoSoon() end
    p.after = function(key)
        if REPLAY[key] then
            DemoSoon(DEMO_DELAY)
        end
    end
    Check(p, "rollWindow", L("window_opt"), L("window_opt_tip"))
    Choice(p, "rollWinFade", L("rw_fade"), L("rw_fade_tip"), {
        { 5, L("rw_fade_seconds", 5) }, { 10, L("rw_fade_seconds", 10) }, { 20, L("rw_fade_seconds", 20) },
        { 30, L("rw_fade_seconds", 30) }, { 0, L("rw_fade_never") },
    }, WindowOn)
    Check(p, "rollFates", L("fates_opt"), L("fates_opt_tip"))
    Check(p, "chatLine", L("chat_line_opt"), L("chat_line_opt_tip"))
    AccentSwatches(p)
    p.y = p.y - 6
    local demo = ns.SummaryChrome.MakeButton(p, L("rw_demo"), 160)
    demo:SetPoint("TOPLEFT", PAD, p.y)
    demo:SetScript("OnClick", function() DemoSoon() end)
    Explain(demo, L("rw_demo"), L("rw_demo_tip"))
    p.paints[#p.paints + 1] = function() demo:SetEnabled(WindowOn()) end
    p.y = p.y - 32
    Para(p, L("setup_window_look"), "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
end

function Pages.buttons(p)
    Check(p, "rollButtons", L("rb_opt"), L("rb_opt_tip"))
    Check(p, "letterIcons", L("letters_opt"), L("letters_opt_tip"))
    Heading(p, L("hdr_auto"))
    Choice(p, "autoUnusable", L("auto_unusable"), L("auto_unusable_tip", ns.AutoRoll.Delay()), {
        { "off", L("off") }, { "greed", L("auto_greed") }, { "pass", L("auto_pass") },
    })
    Check(p, "autoJunk", L("auto_junk"), L("auto_junk_tip", ns.AutoRoll.Delay()) .. "\n\n" .. L("auto_crate_note"))
    Choice(p, "autoRunes", L("auto_runes"), L("auto_runes_tip", ns.AutoRoll.Delay()), {
        { "off", L("off") }, { "greed", L("auto_greed") }, { "pass", L("auto_pass") },
    })
    Choice(p, "autoGreedBelow", L("auto_cheap"), L("auto_cheap_tip", ns.AutoRoll.Delay()), {
        { 0, ns.SilverOrOff(0) }, { 20, ns.SilverOrOff(20) }, { 50, ns.SilverOrOff(50) }, { 100, ns.SilverOrOff(100) },
    })
    Choice(p, "autoDelay", L("auto_delay"), L("auto_delay_tip"), {
        { 10, L("rw_fade_seconds", 10) }, { 20, L("rw_fade_seconds", 20) }, { 30, L("rw_fade_seconds", 30) },
    })
    if not (ns.LootFrames and ns.LootFrames.SampleRow) then
        return
    end
    -- the roll buttons as they will look: an upgrade (Pawn's arrow), and junk an auto rule would Greed
    local box = PreviewBox(p, 2 * ROW_BELOW_H + 4 + 34)
    local upgrade = ns.LootFrames.SampleRow(box, { below = "setting" })
    upgrade:SetPoint("TOP", box, "TOP", 0, -6)
    local junk = ns.LootFrames.SampleRow(box, { below = "setting" })
    junk:SetPoint("TOP", upgrade, "BOTTOM", 0, -4)
    local caption = Text(box, "GameFontHighlightSmall")
    caption:SetPoint("TOPLEFT", junk, "BOTTOMLEFT", 0, -6)
    caption:SetPoint("TOPRIGHT", junk, "BOTTOMRIGHT", 0, -6)
    caption:SetJustifyH("LEFT")
    caption:SetWordWrap(true)
    -- the auto roll countdown runs as it will on a real roll: from the set delay down to 1, then again from the top
    local function ShowCount(left)
        box.shown = left
        junk:SetCountdown(box.auto and "greed" or nil, box.auto and left or nil)
        if box.auto and ns.db.rollButtons == true then
            caption:SetText(L("auto_tip", left, L("auto_greed")))
        end
    end
    box:SetScript("OnUpdate", function(self, elapsed)
        if not self.auto then
            return
        end
        local seconds = ns.AutoRoll.Delay()
        self.t = (self.t + elapsed) % seconds
        local left = math.ceil(seconds - self.t)
        if left ~= self.shown then
            ShowCount(left)
        end
    end)
    p.paints[#p.paints + 1] = function()
        local on = ns.db.rollButtons == true
        local auto = on and (ns.db.autoJunk == true or (ns.db.autoGreedBelow or 0) > 0)
        if auto and not box.auto then
            box.t = 0 -- just turned on: the countdown starts from the top
        end
        box.auto = auto
        upgrade:Sample(ARMOR, nil, nil, ns.UpgradeSample())
        junk:Sample(CLOTH)
        upgrade:SetAlpha(on and 1 or 0.3)
        junk:SetAlpha(on and 1 or 0.3)
        if not on then
            caption:SetText(L("setup_buttons_off"))
            caption:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
        else
            caption:SetText("")
            caption:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
        end
        ShowCount(math.ceil(ns.AutoRoll.Delay() - (box.t or 0)))
    end
end

-- How the roll buttons look: their layout and the item's quality colour on their rows.
function Pages.look(p)
    if not (ns.PictureChoices and ns.LootFrames and ns.LootFrames.SampleRow) then
        return
    end
    Pictures(p, "rollButtonsBelow", L("layout_pick"), ns.PictureChoices.layout())
    -- the tint cards follow the layout: keep the room two rows of the taller one take in a card
    local card = (W - 2 * PAD - 2 * 8) / 3 - 16
    Pictures(p, "rollTint", L("tint_pick"), ns.PictureChoices.tint(),
        math.ceil((2 * ROW_BELOW_H + 4) * math.min(1, card / ns.RollButtonsWidth(false))))
end

local function RaidIcons(text)
    return (text:gsub("{rt(%d)}", "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%1:0|t"))
end

-- A roll of five, made up: the line the group would read about it follows the Announcement detail setting.
-- (`detail`: another level than the chosen one, for the settings' pictures)
local function SampleAnnouncement(detail)
    local S = ns.ROLL_STATE
    if not (S and ns.AnnounceLines) then
        return nil
    end
    local function R(name, class, state, roll, won)
        return { playerName = name, playerClass = class, state = state, roll = roll, isWinner = won }
    end
    local winner = R("Brakk", "WARRIOR", S.NeedMainSpec, 74, true)
    local info = { itemHyperlink = HELM, winner = winner, rollInfos = {
        winner, R("Seluna", "PRIEST", S.NeedMainSpec, 52), R("Thorgrim", "PALADIN", S.NeedMainSpec, 31),
        R("Rax", "ROGUE", S.Greed), R("Morv", "MAGE", S.Pass),
    } }
    local ok, lines = pcall(ns.AnnounceLines, info, nil, detail or ns.db.detail)
    return ok and type(lines) == "table" and lines or nil
end

-- the same line as a picture in the settings (src/Panel.lua)
ns.SampleGroupLine = function(detail)
    local lines = SampleAnnouncement(detail)
    return lines and RaidIcons(table.concat(lines, " "))
end

local function PlayerName()
    local ok, name = pcall(UnitName, "player")
    return ok and type(name) == "string" and name ~= "" and name or L("sample_you")
end

function Pages.group(p)
    Choice(p, "announce", L("announce"), L("announce_tip"), {
        { "off", L("off") }, { "all", L("announce_all") },
    })
    Choice(p, "detail", L("detail"), L("detail_tip"), {
        { "all", L("detail_all") }, { "rolls", L("detail_rolls") }, { "winner", L("detail_winner") },
    }, function() return ns.db.announce == "all" end)
    -- what the group reads, as a line in party chat
    local box = PreviewBox(p, 64)
    local line = Text(box, "ChatFontNormal")
    line:SetPoint("TOPLEFT", 8, -8)
    line:SetPoint("TOPRIGHT", -8, -8)
    line:SetJustifyH("LEFT")
    line:SetWordWrap(true)
    local who = PlayerName()
    p.paints[#p.paints + 1] = function()
        local lines = ns.db.announce == "all" and SampleAnnouncement()
        if not lines then
            line:SetText(L("announce_off_tip"))
            line:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
            return
        end
        line:SetText("[" .. (type(_G.PARTY) == "string" and _G.PARTY or "Party") .. "] " .. who .. ": "
            .. RaidIcons(table.concat(lines, " ")))
        line:SetTextColor(ns.RGB("party"))
    end
end

-- The sample loot summary, next to the guide while its step is open; the settings of the step change it at once.
local function ShowSampleSummary()
    local fr = ns.summaryFrame
    if ns.db.summary == "off" then
        if fr and fr:IsShown() and ns.summaryShowing and ns.summaryShowing.id == "sample" then
            fr:Hide()
        end
        return
    end
    if not (fr and fr:IsShown() and ns.summaryShowing and ns.summaryShowing.id == "sample") then
        SummaryCall(function() ns.OpenSummary(ns.Summary.SampleRun()) end)
        fr = ns.summaryFrame
    end
    if fr and win then
        fr.setupSample = true
        fr:ClearAllPoints() -- its own spot comes back when it closes
        fr:SetPoint("TOPLEFT", win, "TOPRIGHT", 12, 0)
    end
end

local function HideSampleSummary()
    local fr = ns.summaryFrame
    if fr then
        fr.setupSample = nil
        if fr:IsShown() and ns.summaryShowing and ns.summaryShowing.id == "sample" then
            fr:Hide()
        end
    end
end

function Pages.summary(p)
    p.enter, p.leave = ShowSampleSummary, HideSampleSummary
    p.after = function(key)
        if key == "summary" then
            ShowSampleSummary()
        end
    end
    Choice(p, "summary", L("summary"), L("summary_tip"), {
        { "everyone", L("summary_everyone") }, { "mine", L("summary_mine") }, { "off", L("off") },
    })
    Check(p, "showValues", L("values_opt"), L("values_opt_tip"))
    Check(p, "minimapButton", L("minimap_opt"), L("minimap_opt_tip"))
    Para(p, L("setup_summary_look"), "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
end

-- Addons: what was found that Who Won That uses, and the recommended ones that are missing, with their links. The
-- same list as Settings > Who Won That > Integrations.
local RECOMMENDED = { Pawn = "setup_rec_pawn", GearQuestForever = "setup_rec_gearquest" }

local function AddonRow(p, entry, group, why, showLink)
    local I = ns.Integrations
    local row = CreateFrame("Frame", nil, p)
    row:SetPoint("TOPLEFT", PAD, p.y)
    row:SetPoint("TOPRIGHT", -PAD, p.y)
    row:SetHeight(ROW - 2)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 2, 0)
    pcall(icon.SetTexture, icon, I.IconOf(entry, group.icon))
    local name = Text(row, "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    name:SetWidth(140)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetText(entry.name)
    local right
    if showLink then
        right = ns.SummaryChrome.MakeButton(row, I.LinkLabel(entry.url), 96)
        right:SetPoint("RIGHT")
        right:SetScript("OnClick", function() I.ShowLink(entry.name, entry.url) end)
    else
        right = Text(row, "GameFontHighlightSmall")
        right:SetPoint("RIGHT")
        right:SetJustifyH("RIGHT")
        p.paints[#p.paints + 1] = function() right:SetText(I.STATUS_TEXT[I.Status(entry)]()) end
    end
    local feature = Text(row, "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
    feature:SetPoint("LEFT", name, "RIGHT", 8, 0)
    feature:SetPoint("RIGHT", right, "LEFT", -10, 0)
    feature:SetJustifyH("LEFT")
    feature:SetWordWrap(false)
    feature:SetText(L(entry.feature or group.feature))
    Explain(row, entry.name, why and L(why) or nil)
    row:EnableMouse(why ~= nil)
    p.y = p.y - ROW
end

function Pages.addons(p)
    local I = ns.Integrations
    if not I then
        return
    end
    local found, missing = {}, {}
    for _, group in ipairs(I.GROUPS) do
        for _, entry in ipairs(group.entries) do
            local status = I.Status(entry)
            if status ~= "missing" then
                found[#found + 1] = { entry, group }
            end
            if RECOMMENDED[entry.folder] and status ~= "active" then
                missing[#missing + 1] = { entry, group }
            end
        end
    end
    Heading(p, L("setup_addons_found"))
    if #found == 0 then
        Para(p, L("setup_addons_none"), "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
    end
    for _, f in ipairs(found) do
        AddonRow(p, f[1], f[2], RECOMMENDED[f[1].folder])
    end
    if #missing > 0 then
        Heading(p, L("setup_addons_recommend"))
        for _, m in ipairs(missing) do
            AddonRow(p, m[1], m[2], RECOMMENDED[m[1].folder], true)
            Para(p, L(RECOMMENDED[m[1].folder]), "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B, 6)
        end
    end
    p.y = p.y - 4
    Para(p, L("setup_addons_more"), "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
end

function Pages.done(p)
    for _, id in ipairs({ "setup_tip_open", "setup_tip_book", "setup_tip_replay", "setup_tip_again" }) do
        local dot = Text(p, "GameFontNormal", GOLD_R, GOLD_G, GOLD_B)
        dot:SetPoint("TOPLEFT", PAD + 2, p.y)
        dot:SetText("\226\128\162") -- a bullet
        local fs = Text(p, "GameFontHighlight")
        fs:SetPoint("TOPLEFT", PAD + 16, p.y)
        fs:SetWidth(W - 2 * PAD - 16)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:SetText(L(id))
        p.y = p.y - math.ceil(fs:GetStringHeight() or 12) - 10
    end
end

-- the steps: page, title, the line under it
local STEPS = {
    { "language", "setup_lang_title", "setup_lang_intro" },
    { "window", "hdr_window", "setup_window_intro" },
    { "buttons", "hdr_buttons", "setup_buttons_intro" },
    { "look", "setup_look_title", "setup_look_intro" },
    { "group", "hdr_group", "setup_group_intro" },
    { "summary", "hdr_summary", "setup_summary_intro" },
    { "addons", "setup_addons_title", "setup_addons_intro" },
    { "done", "setup_done_title", "setup_done_intro" },
}

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The step bar: a numbered square per step on a thin line; the one you are on in the accent color.
local function MakeDots(f)
    local SIZE, span = 22, 300
    local first = -span / 2
    local spacing = span / (#STEPS - 1)
    local r, g, b = Accent()
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(r, g, b, 0.35)
    line:SetHeight(1)
    line:SetPoint("LEFT", f, "TOP", first, DOTS_Y)
    line:SetPoint("RIGHT", f, "TOP", first + span, DOTS_Y)
    f.dots = {}
    local dotEdges = {}
    for i, s in ipairs(STEPS) do
        local d = Tile(f, SIZE, SIZE, tostring(i))
        local bg = d:CreateTexture(nil, "BACKGROUND", nil, -1)
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.06, 1) -- covers the line under it
        dotEdges[i] = AddEdges(d, "BORDER", r, g, b, 0.5)
        d:SetPoint("CENTER", f, "TOP", first + (i - 1) * spacing, DOTS_Y)
        d:SetScript("OnClick", function() f:Go(i) end)
        Explain(d, L(s[2]))
        d.padSkip = true -- LB / RB turn the steps
        f.dots[i] = d
    end
    ns.Theme.OnRestyle(function()
        local nr, ng, nb = Accent()
        line:SetColorTexture(nr, ng, nb, 0.35)
        for _, edges in ipairs(dotEdges) do
            for _, t in ipairs(edges) do
                t:SetColorTexture(nr, ng, nb, 0.5)
            end
        end
        for n, d in ipairs(f.dots) do
            d:Paint(n <= (step or 1))
        end
    end)
end

local function MakePage(f, s)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", 0, -TOP)
    p:SetSize(W, 10)
    p.styled = f.styled
    p.paints, p.y = {}, 0
    Para(p, L(s[2]), "GameFontNormalLarge", GOLD_R, GOLD_G, GOLD_B, 6)
    Para(p, L(s[3], ns.AutoRoll.Delay()), "GameFontHighlight", MUTED_R, MUTED_G, MUTED_B, 14)
    Pages[s[1]](p)
    p:SetHeight(-p.y)
    p:Hide()
    return p
end

local function MarkDone()
    ns.db.setupDone = true
    ns.db.windowHintSeen = true -- the guide showed the roll window
    if langAtStart and (ns.db.language or "auto") ~= langAtStart then
        ns.Print(L("lang_reload")) -- the game's settings panel keeps the old language until a reload
    end
    langAtStart = nil
    step = nil -- opened again later: from the first step
end

local function Build()
    local chrome = ns.SummaryChrome
    local f
    if BackdropTemplateMixin then
        local ok, made = pcall(CreateFrame, "Frame", FRAME_NAME, UIParent, "BackdropTemplate")
        if ok then
            f = made
        end
    end
    f = f or CreateFrame("Frame", FRAME_NAME, UIParent)
    f:SetSize(W, 400)
    f:SetFrameStrata("HIGH") -- the game's pop-ups show over it; raised over the game's settings when shown
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:Hide()

    -- the loot book's look and header: the dialog under Blizzard's UI, the UI addon's panel under a flat one
    local themed = ns.Theme ~= nil and ns.Theme.IsFlat()
    f.styled = not themed and f.SetBackdrop ~= nil and chrome.DecorateDialog(f) ~= nil
    if not f.styled then
        chrome.DecorateFlat(f, themed)
    end
    ns.BookHeader(f, L("setup_title"))
    local close
    if f.styled then
        local ok, x = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButton")
        close = ok and x or nil
    else
        close = ns.Theme.CloseButton(f)
    end
    if close then
        close:SetPoint("RIGHT", f, "TOPRIGHT", -(PAD - 2), -(HEADER / 2))
        close:SetScript("OnClick", function() f:Hide() end)
        close.padSkip = true -- B closes the guide
    end

    f.count = Text(f, "GameFontHighlightSmall", MUTED_R, MUTED_G, MUTED_B)
    f.count:SetPoint("TOP", 0, COUNT_Y)
    MakeDots(f)

    f.pages = {}
    local tallest = 0
    for i, s in ipairs(STEPS) do
        f.pages[i] = MakePage(f, s)
        tallest = math.max(tallest, f.pages[i]:GetHeight())
    end
    f:SetHeight(TOP + tallest + FOOT)

    f.back = chrome.MakeButton(f, L("setup_back"), 90)
    f.back:SetPoint("BOTTOMLEFT", PAD - 4, 18)
    f.back:SetScript("OnClick", function() f:Go(step - 1) end)
    f.next = chrome.MakeButton(f, L("setup_next"), 110)
    f.next.padStart = true -- A walks on through the guide, changing nothing
    f.next:SetPoint("BOTTOMRIGHT", -(PAD - 4), 18)
    f.next:SetScript("OnClick", function()
        if step < #STEPS then
            f:Go(step + 1)
        else
            f:Hide()
        end
    end)
    f.skip = chrome.MakeButton(f, L("setup_skip"), 90)
    f.skip:SetPoint("RIGHT", f.next, "LEFT", -8, 0)
    f.skip:SetScript("OnClick", function() f:Hide() end)

    function f:Go(i)
        local from = step
        step = math.max(1, math.min(#STEPS, i))
        local old = from and self.pages[from]
        if old and from ~= step and old.leave then
            old.leave()
        end
        for n, p in ipairs(self.pages) do
            p:SetShown(n == step)
            if n == step then
                Refresh(p)
            end
        end
        for n, d in ipairs(self.dots) do
            d:Paint(n <= step)
            d.fill:SetAlpha(n == step and 1 or 0.45)
        end
        self.count:SetText(L("setup_step", step, #STEPS))
        self.back:SetShown(step > 1)
        self.skip:SetShown(step < #STEPS)
        self.next:SetText(step < #STEPS and L("setup_next") or L("setup_finish"))
        -- arriving at a step: it shows what it is about (a sample roll, the sample summary)
        local page = self.pages[step]
        if from ~= step and page.enter then
            page.enter()
        end
    end

    -- with a controller: D-pad and A over the step's own choices and buttons, LB / RB turn the steps
    local pad = _G.MonraGamepad
    if type(pad) == "table" and type(pad.AttachNav) == "function" then
        f.gamepadNav = pad.AttachNav(f, {
            auto = true,
            promptBar = pad.CreatePromptBar and pad.CreatePromptBar(f, {
                { key = "A", label = "Select" },
                { key = "LB/RB", label = "Step" },
                { key = "B", label = "Close" },
            }, { height = 24, below = true }),
            onTab = function(delta) f:Go(step + delta) end,
        })
    end

    -- closed in any way (Finish, Skip, X, Escape): done, it will not open by itself again. Not when the UI goes
    -- away (logout, /reload) or the guide is laid out again in a new language.
    f:HookScript("OnHide", function(self)
        local page = step and self.pages[step]
        if page and page.leave then
            page.leave()
        end
        if self.rebuilding or leaving then
            return
        end
        MarkDone()
    end)
    if MonraScale then MonraScale.Register(f, { fit = true }) end
    return f
end

local function Show()
    if not ns.db then
        return
    end
    langAtStart = langAtStart or (ns.db.language or "auto")
    if not win then
        win = ns.Theme.WithRestyleTag("setup", Build)
        if type(UISpecialFrames) == "table" and not escAdded then
            table.insert(UISpecialFrames, FRAME_NAME) -- Esc closes it
            escAdded = true
        end
    end
    win:Go(step or 1)
    win:Show()
    win:Raise()
end

function Rebuild()
    if not win then
        return
    end
    local shown = win:IsShown()
    local point, rel, relPoint, x, y = win:GetPoint(1)
    win.rebuilding = true
    win:Hide()
    ns.Theme.ClearRestyle("setup")
    win = nil -- the old frame stays hidden; a new one is built in the new language, on the same step
    if shown then
        Show()
        if win and type(point) == "string" and type(x) == "number" and type(y) == "number" then
            win:ClearAllPoints()
            pcall(win.SetPoint, win, point, rel or UIParent, relPoint or point, x, y)
        end
    end
end

-- First use: a moment after login, so it does not open in the middle of the loading screen's fade or the login
-- chat; during combat it waits. Marked as done only once it was really shown and closed.
local function ShowSetupSoon()
    if not (C_Timer and C_Timer.After) then
        Show()
        return
    end
    C_Timer.After(LOGIN_DELAY, function()
        if ns.db.setupDone or (win and win:IsShown()) then
            return
        end
        if (InCombatLockdown and InCombatLockdown()) or (_G.MonraGuideOpen and _G.MonraGuideOpen()) then
            ShowSetupSoon()
            return
        end
        Show()
    end)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGOUT") -- also fires on /reload
watcher:SetScript("OnEvent", function()
    leaving = true
end)

-- ===== shared with the other files =====
ns.ShowSetup, ns.ShowSetupSoon = Show, ShowSetupSoon
