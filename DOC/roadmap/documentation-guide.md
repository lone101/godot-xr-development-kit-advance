# Documentation guide

> **When to read:** you are going to create or change something in `DOC/`.

## Who we write for

For an AI that arrives at a session **without context** and must load as little as possible.
Each file answers one specific question and can be read on its own.

## Structure

- `index.md` at the repository root → `DOC/index.md` → one `index.md` per folder → topic files.
- Each `index.md` is a table of **file · contents · read it if…**. Nothing longer.
- One folder per area: `architecture`, `features`, `body`, `testing`, `changes`, `roadmap`. A new
  module gets its own folder, with its `index.md`, linked from `DOC/index.md`.
- File names in English, lower case, with hyphens.

## Header of each topic file

```markdown
# Title

> **When to read:** a specific situation.
> **Sources:** code paths (and decisions) it is based on.
```

## Contents

- **Everything in English** (KIT-21): documentation, code comments, commit messages, issues and
  release notes. Short, clear sentences.
- **Checked against the code.** If something has not been verified, say so. Use real paths and
  names (`class.method()`, `property`, default value).
- Tables for properties and options; Mermaid diagrams for flows.
- The **why** goes with its decision (DEC-n or KIT-n) and the discarded alternatives, in one line.
- Do not duplicate: link. The detailed API lives in `features/` or in the module's folder; the
  architecture only summarises it.
- Anything tested only without a headset is marked as pending validation in VR.

## When closing a task

The step-by-step procedure is in the `gxdk-docs` skill
([.claude/skills/gxdk-docs](../../.claude/skills/gxdk-docs/SKILL.md)), which includes the link
checker `check_docs.py`.

1. Update the affected file and its date, if it has one.
2. If it is a core patch, add it to `changes/core-patches.md`.
3. If it is a decision, add it to `changes/decisions.md` as `KIT-n`.
4. Tick the task in `roadmap/backlog.md` and close its issue (`Closes #n` in the commit).
5. If you create or remove a file, update the `index.md` of its folder.
