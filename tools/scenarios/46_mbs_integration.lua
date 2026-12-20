-- Integration with Monra Bag System (MonraBagSystemAPI): the auto roll on items marked as junk there, the owned
-- counts in the loot book's item tooltips, the "mbs" accent, and its row on the Integrations page. Each one with the
-- addon, without it, and with an API that raises errors.
local World = require("world")
local item = World.item

local JUNK, KEPT, PRICEY_JUNK, WISHED_JUNK = 3001, 3002, 3003, 3004
local CRUEL_BARB = 5191 -- Edwin VanCleef's sword in the loot book

local ITEMS = {
    [JUNK] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 200 },
    [KEPT] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 200 },
    [PRICEY_JUNK] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 900000 },
    [WISHED_JUNK] = { classID = 4, subClassID = 1, equipLoc = "INVTYPE_HAND", sellPrice = 200 },
}

-- A stand-in for Monra Bag System's public API. mode "error": every call raises an error; mode "v1": the first
-- version, without counts or theme.
local function FakeMBS(mode)
    local state = { themeHooks = {}, accent = { 0.80, 0.30, 0.90, 1 }, counts = {} }
    local function Fail()
        error("MBS broke")
    end
    local api = {
        version = mode == "v1" and 1 or 2,
        IsJunk = function(it)
            local id = tonumber(tostring(it):match("item:(%d+)")) or it
            return id == JUNK or id == PRICEY_JUNK or id == WISHED_JUNK
        end,
        GetItemCounts = function(id)
            local c = state.counts[id]
            if not c then
                return 0, nil
            end
            return c[1], c[2]
        end,
        GetTheme = function() return { accent = state.accent } end,
        OnThemeChanged = function(fn) state.themeHooks[#state.themeHooks + 1] = fn end,
    }
    if mode == "error" then
        api.IsJunk, api.GetItemCounts, api.GetTheme, api.OnThemeChanged = Fail, Fail, Fail, Fail
    elseif mode == "v1" then
        api.GetItemCounts, api.GetTheme, api.OnThemeChanged = nil, nil, nil
    end
    state.api = api
    function state.change(r, g, b)
        state.accent = { r, g, b, 1 }
        for _, fn in ipairs(state.themeHooks) do
            pcall(fn)
        end
    end
    return state
end

local function group(w, saved, mbs)
    local me = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS, savedVariables = saved,
        globals = mbs and { MonraBagSystemAPI = mbs.api } or nil })
    local other = w:addClient({ name = "Brakk", class = "WARRIOR", items = ITEMS })
    w:formGroup({ me, other })
    w:advance(1)
    return me
end

local function wait(w, seconds)
    for _ = 1, seconds do
        w:advance(1)
    end
end

local function rolledOn(c, id)
    for _, r in ipairs(c.rolledOn) do
        if r.id == id then
            return r.kind
        end
    end
    return nil
end

local function setting(c, key)
    for _, s in ipairs(c.settings.settings) do
        if s.key == key then
            return s
        end
    end
    return nil
end

-- The tooltip of the loot book's row for an item on Edwin VanCleef's page.
local function bookTooltip(c, id)
    c.env.WhoWonThatAPI.OpenBoss("The Deadmines", "Edwin VanCleef", 639)
    c.advance(0.2)
    for _, f in ipairs(c.frames) do
        if f._kind == "Button" and f:IsVisible() and f.wishable and tostring(f.link):find("item:" .. id, 1, true) then
            c.env.GameTooltip._lines = {}
            f:GetScript("OnEnter")(f)
            return table.concat(c.env.GameTooltip._lines, "\n"), true
        end
    end
    return "", false
end

local function entry(c, name)
    for _, grp in ipairs(c.ns.Integrations.GROUPS) do
        for _, e in ipairs(grp.entries) do
            if e.name == name then
                return e
            end
        end
    end
    return nil
end

return {
    -- ----- feature 6: auto roll on junk marked in Monra Bag System -----
    { "with MBS: an item marked as junk gets Greed after the countdown, other items nothing", function(w, t)
        local me = group(w, nil, FakeMBS())
        t.eq(me.ns.db.autoMarkedJunk, "greed", "on by default")
        me.startRoll(1, item(JUNK, "Marked Gloves"), 60)
        me.startRoll(2, item(KEPT, "Kept Gloves"), 60)
        wait(w, 8)
        t.eq(#me.rolledOn, 0, "still counting down")
        wait(w, 4)
        t.eq(rolledOn(me, 1), 2, "Greed")
        t.eq(rolledOn(me, 2), nil, "an item that is not junk is left to the player")
        t.has(World.chatText(me, 1), "marked as junk in Monra - EasyBags")
        t.eq(#me.errors, 0)
    end },

    { "with MBS: Pass when chosen, never Need, nothing when off", function(w, t)
        local me = group(w, { autoMarkedJunk = "pass" }, FakeMBS())
        me.startRoll(1, item(JUNK, "Marked Gloves"), 60)
        wait(w, 12)
        t.eq(rolledOn(me, 1), 0, "Pass")
        local off = w:addClient({ name = "Seluna", class = "PRIEST", items = ITEMS,
            savedVariables = { autoMarkedJunk = "off" }, globals = { MonraBagSystemAPI = FakeMBS().api } })
        off.startRoll(1, item(JUNK, "Marked Gloves"), 60)
        wait(w, 12)
        t.eq(#off.rolledOn, 0, "the rule turned off rolls nothing")
        t.eq(#me.errors + #off.errors, 0)
    end },

    { "with MBS: wishlist items and Pawn upgrades marked as junk are left to the player", function(w, t)
        local me = group(w, nil, FakeMBS())
        me.ns.Wishlist.Toggle(WISHED_JUNK, item(WISHED_JUNK, "Wished Gloves"))
        me.env.PawnIsReady = function() return true end
        me.env.PawnGetItemData = function(link) return { Link = link } end
        me.env.PawnIsItemAnUpgrade = function(it)
            if it.Link:find("item:" .. JUNK, 1, true) then
                return { { ScaleName = "Frost", LocalizedScaleName = "Frost", PercentUpgrade = 0.12 } }
            end
            return nil
        end
        me.env.PawnCommon = { ShowItemLevelUpgrades = false }
        me.startRoll(1, item(WISHED_JUNK, "Wished Gloves"), 60)
        me.startRoll(2, item(JUNK, "Marked Gloves"), 60)
        wait(w, 20)
        t.eq(#me.rolledOn, 0, "nothing rolled")
        t.eq(#me.errors, 0)
    end },

    { "with MBS: the value limit of the cheap rule does not hold back a marked item; bind on pickup is confirmed", function(w, t)
        local me = group(w, { autoGreedBelow = 50 }, FakeMBS())
        me.startRoll(1, item(PRICEY_JUNK, "Pricey Marked Gloves"), 60, { bop = true })
        wait(w, 12)
        t.eq(rolledOn(me, 1), 2, "Greed")
        t.eq(#me.confirmed, 1, "the bind prompt is answered")
        t.eq(#me.errors, 0)
    end },

    { "without MBS: no marked junk roll and no setting in the panel", function(w, t)
        local me = group(w)
        me.startRoll(1, item(JUNK, "Marked Gloves"), 60)
        wait(w, 20)
        t.eq(#me.rolledOn, 0)
        t.eq(setting(me, "autoMarkedJunk"), nil, "the option is hidden without MBS")
        local chose = w:addClient({ name = "Seluna", class = "PRIEST", items = ITEMS,
            savedVariables = { autoMarkedJunk = "pass" } })
        t.ok(setting(chose, "autoMarkedJunk") ~= nil, "a choice the player made stays visible")
        t.eq(#me.errors + #chose.errors, 0)
    end },

    { "with MBS: the option is in the panel with Off / Greed / Pass", function(w, t)
        local me = group(w, nil, FakeMBS())
        local s = setting(me, "autoMarkedJunk")
        t.ok(s ~= nil, "the option is there")
        t.eq(s and s.default, "greed")
        t.eq(s and table.concat(s.choices or {}, ","), "off,greed,pass")
        t.eq(#me.errors, 0)
    end },

    { "with an erroring MBS: no auto roll and no Lua errors", function(w, t)
        local me = group(w, nil, FakeMBS("error"))
        me.startRoll(1, item(JUNK, "Marked Gloves"), 60)
        wait(w, 20)
        t.eq(#me.rolledOn, 0)
        t.eq(#me.errors, 0)
    end },

    -- ----- feature 8: owned counts in the loot book -----
    { "with MBS: the loot book tooltip shows the counts in the bags and the bank", function(w, t)
        local mbs = FakeMBS()
        mbs.counts[CRUEL_BARB] = { 2, 5 }
        local me = group(w, nil, mbs)
        local tip, found = bookTooltip(me, CRUEL_BARB)
        t.ok(found, "found the item row")
        t.has(tip, "In bags: 2")
        t.has(tip, "In bank: 5")
        mbs.counts[CRUEL_BARB] = { 3, nil }
        tip = bookTooltip(me, CRUEL_BARB)
        t.has(tip, "In bags: 3")
        t.lacks(tip, "In bank", "no bank line without a bank snapshot")
        mbs.counts[CRUEL_BARB] = { 0, 4 }
        tip = bookTooltip(me, CRUEL_BARB)
        t.has(tip, "In bank: 4")
        mbs.counts[CRUEL_BARB] = { 0, 0 }
        tip = bookTooltip(me, CRUEL_BARB)
        t.lacks(tip, "In bags", "nothing when there are none")
        t.lacks(tip, "In bank")
        t.eq(#me.errors, 0)
    end },

    { "with MBS showing its own bank line in tooltips: no second bank line, the bags line stays", function(w, t)
        local mbs = FakeMBS()
        mbs.counts[CRUEL_BARB] = { 2, 5 }
        local shows = true
        mbs.api.ShowsBankCountTooltip = function()
            if shows == "error" then
                error("MBS broke")
            end
            return shows
        end
        local me = group(w, nil, mbs)
        local tip = bookTooltip(me, CRUEL_BARB)
        t.has(tip, "In bags: 2")
        t.lacks(tip, "In bank", "MBS shows it already")
        shows = false
        tip = bookTooltip(me, CRUEL_BARB)
        t.has(tip, "In bank: 5", "MBS's tooltip line turned off")
        shows = "error"
        tip = bookTooltip(me, CRUEL_BARB)
        t.has(tip, "In bank: 5", "an erroring answer keeps ours")
        mbs.counts[CRUEL_BARB] = { 0, 5 }
        shows = true
        tip = bookTooltip(me, CRUEL_BARB)
        t.lacks(tip, "In bags", "nothing left to show")
        t.eq(#me.errors, 0)
    end },

    { "without MBS, with an old MBS or an erroring one: no counts in the loot book tooltip", function(w, t)
        for _, mode in ipairs({ "none", "v1", "error" }) do
            local c = w:addClient({ name = "Monra", class = "MAGE", items = ITEMS,
                globals = mode ~= "none" and { MonraBagSystemAPI = FakeMBS(mode).api } or nil })
            c.advance(1)
            local tip, found = bookTooltip(c, CRUEL_BARB)
            t.ok(found, mode .. ": found the item row")
            t.lacks(tip, "In bags", mode)
            t.lacks(tip, "In bank", mode)
            t.eq(#c.errors, 0, mode .. ": no errors")
        end
    end },

    -- ----- feature 9: the "mbs" accent -----
    { "with MBS: the 'mbs' accent follows MBS's color live and is listed", function(w, t)
        local mbs = FakeMBS()
        local me = group(w, { accent = "mbs" }, mbs)
        t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "cc4de6", "MBS's purple")
        local restyled = 0
        me.ns.Theme.OnRestyle(function() restyled = restyled + 1 end)
        mbs.change(0.2, 0.6, 1)
        t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), "3399ff", "the new MBS color")
        t.ok(restyled > 0, "the windows were restyled on MBS's change")
        local choices = table.concat(setting(me, "accent").choices or {}, ",")
        t.has(choices, "mbs")
        t.eq(#me.errors, 0)
    end },

    { "an MBS that follows Monra - Who Won That back gives the default accent, not a loop", function(w, t)
        local mbs = FakeMBS()
        local me = group(w, { accent = "mbs" }, mbs)
        -- MBS set to "Match Who Won That": its theme is ours, and our restyle tells its listeners
        mbs.api.GetTheme = function()
            return { accent = me.env.WhoWonThatAPI.GetTheme().accent }
        end
        me.env.WhoWonThatAPI.OnThemeChanged(function() mbs.change(0, 0, 0) end)
        t.eq(me.ns.HexOf({ me.ns.Theme.Accent() }), me.ns.HexOf(me.ns.COLORS.gold), "the addon's gold")
        me.ns.Theme.Restyle()
        mbs.change(0.1, 0.1, 0.1)
        t.eq(#me.errors, 0)
    end },

    { "without MBS or with an erroring one: 'mbs' gives gold and is listed only when chosen", function(w, t)
        local none = w:addClient({ name = "Monra", class = "MAGE" })
        none.advance(1)
        t.lacks(table.concat(setting(none, "accent").choices or {}, ","), "mbs", "not listed without MBS")
        local chosen = w:addClient({ name = "Seluna", class = "PRIEST", savedVariables = { accent = "mbs" } })
        chosen.advance(1)
        t.has(table.concat(setting(chosen, "accent").choices or {}, ","), "mbs", "listed while chosen")
        t.eq(chosen.ns.HexOf({ chosen.ns.Theme.Accent() }), chosen.ns.HexOf(chosen.ns.COLORS.gold))
        local broken = w:addClient({ name = "Brakk", class = "WARRIOR", savedVariables = { accent = "mbs" },
            globals = { MonraBagSystemAPI = FakeMBS("error").api } })
        broken.advance(1)
        t.eq(broken.ns.HexOf({ broken.ns.Theme.Accent() }), broken.ns.HexOf(broken.ns.COLORS.gold))
        t.eq(#none.errors + #chosen.errors + #broken.errors, 0)
    end },

    -- ----- feature 10: the Integrations page -----
    { "Integrations lists MBS (active / missing / broken) and the link buttons name their site", function(w, t)
        local me = group(w, nil, FakeMBS())
        local e = entry(me, "Monra - EasyBags")
        t.ok(e ~= nil, "MBS row")
        t.eq(me.ns.Integrations.Status(e), "active")
        t.eq(e.url, "https://www.curseforge.com/wow/addons/monra-bag-system")
        t.eq(me.ns.L(e.feature), "Junk auto roll, bag and bank counts, shared accent")
        local I = me.ns.Integrations
        t.eq(I.LinkLabel(entry(me, "Monra - Quest Buddy").url), "CurseForge", "Monra - Quest Buddy's link")
        t.eq(I.LinkLabel(e.url), "CurseForge")
        t.eq(I.LinkLabel(entry(me, "ElvUI").url), "tukui.org")
        local none = w:addClient({ name = "Seluna", class = "PRIEST" })
        t.eq(none.ns.Integrations.Status(entry(none, "Monra - EasyBags")), "missing")
        local broken = w:addClient({ name = "Brakk", class = "WARRIOR",
            globals = { MonraBagSystemAPI = FakeMBS("error").api } })
        t.eq(broken.ns.Integrations.Status(entry(broken, "Monra - EasyBags")), "active", "the API table is there")
        t.eq(#me.errors + #none.errors + #broken.errors, 0)
    end },
}
