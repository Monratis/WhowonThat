-- The WoW Forever dungeons in the loot book: listed by level among the classic ones, with their bosses' loot.
local World = require("world")
local item = World.item

local function group(w)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = { rollWindow = false } })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    w:formGroup({ me, b }, "instance")
    return me, b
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

local FOREVER = { "Hall of Thanes", "Ruins of Lordaeron", "Excavation Site: Wetlands", "City of Dalaran",
    "The Drowned City", "Krol'dok Stronghold", "Alcaz Prison", "Blackmaw Hold", "Shaper's Terrace" }

return {
    { "the front page has a card for every WoW Forever dungeon, in level order among the classic ones", function(w, t)
        local me = group(w)
        me.slash("/wwt book")
        local screen = World.screen(me)
        for _, name in ipairs(FOREVER) do
            t.has(screen, name)
        end
        local function at(name) return screen:find(name, 1, true) end
        t.ok(at("Ragefire Chasm") < at("Hall of Thanes"), "Hall of Thanes after Ragefire Chasm")
        t.ok(at("Ruins of Lordaeron") < at("Wailing Caverns"), "Ruins of Lordaeron before Wailing Caverns")
        t.ok(at("Krol'dok Stronghold") < at("Uldaman"), "Krol'dok Stronghold before Uldaman")
        t.ok(at("Scholomance") < at("Shaper's Terrace"), "Shaper's Terrace after Scholomance")
    end },
    { "the loot table knows the Forever dungeons by their game names, bosses and NPC IDs", function(w, t)
        local lt = w:addClient({ name = "Monra", class = "MAGE" }).ns.LootTable
        t.eq(lt.KeyOf("The Drowned City"), "drowned city")
        t.eq(lt.KeyOf("Excavation Site: Wetlands"), "excavation site wetlands")
        t.eq(lt.KeyOf("Krol'dok Stronghold"), "kroldok stronghold")
        t.eq(lt.KeyOf("Shaper's Terrace"), "shapers terrace")
        t.eq(select(1, lt.LevelRange("alcaz prison")), 48)
        t.ok(lt.CanDrop("Durgen Dirgehammer", 270256), "Durgen's Crescent Axe drops from Durgen Dirgehammer")
        t.ok(lt.CanDrop("Min'loth the Serpent", 274608), "Maw of Min'loth drops from Min'loth")
        t.ok(lt.Boss(nil, 247234) ~= nil, "Varrox Bleakhoof is known by NPC ID")
        t.ok(lt.IsBossNPC(260243), "Min'loth's NPC ID is a boss")
    end },
    { "a Hall of Thanes run lands on the dungeon's card with the boss's loot table", function(w, t)
        local me, b = group(w)
        w:enterInstance({ me, b }, { name = "Hall of Thanes", id = 3001, type = "party", mapID = 10, encounters = {} })
        w:encounter(3496, "Durgen Dirgehammer")
        w:drop(3496, item(270256, "Durgen's Crescent Axe", "0070dd")):roll("Monra", "need", 70):finish("Monra")
        w:advance(2)
        for _, x in ipairs(w.clients) do x.fire("ENCOUNTER_END", 3496, "Durgen Dirgehammer", 1, 5, 1) end
        w:advance(90)
        w:enterInstance({ me, b }, nil)
        w:advance(2)
        me.slash("/wwt book")
        clickText(me, "Hall of Thanes")
        local bosses = World.screen(me)
        t.has(bosses, "Faldrim Anvilmar")
        t.ok(bosses:find("Faldrim Anvilmar", 1, true) < bosses:find("Durgen Dirgehammer", 1, true), "kill order")
        clickText(me, "Durgen Dirgehammer")
        local page = World.screen(me)
        t.has(page, "Durgen's Crescent Axe")
        t.has(page, "Killed in 1 of 1 runs")
    end },
    { "the Forever dungeons get the game's own loading screens by file ID", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.env.GetLFGDungeonInfo = function() return nil end
        local function picture(name, key)
            local file
            local tex = { SetTexture = function(_, f) file = f end, SetTexCoord = function() end }
            me.ns.BookArt.SetDungeonArt(tex, name, key, 2)
            return file
        end
        picture("City of Dalaran", "city of dalaran") -- starts the background reads
        w:advance(3)
        t.eq(picture("Excavation Site: Wetlands", "excavation site wetlands"), 7963777)
        t.eq(picture("City of Dalaran", "city of dalaran"), 7963775)
        t.eq(picture("Hall of Thanes", "hall of thanes"), 7963781)
        t.eq(picture("Ruins of Lordaeron", "ruins of lordaeron"), 7963782)
        t.eq(picture("Krol'dok Stronghold", "kroldok stronghold"), 7963780)
        t.eq(picture("Shaper's Terrace", "shapers terrace"), 7963783)
        t.eq(picture("Blackmaw Hold", "blackmaw hold"), 7963784)
        t.eq(picture("The Drowned City", "drowned city"), "Interface\\AddOns\\WhoWonThat\\media\\DrownedCity")
        t.eq(picture("Alcaz Prison", "alcaz prison"), "Interface\\AddOns\\WhoWonThat\\media\\AlcazPrison")
    end },
}
