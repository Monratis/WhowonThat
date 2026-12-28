-- Monra - Who Won That: dungeon loot summary: pop-up button and opening rules.
local _, ns = ...

local ART, AddEdges, ClassColor, GOLD_B = ns.ART, ns.AddEdges, ns.ClassColor, ns.GOLD_B
local ItemTexture, ItemQualityColorRaw = ns.ItemTexture, ns.ItemQualityColorRaw
local GOLD_G, GOLD_R, Gradient, MUTED_B = ns.GOLD_G, ns.GOLD_R, ns.Gradient, ns.MUTED_B
local MUTED_G, MUTED_R, OpenSummary, Print = ns.MUTED_G, ns.MUTED_R, ns.OpenSummary, ns.Print
local SUMMARY_DOT, VisibleCount = ns.SUMMARY_DOT, ns.VisibleCount
local SummaryAccent, MatchFont = ns.SummaryAccent, ns.MatchFont

-- ----- the pop-up button -----
-- At the end of a dungeon the window does not pop up by itself: a small pulsing button appears (like a toast),
-- a click opens the summary, right-click dismisses it. Draggable (position remembered), gone after 10 minutes.
local SUMMARY_BTN_W, SUMMARY_BTN_H = 340, 100
local SUMMARY_BTN_MAX_W = 470 -- the button grows up to this for a long item name
local TEXT_LEFT = 18         -- margin left of the two text lines
local TILE = 62              -- the dungeon picture on the left
local TILE_LEFT = 12
local ROW_EYEBROW, ROW_TITLE, ROW_RULE, ROW_HINT, ROW_STATS = -10, -25, -50, -59, -77 -- row offsets from the top
local ITEM_ICON = 18         -- the won item's icon in front of the hint
local TEXT_SIDE = TEXT_LEFT + 24 -- room left of and right of the two text lines (without the picture)
local SUMMARY_BTN_SHOW = 25 -- seconds the pop-up stays (longer while the mouse is on it)
local summaryBtnToken = 0

local function StoreSummaryBtnPos(point, relPoint, x, y)
    if ns.db and type(point) == "string" and type(x) == "number" and type(y) == "number" then
        if MonraScale and ns.summaryBtn then x, y = MonraScale.ToSaved(ns.summaryBtn, x, y) end
        ns.db.summaryBtnPos = { point = point, relPoint = type(relPoint) == "string" and relPoint or point, x = x, y = y }
    end
end

local function SaveSummaryBtnPos(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    StoreSummaryBtnPos(point, relPoint, x, y)
end

local function PlaceSummaryButton(b)
    if b.moverOwned then
        return -- a UI addon's mover (ElvUI) keeps the anchor and the saved position
    end
    b:ClearAllPoints()
    local p = ns.db and ns.db.summaryBtnPos
    if type(p) == "table" and type(p.point) == "string" and type(p.relPoint) == "string"
        and type(p.x) == "number" and type(p.y) == "number" then
        local x, y = p.x, p.y
        if MonraScale then x, y = MonraScale.FromSaved(b, x, y) end
        if pcall(b.SetPoint, b, p.point, UIParent, p.relPoint, x, y) then
            return
        end
        b:ClearAllPoints()
    end
    b:SetPoint("TOP", UIParent, "TOP", 0, -12) -- right at the top edge, out of the way of the game view
end

local function BuildSummaryButton()
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local ok, b = pcall(CreateFrame, "Button", "WhoWonThatSummaryButton", UIParent, template)
    if not ok or not b then
        b = CreateFrame("Button", "WhoWonThatSummaryButton", UIParent)
    end
    b:SetSize(SUMMARY_BTN_W, SUMMARY_BTN_H)
    b:SetFrameStrata("FULLSCREEN_DIALOG")
    b:SetToplevel(true)
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    -- frame: the same dialog border + dark background as the window under Blizzard's look, the UI's own panel
    -- under a flat UI (EllesmereUI, ElvUI, TukUI), a flat gold edge if the art is missing
    local themed = ns.Theme ~= nil and ns.Theme.IsFlat()
    local ar, ag, ab = SummaryAccent()
    local styled = false
    if themed then
        ns.Theme.Panel(b)
    elseif b.SetBackdrop then
        styled = pcall(b.SetBackdrop, b, {
            bgFile = ART.dialogBg,
            edgeFile = ART.dialogEdge,
            tile = true, tileSize = 32, edgeSize = 18,
            insets = { left = 5, right = 5, top = 5, bottom = 5 },
        })
    end
    local edges
    if styled then
        pcall(b.SetBackdropColor, b, 1, 1, 1, 0.97)
        pcall(b.SetBackdropBorderColor, b, 1, 0.93, 0.8, 1)
    elseif not themed then
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.05, 0.04, 0.96)
        edges = AddEdges(b, "BORDER", GOLD_R, GOLD_G, GOLD_B, 0.85)
    end
    local inset = styled and 5 or 1
    local sheen = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    sheen:SetPoint("TOPLEFT", inset, -inset)
    sheen:SetPoint("TOPRIGHT", -inset, -inset)
    sheen:SetHeight(SUMMARY_BTN_H / 2)

    -- the dungeon's picture in a framed tile (hidden when the dungeon has none)
    b.tileFrame = CreateFrame("Frame", nil, b)
    b.tileFrame:SetSize(TILE, TILE)
    b.tileFrame:SetPoint("LEFT", b, "LEFT", TILE_LEFT, 0)
    b.tile = b.tileFrame:CreateTexture(nil, "ARTWORK")
    b.tile:SetPoint("TOPLEFT", 1, -1)
    b.tile:SetPoint("BOTTOMRIGHT", -1, 1)
    local tileEdges = AddEdges(b.tileFrame, "OVERLAY", GOLD_R, GOLD_G, GOLD_B, 0.9)
    b.tileFrame:Hide()

    -- small label above the name, so the pop-up reads as a headline + body rather than one flat line
    b.eyebrow = MatchFont(b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"))
    b.eyebrow:SetPoint("TOP", b, "TOP", 0, ROW_EYEBROW)
    b.eyebrow:SetJustifyH("CENTER")
    b.eyebrow:SetWordWrap(false)
    b.text = MatchFont(b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"))
    b.text:SetPoint("TOP", b, "TOP", 0, ROW_TITLE)
    b.text:SetJustifyH("CENTER")
    b.text:SetText(ns.L("loot_summary"))
    -- thin accent rule between the title and the hint, fading out at both ends
    local ruleL = b:CreateTexture(nil, "ARTWORK")
    ruleL:SetHeight(1)
    local ruleR = b:CreateTexture(nil, "ARTWORK")
    ruleR:SetHeight(1)
    b.ruleL, b.ruleR = ruleL, ruleR
    -- the won item's icon in front of the hint line
    b.itemFrame = CreateFrame("Frame", nil, b)
    b.itemFrame:SetSize(ITEM_ICON, ITEM_ICON)
    b.item = b.itemFrame:CreateTexture(nil, "ARTWORK")
    b.item:SetPoint("TOPLEFT", 1, -1)
    b.item:SetPoint("BOTTOMRIGHT", -1, 1)
    b.itemEdges = AddEdges(b.itemFrame, "OVERLAY", 1, 1, 1, 0.9)
    b.itemFrame:Hide()
    b.hint = MatchFont(b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    b.hint:SetPoint("TOP", b, "TOP", 0, ROW_HINT)
    b.hint:SetJustifyH("CENTER")
    b.stats = MatchFont(b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    b.stats:SetPoint("TOP", b, "TOP", 0, ROW_STATS)
    b.stats:SetJustifyH("CENTER")
    b.stats:SetWordWrap(false)
    b.text:SetWidth(SUMMARY_BTN_W - TEXT_SIDE)
    b.text:SetWordWrap(false)
    b.hint:SetWidth(SUMMARY_BTN_W - TEXT_SIDE)
    b.hint:SetWordWrap(false)
    b.hint:SetTextColor(1, 1, 1)
    b.stats:SetTextColor(MUTED_R, MUTED_G, MUTED_B)

    -- hover highlight and a slow shine sweeping across
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", inset, -inset)
    hl:SetPoint("BOTTOMRIGHT", -inset, inset)
    local function Paint()
        local r, g, bl = SummaryAccent()
        Gradient(sheen, "VERTICAL", r, g, bl, 0, r, g, bl, themed and 0.08 or 0.14)
        hl:SetColorTexture(r, g, bl, 0.12)
        Gradient(ruleL, "HORIZONTAL", r, g, bl, 0, r, g, bl, 0.7)
        Gradient(ruleR, "HORIZONTAL", r, g, bl, 0.7, r, g, bl, 0)
        b.eyebrow:SetTextColor(r, g, bl, 0.75)
        for _, e in ipairs(tileEdges) do
            e:SetColorTexture(r, g, bl, 0.9)
        end
        if themed then
            b.text:SetTextColor(r, g, bl)
        else
            b.text:SetTextColor(1, 0.86, 0.4)
        end
        if edges then
            for _, e in ipairs(edges) do
                e:SetColorTexture(r, g, bl, 0.85)
            end
        end
        MatchFont(b.text)
        MatchFont(b.hint)
        MatchFont(b.eyebrow)
        MatchFont(b.stats)
    end
    Paint()
    if ns.Theme then
        ns.Theme.OnRestyle(Paint)
    end
    local holder = CreateFrame("Frame", nil, b)
    holder:SetPoint("TOPLEFT", inset, -inset)
    holder:SetPoint("BOTTOMRIGHT", -inset, inset)
    if holder.SetClipsChildren then
        holder:SetClipsChildren(true)
    end
    local shine = holder:CreateTexture(nil, "ARTWORK", nil, 2)
    shine:SetSize(34, SUMMARY_BTN_H)
    shine:SetPoint("RIGHT", holder, "LEFT", 0, 0)
    Gradient(shine, "HORIZONTAL", 1, 1, 1, 0, 1, 0.95, 0.8, 0.22)
    shine:SetBlendMode("ADD")
    local sg = shine:CreateAnimationGroup()
    sg:SetLooping("REPEAT")
    local sm = sg:CreateAnimation("Translation")
    sm:SetOffset(SUMMARY_BTN_W + 40, 0)
    b.shineMove = sm
    sm:SetDuration(1)
    sm:SetStartDelay(2.5)
    b.shine = sg

    -- fade in
    local fade = b:CreateAnimationGroup()
    local fadeIn = fade:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.35)
    fadeIn:SetSmoothing("OUT")
    b.fade = fade

    b:SetScript("OnDragStart", function(self)
        if not self.moverOwned then
            self:SetMovable(true) -- LibEditMode sets movable=false when unselected
            self:StartMoving()
        end
    end)
    b:SetScript("OnDragStop", SaveSummaryBtnPos)
    b:SetScript("OnClick", function(self, button)
        if GameTooltip then
            GameTooltip:Hide()
        end
        if self.placing then
            self.placing = false
            self:Hide() -- the position was already saved when the drag ended
            Print(ns.L("btn_pos_saved"))
            return
        end
        if button ~= "LeftButton" or not self.run then
            self:Hide() -- right-click dismisses
            return
        end
        if self.run.id ~= "sample" then
            self:Hide()
            ns.SummaryCall(ns.LootBook.ShowRun, self.run) -- this run's page in the loot book: loot boss by boss
            return
        end
        local origin -- the /wwt test sample is not a saved run: it opens the summary window
        local l, r, t, bt = self:GetLeft(), self:GetRight(), self:GetTop(), self:GetBottom()
        if l and r and t and bt then
            local k = self:GetEffectiveScale() / UIParent:GetEffectiveScale() -- button units -> UIParent units
            origin = { left = l * k, right = r * k, top = t * k, bottom = bt * k }
        end
        OpenSummary(self.run, origin) -- hides the button, at once or at the end of the slide
    end)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Monra - Who Won That")
            if self.placing then
                GameTooltip:AddLine(ns.L("btn_tip_placing"), 1, 1, 1, true)
                GameTooltip:Show()
                return
            end
            GameTooltip:AddLine(ns.L("btn_tip_click"), 1, 1, 1, true)
            for i, e in ipairs(self.leaders or {}) do
                if i > 8 then
                    break
                end
                GameTooltip:AddDoubleLine(e.colored, ns.Count("items", e.count), 1, 1, 1, 0.8, 0.8, 0.8)
            end
            GameTooltip:AddLine(ns.L("btn_tip_dismiss"), 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    b:Hide()
    PlaceSummaryButton(b)
    if MonraScale then MonraScale.Register(b, { place = function() PlaceSummaryButton(b) end }) end
    return b
end

-- Builds the button on first use; nil if the client refuses it (the error is reported once).
local function EnsureSummaryButton()
    if not ns.summaryBtn then
        local ok, b = pcall(BuildSummaryButton)
        if ok and b and ns.PadBeside then ns.PadBeside(b) end
        if not ok or not b then
            if geterrorhandler and not ok then
                geterrorhandler()(b)
            end
            return nil
        end
        ns.summaryBtn = b
    end
    return ns.summaryBtn
end

local function ColoredName(p)
    local shown = ns.DisplayName(p.full)
    local c = p.class and ClassColor(p.class)
    if c then
        return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5),
            math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), shown)
    end
    return shown
end

-- The most valuable drop of the run (what the pop-up highlights): the highest price, or without prices the
-- highest quality; the later drop wins a tie. Only the player's own drops when the summary is set to "mine".
local function BestDrop(run, mineOnly)
    local best, bestPrice, bestQuality
    for _, d in ipairs(run.drops) do
        if not mineOnly or d.player.isSelf then
            local price = ns.ItemPrice(d.item) or 0
            local _, _, _, q = ItemQualityColorRaw(d.item)
            q = q or 0
            if not best or price > bestPrice or (price == bestPrice and q >= bestQuality) then
                best, bestPrice, bestQuality = d, price, q
            end
        end
    end
    return best, bestPrice
end

-- Winners of the run sorted by number of items: { name, colored (class-colored name), count }.
local function SummaryLeaders(run, mineOnly)
    local byPlayer, list = {}, {}
    for _, d in ipairs(run.drops) do
        local p = d.player
        if p and (not mineOnly or p.isSelf) then
            local e = byPlayer[p]
            if not e then
                local c = p.class and ClassColor(p.class)
                local shown = ns.DisplayName(p.full)
                local colored = shown
                if c then
                    colored = string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5),
                        math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), shown)
                end
                e = { name = shown, colored = colored, count = 0, order = p.order or 0 }
                byPlayer[p] = e
                list[#list + 1] = e
            end
            e.count = e.count + 1
        end
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.order < b.order
    end)
    return list
end

-- Sizes and places everything: the button widens (up to SUMMARY_BTN_MAX_W) so a long item name is not cut, and
-- the title, rule and hint line are centered in the space right of the dungeon's picture.
local function FitButtonWidth(b)
    local left = b.tileFrame:IsShown() and (TILE_LEFT + TILE + 12) or TEXT_LEFT
    local pad = left + TEXT_LEFT
    local iconRoom = b.itemFrame:IsShown() and (ITEM_ICON + 6) or 0
    local need = 0
    b.text:SetWidth(SUMMARY_BTN_MAX_W - pad) -- measured without the old limit
    b.hint:SetWidth(SUMMARY_BTN_MAX_W - pad - iconRoom)
    b.stats:SetWidth(SUMMARY_BTN_MAX_W - pad)
    need = math.max(b.text:GetStringWidth() or 0, (b.hint:GetStringWidth() or 0) + iconRoom,
        b.stats:GetStringWidth() or 0)
    local w = math.max(SUMMARY_BTN_W, math.min(SUMMARY_BTN_MAX_W, math.ceil(need) + pad + 8))
    b:SetWidth(w)
    local room = w - pad
    local mid = (left - TEXT_LEFT) / 2 -- the middle of the text area relative to the button's middle
    b.text:SetWidth(room)
    b.text:ClearAllPoints()
    b.text:SetPoint("TOP", b, "TOP", mid, ROW_TITLE)
    b.eyebrow:SetWidth(room)
    b.eyebrow:ClearAllPoints()
    b.eyebrow:SetPoint("TOP", b, "TOP", mid, ROW_EYEBROW)
    b.stats:SetWidth(room)
    b.stats:ClearAllPoints()
    b.stats:SetPoint("TOP", b, "TOP", mid, ROW_STATS)
    local hintW = math.min(room - iconRoom, math.ceil(b.hint:GetStringWidth() or 0) + 2)
    b.hint:SetWidth(hintW)
    b.hint:ClearAllPoints()
    b.hint:SetPoint("TOP", b, "TOP", mid + iconRoom / 2, ROW_HINT)
    b.itemFrame:ClearAllPoints()
    b.itemFrame:SetPoint("RIGHT", b.hint, "LEFT", -6, 0)
    b.ruleL:ClearAllPoints()
    b.ruleL:SetPoint("TOPLEFT", b, "TOPLEFT", left, ROW_RULE)
    b.ruleL:SetPoint("TOPRIGHT", b, "TOP", mid, ROW_RULE)
    b.ruleR:ClearAllPoints()
    b.ruleR:SetPoint("TOPLEFT", b, "TOP", mid, ROW_RULE)
    b.ruleR:SetPoint("TOPRIGHT", b, "TOPRIGHT", -TEXT_LEFT, ROW_RULE)
    if b.shineMove then
        b.shineMove:SetOffset(w + 40, 0)
    end
end

-- The dungeon's picture (the run's own icon), or nothing when it has none.
local function SetDungeonTile(b, run)
    local icon = run and run.icon
    local ok = false
    if type(icon) == "table" and icon.file then
        ok = pcall(b.tile.SetTexture, b.tile, icon.file)
        local c = icon.coords
        if ok and type(c) == "table" and #c == 4 then
            b.tile:SetTexCoord(c[1], c[2], c[3], c[4])
        elseif ok then
            b.tile:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        end
    end
    b.tileFrame:SetShown(ok)
end

-- The won item's small icon, its frame in the item's quality color.
local function SetItemIcon(b, link)
    if not link then
        b.itemFrame:Hide()
        return
    end
    b.item:SetTexture(ItemTexture(link))
    b.item:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local r, g, bl = ItemQualityColorRaw(link)
    for _, e in ipairs(b.itemEdges) do
        e:SetColorTexture(r or 1, g or 1, bl or 1, 0.95)
    end
    b.itemFrame:Show()
end

-- What the button says: the dungeon as title and, under it, the most valuable drop with its winner; below, the
-- run's value, item and player counts and its time.
local function SetButtonInfo(b, run, count)
    b.text:SetText(run.name or ns.L("loot_summary"))
    SetDungeonTile(b, run)
    local mine = ns.db and ns.db.summary == "mine"
    local best, price = BestDrop(run, mine)
    local hint
    if best then
        if best.player.isSelf then
            hint = ns.L("you_won", best.item)
        else
            hint = best.item .. SUMMARY_DOT .. ColoredName(best.player)
        end
    else
        hint = ns.Count("items", count)
    end
    b.hint:SetText(hint)
    b.eyebrow:SetText(ns.L("loot_summary"))
    local parts = {}
    if price and price > 0 then
        parts[#parts + 1] = ns.FormatMoney(price, 2)
    end
    parts[#parts + 1] = ns.Count("items", count)
    parts[#parts + 1] = ns.Count("players", run.rosterCount)
    local duration = ns.RunLog.Duration(run)
    if type(duration) == "number" and duration > 0 then
        parts[#parts + 1] = ns.FormatDuration(duration)
    end
    b.stats:SetText(table.concat(parts, SUMMARY_DOT))
    SetItemIcon(b, best and best.item or nil)
    FitButtonWidth(b)
end

ns.ShowSummaryButton = function(run)
    if ns.summaryFrame and ns.summaryFrame:IsShown() then
        OpenSummary(run) -- the window is already open: show this run in it, no button needed
        return
    end
    if not EnsureSummaryButton() then
        OpenSummary(run) -- no button possible: fall back to opening the window
        return
    end
    ns.summaryBtn.placing = false
    ns.summaryBtn.run = run
    local mine = ns.db and ns.db.summary == "mine"
    local n = VisibleCount(run, mine)
    local leaders = SummaryLeaders(run, mine)
    SetButtonInfo(ns.summaryBtn, run, n)
    ns.summaryBtn.leaders, ns.summaryBtn.itemCount = leaders, n
    if ns.summaryBtn:IsShown() then
        return
    end
    ns.summaryBtn:Show()
    ns.summaryBtn:Raise()
    ns.summaryBtn.fade:Play()
    if type(_G.QuestTrackerProAPI) == "table" and type(_G.QuestTrackerProAPI.RepositionToasts) == "function" then
        pcall(_G.QuestTrackerProAPI.RepositionToasts)
    end
    ns.summaryBtn.shine:Play()
    if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then
        pcall(PlaySound, SOUNDKIT.UI_EPICLOOT_TOAST)
    end
    summaryBtnToken = summaryBtnToken + 1
    local token = summaryBtnToken
    if C_Timer and C_Timer.After then
        local function Expire()
            if token ~= summaryBtnToken or not ns.summaryBtn:IsShown() then
                return
            end
            if ns.summaryBtn:IsMouseOver() then
                C_Timer.After(5, Expire) -- under the mouse: try again a bit later
                return
            end
            ns.summaryBtn:Hide()
        end
        C_Timer.After(SUMMARY_BTN_SHOW, Expire)
    end
end

-- Shows the button and keeps it until it is clicked (or the mover session ends), so it can be dragged
-- to its place without waiting for a dungeon to end.
local function ShowPlacementPreview()
    local b = EnsureSummaryButton()
    if not b or b.moverOwned then
        return nil
    end
    summaryBtnToken = summaryBtnToken + 1 -- cancels a pending auto-hide
    b.placing, b.run, b.leaders = true, nil, nil
    b.text:SetText(ns.L("loot_summary"))
    b.hint:SetText(ns.L("btn_placing_hint"))
    b.eyebrow:SetText("")
    b.stats:SetText("")
    b.tileFrame:Hide()
    b.itemFrame:Hide()
    FitButtonWidth(b)
    b:Show()
    b:Raise()
    b.shine:Play()
    return b
end

-- HideUIPanel called from an addon leaves taint behind in the game's panel bookkeeping, and the game menu's Exit Game
-- is then blocked and blamed on us. The game's own restricted code hides the window instead. The handler only holds a
-- reference to it: made a child of the window it would turn that window protected. Out of a fight only.
local hider
local function hideSecurely(frame)
    hider = hider or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    SecureHandlerSetFrameRef(hider, "theirs", frame)
    SecureHandlerExecute(hider, [[self:GetFrameRef("theirs"):Hide()]])
end

-- Settings panel "Move pop-up button".
local function MoveSummaryButton()
    if ns.summaryBtn and ns.summaryBtn.moverOwned then
        Print(ns.L("mover_use_ui"))
        return
    end
    if not ShowPlacementPreview() then
        return
    end
    local panel = _G.SettingsPanel
    -- (with the gamepad UI only the game's own close gives the D-pad back: the player closes the panel)
    if panel and panel:IsShown() and not ns.GamepadStyle() and not (InCombatLockdown and InCombatLockdown()) then
        hideSecurely(panel) -- the panel would cover the screen the button is placed on
    end
end

local function ClearSummaryButtonPos()
    if ns.db then
        ns.db.summaryBtnPos = nil
    end
    if ns.summaryBtn then
        PlaceSummaryButton(ns.summaryBtn)
    end
end

local function ResetSummaryButtonPos()
    if ns.summaryBtn and ns.summaryBtn.moverOwned then
        Print(ns.L("mover_reset_ui"))
        return
    end
    ClearSummaryButtonPos()
    Print(ns.L("btn_pos_reset"))
end

-- The global IsEncounterInProgress only exists while the game's deprecation fallbacks are loaded; the C_ call is the
-- one that stays.
local function EncounterInProgress()
    local check = (C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress) or IsEncounterInProgress
    return check and check() or false
end

local function InLockdown()
    return (InCombatLockdown and InCombatLockdown()) or EncounterInProgress()
end

local waitingRun, waitingAuto

-- Opens the window now, or once combat / the encounter is over. auto = opened by the end of the dungeon
-- (respects the option and needs at least one item); otherwise asked for with /wwt summary.
local function ShowSummaryWhenSafe(run, auto)
    if not run or not ns.db then
        return
    end
    if auto and (ns.db.summary == "off" or VisibleCount(run, ns.db.summary == "mine") == 0) then
        return
    end
    if InLockdown() then
        local first = waitingRun == nil
        waitingRun, waitingAuto = run, auto
        if first and C_Timer and C_Timer.After then
            local function Retry()
                if not waitingRun then
                    return
                end
                if InLockdown() then
                    C_Timer.After(2, Retry)
                    return
                end
                local r, a = waitingRun, waitingAuto
                waitingRun, waitingAuto = nil, nil
                ShowSummaryWhenSafe(r, a)
            end
            C_Timer.After(2, Retry)
        end
        return
    end
    if auto then
        ns.ShowSummaryButton(run)
    else
        OpenSummary(run)
    end
end

local function ShowSummarySoon(run, delay)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function() ShowSummaryWhenSafe(run, true) end)
    else
        ShowSummaryWhenSafe(run, true)
    end
end

-- /wwt summary: the current or the last run
local function SummaryCommand()
    local run = (ns.summaryRun and #ns.summaryRun.drops > 0) and ns.summaryRun or ns.summaryLast
    if not run then
        Print(ns.L("no_summary"))
        return
    end
    if InLockdown() then
        Print(ns.L("summary_after_combat"))
    end
    ShowSummaryWhenSafe(run, false)
end

-- ===== shared with the other files =====
ns.ShowSummarySoon, ns.ShowSummaryWhenSafe, ns.SummaryCommand = ShowSummarySoon, ShowSummaryWhenSafe, SummaryCommand
ns.MoveSummaryButton, ns.ResetSummaryButtonPos = MoveSummaryButton, ResetSummaryButtonPos
-- used by Movers.lua
ns.EnsureSummaryButton, ns.ShowPlacementPreview = EnsureSummaryButton, ShowPlacementPreview
ns.PlaceSummaryButton, ns.ClearSummaryButtonPos = PlaceSummaryButton, ClearSummaryButtonPos
ns.StoreSummaryBtnPos = StoreSummaryBtnPos
ns.SUMMARY_BTN_W, ns.SUMMARY_BTN_H = SUMMARY_BTN_W, SUMMARY_BTN_H
