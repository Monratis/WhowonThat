"""Line coverage of src/*.lua by the simulator scenarios, run in parallel (one Lua process per scenario file).

Usage: python tools/coverage.py [--detail <file-part>] [--update] [--jobs N]
Writes tools/.coverage/cov.txt (ignored by git) and prints the report of tools/coverage.lua; exit code 1 when the
total is more than 0.3 points below tools/coverage_baseline.txt. Needs Lua 5.4 (luac gives the executable lines).
"""
import argparse
import concurrent.futures
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "tools", ".coverage")


def run_one(name):
    cov = os.path.join(OUT, name + ".txt")
    env = dict(os.environ, SIM_COVERAGE=cov)
    r = subprocess.run(["lua", "tools/sim/run.lua", name + ":"], cwd=ROOT, env=env, capture_output=True, text=True)
    last = r.stdout.strip().splitlines()[-1] if r.stdout.strip() else "no output"
    return name, r.returncode, last


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--detail")
    ap.add_argument("--update", action="store_true")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    a = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    names = sorted(f[:-4] for f in os.listdir(os.path.join(ROOT, "tools", "scenarios")) if f.endswith(".lua"))
    failed = 0
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool:
        for name, code, last in pool.map(run_one, names):
            if code != 0:
                failed += 1
                print(f"scenario file {name} failed: {last}")
    merged = set()
    for name in names:
        p = os.path.join(OUT, name + ".txt")
        if os.path.exists(p):
            with open(p, encoding="utf-8") as fh:
                merged.update(line.strip() for line in fh)
    cov = os.path.join(OUT, "cov.txt")
    with open(cov, "w", encoding="utf-8") as fh:
        fh.write("\n".join(sorted(merged)) + "\n")
    cmd = ["lua", "tools/coverage.lua", cov]
    if a.detail:
        cmd += ["--detail", a.detail]
    if a.update:
        cmd += ["--update"]
    code = subprocess.run(cmd, cwd=ROOT).returncode
    return 1 if failed else code


if __name__ == "__main__":
    sys.exit(main())
