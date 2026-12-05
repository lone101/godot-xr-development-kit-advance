# GXDK Advance skills for games

Claude Code skills to **use** the kit in a game. They travel with the addon in
`addons/gxdk_advance/skills/`, and Godot does not import them (`.gdignore`). The skills
to **change** the kit are different: they are in the kit repository's `.claude/skills/`.

The kit itself is installed by unzipping its release zip into the game's root, which creates
`addons/gxdk_advance/`, and committing it (KIT-30). Up to `1.0.0-dev3-advance.6` the folder was
`addons/godot-xr-development-kit/`: moving a game from it (with the kit's migration tool,
`addons/gxdk_advance/tools/gxdk_migrate_paths.gd`) is in [gxdk-migrate](gxdk-migrate/SKILL.md).

| Skill | Use it for… |
|---|---|
| [gxdk-player](gxdk-player/SKILL.md) | Start-up and scenes: `GXDKStaging`, stages, `load_scene`, loading screen, player, input actions, Jolt and physics layers (`GXDKPhysicsLayers`); fingertip touch and buttons, virtual keyboard, wrist panel, look to select, tracked hands, mixed reality and the showroom. |
| [gxdk-grab](gxdk-grab/SKILL.md) | Objects you grab (`GXDKPickup`, `GXDKGrabPoint`, the "GXDK Grab Pose" dock), long reach, held actions, cues, hand focus, grab constraints and throwing (`GXDKGrabBehaviour`), snap, handles, doors, drawers and levers (`GXDKHandle`); grabbables that fall asleep (KIT-09). |
| [gxdk-avatar](gxdk-avatar/SKILL.md) | Arms or a full body (`body/`, `GXDKPlayerAvatar`): seated, hidden head, scale, controller fingers, shape grab and calibration. |
| [gxdk-locomotion](gxdk-locomotion/SKILL.md) | Two-stick walking (`GXDKWalkMovement`), one stick, teleport spots and no-go areas, the comfort vignette, mantling, pulling the world, gravity in any direction, one movement at a time or a custom movement. |
| [gxdk-inventory](gxdk-inventory/SKILL.md) | An inventory on the player's body: sections, slots on the hips and back, the pull gesture, the view and its look, items placed in snap zones or that cannot be dropped, saving. |
| [gxdk-no-headset](gxdk-no-headset/SKILL.md) | Playing and testing on the PC: desktop simulator (with simulated hand tracking), hand inspector and the game's test bench. |
| [gxdk-migrate](gxdk-migrate/SKILL.md) | Installing or updating the kit, and moving a game from the original GXDK, from `addons/godot-xr-development-kit/` (advance.6 or earlier) or from XR Tools. |

The skills' paths are from the game's root (`addons/gxdk_advance/DOC/...`), so they
work the same copied or linked.

## Importing them into a game

Claude Code only loads the project's `.claude/skills/<name>/SKILL.md` skills (or
`~/.claude/skills/`). **If they stay in `addons/`, it does not see them.** In PowerShell, from the
game's root:

**Link them (recommended: they update with the kit).** One Windows junction per skill (no
administrator rights needed):

```powershell
New-Item -ItemType Directory -Force .claude/skills | Out-Null
Get-ChildItem addons/gxdk_advance/skills -Directory | ForEach-Object { New-Item -ItemType Junction -Path ".claude/skills/$($_.Name)" -Target $_.FullName -Force | Out-Null }
```

**Copy them** (they stay fixed until you copy again):

```powershell
New-Item -ItemType Directory -Force .claude/skills | Out-Null
Copy-Item addons/gxdk_advance/skills/gxdk-* .claude/skills/ -Recurse -Force
```

- **Junctions and git:** a junction is a link on the local disk, not something git can store as a
  link. If you link them, add `.claude/skills/gxdk-*` to the game's `.gitignore`, and create the
  links again after cloning the game somewhere else (or after `git submodule update`, if the game
  has the kit as a **submodule**, the alternative to the zip). After moving from
  `addons/godot-xr-development-kit/` to `addons/gxdk_advance/`, delete the old links and run the
  command again: they point to the old folder.
- **Renamed in `1.0.0-dev3-advance.2`:** `gxdk-agarre` → `gxdk-grab`, `gxdk-jugador` →
  `gxdk-player`, `gxdk-locomocion` → `gxdk-locomotion`, `gxdk-migrar` → `gxdk-migrate`,
  `gxdk-sin-casco` → `gxdk-no-headset`. Delete the old links and run the command again.
- **Checking it:** in a new Claude Code session in the game, the `gxdk-*` skills appear in the
  skill list. If not, check that `.claude/skills/gxdk-player/SKILL.md` exists.
- If the game already has a skill with the same name, link the kit's under another folder name.

## Maintaining them

The kit's repository maintains them: if an API they quote changes, they are updated in the same
commit ([skills for games](../DOC/roadmap/game-skills.md)).
