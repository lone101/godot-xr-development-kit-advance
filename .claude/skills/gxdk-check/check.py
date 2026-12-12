#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Local checks for GXDK Advance, the same as CI and a bit more.

Usage (from the repository root):
    python .claude/skills/gxdk-check/check.py [--godot PATH] [--no-godot]
                                              [--copy-uid] [--output DIR]
                                              [--tests [PATTERN]]

Steps:
  1. MIT headers of the .gd files (misc/workflow_scripts/copyright_headers.py, on a copy).
  2. LF line endings in the file types listed in .gitattributes.
  3. gdlint on the .gd files changed against origin/main (if gdtoolkit is installed); only
     warnings that are new against godotvr/main fail (misc/workflow_scripts/gdlint_changed.py).
  4. A temporary host project with the kit in addons/gxdk_advance/ and
     `godot --headless --import`: parse errors, broken resources and missing UIDs.
  5. With --tests: copies tests/ to res://tests/ of the host and runs every tests/test_*.tscn
     (or those matching PATTERN) without a headset; each prints OK or FAIL and exits with 0 or 1
     (KIT-05). Then every tests/editor/<name>/ (a test plugin) is enabled and the editor is
     opened headless; the plugin runs the test, prints OK or FAIL and closes the editor.

--output DIR is emptied at the start only if check.py created it (it holds the marker file
.gxdk_check_output); an existing folder without the marker must be empty, or it stops.

It does not change the repository, except with --copy-uid (copies to the repository the .uid
files Godot generates for new scripts or resources). Exit code 0 = all good, 1 = failures.
"""

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
ADDON_PATH = "addons/gxdk_advance"
EXCLUDE = ("DOC/", ".claude/", ".github/", "misc/workflow_scripts/")
LF_EXTENSIONS = (".gd", ".tscn", ".cfg", ".godot", ".tres", ".import", ".gdshader", ".yaml",
                 ".yml", ".py", ".uid", ".gltf")
ERROR_PATTERN = re.compile(r"(SCRIPT ERROR|Parse Error|ERROR:|Failed to load|Cannot open file|"
                           r"Invalid UID|Unrecognized UID)", re.IGNORECASE)
# Result line of a test: "OK <name>" or "FAIL <name>: <reasons>".
RESULT_PREFIXES = ("OK ", "FAIL ")
# Frames per second of the simulated time the scene tests run on (--fixed-fps).
TEST_FPS = 60

failures = []

LOAD_ALL = """extends SceneTree

func _init() -> void:
	var count := 0
	var pending : Array[String] = [$ROOTS]
	while not pending.is_empty():
		var dir := pending.pop_back() as String
		for sub in DirAccess.get_directories_at(dir):
			if not FileAccess.file_exists(dir.path_join(sub).path_join(".gdignore")):
				pending.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() in ["gd", "tscn", "tres", "material", "gdshader"]:
				var path := dir.path_join(f)
				var resource := ResourceLoader.load(path)
				count += 1
				if resource == null:
					printerr("ERROR: can't load ", path)
				elif resource is GDScript and not (resource as GDScript).can_instantiate():
					printerr("ERROR: invalid script ", path)
	print("LOADED ", count)
	quit()
"""


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True,
                          encoding="utf-8").stdout


def repo_files():
    """Tracked files plus new files that are not ignored."""
    out = git("ls-files", "-co", "--exclude-standard")
    return [f for f in out.splitlines() if f and os.path.isfile(os.path.join(ROOT, f))]


def changed_files():
    base = git("merge-base", "HEAD", "origin/main").strip() or "HEAD"
    out = git("diff", "--name-only", base) + git("ls-files", "-o", "--exclude-standard")
    return sorted({f for f in out.splitlines() if f and os.path.isfile(os.path.join(ROOT, f))})


def step(title):
    print(f"\n== {title}")


def check_headers(files, work_dir):
    step("MIT headers")
    gds = [f for f in files if f.endswith(".gd") and not f.startswith(EXCLUDE)]
    copy = os.path.join(work_dir, "headers")
    for f in gds:
        target = os.path.join(copy, f)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(ROOT, f), target)
    script = os.path.join(ROOT, "misc", "workflow_scripts", "copyright_headers.py")
    subprocess.run([sys.executable, script, *[os.path.join(copy, f) for f in gds]], check=True)
    bad = []
    for f in gds:
        with open(os.path.join(ROOT, f), "rb") as a, open(os.path.join(copy, f), "rb") as b:
            if a.read().replace(b"\r\n", b"\n") != b.read():
                bad.append(f)
    for f in bad:
        print(f"  FAIL header: {f}  (fix it with: python misc/workflow_scripts/"
              f"copyright_headers.py {f})")
    if bad:
        failures.append(f"{len(bad)} headers")
    else:
        print(f"  OK ({len(gds)} files)")


def check_lf(files):
    step("LF line endings")
    bad = []
    for f in files:
        if f.endswith(LF_EXTENSIONS) and not f.startswith(".claude/"):
            with open(os.path.join(ROOT, f), "rb") as a:
                if b"\r\n" in a.read():
                    bad.append(f)
    for f in bad:
        print(f"  FAIL CRLF: {f}")
    if bad:
        failures.append(f"{len(bad)} files with CRLF")
    else:
        print("  OK")


def check_gdlint(changed):
    step("gdlint (changed files)")
    gds = [f for f in changed if f.endswith(".gd") and not f.startswith(EXCLUDE)]
    if not gds:
        print("  Nothing to check")
        return
    gdlint = shutil.which("gdlint")
    if not gdlint:
        print("  WARNING: gdlint is not installed; CI does run it. Install it with:")
        print('    python -m pip install --user "gdtoolkit==4.*"')
        return
    # Only warnings that are new against GodotVR count (P10): the same script as CI.
    base = "godotvr/main" if git("rev-parse", "--verify", "-q", "godotvr/main").strip() \
        else "origin/main"
    script = os.path.join(ROOT, "misc", "workflow_scripts", "gdlint_changed.py")
    r = subprocess.run([sys.executable, script, "--base", base, *gds], cwd=ROOT,
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    print("  " + (r.stdout + r.stderr).strip().replace("\n", "\n  "))
    if r.returncode != 0:
        failures.append("gdlint")


def find_godot(path):
    candidates = [path, os.environ.get("GODOT")]
    candidates += sorted(glob.glob("C:/GODOT/Godot_v4*/*_console.exe"), reverse=True)
    candidates += sorted(glob.glob("C:/GODOT/Godot_v4*_console.exe"), reverse=True)
    candidates += [shutil.which("godot"), shutil.which("godot4")]
    for c in candidates:
        if c and os.path.isfile(c):
            return c
    return None


def check_godot(files, work_dir, godot, copy_uid, tests=None):
    step(f"Import in a host project ({os.path.basename(godot)})")
    host = os.path.join(work_dir, "host")
    addon = os.path.join(host, *ADDON_PATH.split("/"))
    own = [f for f in files if not f.startswith(EXCLUDE) and not f.startswith(".")]
    for f in own:
        target = os.path.join(addon, f)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(ROOT, f), target)
    roots = [f"res://{ADDON_PATH}"]
    if tests is not None:
        # tests/ has a .gdignore inside the addon; in the host it goes to res://tests/ without it.
        for f in own:
            if f.startswith("tests/") and not f.endswith(".gdignore"):
                target = os.path.join(host, f)
                os.makedirs(os.path.dirname(target), exist_ok=True)
                shutil.copyfile(os.path.join(ROOT, f), target)
        roots.append("res://tests")
    with open(os.path.join(host, "project.godot"), "w", encoding="utf-8", newline="\n") as p:
        p.write('config_version=5\n\n[application]\n\nconfig/name="GXDK host"\n\n'
                '[editor_plugins]\n\n'
                f'enabled=PackedStringArray("res://{ADDON_PATH}/plugin.cfg")\n\n'
                '[xr]\n\nopenxr/enabled=false\nshaders/enabled=true\n')
    # The first import fills the UID cache and gives false errors (a resource loaded before the
    # UID of its dependency is registered). Only the second one counts.
    for _ in range(2):
        r = subprocess.run([godot, "--headless", "--path", host, "--import"],
                           capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=600)
    log = r.stdout + r.stderr

    # --import does not compile scripts nobody uses: load them all, with scenes and resources.
    with open(os.path.join(host, "load_all.gd"), "w", encoding="utf-8", newline="\n") as c:
        c.write(LOAD_ALL.replace("$ROOTS", ", ".join(f'"{r}"' for r in roots)))
    r = subprocess.run([godot, "--headless", "--path", host, "--script", "res://load_all.gd"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace",
                       timeout=600)
    log += "\n--- load_all.gd ---\n" + r.stdout + r.stderr
    summary = re.search(r"LOADED (\d+)", r.stdout)
    if not summary:
        failures.append("load_all.gd did not finish")
        print("  FAIL: load_all.gd did not finish; see the log")
    else:
        print(f"  Resources loaded: {summary.group(1)}")
    with open(os.path.join(work_dir, "godot_import.log"), "w", encoding="utf-8") as g:
        g.write(log)
    errors = [line.strip() for line in log.splitlines() if ERROR_PATTERN.search(line)]
    for line in errors[:40]:
        print(f"  {line}")
    if errors:
        failures.append(f"{len(errors)} Godot errors")
    else:
        print("  OK, no errors")
    print(f"  Full log: {os.path.join(work_dir, 'godot_import.log')}")

    # UIDs that Godot generated and are not in the repository
    new = []
    for base, _, names in os.walk(addon):
        for n in names:
            if n.endswith(".uid"):
                rel = os.path.relpath(os.path.join(base, n), addon).replace("\\", "/")
                if not os.path.exists(os.path.join(ROOT, rel)):
                    new.append(rel)
    for rel in sorted(new):
        if copy_uid:
            shutil.copyfile(os.path.join(addon, rel), os.path.join(ROOT, rel))
            print(f"  UID copied to the repository: {rel}")
        else:
            print(f"  MISSING UID: {rel}  (run again with --copy-uid)")
    if new and not copy_uid:
        failures.append(f"{len(new)} untracked .uid files")
    if tests is not None:
        run_tests(host, work_dir, godot, tests)
        run_editor_tests(host, work_dir, godot, tests)


def _result(output):
    final = [line.strip() for line in output.splitlines() if line.startswith(RESULT_PREFIXES)]
    return final[-1] if final else "no result"


def run_tests(host, work_dir, godot, pattern):
    step("Tests without a headset (tests/)")
    scenes = sorted(glob.glob(os.path.join(host, "tests", "test_*.tscn")))
    if pattern:
        scenes = [s for s in scenes if pattern in os.path.basename(s)]
    if not scenes:
        print("  No tests to run")
        return
    total = time.monotonic()
    for s in scenes:
        name = os.path.basename(s)
        start = time.monotonic()
        try:
            # Simulated time: every frame advances 1/60 s however long it takes, so the results do
            # not depend on the machine's load and the tests run faster than real time.
            r = subprocess.run([godot, "--headless", "--xr-mode", "off", "--fixed-fps",
                                str(TEST_FPS), "--path", host, f"res://tests/{name}"],
                               capture_output=True, text=True, encoding="utf-8",
                               errors="replace", timeout=600)
            output, code = r.stdout + r.stderr, r.returncode
        except subprocess.TimeoutExpired as t:
            output, code = str(t.stdout or "") + " TIMEOUT", -1
        seconds = time.monotonic() - start
        with open(os.path.join(work_dir, name + ".log"), "w", encoding="utf-8") as g:
            g.write(output)
        errors = [line.strip() for line in output.splitlines() if "SCRIPT ERROR" in line]
        result = _result(output)
        good = code == 0 and not errors and result.startswith("OK ")
        print(f"  {'OK  ' if good else 'FAIL'} {name}: {result} ({seconds:.1f} s)")
        for line in errors[:5]:
            print(f"    {line}")
        if not good:
            failures.append(f"test {name}")
    print(f"  {len(scenes)} scene tests in {time.monotonic() - total:.0f} s")
    print(f"  Logs: {os.path.join(work_dir, '<scene>.tscn.log')}")


def run_editor_tests(host, work_dir, godot, pattern):
    """Every tests/editor/<name>/ is a test plugin: it is copied to addons/, enabled and the
    editor is opened headless; the plugin runs the test, prints OK or FAIL and closes it."""
    cfgs = sorted(glob.glob(os.path.join(host, "tests", "editor", "*", "plugin.cfg")))
    if pattern:
        cfgs = [c for c in cfgs if pattern in os.path.basename(os.path.dirname(c))]
    if not cfgs:
        return
    step("Tests in the headless editor (tests/editor/)")
    project = os.path.join(host, "project.godot")
    with open(project, encoding="utf-8") as f:
        original = f.read()
    for cfg in cfgs:
        name = os.path.basename(os.path.dirname(cfg))
        target = os.path.join(host, "addons", name)
        # Without the previous test's session the editor reopens no scenes: Godot 4.8 reopens them
        # after the plugin has already opened its own, which then leaves the tree.
        layout = os.path.join(host, ".godot", "editor", "editor_layout.cfg")
        if os.path.exists(layout):
            os.remove(layout)
        shutil.copytree(os.path.dirname(cfg), target, dirs_exist_ok=True)
        with open(project, "w", encoding="utf-8", newline="\n") as f:
            f.write(original.replace('plugin.cfg")',
                                     f'plugin.cfg", "res://addons/{name}/plugin.cfg")', 1))
        try:
            r = subprocess.run([godot, "--headless", "--editor", "--path", host],
                               capture_output=True, text=True, encoding="utf-8",
                               errors="replace", timeout=300)
            output, code = r.stdout + r.stderr, r.returncode
        except subprocess.TimeoutExpired as t:
            output, code = str(t.stdout or "") + " TIMEOUT", -1
        finally:
            with open(project, "w", encoding="utf-8", newline="\n") as f:
                f.write(original)
            shutil.rmtree(target, ignore_errors=True)
        with open(os.path.join(work_dir, f"editor_{name}.log"), "w", encoding="utf-8") as g:
            g.write(output)
        errors = [line.strip() for line in output.splitlines() if "SCRIPT ERROR" in line]
        result = _result(output)
        good = code == 0 and not errors and result.startswith("OK ")
        print(f"  {'OK  ' if good else 'FAIL'} editor/{name}: {result}")
        for line in errors[:5]:
            print(f"    {line}")
        if not good:
            failures.append(f"test editor/{name}")
    print(f"  Logs: {os.path.join(work_dir, 'editor_<name>.log')}")


OUTPUT_MARKER = ".gxdk_check_output"


def prepare_output(path):
    """Empties --output for a new run, but only a folder check.py made itself (with its marker).

    A folder without the marker that holds anything (a mistyped path, the repository, a real
    folder) is never deleted: it stops with an error instead.
    """
    path = os.path.abspath(path)
    if os.path.exists(path) and not os.path.isdir(path):
        sys.exit(f"ERROR: --output {path} is a file, not a folder.")
    if os.path.isdir(path):
        if os.path.isfile(os.path.join(path, OUTPUT_MARKER)):
            shutil.rmtree(path)
        elif os.listdir(path):
            sys.exit(f"ERROR: --output {path} is not empty and was not made by check.py "
                     f"(no {OUTPUT_MARKER} in it): nothing was deleted. "
                     "Use a new or empty folder.")
    os.makedirs(path, exist_ok=True)
    with open(os.path.join(path, OUTPUT_MARKER), "w", encoding="utf-8") as f:
        f.write("Work folder of .claude/skills/gxdk-check/check.py: emptied on every run.\n")
    return path


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", help="path to the Godot 4 (console) executable")
    parser.add_argument("--no-godot", action="store_true", help="skip the import")
    parser.add_argument("--copy-uid", action="store_true",
                        help="copy the new .uid files Godot generates to the repository")
    parser.add_argument("--output", help="work folder (a temporary one by default)")
    parser.add_argument("--tests", nargs="?", const="", metavar="PATTERN",
                        help="run the headless tests of tests/ (those containing PATTERN)")
    args = parser.parse_args()

    if args.output:
        work_dir = prepare_output(args.output)
    else:
        work_dir = tempfile.mkdtemp(prefix="gxdk_check_")

    files = repo_files()
    check_headers(files, work_dir)
    check_lf(files)
    check_gdlint(changed_files())
    if not args.no_godot:
        godot = find_godot(args.godot)
        if godot:
            check_godot(files, work_dir, godot, args.copy_uid, args.tests)
        else:
            print("\nWARNING: Godot not found; pass it with --godot or the GODOT variable.")

    print("\n== Result: " + ("FAILURES: " + ", ".join(failures) if failures else "all OK"))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
