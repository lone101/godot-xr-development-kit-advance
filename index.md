# Godot XR Development Kit Advance — repository index

Personal fork of **Godot XR Development Kit (GXDK)**, evolved for intensive use with the needs
that come up in the projects that use it (Meta Quest 3 first).

All the fork's own documentation is in [DOC/](DOC/index.md). `README.md` is the original
project's, with a "GXDK Advance" section on top (KIT-16), kept almost intact to ease upstream
merges.

## What context do you need? (mandatory question for the AI)

> Load **only** the folder that matches the task; each `index.md` says which file to read.
> Do not read the whole documentation at once.

| If the task is… | Start with |
|---|---|
| Understanding how GXDK is built (staging, rig, hands, physics) | [DOC/architecture](DOC/architecture/index.md) |
| Knowing which node or class to use for a capability | [DOC/features](DOC/features/index.md) |
| IK arms, full body, avatar fingers, forearm collision | [DOC/body](DOC/body/index.md) |
| Testing without a headset, the `tests/` bench, sample models and licenses | [DOC/testing](DOC/testing/index.md) |
| What changed against the original GXDK and why; releases | [DOC/changes](DOC/changes/index.md) |
| What we want to evolve, the backlog, how to document | [DOC/roadmap](DOC/roadmap/index.md) |
| **Changing** the kit (patch, new component, sync, check) | The skills in [CLAUDE.md](CLAUDE.md#project-skills-claudeskills), in `.claude/skills/` |
| **Using** the kit from a game with Claude Code (`gxdk-*` skills to import in the game) | [skills/README.md](skills/README.md) and [skills for games](DOC/roadmap/game-skills.md) |

## Quick status

- Fork base: `GodotVR/godot-xr-development-kit@605459a` (the canonical repository), up to date
  with its `main` since 2026-11-28. It started from `BastiaanOlij/godot-xr-development-kit@751d0d4`
  (see [origin](DOC/changes/origin-and-remotes.md)).
- Target Godot: **4.8** since `1.0.0-RC7-advance.8` (KIT-43; upstream says 4.6+); tested with
  4.8 and the Mobile renderer.
- Releases: `1.0.0-dev3-advance.N` pre-releases on GitHub ([releases](DOC/changes/releases.md)).
- Install folder in a game: `addons/gxdk_advance/` since `advance.7` (KIT-29, patch P28; up to
  `advance.6`, upstream's `addons/godot-xr-development-kit/`), from the release zip unzipped into
  the game and committed (KIT-30). `plugin.cfg` says "GXDK Advance" and the release's version.
- Body extension in `body/` since 2026-11-28 (English API, KIT-03 and KIT-04), tested without a
  headset with a sample mannequin in the `tests/` bench (KIT-05); the headset is still pending.
- Full body (2026-11-28): the head is hidden by splitting its mesh, without scaling the bone,
  and keeps its shadow with `cast_shadows` (KIT-13); seated or automatic posture from the
  calibrated height (KIT-14). Pending on the Quest: shadow artefacts.
- Loading screen configurable from `GXDKStaging` (logo, texts, always shown): patches P4 and P5.
- Desktop simulator to play without a headset (`debug/gxdk_desktop_simulator.gd`, KIT-07): head
  and controllers driven by keyboard and mouse, free camera and screenshots.
- Two-stick walking (`GXDKWalkMovement`, KIT-08) and a comfort vignette that needs no wiring
  (`GXDKComfortVignette`).
- Handles, knobs and pulls (`GXDKHandle` + `GXDKHandleJoint`, KIT-10): doors, drawers, levers and
  knobs moved by the hand within their limits, never making the player climb unless
  `climb_when_locked` (P15); lever turn and toggle with the trigger.
- Physics by zones for grabbables: studied and discarded with Jolt (KIT-09); grabbables must be
  able to sleep. The editor warns when the project is not on Jolt (P13) or a grabbable can't
  sleep (P14), and `GXDKPhysicsMonitor` counts awake bodies in the debugger.
- Core patches P1-P15 ([list](DOC/changes/core-patches.md)); P1, P2 and P6 are in the PR
  GodotVR#136, nothing else is sent upstream (KIT-20).
- Grab pose tool in the editor (KIT-17, patch P9): "GXDK Grab Pose" dock that places the palm with
  one click and closes the fingers on the object (`GXDKFingerPoseSolver`), stored in the
  `GXDKGrabPoint`. Since #64 (KIT-35) an edit mode with Apply and Reset, the solver on the visible
  mesh, handles for the pick point and the fingers, and a
  [user manual](DOC/features/grab-pose-manual.md). Tested headless and with real mouse events;
  pending: the pose on the Quest.
- Finger pose tool in the editor (KIT-36, patch P34, fork issue #67): "GXDK Finger Poses" dock
  that shows a hand model's controller finger poses with the game's code and saves them, with the
  roll of each phalanx (twisted avatar thumbs), in a `GXDKHandProfile`
  ([user manual](DOC/features/finger-pose-manual.md)). Since #68 (KIT-37, patch P35) the thumb's
  twist in the poses, a copy from rest for thumbs that fold into a hook, and an optional thumb up.
  Since #72 (KIT-39) a handle per phalanx and per phalanx roll, and "Focus view". Since #73
  (KIT-40) the hand's skin weights can be computed again from the finger bones (`GXDKHandSkin`);
  pending: a model with separate fingers.
  Tested headless; pending: the mouse and the Quest.
- One representation of the player (KIT-41, patch P36, fork issue #75): `GXDKPlayerAvatar.mode`
  chooses the GXDK hands, the IK arms or the full body and the hands hide by themselves, in the
  editor and in game. Tested headless; pending: the Quest.
- IK arms and full body without jumps (KIT-42, fork issue #76): the elbow points from where the
  hand is, the shoulder follows the reach, soft full reach, no forearm twist jumps; in full body
  the hips go down for the feet and the knees point over them. Tested headless; pending: the
  Quest and the chest following the hands.
- Skills for games (KIT-18): six `gxdk-*` skills in `skills/`, imported into the game's
  `.claude/skills/` with a junction or a copy.
- Last review of this documentation: 2026-11-29.
