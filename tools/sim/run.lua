-- Scenario runner: lua tools/sim/run.lua [name-filter]   (run from the addon folder)
-- Every file tools/scenarios/*.lua returns a list of { name, fn }. A scenario fails on an assertion, a Lua error, or
-- any error the addon sent to the game's error handler (the simulator records them).
package.path = "tools/sim/?.lua;" .. package.path
local World = require("world")

local filter = arg and arg[1]
local passed, failed = 0, 0
local missing = {}

local T = {}
T.__index = T
function T.fail(msg) error({ assertion = msg }, 0) end
function T.ok(v, msg) if not v then T.fail(msg or "expected a true value") end end
function T.eq(a, b, msg)
    if a ~= b then T.fail((msg and msg .. ": " or "") .. "expected " .. tostring(b) .. ", got " .. tostring(a)) end
end
function T.has(text, needle, msg)
    if not tostring(text):find(needle, 1, true) then
        T.fail((msg or "text does not contain") .. " '" .. needle .. "' in:\n" .. tostring(text))
    end
end
function T.lacks(text, needle, msg)
    if tostring(text):find(needle, 1, true) then
        T.fail((msg or "text must not contain") .. " '" .. needle .. "' in:\n" .. tostring(text))
    end
end
function T.count(list, n, msg) T.eq(#list, n, msg or "number of entries") end

-- SIM_COVERAGE=<file>: records every executed line of src/*.lua (needs Lua 5.4's luac to know the executable lines
-- afterwards: lua tools/coverage.lua <file>). Slow (about 3x), so it is an opt-in run.
local coverageFile = os.getenv("SIM_COVERAGE")
local hits = {}
if coverageFile then
    local getinfo = debug.getinfo
    debug.sethook(function(_, line)
        local src = getinfo(2, "S").source
        if src:sub(1, 7) == "@./src/" then
            local h = hits[src]
            if not h then h = {}; hits[src] = h end
            h[line] = true
        end
    end, "l")
end

local dir = os.getenv("SCENARIO_DIR") or "tools/scenarios" -- the self-test points this at its own fixtures
local isWin = package.config:sub(1, 1) == "\\"
local cmd = isWin and ('dir /b "' .. dir:gsub("/", "\\") .. '\\*.lua" 2>nul')
    or ('ls -1 "' .. dir .. '"/*.lua 2>/dev/null')
local p = io.popen(cmd)
local files = {}
for line in p:lines() do
    local name = line:match("([^/\\]+)$")
    if name then files[#files + 1] = name end
end
p:close()
table.sort(files)
assert(#files > 0, "no scenario files found in " .. dir)

-- Every test builds its own world, so the order must not matter. SIM_SHUFFLE=n runs them in a (repeatable) random
-- order and SIM_SEED=n changes the clients' random delays: both flush out tests that depend on luck or on each other.
local tests = {}
for _, file in ipairs(files) do
    for _, test in ipairs(dofile(dir .. "/" .. file)) do
        tests[#tests + 1] = { file = file, test = test }
    end
end
local shuffle = tonumber(os.getenv("SIM_SHUFFLE") or "")
if shuffle then
    local state = shuffle
    local function rnd(n)
        state = (state * 1103515245 + 12345) % 2147483648
        return 1 + math.floor(state / 2147483648 * n)
    end
    for i = #tests, 2, -1 do
        local j = rnd(i)
        tests[i], tests[j] = tests[j], tests[i]
    end
    print("(shuffled with SIM_SHUFFLE=" .. shuffle .. ")")
end

for _, entry in ipairs(tests) do
    local file, test = entry.file, entry.test
    do
        local label = file:gsub("%.lua$", "") .. ": " .. test[1]
        if not filter or label:find(filter, 1, true) then
            local world = World.new({ root = "." })
            local ok, err = pcall(test[2], world, T)
            for _, c in ipairs(world.clients) do
                if ok and #c.errors > 0 then
                    ok, err = false, { assertion = "addon error on " .. c.name .. ": " .. c.errors[1] }
                end
                for k in pairs(c.missing) do missing[k] = true end
            end
            if ok then
                passed = passed + 1
                print("PASS  " .. label)
            else
                failed = failed + 1
                print("FAIL  " .. label)
                print("      " .. (type(err) == "table" and err.assertion or tostring(err)):gsub("\n", "\n      "))
            end
        end
    end
end

local names = {}
for k in pairs(missing) do names[#names + 1] = k end
table.sort(names)
if #names > 0 and os.getenv("SIM_MISSING") then
    print("\nAPI the addon touched that the simulator does not model:\n  " .. table.concat(names, "\n  "))
end
if coverageFile then
    debug.sethook()
    local out = assert(io.open(coverageFile, "w"))
    for src, lines in pairs(hits) do
        for line in pairs(lines) do out:write(src:sub(4), ":", line, "\n") end
    end
    out:close()
end
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
