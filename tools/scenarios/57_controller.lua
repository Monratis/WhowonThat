-- With a controller (Monra - Libraries' MonraGamepad) the loot book, the run summary and the setup guide are walked
-- with the D-pad: each attaches the helper's automatic navigation.
local Wow = require("wow")

-- A helper that only records who attached to it, put in before the addon's files load (as the library is).
local function recorder()
    local seen = {}
    return seen, {
        IsGamepadStyle = function() return true end,
        OnStyleChanged = function() return function() end end,
        CreatePromptBar = function() return nil end,
        AttachNav = function(frame, opts)
            seen[#seen + 1] = { frame = frame, opts = opts }
            return { Refresh = function() end }
        end,
    }
end

local function client(w)
    local seen, pad = recorder()
    local new = Wow.new
    Wow.new = function(spec)
        local c = new(spec)
        c.env.MonraGamepad = pad
        return c
    end
    local me = w:addClient({ name = "Monra", class = "MAGE" })
    Wow.new = new
    return me, seen
end

return {
    { "the loot book and the setup guide can be walked with a controller", function(w, t)
        local me, seen = client(w)
        me.env.SlashCmdList.WHOWONTHAT("book")
        me.env.SlashCmdList.WHOWONTHAT("setup")
        w:advance(0.5)
        t.count(seen, 2)
        t.ok(seen[1].opts.auto, "the book is walked")
        t.ok(seen[2].opts.auto, "the guide is walked")
        seen[2].opts.onTab(1) -- RB: the next step
        t.eq(#me.errors, 0)
    end },
}
