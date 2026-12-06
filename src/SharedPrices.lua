-- Who Won That: auction prices shared inside the group. Each member's Auctionator scanned the auction house on a
-- different day, so one may price an item from this morning and another from last week. When an item drops, whoever
-- holds a scan of it says so over the hidden "WWT" addon channel, and everyone prices the item from the newest scan
-- in the group. Only the items that dropped are talked about, never a whole database.
--   "P:<itemID>,<copper>,<day>;<itemID>,<copper>,<day>;..."   day = days since 1970 (UTC) of the sender's scan
-- Everything from other players is untrusted: checked by pattern, length and range, bounded in size, and a price
-- far from what the receiver's own scan says is ignored (see Prices.lua).
local _, ns = ...

local STALE_DAYS = 14          -- scans older than this are neither sent nor used
local MAX_ITEMS = 300          -- remembered group prices before the memory starts over
local MAX_ENTRIES = 10         -- items per message (about 22 bytes each, the limit is 255)
local MAX_MESSAGES = 3         -- per round, so a loot-heavy boss cannot flood the channel
local SEND_DELAY_MIN, SEND_DELAY_MAX = 1, 4 -- seconds: a random wait, so that not every member answers at once
local RESEND_AFTER = 600       -- seconds before the same item is announced again

local received, receivedCount = {}, 0 -- [itemID] = { price = copper, day = n }
local queued, queuedList = {}, {}     -- items waiting to be announced: [itemID] = link, and their order
local sentAt = {}                     -- [itemID] = GetTime() of our last announcement of it
local flushPending = false

local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Enabled()
    return ns.db ~= nil and ns.db.sharePrices ~= false
end

local function Today()
    return math.floor(time() / 86400)
end

local function IDOf(link)
    return type(link) == "string" and Plain(link) and tonumber(link:match("item:(%d+)")) or nil
end

-- The group's newest price of an item link: { price = copper, day = n }, or nil when nobody has told us (or it is old).
local function Get(link)
    local id = IDOf(link)
    local entry = id and Enabled() and received[id]
    if entry and entry.day >= Today() - STALE_DAYS then
        return entry
    end
    return nil
end

-- One rule everybody applies, so that all members settle on the same scan: the newer day wins, and two scans of the
-- same day go to the lower price (a tie must not leave each member with their own number).
local function Beats(price, day, otherPrice, otherDay)
    return day > otherDay or (day == otherDay and price < otherPrice)
end

local function Remember(id, price, day)
    local old = received[id]
    if old and not Beats(price, day, old.price, old.day) then
        return false
    end
    if not old then
        if receivedCount >= MAX_ITEMS then
            received, receivedCount = {}, 0
        end
        receivedCount = receivedCount + 1
    end
    received[id] = { price = price, day = day }
    return true
end

-- ----- sending -----
local function Flush()
    flushPending = false
    local channel = ns.GroupChannel()
    local list = queuedList
    queued, queuedList = {}, {}
    if not (channel and Enabled()) then
        return
    end
    local parts, messages = {}, 0
    local function Send()
        if #parts > 0 and messages < MAX_MESSAGES then
            messages = messages + 1
            ns.SendComm("P:" .. table.concat(parts, ";"), channel)
        end
        parts = {}
    end
    for _, entry in ipairs(list) do
        local heard = received[entry.id]
        -- someone told the group a scan as good as ours while we waited: nothing to add
        if not (heard and not Beats(entry.price, entry.day, heard.price, heard.day)) then
            parts[#parts + 1] = entry.id .. "," .. entry.price .. "," .. entry.day
            sentAt[entry.id] = GetTime()
            if #parts >= MAX_ENTRIES then
                Send()
            end
        end
    end
    Send()
end

-- An item dropped (or is being rolled): queue our scan of it for the group if we have a recent one.
local function Offer(link)
    if not (Enabled() and ns.commReady and ns.GroupChannel() and ns.AuctionatorScan) then
        return
    end
    local id = IDOf(link)
    if not id or queued[id] then
        return
    end
    local last = sentAt[id]
    if last and GetTime() - last < RESEND_AFTER then
        return
    end
    local ok, price, day = pcall(ns.AuctionatorScan, link)
    if not (ok and type(price) == "number" and type(day) == "number" and price > 0 and price <= 9999999999
        and day >= Today() - STALE_DAYS) then
        return
    end
    price = math.floor(price)
    local heard = received[id]
    if heard and not Beats(price, day, heard.price, heard.day) then
        return -- the group already knows a scan as good as ours
    end
    queued[id] = true
    queuedList[#queuedList + 1] = { id = id, price = price, day = day }
    if not flushPending and C_Timer and C_Timer.After then
        flushPending = true
        C_Timer.After(SEND_DELAY_MIN + math.random() * (SEND_DELAY_MAX - SEND_DELAY_MIN), Flush)
    end
end

-- START_LOOT_ROLL: the item of a roll that just opened.
local function OnRoll(rollID)
    if not (GetLootRollItemLink and type(rollID) == "number" and Plain(rollID)) then
        return
    end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if ok then
        Offer(link)
    end
end

-- ----- receiving -----
local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

local function OnAddonMessage(prefix, text, channel, sender)
    if not (Plain(prefix) and prefix == "WWT") then
        return
    end
    if not (Plain(text) and Plain(channel) and Plain(sender)) then
        return
    end
    if type(text) ~= "string" or #text > 255 or not GROUP_CHANNELS[channel] or type(sender) ~= "string" or #sender > 64 then
        return
    end
    local body = text:match("^P:(.+)$")
    if not body or not Enabled() or ns.IsSelfSender(sender) then
        return
    end
    local today, changed, count = Today(), false, 0
    for entry in body:gmatch("[^;]+") do
        count = count + 1
        if count > MAX_ENTRIES then
            break
        end
        local id, price, day = entry:match("^(%d+),(%d+),(%d+)$")
        if id and #id <= 7 and #price <= 10 and #day <= 6 then
            id, price, day = tonumber(id), tonumber(price), tonumber(day)
            if id > 0 and price > 0 and day >= today - STALE_DAYS and day <= today + 1 then
                if Remember(id, price, day) then
                    changed = true
                end
            end
        end
    end
    if changed and ns.ForgetPrices then
        ns.ForgetPrices() -- the windows ask the price addons again, now including the group's scans
        if ns.RollWindow then
            ns.RollWindow.OnPricesChanged() -- and the ones already open show the new price
        end
        if ns.LootFrames then
            ns.LootFrames.OnPricesChanged()
        end
    end
end

local function Start()
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, _, ...) OnAddonMessage(...) end)
end

-- ===== shared with the other files =====
ns.SharedPrices = { Start = Start, OnRoll = OnRoll, Get = Get, Beats = Beats }
