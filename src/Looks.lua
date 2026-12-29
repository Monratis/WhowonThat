-- Who Won That: what tells the shared themes apart. Their backgrounds are nearly the same near-black, so each has a
-- frame of its own in flat lines, and its colours on the rows, the number's box and the status strip. The layout is
-- the standard one. Canvas has its painted look (Brush.lua) and "Flat" stays plain.
local _, ns = ...

local Looks = {}
ns.Looks = Looks

-- the shared theme in use and its colours, or nil for the own, Flat and painted looks
local function Skin()
    local choice = ns.db and ns.db.theme
    if not (MonraTheme and choice) or ns.Brush.On() then return nil end
    local id = choice == "monra_follow" and MonraTheme.Get() or choice
    if not MonraTheme.THEMES[id] then return nil end
    return MonraTheme.Colors(id), id
end
Looks.Skin = Skin

local function Line(frame, list, color, alpha)
    list.used = list.used + 1
    local t = list[list.used]
    if not t then
        t = frame:CreateTexture(nil, "BORDER", nil, 3)
        list[list.used] = t
    end
    t:ClearAllPoints()
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    t:Show()
    return t
end

-- one side of the frame: `size` thick, `inset` in from the edge
local function Side(frame, list, side, size, inset, color, alpha)
    local t = Line(frame, list, color, alpha)
    if side == "TOP" or side == "BOTTOM" then
        local y = side == "TOP" and -inset or inset
        t:SetPoint(side .. "LEFT", inset, y)
        t:SetPoint(side .. "RIGHT", -inset, y)
        t:SetHeight(size)
    else
        local x = side == "LEFT" and inset or -inset
        t:SetPoint("TOP" .. side, x, -inset)
        t:SetPoint("BOTTOM" .. side, x, inset)
        t:SetWidth(size)
    end
end

local function Ring(frame, list, size, inset, color, alpha)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        Side(frame, list, side, size, inset, color, alpha)
    end
end

local function Corner(frame, list, point, arm, size, color)
    local flat = Line(frame, list, color)
    flat:SetPoint(point)
    flat:SetSize(arm, size)
    local tall = Line(frame, list, color)
    tall:SetPoint(point)
    tall:SetSize(size, arm)
end

local FRAMES = {
    monra = function(f, l, c) Side(f, l, "BOTTOM", 3, 0, c.accent) end,
    dark = function(f, l, c) Side(f, l, "LEFT", 3, 0, c.accent) end,
    midnight = function(f, l, c)
        Side(f, l, "LEFT", 3, 0, c.accent)
        Side(f, l, "RIGHT", 3, 0, c.accent)
    end,
    slate = function(f, l, c) Ring(f, l, 3, 0, c.border) end,
    minimal = function() end,
    classic = function(f, l, c)
        Ring(f, l, 2, 0, c.edge)
        Ring(f, l, 1, 4, c.edge, 0.8)
    end,
    rustic = function(f, l, c)
        for _, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            Corner(f, l, point, 14, 3, c.accent)
        end
    end,
    emerald = function(f, l, c)
        Corner(f, l, "TOPLEFT", 44, 3, c.accent)
        Corner(f, l, "BOTTOMRIGHT", 44, 3, c.accent)
    end,
    black = function(f, l, c) Ring(f, l, 2, 0, c.accent) end,
}

-- called for every flat panel, and again when the theme changes; `edges` are its thin grey lines
local decor = setmetatable({}, { __mode = "k" })
function Looks.Frame(frame, bg, edges)
    local list = decor[frame]
    if list then
        for _, t in ipairs(list) do t:Hide() end
    end
    local c, id = Skin()
    for _, t in ipairs(edges) do t:SetShown(id ~= "minimal") end
    if not c then return end
    if id == "minimal" then bg:SetColorTexture(c.bg[1], c.bg[2], c.bg[3], c.bg[4]) end
    list = list or {}
    decor[frame] = list
    list.used = 0
    if FRAMES[id] then FRAMES[id](frame, list, c) end
end

local function Paint(texture, color, alpha)
    texture:SetColorTexture(color[1], color[2], color[3], alpha or 1)
end

-- the ground of a player's row (roll window and loot board); false when the standard one stays
function Looks.Row(row, isSelf, index, ar, ag, ab)
    local c, id = Skin()
    if not c then return false end
    if isSelf then
        row.bg:SetColorTexture(ar, ag, ab, 0.16)
    elseif id == "minimal" then
        row.bg:SetColorTexture(1, 1, 1, 0)
    else
        Paint(row.bg, index % 2 == 0 and c.panelHi or c.panel)
    end
    Paint(row.lit, c.sep, 0.9)
    return true
end

-- the box under the roll; false when the standard one stays
function Looks.Number(texture)
    local c, id = Skin()
    if not c then return false end
    Paint(texture, c.field, id == "minimal" and 0 or 1)
    return true
end

-- the strip with the state of the roll, with a line of the theme's accent under it
function Looks.Strip(pane, strip)
    local c, id = Skin()
    if not pane.stripLine then
        if not c then return end
        pane.stripLine = pane:CreateTexture(nil, "BACKGROUND", nil, 4)
        pane.stripLine:SetPoint("TOPLEFT", strip, "BOTTOMLEFT")
        pane.stripLine:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT")
        pane.stripLine:SetHeight(1)
    end
    pane.stripLine:SetShown(c ~= nil)
    if not c then
        strip:SetColorTexture(0, 0, 0, 0.28)
        return
    end
    Paint(strip, c.bar, id == "minimal" and 0 or 0.92)
    Paint(pane.stripLine, c.accent, 0.8)
end
