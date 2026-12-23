-- Coverage report for the scenario suite.
--   SIM_COVERAGE=cov.txt lua tools/sim/run.lua     (records the executed lines)
--   lua tools/coverage.lua cov.txt                 (table per file, total, ratchet against tools/coverage_baseline.txt)
--   lua tools/coverage.lua cov.txt --detail LootBook   (also lists the lines nothing executes in files matching that)
--   lua tools/coverage.lua cov.txt --update        (writes the new total as the baseline; commit it when coverage rose)
-- Executable lines come from `luac -l -p` (Lua 5.4), so run this on 5.4. The gate fails when the total falls more
-- than 0.3 points below the baseline: new code needs scenarios, and old coverage must not rot.
local covFile = arg[1] or error("usage: lua tools/coverage.lua <cov-file> [--detail <file-part>] [--update]")
local detail, update
for i = 2, #arg do
    if arg[i] == "--detail" then detail = arg[i + 1] end
    if arg[i] == "--update" then update = true end
end
local BASELINE = "tools/coverage_baseline.txt"

local hits = {}
for line in io.lines(covFile) do
    local f, n = line:match("^(.-):(%d+)$")
    if f then
        hits[f] = hits[f] or {}
        hits[f][tonumber(n)] = true
    end
end

local files = {}
for line in io.lines("WhoWonThat.toc") do
    local f = line:match("^(src/%S+%.lua)%s*$")
    if f and not f:find("^src/locales/") then files[#files + 1] = f end
end

local function Ranges(list)
    local out, i = {}, 1
    while i <= #list do
        local j = i
        while list[j + 1] and list[j + 1] <= list[j] + 2 do j = j + 1 end -- gaps of blank/comment lines join a range
        out[#out + 1] = list[i] == list[j] and tostring(list[i]) or (list[i] .. "-" .. list[j])
        i = j + 1
    end
    return table.concat(out, ", ")
end

local totalExec, totalHit, rows = 0, 0, {}
for _, f in ipairs(files) do
    local exec = {}
    local p = io.popen("luac -l -p " .. f)
    for l in p:lines() do
        local n = l:match("^%s+%d+%s+%[(%d+)%]")
        if n then exec[tonumber(n)] = true end
    end
    p:close()
    local list, missed, hit = {}, {}, 0
    for n in pairs(exec) do list[#list + 1] = n end
    table.sort(list)
    for _, n in ipairs(list) do
        if hits[f] and hits[f][n] then hit = hit + 1 else missed[#missed + 1] = n end
    end
    totalExec, totalHit = totalExec + #list, totalHit + hit
    rows[#rows + 1] = { f = f, exec = #list, hit = hit, missed = missed }
end

table.sort(rows, function(a, b)
    local pa, pb = a.hit / math.max(a.exec, 1), b.hit / math.max(b.exec, 1)
    if pa ~= pb then return pa < pb end
    return a.f < b.f
end)
print(("%-28s %6s %6s %7s"):format("file", "lines", "run", "cover"))
for _, r in ipairs(rows) do
    print(("%-28s %6d %6d %6.1f%%"):format(r.f:gsub("^src/", ""), r.exec, r.hit, 100 * r.hit / math.max(r.exec, 1)))
    if detail and r.f:find(detail, 1, true) then print("    not run: " .. Ranges(r.missed)) end
end
local total = 100 * totalHit / math.max(totalExec, 1)
print(("%-28s %6d %6d %6.1f%%"):format("TOTAL", totalExec, totalHit, total))

if update then
    local fh = assert(io.open(BASELINE, "w"))
    fh:write(("%.1f\n"):format(total))
    fh:close()
    print("baseline written: " .. ("%.1f"):format(total))
    os.exit(0)
end
local fh = io.open(BASELINE)
if fh then
    local base = tonumber(fh:read("*l"))
    fh:close()
    if base and total < base - 0.3 then
        print(("coverage %.1f%% fell below the baseline %.1f%%: add scenarios for the new code"):format(total, base))
        os.exit(1)
    end
end
