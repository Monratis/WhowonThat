-- Your own roll win: the game's "You receive loot: [item]." line is hidden (our own result line says it already),
-- other loot keeps its line, and our result line goes to the chat tab the player has open.
local World = require("world")
local item = World.item

local function group(w, sv, chat)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = sv or {}, selectedChat = chat })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b })
    return me, b
end

local function raw(c, window)
    return table.concat(World.rawLines(c, window), "\n")
end

return {
    { "the game's receive line for an item you won in a roll is hidden", function(w, t)
        local me = group(w)
        w:encounter(100, "Hogger")
        local sword = item(25, "Worn Shortsword")
        w:drop(100, sword):roll("Brakk", "need", 20):roll("Monra", "need", 74):finish("Monra")
        w:receive(me, sword)
        w:advance(15)
        t.lacks(raw(me, 1), "You receive loot", "hidden in the general chat")
        t.lacks(raw(me, 3), "You receive loot", "hidden in the loot chat")
        t.has(World.chatText(me, 1), "You won", "our own line is there")
        t.eq(#me.errors, 0)
    end },

    { "an item looted the normal way keeps its receive line, and one win hides one line only", function(w, t)
        local me = group(w)
        w:encounter(100, "Hogger")
        local sword = item(25, "Worn Shortsword")
        w:drop(100, sword):roll("Monra", "need", 74):finish("Monra")
        w:receive(me, sword)
        w:receive(me, item(26, "Linen Cloth"))
        w:receive(me, sword) -- a second copy, not from the roll
        local lines = raw(me, 1)
        t.has(lines, "Linen Cloth", "normal loot stays")
        t.has(lines, "Worn Shortsword", "the second copy is shown")
        t.eq(#me.errors, 0)
    end },

    { "someone else's win does not hide your own receive line", function(w, t)
        local me = group(w)
        w:encounter(100, "Hogger")
        local sword = item(25, "Worn Shortsword")
        w:drop(100, sword):roll("Brakk", "need", 74):roll("Monra", "need", 20):finish("Brakk")
        w:receive(me, sword)
        t.has(raw(me, 1), "You receive loot", "kept")
        t.eq(#me.errors, 0)
    end },

    { "with the result line turned off the game's receive line stays", function(w, t)
        local me = group(w, { chatLine = false })
        w:encounter(100, "Hogger")
        local sword = item(25, "Worn Shortsword")
        w:drop(100, sword):roll("Monra", "need", 74):finish("Monra")
        w:receive(me, sword)
        t.has(raw(me, 1), "You receive loot", "kept")
        t.eq(#me.errors, 0)
    end },

    { "the result line goes to the chat tab the player has open", function(w, t)
        local me = group(w, nil, 3)
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Monra", "need", 74):finish("Monra")
        w:advance(15)
        t.has(World.chatText(me, 3), "You won", "in the open tab")
        t.lacks(World.chatText(me, 1), "You won", "not in the general tab")
        t.eq(#me.errors, 0)
    end },

    { "a chosen chat window gets the line, a closed one falls back to the open tab", function(w, t)
        local me = group(w, { chatTab = 3 })
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Monra", "need", 74):finish("Monra")
        w:advance(15)
        t.has(World.chatText(me, 3), "You won", "in the chosen window")
        t.lacks(World.chatText(me, 1), "You won", "not in the open tab")
        me.ns.db.chatTab = 7 -- no such window
        w:drop(100, item(26, "Linen Cloth")):roll("Monra", "need", 74):finish("Monra")
        w:advance(15)
        t.has(World.chatText(me, 1), "Linen Cloth", "back to the open tab")
        t.eq(#me.errors, 0)
    end },

    { "with the roll window off the result line is still written, once", function(w, t)
        local me = group(w, { rollWindow = false })
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 20):roll("Monra", "need", 74):finish("Monra")
        w:advance(15)
        local _, n = World.chatText(me, 1):gsub("You won", "")
        t.eq(n, 1)
        t.has(World.chatText(me, 1), "74")
        t.eq(#me.errors, 0)
    end },

    { "with the window and the line off nothing is written", function(w, t)
        local me = group(w, { rollWindow = false, chatLine = false })
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Monra", "need", 74):finish("Monra")
        w:advance(15)
        t.lacks(World.chatText(me, 1), "You won")
        t.eq(#me.errors, 0)
    end },
}
