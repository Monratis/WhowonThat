-- Who Won That: the addon's own roll buttons and loot toast, in place of the game's.
--  * Roll buttons: every roll you may roll on gets a row where the game shows its roll popups - the item, its
--    countdown and Need / Greed / Disenchant / Pass. The game builds its roll popups (GroupLootFrame1..N inside GroupLootContainer)
--    from START_LOOT_ROLL through its internal game event router. While our buttons are on, that one route is closed
--    (GameEvent.UnregisterInternalEvent), so no popup is ever built and GroupLootContainer - a frame of the managed
--    bottom column - is never touched by addon code. Opening the route again from here would run the game's popup
--    code under our taint, so turning the buttons off takes a /reload; until then the buttons keep showing rolls.
--    When EllesmereUI's or ElvUI's own roll list is on, the addon stays out of the way. Under WoW Forever's Gamepad
--    interface style the rows are driven with the controller (PadRolls.lua).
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

local ROW_H, ROW_GAP, SLOT, BTN = 60, 4, 44, 38
local MAX_ROWS = 8
-- "Buttons under the bar" (rollButtonsBelow): the item and its countdown on top, the buttons in columns below.
-- Eight such rows and the "+N" band still fit a 768 unit high UI.
local ROW_H_BELOW, BTN_BELOW = 80, 24
local WIDTH_BELOW = 320         -- that layout is taller, so it is narrower too
-- each layout is drawn smaller as a whole (icon, letters and buttons alike) than the units above
local SCALE_LINE, SCALE_BELOW = 0.85, 0.8
local SLOT_BELOW = ROW_H_BELOW - 12 -- there the icon is large and stands beside everything else
local BTN_GAP = 16              -- between the buttons under the bar
local BAR_LEFT = 5 + SLOT + 10  -- where the countdown starts, right of the icon
local BAR_H, TIME_W = 8, 24     -- the countdown bar, and the room for its seconds at the right
-- the head of a row, measured from the row's top: the name and the value's plate end well above the countdown
local NAME_Y, NAME_ALONE_Y, BAR_Y = 6, 17, 45
local BELOW_NAME_Y, BELOW_ALONE_Y, BELOW_BAR_Y = 4, 15, 42 -- the same for the two row layout
local LAST_SECONDS = 5          -- the countdown turns red and pulses
local SPARK_TEXTURE = "Interface\\Cooldown\\star4"
-- a light that crosses the countdown now and then: it takes SWEEP seconds, once every SWEEP_EVERY
local SWEEP, SWEEP_EVERY, SWEEP_W = 1.1, 4, 36
local MORE_H = 20               -- the band above the rows that shows how many rolls wait for a free row
local LIFT = 30                 -- pixels above the game's own roll popup spot (clear of what sits right under it)
local PROMPT_W = 400            -- wider than the game's 277 pixel roll popup: easy to see and to hit
local CHOSEN_HOLD = 0.9         -- seconds a row stays after you chose, showing your choice
local TOAST_W, TOAST_H, TOAST_ICON = 310, 62, 42
local TOAST_TEXT_W = TOAST_W - TOAST_ICON - 36 -- the text column right of the icon
local TOAST_LINE = 17 -- what a second line of a long item name adds to the height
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

local function ButtonsBelow()
    return ns.db ~= nil and ns.db.rollButtonsBelow == true
end

local function RowHeight()
    return ButtonsBelow() and ROW_H_BELOW * SCALE_BELOW or ROW_H * SCALE_LINE
end

-- the stand-in shown in a layout editor: two rows
local function RowWidth(below)
    if below == nil then
        below = ButtonsBelow()
    end
    return below and WIDTH_BELOW * SCALE_BELOW or PROMPT_W * SCALE_LINE -- on the screen
end

local function PreviewHeight()
    return 2 * RowHeight() + ROW_GAP
end

-- The tints' own colours, one per quality: the game's quality colours are made for text and turn loud or muddy as a
-- background. tone = the row's wash, edge and stripe; text = the item's name on it (light, so it reads).
local SHADES = {
    [0] = { tone = { 0.44, 0.48, 0.54 }, text = { 0.74, 0.76, 0.80 } }, -- slate
    [1] = { tone = { 0.62, 0.68, 0.80 }, text = { 0.97, 0.98, 1.00 } }, -- pearl
    [2] = { tone = { 0.16, 0.66, 0.40 }, text = { 0.56, 0.95, 0.62 } }, -- emerald
    [3] = { tone = { 0.18, 0.48, 0.92 }, text = { 0.56, 0.79, 1.00 } }, -- sapphire
    [4] = { tone = { 0.60, 0.32, 0.90 }, text = { 0.85, 0.67, 1.00 } }, -- amethyst
    [5] = { tone = { 0.95, 0.54, 0.14 }, text = { 1.00, 0.76, 0.42 } }, -- amber
}
-- How much of it a row wears (rollTint): the wash at its left and right end, its edge and the stripe at its left.
-- Grey and white are paler tones, so they take less (`pale`).
local TINTS = {
    soft = { left = 0.23, right = 0.03, edge = 0.4, stripe = 0.85 },
    strong = { left = 0.36, right = 0.09, edge = 0.65, stripe = 1 },
}
local PALE = 0.7

local function PaintTint(row, look, choice)
    local tint = TINTS[choice] or (choice ~= "off" and TINTS.soft) or nil
    row.wash:SetShown(tint ~= nil)
    row.shade:SetShown(tint ~= nil)
    row.gloss:SetShown(tint ~= nil)
    row.stripe:SetShown(tint ~= nil)
    local tone = (SHADES[look.quality] or SHADES[1]).tone
    local r, g, b = tone[1], tone[2], tone[3]
    for i, halo in ipairs(row.halo) do
        halo:SetShown(tint ~= nil)
        halo:SetColorTexture(r, g, b, i == 1 and 0.55 or 0.2)
    end
    if not tint then
        RollFX.ShowEdge(row.edge, false)
        return
    end
    local share = look.quality <= 1 and PALE or 1
    Gradient(row.wash, "HORIZONTAL", r, g, b, tint.left * share, r, g, b, tint.right * share)
    Gradient(row.shade, "VERTICAL", 0, 0, 0, 0.4, 0, 0, 0, 0) -- depth: darker towards the bottom
    row.gloss:SetColorTexture(1, 1, 1, 0.08)
    row.stripe:SetColorTexture(r, g, b, tint.stripe)
    RollFX.ShowEdge(row.edge, true, r, g, b, tint.edge)
end

-- The item's name as a tinted row writes it: in the tint's light shade instead of the game's quality colour.
local function ShadeName(text, look)
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn.-:", ""):gsub("|r", "")
    local shade = (SHADES[look.quality] or SHADES[1]).text
    return plain, shade[1], shade[2], shade[3]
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
-- Delegates to MonraGamepad (MonraLibraries) when available, with an inline fallback for standalone/test loads.
local function GamepadStyle()
    local mg = _G.MonraGamepad
    if type(mg) == "table" and type(mg.IsGamepadStyle) == "function" then
        local ok, isPad = pcall(mg.IsPadInterface or mg.IsGamepadStyle)
        if ok then return isPad == true end
    end
    local style, types = _G.C_InputInterfaceStyle, _G.Enum and _G.Enum.InputDeviceInterfaceType
    if type(style) ~= "table" or type(style.GetCurrentStyle) ~= "function" or type(types) ~= "table" then
        return false
    end
    local ok, current = pcall(style.GetCurrentStyle)
    return ok and current ~= nil and current == types.Gamepad
end
ns.GamepadStyle = GamepadStyle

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

local function RollButtonsWanted()
    return Enabled("rollButtons") and not OtherRollFrames()
end
ns.RollButtonsWanted = RollButtonsWanted

-- Our buttons stand in for the game's popups (once the route is closed they show every roll, even after the option
-- was turned off, until the next /reload).
local function ButtonsOn()
    if GamepadStyle() then
        -- the game has a roll window of its own there, which the closed route does not reach: ours once it is away
        -- (controller handling switched off: the game's own roll window stays)
        local mg = _G.MonraGamepad
        local off = mg and mg.IsOff and mg.IsOff()
        return ns.PadRolls.Hold(not off and RollButtonsWanted())
    end
    ns.PadRolls.Hold(false)
    return suppressed
end
ns.RollButtonsActive = function() return GamepadStyle() and ButtonsOn() end
ns.RollEntries = function() return entries end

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

local function FillSlotTip(self, tip)
    local shown = self.rollID and tip.SetLootRollItem and pcall(tip.SetLootRollItem, tip, self.rollID)
    if not shown and self.link then
        pcall(tip.SetHyperlink, tip, self.link)
    end
    ns.AddQuestTooltip(tip, self.link)
    tip:Show()
end

local function SlotEnter(self)
    if not GameTooltip or not (self.rollID or self.link) then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    FillSlotTip(self, GameTooltip)
end

-- The tooltip of the row picked with a controller: a small one of our own (the game's stays free, with no comparison
-- windows beside it), on the side of the row where it does not cover the results window.
local TIP_ROOM, TIP_SCALE = 260, 0.75
local padTip

local function Across(frame, side)
    local x = frame[side](frame)
    return x and x * frame:GetEffectiveScale()
end

local function TipOnLeft(row)
    local left = row.GetLeft and Across(row, "GetLeft")
    if not left then
        return true
    end
    local window = _G.WhoWonThatRollWindow
    local mine = window and window:IsShown() and window.GetRight and Across(window, "GetLeft")
    local beside = mine and mine < left -- the results window stands left of the rows
    local scale = UIParent:GetEffectiveScale()
    local right, screen = Across(row, "GetRight"), UIParent:GetWidth()
    local roomRight = right and screen and screen * scale - right >= TIP_ROOM * scale
    if beside and roomRight then
        return false
    end
    return left >= TIP_ROOM * scale
end

function ns.RowTooltip(row)
    local slot = row.slot
    if not (slot.rollID or slot.link) then
        return
    end
    if not padTip then
        padTip = CreateFrame("GameTooltip", "WhoWonThatPadTip", UIParent, "GameTooltipTemplate")
        padTip:SetScale(TIP_SCALE)
        padTip:SetClampedToScreen(true)
    end
    padTip:SetOwner(slot, "ANCHOR_NONE")
    padTip:ClearAllPoints()
    if TipOnLeft(row) then
        padTip:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", -8, 0)
    else
        padTip:SetPoint("BOTTOMLEFT", row, "BOTTOMRIGHT", 8, 0)
    end
    FillSlotTip(slot, padTip)
    return padTip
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

local function Hover(b, on)
    if b.size then
        local size = on and b.size + 3 or b.size
        b:SetSize(size, size) -- the icon under the pointer grows a little
    end
end

local function ButtonLeave(self)
    Hover(self, false)
    ns.ItemButtonLeave()
end

local function ButtonEnter(self)
    if self.usable then
        Hover(self, true)
    end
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
    row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.wash:SetPoint("TOPLEFT", 2, -2)
    row.wash:SetPoint("BOTTOMRIGHT", -2, 2)
    row.slot = SlotFor(row, SLOT)
    row.slot:SetPoint("LEFT", 5, 0)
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
        b:SetScript("OnLeave", ButtonLeave)
        b:SetScript("OnClick", ButtonClick)
        -- seconds left until an auto roll picks this button
        b.count = b:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(b.count, 18, true)
        b.count:SetPoint("CENTER", 0, 0)
        b.count:SetTextColor(ns.RGB("title"))
        b.count:Hide()
        b.letter = b:CreateFontString(nil, "ARTWORK")
        Theme.SetFont(b.letter, 26, true)
        b.letter:SetPoint("CENTER", 0, 0)
        b.letter:Hide()
        row.buttons[i] = b
    end
    row.name = row:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.name, 15)
    row.name:SetWordWrap(false)
    row.name:SetJustifyH("CENTER")
    row.name:SetPoint("TOPLEFT", row.slot, "TOPRIGHT", 10, -8)
    -- the auction house value, on a small plate under the name (Arrange places both)
    row.value = row:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.value, 12, true)
    row.value:SetWordWrap(false)
    row.value:SetJustifyH("CENTER")
    row.plate = row:CreateTexture(nil, "ARTWORK")
    row.plate:SetPoint("TOPLEFT", row.value, "TOPLEFT", -7, 1)
    row.plate:SetPoint("BOTTOMRIGHT", row.value, "BOTTOMRIGHT", 7, -1)
    row.plate:SetColorTexture(0, 0, 0, 0.45)
    row.plate:Hide()
    row.chosen = row:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.chosen, 14)
    row.chosen:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    -- the countdown: a dark track with a thin rim, the time left filling it with a light along its top, a bright
    -- spark at its end and the seconds beside it
    row.barRim = row:CreateTexture(nil, "ARTWORK", nil, -1)
    row.barBg = row:CreateTexture(nil, "ARTWORK")
    row.barBg:SetHeight(BAR_H)
    row.barBg:SetPoint("BOTTOMLEFT", row.slot, "BOTTOMRIGHT", 10, 6)
    row.barBg:SetColorTexture(0, 0, 0, 0.82)
    row.barRim:SetPoint("TOPLEFT", row.barBg, "TOPLEFT", -1, 1)
    row.barRim:SetPoint("BOTTOMRIGHT", row.barBg, "BOTTOMRIGHT", 1, -1)
    row.barRim:SetColorTexture(1, 1, 1, 0.14)
    row.bar = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.bar:SetHeight(BAR_H)
    row.bar:SetPoint("LEFT", row.barBg, "LEFT")
    row.barShine = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row.barShine:SetPoint("TOPLEFT", row.bar, "TOPLEFT")
    row.barShine:SetPoint("TOPRIGHT", row.bar, "TOPRIGHT")
    row.barShine:SetHeight(math.floor(BAR_H / 2))
    row.barShine:SetColorTexture(1, 1, 1, 0.18)
    row.spark = row:CreateTexture(nil, "OVERLAY")
    TrySetFile(row.spark, SPARK_TEXTURE)
    row.spark:SetBlendMode("ADD")
    row.spark:SetSize(BAR_H * 2 + 4, BAR_H * 2 + 4)
    row.spark:SetPoint("CENTER", row.bar, "RIGHT", 0, 0)
    row.barGlow = row:CreateTexture(nil, "ARTWORK", nil, -2) -- the bar's own colour, spilling under it
    row.barGlow:SetPoint("TOPLEFT", row.bar, "BOTTOMLEFT", 0, 0)
    row.barGlow:SetPoint("TOPRIGHT", row.bar, "BOTTOMRIGHT", 0, 0)
    row.barGlow:SetHeight(3)
    row.sweep = {} -- two halves, so the light fades to both sides
    for i = 1, 2 do
        row.sweep[i] = row:CreateTexture(nil, "ARTWORK", nil, 3)
        row.sweep[i]:SetHeight(BAR_H)
        row.sweep[i]:SetBlendMode("ADD")
        row.sweep[i]:Hide()
        Gradient(row.sweep[i], "HORIZONTAL", 1, 1, 1, i == 1 and 0 or 0.28, 1, 1, 1, i == 1 and 0.28 or 0)
    end
    row.time = row:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(row.time, 12, true)
    row.time:SetPoint("CENTER", row.barBg, "RIGHT", 4 + TIME_W / 2 - 2, 0)
    row.badge = row:CreateTexture(nil, "ARTWORK")
    row.badge:SetPoint("CENTER", row.time)
    row.badge:SetSize(TIME_W - 2, 15)
    row.badge:SetColorTexture(0, 0, 0, 0.55)
    row.halo = {} -- a soft frame of the item's tone around its icon
    for i = 1, 2 do
        row.halo[i] = row:CreateTexture(nil, "BACKGROUND", nil, 5)
        row.halo[i]:SetPoint("TOPLEFT", row.slot, "TOPLEFT", -i, i)
        row.halo[i]:SetPoint("BOTTOMRIGHT", row.slot, "BOTTOMRIGHT", i, -i)
    end
    row.edge = RollFX.NewEdge(row) -- a thin edge in the item's quality color
    row.shade = row:CreateTexture(nil, "BACKGROUND", nil, 3)
    row.shade:SetPoint("TOPLEFT", 2, -2)
    row.shade:SetPoint("BOTTOMRIGHT", -2, 2)
    row.gloss = row:CreateTexture(nil, "BACKGROUND", nil, 4) -- a thin light along the top
    row.gloss:SetPoint("TOPLEFT", 2, -2)
    row.gloss:SetPoint("TOPRIGHT", -2, -2)
    row.gloss:SetHeight(1)
    row.stripe = row:CreateTexture(nil, "ARTWORK")
    row.stripe:SetPoint("TOPLEFT", 1, -1)
    row.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    row.stripe:SetWidth(3)
    row.fadeIn = Anim.MakePop(row, 1, 0.16)
    row.chosenPop = Anim.MakePop(row.chosen, 1.3, 0.22)
    return row
end

-- Where everything on a row stands. Rows are reused and the setting can change, so every anchor is set again.
local function Arrange(row, below)
    local size = below and BTN_BELOW or BTN
    row:SetScale(below and SCALE_BELOW or SCALE_LINE)
    row:SetHeight(below and ROW_H_BELOW or ROW_H) -- in the row's own units, as everything inside it
    row.slot:ClearAllPoints()
    row.chosen:ClearAllPoints()
    local icon = below and SLOT_BELOW or SLOT
    local left = 5 + icon + 10 -- where the name, the value and the countdown start, right of the icon
    row.slot:SetSize(icon, icon)
    local right = -7
    if below then
        row.slot:SetPoint("LEFT", 6, 0)
        left = left + 1
        right = -10
    else
        row.slot:SetPoint("LEFT", 5, 0)
        row.chosen:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
    local shown = {}
    for _, b in ipairs(row.buttons) do
        b.size = size
        b:SetSize(size, size)
        b:ClearAllPoints()
        if b.showIt then
            shown[#shown + 1] = b
        end
    end
    if below then
        -- a close group under the name and the countdown, Need first and Pass last (BUTTONS is listed right to left)
        local width = WIDTH_BELOW
        local middle = (left + width + right) / 2
        for i, b in ipairs(shown) do
            b:SetPoint("BOTTOM", row, "BOTTOMLEFT", middle + ((#shown + 1) / 2 - i) * (size + BTN_GAP), 3)
        end
        row.chosen:SetPoint("CENTER", row, "BOTTOMLEFT", middle, 3 + size / 2) -- where the buttons were
    else
        -- the shown buttons line up from the right edge; the name and the countdown end where they begin
        for _, b in ipairs(shown) do
            b:SetPoint("RIGHT", row, "RIGHT", right, 0)
            right = right - size - 5
        end
        right = right - 6
    end
    row.textRight = right
    -- The head of a row: the name centred over the countdown, and under it the item's value on its own small plate
    -- (with a price addon that knows the item, or an upgrade arrow). Without one the name has the room to itself.
    local value = row.value:GetText()
    local has = value ~= nil and value ~= ""
    local top = has and -(below and BELOW_NAME_Y or NAME_Y) or -(below and BELOW_ALONE_Y or NAME_ALONE_Y)
    local barY = below and BELOW_BAR_Y or BAR_Y
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", left, top)
    row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", right, top)
    row.value:ClearAllPoints()
    row.value:SetPoint("TOP", row.name, "BOTTOM", 0, -4)
    row.plate:SetShown(has)
    row.barBg:ClearAllPoints()
    row.barBg:SetPoint("TOPLEFT", row, "TOPLEFT", left, -barY)
    row.barBg:SetPoint("TOPRIGHT", row, "TOPRIGHT", right - TIME_W, -barY)
    local width = below and WIDTH_BELOW or PROMPT_W
    row.barW = width + right - TIME_W - left -- used until the game has laid the bar out
end

-- The countdown's colour: the accent while there is time, towards orange past half of it, red for the last seconds.
local function BarColor(frac, left, ar, ag, ab)
    if left <= LAST_SECONDS then
        return 0.96, 0.24, 0.18
    end
    if frac >= 0.5 then
        return ar, ag, ab
    end
    local k = frac / 0.5
    return 1 + (ar - 1) * k, 0.5 + (ag - 0.5) * k, 0.14 + (ab - 0.14) * k
end

-- `frac` of the time is left, `left` seconds of it
local function PaintBar(row, frac, left, now, ar, ag, ab)
    local w = row.barBg:GetWidth()
    if not PlainNumber(w) or w <= 1 then
        w = row.barW or PROMPT_W
    end
    row.bar:SetWidth(math.max(1, w * frac))
    local seconds = math.ceil(left)
    if row.seconds ~= seconds then
        row.seconds = seconds
        row.time:SetText(seconds)
    end
    local pulse = left <= LAST_SECONDS and 0.55 + 0.45 * math.abs(math.sin(now * 5)) or 1
    row.spark:SetAlpha(pulse)
    row.time:SetAlpha(pulse)
    -- the light crossing what is left of the bar, cut off at its ends
    local at = (now % SWEEP_EVERY) / SWEEP
    local from = at * (w * frac + SWEEP_W) - SWEEP_W
    for i, half in ipairs(row.sweep) do
        local a = math.max(0, from + (i - 1) * SWEEP_W / 2)
        local b = math.min(w * frac, from + i * SWEEP_W / 2)
        local shown = at < 1 and left > LAST_SECONDS and b - a >= 1
        half:SetShown(shown)
        if shown then
            half:ClearAllPoints()
            half:SetPoint("LEFT", row.barBg, "LEFT", a, 0)
            half:SetWidth(b - a)
        end
    end
    -- the colour is set again only when it changes (in small steps, or a new accent color)
    local step = left <= LAST_SECONDS and -1 or math.floor(frac * 40)
    if row.barStep ~= step or row.barAccent ~= ar + ag + ab then
        row.barStep, row.barAccent = step, ar + ag + ab
        local r, g, b = BarColor(frac, left, ar, ag, ab)
        Gradient(row.bar, "HORIZONTAL", r * 0.6, g * 0.6, b * 0.6, 1, r, g, b, 1)
        row.spark:SetVertexColor(r, g, b)
        Gradient(row.barGlow, "VERTICAL", r, g, b, 0, r, g, b, 0.28)
        row.time:SetTextColor(math.min(1, r + 0.2), math.min(1, g + 0.2), math.min(1, b + 0.2))
    end
end

-- the item, its rarity wash and which buttons this character may use (with the game's reason when not)
local function Fill(e)
    local row, info = e.row, e.info or RollInfo(e.id) or {}
    local look = RollFX.Look(e.link)
    e.bop = info[5] == true
    row.slot.rollID, row.slot.link = not e.demo and e.id or nil, e.link -- a demo row's tooltip comes from its link
    TrySetFile(row.slot.icon, info[1] or ns.ItemTexture(e.link))
    StyleItemBorder(row.slot, e.link)
    local count = PlainNumber(info[3]) and info[3] > 1 and (" x" .. info[3]) or ""
    local wish = ns.Wishlist.Marker(e.link)
    local qMark, qKind = ns.QuestItemMarker(e.link)
    local prefix = (wish and (wish .. " ") or "") .. (qMark and (qMark .. " ") or "")
    local tintChoice = row.tint or (ns.db and ns.db.rollTint)
    local label = ItemLabel(e.link)
    if tintChoice ~= "off" then
        local r, g, b
        label, r, g, b = ShadeName(label, look)
        row.name:SetTextColor(r, g, b)
    else
        row.name:SetTextColor(1, 1, 1) -- the name carries the game's own quality colour
    end
    row.name:SetText(prefix .. label .. count)
    local worth = look.band >= 1 and ns.CODES.value or MUTED -- gold from 20 gold up, as in the roll window
    local upgrade = e.upgrade or UpgradeMarker(e.link)
    local extraTag = upgrade or (qKind == "done" and (ns.CODES.dim .. L("quest_done_tag") .. "|r") or nil)
    if look.price then
        -- the value shares the line with the item's name: past a third of the row it drops copper, then silver
        ns.FitMoney(row.value, look.price, math.floor(PROMPT_W / 3), function(text)
            local price = worth .. text .. "|r"
            return extraTag and (extraTag .. "  " .. price) or price
        end)
    else
        row.value:SetText(extraTag or "")
    end
    PaintTint(row, look, tintChoice)
    for _, b in ipairs(row.buttons) do
        local def = b.def
        local usable = def.can == nil or info[def.can] == true
        local reason = def.reason and info[def.reason]
        local why = not usable and PlainNumber(reason) and _G["LOOT_ROLL_INELIGIBLE_REASON" .. reason] or nil
        b.entry, b.usable, b.why = e, usable, type(why) == "string" and why or nil
        StyleButton(b)
        SetCount(b, nil)
        Hover(b, false)
        b.showIt = not e.chosenAt and (usable or def.type ~= 3) -- no Disenchant button when nobody can
        b:SetShown(b.showIt) -- Arrange asks showIt, not IsShown(): a row in a hidden window reports false
        b:SetAlpha(usable and 1 or 0.3)
        local normal = b.GetNormalTexture and b:GetNormalTexture()
        if normal and normal.SetDesaturated then
            normal:SetDesaturated(not usable)
        end
    end
    local below = ButtonsBelow()
    if e.sample and row.below ~= nil then
        below = row.below -- a picture of one particular layout
    end
    if e.sample then
        row.fixedWidth = below and WIDTH_BELOW or PROMPT_W -- a sample's parent is wider than the row
        row:SetWidth(row.fixedWidth)
    end
    Arrange(row, below)
    row.chosen:SetShown(e.chosenAt ~= nil)
end

-- A row as the roll buttons show it, for the setup guide: a picture of what the settings change (letters, Pawn's
-- arrow, an auto roll's countdown). Its buttons do nothing. row:Sample(link, autoKind, seconds, upgrade) fills it.
-- `look` (optional): below = true / false shows that layout, "setting" follows the player's choice (default: one
-- line, as in the setup guide); tint = one of the rollTint choices (default: the player's).
local function SampleRow(parent, look)
    local row = MakeRow(parent)
    local below = look and look.below
    if below == nil then
        row.below = false
    elseif below ~= "setting" then
        row.below = below
    end
    row.tint = look and look.tint
    row:SetHeight(ROW_H)
    row.slot:EnableMouse(false)
    for _, b in ipairs(row.buttons) do
        b:EnableMouse(false)
    end
    function row:Sample(link, autoKind, seconds, upgrade)
        -- [1] icon, [3] count, [5] bind on pickup, [6..8] may Need / Greed / Disenchant
        Fill({ row = self, id = 0, link = link, upgrade = upgrade, sample = true, -- a picture of a row, not a real roll
            info = { nil, nil, 1, nil, false, true, true, false } })
        self:SetCountdown(autoKind, seconds)
        local r, g, b = Theme.Accent()
        self.barStep = nil
        PaintBar(self, 0.65, 39, 0, r, g, b) -- a picture of a roll with time to spare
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
    local px, py = p and p.x, p and p.y
    if p and MonraScale then px, py = MonraScale.FromSaved(prompt, px, py) end
    if p and pcall(prompt.SetPoint, prompt, p.point, UIParent, p.relPoint, px, py) then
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
            prompt:SetSize(RowWidth(), PreviewHeight())
            Place()
            prompt:Show()
        else
            prompt:Hide()
        end
        return
    end
    prompt:SetWidth(RowWidth())
    local y = 0
    for i, e in ipairs(entries) do
        local row = e.row
        row:ClearAllPoints()
        row:SetPoint("LEFT", prompt, "LEFT")
        row:SetPoint("RIGHT", prompt, "RIGHT")
        row:SetPoint("BOTTOM", prompt, "BOTTOM", 0, y / row:GetScale()) -- offsets are in the row's units
        y = y + RowHeight() + (i < #entries and ROW_GAP or 0)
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

local function PromptTick()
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
            PaintBar(e.row, math.max(0, math.min(1, left / e.duration)), left, now, ar, ag, ab)
        end
    end
end

local function BuildPrompt()
    if prompt or not CreateFrame then
        return prompt
    end
    prompt = CreateFrame("Frame", "WhoWonThatRollButtons", UIParent)
    prompt:SetFrameStrata("HIGH")
    prompt:SetSize(RowWidth(), PreviewHeight()) -- a layout editor's mover takes this size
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
    if MonraScale then MonraScale.Register(prompt, { place = Place }) end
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
    local toSaved = MonraScale and prompt and function(a, b) return MonraScale.ToSaved(prompt, a, b) end
        or function(a, b) return a, b end
    if PlainNumber(screen) and prompt and prompt.GetScale then screen = screen / (prompt:GetScale() or 1) end
    if PlainNumber(left) and PlainNumber(bottom) and PlainNumber(width) and PlainNumber(screen) then
        local sx, sy = toSaved(left + width / 2 - screen / 2, bottom)
        ns.db.rollBtnPos = { point = "BOTTOM", relPoint = "BOTTOM", x = sx, y = sy }
    elseif type(point) == "string" and type(x) == "number" and type(y) == "number" then
        x, y = toSaved(x, y)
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
    if not RollButtonsWanted() then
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

-- Closing one of the game's popups from addon code shifts its list of shown popups; with another popup still up,
-- that taints what the game reads on Esc. Alone, the game starts the list afresh. So it is closed only when alone.
local function OtherPopupUp()
    if not StaticPopup_ForEachShownDialog then return false end
    local shown = 0
    StaticPopup_ForEachShownDialog(function() shown = shown + 1 end)
    return shown > 1
end

local function HideBindPrompt(rollID)
    if StaticPopup_Hide and not OtherPopupUp() then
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
    -- with the pad the game's prompt is left to the player: closing it from addon code taints the pad's bindings
    if GamepadStyle() then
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
local DEMO_ROWS = {
    { id = -1, link = "|cff0070dd|Hitem:10399::::::::::::::|h[Blackened Defias Armor]|h|r", upgrade = true },
    -- an auto roll rule greeds this one: its countdown runs on the Greed button, then the row says what was picked
    { id = -2, link = "|cffffffff|Hitem:2589::::::::::::::|h[Linen Cloth]|h|r", autoType = 2, autoIn = 5 },
}

-- Shows the demo rows where the real ones would appear. False when our buttons are not used on this client.
local function Demo()
    if not (ButtonsOn() and EnsurePrompt()) then
        return false
    end
    local now = GetTime()
    for _, d in ipairs(DEMO_ROWS) do
        Remove(d.id) -- a second /wwt test starts the demo afresh
        local e = { id = d.id, link = d.link, demo = true, duration = DEMO_TIME, endsAt = now + DEMO_TIME, addedAt = now,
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

local function ToastTick(self)
    local now = GetTime()
    local look = self.look
    if not look or self.placing then
        return
    end
    local tier = look.tier
    if tier.rays then
        RollFX.StepRays(self.rays, now - self.shownAt, look.fr, look.fg, look.fb)
    end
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

-- A fifth of the screen's height above its middle: where your eyes are after a fight.
local function ToastDefaultY()
    local height = UIParent:GetHeight()
    if not PlainNumber(height) or height <= 0 then
        height = 768
    end
    return math.floor(height * 0.2 + 0.5)
end

local function Dismiss(self, button)
    if button == "RightButton" and self.hideAt then -- the layout preview has no time to leave at
        self.hideAt = math.min(self.hideAt, GetTime())
    end
end

-- The value sits in the top right corner; where the title and the roll leave no room for it (a long translation, a
-- large sum) it takes its own line under the name.
local function PlaceToastValue(f, below)
    f.value:ClearAllPoints()
    if below then
        f.value:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
    else
        f.value:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -13)
    end
end

local PlaceToast -- defined below

local function BuildToast()
    local f = CreateFrame("Frame", "WhoWonThatLootToast", UIParent, TEMPLATE)
    f:SetSize(TOAST_W, TOAST_H)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(300) -- over the alerts of a 100 or a 1: their coins fall behind the message
    f:SetClampedToScreen(true)
    if f.SetClipsChildren then
        f:SetClipsChildren(true)
    end
    f:EnableMouse(true)
    f:SetScript("OnMouseUp", Dismiss)
    Theme.Panel(f)
    f.wash = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.wash:SetPoint("TOPLEFT", 4, -4)
    f.wash:SetPoint("BOTTOMLEFT", 4, 4)
    f.wash:SetWidth(TOAST_W * 0.45)
    f.edge = f:CreateTexture(nil, "BORDER")
    f.edge:SetPoint("TOPLEFT", 4, -4)
    f.edge:SetPoint("BOTTOMLEFT", 4, 4)
    f.edge:SetWidth(3)
    f.slot = SlotFor(f, TOAST_ICON)
    f.slot:SetPoint("TOPLEFT", 14, -10) -- from the top: a long name makes the window taller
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
    f.title = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.title, ns.SIZE.small)
    f.title:SetPoint("TOPLEFT", f.slot, "TOPRIGHT", 10, -4)
    f.value = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.value, ns.SIZE.body)
    f.sub = f:CreateFontString(nil, "OVERLAY") -- the roll you won with
    Theme.SetFont(f.sub, ns.SIZE.small)
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
    f.sub:SetJustifyH("LEFT")
    f.sub:SetWordWrap(false)
    f.name = f:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(f.name, 15)
    f.name:SetWordWrap(true)
    if f.name.SetMaxLines then
        f.name:SetMaxLines(2)
    end
    f.name:SetJustifyH("LEFT")
    f.name:SetJustifyV("TOP")
    f.name:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
    f.name:SetWidth(TOAST_TEXT_W)
    PlaceToastValue(f)
    f.pop = Anim.MakePop(f, 0.94, 0.3)
    f:SetScript("OnUpdate", ToastTick)
    f:Hide()
    if ns.PadBeside then ns.PadBeside(f, function() f:Hide() end) end
    if MonraScale then MonraScale.Register(f, { place = function() PlaceToast(f) end }) end
    return f
end

-- where the player put it in a layout editor, else the default spot above the middle
function PlaceToast(f)
    if f.moverOwned then
        return -- a UI addon's mover (ElvUI, TukUI, SpartanUI) keeps the anchor and the saved position
    end
    f:ClearAllPoints()
    local p = ns.db and ns.db.toastPos
    if type(p) == "table" and type(p.point) == "string" and type(p.relPoint) == "string"
        and type(p.x) == "number" and type(p.y) == "number" then
        local x, y = p.x, p.y
        if MonraScale then x, y = MonraScale.FromSaved(f, x, y) end
        if pcall(f.SetPoint, f, p.point, UIParent, p.relPoint, x, y) then return end
    end
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, ToastDefaultY() / (f.GetScale and f:GetScale() or 1))
end

local function PlayToast(t)
    toast = toast or BuildToast()
    local f, look = toast, t.look
    local tier = look.tier
    f.look, f.shownAt = look, GetTime()
    f.hideAt = f.shownAt + TOAST_TIME + tier.hold
    PlaceToast(f)
    f.slot.link = t.item
    TrySetFile(f.slot.icon, ns.ItemTexture(t.item))
    StyleItemBorder(f.slot, t.item)
    local ar, ag, ab = Theme.Accent()
    f.title:SetText(string.format("|cff%02x%02x%02x%s|r", math.floor(ar * 255 + 0.5), math.floor(ag * 255 + 0.5),
        math.floor(ab * 255 + 0.5), L(t.looted and "toast_looted" or "toast_won")))
    f.name:SetText(ItemLabel(t.item))
    f.sub:SetText(t.st and PlainNumber(t.roll) and (MUTED .. KindText(t.st) .. " " .. t.roll .. "|r") or "")
    local below = false
    if look.price then
        ns.FitMoney(f.value, look.price, TOAST_TEXT_W)
        below = (f.title:GetStringWidth() or 0) + (f.sub:GetStringWidth() or 0) + (f.value:GetStringWidth() or 0) + 16
            > TOAST_TEXT_W
    else
        f.value:SetText("")
    end
    PlaceToastValue(f, below)
    local lines = f.name.GetNumLines and f.name:GetNumLines() -- a second line needs its room
    local more = (PlainNumber(lines) and lines > 1 and 1 or 0) + (below and 1 or 0)
    f:SetHeight(TOAST_H + more * TOAST_LINE)
    f.edge:SetColorTexture(look.r, look.g, look.b, 0.95)
    Gradient(f.wash, "HORIZONTAL", look.r, look.g, look.b, tier.wash + 0.04, look.r, look.g, look.b, 0)
    f.glow:SetShown(f.glow.ok and tier.iconGlow == true)
    f.glow:SetVertexColor(look.r, look.g, look.b, 0.45)
    if f.rays then
        f.rays:SetAlpha(0)
    end
    f:SetAlpha(1)
    f:Show()
    Anim.Play(f.pop)
    if tier.burst > 0 and f.burstAnim then
        f.burst:SetVertexColor(look.fr, look.fg, look.fb, tier.burst)
        Anim.Play(f.burstAnim)
    end
end

function ShowNextToast()
    if toast and toast.placing then
        return -- a layout editor holds the frame: the win waits until it closes
    end
    local t = table.remove(toastQueue, 1)
    if t then
        PlayToast(t)
    end
end

-- Called by the roll window when you won a roll and its numbers have landed.
local function Toast(item, look, st, roll, sound, looted)
    if not (ToastOn() and CreateFrame) or type(item) ~= "string" then
        return
    end
    if sound then
        RollFX.WinSound()
    end
    toastQueue[#toastQueue + 1] = { item = item, look = look or RollFX.Look(item), st = st, roll = roll,
        looted = looted }
    if #toastQueue > 5 then
        table.remove(toastQueue, 1)
    end
    if not (toast and toast:IsShown()) then
        ShowNextToast()
    end
end

-- Loot picked up alone in a dungeon: the same message, saying what you got and what it is worth.
local function Looted(item)
    Toast(item, nil, nil, nil, false, true)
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
-- win, so the game's toast for the same item is put away as it appears.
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

-- "Buttons under the bar" was switched: the rows on screen take the new layout at once
local function Relayout()
    for _, e in ipairs(entries) do
        if e.row then
            Fill(e)
            if e.auto and e.auto.shown and not e.chosenAt then
                local b = ButtonOf(e, e.auto.type)
                if b then
                    SetCount(b, e.auto.shown)
                end
            end
        end
    end
    Layout()
end

local function RestyleRow(row)
    Theme.SetFont(row.name, 15)
    Theme.SetFont(row.value, 12, true)
    Theme.SetFont(row.chosen, 14)
    for _, b in ipairs(row.buttons) do
        Theme.SetFont(b.count, 18, true)
        Theme.SetFont(b.letter, 26, true)
    end
    Theme.SetFont(row.time, 12, true)
    row.barStep = nil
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
        Theme.SetFont(toast.name, 15)
        Theme.SetFont(toast.sub, ns.SIZE.small)
        Theme.SetFont(toast.value, ns.SIZE.body)
    end
end

Theme.OnRestyle(Restyle)

-- React to live Mkb <-> Gamepad interface style switches via MonraLibraries.
if type(_G.MonraGamepad) == "table" and type(_G.MonraGamepad.OnStyleChanged) == "function" then
    _G.MonraGamepad.OnStyleChanged(function()
        if ns.db then
            Apply()
        end
    end)
end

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
            if a1 ~= nil and a1 == a1 then -- not nil, not NaN: neither can be a table key
                durations[a1] = nil
            end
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

-- ===== the toast's position (layout editors: Movers.lua) =====
local function EnsureToast()
    if not CreateFrame then
        return nil
    end
    toast = toast or BuildToast()
    return toast
end

-- The "You won" message's frame, placed where it would appear (the roll of 100 and of 1 alerts stand there).
function ns.ToastSpot()
    local f = EnsureToast()
    if f and not f:IsShown() then
        PlaceToast(f)
    end
    return f
end

local function ToastPreview(on)
    local f = toast
    if not f then
        return
    end
    f.placing = on or nil
    if not on then
        f:Hide()
        ShowNextToast()
        return
    end
    local ar, ag, ab = Theme.Accent()
    f.slot.link = nil
    TrySetFile(f.slot.icon, "Interface\\Icons\\INV_Misc_QuestionMark")
    f.title:SetText(string.format("|cff%02x%02x%02x%s|r", math.floor(ar * 255 + 0.5), math.floor(ag * 255 + 0.5),
        math.floor(ab * 255 + 0.5), L("toast_won")))
    f.name:SetText(L("toast_mover_label"))
    f:SetHeight(TOAST_H)
    f.sub:SetText("")
    f.value:SetText("")
    PlaceToastValue(f)
    f.edge:SetColorTexture(ar, ag, ab, 0.95)
    f.glow:Hide()
    f:SetAlpha(1)
    PlaceToast(f)
    f:Show()
end

local function StoreToastPos(point, relPoint, x, y)
    if ns.db and type(point) == "string" and type(x) == "number" and type(y) == "number" then
        if MonraScale and toast then x, y = MonraScale.ToSaved(toast, x, y) end
        ns.db.toastPos = { point = point, relPoint = type(relPoint) == "string" and relPoint or point, x = x, y = y }
        if toast then
            PlaceToast(toast)
        end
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

-- ===== shared with the other files =====
ns.EnsureLootToast, ns.LootToastPreview, ns.ToastDefaultY = EnsureToast, ToastPreview, ToastDefaultY
ns.PlaceLootToast = function()
    if toast then
        PlaceToast(toast)
    end
end
ns.StoreToastPos, ns.ClearToastPos = StoreToastPos, ClearToastPos
ns.LootFrames = { OnPricesChanged = OnPricesChanged, Toast = Toast, Looted = Looted, Apply = Apply, GameSounded = GameSounded, SampleRow = SampleRow, Demo = Demo, Relayout = Relayout }
ns.EnsureRollButtons, ns.RollButtonsPreview, ns.PlaceRollButtons = EnsurePrompt, Preview, function()
    if prompt then
        Place()
    end
end
ns.StoreRollBtnPos, ns.ClearRollBtnPos = StorePos, ClearPos
ns.RollButtonsPreviewHeight = PreviewHeight
ns.RollButtonsWidth = RowWidth
ns.ROLL_BUTTONS_ROW_H = ROW_H * SCALE_LINE -- one item in one line, for the setup guide's picture
