# The fork's releases

> **When to read:** you are going to publish a release of GXDK Advance or want to know what each
> one brings.
> **Sources:** git tags, [GitHub releases](https://github.com/lone101/godot-xr-development-kit-advance/releases),
> KIT-19 in [decisions.md](decisions.md).

## Naming

`<upstream version>-advance.<n>` (KIT-19): the last GodotVR tag the fork is based on and its own
counter, which goes back to 1 when upstream's changes. Example: `1.0.0-dev3-advance.1`. Up to
`advance.6` they were pre-releases, like upstream's; since `1.0.0-dev3-advance.7` they are full
releases (KIT-32): the fork is used in production although GodotVR is still on `dev3`. A **release
candidate** puts `RC<n>` where upstream's label went (`1.0.0-RC1-advance.8`: the fork's counter
stays, the GodotVR base is written in its row and notes), is published as a pre-release and carries
that name in `plugin.cfg` (KIT-33). Since `1.0.0-dev3-advance.7`, `plugin.cfg` carries the fork's name
and the release's version (KIT-29, patch P28); up to `advance.6` it still said upstream's `1.0.0`.

## Install folder

Since `1.0.0-dev3-advance.7` the zip unzips into **`addons/gxdk_advance/`** (KIT-29). Up to
`advance.6` it was upstream's `addons/godot-xr-development-kit/`; a game that moves from one to the
other runs the migration tool the zip carries in `tools/` ([installing and migrating](install-and-migration.md)).
Games commit the unzipped folder (KIT-30).

## On `main`, not released yet

What the next release will bring on top of `1.0.0-RC11-advance.8`, until it is published and gets
its row below:

- **Pull to release with both hands** (fork issue #96, P52, KIT-58): `GXDKSnapZone.pull_hands_required`
  (1 by default, P51's behaviour) set to 2 makes a big piece come off only when both hands hold it
  and pull: the pull counts from the moment the second hand grabs and is the smaller of the two
  hands' pulls; letting go with one hand puts it back to 0. A lone hand gets the new signal
  `pull_needs_more_hands(body, held, required)` and, with `GXDKCues`, the new `PULL_NEEDS_HANDS`
  double pulse (`pull_needs_hands_amplitude`, `pull_needs_hands_gap`, `pull_needs_hands_sound`);
  the `PULL` pulses reach both hands. Once free, both hands hold it (primary and secondary) without
  grabbing again. `grab_locked` still wins. New `get_pull_pickups()`. The desktop simulator links
  the hands with `L` (`linked_hands`) to pull with both. The showroom's `PullPanel` station gets a
  wide panel that needs both hands. No API renamed or removed; `GXDKCues.Event` gains a value at
  the end. Not validated on the headset.

## Published

| Tag | Date | Upstream base | What it brings |
|---|---|---|---|
| `1.0.0-dev3-advance.1` | 2026-11-29 | GodotVR `605459a` (after `1.0.0-dev3`) | First release: patches P1, P2 and P4–P9, `body/`, handles, walking, desktop simulator, physics layers, the editor's grab pose tool, the `tests/` bench and skills for games (KIT-01 to KIT-18). Not validated on the headset. Documentation in Spanish. |
| `1.0.0-dev3-advance.2` | 2026-11-29 | GodotVR `605459a` | Fork issues #1-#10: grab pose dock in English; patches P10 (real gdlint in CI), P11, P12, P13 (Jolt warning), P14 (`can_sleep` warning) and P15 (custom pickup handler result); `GXDKPhysicsMonitor`, `GXDKComfortVignette`; lever turn, press and climbing when locked on handles. Everything in English, with English file and skill names (KIT-20, KIT-21). Not validated on the headset. |
| `1.0.0-dev3-advance.3` | 2026-11-29 | GodotVR `605459a` | Fork issues #18-#20, #22 and #38: `GXDKHeldAction` (the trigger on what the hand holds), `GXDKCues` (haptics, sound and highlight), `GXDKFingertipTouch` and `GXDKPressButton` (fingertip touch on panels and physical buttons), `GXDKHandFocus` (one function per hand); patches P16 (plain nodes under the `XROrigin3D`), P17 (disabled teleport) and P18 (`GXDKPickup.get_closest_body()`). Documentation describes the kit on its own; the `gxdk-port-from-game` maintenance skill is removed. Not validated on the headset. |
| `1.0.0-dev3-advance.4` | 2026-11-30 | GodotVR `605459a` | Fork issues #40 and #41: the `gxdk-locomotion` game skill's description is valid YAML again (Claude Code read only its title), `check_docs.py` loads every skill's frontmatter with `yaml.safe_load`, and the hand models' `.gltf.import` files are in Godot 4.7.2's format, so a 4.7 game no longer sees changes inside the addon (KIT-22). |
| `1.0.0-dev3-advance.5` | 2026-12-01 | GodotVR `605459a` | Fork issues #42-#46: the desktop simulator's autoload is suggested as `DesktopSimulator` (the old name clashed with its `class_name`), leaves a scene's own `Camera3D` current, shows its status line only with its own camera and turns off in a scene marked `gxdk_no_desktop_simulator`; patch P19 lets a stage run without staging change scene with `load_scene()`, `reset_scene()` and `exit_to_main_menu()` (`is_staged()`). Release zips are now built with LF line endings. |
| `1.0.0-dev3-advance.6` | 2026-12-01 | GodotVR `605459a` | Fork issues #47-#50 and #52: game functions in `GXDKHandFocus` (`CUSTOM`, group `gxdk_hand_function`, `_xr_focus_busy()`/`_xr_focus_ready()`; default `order` now includes `CUSTOM`), `action_aliases` in the desktop simulator, named cues in `GXDKCues` (`play_named()`, `GXDKCue`, `custom_cues`) that also fire on `GXDKPressButton` and the new `GXDKHandZone` (a hand coming close, resting or holding a spot), and a wall press button example. Not validated on the headset. |
| `1.0.0-dev3-advance.7` | 2026-12-02 | GodotVR `605459a` | **First full release (KIT-32) and first in `addons/gxdk_advance/`** (KIT-29, P28; `tools/` migrates a game's paths, KIT-31, P29). Fork issues #11, #15, #16, #21, #23-#37, #51 and #53-#58: long reach, virtual keyboard, snap zone preview, teleport spots, tracked hands and their simulation, wrist panel, grab constraints and throw tuning, look to select, mantle, one movement at a time, world pull, gravity in any direction, mixed reality, hand inspector, showroom (`samples/showroom/`), fingertip on the avatar's finger, handle grab points, jump height, ragdoll monitor, grab pose scripting API, TOUCH before GRAB; patches P20-P31; the test bench and the docs checks in GitHub Actions; and the fixes of a whole-kit code review. Not validated on the headset. |
| `1.0.0-RC11-advance.8` | 2026-12-19 | GodotVR `605459a` | Eleventh release candidate (pre-release, KIT-33) of `advance.8`: RC10 plus **a player rolled or upside down in zero g** (fork issue #94, P50, KIT-56: with the whole `CharacterBody3D` rolled around the gaze or turned over and `GXDKLocomotionHandler` off, the `IK_ARMS` shoulders stay under the head, and `GXDKInventoryView` and the fade's message keep the player's up; the desktop simulator rolls the head with `Q` / `E` and levels it with `X`) and **pull to release** (fork issue #95, P51, KIT-57: a body captured by a `GXDKSnapZone` stays in place while a hand holds it with `grab_locked`, or comes out only when the hand has pulled it `pull_release_distance` metres, along `pull_direction` and giving way `pull_follow`, into the same hand as a normal dynamic body; signals `pull_started`, `pull_progress` and `pull_stopped`; `GXDKCues` plays rising `PULL` pulses; `GXDKLongReach` does not reach such a body; a `PullPanel` station in the showroom). The defaults keep the current behaviour; no API renamed or removed. Not validated on the headset. |
| `1.0.0-RC10-advance.8` | 2026-12-14 | GodotVR `605459a` | Tenth release candidate (pre-release, KIT-33) of `advance.8`: RC9 plus **the head in a wall** (fork issue #92, P49, KIT-55). `GXDKPhysicalMovementHandler.player_head_collision_mode` chooses what happens when the real head goes into a collider or the body is left behind: `FADE` (the default, upstream's black fade), now with an arrow under the message that points where to move (`fade_show_arrow`, on); `FADE_TO_PASSTHROUGH`, the same over the real world, turning passthrough on only while faded; or `PUSH_BACK`, the player cannot go through. `GXDKEffectFade` gains `passthrough` and `arrow_direction`, off. The only visible change in an existing game is the arrow. `check.py --gpu` also checks that the passthrough fade leaves the frame transparent. No API renamed or removed. Not validated on the headset. |
| `1.0.0-RC9-advance.8` | 2026-12-13 | GodotVR `605459a` | Ninth release candidate (pre-release, KIT-33) of `advance.8`, a fix of RC8: **stages load on one thread again** (fork issue #91, P47, KIT-54). RC8 loaded them with `use_sub_threads`, which with Godot 4.8 and a GPU froze the main thread on D3D12 and never finished on Vulkan (the headset's driver) when shaders and scripts compiled during the load, a game's first launch; headless it worked, so the test bench passed it. It is now `GXDKStaging.load_with_sub_threads`, off by default; P47's loading screen that does no work while hidden stays. `check.py --gpu` loads the showroom through the staging in a window with Forward+ and Mobile on Vulkan and D3D12, with the shader caches off, and is part of publishing a release. No API renamed or removed. Not validated on the headset. |
| `1.0.0-RC8-advance.8` | 2026-12-13 | GodotVR `605459a` | Eighth release candidate (pre-release, KIT-33) of `advance.8`: the optimizations after the move to Godot 4.8 (fork issues #81-#90, patches P42-P48, KIT-45 to KIT-53). Allocation-free per-frame physics queries (`*_into`, P43), hand bone tables instead of matching bone names every frame (P44), cached rest data and no per-frame allocations in the arms, fingers, full body and avatar (KIT-49), the arm stretch in the bones' skin scale of 4.8 instead of rewritten skin binds (KIT-50), components that do no work while nothing uses them (P45, KIT-51), 2D-in-3D panels that can render only on change and share their shader (P46, KIT-52), stages loaded on several threads and a loading screen idle while hidden (P47), and editor and debug tools fixed (the bone visualiser's node leak, the finger pose preview, Jolt detection on 4.8; P48, KIT-53). The full-body and controller-fingers modifiers and the minimum loading screen time follow the engine's time (P42). The test bench runs on simulated time and in parallel (KIT-45, KIT-46). `GXDKArmsModifier3D.shapes_from_points()` moved to `GXDKAvatarCollisionHand`; otherwise no API renamed or removed. Not validated on the headset. |
| `1.0.0-RC7-advance.8` | 2026-12-12 | GodotVR `605459a` | Seventh release candidate (pre-release, KIT-33) of `advance.8`: **Godot 4.8** (KIT-43). The kit's scenes, resources and `.import` files are in the format the 4.8 editor writes, without editor state: the loading screen's spinning logo (P37), a sub-viewport's per-frame update mode (P38) and the inventory view's style are no longer saved. The desktop simulator registers a tracking-only XR interface that gives the camera its projection (4.8 logged `p_projections.is_empty()` every frame and ignored the camera's `fov`). The teleport's aiming ray stays a rotation with a scaled hand (`Basis must be normalized`, P39). The forearm collision, the fingertip touch and the grab surface probe use 4.8's allocation-free `intersect_shape_into` (Jolt now gives one result per concave shape). `GXDKItemDefinition.scene_path` loads an item's scene only when a copy is taken out. New, off by default: `GXDKUI2Din3D.always_on_top` / `render_priority` and `GXDKPointer.laser_on_top` / `laser_render_priority` draw a menu, its laser and its dot over the geometry (P40, #79, KIT-44), with a showroom station. A `GXDKCollisionHand` freed in game removes its collision exception from the player, which logged an engine error every frame (P41, #77), and reloading `GXDKPlayerAvatar`'s script in the editor no longer leaves an orphaned model (#78). The CI test bench runs on 4.8; `check.py` starts each editor test without the previous one's session. No API renamed or removed; existing scenes load unchanged. Not validated on the headset. |
| `1.0.0-RC6-advance.8` | 2026-12-12 | GodotVR `605459a` | Sixth release candidate (pre-release, KIT-33) of `advance.8`, on the player's avatar: fork issue #75 (`GXDKPlayerAvatar.mode` is the one choice of what is drawn, the GXDK hands, the IK arms or the full body, in the editor and in game; the hands hide through `GXDKCollisionHand.set_visuals_hidden_by()`, patch P36, without writing what they save; KIT-41) and #76 (IK arms and full body: an elbow that points from where the hand is and does not flip, shoulders that follow the reach, a soft full reach, no forearm jump when the wrist turns, and hips that go down so planted feet do not slide; `GXDKArmPose`; KIT-42). New properties have defaults and existing ones keep their meaning, so saved scenes load unchanged. The chest does not follow the hands yet. Not validated on the headset. |
| `1.0.0-RC5-advance.8` | 2026-12-11 | GodotVR `605459a` | Fifth release candidate (pre-release, KIT-33) of `advance.8`, all on the "GXDK Finger Poses" dock: fork issue #71 (every finger editable in every final pose), #72 (a handle per phalanx and per phalanx roll, a *Handles* option and *Focus view*, KIT-39), #73 (the hand mesh's skin weights computed again from the finger bones, `GXDKHandSkin` saved as a file of the game and applied by `GXDKPlayerAvatar` through `GXDKHandProfile.hand_skin`; the imported model is never changed; tuned against the kit's GXDK hand, KIT-40) and #74 (with IK arms or a full body the GXDK hands stay hidden in the editor too). Additions, no change of behaviour without a hand skin. Not validated on the headset. |
| `1.0.0-RC4-advance.8` | 2026-12-08 | GodotVR `605459a` | Fourth release candidate (pre-release, KIT-33) of `advance.8`: fork issues #67 and #68, the **"GXDK Finger Poses" dock** and `GXDKHandProfile` (controller finger poses per hand model, per-phalanx roll, a copy from rest for thumbs that fold into a hook, an optional thumb up; patches P34 and P35, KIT-36, KIT-37, user manual with screenshots), and #69, the avatar's arms lengthened through the skin so the hand and fingers no longer shear (`GXDKBoneStretch`, KIT-38). Without a hand profile the fingers behave as before. Hand size in `FULL_BODY` is left for #70. Not validated on the headset. |
| `1.0.0-RC3-advance.8` | 2026-12-08 | GodotVR `605459a` | Third release candidate (pre-release, KIT-33) of `advance.8`: fork issue #65 (patch P33, a hand that holds a `Control` or another non-3D node no longer loses its `GXDKPickup`) and #64, the grab pose tool's edit mode, Apply and Reset, viewport handles (KIT-35), the solver measuring the object's visible meshes and a user manual with screenshots; additions to the grab pose scripting API, no change of behaviour. Not validated on the headset. |
| `1.0.0-RC2-advance.8` | 2026-12-05 | GodotVR `605459a` | Second release candidate (pre-release, KIT-33) of `advance.8`: the **body inventory** (fork issue #63, KIT-34): sections, slots on the hips, back, chest or shoulders that follow the full-body avatar or a torso estimated from the head, the pull gesture as a hand focus function, a 2D view whose every part's background is customisable, snap zones and items that cannot be dropped, saving to a `Dictionary`, a showroom station. Additions to existing pieces, no change of behaviour: the desktop simulator's key `B` and `next_body_slot()`; the showroom's player has a `GXDKInventoryHand` on each hand and a `BodyInventory`. A 3D view is left for #62. Not validated on the headset. |
| `1.0.0-RC1-advance.8` | 2026-12-02 | GodotVR `605459a` | Release candidate (pre-release, KIT-33) of `advance.8`: fork issue #61 (patch P32, the teleport also pauses movement providers the game adds by code) and the game and maintenance skills brought up to date with every closed issue. Not validated on the headset. |

## How to publish one

1. `main` clean and up to date with `origin/main`; `check.py --tests --gpu` (on a desktop with a
   GPU, KIT-54) and `check_docs.py` without failures (skills `gxdk-check` and `gxdk-docs`).
2. Set `version` in `plugin.cfg` to the tag (`version="<tag>"`, KIT-29), add the row above and
   mention the version in the "GXDK Advance" section of `README.md`. Commit and push.
3. An annotated tag on that commit, pushed:

   ```powershell
   git tag -a <tag> -m "GXDK Advance <tag>"
   git push origin <tag>
   ```

4. The addon's zip, already with Godot's path `addons/gxdk_advance/` (without `.claude/`,
   `.github/` or `CLAUDE.md`, which
   are for maintaining the kit). `core.autocrlf=false` keeps every file as committed (LF): on
   Windows, without it, `git archive` writes the `.md` files, `LICENSE` and `.gitignore` with CRLF
   (`.gitattributes` only pins the Godot files). Do the same when a game copies a tag with
   `git archive`.

   ```powershell
   git -c core.autocrlf=false archive --format=zip --prefix=addons/gxdk_advance/ -o "$env:TEMP\gxdk-advance-<tag>.zip" <tag> -- . ':!.claude' ':!.github' ':!CLAUDE.md' ':!.pre-commit-config.yaml'
   ```

5. The release, with English notes (changes against upstream and what is pending validation). A
   release candidate (KIT-33) goes out with `--prerelease` instead of `--latest`:

   ```powershell
   gh release create <tag> "$env:TEMP\gxdk-advance-<tag>.zip" --repo lone101/godot-xr-development-kit-advance --latest --title "GXDK Advance <tag>" --notes-file <notes.md>
   ```

Careful: `gh` without `--repo` resolves to BastiaanOlij (the fork's parent on GitHub), not this
repository.
