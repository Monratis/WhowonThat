-- SavedVariables live in a text file players (and other addons, and old versions) edit: any key can hold the wrong
-- type or nonsense. The addon must start, open its windows and play a drop without an error, and a wrong value
-- must not stay in a setting the code does arithmetic on.
local World = require("world")

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

-- every default key replaced by something of the wrong kind
local function corrupt(defaults, make)
    local out = {}
    for k in pairs(defaults) do out[k] = make(k) end
    return out
end

local FLAVOURS = {
    { "strings", function() return "garbage" end },
    { "numbers", function() return 12345 end },
    { "negative numbers", function() return -7 end },
    { "tables", function() return { 1, 2, 3 } end },
    { "booleans", function() return true end },
    { "false", function() return false end },
    { "huge numbers", function() return 2 ^ 60 end },
    { "empty strings", function() return "" end },
}

local suite = {}
for _, flavour in ipairs(FLAVOURS) do
    suite[#suite + 1] = { "every setting holding " .. flavour[1] .. ": the addon starts and works", function(w, t)
        local probe = w:addClient({ name = "Probe", class = "MAGE" })
        local defaults = probe.ns.DEFAULTS
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = corrupt(defaults, flavour[2]) })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        t.eq(#me.errors, 0, "login: " .. tostring(me.errors[1]))
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, DUNGEON)
        w:encounter(1, "Glubtok")
        w:drop(1, World.item(25, "Worn Shortsword")):roll("Monra", "need", 90):roll("Brakk", "need", 10):finish("Monra")
        w:advance(30)
        for _, cmd in ipairs({ "/wwt test", "/wwt setup", "/wwt book", "/wwt summary", "/wwt window", "/wwt options" }) do
            me.slash(cmd)
            me.advance(12)
        end
        t.eq(#me.errors, 0, tostring(me.errors[1]))
    end }
end

suite[#suite + 1] = { "saved data of the wrong shape (not a table) is replaced, not trusted", function(w, t)
    for _, junk in ipairs({ "text", 5, true }) do
        local me = w:addClient({ name = "Monra" .. tostring(junk), class = "MAGE", savedVariables = junk, charVariables = junk })
        t.eq(#me.errors, 0, "saved variables " .. tostring(junk) .. ": " .. tostring(me.errors[1]))
        t.eq(type(me.ns.db), "table")
    end
end }

suite[#suite + 1] = { "a run log and loot book full of junk entries do not stop the book opening", function(w, t)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = {},
        charVariables = { runs = { "x", 5, {}, { 1, 2, 3 }, { boss = {} }, true }, book = { "junk", 1, {} }, history = "oops" } })
    me.slash("/wwt book")
    me.advance(5)
    me.slash("/wwt summary")
    me.advance(5)
    t.eq(#me.errors, 0, tostring(me.errors[1]))
end }

return suite
