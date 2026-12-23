<#
.SYNOPSIS
    Checks the addon code: syntax, forgotten imports, load order. Run before every build / deploy.
.DESCRIPTION
    1. luac -p on every file listed in WhoWonThat.toc (syntax).
    1b. tools/checklua.lua: only Lua every game client has (Forever's trimmed 5.4 library and 5.1 syntax);
       version-specific names only behind a fallback.
    2. A global read in one file of a name that is a top-level local of another file = a missing
       `local X = ns.X` import (or a missing export).
    3. tools/loadtest.lua: loads all files in .toc order with a stub of the game API.
    5. The same gates again under a real Lua 5.1 interpreter (the language the WoW client runs), through
       tools/lua51.py: strict 5.1 syntax (tools/syntax51.lua), checklua, loadtest, checklocales and every scenario.
    6. tools/selftest.lua (the checkers must reject known-bad fixtures, the runner must fail failing scenarios),
       then every scenario once more under Lua 5.1 in shuffled order with other random seeds (SIM_SHUFFLE, SIM_SEED).
    7. tools/coverage.py: line coverage of src/ by the scenarios, a ratchet against tools/coverage_baseline.txt.
    Needs Lua 5.4 (winget install DEVCOM.Lua) and Python with lupa (pip install lupa) for the 5.1 run.
    Exit code 0 = all good.
#>
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not (Get-Command luac -ErrorAction SilentlyContinue)) { throw "luac not found. Install it: winget install DEVCOM.Lua" }

$toc = Join-Path $root "WhoWonThat.toc"
$files = Get-Content $toc | Where-Object { $_ -match '\.lua\s*$' } | ForEach-Object { Join-Path $root $_.Trim() }
$problems = 0

Write-Host "1. Syntax" -ForegroundColor Cyan
foreach ($f in $files) {
    luac -p $f
    if ($LASTEXITCODE -ne 0) { $problems++ }
}

Write-Host "1b. Game Lua (no Lua that some game clients lack)" -ForegroundColor Cyan
Push-Location $root
lua tools/checklua.lua
if ($LASTEXITCODE -ne 0) { $problems++ }
Pop-Location

Write-Host "2. Imports (globals that are locals of another file)" -ForegroundColor Cyan
$topLocals = @{}   # name -> file that defines it at the top level
foreach ($f in $files) {
    foreach ($line in Get-Content $f) {
        if ($line -match '^local [\w, ]+ = ns\.') { continue } # an import, not a definition
        if ($line -match '^local function (\w+)') { $topLocals[$Matches[1]] = $f }
        elseif ($line -match '^local ([\w, ]+?)\s*(=|$)') {
            foreach ($n in $Matches[1].Split(',')) { if ($n.Trim() -ne '_') { $topLocals[$n.Trim()] = $f } }
        }
    }
}
foreach ($f in $files) {
    $globals = luac -l -l -p $f | Select-String '_ENV "(\w+)"' -AllMatches |
        ForEach-Object { $_.Matches } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
    foreach ($g in $globals) {
        if ($topLocals.ContainsKey($g) -and $topLocals[$g] -ne $f) {
            Write-Host ("  {0}: uses '{1}' without import (defined in {2})" -f (Split-Path $f -Leaf), $g, (Split-Path $topLocals[$g] -Leaf)) -ForegroundColor Red
            $problems++
        }
    }
}

Write-Host "3. Load test" -ForegroundColor Cyan
Push-Location $root
lua tools/loadtest.lua
if ($LASTEXITCODE -ne 0) { $problems++ }

Write-Host "3b. Translations (same ids and format specifiers in every language)" -ForegroundColor Cyan
lua tools/checklocales.lua
if ($LASTEXITCODE -ne 0) { $problems++ }

Write-Host "4. Simulator scenarios (tools/scenarios, run against a fake WoW client)" -ForegroundColor Cyan
lua tools/sim/run.lua
if ($LASTEXITCODE -ne 0) { $problems++ }
Pop-Location

Write-Host "5. Lua 5.1 (the game's language): same checks through tools/lua51.py" -ForegroundColor Cyan
Push-Location $root
if (-not (Get-Command python -ErrorAction SilentlyContinue)) { throw "python not found (needed for the Lua 5.1 run: pip install lupa)" }
foreach ($t in @("tools/syntax51.lua", "tools/checklua.lua", "tools/loadtest.lua", "tools/checklocales.lua", "tools/sim/run.lua")) {
    Write-Host "  [5.1] $t" -ForegroundColor DarkCyan
    python tools/lua51.py $t
    if ($LASTEXITCODE -ne 0) { $problems++ }
}
Pop-Location

Write-Host "6. Tests of the tests + scenarios in random order with other random delays (Lua 5.1)" -ForegroundColor Cyan
Push-Location $root
lua tools/selftest.lua
if ($LASTEXITCODE -ne 0) { $problems++ }
$env:LUA_CMD = "python tools/lua51.py"
lua tools/selftest.lua
if ($LASTEXITCODE -ne 0) { $problems++ }
Remove-Item Env:LUA_CMD
$env:SIM_SHUFFLE = "7"; $env:SIM_SEED = "4242"
python tools/lua51.py tools/sim/run.lua
if ($LASTEXITCODE -ne 0) { $problems++ }
Remove-Item Env:SIM_SHUFFLE; Remove-Item Env:SIM_SEED
Pop-Location

Write-Host "7. Coverage of src/ by the scenarios (must not fall below tools/coverage_baseline.txt)" -ForegroundColor Cyan
Push-Location $root
python tools/coverage.py
if ($LASTEXITCODE -ne 0) { $problems++ }
Pop-Location

if ($problems -eq 0) { Write-Host "`nAll checks passed." -ForegroundColor Green; exit 0 }
Write-Host "`n$problems problem(s) found." -ForegroundColor Red
exit 1
