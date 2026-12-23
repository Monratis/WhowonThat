-- Who Won That: what the loot book knows about its loot beyond the lists. Which slot and kind an item is (the boss
-- page's slot filter and its slot column), whether you can use it, the boss page's filters, and the numbers of the
-- Stats tab (how much a dungeon dropped, how much of it was yours, your drought, who wins the most). Pure data: the
-- book draws it (src/LootBook.lua).
local _, ns = ...

local BD = ns.BookData
local view = BD.view

local SLOTS = { "all", "armor", "weapon", "jewelry", "other" }
local ONLY = { "all", "usable", "upgrades", "mine", "wish" }
local JEWELRY = { INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true }
local WEAPONISH = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true,
    INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_RANGED = true,
    INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true }
local ITEM_CLASS_WEAPON, ITEM_CLASS_ARMOR = 2, 4
local EPIC, LEGENDARY = "a335ee", "ff8000"

-- ----- what an item is -----
local kinds = {} -- [item ID] = { category, slotText, typeText } once the game knows the item

-- "armor", "weapon", "jewelry" or "other", with the slot's name ("Chest") and the kind ("Plate", "One-Handed Axes").
-- Nil while the game does not know the item yet (the book asks for it and redraws when it arrives).
local function Kind(id)
    local k = kinds[id]
    if k then
        return k[1], k[2], k[3]
    end
    local info = C_Item and C_Item.GetItemInfoInstant
    if not (info and type(id) == "number") then
        return nil
    end
    local ok, _, _, subType, equipLoc, _, classID = pcall(info, id)
    if not ok or classID == nil then
        return nil
    end
    local category = "other"
    if type(equipLoc) == "string" and JEWELRY[equipLoc] then
        category = "jewelry"
    elseif classID == ITEM_CLASS_WEAPON or (type(equipLoc) == "string" and WEAPONISH[equipLoc]) then
        category = "weapon"
    elseif classID == ITEM_CLASS_ARMOR then
        category = "armor"
    end
    local slot = type(equipLoc) == "string" and equipLoc ~= "" and _G[equipLoc] or nil
    k = { category, type(slot) == "string" and slot or nil, type(subType) == "string" and subType ~= "" and subType or nil }
    kinds[id] = k
    return k[1], k[2], k[3]
end

-- "Chest" or "Chest · Plate": the slot column of the boss page ("" when the item is not equipment).
local function SlotText(id)
    local category, slot, kind = Kind(id)
    if not category then
        return ""
    end
    if category == "armor" or category == "weapon" or category == "jewelry" then
        if slot and kind and kind ~= slot and category ~= "jewelry" then
            return slot .. ns.SUMMARY_DOT .. kind
        end
        return slot or kind or ""
    end
    return kind or ""
end

-- ----- you -----
local function MyClass()
    if not UnitClass then
        return nil
    end
    local ok, _, file = pcall(UnitClass, "player")
    return ok and type(file) == "string" and file or nil
end

-- True when your class (and your spec, once it is known) would use the item; unknown things count as usable.
local function Usable(link)
    local class = MyClass()
    if not (class and type(link) == "string") then
        return true
    end
    if not ns.CanClassUse(class, link) then
        return false
    end
    local name = UnitName and UnitName("player")
    local spec = ns.Specs and name and ns.Specs.SpecOf(name)
    return spec == nil or ns.FitsSpec(class, spec, link)
end

-- ----- the boss page's filters -----
-- The filters are kept with the character, so the book opens the way it was left.
local loaded = false
local function Known(list, value)
    for _, v in ipairs(list) do
        if v == value then return value end
    end
end

local function Load()
    if not loaded then
        loaded = true
        local saved = ns.db and ns.db.bookFilter
        if type(saved) == "table" then
            -- a value this version does not know would hide everything
            view.slot = view.slot or Known(SLOTS, saved.slot)
            view.only = view.only or Known(ONLY, saved.only)
        end
    end
end

local function Save()
    if ns.db then
        ns.db.bookFilter = (view.slot or view.only) and { slot = view.slot, only = view.only } or nil
    end
end

local function Slot()
    Load()
    return view.slot or "all"
end

local function Only()
    Load()
    return view.only or "all"
end

local function SetSlot(id)
    Load()
    view.slot = id ~= "all" and id or nil
    Save()
end

local function SetOnly(id)
    Load()
    view.only = view.only ~= id and id or nil -- the same button again turns it off
    Save()
end

-- An item's level once the game knows the item (nil before).
local levels = {}
local function Level(id)
    local n = levels[id]
    if n then
        return n
    end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then
        return nil
    end
    local ok, _, _, _, ilvl = pcall(getInfo, id)
    if ok and type(ilvl) == "number" and ilvl > 0 then
        levels[id] = ilvl
        return ilvl
    end
    return nil
end

local function Filtering()
    return Slot() ~= "all" or Only() ~= "all"
end

local function Reset()
    Load()
    view.slot, view.only = nil, nil
    Save()
end

-- Whether an item of a boss shows under the filters. `s` = what the runs saw of it (BossStats), `upgrade` = Pawn's
-- arrow for it (or nil).
local function Pass(id, link, s, upgrade)
    local slot, only = Slot(), Only()
    if slot ~= "all" then
        local category = Kind(id)
        if category ~= slot then
            return false
        end
    end
    if only == "usable" then
        return Usable(link or ("item:" .. id))
    elseif only == "upgrades" then
        return upgrade ~= nil and upgrade ~= false
    elseif only == "mine" then
        return s ~= nil and s.mine > 0
    elseif only == "wish" then
        return ns.Wishlist.Has(id)
    end
    return true
end

-- ----- stats -----
local function Color(link)
    return type(link) == "string" and link:match("|c[fF][fF](%x%x%x%x%x%x)") or nil
end

-- The numbers of one dungeon (`e` from BookData.Dungeons: its saved runs, newest first).
local function Dungeon(e)
    local s = { runs = #e.runs, items = 0, mine = 0, epics = 0, needs = 0, drought = 0, winners = {}, list = {},
        timed = 0, total = 0 }
    local droughtOpen = true
    for _, run in ipairs(e.runs) do
        local mineHere = 0
        for _, d in ipairs(run.drops) do
            s.items = s.items + 1
            local p = d.player
            if p and p.isSelf then
                s.mine, mineHere = s.mine + 1, mineHere + 1
                local c = Color(d.item)
                if c == EPIC or c == LEGENDARY then
                    s.epics = s.epics + 1
                end
                if d.kind == "need" then
                    s.needs = s.needs + 1
                end
                if ns.RollNumber(d.roll) and (not s.best or d.roll > s.best) then
                    s.best, s.bestItem = d.roll, d.item
                end
            elseif p and p.short then
                local w = s.winners[p.short]
                if not w then
                    w = { name = p.short, class = p.class, n = 0 }
                    s.winners[p.short] = w
                    s.list[#s.list + 1] = w
                end
                w.n = w.n + 1
            end
        end
        local d = ns.RunLog.Duration(run)
        if type(d) == "number" and d > 60 then
            s.timed, s.total = s.timed + 1, s.total + d
            if not s.fastest or d < s.fastest then
                s.fastest = d
            end
        end
        if droughtOpen and #run.drops > 0 then
            if mineHere == 0 then
                s.drought = s.drought + 1
            else
                droughtOpen = false
            end
        end
    end
    s.average = s.timed > 0 and s.total / s.timed or nil
    table.sort(s.list, function(a, b)
        if a.n ~= b.n then
            return a.n > b.n
        end
        return a.name < b.name
    end)
    return s
end

ns.BookInsight = { SLOTS = SLOTS, ONLY = ONLY, Kind = Kind, SlotText = SlotText, Usable = Usable, Slot = Slot,
    Only = Only, SetSlot = SetSlot, SetOnly = SetOnly, Level = Level, Filtering = Filtering, Reset = Reset,
    Pass = Pass, Dungeon = Dungeon }
