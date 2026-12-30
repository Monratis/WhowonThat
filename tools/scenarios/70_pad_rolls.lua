-- With a controller (Gamepad style) the roll rows are ours and are driven by Select and the face buttons.
local Wow = require("wow")
local World = require("world")

local function client(w, binds, clicked)
    local new = Wow.new
    Wow.new = function(spec)
        local c = new(spec)
        local env = c.env
        env.MonraGamepad = { IsGamepadStyle = function() return true end,
            OnStyleChanged = function() return function() end end }
        env.ClearOverrideBindings = function() for k in pairs(binds) do binds[k] = nil end end
        env.SetOverrideBindingClick = function(_, _, key, name) binds[key] = name end
        env.RollOnLoot = function(id, rollType) clicked[#clicked + 1] = id .. ":" .. rollType end
        return c
    end
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    Wow.new = new
    return me
end

local function press(me, binds, key)
    local b = me.env[binds[key]]
    b:GetScript("OnClick")(b)

end

return {
    { "no roll by accident: a double tap, another button, a second roll, a pick left alone", function(w, t)
        local binds, clicked = {}, {}
        local me = client(w, binds, clicked)
        w:advance(1)
        me.startRoll(1, World.item(25, "Worn Shortsword"), 60)
        me.startRoll(2, World.item(26, "Rusty Hatchet"), 60)
        w:advance(1)
        press(me, binds, "PADBACK")
        press(me, binds, "PAD1")
        press(me, binds, "PAD1")
        t.count(clicked, 0, "a double tap")
        w:advance(0.5)
        press(me, binds, "PAD3")
        t.count(clicked, 0, "another button only marks its own choice")
        w:advance(0.5)
        press(me, binds, "PAD3")
        t.count(clicked, 1)
        w:advance(0.5)
        t.ok(not binds.PAD1, "one roll gives the buttons back, the next item is not under the thumb")
        press(me, binds, "PADBACK")
        w:advance(11)
        t.ok(not binds.PAD1, "a pick left alone gives them back")
        t.eq(#me.errors, 0)
    end },
    { "the picked item's tooltip shows and follows the pick", function(w, t)
        local binds, clicked = {}, {}
        local me = client(w, binds, clicked)
        local tip = me.env.GameTooltip
        w:advance(1)
        me.startRoll(1, World.item(25, "Worn Shortsword"), 60)
        me.startRoll(2, World.item(26, "Rusty Hatchet"), 60)
        w:advance(1)
        t.ok(not tip:IsShown(), "nothing before Select")
        press(me, binds, "PADBACK")
        t.ok(tip:IsShown(), "shown with the pick")
        local first = tip:GetOwner()
        press(me, binds, "PADDUP")
        t.ok(tip:IsShown() and tip:GetOwner() ~= first, "follows the D-pad")
        press(me, binds, "PADBACK")
        t.ok(not tip:IsShown(), "gone with the pick")
        t.eq(#me.errors, 0)
    end },
    { "D-pad up moves to the roll above", function(w, t)
        local binds, clicked = {}, {}
        local me = client(w, binds, clicked)
        w:advance(1)
        me.startRoll(1, World.item(25, "Worn Shortsword"), 60)
        me.startRoll(2, World.item(26, "Rusty Hatchet"), 60)
        w:advance(1)
        press(me, binds, "PADBACK")
        press(me, binds, "PADLSTICKUP")
        press(me, binds, "PADLSTICKDOWN")
        press(me, binds, "PADDUP")
        press(me, binds, "PAD1")
        w:advance(0.5)
        press(me, binds, "PAD1")
        t.eq(clicked[1], "2:1", "the upper row is the newer roll")
        t.eq(#me.errors, 0)
    end },
    { "Select picks the roll, B passes, a fight gives the buttons back", function(w, t)
        local binds, clicked = {}, {}
        local me = client(w, binds, clicked)
        w:advance(1)
        me.startRoll(1, World.item(25, "Worn Shortsword"), 60)
        w:advance(1)
        t.ok(binds.PADBACK, "Select is offered")
        t.ok(not binds.PAD1, "the face buttons stay the player's until Select")
        press(me, binds, "PADBACK")
        t.ok(binds.PAD1 and binds.PAD2 and binds.PADDUP, "picked")
        press(me, binds, "PAD2")
        t.count(clicked, 0, "one press rolls nothing")
        w:advance(0.5)
        press(me, binds, "PAD2")
        t.eq(clicked[1], "1:0", "B twice passes")
        w:advance(2)
        t.ok(not binds.PADBACK and not binds.PAD1, "given back after the last roll")
        me.startRoll(2, World.item(26, "Rusty Hatchet"), 60)
        w:advance(1)
        me.fire("PLAYER_REGEN_DISABLED") -- the game sends it just before the lockdown
        t.ok(not binds.PADBACK, "given back for the fight")
        t.eq(#me.errors, 0)
    end },
}
