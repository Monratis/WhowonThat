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
local changeHooks = {}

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
    for _, fn in ipairs(changeHooks) do
        pcall(fn, id, on == true)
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
    -- RaidNotice_AddMessage is only a deprecation fallback in Forever; RaidWarningUtil is the call that stays.
    local color = ChatTypeInfo and ChatTypeInfo.RAID_WARNING
    if RaidWarningUtil and RaidWarningUtil.AddMessage and RaidWarningFrame then
        pcall(RaidWarningUtil.AddMessage, STAR .. " " .. text, color)
    elseif RaidNotice_AddMessage and RaidWarningFrame then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, STAR .. " " .. text, color)
    end
    if PlaySound and SOUNDKIT then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING or 8959, "Master")
    end
end

-- The star put in front of a wished item's name, or nil.
local function Marker(link)
    return Has(link) and STAR or nil
end

local function OnChange(fn)
    if type(fn) == "function" then
        changeHooks[#changeHooks + 1] = fn
    end
end

local function ListCopy()
    local out = {}
    for id, v in pairs(List(false) or {}) do
        if v then
            out[id] = true
        end
    end
    return out
end

local QUEST_AVAIL_ICON = "|TInterface\\GossipFrame\\AvailableQuestIcon:0|t"
local QUEST_ACTIVE_ICON = "|TInterface\\GossipFrame\\ActiveQuestIcon:0|t"

local function QuestItemInfo(item)
    local qtp = _G.QuestTrackerProAPI
    if type(qtp) ~= "table" or type(qtp.GetItemQuestInfo) ~= "function" then
        return nil
    end
    local id = IDOf(item)
    if not id then
        return nil
    end
    local ok, info = pcall(qtp.GetItemQuestInfo, id)
    return ok and type(info) == "table" and info or nil
end

local function QuestItemProtects(item)
    local info = QuestItemInfo(item)
    if not info then
        return false
    end
    local sq = info.startsQuest
    if sq and sq.fits and sq.status ~= "done" then
        return true
    end
    return type(info.neededBySelf) == "table" and #info.neededBySelf > 0
end

-- Returns (markerStringOrNil, statusKindOrNil: "active"|"avail"|"done")
local function QuestItemMarker(item)
    local info = QuestItemInfo(item)
    if not info then
        return nil, nil
    end
    if type(info.neededBySelf) == "table" and #info.neededBySelf > 0 then
        return QUEST_ACTIVE_ICON, "active"
    end
    local sq = info.startsQuest
    if sq then
        if sq.status == "done" then
            return nil, "done"
        elseif sq.fits then
            return QUEST_AVAIL_ICON, "avail"
        end
    end
    return nil, nil
end

local function TipHasText(tip, needle)
    if not (tip and tip.GetName and tip.NumLines and type(needle) == "string") then
        return false
    end
    local prefix = tip:GetName()
    if type(prefix) ~= "string" then
        return false
    end
    local n = tip:NumLines()
    if type(n) ~= "number" or n <= 0 then
        return false
    end
    for i = 1, n do
        local fs = _G[prefix .. "TextLeft" .. i]
        local text = fs and fs.GetText and fs:GetText()
        if type(text) == "string" and text:find(needle, 1, true) then
            return true
        end
    end
    return false
end

local function AddQuestTooltip(tip, item)
    local info = tip and QuestItemInfo(item)
    if not info then
        return
    end
    local sq = info.startsQuest
    if sq and type(sq.name) == "string" then
        if sq.status == "done" then
            tip:AddLine(L("quest_starts_done", sq.name), 0.6, 0.6, 0.6, true)
        else
            tip:AddLine(L("quest_starts", sq.name), 1, 0.82, 0, true)
        end
    end
    if type(info.neededBySelf) == "table" then
        for _, q in ipairs(info.neededBySelf) do
            if q.title and not TipHasText(tip, q.title) then
                tip:AddLine(L("quest_needed", q.text or q.title), 1, 0.82, 0, true)
            end
        end
    end
    if type(info.neededByParty) == "table" and #info.neededByParty > 0 then
        -- A member whose progress the tooltip already shows (Quest Tracker Pro writes "Name 1/3" in class colours,
        -- the game's own quest block a line with the name) is left out; the line goes only when someone remains.
        local parts = {}
        for _, p in ipairs(info.neededByParty) do
            local name, ful, req = p.name or "?", p.ful or 0, p.req or 0
            if not (TipHasText(tip, name .. "|r " .. ful .. "/" .. req) or TipHasText(tip, name .. " " .. ful .. "/" .. req)
                or TipHasText(tip, string.format("%s (%d/%d)", name, ful, req))) then
                parts[#parts + 1] = string.format("%s (%d/%d)", name, ful, req)
            end
        end
        if #parts > 0 then
            tip:AddLine(L("quest_party_need", table.concat(parts, ", ")), 0.55, 0.76, 1, true)
        end
    end
end

-- ===== shared with the other files =====
ns.Wishlist = { Has = Has, Count = Count, Toggle = Toggle, Seen = Seen, Marker = Marker, STAR = STAR,
    OnChange = OnChange, ListCopy = ListCopy }
ns.QuestItemProtects, ns.QuestItemMarker, ns.AddQuestTooltip = QuestItemProtects, QuestItemMarker, AddQuestTooltip
