-- A recipe for a profession you have and do not know yet is never auto rolled, however cheap. Known recipes and
-- recipes for professions you do not have are only worth their price.
local LEATHERWORKING, TAILORING = 165, 197
local PATTERN, SCHEMATIC, KNOWN_PATTERN = 3301, 3302, 3303

local function link(id, name)
    return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or "Item") .. "]|h|r"
end

local ITEMS = {
    [PATTERN] = { classID = 9, subClassID = 1, sellPrice = 500 },
    [SCHEMATIC] = { classID = 9, subClassID = 3, sellPrice = 500 }, -- engineering
    [KNOWN_PATTERN] = { classID = 9, subClassID = 1, sellPrice = 500 },
}

local function client(w, professions)
    local me = w:addClient({ name = "Monra", class = "HUNTER", items = ITEMS,
        savedVariables = { autoGreedBelow = 20 } })
    local other = w:addClient({ name = "Brakk", class = "MAGE", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    me.env.GetProfessions = function()
        return professions[1], professions[2]
    end
    me.env.GetProfessionInfo = function(index)
        return "Profession", 1, 100, 300, 0, 0, index
    end
    me.env.C_TooltipInfo = {
        GetHyperlink = function(l)
            if l:find("item:" .. KNOWN_PATTERN, 1, true) then
                return { lines = { { leftText = "Pattern: Old Boots" }, { leftText = "Already known" } } }
            end
            return { lines = { { leftText = "Pattern: New Boots" } } }
        end,
    }
    return me
end

local function rolledById(c)
    local ids = {}
    for _, r in ipairs(c.rolledOn) do
        ids[r.id] = r.kind
    end
    return ids
end

local function wait(w, seconds)
    for _ = 1, seconds do
        w:advance(1)
    end
end

return {
    { "a cheap recipe for your profession that you do not know yet is left to you", function(w, t)
        local me = client(w, { LEATHERWORKING, TAILORING })
        me.startRoll(1, link(PATTERN, "Pattern: New Boots"), 60)
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.errors, 0)
    end },

    { "a recipe you already know gets Greed when it is cheap", function(w, t)
        local me = client(w, { LEATHERWORKING })
        me.startRoll(1, link(KNOWN_PATTERN, "Pattern: Old Boots"), 60)
        wait(w, 15)
        t.eq(rolledById(me)[1], 2, "Greed")
        t.eq(#me.errors, 0)
    end },

    { "a recipe for a profession you do not have gets Greed when it is cheap", function(w, t)
        local me = client(w, { LEATHERWORKING, TAILORING })
        me.startRoll(1, link(SCHEMATIC, "Schematic: Bomb"), 60)
        wait(w, 15)
        t.eq(rolledById(me)[1], 2, "Greed")
        t.eq(#me.errors, 0)
    end },

    { "a recipe is kept when the game gives no skill line numbers for your professions", function(w, t)
        local me = client(w, { LEATHERWORKING })
        me.env.GetProfessionInfo = function() return "Profession", 1, 100, 300 end
        me.startRoll(1, link(SCHEMATIC, "Schematic: Bomb"), 60)
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.errors, 0)
    end },

    { "with no profession at all every recipe is only worth its price", function(w, t)
        local me = client(w, {})
        me.startRoll(1, link(PATTERN, "Pattern: New Boots"), 60)
        wait(w, 15)
        t.eq(rolledById(me)[1], 2, "Greed")
        t.eq(#me.errors, 0)
    end },

    { "/wwt test lists your professions and what happens to the recipes in your bags", function(w, t)
        local me = client(w, { LEATHERWORKING })
        local bag = { link(PATTERN, "Pattern: New Boots"), link(KNOWN_PATTERN, "Pattern: Old Boots"),
            link(SCHEMATIC, "Schematic: Bomb") }
        me.env.C_Container = {
            GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
            GetContainerItemLink = function(_, slot) return bag[slot] end,
        }
        me.slash("/wwt test")
        w:advance(1)
        local World = require("world")
        local chat = World.chatText(me, 1) .. World.chatText(me, 3)
        t.has(chat, "professions: Profession (165)")
        t.has(chat, "tooltip API (C_TooltipInfo.GetHyperlink): YES")
        t.has(chat, "do not know it: kept for you")
        t.has(chat, "already known: only worth its price")
        t.has(chat, "profession 202 not yours")
        t.eq(#me.errors, 0)
    end },

    { "/wwt test says so when the game has no profession API", function(w, t)
        local me = client(w, {})
        me.env.GetProfessions = nil
        me.slash("/wwt test")
        w:advance(1)
        local World = require("world")
        t.has(World.chatText(me, 1) .. World.chatText(me, 3), "profession API (GetProfessions): NO")
        t.eq(#me.errors, 0)
    end },

    { "a recipe is kept when the game cannot say which professions you have", function(w, t)
        local me = client(w, {})
        me.env.GetProfessions = nil
        me.startRoll(1, link(SCHEMATIC, "Schematic: Bomb"), 60)
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.errors, 0)
    end },
}
