-- Every text of every language, formatted the way the addon does it, plus the plural rules and the windows
-- opened in each language. checklocales.lua proves the files agree with enUS; this proves they WORK at run time.
local LOCALES = { "enUS", "enGB", "deDE", "frFR", "esES", "esMX", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }

-- one fitting dummy argument per format specifier of a text
local function Args(text)
    local args, n = {}, 0
    for spec in text:gmatch("%%[%-%+ #0]*%d*%.?%d*(%a)") do
        n = n + 1
        args[n] = (spec == "d" or spec == "i") and 3 or "x"
    end
    for pos, spec in text:gmatch("%%(%d+)%$[%-%+ #0]*%d*%.?%d*(%a)") do
        args[tonumber(pos)] = (spec == "d" or spec == "i") and 3 or "x"
    end
    return args, n
end

local function keys(tbl)
    local out = {}
    for k in pairs(tbl) do out[#out + 1] = k end
    table.sort(out)
    return out
end

local suite = {}
for _, loc in ipairs(LOCALES) do
    suite[#suite + 1] = { loc .. ": every text formats and every plural form counts", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", locale = loc })
        local unpackFn = table.unpack or unpack
        local checked = 0
        for _, id in ipairs(keys(me.ns.locales.enUS)) do
            local base = me.ns.locales.enUS[id]
            if type(base) == "string" then
                local args, n = Args(base)
                local out = n > 0 and me.ns.L(id, unpackFn(args, 1, n)) or me.ns.L(id)
                t.ok(type(out) == "string" and out ~= "", id .. " gives a text")
                t.ok(not out:find("%%[sd]"), id .. " has no unfilled specifier: " .. out)
            else
                for _, count in ipairs({ 0, 1, 2, 3, 4, 5, 11, 12, 14, 21, 22, 25, 100, 101, 111, 1.5 }) do
                    local out = me.ns.Count(id, count)
                    t.ok(type(out) == "string" and out:find("%d"), id .. " counts " .. count .. ": " .. tostring(out))
                end
            end
            checked = checked + 1
        end
        t.ok(checked > 100, "the whole table was walked")
        t.eq(#me.errors, 0)
    end }
end

suite[#suite + 1] = { "Russian plural forms follow the 1 / 2-4 / 5-20 rule (21 is like 1, 11-14 are 'many')", function(w, t)
    local me = w:addClient({ name = "Monra", class = "MAGE", locale = "ruRU" })
    local C = me.ns.Count
    t.eq(C("items", 1), "1 предмет")
    t.eq(C("items", 21), "21 предмет")
    t.eq(C("items", 101), "101 предмет")
    t.eq(C("items", 2), "2 предмета")
    t.eq(C("items", 24), "24 предмета")
    t.eq(C("items", 5), "5 предметов")
    t.eq(C("items", 11), "11 предметов")
    t.eq(C("items", 12), "12 предметов")
    t.eq(C("items", 14), "14 предметов")
    t.eq(C("items", 111), "111 предметов")
    t.eq(C("items", 0), "0 предметов")
end }

suite[#suite + 1] = { "plural rules of the other languages", function(w, t)
    local function count(loc, n) return w:addClient({ name = "P" .. loc .. n, class = "MAGE", locale = loc }).ns.Count("items", n) end
    t.eq(count("enUS", 1), "1 item")
    t.eq(count("enUS", 0), "0 items")
    t.eq(count("enUS", 2), "2 items")
    -- French and Portuguese count 0 and 1 as singular
    local fr0, fr1, fr2 = count("frFR", 0), count("frFR", 1), count("frFR", 2)
    t.eq(fr0:gsub("^0", "1"), fr1, "French: 0 uses the singular form")
    t.ok(fr2 ~= fr1:gsub("^1", "2"), "French: 2 uses the plural form")
    -- CJK languages have one form for everything
    local zh1, zh2 = count("zhCN", 1), count("zhCN", 2)
    t.eq(zh1:gsub("1", "2"), zh2)
end }

suite[#suite + 1] = { "an unknown language falls back to English, the setting beats the game's language", function(w, t)
    local unknown = w:addClient({ name = "Una", class = "MAGE", locale = "xxXX" })
    t.eq(unknown.ns.Count("items", 2), "2 items")
    local de = w:addClient({ name = "Deu", class = "MAGE", locale = "deDE" })
    local en = w:addClient({ name = "Eng", class = "MAGE", locale = "deDE", savedVariables = { language = "enUS" } })
    t.ok(de.ns.L("popup_label") ~= en.ns.L("popup_label"), "the German client reads German")
    t.eq(en.ns.L("popup_label"), w:addClient({ name = "Eng2", class = "MAGE" }).ns.L("popup_label"), "language = enUS forces English")
end }

suite[#suite + 1] = { "a missing id answers with the id itself, and an id missing in a language falls back to English", function(w, t)
    local me = w:addClient({ name = "Monra", class = "MAGE", locale = "deDE" })
    t.eq(me.ns.L("this_id_does_not_exist"), "this_id_does_not_exist")
    local saved = me.ns.locales.deDE.popup_label
    me.ns.locales.deDE.popup_label = nil
    t.eq(me.ns.L("popup_label"), me.ns.locales.enUS.popup_label)
    me.ns.locales.deDE.popup_label = saved
end }

for _, loc in ipairs({ "deDE", "ruRU", "koKR", "zhCN", "frFR" }) do
    suite[#suite + 1] = { loc .. ": the windows open without errors (test show, setup, book, summary)", function(w, t)
        local me = w:addClient({ name = "Monra", class = "MAGE", locale = loc })
        for _, cmd in ipairs({ "/wwt test", "/wwt setup", "/wwt book", "/wwt summary", "/wwt window", "/wwt demo" }) do
            me.slash(cmd)
            me.advance(12)
            t.eq(#me.errors, 0, cmd .. " in " .. loc .. ": " .. tostring(me.errors[1]))
        end
    end }
end

return suite
