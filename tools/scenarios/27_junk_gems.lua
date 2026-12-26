-- Auto Greed on junk takes every gem and odds and end: Malachite or Tiger's Eye even with Pawn installed (Pawn has
-- no firm answer for a gem, which once held the roll back), bind on pickup gems and materials (the bind prompt is
-- confirmed), grey and miscellaneous items. Mounts, pets and bind on pickup gear stay with the player.
local World = require("world")

local MALACHITE, TIGERS_EYE, BOP_GEM, GREY, TRINKET_JUNK, MOUNT, OLD_GLOVES, WORN_GLOVES =
    3001, 3002, 3003, 3004, 3005, 3006, 3007, 3008

local function link(id, name)
    return "|cff1eff00|Hitem:" .. id .. "::::::::60:::::|h[" .. (name or "Item") .. "]|h|r"
end

local ITEMS = {
    [MALACHITE] = { classID = 7, subClassID = 4, ilvl = 7 },
    [TIGERS_EYE] = { classID = 3, subClassID = 0, ilvl = 15 },
    [BOP_GEM] = { classID = 3, subClassID = 0, ilvl = 60 },
    [GREY] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 60 },
    [TRINKET_JUNK] = { classID = 15, subClassID = 0, ilvl = 1 },
    [MOUNT] = { classID = 15, subClassID = 5, ilvl = 1 },
    [OLD_GLOVES] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 40 },
    [WORN_GLOVES] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", ilvl = 60 },
}

-- Pawn that knows the gem's data but fails when asked whether it is an upgrade (no firm "no")
local function UnsurePawn(env)
    env.PawnIsReady = function() return true end
    env.PawnGetItemData = function(l) return { Link = l } end
    env.PawnIsItemAnUpgrade = function() error("not gear") end
    env.PawnCommon = { ShowItemLevelUpgrades = false }
end

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = { autoJunk = true } })
    local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    return me
end

local function wait(w, seconds)
    for _ = 1, seconds do
        w:advance(1)
    end
end

local function rolled(me)
    local ids = {}
    for _, r in ipairs(me.rolledOn) do
        ids[r.id] = r.kind
    end
    return ids
end

return {
    { "Malachite and Tiger's Eye get Greed even when Pawn cannot answer for them", function(w, t)
        local me = group(w)
        UnsurePawn(me.env)
        me.startRoll(1, link(MALACHITE, "Malachite"), 60)
        me.startRoll(2, link(TIGERS_EYE, "Tiger's Eye"), 60)
        wait(w, 15)
        local ids = rolled(me)
        t.eq(ids[1], 2, "Malachite: Greed")
        t.eq(ids[2], 2, "Tiger's Eye: Greed")
        t.has(World.chatText(me, 1), "Malachite")
        t.eq(#me.errors, 0)
    end },

    { "the bind prompt stays when another of the game's popups is up", function(w, t)
        local me = group(w)
        me.env.StaticPopup_ForEachShownDialog = function(fn) fn() fn() end
        me.startRoll(1, link(BOP_GEM, "Bound Gem"), 60, { bop = true })
        wait(w, 15)
        t.eq(#me.confirmed, 1, "still confirmed")
        t.eq(me.hiddenPopup, nil, "nothing of the game's popups is touched")
        t.eq(#me.errors, 0)
    end },

    { "a bind on pickup gem gets Greed and the bind prompt is confirmed for you", function(w, t)
        local me = group(w)
        me.startRoll(1, link(BOP_GEM, "Bound Gem"), 60, { bop = true })
        wait(w, 15)
        t.eq(rolled(me)[1], 2)
        t.eq(#me.confirmed, 1, "confirmed once")
        t.eq(me.confirmed[1].id, 1)
        t.eq(me.confirmed[1].kind, 2)
        t.eq(me.hiddenPopup and me.hiddenPopup.which, "CONFIRM_LOOT_ROLL", "the prompt is closed")
        t.has(World.chatText(me, 1), "Bound Gem")
        t.eq(#me.errors, 0)
    end },

    { "grey and miscellaneous odds and ends get Greed, a mount does not", function(w, t)
        local me = group(w)
        me.startRoll(1, link(GREY, "Torn Gloves"), 60, { quality = 0 })
        me.startRoll(2, link(TRINKET_JUNK, "Shiny Trinket"), 60)
        me.startRoll(3, link(MOUNT, "Reins"), 60)
        wait(w, 15)
        local ids = rolled(me)
        t.eq(ids[1], 2, "grey item")
        t.eq(ids[2], 2, "odds and ends")
        t.eq(ids[3], nil, "a mount is left to the player")
        t.eq(#me.errors, 0)
    end },

    { "bind on pickup gear below your item level is still left to you", function(w, t)
        local me = group(w)
        me.equipped[10] = link(WORN_GLOVES)
        me.startRoll(1, link(OLD_GLOVES, "Old Gloves"), 60, { bop = true })
        wait(w, 15)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.confirmed, 0)
    end },

    { "your own pick on a bind on pickup item is never confirmed for you", function(w, t)
        local me = group(w)
        me.startRoll(1, link(BOP_GEM, "Bound Gem"), 60, { bop = true })
        w:advance(3)
        local greed
        for _, f in ipairs(me.frames) do
            if f.def and f.def.type == 2 and f.entry and f.entry.id == 1 then greed = f end
        end
        t.ok(greed ~= nil, "a Greed button on the row")
        greed:GetScript("OnClick")(greed) -- your own Greed: the game asks you to confirm the bind
        wait(w, 15)
        t.eq(#me.rolledOn, 1, "the auto roll stopped")
        t.eq(#me.confirmed, 0, "the bind prompt is yours to answer")
    end },
}
