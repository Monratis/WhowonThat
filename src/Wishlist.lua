-- Who Won That: the wishlist. Items marked in the loot book (Alt-click) are wanted by this character: when one
-- drops or a roll on it starts, the addon says so in the middle of the screen, in chat and with a sound, and the
-- roll buttons and the roll window mark it with a star. Auto rolls never touch a wished item.
-- Stored for the account, per character (name-realm), in WhoWonThatDB.wishlist, as item IDs.
local _, ns = ...

local L = ns.L
local ItemIDOf = ns.ItemIDOf

local ALERT_AGAIN = 120 -- seconds before the same item may alert again (a drop and its roll are one alert)
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
local alertedAt = {} -- [item ID] = GetTime() of the last alert

local function CharKey()
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then
        return nil
    end
    return name .. "-" .. (type(realm) == "string" and realm or "")
end

-- This character's list ([item ID] = true); nil when there is none yet and create is false.
local function List(create)
    local db, key = ns.accountDB, CharKey()
    if not (db and key) then
        return nil
    end
    if type(db.wishlist) ~= "table" then
        if not create then
            return nil
        end
        db.wishlist = {}
    end
    local list = db.wishlist[key]
    if type(list) ~= "table" then
        if not create then
            return nil
        end
        list = {}
        db.wishlist[key] = list
    end
    return list
end

-- An item ID from an ID or an item link (secret or broken values give nil).
local function IDOf(item)
    if type(item) == "number" then
        return item
    end
    if type(item) ~= "string" or (issecretvalue and issecretvalue(item)) then
        return nil
    end
    return tonumber(ItemIDOf(item)) -- the shared helper gives the ID as text
end

local function Has(item)
    local id = IDOf(item)
    local list = id and List(false)
    return list ~= nil and list[id] == true
end

local function Count()
    local list, n = List(false), 0
    for _ in pairs(list or {}) do
        n = n + 1
    end
    return n
end

-- Adds or removes the item; tells the player and redraws the loot book. Returns whether it is now on the list.
local function Toggle(item, link)
    local id = IDOf(item)
    local list = id and List(true)
    if not list then
        return false
    end
    local on = not list[id] or nil
    list[id] = on
    local name = type(link) == "string" and link or ("item:" .. id)
    ns.Print(L(on and "wish_added" or "wish_removed", name))
    if ns.LootBook and ns.LootBook.Refresh then
        ns.SummaryCall(ns.LootBook.Refresh)
    end
    return on == true
end

-- A wished item dropped or its roll started: one loud alert per item, even when both happen.
local function Seen(link)
    if not Has(link) then
        return
    end
    local id, now = IDOf(link), GetTime and GetTime() or 0
    if alertedAt[id] and now - alertedAt[id] < ALERT_AGAIN then
        return
    end
    alertedAt[id] = now
    local text = L("wish_dropped", link)
    ns.Print(STAR .. " " .. text)
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, STAR .. " " .. text, ChatTypeInfo.RAID_WARNING)
    end
    if PlaySound and SOUNDKIT then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING or 8959, "Master")
    end
end

-- The star put in front of a wished item's name, or nil.
local function Marker(link)
    return Has(link) and STAR or nil
end

-- ===== shared with the other files =====
ns.Wishlist = { Has = Has, Count = Count, Toggle = Toggle, Seen = Seen, Marker = Marker, STAR = STAR }
