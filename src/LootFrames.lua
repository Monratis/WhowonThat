-- Who Won That: the addon's own roll buttons and loot toast, in place of the game's.
--  * Roll buttons: every roll you may roll on gets a row where the game shows its roll popups - the item, its
--    countdown and Need / Greed / Disenchant / Pass. The game builds its roll popups (GroupLootFrame1..N inside GroupLootContainer)
--    from START_LOOT_ROLL through its internal game event router. While our buttons are on, that one route is closed
--    (GameEvent.UnregisterInternalEvent), so no popup is ever built and GroupLootContainer - a frame of the managed
--    bottom column - is never touched by addon code. Opening the route again from here would run the game's popup
--    code under our taint, so turning the buttons off takes a /reload; until then the buttons keep showing rolls.
--    When EllesmereUI's or ElvUI's own roll list is on, or under WoW Forever's Gamepad interface style (it has its
--    own roll frame, which the closed route does not reach), the addon stays out of the way.
--  * Loot toast: when you win a roll, the addon's own toast shows it once the numbers have landed in the roll window,
--    in the item's rarity look. The game's "you won" toast would come at once, with its own sound, before the
--    numbers land - two sounds for one win. So while our toast is on, the game's AlertFrame does not hear
--    LOOT_ITEM_ROLL_WON (given back when the toast is turned off), and items the roll window does not show
--    (ignored or below the minimum value) get our toast and the win sound right away. Should the game's toast still
--    come some other way, it is put away as it shows (LootAlertSystem) and our window keeps quiet for that win.
local _, ns = ...

local IsSecret, PlainString = ns.IsSecret, ns.PlainString
local L = ns.L
local Anim, RollFX, Theme = ns.Anim, ns.RollFX, ns.Theme
local ART, Gradient, PlainNumber, StyleItemBorder = ns.ART, ns.Gradient, ns.PlainNumber, ns.StyleItemBorder
local TrySetFile, UsableName, ItemLabel, UpgradeMarker = ns.TrySetFile, ns.UsableName, ns.ItemLabel, ns.UpgradeMarker

local SLOT = 44                 -- row A: the item's icon
local SLOT_X, SLOT_Y = 12, 12   -- where it sits: its glow needs room on every side
local BTN = 28                  -- row B: the roll buttons, smaller than the icon
local HEAD_H = 68               -- row A: the icon and the item's name
local BAR_TOP, BAR_H = HEAD_H, 4 -- the countdown bar, under the head and across the row
local BTN_TOP = HEAD_H + BAR_H + 4 -- row B: the roll buttons, in columns
local ROW_H, ROW_GAP = BTN_TOP + BTN + 2, 4 -- one item is two rows: the head and the buttons
local COL_PAD = 6               -- side room of the button columns
local MAX_ROWS = 8
local MORE_H = 20               -- the band above the rows that shows how many rolls wait for a free row
local LIFT = 30                 -- pixels above the game's own roll popup spot (clear of what sits right under it)
local PROMPT_W = 400            -- wider than the game's 277 pixel roll popup: easy to see and to hit
local MIN_W, MAX_W = 300, 800   -- the width the window takes (a saved one is kept, clamped to this range)
local PREVIEW_H = 2 * ROW_H + ROW_GAP -- the stand-in shown in a layout editor: two rows
local CHOSEN_HOLD = 0.9         -- seconds a row stays after you chose, showing your choice
local TOAST_W, TOAST_H, TOAST_ICON = 290, 60, 40
local TOAST_TIME = 5            -- seconds a toast stays (plus the item's extra hold)
local MUTED = ns.CODES.muted
local TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil

-- right to left: Pass on the far right, Need nearest the item (the order of the game's own frame, mirrored).
-- artY: how far above the texture's middle its picture's middle is, in the texture's own 32 pixels (measured on
-- the game's art: the coin fills only its top 24 rows), so the auto roll countdown sits on the coin, not under it.
local BUTTONS = {
    { type = 0, tex = "Interface\\Buttons\\UI-GroupLoot-Pass", label = "PASS", fallback = "Pass", artY = -0.5 },
    { type = 3, tex = "Interface\\Buttons\\UI-GroupLoot-DE", label = "ROLL_DISENCHANT", fallback = "Disenchant",
        can = 8, reason = 11, artY = 1.5 },
    { type = 2, tex = "Interface\\Buttons\\UI-GroupLoot-Coin", label = "GREED", fallback = "Greed", can = 7, reason = 10,
        kind = "greed", artY = 3.5 },
    { type = 1, tex = "Interface\\Buttons\\UI-GroupLoot-Dice", label = "NEED", fallback = "Need", can = 6, reason = 9,
        kind = "need", artY = 2 },
}

-- The width the window takes: the one saved while it could still be dragged, or the default.
local function SavedWidth()
    local w = ns.db and ns.db.rollBtnWidth
    if type(w) == "number" then
        return math.max(MIN_W, math.min(MAX_W, math.floor(w + 0.5)))
    end
    return PROMPT_W
end

local function Label(b)
    local text = _G[b.label]
    return type(text) == "string" and text or b.fallback
end

local function Enabled(key)
    return ns.db ~= nil and ns.db.rollWindow ~= false and ns.db[key] ~= false
end

-- The addon's own toast when you win a roll (in place of the game's alert): always on while the roll window is,
-- since it follows the window's numbers landing.
local function ToastOn()
    return ns.db ~= nil and ns.db.rollWindow ~= false
end

-- EllesmereUI's or ElvUI's own roll list is on: two sets of buttons would only confuse.
local function OtherRollFrames()
    local eui = type(_G.EllesmereUI) == "table" and _G.EllesmereUI._LootRolls
    if type(eui) == "table" and type(eui.Suppressed) == "function" then
        local ok, on = pcall(eui.Suppressed)
        if ok and on then
            return true
        end
    end
    local engine = type(_G.ElvUI) == "table" and _G.ElvUI[1]
    if type(engine) ~= "table" then
        return false
    end
    local ok, on = pcall(function() return engine.private.general.lootRoll end)
    return ok and on == true
end

-- WoW Forever's Gamepad interface style drives its own roll frame with the controller.
local function GamepadStyle()
    local style, types = _G.C_InputInterfaceStyle, _G.Enum and _G.Enum.InputDeviceInterfaceType
    if type(style) ~= "table" or type(style.GetCurrentStyle) ~= "function" or type(types) ~= "table" then
        return false
    end
    local ok, current = pcall(style.GetCurrentStyle)
    return ok and current ~= nil and current == types.Gamepad
end

-- ===== the roll buttons =====
local prompt               -- the container of the rows, in the game's own roll popup spot
local entries = {}         -- { id = rollID, link, duration, row, chosenAt }, oldest first
local waiting = {}         -- rollIDs past the MAX_ROWS on screen, oldest first: each takes the next free row
local durations = {}       -- [rollID] = seconds the roll lasts (from START_LOOT_ROLL)
local rowPool = {}
local suppressed = false   -- the game's popup route is closed (for the rest of the session)

-- Closes the game's popup route. A client that cannot close it keeps its popups and gets no buttons: never both.
local function Suppress()
    if suppressed or OtherRollFrames() or GamepadStyle() then
        return
    end
    local ge = _G.GameEvent
    if type(ge) == "table" and type(ge.UnregisterInternalEvent) == "function"
        and pcall(ge.UnregisterInternalEvent, "START_LOOT_ROLL") then
        suppressed = true
    end
end

-- Our buttons stand in for the game's popups (once the route is closed they show every roll, even after the option
-- was turned off, until the next /reload).
local function ButtonsOn()
    return suppressed and not GamepadStyle()
end

local function RollInfo(id)
    if not GetLootRollItemInfo then
        return nil
    end
    local info = { pcall(GetLootRollItemInfo, id) }
    if not info[1] then
        return nil
    end
    table.remove(info, 1)
    return info
end

local function TimeLeft(id)
    if not GetLootRollTimeLeft then
        return nil
    end
    local ok, ms = pcall(GetLootRollTimeLeft, id)
    return ok and PlainNumber(ms) and ms / 1000 or nil
end

local Layout, Remove, Chosen, DemoAutoTick, Add

local function SlotEnter(self)
    if not GameTooltip or not (self.rollID or self.link) then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local shown = self.rollID and GameTooltip.SetLootRollItem
        and pcall(GameTooltip.SetLootRollItem, GameTooltip, self.rollID)
    if not shown and self.link then
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    end
    ns.AddQuestTooltip(GameTooltip, self.link)
    GameTooltip:Show()
end

-- The auto roll countdown on a button (nil hides it). A letter under it is dimmed so the number stays readable.
-- It sits on the middle of the picture: the letter's (the button's middle), else the game's art.
local function SetCount(b, seconds)
    b.count:SetText(seconds or "")
    b.count:SetShown(seconds ~= nil)
    b.letter:SetAlpha(seconds and 0.25 or 1)
    if seconds then
        local y = b.letter:IsShown() and 0 or (b.def.artY or 0) * BTN / 32
        b.count:ClearAllPoints()
        b.count:SetPoint("CENTER", b, "CENTER", 0, y)
    end
end

-- Need / Greed as a colored N / G instead of the dice and the coin (the "letters" setting); the textures stay on
-- the button, only hidden, so turning the setting off brings them back at the next roll.
local function StyleButton(b)
    local letter = b.def.kind and ns.KindLetter(b.def.kind)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }) do
        local tex = b[get] and b[get](b)
        if tex then
            tex:SetAlpha(letter and 0 or 1)
        end
    end
    b.letter:SetText(letter or "")
    b.letter:SetShown(letter ~= nil)
    if letter then
        b.letter:SetTextColor(ns.RGB(b.def.kind))
    end
end

local function ButtonEnter(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(Label(self.def), 1, 1, 1)
    if self.why then
        GameTooltip:AddLine(self.why, 1, 0.35, 0.3, true)
    end
    local auto = self.entry and self.entry.auto
    if auto and auto.type == self.def.type then
        GameTooltip:AddLine(L("auto_tip", math.max(0, math.ceil(auto.at - GetTime())), auto.why), 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

-- A right-click stops the auto roll countdown and leaves the pick to you; it never rolls.
local function CancelAuto(e)
    e.auto, e.demoAuto, e.noAuto = nil, nil, true
    for _, b in ipairs(e.row.buttons) do
        SetCount(b, nil)
    end
    if GameTooltip and GameTooltip:IsShown() then
        GameTooltip:Hide()
    end
end

local function ButtonClick(self, button)
    local e = self.entry
    if button == "RightButton" then
        if e and (e.auto or e.demoAuto) then
            CancelAuto(e)
        end
        return
    end
    if e and e.demo and self.usable then
        e.demoAuto = nil -- your own pick stops the demo's auto roll, as it does a real one
        for _, b in ipairs(e.row.buttons) do
            SetCount(b, nil)
        end
        Chosen(e, self.def.type)
        return
    end
    if not e or not self.usable or not RollOnLoot then
        return
    end
    -- your own pick: no auto roll any more, and a bind prompt the auto roll was waiting for is now yours
    e.confirming, e.picked = nil, true
    if e.auto then
        -- your own pick stops the auto roll (also while the game asks to confirm a bind on pickup pick)
        e.auto = nil
        for _, b in ipairs(e.row.buttons) do
            SetCount(b, nil)
        end
    end
    if not pcall(RollOnLoot, e.id, self.def.type) then
        return
    end
    if e.bop and self.def.type ~= 0 then
        return -- bind on pickup: the game asks first, the pick counts once confirmed (ConfirmLootRoll)
    end
    Chosen(e, self.def.type)
end

-- you picked (or confirmed a bind on pickup pick, or an auto rule rolled): the row shows the choice for a moment,
-- then leaves
function Chosen(e, rollType, auto)
    if e.chosenAt then
        return
    end
    local def
    for _, b in ipairs(BUTTONS) do
        if b.type == rollType then
            def = b
        end
    end
    e.chosenAt = GetTime()
    local row = e.row
    for _, b in ipairs(row.buttons) do
        b:Hide()
    end
    row.chosen:SetText(def and (MUTED .. Label(def) .. (auto and (" " .. L("auto_tag")) or "") .. "|r") or "")
    row.chosen:Show()
    Anim.Play(row.chosenPop)
end

local function SlotFor(parent, size)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(size, size)
    s.border = s:CreateTexture(nil, "BACKGROUND", nil, 1)
    s.border:SetAllPoints()
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", 1, -1)
    s.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.styled = false -- the flat 1 pixel quality edge
    return s
end

local function MakeRow(parent)
    local row = CreateFrame("Frame", nil, parent or prompt, TEMPLATE)
    row:SetHeight(ROW_H)
    Theme.Panel(row)
    -- A skin fades every texture of a frame it registered (EllesmereUI's restrip runs on each loot open, and on mail
    -- and calendar updates). Ours live on a child frame, which is not a region of the row, so they stay visible.
    row.fx = CreateFrame("Frame", nil, row)
    row.fx:SetAllPoints(row)
    row.wash = row.fx:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.wash:SetPoint("TOPLEFT", 2, -2)
    row.wash:SetPoint("TOPRIGHT", -2, -2)
    row.wash:SetPoint("BOTTOMLEFT", 2, 2)
    row.wash:SetPoint("BOTTOMRIGHT", -2, 2)
    row.slot = SlotFor(row, SLOT)
    row.slot:SetPoint("TOPLEFT", SLOT_X, -SLOT_Y)
    row.slot:SetScript("OnEnter", SlotEnter)
    row.slot:SetScript("OnLeave", ns.ItemButtonLeave)
    row.slot:SetScript("OnClick", ns.ItemButtonClick)
    row.buttons = {}
    for i, def in ipairs(BUTTONS) do
        local b = CreateFrame("Button", nil, row)
        b:SetSize(BTN, BTN)
        pcall(b.SetNormalTexture, b, def.tex .. "-Up")
        pcall(b.SetPushedTexture, b, def.tex .. "-Down")
        pcall(b.SetHighlightTexture, b, def.tex .. "-Highlight")
        b.def = def
        b:SetScript("OnEnter", ButtonEnter)
        b:SetScript("OnLeave", ns.ItemButtonLeave)
        b:SetScript("OnClick", ButtonClick)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp") -- right: cancel the auto roll
        -- seconds left until an auto roll picks this button
        b.count = b:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(b.count, 14, true)
        b.count:SetPoint("CENTER", 0, 0)
        b.count:SetTextColor(ns.RGB("title"))
        b.count:Hide()
        b.letter = b:CreateFontString(nil, "ARTWORK")
        Theme.SetFont(b.letter, 18, true)
        b.letter:SetPoint("CENTER", 0, 0)
        b.letter:Hide()
        row.buttons[i] = b
    end
    row.name = row.fx:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.name, 15)
    row.name:SetWordWrap(false)
    row.name:SetJustifyH("LEFT")
    row.name:SetPoint("LEFT", row.slot, "RIGHT", 10, 0)
    -- the auction house value, on the name's line at its right end (with a price addon that knows the item)
    row.value = row.fx:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.value, 13, true)
    row.value:SetWordWrap(false)
    row.value:SetJustifyH("RIGHT")
    row.chosen = row.fx:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.chosen, 14)
    row.chosen:SetPoint("CENTER", row, "TOP", 0, -(BTN_TOP + BTN / 2)) -- where the buttons were
    row.barBg = row.fx:CreateTexture(nil, "ARTWORK")
    row.barBg:SetHeight(BAR_H)
    row.barBg:SetPoint("TOPLEFT", row, "TOPLEFT", 5, -BAR_TOP)
    row.barBg:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -BAR_TOP)
    row.barBg:SetColorTexture(1, 1, 1, 0.07)
    row.bar = row.fx:CreateTexture(nil, "ARTWORK", nil, 1)
    row.bar:SetHeight(BAR_H)
    row.bar:SetPoint("LEFT", row.barBg, "LEFT")
    row.edge = RollFX.NewEdge(row.fx) -- a thin edge in the item's colour, as the roll window's
    row.motes = RollFX.NewEmitter(row.fx, 12) -- the sparkles around the icon
    row.rays = RollFX.NewRays(row.fx, row.slot, SLOT * 1.6) -- the rays behind it, as the roll window's
    row.fadeIn = Anim.MakePop(row, 1, 0.16)
    row.chosenPop = Anim.MakePop(row.chosen, 1.3, 0.22)
    return row
end

-- The room the value text gets: a third of the row's width, which follows the window's. A sample row of the setup
-- guide brings its own width: it is a picture of a row, not a row of the roll buttons window.
local function ValueRoom(e)
    local w = e.sampleWidth or (prompt and prompt:GetWidth() or nil)
    if not PlainNumber(w) or w < MIN_W then
        w = e.row and e.row:GetWidth()
    end
    if not PlainNumber(w) or w < MIN_W then
        w = PROMPT_W
    end
    return math.floor(w / 3)
end

-- the item, its rarity wash and which buttons this character may use (with the game's reason when not)
local function Fill(e)
    local row, info = e.row, e.info or RollInfo(e.id) or {}
    local look = RollFX.Look(e.link)
    e.bop = info[5] == true
    row.slot.rollID, row.slot.link = not e.demo and e.id or nil, e.link -- a demo row's tooltip comes from its link
    TrySetFile(row.slot.icon, info[1] or ns.ItemTexture(e.link))
    -- no quality frame on the icon here: it read as a bright ring over the wash. A dark edge keeps the icon apart
    -- from the row's colour instead.
    row.slot.border:SetColorTexture(0, 0, 0, 0.55)
    local count = PlainNumber(info[3]) and info[3] > 1 and (" x" .. info[3]) or ""
    local wish = ns.Wishlist.Marker(e.link)
    local qMark, qKind = ns.QuestItemMarker(e.link)
    local prefix = (wish and (wish .. " ") or "") .. (qMark and (qMark .. " ") or "")
    row.name:SetText(prefix .. ItemLabel(e.link) .. count)
    local worth = look.band >= 1 and ns.CODES.value or MUTED -- gold from 20 gold up, as in the roll window
    local upgrade = e.upgrade or UpgradeMarker(e.link)
    local extraTag = upgrade or (qKind == "done" and (ns.CODES.dim .. L("quest_done_tag") .. "|r") or nil)
    if look.price then
        -- the value shares the line with the item's name: past a third of the row it drops copper, then silver
        ns.FitMoney(row.value, look.price, ValueRoom(e), function(text)
            local price = worth .. text .. "|r"
            return extraTag and (extraTag .. "  " .. price) or price
        end)
    else
        row.value:SetText(extraTag or "")
    end
    -- the item's colour over the whole row (every quality shows: the floor keeps a grey or green item visible), the
    -- rays and sparkles behind its icon (epic and legendary only) and a thin edge
    row.wash:SetColorTexture(look.r, look.g, look.b, 0.10 + look.tier.wash * 0.6)
    row.sparkle = look.quality >= 4 and look or nil
    RollFX.ShowEdge(row.edge, true, look.fr, look.fg, look.fb, 0.2 + look.tier.wash * 1.4)
    for _, b in ipairs(row.buttons) do
        local def = b.def
        local usable = def.can == nil or info[def.can] == true
        local reason = def.reason and info[def.reason]
        local why = not usable and PlainNumber(reason) and _G["LOOT_ROLL_INELIGIBLE_REASON" .. reason] or nil
        b.entry, b.usable, b.why = e, usable, type(why) == "string" and why or nil
        StyleButton(b)
        SetCount(b, nil)
        local show = not e.chosenAt and (usable or def.type ~= 3) -- no Disenchant button when nobody can
        b:SetShown(show)
        b.showIt = show -- the column layout asks this, not IsShown(): a row inside a hidden window reports false
        b:SetAlpha(usable and 1 or 0.3)
        local normal = b.GetNormalTexture and b:GetNormalTexture()
        if normal and normal.SetDesaturated then
            normal:SetDesaturated(not usable)
        end
    end
    -- Row B: the shown buttons stand in equal columns across the row, Need first and Pass last (BUTTONS is right
    -- to left, the order of the game's own frame, so it is walked backwards).
    -- The window's width is the one to lay out for: a row's own width follows its anchors a frame later, so a row
    -- that was just resized can still report the old width and the last button would land outside the window.
    local w = e.sampleWidth or (prompt and prompt:GetWidth() or nil)
    if not PlainNumber(w) or w < 1 then
        w = row:GetWidth()
    end
    if not PlainNumber(w) or w < 1 then
        w = PROMPT_W
    end
    local shown = {}
    for i = #row.buttons, 1, -1 do
        local b = row.buttons[i]
        if b.showIt then
            shown[#shown + 1] = b
        end
    end
    local colW = (w - 2 * COL_PAD) / math.max(1, #shown)
    for i, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetPoint("TOP", row, "TOPLEFT", COL_PAD + (i - 0.5) * colW, -BTN_TOP)
    end
    -- Row A: the name runs from the icon to the value, the value ends at the row's right edge. Both are anchored
    -- to the icon, so they share its line whatever the width.
    local rightOfIcon = w - SLOT_X - SLOT - 8
    row.value:ClearAllPoints()
    row.value:SetPoint("RIGHT", row.slot, "RIGHT", rightOfIcon, 0)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.slot, "RIGHT", 10, 0)
    if row.value:GetText() ~= "" then
        row.name:SetPoint("RIGHT", row.value, "LEFT", -8, 0) -- a long name is cut before the value
    else
        row.name:SetPoint("RIGHT", row.slot, "RIGHT", rightOfIcon, 0)
    end
    row.chosen:SetShown(e.chosenAt ~= nil)
end

-- A row as the roll buttons show it, for the setup guide: a picture of what the settings change (letters, Pawn's
-- arrow, an auto roll's countdown). Its buttons do nothing. row:Sample(link, autoKind, seconds, upgrade) fills it.
local function SampleRow(parent)
    local row = MakeRow(parent)
    row:SetWidth(PROMPT_W) -- the guide's own box is narrower than the widest roll buttons window
    row:SetHeight(ROW_H)
    row.slot:EnableMouse(false)
    for _, b in ipairs(row.buttons) do
        b:EnableMouse(false)
    end
    function row:Sample(link, autoKind, seconds, upgrade)
        -- [1] icon, [3] count, [5] bind on pickup, [6..8] may Need / Greed / Disenchant
        Fill({ row = self, id = 0, link = link, upgrade = upgrade, sampleWidth = PROMPT_W,
            info = { nil, nil, 1, nil, false, true, true, false } })
        self:SetCountdown(autoKind, seconds)
    end
    -- the auto roll countdown on the button of that kind (nil: none)
    function row:SetCountdown(autoKind, seconds)
        for _, b in ipairs(self.buttons) do
            SetCount(b, autoKind and b.def.kind == autoKind and seconds or nil)
        end
    end
    return row
end

local function TakeRow()
    local row = table.remove(rowPool) or MakeRow()
    row:SetAlpha(1)
    row:Show()
    return row
end

-- The place the player chose in a layout editor, or nil.
local function SavedPos()
    local p = ns.db and ns.db.rollBtnPos
    if type(p) == "table" and type(p.point) == "string" and type(p.relPoint) == "string"
        and type(p.x) == "number" and type(p.y) == "number" then
        return p
    end
    return nil
end

-- Our rows go where the game's own roll popups would be, as the player's UI has them. The game hangs its popups
-- from GroupLootContainer, which sits on top of the bottom managed column (BottomManagedFrameContainer, above the
-- action bars) unless a mover or an unlock mode of the player's UI has placed it elsewhere. Placed elsewhere: our
-- rows grow up from its spot. In the column (or never laid out): from the top of the column. Both frames are only
-- read, never changed; the place is looked up again for every roll, so a move in the UI is followed.
-- A place the player chose in a layout editor (Edit Mode, EllesmereUI) wins over all of that.
local function Place()
    if prompt.moverOwned then
        return -- a UI addon's mover (ElvUI, TukUI, SpartanUI) keeps the anchor and the saved position
    end
    prompt:ClearAllPoints()
    local p = SavedPos()
    if p and pcall(prompt.SetPoint, prompt, p.point, UIParent, p.relPoint, p.x, p.y) then
        return
    end
    prompt:ClearAllPoints()
    local loot, col = _G.GroupLootContainer, _G.BottomManagedFrameContainer
    if type(loot) == "table" and loot.GetPoint and loot.GetBottom then
        local ok, point, rel = pcall(loot.GetPoint, loot, 1)
        local okb, bottom = pcall(loot.GetBottom, loot)
        if ok and okb and point and not IsSecret(point, rel) and PlainNumber(bottom) and (col == nil or rel ~= col) then
            prompt:SetPoint("BOTTOM", loot, "BOTTOM", 0, LIFT)
            return
        end
    end
    if type(col) == "table" and col.GetTop then
        local ok, top = pcall(col.GetTop, col)
        if ok and PlainNumber(top) then
            prompt:SetPoint("BOTTOM", col, "TOP", 0, LIFT)
            return
        end
    end
    prompt:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 200 + LIFT)
end

function Layout()
    if not prompt then
        return
    end
    if #entries == 0 then
        if prompt.placing then
            prompt:SetHeight(PREVIEW_H)
            Place()
            prompt:Show()
        else
            prompt:Hide()
        end
        return
    end
    local y = 0
    for i, e in ipairs(entries) do
        local row = e.row
        row:ClearAllPoints()
        row:SetPoint("LEFT", prompt, "LEFT")
        row:SetPoint("RIGHT", prompt, "RIGHT")
        row:SetPoint("BOTTOM", prompt, "BOTTOM", 0, y)
        y = y + ROW_H + (i < #entries and ROW_GAP or 0)
    end
    -- waiting rolls: a band above the rows inside the frame, so the screen clamp never pushes "+N" out of sight
    if prompt.more then
        prompt.more:SetText(#waiting > 0 and ("+" .. #waiting) or "")
        if #waiting > 0 then
            y = y + MORE_H
        end
    end
    prompt:SetHeight(math.max(1, y))
    Place()
    prompt:Show()
end

-- A waiting roll moves up into the free row; rolls that ran out while waiting are skipped.
local function PromoteWaiting()
    while #entries < MAX_ROWS and #waiting > 0 do
        local id = table.remove(waiting, 1)
        local left = TimeLeft(id)
        if left and left > 0 then
            Add(id)
        end
    end
end

function Remove(id)
    for i, waitingID in ipairs(waiting) do
        if waitingID == id then
            table.remove(waiting, i)
            Layout()
            return
        end
    end
    for i, e in ipairs(entries) do
        if e.id == id then
            e.row:Hide()
            if e.row.motes then
                RollFX.ClearEmitter(e.row.motes)
            end
            if e.row.rays then
                e.row.rays:SetAlpha(0)
            end
            e.row.sparkle, e.row.sparkleAt, e.row.raysStart = nil, nil, nil
            rowPool[#rowPool + 1] = e.row
            table.remove(entries, i)
            PromoteWaiting()
            Layout()
            return
        end
    end
end

-- ===== auto rolls (AutoRoll.lua decides; the rules are off unless the player turned them on) =====
local AUTO_RETRY_FOR = 5 -- seconds an item without a decision is asked again (its value may still be loading)

-- Starts the countdown when a rule picks a roll for the item. Too little time left: the player decides.
local function TryAuto(e, now)
    if e.auto or e.chosenAt or e.picked or e.noAuto or not ns.AutoRoll.Active() then
        return
    end
    local rollType, why = ns.AutoRoll.Decide(e.link, RollInfo(e.id))
    if not rollType then
        return
    end
    local left = TimeLeft(e.id) or e.duration
    local delay = math.min(ns.AutoRoll.Delay(), left - 2)
    if delay >= 2 then
        e.auto = { type = rollType, why = why, at = now + delay }
    end
end

local function ButtonOf(e, rollType)
    for _, b in ipairs(e.row.buttons) do
        if b.def.type == rollType then
            return b
        end
    end
    return nil
end

-- The countdown ran out: asked once more (the item may be on the wishlist by now), then rolled.
local function FireAuto(e)
    local auto = e.auto
    local b = ButtonOf(e, auto.type)
    if b then
        SetCount(b, nil)
    end
    local rollType = ns.AutoRoll.Decide(e.link, RollInfo(e.id))
    e.auto = nil
    if rollType ~= auto.type or not RollOnLoot then
        return
    end
    auto.label = Label(b and b.def or BUTTONS[1])
    -- bind on pickup (only junk such as gems and materials, or gear your class would not use, gets here): the game
    -- asks first, ConfirmAuto answers
    e.confirming = e.bop and auto.type ~= 0 and auto or nil
    if not pcall(RollOnLoot, e.id, auto.type) then
        e.confirming = nil
        return
    end
    if not e.confirming then
        Chosen(e, auto.type, true)
        ns.Print(L("auto_rolled", auto.label, e.link, auto.why))
    end
end

local function AutoTick(e, now)
    if e.chosenAt then
        return
    end
    if not e.auto then
        if now - e.addedAt < AUTO_RETRY_FOR and now >= (e.nextTry or 0) then
            e.nextTry = now + 1
            TryAuto(e, now)
        end
        return
    end
    local left = e.auto.at - now
    if left <= 0 then
        FireAuto(e)
        return
    end
    local seconds = math.ceil(left)
    local b = seconds ~= e.auto.shown and ButtonOf(e, e.auto.type) -- once a second, not every frame
    if b then
        e.auto.shown = seconds
        SetCount(b, seconds)
    end
end

-- countdown bars; a row leaves once its roll is over or shortly after you chose
local nextWaitCheck = 0
-- Waiting rolls that ran out leave the "+N" (the game also ends them with CANCEL_LOOT_ROLL; this does not rely on
-- it). Once a second, not every frame.
local function PruneWaiting(now)
    if #waiting == 0 or now < nextWaitCheck then
        return
    end
    nextWaitCheck = now + 1
    local before = #waiting
    for i = #waiting, 1, -1 do
        local left = TimeLeft(waiting[i])
        if not left or left <= 0 then
            table.remove(waiting, i)
        end
    end
    if #waiting ~= before then
        Layout()
    end
end

local function PromptTick(_, elapsed)
    local now = GetTime()
    PruneWaiting(now)
    local ar, ag, ab = Theme.Accent() -- once per frame, not per roll
    for i = #entries, 1, -1 do
        local e = entries[i]
        local left = e.demo and (e.endsAt - now) or TimeLeft(e.id)
        if (e.chosenAt and now - e.chosenAt >= CHOSEN_HOLD) or (left and left <= 0) then
            Remove(e.id)
        elseif left then
            if e.chosenAt then
                local fadeStart = CHOSEN_HOLD - 0.25
                local age = now - e.chosenAt
                if age > fadeStart then
                    e.row:SetAlpha(math.max(0, 1 - (age - fadeStart) / 0.25))
                end
            end
            if e.demo then
                DemoAutoTick(e, now)
            else
                AutoTick(e, now)
            end
            local frac = math.max(0, math.min(1, left / e.duration))
            local w = e.row.barBg:GetWidth() or 0
            e.row.bar:SetWidth(math.max(1, w * frac))
            -- the color is set again only when it changes (running low, or a new accent color)
            local low = frac < 0.25
            local bar = e.row.bar
            if bar.low ~= low or (not low and (bar.r ~= ar or bar.g ~= ag or bar.b ~= ab)) then
                bar.low, bar.r, bar.g, bar.b = low, ar, ag, ab
                if low then
                    bar:SetColorTexture(1, 0.3, 0.25, 0.9)
                else
                    bar:SetColorTexture(ar, ag, ab, 0.85)
                end
            end
        end
    end
    -- sparkles around the icon of an epic or legendary item (the same emitter the roll window uses)
    local dt = elapsed or 0.016
    for _, e in ipairs(entries) do
        local row = e.row
        if row and row.motes then
            local look = row.sparkle
            if look then
                row.sparkleAt = row.sparkleAt or now
                if now >= row.sparkleAt then
                    row.sparkleAt = now + 0.22
                    local cx, cy = SLOT_X + SLOT / 2, ROW_H - SLOT_Y - SLOT / 2
                    RollFX.Emit(row.motes, cx + math.random(-SLOT / 2, SLOT / 2), cy + math.random(-SLOT / 2, SLOT / 2),
                        look.fr, look.fg, look.fb, { life = 0.9 + math.random() * 0.6, size = 4 + math.random() * 3 })
                end
                if row.rays then
                    row.raysStart = row.raysStart or now
                    RollFX.StepRays(row.rays, (now - row.raysStart) % 6, look.fr, look.fg, look.fb)
                end
            elseif row.rays then
                row.rays:SetAlpha(0)
                row.raysStart = nil
            end
            RollFX.Step(row.motes, dt)
        end
    end
end

local function BuildPrompt()
    if prompt or not CreateFrame then
        return prompt
    end
    prompt = CreateFrame("Frame", "WhoWonThatRollButtons", UIParent)
    prompt:SetFrameStrata("HIGH")
    prompt:SetSize(SavedWidth(), PREVIEW_H) -- a layout editor's mover takes this size
    prompt:SetClampedToScreen(true)
    prompt:SetScript("OnUpdate", PromptTick)
    -- shown only while a layout editor is open, so there is something to grab when no roll is on
    prompt.placeholder = prompt:CreateTexture(nil, "BACKGROUND")
    prompt.placeholder:SetAllPoints()
    prompt.placeholder:SetColorTexture(0, 0, 0, 0.55)
    prompt.placeholderText = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    prompt.placeholderText:SetPoint("CENTER")
    prompt.placeholderText:SetText(L("rb_mover_label"))
    prompt.placeholder:Hide()
    prompt.placeholderText:Hide()
    -- "+N" at the top right: rolls still waiting for a free row (a raid can open more than MAX_ROWS at once)
    prompt.more = prompt:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(prompt.more, 14, true)
    prompt.more:SetPoint("TOPRIGHT", prompt, "TOPRIGHT", -6, 0)
    prompt.more:SetTextColor(ns.RGB("text"))
    prompt:Hide()
    return prompt
end

-- ===== position (layout editors: Movers.lua) =====
-- The rows grow up from the bottom edge, so whatever point an editor reports, the bottom middle is kept. It is kept
-- from the screen's bottom middle, so a new resolution or UI scale leaves it where it was on the screen.
local function StorePos(point, relPoint, x, y)
    if not ns.db then
        return
    end
    local left, bottom, width = prompt and prompt:GetLeft(), prompt and prompt:GetBottom(), prompt and prompt:GetWidth()
    local screen = UIParent and UIParent:GetWidth()
    if PlainNumber(left) and PlainNumber(bottom) and PlainNumber(width) and PlainNumber(screen) then
        ns.db.rollBtnPos = { point = "BOTTOM", relPoint = "BOTTOM", x = left + width / 2 - screen / 2, y = bottom }
    elseif type(point) == "string" and type(x) == "number" and type(y) == "number" then
        ns.db.rollBtnPos = { point = point, relPoint = type(relPoint) == "string" and relPoint or point, x = x, y = y }
    end
    if prompt then
        Place()
    end
end

local function ClearPos()
    if ns.db then
        ns.db.rollBtnPos = nil
    end
    if prompt then
        Place()
    end
end

-- The frame the editors move; nil when our buttons do not stand in for the game's popups on this client.
local function EnsurePrompt()
    if OtherRollFrames() or GamepadStyle() or not Enabled("rollButtons") then
        return nil
    end
    return BuildPrompt()
end

local function Preview(on)
    if not prompt then
        return
    end
    prompt.placing = on
    prompt.placeholder:SetShown(on)
    prompt.placeholderText:SetShown(on)
    Layout()
end

-- A roll you may roll on gets a row. In a raid more rolls than MAX_ROWS can be open at once (the game's own popups
-- are closed, so a roll left out could not be rolled on at all): those wait, shown as "+N", and take the next row.
function Add(id)
    if not PlainNumber(id) or not GetLootRollItemLink then
        return
    end
    BuildPrompt()
    if not ButtonsOn() then
        return
    end
    for _, e in ipairs(entries) do
        if e.id == id then
            return
        end
    end
    for _, waitingID in ipairs(waiting) do
        if waitingID == id then
            return
        end
    end
    local ok, link = pcall(GetLootRollItemLink, id)
    if not ok or not UsableName(link) then
        return
    end
    if #entries >= MAX_ROWS then
        waiting[#waiting + 1] = id
        Layout()
        return
    end
    local e = { id = id, link = link, duration = durations[id] or TimeLeft(id) or 60, addedAt = GetTime() }
    e.duration = math.max(1, e.duration)
    e.row = TakeRow()
    entries[#entries + 1] = e
    Fill(e)
    Layout()
    Anim.Play(e.row.fadeIn)
    TryAuto(e, e.addedAt)
end

local function EntryOf(id)
    for _, e in ipairs(entries) do
        if e.id == id then
            return e
        end
    end
    return nil
end

local function HideBindPrompt(rollID)
    if StaticPopup_Hide then
        pcall(StaticPopup_Hide, "CONFIRM_LOOT_ROLL", rollID)
    end
end

-- The game asks to confirm the bind on pickup Greed an auto rule made: confirmed, and its prompt closed (also a
-- moment later, in case the game opens it after this event reached us).
local function ConfirmAuto(rollID, rollType)
    local e = EntryOf(rollID)
    local auto = e and e.confirming
    if not auto or auto.type ~= rollType or type(ConfirmLootRoll) ~= "function" then
        return
    end
    local ok = pcall(ConfirmLootRoll, rollID, rollType) -- the ConfirmLootRoll hook marks the row (auto tag)
    e.confirming = nil
    if not ok then
        return -- the prompt stays: the player decides
    end
    Chosen(e, rollType, true)
    HideBindPrompt(rollID)
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() HideBindPrompt(rollID) end)
    end
    ns.Print(L("auto_rolled", auto.label, e.link, auto.why))
end

-- ===== the /wwt test demo =====
-- Made-up rolls (negative ids, never a real roll's): the game knows nothing of them, so their time, item info and
-- picks are the entry's own and nothing is ever sent to the game.
local DEMO_TIME = 14
-- Made-up items (the sample items of the roll window's demo): every demo row takes a different one at random, so
-- the bar is not always the same two items.
local DEMO_ITEMS = {
    "|cff9d9d9d|Hitem:4865::::::::::::::|h[Ruined Pelt]|h|r",
    "|cffffffff|Hitem:2589::::::::::::::|h[Linen Cloth]|h|r",
    "|cff1eff00|Hitem:10400::::::::::::::|h[Blackened Defias Leggings]|h|r",
    "|cff0070dd|Hitem:10399::::::::::::::|h[Blackened Defias Armor]|h|r",
    "|cffa335ee|Hitem:12640::::::::::::::|h[Lionheart Helm]|h|r",
    "|cffff8000|Hitem:19019::::::::::::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r",
}
local DEMO_ROWS = {
    { id = -1, upgrade = true },
    -- an auto roll rule greeds this one: its countdown runs on the Greed button, then the row says what was picked
    { id = -2, autoType = 2, autoIn = 5 },
}
local DEMO_WORDS = { poor = 0, grey = 0, gray = 0, common = 1, white = 1, uncommon = 2, green = 2, rare = 3, blue = 3,
    epic = 4, purple = 4, legendary = 5, orange = 5 }

-- Shows the demo rows where the real ones would appear. False when our buttons are not used on this client.
-- `args` may name a quality ("/wwt demo epic"): the first row shows that item, the others stay random.
local function Demo(args)
    if not (ButtonsOn() and EnsurePrompt()) then
        return false
    end
    local forced
    for word in tostring(args or ""):lower():gmatch("%S+") do
        local q = DEMO_WORDS[word] or tonumber(word)
        if q and DEMO_ITEMS[q + 1] then
            forced = DEMO_ITEMS[q + 1]
            break
        end
    end
    local now = GetTime()
    local pool = {}
    for i, link in ipairs(DEMO_ITEMS) do
        pool[i] = link
    end
    if forced then
        for i = #pool, 1, -1 do
            if pool[i] == forced then
                table.remove(pool, i)
            end
        end
    end
    for i, d in ipairs(DEMO_ROWS) do
        Remove(d.id) -- a second /wwt test starts the demo afresh
        local link = (i == 1 and forced) or (#pool > 0 and table.remove(pool, math.random(#pool)) or DEMO_ITEMS[1])
        local e = { id = d.id, link = link, demo = true, duration = DEMO_TIME, endsAt = now + DEMO_TIME, addedAt = now,
            upgrade = d.upgrade and ns.UpgradeSample() or nil,
            info = { nil, nil, 1, nil, false, true, true, false } } -- may Need / Greed, no Disenchant
        if d.autoType then
            e.demoAuto = { type = d.autoType, at = now + d.autoIn }
        end
        e.row = TakeRow()
        entries[#entries + 1] = e
        Fill(e)
        Anim.Play(e.row.fadeIn)
    end
    Layout()
    return true
end

-- the demo's auto roll: the countdown, then the pick (only shown, nothing is rolled)
function DemoAutoTick(e, now)
    local auto = e.demoAuto
    if not auto or e.chosenAt then
        return
    end
    local b = ButtonOf(e, auto.type)
    local left = auto.at - now
    if left <= 0 then
        e.demoAuto = nil
        if b then
            SetCount(b, nil)
        end
        Chosen(e, auto.type, true)
    elseif b and math.ceil(left) ~= auto.shown then
        auto.shown = math.ceil(left)
        SetCount(b, auto.shown)
    end
end

-- ===== the loot toast =====
local toast
local toastQueue = {}
local claimed = {}         -- [item link] = time: wins whose game toast we put away (our toast shows them)
local gameSounded = {}     -- [item link] = time: the game's toast showed (and sounded) for this win anyway
local alertHooked = false
local alertClaimed = false -- the game's AlertFrame does not hear LOOT_ITEM_ROLL_WON while our toast is on

local function KindText(st)
    if not st then
        return ""
    end
    if st.kind == "greed" then
        return L("chat_greed")
    end
    return st.tag and L("chat_need_os") or L("chat_need")
end

local ShowNextToast

local function ToastTick(self, elapsed)
    local now = GetTime()
    local look = self.look
    if not look then
        return
    end
    local tier = look.tier
    if tier.embers and now - self.shownAt < 3 then
        self.emberAcc = (self.emberAcc or 0) + elapsed * tier.embers * 1.5
        while self.emberAcc >= 1 do
            self.emberAcc = self.emberAcc - 1
            RollFX.Emit(self.motes, 8 + math.random() * (TOAST_W - 16), 3, look.fr, look.fg * (0.7 + 0.3 * math.random()),
                look.fb * 0.6, { vy = 10 + math.random() * 10, life = 1.8 + math.random(), size = 4 + math.random() * 2,
                    flicker = true })
        end
    end
    if tier.rays then
        RollFX.StepRays(self.rays, now - self.shownAt, look.fr, look.fg, look.fb)
    end
    RollFX.Step(self.motes, elapsed)
    if now >= self.hideAt then
        local k = math.min(1, (now - self.hideAt) / 0.4)
        if k >= 1 then
            self:Hide()
            ShowNextToast()
        else
            self:SetAlpha((1 - k) * (1 - k))
        end
    end
end

local function Dismiss(self, button)
    if button == "RightButton" then
        self.hideAt = math.min(self.hideAt, GetTime())
    end
end

local function BuildToast()
    local f = CreateFrame("Frame", "WhoWonThatLootToast", UIParent, TEMPLATE)
    f:SetSize(TOAST_W, TOAST_H)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    if f.SetClipsChildren then
        f:SetClipsChildren(true)
    end
    f:EnableMouse(true)
    f:SetScript("OnMouseUp", Dismiss)
    Theme.Panel(f)
    f.wash = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.wash:SetPoint("TOPLEFT", 2, -2)
    f.wash:SetPoint("BOTTOMLEFT", 2, 2)
    f.wash:SetWidth(TOAST_W * 0.8)
    f.slot = SlotFor(f, TOAST_ICON)
    f.slot:SetPoint("LEFT", 10, 0)
    f.slot:SetScript("OnEnter", ns.ItemButtonEnter)
    f.slot:SetScript("OnLeave", ns.ItemButtonLeave)
    f.slot:SetScript("OnClick", ns.ItemButtonClick)
    f.glow = f:CreateTexture(nil, "ARTWORK", nil, -1)
    f.glow:SetSize(TOAST_ICON * 1.9, TOAST_ICON * 1.9)
    f.glow:SetPoint("CENTER", f.slot, "CENTER")
    f.glow.ok = TrySetFile(f.glow, ART.glow)
    if f.glow.ok then
        f.glow:SetBlendMode("ADD")
    end
    f.glow:Hide()
    f.burst = f:CreateTexture(nil, "ARTWORK")
    f.burst:SetSize(TOAST_ICON * 1.6, TOAST_ICON * 1.6)
    f.burst:SetPoint("CENTER", f.slot, "CENTER")
    if TrySetFile(f.burst, ART.glow) then
        f.burst:SetBlendMode("ADD")
        f.burstAnim = Anim.MakeFlash(f.burst, 1, 0.9, 0.6, 1.2) -- stays around the icon
    else
        f.burst:Hide()
    end
    f.rays = RollFX.NewRays(f, f.slot, TOAST_ICON * 1.6)
    f.motes = RollFX.NewEmitter(f, 24)
    f.title = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.title, ns.SIZE.small)
    f.title:SetPoint("TOPLEFT", f.slot, "TOPRIGHT", 10, 0)
    f.name = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.name, 13)
    f.name:SetWordWrap(false)
    f.name:SetJustifyH("LEFT")
    f.name:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.name:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.sub = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.sub, ns.SIZE.small)
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.pop = Anim.MakePop(f, 0.94, 0.3)
    f:SetScript("OnUpdate", ToastTick)
    f:Hide()
    return f
end

-- where the player put it in a layout editor, or else where the game's own alerts appear (so a moved AlertFrame
-- moves the toast too)
local function PlaceToast(f)
    f:ClearAllPoints()
    local saved = ns.db and ns.db.toastPos
    if type(saved) == "table" and type(saved.point) == "string" and type(saved.relPoint) == "string"
        and PlainNumber(saved.x) and PlainNumber(saved.y) then
        f:SetPoint(saved.point, UIParent, saved.relPoint, saved.x, saved.y)
        return
    end
    local alert = _G.AlertFrame
    if type(alert) == "table" and alert.GetBottom and alert:GetBottom() then
        f:SetPoint("BOTTOM", alert, "BOTTOM", 0, 0)
    else
        f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
    end
end

-- ===== position (layout editors: Movers.lua) =====
local function StoreToastPos(point, relPoint, x, y)
    if not ns.db or type(point) ~= "string" or not PlainNumber(x) or not PlainNumber(y) then
        return
    end
    ns.db.toastPos = { point = point, relPoint = type(relPoint) == "string" and relPoint or point, x = x, y = y }
    if toast then
        PlaceToast(toast)
    end
end

local function ClearToastPos()
    if ns.db then
        ns.db.toastPos = nil
    end
    if toast then
        PlaceToast(toast)
    end
end

-- The frame the editors move; nil while our toast is off.
local function EnsureToast()
    if not ToastOn() then
        return nil
    end
    toast = toast or BuildToast()
    return toast
end

-- While a layout editor is open the toast stands in as a sample, so there is something to grab.
local function ToastPreview(on)
    toast = toast or BuildToast()
    local f = toast
    if on then
        if f.look and f:IsShown() then
            return -- a real toast is playing: leave it alone
        end
        local link = DEMO_ITEMS[5] or DEMO_ITEMS[1]
        local look = RollFX.Look(link)
        f.look, f.previewing, f.hideAt = nil, true, math.huge
        f.slot.link = link
        TrySetFile(f.slot.icon, ns.ItemTexture(link))
        StyleItemBorder(f.slot, link)
        f.title:SetText(L("toast_won"))
        f.name:SetText(ItemLabel(link))
        f.sub:SetText("")
        Gradient(f.wash, "HORIZONTAL", look.r, look.g, look.b, look.tier.wash + 0.06, look.r, look.g, look.b, 0)
        f.glow:SetShown(false)
        if f.rays then
            f.rays:SetAlpha(0)
        end
        RollFX.ClearEmitter(f.motes)
        PlaceToast(f)
        f:SetAlpha(1)
        f:Show()
    elseif f.previewing then
        f.previewing = false
        if not f.look then
            f:Hide()
        end
    end
end

local function PlayToast(t)
    toast = toast or BuildToast()
    local f, look = toast, t.look
    local tier = look.tier
    f.look, f.shownAt, f.emberAcc = look, GetTime(), 0
    f.hideAt = f.shownAt + TOAST_TIME + tier.hold
    PlaceToast(f)
    f.slot.link = t.item
    TrySetFile(f.slot.icon, ns.ItemTexture(t.item))
    StyleItemBorder(f.slot, t.item)
    local ar, ag, ab = Theme.Accent()
    f.title:SetText(string.format("|cff%02x%02x%02x%s|r", math.floor(ar * 255 + 0.5), math.floor(ag * 255 + 0.5),
        math.floor(ab * 255 + 0.5), L("toast_won")))
    f.name:SetText(ItemLabel(t.item))
    local parts = {}
    if t.st and PlainNumber(t.roll) then
        parts[#parts + 1] = KindText(t.st) .. " " .. t.roll
    end
    if look.price then
        parts[#parts + 1] = ns.FormatMoney(look.price)
    end
    f.sub:SetText(MUTED .. table.concat(parts, ns.SUMMARY_DOT or " - ") .. "|r")
    Gradient(f.wash, "HORIZONTAL", look.r, look.g, look.b, tier.wash + 0.06, look.r, look.g, look.b, 0)
    f.glow:SetShown(f.glow.ok and tier.iconGlow == true)
    f.glow:SetVertexColor(look.r, look.g, look.b, 0.45)
    if f.rays then
        f.rays:SetAlpha(0)
    end
    RollFX.ClearEmitter(f.motes)
    f:SetAlpha(1)
    f:Show()
    Anim.Play(f.pop)
    if tier.burst > 0 and f.burstAnim then
        f.burst:SetVertexColor(look.fr, look.fg, look.fb, tier.burst)
        Anim.Play(f.burstAnim)
    end
    for i = 1, tier.motes do
        RollFX.Emit(f.motes, 60 + math.random() * (TOAST_W - 80), 14 + math.random() * 10, look.fr, look.fg, look.fb,
            { delay = 0.2 + i * 0.07 })
    end
end

function ShowNextToast()
    local t = table.remove(toastQueue, 1)
    if t then
        PlayToast(t)
    end
end

-- Called by the roll window when you won a roll and its numbers have landed.
local function Toast(item, look, st, roll, sound)
    if not (ToastOn() and CreateFrame) or type(item) ~= "string" then
        return
    end
    if sound then
        RollFX.SoundAny("UI_EPICLOOT_TOAST")
    end
    toastQueue[#toastQueue + 1] = { item = item, look = look or RollFX.Look(item), st = st, roll = roll }
    if #toastQueue > 5 then
        table.remove(toastQueue, 1)
    end
    if not (toast and toast:IsShown()) then
        ShowNextToast()
    end
end

-- A won item that gets our toast: shown by the roll window (not ignored, not below the minimum value).
local function OursToShow(link)
    return ToastOn() and UsableName(link)
        and not ((ns.IsIgnoredItem and ns.IsIgnoredItem(link)) or (ns.IsCheapItem and ns.IsCheapItem(link)))
end

local function Claim(link)
    local now = GetTime()
    for k, t in pairs(claimed) do
        if now - t > 30 then
            claimed[k] = nil
        end
    end
    claimed[link] = now
end

-- The game shows a roll win as LootAlertSystem:ShowAlert(link, quantity, rollType, roll, ...). Our toast shows that
-- win, so the game's toast for the same item is put away as it appears (the way EllesmereUI hides toasts).
local function OnGameToast(system, link, _, rollType)
    if rollType == nil or not PlainString(link)
        or not (claimed[link] or OursToShow(link)) then
        return
    end
    claimed[link] = nil
    local now = GetTime()
    for k, t in pairs(gameSounded) do
        if now - t > 60 then -- past the time GameSounded looks back: nobody asks for it any more
            gameSounded[k] = nil
        end
    end
    gameSounded[link] = now
    local pool = system.alertFramePool
    if type(pool) ~= "table" or type(pool.EnumerateActive) ~= "function" then
        return
    end
    local ok, iter, state, first = pcall(pool.EnumerateActive, pool)
    if not ok or not iter then
        return
    end
    for frame in iter, state, first do
        if frame.hyperlink == link and frame:IsShown() then
            frame:Hide()
        end
    end
end

local function HookGameToast()
    local system = _G.LootAlertSystem
    if alertHooked or type(system) ~= "table" or type(system.ShowAlert) ~= "function" or not hooksecurefunc then
        return
    end
    alertHooked = true
    hooksecurefunc(system, "ShowAlert", OnGameToast)
end

-- The game's AlertFrame stops (or starts again) hearing roll wins as our toast is turned on (or off).
local function ClaimAlert(on)
    local alert = _G.AlertFrame
    if type(alert) ~= "table" or type(alert.UnregisterEvent) ~= "function" or on == alertClaimed then
        return
    end
    if on then
        local ok, was = pcall(alert.IsEventRegistered, alert, "LOOT_ITEM_ROLL_WON")
        if ok and was and pcall(alert.UnregisterEvent, alert, "LOOT_ITEM_ROLL_WON") then
            alertClaimed = true
        end
    elseif pcall(alert.RegisterEvent, alert, "LOOT_ITEM_ROLL_WON") then
        alertClaimed = false
    end
end

-- your win: shown by the roll window, our toast follows once the numbers land; otherwise, with the game's alert
-- silenced, our toast (and the win sound) comes now
local function OnRollWon(link, rollType, roll)
    HookGameToast() -- in case the alert system was not there yet at login
    if OursToShow(link) then
        Claim(link)
    elseif alertClaimed and ToastOn() and UsableName(link) then
        local st = (rollType == 1 and { kind = "need" }) or (rollType == 2 and { kind = "greed" }) or nil
        Toast(link, nil, st, PlainNumber(roll) and roll or nil, true)
    end
end

-- True when the game's own toast already sounded for this win: the roll window then keeps its win sound quiet.
local function GameSounded(link)
    local t = type(link) == "string" and gameSounded[link]
    if t and GetTime() - t < 60 then
        gameSounded[link] = nil
        return true
    end
    return false
end

-- ===== events =====
local function Apply()
    HookGameToast()
    ClaimAlert(ToastOn())
    if Enabled("rollButtons") then
        Suppress()
    elseif suppressed then
        ns.Print(L("rb_reload")) -- the game's popups come back with the next /reload
    end
    if not ButtonsOn() then
        return
    end
    -- rolls already open (after /reload or logging in during a roll)
    local ok, ids = pcall(GetActiveLootRollIDs or function() return {} end)
    if ok and type(ids) == "table" then
        for _, id in ipairs(ids) do
            Add(id)
        end
    end
end

local function RefreshEntry(e)
    if not e.demo and not e.chosenAt then
        Fill(e)
        if e.auto and e.auto.shown then
            local b = ButtonOf(e, e.auto.type)
            if b then
                SetCount(b, e.auto.shown)
            end
        end
    end
end

local function RestyleRow(row)
    Theme.SetFont(row.name, 15)
    Theme.SetFont(row.value, 13, true)
    Theme.SetFont(row.chosen, 14)
    for _, b in ipairs(row.buttons) do
        Theme.SetFont(b.count, 14, true)
        Theme.SetFont(b.letter, 18, true)
    end
    row.bar.r = nil
end

local function Restyle()
    for _, row in ipairs(rowPool) do
        RestyleRow(row)
    end
    for _, e in ipairs(entries) do
        if e.row then
            RestyleRow(e.row)
            RefreshEntry(e)
        end
    end
    if toast then
        Theme.SetFont(toast.title, ns.SIZE.small)
        Theme.SetFont(toast.name, 13)
        Theme.SetFont(toast.sub, ns.SIZE.small)
    end
end

Theme.OnRestyle(Restyle)

local events = CreateFrame and CreateFrame("Frame")
if events then
    for _, ev in ipairs({ "PLAYER_LOGIN", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS",
        "LOOT_ITEM_ROLL_WON", "GET_ITEM_INFO_RECEIVED", "PLAYER_EQUIPMENT_CHANGED", "CONFIRM_LOOT_ROLL" }) do
        pcall(events.RegisterEvent, events, ev) -- events this client does not know are skipped
    end
    events:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
        if not ns.db then
            return
        elseif event == "PLAYER_LOGIN" then
            -- a bind on pickup pick counts once it is confirmed
            if type(ConfirmLootRoll) == "function" and hooksecurefunc then
                hooksecurefunc("ConfirmLootRoll", function(rollID, rollType)
                    local e = EntryOf(rollID)
                    if e then
                        Chosen(e, rollType, e.confirming ~= nil)
                    end
                end)
            end
            -- after EllesmereUI's own login, so its roll list has made up its mind
            if C_Timer and C_Timer.After then
                C_Timer.After(0, Apply)
            else
                Apply()
            end
        elseif event == "START_LOOT_ROLL" then
            if PlainNumber(a1) and PlainNumber(a2) and a2 > 0 then
                durations[a1] = a2 > 1000 and a2 / 1000 or a2
            end
            if PlainNumber(a1) and GetLootRollItemLink then
                local ok, link = pcall(GetLootRollItemLink, a1)
                if ok then
                    ns.SummaryCall(ns.Wishlist.Seen, link) -- a wished item: alert once
                end
            end
            Add(a1)
        elseif event == "CANCEL_LOOT_ROLL" then
            Remove(a1)
            durations[a1] = nil
            ns.SummaryCall(ns.RollWindow.OnRollGone, a1)
        elseif event == "CANCEL_ALL_LOOT_ROLLS" then
            wipe(waiting)
            for i = #entries, 1, -1 do
                Remove(entries[i].id)
            end
            wipe(durations)
        elseif event == "CONFIRM_LOOT_ROLL" then
            if PlainNumber(a1) and PlainNumber(a2) then
                ConfirmAuto(a1, a2) -- rollID, rollType
            end
        elseif event == "LOOT_ITEM_ROLL_WON" then
            OnRollWon(a1, a3, a4) -- itemLink, quantity, rollType, roll
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            if PlainNumber(a1) and #entries > 0 then
                for _, e in ipairs(entries) do
                    if tonumber(ns.ItemIDOf(e.link)) == a1 then
                        RefreshEntry(e)
                        TryAuto(e, GetTime()) -- the rules may only now see the item (after the retry window)
                    end
                end
            end
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            if #entries > 0 then
                for _, e in ipairs(entries) do
                    RefreshEntry(e)
                end
            end
        end
    end)
end

-- A price from the group arrived: the rows already on screen were filled with the old one.
local function OnPricesChanged()
    for _, e in ipairs(entries) do
        RefreshEntry(e)
    end
end

-- ===== shared with the other files =====
ns.LootFrames = { OnPricesChanged = OnPricesChanged, Toast = Toast, Apply = Apply, GameSounded = GameSounded, SampleRow = SampleRow, Demo = Demo }
ns.EnsureRollButtons, ns.RollButtonsPreview, ns.PlaceRollButtons = EnsurePrompt, Preview, function()
    if prompt then
        Place()
    end
end
ns.StoreRollBtnPos, ns.ClearRollBtnPos = StorePos, ClearPos
ns.ROLL_BUTTONS_W, ns.ROLL_BUTTONS_PREVIEW_H = PROMPT_W, PREVIEW_H
ns.RollButtonsWidth = SavedWidth -- the width the window takes, for a layout editor's mover
ns.ROLL_BUTTONS_ROW_H = ROW_H -- one item's height, for the setup guide's preview box
ns.EnsureLootToast, ns.LootToastPreview, ns.PlaceLootToast = EnsureToast, ToastPreview, PlaceToast
ns.StoreToastPos, ns.ClearToastPos = StoreToastPos, ClearToastPos
ns.LOOT_TOAST_W, ns.LOOT_TOAST_H = TOAST_W, TOAST_H
