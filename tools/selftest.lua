-- Tests the tests: the checkers and the scenario runner must catch what they exist to catch.
--   checklua: every tools/fixtures/checklua/bad_*.lua must fail, good_*.lua must pass.
--   run.lua: a failing assertion and an addon error must give a non-zero exit code, a clean scenario zero.
-- Usage: lua tools/selftest.lua   (run from the addon folder; set LUA_CMD to run the tested tools on another Lua)
local lua = os.getenv("LUA_CMD") or "lua" -- LUA_CMD="python tools/lua51.py" tests the checkers under Lua 5.1
local isWin = package.config:sub(1, 1) == "\\"
local failed, n = 0, 0

local function Expect(label, ok, detail)
    n = n + 1
    if not ok then
        failed = failed + 1
        print("FAIL " .. label .. (detail and ("\n" .. detail) or ""))
    end
end

-- On Windows io.popen runs cmd.exe, which has no `;`/$? : use the exit status from close() there.
local function Exit(cmd)
    local p = io.popen(cmd .. " 2>&1", "r")
    local out = p:read("*a")
    local ok, _, code = p:close()
    if type(code) == "number" then return code, out end
    return ok and 0 or 1, out -- Lua 5.1: close() returns nothing useful; fall back to the output
end

local listing = io.popen(isWin and 'dir /b "tools\\fixtures\\checklua"' or 'ls tools/fixtures/checklua')
local fixtures = {}
for line in listing:lines() do fixtures[#fixtures + 1] = line end
listing:close()
for _, f in ipairs(fixtures) do
    local code, out = Exit(lua .. " tools/checklua.lua tools/fixtures/checklua/" .. f)
    if f:match("^bad_") then
        Expect("checklua must reject " .. f, code ~= 0, out)
    elseif f:match("^good_") then
        Expect("checklua must accept " .. f, code == 0, out)
    end
end

local function Scenarios(dir)
    local env = isWin and ("set SCENARIO_DIR=" .. dir .. "&& ") or ("SCENARIO_DIR=" .. dir .. " ")
    return Exit(env .. lua .. " tools/sim/run.lua")
end
local code, out = Scenarios("tools/fixtures/scenarios_pass")
Expect("run.lua passes a clean scenario", code == 0 and out:find("1 passed, 0 failed", 1, true), out)
code, out = Scenarios("tools/fixtures/scenarios_fail_assert")
Expect("run.lua fails a failing assertion", code ~= 0 and out:find("FAIL", 1, true), out)
code, out = Scenarios("tools/fixtures/scenarios_fail_error")
Expect("run.lua fails an error sent to the game's error handler", code ~= 0 and out:find("boom from the addon", 1, true), out)

print(failed == 0 and ("selftest OK (" .. n .. " checks)") or (failed .. " of " .. n .. " selftest checks failed"))
os.exit(failed == 0 and 0 or 1)
