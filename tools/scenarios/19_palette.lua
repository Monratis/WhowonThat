-- The shared color palette (src/Palette.lua) and the smallest text size every window keeps.
local World = require("world")
local function solo(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    w:advance(1)
    return me
end

return {
    { "every palette color has its text code, and the roll types use the palette", function(w, t)
        local ns = solo(w).ns
        for name, c in pairs(ns.COLORS) do
            t.eq(ns.CODES[name], "|cff" .. ns.HexOf(c))
        end
        t.eq(ns.LABEL_COLOR.need, "ff9d4d")
        t.eq(ns.LABEL_COLOR.greed, "6fb7ff")
        t.eq(ns.LABEL_COLOR.pass, ns.HexOf(ns.COLORS.pass))
    end },

    { "the addon's chat lines start with the palette's brand color", function(w, t)
        local me = solo(w)
        me.ns.Print("hello")
        local lines = me.env.DEFAULT_CHAT_FRAME.lines
        t.eq(lines[#lines].text, me.ns.CODES.brand .. "Monra - Who Won That:|r hello")
    end },

    { "the accent color: gold by default, a preset, your own color, or the UI's", function(w, t)
        local ns = solo(w).ns
        local function accent()
            return ns.HexOf({ ns.Theme.Accent() })
        end
        t.eq(ns.db.accent, "gold")
        t.eq(accent(), ns.HexOf(ns.COLORS.gold))
        ns.db.accent = "blue"
        t.eq(accent(), ns.HexOf(ns.ACCENTS[3].rgb))
        ns.db.accent, ns.db.accentCustom = "custom", "40c0ff"
        t.eq(accent(), "40c0ff")
        ns.db.accentCustom = "not a color"
        t.eq(accent(), ns.HexOf(ns.COLORS.gold))
        ns.db.accent = "ui" -- no EllesmereUI or ElvUI here
        t.eq(accent(), ns.HexOf(ns.COLORS.gold))
    end },

    { "a new accent repaints the open summary and roll window without errors", function(w, t)
        local me = solo(w)
        me.slash("/wwt test")
        w:advance(1)
        me.ns.RollWindow.Demo()
        w:advance(2)
        for _, a in ipairs(me.ns.ACCENTS) do
            me.ns.db.accent = a.id
            me.ns.SettingChanged("accent")
            w:advance(0.5)
        end
        t.eq(#me.errors, 0)
    end },

    { "the summary window names the dungeon under its compact header", function(w, t)
        local me = solo(w)
        me.ns.OpenSummary(me.ns.Summary.SampleRun())
        w:advance(1)
        local screen = World.screen(me)
        t.has(screen, "Loot summary")
        t.has(screen, me.ns.Summary.SampleRun().name)
        t.lacks(screen, "WHO WON THAT")
        t.eq(#me.errors, 0)
    end },

    { "small game fonts are raised to 11, bigger ones stay", function(w, t)
        local me = solo(w)
        local function fontOfSize(size)
            local fs = me.env.UIParent:CreateFontString()
            fs.GetFont = function() return "Fonts\\FRIZQT__.TTF", size, "" end
            me.ns.Theme.MatchFont(fs)
            return fs._font
        end
        t.eq(fontOfSize(10)[2], 11)
        t.eq(fontOfSize(14), nil) -- the Blizzard look leaves a readable font as it is
        t.eq(#me.errors, 0)
    end },
}
