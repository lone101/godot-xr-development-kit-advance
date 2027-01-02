# DOC — main index

Documentation of **GXDK Advance**: how the kit works, what we have added or changed, and where
we are taking it. It is organised so that an AI loads only the context of its task.

## Areas

| Folder | What it holds | Load it when |
|---|---|---|
| [architecture/](architecture/index.md) | System layers, lifecycle (staging → stage), player rig, hands and interaction, physics and `GXDK` utilities. | You need to understand or change the GXDK core. |
| [features/](features/index.md) | Catalogue by capability: locomotion, grab and snap, handles, grab pose tool, UI and pointer, staging and loading, debugging, desktop simulator, and the showroom with every component wired. | You need to pick the right node and learn its API. |
| [body/](body/index.md) | The player body module (`body/`): IK arms, full body, fingers, shape grab and forearm collision. | Anything about "full arms instead of hands". |
| [testing/](testing/index.md) | Headless test bench (`tests/`), performance measurements (`tests/bench/`), the sample mannequin and asset licenses. | You need to check a change without a headset or add a test or a sample model. |
| [changes/](changes/index.md) | Where the code comes from, core patches, decisions and releases. | Before syncing with upstream or patching the core. |
| [roadmap/](roadmap/index.md) | Backlog, documentation conventions and the skills for games. | You plan new work or write documentation. |

## Minimal glossary

- **Core**: the GXDK code as it comes from upstream (the root of this repository).
- **Patch**: a change made inside the core. It has to be kept when merging upstream.
- **Extension**: code that inherits from GXDK classes or composes them without changing them
  (for example, the body extension in `body/`).
- **Consumer project**: a game that uses the kit, with it copied to
  `addons/gxdk_advance/`.
- **Decision KIT-n**: a decision of this fork, in [changes/decisions.md](changes/decisions.md).
- **Skill**: a procedure to change the kit, in `.claude/skills/` (listed in
  [CLAUDE.md](../CLAUDE.md#project-skills-claudeskills)). The ones in `skills/` are for using the
  kit from a game ([skills for games](roadmap/game-skills.md)).
- **Issue**: work is tracked in the fork's
  [GitHub issues](https://github.com/lone101/godot-xr-development-kit-advance/issues), never in
  GodotVR (KIT-20).

## Status

- 2026-11-28: first version. Documents GXDK up to `605459a` (GodotVR).
- 2026-11-28: merged `godotvr/main`; the fork's base is GodotVR `605459a`, up to date with the
  canonical repository.
- 2026-11-28: body extension in `body/` (KIT-03), with an English API (KIT-04).
- 2026-11-28: headless test bench in `tests/` (KIT-05), with a mannequin generated with Meshy;
  everything `OK` without a headset ([testing](testing/index.md)).
- 2026-11-28: desktop simulator `GXDKDesktopSimulator` in `debug/` (KIT-07)
  ([controls](features/desktop-simulator.md)).
- 2026-11-28: measured study of enabling the physics of grabbables by zones: not worth it with
  Jolt (KIT-09, [measurements](testing/physics-zones-measurements.md)).
- 2026-11-28: height and arm calibration (`GXDKBodyCalibration`, `GXDKBodyMeasurements`) in
  `body/` (KIT-11) ([calibration](body/calibration.md)).
- 2026-11-29: first release, `1.0.0-dev3-advance.1` ([releases](changes/releases.md)), and a PR to
  GodotVR with P1, P2 and P6 ([#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136)).
- 2026-11-29: nothing else goes to GodotVR (KIT-20); fork issues #1-#10 fixed (patches P10-P15,
  `GXDKPhysicsMonitor`, `GXDKComfortVignette`, lever turn and press on handles).
- 2026-11-29: the whole repository is in English, with English file names (KIT-21).
- 2026-11-29: release `1.0.0-dev3-advance.3`: held action, cues, fingertip touch and press
  buttons, hand focus, patches P16-P18 ([releases](changes/releases.md)).
- 2026-11-30: release `1.0.0-dev3-advance.4`: skill frontmatter checked as YAML, hand `.import`
  files in Godot 4.7.2's format (KIT-22).
- 2026-12-01: release `1.0.0-dev3-advance.5`: desktop simulator fixes for games (#42-#45) and
  patch P19, `load_scene()` without staging (#46).
- 2026-12-01: release `1.0.0-dev3-advance.6`: game functions in the hand focus, simulator
  action aliases, named cues and `GXDKHandZone` (#47-#50, #52).
- 2026-12-02: the plugin's own identity (KIT-29, patch P28): `plugin.cfg` says "GXDK Advance" with
  the release's version and the kit installs in `addons/gxdk_advance/` (it was upstream's
  `addons/godot-xr-development-kit/`); games unzip the release into their root and commit it
  (KIT-30). First release with the new folder: `1.0.0-dev3-advance.7`. A tool in `tools/` moves a
  game's paths, from the command line or Project > Tools (KIT-31, P29,
  [installing and migrating](changes/install-and-migration.md)).
- 2026-12-02: release `1.0.0-dev3-advance.7`, the first full release (KIT-32): issues #11, #15,
  #16, #21, #23-#37, #51 and #53-#58, patches P20-P31 and the fixes of a whole-kit
  code review ([releases](changes/releases.md)).
- 2026-12-02: release candidate `1.0.0-RC1-advance.8` (KIT-33): patch P32 (#61) and the skills brought up
  to date.
- 2026-12-08: release candidate `1.0.0-RC3-advance.8` (KIT-33): patch P33 (#65) and the grab pose tool's
  edit mode, handles and user manual (#64, KIT-35) ([releases](changes/releases.md)).
- 2026-12-08: release candidate `1.0.0-RC4-advance.8` (KIT-33): the finger pose tool and hand profiles
  (#67, #68, P34, P35, KIT-36, KIT-37) and no hand shear with lengthened arms (#69, KIT-38)
  ([releases](changes/releases.md)).
- 2026-12-11: release candidate `1.0.0-RC5-advance.8` (KIT-33): the finger pose tool's phalanx
  handles and Focus view (#71, #72, KIT-39), the hand's skin weights computed again
  (`GXDKHandSkin`, #73, KIT-40) and the GXDK hands hidden in the editor with arms or a body (#74)
  ([releases](changes/releases.md)).
- 2026-12-12: release candidate `1.0.0-RC6-advance.8` (KIT-33): one player representation at a
  time, GXDK hands, IK arms or full body (#75, P36, KIT-41), and arm and full-body IK without
  elbow flips or sliding feet (#76, KIT-42) ([releases](changes/releases.md)).
- 2026-12-12: release candidate `1.0.0-RC7-advance.8` (KIT-33): **Godot 4.8** (KIT-43): the kit
  re-saved by 4.8 without editor state (P37, P38), the desktop simulator answers the camera's
  projections, the teleport's ray stays a rotation (P39), allocation-free physics queries and
  `GXDKItemDefinition.scene_path`; menus and lasers always on top (P40, #79), a freed hand leaves
  no exception behind (P41, #77) and no orphaned avatar model after a script reload (#78)
  ([releases](changes/releases.md)).
- 2026-12-13: release candidate `1.0.0-RC8-advance.8` (KIT-33): the optimizations after the move to 4.8
  (#81-#90, P42-P48, KIT-45 to KIT-53): allocation-free physics queries, hand bone tables, body
  caches, the arm stretch in the bones' skin scale, idle components, panels rendered on change,
  sub-threaded stage loading, editor and debug tool fixes, and a faster test bench
  ([releases](changes/releases.md)).
- 2026-12-13: release candidate `1.0.0-RC9-advance.8` (KIT-33): stages load on one thread again,
  because RC8's sub-threaded load hung with a GPU on Godot 4.8 (#91, P47, KIT-54); it is now
  `GXDKStaging.load_with_sub_threads`, off, and `check.py --gpu` checks a stage load in a window
  ([releases](changes/releases.md)).
- 2026-12-14: release candidate `1.0.0-RC10-advance.8` (KIT-33): the head in a wall can push the player back,
  or fade to black or to the real world with an arrow to where to move (#92, P49, KIT-55)
  ([releases](changes/releases.md)).
- 2026-12-19: release candidate `1.0.0-RC11-advance.8` (KIT-33): a player rolled or upside down in
  zero g keeps its IK arms, inventory view and fade message upright for itself (#94, P50,
  KIT-56), and a snap zone can keep a grabbed piece until the hand pulls it free, for welded
  panels and nailed planks (#95, P51, KIT-57) ([releases](changes/releases.md)).
- 2026-12-19: release candidate `1.0.0-RC12-advance.8` (KIT-33): a snap zone can require both
  hands to pull a big piece free, and tells a lone hand so (#96, P52, KIT-58)
  ([releases](changes/releases.md)).
- 2026-12-24: release candidate `1.0.0-RC13-advance.8` (KIT-33): the player rests on the floor at
  every physics rate, so the eyes are about 16 cm higher at 72 Hz (#97, P53); seats and spots
  (`GXDKSeatAnchor`, #98), holding the body still (#99), the teleport following
  `locomotion_enabled` (#100), the mantle's handhold (#101), `GXDKHandZone.min_speed` (#102), the
  desktop simulator decided before it turns on (#103) and a single head tracker warning without
  XR (#104) ([releases](changes/releases.md)).
- 2026-12-24: release candidate `1.0.0-RC14-advance.8` (KIT-33): the hands' size of the full body
  and the IK arms (`body_hand_scale`, `arms_hand_scale`, #70), uniform about the palm, and a 3D
  inventory view with the items in miniature (`GXDKInventoryView3D`, #62)
  ([releases](changes/releases.md)).
- 2026-12-24: release candidate `1.0.0-RC15-advance.8` (KIT-33): each final pose of the "GXDK
  Finger Poses" dock owns its five fingers, set apart per controller state
  (`GXDKHandProfile.state_poses`, #105); applying into an existing profile file keeps its other
  poses and a backup (#106); an avatar that lost its model builds it again and the dock never
  falls back to the GXDK hands (#107); a parent of the avatar proposes it (#108)
  ([releases](changes/releases.md)).
- 2026-12-25: release candidate `1.0.0-RC16-advance.8` (KIT-33): `GXDKEffectFade` covers the
  view wherever its node is (P61, #111), an explicit `GXDKDesktopSimulator.activate()` stays in a
  scene that keeps it off (#109), and the finger pose dock shows each finger's source next to its
  sliders (#110) ([releases](changes/releases.md)).
- 2026-12-28: release candidate `1.0.0-RC17-advance.8` (KIT-33): `GXDKPickup.late_grab_time`
  grabs what the hand gets to just after closing (P62, #112), a held body that leaves the physics
  space is dropped (P63, #113) and `Engine.time_scale = 0` leaves nothing in NaN (P64, #114)
  ([releases](changes/releases.md)).
- 2026-12-29: release candidate `1.0.0-RC18-advance.8` (KIT-33): `GXDKFocusPause` tells the game
  that the system menu opened or the headset came off, hides the hands and can pause the tree
  (KIT-60, #116), and `GXDKStaging.is_loading()` (P65) ([releases](changes/releases.md)).
- 2027-01-02: release candidate `1.0.0-RC19-advance.8` (KIT-33): the hand stays on its grab point
  while it holds something, whatever gap it had from the controller when grabbing, and the object
  eases into the hand in 0.1 s (P66, #117) ([releases](changes/releases.md)).
