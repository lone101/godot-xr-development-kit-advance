# Overview and layers

> **When to read:** first session in the repository, or before deciding where a change goes.
> **Sources:** repository root (core); `body/` (body extension, KIT-03).

## What GXDK is

GXDK (Godot XR Development Kit) is the successor of *Godot XR Tools*, maintained by Bastiaan
Olij and Malcolm Nixon in `GodotVR/godot-xr-development-kit`. On top of Godot 4.6+ OpenXR it
provides:

- a **staging** flow (XR start-up, loading screen and background scene switching);
- a **room-scale player** (`CharacterBody3D`) with a physical body that follows the head;
- **physical hands** (`RigidBody3D`) that follow the controller or hand tracking and collide with
  the world;
- **grabbing** of rigid, static and animatable objects, with one or two hands, with grab points
  and finger poses;
- **snapping** objects into receivers, a **pointer** for 2D UI in 3D and **teleport**;
- debugging utilities (in-headset log, axes, vectors, bones) and a spectator camera.

It registers no autoloads: everything is used by composition (instancing prefabs, adding scripts
to nodes) or through the static functions of `GXDK`. Upstream's editor plugin only adds the
`GXDKSnapZone` gizmo; the fork adds the "GXDK Grab Pose" dock (P9) and a Jolt warning (P13).

## The four layers

```mermaid
flowchart TB
    J["4 · Consumer project<br/>(stages, weapons, game UI)"]
    E["3 · Body extension body/<br/>(GXDKAvatarCollisionHand, GXDKPlayerAvatar, IK, fingers, forearm)"]
    P["2 · Core patches<br/>(minimal changes inside GXDK)"]
    N["1 · Upstream GXDK core<br/>(GodotVR/main)"]
    J --> E --> N
    J --> N
    P -. modifies .-> N
```

| Layer | Where it lives today | Rule |
|---|---|---|
| 1 · Core | Root of this repository (copied to the game's `addons/gxdk_advance/`). | Updated from upstream. Not touched except with a documented patch. |
| 2 · Patches | Inside the core, listed in [core-patches.md](../changes/core-patches.md). | Minimal and generic. Nothing is sent upstream any more (KIT-20). |
| 3 · Extension | `body/` in this repository (KIT-03), and the fork's new classes (`components/handles/`, `debug/`, `effects/vignette/`…). | Inherits or composes GXDK classes. Nothing game-specific (no paths, models or hard-coded bone names). |
| 4 · Game | A project that uses the kit. | Uses layers 1 and 3. Whatever turns out generic is a candidate to move down a layer ([backlog](../roadmap/backlog.md)). |

Allowed dependencies: 4 → 3 → 1 and 4 → 1. Never 1 → 3 or 3 → 4.

## Why this way

A game that uses the kit should **not edit GXDK**, so it can keep updating it:
everything new was done by inheriting (`GXDKAvatarCollisionHand extends GXDKCollisionHand`,
`GXDKShapeGrabPoint extends GXDKGrabPoint`, `MyStaging extends GXDKStaging`) or composing nodes
(`GXDKPlayerAvatar`, `GXDKForearmCollision`). This fork keeps that principle. The difference is
that the extension and the patches now have their own repository and documentation.

## Core folder map

| Folder | Contents |
|---|---|
| `staging/` | `GXDKStaging`, `GXDKStartXR`, `GXDKStageBase`, loading screen, environments. |
| `prefabs/` | `gxdk_character_body_3d.tscn` (player), `gxdk_static_player_rig.tscn` (deprecated). |
| `player/components/` | `GXDKLocomotionHandler`, `GXDKPhysicalMovementHandler`. |
| `player/movement_providers/` | `GXDKMovementProvider` (base), `GXDKDirectMovement`, `GXDKRaycastBody`; the fork's `GXDKWalkMovement`. |
| `player/interaction_functions/` | `GXDKPickup`, `GXDKPointer`. |
| `player/teleport_function/` | `GXDKTeleport`. |
| `hands/` | `GXDKCollisionHand`, `GXDKHandModifier3D`, `GXDKHandAttachment`, `GXDKHandPose`, finger poses, humanoid glTF hands; the fork's `GXDKFingerPoseSolver` and `GXDKGrabSurface`. |
| `components/` | `GXDKGrabPoint`, `GXDKRigidBodyBehaviour`, snap (`GXDKSnapPoint`, `GXDKSnapZone`), 2D UI in 3D, frame-limited sub-viewport; the fork's `handles/`. |
| `effects/`, `ui/`, `shaders/`, `images/` | Fade, hold button, shaders and textures; the fork's comfort vignette. |
| `debug/`, `spectator/` | Log, axes, vectors, bone visualiser; spectator cameras; the fork's desktop simulator, free camera and physics monitor. |
| `editor/` | The fork's "GXDK Grab Pose" dock. |
| `misc/` | Linear PID and CI scripts (copyright headers, UIDs, gdlint against upstream); the fork's `GXDKPhysicsLayers`. |
| `tools/` | The fork's path migration tool for games (KIT-31, [installing and migrating](../changes/install-and-migration.md)). |
| `gxdk.gd` | Static class `GXDK` (utilities). |
| `plugin.gd`, `plugin.cfg` | Editor plugin (snap zone gizmo, grab pose dock, Jolt warning, "GXDK Hands" debugger tab). |

Upstream's core has about 9,000 lines of GDScript; the body extension, about 2,900.
