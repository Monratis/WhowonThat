-- Who Won That: the "Integrations" page under the addon's settings (Esc > Options > AddOns > Who Won That). It lists
-- the optional addons Who Won That works with, what each one adds, whether it is active right now, and a link to
-- its download page. The game cannot open a browser, so a link opens a box with the address ready to copy.
local _, ns = ...
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }

local L = ns.L

local CURSE = "https://www.curseforge.com/wow/addons/"
local ROW_H, HEADER_H = 26, 24
local GREEN, YELLOW, GREY = ns.CODES.good, ns.CODES.caution, ns.CODES.dim

local function Global(name)
    return function()
        local value = _G[name]
        return type(value) == "table" or type(value) == "function"
    end
end

local function PriceSource(name)
    return function()
        return ns.PriceSourceActive(name)
    end
end

-- Grouped by what they add. folder = the addon's folder name (to tell "installed but turned off" from "missing"),
-- active = whether Who Won That can use it right now.
local GROUPS = {
    { header = "int_hdr_prices", feature = "int_feat_price", icon = "Interface\\Icons\\INV_Misc_Coin_01", entries = {
        { name = "Auctionator", folder = "Auctionator", active = PriceSource("Auctionator"), url = CURSE .. "auctionator" },
        { name = "Monra - Quest Buddy", folder = "QuestTrackerPro", active = PriceSource("Monra - Quest Buddy"), url = CURSE .. "qtp" },
        { name = "TradeSkillMaster", folder = "TradeSkillMaster", active = PriceSource("TSM"), url = CURSE .. "tradeskill-master" },
        { name = "AuctionDB (AHDB)", folder = "AuctionDB", active = PriceSource("AuctionDB"), url = CURSE .. "auction-house-database" },
        { name = "Naowh Forever", folder = "NaowhForever", active = PriceSource("Naowh"), url = CURSE .. "naowhforever" },
        { name = "Forever Ledger", folder = "ForeverLedger", active = PriceSource("Forever Ledger"), url = CURSE .. "forever-ledger" },
        { name = "Booty Bay Broker", folder = "BootyBayBroker", active = PriceSource("Booty Bay Broker"), url = CURSE .. "bootybaybroker" },
    } },
    { header = "int_hdr_items", icon = "Interface\\Icons\\INV_Chest_Plate06", entries = {
        { name = "Pawn", folder = "Pawn", feature = "int_feat_upgrade", active = function() return ns.PawnReady() end,
            url = CURSE .. "pawn" },
        { name = "GearQuest Forever", folder = "GearQuestForever", feature = "int_feat_stats", active = Global("GearQuest"),
            url = CURSE .. "gearquest-forever" },
    } },
    { header = "int_hdr_ui", feature = "int_feat_ui", icon = "Interface\\Icons\\INV_Misc_Gear_01", entries = {
        { name = "EllesmereUI", folder = "EllesmereUI", active = Global("EllesmereUI"), url = CURSE .. "ellesmereui" },
        { name = "ElvUI", folder = "ElvUI", active = Global("ElvUI"), url = "https://tukui.org/elvui" },
        { name = "Tukui", folder = "Tukui", active = Global("Tukui"), url = "https://tukui.org/tukui" },
        { name = "SpartanUI", folder = "SpartanUI", active = Global("SUI"), url = CURSE .. "spartan-ui" },
        { name = "Class Colors", folder = "!ClassColors", feature = "int_feat_colors", active = Global("CUSTOM_CLASS_COLORS"),
            url = CURSE .. "classcolors" },
    } },
    -- the author's companion addons; an entry's own icon stands in while its addon is not installed
    { header = "int_hdr_companions", icon = "Interface\\GossipFrame\\AvailableQuestIcon", entries = {
        { name = "Monra - Quest Buddy", folder = "QuestTrackerPro", feature = "int_feat_quests", active = Global("QuestTrackerProAPI"),
            url = CURSE .. "qtp" },
        { name = "Monra UI", folder = "MonraUIBags", feature = "int_feat_mbs", active = Global("MonraBagSystemAPI"),
            icon = "Interface\\Icons\\INV_Misc_Bag_08", url = CURSE .. "monra-ui-replacement" },
    } },
}

-- "active", "off" (installed but not loaded) or "missing".
local function Status(entry)
    local ok, active = pcall(entry.active)
    if ok and active then
        return "active"
    end
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if getInfo then
        local found, name, _, _, _, reason = pcall(getInfo, entry.folder)
        if found and type(name) == "string" and reason ~= "MISSING" then
            return "off"
        end
    end
    return "missing"
end

local STATUS_TEXT = {
    active = function() return GREEN .. L("int_active") .. "|r" end,
    off = function() return YELLOW .. L("int_off") .. "|r" end,
    missing = function() return GREY .. L("int_missing") .. "|r" end,
}

-- The addon's own icon when it is installed, otherwise the entry's or the group's.
local function IconOf(entry, fallback)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if getMeta then
        local ok, icon = pcall(getMeta, entry.folder, "IconTexture")
        if ok and type(icon) == "string" and icon ~= "" then
            return icon
        end
    end
    return entry.icon or fallback
end

-- The text of a link's button: the site it opens.
local function LinkLabel(url)
    if url:find("curseforge.com", 1, true) then
        return "CurseForge"
    elseif url:find("tukui.org", 1, true) then
        return "tukui.org"
    end
    return url:match("^%a+://([^/]+)") or url
end

-- A box with the link selected, so Ctrl+C copies it. Typing cannot change the address.
local function ShowLink(name, url)
    local function EditBoxOf(dialog)
        return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
    end
    Popup.Dialogs["WWT_LINK"] = Popup.Dialogs["WWT_LINK"] or {
        text = "%s\n\n" .. L("int_copy"),
        button1 = _G.CLOSE or _G.OKAY or "Close",
        hasEditBox = 1, copy = true, editBoxWidth = 340, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self)
            local box = EditBoxOf(self)
            if box then
                box:SetText(self.data or "")
                box:HighlightText()
                box:SetFocus()
            end
        end,
        EditBoxOnTextChanged = function(box)
            local data = box:GetParent().data
            if data and box:GetText() ~= data then
                box:SetText(data)
                box:HighlightText()
            end
        end,
        EditBoxOnEnterPressed = function(box)
            box:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(box)
            box:GetParent():Hide()
        end,
    }
    -- some game versions hand the data over only after OnShow ran, so the address is filled in here as well
    local dialog = Popup.Show("WWT_LINK", name, nil, url)
    local box = dialog and EditBoxOf(dialog)
    if box then
        dialog.data = url
        box:SetText(url)
        box:HighlightText()
        box:SetFocus()
    end
end

local function MakeRow(page, entry, group, y, stripe)
    local row = CreateFrame("Frame", nil, page)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -y)
    row:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -y)
    if stripe then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.04)
    end
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetTexture(IconOf(entry, group.icon))
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    name:SetWidth(150)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetText(entry.name)
    local link = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    link:SetSize(96, 20)
    link:SetPoint("RIGHT", -2, 0)
    link:SetText(LinkLabel(entry.url))
    link:SetScript("OnClick", function()
        ShowLink(entry.name, entry.url)
    end)
    local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("RIGHT", link, "LEFT", -10, 0)
    status:SetWidth(120)
    status:SetJustifyH("RIGHT")
    local feature = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    feature:SetPoint("LEFT", name, "RIGHT", 8, 0)
    feature:SetPoint("RIGHT", status, "LEFT", -8, 0)
    feature:SetJustifyH("LEFT")
    feature:SetWordWrap(false)
    feature:SetText(L(entry.feature or group.feature))
    row.Refresh = function()
        status:SetText(STATUS_TEXT[Status(entry)]())
    end
    return row
end

local function BuildPage()
    local page = CreateFrame("Frame")
    local title = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", 12, -14)
    title:SetText(L("int_title"))
    local intro = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    intro:SetJustifyH("LEFT")
    intro:SetText(L("int_intro"))
    local rows = {}
    local y = 76
    for _, group in ipairs(GROUPS) do
        local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        header:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(y + 6))
        header:SetText(L(group.header))
        y = y + HEADER_H
        for i, entry in ipairs(group.entries) do
            rows[#rows + 1] = MakeRow(page, entry, group, y, i % 2 == 1)
            y = y + ROW_H
        end
        y = y + 6
    end
    -- Handled conflicts: only the counts here (the full list would make the page too tall); the button opens the
    -- shared "who does what" window of the author's addons
    local conflictsHeader = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    conflictsHeader:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(y + 6))
    conflictsHeader:SetText(L("cf_title"))
    local choose = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    choose:SetSize(190, 20)
    choose:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -(y + 2))
    choose:SetText(L("cf_choose"))
    choose:SetScript("OnClick", function()
        ns.SummaryCall(ns.Conflicts.OpenCenter)
    end)
    y = y + HEADER_H
    local conflicts = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    conflicts:SetPoint("TOPLEFT", page, "TOPLEFT", 18, -y)
    conflicts:SetPoint("RIGHT", page, "RIGHT", -14, 0)
    conflicts:SetJustifyH("LEFT")
    -- statuses are read each time the page opens: an addon may have been turned on or off since
    page:SetScript("OnShow", function()
        for _, row in ipairs(rows) do
            row.Refresh()
        end
        local ok, summary = pcall(ns.Conflicts.Summary)
        conflicts:SetText(ok and summary or (GREY .. L("cf_none") .. "|r"))
    end)
    page.conflicts, page.chooseConflicts = conflicts, choose
    page:Hide()
    return page
end

-- Adds the page under the addon's settings category (Panel.lua calls this while building the panel).
local function RegisterIntegrations(category)
    if not (Settings and Settings.RegisterCanvasLayoutSubcategory) then
        return
    end
    local page = BuildPage()
    Settings.RegisterCanvasLayoutSubcategory(category, page, L("int_title"))
end

-- ===== shared with the other files =====
ns.RegisterIntegrations = RegisterIntegrations
-- the setup guide shows the same list: what was found, what it adds, and links to the recommended ones
ns.Integrations = { GROUPS = GROUPS, Status = Status, STATUS_TEXT = STATUS_TEXT, IconOf = IconOf, ShowLink = ShowLink,
    LinkLabel = LinkLabel }
