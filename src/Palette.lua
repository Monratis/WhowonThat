-- Who Won That: the one color palette every window draws from, so the same meaning always has the same color
-- and secondary text stays readable on the dark panels and dungeon pictures.
local _, ns = ...

-- r, g, b (0..1)
local COLORS = {
    text = { 0.95, 0.93, 0.88 },   -- main text on dark panels
    muted = { 0.76, 0.74, 0.69 },  -- secondary text: details, counts, hints
    dim = { 0.58, 0.57, 0.54 },    -- placeholders ("-"), losing rolls, things that do not apply to you
    gold = { 1, 0.80, 0.25 },      -- the addon's own accent (titles, highlights) unless the player picks another
    title = { 1, 0.82, 0 },        -- the game's title gold (loot book headings, slash commands)
    parch = { 0.90, 0.85, 0.72 },  -- warm off-white for names on pictures
    value = { 0.88, 0.74, 0.45 },  -- an item's worth from 20 gold up
    good = { 0.40, 1, 0.45 },      -- upgrades, a winning roll, "active"
    bad = { 1, 0.38, 0.32 },       -- ninja loot, missed rolls, missing addons, out of level range
    near = { 1, 0.55, 0.38 },      -- "close!": a roll that almost won
    caution = { 1, 0.82, 0.30 },   -- off-spec Need, a feature turned off
    need = { 1, 0.616, 0.302 },    -- ff9d4d
    greed = { 0.435, 0.718, 1 },   -- 6fb7ff
    pass = { 0.66, 0.66, 0.66 },
    brand = { 0.35, 0.78, 0.98 },  -- "Who Won That:" in front of the addon's chat lines
    party = { 0.67, 0.67, 1 },     -- the game's party chat color
}

local function HexOf(c)
    return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

-- "|cffRRGGBB" of every color, for colors inside a text
local CODES = {}
for name, c in pairs(COLORS) do
    CODES[name] = "|cff" .. HexOf(c)
end

-- r, g, b of a palette color
local function RGB(name)
    local c = COLORS[name]
    return c[1], c[2], c[3]
end

-- r, g, b, a of a palette color, for SetColorTexture(ns.Tint("bad", 0.5))
local function Tint(name, alpha)
    local c = COLORS[name]
    return c[1], c[2], c[3], alpha or 1
end

-- The accent colors the player can choose from (the "accent" setting), in menu order. "ui" takes the accent of
-- EllesmereUI / ElvUI, "qtp" / "mbs" the accent of Quest Tracker Pro / Monra Bag System, and "custom" the player's own
-- color (the "accentCustom" setting, "rrggbb").
local ACCENTS = {
    { id = "gold", rgb = COLORS.gold },
    { id = "ui" },
    { id = "blue", rgb = { 0.35, 0.70, 1 } },
    { id = "green", rgb = { 0.40, 0.90, 0.45 } },
    { id = "purple", rgb = { 0.72, 0.52, 1 } },
    { id = "red", rgb = { 1, 0.42, 0.36 } },
    { id = "silver", rgb = { 0.84, 0.86, 0.90 } },
    { id = "qtp" },
    { id = "mbs" },
    { id = "custom" },
}

-- "rrggbb" -> r, g, b, or nil when the text is not a color
local function ParseHex(hex)
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then
        return nil
    end
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- Text sizes every window draws from. Nothing the player has to read mid-fight goes below `small`; `tiny` is for
-- badges that only repeat what an icon already says.
local SIZE = { tiny = 10, small = 12, body = 13, label = 14, big = 16, title = 22 }

-- Gaps between things, so panels breathe the same amount everywhere.
local SPACE = { xs = 2, sm = 4, md = 8, lg = 12, xl = 16 }

-- ===== shared with the other files =====
ns.SIZE, ns.SPACE = SIZE, SPACE
ns.COLORS, ns.CODES, ns.RGB, ns.HexOf, ns.Tint = COLORS, CODES, RGB, HexOf, Tint
ns.ACCENTS, ns.ParseHex = ACCENTS, ParseHex
