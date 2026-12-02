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

Upstream installs the kit in `addons/godot-xr-development-kit/`; the fork, in `addons/gxdk_advance/`
(KIT-29, patch P28). So `godotvr/main` is never merged as it is: it is first turned into a
**rewritten commit** (upstream's tree with the paths rewritten by `rewrite_paths.py`) whose parents
are the previous rewritten commit and `godotvr/main`, and that commit is what gets merged. The
merge base is then the previous rewritten upstream, so the merge only sees upstream's real changes,
with the new paths, and conflicts only where they touch a fork patch. Tested on 2026-12-02 with a
simulated upstream commit: a clean merge with exactly its changes.

```powershell
git switch -c sync/godotvr-YYYY-MM-DD main
```

The previous rewritten commit is the second parent of the last merge whose message says
"rewritten to addons/gxdk_advance" (the first one, made with P28, rewrote `605459a`):

```powershell
$prev = (git log --merges --grep "rewritten to addons/gxdk_advance" -1 --format=%P).Split(' ')[1]
```

```powershell
git switch -c sync/godotvr-rewritten $prev
```

Record `godotvr/main` as the second parent without taking anything yet, then put its whole tree
in the checkout:

```powershell
git merge -s ours --no-commit godotvr/main
```

```powershell
git read-tree -u --reset godotvr/main
```

Run the sync branch's script (`godotvr/main` does not have it), reading it from git:

```powershell
git show sync/godotvr-YYYY-MM-DD:.claude/skills/gxdk-sync-upstream/rewrite_paths.py | python -
```

It lists every file it rewrites; a `BINARY` line means a binary resource embeds the old folder:
re-save it from Godot on this branch. Then commit (a merge commit, because of `MERGE_HEAD`) and go
back:

```powershell
git add -A; git commit -m "godotvr/main (<short sha>) rewritten to addons/gxdk_advance"
```

```powershell
git switch sync/godotvr-YYYY-MM-DD
```

```powershell
git merge --no-ff sync/godotvr-rewritten -m "Merge godotvr/main (<short sha>) rewritten to addons/gxdk_advance"
```

```powershell
git branch -D sync/godotvr-rewritten
```

Keep the words "rewritten to addons/gxdk_advance" in both messages: the next sync finds `$prev`
by them. `python .claude/skills/gxdk-sync-upstream/rewrite_paths.py --check` on the merged branch
must list nothing; if it lists files, something slipped through: run it without `--check` and
commit.

- Never `rebase` `main` on upstream or `push --force`: `main` is already published.
- **Conflicts:** they should only show in the files of
  [core-patches.md](../../../DOC/changes/core-patches.md). In each one:
  - if upstream already fixes the same thing, keep upstream and mark the patch "absorbed by
    upstream in `<sha>`";
  - if not, apply the patch on the new code, with the same idea and the smallest change;
  - if it is not clear, stop and show the user both sides.
- `plugin.cfg` (P28) only conflicts if upstream changes it: keep the fork's name, description,
  authors and version, and note upstream's new version in the history.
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
- upstream's version in `plugin.cfg` and `VERSIONS.md` (the fork's `plugin.cfg` keeps its own,
  KIT-29; upstream's goes into the tag name, KIT-19);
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
