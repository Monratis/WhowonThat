-- Compiles every file of the .toc (and src/locales, libs) with the interpreter that runs it. Under real Lua 5.1
-- this is the strict syntax gate (5.4's luac accepts `//`, goto, attribs and so on, 5.1 does not).
-- Usage: lua tools/syntax51.lua   (python tools/lua51.py tools/syntax51.lua for the 5.1 run)
local failed, n = 0, 0
for line in io.lines("WhoWonThat.toc") do
    local f = line:match("^%s*([^#].-%.lua)%s*$")
    if f then
        n = n + 1
        local chunk, err = loadfile(f)
        if not chunk then
            failed = failed + 1
            print("FAIL " .. tostring(err))
        end
    end
end
print(failed == 0 and (_VERSION .. " syntax OK (" .. n .. " files)") or (failed .. " file(s) do not compile on " .. _VERSION))
os.exit(failed == 0 and 0 or 1)
