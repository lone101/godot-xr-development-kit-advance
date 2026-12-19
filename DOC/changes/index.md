# Changes — index

What we have changed or added against the original GXDK, where each piece comes from and why.

| File | Contents | Read it if… |
|---|---|---|
| [origin-and-remotes.md](origin-and-remotes.md) | GodotVR, BastiaanOlij and this fork; git remotes and how to sync. | You are going to sync with upstream. |
| [core-patches.md](core-patches.md) | Every change made **inside** GXDK (P1-P52), with its reason and its state. | You are going to touch the core or merge upstream. |
| [upstream-pr-drafts.md](upstream-pr-drafts.md) | The PR drafts for GodotVR: title, description and diff. Only P1, P2 and P6 were sent (GodotVR#136); nothing else is sent (KIT-20), the rest stays as reference. | You need the English description or the minimal diff of a patch. |
| [releases.md](releases.md) | The fork's releases: naming (KIT-19), install folder `addons/gxdk_advance/` (KIT-29), what each one brings and how to publish one. | You are going to publish a version. |
| [install-and-migration.md](install-and-migration.md) | Installing the kit in a game, replacing the original GXDK and the path migration tool of `tools/` (KIT-29 to KIT-31): what breaks when the folder changes and what the UIDs save. | You install the kit or move a game to `addons/gxdk_advance/`. |
| [decisions.md](decisions.md) | The fork's own decisions (KIT-n), with their reasons and what was discarded. | You need the reason for something. |

## Summary

- **Base:** GodotVR `605459a`. The fork started from BastiaanOlij `751d0d4` and merged
  `godotvr/main` on 2026-11-28.
- **First fixes:** CSG floor in `GXDKRaycastBody` (P1) and `null` in `GXDKUI2Din3D` (P2), applied
  since 2026-11-28 and proposed in GodotVR#136. P3 (a hard-coded loading screen logo) was replaced
  by P4 and is not applied.
- **The fork's own patches:** loading screen logo and texts from outside (P4) and an always-shown
  loading screen (P5); freed body collision exception (P6,
  also in GodotVR#136); a grabbed `PhysicalBone3D` turns (P7); finger poses in the overrides (P8);
  the grab pose dock (P9); gdlint in CI (P10); `GXDKUI2Din3D` idle with a custom material (P11);
  the exception timer loop (P12); Jolt warning (P13); `can_sleep` warning (P14); custom pickup
  handler result honoured (P15); the pickup's scan with plain nodes (P16); … the plugin's identity and
  its `addons/gxdk_advance/` folder (P28, reapplied to upstream by `rewrite_paths.py`); the path
  migration entry in Project > Tools (P29); the shared highlight (P30); the teleport ignores a
  press during its fade (P31) and turns off providers added by code during an aim (P32); `get_pickup()` with non-3D nodes under
  the hand (P33); the finger pose dock (P34); the thumb's twist in `GXDKFingerPoses` (P35); a hand drawn by another node, `set_visuals_hidden_by()` (P36); the loading screen's logo and a sub-viewport's update mode not saved (P37, P38) the teleport's ray a rotation (P39); menus and lasers always on top (P40); a freed hand removes its exception from the player (P41); the loading screen's minimum time in engine time (P42); allocation-free physics queries (P43); the hands' bone tables (P44); the grab behaviour woken by the pickup and a snapped body written only when it moves (P45); 2D-in-3D panels rendered on change and their shader shared (P46); stages loaded on several threads only if the game asks (off by default, #91) and a loading screen that does no work while hidden (P47); the bone visualiser frees removed bones' visuals and redraws only when its skeleton updates (P48); the head in a wall (P49); a rolled or upside-down player (P50); pull to release out of a snap zone (P51), with both hands (P52). Plus the scenes, resources and `.import` files re-saved by Godot 4.8 (KIT-43).
- **1 large extension**: `body/` (IK arms, full body, fingers, shape grab, forearm, calibration).
- **New classes** that inherit from or compose GXDK: walking, handles, desktop simulator, comfort
  vignette, physics monitor, held action, cues, fingertip touch and press buttons.
- **Extended action map:** `grip`, `primary`, `primary_click`, `trigger_touch`, `thumb_touch`.
