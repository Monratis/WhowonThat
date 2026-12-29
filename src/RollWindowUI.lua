-- Who Won That: the roll window UI, animations, rarity effects and layout.
-- Roll state, loot history merging, ties and drop scheduling live in src/RollWindow.lua (shared via ns.RW).
local _, ns = ...

local L = ns.L
local ART, CanClassUse, ClassColor, MarkCantUse = ns.ART, ns.CanClassUse, ns.ClassColor, ns.MarkCantUse
local PlainNumber, SetClassColor, SetClassIcon = ns.PlainNumber, ns.SetClassColor, ns.SetClassIcon
local StyleItemBorder, Theme, TrySetFile = ns.StyleItemBorder, ns.Theme, ns.TrySetFile
local UsableName, Gradient, RollFX = ns.UsableName, ns.Gradient, ns.RollFX

local WINDOW_NAME = "WhoWonThatRollWindow"
local PAD = 8
local EDGE = 1 -- painted roll window: its rows and wash use the whole window
local DEFAULT_W, MIN_W, MAX_W = 300, 220, 600 -- the width can be dragged at the lower right corner
local FOOT = 12             -- bottom margin: room for the resize grip under the last row
local ROLL_HEAD = 74        -- item icon, item name, item details, status line and the timer bar
local ICON = 40
local BOARD_HEAD = 46
local ROW_H = 24
local METER_H = 2             -- height of the roll meter along the bottom of a row
local STRIP_H = 16            -- the caption strip with the roll state under the item
local FX_H = 4                -- height of the class effect light over that meter (never over the name)
local BOARD_ROW_H = 40       -- a player with loot: name over the surname, item icons beside them
local BOARD_SLIM_H = 22      -- a player with nothing yet takes one thin line
local TILE, TILE_SMALL, TILE_GAP = 28, 22, 5 -- item icons; the small ones in a narrow window
local NAME_COL_MIN, NAME_COL_MAX = 104, 160 -- class icon + name column of the board (grows with the width)
local MAX_BOARD_ROWS = 12
local MAX_ROLL_ROWS = 12
local SELF_GAP = 6            -- small gap before our own row when it sits pinned below the top rolls
local MISSED_BY = 5         -- you lost by this many points or less: the window tells you
local CHAT_GAP_ABOVE, CHAT_GAP_BELOW = 36, -40 -- clear of the chat tabs above and the edit box below
local FX_TIME = 0.9
local GOLD_TIME, GOLD_BEAT, GOLD_BAND = 4.2, 1.4, 80 -- a row that rolled 100: how long it moves, one glint, its width

local KIND_RGB = { need = ns.COLORS.need, greed = ns.COLORS.greed, pass = ns.COLORS.pass, master = ns.COLORS.caution,
    roll = ns.COLORS.caution }
local KIND_TEXTURE = {
    need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
    greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    master = "Interface\\GroupFrame\\UI-Group-MasterLooter", -- handed out by Master Loot, no roll
    roll = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", -- a /roll for an item the master looter put up
}
local CROWN = "Interface\\GroupFrame\\UI-Group-LeaderIcon"
local TIMER_SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local DOTS = { ".", "..", "..." }
local MUTED = ns.CODES.muted

local W = DEFAULT_W
local INNER = W - 2 * PAD
local win               -- the window (built on first use)
local mode              -- "roll" or "board"
local animating = false
local hideToken = 0
local buildFailed = false
local fonts = {}        -- { fontString, size, outline } so a later UI skin can re-font everything
-- Items shown while the client had no data for them yet: [item ID] = true. Only their arrival redraws the window,
-- once for several arriving together (pending).
local itemWait = { ids = {}, pending = false }

local RenderRoll, RenderBoard, StartAnimating
local Rarity = {} -- rarity effects of the drop on screen (src/RollFX.lua decides which ones an item gets)
local RW = {
    queue = {},
    results = {},
    rollTimers = {},
}
ns.RW = RW

local function After(delay, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(math.max(delay, 0), fn)
    else
        fn()
    end
end

local function Sound(name)
    local id = SOUNDKIT and SOUNDKIT[name]
    if id and PlaySound then
        pcall(PlaySound, id)
    end
end

local function Hex(r, g, b)
    return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function ClassText(name, class)
    local c = ClassColor(class)
    if c and type(c.r) == "number" then
        return Hex(c.r, c.g, c.b) .. name .. "|r"
    end
    return name
end

-- "[Item]" in its quality color, without the hyperlink markup (a font string would print it as text)
local function ItemLabel(link)
    local color, name = link:match("^(|c.-)|H.-|h%[(.-)%]|h")
    if color and name then
        return color .. name .. "|r"
    end
    return link:match("%[(.-)%]") or link
end

-- "Plate · Head · Item Level 45" from the client's own (translated) names; empty while the item is not cached yet
local function ItemDetails(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then
        return ""
    end
    local ok, name, _, _, ilvl, _, _, subType, _, equipLoc = pcall(getInfo, link)
    if not ok or type(name) ~= "string" then
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        if id then
            itemWait.ids[id] = true
        end
        return ""
    end
    local parts = {}
    if UsableName(subType) then
        parts[#parts + 1] = subType
    end
    local slot = UsableName(equipLoc) and _G[equipLoc]
    if UsableName(slot) and slot ~= subType then
        parts[#parts + 1] = slot
    end
    if PlainNumber(ilvl) and ilvl > 1 then
        local fmt = _G.ITEM_LEVEL
        parts[#parts + 1] = (type(fmt) == "string" and fmt:find("%%d")) and fmt:format(ilvl) or ("ilvl " .. ilvl)
    end
    return table.concat(parts, ns.SUMMARY_DOT)
end

-- ===== animation helpers (src/RollFX.lua) =====
local NewAnim, AddAnim, MakePop, MakeFlash, Play = ns.Anim.New, ns.Anim.Add, ns.Anim.MakePop, ns.Anim.MakeFlash, ns.Anim.Play

-- ===== widgets =====
local function Text(parent, size, outline)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(fs, size, outline)
    fs:SetWordWrap(false)
    fonts[#fonts + 1] = { fs, size, outline }
    return fs
end

-- A player's name on a row: the first name on top and, when the game gave one, the surname under it a little
-- fainter. `x` is the name's left edge, `dy` how far apart the two lines sit from the row's middle.
local SURNAME_ALPHA = 0.78 -- readable on the dark panel, still clearly the minor part of the name
local function MakeName(row, x, dy, inline)
    row.name = Text(row, 12)
    row.name:SetJustifyH("LEFT")
    row.surname = Text(row, inline and 10 or 9)
    row.nameInline = inline
    row.surname:SetJustifyH("LEFT")
    row.surname:SetAlpha(SURNAME_ALPHA)
    row.nameX, row.nameDy = x, dy
end

local function SetName(row, full, class, width)
    local shown = ns.DisplayName(full)
    local first, rest = shown:match("^(%S+)%s+(.+)$")
    row.name:SetText(first or shown)
    SetClassColor(row.name, class)
    row.name:ClearAllPoints()
    row.surname:SetShown(rest ~= nil)
    if row.nameInline then
        -- one line: the name, then the surname smaller and fainter right after it
        local nameW = math.min(row.name:GetStringWidth() or 0, rest and width * 0.7 or width)
        row.name:SetWidth(nameW + 1)
        row.name:SetPoint("LEFT", row.nameX, row.nameDy)
        row.nameEnd = nameW
        if rest then
            row.surname:SetText(rest)
            SetClassColor(row.surname, class)
            local room = math.max(1, width - nameW - 5)
            row.surname:SetWidth(room)
            row.surname:ClearAllPoints()
            row.surname:SetPoint("LEFT", row.name, "LEFT", nameW + 5, row.nameDy - 1)
            row.nameEnd = nameW + 5 + math.min(row.surname:GetStringWidth() or 0, room)
        end
        return
    end
    row.name:SetWidth(width)
    row.surname:SetWidth(width)
    row.name:SetPoint("LEFT", row.nameX, rest and row.nameDy or 0)
    row.nameEnd = math.min(row.name:GetStringWidth() or 0, width)
    if rest then
        row.surname:SetText(rest)
        SetClassColor(row.surname, class)
        row.surname:ClearAllPoints()
        row.surname:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, 0)
    end
end

-- item icon with a quality frame: the game's icon frame on the Blizzard look, a 1 pixel edge on flat UIs
local function MakeSlot(w, size)
    w.icon = w:CreateTexture(nil, "ARTWORK")
    w.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    w.border = w:CreateTexture(nil, "OVERLAY")
    w.border:SetSize(size, size)
    w.border:SetPoint("CENTER")
    w.styled = not Theme.IsFlat() and TrySetFile(w.border, ART.iconFrame)
    if w.styled then
        w.icon:SetAllPoints(w.border)
    else
        w.border:SetDrawLayer("BACKGROUND", 1)
        w.icon:SetPoint("TOPLEFT", w.border, "TOPLEFT", 1, -1)
        w.icon:SetPoint("BOTTOMRIGHT", w.border, "BOTTOMRIGHT", -1, 1)
    end
end

local function SetSlotItem(w, link)
    w.link = link
    TrySetFile(w.icon, ns.ItemTexture(link))
    StyleItemBorder(w, link)
end

local function Pool(make)
    return { list = {}, used = 0, make = make }
end

local function Take(p)
    p.used = p.used + 1
    local w = p.list[p.used]
    if not w then
        w = p.make()
        p.list[p.used] = w
    end
    w:ClearAllPoints()
    w:Show()
    return w
end

local function Release(p)
    for i = 1, #p.list do
        p.list[i]:Hide()
    end
    p.used = 0
end

local rollRows, boardRows, tiles

local function MakeRollRow(parent)
    local row = CreateFrame("Frame", nil, parent or win.rollPane)
    row:SetSize(INNER, ROW_H - 2)
    row.solid = row:CreateTexture(nil, "BACKGROUND", nil, -8) -- only while the row moves: it covers what it passes
    row.solid:SetAllPoints()
    row.solid:SetColorTexture(0.09, 0.08, 0.08, 1)
    row.solid:Hide()
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.lit = row:CreateTexture(nil, "BACKGROUND", nil, 1) -- a faint hairline on the top edge lifts the row off the panel
    row.lit:SetPoint("TOPLEFT")
    row.lit:SetPoint("TOPRIGHT")
    row.lit:SetHeight(1)
    row.lit:SetColorTexture(1, 1, 1, 0.05)
    -- The roll is a slim meter along the row's bottom edge (a track of 0 to 100 and the class colored bar on it),
    -- so a class colored name never sits on a bar of its own color.
    row.track = row:CreateTexture(nil, "BORDER")
    row.track:SetPoint("BOTTOMLEFT")
    row.track:SetPoint("BOTTOMRIGHT")
    row.track:SetHeight(METER_H)
    row.track:SetColorTexture(1, 1, 1, 0.07)
    row.track:Hide()
    row.ticks = {} -- quarter marks on the track: the scale of the meter, 0 to 100
    for i = 1, 3 do
        local tick = row:CreateTexture(nil, "BORDER", nil, 2)
        tick:SetSize(1, METER_H)
        tick:SetColorTexture(0, 0, 0, 0.45)
        tick:Hide()
        row.ticks[i] = tick
    end
    row.fill = row:CreateTexture(nil, "BORDER", nil, 1)
    row.fill:SetPoint("BOTTOMLEFT")
    row.fill:SetHeight(METER_H)
    row.fill:SetWidth(1)
    -- a bright edge at the bar's end
    row.cap = row:CreateTexture(nil, "BORDER", nil, 1)
    row.cap:SetWidth(2)
    row.cap:SetPoint("TOPRIGHT", row.fill, "TOPRIGHT")
    row.cap:SetPoint("BOTTOMRIGHT", row.fill, "BOTTOMRIGHT")
    row.glow = row:CreateTexture(nil, "BORDER", nil, 1)
    row.glow:SetAllPoints()
    row.fx = row:CreateTexture(nil, "BORDER", nil, 2) -- the class effect that plays over a bar when it lands
    row.fx:SetBlendMode("ADD")
    row.fx:Hide()
    row.sweep = row:CreateTexture(nil, "BORDER", nil, 3) -- light running once over the winner's row (uncommon and up)
    row.sweep:SetBlendMode("ADD")
    row.sweep:Hide()
    row.sweepHead = row:CreateTexture(nil, "BORDER", nil, 3)
    row.sweepHead:SetBlendMode("ADD")
    row.sweepHead:Hide()
    row.edge = row:CreateTexture(nil, "ARTWORK")
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT")
    row.edge:SetPoint("BOTTOMLEFT")
    row.flash = row:CreateTexture(nil, "OVERLAY", nil, 3)
    row.flash:SetAllPoints()
    row.flash:SetColorTexture(1, 1, 1, 1)
    row.flash:SetBlendMode("ADD")
    row.flashAnim = MakeFlash(row.flash, 0.2, 0.7)
    row.cls = row:CreateTexture(nil, "ARTWORK")
    row.cls:SetSize(14, 14)
    row.cls:SetPoint("LEFT", 6, 0)
    row.crown = row:CreateTexture(nil, "OVERLAY")
    row.crown:SetSize(18, 18)
    row.crown:SetPoint("CENTER", row.cls, "CENTER", 0, 1)
    if not TrySetFile(row.crown, CROWN) then
        row.crown:SetColorTexture(ns.Tint("title"))
    end
    row.crownPop = MakePop(row.crown, 2.6, 0.45)
    MakeName(row, 26, 1, true)
    row.ninja = row:CreateTexture(nil, "OVERLAY")
    row.ninja:SetSize(12, 12)
    row.ninja:SetPoint("LEFT", 162, 0)
    if TrySetFile(row.ninja, ns.NINJA_ICON_PATH) then
        row.ninja:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    -- the warning icon is the least obvious thing on a row, so hovering it says what it means
    row.flagHit = CreateFrame("Frame", nil, row)
    row.flagHit:SetAllPoints(row.ninja)
    row.flagHit:EnableMouse(true)
    row.flagHit:SetScript("OnEnter", function(self)
        if GameTooltip and row.flag then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L(row.flag), 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    row.flagHit:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    row.choice = row:CreateTexture(nil, "ARTWORK")
    row.choice:SetSize(16, 16)
    row.choice:SetPoint("RIGHT", -48, 0)
    row.choicePop = MakePop(row.choice, 1.8, 0.3)
    -- N / G in place of the dice and the coin (the "letters" setting)
    row.letter = Text(row, 15, true)
    row.letter:SetPoint("CENTER", row.choice, "CENTER", 0, 0)
    row.letterPop = MakePop(row.letter, 1.8, 0.3)
    row.tag = Text(row, ns.SIZE.small, true)
    row.tag:SetPoint("RIGHT", row.choice, "LEFT", -1, 0)
    -- a dark plate under the number keeps it readable on any bar color
    row.numBg = row:CreateTexture(nil, "ARTWORK", nil, -1)
    row.numBg:SetSize(34, ROW_H - 6)
    row.numBg:SetPoint("RIGHT", -2, 0)
    row.numBg:SetColorTexture(0, 0, 0, 0.35)
    row.box = CreateFrame("Frame", nil, row)
    row.box:SetSize(40, ROW_H)
    row.box:SetPoint("RIGHT", -4, 0)
    row.num = Text(row.box, 16, true)
    row.num:SetPoint("RIGHT")
    row.num:SetJustifyH("RIGHT")
    if row.box.SetClipsChildren then
        row.box:SetClipsChildren(true)
    end
    for _, key in ipairs({ "drumIn", "drumOut" }) do
        row[key] = Text(row.box, 16, true)
        row[key]:SetPoint("RIGHT")
        row[key]:SetJustifyH("RIGHT")
        row[key]:Hide()
    end
    -- the reel's window: shade at its top and bottom, shown while the number turns
    row.glass = CreateFrame("Frame", nil, row.box)
    row.glass:SetPoint("TOPRIGHT", row.numBg, "TOPRIGHT")
    row.glass:SetPoint("BOTTOMRIGHT", row.numBg, "BOTTOMRIGHT")
    row.glass:SetWidth(34)
    row.glass:SetFrameLevel(row.box:GetFrameLevel() + 2)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local shade = row.glass:CreateTexture(nil, "ARTWORK")
        shade:SetPoint(side .. "LEFT")
        shade:SetPoint(side .. "RIGHT")
        shade:SetHeight(7)
        local top = side == "TOP"
        Gradient(shade, "VERTICAL", 0, 0, 0, top and 0 or 0.85, 0, 0, 0, top and 0.85 or 0)
        local line = row.glass:CreateTexture(nil, "OVERLAY")
        line:SetPoint(side .. "LEFT")
        line:SetPoint(side .. "RIGHT")
        line:SetHeight(1)
        line:SetColorTexture(1, 0.8, 0.3, 0.55)
    end
    row.glass:Hide()
    -- somebody's 100: the row turns to gold (wash, frame, a glint running over it)
    row.goldWash = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.goldWash:SetAllPoints()
    row.goldWash:Hide()
    row.goldEdge = RollFX.NewEdge(row)
    for i, t in ipairs(row.goldEdge) do
        if i <= 2 then
            t:SetHeight(2)
        else
            t:SetWidth(2)
        end
    end
    row.glint = {}
    for i = 1, 2 do
        row.glint[i] = row:CreateTexture(nil, "OVERLAY", nil, 2)
        row.glint[i]:SetBlendMode("ADD")
        row.glint[i]:Hide()
    end
    row.outline = RollFX.NewEdge(row) -- the winner's row in the item's color (uncommon and up)
    row.numPop = MakePop(row.box, 1.55, 0.3, true, "RIGHT")
    row.from = Text(row, ns.SIZE.small, true) -- the tied number, left of the extra roll ("55 »")
    row.from:SetPoint("RIGHT", row.num, "LEFT", -3, 0)
    row.tie = Text(row, ns.SIZE.tiny, true)   -- the TIE badge after the name
    row.tie:SetTextColor(ns.RGB("near"))
    row.painted = ns.Brush.On()
    row.wide = row.painted and not parent -- a settings picture keeps its own width
    if row.painted then
        ns.Brush.Row(row, METER_H + 4)
    end
    return row
end

local function MakeBoardRow()
    local row = CreateFrame("Frame", nil, win.boardPane)
    row:SetSize(INNER, BOARD_ROW_H - 2)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.lit = row:CreateTexture(nil, "BACKGROUND", nil, 1) -- the same faint top hairline as the roll rows
    row.lit:SetPoint("TOPLEFT")
    row.lit:SetPoint("TOPRIGHT")
    row.lit:SetHeight(1)
    row.lit:SetColorTexture(1, 1, 1, 0.05)
    row.edge = row:CreateTexture(nil, "ARTWORK")
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT")
    row.edge:SetPoint("BOTTOMLEFT")
    -- the player's haul against the biggest one, in class color
    row.track = row:CreateTexture(nil, "BORDER")
    row.track:SetPoint("BOTTOMLEFT")
    row.track:SetPoint("BOTTOMRIGHT")
    row.track:SetHeight(2)
    row.track:SetColorTexture(1, 1, 1, 0.07)
    row.share = row:CreateTexture(nil, "BORDER", nil, 1)
    row.share:SetPoint("BOTTOMLEFT")
    row.share:SetHeight(2)
    row.cls = row:CreateTexture(nil, "ARTWORK")
    row.cls:SetPoint("CENTER", row, "LEFT", 15, 0)
    row.crown = row:CreateTexture(nil, "ARTWORK") -- the top looter, in place of the class icon as in the summary
    row.crown:SetSize(18, 18)
    row.crown:SetPoint("CENTER", row.cls, "CENTER", 0, 1)
    TrySetFile(row.crown, "Interface\\GroupFrame\\UI-Group-LeaderIcon")
    MakeName(row, 30, 5)
    row.more = Text(row, ns.SIZE.small)
    row.valueBg = row:CreateTexture(nil, "ARTWORK", nil, -1) -- a dark plate keeps the sum readable
    row.valueBg:SetColorTexture(0, 0, 0, 0.35)
    row.value = Text(row, 12)
    row.value:SetPoint("RIGHT", -6, 0)
    row.value:SetJustifyH("RIGHT")
    row.valueBg:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.painted = ns.Brush.On()
    if row.painted then
        ns.Brush.BoardRow(row, 5)
    end
    return row
end

local function TileEnter(self)
    ns.ItemButtonEnter(self)
    local res = self.res
    if res and GameTooltip then
        local st = res.kind and KIND_RGB[res.kind]
        GameTooltip:AddLine(ClassText(ns.DisplayName(res.full), res.class) .. (res.roll and ("  " .. res.roll) or ""),
            st and st[1] or 1, st and st[2] or 1, st and st[3] or 1)
        GameTooltip:Show()
    end
end

local function MakeTile()
    local b = CreateFrame("Button", nil, win.boardPane)
    b:SetSize(TILE, TILE)
    MakeSlot(b, TILE)
    b.numBg = b:CreateTexture(nil, "OVERLAY", nil, 1) -- a dark strip keeps the roll readable on any icon
    b.numBg:SetPoint("BOTTOMLEFT", 2, 2)
    b.numBg:SetPoint("BOTTOMRIGHT", -2, 2)
    b.numBg:SetHeight(11)
    b.numBg:SetColorTexture(0, 0, 0, 0.72)
    b.num = Text(b, 11, true)
    b.num:SetPoint("BOTTOM", b, "BOTTOM", 0, 1)
    -- the last thing somebody won: a gold frame that stays, a pop and a flash when it arrives
    b.newEdge = RollFX.NewEdge(b)
    for i, t in ipairs(b.newEdge) do
        if i <= 2 then
            t:SetHeight(2)
        else
            t:SetWidth(2)
        end
    end
    b.flash = b:CreateTexture(nil, "OVERLAY", nil, 6)
    b.flash:SetPoint("TOPLEFT", -4, 4)
    b.flash:SetPoint("BOTTOMRIGHT", 4, -4)
    b.flash:SetColorTexture(1, 0.82, 0.3, 1)
    b.flash:SetBlendMode("ADD")
    b.flashAnim = MakeFlash(b.flash, 0.8, 0.9)
    b.pop = MakePop(b, 1.7, 0.4, true)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.18)
    b:SetScript("OnEnter", TileEnter)
    b:SetScript("OnLeave", ns.ItemButtonLeave)
    b:SetScript("OnClick", ns.ItemButtonClick)
    return b
end

-- ===== position =====
-- (saved offsets are in the units of the window's own scale, without the shared Monra one)
local function StorePos(point, relPoint, x, y)
    if ns.db and type(point) == "string" and type(x) == "number" and type(y) == "number" then
        if MonraScale and win then x, y = MonraScale.ToSaved(win, x, y) end
        ns.db.rollWinPos = { point = point, relPoint = type(relPoint) == "string" and relPoint or point, x = x, y = y }
    end
end

local function Place(f)
    if f.moverOwned then
        return -- a UI addon's mover (ElvUI, TukUI, SpartanUI) keeps the anchor and the saved position
    end
    f:ClearAllPoints()
    local p = ns.db and ns.db.rollWinPos
    if type(p) == "table" and type(p.point) == "string" and type(p.relPoint) == "string"
        and type(p.x) == "number" and type(p.y) == "number" then
        local x, y = p.x, p.y
        if MonraScale then x, y = MonraScale.FromSaved(f, x, y) end
        if pcall(f.SetPoint, f, p.point, UIParent, p.relPoint, x, y) then
            return
        end
        f:ClearAllPoints()
    end
    -- not placed yet: right above the chat window (below it when the chat sits high on the screen), so it grows
    -- away from the chat. Anchored to the chat frame itself, so it follows a chat that is moved.
    local chat = DEFAULT_CHAT_FRAME
    local top, screen = chat and chat:GetTop(), UIParent:GetTop()
    if type(top) == "number" and type(screen) == "number" then
        local placed
        if top + 220 < screen then
            placed = pcall(f.SetPoint, f, "BOTTOMLEFT", chat, "TOPLEFT", -4, CHAT_GAP_ABOVE)
        else
            placed = pcall(f.SetPoint, f, "TOPLEFT", chat, "BOTTOMLEFT", -4, CHAT_GAP_BELOW)
        end
        if placed then
            return
        end
        f:ClearAllPoints()
    end
    f:SetPoint("CENTER", UIParent, "CENTER", 380, 160)
end

-- Remembers where the window is now, in screen coordinates. In the upper half of the screen it is anchored by its
-- top edge (it grows downwards), in the lower half by its bottom edge (it grows upwards, like above the chat).
local function SaveCurrentPos()
    if not win or win.moverOwned then
        return
    end
    local l, b, t = win:GetLeft(), win:GetBottom(), win:GetTop()
    local screen = UIParent:GetTop()
    if not (l and b and t and screen) then
        return
    end
    local k = UIParent:GetEffectiveScale() / win:GetEffectiveScale() -- UIParent units -> window units
    if (b + t) / 2 > screen * k / 2 then
        StorePos("TOPLEFT", "BOTTOMLEFT", l, t)
    else
        StorePos("BOTTOMLEFT", "BOTTOMLEFT", l, b)
    end
    Place(win)
end

local function ApplyWidth(w)
    W = math.max(MIN_W, math.min(MAX_W, math.floor(w + 0.5)))
    INNER = W - 2 * PAD
    if not win then
        return
    end
    win:SetWidth(W)
    local rp, bp = win.rollPane, win.boardPane
    rp.name:SetWidth(INNER - ICON - 8 - 44)
    rp.details:SetWidth(INNER - ICON - 8 - 50)
    rp.status:SetWidth(INNER - 12)
    rp.win:SetWidth(INNER - 12)
    rp.qglow:SetWidth(W - (rp.nameStroke and 2 * EDGE or 4))
    rp.timerBg:SetWidth(INNER)
    rp.strip:SetWidth(INNER)
    rp.selfSep:SetWidth(INNER)
    bp.line:SetWidth(INNER)
    bp.hint:SetWidth(INNER - 8)
end

-- Not resized yet: as wide as the chat window it sits on.
local function DefaultWidth()
    local chat = DEFAULT_CHAT_FRAME
    local w = chat and chat:GetWidth()
    if type(w) == "number" and w > 0 then
        return w + 8
    end
    return DEFAULT_W
end

local function ClearPos()
    if ns.db then
        ns.db.rollWinPos, ns.db.rollWinWidth = nil, nil
    end
    if win then
        ApplyWidth(DefaultWidth())
        Place(win)
    end
end

-- ===== the window =====
local function ShowWindow()
    if not win then
        return
    end
    win.hiding = false
    hideToken = hideToken + 1 -- cancels a fade-out that is still running
    if win.fadeOut then
        win.fadeOut:Stop()
    end
    win:SetAlpha(1)
    if not win:IsShown() then
        win:Show()
        Play(win.fadeIn)
    end
end

local function HideWindow(fade)
    if not win or not win:IsShown() then
        if win then
            win.hiding = false
        end
        return
    end
    hideToken = hideToken + 1
    local token = hideToken
    if fade and win.fadeOut then
        win.hiding = true
        Play(win.fadeOut)
        After(0.3, function()
            if token == hideToken then
                win.hiding = false
                win:Hide()
            end
        end)
    else
        win.hiding = false
        win:Hide()
    end
end

local function SetMode(m)
    if win and ns.Brush then
        ns.Brush.SeeThrough(win, m == "board")
    end
    if mode == m then
        return
    end
    mode = m
    win.rollPane:SetShown(m == "roll")
    win.boardPane:SetShown(m == "board")
    if m ~= "roll" then
        RW.HideQueue()
    end
    Play(m == "roll" and win.rollPane.fadeIn or win.boardPane.fadeIn)
end

-- the header's wash of the item's quality: flat, or under the painted look fading to the right
local function PaintWash(rp, look, alpha)
    if rp.nameStroke then
        ns.Brush.Wash(rp.qglow, look.r, look.g, look.b, math.min(1, alpha * 1.7))
    else
        rp.qglow:SetColorTexture(look.r, look.g, look.b, alpha)
    end
end

local function BuildRollPane(rp)
    if rp.SetClipsChildren then
        rp:SetClipsChildren(true)
    end
    -- a wash of the item's quality color behind the header (it breathes for epic and better items)
    rp.qglow = rp:CreateTexture(nil, "BACKGROUND", nil, 2)
    rp.qglow:SetPoint("TOPLEFT", 2, -2)
    rp.qglow:SetHeight(ROLL_HEAD - 10)
    rp.item = CreateFrame("Button", nil, rp)
    rp.item:SetSize(ICON, ICON)
    rp.item:SetPoint("TOPLEFT", PAD, -PAD)
    MakeSlot(rp.item, ICON)
    rp.itemPop = MakePop(rp.item, 0.86, 0.22, true)
    rp.item:SetScript("OnEnter", ns.ItemButtonEnter)
    rp.item:SetScript("OnLeave", ns.ItemButtonLeave)
    rp.item:SetScript("OnClick", ns.ItemButtonClick)
    rp.burst = rp:CreateTexture(nil, "ARTWORK")
    rp.burst:SetSize(ICON * 1.6, ICON * 1.6)
    rp.burst:SetPoint("CENTER", rp.item, "CENTER")
    if TrySetFile(rp.burst, ART.glow) then
        rp.burst:SetBlendMode("ADD")
        rp.burstAnim = MakeFlash(rp.burst, 1, 0.9, 0.6, 1.2) -- stays around the icon, never over the window
    else
        rp.burst:Hide()
    end
    -- rare and up: the icon glows softly in its quality color; legendary: slow rays behind it after the win
    rp.iconGlow = rp:CreateTexture(nil, "ARTWORK", nil, -1)
    rp.iconGlow:SetSize(ICON * 1.9, ICON * 1.9)
    rp.iconGlow:SetPoint("CENTER", rp.item, "CENTER")
    rp.iconGlow.ok = TrySetFile(rp.iconGlow, ART.glow)
    if rp.iconGlow.ok then
        rp.iconGlow:SetBlendMode("ADD")
    end
    rp.iconGlow:Hide()
    rp.rays = RollFX.NewRays(rp, rp.item, ICON * 2.2)
    rp.name = Text(rp, ns.SIZE.label, true) -- outlined: a blue or purple name stays readable on the header
    rp.name:SetPoint("TOPLEFT", rp.item, "TOPRIGHT", 8, -1)
    rp.name:SetJustifyH("LEFT")
    rp.details = Text(rp, ns.SIZE.small)
    rp.details:SetPoint("TOPLEFT", rp.name, "BOTTOMLEFT", 0, -3)
    rp.details:SetJustifyH("LEFT")
    -- the state of the roll sits on its own caption strip under the item, so the item and the state read apart
    rp.strip = rp:CreateTexture(nil, "BACKGROUND", nil, 3)
    rp.strip:SetPoint("TOPLEFT", PAD, -(PAD + ICON + 3))
    rp.strip:SetSize(INNER, STRIP_H)
    rp.strip:SetColorTexture(0, 0, 0, 0.28)
    rp.status = Text(rp, 12)
    rp.status:SetPoint("CENTER", rp.strip, "CENTER", 0, 0)
    rp.status:SetJustifyH("CENTER")
    rp.win = Text(rp, 13, true) -- the winner announcement: larger, pops in once
    rp.win:SetPoint("CENTER", rp.strip, "CENTER", 0, 0)
    rp.win:SetJustifyH("CENTER")
    rp.win:Hide()
    rp.winPop = MakePop(rp.win, 1.3, 0.28, true, "CENTER")
    rp.queue = Text(rp, ns.SIZE.small)
    rp.queue:SetPoint("TOPRIGHT", rp, "TOPRIGHT", -28, -11)
    rp.more = Text(rp, ns.SIZE.small) -- "+N" under the last row when a big raid has more players than fit on the screen
    rp.more:SetPoint("BOTTOMLEFT", rp, "BOTTOMLEFT", PAD + 2, 4)
    rp.selfSep = rp:CreateTexture(nil, "ARTWORK")
    rp.selfSep:SetHeight(1)
    rp.selfSep:SetWidth(INNER)
    rp.selfSep:Hide()
    -- Master Loot: the item is up for /roll; a click on the dice rolls in the range the group uses
    rp.dice = CreateFrame("Button", nil, rp)
    rp.dice:SetSize(22, 22)
    rp.dice:SetPoint("RIGHT", rp.strip, "RIGHT", -2, 0)
    rp.dice:SetFrameLevel(rp:GetFrameLevel() + 5)
    rp.dice.tex = rp.dice:CreateTexture(nil, "ARTWORK")
    rp.dice.tex:SetAllPoints()
    TrySetFile(rp.dice.tex, KIND_TEXTURE.need)
    local diceHl = rp.dice:CreateTexture(nil, "HIGHLIGHT")
    diceHl:SetAllPoints()
    if TrySetFile(diceHl, KIND_TEXTURE.need) then
        diceHl:SetBlendMode("ADD")
        diceHl:SetAlpha(0.5)
    end
    rp.dicePop = MakePop(rp.dice, 1.6, 0.3)
    rp.dice:SetScript("OnClick", function(self)
        local d = RW.current
        if d and RW.RollForMaster then
            RW.RollForMaster(d)
            self:Hide()
        end
    end)
    rp.dice:SetScript("OnEnter", function(self)
        local d = RW.current
        if GameTooltip and d then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L("ml_dice_tip", d.rollLow or 1, d.rollHigh or 100))
            GameTooltip:Show()
        end
    end)
    rp.dice:SetScript("OnLeave", ns.ItemButtonLeave)
    rp.dice:Hide()
    rp.value = Text(rp, ns.SIZE.small) -- the auction house value, when a price addon knows the item
    rp.value:SetPoint("TOPRIGHT", rp, "TOPRIGHT", -10, -26)
    rp.value:SetJustifyH("RIGHT")
    rp.timerBg = rp:CreateTexture(nil, "ARTWORK")
    rp.timerBg:SetPoint("TOPLEFT", PAD, -(ROLL_HEAD - 7))
    rp.timerBg:SetSize(INNER, 3)
    rp.timerBg:SetColorTexture(1, 1, 1, 0.07)
    rp.timer = rp:CreateTexture(nil, "ARTWORK", nil, 1)
    rp.timer:SetPoint("LEFT", rp.timerBg, "LEFT")
    rp.timer:SetSize(INNER, 3)
    rp.timer:SetColorTexture(1, 1, 1, 1)
    rp.timerSpark = rp:CreateTexture(nil, "OVERLAY")
    rp.timerSpark:SetSize(12, 14)
    rp.timerSpark:SetPoint("CENTER", rp.timer, "RIGHT")
    if TrySetFile(rp.timerSpark, TIMER_SPARK) then
        rp.timerSpark:SetBlendMode("ADD")
    else
        rp.timerSpark:SetColorTexture(1, 1, 1, 0.8)
        rp.timerSpark:SetSize(2, 5)
    end
    -- a thin line in the item's quality color along the window's top, bright in the middle, fading to the corners
    rp.topL = rp:CreateTexture(nil, "ARTWORK", nil, 2)
    rp.topL:SetPoint("TOPLEFT", 3, -3)
    rp.topL:SetPoint("TOPRIGHT", rp, "TOP", 0, -3)
    rp.topL:SetHeight(2)
    rp.topR = rp:CreateTexture(nil, "ARTWORK", nil, 2)
    rp.topR:SetPoint("TOPLEFT", rp, "TOP", 0, -3)
    rp.topR:SetPoint("TOPRIGHT", -3, -3)
    rp.topR:SetHeight(2)
    if ns.Brush.On() then -- a stroke under the item's name and one under the state, in place of the plates
        rp.qglow:SetPoint("TOPLEFT", EDGE, -EDGE)
        rp.nameStroke = ns.Brush.Stroke(rp, "BACKGROUND", 4)
        rp.statusStroke = ns.Brush.Stroke(rp, "BACKGROUND", 4)
        rp.strip:SetColorTexture(0, 0, 0, 0)
        rp.topL:SetAlpha(0) -- a straight line has no place on a torn edge
        rp.topR:SetAlpha(0)
    end
    rp.fadeIn = NewAnim(rp)
    if rp.fadeIn then
        local a = AddAnim(rp.fadeIn, "Alpha", 0.18)
        if a then
            a:SetFromAlpha(0.7)
            a:SetToAlpha(1)
        end
    end
end

-- The grip at the lower right corner drags the width (the height always follows the content).
local function BuildGrip(f)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(11, 11)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 10)
    local tex = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
    pcall(grip.SetNormalTexture, grip, tex .. "Up")
    pcall(grip.SetHighlightTexture, grip, tex .. "Highlight")
    pcall(grip.SetPushedTexture, grip, tex .. "Down")
    grip:SetAlpha(0) -- shows only while the mouse is on the window
    grip:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Monra - Who Won That")
            GameTooltip:AddLine(L("rw_tip"), 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", function(self)
        ns.ItemButtonLeave()
        self:SetAlpha(f:IsMouseOver() and 0.6 or 0)
    end)
    grip:SetScript("OnMouseDown", function(self)
        if not GetCursorPosition then
            return
        end
        SaveCurrentPos() -- anchored by the left edge now, so the width grows to the right
        self.startX, self.startW = GetCursorPosition() / f:GetEffectiveScale(), W
        self:SetScript("OnUpdate", function()
            local x = GetCursorPosition() / f:GetEffectiveScale()
            local before = W
            ApplyWidth(self.startW + x - self.startX)
            if W ~= before then
                if mode == "roll" then
                    RenderRoll()
                elseif mode == "board" then
                    RenderBoard()
                end
            end
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        if ns.db then
            ns.db.rollWinWidth = W
        end
        SaveCurrentPos()
    end)
    return grip
end

local function BuildBoardPane(bp)
    local function Head(size, y)
        local fs = Text(bp, size)
        fs:SetPoint("TOPLEFT", 28, y) -- the same margin on both sides (the close button's): truly centered
        fs:SetPoint("TOPRIGHT", -28, y)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then
            fs:SetWordWrap(false)
        end
        return fs
    end
    bp.title = Head(14, -8)
    bp.sub = Head(ns.SIZE.small, -26)
    bp.line = bp:CreateTexture(nil, "ARTWORK")
    bp.line:SetPoint("TOPLEFT", PAD, -(BOARD_HEAD - 4))
    bp.line:SetSize(INNER, 1)
    bp.hint = Text(bp, ns.SIZE.small)
    bp.hint:SetJustifyH("CENTER")
    bp.hint:SetWidth(INNER - 8)
    if ns.Brush.On() then
        bp.titleStroke = ns.Brush.Stroke(bp, "BACKGROUND", 4)
        bp.line:SetAlpha(0) -- the rule under the head is a stroke too
        local rule = ns.Brush.Stroke(bp, "ARTWORK", 0, 0.82, 0.62, 0.28, 0.75)
        rule:SetPoint("TOPLEFT", PAD, -(BOARD_HEAD - 6))
        rule:SetSize(INNER, 4)
        rule:Show()
        bp.rule = rule
    end
    bp.fadeIn = MakePop(bp, 1, 0.2)
end

local function SaveDraggedPos(self)
    self:StopMovingOrSizing()
    SaveCurrentPos()
end

local function Restyle()
    if not win then
        return
    end
    if win.themeKind ~= Theme.Kind() then
        if win.SetBackdrop then
            pcall(win.SetBackdrop, win, nil)
        end
        win.themeKind = Theme.Panel(win)
    end
    for _, f in ipairs(fonts) do
        Theme.SetFont(f[1], f[2], f[3])
    end
    win.rollPane.headerOf = nil -- new colors, or item data that has just arrived
    if mode == "roll" then
        RenderRoll()
    elseif mode == "board" then
        RenderBoard()
    end
end

local function BuildWindow()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local ok, f = pcall(CreateFrame, "Frame", WINDOW_NAME, UIParent, template)
    if not ok or not f then
        f = CreateFrame("Frame", WINDOW_NAME, UIParent)
    end
    win = f
    f:SetSize(W, 120)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not self.moverOwned then
            self:SetMovable(true) -- LibEditMode sets movable=false when unselected
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", SaveDraggedPos)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            RW.OnClose()
        end
    end)
    -- no tooltip on the window itself (it would cover the game on every pass); the grip carries the hint
    f:SetScript("OnEnter", function(self)
        if self.grip then
            self.grip:SetAlpha(0.6)
        end
    end)
    f:SetScript("OnLeave", function(self)
        if self.grip and not self:IsMouseOver() then
            self.grip:SetAlpha(0)
        end
    end)
    f.themeKind = Theme.Panel(f)
    if ns.Brush.On() then
        for _, region in ipairs({ f:GetRegions() }) do
            region:SetAlpha(0) -- the flat panel under the canvas
        end
        ns.Brush.Window(f)
    end

    f.rollPane = CreateFrame("Frame", nil, f)
    f.rollPane:SetAllPoints()
    f.boardPane = CreateFrame("Frame", nil, f)
    f.boardPane:SetAllPoints()
    BuildRollPane(f.rollPane)
    BuildBoardPane(f.boardPane)
    f.hundred, f.one = Rarity.NewBanner(false), Rarity.NewBanner(true)
    f.edge = RollFX.NewEdge(f)
    f.rollPane:Hide()
    f.boardPane:Hide()

    f.close = Theme.CloseButton(f)
    f.close:SetPoint("TOPRIGHT", -3, -3)
    f.close:SetFrameLevel(f:GetFrameLevel() + 10)
    f.close:SetScript("OnClick", function() RW.OnClose() end)
    f.grip = BuildGrip(f)
    ApplyWidth(type(ns.db and ns.db.rollWinWidth) == "number" and ns.db.rollWinWidth or DefaultWidth())

    f.fadeIn = MakePop(f, 1, 0.25)
    f.fadeOut = MakeFlash(f, 1, 0.25)
    if f.fadeOut and f.fadeOut.SetToFinalAlpha then
        f.fadeOut:SetToFinalAlpha(true) -- stays invisible until it is hidden (ShowWindow restores the alpha)
    end
    f:SetAlpha(1) -- MakeFlash rests its region at 0; the window itself must stay visible
    rollRows, boardRows, tiles = Pool(MakeRollRow), Pool(MakeBoardRow), Pool(MakeTile)
    f:Hide()
    Place(f)
    if MonraScale then
        MonraScale.Register(f, {
            fit = true,
            place = function() Place(f) end,
            after = function() ns.SnapPixelLines() end,
        })
    end
    Theme.OnRestyle(Restyle)
    if ns.PadBeside then ns.PadBeside(f, function() RW.OnClose() end) end
    return f
end

-- Right after login the client has not loaded most items yet: once their data arrives, draw the window again so
-- the item type, slot and level show up. Several items often arrive together, so one redraw covers them all.
local function OnItemInfo(_, _, itemID)
    if not PlainNumber(itemID) or not itemWait.ids[itemID] then
        return -- any item the client loads (bags, tooltips, other addons) fires this: only ours matter
    end
    itemWait.ids[itemID] = nil
    if itemWait.pending or not (win and win:IsShown()) then
        return
    end
    itemWait.pending = true
    C_Timer.After(0.1, function()
        itemWait.pending = false
        if win and win:IsShown() then
            Restyle()
        end
    end)
end

local function EnsureWindow()
    if win or buildFailed then
        return win
    end
    local ok, err = pcall(BuildWindow)
    if not ok then
        buildFailed = true
        win = nil
        if geterrorhandler then
            geterrorhandler()(err)
        end
    elseif win.RegisterEvent and pcall(win.RegisterEvent, win, "GET_ITEM_INFO_RECEIVED") then
        win:SetScript("OnEvent", OnItemInfo)
    end
    return win
end

-- ===== roll mode rendering =====
-- `top`: the highest number of the roll's range (100, or e.g. 10 for a "/roll 10" under Master Loot)
local function Span(row)
    return row.wide and W - 2 * EDGE or INNER
end

local function FillWidth(row, roll, top)
    top = (top and top > 0) and top or 100
    return math.max(1, Span(row) * math.min(roll, top) / top)
end

-- A bar in a deep shade of the player's class color: the name on top is drawn in the full class color, so it
-- always stands out against its own bar. The winner's bar is a little brighter.
local function BarColor(p)
    local c = ClassColor(p.class)
    if c and type(c.r) == "number" then
        return c.r, c.g, c.b
    end
    local k = KIND_RGB[p.st.kind]
    return k[1], k[2], k[3]
end

local function PaintFill(row, p, width, winner)
    local r, g, b = BarColor(p)
    local s = winner and 1 or 0.78
    local w = math.max(1, math.min(Span(row), width))
    ns.Brush.Plate(row.fill, r * s, g * s, b * s, 1, row.painted) -- a painted bar is a stroke, with no edge
    row.fill:SetWidth(w)
    row.fill:Show()
    row.cap:SetColorTexture(r, g, b, winner and 1 or 0.8)
    row.cap:SetShown(not row.painted)
end

local function HideFill(row)
    row.fill:Hide()
    row.cap:Hide()
end

local function PlaceRow(row)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", win.rollPane, "TOPLEFT", (row.wide and EDGE or PAD) + (row.dx or 0), -row.y)
end

-- ===== class effects: each of WoW Forever's classes lands its bar in its own way =====
-- a soft band of light clipped cleanly to [0, maxW] so nothing leaks outside the bar or row
local function ClippedBand(row, x, width, r, g, b, a, hard, maxW)
    local limit = maxW or INNER
    local left = math.max(0, x)
    local right = math.min(limit, x + width)
    if right - left < 1 then
        row.fx:Hide()
        return
    end
    row.fx:ClearAllPoints() -- the light plays on the meter and just above it, not over the player's name
    row.fx:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", left, 0)
    row.fx:SetHeight(FX_H)
    row.fx:SetWidth(right - left)
    if hard then
        row.fx:SetColorTexture(r, g, b, a)
    else
        Gradient(row.fx, "HORIZONTAL", r, g, b, 0, r, g, b, a)
    end
    row.fx:Show()
end

-- Each effect gets the progress t (0 to 1), the bar's current width w and the class color, draws its light and
-- returns the bar width for this frame (some classes bend the bar itself).
local FX = {}
function FX.WARRIOR(row, t, w, r, g, b) -- slam: the bar overshoots, the row shakes, a hard flash
    row.dx = math.sin(t * 36) * 2.5 * (1 - t) ^ 2
    ClippedBand(row, 0, w, r, g, b, 0.5 * (1 - t) ^ 3, true, INNER)
    return math.min(INNER, w * (1 + 0.08 * math.sin(t * math.pi * 2.5) * (1 - t)))
end
function FX.ROGUE(row, t, w, r, g, b) -- two quick dashes run along the bar
    local phase = (t * 2) % 1
    ClippedBand(row, phase * (w + 34) - 34, 34, math.min(1, r + 0.4), math.min(1, g + 0.4), math.min(1, b + 0.4),
        0.8 * (1 - t), false, w)
    return w
end
function FX.HUNTER(row, t, w, r, g, b) -- an arrow flies to the end of the bar and hits
    if t < 0.52 then
        ClippedBand(row, (w + 36) * (t / 0.52) - 36, 36, 1, 1, 0.85, 0.85, false, w)
    else
        ClippedBand(row, math.max(0, w - 18), 18, r, g, b, 0.85 * (1 - (t - 0.52) / 0.48), true, w)
    end
    return w
end
function FX.MAGE(row, t, w) -- a frosty shimmer drifts across
    ClippedBand(row, t * (w + 60) - 60, 60, 0.65, 0.9, 1, 0.6 * math.sin(math.pi * t), false, w)
    return w
end
function FX.PRIEST(row, t, w) -- the whole bar glows with holy light
    ClippedBand(row, 0, w, 1, 0.97, 0.85, 0.45 * math.sin(math.pi * t), true, w)
    return w
end
function FX.PALADIN(row, t, w) -- golden radiance spreads from the left
    ClippedBand(row, 0, w * math.min(1, t * 1.5), 1, 0.82, 0.35, 0.55 * (1 - t), false, w)
    return w
end
function FX.DRUID(row, t, w, r, g, b) -- the bar surges organically with a gentle sway
    ClippedBand(row, 0, w, r * 0.6, g, b * 0.6, 0.32 * (1 - t), true, INNER)
    return math.min(INNER, w * (1 + 0.1 * math.sin(t * 12) * (1 - t)))
end
function FX.SHAMAN(row, t, w) -- two electric surges race across the bar
    local phase = (t * 2) % 1
    ClippedBand(row, phase * (w + 40) - 40, 40, 0.55, 0.85, 1, 0.85 * (1 - t * 0.6), false, w)
    return w
end
function FX.WARLOCK(row, t, w) -- creeping fel fire wave
    local wave = 0.25 + 0.22 * math.sin(t * 14) * math.cos(t * 8)
    ClippedBand(row, 0, w, 0.45, 1, 0.3, wave * (1 - t * 0.5), true, w)
    return w
end
local function DefaultFX(row, t, w, r, g, b) -- an unknown class: a sweep in its own color
    ClippedBand(row, t * (w + 50) - 50, 50, r, g, b, 0.7 * math.sin(math.pi * t), false, w)
    return w
end

-- One frame of a landed bar's effect; false once it is over (the bar is then left as PaintRollRow drew it).
local function ClassFX(row, p, now, winner)
    local t = (now - row.fxStart) / FX_TIME
    local targetW = FillWidth(row, p.roll, p.rollTop)
    if t >= 1 then
        row.fxStart = nil
        row.fillFrom = nil
        row.fillW = targetW
        row.fx:Hide()
        row.dx = 0
        PlaceRow(row)
        PaintFill(row, p, targetW, winner)
        return false
    end
    local settleK = math.min(1, (now - row.fxStart) / 0.22)
    local ease = 1 - (1 - settleK) ^ 3
    local w = (row.fillFrom or targetW) + (targetW - (row.fillFrom or targetW)) * ease
    local r, g, b = BarColor(p)
    local fx = (type(p.class) == "string" and FX[p.class]) or DefaultFX
    PaintFill(row, p, fx(row, t, w, r, g, b), winner)
    if row.dx and row.dx ~= 0 then
        PlaceRow(row)
    end
    return true
end

local function Me(d)
    for _, p in ipairs(d.list) do
        if p.isSelf then
            return p
        end
    end
    return nil
end

-- " · You lead!" / " · You: #2 of 4" while the numbers land (only once your own number is in)
local function MyPosition(d)
    local me = Me(d)
    if not (me and me.shown and RW.Rolls(me)) then
        return ""
    end
    local pos, total = 1, 0
    for _, p in ipairs(d.list) do
        if p.shown and RW.Rolls(p) then
            total = total + 1
            if p ~= me and RW.Better(p, me) then
                pos = pos + 1
            end
        end
    end
    if total < 2 then
        return ""
    end
    if pos == 1 then
        local r, g, b = Theme.Accent()
        return MUTED .. ns.SUMMARY_DOT .. "|r" .. Hex(r, g, b) .. L("rw_you_lead") .. "|r"
    end
    return MUTED .. ns.SUMMARY_DOT .. L("rw_you_pos", pos, total) .. "|r"
end

-- " Missed by 2" when you lost to a roll of the same kind by a hair
local function MissedBy(d)
    local me, w = Me(d), d.winner
    if not (me and w and me ~= w and RW.Rolls(me) and RW.Rolls(w) and me.st.rank == w.st.rank) then
        return ""
    end
    if me.tieRolls and w.tieRolls and me.roll == w.roll then
        return "  " .. ns.CODES.bad .. L("rw_tie_lost") .. "|r"
    end
    local diff = w.roll - me.roll
    if diff > MISSED_BY then
        return ""
    end
    return "  " .. ns.CODES.bad .. L("rw_missed", diff) .. "|r"
end

local function StatusText(d)
    if d.master and not d.done then -- put up by the master looter: the group types /roll
        local rolled = 0
        for _, p in ipairs(d.list) do
            if p.roll then
                rolled = rolled + 1
            end
        end
        return ns.CODES.caution .. L("rw_ml_roll", rolled) .. "|r"
    end
    if d.master and d.celebrated then -- handed out by the master looter
        local w = d.winner
        if w and w.isSelf then
            local r, g, b = Theme.Accent()
            return Hex(r, g, b) .. L("rw_ml_you") .. "|r"
        end
        return L("rw_ml_to", w and ClassText(ns.DisplayName(w.full), w.class) or "?")
    end
    if d.celebrated then
        if d.allPassed or not d.winner then
            return MUTED .. L("rw_all_passed") .. "|r"
        end
        local text = L("rw_wins", ClassText(ns.DisplayName(d.winner.full), d.winner.class))
        if d.winner.isSelf then
            local r, g, b = Theme.Accent()
            text = Hex(r, g, b) .. L("rw_you_won") .. "|r"
        end
        local missed = MissedBy(d)
        if missed ~= "" then
            return text .. missed
        end
        if d.photoFinish then
            text = text .. "  " .. ns.CODES.near .. L("rw_close") .. "|r"
        end
        return text
    end
    local chosen, here = 0, 0
    for _, p in ipairs(d.list) do
        if p.st then
            chosen = chosen + 1
        end
        if not p.away then
            here = here + 1
        end
    end
    if not d.done and chosen < here then
        return MUTED .. L("rw_choosing", chosen, here) .. "|r"
    end
    if RW.TiePending(d) then
        return ns.CODES.near .. L("rw_tie_roll") .. "|r"
    end
    return ns.CODES.text .. L("rw_rolling") .. "|r " .. MyPosition(d)
end

-- The item's value in the header, on the details line's right end; `frac` < 1 while it counts up after the win.
-- When the details leave little room, the copper and then the silver are left out.
function Rarity.SetValue(rp, look, frac)
    if not look.price then
        rp.value:SetText("")
        return
    end
    local color = look.band >= 1 and ns.CODES.value or MUTED
    local room = INNER - ICON - 8 - (rp.details:GetStringWidth() or 0) - 12
    ns.FitMoney(rp.value, math.floor(look.price * frac / 100) * 100, room, function(text)
        return color .. text .. "|r"
    end)
end

-- the drum turns unless the player switched it off (a settings picture forces it either way)
local function Reel(row, from, duration, delay, bounce)
    local on = row.reels
    if on == nil then
        on = ns.db.rollReels ~= false
    end
    if on then
        RollFX.RollDrum(row, from, duration, delay, bounce)
    else
        RollFX.StopDrum(row)
    end
end

-- ===== the row of a player who rolled 100 (gold) or 1 (ash) =====
-- `wave` 0..1 breathes the wash and the frame. Redrawn, not animated: an alpha animation turns a gradient white.
function Rarity.PaintGold(row, wave)
    Gradient(row.goldWash, "HORIZONTAL", 1, 0.55, 0, 0.14 + 0.14 * wave, 1, 0.76, 0.1, 0.4 + 0.25 * wave)
    RollFX.ShowEdge(row.goldEdge, true, 1, 0.8, 0.2, 0.7 + 0.3 * wave)
end

-- `fate`: "gold" (a roll of 100), "ash" (a roll of 1) or nil for an ordinary row.
function Rarity.Fate(row, fate)
    if row.fate ~= fate then
        row.fate = fate
        row.goldOn, row.ashOn, row.goldAt = fate == "gold", fate == "ash", nil
        row.goldWash:SetShown(fate ~= nil)
        row.glint[1]:Hide()
        row.glint[2]:Hide()
        if fate == "gold" then
            row.goldAt = GetTime()
            Rarity.PaintGold(row, 1)
            Play(row.numPop)
        elseif fate == "ash" then -- cold and still: nothing to celebrate
            Gradient(row.goldWash, "HORIZONTAL", 0.3, 0.3, 0.34, 0.5, 0.35, 0.05, 0.05, 0.45)
            RollFX.ShowEdge(row.goldEdge, true, 0.6, 0.12, 0.1, 0.85)
        else
            RollFX.ShowEdge(row.goldEdge, false)
        end
    end
    for _, icon in ipairs({ row.cls, row.choice }) do
        if icon.SetDesaturated then
            icon:SetDesaturated(fate == "ash")
        end
    end
    if fate == "gold" then
        ns.Brush.Plate(row.numBg, 0.78, 0.4, 0, 0.95, row.painted)
        row.num:SetTextColor(1, 0.97, 0.75)
    elseif fate == "ash" then
        ns.Brush.Plate(row.numBg, 0.22, 0.03, 0.03, 0.95, row.painted)
        row.num:SetTextColor(1, 0.45, 0.4)
    elseif not ns.Looks.Number(row.numBg) then -- every time: a new row has no fate to change from
        ns.Brush.Plate(row.numBg, 0, 0, 0, row.painted and 0.6 or 0.35, row.painted)
    end
end

-- One frame: the gold breathes and a glint runs over the row, then it all stays lit and still.
function Rarity.StepGold(row, now)
    local since = now - row.goldAt
    local width = row:GetWidth()
    local k = (since % GOLD_BEAT) / (GOLD_BEAT * 0.65)
    local glint = since < GOLD_TIME and k < 1
    for i, t in ipairs(row.glint) do
        -- two halves of one soft band: clear, bright in the middle, clear again
        local from = (width + GOLD_BAND) * k - GOLD_BAND + (i - 1) * GOLD_BAND / 2
        local left, right = math.max(0, from), math.min(width, from + GOLD_BAND / 2)
        if glint and right - left >= 1 then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", row, "TOPLEFT", left, 0)
            t:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", left, 0)
            t:SetWidth(right - left)
            Gradient(t, "HORIZONTAL", 1, 0.9, 0.5, i == 1 and 0 or 0.6, 1, 0.9, 0.5, i == 1 and 0.6 or 0)
            t:Show()
        else
            t:Hide()
        end
    end
    if since >= GOLD_TIME then
        row.goldAt = nil
        Rarity.PaintGold(row, 0.6)
        return false
    end
    Rarity.PaintGold(row, 0.5 + 0.5 * math.cos(since * 2 * math.pi / GOLD_BEAT))
    return true
end

local function PaintRollRow(row, p, d, leader, index)
    local st = p.st
    local now = GetTime()
    -- a pass, a Greed that cannot win against a Need, or a player who is not here to roll
    local passed = p.away or (st and (st.kind == "pass" or p.out))
    local isWinner = d.celebrated and d.winner == p and not d.allPassed
    local ar, ag, ab = Theme.Accent()
    local lockAt = p.lockAt or p.revealAt
    local locking = p.revealAt ~= nil and not p.shown and now >= lockAt
    local inSuspense = d.suspenseOn and p.suspense and not p.shown and locking
    local dimmed = d.suspenseOn and d.look and d.look.tier.dim and not (p.suspense and not p.shown)
    row.restAlpha = passed and 0.72 or (dimmed and 0.7) or 1 -- dimmed rows stay readable: 0.6 left grey text under 3:1
    row:SetAlpha(row.restAlpha)
    if not inSuspense and not ns.Looks.Row(row, p.isSelf, index, ar, ag, ab) then
        if p.isSelf then
            row.bg:SetColorTexture(ar, ag, ab, 0.07)
        else
            -- a painted row stands on its ink, with no grey wash over it
            row.bg:SetColorTexture(1, 1, 1, row.painted and 0 or (index % 2 == 0 and 0.035 or 0.012))
        end
    end
    row:SetWidth(Span(row))
    local nameW = Span(row) - 132
    SetName(row, p.full, p.class, nameW)
    if isWinner then
        row.cls:Hide()
        row.crown:Show()
    else
        SetClassIcon(row.cls, p.class)
        row.crown:Hide()
    end
    -- red: ninja loot (not for the class); yellow: the class could use it, but not in the spec it plays now
    local ninja = st ~= nil and st.kind == "need" and not CanClassUse(p.class, d.item)
    local offSpec = not ninja and st ~= nil and st.kind == "need" and ns.Specs.OffSpec(p.short, p.class, d.item)
    row.ninja:SetShown(ninja or offSpec)
    row.flag = ninja and "rw_flag_ninja" or (offSpec and "rw_flag_offspec") or nil
    row.flagHit:SetShown(row.flag ~= nil)
    if ninja or offSpec then
        row.ninja:SetVertexColor(1, ninja and 1 or 0.82, ninja and 1 or 0.25)
        row.ninja:ClearAllPoints()
        row.ninja:SetPoint("LEFT", row.name, "LEFT", row.nameEnd + 4, 0)
    end
    local tied = RW.TieTied(d, p)
    row.tie:SetShown(tied)
    if tied then
        row.tie:SetText(L("rw_tie"))
        row.tie:SetTextColor(ns.RGB("near"))
        row.tie:ClearAllPoints()
        row.tie:SetPoint("LEFT", row.name, "LEFT",
            row.nameEnd + 4 + ((ninja or offSpec) and 16 or 0), 0)
    end
    -- the extra roll under way or landed: the tied number moves left of it ("55 » 87"), the choice icon makes room
    local from, tieNum = RW.TieView(p, now)
    local extra = p.shown and RW.Rolls(p) and from ~= nil
    row.from:SetShown(extra)
    row.choice:ClearAllPoints()
    if extra then
        row.from:SetText(from)
        row.from:SetTextColor(ns.RGB("muted"))
        row.choice:SetPoint("RIGHT", row.from, "LEFT", -4, 0)
    else
        row.choice:SetPoint("RIGHT", -48, 0)
    end
    local letter = st and ns.KindLetter(st.kind)
    if letter then
        local c = KIND_RGB[st.kind]
        row.letter:SetText(letter)
        row.letter:SetTextColor(c[1], c[2], c[3])
    elseif st then
        TrySetFile(row.choice, KIND_TEXTURE[st.kind])
    end
    row.letter:SetShown(letter ~= nil)
    row.choice:SetShown(st ~= nil and letter == nil)
    if st and row.shownSt ~= st then
        row.shownSt = st
        Play(letter and row.letterPop or row.choicePop)
    elseif not st then
        row.shownSt = nil
    end
    local tagColor = st and KIND_RGB[st.kind]
    row.tag:SetText(st and st.tag or (p.away and L("rw_away")) or "")
    if tagColor then
        row.tag:SetTextColor(tagColor[1], tagColor[2], tagColor[3])
    elseif p.away then
        row.tag:SetTextColor(ns.RGB("dim"))
    end
    HideFill(row)
    local hasNumber = not passed and (p.shown and RW.Rolls(p) or p.revealAt ~= nil or RW.IdleSpin(p, d))
    row.numBg:SetShown(hasNumber)
    if row.numLine then
        row.numLine:SetShown(hasNumber)
    end
    row.track:SetShown(hasNumber)
    for i, tick in ipairs(row.ticks) do
        tick:ClearAllPoints()
        tick:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", math.floor(Span(row) * i / 4), 0)
        tick:SetShown(hasNumber)
    end
    if not row.fxStart then
        row.fx:Hide()
    end
    if passed then
        row.num:SetText(p.out and "-" or "")
        row.num:SetTextColor(ns.RGB("dim"))
    elseif p.shown and RW.Rolls(p) then
        local tieAt = RW.TieNext(p)
        local tieSpinning = extra and not tieNum and tieAt and now >= tieAt
        if tieSpinning then
            row.tieSpinNum = row.tieSpinNum or math.random(1, 100)
            row.num:SetText(row.tieSpinNum)
            row.num:SetTextColor(ns.RGB("parch"))
        else
            row.num:SetText(extra and (tieNum or "?") or p.roll)
            if extra and not tieNum then
                row.num:SetTextColor(ns.RGB("muted"))
            elseif isWinner then
                row.num:SetTextColor(ns.RGB("good"))
            elseif leader == p then
                row.num:SetTextColor(ar, ag, ab)
            else
                row.num:SetTextColor(ns.RGB("text"))
            end
        end
        if not row.fxStart then
            PaintFill(row, p, FillWidth(row, p.roll, p.rollTop), isWinner)
        end
        -- The result never waits for the drum: the number just drops into its place. A decided roll drops its
        -- rows one right after another, the winner (on top) first.
        local value = not extra and p.roll or tieNum
        if not tieSpinning and value and row.landed ~= value then
            row.landed = value
            Reel(row, row.spinNum, 0.2, d.instant and math.min((index - 1) * 0.05, 0.25) or 0, true)
        end
    elseif p.revealAt then
        row.landed = nil
        row.spinNum = row.spinNum or math.random(1, 100)
        row.num:SetText(row.spinNum) -- keeps spinning smoothly across RenderRoll redraws
        row.num:SetTextColor(ns.RGB(locking and "text" or "muted")) -- no bar while it spins: it would suggest a result
    elseif RW.IdleSpin(p, d) then
        row.landed = nil
        row.spinNum = row.spinNum or math.random(1, 100)
        row.num:SetText(row.spinNum) -- the OnUpdate animation keeps it turning
        row.num:SetTextColor(ns.RGB("dim"))
    elseif st and st.kind == "master" then
        row.num:SetText("") -- no roll: the icon says it was handed out
    elseif st then
        row.num:SetText(d.done and "-" or "?")
        row.num:SetTextColor(ns.RGB("dim"))
    else
        row.num:SetText(DOTS[3])
        row.num:SetTextColor(ns.RGB("dim"))
    end
    local mr, mg, mb = ar, ag, ab
    if isWinner and d.look and d.look.tier.mark then
        mr, mg, mb = d.look.fr, d.look.fg, d.look.fb -- rare and up: the winner is marked in the quality color
    end
    row.edge:SetShown(isWinner or (leader == p and not d.celebrated))
    row.edge:SetColorTexture(mr, mg, mb, 0.9)
    if row.painted then
        row.winLine:SetShown(isWinner and true or false)
        row.winLine:SetVertexColor(mr, mg, mb, 0.95)
        if isWinner then -- the winning number is framed in gilt
            row.numLine:SetVertexColor(1, 0.8, 0.36, 1)
        else
            row.numLine:SetVertexColor(0.43, 0.38, 0.27, 0.9)
        end
    end
    if isWinner then
        if row.painted then -- lit from the left
            ns.Brush.Wash(row.glow, mr, mg, mb, 0.4)
        else
            row.glow:SetColorTexture(mr, mg, mb, 0.14)
        end
        row.glow:Show()
    else
        row.glow:Hide()
    end
    if passed or not (p.shown or p.revealAt or RW.IdleSpin(p, d)) then
        row.landed = nil
        RollFX.StopDrum(row)
    end
    local fates = d.fates -- a settings picture shows its own choice
    if fates == nil then
        fates = ns.db.rollFates ~= false
    end
    local fate = fates and ((Rarity.Rolled(p, 100) and "gold") or (Rarity.Rolled(p, 1) and "ash")) or nil
    Rarity.Fate(row, fate)
    if fate then
        row.glow:Hide() -- the quality color over the gold or the ash would turn it muddy
    end
    local outline = not fate and not row.painted and isWinner and d.look and d.look.tier.outline
    if outline then
        RollFX.ShowEdge(row.outline, true, d.look.fr, d.look.fg, d.look.fb, outline)
    else
        RollFX.ShowEdge(row.outline, false)
    end
end

-- ===== the header: the item part (icon, name, look, details line) =====
function Rarity.HeaderStale(rp, d)
    local qMark, qKind = ns.QuestItemMarker(d.item)
    local qKey = (qMark or "") .. ":" .. (qKind or "")
    return rp.headerOf ~= d or rp.headerLoading or rp.headerPrice ~= RollFX.PriceOf(d.item) or (rp.headerPawn and not ns.UpgradeAnswered(d.item))
        or rp.headerWish ~= (ns.Wishlist.Marker(d.item) ~= nil) or rp.headerQuest ~= qKey
end

function Rarity.RenderHeader(rp, d)
    SetSlotItem(rp.item, d.item)
    rp.name:SetText(ItemLabel(d.item))
    local look = RollFX.Look(d.item)
    d.look = look
    local quality = ""
    if look.quality >= 5 then -- a legendary says so above everything else
        local word = _G.ITEM_QUALITY5_DESC
        quality = Hex(look.r, look.g, look.b) .. (type(word) == "string" and word or "Legendary") .. "|r  "
    end
    local upgrade = ns.UpgradeMarker(d.item, true) -- Pawn's arrow when the item is an upgrade for you
    local wish = ns.Wishlist.Marker(d.item) -- a star when the item is on your wishlist
    local qMark, qKind = ns.QuestItemMarker(d.item)
    local qDone = qKind == "done" and ("  " .. MUTED .. L("quest_done_tag") .. "|r") or ""
    local details = ItemDetails(d.item)
    rp.details:SetText((wish and (wish .. " ") or "") .. (qMark and (qMark .. " ") or "")
        .. quality .. MUTED .. details .. "|r"
        .. (upgrade and ("  " .. upgrade) or qDone))
    -- the right-hand room is kept for the auction value only when there is one, so a long line is not cut short
    rp.details:SetWidth(INNER - ICON - 8 - (look.price and 50 or 14))
    rp.headerOf, rp.headerLoading, rp.headerWish = d, details == "", wish ~= nil
    rp.headerPrice = look.price
    rp.headerQuest = (qMark or "") .. ":" .. (qKind or "")
    rp.headerPawn = type(_G.PawnIsReady) == "function" -- Pawn installed: its answer is checked on each redraw
end

-- Has this player's number on screen, extra rolls included, come up `number` on a roll out of 100?
function Rarity.Rolled(p, number)
    if not (p.shown and RW.Rolls(p)) or (p.rollTop or 100) ~= 100 then
        return false
    end
    for i = 1, p.tieShown or 0 do
        if p.tieRolls[i] == number then
            return true
        end
    end
    return p.roll == number
end

local BANNER_STEP = 1.2 -- seconds a level stands before the next one
local BANNER_TURN = 3 -- seconds an item's alert keeps its place before the next item's may take it

-- The alert stands where the "You won" message does, not inside the roll window: it stays its full time when the
-- next item takes the window. Above that message while it is up, and the second alert above the first.
-- How far from the "You won" spot this alert stands: above the message and above the other alert, or, where the
-- screen ends (the message moved high up, a large UI scale), below them.
function Rarity.BannerOffset(h, toastFrame)
    local half = 70 -- half the alert's height, the bigger one included
    local toast = toastFrame and toastFrame:IsShown() and math.floor((toastFrame:GetHeight() or 62) / 2) + 56
    local screen = UIParent:GetHeight()
    local center
    if toastFrame and toastFrame.GetCenter then
        local _, y = toastFrame:GetCenter()
        if ns.PlainNumber(y) then
            center = y * toastFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        end
    end
    if not ns.PlainNumber(screen) then
        screen = 768
    end
    center = center or screen / 2 + (ns.ToastDefaultY and ns.ToastDefaultY() or 154)
    local own, reserve = h.extra or 0, h.reserve or 0 -- the list: how tall it is, and how tall it will get
    local shared = MonraScale and MonraScale.Get() or 1 -- PlaceBanner multiplies the offset by it
    local function Fits(up)
        return center + (up + reserve + half) * shared <= screen
    end
    local other = h.fail and win.hundred.at and win.hundred.up
    if other then
        local step = win.hundred.multi and 140 or 116
        if other >= 0 and Fits(other + step) then
            return other + step + own
        end
        local under = step + (win.hundred.extra or 0)
        if other < 0 then
            return other - under
        end
        return toast and -toast or -under
    end
    local up = toast or 0
    if Fits(up) then
        return toast and up + own or up -- the list unfolds downwards: keep it clear of the message under it
    end
    return toast and -toast or math.floor(screen - half - center)
end

-- `elapsed` set: glide to the new place (the message below came or went) instead of jumping there.
function Rarity.PlaceBanner(h, elapsed)
    local toastFrame = ns.ToastSpot and ns.ToastSpot()
    local up = Rarity.BannerOffset(h, toastFrame)
    h.up = up
    if h.fail then -- the lower alert lies over the upper one, so no coins fall across its words
        h.frame:SetFrameLevel(up < (win.hundred.up or 0) and 201 or 199)
    end
    if elapsed and h.y then
        h.y = h.y + (up - h.y) * math.min(1, elapsed * 10)
    else
        h.y = up
    end
    -- an offset is measured in the frame's own scale, which changes while the alert slams in
    local scale = h.frame:GetScale() or 1
    local y = h.y * (MonraScale and MonraScale.Get() or 1) / scale
    h.frame:ClearAllPoints()
    if toastFrame then
        h.frame:SetPoint("CENTER", toastFrame, "CENTER", 0, y)
    else
        h.frame:SetPoint("CENTER", UIParent, "CENTER", 0, (ns.ToastDefaultY and ns.ToastDefaultY() or 154) / scale + y)
    end
end

-- One level of an alert: its title and names, slamming in.
function Rarity.ShowStep(h, again)
    local step = h.alert.steps[h.index]
    RollFX.StartHundred(h, step.title, step.text, step.level, again, step.names, step.number)
end

-- The alert climbs level by level ({ steps }), one number at a time, so each one gets its moment. More numbers on
-- the item already up only make the climb longer.
function Rarity.ShowBanner(alert)
    local h = alert.banner
    if h.at and h.owner == alert.drop then
        h.alert, h.next = alert, nil
        return
    end
    if not h.at then
        h.y = nil -- a new alert appears in its place; one still up glides
    end
    h.alert, h.index, h.owner, h.next = alert, 1, alert.drop, nil
    Rarity.ShowStep(h)
    Rarity.PlaceBanner(h, h.y and 0)
end

local function Climbing(h)
    return h.index < #h.alert.steps
end

-- Another item's alert that is still fresh keeps its place: this one takes its turn after it.
function Rarity.Announce(alert)
    local h = alert.banner
    if h.at and h.owner ~= alert.drop and (Climbing(h) or GetTime() - h.at < BANNER_TURN) then
        h.next = alert
        return
    end
    Rarity.ShowBanner(alert)
end

function Rarity.NewBanner(fail)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("DIALOG") -- over the roll window, under the "You won" message (level 300)
    frame:SetFrameLevel(fail and 201 or 200)
    -- not in the window's list of fonts: a redraw would undo the sizes fitted to the text
    local h = RollFX.NewHundred(frame, function(size)
        local fs = frame:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(fs, size, true)
        fs:SetWordWrap(false)
        return fs
    end, fail)
    frame:SetScript("OnUpdate", function(_, elapsed)
        if h.at and Climbing(h) and GetTime() - h.at >= BANNER_STEP then
            h.index = h.index + 1
            Rarity.ShowStep(h, true)
        end
        if h.next and h.at and not Climbing(h) and GetTime() - h.at >= BANNER_TURN then
            Rarity.ShowBanner(h.next)
        end
        if h.at and RollFX.StepHundred(h, GetTime(), 320) then
            Rarity.PlaceBanner(h, elapsed)
        end
    end)
    return h
end

function RW.StopBanners()
    if win then
        RollFX.StopHundred(win.hundred)
        RollFX.StopHundred(win.one)
    end
end

-- everyone on this item whose number on screen is `number`
function Rarity.Found(d, number)
    local found = {}
    for _, p in ipairs(d.list) do
        if Rarity.Rolled(p, number) then
            found[#found + 1] = p
        end
    end
    return found
end

-- "Legendary roll!", "Double legendary!" and on up: the last title serves every level beyond it
function Rarity.Title(key, level)
    return L(level == 1 and ("rw_" .. key) or ("rw_" .. key .. "_" .. math.min(level, 4)))
end

-- One banner for a number: it appears the moment the number is on screen. Every further player with it on the same
-- item takes it a level up, and the list under it unfolds one name further.
function Rarity.CheckBanner(d, number, key, h, found)
    if #found <= (d[key] or 0) then
        return
    end
    d[key] = #found
    local steps = { { level = 1, title = Rarity.Title(key, 1),
        text = L("rw_" .. key .. "_by", ClassText(ns.DisplayName(found[1].full), found[1].class)) } }
    for n = 2, #found do
        local names = {}
        for i = 1, n do
            names[i] = ClassText(ns.DisplayName(found[i].full), found[i].class)
        end
        steps[n] = { level = n, title = Rarity.Title(key, n), text = n .. " x " .. number, names = names,
            number = number }
    end
    Rarity.Announce({ banner = h, drop = d, steps = steps })
end

-- On unless the player turned it off. Silent: the picture is enough.
function Rarity.CheckBanners(d)
    if d.dismissed or ns.db.rollFates == false then -- the player closed the window on this roll: nothing may pop up for it
        return
    end
    Rarity.CheckBanner(d, 100, "hundred", win.hundred, Rarity.Found(d, 100))
    Rarity.CheckBanner(d, 1, "one", win.one, Rarity.Found(d, 1))
end

function RenderRoll()
    local d = RW.current
    if not (win and d) then
        return
    end
    local rp = win.rollPane
    local hadDrop = rp.headerOf ~= nil
    local newDrop = rp.headerOf ~= d
    if Rarity.HeaderStale(rp, d) then
        Rarity.RenderHeader(rp, d)
    end
    if newDrop then
        rp.qglowSettled = nil
        Play(rp.itemPop)
        if hadDrop and mode == "roll" then
            Play(rp.fadeIn)
        end
    end
    local look = d.look
    local tier = look.tier
    local state = StatusText(d)
    local won = d.celebrated == true
    rp.status:SetShown(not won)
    rp.win:SetShown(won)
    if won then
        rp.status:SetText("")
        rp.win:SetText(state)
        if rp.winFor ~= d then
            rp.winFor = d
            Play(rp.winPop)
        end
    else
        rp.status:SetText(state)
    end
    PaintWash(rp, look, tier.wash * 0.55)
    rp.iconGlow:SetShown(rp.iconGlow.ok and tier.iconGlow == true)
    if not d.celebratedAt then
        rp.iconGlow:SetVertexColor(look.r, look.g, look.b, 0.45)
    end
    if tier.reveal and not d.nameRevealed and not d.celebrated then
        d.nameRevealed = true -- once per drop: without the flag every redraw restarted the fade and the name blinked
        d.nameFadeAt = GetTime() -- the name of a legendary fades in slowly
    elseif not d.nameFadeAt then
        rp.name:SetAlpha(1)
    end
    if not d.countAt then
        Rarity.SetValue(rp, look, 1)
    end
    rp.queue:SetText(#RW.queue > 1 and (MUTED .. "+" .. (#RW.queue - 1) .. "|r") or "")
    RW.RenderQueue() -- the strip beside the window with every item rolled at once (src/RollQueue.lua)
    local me = Me(d)
    local canRoll = d.mlRoll and not d.done and not d.iRolled and not (me and me.roll)
    if canRoll and not rp.dice:IsShown() then
        rp.dice:Show()
        Play(rp.dicePop)
    elseif not canRoll then
        rp.dice:Hide()
    end
    local ar, ag, ab = Theme.Accent()
    if not rp.nameStroke then
        ns.Looks.Strip(rp, rp.strip)
    end
    rp.timer:SetColorTexture(ar, ag, ab, 0.9)
    rp.timerBg:SetShown(not d.done)
    rp.timer:SetShown(not d.done)
    rp.timerSpark:SetShown(not d.done)
    rp.timerSpark:SetVertexColor(ar, ag, ab)
    local lineA = look.quality >= 2 and 0.9 or 0.45
    rp.topL:SetColorTexture(look.r, look.g, look.b, lineA)
    rp.topR:SetColorTexture(look.r, look.g, look.b, lineA)
    local order = {}
    for i, p in ipairs(d.list) do
        order[i] = p
    end
    table.sort(order, RW.DisplayOrder)
    local leader = RW.Leader(d)
    -- Cap at MAX_ROLL_ROWS (12), or fewer if the screen at this scale cannot fit that many.
    local fit = math.huge
    local screen, ws, us = UIParent:GetHeight(), win:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if screen and ws and us and ws > 0 then
        fit = math.max(5, math.floor((screen * us / ws - ROLL_HEAD - FOOT - 24) / ROW_H))
    end
    local limit = math.min(MAX_ROLL_ROWS, fit)
    local meIdx
    for i, p in ipairs(order) do
        if p.isSelf then
            meIdx = i
            break
        end
    end
    -- When more players roll than fit, keep the best rolls and pin our own row at the bottom if it dropped below.
    local pinnedSelf = #order > limit and meIdx ~= nil and meIdx > limit
    local shownCount = math.min(#order, limit)
    local shownSlot = {}
    for i = 1, (pinnedSelf and shownCount - 1 or shownCount) do
        shownSlot[order[i]] = i
    end
    if pinnedSelf then
        shownSlot[order[meIdx]] = shownCount
    end
    for _, p in ipairs(order) do
        local slot = shownSlot[p]
        if slot then
            local row = p.row
            if not row then
                row = Take(rollRows)
                row.shownSt, row.y, row.fxStart, row.dx = nil, nil, nil, 0
                row.sweepStart, row.nextSpin, row.nextTieSpin = nil, nil, nil
                row.spinNum, row.tieSpinNum, row.landed = nil, nil, nil
                RollFX.StopDrum(row)
                Rarity.Fate(row, nil)
                row.solid:Hide()
                row.sweep:Hide()
                row.sweepHead:Hide()
                row:SetFrameLevel(rp:GetFrameLevel() + 1)
                for _, anim in ipairs({ row.flashAnim, row.crownPop, row.choicePop, row.letterPop, row.numPop }) do
                    if anim and anim.Stop then
                        anim:Stop()
                    end
                end
                p.row = row
            elseif not row:IsShown() then
                row.y = nil -- returned from off-list: place at its new slot instead of sliding from old Y
            end
            row.ty = ROLL_HEAD + (slot - 1) * ROW_H + ((pinnedSelf and slot == shownCount) and SELF_GAP or 0)
            if not row.y then
                row.y = row.ty
                PlaceRow(row)
            end
            row:Show()
            PaintRollRow(row, p, d, leader, slot)
        elseif p.row then
            p.row.fxStart = nil
            p.row.dx = 0
            p.row:Hide()
        end
    end
    rp.selfSep:SetShown(pinnedSelf)
    if pinnedSelf then
        rp.selfSep:ClearAllPoints()
        rp.selfSep:SetPoint("TOPLEFT", rp, "TOPLEFT", PAD,
            -(ROLL_HEAD + (shownCount - 1) * ROW_H + math.floor((SELF_GAP - 2) / 2)))
        rp.selfSep:SetColorTexture(ar, ag, ab, 0.35)
    end
    local cut = math.max(0, #order - shownCount)
    rp.more:SetText(cut > 0 and (MUTED .. "+" .. cut .. "|r") or "")
    -- painted, the last row sits at the window's bottom edge
    win:SetHeight(ROLL_HEAD + math.max(shownCount, 1) * ROW_H + (pinnedSelf and SELF_GAP or 0)
        + (rp.nameStroke and EDGE + 1 or FOOT)
        + (cut > 0 and 10 or 0))
    if rp.nameStroke then
        local look = d.look
        rp.nameStroke:SetVertexColor(0.04, 0.02, 0.07, 0.85) -- ink, so the name in its quality colour reads on the wash
        ns.Brush.Under(rp.nameStroke, rp.name, 24, 36)
        ns.Brush.Under(rp.statusStroke, won and rp.win or rp.status, STRIP_H + 8, 70)
    end
    Rarity.CheckBanners(d)
    StartAnimating()
end

-- ===== board mode =====
local function GroupUnits()
    local units = { "player" }
    if IsInRaid and IsInRaid() and GetNumGroupMembers then
        for i = 1, math.min(GetNumGroupMembers() or 0, 40) do
            units[#units + 1] = "raid" .. i
        end
    else
        for i = 1, 4 do
            units[#units + 1] = "party" .. i
        end
    end
    return units
end

local function PlayerValue(e)
    if not (ns.db and ns.db.showValues and ns.ItemPrice) then
        return nil
    end
    local sum = 0
    for _, res in ipairs(e.items) do
        local ok, price = pcall(ns.ItemPrice, res.item)
        if ok and PlainNumber(price) then
            sum = sum + price
        end
    end
    return sum > 0 and sum or nil
end

-- Everyone in the group (you first) plus anyone who won something and left, each with their wins.
-- The most valuable haul first (the most items where nothing has a price); in a raid only players with loot are listed (and you).
local function BoardPlayers()
    local list, by = {}, {}
    local function Add(full, class, isSelf)
        if not UsableName(full) or #full > 64 then
            return nil
        end
        local short = RW.ShortName(full)
        local e = by[short]
        if not e then
            e = { short = short, items = {}, order = #list + 1 }
            by[short] = e
            list[#list + 1] = e
        end
        e.full = ns.FullerName(e.full, full)
        if not e.class and UsableName(class) then
            e.class = class
        end
        if isSelf then
            e.isSelf = true
        end
        return e
    end
    for _, unit in ipairs(GroupUnits()) do
        if not UnitExists or UnitExists(unit) then
            local full = ns.UnitFullName(unit)
            if full then
                local okc, _, class = pcall(UnitClass, unit)
                Add(full, okc and class or nil, unit == "player")
            end
        end
    end
    for _, res in ipairs(RW.results) do
        local e = Add(res.full, res.class, res.isSelf)
        if e then
            e.items[#e.items + 1] = res
        end
    end
    if IsInRaid and IsInRaid() then
        local keep = {}
        for _, e in ipairs(list) do
            if e.isSelf or #e.items > 0 then
                keep[#keep + 1] = e
            end
        end
        list = keep
    end
    for _, e in ipairs(list) do
        e.value = PlayerValue(e)
    end
    table.sort(list, function(a, b)
        local va, vb = a.value or 0, b.value or 0 -- nobody has one when prices are off: then by count
        if va ~= vb then
            return va > vb
        end
        if #a.items ~= #b.items then
            return #a.items > #b.items
        end
        return a.order < b.order
    end)
    local hidden = math.max(0, #list - MAX_BOARD_ROWS)
    for i = #list, MAX_BOARD_ROWS + 1, -1 do
        list[i] = nil
    end
    return list, hidden
end

function RenderBoard()
    if not win then
        return
    end
    RW.CheckRun()
    local bp = win.boardPane
    Release(boardRows)
    Release(tiles)
    local ar, ag, ab = Theme.Accent()
    bp.title:SetTextColor(ar, ag, ab)
    bp.line:SetColorTexture(ar, ag, ab, 0.45)
    local run = ns.summaryRun
    local count = ns.Count("items", #RW.results)
    if run and UsableName(run.name) then
        bp.title:SetText(run.name)
        bp.sub:SetText(MUTED .. "Who Won That" .. ns.SUMMARY_DOT .. count .. "|r")
    else
        bp.title:SetText("Who Won That")
        bp.sub:SetText(MUTED .. count .. "|r")
    end
    local players, hidden = BoardPlayers()
    local nameCol = math.max(NAME_COL_MIN, math.min(NAME_COL_MAX, math.floor(INNER * 0.38)))
    local tile = INNER >= 270 and TILE or TILE_SMALL
    -- what the crown and the bars measure: the loot's value, or the number of items while nothing is priced
    local top, second = players[1], players[2]
    local byValue = top and top.value
    local function Weight(e)
        if byValue then
            return e.value or 0
        end
        return #e.items
    end
    local most = math.max(1, top and Weight(top) or 0)
    local leader = top and (byValue or #top.items >= 2) and (not second or Weight(second) < Weight(top)) and top
    local newest = RW.results[#RW.results]
    local fresh = #RW.results > (bp.seen or 0)
    bp.seen = #RW.results
    local y = BOARD_HEAD
    local half = false -- painted: players with nothing yet stand two to a line
    if bp.titleStroke then
        ns.Brush.Under(bp.titleStroke, bp.title, 26, 60)
        bp.rule:SetWidth(INNER)
    end
    for i, e in ipairs(players) do
        local n = #e.items
        local h = n > 0 and BOARD_ROW_H or BOARD_SLIM_H
        local row = Take(boardRows)
        row:SetPoint("TOPLEFT", bp, "TOPLEFT", PAD, -y)
        row:SetSize(INNER, h - 2)
        if e.isSelf then
            row.bg:SetColorTexture(ar, ag, ab, n > 0 and 0.11 or 0.07)
            row.edge:SetColorTexture(ar, ag, ab, 0.85)
            row.edge:Show()
        else
            row.bg:SetColorTexture(1, 1, 1, row.painted and 0 or (i % 2 == 0 and 0.045 or 0.02))
            row.edge:Hide()
        end
        if ns.Looks.Row(row, e.isSelf, i, ar, ag, ab) then
            ns.Looks.Number(row.valueBg)
        end
        SetClassIcon(row.cls, e.class)
        local icon = n > 0 and 18 or 13
        row.cls:SetSize(icon, icon)
        row.cls:SetShown(e ~= leader)
        row.crown:SetShown(e == leader)
        row.nameInline = n == 0 -- a thin line has no room for a surname underneath
        row.nameDy = n == 0 and 0 or 5
        -- no loot, no icons beside the name: the whole line is free for the name and surname
        local room = n == 0 and INNER - 36 or nameCol - 34
        local pair = false
        if row.painted and n == 0 then
            local whole = math.floor((INNER - 6) / 2)
            SetName(row, e.full, e.class, whole - 34)
            -- the second of a pair goes beside the first; a name too long for half a line keeps a whole one
            pair = (row.name:GetStringWidth() or 0) + 4 < whole - 30
            if pair then
                room = whole - 34
                row:SetWidth(whole)
                if half then
                    y = y - h
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", bp, "TOPLEFT", PAD + whole + 6, -y)
                end
            end
        end
        SetName(row, e.full, e.class, room)
        if row.painted and n == 0 then
            row.surname:SetShown(not pair and row.surname:IsShown())
        end
        half = pair and not half
        if row.painted then
            row.lead:SetShown(e == leader)
            row.lead:SetSize(nameCol, h - 10)
            row.selfLine:SetShown(e.isSelf and n > 0 or false)
        end
        row:SetAlpha(n == 0 and not e.isSelf and 0.6 or 1) -- players with no loot step back
        row.track:SetShown(n > 0)
        row.share:SetShown(Weight(e) > 0)
        if n > 0 then
            local color = ns.ClassColor(e.class)
            ns.Brush.Plate(row.share, color and color.r or 0.6, color and color.g or 0.6, color and color.b or 0.6, 0.9,
                row.painted)
            row.share:SetWidth(math.max(1, INNER * Weight(e) / most))
        end
        -- what the loot is worth, when prices are on (the icons already say how many)
        local value = e.value
        local valueW = 0
        if value then
            ns.FitMoney(row.value, value, math.floor((INNER - nameCol) * 0.25))
            valueW = (row.value:GetStringWidth() or 0) + 10
            row.valueBg:SetSize(valueW, h - 10)
        else
            row.value:SetText("")
        end
        row.valueBg:SetShown(value and not row.painted and true or false)
        local fit = math.max(1, math.floor((INNER - nameCol - 6 - valueW + TILE_GAP) / (tile + TILE_GAP)))
        local show = n > fit and math.max(1, fit - 1) or n
        for k = 1, show do
            local res = e.items[n - k + 1] -- newest first
            local t = Take(tiles)
            t:SetPoint("LEFT", row, "LEFT", nameCol + (k - 1) * (tile + TILE_GAP), 0)
            t:SetFrameLevel(row:GetFrameLevel() + 2)
            t:SetSize(tile, tile)
            t.border:SetSize(tile, tile)
            SetSlotItem(t, res.item)
            t.res = res
            local c = res.kind and KIND_RGB[res.kind]
            local roll = ns.RollNumber(res.roll) -- runs saved before 4.19.5 may hold a junk number
            t.num:SetText(roll or "")
            t.numBg:SetShown(roll ~= nil)
            if c then
                t.num:SetTextColor(c[1], c[2], c[3])
            else
                t.num:SetTextColor(1, 1, 1)
            end
            RollFX.ShowEdge(t.newEdge, res == newest, 1, 0.82, 0.2, 1)
            if res == newest and fresh then
                Play(t.pop)
                Play(t.flashAnim)
            end
            MarkCantUse(t, res.kind == "need" and not CanClassUse(e.class, res.item))
        end
        row.more:SetText(n > show and (MUTED .. "+" .. (n - show) .. "|r") or "")
        row.more:ClearAllPoints()
        row.more:SetPoint("LEFT", row, "LEFT", nameCol + show * (tile + TILE_GAP) + 2, 0)
        y = y + h
    end
    local hint
    if hidden > 0 then
        hint = L("more_n", hidden)
    elseif #RW.results == 0 then
        hint = L("rw_no_loot")
    end
    bp.hint:SetShown(hint ~= nil)
    if hint then
        bp.hint:ClearAllPoints()
        bp.hint:SetPoint("TOPLEFT", bp, "TOPLEFT", PAD + 4, -(y + 4))
        bp.hint:SetText(MUTED .. hint .. "|r")
        y = y + 20
    end
    win:SetHeight(y + FOOT)
end

-- ===== animation (OnUpdate, only while something moves) =====
local function NextSpinNum(prev)
    local n = math.random(1, 100)
    if n == prev then
        n = (n % 100) + 1
    end
    return n
end

local function Tick(self, elapsed)
    local now = GetTime()
    local busy = false
    local d = RW.current
    if mode == "roll" and d then
        local rp = self.rollPane
        local look = d.look
        if look and look.tier.breathe and (not d.celebratedAt or now - d.celebratedAt < 3.5) then
            -- the epic wash breathes slowly through the roll and finale. Redrawn here rather than with an alpha
            -- animation: on this client an animated gradient texture loses its colors and flashes white.
            busy = true
            local a = look.tier.wash * (0.6 + 0.2 * (math.sin(now * 1.75) + 1))
            PaintWash(rp, look, a * 0.55)
        elseif look and look.tier.breathe and not rp.qglowSettled then
            PaintWash(rp, look, look.tier.wash * 0.55)
            rp.qglowSettled = true
        end
        if not d.done then
            busy = true
            local t = RW.rollTimers[d.itemID]
            if t and t.endsAt > now then
                local frac = math.min(1, (t.endsAt - now) / t.duration)
                -- the bar only ever has its LEFT point: setting it again replaces it, no ClearAllPoints per frame
                rp.timer:SetPoint("LEFT", rp.timerBg, "LEFT")
                rp.timer:SetWidth(math.max(1, INNER * frac))
                if frac < 0.25 then
                    rp.timer:SetColorTexture(ns.Tint("bad", 0.6 + 0.4 * math.abs(math.sin(now * 6))))
                    rp.timerSpark:SetVertexColor(ns.RGB("bad"))
                elseif frac < 0.5 then
                    -- the last half: the accent warms up towards orange before the red of the last seconds
                    local k = (0.5 - frac) / 0.25
                    local ar, ag, ab = Theme.Accent()
                    local nr, ng, nb = ns.RGB("near")
                    local r, g, b = ar + (nr - ar) * k, ag + (ng - ag) * k, ab + (nb - ab) * k
                    rp.timer:SetColorTexture(r, g, b, 0.9)
                    rp.timerSpark:SetVertexColor(r, g, b)
                end
            else
                -- no countdown known: a short light sweeps back and forth while the group decides
                local seg = 46
                rp.timer:SetWidth(seg)
                rp.timer:SetPoint("LEFT", rp.timerBg, "LEFT", (math.sin(now * 2.4) + 1) / 2 * (INNER - seg), 0)
            end
        end
        local baseLevel = rp:GetFrameLevel()
        for _, p in ipairs(d.list) do
            local row = p.row
            if row and row:IsShown() then
                local moving = row.y ~= row.ty
                row.solid:SetShown(moving)
                row:SetAlpha(moving and 1 or row.restAlpha or 1) -- see-through, it would mix with the row it passes
                if row.y ~= row.ty then
                    busy = true
                    local rising = row.ty < row.y
                    row.y = row.y + (row.ty - row.y) * math.min(1, elapsed * 14)
                    if math.abs(row.ty - row.y) < 0.5 then
                        row.y = row.ty
                        row.solid:Hide()
                        row:SetFrameLevel(baseLevel + 1)
                    else
                        -- every moving row on a level of its own (a row and its number box take a few), so
                        -- two of them crossing never mix their names; the rising one passes on top
                        local slot = math.floor((row.ty - ROLL_HEAD) / ROW_H)
                        row:SetFrameLevel(baseLevel + 5 + slot * 4 + (rising and 60 or 0))
                    end
                    PlaceRow(row)
                end
                if p.revealAt and not p.shown then
                    busy = true
                    local lockAt = p.lockAt or p.revealAt
                    if now < lockAt then
                        if now >= (row.nextSpin or 0) then
                            local from = row.spinNum
                            row.spinNum = NextSpinNum(from)
                            row.num:SetText(row.spinNum)
                            row.num:SetTextColor(ns.RGB("muted"))
                            row.nextSpin = now + 0.08
                            Reel(row, from, 0.08)
                        end
                    else
                        local dur = math.max(0.1, p.spin or 0.7)
                        local prog = math.min(1, (now - lockAt) / dur)
                        if now >= (row.nextSpin or 0) then
                            local from = row.spinNum
                            row.spinNum = NextSpinNum(from)
                            row.num:SetText(row.spinNum)
                            row.num:SetTextColor(ns.RGB("text"))
                            local curve = p.suspense and (prog * prog * prog * 0.25) or (prog * prog * 0.18)
                            row.nextSpin = now + 0.05 + curve -- slows down like a slot machine reel
                            Reel(row, from, math.min(0.14, 0.05 + curve))
                        end
                        if p.suspense then
                            -- the deciding number: its row breathes until it lands, in the item's color from uncommon up
                            Rarity.SuspenseOn(d, true)
                            local r, g, b = Theme.Accent()
                            if look and look.quality >= 2 then
                                r, g, b = look.fr, look.fg, look.fb
                            end
                            row.bg:SetColorTexture(r, g, b, 0.06 + 0.08 * (math.sin(now * 4.8) + 1))
                        end
                    end
                elseif p.shown and row.fxStart then
                    busy = ClassFX(row, p, now, d.celebrated and d.winner == p) or busy
                elseif RW.IdleSpin(p, d) then
                    busy = true
                    if now >= (row.nextSpin or 0) then
                        local from = row.spinNum
                        row.spinNum = NextSpinNum(from)
                        row.num:SetText(row.spinNum)
                        row.nextSpin = now + 0.08
                        Reel(row, from, 0.08)
                    end
                elseif not p.st and not d.done then
                    busy = true
                    local dots = DOTS[math.floor(now * 3) % 3 + 1]
                    if row.num:GetText() ~= dots then -- changes three times a second, not every frame
                        row.num:SetText(dots)
                    end
                end
                local tieAt = p.shown and RW.TieNext(p)
                if tieAt then
                    busy = true
                    if now >= tieAt and now >= (row.nextTieSpin or 0) then
                        local prog = math.min(1, (now - tieAt) / RW.TieSpin)
                        local from = row.tieSpinNum
                        row.tieSpinNum = NextSpinNum(from)
                        row.num:SetText(row.tieSpinNum)
                        row.num:SetTextColor(ns.RGB("text"))
                        row.nextTieSpin = now + 0.05 + 0.22 * prog * prog
                        Reel(row, from, math.min(0.14, 0.05 + 0.22 * prog * prog))
                    end
                end
                busy = RollFX.StepDrum(row, now) or busy
                if row.goldAt then
                    busy = Rarity.StepGold(row, now) or busy
                end
            end
        end
        busy = Rarity.Effects(d, now) or busy
    end
    if not busy then
        animating = false
        self:SetScript("OnUpdate", nil)
    end
end

function StartAnimating()
    if win and not animating then
        animating = true
        win:SetScript("OnUpdate", Tick)
    end
end

-- ===== rarity effects (src/RollFX.lua decides which ones an item gets) =====
function Rarity.EdgeOn(d)
    if not d.look or not d.look.tier.edge then
        return
    end
    d.edgeActive = true
    RollFX.ShowEdge(win.edge, true, d.look.fr, d.look.fg, d.look.fb, 0.5)
end

-- The deciding number starts or stops spinning: epic and up dim the other rows and tint the window's edge.
function Rarity.SuspenseOn(d, on)
    if d.suspenseOn == on or not d.look then
        return
    end
    d.suspenseOn = on
    local tier = d.look.tier
    if tier.edge and on then
        Rarity.EdgeOn(d)
    end
    if tier.dim and d == RW.current then
        RenderRoll()
    end
end

-- light running once over the winner's row, with a soft glowing front crest
function Rarity.StepSweep(row, now, r, g, b)
    local k = (now - row.sweepStart) / 1.3
    if k >= 1 then
        row.sweepStart = nil
        row.sweep:Hide()
        row.sweepHead:Hide()
        return false
    end
    if k >= 0 then
        local band = INNER * 0.36
        local crest = 8
        local head = (INNER + band + crest) * (1 - (1 - k) ^ 3)
        local left = math.max(0, head - band)
        local bodyRight = math.min(INNER, head)
        if bodyRight - left >= 1 then
            row.sweep:ClearAllPoints()
            row.sweep:SetPoint("TOPLEFT", row, "TOPLEFT", left, 0)
            row.sweep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", left, 0)
            row.sweep:SetWidth(bodyRight - left)
            Gradient(row.sweep, "HORIZONTAL", r, g, b, 0, r, g, b, 0.42)
            row.sweep:Show()
        else
            row.sweep:Hide()
        end
        local headRight = math.min(INNER, head + crest)
        local headLeft = math.max(0, head)
        if headRight - headLeft >= 1 then
            row.sweepHead:ClearAllPoints()
            row.sweepHead:SetPoint("TOPLEFT", row, "TOPLEFT", headLeft, 0)
            row.sweepHead:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", headLeft, 0)
            row.sweepHead:SetWidth(headRight - headLeft)
            Gradient(row.sweepHead, "HORIZONTAL", r, g, b, 0.42, r, g, b, 0)
            row.sweepHead:Show()
        else
            row.sweepHead:Hide()
        end
    end
    return true
end

-- One frame of the effects that move: the legendary name fading in, rays, border fade, icon glow pulse,
-- the light over the winner's row and the value counting up. True while something still moves.
function Rarity.Effects(d, now)
    local look = d.look
    if not look then
        return false
    end
    local rp, tier, busy = win.rollPane, look.tier, false
    if d.nameFadeAt then
        local k = (now - d.nameFadeAt) / 1.4
        rp.name:SetAlpha(math.max(0.05, math.min(1, k)))
        if k < 1 then
            busy = true
        else
            d.nameFadeAt = nil
        end
    end
    if d.celebratedAt and tier.iconGlow and rp.iconGlow.ok then
        local since = now - d.celebratedAt
        if since < 1.6 then
            busy = true
            rp.iconGlow:SetVertexColor(look.r, look.g, look.b, 0.45 + 0.35 * math.sin(math.pi * since / 1.6))
        else
            rp.iconGlow:SetVertexColor(look.r, look.g, look.b, 0.45)
        end
    end
    if d.edgeActive and tier.edge then
        if not d.celebratedAt then
            busy = true
            RollFX.ShowEdge(win.edge, true, look.fr, look.fg, look.fb, 0.42 + 0.14 * math.sin(now * 3.2))
        else
            local since = now - d.celebratedAt
            if since < 1.6 then
                busy = true
                RollFX.ShowEdge(win.edge, true, look.fr, look.fg, look.fb, 0.45 + 0.15 * math.sin(now * 3.2))
            elseif since < 3.0 then
                busy = true
                local k = (since - 1.6) / 1.4
                RollFX.ShowEdge(win.edge, true, look.fr, look.fg, look.fb, 0.45 * (1 - k) * (1 - k))
            else
                d.edgeActive = nil
                RollFX.ShowEdge(win.edge, false)
            end
        end
    end
    if d.celebratedAt and tier.rays then
        busy = RollFX.StepRays(rp.rays, now - d.celebratedAt, look.fr, look.fg, look.fb) or busy
    end
    local row = d.winner and d.winner.row
    if row and row.sweepStart then
        busy = Rarity.StepSweep(row, now, look.fr, look.fg, look.fb) or busy
    end
    if d.countAt and now >= d.countAt then
        local k = math.min(1, (now - d.countAt) / 1.4)
        Rarity.SetValue(rp, look, 1 - (1 - k) ^ 3)
        if k < 1 then
            busy = true
        else
            d.countAt = nil
        end
    elseif d.countAt then
        busy = true
    end
    return busy
end

-- The win sound when you won it, the loss sound when you rolled and lost, the coin when you were not in it.
function Rarity.ResultSound(d)
    local w = d.winner
    if w.isSelf then
        if ns.LootFrames and ns.LootFrames.GameSounded(d.item) then
            return -- the game's own toast already played its win sound for this item
        end
        RollFX.WinSound(d.look.tier.power)
        return
    end
    local me = Me(d)
    RollFX.LoseSound(me and me.st and me.st.kind ~= "pass")
end

-- Effects that belong to the drop on screen end with it.
function Rarity.ClearEffects(d)
    d.suspenseOn = nil
    d.edgeActive = nil
    RollFX.ShowEdge(win.edge, false)
    if win.rollPane.rays then
        win.rollPane.rays:SetAlpha(0)
    end
    win.rollPane.name:SetAlpha(1)
end

local function FlashRow(row, r, g, b)
    if not r then
        r, g, b = Theme.Accent()
    end
    row.flash:SetVertexColor(r, g, b)
    Play(row.flashAnim)
end

-- ===== settings pictures: real roll rows, drawn into a copy =====
local SAMPLE_ITEM = "|cffa335ee|Hitem:12640::::::::::::::|h[Lionheart Helm]|h|r"
local SAMPLE_ROLLS = { { "Brakk", "WARRIOR", 87 }, { "Seluna", "PRIEST", 54 }, { "Rax", "ROGUE", 28 } }

local FATE_ROLLS = { { "Brakk", "WARRIOR", 100 }, { "Seluna", "PRIEST", 54 }, { "Rax", "ROGUE", 1 } }

-- The two alerts of a 100 and of a 1, drawn and animated by the same code as over the game, side by side and played
-- over and over. Returns their strip and its height.
local function SampleAlerts(parent, width)
    local W_, H_, ROOM = 302, 119, 150 -- the alert, and the room its ring takes
    local strip = CreateFrame("Frame", nil, parent)
    local scale = math.min(1, width / (2 * W_))
    local height = math.ceil(ROOM * scale)
    strip:SetSize(width, height)
    if strip.SetClipsChildren then
        strip:SetClipsChildren(true) -- the coins stay inside the picture
    end
    local alerts = {}
    for i, spec in ipairs({ { false, "hundred", "Brakk", "100" }, { true, "one", "Rax", "1" } }) do
        local slot = CreateFrame("Frame", nil, strip)
        slot:SetScale(scale)
        slot:SetSize(W_, ROOM)
        slot:SetPoint("TOPLEFT", strip, "TOPLEFT", (i - 1) * W_, 0)
        local frame = CreateFrame("Frame", nil, slot)
        local h = RollFX.NewHundred(frame, function(size)
            local fs = frame:CreateFontString(nil, "OVERLAY")
            Theme.SetFont(fs, size, true)
            fs:SetWordWrap(false)
            return fs
        end, spec[1])
        frame:SetSize(W_, H_)
        frame:SetPoint("CENTER", slot, "CENTER")
        RollFX.StartHundred(h, L("rw_" .. spec[2]), L("rw_" .. spec[2] .. "_by", spec[3]), 1, true, nil, spec[4])
        alerts[i] = h
    end
    strip:SetScript("OnUpdate", function()
        local now = GetTime()
        for _, h in ipairs(alerts) do
            if not h.at or now - h.at >= 3.5 then
                h.at = now -- again, before it starts to fade away
            end
            RollFX.StepHundred(h, now, H_)
        end
    end)
    return strip, height
end

-- "reels": the numbers keep turning (or, off, just change). "fates": a 100, an ordinary roll and a 1, with or
-- without their gold and ash. Returns the frame and its height, scaled to `width`.
local function SamplePicture(parent, width, kind, on)
    local holder = CreateFrame("Frame", nil, parent)
    local full = DEFAULT_W - 2 * PAD
    local fates = kind == "fates"
    local rolls = fates and FATE_ROLLS or SAMPLE_ROLLS
    local height = #rolls * ROW_H
    local scale = math.min(1, width / full)
    holder:SetScale(scale)
    holder:SetSize(full, height)
    local d = { item = SAMPLE_ITEM, list = {}, done = true }
    if fates then
        d.fates = on
    end
    for i, s in ipairs(rolls) do
        d.list[i] = { full = s[1], short = s[1], class = s[2], order = i, shown = true, revealAt = 0,
            st = ns.STATE_INFO[ns.ROLL_STATE.NeedMainSpec], roll = s[3] }
    end
    d.look = RollFX.Look(SAMPLE_ITEM)
    local rows = {}
    local keepW, keepInner = W, INNER
    W, INNER = DEFAULT_W, full
    for i, p in ipairs(d.list) do
        local row = MakeRollRow(holder)
        row.reels = false
        row:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(i - 1) * ROW_H)
        PaintRollRow(row, p, d, d.list[1], i)
        rows[i] = row
    end
    W, INNER = keepW, keepInner
    if fates then -- still: the numbers are the point, and only the gold breathes
        holder:SetScript("OnUpdate", function()
            for _, row in ipairs(rows) do
                if row.goldOn then
                    Rarity.PaintGold(row, 0.5 + 0.5 * math.sin(GetTime() * 3))
                end
            end
        end)
        local rowsHeight = math.ceil(height * scale)
        if not on then
            return holder, rowsHeight
        end
        local box = CreateFrame("Frame", nil, parent)
        holder:SetParent(box)
        holder:SetPoint("TOP", box, "TOP")
        local strip, stripHeight = SampleAlerts(box, width)
        strip:SetPoint("TOP", box, "TOP", 0, -(rowsHeight + 6))
        box:SetSize(width, rowsHeight + 6 + stripHeight)
        return box, rowsHeight + 6 + stripHeight
    end
    local wait = 0
    holder:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        local now = GetTime()
        for _, row in ipairs(rows) do
            if wait <= 0 then
                local from = row.num:GetText()
                row.num:SetText(math.random(1, 100))
                if on then
                    RollFX.RollDrum(row, from, 0.3, 0, true)
                end
            end
            RollFX.StepDrum(row, now)
        end
        if wait <= 0 then
            wait = 0.6
        end
    end)
    return holder, math.ceil(height * scale)
end

-- ===== exposed to src/RollWindow.lua =====
RW.DEFAULT_W = DEFAULT_W
RW.MUTED = MUTED
RW.After = After
RW.Sound = Sound
RW.ClassText = ClassText
RW.Me = Me
RW.ItemLabel = ItemLabel
RW.Text = Text
RW.MakeSlot = MakeSlot
RW.SetSlotItem = SetSlotItem
RW.Play = Play
RW.Win = function() return win end
RW.Mode = function() return mode end
RW.EnsureWindow = EnsureWindow
RW.ShowWindow = ShowWindow
RW.HideWindow = HideWindow
RW.SetMode = SetMode
RW.RenderRoll = RenderRoll
RW.RenderBoard = RenderBoard
RW.StartAnimating = StartAnimating
ns.RollSamplePicture = SamplePicture
RW.FlashRow = FlashRow
RW.Rarity = Rarity
RW.GroupUnits = GroupUnits
RW.Place = Place
RW.StorePos = StorePos
RW.ClearPos = ClearPos
RW.ReleaseRollRows = function()
    if rollRows then
        Release(rollRows)
    end
end
