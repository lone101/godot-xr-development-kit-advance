# Skills for games (`skills/`)

> **When to read:** you are going to import the kit's Claude Code skills into a game, or create or
> maintain a skill in `skills/` after changing an API.
> **Sources:** `skills/README.md`, `skills/*/SKILL.md`, `.claude/skills/gxdk-docs/check_docs.py`;
> KIT-18, KIT-30. Reviewed on 2026-12-02.

## What they are and how they differ

| Folder | For whom | What for |
|---|---|---|
| `skills/` | Claude Code sessions in a **game** that uses the kit | **Using** the kit: setting up the player, grabbables, avatar, locomotion, testing without a headset, migrating. |
| `.claude/skills/` | Sessions in **this repository** | **Changing** the kit: patches, components, upstream, checking, documenting ([CLAUDE.md](../../CLAUDE.md)). |

`skills/` goes inside the addon, so in a game it ends up in
`addons/gxdk_advance/skills/` (since `1.0.0-dev3-advance.7`, KIT-29; before, in
`addons/godot-xr-development-kit/skills/`). The game gets it with the kit: the release zip
unzipped into its root and committed (KIT-30). It has a `.gdignore`, so Godot does not import it and
it does not show in the editor's file system.

## The skills

| Skill | Covers |
|---|---|
| `gxdk-player` | `GXDKStaging`, `GXDKStageBase`, `load_scene` (also without staging, P19), loading screen (P4 and P5), player, input actions, Jolt and `GXDKPhysicsLayers`; `GXDKFingertipTouch` and `GXDKPressButton`, `GXDKVirtualKeyboard3D`, `GXDKWristPanel`, `GXDKGazePointer`, tracked hands (`GXDKTrackedHandInput`), mixed reality (`GXDKRoom`, passthrough) and the showroom. |
| `gxdk-grab` | `GXDKPickup`, `GXDKGrabPoint`, the "GXDK Grab Pose" dock and its scripting API, `GXDKFingerPoseSolver`, `GXDKHeldAction`, `GXDKLongReach` and `GXDKReachable`, `GXDKHandFocus`, `GXDKCues`, `GXDKHandZone`, `GXDKGrabBehaviour`, `GXDKHandle` and `GXDKHandleJoint`, snap zones, sleeping bodies (KIT-09), `GXDKHandInspector` and `GXDKPhysicsMonitor`. |
| `gxdk-avatar` | `body/`: `GXDKPlayerAvatar`, seated, hidden head, scale, controller fingers, `GXDKShapeGrabPoint`, calibration, the fingertip on the avatar's finger and reading bones in `skeleton_updated`. |
| `gxdk-locomotion` | `GXDKWalkMovement`, `GXDKDirectMovement`, `GXDKTeleport` (spots, no-go areas, P22, P32), `GXDKComfortVignette`, `GXDKMantleMovement`, `GXDKWorldPullMovement`, gravity in any direction (P27), one movement at a time (P20) and custom providers. |
| `gxdk-no-headset` | `GXDKDesktopSimulator` (action aliases, simulated hand tracking, `DISABLE_MARK`), the hand inspector and how to build the game's test bench. |
| `gxdk-migrate` | Installing or updating the kit (the release zip), moving from `addons/godot-xr-development-kit/` (the original GXDK or advance.6 and earlier, with the kit's migration tool that rewrites the game's `res://` paths, KIT-31; patches P1-P33) and from XR Tools. |

Each one is short: steps, the API that is really used and the usual mistakes. For the details it
points to `DOC/`. Paths go **from the game's root** (`addons/gxdk_advance/DOC/...`,
abbreviated `<kit>/...`) and not as relative links. That way they work the same copied or linked,
because Claude resolves a relative link from where it reads the file (`.claude/skills/<name>/`),
not from the addon.

The skills were renamed to English on 2026-11-29 (KIT-21): `gxdk-agarre` → `gxdk-grab`,
`gxdk-jugador` → `gxdk-player`, `gxdk-locomocion` → `gxdk-locomotion`, `gxdk-migrar` →
`gxdk-migrate`, `gxdk-sin-casco` → `gxdk-no-headset`. A game that linked the old folders has to
recreate its junctions.

## Importing them into a game

Claude Code only loads the project's `.claude/skills/<name>/SKILL.md` (or `~/.claude/skills/`).
Inside `addons/` it does not see them. Both ways, with the PowerShell commands, are in
[skills/README.md](../../skills/README.md#importing-them-into-a-game):

- **A junction** per skill from `.claude/skills/<name>` to
  `addons/gxdk_advance/skills/<name>` (`New-Item -ItemType Junction`). They update with
  the kit. No administrator rights needed. They have to be recreated after cloning the game, after
  moving the kit to `addons/gxdk_advance/` or updating it as a submodule, and it is best to ignore
  them in the game's `.gitignore`.
- **A copy** (`Copy-Item`). They stay fixed until the next copy.

Checked on 2026-11-29: with a copy of the kit in `addons/` of a temporary project and the six
skills linked by junction in its `.claude/skills/`, they are read through the link with their
frontmatter, and `check.py` imports the kit with `skills/` without errors. Seeing a Claude Code
session in a real game list them is the only thing left.

## Maintaining them

- If you change an API, a default value or a `DOC/` page that a `skills/` skill quotes, update the
  skill in the same commit.
- `check_docs.py` loads the frontmatter of each `skills/*/SKILL.md` (and `.claude/skills/*/SKILL.md`)
  as YAML, as Claude Code does, and checks that it has a `name` (equal to its folder) and a
  `description` string, and that the kit paths it quotes exist, with their anchors. A
  `description` with `: ` inside goes between double quotes; unquoted, the YAML breaks and Claude
  Code shows only the skill's title, so it never triggers by its description.
- A new skill: folder `skills/gxdk-<task>/SKILL.md`, frontmatter with `name` and a `description`
  with clear triggers (what it does and when to use it), and a row in `skills/README.md` and in the
  table above.
