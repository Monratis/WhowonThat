-- Properties of the pure helpers, checked over many inputs instead of a handful: roll numbers, secret values,
-- the roll-line parser (any word order the game's languages use, names full of pattern characters), money text.
local ITEM = "|cffa335ee|Hitem:12640::::::::60:::::::::|h[Lionheart Helm]|h|r"

local function playerLink(name) return "|Hplayer:" .. name .. ":1:PARTY|h[" .. name:match("^[^%-]+") .. "]|h" end

local function client(w, globals)
    local me = w:addClient({ name = "Monra", class = "MAGE", globals = globals })
    return me
end

return {
    { "RollNumber accepts exactly the whole numbers 1 to 100", function(w, t)
        local R = client(w).ns.RollNumber
        for n = -3, 110 do
            local want = (n >= 1 and n <= 100) and n or nil
            t.eq(R(n), want, "RollNumber(" .. n .. ")")
        end
        for _, bad in ipairs({ 0.5, 1.5, 99.99, 100.01, 0 / 0, math.huge, -math.huge, 2 ^ 53, 29345282, 30329345 }) do
            t.eq(R(bad), nil, "RollNumber(" .. tostring(bad) .. ")")
        end
        for _, bad in ipairs({ "5", true, {}, false }) do
            t.eq(R(bad), nil, "RollNumber(" .. type(bad) .. ")")
        end
        t.eq(R(nil), nil)
    end },

    { "secret values are never plain, never read, never compared", function(w, t)
        local me = client(w)
        me.env.issecretvalue = function(v) return v == "hidden" or v == 666 end
        t.ok(me.ns.PlainString("shown"))
        t.ok(not me.ns.PlainString("hidden"))
        t.ok(not me.ns.PlainString(5), "a number is not a string")
        t.ok(me.ns.PlainNumber(7))
        t.ok(not me.ns.PlainNumber(666))
        t.ok(not me.ns.PlainNumber("7"))
        t.ok(me.ns.IsSecret("a", "hidden"), "any secret among many")
        t.ok(not me.ns.IsSecret("a", "b", 3))
        t.ok(not me.ns.IsSecret(), "nothing at all")
        t.eq(me.ns.RollNumber(666), nil)
        -- a client without issecretvalue has no secrets, and the function is looked up on each call
        me.env.issecretvalue = nil
        t.ok(me.ns.PlainString("hidden"))
        me.env.issecretvalue = function() return true end
        t.ok(not me.ns.PlainString("hidden"), "installed later: still honoured")
    end },

    { "every roll line parses to the right roll, kind and item for all 100 numbers", function(w, t)
        local me = client(w)
        local P = me.ns.Parse
        for n = 1, 100 do
            local need = P(("Need Roll - %d for %s by %s"):format(n, ITEM, playerLink("Brakk")))
            t.ok(need and need.kind == "need" and need.roll == n, "need " .. n)
            t.eq(need.item, ITEM)
            t.eq(need.short, "Brakk")
            local greed = P(("Greed Roll - %d for %s by %s"):format(n, ITEM, playerLink("Brakk")))
            t.ok(greed and greed.kind == "greed" and greed.roll == n, "greed " .. n)
        end
    end },

    { "player names full of pattern characters and realms still parse", function(w, t)
        local me = client(w)
        for _, name in ipairs({ "Brakk-Some Realm", "Mo%nra-Realm", "Br(a)kk-Realm", "Brakk.-Realm", "A-B", "Zoë-Realm", "Bra^kk-R",
            "Brakk$-R", "[x]-R", "Bräkk-Reälm" }) do
            local r = me.ns.Parse(("Greed Roll - %d for %s by %s"):format(42, ITEM, playerLink(name)))
            t.ok(r and r.roll == 42, "roll for " .. name)
            t.eq(r.item, ITEM, "item for " .. name)
            t.ok(r.player and r.player:find(name:match("^[^%-]+"), 1, true), "player for " .. name)
        end
    end },

    { "the same fields in another order (other languages) give the same result", function(w, t)
        -- globals are read when the first loot line arrives, so they are set before it does
        local me = client(w, {
            LOOT_ROLL_ROLLED_NEED = "%3$s: Bedarf %1$d fuer %2$s",
            LOOT_ROLL_ROLLED_GREED = "%2$s hat %1$d gewuerfelt: Gier auf %3$s",
        })
        local a = me.ns.Parse(("%s: Bedarf %d fuer %s"):format(playerLink("Brakk"), 77, ITEM))
        t.ok(a and a.kind == "need" and a.roll == 77, "need, name first")
        t.eq(a.item, ITEM)
        t.eq(a.short, "Brakk")
        local b = me.ns.Parse(("%s hat %d gewuerfelt: Gier auf %s"):format(playerLink("Brakk"), 5, ITEM))
        t.ok(b and b.kind == "greed" and b.roll == 5, "greed, number second")
    end },

    { "lines that are not rolls give nil, whatever they hold", function(w, t)
        local P = client(w).ns.Parse
        for _, line in ipairs({ "", " ", "hello", "Need Roll - for by", "Need Roll - 1000 for x by y", "Need Roll - -5 for " .. ITEM,
            "You receive loot: " .. ITEM .. ".", string.rep("a", 5000), "%s %d", "|Hitem:1|h|h" }) do
            local r = P(line)
            t.ok(r == nil or r.roll == nil or (r.roll >= 1 and r.roll <= 100), "no junk roll from: " .. line:sub(1, 30))
        end
        t.eq(P("Everyone passed on: " .. ITEM).allPassed, true)
    end },

    { "money text: whole coins in, readable text out, for a wide range of amounts", function(w, t)
        local me = client(w)
        me.env.C_CurrencyInfo, me.env.GetCoinTextureString = nil, nil -- the plain-text fallback
        local F = me.ns.FormatMoney
        t.eq(F(0), "0c")
        t.eq(F(5), "5c")
        t.eq(F(100), "1s")
        t.eq(F(10000), "1g")
        t.eq(F(10101), "1g 1s 1c")
        t.eq(F(123456789), "12345g 67s 89c")
        t.eq(F(123456789, 2), "12345g 67s", "detail 2 drops the copper")
        t.eq(F(123456789, 1), "12345g", "detail 1 keeps the gold")
        t.eq(F(99, 1), "99c", "small amounts keep what they have")
        local state = 99
        for _ = 1, 500 do
            state = (state * 1103515245 + 12345) % 2147483648
            local copper = state % 100000000
            for detail = 1, 3 do
                local text = F(copper, detail)
                t.ok(type(text) == "string" and text ~= "", "text for " .. copper)
                t.ok(not text:find("%-") and not text:find("nan") and not text:find("e%+"), "plain digits: " .. text)
            end
            t.ok(#F(copper, 1) <= #F(copper, 3), "less detail is never longer")
        end
    end },
}
