-- The four movable frames (pop-up button, roll window, roll buttons, "You won" message) under every layout
-- editor the addon knows: ElvUI, TukUI, SpartanUI, EllesmereUI Unlock Mode and Blizzard's Edit Mode library.
-- A broken editor must never break the addon: pcall'd registration, silent skips.
local NAMES = { "WhoWonThatSummaryButton", "WhoWonThatRollWindow", "WhoWonThatRollButtons", "WhoWonThatLootToast" }

local function client(w)
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    return me
end

return {
    { "ElvUI: all four frames get a mover and step aside for it", function(w, t)
        local me = client(w)
        local made = {}
        me.env.ElvUI = { { CreateMover = function(_, frame, name) made[#made + 1] = name; frame.elvMover = name end } }
        me.ns.RegisterMovers()
        t.count(made, 4, "movers")
        for i, n in ipairs(NAMES) do
            t.eq(made[i], n .. "Mover")
            t.ok(me.env[n].moverOwned, n .. " is owned by the mover")
        end
    end },

    { "ElvUI refusing a mover (error) leaves our own placing in charge", function(w, t)
        local me = client(w)
        me.env.ElvUI = { { CreateMover = function() error("no mover for you") end } }
        me.ns.RegisterMovers()
        for _, n in ipairs(NAMES) do
            t.ok(not me.env[n].moverOwned, n .. " is not owned")
        end
        t.eq(#me.errors, 0, "no error reaches the player")
    end },

    { "TukUI and SpartanUI take over the frames the same way", function(w, t)
        local tuk = client(w)
        local registered = {}
        tuk.env.Tukui = { { Movers = { RegisterFrame = function(_, f, label) registered[#registered + 1] = label end } } }
        tuk.ns.RegisterMovers()
        t.count(registered, 4, "TukUI frames")
        t.ok(tuk.env.WhoWonThatRollWindow.moverOwned)

        local spartan = client(w)
        local made = {}
        spartan.env.SUI = { GetModule = function(_, name)
            if name == "MoveIt" then
                return { CreateMover = function(_, f, name2) made[#made + 1] = name2 end }
            end
        end }
        spartan.ns.RegisterMovers()
        t.count(made, 4, "SpartanUI movers")
        t.ok(spartan.env.WhoWonThatLootToast.moverOwned)
    end },

    { "an editor that is installed but incomplete is skipped without an error", function(w, t)
        local me = client(w)
        me.env.ElvUI = {}
        me.env.Tukui = { {} }
        me.env.SUI = { GetModule = function() return nil end }
        me.env.EllesmereUI = {}
        me.ns.RegisterMovers()
        for _, n in ipairs(NAMES) do t.ok(not (me.env[n] and me.env[n].moverOwned)) end
        t.eq(#me.errors, 0)
    end },

    { "EllesmereUI Unlock Mode: positions are stored, loaded, cleared, applied; the preview follows the mode", function(w, t)
        local me = client(w)
        local elements, listener
        me.env.EllesmereUI = {
            MakeUnlockElement = function(def) return def end,
            RegisterUnlockElements = function(_, list) for _, e in ipairs(list) do elements[e.key] = e end end,
            RegisterUnlockModeListener = function(_, owner, fn) listener = fn end,
        }
        elements = {}
        me.ns.RegisterMovers()
        for _, key in ipairs({ "WWT_SummaryButton", "WWT_RollWindow", "WWT_RollButtons", "WWT_LootToast" }) do
            local e = elements[key]
            t.ok(e, key .. " registered")
            t.eq(e.loadPos(), nil, "nothing saved yet")
            e.savePos(e, "TOPLEFT", "TOPLEFT", 40, -50)
            local pos = e.loadPos()
            t.ok(pos, "a saved position loads")
            t.eq(pos.point, "TOPLEFT")
            t.eq(pos.x, 40)
            local width, height = e.getSize()
            t.ok(width > 0 and height > 0, "size")
            t.ok(e.getFrame(), "frame")
            e.applyPos()
            e.clearPos()
            t.eq(e.loadPos(), nil, "cleared")
            t.eq(e.isHidden(), false)
        end
        listener(true)
        listener(false)
        t.eq(#me.errors, 0)
    end },

    { "Edit Mode library: dragging stores the position, entering and leaving previews the frames", function(w, t)
        local me = client(w)
        local added, callbacks = {}, {}
        me.ns.LibEditMode = {
            AddFrame = function(_, frame, onMove, default, label) added[#added + 1] = { frame = frame, onMove = onMove, default = default, label = label } end,
            RegisterCallback = function(_, ev, fn) callbacks[ev] = fn end,
        }
        me.ns.RegisterMovers()
        t.count(added, 4, "frames added to Edit Mode")
        added[2].onMove(added[2].frame, "layout", "BOTTOMLEFT", 12, 34)
        t.eq(me.ns.db.rollWinPos.point, "BOTTOMLEFT")
        t.eq(me.ns.db.rollWinPos.x, 12)
        callbacks.enter()
        callbacks.exit()
        t.eq(#me.errors, 0)
    end },

    { "a frame owned by a UI suite is not also given to Edit Mode", function(w, t)
        local me = client(w)
        local added = {}
        me.env.ElvUI = { { CreateMover = function() end } }
        me.ns.LibEditMode = { AddFrame = function() added[#added + 1] = true end, RegisterCallback = function() end }
        me.ns.RegisterMovers()
        t.count(added, 0, "Edit Mode stays out")
    end },

    { "Edit Mode library whose AddFrame errors is ignored", function(w, t)
        local me = client(w)
        me.ns.LibEditMode = { AddFrame = function() error("broken") end, RegisterCallback = function() end }
        me.ns.RegisterMovers()
        t.eq(#me.errors, 0)
    end },
}
