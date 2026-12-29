-- Who Won That: dungeon loot summary: board / details views and the window.
local _, ns = ...

local ART, Acquire, DETAIL_HEAD, DETAIL_ROW = ns.ART, ns.Acquire, ns.DETAIL_HEAD, ns.DETAIL_ROW
local FormatDuration, GOLD_B, GOLD_G, GOLD_R = ns.FormatDuration, ns.GOLD_B, ns.GOLD_G, ns.GOLD_R
local Gradient, ItemTexture, KindIcon, LABEL_COLOR = ns.Gradient, ns.ItemTexture, ns.KindIcon, ns.LABEL_COLOR
local MUTED_B, MUTED_G, MUTED_R, MakeDetailRow = ns.MUTED_B, ns.MUTED_G, ns.MUTED_R, ns.MakeDetailRow
local MakeMeter, MakeName, MakePlate, MakeText, MakeTile = ns.MakeMeter, ns.MakeName, ns.MakePlate, ns.MakeText, ns.MakeTile
local PlaceBand, ReleaseAll, SUMMARY_DETAILS_WIDTH, SUMMARY_DOT = ns.PlaceBand, ns.ReleaseAll, ns.SUMMARY_DETAILS_WIDTH, ns.SUMMARY_DOT
local SUMMARY_FOOT, SUMMARY_FRAME_NAME, SUMMARY_MAX_BODY = ns.SUMMARY_FOOT, ns.SUMMARY_FRAME_NAME, ns.SUMMARY_MAX_BODY
local SUMMARY_NAME_COL, SUMMARY_PAD, SUMMARY_ROW_PAD, SUMMARY_SIDE = ns.SUMMARY_NAME_COL, ns.SUMMARY_PAD, ns.SUMMARY_ROW_PAD, ns.SUMMARY_SIDE
local SUMMARY_TILE, SUMMARY_TILE_GAP, SUMMARY_TOP = ns.SUMMARY_TILE, ns.SUMMARY_TILE_GAP, ns.SUMMARY_TOP
local SUMMARY_WIDTH, SetClassColor, SetClassIcon, StyleItemBorder = ns.SUMMARY_WIDTH, ns.SetClassColor, ns.SetClassIcon, ns.StyleItemBorder
local VisibleCount = ns.VisibleCount
local CanClassUse, MarkCantUse = ns.CanClassUse, ns.MarkCantUse
local DrawInto = ns.DrawInto
local Accent, MatchFont = ns.SummaryAccent, ns.MatchFont

-- The window speaks the roll window's language: the same panel, a compact header under an accent wash, rows with
-- a class colored meter. (The loot book keeps SUMMARY_TOP and its tall header.)
local HEAD = 50
local LIST_TOP = HEAD + 4
local COUNT_W = 34
local EMBLEM = "Interface\\AddOns\\WhoWonThat\\emblem.tga"

-- Edge lines are kept exactly one screen pixel thick. One UI unit is a fraction of a pixel at a small UI scale
-- (or a big one at a large scale), so a plain 1 unit line may blur, grow or vanish on some sides of a frame.
-- The lines are re-measured whenever the UI scale or a window's own scale changes (SnapPixelLines).
local pixelLines = setmetatable({}, { __mode = "k" }) -- texture -> "w" (vertical line) or "h" (horizontal line)

local function SnapLine(t, dim)
    local size = 1
    if PixelUtil and PixelUtil.GetNearestPixelSize and t.GetEffectiveScale then
        local ok, s = pcall(PixelUtil.GetNearestPixelSize, 1, t:GetEffectiveScale(), 1)
        if ok and type(s) == "number" and s > 0 then
            size = s
        end
    end
    if dim == "w" then
        t:SetWidth(size)
    else
        t:SetHeight(size)
    end
end

local function SnapPixelLines()
    for t, dim in pairs(pixelLines) do
        SnapLine(t, dim)
    end
end

-- 1 pixel frame of four textures (flat look; no template needed). Returns the four lines (top, bottom, left, right).
local function AddEdges(parent, layer, r, g, b, a)
    local edges = {
        { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" },
        { "TOPLEFT", "BOTTOMLEFT", "w" }, { "TOPRIGHT", "BOTTOMRIGHT", "w" },
    }
    local lines = {}
    for i, e in ipairs(edges) do
        local t = parent:CreateTexture(nil, layer)
        t:SetColorTexture(r, g, b, a)
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        pixelLines[t] = e[3]
        SnapLine(t, e[3])
        lines[i] = t
    end
    return lines
end

-- A button grows past its minimum width when its label is longer (German, Russian...).
local function FitButton(b, minWidth)
    local fs = b.GetFontString and b:GetFontString()
    local textW = fs and fs:GetStringWidth() or 0
    b:SetWidth(math.max(minWidth, math.ceil(textW) + 24))
end

-- The item count and the gold total share the footer with the Details and Close buttons: both get only the room
-- left of the buttons. A long total drops its copper, then its silver, then the "Total value:" label; whatever is
-- still too wide is cut with "...", so no button ever covers the gold.
local function FitFooter(fr, width, total, priced)
    local buttons = (fr.closeBtn:GetWidth() or 0) + 6 + (fr.detailsBtn:GetWidth() or 0)
    local room = math.max(40, width - (SUMMARY_PAD + 2) - buttons - (SUMMARY_PAD + 4) - 8)
    for _, fs in ipairs({ fr.count, fr.value }) do
        fs:SetWidth(0) -- measure the whole text first
    end
    if priced > 0 then
        ns.FitMoney(fr.value, total, room, function(money)
            return ns.L("total_value", money)
        end)
        if (fr.value:GetStringWidth() or 0) > room then
            ns.FitMoney(fr.value, total, room)
        end
    else
        fr.value:SetText("")
    end
    for _, fs in ipairs({ fr.count, fr.value }) do
        if (fs:GetStringWidth() or 0) > room then
            fs:SetWidth(room)
        end
    end
end

-- A Need win of an item that is not for the winner's class (cannot wear it, wrong primary stat): ninja loot, red.
local function CantUse(d)
    return ns.db and ns.db.flagUnusable and d.kind == "need" and not CanClassUse(d.player.class, d.item) or false
end

-- Players of the run with the items they won: winners first (most items), then the others in join order.
local function SummaryPlayers(run, mineOnly)
    local list, byPlayer = {}, {}
    for _, p in pairs(run.roster) do
        if not mineOnly or p.isSelf then
            local e = { p = p, drops = {} }
            byPlayer[p] = e
            list[#list + 1] = e
        end
    end
    for _, d in ipairs(run.drops) do
        local e = byPlayer[d.player]
        if e then
            e.drops[#e.drops + 1] = d
        end
    end
    table.sort(list, function(a, b)
        if #a.drops ~= #b.drops then return #a.drops > #b.drops end
        return a.p.order < b.p.order
    end)
    return list
end

-- Board view: [class icon] name | item tiles (wrapping) | [star] count. Returns the content height.
local function RenderBoard(run, mineOnly, width)
    local tilesX = SUMMARY_SIDE + SUMMARY_NAME_COL + 8
    local step = SUMMARY_TILE + SUMMARY_TILE_GAP
    local perLine = math.max(1, math.floor((width - tilesX - SUMMARY_SIDE - 36 + SUMMARY_TILE_GAP) / step))
    local y = 0
    local players = SummaryPlayers(run, mineOnly)
    local first, second = players[1], players[2]
    local leader = first and #first.drops >= 2 and (not second or #second.drops < #first.drops) and first
    local most = math.max(1, first and #first.drops or 0)
    for idx, e in ipairs(players) do
        local lines = math.max(1, math.ceil(#e.drops / perLine))
        local rowH = lines * SUMMARY_TILE + (lines - 1) * SUMMARY_TILE_GAP + 2 * SUMMARY_ROW_PAD
        local top = -y - SUMMARY_ROW_PAD
        if e.p.isSelf then
            PlaceBand(y, rowH, "self")
        elseif idx % 2 == 0 then
            PlaceBand(y, rowH, "zebra")
        end
        local name = Acquire("name", MakeName)
        name:SetSize(SUMMARY_NAME_COL, SUMMARY_TILE)
        name:SetPoint("TOPLEFT", ns.summaryContent, "TOPLEFT", SUMMARY_SIDE, top)
        name.text:SetText(ns.DisplayName(e.p.full))
        SetClassColor(name.text, e.p.class)
        SetClassIcon(name.cls, e.p.class)
        name.full, name.isSelf = e.p.full, e.p.isSelf
        name.crown:SetShown(e == leader)
        local meter = Acquire("meter", MakeMeter)
        meter:SetPoint("BOTTOMLEFT", ns.summaryContent, "TOPLEFT", 0, -(y + rowH))
        meter:SetWidth(width)
        local color = ns.ClassColor(e.p.class)
        ns.Brush.Bar(meter.fill, color and color.r or 0.6, color and color.g or 0.6, color and color.b or 0.6, 0.9)
        if ns.Brush.On() then
            meter:SetHeight(5)
            meter.track:SetAlpha(0)
        end
        meter.fill:SetWidth(math.max(1, width * #e.drops / most))
        meter.fill:SetShown(#e.drops > 0)
        if #e.drops == 0 then
            local none = Acquire("text", MakeText)
            none:SetPoint("LEFT", ns.summaryContent, "TOPLEFT", tilesX, top - SUMMARY_TILE / 2)
            none:SetText("-")
            none:SetTextColor(ns.RGB("dim"))
        else
            for i, d in ipairs(e.drops) do
                local tile = Acquire("tile", MakeTile)
                local line, col = math.floor((i - 1) / perLine), (i - 1) % perLine
                tile:SetPoint("TOPLEFT", ns.summaryContent, "TOPLEFT", tilesX + col * step, top - line * step)
                tile.link = d.item
                tile.icon:SetTexture(ItemTexture(d.item))
                StyleItemBorder(tile, d.item)
                MarkCantUse(tile, CantUse(d))
            end
            local plate = Acquire("plate", MakePlate)
            plate:SetPoint("TOPRIGHT", ns.summaryContent, "TOPRIGHT", -2, -y - 3)
            plate:SetSize(COUNT_W, rowH - 8)
            local count = Acquire("text", MakeText)
            count:SetPoint("RIGHT", ns.summaryContent, "TOPRIGHT", -SUMMARY_SIDE, -y - rowH / 2)
            count:SetText("\195\151" .. #e.drops) -- multiplication sign + number
            count:SetTextColor(Accent())
        end
        y = y + rowH
    end
    return y
end

-- A boss line over that boss's drops: its name and when it died (or when its first item was won).
local function BossHeader(run, d, y)
    PlaceBand(y, DETAIL_HEAD, "head")
    local name = Acquire("text", MakeText)
    name:SetPoint("LEFT", ns.summaryContent, "TOPLEFT", 6, -(y + DETAIL_HEAD / 2))
    name:SetText(d.boss or ns.L("boss_other"))
    name:SetTextColor(Accent())
    local at = d.boss and ns.RunLog.KillTime(run, d.boss) or d.at
    if type(at) == "number" and date then
        local clock = Acquire("text", MakeText)
        clock:SetPoint("RIGHT", ns.summaryContent, "TOPRIGHT", -6, -(y + DETAIL_HEAD / 2))
        clock:SetText(date("%H:%M", at))
        clock:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    end
    return y + DETAIL_HEAD
end

-- Details view: a column header strip, then one row per item: [icon] item, [class icon] winner, roll icon
-- (+ "OS") and number. Runs that know where their items came from list them under a line per boss.
-- Returns the height.
local function RenderDetails(run, mineOnly, width)
    PlaceBand(0, DETAIL_HEAD, "head")
    local heads = { { ns.L("col_item"), "LEFT", 32 }, { ns.L("col_winner"), "LEFT", 244 }, { ns.L("col_roll"), "RIGHT", -6 } }
    for _, h in ipairs(heads) do
        local fs = Acquire("text", MakeText)
        fs:SetPoint(h[2], ns.summaryContent, "TOP" .. h[2], h[3], -DETAIL_HEAD / 2)
        fs:SetText(h[1])
        fs:SetTextColor(Accent())
    end
    local y, n = DETAIL_HEAD + 2, 0
    local byBoss = false
    for _, d in ipairs(run.drops) do
        if d.boss then
            byBoss = true
            break
        end
    end
    local lastBoss = false -- drops are in the order they were won: a new line whenever the boss changes
    for _, d in ipairs(run.drops) do
        if not mineOnly or d.player.isSelf then
            if byBoss and d.boss ~= lastBoss then
                lastBoss = d.boss
                y = BossHeader(run, d, y)
                n = 0
            end
            n = n + 1
            local bad = CantUse(d)
            if bad then
                PlaceBand(y, DETAIL_ROW, "bad")
            elseif d.player.isSelf then
                PlaceBand(y, DETAIL_ROW, "self")
            elseif n % 2 == 0 then
                PlaceBand(y, DETAIL_ROW, "zebra")
            end
            local row = Acquire("detail", MakeDetailRow)
            row:SetPoint("TOPLEFT", ns.summaryContent, "TOPLEFT", 0, -y)
            row:SetWidth(width)
            row.link = d.item
            row.icon:SetTexture(ItemTexture(d.item))
            StyleItemBorder(row, d.item)
            MarkCantUse(row, bad)
            row.item:SetText(d.item)
            row.winner:SetText(ns.DisplayName(d.player.full))
            SetClassColor(row.winner, d.player.class)
            SetClassIcon(row.cls, d.player.class)
            local roll = (d.kind and KindIcon(d.kind) or "")
                .. (d.tag and (" |cff" .. (LABEL_COLOR[d.kind] or "aaaaaa") .. d.tag .. "|r") or "")
                .. (ns.RollNumber(d.roll) and (" " .. d.roll) or "")
            if bad then
                roll = ns.ICON_NINJA .. " " .. ns.CODES.bad .. ns.L("ninja_row") .. "|r " .. roll
            elseif d.kind == "need" and ns.db.flagUnusable and ns.Specs.OffSpec(d.player.short, d.player.class, d.item) then
                roll = ns.ICON_OFFSPEC .. " " .. ns.CODES.caution .. ns.L("offspec_row") .. "|r " .. roll
            end
            row.roll:SetText(roll ~= "" and roll or ns.CODES.dim .. "-|r")
            y = y + DETAIL_ROW
        end
    end
    return y
end

function ns.RenderSummary()
    local fr, run = ns.summaryFrame, ns.summaryShowing
    if not fr or not run then
        return
    end
    ReleaseAll()
    local mineOnly = ns.db and ns.db.summary == "mine"
    local count = VisibleCount(run, mineOnly)
    fr.title:SetText(run.name)
    fr.sub:SetText(ns.L("loot_summary") .. SUMMARY_DOT .. ns.Count("players", run.rosterCount))
    local duration = FormatDuration(ns.RunLog.Duration(run))
    if run.archived then
        duration = ns.RunLog.FormatDate(run.startedAt) .. SUMMARY_DOT .. duration -- an older run: when it was
    end
    fr.dur:SetText(duration)
    local width = ns.summaryDetails and SUMMARY_DETAILS_WIDTH or SUMMARY_WIDTH
    fr:SetWidth(width)
    local inner = width - 2 * SUMMARY_PAD - 8
    ns.summaryContent:SetWidth(inner)
    local h
    if ns.summaryDetails then
        h = RenderDetails(run, mineOnly, inner)
    else
        h = RenderBoard(run, mineOnly, inner)
    end
    ns.summaryContent:SetHeight(math.max(h, 1))
    local body = math.min(math.max(h, 20), SUMMARY_MAX_BODY)
    fr:SetHeight(LIST_TOP + 8 + body + SUMMARY_FOOT)
    -- another run or view starts at the top; a redraw of the same one (a new item won while you read) keeps the place
    local same = fr.drawnRun == run and fr.drawnDetails == ns.summaryDetails
    fr.drawnRun, fr.drawnDetails = run, ns.summaryDetails
    local scroll = same and (fr.scroll:GetVerticalScroll() or 0) or 0
    fr.scroll:SetVerticalScroll(math.min(scroll, math.max(0, h - body)))
    local unusable = 0
    for _, d in ipairs(run.drops) do
        if (not mineOnly or d.player.isSelf) and CantUse(d) then
            unusable = unusable + 1
        end
    end
    fr.count:SetText(ns.Count("items", count) .. (mineOnly and (" " .. ns.L("yours")) or "")
        .. (unusable > 0 and (SUMMARY_DOT .. ns.CODES.bad .. ns.L("ninja_footer", unusable) .. "|r") or ""))
    fr.detailsBtn:SetText(ns.summaryDetails and ns.L("board") or ns.L("details"))
    FitButton(fr.detailsBtn, fr.detailsBtn.minWidth)
    FitFooter(fr, width, ns.RunValue(run, mineOnly))
end

-- The game's red panel button with the dialog look; otherwise a dark button with an accent edge, skinned by
-- ElvUI / TukUI when they offer it. b.minWidth is the width a later SetText may grow from.
local function MakeButton(parent, text, width, styled)
    local dialog = styled
    if dialog == nil then
        dialog = parent ~= nil and parent.styled == true
    end
    if dialog then
        local ok, b = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
        if ok and b then
            b:SetSize(width, 22)
            b:SetText(text)
            b.minWidth = width
            FitButton(b, width)
            return b
        end
    end
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    local fs = MatchFont(b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"))
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(text)
    if ns.Brush.On() then
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        ns.Brush.Head(bg, 0.75)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        ns.Brush.Fill(hl, 1, 0.85, 0.5, 0.3)
    elseif not (ns.Theme and ns.Theme.SkinButton(b)) then
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        local edges = AddEdges(b, "BORDER", 1, 1, 1, 0.55)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        local function Paint()
            local r, g, bl = Accent()
            bg:SetColorTexture(r * 0.15, g * 0.15, bl * 0.15, 1)
            for _, e in ipairs(edges) do
                e:SetColorTexture(r, g, bl, 0.55)
            end
            hl:SetColorTexture(r, g, bl, 0.16)
        end
        Paint()
        ns.Theme.OnRestyle(Paint) -- a new accent color in the settings
    end
    b.minWidth = width
    FitButton(b, width)
    return b
end

local function SaveSummaryPos(self)
    self:StopMovingOrSizing()
    if self.setupSample then
        return -- the setup guide pins its sample next to itself: dragging it must not move the real summary
    end
    local point, _, relPoint, x, y = self:GetPoint(1)
    if ns.db and type(point) == "string" and type(x) == "number" and type(y) == "number" then
        if MonraScale then x, y = MonraScale.ToSaved(self, x, y) end
        ns.db.summaryPos = { point = point, relPoint = type(relPoint) == "string" and relPoint or point, x = x, y = y }
    end
end

local function PlaceSummaryFrame(fr)
    fr:ClearAllPoints()
    local p = ns.db and ns.db.summaryPos
    if type(p) == "table" and type(p.point) == "string" and type(p.relPoint) == "string"
        and type(p.x) == "number" and type(p.y) == "number" then
        local x, y = p.x, p.y
        if MonraScale then x, y = MonraScale.FromSaved(fr, x, y) end
        if pcall(fr.SetPoint, fr, p.point, UIParent, p.relPoint, x, y) then
            return
        end
        fr:ClearAllPoints()
    end
    fr:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
end

-- Dialog look: dialog border + dark background, a warm sheen under the header and a shade at the bottom.
-- Returns true, or nil when the backdrop could not be set. The header itself is the loot book's (ns.BookHeader).
local function DecorateDialog(fr)
    local ok = pcall(fr.SetBackdrop, fr, {
        bgFile = ART.dialogBg,
        edgeFile = ART.dialogEdge,
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 7, right = 7, top = 7, bottom = 7 },
    })
    if not ok then
        return nil
    end
    pcall(fr.SetBackdropColor, fr, 1, 1, 1, 0.96)
    pcall(fr.SetBackdropBorderColor, fr, 1, 0.93, 0.8, 1) -- a touch warmer than the stock grey
    local sheen = fr:CreateTexture(nil, "BACKGROUND", nil, 2)
    sheen:SetPoint("TOPLEFT", 7, -7)
    sheen:SetPoint("TOPRIGHT", -7, -7)
    sheen:SetHeight(72)
    Gradient(sheen, "VERTICAL", GOLD_R, GOLD_G, GOLD_B, 0, GOLD_R, GOLD_G, GOLD_B, 0.08)
    local shade = fr:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetPoint("BOTTOMLEFT", 7, 7)
    shade:SetPoint("BOTTOMRIGHT", -7, 7)
    shade:SetHeight(56)
    Gradient(shade, "VERTICAL", 0, 0, 0, 0.4, 0, 0, 0, 0)
    return true
end

-- Flat look: under a flat UI (EllesmereUI, ElvUI, TukUI) the window gets that UI's own panel; otherwise a dark
-- rectangle with a thin gold edge. The header is the loot book's (ns.BookHeader).
local function DecorateFlat(fr, themed)
    if themed then
        ns.Theme.Panel(fr)
    else
        local bg = fr:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.07, 0.09, 0.95)
        local edges = AddEdges(fr, "BORDER", GOLD_R, GOLD_G, GOLD_B, 0.8)
        local function Paint()
            local r, g, b = Accent()
            for _, e in ipairs(edges) do
                e:SetColorTexture(r, g, b, 0.8)
            end
        end
        Paint()
        if ns.Theme then
            ns.Theme.OnRestyle(Paint)
        end
    end
end

-- Sunken list panel: darker fill, an inner shadow under the top edge, dark top / sides and a faint light
-- bottom edge. Returns the scroll frame inside it.
local function MakeListPanel(fr)
    local panel = CreateFrame("Frame", nil, fr)
    panel:SetPoint("TOPLEFT", SUMMARY_PAD, -SUMMARY_TOP)
    panel:SetPoint("BOTTOMRIGHT", -SUMMARY_PAD, SUMMARY_FOOT)
    if ns.Brush.On() then -- the rows lie on the canvas itself, in no sunken box
        local scroll = CreateFrame("ScrollFrame", nil, panel)
        scroll:SetPoint("TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", -4, 4)
        return scroll
    end
    local fill = panel:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0, 0, 0, fr.styled and 0.42 or 0.22)
    local shadow = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
    shadow:SetPoint("TOPLEFT")
    shadow:SetPoint("TOPRIGHT")
    shadow:SetHeight(10)
    Gradient(shadow, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.45)
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, 1, 0, 0, 0, 0.7 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1, 1, 1, 1, 0.07 },
        { "TOPLEFT", "BOTTOMLEFT", 1, nil, 0, 0, 0, 0.45 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil, 0, 0, 0, 0.45 },
    }
    for _, e in ipairs(edges) do
        local t = panel:CreateTexture(nil, "BORDER")
        t:SetColorTexture(e[5], e[6], e[7], e[8])
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then t:SetWidth(e[3]) end
        if e[4] then t:SetHeight(e[4]) end
    end
    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -4, 4)
    return scroll
end

-- ----- slide-out from the pop-up button -----
-- The window slides out from under the button's edge like a drawer: downwards if there is room under it,
-- otherwise upwards. A clipping frame covers the screen from the button's edge outwards, so the window
-- starts fully hidden behind that edge and travels its full height. The button stays on top (higher
-- strata) and fades out during the slide. Without clipping support, or with no room to rest fully past
-- the edge, it falls back to a short fade-and-nudge.
local SLIDE_TIME = 0.32 -- long enough to read as a slide, short enough not to delay the user
local SLIDE_GAP = 14 -- room between the button and the window; above 12 so the title plate is never cut off
local SLIDE_NUDGE = 36 -- travel of the fallback fade-in
local slideClip -- clipping frame; false once we know the client cannot clip

local function SlideClip()
    if slideClip == nil then
        local f = CreateFrame("Frame", nil, UIParent)
        if f.SetClipsChildren then
            f:SetFrameStrata("HIGH")
            f:SetClipsChildren(true)
            f:Hide()
            slideClip = f
        else
            slideClip = false
        end
    end
    return slideClip or nil
end

-- Ends a running slide at once: final spot, back under UIParent, screen clamping and full alpha restored,
-- and the pop-up button (which was fading out) hidden and reset for its next appearance.
local function StopSlide(fr)
    local s = fr.slide
    if not s then
        return
    end
    fr.slide = nil
    fr:SetScript("OnUpdate", nil)
    if s.clip then
        fr:SetParent(UIParent) -- reparent before hiding the clip frame, or the window would hide with it
        fr:SetFrameStrata("HIGH")
        s.clip:Hide()
    end
    fr:SetClampedToScreen(true)
    fr:SetAlpha(1)
    s.place(0)
    local b = ns.summaryBtn
    if b then
        b:Hide()
        b:SetAlpha(1)
        b:EnableMouse(true)
    end
end

-- The roll window's panel (the UI's own under a flat UI) and a compact header: the emblem, the dungeon's name and
-- what this window is, under a wash of the accent color.
local function DressWindow(fr)
    -- (item icons keep the game's frame art on the Blizzard look)
    fr.styled = not (ns.Theme and ns.Theme.IsFlat())
    if ns.Theme then
        ns.Theme.Panel(fr)
    else
        DecorateFlat(fr)
    end
    ns.Brush.Dress(fr)
    local wash = fr:CreateTexture(nil, "BACKGROUND", nil, 2)
    wash:SetPoint("TOPLEFT", 3, -3)
    wash:SetPoint("TOPRIGHT", -3, -3)
    wash:SetHeight(HEAD - 3)
    local rule = fr:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", SUMMARY_PAD, -HEAD)
    rule:SetPoint("TOPRIGHT", -SUMMARY_PAD, -HEAD)
    rule:SetHeight(1)
    local function Paint()
        local r, g, b = Accent()
        if ns.Brush.On() then
            ns.Brush.Wash(wash, 0.66, 0.44, 0.13, 0.2)
            ns.Brush.Head(rule, 0.9)
            rule:SetHeight(4)
            return
        end
        Gradient(wash, "VERTICAL", r, g, b, 0.04, r, g, b, 0.22)
        Gradient(rule, "HORIZONTAL", r, g, b, 0.8, r, g, b, 0.1)
    end
    Paint()
    if ns.Theme then
        ns.Theme.OnRestyle(Paint) -- a new accent color in the settings
    end

    fr.emblem = fr:CreateTexture(nil, "ARTWORK")
    fr.emblem:SetSize(38, 38)
    fr.emblem:SetPoint("TOPLEFT", 8, -7)
    pcall(fr.emblem.SetTexture, fr.emblem, EMBLEM)

    local function Line(template, y, right)
        local fs = MatchFont(fr:CreateFontString(nil, "OVERLAY", template))
        fs:SetPoint("TOPLEFT", 52, y)
        fs:SetPoint("TOPRIGHT", right, y)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    if ns.Brush.On() then -- the dungeon's name stands on a stroke, as on the loot board
        local stroke = fr:CreateTexture(nil, "ARTWORK", nil, -2)
        stroke:SetPoint("TOPLEFT", 40, -5)
        stroke:SetSize(230, 28)
        ns.Brush.Head(stroke, 0.7)
    end
    fr.title = Line("GameFontNormalLarge", -11, -34)
    fr.title:SetTextColor(GOLD_R, GOLD_G, GOLD_B)
    fr.sub = Line("GameFontHighlightSmall", -31, -62)
    fr.sub:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    fr.dur = MatchFont(fr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    fr.dur:SetPoint("TOPRIGHT", -(SUMMARY_PAD + 4), -31)
    fr.dur:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
end

-- the list panel, raised under the summary's compact header
local function ListPanel(fr)
    local scroll = MakeListPanel(fr)
    local panel = scroll:GetParent()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", SUMMARY_PAD, -LIST_TOP)
    panel:SetPoint("BOTTOMRIGHT", -SUMMARY_PAD, SUMMARY_FOOT)
    return scroll
end

local function CreateSummaryFrame()
    local fr
    if BackdropTemplateMixin then
        local ok, f = pcall(CreateFrame, "Frame", SUMMARY_FRAME_NAME, UIParent, "BackdropTemplate")
        if ok then
            fr = f
        end
    end
    fr = fr or CreateFrame("Frame", SUMMARY_FRAME_NAME, UIParent)
    fr:SetSize(SUMMARY_WIDTH, 200)
    fr:SetFrameStrata("HIGH")
    fr:SetClampedToScreen(true)
    fr:SetMovable(true)
    fr:EnableMouse(true)
    fr:RegisterForDrag("LeftButton")
    fr:SetScript("OnDragStart", function(self)
        StopSlide(self)
        self:StartMoving()
    end)
    fr:SetScript("OnDragStop", SaveSummaryPos)
    fr:SetScript("OnHide", function(self)
        StopSlide(self)
        if not self:IsShown() then
            PlaceSummaryFrame(self) -- closed (not just hidden with the UI): the next plain open uses the remembered spot
        end
    end)
    fr:Hide()

    DressWindow(fr)

    local scroll = ListPanel(fr)
    ns.summaryContent = CreateFrame("Frame", nil, scroll)
    ns.summaryContent:SetSize(SUMMARY_WIDTH - 2 * SUMMARY_PAD - 8, 1)
    scroll:SetScrollChild(ns.summaryContent)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, (ns.summaryContent:GetHeight() or 0) - (self:GetHeight() or 0))
        local v = (self:GetVerticalScroll() or 0) - delta * 30
        self:SetVerticalScroll(math.min(math.max(v, 0), max))
    end)
    fr.scroll = scroll

    fr.count = MatchFont(fr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    fr.count:SetPoint("BOTTOMLEFT", SUMMARY_PAD + 4, 19)
    fr.count:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    fr.count:SetJustifyH("LEFT")
    fr.count:SetWordWrap(false)

    fr.value = MatchFont(fr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    fr.value:SetPoint("BOTTOMLEFT", SUMMARY_PAD + 4, 6)
    fr.value:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
    fr.value:SetJustifyH("LEFT")
    fr.value:SetWordWrap(false)

    local function Close()
        fr:Hide()
    end
    local close = MakeButton(fr, ns.L("close"), 80, false)
    close:SetPoint("BOTTOMRIGHT", -(SUMMARY_PAD + 2), 13)
    fr.closeBtn = close
    close:SetScript("OnClick", Close)
    fr.detailsBtn = MakeButton(fr, ns.L("details"), 80, false)
    fr.detailsBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
    fr.detailsBtn:SetScript("OnClick", function()
        ns.summaryDetails = not ns.summaryDetails
        ns.RenderSummary()
    end)
    local x = ns.Theme.CloseButton(fr) -- the roll window's X
    x:SetPoint("TOPRIGHT", -6, -6)
    x:SetScript("OnClick", Close)
    x.padSkip = true -- B closes the window

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, SUMMARY_FRAME_NAME) -- Esc closes it
    end
    if type(_G.MonraGamepad) == "table" and type(_G.MonraGamepad.AttachNav) == "function" then
        local padBar = _G.MonraGamepad.CreatePromptBar and _G.MonraGamepad.CreatePromptBar(fr, {
            { key = "A", label = "Select" },
            { key = "LT/RT", label = "Scroll" },
            { key = "B", label = "Close" },
        }, { height = 24, below = true })
        fr.gamepadNav = _G.MonraGamepad.AttachNav(fr, {
            promptBar = padBar,
            auto = true,
            onPage = function(delta)
                -- four notches of the wheel: the window's own limits and scroll bar apply
                local wheel = fr.scroll and fr.scroll:GetScript("OnMouseWheel")
                if wheel then wheel(fr.scroll, -delta * 4) end
            end,
            onCancel = Close,
        })
    end
    PlaceSummaryFrame(fr)
    if MonraScale then
        MonraScale.Register(fr, { fit = true, place = function()
            if not (fr.setupSample or fr.slide) then PlaceSummaryFrame(fr) end
        end })
    end
    return fr
end

-- origin = { left, right, top, bottom } of the button, already in UIParent units.
local function SlideOutFrom(fr, origin)
    -- everything below in the window's own units (the offsets of its SetPoint are in them)
    local scale = fr.GetScale and fr:GetScale() or 1
    origin = { left = origin.left / scale, right = origin.right / scale, top = origin.top / scale,
        bottom = origin.bottom / scale }
    local uiW, uiH = UIParent:GetWidth() / scale, UIParent:GetHeight() / scale
    local w, h = fr:GetWidth(), fr:GetHeight()
    local roomBelow, roomAbove = origin.bottom - SLIDE_GAP, uiH - origin.top - SLIDE_GAP
    local down
    if roomBelow >= h then
        down = true
    elseif roomAbove >= h then
        down = false
    else
        down = roomBelow >= roomAbove -- cramped both ways: use the larger side
    end
    -- Clip only when the window can rest fully past the edge; otherwise screen clamping would keep part of it
    -- behind the edge and that part would pop in when the clip ends.
    local clip = (down and roomBelow or roomAbove) >= h and SlideClip()
    local left = math.min(math.max((origin.left + origin.right) / 2 - w / 2, 0), math.max(uiW - w, 0))
    local anchor = down and "TOPLEFT" or "BOTTOMLEFT"
    local edge = down and origin.bottom or origin.top
    local endY = down and (edge - SLIDE_GAP) or (edge + SLIDE_GAP)
    local dist = clip and (h + SLIDE_GAP) or SLIDE_NUDGE -- with the clip it starts fully behind the edge
    local dir = down and 1 or -1 -- the window starts shifted towards the button, i.e. against its travel
    local function Place(offset)
        fr:ClearAllPoints()
        fr:SetPoint(anchor, UIParent, "BOTTOMLEFT", left, endY + dir * offset)
    end
    if clip then
        clip:ClearAllPoints()
        clip:SetPoint(anchor, UIParent, "BOTTOMLEFT", 0, edge * scale)
        clip:SetPoint(down and "BOTTOMRIGHT" or "TOPRIGHT", UIParent)
        clip:Show()
        fr:SetParent(clip)
        fr:SetFrameStrata("HIGH") -- reparenting may change the strata
        fr:SetClampedToScreen(false) -- the hidden start position may be off screen
    end
    local btn = ns.summaryBtn
    if btn then
        btn:EnableMouse(false) -- no second click or drag while it fades
    end
    fr.slide = { clip = clip, place = Place }
    Place(dist)
    fr:SetAlpha(clip and 1 or 0)
    local elapsed = 0
    fr:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + math.min(dt, 0.05) -- a long first frame (building the rows) must not skip the slide
        local t = math.min(elapsed / SLIDE_TIME, 1)
        local ease = 1 - (1 - t) ^ 4 -- quick start, soft landing
        Place(dist * (1 - ease))
        if not clip then
            self:SetAlpha(ease)
        end
        if btn then
            btn:SetAlpha(1 - t)
        end
        if t >= 1 then
            StopSlide(self)
        end
    end)
end

-- origin: the pop-up button's rect when opened from it; the window then slides out of it.
local function OpenSummary(run, origin)
    if not ns.summaryFrame then
        local ok, fr = pcall(CreateSummaryFrame)
        if not ok or not fr then
            if geterrorhandler and not ok then
                geterrorhandler()(fr)
            end
            return
        end
        ns.summaryFrame = fr
    end
    local fr = ns.summaryFrame
    ns.summaryShowing = run
    if run.id ~= "sample" then
        fr.setupSample = nil
        if not run.archived then
            ns.summaryLast = run -- neither the /wwt test sample nor an old run from the loot book replaces the last dungeon
        end
    end
    StopSlide(fr)
    fr.drawnRun = nil -- opened (again): from the top
    ns.RenderSummary()
    if origin and not fr:IsShown() then
        SlideOutFrom(fr, origin) -- the button stays up and fades out during the slide
    elseif ns.summaryBtn then
        ns.summaryBtn:Hide()
    end
    fr:Show()
end

-- A still copy of the window with the sample run, scaled to `width`, for the settings' picture cards: the same
-- dress, header, rows and footer as the real one. Returns the holder frame and its height at that width.
local function SummaryPicture(parent, mineOnly, width)
    local holder = CreateFrame("Frame", nil, parent)
    local fr = CreateFrame("Frame", nil, holder, BackdropTemplateMixin and "BackdropTemplate" or nil)
    fr:SetSize(SUMMARY_WIDTH, 200)
    fr:SetPoint("TOPLEFT", holder, "TOPLEFT")
    local scale = math.min(1, width / SUMMARY_WIDTH)
    fr:SetScale(scale)
    DressWindow(fr)

    local run = ns.Summary.SampleRun()
    fr.title:SetText(run.name)
    fr.sub:SetText(ns.L("loot_summary") .. SUMMARY_DOT .. ns.Count("players", run.rosterCount))
    fr.dur:SetText(FormatDuration(ns.RunLog.Duration(run)))
    local function Line(point, x, y, text)
        local fs = MatchFont(fr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
        fs:SetPoint(point, x, y)
        fs:SetText(text)
        fs:SetTextColor(MUTED_R, MUTED_G, MUTED_B)
        return fs
    end

    local scroll = ListPanel(fr)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(SUMMARY_WIDTH - 2 * SUMMARY_PAD - 8, 1)
    scroll:SetScrollChild(content)
    local rows = DrawInto(content, {}, function()
        return RenderBoard(run, mineOnly, SUMMARY_WIDTH - 2 * SUMMARY_PAD - 8)
    end)
    content:SetHeight(math.max(rows, 1))
    local height = LIST_TOP + 8 + math.max(rows, 20) + SUMMARY_FOOT
    fr:SetHeight(height)

    fr.count = Line("BOTTOMLEFT", SUMMARY_PAD + 4, 19,
        ns.Count("items", VisibleCount(run, mineOnly)) .. (mineOnly and (" " .. ns.L("yours")) or ""))
    fr.value = Line("BOTTOMLEFT", SUMMARY_PAD + 4, 6, "")
    fr.closeBtn = MakeButton(fr, ns.L("close"), 80, false)
    fr.closeBtn:SetPoint("BOTTOMRIGHT", -(SUMMARY_PAD + 2), 13)
    fr.detailsBtn = MakeButton(fr, ns.L("details"), 80, false)
    fr.detailsBtn:SetPoint("RIGHT", fr.closeBtn, "LEFT", -6, 0)
    FitFooter(fr, SUMMARY_WIDTH, ns.RunValue(run, mineOnly))

    -- a picture: clicks and the mouse go to the card under it
    local function Still(frame)
        if frame.EnableMouse then frame:EnableMouse(false) end
        for _, child in ipairs({ frame:GetChildren() }) do Still(child) end
    end
    Still(holder)

    local shown = math.ceil(height * scale)
    holder:SetSize(math.floor(SUMMARY_WIDTH * scale), shown)
    return holder, shown
end

-- ===== shared with the other files =====
ns.SummaryPicture = SummaryPicture
if MonraScale then MonraScale.OnChanged(function() SnapPixelLines() end) end
ns.AddEdges, ns.OpenSummary, ns.SnapPixelLines = AddEdges, OpenSummary, SnapPixelLines
-- the loot book window is dressed like this one
ns.SummaryChrome = { DecorateDialog = DecorateDialog, DecorateFlat = DecorateFlat, MakeButton = MakeButton,
    MakeListPanel = MakeListPanel, FitButton = FitButton }
