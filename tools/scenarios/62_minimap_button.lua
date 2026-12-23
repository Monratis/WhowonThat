-- The minimap button: shown by the setting, clicks open the book / the settings, dragging turns it around the
-- minimap (round or square), the tooltip lists the clicks.
local function button(me) return me.env.WhoWonThatMinimapButton end

return {
    { "the button is there on a fresh install and the setting hides and shows it", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        t.ok(button(me) and button(me):IsShown(), "shown by default")
        me.ns.db.minimapButton = false
        me.ns.MinimapButton.Apply()
        t.ok(not button(me):IsShown(), "hidden")
        me.ns.db.minimapButton = true
        me.ns.MinimapButton.Apply()
        t.ok(button(me):IsShown(), "shown again")
    end },

    { "with the setting off from the start no button is even made", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { minimapButton = false } })
        t.eq(button(me), nil)
        me.ns.MinimapButton.Apply() -- still nothing, and no error
        t.eq(button(me), nil)
    end },

    { "left click opens the loot book, right click the settings", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local click = button(me):GetScript("OnClick")
        click(button(me), "LeftButton")
        t.ok(me.env.WhoWonThatLootBook and me.env.WhoWonThatLootBook:IsShown(), "book opened")
        click(button(me), "LeftButton")
        t.ok(not me.env.WhoWonThatLootBook:IsShown(), "second click closes it")
        local opened = false
        me.env.MonraHub = { OpenAt = function(_, name) opened = name end }
        click(button(me), "RightButton")
        t.eq(opened, "WhoWonThat")
    end },

    { "dragging turns the button around the minimap and the angle is kept", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = button(me)
        me.env.Minimap.GetCenter = function() return 500, 500 end
        me.env.GetCursorPosition = function() return 500, 600 end -- straight above the centre
        b:GetScript("OnDragStart")(b)
        t.ok(b:GetScript("OnUpdate"), "follows the cursor while dragging")
        b:GetScript("OnUpdate")(b)
        t.eq(me.ns.db.minimapAngle, 90)
        me.env.GetCursorPosition = function() return 400, 500 end -- left
        b:GetScript("OnUpdate")(b)
        t.eq(me.ns.db.minimapAngle, 180)
        b:GetScript("OnDragStop")(b)
        t.eq(b:GetScript("OnUpdate"), nil, "stops following")
        t.eq(#me.errors, 0)
    end },

    { "no cursor or minimap position: dragging does nothing and does not error", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = button(me)
        local before = me.ns.db.minimapAngle
        me.env.Minimap.GetCenter = function() return nil end
        me.env.GetCursorPosition = function() return nil end
        b:GetScript("OnDragStart")(b)
        b:GetScript("OnUpdate")(b)
        t.eq(me.ns.db.minimapAngle, before)
        t.eq(#me.errors, 0)
    end },

    { "a square minimap keeps the button on its edge, a round one on a circle", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = button(me)
        local function where(shape, angle)
            me.env.GetMinimapShape = function() return shape end
            me.ns.db.minimapAngle = angle
            me.ns.MinimapButton.Apply()
            local _, _, _, x, y = b:GetPoint()
            return x, y
        end
        local rx, ry = where("ROUND", 45)
        local sx, sy = where("SQUARE", 45)
        t.ok(math.abs(math.sqrt(rx * rx + ry * ry) - 80) < 0.01, "round: radius 70 + 10")
        t.ok(sx > rx and sy > ry, "square: the corner is further out")
        t.ok(math.abs(sx) <= 80 * 1.0001 and math.abs(sy) <= 80 * 1.0001, "square: clamped to the edge")
        t.eq(#me.errors, 0)
    end },

    { "the tooltip lists both clicks and the drag; leaving hides it", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local b = button(me)
        b:GetScript("OnEnter")(b)
        t.ok(me.env.GameTooltip:IsShown(), "tooltip shown")
        b:GetScript("OnLeave")(b)
        t.ok(not me.env.GameTooltip:IsShown(), "tooltip hidden")
        t.eq(#me.errors, 0)
    end },
}
