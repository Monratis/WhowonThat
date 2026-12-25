-- Saved runs and the loot book: a /reload keeps the run going, drops know their boss, the history keeps the last
-- five runs of each dungeon plus every favorite, and the book shows dungeons > runs > loot by boss.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local EPOCH = 1764400000

local function setup(w, saved)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved or { rollWindow = false } })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b }, "instance")
    w:enterInstance({ me, b }, DUNGEON)
    return me, b
end

-- A /reload (or a relog `later` seconds after it): the same player in a fresh client with the saved variables.
local function reload(w, c, later)
    local saved, char = c.reload()
    for i, x in ipairs(w.clients) do
        if x == c then table.remove(w.clients, i) end
    end
    local n = w:addClient({ name = c.name, class = "MAGE", savedVariables = saved, charVariables = char, login = false,
        epoch = EPOCH + math.floor(c.now) + (later or 0) })
    n.instance = c.instance
    n.group = c.group
    for i, x in ipairs(n.group.list) do
        if x == c then n.group.list[i] = n end
    end
    n.login()
    w:advance(1)
    return n
end

local function kill(w, id, name)
    for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", id, name, 1, 5, 1) end
end

-- One whole Deadmines run: a boss drop for `winner`, then the last boss, then out of the dungeon.
local function run(w, me, b, winner, link)
    w:enterInstance({ me, b }, DUNGEON)
    w:encounter(1, "Glubtok")
    w:drop(1, link or item(25, "Worn Shortsword")):roll(winner, "need", 50):finish(winner)
    w:advance(2)
    kill(w, 167, "Edwin VanCleef")
    w:advance(90)
    w:enterInstance({ me, b }, nil)
    w:advance(2)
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

return {
    { "a /reload inside the dungeon keeps the run: its drops, the boss they came from, new drops join it", function(w, t)
        local me = setup(w)
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(3)
        me = reload(w, me)
        local live = me.ns.summaryRun
        t.ok(live, "a run after the reload")
        t.eq(#live.drops, 1, "drops kept")
        t.eq(live.drops[1].boss, "Glubtok")
        t.eq(live.drops[1].player, live.roster[live.drops[1].player.short], "the winner is the roster entry again")
        w:encounter(1, "Glubtok")
        w:drop(1, item(26, "Worn Axe")):roll("Monra", "need", 60):finish("Monra")
        w:advance(3)
        t.eq(#me.ns.summaryRun.drops, 2, "a new drop joins the same run")
        t.eq(#me.ns.RunLog.List(), 1, "still one run")
    end },

    { "the roll window's board of the run is kept across a /reload", function(w, t)
        local me = setup(w, { rollWindow = true })
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):roll("Monra", "need", 20):finish("Brakk")
        w:advance(20)
        t.eq(#(me.ns.summaryRun.board or {}), 1, "the win is on the board")
        me = reload(w, me)
        me.slash("/wwt")
        w:advance(1)
        t.has(World.screen(me), "1 item") -- the board keeps the win (its items are icons, so the count shows it)
    end },

    { "back in the same dungeon hours later is a new run; the old one is in the history", function(w, t)
        local me = setup(w)
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(3)
        me = reload(w, me, 3 * 3600)
        t.eq(#me.ns.summaryRun.drops, 0, "a fresh run")
        local list = me.ns.RunLog.List()
        t.eq(#list, 1)
        t.ok(list[1].archived, "the old run is archived")
        t.eq(list[1].drops[1].boss, "Glubtok")
    end },

    { "the book: dungeons, then runs with the party, then loot by boss", function(w, t)
        local me, b = setup(w)
        w:encounter(99, "Miscellaneous")
        w:drop(99, item(27, "Trash Ring")):roll("Monra", "greed", 30):finish("Monra")
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
        kill(w, 1, "Glubtok")
        w:advance(3)
        me.slash("/wwt book")
        clickText(me, "Deadmines")
        clickText(me, "My runs")
        local runs = World.screen(me)
        t.has(runs, "Brakk")
        clickText(me, "Brakk")
        local page = World.screen(me)
        t.has(page, "Glubtok")
        t.has(page, "Worn Shortsword")
        t.has(page, "Other loot")
        t.has(page, "Trash Ring")
        t.ok(page:find("Glubtok", 1, true) < page:find("Other loot", 1, true), "bosses before the trash loot")
        goBack(me)
        t.has(World.screen(me), "My runs (1)")
    end },

    { "five runs per dungeon are kept, a run where you won an epic stays for good", function(w, t)
        local me, b = setup(w)
        w:enterInstance({ me, b }, nil)
        run(w, me, b, "Monra", item(12640, "Lionheart Helm", "a335ee"))
        for _ = 1, 7 do
            run(w, me, b, "Brakk")
        end
        local list = me.ns.RunLog.List()
        local archived = 0
        for _, r in ipairs(list) do
            if r.archived then archived = archived + 1 end
        end
        t.eq(archived, 6, "five ordinary runs and the favorite (the last run is still the live one)")
        t.eq(list[#list].drops[1].item:find("Lionheart", 1, true) ~= nil, true, "the oldest kept run is the epic one")
        t.ok(me.ns.RunLog.IsFavorite(list[#list]))
    end },

    { "the star: a favorite can be removed, any run can be made one, and that survives a reload", function(w, t)
        local me, b = setup(w)
        w:enterInstance({ me, b }, nil)
        run(w, me, b, "Monra", item(12640, "Lionheart Helm", "a335ee"))
        run(w, me, b, "Brakk", item(30, "Plain Cloak"))
        local list = me.ns.RunLog.List()
        local epic, plain = list[2], list[1]
        me.ns.RunLog.SetFavorite(epic, false)
        me.ns.RunLog.SetFavorite(plain, true)
        me = reload(w, me)
        list = me.ns.RunLog.List()
        t.eq(me.ns.RunLog.IsFavorite(list[1]), true, "the plain run is now a favorite")
        t.eq(me.ns.RunLog.IsFavorite(list[2]), false, "the epic run is not")
        for _ = 1, 6 do
            run(w, me, b, "Brakk")
        end
        list = me.ns.RunLog.List()
        local found = false
        for _, r in ipairs(list) do
            if r.drops[1] and r.drops[1].item:find("Plain Cloak", 1, true) then found = true end
            t.lacks(r.drops[1] and r.drops[1].item or "", "Lionheart", "the un-starred epic run is pruned")
        end
        t.ok(found, "the starred run is kept")
    end },

    { "the last boss's loot ends the dungeon even when the game sends no fight event", function(w, t)
        local me = setup(w)
        w:encounter(167, "Edwin VanCleef")
        w:drop(167, item(12640, "Lionheart Helm")):roll("Monra", "need", 90):finish("Monra")
        w:advance(30)
        t.ok(me.ns.summaryRun.ended, "the run is over")
        t.has(World.screen(me), "Deadmines")
    end },

    { "a dungeon the book does not know ends once every boss the journal lists is down", function(w, t)
        local NEW = { name = "Hollow Spire", id = 9001, type = "party", mapID = 901, journalID = 901,
            encounters = { { id = 3700, name = "Gloomfang" }, { id = 3701, name = "Mother Vex" } } }
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollWindow = false } })
        local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
        w:formGroup({ me, b }, "instance")
        w:enterInstance({ me, b }, NEW)
        w:encounter(3700, "Gloomfang")
        w:drop(3700, item(25, "Worn Shortsword")):roll("Monra", "need", 90):finish("Monra")
        kill(w, 3700, "Gloomfang")
        w:advance(5)
        t.eq(me.ns.summaryRun.ended, nil, "one boss left")
        kill(w, 3701, "Mother Vex")
        w:advance(30)
        t.ok(me.ns.summaryRun.ended, "all journal bosses down")
    end },

    { "finished runs are stored packed and come back exactly as they were", function(w, t)
        local me, b = setup(w)
        w:encounter(99, "Miscellaneous")
        w:drop(99, item(27, "Trash Ring", "1eff00")):roll("Brakk", "greed", 30):finish("Brakk")
        w:encounter(1, "Glubtok")
        w:drop(1, item(12640, "Lionheart Helm", "a335ee")):roll("Monra", "need", 90):finish("Monra")
        kill(w, 1, "Glubtok")
        w:advance(3)
        kill(w, 167, "Edwin VanCleef")
        w:advance(90)
        local before = me.ns.summaryRun
        local wanted = {}
        for i, d in ipairs(before.drops) do
            wanted[i] = { d.item, d.player.short, d.player.class, d.kind, d.roll, d.boss }
        end
        w:enterInstance({ me, b }, nil)
        w:enterInstance({ me, b }, DUNGEON) -- a new run: the old one is packed
        local entry = me.ns.accountDB.runLog.runs[1]
        t.eq(type(entry.x), "string", "drops are one text")
        t.eq(entry.drops, nil, "no nested drop tables in the file")
        me = reload(w, me, 3600)
        local run = me.ns.RunLog.List()[1].archived and me.ns.RunLog.List()[1] or me.ns.RunLog.List()[2]
        t.eq(#run.drops, #wanted)
        for i, d in ipairs(run.drops) do
            local got = { d.item, d.player.short, d.player.class, d.kind, d.roll, d.boss }
            for j = 1, #wanted[i] do
                t.eq(got[j], wanted[i][j], "drop " .. i .. " field " .. j)
            end
        end
        t.ok(me.ns.RunLog.IsFavorite(run), "your epic still makes it a favorite")
    end },

    { "damaged saved runs are skipped quietly", function(w, t)
        local saved = { rollWindow = false, runLog = { runs = {
            { v = 1, n = "Deadmines", s = 5, x = 12, r = false },
            "not a run",
            { v = 1, id = 36, n = "Deadmines", s = 1764300000, d = 600, r = "Brakk||WARRIOR|",
              b = "Glubtok", k = "1|1|30", x = "1|N||70|1|40|a335ee|12640::::|Lionheart Helm\n9|N||1||5|broken" },
            { v = 99, n = "From a newer version", s = 1 },
        } } }
        local me = setup(w, saved)
        local list = me.ns.RunLog.List()
        local good
        for _, r in ipairs(list) do
            if r.archived and #r.drops > 0 then good = r end
        end
        t.ok(good, "the intact run is read")
        t.eq(#good.drops, 1, "its broken drop line is left out")
        t.eq(good.drops[1].item, "|cffa335ee|Hitem:12640::::|h[Lionheart Helm]|h|r")
        me.slash("/wwt book")
        clickText(me, "Deadmines")
    end },

    { "runs saved unpacked are packed at login, and one that cannot be packed stays in the file", function(w, t)
        local function old(extra)
            local p = { short = "Monra", full = "Monra", class = "MAGE", isSelf = true, order = 1 }
            local e = { id = 36, name = "Deadmines", instanceType = "party", startTime = 100, startedAt = EPOCH,
                duration = 600, archived = true, roster = { Monra = p }, kills = { { name = "Glubtok", at = EPOCH + 30 } },
                drops = { { player = { short = "Monra" }, item = item(12640, "Lionheart Helm", "a335ee"), kind = "need",
                    roll = 90, boss = "Glubtok", at = EPOCH + 40 } } }
            for k, v in pairs(extra or {}) do e[k] = v end
            return e
        end
        local broken = old({ id = 37 })
        broken.duration = nil -- PackRun fails on it
        local timeless = old({ id = 38, kills = {} })
        timeless.startedAt, timeless.drops[1].at = nil, nil -- packs, but into an entry that cannot be read
        local saved = { rollWindow = false, runLog = { runs = { old(), broken, timeless } } }
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = saved })
        w:formGroup({ me, w:addClient({ name = "Brakk", class = "WARRIOR" }) })
        local function check(when)
            local runs = me.ns.accountDB.runLog.runs
            t.eq(#runs, 3, when .. ": nothing is lost")
            t.eq(type(runs[1].x), "string", when .. ": the old run is packed")
            t.eq(runs[1].drops, nil, when)
            t.eq(runs[2].drops[1].roll, 90, when .. ": the unpackable run is kept as it was")
            t.eq(runs[3].drops[1].roll, 90, when .. ": the unreadable result does not replace the run")
            local list = me.ns.RunLog.List()
            t.eq(#list, 1, when)
            t.eq(list[1].drops[1].item, item(12640, "Lionheart Helm", "a335ee"), when)
            t.ok(me.ns.RunLog.IsFavorite(list[1]), when .. ": your epic makes it a favorite")
        end
        check("first login")
        local packed = me.ns.accountDB.runLog.runs[1].x
        me = reload(w, me, 60)
        check("second login")
        t.eq(me.ns.accountDB.runLog.runs[1].x, packed, "a packed run is left as it is")
    end },

    { "clicking the end-of-dungeon pop-up opens this run's page in the loot book", function(w, t)
        local me = setup(w)
        w:encounter(1, "Glubtok")
        w:drop(1, item(25, "Worn Shortsword")):roll("Brakk", "need", 74):finish("Brakk")
        w:advance(3)
        w:encounter(167, "Edwin VanCleef")
        w:drop(167, item(12640, "Lionheart Helm")):roll("Monra", "need", 90):finish("Monra")
        w:advance(30)
        local btn = me.ns.summaryBtn
        t.ok(btn and btn:IsVisible(), "the pop-up is shown")
        btn:GetScript("OnClick")(btn, "LeftButton")
        local page = World.screen(me)
        t.has(page, "Glubtok")
        t.has(page, "Edwin VanCleef")
        t.has(page, "Lionheart Helm")
        t.ok(not btn:IsVisible(), "the pop-up is gone")
        goBack(me)
        t.has(World.screen(me), "Brakk") -- the runs of Deadmines, with the party
    end },

    { "the minimap button opens the loot book and can be turned off", function(w, t)
        local me = setup(w)
        local btn = me.env.WhoWonThatMinimapButton
        t.ok(btn and btn:IsVisible(), "the button is there")
        btn:GetScript("OnClick")(btn, "LeftButton")
        t.has(World.screen(me), "Ragefire Chasm") -- the front page: a card per dungeon
        btn:GetScript("OnClick")(btn, "LeftButton")
        me.ns.db.minimapButton = false
        me.ns.MinimapButton.Apply()
        t.ok(not btn:IsVisible(), "hidden when turned off")
    end },
}
