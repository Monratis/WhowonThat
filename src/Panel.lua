-- Who Won That: settings panel in Esc > Options > AddOns.
local _, ns = ...
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }

local L = ns.L
local AnnounceAnywhere, DEFAULTS = ns.AnnounceAnywhere, ns.DEFAULTS
local SummaryCall, WipeCoordination = ns.SummaryCall, ns.WipeCoordination

local f = CreateFrame("Frame") -- the event frame (its events are registered in Main.lua)
local GROUP_EVENTS = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }

-- Group chat is only watched while announcements are on (for a party or a raid): with both off the addon receives
-- no group chat at all.
local function UpdateGroupEvents()
    if not f then return end
    local on = AnnounceAnywhere()
    for i = 1, #GROUP_EVENTS do
        if on then
            f:RegisterEvent(GROUP_EVENTS[i])
        else
            f:UnregisterEvent(GROUP_EVENTS[i])
        end
    end
    if not on then
        WipeCoordination() -- claims are only kept while announcing
    end
end

-- The detail choices (party and raid) and the raid mode: anything unknown (a hand-edited file) goes back to the
-- default, so the announcement and the panel's dropdowns always see a valid value.
local DETAILS = { all = true, rolls = true, winner = true }
local RAID_MODES = { same = true, off = true, all = true }
local function ApplyDetail()
    for _, key in ipairs({ "detail", "detailRaid" }) do
        if not DETAILS[ns.db[key]] then
            ns.db[key] = DEFAULTS[key]
        end
    end
    if not RAID_MODES[ns.db.announceRaid] then
        ns.db.announceRaid = DEFAULTS.announceRaid
    end
end

-- What has to happen when a setting changes, shared by the panel and the setup guide (src/Setup.lua), so the two
-- never behave differently.
local ON_CHANGE = {
    minimapButton = function() SummaryCall(ns.MinimapButton.Apply) end,
    rollFates = function()
        if ns.db.rollFates == false then
            SummaryCall(ns.RollWindow.StopBanners) -- an alert already up goes too
        end
    end,
    rollWindow = function()
        SummaryCall(ns.RollWindow.SetEnabled, ns.db.rollWindow)
        SummaryCall(ns.LootFrames.Apply) -- the roll buttons and the toast need the roll window
    end,
    rollButtons = function() SummaryCall(ns.LootFrames.Apply) end,
    rollButtonsBelow = function() SummaryCall(ns.LootFrames.Relayout) end,
    rollTint = function() SummaryCall(ns.LootFrames.Relayout) end,
    announce = UpdateGroupEvents,
    announceRaid = UpdateGroupEvents,
    detail = ApplyDetail,
    detailRaid = ApplyDetail,
    summary = function() SummaryCall(ns.Summary.Refresh) end,
    showValues = function()
        SummaryCall(ns.Theme.Restyle) -- the roll window keeps its header: the value in it is drawn again
        SummaryCall(ns.Summary.Refresh)
    end,
    sharePrices = function()
        ns.ForgetPrices()
        SummaryCall(ns.Summary.Refresh)
    end,
    accent = function()
        SummaryCall(ns.Theme.Restyle)
        SummaryCall(ns.Summary.Refresh)
        SummaryCall(ns.LootBook.Refresh)
    end,
}

local function SettingChanged(key)
    if ON_CHANGE[key] then
        ON_CHANGE[key]()
    end
end

-- The name of a quality switch in the game's own words and the quality's color; 1 covers poor and common.
local QUALITY_NAMES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local function QualityName(q)
    local word = _G["ITEM_QUALITY" .. q .. "_DESC"]
    word = type(word) == "string" and word ~= "" and word or QUALITY_NAMES[q]
    local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
    local hex = type(c) == "table" and type(c.hex) == "string" and c.hex
    return hex and (hex .. word .. "|r") or word
end
local function QualityLabel(slot)
    if slot == 1 then
        return QualityName(0) .. " / " .. QualityName(1)
    end
    return QualityName(slot)
end

-- Accents that follow another addon, listed only while that addon is loaded (or already chosen).
local ACCENT_ADDON = { qtp = "QuestTrackerProAPI", mbs = "MonraBagSystemAPI" }

-- The menu of accent colors: { value, label } in the order of ns.ACCENTS
local function AccentChoices()
    local list = {}
    for _, a in ipairs(ns.ACCENTS) do
        local api = ACCENT_ADDON[a.id]
        if not api or type(_G[api]) == "table" or (ns.db and ns.db.accent == a.id) then
            list[#list + 1] = { a.id, L("accent_" .. a.id) }
        end
    end
    return list
end

local accentSetting -- the panel's accent setting, once the panel is built: the color picker goes through it

-- Opens the game's color picker on the custom accent color; every change shows at once and picks "custom".
-- Cancel puts back the color and the choice from before. Handles both the current picker API and the older one.
local function PickAccentColor()
    local picker = _G.ColorPickerFrame
    if not (picker and ns.db) then
        return
    end
    local oldChoice, oldHex = ns.db.accent, ns.db.accentCustom
    local r, g, b = ns.ParseHex(oldHex)
    if not r then
        r, g, b = ns.RGB("gold")
    end
    local function Apply(hex, choice)
        ns.db.accentCustom = hex
        -- a new choice goes through the setting, so the panel's dropdown shows it (its callback applies the color)
        if accentSetting and ns.db.accent ~= choice and pcall(accentSetting.SetValue, accentSetting, choice)
            and ns.db.accent == choice then
            return
        end
        ns.db.accent = choice
        SettingChanged("accent")
    end
    local function Changed()
        local nr, ng, nb = picker:GetColorRGB()
        if type(nr) == "number" then
            Apply(ns.HexOf({ nr, ng, nb }), "custom")
        end
    end
    local function Cancel()
        Apply(oldHex, oldChoice)
    end
    if picker.SetupColorPickerAndShow then
        pcall(picker.SetupColorPickerAndShow, picker, {
            r = r, g = g, b = b, hasOpacity = false, swatchFunc = Changed, cancelFunc = Cancel,
        })
    else
        picker.hasOpacity, picker.func, picker.cancelFunc = false, Changed, Cancel
        picker.previousValues = { r, g, b }
        pcall(picker.SetColorRGB, picker, r, g, b)
        if ShowUIPanel then
            ShowUIPanel(picker)
        else
            picker:Show()
        end
    end
end

-- Panel in Esc > Options > AddOns > Who Won That (Settings API from Blizzard_Settings_Shared).
-- Settings are saved straight into WhoWonThatCharDB (per character); the /wwt commands keep working.
-- Sets the "skip items below" limit (silver, 0 = off) from the popup or /wwt minvalue. Goes through the panel's
-- setting when it exists, so the slider follows.
local MIN_VALUE_MAX = 200
local minValueSetting
local function SetMinValue(text)
    local n = tonumber(text)
    if not n then
        return false
    end
    n = math.max(0, math.min(MIN_VALUE_MAX, math.floor(n + 0.5)))
    if minValueSetting then
        minValueSetting:SetValue(n)
    elseif ns.db then
        ns.db.minValueSilver = n
    end
    ns.Print(n > 0 and L("min_value_set", ns.FormatMoney(n * 100)) or L("min_value_off"))
    return true
end

local function OpenMinValuePopup()
    local function EditBoxOf(dialog)
        return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
    end
    Popup.Dialogs["WWT_MIN_VALUE"] = {
        text = L("min_value_prompt", MIN_VALUE_MAX),
        button1 = ACCEPT, button2 = CANCEL,
        hasEditBox = 1, maxLetters = 4, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self)
            local box = EditBoxOf(self)
            if box then
                box:SetText(tostring(ns.db and ns.db.minValueSilver or 0))
                box:HighlightText()
            end
        end,
        OnAccept = function(self)
            local box = EditBoxOf(self)
            if box then
                SetMinValue(box:GetText())
            end
        end,
        EditBoxOnEnterPressed = function(box)
            SetMinValue(box:GetText())
            box:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(box)
            box:GetParent():Hide()
        end,
    }
    Popup.Show("WWT_MIN_VALUE")
end

-- Slider whose value label is made by `format` (money, seconds, ...).
local function AddSlider(Settings, category, key, label, tooltip, min, max, step, format)
    local setting = Settings.RegisterAddOnSetting(category, "WWT_" .. key:upper(), key, ns.db,
        Settings.VarType.Number, label, DEFAULTS[key])
    local options = Settings.CreateSliderOptions(min, max, step)
    local mixin = _G.MinimalSliderWithSteppersMixin
    if mixin and mixin.Label and options.SetLabelFormatter then
        options:SetLabelFormatter(mixin.Label.Right, format)
    end
    local row = Settings.CreateSlider(category, setting, options, tooltip)
    return setting, row
end

-- A silver amount for a slider label, "off" at zero (also used by src/Setup.lua).
local function Money(v)
    return v <= 0 and L("off") or ns.FormatMoney(v * 100)
end

-- ===== settings picked from pictures (the Monra Addons hub, Monra - Libraries 1.3 or newer) =====
local SAMPLE_RARE = "|cff0070dd|Hitem:10399::::::::::::::|h[Blackened Defias Armor]|h|r"
local SAMPLE_EPIC = "|cffa335ee|Hitem:12640::::::::::::::|h[Lionheart Helm]|h|r"
local SAMPLE_GREEN = "|cff1eff00|Hitem:10400::::::::::::::|h[Blackened Defias Leggings]|h|r"

-- Real roll button rows, drawn at their true size and scaled down to the card, centred in it. `stack` of rows of
-- `look` (see LootFrames' SampleRow).
local function RowsPicture(links, look)
    return function(frame, width)
        local holder = CreateFrame("Frame", nil, frame)
        local full = ns.RollButtonsWidth(false) -- the one line layout, the wider of the two
        holder:SetSize(full, 1)
        local scale = math.min(1, width / full)
        holder:SetScale(scale)
        holder:SetPoint("TOP", frame, "TOP")
        local rows = {}
        for i in ipairs(links) do
            rows[i] = ns.LootFrames.SampleRow(holder, look)
            if i == 1 then
                rows[i]:SetPoint("TOP", holder, "TOP")
            else
                rows[i]:SetPoint("TOP", rows[i - 1], "BOTTOM", 0, -4)
            end
        end
        local function Paint()
            local height = -4
            for i, row in ipairs(rows) do
                row:Sample(links[i])
                height = height + (row:GetHeight() + 4) * row:GetScale()
            end
            holder:SetHeight(height)
            return math.ceil(height * scale)
        end
        return Paint(), Paint
    end
end

local function LayoutChoices()
    return {
        { value = false, label = L("layout_side"), note = L("layout_side_note"),
            build = RowsPicture({ SAMPLE_RARE }, { below = false }) },
        { value = true, label = L("layout_below"), note = L("layout_below_note"),
            build = RowsPicture({ SAMPLE_RARE }, { below = true }) },
    }
end

local function TintChoices()
    local out = {}
    for _, tint in ipairs({ "off", "soft", "strong" }) do
        out[#out + 1] = { value = tint, label = L("tint_" .. tint), note = L("tint_" .. tint .. "_note"),
            build = RowsPicture({ SAMPLE_EPIC, SAMPLE_GREEN }, { below = "setting", tint = tint }) }
    end
    return out
end

-- The summary window itself with the sample run (SummaryWindow.lua): everyone's wins, only the player's, or no
-- window at all.
local function SummaryPicture(mode)
    return function(frame, width)
        if mode ~= "off" then
            local picture, height = ns.SummaryPicture(frame, mode == "mine", width)
            picture:SetPoint("TOP", frame, "TOP")
            return height
        end
        local box = CreateFrame("Frame", nil, frame)
        box:SetSize(width, 60)
        box:SetPoint("TOP", frame, "TOP")
        local back = box:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0, 0, 0, 0.15)
        local none = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        none:SetPoint("CENTER")
        none:SetText(L("off"))
        return 60
    end
end

local function SummaryChoices()
    return {
        { value = "everyone", label = L("summary_everyone"), note = L("summary_everyone_tip"),
            build = SummaryPicture("everyone") },
        { value = "mine", label = L("summary_mine"), note = L("summary_mine_tip"), build = SummaryPicture("mine") },
        { value = "off", label = L("off"), note = L("summary_off_tip"), build = SummaryPicture("off") },
    }
end

-- ===== previews: what the settings above them will put on the screen (Monra - Libraries 1.4.1.18) =====
-- A small chat window: its tab, and the line in it. `read()` -> tab name, text, palette color (or nil).
local function ChatPreview(read)
    return function(frame, width)
        local w = math.min(width, 520)
        local tab = CreateFrame("Frame", nil, frame)
        tab:SetPoint("TOPLEFT", math.floor((width - w) / 2), 0)
        tab:SetHeight(20)
        local tabBack = tab:CreateTexture(nil, "BACKGROUND")
        tabBack:SetAllPoints()
        tabBack:SetColorTexture(0, 0, 0, 0.75)
        local name = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        name:SetPoint("CENTER")
        local body = CreateFrame("Frame", nil, frame)
        body:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, -2)
        body:SetWidth(w)
        local back = body:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0, 0, 0, 0.6)
        local line = body:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
        line:SetPoint("TOPLEFT", 10, -9)
        line:SetWidth(w - 20)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(true)
        local function Paint()
            local title, text, color = read()
            name:SetText(title)
            tab:SetWidth(math.ceil(name:GetStringWidth() or 40) + 24)
            line:SetText(text)
            if color then
                line:SetTextColor(ns.RGB(color))
            else
                line:SetTextColor(1, 1, 1)
            end
            local tall = math.max(34, math.ceil(line:GetStringHeight() or 14) + 18)
            body:SetHeight(tall)
            return 22 + tall
        end
        return Paint(), Paint
    end
end

local function TabName()
    for _, chat in ipairs(ns.ChatWindows()) do
        if chat[1] == ns.db.chatTab then return chat[2] end
    end
    local open = ns.ActiveChat()
    for _, chat in ipairs(ns.ChatWindows()) do
        if _G["ChatFrame" .. chat[1]] == open then return chat[2] end
    end
    return L("chat_tab_open")
end

local OwnLinePreview = ChatPreview(function()
    if ns.db.chatLine == false then
        return TabName(), "|cff888888" .. L("chat_line_none") .. "|r"
    end
    return TabName(), ns.CODES.brand .. "WWT|r " .. L("chat_won", SAMPLE_EPIC, "|cffc69b6dBrakk|r") .. " |cff999999("
        .. L("chat_need") .. " 87)|r"
end)

local GroupLinePreview = ChatPreview(function()
    local title = type(_G.PARTY) == "string" and _G.PARTY or "Party"
    local line = ns.db.announce == "all" and ns.SampleGroupLine and ns.SampleGroupLine()
    if not line then
        return title, "|cff888888" .. L("announce_none") .. "|r"
    end
    local ok, me = pcall(UnitName, "player")
    return title, "[" .. title .. "] " .. (ok and type(me) == "string" and me or L("sample_you")) .. ": " .. line,
        "party"
end)

-- the loot method card as it shows at the top of the screen
local function AlertPreview(frame, width)
    local card, full = ns.SampleAlertCard(frame)
    local scale = math.min(1, width / full)
    card:SetScale(scale)
    card:SetPoint("TOP", frame, "TOP")
    return math.ceil(card:GetHeight() * scale)
end

-- the setup guide offers the same choices with the same pictures
ns.PictureChoices = { layout = LayoutChoices, tint = TintChoices }

-- the roll window's own rows (RollWindowUI.lua), with the effect on and off
local function EffectChoices(kind, prefix)
    return function()
        local out = {}
        for _, on in ipairs({ true, false }) do
            local key = prefix .. (on and "_on" or "_off")
            out[#out + 1] = { value = on, label = L(key), note = L(key .. "_note"),
                build = function(frame, width)
                    local picture, height = ns.RollSamplePicture(frame, width, kind, on)
                    picture:SetPoint("TOP", frame, "TOP")
                    return height
                end }
        end
        return out
    end
end

-- The panel is split into pages (the addon's entry in the options list, with one sub-page per topic), so each
-- page stays short. A game without sub-pages gets everything on one page, each page's name as a section header.
local function RegisterPanel(api) -- api: fill the Monra Addons hub instead of the game's panel
    if not api and MonraHub and MonraHub.OpenAt then return end -- the hub is the only settings window then
    local Settings = api and api.Settings or _G.Settings
    local SettingsPanel = api and api.SettingsPanel or _G.SettingsPanel
    local CreateSettingsListSectionHeaderInitializer = api and api.CreateSettingsListSectionHeaderInitializer
        or _G.CreateSettingsListSectionHeaderInitializer
    local CreateSettingsButtonInitializer = api and api.CreateSettingsButtonInitializer
        or _G.CreateSettingsButtonInitializer
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting
        and Settings.CreateCheckbox and Settings.CreateDropdown and Settings.CreateControlTextContainer) then
        return
    end
    local hasSlider = Settings.CreateSlider and Settings.CreateSliderOptions

    local main = Settings.RegisterVerticalLayoutCategory("Monra - Who Won That")
    if not api then ns.settingsCategory = main end

    local function Layout(category)
        local panel = SettingsPanel
        local layout = panel and panel.GetLayout and panel:GetLayout(category)
        return layout and layout.AddInitializer and layout or nil
    end

    -- Section header (skipped quietly if this game version has no such widget)
    local function Header(category, text)
        local layout = Layout(category)
        if layout and CreateSettingsListSectionHeaderInitializer then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
        end
    end

    local function AddButton(category, name, text, onClick, tooltip)
        local layout = Layout(category)
        if layout and CreateSettingsButtonInitializer then
            layout:AddInitializer(CreateSettingsButtonInitializer(name, text, onClick, tooltip, true))
        end
    end

    -- A picture under the settings it shows; only the hub draws it (elsewhere there is simply none)
    local function Preview(category, build, parent, applies)
        local layout = Layout(category)
        local make = api and api.CreatePreviewInitializer
        if not (layout and make) then return end
        local row = make(L("preview"), build)
        if parent and row.SetParentInitializer then row:SetParentInitializer(parent, applies) end
        layout:AddInitializer(row)
    end

    -- A setting picked from pictures. Only the hub draws them, and only from Monra - Libraries 1.3 on: elsewhere the
    -- same setting is a checkbox (`plain` its label) or a dropdown.
    local function AddPicture(category, key, title, plain, tooltip, choices, onChange)
        local layout = Layout(category)
        local pictures = layout and api and api.CreatePictureChoiceInitializer
        local kind = type(DEFAULTS[key]) == "boolean" and Settings.VarType.Boolean or Settings.VarType.String
        local setting = Settings.RegisterAddOnSetting(category, "WWT_" .. key:upper(), key, ns.db, kind,
            pictures and title or plain, DEFAULTS[key])
        if onChange then
            setting:SetValueChangedCallback(onChange)
        end
        if pictures then
            local row = api.CreatePictureChoiceInitializer(setting, choices(), tooltip)
            layout:AddInitializer(row)
            return row
        elseif kind == Settings.VarType.Boolean then
            return Settings.CreateCheckbox(category, setting, tooltip)
        else
            return Settings.CreateDropdown(category, setting, function()
                local container = Settings.CreateControlTextContainer()
                for _, c in ipairs(choices()) do
                    container:Add(c.value, c.label, c.note)
                end
                return container:GetData()
            end, tooltip)
        end
    end

    local function Page(name)
        if Settings.RegisterVerticalLayoutSubcategory then
            local ok, sub = pcall(Settings.RegisterVerticalLayoutSubcategory, main, name)
            if ok and sub then
                return sub
            end
        end
        Header(main, name)
        return main
    end

    local function AddBool(category, key, label, tooltip, onChange)
        local setting = Settings.RegisterAddOnSetting(category, "WWT_" .. key:upper(), key, ns.db,
            Settings.VarType.Boolean, label, DEFAULTS[key])
        if onChange then
            setting:SetValueChangedCallback(onChange)
        end
        return Settings.CreateCheckbox(category, setting, tooltip)
    end

    -- Dropdown from a list of { value, label, tooltip }
    local function AddChoice(category, key, label, tooltip, choices, onChange)
        local setting = Settings.RegisterAddOnSetting(category, "WWT_" .. key:upper(), key, ns.db,
            Settings.VarType.String, label, DEFAULTS[key])
        if onChange then
            setting:SetValueChangedCallback(onChange)
        end
        local function Options()
            local container = Settings.CreateControlTextContainer()
            for _, c in ipairs(choices) do
                container:Add(c[1], c[2], c[3])
            end
            return container:GetData()
        end
        return Settings.CreateDropdown(category, setting, Options, tooltip), setting
    end

    -- One choice "from this quality up" over the five saved switches <prefix>1..5. A set saved earlier with gaps
    -- stays as it is (shown by its lowest quality) until another choice is made.
    local function AddFromQuality(category, prefix)
        local function From()
            for slot = 1, 5 do
                if ns.db[prefix .. slot] then return slot end
            end
            return 6
        end
        local setting = Settings.RegisterProxySetting(category, "WWT_" .. prefix:upper(), Settings.VarType.Number,
            L("announce_from"), 1, From,
            function(from)
                for slot = 1, 5 do ns.db[prefix .. slot] = slot >= from end
            end)
        local function Options()
            local container = Settings.CreateControlTextContainer()
            for slot = 1, 5 do container:Add(slot, QualityLabel(slot), "") end
            if From() == 6 then container:Add(6, L("off"), "") end -- else "Announce results: Off" does it
            return container:GetData()
        end
        return Settings.CreateDropdown(category, setting, Options, L("announce_quality_tip"))
    end

    -- ===== Main page: general =====
    Header(main, L("hdr_general"))
    local languages = { { "auto", L("lang_auto"), L("language_tip") } }
    for _, lang in ipairs(ns.LANGUAGES) do
        languages[#languages + 1] = { lang[1], lang[2], "" }
    end
    local language = AddChoice(main, "language", L("language"), L("language_tip"), languages, function()
        ns.Print(L("lang_reload"))
    end)
    if language then language.reload = true end
    AddBool(main, "minimapButton", L("minimap_opt"), L("minimap_opt_tip"), ON_CHANGE.minimapButton)
    -- what counts for every window and chat line
    Header(main, L("hdr_items"))
    -- items below this value (silver) are left out of the window and chat and not announced; 0 turns it off
    local minTip = L("min_value_tip")
    if not ns.HasPriceSource() then
        minTip = minTip .. "\n\n" .. ns.CODES.bad .. L("min_value_missing") .. "|r"
    end
    if hasSlider then
        local minSetting = AddSlider(Settings, main, "minValueSilver", L("min_value"), minTip, 0, MIN_VALUE_MAX, 5, Money)
        if not api then minValueSetting = minSetting end
    else
        -- (the typed value: only where there is no slider)
        AddButton(main, L("min_value"), L("min_value_btn"), OpenMinValuePopup, L("min_value_tip"))
    end
    AddBool(main, "showValues", L("values_opt"), L("values_opt_tip"), ON_CHANGE.showValues)
    AddBool(main, "sharePrices", L("share_prices_opt"), L("share_prices_tip"), ON_CHANGE.sharePrices)
    local alertInit = AddBool(main, "masterLootAlert", L("ml_opt"), L("ml_opt_tip"))
    Preview(main, AlertPreview, alertInit, function() return ns.db.masterLootAlert ~= false end)

    Header(main, L("hdr_look"))
    if MonraTheme then
        local themes = { { "own", L("win_theme_own") }, { "monra_follow", L("win_theme_follow") },
            { "flat", L("win_theme_flat") } }
        for _, id in ipairs(MonraTheme.ORDER) do themes[#themes + 1] = { id, MonraTheme.THEMES[id].name } end
        local theme = AddChoice(main, "theme", L("win_theme"), L("win_theme_tip"), themes, function()
            ns.Print(L("win_theme_tip"))
        end)
        if theme then theme.reload = true end
    end
    local _, accent = AddChoice(main, "accent", L("accent"), L("accent_tip"), AccentChoices(), ON_CHANGE.accent)
    if not api then accentSetting = accent end
    AddButton(main, L("accent_custom"), L("accent_pick"), PickAccentColor, L("accent_pick_tip"))
    -- (Setup.lua loads after this file; the panel is registered once every file has loaded)
    AddButton(main, L("setup_title"), L("setup_open_btn"), function() ns.ShowSetup() end, L("setup_open_tip"))

    -- ===== Roll window =====
    -- a child setting is hidden (or greyed out) while its parent says it does not apply
    local function Under(init, parent, applies)
        if init and init.SetParentInitializer and parent then
            init:SetParentInitializer(parent, applies)
        end
    end
    local window = Page(L("hdr_window"))
    local windowInit = AddBool(window, "rollWindow", L("window_opt"), L("window_opt_tip"), ON_CHANGE.rollWindow)
    local function WindowOn() return ns.db.rollWindow and true or false end
    AddButton(window, L("rw_demo_name"), L("rw_demo"), function() SummaryCall(ns.RollWindow.Demo) end, L("rw_demo_tip"))
    if hasSlider then
        -- how long a result stays before the window fades away (0 = never)
        local _, fade = AddSlider(Settings, window, "rollWinFade", L("rw_fade"), L("rw_fade_tip"), 0, 60, 5, function(v)
            return v <= 0 and L("rw_fade_never") or L("rw_fade_seconds", v)
        end)
        Under(fade, windowInit, WindowOn)
    end
    Under(AddPicture(window, "rollReels", L("reels_pick"), L("reels_opt"), L("reels_tip"),
        EffectChoices("reels", "reels")), windowInit, WindowOn)
    Under(AddPicture(window, "rollFates", L("fates_opt"), L("fates_opt"), L("fates_opt_tip"),
        EffectChoices("fates", "fates"), ON_CHANGE.rollFates), windowInit, WindowOn)
    AddButton(window, L("rw_reset_name"), L("rw_reset"), function() SummaryCall(ns.RollWindow.ResetPos) end,
        L("rw_reset_tip"))
    -- sounds: the list and the playing are Monra - Libraries'; picking one plays it
    if MonraSounds then
        Header(window, L("hdr_sounds"))
        local function AddSound(kind, key, default)
            local function Play() MonraSounds.Play(ns.db[key], default) end
            local row = AddChoice(window, key, L(key), L(key .. "_tip"), MonraSounds.Choices(kind, ns.ActiveLocale()), Play)
            if row then row.preview = Play end -- the hub draws a play button beside the list
            Under(row, windowInit, WindowOn)
        end
        AddSound("win", "soundWin", "UI_EPICLOOT_TOAST")
        AddSound("lose", "soundLose", "IG_QUEST_LOG_ABANDON_QUEST")
    end

    -- ===== Roll buttons, and the auto rolls they make (every rule off until turned on; never Need) =====
    local buttons = Page(L("hdr_buttons"))
    local buttonsInit = AddBool(buttons, "rollButtons", L("rb_opt"), L("rb_opt_tip"), ON_CHANGE.rollButtons)
    Under(buttonsInit, windowInit, WindowOn)
    local function ButtonsOn() return ns.db.rollWindow and ns.db.rollButtons and true or false end
    local function UnderButtons(init) Under(init, buttonsInit, ButtonsOn) end
    UnderButtons(AddPicture(buttons, "rollButtonsBelow", L("layout_pick"), L("below_opt"), L("below_opt_tip"),
        LayoutChoices, ON_CHANGE.rollButtonsBelow))
    UnderButtons(AddPicture(buttons, "rollTint", L("tint_pick"), L("tint_pick"), L("tint_tip"), TintChoices,
        ON_CHANGE.rollTint))
    AddBool(buttons, "letterIcons", L("letters_opt"), L("letters_opt_tip"))
    Header(buttons, L("hdr_auto"))
    UnderButtons(AddChoice(buttons, "autoUnusable", L("auto_unusable"), L("auto_unusable_tip", ns.AutoRoll.Delay()), {
        { "off", L("off"), "" },
        { "greed", L("auto_greed"), "" },
        { "pass", L("auto_pass"), "" },
    }))
    UnderButtons(AddBool(buttons, "autoJunk", L("auto_junk"), L("auto_junk_tip", ns.AutoRoll.Delay()) .. "\n\n" .. L("auto_crate_note")))
    UnderButtons(AddChoice(buttons, "autoRunes", L("auto_runes"), L("auto_runes_tip", ns.AutoRoll.Delay()), {
        { "off", L("off"), "" },
        { "greed", L("auto_greed"), "" },
        { "pass", L("auto_pass"), "" },
    }))
    -- items marked as junk in Monra Bag System: only offered with that addon (or once it is on and the addon is gone)
    if ns.AutoRoll.MarkedJunkOffered() then
        UnderButtons(AddChoice(buttons, "autoMarkedJunk", L("auto_marked"), L("auto_marked_tip", ns.AutoRoll.Delay()), {
            { "off", L("off"), "" },
            { "greed", L("auto_greed"), "" },
            { "pass", L("auto_pass"), "" },
        }))
    end
    if hasSlider then
        local _, cheap = AddSlider(Settings, buttons, "autoGreedBelow", L("auto_cheap"), L("auto_cheap_tip", ns.AutoRoll.Delay()), 0, 500, 5, Money)
        UnderButtons(cheap)
        local _, delay = AddSlider(Settings, buttons, "autoDelay", L("auto_delay"), L("auto_delay_tip"), 3, 60, 1, function(v)
            return L("rw_fade_seconds", v)
        end)
        UnderButtons(delay)
    end

    -- ===== Chat: your own line first, then what the group reads =====
    local group = Page(L("hdr_chat"))
    Header(group, L("hdr_own_chat"))
    local lineInit = AddBool(group, "chatLine", L("chat_line_opt"), L("chat_line_opt_tip"))
    do
        local setting = Settings.RegisterAddOnSetting(group, "WWT_CHATTAB", "chatTab", ns.db,
            Settings.VarType.Number, L("chat_tab"), DEFAULTS.chatTab)
        Under(Settings.CreateDropdown(group, setting, function()
            local container = Settings.CreateControlTextContainer()
            container:Add(0, L("chat_tab_open"), "")
            for _, w in ipairs(ns.ChatWindows()) do container:Add(w[1], w[2], "") end
            return container:GetData()
        end, L("chat_tab_tip")), lineInit, function() return ns.db.chatLine ~= false end)
    end

    Preview(group, OwnLinePreview)

    Header(group, L("hdr_group"))
    local announceInit = AddChoice(group, "announce", L("announce"), L("announce_tip"), {
        { "off", L("off"), L("announce_off_tip") },
        { "all", L("announce_all"), L("announce_all_tip") },
    }, ON_CHANGE.announce)
    local function PartyOn()
        return ns.db.announce ~= "off"
    end
    Under(AddChoice(group, "detail", L("detail"), L("detail_tip"), {
        { "all", L("detail_all"), L("detail_all_tip") },
        { "rolls", L("detail_rolls"), L("detail_rolls_tip") },
        { "winner", L("detail_winner"), L("detail_winner_tip") },
    }, ON_CHANGE.detail), announceInit, PartyOn)
    Under(AddFromQuality(group, "announceQ"), announceInit, PartyOn)
    Preview(group, GroupLinePreview)

    -- the raid: the party settings above, nothing, or its own detail and qualities
    Header(group, L("hdr_raid"))
    local raidInit = AddChoice(group, "announceRaid", L("announce_raid"), L("announce_raid_tip"), {
        { "same", L("announce_raid_same"), L("announce_raid_same_tip") },
        { "off", L("off"), L("announce_raid_off_tip") },
        { "all", L("announce_raid_own"), L("announce_raid_own_tip") },
    }, ON_CHANGE.announceRaid)
    local function RaidOwn()
        return ns.db.announceRaid == "all"
    end
    Under(AddChoice(group, "detailRaid", L("detail"), L("detail_tip"), {
        { "all", L("detail_all"), L("detail_all_tip") },
        { "rolls", L("detail_rolls"), L("detail_rolls_tip") },
        { "winner", L("detail_winner"), L("detail_winner_tip") },
    }, ON_CHANGE.detailRaid), raidInit, RaidOwn)
    Under(AddFromQuality(group, "raidQ"), raidInit, RaidOwn)

    -- ===== Dungeon summary =====
    local summary = Page(L("hdr_summary"))
    AddPicture(summary, "summary", L("summary"), L("summary"), L("summary_tip"), SummaryChoices, ON_CHANGE.summary)
    Header(summary, L("hdr_popup"))
    AddButton(summary, L("btn_move_name"), L("btn_move"), ns.MoveSummaryButton, L("btn_move_tip"))
    AddButton(summary, L("btn_reset_name"), L("btn_reset"), ns.ResetSummaryButtonPos, L("btn_reset_tip"))

    if not api then ns.RegisterIntegrations(main) end
    Settings.RegisterAddOnCategory(main)
end

if MonraHub then MonraHub:Register("WhoWonThat", RegisterPanel) end

-- the card on the hub's page of this addon: the last wins of this run, newest first
if MonraHub and MonraHub.SetInfo then
    MonraHub:SetInfo("WhoWonThat", function()
        local results = ns.RW and ns.RW.results
        if not results or #results == 0 then return end
        local lines = {}
        for i = #results, math.max(1, #results - 2), -1 do
            local r = results[i]
            local how = r.kind == "need" and " won with Need" or r.kind == "greed" and " won with Greed" or " won"
            lines[#lines + 1] = { r.item, (r.isSelf and "You" or r.short or "?") .. how, r.roll and tostring(r.roll) or "" }
        end
        return "Last loot", lines
    end)
end

-- ===== shared with the other files =====
ns.eventFrame = f
ns.ApplyDetail, ns.RegisterPanel, ns.SetMinValue, ns.UpdateGroupEvents = ApplyDetail, RegisterPanel, SetMinValue, UpdateGroupEvents
ns.SettingChanged, ns.PickAccentColor, ns.SilverOrOff = SettingChanged, PickAccentColor, Money
