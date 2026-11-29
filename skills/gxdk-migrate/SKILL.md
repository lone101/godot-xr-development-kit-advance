---
name: gxdk-migrate
description: Move a game to the GXDK Advance kit from GodotVR's original Godot XR Development Kit, from XR Tools, or from the gxdk_cuerpo_xr body module (CuerpoJugadorXR, ManoColisionXR, PuntoAgarreXR, jugador_xr.tscn) — replacing the addon, renaming classes, properties, signals and nodes with the migration table, checking scenes with [editable path], and what changes in behaviour (patches P1-P15). Use it when updating or replacing addons/godot-xr-development-kit, when you see errors about classes or paths that no longer exist after updating the kit, or when removing addons/gxdk_cuerpo_xr.
---

# Migrating a game to GXDK Advance

Paths from the game's root: the kit is in `addons/godot-xr-development-kit/` (below, `<kit>`). Do
the migration **on a branch of the game**, never on `main`, and run its headless tests at the end
(skill `gxdk-no-headset`).

## From the original GXDK (GodotVR)

GXDK Advance is a fork: the `res://addons/godot-xr-development-kit/...` paths and the `GXDK*`
classes are the same. Replace the addon's folder and check what changes in behaviour:
`<kit>/DOC/changes/core-patches.md` (P1-P15). What is most noticeable:

- **P8:** the held object's finger poses are no longer written to
  `GXDKCollisionHand.finger_poses`. If the game read them from there, use
  `get_current_finger_poses()`. The hand's own poses are no longer lost on release.
- **P9:** the editor has a new dock, "GXDK Grab Pose". Nothing changes at runtime.
- **P4/P5:** new loading screen options in `GXDKStaging`. By default, everything stays the same.
- **P13/P14:** new editor warnings if the project does not use Jolt or a grabbable can't sleep.
- **P15:** a body with `_xr_custom_pickup_handler` that returns `false` now gets GXDK's static
  logic (climbing) also with a locomotion handler. If a game returned `false` expecting nothing to
  happen, return `true`.
- Upstream's defaults do not change (`collision_mask = 1` included). The recommended layers are in
  `GXDKPhysicsLayers` (skill `gxdk-player`).

If the game comes from **XR Tools**, there is no direct equivalence: look for leftover
`res://addons/godot-xr-tools...` paths and redo it with the nodes of
`<kit>/DOC/features/index.md`.

## From `gxdk_cuerpo_xr` (the game's body module)

The full rename table (classes, files, nodes, properties, methods, signals, gestures and bone
roles) is in `<kit>/DOC/body/game-migration.md`. Read it whole before starting. Summary of classes:

| Before | Now |
|---|---|
| `CuerpoJugadorXR` | `GXDKPlayerAvatar` |
| `ManoColisionXR` | `GXDKAvatarCollisionHand` |
| `ModificadorBrazosXR` · `ModificadorCuerpoXR` · `ModificadorMandoXR` | `GXDKArmsModifier3D` · `GXDKFullBodyModifier3D` · `GXDKControllerFingersModifier3D` |
| `AntebrazoColisionXR` · `PuntoAgarreXR` · `PerfilHuesosXR` · `IKDosHuesos` | `GXDKForearmCollision` · `GXDKShapeGrabPoint` · `GXDKBoneProfile` · `GXDKTwoBoneIK` |
| `res://addons/gxdk_cuerpo_xr/jugador_xr.tscn` | `res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn` |

Steps:

1. Replace `addons/godot-xr-development-kit/` with the kit (it already brings `body/`).
2. In every stage, replace the player scene with the kit's and the override nodes
   (`CuerpoJugadorXR` → `GXDKPlayerAvatar`, `AntebrazoIzquierdo`/`Derecho` →
   `LeftForearmCollision`/`RightForearmCollision`). Keep `[editable path="Player"]`.
3. Rename in the scripts following the table. Also look for **strings**: `has_method("...")`,
   `get(&"...")`, `call("...")` and the gesture names.
4. `hand_ratio = 0.27` if you want the same look as before (the kit uses 0.30 by default).
5. Calibration (`ConfigManager.medir_cuerpo()`) moves to `GXDKBodyCalibration`:
   `<kit>/DOC/body/calibration.md#differences-with-the-game`.
6. Delete `addons/gxdk_cuerpo_xr/` when nothing uses it. Look for its path in `.tscn`, `.tres` and
   `.gd` files.

## Usual mistakes

- **"Could not find type CuerpoJugadorXR" or a `.tscn` that does not open:** an old reference is
  left. Search for the name in the whole project, `.tscn` files included.
- **No arms after exporting:** `[editable path="Player"]` is missing in the stage.
- **Invalid UIDs after copying the addon:** open the project once in the editor so Godot rebuilds
  the cache. Do not edit UIDs by hand.
- **Skills not found after updating the kit:** the skills were renamed to English
  (`gxdk-agarre` → `gxdk-grab`…); recreate the junctions (`skills/README.md`).
