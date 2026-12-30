-- Who Won That: the loot book's building blocks. Its header (also worn by the setup guide), list panels, tabs, the
-- search box, the Back arrow and the filter buttons. The book itself is put together in src/LootBook.lua.
local _, ns = ...

local MatchFont, MUTED_B, MUTED_G, MUTED_R = ns.MatchFont, ns.MUTED_B, ns.MUTED_G, ns.MUTED_R
local Gradient, AddEdges, SUMMARY_PAD = ns.Gradient, ns.AddEdges, ns.SUMMARY_PAD
local view = ns.BookData.view

local HEADER = 48                                          -- the book's own header: emblem, title, close button
local TOP = HEADER + 10                                    -- below the header and its rule
local FOOT = 34                                            -- the strip under every list: the settings gear at the
                                                           -- right, a run's star and numbers at the left
local EMBLEM = "Interface\\AddOns\\WhoWonThat\\emblem.tga" -- the icon without its dark background
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"                  -- the game's book and journal face (Latin letters only)
local LATIN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true,
    ptBR = true }
local FILTER_HEIGHT = 26                                   -- the search and filter bar of the front page
local CHIP_HEIGHT = 22                                     -- a filter button inside its group
local SEARCH_DELAY = 0.25 -- seconds after the last key before the search runs

-- The look of Monra Addons (Monra - Libraries): its flat dark panel, thin gold lines and warm gold titles. A UI
-- addon's flat look (EllesmereUI, ElvUI, TukUI) still wins over it.
local LINE = { 0.83, 0.66, 0.33 }
local HEADING = { 1, 0.87, 0.56 }
local HEADING_FONT = "QuestFont_Super_Huge" -- the game's own, so every language of the client reads

-- Under a shared theme the frames and headings are the theme's (Monra keeps the gold). The choice is in the saved
-- settings and the windows are built later; changing it in the settings reloads, so this is enough.
local function ThemeTrim()
    local choice = ns.db and ns.db.theme
    if not (MonraTheme and choice and (choice == "monra_follow" or MonraTheme.THEMES[choice])) then return end
    local c = MonraTheme.Colors(choice ~= "monra_follow" and choice or nil)
    for i = 1, 3 do LINE[i], HEADING[i] = c.trim[i], c.heading[i] end
end
if MonraTheme then
    local login = CreateFrame("Frame")
    login:RegisterEvent("PLAYER_LOGIN")
    login:SetScript("OnEvent", ThemeTrim)
    MonraTheme.OnChanged(ThemeTrim)
end

local function HubStyle()
    local center = _G.MonraConflictCenter
    if not center or (ns.Theme and ns.Theme.IsFlat()) then
        return nil
    end
    return center.STYLE
end

-- The accent color: the class color Monra Addons wears, unless the player picked another for this addon.
local function Accent()
    local style = HubStyle()
    local chosen = ns.db and ns.db.accent
    if style and (chosen == nil or chosen == "gold") then
        return style.accent[1], style.accent[2], style.accent[3]
    end
    return ns.SummaryAccent()
end

-- The window itself in that look; false when it is not to be used.
local function DecorateHub(fr)
    local style = HubStyle()
    if not style then
        return false
    end
    local bg = fr:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(style.bg[1], style.bg[2], style.bg[3], style.bg[4])
    AddEdges(fr, "BORDER", LINE[1], LINE[2], LINE[3], 0.75)
    return true
end

-- The square X of Monra Addons.
local function HubClose(fr)
    local center = _G.MonraConflictCenter
    if not (HubStyle() and center.FlatButton) then
        return nil
    end
    return center.FlatButton(fr, "X", 28, 28)
end

local function Text(parent, template)
    local fs = MatchFont(parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall"))
    fs:SetWordWrap(false)
    return fs
end

local function Highlight(b, alpha)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    local function Paint()
        hl:SetColorTexture(Accent())
        hl:SetAlpha(alpha)
    end
    Paint()
    ns.Theme.OnRestyle(Paint)
end

local function SetTab(tab, active)
    local r, g, b = Accent()
    tab.line:SetColorTexture(r, g, b, 1)
    tab.line:SetShown(active and not ns.Brush.On())
    if ns.Brush.On() then
        ns.Brush.Head(tab.fill, 0.95)
    else
        Gradient(tab.fill, "VERTICAL", r, g, b, 0.34, r, g, b, 0.04)
    end
    tab.fill:SetShown(active)
    if active then
        tab.label:SetTextColor(1, 1, 1)
    else
        tab.label:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end
    tab:SetWidth(math.max(60, (tab.label:GetStringWidth() or 0) + 24))
end

-- A filter button of the front page, one of a joined group: the chosen one is filled with the accent color.
local function SetChip(chip, active)
    local r, g, b = Accent()
    if ns.Brush.On() then
        ns.Brush.Head(chip.fill, 0.95)
    else
        chip.fill:SetColorTexture(r, g, b, 0.24)
    end
    chip.fill:SetShown(active)
    if active then
        chip.label:SetTextColor(1, 1, 1)
    else
        chip.label:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end
    chip:SetWidth(math.max(48, (chip.label:GetStringWidth() or 0) + 22))
end

-- A list panel (the summary window's look) moved to the given place; returns its scroll frame.
local function Panel(fr, chrome, place)
    local scroll = chrome.MakeListPanel(fr)
    local panel = scroll:GetParent()
    panel:ClearAllPoints()
    place(panel)
    return scroll
end

local function Scrolling(scroll, child)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, (child:GetHeight() or 0) - (self:GetHeight() or 0))
        local v = (self:GetVerticalScroll() or 0) - delta * 30
        self:SetVerticalScroll(math.min(math.max(v, 0), max))
    end)
end

local function MakeTab(fr, text, onClick)
    local tab = CreateFrame("Button", nil, fr)
    tab:SetHeight(26)
    tab.label = Text(tab)
    tab.label:SetPoint("CENTER", 0, 1)
    tab.label:SetText(text)
    tab.line = tab:CreateTexture(nil, "ARTWORK")
    tab.line:SetPoint("BOTTOMLEFT")
    tab.line:SetPoint("BOTTOMRIGHT")
    tab.line:SetHeight(3)
    tab.fill = tab:CreateTexture(nil, "BACKGROUND")
    tab.fill:SetAllPoints()
    Highlight(tab, 0.08)
    tab:SetScript("OnClick", onClick)
    return tab
end

-- A flat search box: a dark well with a faint frame (the accent while typing), a magnifier and a hint text.
local function MakeFlatSearchBox(parent, hintKey)
    local box = CreateFrame("EditBox", nil, parent)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    local edges = AddEdges(box, "BORDER", 1, 1, 1, 0.12)
    local glass = box:CreateTexture(nil, "ARTWORK")
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 7, 0)
    pcall(glass.SetTexture, glass, "Interface\\Common\\UI-Searchbox-Icon")
    glass:SetVertexColor(MUTED_R, MUTED_G, MUTED_B)
    box:SetTextInsets(26, 8, 0, 0)
    box:SetFontObject("GameFontHighlightSmall")
    MatchFont(box)
    local hint = Text(box)
    hint:SetPoint("LEFT", 26, 0)
    hint:SetPoint("RIGHT", -8, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText(ns.L(hintKey or "book_search"))
    hint:SetTextColor(MUTED_R, MUTED_G, MUTED_B, 0.8)
    local function Refresh(self)
        local focused = self.HasFocus and self:HasFocus()
        hint:SetShown(not focused and (self:GetText() or "") == "")
        local r, g, b, a = 1, 1, 1, 0.12
        if focused then
            r, g, b = Accent()
            a = 0.8
        end
        for _, edge in ipairs(edges) do
            edge:SetColorTexture(r, g, b, a)
        end
    end
    box:SetScript("OnEditFocusGained", Refresh)
    box:SetScript("OnEditFocusLost", Refresh)
    box:HookScript("OnTextChanged", Refresh)
    return box
end

-- The search box of the front page: the game's search box under the Blizzard dialog look, else a flat one that
-- matches the UI addon's panels. onSearch draws the book again once typing pauses.
local function MakeSearchBox(parent, styled, onSearch, key, hintKey)
    key = key or "search"
    local ok, box = false, nil
    if styled then
        ok, box = pcall(CreateFrame, "EditBox", nil, parent, "SearchBoxTemplate")
    end
    if not ok or not box then
        box = MakeFlatSearchBox(parent, hintKey)
    end
    box.monraField = true -- the pad keyboard may fill it
    box:SetSize(250, FILTER_HEIGHT - 2)
    box:SetPoint("LEFT", parent, "LEFT", 6, 0) -- the game's search box draws its left cap outside itself
    box:SetAutoFocus(false)
    if type(box.Instructions) == "table" and box.Instructions.SetText then
        box.Instructions:SetText(ns.L(hintKey or "book_search"))
    end
    -- the search goes through every item of every dungeon: it runs once typing pauses, not on each key
    local typed = 0
    box:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        if text == (view[key] or "") then
            return
        end
        view[key] = text
        if not (C_Timer and C_Timer.After) then
            onSearch()
            return
        end
        typed = typed + 1
        local mine = typed
        C_Timer.After(SEARCH_DELAY, function()
            if mine == typed then
                onSearch()
            end
        end)
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return box
end

-- Back: an arrow button in the header, where the emblem is on the front page (the game's "previous page" arrow),
-- with its name as tooltip.
local function MakeBackButton(fr, anchor, onClick)
    local b = CreateFrame("Button", nil, fr)
    b:SetSize(28, 28)
    b:SetPoint("CENTER", anchor, "CENTER")
    b:SetFrameLevel(fr:GetFrameLevel() + 10)
    pcall(b.SetNormalTexture, b, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    pcall(b.SetPushedTexture, b, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
    pcall(b.SetHighlightTexture, b, "Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.L("book_back"), 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

-- The book's header: its emblem (the Back arrow takes its place on a dungeon's page), the name in the game's
-- journal face beside it, and a fine gold rule across the window. title: the name
-- (default: the book's); the setup guide wears the same header.
local function MakeHeader(fr, title)
    local rule = fr:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", fr, "TOPLEFT", 1, -HEADER)
    rule:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -1, -HEADER)
    rule:SetHeight(1)
    ns.Brush.Fill(rule, LINE[1], LINE[2], LINE[3], 0.85)
    if ns.Brush.On() then
        rule:SetHeight(4)
        if not title then -- the book's own name stands on a stroke (the setup guide is not painted)
            local stroke = fr:CreateTexture(nil, "ARTWORK", nil, -2)
            stroke:SetPoint("LEFT", fr, "TOPLEFT", SUMMARY_PAD + 34, -(HEADER / 2))
            stroke:SetSize(200, 32)
            ns.Brush.Head(stroke, 0.7)
        end
    end

    fr.emblem = fr:CreateTexture(nil, "ARTWORK")
    fr.emblem:SetSize(36, 36)
    fr.emblem:SetPoint("LEFT", fr, "TOPLEFT", SUMMARY_PAD, -(HEADER / 2))
    pcall(fr.emblem.SetTexture, fr.emblem, EMBLEM)

    local name = fr:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    -- the journal face only has Latin letters: both the game's language (names) and the chosen one must be Latin
    local chosen = ns.db and ns.db.language ~= "auto" and ns.db.language or nil
    if GetLocale and LATIN[GetLocale()] and (not chosen or LATIN[chosen]) then
        pcall(name.SetFont, name, TITLE_FONT, 22, "")
    end
    name:SetPoint("LEFT", fr.emblem, "RIGHT", 10, 0) -- one line with the emblem and the close button
    name:SetText(title or ns.L("book_title"))
    name:SetTextColor(HEADING[1], HEADING[2], HEADING[3])
    name:SetShadowOffset(1, -1)
    name:SetShadowColor(0, 0, 0, 1)
end

-- The group the filter buttons sit in: a dark well with a faint frame, as wide as its buttons (set by RenderHome).
local function MakeChipGroup(parent)
    local group = CreateFrame("Frame", nil, parent)
    group:SetHeight(CHIP_HEIGHT + 4)
    group:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    local bg = group:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if not ns.Brush.Ink(bg, 0.85) then
        bg:SetColorTexture(0, 0, 0, 0.45)
        AddEdges(group, "BORDER", 1, 1, 1, 0.12)
    end
    return group
end

local function MakeChip(group, text, onClick)
    local chip = CreateFrame("Button", nil, group)
    chip:SetHeight(CHIP_HEIGHT)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints()
    local hover = chip:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.06)
    chip.label = Text(chip)
    chip.label:SetPoint("CENTER", 0, 0)
    chip.label:SetText(text)
    chip:SetScript("OnClick", onClick)
    return chip
end

-- ===== shared with the other files =====
ns.BookHeader, ns.BOOK_HEADER = MakeHeader, HEADER -- the setup guide wears the book's header
ns.BookWidgets = {
    Accent = Accent, DecorateHub = DecorateHub, HubClose = HubClose, LINE = LINE, HEADING = HEADING,
    HEADING_FONT = HEADING_FONT,
    HEADER = HEADER, TOP = TOP, FOOT = FOOT, FILTER_HEIGHT = FILTER_HEIGHT,
    Text = Text, Highlight = Highlight, SetTab = SetTab, SetChip = SetChip, Panel = Panel, Scrolling = Scrolling,
    MakeTab = MakeTab, MakeSearchBox = MakeSearchBox, MakeBackButton = MakeBackButton, MakeHeader = MakeHeader,
    MakeChipGroup = MakeChipGroup, MakeChip = MakeChip,
}
