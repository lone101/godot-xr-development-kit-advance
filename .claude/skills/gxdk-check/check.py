#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Local checks for GXDK Advance, the same as CI and a bit more.

Usage (from the repository root):
    python .claude/skills/gxdk-check/check.py [--godot PATH] [--no-godot]
                                              [--copy-uid] [--output DIR]
                                              [--tests [PATTERN]] [--jobs N]
                                              [--import-cache DIR] [--import-key] [--gpu]

Steps:
  1. MIT headers of the .gd files (misc/workflow_scripts/copyright_headers.py, on a copy).
  2. LF line endings in the file types listed in .gitattributes.
  3. gdlint on the .gd files changed against origin/main (if gdtoolkit is installed); only
     warnings that are new against godotvr/main fail (misc/workflow_scripts/gdlint_changed.py).
  4. A temporary host project with the kit in addons/gxdk_advance/ and
     `godot --headless --import` (a second one only if the first left something pending; with
     --import-cache, .godot/imported/ is reused while what is imported does not change), then
     loading every resource: parse errors, broken resources and missing UIDs.
  5. With --tests: copies tests/ to res://tests/ of the host and runs every tests/test_*.tscn
     (or those matching PATTERN) without a headset, up to --jobs at once, each in its own Godot
     process; each prints OK or FAIL and exits with 0 or 1 (KIT-05). Then every
     tests/editor/<name>/ (a test plugin) is enabled and the editor is opened headless, one at a
     time; the plugin runs the test, prints OK or FAIL and closes the editor.
  6. With --gpu: runs every tests/gpu/test_*.gd (a SceneTree script, -s) in a window, on the
     GPU, once per renderer (Forward+ and Mobile) and driver (Vulkan, and D3D12 on Windows), in
     a copy of the host with texture streaming on and the shader caches off: what the headless
     tests cannot see (fork issue #91). It needs a desktop with a GPU, so CI does not run it.

--output DIR is emptied at the start only if check.py created it (it holds the marker file
.gxdk_check_output); an existing folder without the marker must be empty, or it stops.

It does not change the repository, except with --copy-uid (copies to the repository the .uid
files Godot generates for new scripts or resources). Exit code 0 = all good, 1 = failures.
"""

import argparse
import concurrent.futures
import glob
import hashlib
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
# Scene tests that run at once by default (--jobs): one Godot process each.
DEFAULT_JOBS = max(1, min(os.cpu_count() or 1, 4))
# The host's project.godot. No file log in user://logs/: the scene tests that run at once would
# all rotate and write the same godot.log; check.py keeps each process's output in its own log.
HOST_PROJECT = ('config_version=5\n\n[application]\n\nconfig/name="GXDK host"\n\n'
                '[debug]\n\nfile_logging/enable_file_logging.pc=false\n\n'
                '[editor_plugins]\n\n'
                f'enabled=PackedStringArray("res://{ADDON_PATH}/plugin.cfg")\n\n'
                '[xr]\n\nopenxr/enabled=false\nshaders/enabled=true\n')
# Files the host's import depends on (--import-cache key): those Godot imports, their .import
# and the files they pull in (a .gltf's .bin).
IMPORTED = (".import", ".glb", ".gltf", ".bin", ".fbx", ".blend", ".obj", ".dae", ".png", ".jpg",
            ".jpeg", ".webp", ".svg", ".bmp", ".tga", ".exr", ".hdr", ".ktx", ".dds", ".wav",
            ".ogg", ".mp3", ".ttf", ".otf", ".woff", ".woff2", ".fnt", ".font", ".csv")
CACHE_MARKER = ".gxdk_import_cache"
# Settings the --gpu tests' host adds to HOST_PROJECT (fork issue #91): texture streaming, which
# games use, and no shader or pipeline cache, so every run compiles its shaders as the first
# launch of a game does (with a warm cache the sub-threaded load that froze no longer did).
GPU_HOST_SETTINGS = ('\n[rendering]\n\ntextures/streaming/enabled=true\n'
                     'textures/streaming/memory_budget_enabled=true\n'
                     'textures/streaming/memory_budget_mb=128\n'
                     'shader_compiler/shader_cache/enabled=false\n'
                     'rendering_device/pipeline_cache/enable=false\n')
# Renderers and drivers of the --gpu tests: (rendering method, driver).
GPU_CONFIGS = [("forward_plus", "vulkan"), ("mobile", "vulkan")]
if sys.platform == "win32":
    GPU_CONFIGS += [("forward_plus", "d3d12"), ("mobile", "d3d12")]
# Limit of one --gpu test, in seconds; each test also has its own watchdog, shorter.
GPU_TIMEOUT = 120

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


def run_import(host, godot):
    r = subprocess.run([godot, "--headless", "--path", host, "--import"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace",
                       timeout=600)
    return r.stdout + r.stderr


def _host_imports(host):
    """The host's .import files, relative to it (outside .godot/)."""
    found = []
    for base, dirs, names in os.walk(host):
        dirs[:] = [d for d in dirs if d != ".godot"]
        found += [os.path.relpath(os.path.join(base, n), host) for n in names
                  if n.endswith(".import")]
    return found


def import_pending(host, log):
    """What an --import left to do: the number of error lines in its log and the imported files
    (dest_files of every .import of the host) that are not there."""
    errors = sum(1 for line in log.splitlines() if ERROR_PATTERN.search(line))
    missing = []
    for rel in _host_imports(host):
        with open(os.path.join(host, rel), encoding="utf-8", errors="replace") as f:
            text = f.read()
        if re.search(r'^importer="(keep|skip)"', text, re.MULTILINE):
            continue  # Not imported on purpose: nothing in .godot/imported/.
        dest = re.search(r"^dest_files=\[(.*)\]", text, re.MULTILINE)
        if "valid=false" in text or dest is None:
            missing.append(rel.replace("\\", "/"))
            continue
        for path in re.findall(r'"res://([^"]+)"', dest.group(1)):
            if not os.path.isfile(os.path.join(host, *path.split("/"))):
                missing.append(path)
    return errors, missing


def import_key(files, godot, tests):
    """Hash of everything the host's import depends on: Godot's version, the host's project
    settings and every file Godot imports (with its .import and the files they pull in, such as
    a .gltf's .bin). Any change gives another key, and with it a cold import."""
    version = subprocess.run([godot, "--headless", "--version"], capture_output=True, text=True,
                             encoding="utf-8", errors="replace", timeout=120).stdout.strip()
    digest = hashlib.sha256()
    for text in (version, HOST_PROJECT, str(tests is not None)):
        digest.update(text.encode("utf-8") + b"\0")
    for f in sorted(files):
        if f.startswith(EXCLUDE) or f.startswith(".") or not f.lower().endswith(IMPORTED):
            continue
        if f.startswith("tests/") and tests is None:
            continue
        digest.update(f.encode("utf-8") + b"\0")
        with open(os.path.join(ROOT, f), "rb") as a:
            digest.update(a.read().replace(b"\r\n", b"\n"))
        digest.update(b"\0")
    return digest.hexdigest()


def restore_import_cache(cache, host, key):
    """Copies a cached import into the host if it was saved with the same key: .godot/imported/,
    .godot/uid_cache.bin and the .import files Godot wrote in the host (those of tests/models/,
    which the repository does not keep), without replacing the ones copied from the repository."""
    saved = os.path.join(cache, "key.txt")
    if not os.path.isfile(saved):
        print(f"  Import cache {cache}: empty, cold import")
        return False
    with open(saved, encoding="utf-8") as f:
        if f.read().strip() != key:
            print(f"  Import cache {cache}: another key (an imported file, Godot or the host "
                  "changed), cold import")
            return False
    godot_dir = os.path.join(host, ".godot")
    shutil.copytree(os.path.join(cache, "imported"), os.path.join(godot_dir, "imported"),
                    dirs_exist_ok=True)
    shutil.copyfile(os.path.join(cache, "uid_cache.bin"), os.path.join(godot_dir, "uid_cache.bin"))
    for rel in _host_imports(os.path.join(cache, "imports")):
        target = os.path.join(host, rel)
        if os.path.isfile(target[:-len(".import")]) and not os.path.exists(target):
            shutil.copyfile(os.path.join(cache, "imports", rel), target)
    print(f"  Import cache {cache}: restored ({key[:12]})")
    return True


def save_import_cache(cache, host, key):
    """Keeps the host's import in the cache folder (see restore_import_cache()). The folder must
    be new, empty or one check.py made (with its marker): nothing else is ever deleted."""
    cache = os.path.abspath(cache)
    marker = os.path.join(cache, CACHE_MARKER)
    if os.path.isdir(cache) and os.listdir(cache) and not os.path.isfile(marker):
        print(f"  WARNING: import cache {cache} is not empty and was not made by check.py (no "
              f"{CACHE_MARKER} in it): not saved")
        return
    for sub in ("imported", "imports"):
        shutil.rmtree(os.path.join(cache, sub), ignore_errors=True)
    godot_dir = os.path.join(host, ".godot")
    shutil.copytree(os.path.join(godot_dir, "imported"), os.path.join(cache, "imported"))
    shutil.copyfile(os.path.join(godot_dir, "uid_cache.bin"), os.path.join(cache, "uid_cache.bin"))
    for rel in _host_imports(host):
        target = os.path.join(cache, "imports", rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(host, rel), target)
    with open(marker, "w", encoding="utf-8") as f:
        f.write("Import cache of .claude/skills/gxdk-check/check.py (--import-cache).\n")
    with open(os.path.join(cache, "key.txt"), "w", encoding="utf-8") as f:
        f.write(key + "\n")
    print(f"  Import cache {cache}: saved ({key[:12]})")


def check_godot(files, work_dir, godot, copy_uid, tests=None, jobs=1, import_cache=None,
                gpu=False):
    step(f"Import in a host project ({os.path.basename(godot)})")
    host = os.path.join(work_dir, "host")
    addon = os.path.join(host, *ADDON_PATH.split("/"))
    own = [f for f in files if not f.startswith(EXCLUDE) and not f.startswith(".")]
    for f in own:
        target = os.path.join(addon, f)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(ROOT, f), target)
    roots = [f"res://{ADDON_PATH}"]
    # The --gpu tests live in tests/gpu/ and use the bench's helpers: they need tests/ too.
    if gpu and tests is None:
        tests = False
    if tests is not None:
        # tests/ has a .gdignore inside the addon; in the host it goes to res://tests/ without it.
        for f in own:
            if f.startswith("tests/") and not f.endswith(".gdignore"):
                target = os.path.join(host, f)
                os.makedirs(os.path.dirname(target), exist_ok=True)
                shutil.copyfile(os.path.join(ROOT, f), target)
        roots.append("res://tests")
    with open(os.path.join(host, "project.godot"), "w", encoding="utf-8", newline="\n") as p:
        p.write(HOST_PROJECT)
    start = time.monotonic()
    cache_key = import_key(files, godot, tests) if import_cache else None
    restored = import_cache and restore_import_cache(import_cache, host, cache_key)
    log = run_import(host, godot)
    # A cold import gives false errors: a resource loaded before the UID of its dependency is
    # registered (today upstream's shaders/highlight_by_vertex.material, whose shader is found by
    # UID only). Then a second --import, with the UID cache full, gives the log that counts. When
    # the first one leaves no error and every imported file in place (with --import-cache, whose
    # uid_cache.bin is full from the start), the second would do nothing, so it is skipped (fork
    # issue #82).
    errors, missing = import_pending(host, log)
    if errors or missing:
        print(f"  The first --import left {errors} error lines and {len(missing)} files not "
              f"imported (log: {os.path.join(work_dir, 'godot_first_import.log')}): importing "
              "again")
        with open(os.path.join(work_dir, "godot_first_import.log"), "w", encoding="utf-8") as g:
            g.write(log)
        log = run_import(host, godot)
        errors, missing = import_pending(host, log)
        for path in missing[:10]:
            print(f"  FAIL: not imported: {path}")
        if missing:
            failures.append(f"{len(missing)} files not imported")
    else:
        print("  The first --import left nothing pending: no second one")
    if import_cache and not errors and not missing and not restored:
        save_import_cache(import_cache, host, cache_key)
    print(f"  Import: {time.monotonic() - start:.1f} s")

    # --import does not compile scripts nobody uses: load them all, with scenes and resources.
    with open(os.path.join(host, "load_all.gd"), "w", encoding="utf-8", newline="\n") as c:
        c.write(LOAD_ALL.replace("$ROOTS", ", ".join(f'"{r}"' for r in roots)))
    start = time.monotonic()
    r = subprocess.run([godot, "--headless", "--path", host, "--script", "res://load_all.gd"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace",
                       timeout=600)
    print(f"  load_all.gd: {time.monotonic() - start:.1f} s")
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
    if tests is not None and tests is not False:
        run_tests(host, work_dir, godot, tests, jobs)
    if gpu:
        run_gpu_tests(host, work_dir, godot)


def _result(output):
    final = [line.strip() for line in output.splitlines() if line.startswith(RESULT_PREFIXES)]
    return final[-1] if final else "no result"


def _run_scene(host, work_dir, godot, name):
    """Runs one scene test in its own Godot process and keeps its log. Returns (output, code,
    seconds). Safe to call from several threads: each test writes only its own log."""
    start = time.monotonic()
    try:
        # Simulated time: every frame advances 1/60 s however long it takes, so the results do
        # not depend on the machine's load (or on how many tests run at once) and the tests run
        # faster than real time.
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
    return output, code, seconds


def _report(label, output, code, seconds):
    """Prints a test's line (and its first script errors) and records it if it failed."""
    errors = [line.strip() for line in output.splitlines() if "SCRIPT ERROR" in line]
    result = _result(output)
    good = code == 0 and not errors and result.startswith("OK ")
    print(f"  {'OK  ' if good else 'FAIL'} {label}: {result} ({seconds:.1f} s)", flush=True)
    for line in errors[:5]:
        print(f"    {line}")
    if not good:
        failures.append(f"test {label}")


def run_tests(host, work_dir, godot, pattern, jobs=1):
    """Scene tests, then editor tests. With jobs > 1 (fork issue #82, KIT-46) the scene tests run
    up to `jobs` at once and the editor tests, one after another, take one of those places from
    the start, in a copy of the imported host (they change its project.godot and addons/)."""
    scenes = sorted(glob.glob(os.path.join(host, "tests", "test_*.tscn")))
    cfgs = sorted(glob.glob(os.path.join(host, "tests", "editor", "*", "plugin.cfg")))
    if pattern:
        scenes = [s for s in scenes if pattern in os.path.basename(s)]
        cfgs = [c for c in cfgs if pattern in os.path.basename(os.path.dirname(c))]
    names = [os.path.basename(s) for s in scenes]
    jobs = max(1, min(jobs, len(names) + (1 if cfgs else 0)))
    total = time.monotonic()
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        editor = None
        if cfgs and jobs > 1:
            editor_host = os.path.join(work_dir, "host_editor")
            shutil.copytree(host, editor_host)
            editor = pool.submit(_run_editor_tests, editor_host, work_dir, godot, cfgs)
        # Every test stays in its own Godot process (they share XRServer's trackers and other
        # global state). They only read the imported host and each writes its own log and its
        # own user:// files, so they do not clash. The lines come out in the order of the names
        # as soon as each one and those before it have finished, whatever order they end in.
        runs = [pool.submit(_run_scene, host, work_dir, godot, name) for name in names]
        step("Tests without a headset (tests/)")
        if not names:
            print("  No tests to run")
        for name, run in zip(names, runs):
            _report(name, *run.result())
        if names:
            print(f"  {len(names)} scene tests in {time.monotonic() - total:.0f} s ({jobs} "
                  f"{'job' if jobs == 1 else 'jobs'})")
            print(f"  Logs: {os.path.join(work_dir, '<scene>.tscn.log')}")
        if cfgs:
            results = editor.result() if editor else _run_editor_tests(host, work_dir, godot,
                                                                         cfgs)
            step("Tests in the headless editor (tests/editor/)")
            for name, output, code, seconds in results:
                _report(f"editor/{name}", output, code, seconds)
            print(f"  {len(cfgs)} editor tests, {sum(r[3] for r in results):.0f} s one after "
                  "another" + (", next to the scene tests" if editor else ""))
            print(f"  Logs: {os.path.join(work_dir, 'editor_<name>.log')}")


def run_gpu_tests(host, work_dir, godot):
    """Every tests/gpu/test_*.gd (a SceneTree script, run with -s) in a window (no --headless),
    on real time, once per renderer and driver of GPU_CONFIGS, one at a time, in a copy of the
    host with GPU_HOST_SETTINGS (fork issue #91). A test that freezes the main thread is killed
    by its own watchdog or, at the latest, by GPU_TIMEOUT."""
    step("Tests with a window and a GPU (tests/gpu/)")
    gpu_host = os.path.join(work_dir, "host_gpu")
    shutil.copytree(host, gpu_host)
    with open(os.path.join(gpu_host, "project.godot"), "a", encoding="utf-8", newline="\n") as p:
        p.write(GPU_HOST_SETTINGS)
    scenes = sorted(glob.glob(os.path.join(gpu_host, "tests", "gpu", "test_*.gd")))
    if not scenes:
        print("  No tests to run")
    for scene in scenes:
        name = os.path.basename(scene)
        for method, driver in GPU_CONFIGS:
            label = f"gpu/{name} ({method}, {driver})"
            start = time.monotonic()
            try:
                r = subprocess.run([godot, "--xr-mode", "off", "--rendering-method", method,
                                    "--rendering-driver", driver, "--resolution", "640x480",
                                    "--path", gpu_host, "-s", f"res://tests/gpu/{name}"],
                                   capture_output=True, text=True, encoding="utf-8",
                                   errors="replace", timeout=GPU_TIMEOUT)
                output, code = r.stdout + r.stderr, r.returncode
            except subprocess.TimeoutExpired as t:
                output, code = str(t.stdout or "") + " TIMEOUT", -1
            seconds = time.monotonic() - start
            with open(os.path.join(work_dir, f"gpu_{name}_{method}_{driver}.log"), "w",
                      encoding="utf-8") as g:
                g.write(output)
            _report(label, output, code, seconds)
    print(f"  Logs: {os.path.join(work_dir, 'gpu_<scene>_<method>_<driver>.log')}")


def _run_editor_tests(host, work_dir, godot, cfgs):
    """Every tests/editor/<name>/ is a test plugin: it is copied to addons/, enabled and the
    editor is opened headless; the plugin runs the test, prints OK or FAIL and closes it. One at
    a time: each changes the host's project.godot and addons/ and the editor's layout. Returns
    [(name, output, code, seconds)] and keeps each log."""
    project = os.path.join(host, "project.godot")
    with open(project, encoding="utf-8") as f:
        original = f.read()
    results = []
    for cfg in cfgs:
        name = os.path.basename(os.path.dirname(cfg))
        target = os.path.join(host, "addons", name)
        # Without the previous test's session the editor reopens no scenes: Godot 4.8 reopens them
        # after the plugin has already opened its own, which then leaves the tree.
        layout = os.path.join(host, ".godot", "editor", "editor_layout.cfg")
        if os.path.exists(layout):
            os.remove(layout)
        shutil.copytree(os.path.join(host, "tests", "editor", name), target, dirs_exist_ok=True)
        with open(project, "w", encoding="utf-8", newline="\n") as f:
            f.write(original.replace('plugin.cfg")',
                                     f'plugin.cfg", "res://addons/{name}/plugin.cfg")', 1))
        start = time.monotonic()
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
        seconds = time.monotonic() - start
        with open(os.path.join(work_dir, f"editor_{name}.log"), "w", encoding="utf-8") as g:
            g.write(output)
        results.append((name, output, code, seconds))
    return results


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
    parser.add_argument("--jobs", type=int, default=DEFAULT_JOBS, metavar="N",
                        help="scene tests that run at once, each in its own Godot process "
                             f"(default {DEFAULT_JOBS}: the CPUs, at most 4; 1 = one by one)")
    parser.add_argument("--import-cache", metavar="DIR",
                        help="keep the host's .godot/imported/ in DIR and reuse it while the "
                             "imported files and Godot do not change (CI)")
    parser.add_argument("--import-key", action="store_true",
                        help="print the import cache's key (with --tests if the run has it) and "
                             "exit")
    parser.add_argument("--gpu", action="store_true",
                        help="also run tests/gpu/ in a window, on the GPU, with each renderer and "
                             "driver (needs a desktop with a GPU; not in CI)")
    args = parser.parse_args()

    if args.import_key:
        godot = find_godot(args.godot)
        if not godot:
            sys.exit("ERROR: Godot not found; pass it with --godot or the GODOT variable.")
        print(import_key(repo_files(), godot, args.tests))
        return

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
            check_godot(files, work_dir, godot, args.copy_uid, args.tests, args.jobs,
                        args.import_cache, args.gpu)
        else:
            print("\nWARNING: Godot not found; pass it with --godot or the GODOT variable.")

    print("\n== Result: " + ("FAILURES: " + ", ".join(failures) if failures else "all OK"))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
