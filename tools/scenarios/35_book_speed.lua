-- The loot book's background work with Pawn: the dungeons in your level range are asked first, they are asked
-- a while after login (before the book is ever opened), and never during a fight.
local RAGEFIRE_FIRST = 272996 -- Oggleflint's first item: Ragefire Chasm (levels 13-18) is the first dungeon

-- A client at level 15 whose game has every item loaded, with a Pawn that notes the order it was asked in.
local function setup(w)
    local me = w:addClient({ name = "Monra", class = "MAGE", level = 15, savedVariables = { rollWindow = false } })
    local env = me.env
    local function info(id)
        id = tonumber(tostring(id):match("item:(%d+)")) or tonumber(id)
        return "Item " .. id, "|cffffffff|Hitem:" .. id .. "::|h[Item " .. id .. "]|h|r", 2
    end
    env.C_Item.GetItemInfo = info
    env.GetItemInfo = info
    me.asked = {}
    env.PawnIsReady = function() return true end
    env.PawnGetItemData = function(link)
        me.asked[#me.asked + 1] = tonumber(link:match("item:(%d+)"))
        return { Link = link }
    end
    env.PawnIsItemAnUpgrade = function() return nil end
    env.PawnCommon = { ShowItemLevelUpgrades = false }
    return me
end

local function asked(me, id)
    for _, x in ipairs(me.asked) do
        if x == id then return true end
    end
    return false
end

return {
    { "a while after login Pawn is asked about the dungeons in your range, before the book is opened", function(w, t)
        local me = setup(w)
        w:advance(5)
        t.eq(#me.asked, 0, "nothing asked right after login")
        w:advance(20)
        t.ok(asked(me, RAGEFIRE_FIRST), "Ragefire Chasm's loot was asked in the background")
        t.ok(me.env.WhoWonThatLootBook == nil, "the book itself was not built")
        local n = #me.asked
        w:advance(5)
        t.eq(#me.asked, n, "only the dungeons in range: nothing more is asked without the book")
    end },
    { "opening the book asks the dungeons in your level range first", function(w, t)
        local me = setup(w)
        me.slash("/wwt book")
        w:advance(0.05)
        t.ok(#me.asked > 0, "Pawn was asked")
        t.eq(me.asked[1], RAGEFIRE_FIRST, "the first item asked")
    end },
    { "Pawn is not asked during a fight, and goes on after it", function(w, t)
        local me = setup(w)
        me.combat = true
        me.slash("/wwt book")
        w:advance(2)
        t.eq(#me.asked, 0, "nothing asked in combat")
        me.combat = false
        w:advance(0.1)
        t.ok(#me.asked > 0, "asked once the fight is over")
    end },
    { "the first open loads only the pictures of the cards in view; scrolling brings the rest", function(w, t)
        local me = setup(w)
        me.slash("/wwt book")
        local function cards()
            local set, waiting = 0, 0
            for _, f in ipairs(me.frames) do
                if f.artOf and f:IsShown() then
                    if f.pictured == nil then waiting = waiting + 1 else set = set + 1 end
                end
            end
            return set, waiting
        end
        local set, waiting = cards()
        t.ok(set > 0, "the cards in view have their picture")
        t.ok(waiting > 0, "the cards further down wait for theirs")
        local scroll = me.env.WhoWonThatLootBook.homeScroll
        for _ = 1, 40 do
            scroll:GetScript("OnMouseWheel")(scroll, -1)
        end
        local _, after = cards()
        t.ok(after < waiting, "scrolling down gave more cards their picture")
    end },
    { "the first open counts only the dungeons in your range; the others follow in the background", function(w, t)
        local me = setup(w)
        local asks = 0
        local info = me.env.C_Item.GetItemInfo
        local function counting(id) asks = asks + 1; return info(id) end
        me.env.C_Item.GetItemInfo, me.env.GetItemInfo = counting, counting
        me.slash("/wwt book")
        local atOpen = asks
        t.ok(atOpen > 0 and atOpen < 300, "a few items asked at the open, not every dungeon's (" .. atOpen .. ")")
        w:advance(3)
        t.ok(asks > atOpen + 300, "the other dungeons were counted afterwards (" .. asks .. ")")
    end },
}
