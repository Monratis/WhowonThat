-- Finds Lua that may not run in the game. WoW Forever runs a Lua 5.4 core with a trimmed standard library
-- (no coroutine.isyieldable, for one), and the addon also has to survive 5.1-style clients. So the code may use,
-- without a guard, only what both Lua 5.1 and 5.4 have and the game keeps. Version-specific names are fine
-- behind a guard in the same file (`table.unpack or unpack`, `if math.atan2 then`). Also flags syntax newer
-- than 5.1 (integer division, bitwise operators, goto, attributes, new string escapes).
-- Usage: lua tools/checklua.lua [files...]   (no files: every .lua file listed in WhoWonThat.toc)

-- In both 5.1 and 5.4 and kept by the game.
local SAFE = {
    string = "byte char find format gmatch gsub len lower match rep reverse sub upper",
    table = "concat insert remove sort",
    math = "abs acos asin atan ceil cos deg exp floor fmod huge log max min modf pi rad random randomseed sin sqrt tan",
    coroutine = "create resume running status wrap yield",
    os = "clock date difftime time",
}
-- Libraries the game does not give addons at all (or only in part): every use needs a guard.
local GUARDED_LIBS = { utf8 = true, bit = true, bit32 = true, debug = true, io = true, package = true }
-- Globals that exist in only one Lua version or not in the game.
local GUARDED_GLOBALS = {
    unpack = true, loadstring = true, getfenv = true, setfenv = true, load = true, loadfile = true,
    dofile = true, require = true, rawlen = true, module = true, _ENV = true,
}
local NEW_OPERATORS = { ["//"] = true, ["<<"] = true, [">>"] = true, ["::"] = true, ["&"] = true, ["|"] = true, ["~"] = true }

local safe = {}
for lib, names in pairs(SAFE) do
    safe[lib] = {}
    for n in names:gmatch("%S+") do
        safe[lib][n] = true
    end
end

local BACKSLASH = string.char(92)
local NEW_ESCAPES = { BACKSLASH .. "z", BACKSLASH .. "u{" }

local function Lex(src)
    local toks, i, line, n = {}, 1, 1, #src
    local function add(kind, v)
        toks[#toks + 1] = { kind = kind, v = v, line = line }
    end
    local function skip(j)
        for _ in src:sub(i, j):gmatch("\n") do
            line = line + 1
        end
        i = j + 1
    end
    while i <= n do
        local c = src:sub(i, i)
        if c == "\n" then
            line = line + 1
            i = i + 1
        elseif c:match("%s") then
            i = i + 1
        elseif src:sub(i, i + 1) == "--" then
            local eq = src:match("^%[(=*)%[", i + 2)
            if eq then
                skip(select(2, src:find("]" .. eq .. "]", i + 2, true)) or n)
            else
                skip((src:find("\n", i, true) or n + 1) - 1)
            end
        elseif src:match("^%[=*%[", i) then
            local eq = src:match("^%[(=*)%[", i)
            local j = select(2, src:find("]" .. eq .. "]", i, true)) or n
            add("str", src:sub(i, j))
            skip(j)
        elseif c == '"' or c == "'" then
            local j = i + 1
            while j <= n do
                local d = src:sub(j, j)
                if d == BACKSLASH then
                    j = j + 2
                elseif d == c then
                    break
                else
                    j = j + 1
                end
            end
            local s = src:sub(i, j)
            for _, e in ipairs(NEW_ESCAPES) do
                if s:find(e, 1, true) then
                    add("newescape", s)
                end
            end
            if s:find("%" .. BACKSLASH .. "x%x") then
                add("newescape", s)
            end
            add("str", s)
            skip(j)
        elseif c:match("[%a_]") then
            local w = src:match("^[%w_]+", i)
            add("name", w)
            i = i + #w
        elseif c:match("%d") or (c == "." and src:match("^%.%d", i)) then
            local w = src:match("^0[xX][%x%.]+[pP][%+%-]?%d+", i) or src:match("^0[xX][%x%.]+", i)
                or src:match("^[%d%.]+[eE][%+%-]?%d+", i) or src:match("^[%d%.]+", i)
            add("num", w)
            i = i + #w
        else
            local two = src:sub(i, i + 1)
            if src:sub(i, i + 2) == "..." then
                add("op", "...")
                i = i + 3
            elseif two == "==" or two == "~=" or two == "<=" or two == ">=" or two == ".." or NEW_OPERATORS[two] then
                add("op", two)
                i = i + 2
            else
                add("op", c)
                i = i + 1
            end
        end
    end
    return toks
end

local function Is(t, kind, v)
    return t ~= nil and t.kind == kind and (v == nil or t.v == v)
end

-- A name is guarded when the file tests it without calling it: `X or`, `or X`, `X and`, `if X then`, `not X`.
-- `if X() then` is a call, not a test: it fails where X is missing.
local function IsGuardUse(toks, first, last)
    local before, after = toks[first - 1], toks[last + 1]
    if Is(after, "op", "(") or Is(after, "op", "{") or Is(after, "str") then
        return false
    end
    return Is(before, "name", "or") or Is(before, "name", "not")
        or Is(after, "name", "or") or Is(after, "name", "and") or Is(after, "name", "then")
end

local function CheckFile(path, report)
    local fh = io.open(path, "rb")
    if not fh then
        report(path, 0, "cannot open the file")
        return
    end
    local src = fh:read("*a")
    fh:close()
    if src:sub(1, 3) == "\239\187\191" then
        report(path, 1, "UTF-8 byte order mark (Lua 5.1 loadfile rejects it); save the file without a BOM")
    end
    local toks = Lex(src)

    -- Names declared local anywhere in the file shadow a library or global of the same name (a rough, file-wide
    -- approximation of scope: enough for this addon's code).
    local locals, guarded, uses = {}, {}, {}
    for k, t in ipairs(toks) do
        if Is(t, "name", "local") then
            local j = k + 1
            if Is(toks[j], "name", "function") then
                j = j + 1
            end
            while Is(toks[j], "name") do
                locals[toks[j].v] = true
                if not Is(toks[j + 1], "op", ",") then
                    break
                end
                j = j + 2
            end
        end
    end
    for k, t in ipairs(toks) do
        local isField = Is(toks[k - 1], "op", ".") or Is(toks[k - 1], "op", ":")
        if Is(t, "name") and not isField and not locals[t.v] then
            local lib, field = t.v, nil
            if Is(toks[k + 1], "op", ".") and Is(toks[k + 2], "name") then
                field = toks[k + 2].v
            end
            local id, last
            if field and (safe[lib] or GUARDED_LIBS[lib]) then
                id, last = lib .. "." .. field, k + 2
            elseif GUARDED_LIBS[lib] or GUARDED_GLOBALS[lib] then
                id, last = lib, k
            end
            if id and not Is(toks[k + 1], "op", "=") then
                local risky = GUARDED_LIBS[lib] or GUARDED_GLOBALS[lib] or (field and safe[lib] and not safe[lib][field])
                if risky then
                    if IsGuardUse(toks, k, last) then
                        guarded[id] = true
                    end
                    uses[#uses + 1] = { id = id, line = t.line }
                end
            end
        end
        if Is(t, "newescape") then
            report(path, t.line, "string escape newer than Lua 5.1: " .. t.v)
        elseif Is(t, "op") and NEW_OPERATORS[t.v] then
            report(path, t.line, "operator newer than Lua 5.1: " .. t.v)
        elseif Is(t, "name", "goto") then
            report(path, t.line, "goto is newer than Lua 5.1")
        elseif Is(t, "op", "<") and Is(toks[k - 1], "name") and Is(toks[k + 2], "op", ">")
            and (Is(toks[k + 1], "name", "const") or Is(toks[k + 1], "name", "close")) then
            report(path, t.line, "variable attribute <" .. toks[k + 1].v .. "> is newer than Lua 5.1")
        end
    end
    for _, u in ipairs(uses) do
        if not guarded[u.id] then
            report(path, u.line, u.id .. " is not in every game Lua (5.1 and Forever's 5.4): guard it with a fallback")
        end
    end
end

local files = { ... }
if #files == 0 then
    for line in io.lines("WhoWonThat.toc") do
        local f = line:match("^%s*([^#].-%.lua)%s*$")
        if f then
            files[#files + 1] = f
        end
    end
end

local problems = 0
local function Report(path, line, msg)
    problems = problems + 1
    print(("  %s:%d: %s"):format(path, line, msg))
end
for _, f in ipairs(files) do
    CheckFile(f, Report)
end
if problems > 0 then
    print(problems .. " problem(s): Lua that may not run in the game")
    os.exit(1)
end
print("  " .. #files .. " files: only Lua that every game client has")
