---
name: gxdk-migrate
description: Move a game to the GXDK Advance kit from GodotVR's original Godot XR Development Kit, from an earlier GXDK Advance in addons/godot-xr-development-kit or from XR Tools — replacing the addon with the release zip in addons/gxdk_advance, rewriting the game's res:// paths, checking scenes with [editable path], and what changes in behaviour (patches P1-P28). Use it when installing, updating or replacing the kit, or when you see errors about classes or paths that no longer exist after updating it.
---

# Migrating a game to GXDK Advance

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`). Do
the migration **on a branch of the game**, never on `main`, and run its headless tests at the end
(skill `gxdk-no-headset`).

## Installing or updating the kit

The kit is a copy committed with the game (KIT-30): the release zip
(`gxdk-advance-<tag>.zip`, from the fork's GitHub releases) unzipped into the game's root creates
`addons/gxdk_advance/`. The version shows in Project Settings > Plugins ("GXDK Advance") and in
the zip's name. To update, on a branch: delete `addons/gxdk_advance/`, unzip the new release,
review the diff and check what changed in `<kit>/DOC/changes/releases.md`.

```powershell
Remove-Item -Recurse -Force addons/gxdk_advance -ErrorAction SilentlyContinue
Expand-Archive "$env:USERPROFILE\Downloads\gxdk-advance-<tag>.zip" -DestinationPath .
```

If the game has the kit as a git submodule instead (the alternative), check out the new tag in
`addons/gxdk_advance` and commit the submodule.

## From `addons/godot-xr-development-kit/` (the original GXDK, or GXDK Advance up to advance.6)

Since `1.0.0-dev3-advance.7` the kit installs in `addons/gxdk_advance/` (KIT-29), not in
upstream's `addons/godot-xr-development-kit/`. With the **editor closed**:

1. Delete `addons/godot-xr-development-kit/` (or `git submodule deinit` and `git rm` it if it was a
   submodule) and unzip the new release, which creates `addons/gxdk_advance/`.
2. Replace `res://addons/godot-xr-development-kit/` with `res://addons/gxdk_advance/` in the
   game's own files (scenes, resources, scripts, `project.godot` with its autoloads and
   `editor_plugins/enabled`), from the game's root:

   ```powershell
   $old = 'res://addons/godot-xr-development-kit/'; $new = 'res://addons/gxdk_advance/'
   Get-ChildItem -Recurse -File -Include *.tscn,*.tres,*.gd,*.cfg,*.godot |
     Where-Object { $_.FullName -notmatch '[\\/](\.godot|addons)[\\/]' } |
     ForEach-Object {
       $text = [IO.File]::ReadAllText($_.FullName)
       if ($text.Contains($old)) { [IO.File]::WriteAllText($_.FullName, $text.Replace($old, $new)); $_.FullName }
     }
   ```

   It writes UTF-8 without a BOM and keeps the line endings. Also look for the bare
   `addons/godot-xr-development-kit` in the game's tools, export presets and `.gitignore`, and
   update the game's skill junctions (`<kit>/skills/README.md`).
3. Delete the game's `.godot/` folder (the import cache, with the old paths) and reopen the editor:
   it re-imports, rebuilds the UID cache and lists "GXDK Advance" in Project Settings > Plugins.
   Enable it if it is off, restart the editor and run the game's headless tests.

`ext_resource`s that carry a `uid=` already find the kit's files by UID; rewriting the path keeps
the text path from warning. The `GXDK*` classes and their API are the same as upstream's.

## What changes in behaviour against the original GXDK

`<kit>/DOC/changes/core-patches.md` (P1-P28). What is most noticeable:

- **P8:** the held object's finger poses are no longer written to
  `GXDKCollisionHand.finger_poses`. If the game read them from there, use
  `get_current_finger_poses()`. The hand's own poses are no longer lost on release.
- **P9:** the editor has a new dock, "GXDK Grab Pose". Nothing changes at runtime.
- **P4/P5:** new loading screen options in `GXDKStaging`. By default, everything stays the same.
- **P13/P14:** new editor warnings if the project does not use Jolt or a grabbable can't sleep.
- **P15:** a body with `_xr_custom_pickup_handler` that returns `false` now gets GXDK's static
  logic (climbing) also with a locomotion handler. If a game returned `false` expecting nothing to
  happen, return `true`.
- **P16:** a plain `Node` under the `XROrigin3D` no longer breaks `GXDKPickup`. Nothing to change.
- **P17:** a disabled `GXDKTeleport` ignores its button, so it no longer starts by itself when
  enabled again.
- **P18:** new `GXDKPickup.get_closest_body()` (what the hand would grab now). Nothing to change.
- **P19:** without a `GXDKStaging`, `load_scene()`, `reset_scene()` and `exit_to_main_menu()` change
  scene by themselves. Remove `if request_load_scene.get_connections().is_empty():
  get_tree().change_scene_to_file(...)` workarounds; `is_staged()` tells whether a staging runs.
- **P21:** `GXDKSnapZone` now finds the body's `GXDKSnapPoint` children (before, none was ever
  found, so bodies snapped by their contact point and `require_snap_point_group` refused every
  body). A body with a snap point now snaps by it: check the offset of those snap points. New
  options `initial_body`, `recapture_delay` and `show_preview`, off by default.
- **P22:** `GXDKTeleport` refuses surfaces and areas in the group `gxdk_no_teleport` (empty unless
  the game uses it) and goes to `GXDKTeleportSpot`s near the aimed point. New `aim_mode`,
  `spots_only`, `allow_group`, `forbid_mask`, `get_last_spot()`; `teleport_done` keeps no
  arguments. Nothing to change otherwise.
- Upstream's defaults do not change (`collision_mask = 1` included). The recommended layers are in
  `GXDKPhysicsLayers` (skill `gxdk-player`).

If the game comes from **XR Tools**, there is no direct equivalence: look for leftover
`res://addons/godot-xr-tools...` paths and redo it with the nodes of
`<kit>/DOC/features/index.md`.

## Usual mistakes

- **"Could not find type ..." or a `.tscn` that does not open:** an old reference is left. Search for the name in the whole project, `.tscn` files included.
- **`res://addons/godot-xr-development-kit/...` not found after moving to advance.7:** a file of
  the game kept the old folder. Run step 2 again, also on the file types it skips.
- **No arms after exporting:** `[editable path="Player"]` is missing in the stage.
- **Invalid UIDs after copying the addon:** open the project once in the editor so Godot rebuilds
  the cache. Do not edit UIDs by hand.
- **Skills not found after updating the kit:** the skills were renamed to English
  (`gxdk-agarre` → `gxdk-grab`…); recreate the junctions (`skills/README.md`).
