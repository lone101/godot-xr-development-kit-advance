# Roadmap — index

Where we are taking GXDK Advance and how we work.

| File | Contents | Read it if… |
|---|---|---|
| [backlog.md](backlog.md) | Needs identified, prioritised, with their origin. Each open item has its issue in the fork. | You plan work or start a new task. |
| [documentation-guide.md](documentation-guide.md) | Conventions to write and maintain `DOC/` with an AI in mind. | You are going to create or change documentation. |
| [game-skills.md](game-skills.md) | The Claude Code skills in `skills/` for the games that use the kit: which exist, how to import them (junction or copy) and how to maintain them (KIT-18). | You are going to use the kit from a game with Claude Code, or you change an API they quote. |

## Goal

A version of the kit ready for **intensive use** in production: with the patches and extensions
that come out of the games that use it, documented so that each AI session loads only what it
needs, and easy to sync with GodotVR.

## Principles

1. **Core close to upstream.** Patches are kept minimal so merges stay easy; nothing more is sent
   upstream (KIT-20), the rest is isolated in modules.
2. **Own modules separated from the core** (like the body extension in `body/`), which inherit or
   compose.
3. **Nothing from a specific game** inside the kit: no paths, models or brands.
4. **Every change is documented**: a patch in [core-patches.md](../changes/core-patches.md), a
   module in its `DOC/` folder, a decision in [decisions.md](../changes/decisions.md), and the work
   in a fork issue.
5. **Testable without a headset**, with reproducible tests; what can only be seen in VR is marked
   as pending.
6. **Everything in English** in the repository (KIT-21).
