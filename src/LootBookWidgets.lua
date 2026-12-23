-- Who Won That: the loot book's building blocks. Its header (also worn by the setup guide), list panels, tabs, the
-- search box, the Back arrow and the filter buttons. The book itself is put together in src/LootBook.lua.
local _, ns = ...

local MatchFont, MUTED_B, MUTED_G, MUTED_R = ns.MatchFont, ns.MUTED_B, ns.MUTED_G, ns.MUTED_R
local Accent, Gradient, AddEdges, SUMMARY_PAD = ns.SummaryAccent, ns.Gradient, ns.AddEdges, ns.SUMMARY_PAD
local view = ns.BookData.view

local HEADER = 58                                          -- the book's own header: emblem, title, close button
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
local GOLD_R, GOLD_G, GOLD_B = ns.RGB("title")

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
    tab.line:SetShown(active)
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
    chip.fill:SetColorTexture(r, g, b, 0.24)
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
    tab:SetHeight(24)
    tab.label = Text(tab)
    tab.label:SetPoint("CENTER", 0, 1)
    tab.label:SetText(text)
    tab.line = tab:CreateTexture(nil, "ARTWORK")
    tab.line:SetPoint("BOTTOMLEFT")
    tab.line:SetPoint("BOTTOMRIGHT")
    tab.line:SetHeight(2)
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
-- journal face, the addon's name under it, and a fine rule in the accent color across the window. title: the name
-- (default: the book's); the setup guide wears the same header.
local function MakeHeader(fr, title)
    local glow = fr:CreateTexture(nil, "BORDER")
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("TOPRIGHT", -1, -1)
    glow:SetHeight(HEADER)
    local rule = fr:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", fr, "TOPLEFT", SUMMARY_PAD, -HEADER)
    rule:SetPoint("TOPRIGHT", fr, "TOPRIGHT", -SUMMARY_PAD, -HEADER)
    rule:SetHeight(1)
    local function Paint()
        local r, g, b = Accent()
        Gradient(glow, "VERTICAL", r, g, b, 0, r, g, b, 0.08)
        Gradient(rule, "HORIZONTAL", r, g, b, 0.7, r, g, b, 0.05)
    end
    Paint()
    ns.Theme.OnRestyle(Paint) -- a new accent color in the settings

    fr.emblem = fr:CreateTexture(nil, "ARTWORK")
    fr.emblem:SetSize(50, 50)
    fr.emblem:SetPoint("LEFT", fr, "TOPLEFT", SUMMARY_PAD, -(HEADER / 2) - 1)
    pcall(fr.emblem.SetTexture, fr.emblem, EMBLEM)

    local name = fr:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    -- the journal face only has Latin letters: both the game's language (names) and the chosen one must be Latin
    local chosen = ns.db and ns.db.language ~= "auto" and ns.db.language or nil
    if GetLocale and LATIN[GetLocale()] and (not chosen or LATIN[chosen]) then
        pcall(name.SetFont, name, TITLE_FONT, 22, "")
    end
    name:SetPoint("TOP", fr, "TOP", 0, -10) -- the name and the addon's name under it, centered over the book
    name:SetText(title or ns.L("book_title"))
    name:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    name:SetShadowOffset(1, -1)
    name:SetShadowColor(0, 0, 0, 1)
    local sub = Text(fr)
    sub:SetPoint("TOP", name, "BOTTOM", 0, -2)
    sub:SetText("Monra - Who Won That")
    sub:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
end

-- The group the filter buttons sit in: a dark well with a faint frame, as wide as its buttons (set by RenderHome).
local function MakeChipGroup(parent)
    local group = CreateFrame("Frame", nil, parent)
    group:SetHeight(CHIP_HEIGHT + 4)
    group:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    local bg = group:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    AddEdges(group, "BORDER", 1, 1, 1, 0.12)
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
    HEADER = HEADER, TOP = TOP, FOOT = FOOT, FILTER_HEIGHT = FILTER_HEIGHT,
    Text = Text, Highlight = Highlight, SetTab = SetTab, SetChip = SetChip, Panel = Panel, Scrolling = Scrolling,
    MakeTab = MakeTab, MakeSearchBox = MakeSearchBox, MakeBackButton = MakeBackButton, MakeHeader = MakeHeader,
    MakeChipGroup = MakeChipGroup, MakeChip = MakeChip,
}
