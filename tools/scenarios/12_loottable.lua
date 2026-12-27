-- The loot table: what each boss can drop, found by dungeon name (also a wing name), boss name or NPC ID; and the
-- loot book's boss pages built on it: every item the boss can drop, who won it and in how many kills it dropped.
local World = require("world")
local item = World.item

local function client(w)
    return w:addClient({ name = "Monra", class = "MAGE" })
end

local function dungeon(name)
    return { name = name, id = 36, type = "party", mapID = 10, journalID = 63, encounters = {} }
end

-- One run: `winner` wins `link` from VanCleef (fight ID 167 ends the Deadmines), then the group leaves.
local function deadmines(w, me, b, winner, link)
    w:enterInstance({ me, b }, dungeon("The Deadmines"))
    w:encounter(167, "Edwin VanCleef")
    w:drop(167, link):roll(winner, "need", 60):finish(winner)
    w:advance(2)
    for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 167, "Edwin VanCleef", 1, 5, 1) end
    w:advance(90)
    w:enterInstance({ me, b }, nil)
    w:advance(2)
end

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollWindow = false } })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b }, "instance")
    return me, b
end

-- the book's Back arrow (a button without text)
local function goBack(c)
    local back = c.env.WhoWonThatLootBook.back
    back:GetScript("OnClick")(back, "LeftButton")
end

local function clickText(c, needle)
    for _, f in ipairs(c.frames) do
        if f._kind == "Button" and f:IsVisible() and f:GetScript("OnClick") then
            local hit = World.plain(f._text or ""):find(needle, 1, true)
            for _, ch in ipairs(f._children) do
                if ch._kind == "FontString" and ch._shown and World.plain(ch._text):find(needle, 1, true) then
                    hit = true
                end
            end
            if hit then
                f:GetScript("OnClick")(f, "LeftButton")
                return true
            end
        end
    end
    error("no button with '" .. needle .. "' on screen:\n" .. World.screen(c))
end

local CAPE = item(5193, "Cape of the Brotherhood", "0070dd")
local BARB = item(5191, "Cruel Barb", "0070dd")

return {
    { "the book shows a boss's whole loot table: your wins, the last winner, drops per kill", function(w, t)
        local me, b = group(w)
        deadmines(w, me, b, "Monra", CAPE)
        deadmines(w, me, b, "Brakk", BARB)
        deadmines(w, me, b, "Monra", CAPE)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        local bosses = World.screen(me)
        t.has(bosses, "Rhahk'Zor")
        t.has(bosses, "Cookie")
        t.ok(bosses:find("Rhahk'Zor", 1, true) < bosses:find("Edwin VanCleef", 1, true), "bosses in kill order")
        clickText(me, "Edwin VanCleef")
        local page = World.screen(me)
        t.has(page, "Cape of the Brotherhood")
        t.has(page, "You x2")
        t.has(page, "2/3")
        t.has(page, "Cruel Barb")
        t.has(page, "Brakk")
        t.has(page, "1/3")
        t.has(page, "loading...") -- the other items of the table, not loaded in this client
        t.has(page, "Killed in 3 of 3 runs")
        t.lacks(page, "Also seen")
        goBack(me)
        t.has(World.screen(me), "Rhahk'Zor") -- back on the boss list
    end },
    { "a boss heading in a run opens that boss's loot; Back returns to the run", function(w, t)
        local me, b = group(w)
        deadmines(w, me, b, "Brakk", BARB)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        clickText(me, "My runs")
        clickText(me, "Brakk")
        clickText(me, "Edwin VanCleef")
        t.has(World.screen(me), "Killed in 1 of 1 runs")
        goBack(me)
        t.has(World.screen(me), "2 players") -- the run page again
    end },
    { "a dungeon without a loot table lists the bosses killed and what they dropped", function(w, t)
        local me, b = group(w)
        w:enterInstance({ me, b }, dungeon("Mystery Vault"))
        w:encounter(7, "Vault Keeper")
        w:drop(7, item(91, "Keeper's Key")):roll("Monra", "greed", 40):finish("Monra")
        w:advance(2)
        for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 7, "Vault Keeper", 1, 5, 1) end
        w:advance(3)
        me.slash("/wwt book")
        clickText(me, "Mystery Vault")
        clickText(me, "Vault Keeper")
        local page = World.screen(me)
        t.has(page, "Also seen in your runs")
        t.has(page, "Keeper's Key")
        t.has(page, "1/1")
    end },
    { "a boss lists its loot by name and by NPC ID", function(w, t)
        local lt = client(w).ns.LootTable
        local byName = lt.Boss("Edwin VanCleef")
        t.ok(byName ~= nil, "VanCleef is known")
        t.ok(lt.CanDrop("Edwin VanCleef", 5193), "Cape of the Brotherhood drops from VanCleef")
        t.ok(not lt.CanDrop("Cookie", 5193), "but not from Cookie")
        t.eq(#lt.Boss(nil, 639), #byName, "NPC 639 is the same boss")
        t.ok(lt.Boss("Nobody Special") == nil, "an unknown boss gives nil")
    end },
    { "the front page has a card for every dungeon of the loot table, also the ones not played yet", function(w, t)
        local me, b = group(w)
        deadmines(w, me, b, "Brakk", BARB)
        me.slash("/wwt book")
        local screen = World.screen(me)
        t.has(screen, "Ragefire Chasm")
        t.has(screen, "Stratholme")
        t.eq(select(2, screen:gsub("Deadmines", "")) >= 1, true, "the played dungeon is listed")
        t.has(screen, "My runs (1)") -- the played dungeon's card counts its runs
        clickText(me, "Ragefire Chasm")
        screen = World.screen(me)
        t.has(screen, "Taragaman the Hungerer")
        t.has(screen, "My runs (0)")
        clickText(me, "My runs")
        t.has(World.screen(me), "not run this dungeon yet")
    end },
    { "the front page filters: played / not played / favorites, and a search by dungeon, boss or item", function(w, t)
        local me, b = group(w)
        deadmines(w, me, b, "Brakk", BARB)
        me.slash("/wwt book")
        local box = me.env.WhoWonThatLootBook.search
        local function search(text)
            box:SetText(text)
            box:GetScript("OnTextChanged")(box, true)
            w:advance(0.5) -- the search runs once typing pauses
            return World.screen(me)
        end
        clickText(me, "Played")
        local screen = World.screen(me)
        t.has(screen, "Deadmines")
        t.lacks(screen, "Ragefire Chasm")
        clickText(me, "Not played")
        screen = World.screen(me)
        t.has(screen, "Ragefire Chasm")
        t.lacks(screen, "My runs (1)")
        clickText(me, "Favorites")
        t.has(World.screen(me), "No dungeon matches.")
        clickText(me, "All")
        screen = search("cruel")
        t.has(screen, "Edwin VanCleef: Cruel Barb") -- the card says what was found
        t.lacks(screen, "Ragefire Chasm")
        screen = search("taragaman")
        t.has(screen, "Ragefire Chasm")
        t.has(screen, "Taragaman the Hungerer")
        t.has(search("zzz"), "No dungeon matches.")
        t.has(search(""), "Stratholme")
    end },
    { "with Pawn: upgrades are marked on the boss page, counted on bosses and cards, and can be filtered", function(w, t)
        local me, b = group(w)
        me.env.PawnIsReady = function() return true end
        local asked = 0
        me.env.PawnGetItemData = function(link) asked = asked + 1 return { Link = link } end
        me.env.PawnIsItemAnUpgrade = function(it) -- the cape is a 25% upgrade, the barb only 12% (too small)
            if it.Link:find("5193", 1, true) then
                return { { ScaleName = "Frost", LocalizedScaleName = "Frost", PercentUpgrade = 0.25 } }
            elseif it.Link:find("5191", 1, true) then
                return { { ScaleName = "Frost", LocalizedScaleName = "Frost", PercentUpgrade = 0.12 } }
            end
            return nil
        end
        me.env.PawnCommon = { ShowItemLevelUpgrades = false }
        deadmines(w, me, b, "Brakk", CAPE)
        deadmines(w, me, b, "Brakk", BARB)
        asked = 0
        me.slash("/wwt book")
        t.eq(asked, 0, "opening the book does not wait for Pawn") -- asking it about every item at once froze the game
        w:advance(10) -- Pawn is asked a few items per frame...
        w:advance(1) -- ...then the book redraws
        t.ok(asked >= 2, "the items were asked in the background")
        t.has(World.screen(me), "1 upgrades") -- the cape; the barb's 12% does not count
        clickText(me, "Upgrades")
        local screen = World.screen(me)
        t.has(screen, "Deadmines")
        t.lacks(screen, "Ragefire Chasm")
        clickText(me, "Deadmines")
        clickText(me, "Edwin VanCleef")
        local page = World.screen(me)
        t.has(page, "+25%")
        t.lacks(page, "+12%")
        t.ok(page:find("+25%", 1, true) < page:find("Cape of the Brotherhood", 1, true), "the gain leads the item's name")
    end },
    { "an item the game does not have is asked for once: its answer cannot make the book redraw forever", function(w, t)
        local me, b = group(w)
        local asked = {}
        me.env.C_Item.RequestLoadItemDataByID = function(id) asked[id] = (asked[id] or 0) + 1 end
        deadmines(w, me, b, "Brakk", CAPE)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        clickText(me, "Edwin VanCleef")
        t.eq(asked[5191], 1, "Cruel Barb was asked for")
        for _ = 1, 3 do -- the game answers "no such item" each time: the book redraws once, and asks no more
            me.fire("GET_ITEM_INFO_RECEIVED", 5191, false)
            w:advance(1)
        end
        t.eq(asked[5191], 1, "asked for only once")
    end },
    { "a boss's row shows its items as tiles with their tooltips, without opening the boss", function(w, t)
        local me, b = group(w)
        deadmines(w, me, b, "Brakk", CAPE)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        local tooltip
        me.env.GameTooltip.SetHyperlink = function(_, link) tooltip = link end
        local hovered = false
        for _, f in ipairs(me.frames) do
            if not hovered and f._kind == "Button" and f:IsVisible() and f.link
                and tostring(f.link):find("5193", 1, true) and f:GetScript("OnEnter") then
                f:GetScript("OnEnter")(f)
                hovered = true
            end
        end
        t.ok(hovered, "the cape has a tile in VanCleef's row")
        t.ok(tooltip and tostring(tooltip):find("5193", 1, true), "its tooltip shows the cape")
        t.has(World.screen(me), "Edwin VanCleef") -- still the list of bosses: nothing was opened
    end },
    { "without Pawn there is no Upgrades filter", function(w, t)
        local me, b = group(w)
        deadmines(w, me, b, "Brakk", CAPE)
        me.slash("/wwt book")
        local screen = World.screen(me)
        t.lacks(screen, "Upgrades")
        t.lacks(screen, "upgrades")
    end },
    { "dungeons are found with or without 'The' and by wing name", function(w, t)
        local lt = client(w).ns.LootTable
        t.ok(lt.Dungeon("The Deadmines") ~= nil, "The Deadmines")
        t.ok(lt.Dungeon("Deadmines") == lt.Dungeon("The Deadmines"), "same table without 'The'")
        t.ok(#lt.Dungeon("Scarlet Monastery: Library") == 2, "a wing gives its own bosses")
        t.ok(#lt.Dungeon("Scarlet Monastery") == 9, "the whole name gives the bosses of every wing")
        t.ok(lt.DungeonInfo("Scarlet Monastery").maxLevel == 45, "and the whole level range")
        t.ok(lt.KeyOfRun({ name = "Scarlet Monastery", kills = { { id = 448, name = "Herod" } }, drops = {} })
            == "scarlet monastery armory", "a run's bosses tell its wing")
        t.ok(lt.KeyOfRun({ name = "Blackrock Spire", kills = { { name = "General Drakkisath" } }, drops = {} })
            == "upper blackrock spire", "upper spire by its boss")
        t.ok(lt.Dungeon("Molten Core") == nil, "an unknown dungeon gives nil")
        t.ok(lt.Dungeon(nil) == nil, "no name gives nil")
    end },
    { "every boss has an NPC ID and only number item IDs", function(w, t)
        local lt = client(w).ns.LootTable
        for _, name in ipairs({ "Ragefire Chasm", "Wailing Caverns", "Deadmines", "Stratholme - Main Gate" }) do
            for _, boss in ipairs(lt.Dungeon(name)) do
                t.ok(type(boss.npc) == "number", boss[1] .. " has an NPC ID")
                t.ok(#boss > 1, boss[1] .. " has loot")
                for i = 2, #boss do
                    t.ok(type(boss[i]) == "number", boss[1] .. " item " .. i .. " is a number")
                end
            end
        end
    end },
    { "Dire Maul and Stratholme wings are dungeons of their own, told apart by name or by their bosses", function(w, t)
        local lt = client(w).ns.LootTable
        t.eq(lt.KeyOf("Dire Maul - Warpwood Quarter"), "dire maul east", "group finder name of the east wing")
        t.eq(lt.KeyOf("Dire Maul - Capital Gardens"), "dire maul west", "group finder name of the west wing")
        t.eq(lt.KeyOf("Dire Maul North"), "dire maul north", "short name of the north wing")
        t.eq(lt.KeyOf("Stratholme - Service Entrance"), "stratholme service entrance", "undead side")
        t.ok(lt.KeyOf("Dire Maul") == nil, "the bare name does not tell the wing")
        t.eq(lt.KeyOfRun({ name = "Dire Maul", kills = { { id = 361, name = "x" } }, drops = {} }), "dire maul west",
            "a last boss's fight ID tells the wing in any language")
        t.eq(lt.KeyOfRun({ name = "Dire Maul", kills = { { name = "Guard Fengus" } }, drops = {} }), "dire maul north",
            "a boss name tells the wing")
        t.eq(lt.KeyOfRun({ name = "Stratholme", kills = {}, drops = { { boss = "Timmy the Cruel" } } }),
            "stratholme main gate", "a drop's boss tells the wing")
        t.ok(lt.Dungeon("Dire Maul - East")[1][1] == "Lethtendris", "east starts with Lethtendris")
        t.ok(lt.Dungeon("Stratholme - Service Entrance")[1][1] == "Baroness Anastari", "undead side starts with Anastari")
    end },
    { "runs in one game dungeon name get a card per wing on the front page", function(w, t)
        local me, b = group(w)
        for _, fight in ipairs({ { 346, "Alzzin the Wildshaper" }, { 368, "King Gordok" } }) do
            w:enterInstance({ me, b }, dungeon("Dire Maul"))
            w:encounter(fight[1], fight[2])
            w:drop(fight[1], BARB):roll("Brakk", "need", 60):finish("Brakk")
            w:advance(2)
            for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", fight[1], fight[2], 1, 5, 1) end
            w:advance(90)
            w:enterInstance({ me, b }, nil)
            w:advance(2)
        end
        me.slash("/wwt book")
        local screen = World.screen(me)
        t.has(screen, "Dire Maul - East")
        t.has(screen, "Dire Maul - West")
        t.has(screen, "Dire Maul - North")
        t.has(screen, "Stratholme - Main Gate")
        t.has(screen, "Stratholme - Service Entrance")
        t.eq(select(2, screen:gsub("My runs %(1%)", "")), 2, "each played wing counts its own run")
        local east, west, north = screen:find("Dire Maul %- East"), screen:find("Dire Maul %- West"),
            screen:find("Dire Maul %- North")
        t.ok(east < west and west < north, "wings in the order east, west, north")
        me.ns.LootBook.ShowRun(me.ns.RunLog.List()[1]) -- the pop-up at the end of a run opens its page
        screen = World.screen(me)
        t.lacks(screen, "Ragefire Chasm") -- not thrown back to the front page
        t.has(screen, "King Gordok")
    end },
    { "the map you stand on tells the wing, even before a boss dies", function(w, t)
        local me, b = group(w)
        local inside = dungeon("Dire Maul")
        inside.mapID = 236 -- a floor of Dire Maul West
        w:enterInstance({ me, b }, inside)
        w:advance(2)
        local run = me.ns.summaryRun
        t.ok(run ~= nil, "a run started")
        t.eq(run.wing, "dire maul west", "the wing was noted on entering")
        t.eq(me.ns.LootTable.KeyOfRun(run), "dire maul west", "the run belongs to the west wing")
    end },
    { "five runs are kept per wing, not per Dire Maul as a whole", function(w, t)
        local me, b = group(w)
        local function run(mapID, fight, boss)
            local inside = dungeon("Dire Maul")
            inside.mapID = mapID
            w:enterInstance({ me, b }, inside)
            w:encounter(fight, boss)
            w:drop(fight, BARB):roll("Brakk", "need", 60):finish("Brakk")
            w:advance(2)
            for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", fight, boss, 1, 5, 1) end
            w:advance(90)
            w:enterInstance({ me, b }, nil)
            w:advance(2)
        end
        run(236, 361, "Prince Tortheldrin") -- one west run first...
        for _ = 1, 6 do
            run(239, 346, "Alzzin the Wildshaper") -- ...then six east runs
        end
        local east, west = 0, 0
        for _, r in ipairs(me.ns.RunLog.List()) do -- the history only: the last run is still the live one
            if r.archived and r.wing == "dire maul east" then east = east + 1 end
            if r.wing == "dire maul west" then west = west + 1 end
        end
        t.eq(east, 5, "five finished east runs kept")
        t.eq(west, 1, "the west run is not pushed out by the east ones")
    end },
    { "a wing finds its dungeon's picture by the name the game shares between wings", function(w, t)
        local me = client(w)
        local lt, art = me.ns.LootTable, me.ns.BookArt
        t.eq(lt.FamilyOf("Dire Maul - Lorekeeper's Library"), "dire maul", "any Dire Maul name gives the shared key")
        t.eq(lt.FamilyOf("Stratholme"), "stratholme", "the bare name too")
        t.ok(lt.FamilyOf("Scholomance") == nil, "a dungeon without wings has none")
        -- the game has Dire Maul's loading screen, but Stratholme only has its group finder picture, listed under
        -- a name that is none of the wing names
        local missing = { ["Interface\\Glues\\LoadingScreens\\LoadScreenStratholme"] = true }
        me.env.UIParent.CreateTexture = function()
            local probe = {}
            function probe.SetTexture(_, f) probe.file = f end
            function probe.GetTextureFileID() return probe.file and not missing[probe.file] and 1 or nil end
            return probe
        end
        me.env.GetLFGDungeonInfo = function(id)
            if id == 1 then
                return "Stratholme - Crusaders' Square", nil, nil, nil, nil, nil, nil, nil, nil, "STRATHOLME"
            end
        end
        local function picture(name, key)
            local file
            local tex = { SetTexture = function(_, f) file = f end, SetTexCoord = function() end }
            art.SetDungeonArt(tex, name, key, 2)
            return file or ""
        end
        picture("Stratholme", nil) -- starts the background read of the group finder
        w:advance(3)
        t.has(picture("Dire Maul - East", "dire maul east"), "LoadScreenDireMaul")
        t.has(picture("Dire Maul", nil), "LoadScreenDireMaul", "a run whose wing is unknown")
        t.has(picture("Stratholme - Service Entrance", "stratholme service entrance"), "BACKGROUND-STRATHOLME")
        t.has(picture("Stratholme - Main Gate", "stratholme main gate"), "BACKGROUND-STRATHOLME")
    end },
    { "Stratholme still gets a game picture when neither its loading screen nor the group finder gives one", function(w, t)
        local me = client(w)
        local missing = {
            ["Interface\\Glues\\LoadingScreens\\LoadScreenStratholme"] = true,
            ["Interface\\LFGFrame\\UI-LFG-BACKGROUND-STRATHOLME"] = true,
        }
        me.env.UIParent.CreateTexture = function()
            local probe = {}
            function probe.SetTexture(_, f) probe.file = f end
            function probe.GetTextureFileID() return probe.file and not missing[probe.file] and 1 or nil end
            return probe
        end
        me.env.GetLFGDungeonInfo = function() return nil end
        local file
        local tex = { SetTexture = function(_, f) file = f end, SetTexCoord = function() end }
        me.ns.BookArt.SetDungeonArt(tex, "Stratholme - Main Gate", "stratholme main gate", 2)
        w:advance(3) -- the group finder and the journal are read
        t.ok(me.ns.BookArt.SetDungeonArt(tex, "Stratholme - Main Gate", "stratholme main gate", 2), "a picture")
        t.has(file or "", "DUNGEONBUTTON-Stratholme", "the journal's Stratholme picture, named outright")
    end },
    { "the book opened right after login does not read the group finder at once: it is read in the background", function(w, t)
        local me = client(w)
        local calls = 0
        me.env.GetLFGDungeonInfo = function() calls = calls + 1 return nil end
        me.slash("/wwt book")
        t.eq(calls, 0, "nothing read while opening")
        w:advance(3)
        t.ok(calls >= 3500, "read in the background")
        t.has(World.screen(me), "Ragefire Chasm")
    end },
    { "the cards show level ranges; out of range and no upgrades (once Pawn answered everything) are faded", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", level = 20 })
        me.env.C_Item.GetItemInfo = function(id) -- every item loaded
            return "Item " .. id, "|cff0070dd|Hitem:" .. id .. "::::::::|h[Item " .. id .. "]|h|r"
        end
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(link) return { Link = link } end
        me.env.PawnIsItemAnUpgrade = function(it) -- only the cape (Deadmines) is an upgrade
            if it.Link:find("item:5193:", 1, true) then
                return { { ScaleName = "Frost", LocalizedScaleName = "Frost", PercentUpgrade = 0.25 } }
            end
            return nil
        end
        me.env.PawnCommon = { ShowItemLevelUpgrades = false }
        local function card(name)
            for _, f in ipairs(me.frames) do
                if f.faded ~= nil and f:IsVisible() and f.name and f.name._text == name then
                    return f
                end
            end
            error("no card " .. name)
        end
        me.slash("/wwt book")
        t.has(World.screen(me), "Level 17-24")
        t.ok(card("Ragefire Chasm").faded, "13-18 at level 20: out of range")
        t.ok(not card("Wailing Caverns").faded, "not faded while Pawn has not answered yet")
        w:advance(120) -- Pawn answers every item in the background, then the book redraws
        t.ok(card("Wailing Caverns").faded, "in range, but nothing there is an upgrade")
        t.has(World.plain(card("Wailing Caverns").info._text), "no upgrades")
        t.ok(not card("The Deadmines").faded, "the cape is an upgrade")
        t.ok(card("Scholomance").faded, "58-60 at level 20: out of range")
    end },
    { "without Pawn only the level range fades a card", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", level = 20 })
        me.slash("/wwt book")
        local faded = {}
        for _, f in ipairs(me.frames) do
            if f.faded ~= nil and f:IsVisible() then faded[f.name._text] = f.faded end
        end
        t.eq(faded["Wailing Caverns"], false)
        t.eq(faded["Ragefire Chasm"], true)
    end },
}
