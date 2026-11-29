# DOC — main index

Documentation of **GXDK Advance**: how the kit works, what we have added or changed, and where
we are taking it. It is organised so that an AI loads only the context of its task.

## Areas

| Folder | What it holds | Load it when |
|---|---|---|
| [architecture/](architecture/index.md) | System layers, lifecycle (staging → stage), player rig, hands and interaction, physics and `GXDK` utilities. | You need to understand or change the GXDK core. |
| [features/](features/index.md) | Catalogue by capability: locomotion, grab and snap, handles, grab pose tool, UI and pointer, staging and loading, debugging, desktop simulator. | You need to pick the right node and learn its API. |
| [body/](body/index.md) | The player body module (`body/`): IK arms, full body, fingers, shape grab and forearm collision. | Anything about "full arms instead of hands". |
| [testing/](testing/index.md) | Headless test bench (`tests/`), performance measurements (`tests/bench/`), the sample mannequin and asset licenses. | You need to check a change without a headset or add a test or a sample model. |
| [changes/](changes/index.md) | Where the code comes from, core patches, extensions of the consumer project, decisions and releases. | Before syncing with upstream or patching the core. |
| [roadmap/](roadmap/index.md) | Backlog, documentation conventions and the skills for games. | You plan new work or write documentation. |

## Minimal glossary

- **Core**: the GXDK code as it comes from upstream (the root of this repository).
- **Patch**: a change made inside the core. It has to be kept when merging upstream.
- **Extension**: code that inherits from GXDK classes or composes them without changing them
  (for example, the body extension in `body/`).
- **Consumer project**: a game that uses the kit. Today, *the game*, in
  `C:\GODOT\Projects\the-game`. There GXDK is copied to
  `addons/godot-xr-development-kit/` and the extension to `addons/gxdk_cuerpo_xr/`.
- **Decision DEC-n**: an entry of the consumer project's decision log (`Doc/decisiones.md` in
  the game), summarised in [changes/decisions.md](changes/decisions.md).
- **Decision KIT-n**: a decision of this fork, on the same page.
- **Skill**: a procedure to change the kit, in `.claude/skills/` (listed in
  [CLAUDE.md](../CLAUDE.md#project-skills-claudeskills)). The ones in `skills/` are for using the
  kit from a game ([skills for games](roadmap/game-skills.md)).
- **Issue**: work is tracked in the fork's
  [GitHub issues](https://github.com/lone101/godot-xr-development-kit-advance/issues), never in
  GodotVR (KIT-20).

## Status

- 2026-11-28: first version. Documents GXDK up to `605459a` (GodotVR) and the body extension as
  it was in the consumer project.
- 2026-11-28: merged `godotvr/main`; the fork's base is GodotVR `605459a`, up to date with the
  canonical repository.
- 2026-11-28: body extension brought to `body/` (KIT-03), with an English API (KIT-04). The game
  still has its own copy; how to switch to the kit's, in [game migration](body/game-migration.md).
- 2026-11-28: headless test bench in `tests/` (KIT-05), with a mannequin generated with Meshy;
  everything `OK` without a headset ([testing](testing/index.md)).
- 2026-11-28: desktop simulator `GXDKDesktopSimulator` in `debug/` (KIT-07), from the game's
  `ModoSinCasco` ([controls](features/desktop-simulator.md)).
- 2026-11-28: measured study of enabling the physics of grabbables by zones: not worth it with
  Jolt (KIT-09, [measurements](testing/physics-zones-measurements.md)).
- 2026-11-28: height and arm calibration (`GXDKBodyCalibration`, `GXDKBodyMeasurements`) in
  `body/` (KIT-11), from the game's `ConfigManager.medir_cuerpo()`
  ([calibration](body/calibration.md)).
- 2026-11-29: first release, `1.0.0-dev3-advance.1` ([releases](changes/releases.md)), and a PR to
  GodotVR with P1, P2 and P6 ([#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136)).
- 2026-11-29: nothing else goes to GodotVR (KIT-20); fork issues #1-#10 fixed (patches P10-P15,
  `GXDKPhysicsMonitor`, `GXDKComfortVignette`, lever turn and press on handles).
- 2026-11-29: the whole repository is in English, with English file names (KIT-21).
