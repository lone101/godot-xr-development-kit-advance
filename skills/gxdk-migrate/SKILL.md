---
name: gxdk-migrate
description: Move a game to the GXDK Advance kit from GodotVR's original Godot XR Development Kit or from XR Tools — replacing the addon, checking scenes with [editable path], and what changes in behaviour (patches P1-P18). Use it when updating or replacing addons/godot-xr-development-kit, or when you see errors about classes or paths that no longer exist after updating the kit.
---

# Migrating a game to GXDK Advance

Paths from the game's root: the kit is in `addons/godot-xr-development-kit/` (below, `<kit>`). Do
the migration **on a branch of the game**, never on `main`, and run its headless tests at the end
(skill `gxdk-no-headset`).

## From the original GXDK (GodotVR)

GXDK Advance is a fork: the `res://addons/godot-xr-development-kit/...` paths and the `GXDK*`
classes are the same. Replace the addon's folder and check what changes in behaviour:
`<kit>/DOC/changes/core-patches.md` (P1-P19). What is most noticeable:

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
- **No arms after exporting:** `[editable path="Player"]` is missing in the stage.
- **Invalid UIDs after copying the addon:** open the project once in the editor so Godot rebuilds
  the cache. Do not edit UIDs by hand.
- **Skills not found after updating the kit:** the skills were renamed to English
  (`gxdk-agarre` → `gxdk-grab`…); recreate the junctions (`skills/README.md`).
