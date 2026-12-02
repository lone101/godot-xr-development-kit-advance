# Origin and remotes

> **When to read:** before syncing with upstream.

## Repositories

| Repository | Role | State (2026-11-28) |
|---|---|---|
| `GodotVR/godot-xr-development-kit` | **Canonical** since 2026-09-21 (it used to be BastiaanOlij's). | `main` at `605459a` ("Fix runtime errors around physical bones"). Tag `1.0.0-dev3`. |
| `BastiaanOlij/godot-xr-development-kit` | The maintainer's personal fork (now he forks GodotVR). Parent of the fork on GitHub. | `main` at `751d0d4`, 4 commits behind GodotVR. |
| `lone101/godot-xr-development-kit-advance` | **This repository.** Fork of BastiaanOlij's. Issues enabled on 2026-11-29 (KIT-20). | `main` = GodotVR `605459a` + the fork's work. Up to date with `godotvr/main`. |

GodotVR commits missing from the fork's base: none (2026-11-28).

## Remotes of the local clone

```
origin    https://github.com/lone101/godot-xr-development-kit-advance.git   (ours)
upstream  https://github.com/BastiaanOlij/godot-xr-development-kit.git     (the fork's parent)
godotvr   https://github.com/GodotVR/godot-xr-development-kit.git          (canonical)
```

It is cloned over HTTPS (the account has no SSH key registered); Git Credential Manager stores the
credentials to push. Because the fork's parent is BastiaanOlij's repository, `gh` without
`--repo` resolves to it: always pass `--repo lone101/godot-xr-development-kit-advance`.

## Syncing

The reference to update is **`godotvr/main`**, not `upstream`:

```powershell
git fetch godotvr
```

```powershell
git log --oneline main..godotvr/main
```

Since `1.0.0-dev3-advance.7` the fork installs in `addons/gxdk_advance/` (KIT-29), so
`godotvr/main` is not merged as it is: it is turned into a commit with its paths rewritten by
`.claude/skills/gxdk-sync-upstream/rewrite_paths.py`, child of the previous rewritten one, and that
commit is merged (steps in the
[gxdk-sync-upstream](../../.claude/skills/gxdk-sync-upstream/SKILL.md) skill). Before merging, read
[core-patches.md](core-patches.md): each patch may clash. When done, record the sync in the history
below.

## History

| Date | From → to | Notes |
|---|---|---|
| 2026-11-28 | — → `751d0d4` (BastiaanOlij) | Fork created. |
| 2026-11-28 | `751d0d4` → `605459a` (GodotVR) | `--no-ff` merge without conflicts. Brings snap point group filters (`99652f8`, `ea4030c`), `get_captured_node()` and `captured`/`released` callbacks in `GXDKSnapZone` (`825288d`) and `PhysicalBone3D` support in `GXDK.apply_force_to_target` and `GXDKPickup` (`605459a`). No changes in OpenXR actions, `plugin.cfg` or `VERSIONS.md`. No patch affected. |
| 2026-12-02 | `605459a` → `605459a` rewritten | No upstream changes. P28 moves the kit to `addons/gxdk_advance/`; `605459a` rewritten to the new folder is merged with `-s ours` ("Merge godotvr/main (605459a) rewritten to addons/gxdk_advance") as the base of the next syncs. |

Earlier GodotVR history: `9027501` → `b29a1fa` (2026-09-21, action rename) → `ea4030c`
(2026-10-04, full inertia, inferred exceptions, snap filters) → `605459a` (2026-10-20, physical
bones).
