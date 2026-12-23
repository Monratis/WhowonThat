"""Run a Lua script under a real PUC-Rio Lua 5.1 interpreter (the language WoW's client uses).

Usage: python tools/lua51.py <script.lua> [args...]   (run from the addon folder)
Needs: pip install lupa   (ships a Lua 5.1 build as lupa.lua51)
Exit code is the script's os.exit code. check.ps1 and CI run the same tests under 5.1 and 5.4.
"""
import subprocess
import sys

try:
    import lupa.lua51 as lupa51
except ImportError:
    sys.stderr.write("lupa with Lua 5.1 not found: pip install lupa\n")
    sys.exit(2)

# Runs the script like the stand-alone `lua` binary: `arg` and `...` carry the arguments, os.exit flushes first
# (and accepts true/false), the script's own error message and traceback go to stderr.
BOOT = """
local script, args = __script, __args
__script, __args = nil, nil
local exit = os.exit
os.exit = function(code)
    io.stdout:flush(); io.stderr:flush()
    exit(code == true and 0 or code == false and 1 or code or 0)
end
arg = { [0] = script }
for i = 1, #args do arg[i] = args[i] end
-- lupa's Lua 5.1 on Linux is built without io.popen (the scenario runner lists its files with it): Python runs the
-- command then
if not pcall(function() io.popen("echo"):close() end) then
    local run = __popen
    io.popen = function(cmd)
        local out = run(cmd)
        return {
            lines = function() return out:gmatch("[^\\r\\n]+") end,
            read = function() return out end,
            close = function() return true end,
        }
    end
end
__popen = nil
local f, e = loadfile(script)
if not f then error(e, 0) end
return f(unpack(args))
"""


def popen(command):
    return subprocess.run(command, shell=True, capture_output=True, text=True).stdout


def main():
    if len(sys.argv) < 2:
        sys.stderr.write(__doc__)
        return 2
    script, args = sys.argv[1], sys.argv[2:]
    lua = lupa51.LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    g.__script = script
    g.__args = lua.table_from(args)
    g.__popen = popen
    try:
        lua.execute(BOOT)
    except lupa51.LuaError as e:
        sys.stderr.write(str(e) + "\n")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
