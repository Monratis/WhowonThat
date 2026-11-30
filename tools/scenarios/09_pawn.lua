-- Pawn's upgrade arrow on the roll buttons / in the roll window, and the Integrations page of the settings.
local World = require("world")
local item = World.item

-- A stand-in for Pawn's public calls: the helm is a 12% upgrade on the "Frost" scale, nothing else is.
local function FakePawn(env, ready)
    env.PawnIsReady = function() return ready ~= false end
    env.PawnGetItemData = function(link) return { Link = link } end
    env.PawnIsItemAnUpgrade = function(it)
        if it.Link:find("12640", 1, true) then
            return { { ScaleName = "Frost", LocalizedScaleName = "Frost", PercentUpgrade = 0.12 } }
        end
        return nil
    end
    env.PawnCommon = { ShowItemLevelUpgrades = false }
end

local function roll(w, sv, pawn)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = sv or {} })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b })
    if pawn then
        pawn(me.env)
    end
    w:encounter(100, "Hogger")
    w:drop(100, item(12640, "Lionheart Helm")):roll("Brakk", "need", 74):roll("Monra", "greed", 50):finish("Brakk")
    w:advance(4)
    return me
end

-- every text of a frame and its children, color codes removed
local function Texts(frame, out)
    out = out or {}
    if frame._text and frame._text ~= "" then
        out[#out + 1] = (frame._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    for _, ch in ipairs(frame._children or {}) do
        Texts(ch, out)
    end
    return out
end

-- the Integrations page: the one sub-page drawn by the addon itself (a frame), not a list of settings
local function Page(c)
    for _, sub in ipairs(c.settings.subcategories) do
        if sub.frame then
            return sub.frame, sub
        end
    end
    return nil
end

return {
    { "Pawn says upgrade: the roll window shows the gain and the scale", function(w, t)
        local me = roll(w, nil, FakePawn)
        local screen = World.screen(me)
        t.has(screen, "+12%")
        t.has(screen, "Frost")
    end },

    { "no Pawn: no arrow and no error", function(w, t)
        local me = roll(w)
        t.has(World.screen(me), "Lionheart Helm")
        t.lacks(World.screen(me), "+12%")
    end },

    { "Pawn not ready yet: nothing is shown", function(w, t)
        local me = roll(w, nil, function(env) FakePawn(env, false) end)
        t.lacks(World.screen(me), "+12%")
    end },

    { "with Pawn the arrow is always on, even for a player who once turned it off", function(w, t)
        local me = roll(w, { showUpgrades = false }, FakePawn)
        t.has(World.screen(me), "Lionheart Helm")
        t.has(World.screen(me), "+12%")
    end },

    { "the Integrations page lists the addons, their state and a link", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        FakePawn(me.env)
        local page, sub = Page(me)
        t.ok(page, "the Integrations page must be registered")
        t.eq(sub.name, "Integrations")
        page:GetScript("OnShow")(page)
        local text = table.concat(Texts(page), "\n")
        t.has(text, "Pawn")
        t.has(text, "Auctionator")
        t.has(text, "Active")        -- Pawn
        t.has(text, "Not installed") -- the rest
        t.has(text, "CurseForge")
        t.has(text, "tukui.org")
    end },
}
