-- The queue strip: several items rolled at once get a slim panel beside the roll window, one line per item with
-- its Need and Greed counts; the mouse over a line lists who chose what, a click shows that roll in the window.
-- One item alone gets no strip.
local World = require("world")
local item = World.item

local function stripLines(c)
    local list = {}
    for _, f in ipairs(c.frames) do
        if f.needMark and f.drop and f:IsVisible() then
            list[#list + 1] = f
        end
    end
    table.sort(list, function(a, b) return a.drop.key < b.drop.key end)
    return list
end

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s })
    w:encounter(100, "Hogger")
    return me
end

return {
    { "one item alone: no strip", function(w, t)
        local me = group(w)
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need")
        w:advance(0.5)
        t.eq(#stripLines(me), 0, "no strip for a single roll")
    end },
    { "two items at once: a line each with Need and Greed counts", function(w, t)
        local me = group(w)
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need"):roll("Seluna", "need"):roll("Monra", "greed")
        w:drop(100, item(26, "Linen Boots")):roll("Brakk", "greed"):roll("Seluna", "pass")
        w:advance(0.5)
        local lines = stripLines(me)
        t.eq(#lines, 2, "a line per item")
        t.eq(lines[1].need:GetText(), "2", "two Need on the sword")
        t.eq(lines[1].greed:GetText(), "1", "one Greed on the sword")
        t.eq(lines[2].need:GetText(), "0", "no Need on the boots")
        t.eq(lines[2].greed:GetText(), "1", "one Greed on the boots")
        lines[2]:GetScript("OnEnter")(lines[2])
        local tip = table.concat(me.env.GameTooltip._lines, "\n")
        t.has(tip, "Linen Boots", "the tooltip names the item")
        t.has(tip, "Brakk", "the tooltip names who chose Greed")
        t.has(tip, "Seluna", "the tooltip names who passed")
        t.lacks(tip, "Monra", "nobody listed who has not chosen on it")
    end },
    { "the strip goes once only one item is left", function(w, t)
        local me = group(w)
        local a = w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 50):roll("Seluna", "pass")
        w:drop(100, item(26, "Linen Boots")):roll("Brakk", "greed")
        w:advance(0.5)
        t.eq(#stripLines(me), 2, "both items listed")
        a:roll("Monra", "pass"):finish("Brakk")
        w:advance(15)
        t.eq(#stripLines(me), 0, "no strip once one item is left")
    end },
    { "a click on an item shows its roll, and it stays until it is over", function(w, t)
        local me = group(w)
        local a = w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need")
        local b = w:drop(100, item(26, "Linen Boots")):roll("Brakk", "greed")
        w:advance(0.5)
        local RW = me.ns.RW
        t.eq(RW.current.item, a.link, "the first item is on screen")
        local lines = stripLines(me)
        lines[2]:GetScript("OnEnter")(lines[2])
        local tip = table.concat(me.env.GameTooltip._lines, "\n")
        t.has(tip, "Click: show this roll", "the tooltip says what a click does")
        lines[2]:GetScript("OnClick")(lines[2])
        t.eq(RW.current.item, b.link, "the clicked item takes the window")
        -- the first one is decided meanwhile: the window still stays on the one the player picked
        a:roll("Seluna", "pass"):roll("Monra", "pass"):finish("Brakk")
        w:advance(3)
        t.eq(RW.current.item, b.link, "the picked roll is not taken away")
        b:roll("Seluna", "pass"):roll("Monra", "pass"):finish("Brakk")
        w:advance(10)
        t.eq(RW.current and RW.current.item, a.link, "then the first one comes back")
        t.ok(RW.current.celebrated, "and its result plays in the window")
        w:advance(15)
        t.eq(#RW.queue, 0, "both gone once over")
        t.eq(#me.errors, 0)
    end },
    { "switching away from a finished roll keeps it until it was seen", function(w, t)
        local me = group(w)
        local a = w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 60):roll("Seluna", "pass")
            :roll("Monra", "pass"):finish("Brakk")
        w:drop(100, item(26, "Linen Boots")):roll("Brakk", "greed")
        w:advance(0.2) -- the number still spins
        local RW = me.ns.RW
        local first = RW.current
        t.eq(first.item, a.link, "the decided item is on screen")
        local lines = stripLines(me)
        lines[2]:GetScript("OnClick")(lines[2])
        w:advance(20)
        t.ok(not first.retired, "not dropped while the player looks at another item")
        t.ok(not first.celebrated, "its result waits for the window")
        lines = stripLines(me)
        lines[1]:GetScript("OnClick")(lines[1])
        w:advance(2)
        t.ok(first.celebrated, "back on screen: the result plays")
        t.eq(#me.errors, 0)
    end },
    { "shift-click links the item and does not switch", function(w, t)
        local me = group(w)
        local a = w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need")
        w:drop(100, item(26, "Linen Boots")):roll("Brakk", "greed")
        w:advance(0.5)
        me.shift = true
        local lines = stripLines(me)
        lines[2]:GetScript("OnClick")(lines[2])
        me.shift = false
        t.eq(me.ns.RW.current.item, a.link, "the window stays on the first item")
    end },
    { "your own pick and number on the icon of an item that is not on screen", function(w, t)
        local me = group(w)
        local a = w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need"):roll("Monra", "greed")
        local b = w:drop(100, item(26, "Linen Boots")):roll("Brakk", "pass"):roll("Monra", "need", 77)
        w:advance(0.5)
        local RW = me.ns.RW
        t.eq(RW.current.item, a.link, "the sword is on screen")
        local lines = stripLines(me)
        t.ok(not lines[1].mine:IsShown(), "nothing on the item the window shows")
        t.ok(lines[2].mine:IsShown(), "your Need on the boots' corner")
        t.eq(lines[2].mineNum:GetText(), "77", "and your number on the icon")
        lines[2]:GetScript("OnClick")(lines[2])
        lines = stripLines(me)
        t.ok(not lines[2].mine:IsShown(), "the boots on screen: the window shows it itself")
        t.ok(lines[1].mine:IsShown(), "your Greed now on the sword's corner")
        t.ok(not lines[1].mineNum:IsShown(), "no number before the game gives one")
        t.eq(#me.errors, 0)
    end },
}
