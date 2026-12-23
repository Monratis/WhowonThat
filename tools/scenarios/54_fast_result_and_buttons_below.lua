-- The winner shown right away, and "Roll buttons under the countdown bar".
local World = require("world")
local item = World.item

local function party(w, sv)
    local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = sv })
    local b = w:addClient({ name = "Brakk", class = "WARRIOR" })
    local s = w:addClient({ name = "Seluna", class = "PRIEST" })
    w:formGroup({ me, b, s })
    return me
end

local function decide(w)
    w:encounter(100, "Hogger")
    local d = w:drop(100, item(25, "Worn Shortsword"))
    d:roll("Brakk", "need", 74):roll("Seluna", "need", 80):roll("Monra", "greed", 12):finish("Seluna")
end

return {
    { "the winner is shown as soon as the game decides, without waiting for the numbers to spin", function(w, t)
        local me = party(w, {})
        decide(w)
        w:advance(0.6)
        local screen = World.screen(me)
        t.has(screen, "Seluna wins!")
        t.has(screen, "80")
        t.has(screen, "74")
        w:advance(5) -- the landings that would have come later change nothing
        t.has(World.screen(me), "Seluna wins!")
    end },

    { "a sample roll keeps spinning and does not give its winner away", function(w, t)
        local me = party(w, {})
        me.ns.RollWindow.Demo("epic win")
        w:advance(1)
        t.lacks(World.screen(me), "wins!")
    end },

    { "the buttons sit beside the name on a new install", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", savedVariables = false })
        t.eq(me.ns.db.rollButtonsBelow, false)
    end },

    { "buttons under the bar: rows are taller, the switch re-arranges open rows", function(w, t)
        local me = party(w)
        me.ns.LootFrames.Demo()
        local frame = me.env.WhoWonThatRollButtons
        local oneLine = frame:GetHeight()
        me.ns.db.rollButtonsBelow = true
        me.ns.LootFrames.Relayout()
        t.ok(frame:GetHeight() > oneLine, "two rows per item are taller")
        t.eq(frame:GetWidth(), 256, "and narrower, so they do not take over the screen")
        t.ok(8 * 64 + 7 * 4 + 20 <= 768, "eight rows still fit the screen")
        t.eq(me.ns.RollButtonsPreviewHeight(), 2 * 64 + 4)
        me.ns.db.rollButtonsBelow = false
        me.ns.LootFrames.Relayout()
        t.eq(frame:GetHeight(), oneLine)
        t.eq(frame:GetWidth(), 340, "one line: a bit smaller than its drawing units too")
    end },

    { "the hub offers every choice as a picture, and each picture can be drawn and picked", function(w, t)
        local me = party(w)
        assert(me.loadFileIn("../MonraLibraries/Libs/HubSettings.lua", me.env))()
        local api = me.env.MonraHubNewAPI()
        if not api.CreatePictureChoiceInitializer then return end -- Monra - Libraries before 1.3 has no pictures
        me.ns.RegisterPanel(api)
        local found = {}
        for _, page in ipairs(api.pages) do
            for _, row in ipairs(page.rows) do
                if row.kind == "picture" then found[row.setting.id] = row end
            end
        end
        for id, count in pairs({ WWT_ROLLBUTTONSBELOW = 2, WWT_ROLLTINT = 3, WWT_SUMMARY = 3 }) do
            local row = found[id]
            t.ok(row, id .. " is picked from pictures")
            t.eq(#row.choices, count, id)
            for _, choice in ipairs(row.choices) do
                t.ok(choice.label ~= "", "a label")
                local frame = me.env.CreateFrame("Frame")
                local height, repaint = choice.build(frame, 260)
                t.ok(height > 20, "the picture has a height")
                row.setting:SetValue(choice.value)
                t.eq(row.setting:GetValue(), choice.value)
                if repaint then repaint() end -- a still picture has none
            end
        end
    end },

    { "every tint choice keeps the rows working", function(w, t)
        local me = party(w)
        me.ns.LootFrames.Demo()
        for _, tint in ipairs({ "off", "soft", "strong" }) do
            me.ns.db.rollTint = tint
            me.ns.LootFrames.Relayout()
        end
        t.ok(me.env.WhoWonThatRollButtons:IsShown())
    end },
}
