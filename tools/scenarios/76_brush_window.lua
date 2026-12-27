-- The painted roll window of the Canvas theme: chosen in the settings, or followed from Monra Addons.

return {
    { "Canvas turns the painted look on; other choices leave it off", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local env, Brush = me.env, me.ns.Brush
        env.MonraTheme = { THEMES = { canvas = {}, monra = {} }, Get = function() return "canvas" end }
        me.ns.db.theme = "own"
        t.ok(not Brush.On(), "own look")
        me.ns.db.theme = "canvas"
        t.ok(Brush.On(), "Canvas chosen")
        me.ns.db.theme = "monra_follow"
        t.ok(Brush.On(), "Monra Addons wear Canvas")
        env.MonraTheme.Get = function() return "monra" end
        t.ok(not Brush.On(), "Monra Addons wear another theme")
    end },
}
