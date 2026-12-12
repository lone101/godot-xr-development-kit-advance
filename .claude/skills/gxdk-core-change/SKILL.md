---
name: gxdk-core-change
description: Change an existing file of the GXDK core (any .gd, .tscn or resource that comes from upstream) in GXDK Advance — decide whether it is a patch or an extension, do it with the kit's conventions, record it in core-patches.md and track it as an issue in the fork (never in GodotVR). Use it to fix a GXDK bug, add a property or signal to a GXDK* class, or when a task says "touch the core".
---

# Changing the core

The core is everything that comes from GodotVR (the repository root, except `DOC/`, `index.md`,
`CLAUDE.md`, `.claude/`, `skills/`, `tests/` and the fork's own folders). Every line changed here
has to be kept on every upstream merge, so **a patch is the last resort**.

## 1. Does the core need touching?

First read [core-patches.md](../../../DOC/changes/core-patches.md) and the
[architecture](../../../DOC/architecture/index.md) page of the piece. Then choose:

| Situation | Path |
|---|---|
| A generic GXDK bug (null, types, console error) | A minimal **patch**, with its issue in the fork. |
| New behaviour that can be added by inheriting (`extends GXDKCollisionHand`) or composing (hooks like `_xr_custom_pickup_handler`, target overrides) | An **extension**: not this skill, use [gxdk-new-component](../gxdk-new-component/SKILL.md). |
| An extension point that does not exist is needed (a signal, a virtual method, a property) | A **small patch that opens the gap** + the logic in an extension. |
| Game data (logo, paths, names) | **Never in the core.** Make it configurable (P3 → P4). |

If in doubt between patch and extension, ask the user and record the answer in
[decisions.md](../../../DOC/changes/decisions.md#the-forks-own-decisions-kit-n).

## 2. Making the change

- Work on a branch (`patch/<topic>`) unless the user says otherwise.
- **Minimal and local:** do not reformat, reorder or rename. Every extra line is a future
  conflict.
- Upstream's code conventions (respect them even if you dislike them):
  - the MIT header of `misc/workflow_scripts/copyright_headers.py`, with the file's name;
  - `@tool` if the class shows in the editor, then `class_name GXDK…` and `extends`;
  - tabs, explicit types (`var x : float = 0.0`), `##` for the inspector help;
  - sections with `#region Export variables`, `#region Signals`, `#region Public functions`,
    `#region Private variables` and `#region Private functions`;
  - comments and API **in English** (KIT-21);
  - `_get_configuration_warnings()` to warn about a wrong set-up instead of failing in game;
  - paths go `res://addons/gxdk_advance/...`, the fork's install folder since
    `1.0.0-dev3-advance.7` (KIT-29, patch P28); upstream's `addons/godot-xr-development-kit/`
    is rewritten on every merge ([gxdk-sync-upstream](../gxdk-sync-upstream/SKILL.md)).
- Do not edit UIDs or `.import` files by hand. The `.import` files are kept as Godot 4.8
  writes them (KIT-43, which supersedes KIT-22): if Godot adds keys to one on import, copy it from the `check.py` host
  project (`--output DIR`, then `DIR/host/addons/...`), without the `.png.import` ETC2/ASTC lines
  the host drops (those depend on the project).
- Binary resources (`.material`, `.shape`, `.res`) only change if essential, saved from Godot 4.6
  (upstream's version). If Godot 4.8 re-saves them without a functional change, **discard** that
  change.
- If you add public `@export`, `signal` or `func`, keep the defaults as they were: games' saved
  scenes depend on them.

## 3. Checking

Run [gxdk-check](../gxdk-check/SKILL.md). If the bug shows at runtime, reproduce it before and
after with a minimal test (ideally a `tests/test_<thing>.tscn` that fails without the fix), and
write down how it was reproduced.

## 4. Recording it

Add the entry to `core-patches.md` with the next free number (the last `## P` heading plus one; fetch first, parallel work may have
taken one) and this format:

```markdown
## Pn · `GXDKClass`: what changes, in a few words

- **File:** `path/of/the/file.gd`, in `function()`.
- **Change:** before → after, in one or two lines.
- **Reason:** the real bug or need, with the error message if there is one.
- **Origin:** fork issue #n, commit and date.
- **Checked (without a headset):** the test that covers it.
- **State in this repository:** applied (YYYY-MM-DD).
- **Upstream:** not sent (KIT-20).
```

Add it to the patch table of the "GXDK Advance" section of `README.md` too. If it changes a
documented API, update its `DOC/features/` page (skill [gxdk-docs](../gxdk-docs/SKILL.md)).

## 5. An issue in the fork, never in GodotVR

**No issues or PRs are opened in GodotVR** (KIT-20). Every bug or improvement has its issue in
`lone101/godot-xr-development-kit-advance` (`gh issue create --repo lone101/godot-xr-development-kit-advance`;
without `--repo`, `gh` resolves to BastiaanOlij). The commit that solves it carries `Closes #n`
and the patch records its number.

Commit in this repository: in English, naming the patch (`Patch Pn: …`).
