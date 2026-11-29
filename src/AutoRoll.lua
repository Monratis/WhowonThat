-- Who Won That: optional auto roll rules for the roll buttons. Every rule is off until the player turns it on.
--  * Cheap items: Greed on items worth less than a set value (needs an item value: a price addon or a vendor price).
--  * Items your class would not use (the ones a Need would flag as ninja loot): Greed or Pass.
-- The addon never rolls Need for you. An auto roll waits AUTO_DELAY seconds with a countdown on its button, so the
-- player can still pick by hand; the countdown is drawn and fired by LootFrames. Items on the wishlist, Pawn
-- upgrades and a Greed on a bind on pickup item (it would ask to bind) are always left to the player.
local _, ns = ...

local L = ns.L
local UsableName = ns.UsableName

local GREED, PASS = 2, 0
local AUTO_DELAY = 10 -- seconds the player has to choose before the auto roll

local function MyClass()
    if not UnitClass then
        return nil
    end
    local _, class = UnitClass("player")
    return type(class) == "string" and class or nil
end

-- The roll an active rule picks for this item (GREED or PASS) and why, or nil to leave it to the player.
-- info: what GetLootRollItemInfo gave (5 = bind on pickup, 7 = can Greed).
local function Decide(link, info)
    local db = ns.db
    if not (db and UsableName(link) and type(info) == "table") then
        return nil
    end
    if ns.Wishlist.Has(link) or ns.UpgradeMarker(link) then
        return nil
    end
    local canGreed = info[7] == true and info[5] ~= true
    local unusable = db.autoUnusable
    if unusable == "greed" or unusable == "pass" then
        local class = MyClass()
        if class and not ns.CanClassUse(class, link) then
            if unusable == "pass" then
                return PASS, L("auto_why_unusable")
            elseif canGreed then
                return GREED, L("auto_why_unusable")
            end
        end
    end
    local below = tonumber(db.autoGreedBelow) or 0
    if below > 0 and canGreed then
        local price = ns.ItemPrice(link)
        if price and price < below * 100 then
            return GREED, L("auto_why_cheap", ns.FormatMoney(below * 100))
        end
    end
    return nil
end

-- Any rule on at all (nothing to check otherwise).
local function Active()
    local db = ns.db
    return db ~= nil and ((tonumber(db.autoGreedBelow) or 0) > 0
        or db.autoUnusable == "greed" or db.autoUnusable == "pass")
end

-- ===== shared with the other files =====
ns.AutoRoll = { Decide = Decide, Active = Active, DELAY = AUTO_DELAY }
