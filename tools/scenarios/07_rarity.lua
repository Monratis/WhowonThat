-- Rarity effects, the roll shown from its very start, the addon's own roll buttons and loot toast, and the sounds.
local World = require("world")
local item = World.item

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" }, { id = 2, name = "Cookie" } } }

local EPIC = item(40, "Shiny Epic", "a335ee")

local function group(w, sv)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = sv or {} })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s }, "instance")
    w:enterInstance({ me, b, s }, DUNGEON)
    return me, b, s
end

-- advances time and runs the roll window's and the toast's OnUpdate, the way the game draws frames
local function frames(w, me, n)
    for _ = 1, n do
        w:advance(0.05)
        for _, name in ipairs({ "WhoWonThatRollWindow", "WhoWonThatLootToast", "WhoWonThatRollButtons" }) do
            local f = me.env[name]
            local tick = f and f:IsShown() and f:GetScript("OnUpdate")
            if tick then tick(f, 0.05) end
        end
    end
end

local function shown(me, name)
    local f = me.env[name]
    return f ~= nil and f:IsVisible()
end

local function button(me, rollType)
    for _, f in ipairs(me.frames) do
        if f.def and f.def.type == rollType and f.entry then return f end
    end
end

-- SOUNDKIT names the addon played, in order
local function recordSounds(me)
    local names, played = {}, {}
    me.env.SOUNDKIT = setmetatable({}, { __index = function(tbl, k)
        local id = #names + 1
        names[id] = k
        rawset(tbl, k, id)
        return id
    end })
    me.env.PlaySound = function(id) played[#played + 1] = names[id] end
    return played
end

local function has(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end

return {
    { "every quality plays its finale frame by frame without errors", function(w, t)
        local me = group(w)
        for _, q in ipairs({ "poor", "common", "uncommon", "rare", "epic", "legendary" }) do
            me.slash("/wwt demo " .. q .. " win")
            frames(w, me, 320)
        end
        t.eq(#me.errors, 0)
    end },

    { "/wwt in a dungeon opens the roll window, elsewhere the settings; /wwt options always the settings", function(w, t)
        local me = group(w)
        w:advance(1)
        me.slash("/wwt")
        t.ok(shown(me, "WhoWonThatRollWindow"), "the roll window in the dungeon")
        me.slash("/wwt")
        t.ok(shown(me, "WhoWonThatRollWindow"), "a second /wwt keeps it open")
        local alone = w:addClient({ name = "Solo", class = "MAGE" })
        alone.slash("/wwt")
        t.ok(not shown(alone, "WhoWonThatRollWindow"), "outside a dungeon: no roll window")
        t.eq(#me.errors + #alone.errors, 0)
    end },

    { "a legendary you win: the window says so and the addon's toast shows it", function(w, t)
        local me = group(w)
        me.slash("/wwt demo legendary win")
        frames(w, me, 200)
        local screen = World.screen(me)
        t.has(screen, "Thunderfury")
        t.has(screen, "Legendary")
        t.has(screen, "You won it!")
        t.ok(shown(me, "WhoWonThatLootToast"), "the toast is up")
        t.has(screen, "You won |", "the toast's title")
        local point, _, relative, x, y = me.env.WhoWonThatLootToast:GetPoint(1)
        t.eq(point .. " " .. relative .. " " .. x, "CENTER CENTER 0", "the toast sits above the middle of the screen")
        t.eq(y, math.floor(me.env.UIParent:GetHeight() * 0.2 + 0.5), "a fifth of the screen up")
        t.eq(#me.errors, 0)
    end },

    { "the toast is always on, even for a player who once turned it off", function(w, t)
        local me = group(w, { wonToast = false })
        me.slash("/wwt demo epic win")
        frames(w, me, 160)
        t.has(World.screen(me), "You won it!")
        t.ok(shown(me, "WhoWonThatLootToast"))
    end },

    { "the window opens when the roll starts, with the group waiting, and joins the loot history's drop", function(w, t)
        local me = group(w)
        w:encounter(100, "Hogger")
        me.startRoll(7, EPIC, 60)
        w:advance(0.3)
        local screen = World.screen(me)
        t.has(screen, "Shiny Epic", "shown before anyone chose")
        t.has(screen, "Brakk")
        t.has(screen, "Seluna")
        local d = w:drop(100, EPIC)
        d:roll("Brakk", "need", 74):roll("Seluna", "greed"):roll("Monra", "need", 20)
        w:advance(0.5)
        t.lacks(World.screen(me), "+1", "one drop on screen, not two")
        d:finish("Brakk")
        me.endRoll(7)
        frames(w, me, 140)
        t.has(World.screen(me), "Brakk wins!")
        t.eq(#me.errors, 0)
    end },

    { "a roll the loot history never reports is given up", function(w, t)
        local me = group(w)
        me.startRoll(8, EPIC, 60)
        w:advance(0.5)
        t.has(World.screen(me), "Shiny Epic")
        me.endRoll(8)
        w:advance(10)
        t.lacks(World.screen(me), "Shiny Epic")
    end },

    { "the addon's roll buttons replace the game's roll popups", function(w, t)
        local me = group(w)
        w:advance(0.1)
        t.ok(me.closedEvents.START_LOOT_ROLL, "the game's popup route is closed")
        me.startRoll(9, EPIC, 60)
        t.ok(shown(me, "WhoWonThatRollButtons"), "the addon's buttons are up")
        local need = button(me, 1)
        t.ok(need ~= nil, "a Need button")
        need:GetScript("OnClick")(need)
        t.eq(me.rolledOn[1] and me.rolledOn[1].id, 9)
        t.eq(me.rolledOn[1] and me.rolledOn[1].kind, 1)
        frames(w, me, 30)
        t.ok(not shown(me, "WhoWonThatRollButtons"), "the row leaves after you chose")
        t.eq(#me.errors, 0)
    end },

    { "the roll buttons go where the player's UI has the game's roll popups", function(w, t)
        local me = group(w)
        local env = me.env
        local column = me.makeFrame("Frame", "BottomManagedFrameContainer", env.UIParent)
        local loot = me.makeFrame("Frame", "GroupLootContainer", column)
        loot:SetPoint("TOP", column, "TOP", 0, 0) -- the game's own spot in the column
        w:advance(0.1)
        me.startRoll(13, EPIC, 60)
        local _, rel = env.WhoWonThatRollButtons:GetPoint(1)
        t.ok(rel == column, "the game's spot: on top of the bottom column")
        me.endRoll(13)
        loot:ClearAllPoints()
        loot:SetPoint("CENTER", env.UIParent, "CENTER", 300, -100) -- moved by a mover of the player's UI
        me.startRoll(14, EPIC, 60)
        _, rel = env.WhoWonThatRollButtons:GetPoint(1)
        t.ok(rel == loot, "where the player put it")
    end },

    { "the roll buttons can be moved in a layout editor: a stand-in shows, the place is kept, a reset undoes it", function(w, t)
        local me = group(w)
        local env, ns = me.env, me.ns
        w:advance(0.1)
        local f = ns.EnsureRollButtons()
        t.ok(f == env.WhoWonThatRollButtons, "the editors get the roll buttons' frame")
        ns.RollButtonsPreview(true) -- the editor opens
        t.ok(shown(me, "WhoWonThatRollButtons"), "a stand-in to grab while no roll is on")
        t.has(World.screen(me), "Roll buttons (Need / Greed)")
        f:ClearAllPoints()
        f:SetPoint("CENTER", env.UIParent, "CENTER", 300, -100) -- dragged
        ns.StoreRollBtnPos("CENTER", "CENTER", 300, -100)
        ns.RollButtonsPreview(false) -- the editor closes
        t.ok(not shown(me, "WhoWonThatRollButtons"), "the stand-in goes away")
        local p = me.ns.db.rollBtnPos
        t.eq(p and p.point, "BOTTOM", "kept by its bottom edge: the rows grow up from there")
        me.startRoll(17, EPIC, 60)
        local point, rel = f:GetPoint(1)
        t.eq(point, "BOTTOM")
        t.ok(rel == env.UIParent, "at the saved place, not the game's popup spot")
        me.endRoll(17)
        ns.ClearRollBtnPos()
        t.eq(me.ns.db.rollBtnPos, nil)
        t.eq(#me.errors, 0)
    end },

    { "the win message can be moved: shown while an editor is open, kept where it was put", function(w, t)
        local me = group(w)
        w:advance(0.1)
        local ns, env = me.ns, me.env
        local f = ns.EnsureLootToast()
        ns.LootToastPreview(true)
        t.ok(shown(me, "WhoWonThatLootToast"), "a stand-in to grab")
        frames(w, me, 400)
        t.ok(shown(me, "WhoWonThatLootToast"), "it does not fade while the editor is open")
        f:GetScript("OnMouseUp")(f, "RightButton") -- no message has played yet: nothing to dismiss, no error
        t.ok(shown(me, "WhoWonThatLootToast"))
        ns.StoreToastPos("TOP", "TOP", 10, -90)
        ns.LootToastPreview(false)
        t.ok(not shown(me, "WhoWonThatLootToast"))
        me.slash("/wwt demo legendary win")
        frames(w, me, 200)
        local point, rel, _, x, y = f:GetPoint(1)
        t.eq(point .. " " .. x .. " " .. y, "TOP 10 -90", "the win shows at the chosen place")
        t.ok(rel == env.UIParent)
        ns.ClearToastPos()
        point, _, _, x, y = f:GetPoint(1)
        t.eq(point .. " " .. x .. " " .. y, "CENTER 0 " .. ns.ToastDefaultY(), "reset goes back above the middle")
        t.eq(#me.errors, 0)
    end },

    { "no mover for the roll buttons when they are turned off", function(w, t)
        local me = group(w, { rollButtons = false })
        w:advance(0.1)
        t.eq(me.ns.EnsureRollButtons(), nil)
    end },

    { "the roll buttons show the item's auction house value", function(w, t)
        local me = group(w)
        me.env.ForeverLedgerAPI = { version = 1, GetPrice = function(id) return id == 40 and 1234567 or nil end }
        w:advance(0.1)
        me.startRoll(15, EPIC, 60)
        t.has(World.screen(me), "123g 45s 67c")
        me.startRoll(16, item(41, "Unknown Green", "1eff00"), 60)
        t.eq(#me.errors, 0, "an item without a price shows no value")
    end },

    { "Need is refused when the game says this character cannot need", function(w, t)
        local me = group(w)
        w:advance(0.1)
        me.startRoll(10, EPIC, 60, { canNeed = false })
        local need = button(me, 1)
        need:GetScript("OnClick")(need)
        t.eq(#me.rolledOn, 0)
        local greed = button(me, 2)
        greed:GetScript("OnClick")(greed)
        t.eq(me.rolledOn[1] and me.rolledOn[1].kind, 2)
    end },

    { "a bind on pickup pick counts once it is confirmed", function(w, t)
        local me = group(w)
        w:advance(0.1)
        me.startRoll(12, EPIC, 60, { bop = true })
        local need = button(me, 1)
        need:GetScript("OnClick")(need)
        frames(w, me, 30)
        t.ok(shown(me, "WhoWonThatRollButtons"), "still there while the game asks to confirm")
        me.env.ConfirmLootRoll(12, 1)
        frames(w, me, 30)
        t.ok(not shown(me, "WhoWonThatRollButtons"))
    end },

    { "with the roll buttons off the game's popups stay", function(w, t)
        local me = group(w, { rollButtons = false })
        w:advance(0.1)
        t.ok(not me.closedEvents.START_LOOT_ROLL)
        me.startRoll(11, EPIC, 60)
        t.ok(not shown(me, "WhoWonThatRollButtons"))
    end },

    { "the game's toast for a won roll is put away, an item the window skips keeps it", function(w, t)
        local me = group(w)
        local active = {}
        local system = { alertFramePool = { EnumerateActive = function()
            local i = 0
            return function() i = i + 1; return active[i] end
        end } }
        function system:ShowAlert(link)
            local f = me.makeFrame("Frame", nil, me.env.UIParent)
            f.hyperlink = link
            active[#active + 1] = f
        end
        me.env.LootAlertSystem = system
        w:advance(0.1)
        me.fire("LOOT_ITEM_ROLL_WON", EPIC, 1, 1, 80)
        me.env.LootAlertSystem:ShowAlert(EPIC, 1, 1, 80)
        t.ok(not active[1]:IsShown(), "our toast shows this win")
        local diamond = item(11754, "Black Diamond")
        me.fire("LOOT_ITEM_ROLL_WON", diamond, 1, 2, 40)
        me.env.LootAlertSystem:ShowAlert(diamond, 1, 2, 40)
        t.ok(active[2]:IsShown(), "an ignored item keeps the game's toast")
        me.env.LootAlertSystem:ShowAlert(EPIC, 1)
        t.ok(active[3]:IsShown(), "a toast that is not a roll win stays")
    end },

    { "one sound per win: the game's alert does not hear roll wins, and skipped items get our toast at once", function(w, t)
        local registered = { LOOT_ITEM_ROLL_WON = true }
        local alert = {
            IsEventRegistered = function(_, ev) return registered[ev] == true end,
            UnregisterEvent = function(_, ev) registered[ev] = nil end,
            RegisterEvent = function(_, ev) registered[ev] = true end,
        }
        local me = w:addClient({ name = "Monra", class = "MAGE", globals = { AlertFrame = alert } })
        local played = recordSounds(me)
        w:advance(0.1)
        t.ok(not registered.LOOT_ITEM_ROLL_WON, "the game's alert no longer hears roll wins")
        me.fire("LOOT_ITEM_ROLL_WON", item(11754, "Black Diamond"), 1, 2, 40)
        frames(w, me, 2)
        t.ok(shown(me, "WhoWonThatLootToast"), "an item the window skips gets our toast right away")
        t.ok(has(played, "UI_EPICLOOT_TOAST"), "with the win sound")
        me.ns.db.rollWindow = false
        me.fire("PLAYER_LOGIN")
        w:advance(0.1)
        t.ok(registered.LOOT_ITEM_ROLL_WON, "roll window off: the game's alert hears roll wins again")
    end },

    { "the game's toast came anyway: our window keeps its win sound quiet", function(w, t)
        local me = group(w)
        local system = { alertFramePool = { EnumerateActive = function() return function() end end } }
        function system:ShowAlert() end
        me.env.LootAlertSystem = system
        local played = recordSounds(me)
        w:encounter(100, "Hogger")
        local link = item(25, "Worn Shortsword")
        local d = w:drop(100, link):roll("Brakk", "need", 30):roll("Monra", "need", 80):roll("Seluna", "pass")
        d:finish("Monra")
        me.fire("LOOT_ITEM_ROLL_WON", link, 1, 1, 80)
        me.env.LootAlertSystem:ShowAlert(link, 1, 1, 80) -- the game's toast with its sound
        frames(w, me, 120)
        t.has(World.screen(me), "You won it!")
        t.ok(not has(played, "UI_EPICLOOT_TOAST"), "no second win sound")
    end },

    { "the win sound when you win, another one when you rolled and lost, the coin when you passed", function(w, t)
        local me = group(w)
        local played = recordSounds(me)
        w:encounter(100, "Hogger")
        w:drop(100, item(25, "Worn Shortsword")):roll("Brakk", "need", 30):roll("Monra", "need", 80)
            :roll("Seluna", "pass"):finish("Monra")
        frames(w, me, 120)
        t.ok(has(played, "UI_EPICLOOT_TOAST"), "your win")
        for i = #played, 1, -1 do played[i] = nil end
        w:drop(100, item(26, "Worn Axe")):roll("Brakk", "need", 90):roll("Monra", "need", 10)
            :roll("Seluna", "pass"):finish("Brakk")
        frames(w, me, 300)
        t.ok(has(played, "IG_QUEST_LOG_ABANDON_QUEST"), "your loss")
        t.ok(not has(played, "UI_EPICLOOT_TOAST"))
        for i = #played, 1, -1 do played[i] = nil end
        w:drop(100, item(27, "Worn Mace")):roll("Brakk", "need", 90):roll("Monra", "pass")
            :roll("Seluna", "pass"):finish("Brakk")
        frames(w, me, 300)
        t.ok(has(played, "LOOT_WINDOW_COIN_SOUND"), "not yours")
        t.ok(not has(played, "IG_QUEST_LOG_ABANDON_QUEST"))
    end },

    { "an expensive item shows its value and counts it up after the win", function(w, t)
        local me = group(w)
        me.env.ForeverLedgerAPI = { version = 1, GetPrice = function(id) return id == 41 and 3000000 or nil end }
        w:encounter(100, "Hogger")
        w:drop(100, item(41, "Pricey Green", "1eff00")):roll("Brakk", "need", 30):roll("Monra", "need", 80)
            :roll("Seluna", "pass"):finish("Monra")
        frames(w, me, 160)
        t.has(World.screen(me), "300g")
        t.eq(#me.errors, 0)
    end },
}
