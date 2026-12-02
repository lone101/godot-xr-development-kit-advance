---
name: gxdk-docs
description: Write or update the documentation of GXDK Advance in DOC/ (designed so an AI loads only what it needs) and record the kit's own decisions (KIT-n) — where each thing goes, the format of each file, the per-folder indexes and the link check. Use it when closing any task that changes the kit, when creating a page or a folder in DOC/, when something is decided among several options, or when asked to "document it".
---

# Documenting

The full conventions are in the [documentation guide](../../../DOC/roadmap/documentation-guide.md).
Here is the procedure.

## 1. Where each thing goes

| What changed | File |
|---|---|
| A class's API (export, signal, method, default value) | Its page in `DOC/features/` and the `class_name` list of its `index.md` |
| How the pieces fit, the flow or the per-frame order | The matching `DOC/architecture/` page (only a summary that links to features) |
| The body module (`body/`) | `DOC/body/` |
| A change inside the core | `DOC/changes/core-patches.md` (format in [gxdk-core-change](../gxdk-core-change/SKILL.md)) |
| An upstream merge | `DOC/changes/origin-and-remotes.md` |
| A choice among options | `DOC/changes/decisions.md` (below) |
| A task done or new | `DOC/roadmap/backlog.md`, and its issue in the fork |
| A release | `DOC/changes/releases.md` |
| A new module | A new folder `DOC/<module>/` with an `index.md`, linked from `DOC/index.md` and from the table of the root `index.md` |

Do not duplicate: link to the page that already tells it.

## 2. Format

- **English** (KIT-21), short sentences. Real paths and names in backticks
  (`GXDKPickup.pickup_object()`, `grab_action = "grip"`).
- Each topic page starts like this (the checker requires it):
  ```markdown
  # Title

  > **When to read:** a specific situation.
  > **Sources:** code paths and the DEC/KIT it is based on.
  ```
- Each `index.md` is a table of **file · contents · read it if…**, nothing more.
- File names in English, lower case, with hyphens.
- **Check what you write against the code**: `grep -nE "^@export|^signal |^func [a-zA-Z]|^enum "`
  on the `.gd`. Say what you have not checked. What has only been tested without a headset goes as
  **pending validation in VR**.
- Always absolute dates (YYYY-MM-DD), never "yesterday" or "last week".

## 3. The kit's decisions (KIT-n)

This fork's decisions go as **`KIT-n`**
in the "The fork's own decisions" section of
[decisions.md](../../../DOC/changes/decisions.md#the-forks-own-decisions-kit-n):

1. Number: the next one after the highest. To see it:
   ```powershell
   Select-String -Path DOC/changes/decisions.md -Pattern 'KIT-\d+' -AllMatches | ForEach-Object { $_.Matches.Value } | Sort-Object { [int]($_ -replace 'KIT-') } | Select-Object -Last 1
   ```
2. A row in the table: `| n | YYYY-MM-DD | What was decided | Why; discarded alternatives in one line |`.
3. If it replaces another one, say so ("supersedes KIT-m") and mark the old one as superseded,
   without deleting it.
4. If it closes a `[?]` in the backlog, change it to `[x]` and link the KIT.

If there was only one reasonable way, it is not a decision: do not record it.

## 4. Checking

```powershell
python .claude/skills/gxdk-docs/check_docs.py
```

It reviews `index.md`, `CLAUDE.md`, `README.md`, `DOC/**`, `.claude/skills/**` and `skills/**`. It
detects broken relative links, `#section` anchors that do not exist, `DOC/` pages their `index.md`
does not link and pages without "When to read". It also loads the frontmatter of every
`SKILL.md` with `yaml.safe_load` (it needs PyYAML): a value with `: ` inside has to go between
double quotes, or Claude Code drops the description. It has to end with `0 failures`. In GitHub
Actions the **Docs checks** workflow (`.github/workflows/docs_checks.yml`) runs it with PyYAML on
every push and pull request.

## 5. Closing

1. Update the "Status" or "Last review" date if the page has one.
2. Tick the task in the backlog with a date (`- [x] YYYY-MM-DD · …`).
3. Commit in English together with the code change it documents, not separately, unless the user
   asks. Close its issue with `Closes #n`. In `README.md`, only the "GXDK Advance" section belongs
   to the fork (KIT-16).
