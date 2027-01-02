# GXDK Advance

Fork of [Godot XR Development Kit](https://github.com/GodotVR/godot-xr-development-kit) for
intensive use in production (Meta Quest 3, Godot 4.8, Mobile renderer and Jolt). It is up to date
with GodotVR `605459a`. The fork's documentation starts at [index.md](index.md) →
[DOC/](DOC/index.md), and GXDK's original text stays intact [below](#godot-xr-development-kit-gxdk).

## Install

1. Download `gxdk-advance-<tag>.zip` from the
   [releases](https://github.com/lone101/godot-xr-development-kit-advance/releases) and unzip it
   into the game's root. It creates **`addons/gxdk_advance/`**, the kit's folder since
   `1.0.0-dev3-advance.7` (KIT-29). In PowerShell, from the game's root:

   ```powershell
   Expand-Archive "$env:USERPROFILE\Downloads\gxdk-advance-<tag>.zip" -DestinationPath .
   ```

2. Commit `addons/gxdk_advance/` with the game (KIT-30). The zip leaves out the files for
   maintaining the kit; a tag can also be copied from a clone of this repository with the
   `git -c core.autocrlf=false archive --prefix=addons/gxdk_advance/` command of
   [releases](DOC/changes/releases.md#how-to-publish-one).
3. Open the project, enable **"GXDK Advance"** in Project Settings > Plugins (it shows the
   release's version) and restart the editor.
4. Use **Jolt**: Project Settings > Physics > 3D > Physics Engine = "Jolt Physics". The kit is
   tuned for it and the plugin warns if the project uses another engine (P13).
5. With Claude Code, import the skills for games from `addons/gxdk_advance/skills/`
   ([below](#skills-for-games) and [skills/README.md](skills/README.md)).

To update, on a branch of the game: delete `addons/gxdk_advance/`, unzip the new release and
review the diff. A **git submodule** pinned to a tag
(`git submodule add https://github.com/lone101/godot-xr-development-kit-advance addons/gxdk_advance`,
then `git -C addons/gxdk_advance checkout <tag>`) also works, but it brings the files for
maintaining the kit into the game (`.claude/`, a `CLAUDE.md` about changing the kit, `.github/`,
`tests/`).

## Install instead of the original GXDK

GXDK Advance is a fork of GXDK with the same classes (`GXDK*`, `class_name`): both kits **cannot
be in the same project**, Godot would find every class twice. Remove the original
(`addons/godot-xr-development-kit/`, or its submodule) and install GXDK Advance as above; then
migrate the game's paths ([next section](#migrating)). The API and the defaults are upstream's;
what changes in behaviour is in the [core patches](DOC/changes/core-patches.md) and the
`gxdk-migrate` skill.

## Migrating

From the original GXDK, or from GXDK Advance up to `1.0.0-dev3-advance.6` (both in
`addons/godot-xr-development-kit/`), on a branch of the game and with the editor closed:

1. Delete `addons/godot-xr-development-kit/` and unzip the new release (it creates
   `addons/gxdk_advance/`).
2. Preview the path changes with the migration tool, which comes with the kit (only Godot is
   needed):

   ```powershell
   godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd -- --dry-run
   ```

3. Run it without `--dry-run` to rewrite `res://addons/godot-xr-development-kit/` as
   `res://addons/gxdk_advance/` in the game's scenes, resources, scripts (`.gd` and `.cs`),
   shaders, `.cfg` files and `project.godot` (autoloads and enabled plugins). It skips `.godot/`
   and the kit's folders, and warns about the old folder if it is still there, about mentions
   without `res://` to check by hand, about text files that are not valid UTF-8 (left untouched:
   fix them by hand) and about binary resources (`.scn`, `.res`...) to open and save again in the
   editor. Errors about the old folder printed after the report come from the game's
   `project.godot` loading before it is migrated.

   ```powershell
   godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd
   ```

4. Delete the game's `.godot/` folder (the import cache, with the old paths), open the editor,
   enable "GXDK Advance" in Project Settings > Plugins if it is off, and restart it.

`godot` is the Godot 4.8 executable (on Windows, the `_console.exe` one shows the report). The same
tool is in the editor, in **Project > Tools > "GXDK Advance: Migrate Paths from GXDK..."**: it
shows what would change, rewrites it when confirmed and restarts the editor (save first). Use it
when the plugin is already enabled.

**By hand:** replace `res://addons/godot-xr-development-kit/` with `res://addons/gxdk_advance/` in
the same files with any search and replace (the `gxdk-migrate` skill has a PowerShell snippet). A
scene's `ext_resource` that carries a `uid=` already finds the kit's file by UID, even with the
old path; `preload()`s, paths without a UID, autoloads and the enabled plugin in `project.godot`
do not, so they have to be rewritten. More in
[installing and migrating](DOC/changes/install-and-migration.md).

## Changes against the original

**Core patches** (details in [core-patches.md](DOC/changes/core-patches.md)):

| Patch | What changes |
|---|---|
| P1 | `GXDKRaycastBody` accepts CSG floors. |
| P2 | `GXDKUI2Din3D` no longer fails with a null material. |
| P4 | `GXDKStaging`: configurable loading screen logo, splash, texts and icon. |
| P5 | `GXDKStaging`: option to always show the loading screen, with a minimum time. |
| P6 | `GXDK` removes the collision exception of a freed body (it used to leave a null every frame). |
| P7 | `GXDKPickup`: a grabbed `PhysicalBone3D` turns with the hand. |
| P8 | `GXDKCollisionHand`: finger poses join the target override system. |
| P9 | `plugin.gd` registers the editor's "GXDK Grab Pose" dock. |
| P10 | CI really runs gdlint and only fails with warnings that are new against GodotVR. |
| P11 | `GXDKUI2Din3D` recomputes nothing every frame with a `custom_material`. |
| P12 | `GXDK`: the collision exception timer no longer skips pairs when erasing. |
| P13 | `plugin.gd` warns in the editor if the project does not use Jolt. |
| P14 | `GXDKGrabPoint` and `GXDKRigidBodyBehaviour` warn if their `RigidBody3D` can't sleep. |
| P15 | `GXDKPickup` honours what `_xr_custom_pickup_handler` returns, also with a locomotion handler. |
| P16 | `GXDKPickup` no longer breaks when a plain `Node` sits under the `XROrigin3D`. |
| P17 | `GXDKTeleport` ignores its button while disabled, so it no longer starts by itself when enabled again. |
| P18 | `GXDKPickup.get_closest_body()`: what the hand would grab now. |
| P19 | `GXDKStageBase`: a stage run without staging (F6, tests) changes scene with `load_scene()`; `is_staged()`. |
| P20 | `GXDKLocomotionHandler`: one movement at a time. Priorities and `request_control()`; climbing and teleport pause the other providers, and `locomotion_enabled` stops them all. |
| P21 | `GXDKSnapZone`: ghost preview of where the held object will snap, an initial body and a delay before recapture. |
| P22 | `GXDKTeleport`: fixed spots with a facing (`GXDKTeleportSpot`), no-go areas by group or layer, a straight line instead of the arc, and the spot of the last teleport. |
| P23 | Hand inspector: `GXDKPointer.get_focused()`, `GXDKCollisionHand.get_target_overrides()` and the debugger's "GXDK Hands" tab in `plugin.gd`. |
| P24 | `GXDKPickup`: the axis locks of a `GXDKGrabBehaviour` on what it holds. |
| P25 | `GXDKCollisionHand`: inputs set from code (`set_virtual_input()`) combined with the controller's, and an aim ray (`aim_transform`) that `GXDKPointer` and `GXDKTeleport` follow. |
| P26 | `GXDKStartXR` and `GXDKStaging`: passthrough (`enable_passthrough`, `start_in_passthrough`) with transparent environments while it is on. |
| P27 | Gravity in any direction: the body's `up_direction` follows gravity, the body turns over under gravity upside down, `GXDKRaycastBody` sees a wall under the feet as floor and pushes off a slope along its global normal, and `GXDKPhysicalMovementHandler` turns the body around its own up (the axis it turns the origin back around) instead of world Y. |
| P28 | Plugin identity: `plugin.cfg` says "GXDK Advance" with the release's version, and the kit installs in `addons/gxdk_advance/` (every `res://` path rewritten; `rewrite_paths.py` does the same to upstream before each merge). |
| P29 | `plugin.gd` adds "GXDK Advance: Migrate Paths from GXDK..." to Project > Tools (the path migration tool of `tools/`). |
| P30 | `GXDKPickup`'s highlight goes through `GXDKHighlight`, shared with the long reach and the cues, so overlapping highlights do not restore or wipe each other. |
| P31 | `GXDKTeleport` ignores a press (and its release) during its fade, which started an aim that the end of the fade broke. |
| P32 | `GXDKTeleport` also turns off, during an aim, the movement providers a game adds by code under its hand. |
| P33 | `GXDKPickup.get_pickup()` no longer fails (leaving the hand without its pickup) when a hand holds a `Control` or another node that is not a `Node3D`. |
| P34 | `plugin.gd` registers the editor's "GXDK Finger Poses" dock. |
| P35 | `GXDKFingerPoses` gets `thumb_metacarpal_twist`, a turn of the thumb's metacarpal about itself (the twist of opposition), applied by `GXDKFingerPosesModifier3D`. |
| P36 | `GXDKCollisionHand.set_visuals_hidden_by()`: another node (the player avatar's arms or body) draws the hand, so its mesh and ghost hand hide without writing `show_hand_mesh` or `enable_ghost_hand`, in the editor and in game (KIT-41). |
| P37 | `GXDKLoadingScreen` puts its spinning logo straight while the editor saves, so neither its scene nor a game's scene keeps the turn (KIT-43). |
| P38 | `GXDKFrameLimitedSubViewport` does not save `render_target_update_mode`, which it rewrites every frame (KIT-43). |
| P39 | `GXDKTeleport` keeps its aiming ray a pure rotation: with a scaled hand it logged `Basis must be normalized` every frame and scaled the ray (KIT-43). |
| P40 | `GXDKUI2Din3D.always_on_top` / `render_priority` and `GXDKPointer.laser_on_top` / `laser_render_priority`: a menu, its laser and its dot drawn over the geometry, without a depth test (off by default, fork issue #79). |
| P41 | A `GXDKCollisionHand` freed in game removes its collision exception from the player's body, which kept its RID and logged an engine error every frame. |
| P42 | `GXDKStaging.minimum_loading_screen_time` counts engine time, like the fades, instead of the wall clock (fork issue #81). |
| P43 | The per-frame physics queries of `GXDKPickup`, `GXDKSnapZone`, `GXDKRaycastBody`, `GXDKPhysicalMovementHandler`, `GXDKTeleport` and `GXDK.check_body_collision()` use Godot 4.8's allocation-free `*_into()` and set their exclusions and radii only when they change (fork issue #83). |
| P44 | The hand scripts (`GXDKFingerPosesModifier3D`, `GXDKHandModifier3D`, `GXDKCollisionHand`) look bones up in tables built when the skeleton changes instead of matching bone names every frame; same poses and collision shapes, bit for bit, at about half the cost (fork issue #84). |
| P45 | Idle components cost (almost) nothing: `GXDKPickup` wakes the `GXDKGrabBehaviour` of what it takes, which no longer runs every frame on every grabbable, and `GXDKSnapZone` writes its captured body only when it moves, so what touches it can sleep (fork issue #87, KIT-51). |
| P46 | 2D-in-3D panels: `GXDKFrameLimitedSubViewport.update_on_change` renders only when the content changes (and `request_update()`), off by default; `GXDKUI2Din3D` shares one generated shader per variant and follows the viewport's size by its signal. The virtual keyboard and the inventory view render on change (fork issue #88, KIT-52). |
| P47 | `GXDKStaging.load_with_sub_threads` (off by default: with Godot 4.8 and a GPU it can hang, fork issue #91) loads a stage's dependencies on several cores, and `GXDKLoadingScreen` processes only while visible, so it does no work during play (fork issue #89). |
| P48 | `GXDKBoneVisualiser` frees the visuals of removed bones (and no longer adds a node every other frame), and redraws only when the skeleton updates, also in the editor; `GXDKMovementProvider._process_locomotion()` stays virtual, not `@abstract` (fork issue #90, KIT-53). |
| P49 | When the head goes into a wall, `GXDKPhysicalMovementHandler.player_head_collision_mode` chooses the black fade (default), a fade to the real world through passthrough, or pushing the player back; the fade shows an arrow to where to move (fork issue #92, KIT-55). |
| P50 | A player body rolled around the gaze or upside down (zero g): `GXDKPlayerAvatar`'s `IK_ARMS` torso, `GXDKInventoryView` and the fade's message follow the body's up instead of the world's; the desktop simulator rolls the head with `Q`/`E` (fork issue #94, KIT-56). |
| P51 | Pull to release: `GXDKSnapZone.grab_locked` keeps a grabbed captured body in place (a welded panel) and `pull_release_distance` makes the hand pull it that far before it comes free into the same hand; `GXDKPickup` holds it meanwhile without climbing it (fork issue #95, KIT-57). |
| P52 | Pull to release with both hands: `GXDKSnapZone.pull_hands_required = 2` counts the pull only while both hands hold the body (the smaller of their pulls), tells a lone hand with `pull_needs_more_hands` and a `GXDKCues` double pulse, and lets the body go into both hands (fork issue #96, KIT-58). |
| P53 | The player rests on the floor: `GXDKRaycastBody.compensate_gravity` (on) cancels gravity while the floor holds the body, so the PID no longer rests it 0.19 m below the floor at 60 Hz (0.16 m at 72 Hz); **the eyes are that much higher than before** (fork issue #97). |
| P54 | `GXDKSeatAnchor`: seats or places the player at a marker, facing its −Z with the eyes at `eye_height`, after a steady head pose; `release()` gives it back (fork issue #98). |
| P55 | `GXDKLocomotionHandler.body_locked` / `hold_body()`: the body stays where the game puts it (no gravity, drag, providers, raycast body or physical movement) (fork issue #99). |
| P56 | `GXDKTeleport.follow_locomotion_enabled` (off by default) and never while the body is held; `GXDKLocomotionHandler.get_locomotion_handler()` accepts any node below the body (fork issue #100). |
| P57 | `GXDKMantleMovement.get_last_handhold()`: the handhold the last mantle climbed from (fork issue #101). |
| P58 | `GXDKHandZone.min_speed`: only the time the hand moves counts (stroking, rubbing); `get_hand_speed()` (fork issue #102). |
| P59 | `GXDKDesktopSimulator.disabled_path_prefixes` and `activation_filter`: decide before it activates, with the starting scene's path (fork issue #103). |
| P60 | "Couldn't locate head tracker!" is an error only while XR runs; without XR, one warning (fork issue #104). |
| P62 | `GXDKPickup.late_grab_time` (0.2 s): a hand that closes a moment before it gets to something still grabs it; 0.0 keeps the old behaviour; `cancel_late_grab()` (fork issue #112). |
| P63 | A held body that leaves the physics space (`PROCESS_MODE_DISABLED`, removed from the tree) no longer logs two script errors per physics tick: `GXDKPickup` drops it, with `dropped` as usual (fork issue #113). |
| P64 | `Engine.time_scale = 0` no longer leaves the hands, the player, what is held and the avatar's arms in NaN: nothing divides by a delta of 0, and `GXDKArmsModifier3D` never takes a hand that is not finite (fork issue #114). |
| P65 | `GXDKStaging.is_loading()`: whether a stage switch is under way, fades included, so a game does not pause the tree in the middle of one (fork issue #116). |
| P66 | `GXDKPickup` puts the hand on its grab point and keeps it there while held, however far the physical hand was from the controller when grabbing (that gap stayed until the release, with the fingers into the object); the object goes to where the controller puts it in 0.1 s instead of jumping (fork issue #117). |

**New components** (English API with the `GXDK` prefix):

| Where | What |
|---|---|
| `body/` | Player body: two-bone IK arms (lengthened through the bones' skin scale of Godot 4.8, so the hand and fingers never shear, #69, #86), full body (standing, seated or automatic), fingers driven by the controllers (thumb half closed by proximity, index by the trigger, the rest by the grip), shape grab, forearm collision, the head hidden without scaling the bone and a shadow with a head, and height and arm calibration (`GXDKBodyCalibration`). `GXDKPlayerAvatar.mode` is the one choice of what is drawn — the GXDK hands, the IK arms or the full body — in the editor and in game (KIT-41, #75). Elbows that point from where the hand is without flipping, shoulders that follow the reach, soft full reach, and legs whose hips go down so planted feet do not slide (KIT-42, #76). The hands' size on top of the model's (`body_hand_scale`, `arms_hand_scale`), uniform about the palm, so grabs and the fingertip stay in place (#70). Rest data, bone indices and finger pose tables kept between frames, and the hand's collision shapes moved only past 0.5 mm or 0.5° (KIT-49, #85). ([body extension](DOC/body/index.md)). |
| `components/cues/` | Haptics, sound and highlight on pointing, grabbing, using, snapping, pulling out of a snap zone (and "it needs both hands") and handle limits and detents, set up in the inspector (`GXDKCues`). |
| `components/buttons/`, `player/interaction_functions/` | Physical buttons pressed with the fingertip and touching 2D UI in 3D with the index tip, with controllers or hand tracking (`GXDKPressButton`, `GXDKFingertipTouch`). |
| `components/ui/keyboard/` | Virtual keyboard and number pad that type into the focused `LineEdit` or `TextEdit`, with the pointer or the fingertip, fixed or following the player (`GXDKVirtualKeyboard`, `GXDKVirtualKeyboard3D`). |
| `hands/` | Tracked hands: pinch to grab or press with hysteresis, an aim ray for the pointer and the teleport, and signals for hand poses defined as resources (`GXDKTrackedHandInput`, `GXDKHandPoseSignals`, `GXDKHandShape`). |
| `components/ui/` | A panel on the wrist that shows when the palm faces the head (`GXDKWristPanel`). |
| `components/handles/` | Handles, knobs and pulls for doors, drawers and levers (`GXDKHandle`, `GXDKHandleJoint`), with a lever that turns, a trigger toggle and an optional handhold when locked. |
| `player/components/` | A marker that seats or places the player, facing it with a given eye height, and holds the body there (`GXDKSeatAnchor`). |
| `player/movement_providers/` | Walking (`GXDKWalkMovement`), climbing up over a ledge (`GXDKMantleMovement`) and moving by pulling the world with the hands, turning and scaling it with two (`GXDKWorldPullMovement`). |
| `player/interaction_functions/` | The trigger reaches what the hand holds: a gun, a torch, a spray (`GXDKHeldAction`). |
| `components/decorators/` | How a held object moves: position and rotation locks, scaling with two hands, throw tuning and throw help towards marked targets (`GXDKGrabBehaviour`). |
| `player/interaction_functions/` | Selecting by looking: dwell with a progress ring on menus, buttons and objects, with the eyes or the head (`GXDKGazePointer`). |
| `player/interaction_functions/`, `components/decorators/` | Long reach: aim at a grabbable and take it from afar, flying to the hand or held at range (`GXDKLongReach`, `GXDKReachable`). |
| `player/interaction_functions/` | One function per hand at a time: grabbing wins over the pointer, the fingertip over a button or a panel wins over grabbing, no pointer or teleport while holding, the laser only on UI, and a lock for menus (`GXDKHandFocus`). |
| `effects/vignette/` | Comfort vignette while moving or turning with artificial locomotion, without wiring (`GXDKComfortVignette`). |
| `debug/` | Desktop simulator to play without a headset: free camera, simulated controllers, linked hands for two-hand pulls, head roll, analog triggers, capacitive touches, simulated hand tracking with hand shapes and a pinch, and screenshots (`GXDKDesktopSimulator`, `GXDKFreeCamera`, `GXDKSimulatedHand`). Awake body counter (rigid bodies and ragdoll bones) in the debugger's monitors, also on the Quest (`GXDKPhysicsMonitor`). What each hand points at, would grab, holds and snaps, in a "GXDK Hands" debugger tab and in the headset (`GXDKHandInspector`). |
| `editor/grab_pose/`, `hands/poses/` | Grab pose tool in the editor: an edit mode where the object stays still and the hand is edited, one click rests the palm on the object's visible mesh, the fingers close by themselves until they touch it (`GXDKFingerPoseSolver`, `GXDKGrabSurface`), handles move the pick point and each finger, and Apply saves (Reset goes back). Stored in the `GXDKGrabPoint` ([user manual](DOC/features/grab-pose-manual.md), [grab pose tool](DOC/features/grab-pose-tool.md)). Also by script, without the dock: `GXDKFingerPoseSolver.solve_grab_point()`. |
| `editor/finger_pose/`, `body/gxdk_hand_profile.gd`, `body/gxdk_finger_copy.gd`, `body/gxdk_hand_skin.gd` | Finger pose tool in the editor: the controller finger poses of one hand model (the GXDK hand or an avatar's), seen on the model with the game's own code in each controller state (hand at rest, fist, index on the trigger, trigger pressed, grip, thumb on the buttons, holding), a first proposal for the hand, sliders and handles (per finger, per phalanx and per phalanx roll), a button that centres the 3D view on the edited hand, a per-pose Apply, Reset, mirrored hands and a check for fingers into each other or into the palm. Saved in a `GXDKHandProfile` (its poses, the roll of each phalanx, which fixes twisted avatar thumbs, a copy from rest for thumbs that rest far from the GXDK one and fold into a hook, and an optional thumb up) that `GXDKPlayerAvatar` uses. Optionally, the hand mesh's skin weights computed again from the finger bones (`GXDKHandSkin`, a file of the game; the imported model is not changed) ([user manual](DOC/features/finger-pose-manual.md)). |
| `staging/` | What happens when the app loses input focus (the system menu, the headset taken off): signals for the game's pause menu, hidden hands and an optional pause of the tree (`GXDKFocusPause`) ([staging](DOC/features/staging-and-loading.md)). |
| `staging/mixed_reality/` | Mixed reality without vendor plugins: passthrough helpers (`GXDKPassthrough`) and the real room's planes, mesh and spatial anchors from Godot's OpenXR spatial entities, with optional colliders (`GXDKRoom`, `GXDKRoomPlane`, `GXDKRoomAnchor`) ([mixed reality](DOC/features/mixed-reality.md)). |
| `samples/showroom/` | Showroom: one stage with a complete player and a station per component, made of primitives, each with a sign and a teleport spot. Open it with F6, on the PC with the desktop simulator or on the Quest, to try everything by hand ([showroom](DOC/features/showroom.md)). |
| `components/inventory/` | Body inventory: sections, slots on the hips, back, chest or shoulders (following the full-body avatar or a torso estimated from the head), the pull gesture, a 2D view with a customisable style, or a 3D one with the items in miniature (#62), to choose with the other hand, the fingertip or the laser, items placed in snap zones or that cannot be dropped, and saving (`GXDKInventory`, `GXDKBodyInventory`, `GXDKBodySlot`, `GXDKInventoryHand`, `GXDKInventoryView`, `GXDKInventoryView3D`). |
| `misc/` | Physics layer convention with constants (`GXDKPhysicsLayers`). |
| `tools/` | Path migration tool: moves a game from `addons/godot-xr-development-kit/` to `addons/gxdk_advance/`, from the command line or Project > Tools ([migrating](#migrating)). |
| `tests/` | Headless test bench (`check.py --tests`) with a sample mannequin generated with Meshy, and performance measurements in `tests/bench/`. Godot does not import it (`.gdignore`). |

**Releases:** `1.0.0-dev3-advance.N` with the addon in a zip; `1.0.0-dev3-advance.7` is the first
full (non-pre-release) one, `1.0.0-RC7-advance.8` the first for Godot 4.8 (KIT-43) and
`1.0.0-RC8-advance.8` brought the 4.8 optimizations (#81-#90); `1.0.0-RC9-advance.8` fixed its
stage load that hung with a GPU (#91), `1.0.0-RC10-advance.8` added what happens when the head
goes into a wall: push back, or a fade with an arrow, to black or to the real world (#92), and
`1.0.0-RC11-advance.8` a player rolled or upside down in zero g (#94) and pieces torn off by
hand out of a snap zone (pull to release, #95), `1.0.0-RC12-advance.8` big pieces that need
both hands to come off (#96), `1.0.0-RC13-advance.8` the player resting on the floor (eyes about
16 cm higher at 72 Hz), seats and holding the body (#97-#104), `1.0.0-RC14-advance.8` the
hands' size of the full body and the IK arms (#70) and a 3D inventory view (#62),
`1.0.0-RC15-advance.8` finger poses of their own in each controller state and
fixes of the finger pose dock (#105-#108), `1.0.0-RC16-advance.8` a fade that
covers the view away from the camera, an explicit simulator `activate()` that stays and each
finger's source next to its sliders (#109-#111), `1.0.0-RC17-advance.8` a hand
that closes a moment early still grabbing, a held object that is disabled or removed let go and
no NaN avatar with `Engine.time_scale = 0` (#112-#114), `1.0.0-RC18-advance.8`
`GXDKFocusPause`, to pause when the system menu opens or the headset comes off (#116), and
`1.0.0-RC19-advance.8`, the latest, the hand kept on its grab point while held (#117)
([releases](https://github.com/lone101/godot-xr-development-kit-advance/releases),
[notes](DOC/changes/releases.md)). The P1, P2 and P6 fixes are proposed to GodotVR in
[#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136); nothing else is sent to the
original (KIT-20): bugs and improvements go to the
[fork's issues](https://github.com/lone101/godot-xr-development-kit-advance/issues).

**CI:** besides upstream's static checks, every push to `main` and pull request runs the
headless test bench on Godot 4.8 (`.github/workflows/test_bench.yml`, KIT-27), with the scene
tests four at a time and the host's import cached (KIT-46). The tests that need a window and a GPU
(`check.py --gpu`, KIT-54) run on the desktop before each release.

**Decisions** of the fork, numbered `KIT-n`, in [decisions.md](DOC/changes/decisions.md). Among them,
KIT-09: enabling physics by zones does *not* save time with Jolt, so it is not done. Whatever has
only been tested without a headset is pending validation on the Quest
([list](DOC/changes/decisions.md#pending-validation-on-the-headset)).

**To change the kit with AI:** [CLAUDE.md](CLAUDE.md) and the skills in `.claude/skills/`.

### Skills for games

**To use the kit from a game with Claude Code:** `gxdk-*` skills in [skills/](skills/README.md)
(player and staging, grab and handles, avatar, locomotion, body inventory, no headset and
migration; KIT-18). They
travel with the addon (`addons/gxdk_advance/skills/`, which Godot does not import), but
Claude Code **does not load them from `addons/`**: they have to be in the game's `.claude/skills/`.
From the game's root, in PowerShell, link them with one junction per skill (they update with the
kit):

```powershell
New-Item -ItemType Directory -Force .claude/skills | Out-Null
Get-ChildItem addons/gxdk_advance/skills -Directory | ForEach-Object { New-Item -ItemType Junction -Path ".claude/skills/$($_.Name)" -Target $_.FullName -Force | Out-Null }
```

or copy them (`Copy-Item addons/gxdk_advance/skills/gxdk-* .claude/skills/ -Recurse -Force`).
With the kit as a submodule, or after cloning the game, create the junctions again: git does not
store them as links (better to add them to the game's `.gitignore`). The skills were renamed to
English in `1.0.0-dev3-advance.2`: recreate the junctions if you linked the old Spanish names.

---

# Godot XR Development Kit (GXDK)

> [!IMPORTANT]
> This development kit is the spiritual successor to [Godot XR Tools](https://github.com/godotvr/godot-xr-tools).
> It does not have feature parity with XR Tools and likely won't until a few releases have been made.
> It also approaches a number of things structurally different from XR Tools.
>
> Check the demo branch for a demo showcasing current features.

This repository contains a number of support files and support scenes that can be used together with the various AR and VR interfaces for the Godot game engine.

![GitHub forks](https://img.shields.io/github/forks/GodotVR/godot-xr-development-kit?style=plastic)
![GitHub Repo stars](https://img.shields.io/github/stars/GodotVR/godot-xr-development-kit?style=plastic)
![GitHub contributors](https://img.shields.io/github/contributors/GodotVR/godot-xr-development-kit?style=plastic)
![GitHub](https://img.shields.io/github/license/GodotVR/godot-xr-development-kit?style=plastic)

## Versions

Official releases are tagged and can be found [here](https://github.com/GodotVR/godot-xr-development-kit/releases).

The following branches are in active development:

|  Branch  |  Description                  |  Godot version  |
|----------|-------------------------------|-----------------|
|  main    | Current development branch    |  Godot 4.6+     |
|  demo    | Demo project for GXDK         |  Godot 4.6+     |

> [!IMPORTANT]
> CI for release builds run through tags on the `demo` branch of this repository.
> CI on the `main` branch purely applies formatting checks.

## How to use

Documentation for this plugin will become available at a later date when the plugin is more complete.
For now check out [the demo branch](https://github.com/GodotVR/godot-xr-development-kit/tree/demo) in this repository.

## Installation

> [!Warning]
> At this point in time there are no stable releases of this plugin yet.
> Some of the information presented below only applies once a stable release is available.

### Godot Asset Store

Stable releases of this plugin can be found in the Godot Asset Store which is accessible from inside of the Godot IDE.
Simply search for `Godot XR Development Kit`, download the plugin and install it.

> [!Note]
> The store page is not live yet!

### GIT

If you use git for source control of your project, you can submodule Godot XR Development Kit. Godot XR Development Kit must be placed in a specific location.
Open a command prompt and in the root of your Godot project execute:

```
mkdir addons
cd addons
git submodule add https://github.com/GodotVR/godot-xr-development-kit
```

If you require a specific version of this plugin, cd into the `godot-xr-development-kit` folder and use `git checkout` to switch to the correct tag or commit.

### Downloading from Github

You can download a stable release from the releases page or use the download option in the `<> Code` dropdown menu on the main Github page.

Manually create the `addons/godot-xr-development-kit` folder in your project and unzip the contents of Godot XR Development Kit into that folder. 

### Enabling the plugin

Note that you can enable this plugin from within the project settings window after installing it.
While care is taken that the functionality within this plugin will work even when not enabled, enabling the plugin will activate various editor features.

## Upgrading to a new version of this plugin

When upgrading this plugin to a newer version, simply replace the contents of the `addons/godot-xr-development-kit` folder with the new version.
If you've submoduled the plugin, simply pull a new version by executing:
```
cd addons/godot-xr-development-kit
git pull origin main
```

> [!NOTE]
> It's best to do this when Godot is NOT running! 

## Demo

This repository contains a demo project that can be found in [the demo branch](https://github.com/GodotVR/godot-xr-development-kit/tree/demo).
A full project can be downloaded from the releases page.

To obtain the latest version we recommend using git from the command line, this will pull in submodules correctly:
```
git clone -b demo --recurse-submodules https://github.com/GodotVR/godot-xr-development-kit
```

## Licensing

Code in this repository is licensed under the MIT license.
Images are licensed under CC0 unless otherwise specified.

See `LICENSE` for the full license.

### Complying with the license

If you use Godot XR Development Kit in your project, this license must be accessible to your end users either by reproducing it in a credits/about screen or included as a distributed file.

## Contributing

We welcome meaningful contributions to this repository but do ask people to consider that we are a small team that may not be able to review your work in a timely manner.

Before contributing it is always appreciated to discuss changes first either by raising an issue or joining the XR channel on Godots official Discord server.

## About this repository

This repository is primarily maintained by:
- [Bastiaan Olij](https://github.com/BastiaanOlij/)
- [Malcolm Nixon](https://github.com/Malcolmnixon/)

For further contributors please see `CONTRIBUTORS.md`

> As a successor to the original Godot XR Tools, all original contributors are credited.
