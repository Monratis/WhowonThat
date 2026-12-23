-- Quest Buddy's own weights answer for the upgrades (QuestTrackerProAPI.GetUpgradeInfo) when they are the ones scoring.
local World = require("world")
local item = World.item

-- A stand-in for Quest Buddy's API: the helm is a 45% upgrade, `own` says whether its weights are the ones scoring.
local function FakeQTP(own)
    return function(env)
        env.QuestTrackerProAPI = {
            UsesOwnScoring = function() return own ~= false, own ~= false end,
            GetUpgradeInfo = function(link)
                if own == false then return nil end
                if link:find("12640", 1, true) then
                    return { pct = 0.45, text = "+45%" }
                end
                return false
            end,
            OnUpgradesChanged = function() end,
        }
    end
end

local function roll(w, setup)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = {} })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b })
    if setup then
        setup(me.env)
    end
    w:encounter(100, "Hogger")
    w:drop(100, item(12640, "Lionheart Helm")):roll("Brakk", "need", 74):roll("Monra", "greed", 50):finish("Brakk")
    w:advance(4)
    return me
end

return {
    { "Quest Buddy's weights say upgrade: the roll window shows the gain", function(w, t)
        local me = roll(w, FakeQTP(true))
        t.has(World.screen(me), "+45%")
    end },

    { "an older Quest Buddy without the upgrade call is ignored, Pawn still answers", function(w, t)
        local me = roll(w, function(env)
            env.QuestTrackerProAPI = { UsesOwnScoring = function() return true, true end }
            env.PawnIsReady = function() return true end
            env.PawnGetItemData = function(link) return { Link = link } end
            env.PawnIsItemAnUpgrade = function()
                return { { ScaleName = "Frost", LocalizedScaleName = "Frost", PercentUpgrade = 0.12 } }
            end
            env.PawnCommon = { ShowItemLevelUpgrades = false }
        end)
        t.has(World.screen(me), "+12%")
    end },

    { "Quest Buddy present but not scoring, no Pawn: nothing is shown", function(w, t)
        local me = roll(w, FakeQTP(false))
        t.has(World.screen(me), "Lionheart Helm")
        t.lacks(World.screen(me), "+45%")
    end },
}
