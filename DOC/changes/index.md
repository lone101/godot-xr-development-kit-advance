# Changes — index

What we have changed or added against the original GXDK, where each piece comes from and why.

| File | Contents | Read it if… |
|---|---|---|
| [origin-and-remotes.md](origin-and-remotes.md) | GodotVR, BastiaanOlij, this fork, the game's copy; git remotes and how to sync. | You are going to sync with upstream. |
| [core-patches.md](core-patches.md) | Every change made **inside** GXDK (P1-P15), with its reason and its state. | You are going to touch the core or merge upstream. |
| [upstream-pr-drafts.md](upstream-pr-drafts.md) | The PR drafts for GodotVR: title, description and diff. Only P1, P2 and P6 were sent (GodotVR#136); nothing else is sent (KIT-20), the rest stays as reference. | You need the English description or the minimal diff of a patch. |
| [releases.md](releases.md) | The fork's releases: naming (KIT-19), what each one brings and how to publish one. | You are going to publish a version. |
| [project-extensions.md](project-extensions.md) | What the game built on top of GXDK: the body module and its own classes (staging, locomotion, pulls, no-headset mode). | You look for what can move to the kit. |
| [decisions.md](decisions.md) | Summary of the game's design decisions (DEC-n) that affect the kit and the fork's own (KIT-n). | You need the reason for something. |

## Summary

- **Base:** GodotVR `605459a`, the same as the game's copy. The fork started from BastiaanOlij
  `751d0d4` and merged `godotvr/main` on 2026-11-28.
- **3 functional patches** to the core in the game's copy: CSG floor in `GXDKRaycastBody` (P1),
  `null` in `GXDKUI2Din3D` (P2) and the loading screen logo (P3). P1 and P2 are applied in this
  repository since 2026-11-28 and proposed in GodotVR#136; P3 is not brought.
- **The fork's own patches:** loading screen logo and texts from outside (P4, replaces P3) and an
  always-shown loading screen (P5, what `StagingJuego` did); freed body collision exception (P6,
  also in GodotVR#136); a grabbed `PhysicalBone3D` turns (P7); finger poses in the overrides (P8);
  the grab pose dock (P9); gdlint in CI (P10); `GXDKUI2Din3D` idle with a custom material (P11);
  the exception timer loop (P12); Jolt warning (P13); `can_sleep` warning (P14); custom pickup
  handler result honoured (P15). Plus resources re-saved by Godot 4.7, with no functional change.
- **1 large extension**: `gxdk_cuerpo_xr`, now in `body/` (IK arms, full body, fingers, shape
  grab, forearm).
- **The game's classes** that inherit from or compose GXDK, ported as new classes (staging option,
  walking, handles, desktop simulator, calibration).
- **Extended action map:** `grip`, `primary`, `primary_click`, `trigger_touch`, `thumb_touch`.
