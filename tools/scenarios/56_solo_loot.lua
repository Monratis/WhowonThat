-- Alone in a dungeon nobody rolls: the loot you pick up is listed like a win and a message says what it is worth.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }

local BLUE = item(10399, "Blackened Defias Armor", "0070dd")
local WHITE = item(2589, "Linen Cloth", "ffffff")

local function alone(w, sv)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = sv or {} })
    w:enterInstance({ me }, DUNGEON)
    w:advance(1)
    return me
end

local function toast(me)
    local f = me.env.WhoWonThatLootToast
    return f and f:IsShown() and f or nil
end

return {
    { "a looted item is on the board, in the summary and in the loot message", function(w, t)
        local me = alone(w)
        w:receive(me, BLUE)
        w:advance(0.5)
        local run = me.ns.summaryRun
        t.count(run.drops, 1)
        t.ok(run.drops[1].player.isSelf, "it is yours")
        t.eq(run.drops[1].roll, nil, "nobody rolled")
        t.count(run.board, 1, "the wins board lists it")
        t.ok(me.env.WhoWonThatRollWindow:IsShown(), "the window is up")
        t.ok(toast(me), "the loot message is up")
        local screen = World.screen(me)
        t.has(screen, "You looted |")
        t.has(screen, "Blackened Defias Armor")
        t.lacks(screen, "You won")
        t.eq(#me.errors, 0)
    end },

    { "the message says what it is worth", function(w, t)
        local me = alone(w)
        me.ns.ItemPrice = function() return 12300 end
        w:receive(me, BLUE)
        w:advance(0.5)
        t.has(World.plain(toast(me).value:GetText()), "1")
        t.eq(toast(me).sub:GetText(), "", "no roll to tell")
        t.eq(#me.errors, 0)
    end },

    { "stacks are read too", function(w, t)
        local me = alone(w)
        me.fire("CHAT_MSG_LOOT", string.format(me.env.LOOT_ITEM_SELF_MULTIPLE, BLUE, 3))
        t.count(me.ns.summaryRun.drops, 1)
        t.eq(me.ns.summaryRun.drops[1].item, BLUE, "the link alone")
    end },

    { "trash, gems and items pushed to you are left alone", function(w, t)
        local me = alone(w)
        w:receive(me, WHITE)
        w:receive(me, item(774, "Malachite", "1eff00"))
        me.fire("CHAT_MSG_LOOT", "You receive item: " .. BLUE .. ".")
        w:advance(0.5)
        t.count(me.ns.summaryRun.drops, 0)
        t.ok(not toast(me), "no message")
        t.eq(#me.errors, 0)
    end },

    { "outside a dungeon and in a group nothing is added", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        w:receive(me, BLUE)
        w:advance(0.5)
        t.ok(not toast(me), "the open world")
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b })
        w:enterInstance({ me, b }, DUNGEON)
        w:receive(me, BLUE)
        w:advance(0.5)
        t.count(me.ns.summaryRun.drops, 0, "a group's loot comes from its rolls")
        t.ok(not toast(me))
        t.eq(#me.errors, 0)
    end },

    { "with the roll window off the summary still lists it, without a message", function(w, t)
        local me = alone(w, { rollWindow = false })
        w:receive(me, BLUE)
        w:advance(0.5)
        t.count(me.ns.summaryRun.drops, 1)
        t.ok(not toast(me))
        t.eq(#me.errors, 0)
    end },
}
