# Installing and migrating

> **When to read:** you are going to install the kit in a game, replace the original GXDK with it,
> or move a game from `addons/godot-xr-development-kit/` to `addons/gxdk_advance/`.
> **Sources:** `tools/gxdk_path_migration.gd`, `tools/gxdk_migrate_paths.gd`, `plugin.gd`
> (P29); KIT-29, KIT-30, KIT-31. Reviewed on 2026-12-02.

The steps for a game are in the "GXDK Advance" section of the [README](../../README.md#install);
the game's Claude Code skill is `gxdk-migrate`. This page explains what is behind them.

## Install folder and plugin

Since `1.0.0-dev3-advance.7` the kit installs in **`addons/gxdk_advance/`** and `plugin.cfg` says
"GXDK Advance" with the release's version (KIT-29, patch P28). Up to `advance.6` it used upstream's
folder, `addons/godot-xr-development-kit/`. Games unzip the release zip into their root and commit
the folder (KIT-30); the zip carries `tools/`, `skills/` and `DOC/` and leaves out the files for
maintaining the kit.

GXDK Advance and the original GXDK **cannot share a project**: both declare the same `GXDK*`
classes with `class_name`, so Godot would see every class twice. One replaces the other.

## What breaks when the folder changes

Checked on 2026-12-02 in Godot 4.7.2 with a scene that still names the old folder:

| Reference | With the kit only in `addons/gxdk_advance/` |
|---|---|
| `[ext_resource ... uid="uid://..." path="res://addons/godot-xr-development-kit/..."]` | **Loads**: Godot resolves the UID to the new folder (the kit's UIDs do not change), without a warning. |
| `[ext_resource ... path="res://addons/godot-xr-development-kit/..."]` without `uid=` | Fails: "referenced non-existent resource". |
| `preload()` / `load()` in a script, `#include` in a shader | Fails: they only know paths. |
| `project.godot`: an autoload, `[editor_plugins] enabled` | Fails: the autoload is not instantiated and the plugin is not enabled. |

So the UIDs save most scenes, but not scripts or `project.godot`: the paths have to be rewritten.

## The migration tool (`tools/`)

`tools/gxdk_path_migration.gd` (no `class_name`, so it runs in a game whose class cache still
points to the old folder) scans the game's `.tscn`, `.tres`, `.gd`, `.cs`, `.gdshader`,
`.gdshaderinc`, `.cfg` and `project.godot`, skipping hidden folders (`.godot/`, `.git/`) and both
kit folders, and replaces `res://addons/godot-xr-development-kit/` with `res://addons/gxdk_advance/`.
It keeps each file's line endings and a UTF-8 byte order mark (common in `.cs` files), and writes
each file to `<file>.gxdk_migration_tmp` first and then renames it over the original, so an
interrupted run never leaves a file cut in half. It reports:

- the files that change and how many paths each one has;
- files that still name the old folder without `res://` (export presets, tools): to check by hand
  (`CHECK BY HAND`);
- text files that name the old folder but are not valid UTF-8 (a Latin-1 comment, a stray byte):
  left byte for byte as they are, because decoding and writing them back would corrupt them; change
  their paths by hand (`NOT MIGRATED`, exit code 1 on the command line);
- binary resources (`.scn`, `.res`, `.material`, `.mesh`, `.shape`, `.anim`) that name the old
  folder: they are not rewritten; open each one in the editor after the migration and save it again
  (it finds the kit's file by its UID and writes the new path) (`RE-SAVE IN THE EDITOR`);
- whether `addons/godot-xr-development-kit/` is still in the game (it has to go);
- files it could not write (exit code 1 on the command line).

Two ways to run it:

- **Command line**, with the editor closed (recommended: nothing is loaded from the old paths):

  ```powershell
  godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd -- --dry-run
  ```

  Without `--dry-run` it writes. Errors after the report about the old folder are the game's own
  `project.godot` loading its old autoload: expected, and gone after the migration.
- **Editor**, Project > Tools > "GXDK Advance: Migrate Paths from GXDK..." (the plugin has to be
  enabled, patch P29): a preview dialog, then the rewrite when confirmed, also of the project
  settings the editor holds in memory (so it does not save the old ones again), and a dialog that
  restarts the editor **without saving the open scenes** (they would write the old paths back).

Then delete the game's `.godot/` (the import and class caches) and reopen the editor.

## Tests

- `tests/test_path_migration`: a fake game in `user://` with the old paths in `project.godot`
  (autoload and plugin), a scene (with and without `uid=`, CRLF), a script, a C# script with a
  byte order mark, a shader and a resource, plus a Latin-1 script and a binary `.scn` with the old
  path; it runs the command line in a second Godot process with `--dry-run` (nothing written)
  and for real (only the `res://` paths change, the byte order mark is kept, the Latin-1 script is
  reported and left byte for byte (before 2026-12-02 it was rewritten with its `é` replaced), the
  binary scene is listed to re-save, warnings for the old folder and a bare mention, no temporary
  file left, a second run changes nothing), and checks the UID resolution of the table above.
- `tests/editor/gxdk_test_path_migration/`: in the headless editor, the Project > Tools entry, the
  preview, the rewrite on confirming and the project settings in memory.
