---
name: gxdk-check
description: Check a change in GXDK Advance before calling the task done or committing — MIT headers, LF line endings, gdlint against upstream, and actually loading the kit in Godot 4 inside a temporary host project (parse errors, broken resources, missing .uid files), plus the headless test bench and the tests with a window and a GPU (--gpu). Use it after touching any .gd, .tscn, .tres or resource of the kit, when creating new scripts (to generate their .uid), after merging upstream, or when the "Static checks" or "Test bench" CI fails.
---

# Checking the kit

This repository **is not a Godot project**: it is the content of
`addons/gxdk_advance/`. Loading it needs a host project, and the script sets one up in
a temporary folder, without touching the repository or any game.

## Running it

```powershell
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check"
```

| Option | What for |
|---|---|
| `--output DIR` | Work folder. It is emptied at the start only if `check.py` made it (it leaves a `.gxdk_check_output` marker in it); a folder without the marker must be new or empty, or it stops with an error and deletes nothing. Use the scratchpad, never the repository. |
| `--copy-uid` | Copies to the repository the `.uid` files Godot generates for **new** scripts and resources. |
| `--no-godot` | Only headers, LF and gdlint (seconds instead of ~1 min). |
| `--tests [PATTERN]` | Also runs the headless [test bench](../../../DOC/testing/test-bench.md) (`tests/test_*.tscn`, or those containing `PATTERN`), on simulated time. About 3-4 min with all of them and 4 jobs, 6 one by one (16 min in real time before KIT-45). |
| `--jobs N` | Scene tests that run at once, each in its own Godot process (KIT-46). Default: the CPUs, at most 4. `--jobs 1` runs them one by one, as before fork issue #82. The output is in the same order either way. |
| `--import-cache DIR` | Keeps the host's `.godot/imported/` in `DIR` after a clean import and reuses it while Godot, the host's settings and the imported files (and their `.import`) do not change; any change imports from scratch. For CI; locally the import takes seconds. `--import-key` prints the key and exits. |
| `--gpu` | Also runs `tests/gpu/` **in a window, on the GPU**, with Forward+ and Mobile on Vulkan (and D3D12 on Windows), texture streaming on and the shader caches off (fork issue #91, KIT-54). Needs a desktop with a GPU, so CI does not run it: run it before a release and after touching how the kit loads, instances or renders a stage. About 40 s; it opens windows one at a time. |
| `--godot PATH` | Godot's console executable. By default it looks at `GODOT` and `C:/GODOT/Godot_v4*/*_console.exe` (4.8 today: the newest folder sorts first). |

What it does, in order:
1. **Headers:** runs `misc/workflow_scripts/copyright_headers.py` on a copy and reports the `.gd`
   files whose header would change. They are fixed by running that same script on the
   repository's file.
2. **LF:** `.gitattributes` requires LF in `.gd`, `.tscn`, `.tres`, `.uid`… A CRLF breaks GDScript
   (`reload failed (43)`).
3. **gdlint** on what changed against `origin/main`, like CI: with
   `misc/workflow_scripts/gdlint_changed.py`, which only fails if a file has more warnings than in
   `godotvr/main` (inherited ones do not count, P10). If it is not installed:
   `python -m pip install --user "gdtoolkit==4.*"` (ask before installing).
4. **Godot:** copies the kit to `<output>/host/addons/gxdk_advance/` with the plugin
   enabled and OpenXR off. It runs `--import`, and a second one only if the first left error
   lines (a cold import can give false UID errors while the cache fills) or an imported file
   missing; the output says which, and how long the import took. Then `load_all.gd` loads every
   `.gd`, `.tscn`, `.tres`, `.material` and `.gdshader` (skipping folders with `.gdignore`). The
   full log stays in `<output>/godot_import.log`.
5. **Tests** (with `--tests`): copies `tests/` to the host's `res://tests/` (without its
   `.gdignore`, KIT-05) and runs each scene with `--headless --xr-mode off --fixed-fps 60`:
   **simulated time** (KIT-45), every frame advances 1/60 s with one physics step however long it
   takes, so the results do not depend on the machine's load. A test waits frames
   (`Bench.physics_frames()`, `Bench.seconds_to_frames()`), never the wall clock
   ([simulated time](../../../DOC/testing/test-bench.md#simulated-time)). A test fails if it does
   not exit with 0, does not print `OK <name>` or there is a `SCRIPT ERROR`; each one's log stays in
   `<output>/<scene>.tscn.log` and its line shows how long it took, with the total at the end.
   Up to `--jobs` scenes run at once, each in its own process; the lines come out in name order. The single `WARNING: GXDK: no head tracker and XR is not running`
   line is normal without a headset (P60). Then each `tests/editor/<name>/` (a test plugin) is enabled in the host and
   the editor is opened headless, one at a time; the plugin prints `OK` or `FAIL` and closes it (log in
   `<output>/editor_<name>.log`, see [editor tests](../../../DOC/testing/test-bench.md#editor-tests)).

6. **GPU tests** (with `--gpu`): copies the imported host to `<output>/host_gpu/` with texture
   streaming on and the shader and pipeline caches off, and runs each `tests/gpu/test_*.gd` (a
   `SceneTree` script, `-s`) in a window, once per renderer and driver. A watchdog thread in the
   test prints `FAIL` if the main thread freezes or the load does not finish; logs in
   `<output>/gpu_<test>_<method>_<driver>.log`
   ([tests with a window and a GPU](../../../DOC/testing/test-bench.md#tests-with-a-window-and-a-gpu)).

Output `== Result: all OK` → code 0. Any `FAIL` → code 1.

In GitHub Actions, the **Test bench** workflow (`.github/workflows/test_bench.yml`, KIT-27)
runs `check.py --tests` with Godot 4.8 on Linux on every push to `main` and pull request that
touches code, with `--import-cache` on a folder kept by `actions/cache` (run it by hand with
`cold_import` to import from scratch). When it fails, its "Logs of the failing tests" step and the `test-bench-logs`
artifact have each failing test's log (`gh run view <id> --log-failed`).

## Reading the failures

- `SCRIPT ERROR: Parse Error` and `invalid script <path>`: a syntax or type error. Fix it and run
  it again.
- `MISSING UID: x.gd.uid`: the script is new. Run again with `--copy-uid` and version the `.uid`
  next to the script. **Never invent a UID by hand.**
- `invalid UID … using text path instead`: a reference with a UID that no longer exists. Fix the
  `ext_resource`'s `uid=` with the one in its `.uid` or `.import`.
- `res://addons/godot-xr-tools2/...` or another old path: a leftover of XR Tools 2. Repair it in
  the resource.

## What it does not cover

- **Behaviour.** Loading everything does not prove it works. For that, `--tests` (what the test
  bench covers), a test scene in the host (see
  [gxdk-new-component](../gxdk-new-component/SKILL.md#testing-it)) or a game.
- **A game.** Testing the fork inside a game means replacing its
  `addons/gxdk_advance/`. Do it only if the user asks, on a branch or worktree of the
  game, and never on its `main`.
- **The GPU, without `--gpu`.** Headless nothing compiles shaders or uploads textures: a load or
  render problem that needs the GPU passes `--tests` (fork issue #91).
- **VR.** What can only be seen with the headset stays pending: say so in the summary and in the
  documentation.

## When done

Say which steps passed and which could not run (for example, gdlint not installed). Do not say
"checked" if only `--no-godot` passed.
