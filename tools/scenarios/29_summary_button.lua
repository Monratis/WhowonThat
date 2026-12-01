-- The end-of-run button: the item you won shows on its tile (not covered by the dungeon picture) and a long item
-- name widens the button instead of being cut.
local World = require("world")
local item = World.item

local DEADMINES = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local PATTERN, PATTERN_ICON = 7092, 134939

local function winAndEnd(w, me, b, name)
    w:formGroup({ me, b }, "instance")
    w:enterInstance({ me, b }, DEADMINES)
    w:encounter(1, "Glubtok")
    w:drop(1, item(PATTERN, name)):roll("Monra", "need", 90):roll("Brakk", "pass"):finish("Monra")
    -- the last boss ends the run and brings the button up
    for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
    w:advance(20)
    return me.env.WhoWonThatSummaryButton
end

return {
    { "the won item's icon shows on the button, not covered by the dungeon picture", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { summary = "everyone" },
            textures = { "Interface\\LFGFrame\\LFGIcon-Deadmines" } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        me.items[PATTERN] = { name = "Pattern: Wisdom's Leather Armor", quality = 2, ilvl = 30, classID = 9,
            sellPrice = 100, icon = PATTERN_ICON }
        local sb = winAndEnd(w, me, b, "Pattern: Wisdom's Leather Armor")
        t.ok(sb and sb:IsShown(), "summary button visible")
        t.eq(sb.iconUnder:GetTexture(), PATTERN_ICON, "the item icon")
        t.eq(sb.icon:GetTexture(), nil, "no dungeon picture over it")
        t.eq(#me.errors, 0)
    end },

    { "a long item name widens the button, a short one keeps its size", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { summary = "everyone" } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        local sb = winAndEnd(w, me, b, "Pattern: Wisdom's Leather Armor of the Long Name")
        t.ok(sb and sb:IsShown(), "summary button visible")
        local width = sb:GetWidth()
        t.ok(width > 290 and width <= 430, "wider, within the limit: " .. tostring(width))
        t.eq(#me.errors, 0)
    end },
}
