-- The "Flat" window theme: the player's own choice of a flat window with no UI addon.

return {
    { "Flat wins over the Blizzard look and draws its windows", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local Theme = me.ns.Theme
        t.eq(Theme.Kind(), "blizzard")
        me.env.WhoWonThatDB.theme = "flat"
        me.ns.db.theme = "flat"
        t.eq(Theme.Kind(), "flat")
        t.ok(Theme.IsFlat(), "flat item frames and edges")
        local f = me.env.CreateFrame("Frame", nil, me.env.UIParent)
        t.eq(Theme.Panel(f), "flat")
        t.ok(Theme.CloseButton(f), "a close button")
    end },
}
