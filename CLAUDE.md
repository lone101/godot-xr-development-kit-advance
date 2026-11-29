# Instructions for AI agents

- Language: **everything written to the repository is in English** (KIT-21): documentation, code
  comments, commit messages, issues, PRs and release notes. Talk to the user in their own language.
- Entry point: [index.md](index.md). Pick **one area** and read only its `index.md`; from there,
  only the files the task needs.
- The fork's own documentation lives in `DOC/` (with `.gdignore`, Godot does not import it). In
  `README.md`, only the "GXDK Advance" section at the top, down to the `---` line, belongs to the
  fork (KIT-16). Keep it up to date with every visible change and do not touch the original text
  below it, so that merges with upstream clash at most in the header.
- Before changing GXDK core code, read
  [DOC/changes/core-patches.md](DOC/changes/core-patches.md) and record every new patch there.
- Work is tracked in the fork's GitHub issues (`gh ... --repo lone101/godot-xr-development-kit-advance`;
  without `--repo`, `gh` resolves to BastiaanOlij's repository). Nothing is sent to GodotVR
  (KIT-20).
- When a task is done, update the affected document and its `index.md`. The conventions are in
  [DOC/roadmap/documentation-guide.md](DOC/roadmap/documentation-guide.md).
- `skills/` (with `.gdignore`) holds skills for the **games** that use the kit, not for changing
  it (KIT-18). If you change an API, a default value or a `DOC/` page they quote, update them in
  the same commit ([skills for games](DOC/roadmap/game-skills.md)).

## Project skills (`.claude/skills/`)

Before changing the kit, load the matching skill; each one links the documentation it needs.

| Skill | For |
|---|---|
| [gxdk-core-change](.claude/skills/gxdk-core-change/SKILL.md) | Touching a file that comes from upstream: patch or extension, conventions, patch record and its issue in the fork (nothing to GodotVR, KIT-20). |
| [gxdk-new-component](.claude/skills/gxdk-new-component/SKILL.md) | Creating a new class, scene or resource, with its `.uid`, and testing it without a headset. |
| [gxdk-port-from-game](.claude/skills/gxdk-port-from-game/SKILL.md) | Bringing a piece of *the game* into the kit (`gxdk_cuerpo_xr`, staging, locomotion…). |
| [gxdk-sync-upstream](.claude/skills/gxdk-sync-upstream/SKILL.md) | Merging `godotvr/main` and updating patches and documentation. |
| [gxdk-check](.claude/skills/gxdk-check/SKILL.md) | Validating before a commit: headers, LF, gdlint, loading in Godot and the headless test bench (`check.py --tests`). |
| [gxdk-docs](.claude/skills/gxdk-docs/SKILL.md) | Updating `DOC/`, recording `KIT-n` decisions and checking links (`check_docs.py`). |
