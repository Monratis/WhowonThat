-- an error the addon reports to the game's error handler must fail the scenario even when no assertion fails
return { { "addon error fails", function(w, t)
    local c = w:addClient({ name = "Monra", class = "MAGE" })
    c.env.geterrorhandler()("boom from the addon")
end } }
