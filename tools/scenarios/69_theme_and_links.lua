-- Theme: the roll window follows the UI suite the player runs. Every call into another addon is protected, so a
-- suite that is half there, changed its API or raises an error must leave the Blizzard look, never an error.
-- Also the copy-the-link pop-up of the Integrations page.
local function skin(extra)
    local S = { Panel = function() end, IsEnabled = function() return true end, GetAccentColor = function() return 0.2, 0.4, 0.6 end }
    for k, v in pairs(extra or {}) do S[k] = v end
    return S
end

-- EllesmereUI hands its toolkit to the callback at login, so the global is there before the addon loads
local function eui(w, S, savedVariables)
    local captured
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = savedVariables, globals = {
        EllesmereUI = { RegisterSkin = function(_, cb) captured = cb end },
    } })
    if captured then captured(S) end
    return me
end

return {
    { "EllesmereUI skin: kind, accent and panel come from the skin", function(w, t)
        local me = eui(w, skin())
        local Theme = me.ns.Theme
        t.eq(Theme.Kind(), "eui")
        local r, g, b = Theme.UIAccent()
        t.eq(r, 0.2); t.eq(g, 0.4); t.eq(b, 0.6)
        local frame = me.env.CreateFrame("Frame", nil, me.env.UIParent)
        t.eq(Theme.Panel(frame), "eui")
        t.ok(frame.skinBack, "the skin gets a frame of its own")
        t.eq(#me.errors, 0)
    end },

    { "EllesmereUI skin turned off for us: the Blizzard look", function(w, t)
        local me = eui(w, skin({ IsEnabled = function() return false end }))
        t.eq(me.ns.Theme.Kind(), "blizzard")
        t.eq(me.ns.Theme.UIAccent(), nil)
    end },

    { "EllesmereUI skin whose panel raises an error falls back and says nothing", function(w, t)
        local me = eui(w, skin({ Panel = function() error("skin broke") end }))
        local frame = me.env.CreateFrame("Frame", nil, me.env.UIParent)
        t.eq(me.ns.Theme.Panel(frame), "blizzard", "the Blizzard look instead")
        t.eq(#me.errors, 0)
    end },

    { "EllesmereUI accent that is junk is not used", function(w, t)
        for _, bad in ipairs({ function() return "red" end, function() return nil end, function() error("x") end,
            function() return 1, 2 end, function() return {}, 1, 2 end }) do
            local me = eui(w, skin({ GetAccentColor = bad }))
            t.eq(me.ns.Theme.UIAccent(), nil)
            t.eq(#me.errors, 0)
        end
    end },

    { "EllesmereUI look changes run the restyle hooks; a failing hook is reported once and the rest still run", function(w, t)
        local onChanged
        local me = eui(w, skin({ OnLooksChanged = function(cb) onChanged = cb end }))
        local ran = 0
        me.ns.Theme.OnRestyle(function() ran = ran + 1 end)
        me.ns.Theme.OnRestyle(function() error("hook failed") end)
        me.ns.Theme.OnRestyle(function() ran = ran + 1 end)
        t.ok(onChanged, "the skin was given a change callback")
        onChanged()
        t.eq(ran, 2, "both healthy hooks ran")
        t.eq(#me.errors, 1, "the broken hook reached the error handler exactly once")
        t.has(me.errors[1], "hook failed")
        me.errors = {} -- reported on purpose: the scenario would otherwise fail on it
        me.ns.Theme.Restyle() -- a manual restyle does the same
        t.eq(ran, 4)
        me.errors = {}
    end },

    { "restyle hooks can be removed by tag", function(w, t)
        local me = eui(w, skin())
        local ran = 0
        me.ns.Theme.WithRestyleTag("window", function() me.ns.Theme.OnRestyle(function() ran = ran + 1 end) end)
        me.ns.Theme.Restyle()
        t.eq(ran, 1)
        me.ns.Theme.ClearRestyle("window")
        me.ns.Theme.Restyle()
        t.eq(ran, 1, "cleared")
    end },

    { "ElvUI and TukUI: panels use their template, a missing one falls back to a flat panel", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.env.ElvUI = { { media = { rgbvaluecolor = { r = 0.1, g = 0.6, b = 0.9 } } } }
        t.eq(me.ns.Theme.Kind(), "elvui")
        local r, g, b = me.ns.Theme.UIAccent()
        t.eq(r, 0.1); t.eq(b, 0.9)
        local templated, plain = me.env.CreateFrame("Frame"), me.env.CreateFrame("Frame")
        local used
        templated.SetTemplate = function(_, name) used = name end
        t.eq(me.ns.Theme.Panel(templated), "elvui")
        t.eq(used, "Transparent")
        t.eq(me.ns.Theme.Panel(plain), "elvui", "no template method at all: still the suite's kind")
        local failing = me.env.CreateFrame("Frame")
        failing.SetTemplate = function() error("no") end
        failing.CreateBackdrop = function() error("no") end
        t.eq(me.ns.Theme.Panel(failing), "elvui")
        me.env.ElvUI = nil
        me.env.Tukui = { { Skins = {} } }
        t.eq(me.ns.Theme.Kind(), "tukui")
        t.eq(#me.errors, 0)
    end },

    { "ElvUI colour in the wrong shape gives no accent", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        for _, bad in ipairs({ "x", { r = "a" }, {}, { 1, 2 }, 5 }) do
            me.env.ElvUI = { { media = { rgbvaluecolor = bad } } }
            t.eq(me.ns.Theme.UIAccent(), nil)
        end
        me.env.ElvUI = { { media = { rgbvaluecolor = { 0.5, 0.6, 0.7 } } } }
        t.eq(me.ns.Theme.UIAccent(), 0.5, "the array form works too")
    end },

    { "the Integrations link pop-up shows the address, keeps it fixed and closes on Enter / Escape", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        local dialog
        me.env.StaticPopupDialogs = {}
        local box = me.env.CreateFrame("EditBox")
        dialog = me.env.CreateFrame("Frame")
        dialog.editBox = box
        box:SetParent(dialog)
        local shown
        me.env.StaticPopup_Show = function(which, name, _, data) shown = { which = which, name = name, data = data }; return dialog end
        me.ns.Integrations.ShowLink("Pawn", "https://www.curseforge.com/wow/addons/pawn")
        t.eq(shown.which, "WWT_LINK")
        t.eq(shown.name, "Pawn")
        t.eq(box:GetText(), "https://www.curseforge.com/wow/addons/pawn")
        local def = me.env.StaticPopupDialogs.WWT_LINK
        t.ok(def.hasEditBox, "has an edit box")
        dialog.data = "https://x.example"
        def.OnShow(dialog)
        t.eq(box:GetText(), "https://x.example")
        box:SetText("changed by the player")
        def.EditBoxOnTextChanged(box)
        t.eq(box:GetText(), "https://x.example", "the address cannot be edited")
        dialog:Show()
        def.EditBoxOnEnterPressed(box)
        t.ok(not dialog:IsShown(), "Enter closes it")
        dialog:Show()
        def.EditBoxOnEscapePressed(box)
        t.ok(not dialog:IsShown(), "Escape closes it")
        t.eq(#me.errors, 0)
    end },

    { "the link pop-up needs the game's popup API: without it nothing happens", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE" })
        me.env.StaticPopupDialogs, me.env.StaticPopup_Show = nil, nil
        me.ns.Integrations.ShowLink("Pawn", "https://example.com")
        t.eq(#me.errors, 0)
    end },
}
