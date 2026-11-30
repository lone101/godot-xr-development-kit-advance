---
name: gxdk-sync-upstream
description: Bring into GXDK Advance the new changes of GodotVR/godot-xr-development-kit (the canonical repository) — fetch, review what it brings, merge on a branch, resolve conflicts with the fork's patches, check and update the documentation the diff makes stale. Use it for "update from upstream", "merge godotvr/main", or a periodic review.
---

# Syncing with upstream

The reference is **`godotvr/main`**, not `upstream` (BastiaanOlij, which lags behind). Remotes and
history: [origin and remotes](../../../DOC/changes/origin-and-remotes.md).

## 1. Seeing what it brings

```powershell
git status --short
```
The tree has to be clean; if not, stop and ask.

```powershell
git fetch godotvr
```

```powershell
git log --oneline --no-merges main..godotvr/main
```

```powershell
git diff --stat main...godotvr/main
```

If there are no new commits, record it in the history (one line saying "no changes") and finish.

## 2. Merging on a branch

```powershell
git switch -c sync/godotvr-YYYY-MM-DD
```

```powershell
git merge --no-ff godotvr/main -m "Merge godotvr/main (<short sha>)"
```

- Never `rebase` `main` on upstream or `push --force`: `main` is already published.
- **Conflicts:** they should only show in the files of
  [core-patches.md](../../../DOC/changes/core-patches.md). In each one:
  - if upstream already fixes the same thing, keep upstream and mark the patch "absorbed by
    upstream in `<sha>`";
  - if not, apply the patch on the new code, with the same idea and the smallest change;
  - if it is not clear, stop and show the user both sides.
- `DOC/`, `index.md`, `CLAUDE.md`, `.claude/`, `skills/` and `tests/` are only ours and should
  never clash. In `README.md`, only the "GXDK Advance" section above the `---` line is ours
  (KIT-16): keep it.

## 3. Reviewing what changed in the API

For each `.gd` in the diff:

```powershell
git diff main...godotvr/main -- <file> | Select-String '^[+-](@export|signal |func [a-zA-Z]|enum |class_name)'
```

Compare with what [features](../../../DOC/features/index.md) and
[architecture](../../../DOC/architecture/index.md) say. Fix in the same work every property,
default value, signal or class that changed. If a change is too big to verify, leave a dated note
on the page saying which part has not been reviewed.

Also look for:
- renamed OpenXR actions (it happened once): they silently break games;
- `plugin.cfg` (version) and `VERSIONS.md`;
- solved `TODO`s that are in the backlog: tick them.

## 4. Checking

The full [gxdk-check](../gxdk-check/SKILL.md), with Godot and `--tests`. Upstream works with 4.6;
if 4.7 re-saves resources when importing, that happens in the temporary host and does not dirty the
repository. Exception: the `.import` files are kept in Godot 4.7.2's format (KIT-22). If upstream
brings a `.import` without the 4.7 keys, take the host's version instead (but not the
`.png.import` ETC2/ASTC lines the host drops: those depend on the project, not on the version).

## 5. Documenting and closing

- `origin-and-remotes.md`: a new history row (date, `<previous sha>` → `<new sha>`, what it
  brings) and the repository table up to date.
- The root `index.md` and `DOC/index.md`: the "Quick status" (fork base).
- `core-patches.md`: the state of each touched patch.
- [Backlog](../../../DOC/roadmap/backlog.md) and its issue.
- Commit the documentation on the same branch, in English.

Then **ask** before merging the branch into `main` and before pushing. If the games that use the kit need to know
(renamed actions, changed API), tell the user with the specific list.
