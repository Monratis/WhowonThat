-- Large raids: the roll window caps its rows and keeps our own player visible beside the top rolls.
-- Font families: player names in Cyrillic render with the Cyrillic fallback instead of tofu boxes.
local World = require("world")
local item = World.item

local function visibleRows(c)
    local out = {}
    for _, f in ipairs(c.frames) do
        if f.numBg and f:IsShown() then
            out[#out + 1] = f
        end
    end
    table.sort(out, function(a, b) return (a.ty or 0) < (b.ty or 0) end)
    return out
end

local function installFontFamilies(env)
    env.CreateFontFamily = function(_, members)
        local byAlpha = {}
        local fam = {
            _members = members,
            _byAlpha = byAlpha,
            GetFontObjectForAlphabet = function(_, a) return byAlpha[a] end,
            SetShadowOffset = function(self, x, y) self._shadowOffset = { x, y } end,
            SetShadowColor = function(self, r, g, b, a) self._shadowColor = { r, g, b, a } end,
            GetFont = function()
                local m = byAlpha.roman
                return m and m._file or "Fonts\\FRIZQT__.TTF", m and m._height or 12, m and m._flags or ""
            end,
        }
        for _, m in ipairs(members) do
            byAlpha[m.alphabet] = {
                _file = m.file,
                _height = m.height,
                _flags = m.flags,
                SetShadowOffset = function(self, x, y) self._shadowOffset = { x, y } end,
                SetShadowColor = function(self, r, g, b, a) self._shadowColor = { r, g, b, a } end,
                GetFont = function(self) return self._file, self._height, self._flags end,
            }
        end
        return fam
    end
end

local function hookFontObjectTracking(c)
    local Frame = getmetatable(c.env.UIParent).__index
    local origCreate = Frame.CreateFontString
    Frame.CreateFontString = function(self, name, ...)
        local f = origCreate(self, name, ...)
        f._justifyH = "CENTER"
        f._justifyV = "MIDDLE"
        f._color = { 1, 1, 1, 1 }
        function f:SetFontObject(obj)
            self._fontObject = obj
            self._justifyH = "LEFT"
            self._color = { 1, 1, 1, 1 }
        end
        function f:GetFontObject() return self._fontObject end
        function f:SetJustifyH(j) self._justifyH = j end
        function f:GetJustifyH() return self._justifyH end
        function f:SetJustifyV(j) self._justifyV = j end
        function f:GetJustifyV() return self._justifyV end
        function f:SetTextColor(r, g, b, a) self._color = { r, g, b, a or 1 } end
        function f:GetTextColor() return self._color[1], self._color[2], self._color[3], self._color[4] end
        function f:GetFont()
            if self._font then
                return self._font[1], self._font[2], self._font[3]
            end
            if self._fontObject then
                return self._fontObject:GetFont()
            end
            return "Fonts\\FRIZQT__.TTF", 14, ""
        end
        return f
    end
end

return {
    { "in a 38-player raid the roll window caps at 12 rows and pins our player below the best rolls", function(w, t)
        local me = w:addClient({ name = "Ren", surname = "Fade", class = "SHAMAN" })
        local members = {}
        for i = 1, 37 do
            members[i] = { name = "Raider" .. i, class = "WARRIOR" }
        end
        me.group = { members = members, raid = true, list = { me } }
        w:encounter(100, "Ragnaros")
        local d = w:drop(100, item(16900, "Nightshade Leggings", "1eff00"))
        for i = 1, 20 do
            d:roll("Raider" .. i, "need", 100 - i) -- top 20: 99 down to 80
        end
        d:roll("Ren", "need", 15) -- outside the top 12
        for i = 21, 37 do
            d:roll("Raider" .. i, "pass")
        end
        w:advance(12)
        local rows = visibleRows(me)
        local rp = me.env.WhoWonThatRollWindow.rollPane
        t.eq(#rows, 12, "only 12 rows shown on screen, not all 38")
        t.eq(rows[1].name:GetText(), "Raider1")
        t.eq(rows[11].name:GetText(), "Raider11")
        t.eq(rows[12].name:GetText(), "Ren")
        t.ok(rp.selfSep:IsShown(), "separator shown before pinned self row")
        local screen = World.screen(me)
        t.lacks(screen, "Raider12")
        t.has(screen, "+26")
        t.eq(#me.errors, 0)
    end },

    { "when our player is already in the top 12 no duplicate row or separator is shown", function(w, t)
        local me = w:addClient({ name = "Ren", surname = "Fade", class = "SHAMAN" })
        w:encounter(100, "Ragnaros")
        local d = w:drop(100, item(16900, "Nightshade Leggings", "1eff00"))
        d:roll("Ren", "need", 95)
        for i = 1, 25 do
            d:roll("Raider" .. i, "need", 90 - i)
        end
        d:finish("Ren")
        w:advance(15)
        local rows = visibleRows(me)
        local rp = me.env.WhoWonThatRollWindow.rollPane
        t.eq(#rows, 12, "capped at 12 rows")
        t.eq(rows[1].name:GetText(), "Ren")
        t.eq(rows[12].name:GetText(), "Raider11")
        t.ok(not rp.selfSep:IsShown(), "no separator when self is already in the top 12")
        local _, selfCount = World.screen(me):gsub("Ren", "")
        t.eq(selfCount, 1, "our player appears once")
        t.has(World.screen(me), "+14")
    end },

    { "our player stays visible while still choosing, then moves up if they roll high", function(w, t)
        local me = w:addClient({ name = "Ren", surname = "Fade", class = "SHAMAN" })
        w:encounter(100, "Ragnaros")
        local d = w:drop(100, item(16900, "Nightshade Leggings", "1eff00"))
        for i = 1, 15 do
            d:roll("Raider" .. i, "need", 90 - i)
        end
        for i = 16, 20 do
            d:roll("Raider" .. i, "noroll")
        end
        d:roll("Ren", "noroll")
        w:advance(10)
        local rows = visibleRows(me)
        local rp = me.env.WhoWonThatRollWindow.rollPane
        t.eq(#rows, 12)
        t.eq(rows[12].name:GetText(), "Ren", "still visible while choosing")
        t.ok(rp.selfSep:IsShown(), "separator while choosing below top 11")

        d:roll("Ren", "need", 99)
        w:advance(5)
        rows = visibleRows(me)
        t.eq(rows[1].name:GetText(), "Ren", "moved to #1 after rolling highest")
        t.eq(rows[12].name:GetText(), "Raider11", "12th slot now holds 12th best roll")
        t.ok(not rp.selfSep:IsShown(), "separator hidden once in top 12")
    end },

    { "Theme.SetFont uses a font family with Cyrillic fallback so Russian names never render as boxes", function(w, t)
        local me = w:addClient({ name = "Ren", class = "SHAMAN" })
        installFontFamilies(me.env)
        hookFontObjectTracking(me)
        me.env.EllesmereUI = {
            _FontPathCyrillic = function(p) return p:find("Expressway", 1, true) ~= nil end,
            RegisterSkin = function() end,
        }
        w:encounter(100, "Hogger")
        local rus = "\208\144\208\177\208\178\208\179\208\180" -- Cyrillic UTF-8 name
        local sur = "\208\162\208\181\209\129\209\130"
        w:drop(100, item(25, "Worn Shortsword")):roll(rus .. " " .. sur, "need", 88):roll("Ren", "need", 12)
            :finish(rus .. " " .. sur)
        w:advance(4)
        local rows = visibleRows(me)
        local rusRow = rows[1]
        t.eq(rusRow.name:GetText(), rus)
        t.eq(rusRow.surname:GetText(), sur)
        t.eq(rusRow.name._font, nil, "plain SetFont must not pin the FontString")
        local fam = rusRow.name:GetFontObject()
        t.ok(fam ~= nil, "row name uses a font family")
        t.eq(fam._byAlpha.roman._file, "Fonts\\FRIZQT__.TTF")
        t.eq(fam._byAlpha.russian._file, "Fonts\\FRIZQT___CYR.TTF", "Russian alphabet uses Cyrillic font")
        t.eq(fam._byAlpha.korean._file, "Fonts\\2002.TTF")
        t.eq(fam._byAlpha.simplifiedchinese._file, "Fonts\\ARKai_T.ttf")
        t.eq(fam._byAlpha.traditionalchinese._file, "Fonts\\bLEI00D.TTF")

        -- Blizzard small font raised by MatchFont keeps a font family and preserves justification and color
        local fs = me.env.UIParent:CreateFontString()
        fs:SetJustifyH("RIGHT")
        fs:SetTextColor(0.2, 0.4, 0.6, 1)
        fs.GetFont = function() return "Fonts\\FRIZQT__.TTF", 10, "" end
        me.ns.Theme.MatchFont(fs)
        t.eq(fs._font, nil, "MatchFont uses font family rather than plain SetFont")
        t.ok(fs:GetFontObject() ~= nil)
        t.eq(fs:GetFontObject()._byAlpha.russian._file, "Fonts\\FRIZQT___CYR.TTF")
        t.eq(fs:GetJustifyH(), "RIGHT")
        local r, g, b = fs:GetTextColor()
        t.eq(r, 0.2)
        t.eq(g, 0.4)
        t.eq(b, 0.6)

        -- EllesmereUI skin with non-Cyrillic font falls back to FRIZQT___CYR, while Cyrillic-capable keeps its face
        local skinFont = "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Poppins.ttf"
        me.env.ElvUI = { {
            media = { normFont = skinFont },
            db = { general = { fontStyle = "" } },
        } }
        local popFs = me.env.UIParent:CreateFontString()
        me.ns.Theme.SetFont(popFs, 12)
        t.eq(popFs:GetFontObject()._byAlpha.roman._file, skinFont)
        t.eq(popFs:GetFontObject()._byAlpha.russian._file, "Fonts\\FRIZQT___CYR.TTF")

        local cyrFont = "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf"
        me.env.ElvUI[1].media.normFont = cyrFont
        me.ns.Theme.SetFont(popFs, 12)
        t.eq(popFs:GetFontObject()._byAlpha.roman._file, cyrFont)
        t.eq(popFs:GetFontObject()._byAlpha.russian._file, cyrFont)
        t.eq(#me.errors, 0)
    end },
}
