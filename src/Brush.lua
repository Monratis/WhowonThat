-- Who Won That: the painted look of the roll window under the Canvas theme: a torn canvas behind it, its rows on
-- ink and its bars, banner and item name on dry brush strokes. The layout is the standard one.
local _, ns = ...

local Brush = {}
ns.Brush = Brush

local MEDIA = "Interface\\AddOns\\WhoWonThat\\media\\"
local GOLD = { 0.93, 0.73, 0.35 }
local BRONZE = { 0.5, 0.34, 0.12 } -- a stroke under words: dark enough that light lettering stands on it

-- The player chose Canvas, or follows Monra Addons while those wear it. Changing the theme takes a reload.
function Brush.On()
    local choice = ns.db and ns.db.theme
    if not MonraTheme then return false end
    return choice == "canvas" or (choice == "monra_follow" and MonraTheme.Get and MonraTheme.Get() == "canvas")
end

local function Art(parent, file, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file .. ".tga")
    return t
end

-- The window's canvas reaches a little past the frame, so nothing written lies on its torn rim. It is three slices
-- of one picture: the head, a short way down, and the body, so the head can stay solid over a see-through body.
local PAST, HEAD, FADE = 4, 48, 30
local SOLID, THROUGH = 0.95, 0.62

local function Lay(f)
    local height = (f:GetHeight() or 0) + PAST * 2
    if height <= HEAD + FADE then return end
    local cuts = { 0, HEAD, HEAD + FADE, height }
    for i, slice in ipairs(f.canvas) do
        slice:ClearAllPoints()
        slice:SetPoint("TOPLEFT", -PAST, PAST - cuts[i])
        slice:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", PAST, PAST - cuts[i + 1])
        slice:SetTexCoord(0, 1, cuts[i] / height, cuts[i + 1] / height)
    end
end

-- solid behind a roll; behind the loot board the game shows through under the title
function Brush.SeeThrough(f, on)
    if not f.canvas then return end
    local low = on and THROUGH or SOLID
    local alphas = { { SOLID, SOLID }, { low, SOLID }, { low, low } } -- bottom, top
    for i, slice in ipairs(f.canvas) do
        if slice.SetGradient and CreateColor then -- the picture stays; only its opacity runs down the slice
            slice:SetGradient("VERTICAL", CreateColor(1, 1, 1, alphas[i][1]), CreateColor(1, 1, 1, alphas[i][2]))
        end
    end
    Lay(f)
end

function Brush.Window(f)
    if f.SetBackdrop then pcall(f.SetBackdrop, f, nil) end
    f.canvas = {}
    for i = 1, 3 do
        f.canvas[i] = Art(f, "canvas", "BACKGROUND", -7)
    end
    f:HookScript("OnSizeChanged", Lay)
    Brush.SeeThrough(f, false)
end

-- a stroke of its own, hidden until it is laid somewhere
function Brush.Stroke(parent, layer, sub, r, g, b, alpha)
    local t = Art(parent, "brush", layer, sub)
    t:SetVertexColor(r or BRONZE[1], g or BRONZE[2], b or BRONZE[3], alpha or 0.75)
    t:Hide()
    return t
end

-- centred on a line of text, a little longer than its words; hidden when there are none
function Brush.Under(stroke, text, height, extra)
    local width = text:IsShown() and text:GetStringWidth() or 0
    if issecretvalue and issecretvalue(width) then width = 120 end
    stroke:SetShown(width > 0)
    if width <= 0 then return end
    stroke:ClearAllPoints()
    if text:GetJustifyH() == "LEFT" then
        stroke:SetPoint("LEFT", text, "LEFT", -extra / 2, 0)
    else
        stroke:SetPoint("CENTER", text, "CENTER")
    end
    stroke:SetSize(width + extra, height)
end

-- the colour run behind the item's name, painted rather than a smooth gradient
function Brush.Wash(texture, r, g, b, alpha)
    texture:SetTexture(MEDIA .. "wash.tga") -- every time: a pooled line may have worn ink or a stroke since
    texture:SetVertexColor(r, g, b, alpha)
end

-- The summary window and the loot book: their flat panel gives way to the canvas. Call before anything of the
-- window's own is drawn on it.
function Brush.Dress(f)
    if not Brush.On() then return end
    for _, region in ipairs({ f:GetRegions() }) do
        region:SetAlpha(0)
    end
    Brush.Window(f)
    local calm = f:CreateTexture(nil, "BACKGROUND", nil, -6) -- long lists: the strokes step back behind the lines
    calm:SetPoint("TOPLEFT", 7, -7)
    calm:SetPoint("BOTTOMRIGHT", -7, 7)
    calm:SetColorTexture(0.055, 0.062, 0.085, 0.72)
end

-- a fill that is a brush stroke under the painted look and a flat colour otherwise
function Brush.Fill(texture, r, g, b, a)
    if Brush.On() then
        texture:SetTexture(MEDIA .. "brush.tga")
        texture:SetVertexColor(r, g, b, a or 1)
    else
        texture:SetColorTexture(r, g, b, a or 1)
    end
end

-- a measure's fill: a painted bar, level and full to its end, so it reads as a bar and not as a dab of paint
function Brush.Bar(texture, r, g, b, a)
    if Brush.On() then
        texture:SetTexture(MEDIA .. "bar.tga")
        texture:SetVertexColor(r, g, b, a or 1)
    else
        texture:SetColorTexture(r, g, b, a or 1)
    end
end

-- the ground of a list row: a swipe of ink, torn at its ends; false when not painted
function Brush.Ink(texture, alpha)
    if not Brush.On() then return false end
    texture:SetTexture(MEDIA .. "ink.tga")
    texture:SetVertexColor(1, 1, 1, alpha)
    return true
end

-- a heading's stroke in bronze, as under the roll window's words
function Brush.Head(texture, alpha)
    Brush.Fill(texture, BRONZE[1], BRONZE[2], BRONZE[3], alpha)
end

-- a box with round corners: a fill and its line
local function Sliced(parent, file, layer, sub)
    local t = Art(parent, file, layer, sub)
    if t.SetTextureSliceMargins then t:SetTextureSliceMargins(9, 9, 9, 9) end
    return t
end

function Brush.Row(row, barHeight)
    row.ink = Art(row, "ink", "BACKGROUND", -6)
    row.ink:SetAllPoints()
    row.ink:SetAlpha(0.6)
    row.lit:Hide()
    row.track:SetColorTexture(1, 1, 1, 0)
    row.glow:SetDrawLayer("BACKGROUND", -5) -- the winner's colour is painted on the ink, under the name and bar
    row.fill:SetTexture(MEDIA .. "bar.tga")
    row.fill:SetHeight(barHeight)
    for _, tick in ipairs(row.ticks) do -- short marks under the stroke, not bars of their own
        tick:SetColorTexture(1, 1, 1, 0.12)
        tick:SetHeight(math.floor(barHeight / 2 + 0.5))
    end
    -- the number's own box
    row.numBg:SetTexture(MEDIA .. "round.tga")
    if row.numBg.SetTextureSliceMargins then row.numBg:SetTextureSliceMargins(9, 9, 9, 9) end
    row.numLine = Sliced(row, "roundline", "ARTWORK", 0)
    row.numLine:SetAllPoints(row.numBg)
    row.numLine:SetVertexColor(0.43, 0.38, 0.27, 0.9)
    -- the line round the winner
    row.winLine = Sliced(row, "roundline", "ARTWORK", 1)
    row.winLine:SetAllPoints()
    row.winLine:Hide()
    Brush.Plate(row.numBg, 0, 0, 0, 0.6, true)
end

-- a row of the loot board: ink under it, a stroke behind the top looter's name, a line round your own row
function Brush.BoardRow(row, barHeight)
    row.ink = Art(row, "ink", "BACKGROUND", -6)
    row.ink:SetAllPoints()
    row.ink:SetAlpha(0.7)
    row.lit:Hide()
    row.track:SetColorTexture(1, 1, 1, 0)
    row.share:SetTexture(MEDIA .. "bar.tga")
    row.share:SetHeight(barHeight)
    row.valueBg:SetAlpha(0)
    row.lead = Brush.Stroke(row, "BACKGROUND", 2, BRONZE[1], BRONZE[2], BRONZE[3], 0.45)
    row.lead:SetPoint("LEFT", 18, 3)
    row.selfLine = Sliced(row, "roundline", "ARTWORK", 1)
    row.selfLine:SetAllPoints()
    row.selfLine:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.85)
    row.selfLine:Hide()
end

-- the number box's colour, painted or flat
function Brush.Plate(texture, r, g, b, a, painted)
    if painted then
        texture:SetVertexColor(r, g, b, a)
    else
        texture:SetColorTexture(r, g, b, a)
    end
end
