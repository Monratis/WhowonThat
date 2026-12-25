-- Seen in game: PLAYER_LOGIN arrived with ns.db still unset. The settings are loaded then, without an error.
return {
    { "login loads the settings when ADDON_LOADED did not", function(w, t)
        local c = w:addClient({ name = "Monra", class = "MAGE", login = false })
        c.ns.db = nil
        c.login()
        t.ok(c.ns.db, "settings loaded")
        t.eq(#c.errors, 0)
    end },
}
