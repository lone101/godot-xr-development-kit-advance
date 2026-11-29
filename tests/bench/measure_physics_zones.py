"""Measurements of turning the physics of grabbables on and off by zones (KIT-09).

It sets up a throwaway host project with the kit in addons/ and tests/bench/ in res://tests/bench/,
launches the runs one at a time (in series, so as not to measure noise from others) and
summarises the results. Results and report: DOC/testing/physics-zones-measurements.md.

  python tests/bench/measure_physics_zones.py --output <scratchpad>/physics main
  python tests/bench/measure_physics_zones.py --output <scratchpad>/physics summary

Plans: main (10 variants x N 50/200/1000/5000 x Jolt and Godot x 5 seeds, about 15 min),
stacks, rest (3000 frames x 3, for the saving at rest), areas, or a single one such as
jolt:B1s:1000. Each run appends a line to <output>/<plan>.jsonl. "summary" prints the net table
(subtracting variant A, which carries the same instrumentation) from main.jsonl and rest.jsonl.
"""
import argparse
import collections
import glob
import json
import os
import shutil
import statistics as st
import subprocess
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ADDON = "addons/godot-xr-development-kit"
EXCLUDE = ("DOC/", "tests/", ".claude/", ".github/")
ENGINES = {"jolt": "Jolt Physics", "godot": "GodotPhysics3D"}
VARIANTS = ["A", "A0", "B1", "B1s", "B2", "C1", "C2", "C3", "C4", "D"]
PROJECT = """config_version=5

[application]

config/name="GXDK physics measurements"
run/low_processor_mode_sleep_usec=0

[physics]

common/physics_ticks_per_second=90
common/max_physics_steps_per_frame=1

[xr]

openxr/enabled=false
"""


def find_godot(path):
    candidates = [path, os.environ.get("GODOT")]
    candidates += sorted(glob.glob("C:/GODOT/Godot_v4*/*_console.exe"), reverse=True)
    for c in candidates:
        if c and os.path.isfile(c):
            return c
    raise SystemExit("Godot not found: use --godot or the GODOT variable")


def setup(host, godot):
    """Copies the versioned kit (without DOC/ or tests/) and tests/bench/, and imports it."""
    if os.path.isdir(host):
        shutil.rmtree(host)
    listing = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True,
                             encoding="utf-8").stdout
    for f in listing.splitlines():
        if f.startswith(EXCLUDE) and not f.startswith("tests/bench/"):
            continue
        if f.startswith("."):
            continue
        target = os.path.join(host, f if f.startswith("tests/") else f"{ADDON}/{f}")
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(ROOT, f), target)
    # New files of tests/bench/ that are not versioned yet count too.
    os.makedirs(os.path.join(host, "tests", "bench"), exist_ok=True)
    for f in glob.glob(os.path.join(ROOT, "tests", "bench", "*")):
        shutil.copyfile(f, os.path.join(host, "tests", "bench", os.path.basename(f)))
    with open(os.path.join(host, "project.godot"), "w", encoding="utf-8", newline="\n") as p:
        p.write(PROJECT)
    for _ in range(2):  # the first import fills the UID cache
        subprocess.run([godot, "--headless", "--path", host, "--import"],
                       capture_output=True, timeout=600)


def run(godot, host, engine, scene, args, output):
    with open(os.path.join(host, "override.cfg"), "w", newline="\n") as f:
        f.write('[physics]\n\n3d/physics_engine="%s"\n' % ENGINES[engine])
    t = time.time()
    try:
        r = subprocess.run([godot, "--headless", "--fixed-fps", "90", "--path", host,
                            f"res://tests/bench/{scene}.tscn", "--", *args, "out=" + output],
                           capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=400)
        text = r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        text = "TIMEOUT"
    ok = "DONE" in text and "SCRIPT ERROR" not in text
    print(f"{engine} {scene} {' '.join(args)} {time.time() - t:.1f}s {'OK' if ok else 'FAIL'}",
          flush=True)
    return ok


def runs(plan):
    zones = "bench_physics_zones"
    if plan == "main":
        for seed in range(1, 6):
            for engine in ENGINES:
                for n in [50, 200, 1000, 5000]:
                    for v in VARIANTS:
                        yield engine, zones, [f"variant={v}", f"n={n}", f"seed={seed}"]
    elif plan == "stacks":
        for seed in [1, 2]:
            for engine in ENGINES:
                for n in [200, 1000]:
                    for v in ["A", "B1", "B1s", "B2", "C1", "C3", "D"]:
                        yield engine, zones, [f"variant={v}", f"n={n}", "layout=stacks",
                                              f"seed={seed}"]
    elif plan == "rest":
        for seed in [1, 2, 3]:
            for engine in ENGINES:
                for n in [1000, 5000]:
                    for v in ["A", "B1", "B1s", "C1", "C3", "D"]:
                        yield engine, zones, [f"variant={v}", f"n={n}", f"seed={seed}",
                                              "rest_frames=3000", "cycles=1"]
    elif plan == "areas":
        for _ in range(3):
            for engine in ENGINES:
                for m in [0, 10, 100, 1000]:
                    for mode in (["area", "distance"] if m else ["none"]):
                        yield engine, "bench_zone_detection", [f"m={m}", f"mode={mode}"]
    else:
        engine, v, n = plan.split(":")
        yield engine, zones, [f"variant={v}", f"n={n}"]


def load(path):
    d = collections.defaultdict(list)
    if os.path.isfile(path):
        for line in open(path, encoding="utf-8"):
            r = json.loads(line)
            d[(r["engine"], r["layout"], r["n"], r["variant"])].append(r)
    return d


def summary(folder):
    """Net table: saving at rest and peaks above variant A."""
    main_runs = load(os.path.join(folder, "main.jsonl"))
    rest = load(os.path.join(folder, "rest.jsonl"))
    for engine in ENGINES:
        for n in sorted({k[2] for k in main_runs if k[0] == engine}):
            ref = main_runs[(engine, "loose", n, "A")]
            ca = [c for r in ref for c in r["cycles"]]
            peak_a = st.median(c["act_peak_over_rest_us"] for c in ca)
            window_a = st.mean(c["mean_120_us"] for c in ca)
            deact_a = st.median(c["deact_peak_over_rest_us"] for c in ca)
            source_a = rest.get((engine, "loose", n, "A")) or ref
            rest_a = st.mean(r["rest_frame"]["mean"] for r in source_a)
            print(f"\n{engine} · N={n} ({n // 10} per zone) · A at rest = {rest_a:.0f} µs/frame")
            print("| Var. | Saving at rest µs | Net act. peak µs (median / max.) | "
                  "Σ 120 fr µs | Net deact. peak µs | Awake | Frames to sleep | "
                  "Grabbed on activation |")
            print("|---|---|---|---|---|---|---|---|")
            for v in VARIANTS[1:]:
                rs = main_runs.get((engine, "loose", n, v))
                if not rs:
                    continue
                cs = [c for r in rs for c in r["cycles"]]
                source = rest.get((engine, "loose", n, v))
                mark = "" if source else "*"
                saving = rest_a - st.mean(r["rest_frame"]["mean"] for r in (source or rs))
                peaks = [c["act_peak_over_rest_us"] - peak_a for c in cs]
                window = (st.mean(c["mean_120_us"] for c in cs) - window_a) * 120
                deact = st.median(c["deact_peak_over_rest_us"] for c in cs) - deact_a
                sleep = [c["frames_to_sleep"] for c in cs]
                grabbed = sum(1 for r in rs if r["grab_activated"].get("grabbed")
                              and r["grab_activated"].get("lift_m", 0) > 0.25)
                print(f"| {v} | {saving:+.0f}{mark} | {st.median(peaks):.0f} / {max(peaks):.0f} | "
                      f"{window:.0f} | {deact:.0f} | "
                      f"{st.mean(c['awake'][0] for c in cs if c['awake']):.0f} | "
                      f"{'never' if min(sleep) < 0 else round(st.mean(sleep))} | "
                      f"{grabbed}/{len(rs)} |")
    print("\n* Saving from the short battery (300 frames, ±30 µs noise); the rest, from the rest plan.")


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("plan")
    p.add_argument("--output", required=True, help="working folder (never the repository)")
    p.add_argument("--godot")
    p.add_argument("--no-setup", action="store_true", help="reuses the host already set up")
    a = p.parse_args()
    folder = os.path.abspath(a.output)
    if a.plan == "summary":
        summary(folder)
        return
    godot = find_godot(a.godot)
    host = os.path.join(folder, "host")
    if not a.no_setup or not os.path.isdir(host):
        setup(host, godot)
    name = a.plan if ":" not in a.plan else "single"
    output = os.path.join(folder, f"{name}.jsonl")
    failures = sum(not run(godot, host, *e, output) for e in runs(a.plan))
    print(f"== {failures} failures; data in {output}")
    raise SystemExit(1 if failures else 0)


if __name__ == "__main__":
    main()
