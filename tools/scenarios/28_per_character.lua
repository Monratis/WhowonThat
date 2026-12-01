-- Settings are saved per character (WhoWonThatCharDB); the account file keeps the shared data and the template a new
-- character starts from. Settings saved per account by older versions become that template.

return {
    { "old account-wide settings move to the character, the shared data stays", function(w, t)
        local account = { accent = "blue", autoJunk = true, setupDone = true, windowHintSeen = true,
            newestVersion = "99.0.0" }
        local c = w:addClient({ name = "Monra", class = "MAGE", savedVariables = account })
        t.eq(c.ns.db, c.env.WhoWonThatCharDB)
        t.eq(c.ns.db.accent, "blue")
        t.eq(c.ns.db.autoJunk, true)
        t.eq(account.accent, nil, "no settings left in the account file")
        t.eq(account.newestVersion, "99.0.0")
        t.eq(account.charTemplate.accent, "blue")
        t.eq(#c.errors, 0)
    end },

    { "two characters of one account keep their own settings", function(w, t)
        local a = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { autoJunk = true } })
        local saved, charA = a.reload()
        -- an alt on the same account: starts from the last settings used, then changes them
        local b = w:addClient({ name = "Brakk", class = "WARRIOR", savedVariables = saved })
        t.eq(b.ns.db.autoJunk, true, "a new character starts from the template")
        t.eq(b.ns.db.setupDone, true, "an alt is no new player")
        b.ns.db.autoJunk = false
        b.ns.db.autoUnusable = "pass"
        local saved2, charB = b.reload()
        t.eq(charB.autoJunk, false)
        t.eq(charA.autoJunk, true, "the first character's file is untouched")
        -- the first character again
        local a2 = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved2, charVariables = charA })
        t.eq(a2.ns.db.autoJunk, true)
        t.eq(a2.ns.db.autoUnusable, "off")
        t.eq(#a2.errors + #b.errors, 0)
    end },

    { "the run history and wishlists are shared by the account", function(w, t)
        local a = w:addClient({ name = "Monra", class = "MAGE" })
        a.ns.Wishlist.Toggle(1234)
        local saved = a.reload()
        t.ok(saved.wishlist ~= nil, "the wishlist is in the account file")
        local b = w:addClient({ name = "Brakk", class = "WARRIOR", savedVariables = saved })
        t.eq(b.ns.accountDB.wishlist, saved.wishlist)
        t.ok(not b.ns.Wishlist.Has(1234), "still one character's list")
        t.eq(#b.errors, 0)
    end },
}
