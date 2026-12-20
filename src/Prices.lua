-- Who Won That: item values for the loot summary. The prices come from a price addon (Auctionator, TradeSkillMaster,
-- AuctionDB, Naowh, Forever Ledger, Booty Bay Broker Quest Tracker Pro's own scan or Monra - Libraries), so a value is only shown when one is installed and knows the item. Nothing is shown (and
-- nothing breaks) otherwise.
local _, ns = ...

local IsSecret, PlainString = ns.IsSecret, ns.PlainString
local CALLER_ID = "WhoWonThat" -- Auctionator wants every caller of its API to name itself

local function Positive(value)
    if IsSecret(value) then
        return nil
    end
    return type(value) == "number" and value > 0 and value < math.huge and value or nil
end

-- Price sources, tried in this order; the first one that knows the item wins. Each one is looked up when asked
-- (not at load), because the price addons may load after this one.
-- TSM price source expression (checked against TSM's own source list): the latest AuctionDB snapshot value, then
-- its minimum buyout, then the 14-day market value
local TSM_PRICE = "first(DBRecent, DBMinBuyout, DBMarket)"

local function ItemIDOf(link)
    return tonumber(link:match("item:(%d+)"))
end

local dbKeysByLink, dbKeyCount = {}, 0 -- Auctionator database keys by item link
local priceMemory, priceCount = {}, 0 -- remembered values by item link (see ItemPrice)
local materialMemory = {} -- remembered auction prices of disenchant materials by item ID (see DisenchantValue)
-- Quest Tracker Pro's own auction house scan (QuestTrackerProAPI). Listed twice: first while the player picked it as
-- the auction house scanner, else last.
local function QTP(picked)
    return {
        name = "Monra - Quest Buddy",
        present = function()
            local api = _G.QuestTrackerProAPI
            if type(api) ~= "table" or type(api.GetAuctionPrice) ~= "function" then
                return nil
            end
            local scans = type(api.ScansAuctionHouse) == "function" and api.ScansAuctionHouse() == true
            return scans == picked and api or nil
        end,
        price = function(api, link)
            return (api.GetAuctionPrice(link))
        end,
    }
end

local PROVIDERS = {
    QTP(true),
    { -- Auctionator: the last seen auction house listing
        name = "Auctionator",
        present = function()
            local auctionator = _G.Auctionator
            local api = type(auctionator) == "table" and type(auctionator.API) == "table" and auctionator.API.v1
            return type(api) == "table" and type(api.GetAuctionPriceByItemLink) == "function" and api or nil
        end,
        price = function(api, link)
            -- The way Auctionator's own tooltip does it: its database keys for the item (gear and bags can be stored
            -- under a key with the item level) and the first one that has a price. Its public API only manages that
            -- when the item data is already loaded, so the keys are kept from the first lookup that finished.
            local auctionator = _G.Auctionator
            local keyFor = type(auctionator.Utilities) == "table" and auctionator.Utilities.DBKeyFromLink
            local db = auctionator.Database
            if type(keyFor) == "function" and type(db) == "table" and type(db.GetFirstPrice) == "function" then
                if not dbKeysByLink[link] then
                    if dbKeyCount > 300 then
                        dbKeysByLink, dbKeyCount = {}, 0
                    end
                    keyFor(link, function(keys)
                        if type(keys) == "table" and #keys > 0 then
                            dbKeysByLink[link] = keys
                            dbKeyCount = dbKeyCount + 1
                            priceMemory[link] = nil -- a value remembered before the keys came may lack the auction price
                            materialMemory[ItemIDOf(link) or link] = nil
                        end
                    end)
                end
                local keys = dbKeysByLink[link]
                local found = keys and Positive(db:GetFirstPrice(keys))
                if found then
                    return found
                end
            end
            local price = api.GetAuctionPriceByItemLink(CALLER_ID, link)
            if Positive(price) then
                return price
            end
            -- the link lookup can come back empty (e.g. while item data is still loading) although the plain
            -- item is in the database, so ask by item ID too
            local id = tonumber(link:match("item:(%d+)"))
            return id and type(api.GetAuctionPriceByItemID) == "function" and api.GetAuctionPriceByItemID(CALLER_ID, id)
        end,
    },
    { -- TradeSkillMaster: the latest AuctionDB snapshot (the way SkillUp Forever reads it), asked by item ID
        name = "TSM",
        present = function()
            local tsm = _G.TSM_API
            return type(tsm) == "table" and type(tsm.GetCustomPriceValue) == "function" and tsm or nil
        end,
        price = function(tsm, link)
            -- TSM wants its own item string (it keeps gear versions apart); the plain "i:<id>" is the fallback.
            -- It raises an error for a string it cannot use, which the caller's pcall absorbs.
            local id = ItemIDOf(link)
            local itemString = type(tsm.ToItemString) == "function" and tsm.ToItemString(link) or nil
            local value = itemString and tsm.GetCustomPriceValue(TSM_PRICE, itemString)
            if not Positive(value) and id then
                value = tsm.GetCustomPriceValue(TSM_PRICE, "i:" .. id)
            end
            return value
        end,
    },
    { -- Auctioneer: the cheapest buyout in its scan, else its market value
        name = "Auctioneer",
        present = function()
            local auctioneer = _G.AucAdvanced
            local api = type(auctioneer) == "table" and auctioneer.API
            return type(api) == "table" and type(api.QueryImage) == "function"
                and type(api.GetMarketValue) == "function" and api or nil
        end,
        price = function(api, link)
            local id, best = ItemIDOf(link), nil
            -- a link's name tells a random suffix apart: "of the Bear" is not priced as "of the Owl"
            local name = link:match("|h%[(.-)%]|h")
            for _, row in ipairs(id and api.QueryImage({ itemId = id }) or {}) do
                -- the row's name, stack size and buyout
                local own = not name or not row[9] or row[9] == name
                local count, buyout = row[11] or 1, own and Positive(row[17])
                local each = buyout and math.floor(buyout / math.max(1, count))
                if each and (not best or each < best) then
                    best = each
                end
            end
            return best or api.GetMarketValue(link)
        end,
    },
    { -- AuctionDB: the last price it recorded on the current auction house
        name = "AuctionDB",
        present = function()
            local db = _G.AuctionDB
            return type(db) == "table" and type(db.LastPrice) == "function" and type(db.ViewHouse) == "function" and db or nil
        end,
        price = function(db, link)
            local id = ItemIDOf(link)
            local point = id and db:LastPrice(id, db:ViewHouse())
            return type(point) == "table" and point[2] or nil
        end,
    },
    { -- Naowh Forever
        name = "Naowh",
        present = function()
            local naowh = _G.NaowhForever
            return type(naowh) == "table" and type(naowh.AuctionPrice) == "function" and naowh or nil
        end,
        price = function(naowh, link)
            local id = ItemIDOf(link)
            return id and naowh.AuctionPrice(id)
        end,
    },
    { -- Forever Ledger
        name = "Forever Ledger",
        present = function()
            local ledger = _G.ForeverLedgerAPI
            return type(ledger) == "table" and ledger.version == 1 and type(ledger.GetPrice) == "function" and ledger or nil
        end,
        price = function(ledger, link)
            local id = ItemIDOf(link)
            return id and (ledger.GetPrice(id))
        end,
    },
    { -- Booty Bay Broker: its documented price call (BootyBayBrokerAPI, API.md) - copper first, nil when it holds none
        name = "Booty Bay Broker",
        present = function()
            local api = _G.BootyBayBrokerAPI
            return type(api) == "table" and type(api.GetItemPrice) == "function" and api or nil
        end,
        price = function(api, link)
            -- a link naming one version of a piece of gear answers only that version's own figure,
            -- so ask by item ID when the link has none
            local copper = api.GetItemPrice(link)
            if not Positive(copper) then
                local id = ItemIDOf(link)
                copper = id and api.GetItemPrice(id)
            end
            return copper
        end,
    },
    QTP(false),
    { -- the prices Monra - Libraries ships (Blizzard's API, renewed twice a day): older than any scan, so last
        name = "Blizzard AH data",
        present = function()
            local data = _G.MonraAHData
            return type(data) == "table" and type(data.Price) == "function" and data.Prices() and data or nil
        end,
        price = function(data, link)
            return (data.Price(link))
        end,
    },
}

-- True when at least one supported price addon is loaded.
local function HasPriceSource()
    for _, provider in ipairs(PROVIDERS) do
        local ok, source = pcall(provider.present)
        if ok and source then
            return true
        end
    end
    return false
end

-- True when the price addon with this name (as in PROVIDERS) is loaded and offers its price call.
local function PriceSourceActive(name)
    for _, provider in ipairs(PROVIDERS) do
        if provider.name == name then
            local ok, source = pcall(provider.present)
            if ok and source then
                return true
            end
        end
    end
    return false
end

-- Auctionator's own record of an item: its last seen price and the day that was scanned (days since 1970, rounded
-- to the nearest UTC midnight, since Auctionator counts days from the player's local midnight). nil when it has none.
local function AuctionatorScan(link)
    local auctionator = _G.Auctionator
    local db = type(auctionator) == "table" and auctionator.Database
    local data = type(db) == "table" and db.db
    local constants = type(auctionator) == "table" and auctionator.Constants
    local day0 = type(constants) == "table" and Positive(constants.SCAN_DAY_0)
    if type(data) ~= "table" or not day0 then
        return nil
    end
    for _, key in ipairs(dbKeysByLink[link] or { tostring(ItemIDOf(link)) }) do
        local entry = data[key]
        if type(entry) == "table" and Positive(entry.m) and type(entry.h) == "table" then
            local newest
            for day in pairs(entry.h) do
                day = tonumber(day)
                if day and (not newest or day > newest) then
                    newest = day
                end
            end
            if newest then
                return entry.m, math.floor((day0 + newest * 86400 + 43200) / 86400)
            end
        end
    end
    return nil
end

-- Does the group's scan of an item beat our own Auctionator? Only by the group's shared rule (a later day, or the
-- lower price on the same day), and not wildly different from what we see ourselves (one member cannot make an item look worthless or priceless).
local function GroupScanWins(group, link)
    local price, day = AuctionatorScan(link)
    if not price then
        return true
    end
    return day ~= nil and ns.SharedPrices.Beats(group.price, group.day, price, day) and group.price * 10 >= price and group.price <= price * 10
end

-- Auction house price of an item link in copper from the first price addon that has one, or nil. With Auctionator,
-- a newer scan told by someone in the group replaces its price; without any price addon knowing the item, the
-- group's scan is all there is.
local function AuctionPrice(link)
    local group = ns.SharedPrices and ns.SharedPrices.Get(link)
    if group and PriceSourceActive("Auctionator") and GroupScanWins(group, link) then
        return group.price
    end
    for _, provider in ipairs(PROVIDERS) do
        local ok, source = pcall(provider.present)
        if ok and source then
            local done, price = pcall(provider.price, source, link)
            price = done and Positive(price)
            if price then
                return price
            end
        end
    end
    return group and group.price or nil
end

local BIND_ON_PICKUP = 1

-- The item's own data: whether the client has loaded it, its vendor price and whether it binds when picked up
-- (plain values, no table: bag addons ask this for every slot).
local function ItemFacts(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then
        return false
    end
    local ok, name, _, _, _, _, _, _, _, _, _, sellPrice, _, _, bindType = pcall(getInfo, link)
    if not ok or type(name) ~= "string" then
        return false
    end
    return true, Positive(sellPrice), bindType == BIND_ON_PICKUP
end

local PRICE_KEEP = 60 -- seconds a looked-up value is kept (see ItemPrice)

-- Auction house price of a disenchant material. Every piece of gear of a bracket shares the same few materials, so
-- a bag full of gear would otherwise ask the price addons for them again and again.
local function MaterialPrice(id, now)
    local m = materialMemory[id]
    if m and now - m.at < PRICE_KEEP then
        return m.price
    end
    local price = AuctionPrice("item:" .. id)
    if m then
        m.at, m.price = now, price
    else
        materialMemory[id] = { at = now, price = price }
    end
    return price
end

-- What disenchanting the item is worth: each material's expected amount at its auction house price. Only for a
-- character with Enchanting, and only when at least one material has a price.
local function DisenchantValue(link)
    if not ns.CanDisenchant() then
        return nil
    end
    local results = ns.DisenchantResults(link)
    if not results then
        return nil
    end
    local total, priced = 0, false
    local now = GetTime and GetTime() or 0
    for _, r in ipairs(results) do
        local price = MaterialPrice(r[1], now)
        if price then
            total, priced = total + price * r[2], true
        end
    end
    return priced and Positive(math.floor(total)) or nil
end

-- Value of an item link in copper: the most it can bring - its auction house price, its vendor price, or (with
-- Enchanting) what its disenchant materials sell for. Returns the value, where it comes from ("auction", "vendor" or
-- "disenchant"), the auction house price on its own, and whether the item binds on pickup (a bound item has no
-- auction house price). nil when the option is off or nothing is known.
-- The windows redraw often (each roll, each frame while one is resized) and ask the value of every item they show:
-- a price addon lookup plus each disenchant material's price. Answers are kept for a while; prices barely move.
local PRICE_MAX = 400 -- links kept before the memory starts over

local function ComputePrice(link)
    local loaded, vendor, bound = ItemFacts(link)
    local auction = not bound and AuctionPrice(link) or nil
    local best, source = auction, auction and "auction" or nil
    if loaded then
        if vendor and (not best or vendor > best) then
            best, source = vendor, "vendor"
        end
        local disenchant = DisenchantValue(link)
        if disenchant and (not best or disenchant > best) then
            best, source = disenchant, "disenchant"
        end
    end
    return best, source, auction, bound or false, loaded
end

-- Auctionator says when its prices change (a search or a full scan): the remembered values are dropped then, so a
-- bag addon that asks for every slot does not keep an old price for a minute. Registered once, on the first ask
-- after Auctionator is there (it may load after this addon).
local watchingAuctionator = false
local function WatchAuctionator()
    if watchingAuctionator then
        return
    end
    local auctionator = _G.Auctionator
    local api = type(auctionator) == "table" and type(auctionator.API) == "table" and auctionator.API.v1
    if type(api) ~= "table" or type(api.RegisterForDBUpdate) ~= "function" then
        return
    end
    watchingAuctionator = true
    pcall(api.RegisterForDBUpdate, CALLER_ID, function()
        if ns.ForgetPrices then
            ns.ForgetPrices()
        end
    end)
end

-- The same for Quest Tracker Pro's scan.
local watchingQTP = false
local function WatchQTP()
    local api = _G.QuestTrackerProAPI
    if watchingQTP or type(api) ~= "table" or type(api.OnAuctionPricesChanged) ~= "function" then
        return
    end
    watchingQTP = true
    pcall(api.OnAuctionPricesChanged, function()
        if ns.ForgetPrices then
            ns.ForgetPrices()
        end
    end)
end

local function ItemPrice(link, ignoreSetting)
    if not PlainString(link)
        or (not ignoreSetting and ns.db and ns.db.showValues == false) then
        return nil
    end
    local now = GetTime and GetTime() or 0
    local m = priceMemory[link]
    if m and now - m.at < PRICE_KEEP then
        return m.best, m.source, m.auction, m.bound
    end
    WatchAuctionator()
    WatchQTP()
    local best, source, auction, bound, loaded = ComputePrice(link)
    if loaded then -- an item still loading has no vendor price or binding yet: asked again next time
        if m then -- an expired answer: its table is filled again
            m.at, m.best, m.source, m.auction, m.bound = now, best, source, auction, bound
        else
            if priceCount >= PRICE_MAX then
                priceMemory, priceCount = {}, 0
            end
            priceCount = priceCount + 1
            priceMemory[link] = { at = now, best = best, source = source, auction = auction, bound = bound }
        end
    end
    return best, source, auction, bound
end

-- What every price addon says about one item: { { name = "Auctionator", price = copper or nil }, ... } for the
-- addons that are loaded. Used by /wwt price to explain why an item was or was not skipped.
local function PriceReport(link)
    local report = {}
    for _, provider in ipairs(PROVIDERS) do
        local ok, source = pcall(provider.present)
        if ok and source then
            local done, price = pcall(provider.price, source, link)
            report[#report + 1] = { name = provider.name, price = done and Positive(price) or nil }
        end
    end
    local group = ns.SharedPrices and ns.SharedPrices.Get(link)
    if group then
        report[#report + 1] = { name = ns.L("value_tag_group"), price = group.price }
    end
    -- the other values the window may show instead (it shows the highest)
    local loaded, vendor = ItemFacts(link)
    if loaded then
        report[#report + 1] = { name = ns.L("value_tag_vendor"), price = vendor }
        if ns.CanDisenchant() then
            report[#report + 1] = { name = ns.L("value_tag_de"), price = DisenchantValue(link) }
        end
    end
    return report
end

-- Copper as gold / silver / copper with the game's coin icons, or plain letters where the game has no such call.
-- detail 2 leaves out the copper and 1 also the silver (for tight spots); a smaller coin is kept when it is the
-- largest one the amount has.
local function FormatMoney(copper, detail)
    detail = detail or 3
    if detail <= 1 and copper >= 10000 then
        copper = math.floor(copper / 10000) * 10000
    elseif detail <= 2 and copper >= 100 then
        copper = math.floor(copper / 100) * 100
    end
    local coins = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    if coins then
        local ok, text = pcall(coins, copper)
        if ok and type(text) == "string" then
            return text
        end
    end
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = gold .. "g"
    end
    if silver > 0 then
        parts[#parts + 1] = silver .. "s"
    end
    if rest > 0 or #parts == 0 then
        parts[#parts + 1] = rest .. "c"
    end
    return table.concat(parts, " ")
end

-- Puts an amount into a font string, leaving out the copper and then the silver while the text is wider than
-- maxWidth. wrap (optional) turns the money text into the final text (color, a tag after it).
local function FitMoney(fs, copper, maxWidth, wrap)
    for detail = 3, 1, -1 do
        local text = FormatMoney(copper, detail)
        fs:SetText(wrap and wrap(text) or text)
        if not maxWidth or detail == 1 or (fs:GetStringWidth() or 0) <= maxWidth then
            return
        end
    end
end

-- Total value of the items of a run that the window shows, and how many of them had a price.
local function RunValue(run, mineOnly)
    local total, priced = 0, 0
    for _, d in ipairs(run.drops) do
        if not mineOnly or d.player.isSelf then
            local price = ItemPrice(d.item)
            if price then
                total, priced = total + price, priced + 1
            end
        end
    end
    return total, priced
end

-- Drops the remembered values, so the next ask reads the price addons (and the group's scans) again.
local function ForgetPrices()
    priceMemory, priceCount = {}, 0
    materialMemory = {}
end

-- ===== shared with the other files =====
ns.AuctionatorScan, ns.ForgetPrices = AuctionatorScan, ForgetPrices
ns.FormatMoney, ns.HasPriceSource, ns.ItemPrice, ns.PriceReport, ns.RunValue = FormatMoney, HasPriceSource, ItemPrice, PriceReport, RunValue
ns.FitMoney, ns.PriceSourceActive = FitMoney, PriceSourceActive
