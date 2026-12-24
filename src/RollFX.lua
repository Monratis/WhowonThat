-- Who Won That: rarity effects shared by the roll window, the roll buttons and the loot toast.
-- The rarer (or the more valuable on the auction house) an item, the more its roll shows - but always quietly and in
-- the item's own quality color: every step keeps what the step below has and adds one visible thing.
--   poor: a crown only          common: light behind the icon uncommon: light sweeps the winner, an outline
--   rare: the icon glows, the winner is marked              epic: the rest dims, a soft bloom behind the icon
--   legendary: the name fades in, slow rays behind the icon
-- A price from a price addon raises the step: 100 gold or more by one, 500 gold or more to at least epic.
-- Nothing here shakes or strobes; a pulse is never faster than 1.4 seconds, and every effect ends in a calm state.
-- Every effect stays inside its own frame: nothing grows over the screen or darkens the world around it.
local _, ns = ...

local PlainNumber, TrySetFile = ns.PlainNumber, ns.TrySetFile

local COIN = "Interface\\MoneyFrame\\UI-GoldIcon"
local RAYS = "Interface\\Cooldown\\starburst"
-- our own wide rays, fading out before their edge: the game's starburst is cut square at this size
local BIG_RAYS = "Interface\\AddOns\\WhoWonThat\\media\\rays"
local GOLD = 10000 -- copper
local WORTH_GOLD, RICH_GOLD, TREASURE_GOLD = 20, 100, 500

-- One table per step (index = power 0 .. 5).
--   spin: seconds the deciding number spins     hold: extra seconds the result stays on screen
--   wash: alpha of the quality wash in the header (breathe: it slowly breathes)
--   burst: peak alpha of the light behind the icon at the win
--   outline: alpha of the quality colored line around the winner's row
local TIERS = {
    [0] = { power = 0, spin = 0.95, hold = 0, wash = 0.06, burst = 0, },
    [1] = { power = 1, spin = 1.35, hold = 0, wash = 0.10, burst = 0.5, tint = true },
    [2] = { power = 2, spin = 1.50, hold = 0, wash = 0.14, burst = 0.5, tint = true,
        sweep = true, outline = 0.55 },
    [3] = { power = 3, spin = 1.70, hold = 1, wash = 0.18, burst = 0.65, tint = true,
        sweep = true, outline = 0.7, mark = true, iconGlow = true },
    [4] = { power = 4, spin = 1.95, hold = 2, wash = 0.26, breathe = true, burst = 0.85, 
        tint = true, outline = 0.85, sweep = true, mark = true, iconGlow = true, dim = true, edge = true },
    [5] = { power = 5, spin = 2.40, hold = 4, wash = 0.30, breathe = true, burst = 1, 
        tint = true, outline = 1, sweep = true, mark = true, iconGlow = true, dim = true, edge = true,
        rays = true, reveal = true },
}

-- value band of a price in copper: 0 none / cheap, 1 worth a look, 2 rich, 3 a treasure
local function ValueBand(copper)
    if not PlainNumber(copper) then
        return 0
    elseif copper >= TREASURE_GOLD * GOLD then
        return 3
    elseif copper >= RICH_GOLD * GOLD then
        return 2
    elseif copper >= WORTH_GOLD * GOLD then
        return 1
    end
    return 0
end

local function PriceOf(link)
    if not ns.ItemPrice then
        return nil
    end
    local ok, price = pcall(ns.ItemPrice, link)
    return ok and PlainNumber(price) and price or nil
end

-- The look of an item's roll: the step (TIERS entry), the quality color, the effect color (the quality color made
-- bright enough to glow; white items use the UI's accent), the price and its band.
local function Look(link)
    local r, g, b, q = ns.ItemQualityColorRaw(link)
    q = PlainNumber(q) and math.max(0, math.min(5, q)) or 1
    local price = PriceOf(link)
    local band = ValueBand(price)
    local power = q
    if band >= 2 then
        power = math.min(5, power + 1)
    end
    if band >= 3 then
        power = math.max(power, 4)
    end
    local fr, fg, fb = r + (1 - r) * 0.25, g + (1 - g) * 0.25, b + (1 - b) * 0.25
    if q == 1 then
        fr, fg, fb = ns.Theme.Accent()
    end
    return { tier = TIERS[power], quality = q, r = r, g = g, b = b, fr = fr, fg = fg, fb = fb,
        price = price, band = band }
end

-- ===== animation helpers (every one is optional: a client without an animation type just skips it) =====
local function NewAnim(region)
    if not region.CreateAnimationGroup then
        return nil
    end
    local ok, g = pcall(region.CreateAnimationGroup, region)
    return ok and g or nil
end

local function AddAnim(g, kind, duration, smoothing, order)
    local ok, a = pcall(g.CreateAnimation, g, kind)
    if not ok or not a then
        return nil
    end
    a:SetDuration(duration)
    if a.SetSmoothing then
        pcall(a.SetSmoothing, a, smoothing or "OUT")
    end
    if order and a.SetOrder then
        pcall(a.SetOrder, a, order)
    end
    return a
end

local function ScaleBetween(a, from, to, origin)
    if a and a.SetScaleFrom and a.SetScaleTo then
        a:SetScaleFrom(from, from)
        a:SetScaleTo(to, to)
        if origin and a.SetOrigin then
            pcall(a.SetOrigin, a, origin, 0, 0)
        end
    end
end

-- grows in from `from` times its size while fading in (or keeping opacity for already-visible text)
local function MakePop(region, from, duration, keepAlpha, origin)
    local g = NewAnim(region)
    if not g then
        return nil
    end
    if from ~= 1 then
        ScaleBetween(AddAnim(g, "Scale", duration), from, 1, origin)
    end
    if not keepAlpha then
        local a = AddAnim(g, "Alpha", duration * 0.6)
        if a then
            a:SetFromAlpha(0)
            a:SetToAlpha(1)
        end
    end
    return g
end

-- a region resting invisible that lights up and fades out
local function MakeFlash(region, peak, duration, scaleFrom, scaleTo)
    region:SetAlpha(0)
    local g = NewAnim(region)
    if not g then
        return nil
    end
    local a = AddAnim(g, "Alpha", duration)
    if a then
        a:SetFromAlpha(peak)
        a:SetToAlpha(0)
    end
    if scaleFrom then
        ScaleBetween(AddAnim(g, "Scale", duration), scaleFrom, scaleTo)
    end
    return g
end

local function Play(g)
    if g then
        g:Stop()
        g:Play()
    end
end

-- ===== number drum: a new number drops into its box like a slot machine reel =====
-- Purely cosmetic: row.num always holds the real number (only hidden while the drum turns); row.drumIn and
-- row.drumOut are the two texts that move inside row.box, which clips them.
local DRUM_H = 22

local function StopDrum(row)
    if not row.drumAt then
        return
    end
    row.drumAt = nil
    row.glass:Hide()
    row.drumIn:Hide()
    row.drumOut:Hide()
    row.num:SetAlpha(1)
end

-- One frame; false once the drum stands still.
local function StepDrum(row, now)
    if not row.drumAt then
        return false
    end
    local k = math.max(0, (now - row.drumAt) / row.drumTime)
    if k >= 1 then
        StopDrum(row)
        return false
    end
    local at = k
    if row.drumBounce then -- the last number overshoots a little and settles
        local t = k - 1
        at = 1 + t * t * (2.7 * t + 1.7)
    end
    row.drumIn:ClearAllPoints()
    row.drumIn:SetPoint("RIGHT", row.box, "RIGHT", 0, DRUM_H * (1 - at))
    row.drumOut:ClearAllPoints()
    row.drumOut:SetPoint("RIGHT", row.box, "RIGHT", 0, -DRUM_H * at)
    return true
end

-- row.num already shows the new number in its color; `from` is the one leaving
local function RollDrum(row, from, duration, delay, bounce)
    local r, g, b = row.num:GetTextColor()
    row.drumIn:SetText(row.num:GetText())
    row.drumOut:SetText(from or "")
    row.drumIn:SetTextColor(r, g, b)
    row.drumOut:SetTextColor(r, g, b)
    row.drumAt, row.drumTime, row.drumBounce = GetTime() + (delay or 0), duration, bounce
    row.drumIn:Show()
    row.drumOut:Show()
    row.num:SetAlpha(0)
    row.glass:Show()
    StepDrum(row, GetTime())
end

-- ===== somebody rolled 100: the game's own legendary loot alert, with a fountain of gold =====
-- Somebody rolled 1: its opposite. The same alert drained of colour, the ring closes in instead of bursting out
-- and tarnished coins just drop.
local HUNDRED_TIME = 5
local HUNDRED_W, HUNDRED_H = 302, 119 -- the size of the game's legendary alert
local MEDAL_X, MEDAL_Y = 74, -58      -- the middle of its icon frame, from the top left corner
local TEXT_X, TEXT_Y = 194, -65       -- the middle of its name plate
local COINS = 26
-- the name plate inside the alert's art (from the top left corner), where the fine details live
local PLATE_L, PLATE_R, PLATE_T, PLATE_B = 112, 279, -47, -86
-- our own soft textures: the game's stars turn into little crosses at these sizes
local GLINT = "Interface\\AddOns\\WhoWonThat\\media\\glint"
local GLOW = "Interface\\AddOns\\WhoWonThat\\media\\glow"
local TAIL, TWINKLES, EMBERS = 26, 7, 14
-- The cracks of the 1: three painted breaks (media/crack1..3, drawn over the same rect of the alert), one after another
local CRACK = "Interface\\AddOns\\WhoWonThat\\media\\crack"
local CRACK_X, CRACK_Y, CRACK_W, CRACK_H = 104, -38, 184, 58
local CRACK_AT = { 0.45, 0.8, 1.2 }
local MULTI = 1.15 -- two or more of the same number: a bigger alert
local WAVE = 2.3   -- and its coins keep coming, one wave after another
local TEXT_W = 166 -- the room on the name plate
-- the list that unfolds under the alert from the second number on
local LIST_ROWS, LIST_H, LIST_W, LIST_X = 6, 21, 204, 170

-- One layer of the alert: the game's atlas, or nothing on a client without it.
local function Art(frame, layer, sub, atlas, w, h, x, y, add)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    if not (t.SetAtlas and pcall(t.SetAtlas, t, atlas)) then
        return nil
    end
    t:SetSize(w, h)
    t:SetPoint("CENTER", frame, "TOPLEFT", x, y)
    if add then
        t:SetBlendMode("ADD")
    end
    return t
end

local function Light(frame, file, layer, sub, r, g, b)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    if not TrySetFile(t, file) then
        t:SetColorTexture(r, g, b, 1)
    end
    t:SetBlendMode("ADD")
    t:SetVertexColor(r, g, b)
    t:Hide()
    return t
end

local function NewDetails(h, frame, fail)
    h.spark, h.twinkles, h.embers, h.cracks = {}, {}, {}, {}
    if not fail then -- a spark with a tail running round the plate's frame, and glints that wink
        for i = 1, TAIL do
            local head = i == 1
            h.spark[i] = Light(frame, head and GLINT or GLOW, "ARTWORK", head and 4 or 3, 1,
                head and 0.97 or 0.88 - i * 0.012, head and 0.8 or 0.55 - i * 0.015)
        end
        for i = 1, TWINKLES do
            h.twinkles[i] = Light(frame, GLINT, "OVERLAY", 7, 1, 0.93, 0.66)
        end
        return
    end
    for i = 1, EMBERS do -- dying embers sinking off the plate, some hot, some nearly ash
        h.embers[i] = Light(frame, GLOW, "ARTWORK", 3, 1, i % 3 == 0 and 0.62 or 0.28, i % 3 == 0 and 0.3 or 0.12)
    end
    for i, at in ipairs(CRACK_AT) do
        local crack = { at = at }
        for k, key in ipairs({ "base", "heat" }) do -- the painted break, and itself again as added light
            local t = frame:CreateTexture(nil, "ARTWORK", nil, 3 + k)
            if TrySetFile(t, CRACK .. i) then
                t:SetSize(CRACK_W, CRACK_H)
                t:SetPoint("TOPLEFT", frame, "TOPLEFT", CRACK_X, CRACK_Y)
                if key == "heat" then
                    t:SetBlendMode("ADD")
                end
                t:Hide()
                crack[key] = t
            end
        end
        h.cracks[#h.cracks + 1] = crack.base and crack.heat and crack or nil
    end
end

-- a point `d` along the plate's frame, clockwise from its top left corner
local function OnPlate(d)
    local w, t = PLATE_R - PLATE_L, PLATE_T - PLATE_B
    d = d % (2 * (w + t))
    if d < w then
        return PLATE_L + d, PLATE_T
    elseif d < w + t then
        return PLATE_R, PLATE_T - (d - w)
    elseif d < 2 * w + t then
        return PLATE_R - (d - w - t), PLATE_B
    end
    return PLATE_L, PLATE_B + (d - 2 * w - t)
end

local function Put(h, t, x, y, size, alpha)
    t:SetSize(size, size)
    t:ClearAllPoints()
    t:SetPoint("CENTER", h.frame, "TOPLEFT", x, y)
    t:SetAlpha(math.max(0, math.min(1, alpha)))
    t:Show()
end

local function StepDetails(h, since)
    local out = math.max(0, math.min(1, (HUNDRED_TIME - since) / 0.8))
    for i, t in ipairs(h.spark) do
        if since > 0.25 then
            -- the dots sit close enough to read as one streak of light
            local x, y = OnPlate((since - 0.25) * 190 - (i - 1) * 2.6)
            local k = 1 - (i - 1) / TAIL
            if i == 1 then
                Put(h, t, x, y, 34 + 5 * math.sin(since * 17), out)
            else
                Put(h, t, x, y, 3 + 8 * k, 0.75 * k * k * out)
            end
        else
            t:Hide()
        end
    end
    for i, t in ipairs(h.twinkles) do
        -- each one winks on its own beat, somewhere else on the frame every time
        local beat = since * 0.85 + i * 0.41
        local phase = beat % 1.4
        local k = phase < 0.7 and math.sin(math.pi * phase / 0.7) ^ 2 or 0
        -- its own stretch of the frame (they never bunch up), a little further along on every wink
        local x, y = OnPlate((i - 1) * 59 + (math.floor(beat / 1.4) * 23) % 40)
        Put(h, t, x, y, 6 + (i % 3 == 0 and 24 or 15) * k, k * out)
        if t.SetRotation then
            pcall(t.SetRotation, t, (phase - 0.35) * (i % 2 == 0 and 1.1 or -1.1))
        end
    end
    for i, c in ipairs(h.cracks) do
        local age = since - c.at
        c.base:SetShown(age >= 0)
        c.heat:SetShown(age >= 0)
        if age >= 0 then
            local flare = math.max(0, 1 - age / 0.4) -- white hot as it breaks, then it smoulders
            c.base:SetAlpha(math.min(1, age / 0.08) * (0.82 + 0.18 * flare) * out)
            c.heat:SetAlpha(math.min(1, 0.1 + 0.14 * math.sin(since * 3.4 + i * 2.1) + flare) * out)
        end
    end
    for i, t in ipairs(h.embers) do
        local k = (since * (0.34 + (i % 5) * 0.07) + i * 0.173) % 1
        local x = PLATE_L + (i * 47) % (PLATE_R - PLATE_L) + math.sin(since * 2.3 + i) * (2 + 4 * k)
        local flicker = 0.75 + 0.25 * math.sin(since * 11 + i * 2)
        Put(h, t, x, PLATE_B - k * (26 + i % 4 * 9), (9 + i % 3 * 3) * (1 - 0.6 * k),
            math.sin(math.pi * k) * flicker * out * math.max(0, math.min(1, (since - 0.5) / 0.5)))
    end
end

local function Drain(t, r, g, b)
    if t then
        if t.SetDesaturated then
            t:SetDesaturated(true)
        end
        t:SetVertexColor(r, g, b)
    end
end

-- text(size) makes a font string on the frame in the window's own font; `fail` builds the roll of 1
local function NewHundred(frame, text, fail)
    local h = { frame = frame, coins = {}, fail = fail }
    local cx, cy = HUNDRED_W / 2, -HUNDRED_H / 2
    frame:SetSize(HUNDRED_W, HUNDRED_H)
    -- only for two or more: rays turning behind the number and a second ring
    h.rays = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    if TrySetFile(h.rays, BIG_RAYS) then
        h.rays:SetBlendMode("ADD")
        h.rays:SetSize(360, 360)
        h.rays:SetPoint("CENTER", frame, "TOPLEFT", MEDAL_X, MEDAL_Y)
        if fail then
            h.rays:SetVertexColor(0.7, 0.05, 0.05)
        else
            h.rays:SetVertexColor(1, 0.7, 0.15)
        end
    end
    h.rays:Hide()
    h.ring2 = Art(frame, "BACKGROUND", 4, "LegendaryToast-ring1", 131, 176, MEDAL_X, MEDAL_Y)
    h.glow = Art(frame, "BACKGROUND", 1, "LegendaryToast-OrangeStarglow", 190, 190, MEDAL_X, MEDAL_Y, true)
    h.sparks = Art(frame, "BACKGROUND", 2, "LegendaryToast-particles1", 124, 170, MEDAL_X, MEDAL_Y)
    h.ring = Art(frame, "BACKGROUND", 3, "LegendaryToast-ring1", 131, 176, MEDAL_X, MEDAL_Y)
    h.back = Art(frame, "BORDER", 0, "LegendaryToast-background", HUNDRED_W, HUNDRED_H, cx, cy)
    if not h.back then -- no such art: a plain dark plate
        h.back = frame:CreateTexture(nil, "BORDER")
        h.back:SetAllPoints()
        if fail then
            h.back:SetColorTexture(0.06, 0.06, 0.08, 0.97)
        else
            h.back:SetColorTexture(0.12, 0.06, 0.01, 0.97)
        end
    end
    h.flash = Art(frame, "ARTWORK", 1, "LegendaryToast-background", HUNDRED_W, HUNDRED_H, cx, cy, true)
    local well = frame:CreateTexture(nil, "BORDER", nil, 2) -- dark inside the icon frame, behind the number
    well:SetSize(46, 46)
    well:SetPoint("CENTER", frame, "TOPLEFT", MEDAL_X, MEDAL_Y)
    if fail then
        well:SetColorTexture(0.07, 0.01, 0.01, 1)
    else
        well:SetColorTexture(0.1, 0.04, 0, 1)
    end
    h.number = text(24)
    h.number:SetPoint("CENTER", frame, "TOPLEFT", MEDAL_X, MEDAL_Y)
    h.number:SetText(fail and "1" or "100")
    h.title = text(15)
    h.title:SetPoint("CENTER", frame, "TOPLEFT", TEXT_X, TEXT_Y + 8)
    if fail then
        h.number:SetTextColor(0.95, 0.2, 0.15)
        h.title:SetTextColor(0.66, 0.68, 0.74)
    else
        h.number:SetTextColor(1, 0.82, 0.2)
        h.title:SetTextColor(1, 0.55, 0.05)
    end
    h.sub = text(11)
    h.sub:SetPoint("CENTER", frame, "TOPLEFT", TEXT_X, TEXT_Y - 10)
    for i = 1, COINS * 2 do
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, 5) -- behind the plate: never across the words
        if not TrySetFile(t, COIN) then
            t:SetColorTexture(1, 0.8, 0.2, 1)
        end
        if fail then
            Drain(t, 0.55, 0.45, 0.4)
        end
        t:Hide()
        h.coins[i] = t
    end
    if fail then
        Drain(h.glow, 0.75, 0.08, 0.08) -- the only colour left: a dull red behind the number
        Drain(h.sparks, 0.45, 0.45, 0.5)
        Drain(h.ring, 0.8, 0.15, 0.15)
        Drain(h.ring2, 0.8, 0.15, 0.15)
        Drain(h.back, 0.55, 0.57, 0.66)
        Drain(h.flash, 0.35, 0.38, 0.5)
    end
    NewDetails(h, frame, fail)
    h.rows, h.born, h.shown, h.extra = {}, {}, 0, 0
    for i = 1, LIST_ROWS do
        local row = {}
        row.bg = frame:CreateTexture(nil, "BORDER", nil, 1)
        row.bg:SetSize(LIST_W, LIST_H - 1)
        row.bg:SetColorTexture(fail and 0.06 or 0.13, fail and 0.06 or 0.07, fail and 0.08 or 0.01, 0.99)
        row.edge = frame:CreateTexture(nil, "BORDER", nil, 2)
        row.edge:SetSize(LIST_W, 1)
        row.edge:SetPoint("TOP", row.bg, "BOTTOM")
        row.edge:SetColorTexture(fail and 0.55 or 1, fail and 0.14 or 0.72, fail and 0.12 or 0.15, 0.85)
        row.name = text(12)
        row.name:SetPoint("LEFT", row.bg, "LEFT", 10, 0)
        row.num = text(12)
        row.num:SetPoint("RIGHT", row.bg, "RIGHT", -10, 0)
        for _, region in pairs(row) do
            region:Hide()
        end
        h.rows[i] = row
    end
    frame:Hide()
    return h
end

-- Each row slides in from the left into its own place and fades in (never across another row's words); `extra` is
-- how tall the list is right now.
local function StepList(h, now)
    local extra = 0
    for i = 1, h.shown do
        local k = math.min(1, math.max(0, (now - h.born[i]) / 0.35))
        local ease = 1 - (1 - k) ^ 3
        local row = h.rows[i]
        row.bg:ClearAllPoints()
        row.bg:SetPoint("TOP", h.frame, "TOPLEFT", LIST_X - (1 - ease) * 46, -(HUNDRED_H - 14) - (i - 1) * LIST_H)
        for _, region in pairs(row) do
            region:SetAlpha(ease)
        end
        extra = extra + LIST_H * ease
    end
    h.extra = extra
end

-- names: who has the number, in the order they are shown (nil or empty: no list)
local function SetList(h, names, number)
    local count = names and #names or 0
    local shown = math.min(count, LIST_ROWS)
    local now = GetTime()
    for i, row in ipairs(h.rows) do
        local on = i <= shown
        if on then
            h.born[i] = h.born[i] or now + 0.16 * math.max(0, i - h.shown - 1)
            local more = i == LIST_ROWS and count > LIST_ROWS
            ns.Theme.SetFont(row.name, 12, true)
            row.name:SetText(more and ("+" .. (count - LIST_ROWS + 1)) or names[i])
            row.name:SetTextColor(0.93, 0.9, 0.84)
            ns.Theme.SetFont(row.num, 12, true)
            row.num:SetText(more and "" or number)
            row.num:SetTextColor(1, h.fail and 0.35 or 0.82, h.fail and 0.3 or 0.2)
        else
            h.born[i] = nil
        end
        for _, region in pairs(row) do
            region:SetShown(on)
        end
    end
    h.shown = shown
    h.reserve = shown * LIST_H
end

local function StopHundred(h)
    h.at, h.next, h.owner = nil, nil, nil
    h.born, h.shown, h.extra, h.reserve = {}, 0, 0, 0
    h.frame:Hide()
end

local function Fade(t, a)
    if t then
        t:SetAlpha(math.max(0, math.min(1, a)))
    end
end

-- the higher the level (each further 100 or 1 on the item), the faster the waves come
local function Wave(h)
    return math.max(1.3, WAVE - 0.4 * math.max(0, (h.level or 1) - 2))
end

-- what only two or more of the same number get: turning rays, and a second ring every wave
local function StepMulti(h, since)
    local wave, over = Wave(h), math.max(0, h.level - 2) -- `over`: how far past "double" it went
    if not h.multi then
        h.rays:Hide()
        Fade(h.ring2, 0)
        return
    end
    h.rays:Show()
    h.rays:SetAlpha(math.min(1, 0.6 + 0.2 * over) * math.max(0, math.min(1, since / 0.6, (HUNDRED_TIME - since) / 1.5)))
    if h.rays.SetRotation then
        pcall(h.rays.SetRotation, h.rays, since * (h.fail and -0.25 or 0.35) * (1 + over))
    end
    if h.ring2 then
        local k = ((since + wave - 0.3) % wave) / 1.1
        if since > 0.3 and k < 1 then
            local size = h.fail and (1.9 - 1.3 * k) or (0.6 + 1.4 * k)
            h.ring2:SetSize(131 * size, 176 * size)
            Fade(h.ring2, (1 - k) * 0.9)
        else
            Fade(h.ring2, 0)
        end
    end
end

-- One coin. The first `COINS` burst from the number; with two or more the rest rain or burst from the far side, and
-- every coin comes again each wave.
local function StepCoin(h, t, i, since, floor)
    local fall = since - 0.12 - (i % 9) * 0.07
    if h.multi and fall > 0 and since < HUNDRED_TIME - 1.6 then
        fall = fall % Wave(h)
    end
    local extra = i > COINS
    local from = extra and 228 or MEDAL_X
    local vx = ((i * 61) % 101 - 50) * 3.2
    local vy = 110 + (i * 37) % 130
    local y = MEDAL_Y + vy * fall - 300 * fall * fall
    if h.fail then -- no fountain: they slip out and drop (the extra ones as a rain across the whole alert)
        from = extra and (20 + (i * 53) % 262) or MEDAL_X
        vx, y = extra and 0 or vx * 0.45, MEDAL_Y - 30 - vy * 0.2 * fall - 220 * fall * fall
    end
    if fall > 0 and y > -floor and (h.multi or not extra) then
        local size = 13 + i % 3 * 3
        t:SetSize(math.max(2, size * math.abs(math.cos(fall * (h.fail and 3 or 8) + i))), size) -- a flipping coin
        t:ClearAllPoints()
        t:SetPoint("CENTER", h.frame, "TOPLEFT", from + vx * fall, y)
        t:Show()
    else
        t:Hide()
    end
end

-- The 1 does not slam in like the 100: the digit falls into its frame and bounces once.
local function StepDigit(h, since)
    local k, off = math.min(1, since / 0.55), 0
    if k < 0.7 then
        off = 30 * (1 - (k / 0.7) ^ 2)
    elseif k < 1 then
        off = 5 * math.sin(math.pi * (k - 0.7) / 0.3)
    end
    h.number:ClearAllPoints()
    h.number:SetPoint("CENTER", h.frame, "TOPLEFT", MEDAL_X, MEDAL_Y + off)
    h.number:SetAlpha(math.min(1, since / 0.2))
end

-- floor: how far below the alert's top the coins may fall
local function StepHundred(h, now, floor)
    if not h.at then
        return false
    end
    local since = now - h.at
    if since >= HUNDRED_TIME then
        StopHundred(h)
        return false
    end
    local punch = math.max(0, 1 - since / 0.28) -- it slams in a little large (a 1 creeps up from small)
    local leave = math.max(0, 1 - (HUNDRED_TIME - since) / 0.8) -- it draws back a little as it fades away
    local size = h.multi and math.min(1.27, MULTI + 0.06 * (h.level - 2)) or 1
    local slam = h.fail and -0.18 or math.min(0.45, 0.22 + 0.09 * (h.level - 1))
    -- the alerts over the game follow the shared Monra size (a picture of one does not)
    if MonraScale and h.frame.GetParent and h.frame:GetParent() == UIParent then
        size = size * MonraScale.Get()
    end
    h.frame:SetScale(size * (1 + slam * punch * punch) * (1 - 0.07 * leave * leave))
    if h.fail then
        StepDigit(h, since)
    end
    h.frame:SetAlpha(math.max(0, math.min(1, h.again and 1 or since / 0.12, (HUNDRED_TIME - since) / 0.8)))
    Fade(h.flash, since < 0.2 and since / 0.2 or 1 - (since - 0.2) / 0.6)
    if h.fail then
        Fade(h.glow, math.min(1, since / 0.25) * 0.7 * (1 - since / HUNDRED_TIME)) -- it dies out
    else
        Fade(h.glow, math.min(1, since / 0.25) * (0.75 + 0.2 * math.sin(since * 4)))
    end
    if not h.fail and h.glow and h.glow.SetRotation then
        pcall(h.glow.SetRotation, h.glow, since * 0.5)
    end
    if h.ring then -- a shock ring out of the number
        local k = math.min(1, since / 0.9)
        local size = h.fail and (1.4 - 0.9 * k) or (0.5 + 0.9 * k)
        h.ring:SetSize(131 * size, 176 * size)
        Fade(h.ring, 1 - k)
    end
    if h.sparks then
        h.sparks:SetPoint("CENTER", h.frame, "TOPLEFT", MEDAL_X, MEDAL_Y + since * (h.fail and -14 or 14))
        Fade(h.sparks, 1 - since / 2.2)
    end
    StepDetails(h, since)
    StepMulti(h, since)
    StepList(h, now)
    for i, t in ipairs(h.coins) do
        StepCoin(h, t, i, since, floor)
    end
    return true
end

-- A long translation or two names with surnames get a smaller font rather than spilling over the frame.
local function FitText(fs, text, size)
    ns.Theme.SetFont(fs, size, true) -- the font family: names in other alphabets keep their letters
    fs:SetText(text)
    while size > 8 do
        local width = fs:GetStringWidth()
        if not PlainNumber(width) or width <= TEXT_W then
            break
        end
        size = size - 1
        ns.Theme.SetFont(fs, size, true)
    end
end

-- level: 1 for a single number, up with every further one (bigger, faster, hotter); `again`: climbing while up
local function StartHundred(h, title, sub, level, again, names, number)
    h.level, h.again, h.multi = level, again, level >= 2
    ns.Theme.SetFont(h.number, 24, true)
    FitText(h.title, title, 15)
    FitText(h.sub, sub, 11)
    -- colours after the fonts: setting a font family puts its own colour back
    if level >= 3 then
        h.title:SetTextColor(1, h.fail and 0.35 or 0.86, h.fail and 0.3 or 0.3)
    elseif h.fail then
        h.title:SetTextColor(0.66, 0.68, 0.74)
    else
        h.title:SetTextColor(1, 0.55, 0.05)
    end
    h.sub:SetTextColor(0.93, 0.9, 0.84)
    if h.fail then
        h.number:SetTextColor(0.95, 0.2, 0.15)
    else
        h.number:SetTextColor(1, 0.82, 0.2)
    end
    if not h.at then
        h.born, h.shown = {}, 0
    end
    SetList(h, names, number)
    h.at = GetTime()
    h.frame:Show()
    StepHundred(h, h.at, 0)
end

-- ===== slow rays behind an icon (legendary): turned and faded by the caller's OnUpdate =====
local function NewRays(parent, anchor, size)
    local t = parent:CreateTexture(nil, "BACKGROUND", nil, 3)
    if not TrySetFile(t, RAYS) then
        return nil
    end
    t:SetBlendMode("ADD")
    t:SetSize(size, size)
    t:SetPoint("CENTER", anchor, "CENTER")
    t:SetAlpha(0)
    return t
end

-- t seconds after the win: fades in, turns slowly, fades out; false once it is over
local function StepRays(t, since, r, g, b)
    if not t then
        return false
    end
    local a = 0.32 * math.min(1, since / 0.8) * math.max(0, 1 - math.max(0, since - 2.5) / 3.5)
    t:SetVertexColor(r, g, b)
    t:SetAlpha(a)
    if t.SetRotation then
        pcall(t.SetRotation, t, since * 0.12)
    end
    return a > 0
end

-- ===== a thin edge in the quality color around a frame =====
local function NewEdge(frame)
    local edge = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = frame:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetPoint(side[1])
        t:SetPoint(side[2])
        if side[3] then
            t:SetHeight(1)
        else
            t:SetWidth(1)
        end
        t:Hide()
        edge[i] = t
    end
    return edge
end

local function ShowEdge(edge, on, r, g, b, alpha)
    for _, t in ipairs(edge) do
        if on then
            t:SetColorTexture(r, g, b, alpha or 0.5)
        end
        t:SetShown(on)
    end
end

-- ===== sounds =====
local function SoundAny(...)
    if not (SOUNDKIT and PlaySound) then
        return
    end
    for i = 1, select("#", ...) do
        local id = SOUNDKIT[select(i, ...)]
        if id then
            pcall(PlaySound, id)
            return
        end
    end
end

-- the player's pick for a win or a loss (Monra - Libraries' MonraSounds); an older library: the addon's own
local function ResultSound(pick, ...)
    if MonraSounds then
        MonraSounds.Play(pick, ...)
    else
        SoundAny(...)
    end
end

local function WinSound(power)
    ResultSound(ns.db and ns.db.soundWin, (power or 0) >= 5 and "UI_LEGENDARY_LOOT_TOAST" or "UI_EPICLOOT_TOAST",
        "UI_EPICLOOT_TOAST")
end

-- `rolled` false: you passed or were not in it (the coins, unless losing sounds are off)
local function LoseSound(rolled)
    local pick = ns.db and ns.db.soundLose
    if rolled then
        ResultSound(pick, "IG_QUEST_LOG_ABANDON_QUEST", "UI_GARRISON_MISSION_COMPLETE_ENCOUNTER_FAIL",
            "IG_MAINMENU_CLOSE")
    elseif not (MonraSounds and pick == "off") then
        SoundAny("LOOT_WINDOW_COIN_SOUND")
    end
end

-- ===== shared with the other files =====
ns.RollFX = {
    Look = Look, PriceOf = PriceOf, ValueBand = ValueBand, TIERS = TIERS,
    RollDrum = RollDrum, StepDrum = StepDrum, StopDrum = StopDrum,
    NewHundred = NewHundred, StartHundred = StartHundred, StepHundred = StepHundred, StopHundred = StopHundred,
    NewRays = NewRays, StepRays = StepRays, NewEdge = NewEdge, ShowEdge = ShowEdge, SoundAny = SoundAny,
    WinSound = WinSound, LoseSound = LoseSound,
}
ns.Anim = { New = NewAnim, Add = AddAnim, ScaleBetween = ScaleBetween, MakePop = MakePop, MakeFlash = MakeFlash,
    Play = Play }
