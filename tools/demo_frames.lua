-- Plays a loot roll in the simulator and writes a snapshot of the roll window for every frame (JSON lines).
-- Usage (from the addon folder): lua tools/demo_frames.lua <epic|common|legendary|raid> <out.jsonl>
-- Then: python tools/render_gif.py <out.jsonl> <out.gif>
package.path = "tools/sim/?.lua;" .. package.path
local World = require("world")
local Snapshot = require("snapshot")

local kind, outPath = arg[1] or "epic", arg[2] or "demo.jsonl"
local FPS, SECONDS = 25, tonumber(arg[3]) or 11

local DUNGEON = { name = "Deadmines", id = 36, type = "party", mapID = 10, journalID = 63,
    encounters = { { id = 1, name = "Glubtok" } } }
local SPECS = {
    { name = "Monra", class = "MAGE" }, { name = "Brakk", class = "WARRIOR" }, { name = "Seluna", class = "PRIEST" },
    { name = "Rax", class = "ROGUE" }, { name = "Thorgrim", class = "PALADIN" },
}
local ITEMS = {
    common = { "Worn Leather Belt", "ffffff" }, epic = { "Lionheart Helm", "a335ee" },
    legendary = { "Thunderfury", "ff8000" }, raid = { "Lionheart Helm", "a335ee" },
}

local w = World.new({ root = "." })
local list = {}
for i = 1, 5 do list[i] = w:addClient(SPECS[i]) end
w:formGroup(list, "instance")
w:enterInstance(list, DUNGEON)
local me = list[1]

w:encounter(1, "Glubtok")
local it = ITEMS[kind] or ITEMS.epic
local drop = w:drop(1, World.item(40, it[1], it[2]))
drop:roll("Brakk", "need", 64):roll("Seluna", "need", 43):roll("Thorgrim", "need", 80):roll("Monra", "greed", 12)

local out = assert(io.open(outPath, "w"))
local finished = false
local dt = 1 / FPS
for frame = 1, FPS * SECONDS do
    w:advance(dt)
    local win = me.env.WhoWonThatRollWindow
    local tick = win and win:IsShown() and win:GetScript("OnUpdate")
    if tick then tick(win, dt) end
    if not finished and frame >= FPS * 2.5 then
        finished = true
        drop:finish("Thorgrim")
    end
    local snap = Snapshot.take(me, "WhoWonThatRollWindow")
    snap.t = frame * dt
    out:write(Snapshot.json(snap), "\n")
end
out:close()
assert(#me.errors == 0, "addon error: " .. tostring(me.errors[1]))
print("wrote " .. outPath)
