-- The "letters" setting: Need and Greed shown as a colored N and G instead of the dice and the coin.
local World = require("world")

local GLOVES = 2101
local ITEMS = {
    [GLOVES] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 90000,
        stats = { ITEM_MOD_INTELLECT_SHORT = 3 } },
}
local LINK = "|cff1eff00|Hitem:" .. GLOVES .. "::::::::60:::::|h[Soft Gloves]|h|r"

local function group(w, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = saved })
    local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    return me
end

return {
    { "off by default: the dice and the coin", function(w, t)
        local me = group(w)
        t.eq(me.ns.db.letterIcons, false)
        t.has(me.ns.KindIcon("need"), "Dice")
        t.has(me.ns.KindIcon("greed"), "Coin")
        t.eq(me.ns.KindLetter("need"), nil)
    end },

    { "on: a colored N and G, Pass keeps its icon", function(w, t)
        local me = group(w, { letterIcons = true })
        t.eq(me.ns.KindIcon("need"), "|cffff9d4dN|r")
        t.eq(me.ns.KindIcon("greed"), "|cff6fb7ffG|r")
        t.has(me.ns.KindIcon("pass"), "Pass")
    end },

    { "on: the roll buttons show the letters", function(w, t)
        local me = group(w, { letterIcons = true })
        me.startRoll(1, LINK, 60)
        w:advance(1)
        local screen = World.screen(me)
        t.has(screen, "[Button] N")
        t.has(screen, "[Button] G")
        t.eq(#me.errors, 0)
    end },

    { "off: the roll buttons have no letters", function(w, t)
        local me = group(w)
        me.startRoll(1, LINK, 60)
        w:advance(1)
        t.lacks(World.screen(me), "[Button] N")
    end },

    { "the setting sits on the Roll buttons page of the settings, next to the roll buttons", function(w, t)
        local me = group(w)
        local pages = {}
        for _, sub in ipairs(me.settings.subcategories) do
            pages[#pages + 1] = sub.name
        end
        t.eq(table.concat(pages, ", "), "Roll window, Roll buttons, Group chat, Dungeon summary, Integrations")
        local where = {}
        for _, s in ipairs(me.settings.settings) do
            where[s.key] = s.category and s.category.name
        end
        t.eq(where.letterIcons, "Roll buttons")
        t.eq(where.rollButtons, "Roll buttons")
        t.eq(where.language, "Monra - Who Won That")
        t.eq(where.summary, "Dungeon summary")
    end },
}
