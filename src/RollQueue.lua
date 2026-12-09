-- Who Won That: the queue strip. While several items are rolled at once, a slim panel sticks to the side of the
-- roll window (the side with more room on screen): one line per item with its icon and how many players chose
-- Need and Greed. On an item that is not on screen, your own pick sits on the icon's corner and your number in it
-- like a stack count. The mouse over a line lists who chose what; a click shows that roll in the window.
local _, ns = ...

local L = ns.L
local RW = ns.RW
local Theme, TrySetFile, ClassText = ns.Theme, ns.TrySetFile, RW.ClassText

local PAD = 5
local ROW_H = 34
local ICON = 30
local MARK = 14             -- Need / Greed icon
local COUNT_W = 16          -- room for a two-digit count
local WIDTH = PAD + ICON + 6 + 2 * (MARK + 2 + COUNT_W) + 4 + PAD
local DONE_ALPHA = 0.5      -- a decided item stays listed, faded, until the window moves past it
local KIND_TEXTURE = {
    need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
    greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
}
local MINE = 13             -- your own pick on the icon's corner
local KIND_LABEL = { need = "chat_need", greed = "chat_greed", pass = "auto_pass", master = "ml_link" }
-- Master Loot: the group types /roll (no Need / Greed), or the item is handed out without a roll
local KIND_FILE = { roll = "need" }
local MASTER_ICON = "Interface\\GroupFrame\\UI-Group-MasterLooter"

local Render
local strip -- built on first use, a child of the roll window so it hides and scales with it
local lines = {}

local function Rolled(d)
    local n = 0
    for _, p in ipairs(d.list) do
        if p.roll then
            n = n + 1
        end
    end
    return n
end

local function Counts(d)
    local need, greed = 0, 0
    for _, p in ipairs(d.list) do
        local kind = p.st and p.st.kind
        if kind == "need" then
            need = need + 1
        elseif kind == "greed" then
            greed = greed + 1
        end
    end
    return need, greed
end

-- The strip goes on the side of the window with more of the screen beside it.
local function OnLeftSide(win)
    local x = win:GetCenter()
    local screen = UIParent and UIParent:GetWidth()
    if not (x and screen) then
        return false
    end
    local k = win:GetEffectiveScale() / UIParent:GetEffectiveScale() -- window units -> UIParent units
    return x * k > screen / 2
end

-- In the lower half the window grows upwards (above the chat): the strip then lines up with its bottom edge.
local function AlignBottom(win)
    local _, y = win:GetCenter()
    local screen = UIParent and UIParent:GetHeight()
    if not (y and screen) then
        return false
    end
    local k = win:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return y * k < screen / 2
end

local function AddKindLines(d, kind)
    local list = {}
    for _, p in ipairs(d.list) do
        if (kind and p.st and p.st.kind == kind) or (not kind and not p.st) then
            list[#list + 1] = p
        end
    end
    if #list == 0 then
        return
    end
    table.sort(list, RW.DisplayOrder)
    local c = kind and (ns.COLORS[kind] or ns.COLORS.caution)
    local label = kind == "roll" and "/roll" or (kind and L(KIND_LABEL[kind])) or L("rq_choosing")
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(label .. " (" .. #list .. ")", c and c[1] or 0.6, c and c[2] or 0.6, c and c[3] or 0.6)
    for _, p in ipairs(list) do
        local right = p.roll and tostring(p.roll) or (p.st and p.st.tag) or ""
        local name = ClassText(ns.DisplayName(p.full), p.class)
        if p == d.winner then
            name = name .. " |TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t"
        end
        GameTooltip:AddDoubleLine(name, right, 1, 1, 1, 1, 1, 1)
    end
end

local function LineEnter(self)
    local d = self.drop
    if not (d and GameTooltip) then
        return
    end
    GameTooltip:SetOwner(self, strip.onLeft and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    GameTooltip:AddLine(RW.ItemLabel(d.item))
    AddKindLines(d, "roll")
    AddKindLines(d, "master")
    AddKindLines(d, "need")
    AddKindLines(d, "greed")
    AddKindLines(d, "pass")
    AddKindLines(d, nil)
    if d ~= RW.current then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("rq_click"), 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

-- A plain click shows that roll in the window; with a modifier it is the usual item click (link, try on).
local function LineClick(self)
    local modified = (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
        or (IsAltKeyDown and IsAltKeyDown())
    if modified then
        ns.ItemButtonClick(self)
        return
    end
    RW.PickDrop(self.drop)
    if self:IsMouseOver() then
        LineEnter(self) -- the click hint goes now that this one is on screen
    end
end

-- `noLetter`: always the dice (a /roll under Master Loot is not a Need, so no "N")
local function SetMark(line, which, kind, count, noLetter)
    local letter = not noLetter and ns.KindLetter(kind) or nil
    local mark, text = line[which .. "Mark"], line[which .. "Letter"]
    if letter then
        local c = ns.COLORS[kind]
        text:SetText(letter)
        text:SetTextColor(c[1], c[2], c[3])
    end
    mark:SetShown(letter == nil)
    text:SetShown(letter ~= nil)
    local num = line[which]
    num:SetText(tostring(count))
    if count > 0 then
        local c = ns.COLORS[kind]
        num:SetTextColor(c[1], c[2], c[3])
    else
        num:SetTextColor(ns.RGB("muted"))
    end
end

-- You in this drop, or nil.
local function Me(d)
    for _, p in ipairs(d.list) do
        if p.isSelf then
            return p
        end
    end
    return nil
end

-- Your pick and number on the icon of an item the window does not show right now (it shows them itself).
local function SetMine(line, d)
    local me = d ~= RW.current and Me(d) or nil
    local kind = me and me.st and me.st.kind
    local letter = kind and ns.KindLetter(kind) -- nil for a Master Loot /roll: the dice
    line.mine:SetShown(kind ~= nil and letter == nil)
    line.mineLetter:SetShown(letter ~= nil)
    if letter then
        local c = ns.COLORS[kind]
        line.mineLetter:SetText(letter)
        line.mineLetter:SetTextColor(c[1], c[2], c[3])
    elseif kind then
        TrySetFile(line.mine, kind == "master" and MASTER_ICON or KIND_TEXTURE[KIND_FILE[kind] or kind])
    end
    local roll = kind and kind ~= "pass" and not me.out and me.roll or nil
    line.mineNum:SetText(roll and tostring(roll) or "")
    line.mineNum:SetShown(roll ~= nil)
end

local function MakeMine(line)
    local over = CreateFrame("Frame", nil, line.slot) -- above the icon's quality frame
    over:SetAllPoints()
    over:SetFrameLevel(line.slot:GetFrameLevel() + 2)
    line.mine = over:CreateTexture(nil, "OVERLAY")
    line.mine:SetSize(MINE, MINE)
    line.mine:SetPoint("CENTER", over, "TOPLEFT", 2, -2)
    line.mineLetter = RW.Text(over, 12, true)
    line.mineLetter:SetPoint("CENTER", over, "TOPLEFT", 3, -3)
    line.mineNum = RW.Text(over, ns.SIZE.small, true)
    line.mineNum:SetPoint("BOTTOMRIGHT", over, "BOTTOMRIGHT", 2, -1)
    line.mineNum:SetTextColor(1, 1, 1)
end

local function MakeMark(line, which, kind, x)
    local mark = line:CreateTexture(nil, "ARTWORK")
    mark:SetSize(MARK, MARK)
    mark:SetPoint("LEFT", x, 0)
    TrySetFile(mark, KIND_TEXTURE[kind])
    line[which .. "Mark"] = mark
    local letter = RW.Text(line, 13, true)
    letter:SetPoint("CENTER", mark, "CENTER", 0, 0)
    line[which .. "Letter"] = letter
    local num = RW.Text(line, 12, true)
    num:SetPoint("LEFT", mark, "RIGHT", 2, 0)
    num:SetWidth(COUNT_W)
    num:SetJustifyH("LEFT")
    line[which] = num
end

local function MakeLine(i)
    local line = CreateFrame("Button", nil, strip)
    line:SetSize(WIDTH - 2 * PAD + 4, ROW_H)
    line:SetPoint("TOPLEFT", PAD - 2, -(PAD + (i - 1) * ROW_H))
    line.current = line:CreateTexture(nil, "BACKGROUND", nil, 2) -- the item the window shows right now
    line.current:SetAllPoints()
    line.bar = line:CreateTexture(nil, "ARTWORK", nil, 2)
    line.bar:SetPoint("TOPLEFT", 0, -3)
    line.bar:SetPoint("BOTTOMLEFT", 0, 3)
    line.bar:SetWidth(2)
    local hl = line:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    line.slot = CreateFrame("Frame", nil, line)
    line.slot:SetSize(ICON, ICON)
    line.slot:SetPoint("LEFT", 2, 0)
    RW.MakeSlot(line.slot, ICON)
    MakeMine(line)
    local x = 2 + ICON + 6
    MakeMark(line, "need", "need", x)
    MakeMark(line, "greed", "greed", x + MARK + 2 + COUNT_W + 4)
    line:SetScript("OnEnter", LineEnter)
    line:SetScript("OnLeave", ns.ItemButtonLeave)
    line:SetScript("OnClick", LineClick)
    return line
end

local function Build(win)
    strip = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
    strip:SetWidth(WIDTH)
    strip:SetFrameLevel(win:GetFrameLevel())
    strip:EnableMouse(true)
    strip.themeKind = Theme.Panel(strip)
    strip.fadeIn = ns.Anim.MakePop(strip, 1, 0.2)
    strip:Hide()
    -- a window dragged to the other half of the screen takes the strip to its other side at once
    win:HookScript("OnDragStop", function()
        if strip:IsShown() then
            Render()
        end
    end)
end

local function Hide()
    if strip then
        strip:Hide()
    end
end

-- Draws the strip for the drops in the roll queue; hidden while only one item is rolled.
function Render()
    local win = RW.Win()
    local queue = RW.queue
    if not win or RW.Mode() ~= "roll" or #queue < 2 then
        Hide()
        return
    end
    if not strip then
        Build(win)
    end
    if strip.themeKind ~= Theme.Kind() then
        if strip.SetBackdrop then
            pcall(strip.SetBackdrop, strip, nil)
        end
        strip.themeKind = Theme.Panel(strip)
    end
    strip.onLeft = OnLeftSide(win)
    strip:ClearAllPoints()
    local v = AlignBottom(win) and "BOTTOM" or "TOP"
    if strip.onLeft then
        strip:SetPoint(v .. "RIGHT", win, v .. "LEFT", 0, 0)
    else
        strip:SetPoint(v .. "LEFT", win, v .. "RIGHT", 0, 0)
    end
    local ar, ag, ab = Theme.Accent()
    for i, d in ipairs(queue) do
        local line = lines[i]
        if not line then
            line = MakeLine(i)
            lines[i] = line
        end
        line.drop, line.link = d, d.item
        RW.SetSlotItem(line.slot, d.item)
        if d.master then
            -- Master Loot: one dice with how many have rolled; Need / Greed do not apply
            SetMark(line, "need", "need", Rolled(d), true)
            line.greedMark:Hide()
            line.greedLetter:Hide()
            line.greed:Hide()
        else
            local need, greed = Counts(d)
            SetMark(line, "need", "need", need)
            SetMark(line, "greed", "greed", greed)
            line.greed:Show()
        end
        SetMine(line, d)
        local isCurrent = d == RW.current
        line.current:SetColorTexture(ar, ag, ab, isCurrent and 0.16 or 0)
        line.bar:SetColorTexture(ar, ag, ab, isCurrent and 0.9 or 0)
        line:SetAlpha((d.done and not isCurrent) and DONE_ALPHA or 1)
        line:Show()
    end
    for i = #queue + 1, #lines do
        lines[i]:Hide()
        lines[i].drop, lines[i].link = nil, nil
    end
    strip:SetHeight(2 * PAD + #queue * ROW_H)
    if not strip:IsShown() then
        strip:Show()
        RW.Play(strip.fadeIn)
    end
end

RW.RenderQueue = Render
RW.HideQueue = Hide
