return { { "passes", function(w, t) local c = w:addClient({ name = "Monra", class = "MAGE" }); t.ok(c.ns.L) end } }
