-- The end-of-dungeon pop-up shows the dungeon's small group finder icon over the item / bag tile, never a big
-- picture cut down to the tile (a dark blur that hid the icon below).
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local ICON = "Interface\\LFGFrame\\LFGIcon-Deadmines"
local SCREEN = "Interface\\Glues\\LoadingScreens\\LoadScreenDeadmines"
local BRD_ICON = "Interface\\LFGFrame\\LFGIcon-BlackrockDepths"
local BAG = "Interface\\Icons\\INV_Misc_Bag_10"

local function setup(w, textures)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollWindow = false },
        textures = textures })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b }, "instance")
    w:enterInstance({ me, b }, DUNGEON)
    return me
end

-- A Deadmines run to its last boss; Brakk wins everything, so the tile below is the loot bag.
local function finishRun(w, me)
    w:encounter(1, "Glubtok")
    w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
    w:advance(3)
    w:encounter(167, "Edwin VanCleef")
    w:drop(167, item(12640, "Lionheart Helm")):roll("Brakk", "need", 90):finish("Brakk")
    w:advance(30)
    local btn = me.ns.summaryBtn
    return btn and btn:IsVisible() and btn
end

return {
    { "after a real run the pop-up shows the dungeon icon, not its loading screen", function(w, t)
        local me = setup(w, { ICON, SCREEN })
        local btn = finishRun(w, me)
        t.ok(btn, "the pop-up is shown")
        t.eq(btn.icon:GetTexture(), ICON)
        t.eq(btn.iconUnder:GetTexture(), BAG)
    end },

    { "/wwt test shows a dungeon icon too", function(w, t)
        local me = setup(w, { BRD_ICON })
        me.slash("/wwt test")
        w:advance(15.5) -- the pop-up step of the show
        t.eq(me.ns.summaryBtn.icon:GetTexture(), BRD_ICON)
    end },

    { "without a dungeon icon the tile below shows through", function(w, t)
        local me = setup(w, { SCREEN })
        local btn = finishRun(w, me)
        t.ok(btn, "the pop-up is shown")
        t.eq(btn.icon:GetTexture(), nil)
        t.eq(btn.iconUnder:GetTexture(), BAG)
    end },
}
