-- Boss levels for the loot book's badges: from the loot table, else what was noted in game.

local World = require("world")

return {
    { "a boss's level comes from the table, else from what the game showed", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local art, lt = me.ns.BookArt, me.ns.LootTable
        t.ok(lt.DungeonInfo("Deadmines").bosses[1].level == 19, "Rhahk'Zor is level 19")
        t.ok(art.BossLevel(644, 19) == 19, "the table's level")
        t.ok(art.BossLevel(261306, nil) == nil, "a Forever boss nobody has seen")
        me.env.WhoWonThatDB.bossLevels = { [261306] = 17 }
        t.ok(art.BossLevel(261306, nil) == 17, "the noted level")
    end },

    { "wings keep their place in the book and open by the dungeon's whole name", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local order = me.ns.DungeonBook.Order
        t.ok(order("lower blackrock spire") == order("Blackrock Spire"), "Lower Spire sits with its dungeon")
        t.ok(order("upper blackrock spire") == order("Blackrock Spire"), "Upper Spire too")
        for name, boss in pairs({ ["Scarlet Monastery"] = "Interrogator Vishas",
            ["blackrock spire"] = "Highlord Omokk" }) do
            me.env.WhoWonThatAPI.OpenDungeon(name)
            w:advance(0.2)
            t.has(World.screen(me), boss, name .. " opens on a wing")
        end
        me.env.WhoWonThatAPI.OpenBoss("Scarlet Monastery", "Arkanist Doan in another tongue", 6487)
        w:advance(0.2)
        t.has(World.screen(me), "Arcanist Doan", "the NPC picks the wing")
    end },
}
