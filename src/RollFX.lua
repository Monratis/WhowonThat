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
local HUNDRED_TIME = 4.2
local HUNDRED_W, HUNDRED_H = 302, 119 -- the size of the game's legendary alert
local MEDAL_X, MEDAL_Y = 74, -58      -- the middle of its icon frame, from the top left corner
local TEXT_X, TEXT_Y = 194, -65       -- the middle of its name plate
local COINS = 26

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

-- text(size) makes a font string on the frame in the window's own font
local function NewHundred(frame, text)
    local h = { frame = frame, coins = {}, scale = 1 }
    local cx, cy = HUNDRED_W / 2, -HUNDRED_H / 2
    frame:SetSize(HUNDRED_W, HUNDRED_H)
    h.glow = Art(frame, "BACKGROUND", 1, "LegendaryToast-OrangeStarglow", 190, 190, MEDAL_X, MEDAL_Y, true)
    h.sparks = Art(frame, "BACKGROUND", 2, "LegendaryToast-particles1", 124, 170, MEDAL_X, MEDAL_Y)
    h.ring = Art(frame, "BACKGROUND", 3, "LegendaryToast-ring1", 131, 176, MEDAL_X, MEDAL_Y)
    h.back = Art(frame, "BORDER", 0, "LegendaryToast-background", HUNDRED_W, HUNDRED_H, cx, cy)
    if not h.back then -- no such art: a plain dark plate
        h.back = frame:CreateTexture(nil, "BORDER")
        h.back:SetAllPoints()
        h.back:SetColorTexture(0.12, 0.06, 0.01, 0.97)
    end
    h.flash = Art(frame, "ARTWORK", 1, "LegendaryToast-background", HUNDRED_W, HUNDRED_H, cx, cy, true)
    h.sheen = Art(frame, "ARTWORK", 2, "loottoast-sheen", 90, 46, TEXT_X, TEXT_Y, true)
    local well = frame:CreateTexture(nil, "BORDER", nil, 2) -- dark inside the icon frame, behind the number
    well:SetSize(46, 46)
    well:SetPoint("CENTER", frame, "TOPLEFT", MEDAL_X, MEDAL_Y)
    well:SetColorTexture(0.1, 0.04, 0, 0.96)
    h.number = text(24)
    h.number:SetPoint("CENTER", frame, "TOPLEFT", MEDAL_X, MEDAL_Y)
    h.number:SetText("100")
    h.number:SetTextColor(1, 0.82, 0.2)
    h.title = text(15)
    h.title:SetPoint("CENTER", frame, "TOPLEFT", TEXT_X, TEXT_Y + 8)
    h.title:SetTextColor(1, 0.55, 0.05)
    h.sub = text(11)
    h.sub:SetPoint("CENTER", frame, "TOPLEFT", TEXT_X, TEXT_Y - 10)
    for i = 1, COINS do
        local t = frame:CreateTexture(nil, "OVERLAY", nil, 6)
        if not TrySetFile(t, COIN) then
            t:SetColorTexture(1, 0.8, 0.2, 1)
        end
        t:Hide()
        h.coins[i] = t
    end
    frame:Hide()
    return h
end

local function StopHundred(h)
    h.at = nil
    h.frame:Hide()
end

local function Fade(t, a)
    if t then
        t:SetAlpha(math.max(0, math.min(1, a)))
    end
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
    local punch = math.max(0, 1 - since / 0.28) -- it slams in a little large
    h.frame:SetScale(h.scale * (1 + 0.22 * punch * punch))
    h.frame:SetAlpha(math.max(0, math.min(1, since / 0.12, (HUNDRED_TIME - since) / 0.6)))
    Fade(h.flash, since < 0.2 and since / 0.2 or 1 - (since - 0.2) / 0.6)
    Fade(h.glow, math.min(1, since / 0.25) * (0.75 + 0.2 * math.sin(since * 4)))
    if h.glow and h.glow.SetRotation then
        pcall(h.glow.SetRotation, h.glow, since * 0.5)
    end
    if h.ring then -- a shock ring out of the number
        local k = math.min(1, since / 0.9)
        h.ring:SetSize(131 * (0.5 + 0.9 * k), 176 * (0.5 + 0.9 * k))
        Fade(h.ring, 1 - k)
    end
    if h.sparks then
        h.sparks:SetPoint("CENTER", h.frame, "TOPLEFT", MEDAL_X, MEDAL_Y + since * 14)
        Fade(h.sparks, 1 - since / 2.2)
    end
    if h.sheen then
        local k = (since - 0.5) / 0.8
        if k > 0 and k < 1 then
            h.sheen:SetPoint("CENTER", h.frame, "TOPLEFT", 152 + 84 * k, TEXT_Y)
            Fade(h.sheen, math.sin(math.pi * k) * 0.8)
        else
            Fade(h.sheen, 0)
        end
    end
    for i, t in ipairs(h.coins) do
        local fall = since - 0.12 - (i % 9) * 0.07
        local vx = ((i * 61) % 101 - 50) * 3.2
        local vy = 110 + (i * 37) % 130
        local y = MEDAL_Y + vy * fall - 300 * fall * fall
        if fall > 0 and y > -floor then
            local size = 13 + i % 3 * 3
            t:SetSize(math.max(2, size * math.abs(math.cos(fall * 8 + i))), size) -- a flipping coin
            t:ClearAllPoints()
            t:SetPoint("CENTER", h.frame, "TOPLEFT", MEDAL_X + vx * fall, y)
            t:Show()
        else
            t:Hide()
        end
    end
    return true
end

local function StartHundred(h, title, sub, scale)
    h.title:SetText(title)
    h.sub:SetText(sub)
    h.scale = scale or 1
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

-- ===== shared with the other files =====
ns.RollFX = {
    Look = Look, PriceOf = PriceOf, ValueBand = ValueBand, TIERS = TIERS,
    RollDrum = RollDrum, StepDrum = StepDrum, StopDrum = StopDrum,
    NewHundred = NewHundred, StartHundred = StartHundred, StepHundred = StepHundred, StopHundred = StopHundred,
    NewRays = NewRays, StepRays = StepRays, NewEdge = NewEdge, ShowEdge = ShowEdge, SoundAny = SoundAny,
}
ns.Anim = { New = NewAnim, Add = AddAnim, ScaleBetween = ScaleBetween, MakePop = MakePop, MakeFlash = MakeFlash,
    Play = Play }
