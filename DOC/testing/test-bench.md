# Headless test bench

> **When to read:** you are going to check without a headset a change in `body/`, the GXDK hands,
> `GXDKStaging`'s loading screen, locomotion, handles or the core, or add a new test.
> **Sources:** `tests/` (KIT-05), `.claude/skills/gxdk-check/check.py`,
> `.github/workflows/test_bench.yml` (KIT-27), simulated time (KIT-45).

## Where it is and how to run it

- **`tests/`** at the repository root, with `.gdignore`: inside
  `addons/gxdk_advance/` Godot does not import it, so a game that uses the kit loads
  neither the tests nor their models.
- They run in the **host project** that `check.py` sets up: the kit in
  `res://addons/gxdk_advance/` and `tests/` copied to `res://tests/` (without
  `.gdignore`). That is why the tests use `res://tests/...` paths and do not version `.uid` files
  (the host is disposable and the scenes point to the scripts by path).
- Each `tests/test_*.tscn` is a node with its script: it sets up what it needs, prints
  measurements, ends with `OK <name>` or `FAIL <name>: <reasons>` and exits with code 0 or 1.

```powershell
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --tests
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --tests finger
```

The first runs them all (about 3 to 4 minutes in total with the import on the desktop on 2026-12-13, with 4 jobs; about 6 one by one, `--jobs 1`; 16 minutes in real time before KIT-45); the second, only those
containing `finger`. Each test's log stays in `<output>/<scene>.tscn.log`, and its line in the
output ends with how long it took. To launch one by hand, with arguments or with screenshots
(without `--headless`), on the host `check.py` leaves:

```powershell
& "C:/GODOT/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe" --xr-mode off --fixed-fps 60 --resolution 960x720 --path "<output>/host" res://tests/test_avatar_modes.tscn -- -1 "<screenshots folder>"
```

### Tests at once and the import

The scene tests run **in a pool of Godot processes** (KIT-46, fork issue #82): `--jobs N` of
them at once, by default the CPUs with at most 4 (`--jobs 1` runs them one by one, as before).
Each test is still its own process, because the tests share `XRServer`'s trackers and other
global state. They only read the imported host and each one writes its own log and its own
`user://` files (every test uses its own file names there), so they do not clash; the host has
no file log (`debug/file_logging/enable_file_logging.pc=false`), which they would all rotate and
write at once. On simulated time the load does not change the results. The lines come out in the
order of the names, whatever order the tests end in, each with its own time (longer than alone,
since they share the CPU), and the summary says how many jobs ran. The editor tests run one at a
time, because they change the host's `project.godot` and `addons/`, save scenes in it and share
the editor's settings and layout. With more than one job they take one of the places from the
start, in a copy of the imported host (`<output>/host_editor/`), so they run next to the scene
tests; their lines are printed after them. With `--jobs 1` everything runs one by one in the host,
as before.

`check.py` runs `--import` once and a second time only if the first left error lines or a file
of a `.import`'s `dest_files` missing; it prints which (the first log stays in
`<output>/godot_first_import.log`) and how long the import and `load_all.gd` took. A cold import
always needs the second one today: it logs a false error for upstream's
`shaders/highlight_by_vertex.material`, whose shader keeps an old path and is found by UID only
once the UID cache is full. With `--import-cache DIR` it copies a saved import into the host before
importing, if the saved key matches: `.godot/imported/`, `.godot/uid_cache.bin` and the `.import`
files Godot wrote in the host (those of `tests/models/`, which the repository does not keep). With
the UID cache full the first import is clean and there is no second one. After a clean import it
saves them (only in a folder that is new, empty or has its `.gxdk_import_cache` marker). The key
(`--import-key` prints it) hashes
Godot's `--version`, the host's `project.godot`, whether `tests/` is in the host and every file
Godot imports, with its `.import` and the files it pulls in (a `.gltf`'s `.bin`): changing any of
them imports from scratch, so an asset's first-import errors are never hidden behind the cache. A
change that only touches code reuses the cached UID cache: a reference to a deleted file still
fails to load, and the scan registers moved and new files again. To import from scratch anyway,
leave `--import-cache` out (locally it is not worth it: the import takes seconds).

### Simulated time

`check.py` launches every scene test with **`--fixed-fps 60`** (KIT-45, fork issue #81): each
frame advances exactly 1/60 s of engine time and runs one physics step (the host's
`physics_ticks_per_second` is Godot's 60), however long the machine takes to compute it. The
results no longer depend on the load, and headless frames run faster than real time. So:

- A test waits **frames**, never the wall clock: `Bench.physics_frames(get_tree(), n)` (with a
  `Callable` to keep the fake controllers' poses and inputs before each step),
  `Bench.process_frames()` for rendered frames and `Bench.seconds_to_frames(seconds)` to turn a
  duration into physics frames. `create_timer()`, tweens and `delta` already follow engine time.
- The kit's runtime code does not use `Time.get_ticks_*()` to advance anything:
  `GXDKFullBodyModifier3D` and `GXDKControllerFingersModifier3D` smooth with the engine's delta
  (`_process_modification_with_delta()`), and `GXDKStaging.minimum_loading_screen_time` counts
  engine time (patch [P42](../changes/core-patches.md#p42--gxdkstaging-the-minimum-loading-screen-time-counts-engine-time)).
- The wall clock stays only where it is meant: hang guards (`TIMEOUT_MSEC` while a scene loads in a
  thread, which runs in real time) and the performance figures `test_arm_ik` and
  `test_finger_pose_solver` print.
- Launched by hand without `--fixed-fps`, the tests run in real time as before and should still
  pass, but only the simulated run is the reference.
- The editor tests (`tests/editor/`) open the editor, which keeps real time.

### In GitHub Actions

The **Test bench** workflow (`.github/workflows/test_bench.yml`, fork issue #11) runs the same
`check.py --tests` on `ubuntu-latest` with Godot 4.8's Linux build, pinned in `GODOT_RELEASE`
and cached with `actions/cache` (downloaded from `godotengine/godot-builds` only on a cache miss).
It runs on pushes to `main` and pull requests against it, except when they only touch `DOC/`,
`skills/` or `*.md` files (KIT-27), and by hand from the Actions tab (`workflow_dispatch`, or
`gh workflow run test_bench.yml --repo lone101/godot-xr-development-kit-advance`). It fails when
`check.py` does (any `FAIL`, a `SCRIPT ERROR`, a Godot load error or a missing `.uid`). The
runner's 4 CPUs run 4 scene tests at once, and the host's import is cached (fork issue #82): a
step computes the key with `check.py --import-key --tests`, `actions/cache` keeps
`~/gxdk-import-cache` under `gxdk-import-<key>`, and `check.py --import-cache` fills it after a
clean import. The folder holds only `res://` paths, so it does not depend on where the host is
(`$RUNNER_TEMP/check/host`). A change to an asset, a `.import`, Godot or the host's settings
misses the cache and imports from scratch; to force it without a change, run the workflow by
hand with `cold_import` (`gh workflow run test_bench.yml -f cold_import=true --repo
lone101/godot-xr-development-kit-advance`). Then the
"Logs of the failing tests" step prints the last 200 lines of each failing test's log, and every
log is uploaded as the `test-bench-logs` artifact. gdlint runs in another workflow,
**Static checks**, and the documentation check (`check_docs.py`, with PyYAML) in **Docs checks**
(`.github/workflows/docs_checks.yml`), on every push and pull request. To move to another Godot version, change `GODOT_VERSION` and `GODOT_RELEASE`.

Without a headset and without the simulator, `GXDKPhysicalMovementHandler` warns once per run
(`WARNING: GXDK: no head tracker and XR is not running ...`, P60; with XR running it stays the
`Couldn't locate head tracker!` error), and there is one `ERROR: OpenXR: Failed to initialize` per
`GXDKStartXR` (the staging): it comes from the core and does not count as a failure. A `SCRIPT ERROR` does.

## Files

| File | What it is |
|---|---|
| `gxdk_test_bench.gd` | Utilities (`preload`, no `class_name`): player with the mannequin (`make_player(mode)`), fake controller trackers, boxes, light, desktop camera (`GXDKFreeCamera` without keyboard), screenshots (`GXDKDesktopSimulator.capture_viewport()`), reading bones after the modifiers (`read_bones`), what the renderer skins a bone's vertices with (`skinning_pose`: the pose with the bone's skin scale) and `finish()`. |
| `test_avatar_modes` | The three `GXDKPlayerAvatar` modes in four head poses. |
| `test_hand_freed` | A `GXDKCollisionHand` freed in game (P41, fork issue #77), with the avatar in each mode: its collision exception leaves the player, and neither `GXDKRaycastBody`, `GXDKPhysicalMovementHandler` nor the avatar use its RID again. |
| `test_hand_bone_tables` | The hands' bone tables (P44, fork issue #84, KIT-48): each `GXDKCollisionHand` and a hand model on an `XRController3D`, next to the code before the patch, in controller, finger pose, hand tracking, mesh swap and bone rename cases; it also prints the hand scripts' timings, current against legacy. |
| `hand_bone_tables/` | The code before P44, for `test_hand_bone_tables`: a `GXDKCollisionHand` subclass with the old `get_tracked_transform()`, `get_bone_transform()`, `_add_hand_modifiers()` and `_on_skeleton_updated()`, and the old `_process_modification()` of both modifiers. Keep it as it is: it is the reference. A later change that alters what the hands output on purpose (an upstream merge included) brings these copies up to date or removes the test with its folder, in the same commit. |
| `test_body_caches` | The body's per-frame caches (fork issue #85, KIT-49): the arms, the full body, the finger copy, the controller fingers and the avatar's collision shapes next to the code before the issue, along a recorded motion in `FULL_BODY` and `IK_ARMS`; it also prints each one's timings, current against legacy. |
| `body_caches/` | The code before fork issue #85, for `test_body_caches`: copies of `GXDKArmsModifier3D` (it records the shapes it would give the hand instead of giving them), `GXDKFullBodyModifier3D`, `GXDKControllerFingersModifier3D` and `GXDKFingerCopy`, and the old `set_avatar_shapes()` and `get_live_palm_frame()` of `GXDKAvatarCollisionHand`. Keep it as it is: it is the reference. A later change that alters what these scripts output on purpose (an upstream merge included) brings the copies up to date or removes the test with its folder, in the same commit. |
| `test_bone_stretch` | `GXDKBoneStretch` on Godot 4.8's bone skin scale (fork issue #86, KIT-50): what the engine does with a skin scale, arms built by hand next to the code before the issue (skin scale, bind poses, twist bones, a bone off its axes), and the mannequin's arms out of reach and back; it also prints the stretch's timings, skin scale against bind poses and legacy. |
| `bone_stretch/` | The code before fork issue #86, for `test_bone_stretch`: `GXDKBoneStretch` with every stretch in the bind poses of duplicated skins (its own metadata names, so it can run next to the current class). Keep it as it is: it is the reference. A later change that alters where a stretched mesh ends up on purpose brings the copy up to date or removes its part of the test, in the same commit. |
| `test_avatar_representation` | One representation (KIT-41, fork issue #75): with `GXDKAvatarCollisionHand`s and with plain `GXDKCollisionHand`s, what the hand nodes draw (mesh and ghost hand) in each mode, with controllers and with hand tracking, with the hand held back by a wall, after the hand builds its meshes again, after the game writes `show_hand_mesh` and `enable_ghost_hand`, switching `mode` in game, without a model or with one without a skeleton, with the avatar removed, freed or added in game, a hand that arrives later, two avatars on the same hands and the configuration warnings. |
| `test_full_body_motion` | `FULL_BODY` while the camera moves (fork issue #76): walking forwards and sideways, stopping, turning on the spot, crouching, standing up, leaning and reaching forwards with the controllers; feet, knees, hips and head every frame. |
| `test_full_body` | `GXDKPlayerAvatar`'s full body: the head hidden by splitting its mesh and its shadow (KIT-13), the split cache, and seated (KIT-14). |
| `test_arm_shoulder` | `IK_ARMS` arm next to the shoulder with the mannequin in T pose: arm section in the pose against rest, closed stump and `twist_share`. |
| `test_arm_ik` | `IK_ARMS` arms' IK (fork issue #76, KIT-42), with the hands moved by hand: where the elbow points in nine poses per side, five paths of the hand in 1 cm steps (around the hanging pose, behind the back, across and along the chest, overhead), the hand rolling ±210°, reaching out to 1.45 of the arm in 5 mm steps and the arms' cost with and without the new properties. |
| `test_hand_shear` | `IK_ARMS` hand and fingers with the arm lengthened (calibrated to 0.59 m) and stretched by `arm_stretch`: no shear, the hand's size and the arm mesh's length (fork issue #69). |
| `test_hand_scale` | `body_hand_scale` and `arms_hand_scale` at 1, 1.4 and 0.7 in `FULL_BODY` and `IK_ARMS`: the hand bone's scale, no shear, the palm in place, the fingertip, the hand's shapes and a box grabbed with a `GXDKShapeGrabPoint` (fork issue #70). |
| `test_hand_wall` | Physical hand against a wall, in the three modes. |
| `test_forearm_wall` | `GXDKForearmCollision`: the forearm brakes the hand on a low wall. |
| `test_finger_wall` | Avatar fingers against a wall, with and without `avatar_shapes`. |
| `test_controller_fingers` | `GXDKControllerFingersModifier3D` with the simulator: each finger's curve with trigger, grip, proximity and touches, without jumps, with the GXDK hands and with the avatar, with and without a controller model. |
| `test_finger_grab` | `GXDKShapeGrabPoint` and finger contact when grabbing boxes, cylinders and a sphere. |
| `test_pickup_bodies` | `GXDKPickup` with the GXDK hand: freeing an object that is still a collision exception (patch P6) and turning what is held, a rigid box and a `PhysicalBone3D` (patch P7), the finger poses of the target overrides (patch P8), and `get_pickup()` with a `Control` and a `Timer` under the hand (patch P33). |
| `test_held_action` | `GXDKHeldAction`: the trigger on what each hand holds, as a child of a pickup and shared by both hands. |
| `test_cues` | `GXDKCues` on a box, a snap zone and a drawer's handle: grab, held action, pointer, snap, a zone's initial body, detents and limit. |
| `test_fingertip_touch` | `GXDKFingertipTouch` and `GXDKPressButton` with the pointing GXDK hand: pressing, toggle, no press from the side, touching a `GXDKUI2Din3D`, `position_offset`; and with the avatar in `IK_ARMS`, following its index tip and pressing. |
| `test_hand_focus` | `GXDKHandFocus` with a pickup, a pointer, a teleport and a fingertip on the GXDK right hand: laser only on a panel, grab wins over the pointer, nothing else while holding (P17), the teleport owns the hand, lock, game functions (`CUSTOM`), the fingertip before the pickup next to a `GXDKPressButton` and a panel (#53) and the game switching a function. |
| `test_highlight` | `GXDKHighlight` alone (stacked requests, original overlay back, freed owners, an overlay changed meanwhile) and through `GXDKPickup`, `GXDKLongReach` and `GXDKCues` interleaved on one body (patch P30). |
| `test_long_reach` | `GXDKLongReach` and `GXDKReachable` with the GXDK right hand and `GXDKHandFocus`: candidates (opt-in, distance, a UI panel in front, aim help), pulling to the pickup and holding at range. |
| `test_grab_behaviour` | `GXDKGrabBehaviour` (P24) with the GXDK hands: a position lock, rotation locks, scaling a long box with both hands, four throws with different settings, the throw help towards a target and a lock at range with `GXDKLongReach`; physics processing only while something holds the box (fork issue #87). |
| `test_gaze_pointer` | `GXDKGazePointer` on a head moved by the test: dwelling on a `GXDKUI2Din3D` button, wandering and looking away, a body with `_xr_dwell_selected`, a grouped body, a `GXDKPressButton`, and a fake eye tracker. |
| `test_virtual_keyboard` | `GXDKVirtualKeyboard` and `GXDKVirtualKeyboard3D` with the pointer on the GXDK right hand: opening on focus, a click on a key, shift, accents, backspace, Enter and Cancel in a `LineEdit` and a `TextEdit`, the number pad and following the player. |
| `test_snap_zone` | `GXDKSnapZone`'s improvements (patch P21) with the GXDK right hand: initial body, recapture delay by hand and by code, the ghost preview, and key and lock with the snap point groups. |
| `test_snap_zone_pull` | `GXDKSnapZone`'s pull to release (patch P51) with the GXDK right hand: a welded panel held but not moved, a pull below the distance that gives way and goes back, a pull past it that frees the panel into the same hand, with the `PULL` cues and `GXDKLongReach` kept away; and (P52) a wide panel that needs both hands, with the left hand too: a lone hand told so, the smaller pull of the two, one hand letting go, and both tearing it off into both hands. |
| `test_teleport_targets` | `GXDKTeleport`'s targets (patch P22) with the GXDK right hand: a plain teleport, a `GXDKTeleportSpot` with its facing, forbid and allow groups, areas and layers, spots only, the straight line, and a click during the fade (P31). |
| `test_staging_loading_screen` | `GXDKStaging`'s loading screen options (patches P4, P5 and P42) and a loading screen that only processes while visible (P47), with the GXDK staging. |
| `test_mixed_reality` | Mixed reality (#37): `GXDKPassthrough` with a fake `XRInterface`, the staging's `start_in_passthrough` and transparent environments (P26), and `GXDKRoom` with fake OpenXR plane, anchor and marker trackers. |
| `test_collision_exception_timer` | `GXDK`'s collision exception timer removes every released pair in one tick (P12); `GXDK.update_body_exclude()` and the reused query of `check_body_collision()` (P43). |
| `test_ui_custom_material` | `GXDKUI2Din3D` with its own material: no errors (P2) and no work every frame (P11). |
| `test_ui_on_top` | `GXDKUI2Din3D.always_on_top` and `GXDKPointer.laser_on_top` (P40, fork issue #79): materials without depth test and priorities in order; with a window, a panel behind a wall. |
| `test_ui_on_demand` | `GXDKFrameLimitedSubViewport.update_on_change` and `request_update()`, the panel's area asking for a render on a press, and `GXDKUI2Din3D`'s shared shader and size signal (P46, fork issue #88, KIT-52); the virtual keyboard renders on change. Prints an idle panel's renders a second and the shaders of 10 panels. |
| `test_physics_sleep` | Grabbables fall asleep (released, after a `GXDKSnapZone`, with the hand next to them), the `can_sleep` warning (P14) and `GXDKPhysicsMonitor`, with rigid bodies and a simulated ragdoll. |
| `test_physics_engine` | `GXDKPhysicsMonitor.is_jolt()` and its warning on the engine Godot started (fork issue #90, P13): the running server, how it behaves, `DEFAULT` and each value set by hand. |
| `test_bone_visualiser` | `GXDKBoneVisualiser` (fork issue #90, P48): its visuals while a skeleton keeps, changes, loses and has no bones, and under another skeleton. |
| `test_comfort_vignette` | `GXDKComfortVignette`: walking, stopping, walking for real, snap turn, smooth turn and teleport. |
| `test_desktop_simulator` | `GXDKDesktopSimulator` with the GXDK player: mouse, trigger, grabbing with `G`, walking with `S`, action aliases, `B` to the body slots (an item taken out with `B`, `G`, `B`, with the 2D and the 3D view), the head's roll (`Q`, `X`, `head_roll`), linked hands (`L`) and free camera. |
| `test_inventory` | The body inventory (#63) with both GXDK hands and their hand focus: data, a slot with one item, a full slot, the view, snap zone, return and drop, the world winning, save and restore, a definition with `scene_path`, the estimated torso and the full-body avatar's bones. |
| `test_inventory_view_3d` | The 3D inventory view (`GXDKInventoryView3D`, #62) set on the body inventory at run time: tiles, counters, miniatures, colours and the `MultiMesh`, closing when let go, the other hand, the fingertip and the laser taking a tile, `flash_section()` and the `ROWS` layout. |
| `test_simulator_scenes` | `GXDKDesktopSimulator` as an autoload across scene changes (camera, status line, `DISABLE_MARK`) and `GXDKStageBase` without staging (P19). |
| `test_hand_zone` | `GXDKHandZone` with the avatar's hand (enter, hold, rest, leave), `GXDKCues` named cues and a `GXDKPressButton` on a wall. |
| `test_idle_work` | The components' idle work (fork issue #87, P45, KIT-51): a `GXDKPressButton` that writes its cap only when it moves, and a `GXDKSnapZone` that writes its captured body only when the zone (or the body) moves. |
| `test_walk_movement` | `GXDKWalkMovement` with the GXDK player, moved with the simulator's keys: speeds, stopping, a knockback with the stick at rest, crouching, turns, jumping and wall. |
| `test_hand_inspector` | `GXDKHandInspector` (P23): pointer focus, grab candidate, held object and grab point, overrides, snap zones, monitors, overlay and the debugger view. |
| `test_wrist_panel` | `GXDKWristPanel` on each GXDK hand with the simulator: palm towards the head, flick, back of the hand, `enabled` and `always_show`. |
| `test_simulated_hands` | `GXDKDesktopSimulator`'s simulated hand tracking with the GXDK player: switching on and off, the shapes and their poses on both hands, the pinch levels, a pinch grab and the pointing index on a `GXDKPressButton`. |
| `test_tracked_hand` | `GXDKTrackedHandInput` and `GXDKHandPoseSignals` on the GXDK right hand with a fake `XRHandTracker` built from the hand's skeleton: aim ray, pinch, pinch press and grab, poses, a pose action, controller-derived and lost tracking, and the world scale. |
| `test_mantle` | `GXDKMantleMovement` with the simulator: climbing a block's edge and pushing up, with fade and smooth move; ceiling and excluded surface; locomotion turned off during the fade. |
| `test_world_pull` | `GXDKWorldPullMovement` with the simulator: one hand, lifting, two-hand turn and scale, and climbing and the long reach winning over pulling. |
| `test_gravity_direction` | Gravity in any direction (P27) with the simulator: a wall and a ceiling with their own gravity; resting, head turn, walking, snap turn, vignette, pull and teleport on the wall. |
| `test_head_in_wall` | The head in a wall (P49) with the GXDK player and a fake head tracker: the black fade with its arrow, pushing back, the fade to passthrough with and without a fake passthrough interface, and the arrow's turn. |
| `test_body_slope_and_turn` | The body on a slope and turning with the head (P27) with the simulator: the slope push does not turn with the head, and the origin does not turn while the body is tilted off gravity. |
| `test_floor_rest` | `GXDKRaycastBody` at rest on a flat floor (P53, fork issue #97): dropped from 0.5 m at 60, 72, 90 and 120 Hz and with `Engine.time_scale` 4, the body rests on the floor. |
| `test_body_hold` | The RC13 additions (fork issues #98-#100, #103, #104): one head tracker warning without XR, the desktop simulator's path prefixes and `activation_filter`, `get_locomotion_handler()` from any node, `GXDKTeleport.follow_locomotion_enabled`, holding the body (`body_locked`, `hold_body()`), and `GXDKSeatAnchor` seated and standing. |
| `test_rolled_player` | A player body rolled 90° and 180° around the gaze in zero g, with the locomotion handler off (P50): the `IK_ARMS` shoulders and palms and the inventory view, in the body's frame. |
| `test_path_migration` | The path migration tool (KIT-31) on a fake game in `user://`: the command line in a second Godot process, dry run and real run, and old paths resolved by UID ([installing and migrating](../changes/install-and-migration.md#tests)). |
| `test_locomotion_control` | One movement at a time in `GXDKLocomotionHandler` (P20): priorities, `locomotion_enabled`, teleport and climbing take control; a provider added by code under the teleport's hand is turned off during an aim (P32). |
| `test_handles` | `GXDKHandle` and `GXDKHandleJoint` with the simulator: door, drawer, lever and knob made of primitives, with the GXDK player and with the avatar; lever turn, trigger toggle, climbable locked drawer, a handle with a `GXDKGrabPoint` and limits reached in sub-epsilon steps. |
| `test_finger_pose_solver` | `GXDKFingerPoseSolver` and `GXDKGrabSurface` (grab pose tool): palm and fingers on box, sphere, cylinder, capsule and convex (measured by its face planes since #64), with both hands; against the real modifier, mirroring and saving and loading the `GXDKGrabPoint`. |
| `test_grab_pose_simulator` | Grabbing with the simulator a box with a `GXDKGrabPoint` made with the solver: the hand reaches the point and the fingers reproduce the pose. |
| `test_grab_pose_api` | `GXDKFingerPoseSolver.solve_grab_point()` (grab pose by script): box and cylinder, each hand and both, saving. |
| `editor/gxdk_test_grab_pose/` | Test plugin of the "GXDK Grab Pose" dock inside the headless editor, on a box whose visible mesh is thinner than its collision: the edit mode with the tab, the solver on the visible mesh, click in the viewport, undo, adjusting a finger, switching hands, mirroring, point list, the object selecting the hand, the pick point and fingertip handles, Reset, Apply, Edit, leaving the tab, and saving and reloading ([editor tests](#editor-tests)). |
| `test_finger_pose_tool` | The finger pose tool's rig and `GXDKHandProfile`: the GXDK hand and the mannequin closing, the thumb roll mirrored, the thumb twist (P35) on the GXDK hand and the avatar, the copy from rest on a mannequin whose thumb rests 38° off (a "hook" thumb), the thumb up, the check, the final poses, the proposal, saving a profile, and in game with the simulator (the profile reaches the hands and the arms, the rig poses as the game, the thumb lifts). |
| `test_hand_skin` | `GXDKHandSkin` (fork issue #73) on the mannequin's arms: the hand's skin weights computed again from the finger bones, applied as a copy of the mesh and removed, saved and loaded, and `GXDKPlayerAvatar` applying its profile's hand skin in game. |
| `editor/gxdk_test_finger_pose/` | Test plugin of the "GXDK Finger Poses" dock inside the headless editor, on a `GXDKPlayerAvatar` and on an empty node: the edit mode, the proposal, the final poses, a slider with undo, a handle drag, the phalanx and roll handles (fork issue #72: which show with each option, drags with undo, cancel and the sliders' limits), Focus view, the Skin section (fork issue #73: Recompute, Preview, Save as, Remove), the thumb's twist and copy-from-rest sliders, Apply pose, "Thumb up" off until applied, Reset, the check, nothing of the preview saved, and on the avatar and the GXDK hands a preview that evaluates the rig once per side after a change and writes nothing (no skin update) while nothing changes (fork issue #90) ([editor tests](#editor-tests)). |
| `editor/gxdk_test_avatar_preview/` | Test plugin of the avatar's editor preview (fork issue #74) inside the headless editor, on a player rig whose hands are a subclass of `GXDKAvatarCollisionHand`, instanced in another scene: with `IK_ARMS` the GXDK hand meshes are hidden on opening the scene and stay so when `show_hand_mesh` is set, the hand builds its mesh again, its script reloads, the avatar rebuilds or the scene is saved and reopened; with `GXDK_HANDS` (or without a model) they show; nothing of it is saved ([editor tests](#editor-tests)). |
| `editor/gxdk_test_avatar_representation/` | Test plugin of the one representation (KIT-41, fork issue #75) inside the headless editor, on three rigs in `IK_ARMS` (hands that are a subclass of `GXDKAvatarCollisionHand`, of the plain `GXDKCollisionHand`, and the instanced `gxdk_avatar_character_body_3d.tscn`): the GXDK hands or the model show, never both, when the scene opens, after the inspector writes the hand's properties, after the hand's script reloads (also while the hands show), on every `mode`, without a model (with its warning), with the avatar out of the tree and with a second avatar; the saved scene keeps nothing of it. |
| `editor/gxdk_test_avatar_reload/` | Test plugin of a `GXDKPlayerAvatar` whose script reloads inside the headless editor (fork issue #78), on two rigs in `IK_ARMS` (the kit's avatar and a subclass): the kit's script and the subclass's reload as the editor reloads a tool script (the stored properties kept, the script taken off and put back, the properties written again), several times and twice in one frame, then `mode` changes; each avatar holds exactly the model `get_model()` reports (none in `GXDK_HANDS`) and the saved scene holds no model. |
| `editor/gxdk_test_path_migration/` | Test plugin of the Project > Tools path migration entry (P29) in the headless editor: the entry, the preview, the rewrite on confirming and the project settings in memory. |
| `editor/gxdk_test_loading_screen_save/` | Test plugin of P37 (KIT-43) in the headless editor: the loading screen's kit scene and a scene that instances it with editable children are saved while the logo spins; neither keeps the logo's turn and the logo keeps spinning after the save. |
| `test_body_calibration` | `GXDKBodyCalibration` with the simulator and the avatar: measurements with head and controllers at known positions, signals, applying to the avatar and to GXDK, saving the resource and failures. |
| `test_showroom` | The showroom (`samples/showroom/gxdk_showroom.tscn`, fork issue #33): it loads with its own simulator, every station with its sign and spot, the player's functions, and each station's wiring. |
| `showroom/build_showroom.gd` | The `--script` tool that generates the showroom scene; not a test ([showroom](../features/showroom.md#changing-it)). In a folder of its own: loaded first by `check.py`'s `load_all.gd`, it loads the kit's classes in an order that leaks a script cycle at exit. |
| `gxdk_test_stage.tscn` / `.gd` | A minimal stage (`GXDKStageBase` with `XROrigin3D` and `XRCamera3D`) that records when it was instanced. It does not start with `test_`, so it is not run by itself. `gxdk_test_stage_environment.tscn` is the same with a sky `WorldEnvironment`. |
| `measure_hand.gd` | A tool (`--script`): arm and hand length of a model, by bones and mesh; with a saved `GXDKBodyMeasurements` (`.tres`), also the arm scale it would give. |
| `bench/` | Performance measurements, not tests (they do not start with `test_` and `--tests` does not run them): enabling physics by zones, with its launcher `measure_physics_zones.py` ([measurements](physics-zones-measurements.md), KIT-09), and the idle cost of the components (`bench_idle_work`, fork issue #87: grabbables with behaviour and cues, buttons, hand zones and snap zones, with or without the player; it uses only the public API, so it measures two commits). |
| `models/` | The sample mannequin and the scripts that generate it ([models and licenses](models-and-licenses.md)). |

### What each test checks

| Test | Arguments (after `--`) | Fails if… |
|---|---|---|
| `test_avatar_modes` | `[mode 0\|1\|2\|-1] [folder]` | There is a model in `GXDK_HANDS` or it is missing in the others; the avatar's palm (`get_hand_frame`) is more than 5 cm from the physical hand's; in `FULL_BODY`, the model's head is more than 25 cm from the camera. |
| `test_hand_bone_tables` | `[file]` | In any case (controller trigger and grip without and with finger poses and open finger poses, a thumb-up pose, a fallback offset changed twice, hand tracking with two curl sets, without `keep_bone_length` and with a joint without data, the other hand's mesh with hand tracking and with the controller and back, bones renamed at runtime), for either hand or controller model, the current code and the copy before P44 do not give exactly (`==`) the same ghost skeleton, hand skeleton, palm and digit shapes, `get_bone_transform()` of every bone (and of a missing one) and `get_tracked_transform()` (global and local), or a skeleton is not updated. The `Bone NoSuchBone` and `Skin bind` errors in its log are expected (a missing bone on purpose, and the renamed bones). With a file it writes every snapshot of the current hands there (base64 of `var_to_bytes()`, one line per case and hand), to compare two versions of the kit with `cmp`. |
| `test_body_caches` | `[file]` | Every frame of the motion (controllers moving with every input, the thumb up, a hand on a box, gestures, a covered hand, a sleeve and a forearm guide, the hand profile off and on, a controller pose edited at runtime that emits `changed`, walking, turning, crouching, seated and standing in `FULL_BODY`, and hand tracking), the avatar posed by the current code and a second instance posed by the copy before #85 do not give exactly (`==`) the same bone poses, forearm, hand and elbow frames, fingertips and `get_hand_shapes()`; nor the two GXDK hand skeletons per side moved by `GXDKControllerFingersModifier3D` and its copy (bones, closures and thumb twist), `pose_fingers()`, `compute_closures()` and `get_live_palm_frame()`; a shape of the hand is further than `SHAPE_MOVE_THRESHOLD` or turned more than `SHAPE_TURN_THRESHOLD` from where the old code puts it; `GXDKPlayerAvatar`'s player frame and eye height differ from walking the tree (also with the movement handler moved and the avatar under another node); or the avatar is built again during the motion. With a file it writes an MD5 of every frame's current snapshot there, to compare two versions of the kit with `cmp`. |
| `test_hand_freed` | none | With the avatar in any mode, the hands are not exceptions of the player, a hand taken out of the tree and put back is no longer one, the player keeps a null exception or the engine logs a null body error in the 30 frames after a hand is freed with `queue_free()` or `free()` (or when the player is freed), a script error is logged, or the player is no longer on the floor. |
| `test_avatar_representation` | none | In any case of the list above a hand node draws something next to the arms or the body, the GXDK hands do not draw exactly one mesh (and their ghost hand against the wall) when they are the representation, the avatar wrote `show_hand_mesh` or `enable_ghost_hand`, `mode_changed` is not emitted once per switch, or a configuration warning is missing or left over. |
| `test_full_body` | `[folder]` | A split mesh stays in `GXDKHeadMeshSplitter`'s cache after its source mesh is freed; with `hide_head`: there are no head meshes, one is visible, they have fewer than 500 triangles or a head and neck triangle stays in the body; the head bone is scaled (< 0.5) or more than 25 cm from the camera. With `cast_shadows` the head is not `SHADOWS_ONLY` and visible, or the body casts no shadow; without them, the head is not off or the body casts a shadow. Seated (`AUTO`, 1.6 m standing, eyes at 1.18 m): it sits before `seated_detect_time` or has not sat after 2 s; hips outside 0.35–0.70 m, a thigh more than 35° from horizontal, a knee less than 25 cm in front of the hip or an ankle more than 20 cm above the floor; leaning 25 cm moves the seat more than 1 cm; back at 1.6 m it does not stand up (hips < 0.8 m). With a folder (and a window), screenshots from outside, from the eyes and looking down, crouched, seated and leaning. |
| `test_arm_ik` | none | An elbow goes more than 2 cm into the torso; along a path the elbow turns more than 12° or moves more than 4.5 cm per centimetre of hand; rolling the hand, the forearm turns more than 6° per 2° step or the wrist leaves the hand by more than 1.2 cm; reaching out, the elbow moves more than 1.2 cm sideways per 5 mm of hand, the shoulder does not start following before 0.97 of the arm, or with the hand overhead it rises less than 1 cm. Prints the cost per pass. |
| `test_full_body_motion` | none | A planted foot slides more than 1 cm in a frame; both feet are in the air more than 30 frames in one stretch; walking 2.4 m takes fewer than 6 steps; a foot goes more than 2 cm under the floor; a knee bends more than 1 cm backwards or 4 cm inwards from the hip-ankle line, turns more than 45° from its foot (measured from the model's toes at rest), or moves more than 2.5 cm in a frame beyond what its ankle moves; the head bone is more than 25 cm from the camera; after the turn a foot faces more than 40° from the torso. Prints how far the arms stretch reaching forwards. |
| `test_arm_shoulder` | `[folder]` | The arms model has open edges (uncapped stump); with the controllers in front of the chest, the width or thickness of the arm between 10 % and 40 % of its length (skin computed on the pose: each bone's pose with its skin scale, `Bench.skinning_pose()`, times the bind pose the skin has now) change more than 15 % against rest (computed with the skin as imported, `GXDKBoneStretch.rest_skin`); changing `twist_share` moves that section more than 2 mm. With a folder (and a window), screenshots of each shoulder from outside and from behind. |
| `test_hand_skin` | `[folder]` | Computing changes fewer than 100 vertices, or any with an amount of 0 or without hand bones; `apply()` does not show a copy on each mesh, the copy loses surfaces, materials or size, a second `apply()` builds another copy, or the model's own mesh changes; a hand vertex still has more than 0.05 on two fingers, its weights do not sum 1 or it loses what it had outside the hand; a vertex outside the result changes; in the rig's fist, the middle of a middle or tip phalanx is more than 1 % off its thickness at rest or more than 1 mm off where its bone takes it (fewer than 6 phalanges measured per hand also fails); `remove()` does not give every mesh back; saved and loaded it has other vertices, bones or weights; a mesh with another vertex count is not skipped; in game the avatar does not apply its profile's hand skin, does not rebuild without it, or rebuilds for a profile with the same one. With a folder (and a window), pictures of the right hand holding and in a fist with the model's weights and the computed ones. |
| `test_hand_shear` | none | With the wrist bent (more than 10°) and the arm lengthened (`player_arm_length` 0.59 m, `lengthen` > 1.05) or stretched (no lengthening, the controllers past the reach, upper arm ×1.1 or more): two axes of the global basis of the hand or of a finger bone have \|cos\| over 0.005, the hand's scale changes more than 1 % against rest, or, with the skin computed by hand (each bone's pose with its skin scale, `Bench.skinning_pose()`, times the bind pose the skin has now, so it holds wherever `GXDKBoneStretch` puts the stretch), the mesh of the upper arm or the forearm reaches the next joint more than 2 % further or shorter than at rest. |
| `test_hand_scale` | none | In `FULL_BODY` or `IK_ARMS`, at a hand scale of 1, 1.4 or 0.7, the hand bone's scale differs more than 1 % from rest × the scale on any axis; the hand or a finger bone has two axes with \|cos\| over 0.005; the avatar's palm is more than 1 mm from the GXDK palm or moves more than 3 mm from where it is at scale 1; the fingertip node is more than 1 mm from `get_fingertip()`; the palm→tip distance, the palm shape's length or the phalanges' radius do not scale within 3 %; a box with a `GXDKShapeGrabPoint` is not held, the palm is not `palm_clearance` × the scale (±4 mm) from its face, or it does not follow the hand. |
| `test_bone_stretch` | none | **The engine:** a bone's skin scale does not start at one, moves or scales a bone, does not update the skeleton, is undone after the modifier that wrote it (or a pose written there is not), is cleared by `reset_bone_poses()` or kept by `reset_bone_poses(true)`; with a window, the rendering server does not skin the bone with `pose × skin scale × bind` or another bone's skin changes (headless it prints that there is nothing to read back). **Arms built by hand** (next bone on +Y with twist bones, on −X, 0.5° off +Z, 10° off +Y, and on +Y with a bone hanging askew), stretched ×1.3 and ×1.2 and narrowed ×0.8, back to plain, with `use_skin_scale = false`, back, and after `reset_bone_poses(true)`: a vertex is skinned more than 20 µm from where the copy before #86 puts it (plus the 1° allowance for the bone 0.5° off), a twist bone is not where that copy puts it, an arm or twist bone on an axis is not in its skin scale or its skin was duplicated, a bone off its axes keeps a skin scale, the hand or its finger has a skin scale or a pose that is not orthonormal, `get_stretch()` or `rest_skin()` are wrong, or back to plain a skin scale, a bind pose or the mesh is not as it came. **The avatar:** out of reach, the upper arm's and the forearm's skin scale is not the stretch along Y (and `forearm_thickness` 0.7 across the forearm), a hand or finger bone has one or a skin was duplicated; back within reach a skin scale stays. The `timing` lines do not fail it. |
| `test_hand_wall` | `[mode 0\|1\|2\|-1] [wall_layer]` | The origin of a physical hand passes more than 2 cm through the wall's face. |
| `test_forearm_wall` | `[mode 1\|2\|-1]` | With forearms, the right hand does not stay at least 10 cm higher than without them. |
| `test_finger_wall` | `[mode 1\|2] [box\|mesh\|mesh2]` | With `avatar_shapes`, a finger (tip included) goes more than 2 cm into the wall. |
| `test_controller_fingers` | `[mode 0\|1\|2\|-1 = 0 and 1] [folder]`; `TWO_HANDS=1`, `CONTROLLER_HAND=1` | In one of 22 states (trigger 0–1 in quarters, grip in quarters, `trigger_curl`, proximity and each thumb touch, alone and together) the closure of the thumb, index or middle deviates more than 0.02 from the expected curve, or ring and little do not follow the middle; the index tip does not get closer to the wrist at each trigger step or the middle's at each grip step; the thumb does not move 5 mm when touching, near is not between loose and touching, or the grip moves it more; on a sudden input change, index, thumb or middle jump (fewer than two intermediate values or they go down); with the controller model visible, closures or tips change more than 2 mm; with the avatar, its index or middle do not get 1 cm closer to the palm, or the thumb 3 mm. |
| `test_finger_grab` | `[mode 1\|2] [contact\|no_contact\|no_gxdk] [folder]`; `CONTROLLER_HAND=1` | The object is not grabbed, the palm goes more than 5 mm into it, or the object does not rise at least 15 cm when the hand rises 20. |
| `test_pickup_bodies` | none | After grabbing a box, releasing it next to the hand and freeing it (with `queue_free()` and with `free()`), the player or the hand keep a null collision exception, or with `queue_free()` the engine reports a null body (it counts the errors with a `Logger`); the rigid box or the `PhysicalBone3D` (a bone with its `PhysicalBoneSimulator3D`) are not grabbed or, lifted and with the controller turned 60° about the vertical, turn less than 45° or more than 75°; with the hand's own poses, when grabbing a box with a `GXDKGrabPoint` with poses, re-adding its override without poses, with another higher-priority override with other poses, removing it or releasing, `get_current_finger_poses()` or the `GXDKFingerPosesModifier3D` do not give the expected poses, or the hand's own change; with a `Control` and a `Node3D` holding a `Timer` before the hand's `GXDKPickup`, `get_pickup()` does not return it or reports a script error. |
| `test_held_action` | none | Without holding anything the trigger sends something; holding a box, pressing and releasing do not give exactly one `_xr_held_action(pickup, true)` and one `false` (and the same signals), `_xr_held_action_value` or `get_value()` do not give 0.5 at half trigger, dropping while pressed does not send the release, grabbing with the trigger pressed counts before releasing it, or with one node for both hands a trigger reaches the other hand's box. |
| `test_cues` | none | Grabbing, the trigger and releasing a box do not give `GRABBED`, `HELD_ACTION` and `RELEASED` once each with the right pickup, the grab sound is not played or the held highlight is not on the mesh only while held; the left hand's pointer does not give `POINTED` once or the pointed highlight; a snap zone does not give `SNAPPED` and `UNSNAPPED` on its cues and on the box's, or its cues keep a freed body; a zone with an `initial_body` gives any cue when the scene loads, is not `is_initial_capture()`, or does not give `UNSNAPPED` on release; a 0.35 m drawer with `detent_step` 0.05 does not give 7 `DETENT` and one `LIMIT`. |
| `test_fingertip_touch` | none | Coming down on the button from above does not give one `pressed`, the cap does not go down at least `press_ratio` of its travel or goes past it, or the tip goes through the stop pad; going up does not give one `released` or the cap does not spring back; two presses in `toggle_mode` do not give on and off; a tip from the side, below the top, presses; on a `GXDKUI2Din3D` the tip has focus 10 cm away, has none 2 cm in front, touching does not press, or the `Button` in the viewport is not pressed exactly once; `position_offset` does not move the tip from the bone (1 mm) or one set before entering the tree is lost; with the avatar in `IK_ARMS`, the tip does not follow it or is more than 1 mm from `GXDKPlayerAvatar.get_fingertip()`, or the button press above fails with it. |
| `test_hand_focus` | none | The teleport starts by itself or something is off at the start; the laser shows without a target or not on the panel, a trigger press on it does not click its `Button` once or leaves the pickup or the teleport on while pressed; next to a box the pointer stays on although it aims at the panel; holding, the focus is not `GRAB` or the pointer or the teleport are on, the teleport button starts a teleport (while holding or after the drop, P17), or dropping with the trigger pressed clicks the panel or turns the pointer on before the release; while the teleport aims the pickup or the pointer are on, or they stay off after cancelling it; `lock_to(POINTER)` leaves the pickup or the teleport on or lets the button teleport, or `unlock()` does not give the focus back to the grab; a ready game function does not take the focus from the pointer, a busy one leaves the pickup, the teleport, the pointer or the other game function on, or `lock_to(CUSTOM)` leaves the pointer or the pickup on; next to a box the fingertip is off, over a `GXDKPressButton` (or in front of a panel) the focus is not `TOUCH` or the pickup is on, the grip there grabs the box, the button is not pressed by the tip, or while holding the box the fingertip is on or presses the button; a pointer the game turns off is turned on again, or freeing the node does not give the functions and the laser back. |
| `test_highlight` | none | Two requests on a mesh do not show the last one, withdrawing one does not show the one below, the last one does not give back the original overlay (or the one set by someone else meanwhile), a freed owner's request stays; the long reach dropping its candidate inside grab range leaves no highlight, or one stays after both leave; a `GXDKCues` pointed highlight and the pickup's leave one behind in either order. |
| `test_long_reach` | none | A box without `GXDKReachable` is a candidate, the reachable one 2 m along the ray is not, `candidate_changed` is not given once, it is not highlighted, the focus is not `LONG_REACH` or the pointer stays on; a box beyond its `max_distance` or behind a `GXDKUI2Din3D` is a candidate; with the ray 3 cm to the side the aim help does not find it. Pulling: during the flight it is not reaching, the player or the hand have no collision exception with the box, the pickup is off or the pointer on; it is not held by the pickup with its `GXDKGrabPoint` within 0.3 m of it, the focus is not `GRAB`, the highlight stays, the events are not one `reach_started` and one `reach_ended(grabbed)`, or releasing the grip does not drop it. At range: raising the hand 0.2 m does not raise the box 0.2 ± 0.08 m keeping its 2 m (± 0.15), the pickup holds it or the focus is not `LONG_REACH`, `range_action` does not push it at least 0.5 m away, or the release leaves it reached or held. |
| `test_grab_behaviour` | none | With Y locked in world space, moving the hand 0.15 m to the side and up does not move the box 0.15 ± 0.04 m to the side or it rises more than 2 cm; with X and Z locked, turning the hand 45° around Y and tilting it 30° turns the box more than 5° around X or Z or not 45 ± 6° around Y; with all three locked it turns. Two hands moving apart do not scale the shape to `max_scale` 1.4 (the grab point scaled or not moved), coming together do not leave `min_scale` 0.6 after the release, or `reset_scale()` does not restore it. The same swing with `throw_velocity_scale` 2 does not leave 1.6 to 2.4 times faster than with `tune_throw` off (or `thrown` is not emitted once), with `max_throw_speed` 1 it leaves faster than 1.05 m/s, or with `throw_angular_scale` 0 it spins. Throw help (×3 swing): with a target 12° off the throw, 1.5 m away and 0.3 m lower, the helped throw does not pass within 0.15 m of it or the plain one passes less than 0.1 m further, strength 0.5 does not pass in between, `throw_helped` is not emitted once, or a target 30° off turns the throw more than 2°. Held at range with Y locked, raising the hand 0.2 m raises the box more than 3 cm. | Physics processing (fork issue #87): the behaviour processes on its first frame or while nothing holds the box, does not process (or is not held) while a hand holds it, still processes after a release, a second grab does not turn it on again, `thrown` is not emitted on each of the two releases, or at range it processes before the reach or after it.
| `test_gaze_pointer` | none | Halfway through `dwell_time` (0.6 s) the button is clicked, the progress is not between 0.2 and 0.85, or the ring is hidden, shows another progress or is more than 5 cm from the gaze point; after the time it is not clicked exactly once, or staying clicks again. On the wall the ring shows; wandering 1° (within 3°) does not click; looking away early clicks; the events are not `started`/`selected` and `started`/`cancelled`. The method body, the grouped body and the press button are not each selected once (`_xr_dwell_selected` by the pointer, `pressed`). With a fake `/user/eyes_ext` tracker on the method body while the head looks at the wall, it is not selected or `is_using_eye_tracking()` is false; with `use_eye_tracking` off or the tracker removed, the head is not used. |
| `test_virtual_keyboard` | none | With `open_on_start` off it is open or visible; focusing a `LineEdit` does not open it on that field; a trigger click with the pointer on the "h" key does not type `h`, the field loses the focus, a key can take it, or the field does not emit `text_changed`; Shift does not show `Ñ` on the key, does not type `Ñ` once and turn off, `á` is not typed, backspace does not erase one letter, Enter does not emit the `LineEdit`'s and the keyboard's `text_submitted` once with the text, or does not close it (hidden, panel `PROCESS_MODE_DISABLED`); in a `TextEdit` Enter does not insert a new line or closes it, or Cancel does not put back the text, emit `cancelled` and close it; the number pad has other keys than the digits, backspace, cancel and enter, does not type `12` or is not under half the width; following, it is not 0.45 m in front and 0.3 m below the followed node (1 cm) facing it, or after the node turns 90° it is not in front again (3 cm); under an XR origin turned onto a wall (up = world +X) it is not in front and below along that up, or its up is not the player's. |
| `test_snap_zone` | none | The `initial_body` is not captured at the start or is more than 1 cm from its place by its snap point; grabbing it does not release it or start the `recapture_delay`, or holding it 2 cm off its place during the delay pulls it or shows the preview; after the delay, with the box 30 cm away, the preview shows; 2 cm off its place, the ghost does not show or is not pulled, has other than one mesh or is more than 1 cm from the snap place; 40 cm away it still shows; released in range it is not snapped or the ghost stays; released by code and kept in range, it is snapped again within 10 frames or not after the delay; a lock with `require_snap_point_group` snaps a box whose snap point is not in the group, or does not snap the key within 1 cm of its place by its snap point. |
| `test_snap_zone_pull` | none | With `grab_locked`, a long reach could take the panel (or could not once the zone keeps nothing), the hand does not hold it, a 25 cm pull moves it more than 2 mm or the player more than 1 cm, the hand climbs it, `pull_progress` fires or letting go does not leave it captured with one `pull_stopped`; unlocked, a 20 cm sideways pull counts more than 0.05 (`pull_direction`), a 9 cm outward pull is more than 0.1 off a fraction of 0.6, the panel gives way less than half of `pull_follow × fraction` or more than `pull_follow`, or after letting go it is more than 1 mm from its place; pulled 25 cm it is not released once into the same hand without a new grab, stays frozen, the hand climbs, it is less than 18 cm out, or the cues give fewer than 3 `PULL` or other than one `UNSNAPPED`. On the wide panel (`pull_hands_required` 2): the zone does not keep it or it is not captured; welded, one hand gets a `pull_needs_more_hands` or a `PULL_NEEDS_HANDS`; one hand alone does not get exactly one of each (1 of 2) on grabbing and one more after pulling 25 cm, the panel moves more than 2 mm, progresses, is released or letting go does not give the second `pull_stopped`; with both hands their order is not right then left or a further signal fires, the right hand alone pulling 10 cm counts more than 0.05, both at 9 cm are more than 0.1 off 0.6 or the panel gives way less than half of `pull_follow × fraction`; letting go with the left hand does not put the fraction to 0, give a second signal and cue, keep it captured and bring it back within 1 mm; both pulling 25 cm do not release it once with the right hand as primary and the left as secondary, without a new grab, unfrozen and not climbing, or it is less than 18 cm out or gave fewer than 3 `PULL`. |
| `test_teleport_targets` | none | A plain teleport is not valid, has a spot, does not give `started` and `done` or lands more than 10 cm from the target; with a spot 20 cm from the aimed point the teleport does not aim at it, the spot is not highlighted, the target is more than 2 cm from it or does not face its −Z, `teleport_done` does not give it in `get_last_spot()`, `teleported_here` is not emitted once, `aimed_changed` does not give on and off, or the body lands more than 10 cm from it or not facing its −Z; the floor in `forbid_group`, an `Area3D` in it, `allow_group` with nothing in it or `forbid_mask` on the floor's layer leave the target valid, or the area or the floor in `allow_group` do not make it valid; a click on a forbidden place does not cancel or moves the player; with `spots_only` a plain floor is valid or a spot is not; in `LINE` a level hand finds a target, or pointing down the target is invalid, more than 10 cm from the hand's straight line, or the ribbon's `arc_height` is not 0; a click during the fade starts another aim (events other than `["started", "done -"]`), leaves the arc showing or leaves a movement provider off. |
| `test_staging_loading_screen` | none | By default the logo is not `icon.png` or the text is not "Hold trigger to continue", or reloading a cached stage shows the screen; the logo and text set (in game or before entering the tree) do not reach the screen or its `Label3D`; with `always_show_loading_screen` and 1.5 s minimum the reload does not show it, it lasts less than 1.5 s plus the fade (1 s) of engine time, or the stage is not instanced with it in view (by frame number); the screen does not process while it shows, processes (or its logo turns) once the staging hides it or while its parent is hidden, or does not process again once shown (P47). It presses "continue" by itself when the staging asks for it. |
| `test_mixed_reality` | none | `GXDKPassthrough` is supported without an interface, with it not initialized or with only `OPAQUE`, does not prefer `ALPHA_BLEND` (nor fall back to `ADDITIVE`), or turning it on and off does not set the blend mode and `transparent_bg`; the transparent environment changes the original, is not `BG_COLOR` with alpha 0 or loses the sky's light. With OpenXR off the staging's `start_in_passthrough` turns something on; with a fake interface `passthrough_changed` is not `[true]` then `[true, false]`, or the loading screen camera's and the stage's environments are not transparent copies while on and the originals after, a stage loaded in passthrough keeps an opaque sky, or `transparent_environments_in_passthrough = false` does not restore them. `GXDKRoom` under an `XROrigin3D` at (2, 0, 1): it does not find the floor and wall registered before it and the table after, with labels `floor`, `wall`, `table`, the wall `VERTICAL` and 4 × 2.5 m, floor height 0 and global positions within 1 mm; moving the table does not give one `plane_updated`; the nearest plane, `distance_to` and `contains_point` are wrong; with `create_colliders` rays do not hit the wall and the floor within 1 mm, or there are not 3 debug meshes; removing the wall tracker does not give `plane_removed` or its collider stays; a marker becomes a plane or an anchor; the game's plane and room mesh do not give `+`, `~` and `mesh` or the mesh does not collide; colliders stay with `create_colliders` off; the tracked anchor has no UUID or is local; a spatial anchor is supported, or the local anchor is not `gxdk_anchor_1` at the asked global transform; leaving and entering the tree do not drop and find the trackers' planes and anchors; no warning outside an `XROrigin3D`. |
| `test_collision_exception_timer` | none | After releasing the exceptions of three pairs of separate bodies, without delay, one tick of `GXDK._on_collision_check_timer()` leaves a pair or an exception; `GXDK.update_body_exclude()` changes its list when the exceptions did not change (or not when they did) or gives other RIDs; `GXDK.check_body_collision()` does not see the other body without the exception, or sees it with it. |
| `test_ui_custom_material` | none | With `custom_material`, 30 frames after changing `display_subrect` and the viewport size (with a transparent background), `_set_shader_parameters()` or `_update_material()` are called at all, or the screen does not use that material; without it, the new size is not applied exactly once. |
| `test_ui_on_top` | `[folder]` | Off by default, the panel's shader has `depth_test_disabled` or `ALPHA`, or a priority other than 0, or the pointer's laser and target lose their own shaders or priority 0. On, for each of the 8 combinations of `transparent_bg`, `unshaded` and `linear_filtering`, the shader lacks `depth_test_disabled`, an `ALPHA` write, `unshaded` or the filter, or the material's priority is not the chosen one; turned off it keeps them. A `custom_material` is not used as it is. With `laser_on_top` the laser or the target keep the depth test, their priority is not above the panel's, or the colour is lost; turned off, their shaders or priority 0 do not come back; `GXDKFingertipTouch` lacks the properties. With a window (without `--headless`), the centre of the screen shows the panel through the wall with the option off, or not over it with the option on; with a folder, screenshots of both. |
| `test_ui_on_demand` | none | Renders are counted as the `UPDATE_ONCE` requests of the viewport's script. An idle panel at 30 fps renders other than ~60 times in 2 s continuous, or at all on change, or its viewport still processes; on change, a text change does not render 1-2 times or keeps rendering, a hover or a press on a button through the panel's area does not render or does not hover or press it, a press or a release on a label (nothing redraws) does not render exactly once, `request_update()` not once, a 1 s tween of a rectangle not 25-32 times at 30 fps or keeps rendering after it, a resize, a child added, removed or hidden does not render, or a removed child still makes it render; back to continuous, under 10 renders in 30 frames; a change every frame renders other than 8-11 times in a second at 10 fps, 28-31 in 30 frames at −1, or at all at 0. 10 identical panels have other than 1 shader or 10 materials; `always_on_top` shares the default shader, has no `depth_test_disabled`, changes another panel's or two such panels do not share theirs; turned off, it is not back to the shared one; a transparent background or nearest filtering share the default shader. The new viewport size or a subrect's UVs do not arrive at once; the panel does not process without a custom material or processes with one. The keyboard's viewport is not on change, renders while idle for 60 frames, or a key hovered, pressed and released renders fewer than 2 times. |
| `test_physics_sleep` | none | The box with a `GXDKGrabPoint` does not fall asleep within 360 frames after being released, after leaving a `GXDKSnapZone` or with the hand still 2 cm away; `GXDKGrabPoint` or `GXDKRigidBodyBehaviour` warn with `can_sleep` on or do not warn with it off; `GXDKPhysicsMonitor` does not count 3 bodies (1 awake that can't sleep, 1 sleeping, 1 frozen) or its performance monitor does not give 1 awake; with a ragdoll of three `PhysicalBone3D`s (and another of two not simulated), it counts bones before simulating, does not count 3 awake when the simulation starts, 3 sleeping within 360 frames (and the `physical_bones_sleeping` monitor), 0 after stopping, or counts the bones as rigid bodies. |
| `test_physics_engine` | none | The running engine is not one of `SERVER_CLASSES`; the server reports active objects with one awake body when it is Jolt, or none when it is Godot Physics; with `DEFAULT`, `is_jolt()` does not follow the running engine or the warning does not say `"DEFAULT" (Godot Physics)` on Godot Physics; a warning shows with Jolt or is missing without it; setting `"Jolt Physics"`, `"GodotPhysics3D"` or `"Dummy"` by hand does not give `is_jolt()` only for the first. |
| `test_bone_visualiser` | none | A 6-bone skeleton does not get 7 visuals (the origin's included) at their bones' pose and length, or the count is not still 7 visuals and 7 children 20 frames later; the visualiser still processes frames once it has its skeleton; a visual whose bone did not move is written again; the origin visual does not follow bone 0; after the skeleton goes to 2 bones there are not 3 visuals and 3 children, the 4 others are not freed or there are more orphan nodes; without the origin visual there are not 2, with no bones not 0; moved under a 4-bone skeleton there are not 4 or it keeps processing. |
| `test_comfort_vignette` | `[folder]` | Still, it is not at 0 or hidden; with the `XROrigin3D` at 2.5 m/s it does not reach `max_intensity` or is not visible; when stopping it does not go back to 0; with the head at 2.5 m/s inside the origin it turns on; a 30° turn in one frame does not give `snap_flash` (±0.05) or does not fade; at 120°/s it does not reach the maximum; a 5 m jump turns it on. With a folder (and a window), a screenshot at the maximum. |
| `test_desktop_simulator` | `[folder]` | It does not activate by itself without XR; the `XRCamera3D` is not current or not at `head_height`; the cursor at the centre does not take the right hand to (0, 0, −0.5); the left click does not give the trigger or does not release it; the box is not grabbed with `G`, does not rise 15 cm when the hand rises 25 or is not released with `G`; `S` does not walk back 30 cm in one second; the aliases `move` and `grab` do not carry the left stick and the grip or do not go back to rest; `Q` held half a second does not tilt the head 30° to 60° to the left (the camera's X less than 0.5 on the origin's up), `X` does not level it or `head_roll = -90` does not turn the camera's X down; with `L` three wheel steps move the right hand less than 5 cm or the left one more than 1 mm differently, or `L` again does not unlink them; `F2` does not go to the free camera or back. Keys and mouse through `Input.parse_input_event()`. |
| `test_simulator_scenes` | none | Hanging from the root it does not activate; the stage's `XRCamera3D` is not made current; a scene's own `Camera3D` does not stay current, or the status line shows meanwhile; the `XRCamera3D` or the status line do not come back when that camera goes; `is_staged()` is true without staging; `load_scene()` or `reset_scene()` without staging do not change or reload the scene; the simulator stays on in a scene with `DISABLE_MARK`, turns on when it reloads, or does not turn on in the next unmarked scene. Helper scene: `gxdk_test_stage_no_simulator.tscn`. |
| `test_hand_zone` | none | The hand does not settle; entering the zone does not give `entered`, the progress during the hold is not between 0 and 1, `held` is not given once after `hold_time` or `exited` when leaving, or the cues do not play `hand_entered`, `hand_held` and `hand_exited`; with `max_speed` a shaking hand is held or a still one is not; with `min_speed` a stroking hand makes no progress or a still one adds to it; `play_named()` does not emit `CUSTOM` and the names, or a `GXDKCues` with `custom_cues` warns; a button facing +Z is pressed from behind, is not pressed from the front past `press_ratio`, does not release, or its cues do not play `button_pressed` and `button_released`. |
| `test_idle_work` | none | A button's cap is written at rest (30 frames enabled, 30 disabled); a tip of the `gxdk_fingertip` group 8 mm down does not push the cap at least 7.5 mm (the cap not 0.1 mm from its rest minus the offset) or gives other events than one `pressed` and one `released`; 20 frames after the tip leaves the cap is written in the next 30 or is not exactly at its rest; a cap moved by hand at rest is not put back. A snap zone writes its captured body in 30 still frames or the body is not in place; moving the zone 30 cm in 15 frames gives fewer than 15 writes or leaves the body more than 0.1 mm off; it writes after the zone stops; a body moved by hand is not put back. |
| `test_inventory` | none | Adding, stacking or the rejections (`FULL`, `NOT_ACCEPTED`, `section_full`) give other counts or signals; in a slot with one item the hand is not `HOVER` with the `CUSTOM` focus, gripping is not `PULL` with the pickup off, pulling out does not put the item in the hand or letting it go in the slot does not store it, or the cues are missing; a full slot stores the body or does not reject it; the view does not open, close when let go, give a tile to the other hand or a pressed tile to the opener; a key is not placed in the snap zone, another is not returned or a bolt is not dropped; the slot takes the grip with a grabbable of the world within reach; `from_dict()` does not give back `to_dict()`; a definition with `scene_path` saved to a `.tres` references the scene as a resource, loads the scene when the definition loads or a section accepts it by tags, or `get_scene()` does not give the bolt's scene; the estimated hips are not below and to the side, move with a 20° head turn or do not follow a 90° one; the slots do not follow the full-body avatar. |
| `test_inventory_view_3d` | none | With the 3D view set on `GXDKBodyInventory.view` at run time, opening the back slot does not give the tiles in order (a stack of 5, one of 2, a free tile, two keys), two tiles overlap, they do not face the head, a counter, a miniature's mesh or material, a colour or the full section's name colour is wrong, the `MultiMesh` does not have one instance per tile, badge and plate or its material is not opaque; letting go does not close it and turn its area off; the other hand's grip, the fingertip's press or the laser's press and release does not give the tile's item to the right hand; `flash_section()` does not colour the section; the `ROWS` layout does not show 5 tiles. |
| `test_walk_movement` | `[folder]` | With `W`, `S`, `D` (and `W` crouched) in half a second the distance deviates more than 15 % from the configured speed, drifts more than 5 cm or keeps going more than 10 cm after release; a 3 m/s push to the side with the stick at rest is under 2 m/s two frames later, slides less than 0.3 m or does not slow down to 5 cm/s in a second; the down arrow does not crouch or stand up; the held right arrow does not give a single −30° step or the left one does not undo it; the held up arrow jumps more than once, rises outside 0.6–1.0 m at 4 m/s, 0.22–0.38 m at 2.4 m/s 0.6–1.0 m at 4 m/s without `keep_jump_impulse`, or 0.1–0.45 m without it and with `GXDKRaycastBody.compensate_gravity` off, or does not come back to the floor; in three seconds towards the wall it does not get within 0.6 m of it, or the body or the camera go through; the smooth turn deviates more than 10° from 90° in one second. |
| `test_locomotion_control` | none | With `W` held half a second the walk does not move 0.9 m when it should, or moves more than 0.1 m while a priority 5 provider has control, while `locomotion_enabled` is off, while a teleport aims or while the right hand holds a `StaticBody3D`; a priority -1 provider pauses it; `take_control()` does not give control, `active_provider_changed` does not give `[provider, null]`, or a freed provider keeps it; with locomotion off the body moves more than 2 cm vertically or `locomotion_enabled_changed` does not give `[false, true]`; with `teleport_takes_control` off the teleport takes control; a walk added by code under the teleport's hand stays enabled or walks during an aim, or is not enabled again after it; holding the bar `is_climbing()` is false or climbing does not take control, a priority 30 provider does not take it from climbing, or climbing keeps it after letting go. |
| `test_hand_inspector` | none | With the right pointer aimed at a panel and the left hand next to a box, the report does not give the panel as `pointing_at`, the box as `near` and nothing held, or the snap zones are not `Slot: Battery` and `EmptySlot` empty; the numbers are not 1 pointing, 1 near, 0 holding, 2 zones and 1 filled; after grabbing the box and adding an override with priority 5, `holding` is not the box, `grab_point` its `Handle`, `near` empty, the overrides `Lever [5]` and `Box [1]`, the numbers 1 holding and 0 near, the `GXDK/hands_holding` monitor 1, `report_changed` came fewer than twice, or the text does not say `holds Box by Handle` and `Slot: Battery`; with `show_overlay` there is no visible `Label3D` with the text under the camera, or it stays visible when turned off; the debugger view fed with the report does not show the box, the grab point, `Lever [5]` and the battery. |
| `test_simulated_hands` | none | Before `hand_tracking` there is a hand tracker or a hand is tracked; on, a hand is not tracked by hand tracking, its `GXDKTrackedHandInput` is not active or the controller keeps its pose; on either hand the open, fist, point and thumbs up shapes do not give exactly `open_palm`, `fist`, `point` and `fist` (`fist` + `thumbs_up` turned with the thumb up), or the pinch shape does not pinch with the tips under 5 mm; `pinch_levels` from 0 to 1 do not bring the tips closer step by step, pinch below 0.5 or not at 1, or on the way back the pinch does not follow `release_distance`; a pinch next to a box does not grab it or opening it does not drop it; the pointing index coming down on a `GXDKPressButton` does not press it once; off, the hand tracker stays, the hand is still tracked, the input active, the controller without its pose or the hand with an aim ray. |
| `test_tracked_hand` | none | Without hand tracking there is an aim ray, an input or the node is active; with it the aim ray is more than 0.5° off the line from the shoulder through the pinch point, or the `GXDKPointer` more than 1° or 2 mm off the ray; the tips 3, 1.5, 3 and 5 cm apart do not give not pinching, pinching, pinching, not pinching, `grip` is not 1.0 and `trigger_click` true while pinching (and `null` after), or `pinched`, `released` and the button signals are not emitted once; a pinch with the ray on a `GXDKUI2Din3D` does not click its `Button` once; a pinch next to a box does not grab it, the trigger is pressed while holding, or opening the pinch does not drop it; open, fist, point, thumbs up and an open palm towards the head do not give exactly `open_palm`, `fist`, `point`, `fist` + `thumbs_up` and `open_palm` + `palm_to_head`; a pose with an action does not press it while it lasts and release it after; a hand derived from the controller pinches, aims or has poses; losing the tracking while pinching does not release the pinch, its buttons, the aim ray and the poses; with `XROrigin3D.world_scale` at 2 the aim ray is more than 2 mm off the scaled pinch point or 0.5° off its direction at scale 1, or `get_joint_position()` of the index tip is more than 2 mm off the scaled joint. |
| `test_wrist_panel` | none | At rest a panel is shown, visible or its body is in the physics world, or a signal arrives; a 0.1 s flick of the palm towards the head or the back of the hand shows it; with the palm towards the head it shows before `show_delay`, or after 40 frames it is not shown, complete (amount 1), visible and in the world, or the other hand's panel shows; turned away it does not hide, or the signals are not shown and hidden once; `enabled` off does not hide it; `always_show` does not show it or it does not hide after it. |
| `test_mantle` | `[folder]` | `GXDKMantleMovement` warns after `GXDKRaycastBody`; grabbing the top edge of a 1.5 m block with the right hand it does not climb; lowering the hand 40 cm, with `FADE` or `SMOOTH`, the signals are not `started` and `finished`, the body does not end within 8 cm of its resting height on the top (the ground's plus 1.5 m), it is not 0.2 m past the edge, `get_last_handhold()` is not the block, the hand still holds or someone keeps control; with a ceiling 1.2 m above the ledge it does not give exactly one `blocked`; a block in `gxdk_no_mantle` gives any signal; turning `locomotion_enabled` off 3 frames into the fade, the fade had not started, it does not end at 0 within 5 frames, the mantle is still running, the signals are not `started` and `finished`, the body does not end on the top or the mantle keeps control. With a folder (and a window), a screenshot on top. |
| `test_world_pull` | | Pulling the right hand back 50 cm the player does not move 0.5 m forwards (8 cm tolerance), the pull does not take control, or after letting go the player keeps moving, the pull keeps control or the signals are not `started 1` and `ended`; pulling down 40 cm it does not rise 0.4 m (or rises with `move_vertically` off) or does not fall back on letting go; both hands turned 30° around their midpoint do not turn it −30° (±4°) or give no two-hand pull; with `two_hand_scale` the hands 1.5 times apart do not give a world scale of 0.667 (±0.03) or 3 times apart do not stop at `min_world_scale` 0.6; a hand on a bar does not climb or pulls; with a `GXDKLongReach` on the hand and a reachable body on its ray, the body is no candidate, the grip does not reach it, or the same grip also pulls (a signal or more than 5 cm); without the body, the grip does not pull. |
| `test_gravity_direction` | | On the floor `up_direction` is not `Vector3.UP` or the body tilts; in an `Area3D` with gravity towards a wall the body is more than 2° off the wall's up after 3 s, rests more than 5 cm off its resting distance on the floor, `up_direction` is off or the handler does not report floor, or the vignette is above 0.05 standing still; turning the head 40° tilts it more than 2°; walking a second with the stick moves it 5 cm along the wall's up, less than 1.5 m along the wall or the vignette stays under 0.2; a snap turn is not 30° (±2°) around the wall's up; pulling the hand 30 cm towards the wall does not lift it 0.3 m (±6 cm) or it does not fall back; the teleport does not aim at the wall (on its face, ±2°), the body does not land there or a floor target is valid; with gravity upside down the body is more than 2° off after 4 s or does not rest on the ceiling. |
| `test_head_in_wall` | | With `FADE` and the head's centre 10 cm or 70 cm past the wall's face the fade is under 1, the arrow is hidden, points more than 25° off back or is not turned 180° on the message, or the black material is not used; with the head back it stays faded; with `PUSH_BACK` the head's sphere goes 1 cm into the wall, it fades or the body is 1 cm off under the neck; with `FADE_TO_PASSTHROUGH` and no interface it is not the black fade or the viewport goes transparent; with a fake alpha blend interface as primary, faded, the blend mode is not alpha blend, the viewport not transparent, the material not the passthrough one or there is no arrow, and after the fade they are not back to opaque; the game's own passthrough is turned off by a fade; leaving the tree faded leaves the viewport transparent; the arrow is turned more than 0.05 rad off 0, −π/2 and π/2 towards forward, right and left, shows without a direction or shows with `fade_show_arrow` off. |
| `test_body_slope_and_turn` | | On a 30° ramp, looking up it or 90° across, the player does not slide 2 cm in half a second or slides more than 10° off downhill; with the body 25° off gravity and `align_body_with_gravity` off, turning the head 40° turns the `XROrigin3D` more than 0.2° in the world or the body tilt changes; with it on (and `upright_factor` 1.5) the origin's yaw around world up moves more than 0.2° or the body does not end upright. |
| `test_floor_rest` | none | At any of those rates the body rests more than 1 cm from the floor over its last second. |
| `test_body_hold` | none | Without a head tracker and XR there is an error or not exactly one warning; the simulator activates with the filter or a prefix, or not by default; `get_locomotion_handler()` from a hand is not the handler; the teleport aims with `follow_locomotion_enabled` and locomotion off; a held body moves (gravity, providers, physical movement, teleport) or `body_held_changed` is not `[true, false, true, false]`; seated, the eyes are more than 1 cm from `eye_height` over the marker, the view is off the marker's −Z, locomotion stays on or the release does not give it back; standing, the eyes are more than 2 cm from the calibrated height. |
| `test_rolled_player` | | Rolled 90° or 180°, in the body's frame: the `IK_ARMS` shoulders' middle is less than 10 cm under the eyes or more than 2 cm from where it was upright, the shoulder line leans more than 0.05 along the body's up, a palm is more than 5 cm from the physical hand's, or the open `GXDKInventoryView`'s X leans more than 0.05 along the player's up, its Y is under 0.5 on it, or it is more than 2 cm or 0.03 rad from its upright pose. |
| `test_path_migration` | | The dry run does not exit with 1 (the Latin-1 script), does not report 8 paths in 6 files or writes anything; the real run does not exit with 1, does not rewrite exactly the `res://` paths of `project.godot` (autoload and plugin), the scene, the script, the C# script (keeping its byte order mark), the shader and the resource, touches `.godot/`, the old kit folder, a `.txt`, a bare mention, the Latin-1 script or the binary `.scn`, loses CRLF, does not report the Latin-1 script as `NOT MIGRATED` or the `.scn` as `RE-SAVE IN THE EDITOR`, leaves a `.gxdk_migration_tmp` file, does not warn about the old folder, the bare mention or reopening the editor, or a second run changes something; a scene with an old path and its `uid=` does not load the kit's scene from `addons/gxdk_advance/`. |
| `test_finger_pose_solver` | `[folder]` | The ray does not hit the object; on box, sphere, cylinder or capsule a vertex of the hand's skin goes more than 0.5 mm in or fewer than 4 fingers touch; on the convex (physics queries) a finger already goes through when open; the GXDK hand with `GXDKFingerPosesModifier3D` puts a tip more than 1 mm from the solver; the right hand on the mirrored point deviates more than 0.5 mm from the left hand's mirror; the `GXDKGrabPoint` saved in a scene does not load with the same transform and poses. With a folder (and a window), screenshots. |
| `test_grab_pose_simulator` | none | It is not grabbed with `G`; the hand does not apply the point's poses; the tips, in the frame of the hand's metacarpal, are more than 2 mm from the solver's; the metacarpal is more than 1 cm from the point; after release it keeps those poses. |
| `test_grab_pose_api` | none | `solve_grab_point()` on a box (right and left hand) or a cylinder (both hands) gives no point, does not add it to the body with the body as owner and the right hand flags, or without poses; fewer than 4 fingers within 2 mm of the shape or the skin goes in more than 0.5 mm; the scene packed from the body does not keep the point with its poses and transform; a body without shapes gives a point. |
| `test_finger_pose_tool` | `[folder]` | Closing does not bring the index tip 2 cm closer to the palm on the GXDK hand or the mannequin; the thumb roll does not turn the metacarpal by ±30° (mirrored), moves where it points or the next joint, or the next phalanx does not carry it; the check flags the kit's poses on the GXDK hand, or misses index and middle into each other or the ring into the palm; a final pose does not close its fingers as `compute_closures()` does, or a change shows in a final pose that does not share it; the proposal changes the GXDK hand's poses or the mannequin's does not pass the check; the thumb twist does not turn the GXDK metacarpal by ±20° about itself, a positive one does not bring the thumb tip 3 mm closer to the index, `GXDKFingerPosesModifier3D` is more than 0.001 rad from `GXDKControllerFingersModifier3D`, or the twist does not reach the avatar's thumb (copied by direction and from rest); a blank profile does not copy the fingers exactly as none; on the hooked mannequin the copy by direction does not turn the metacarpal 10° more than the GXDK one, the copy from rest is more than 1° from the GXDK turn or its twist, the proposal does not copy the thumb from rest or one of its poses is flagged; the thumb up lifts without a pose for it, does not follow the grip and the thumb being away, or its final pose does not lift the thumb 2 cm further from the palm than the fist; a saved profile does not load the same; in game the hands or the arms do not take the avatar's profile, the GXDK hand is more than 0.001 rad from the rig, the avatar's fingertips more than 4 mm (with a thumb twist and a thumb copied half from rest), the thumb lifts before the proximity sensor has spoken or not after it with the grip pressed and the thumb away, or the kit's poses do not come back with `GXDK_HANDS` and without a profile. |
| `test_body_calibration` | none | With the head at 1.62 m and the hands where they give 0.58 and 0.60 m arms and a 1.55 m span, a measurement deviates more than 5 mm; the signals come in another order; the avatar does not receive the arm (its scale does not change) or the height; `GXDKPhysicalMovementHandler` does not receive the height; the saved `.tres` is not read back the same; with the arms down, crouched, moving or with `cancel()` it does not give `BAD_POSE`, `NOT_STANDING`, `MOVED` or `CANCELLED`, or a failure changes the measurements. |
| `test_showroom` | none | The scene does not load or has no uid, or its root is not a `GXDKStageBase`; there is no head tracker right after adding it (the simulator activates after the player), no active simulator, the player's `XRCamera3D` is not current or `is_staged()` is true; one of the 21 stations is missing or has no `Title`, `Sign` or `Spot`; the body, camera, origin or a hand lacks one of its functions, a pickup's mask misses `PICKUP_MASK`, a `GXDKHandFocus` does not find grab, pointer, touch, long reach (and teleport on the right), the mantle warns, the wrist panel has no `GXDKUI2Din3D` or look to select or pulling the world is on at the start; a grabbable moves more than 10 cm in the first 120 physics frames; a grab station object has no grab point with finger poses or no cues; the held action does not switch the torch on and off (another body does nothing); the charger does not hold `Battery1`, the lock takes the blue key, does not take the red one or its light is not green; the lamp button, the name field, the closed keyboard or the hand focus button do not give what they should; a node in `gxdk_hand` on the hand zone does not give the entered, held and exited texts; a ball has no throw help towards a target, the tray, puck or long box lack their lock or scale; a handle joint has another motion or no handle, the door does not open to 90° and close with `move_to()`, or its handle has no `press_action`; the long reach modes, the gaze cube, the no-go area, the ledge's `HANDLE` layer or the wall button's facing are wrong; the vignette, overlay, gaze and world pull switches (wall, wrist and station buttons) do not give `[true, false, true, true, false, true, false, true, false]`, the wrist reset is not wired, passthrough without XR turns on, hides the room or does not say "not supported here"; the always-on-top button does not turn the menu's `always_on_top` and every player pointer's `laser_on_top` on and off, or a click on the menu behind the wall does not count; the physics readout counts no bodies or the pose readout does not show and clear `fist`; the inventory's view button does not put the 3D view on the body inventory and then the 2D one back; the gravity zone does not replace gravity towards its wall, or the player put in it does not end standing on the wall (up more than 15° off its normal, or more than 0.3 m from its face). |
| `test_handles` | `[mode -1\|0\|1] [folder]` | A slider stepped into the `is_equal_approx()` band of a limit and then onto it does not report each limit once; with the GXDK player (0) and with the avatar in `IK_ARMS` (1): a handle is not grabbed; the palm is more than 2 cm from its place when grabbing it or while the door and drawer move; pulling a locked drawer by 20 cm, the drawer moves or the player moves more than 1 cm, or the drawer jumps when unlocked with the hand on the handle; the door, pushed to 105°, does not stop at 90°, does not report the limit or does not stay open when released; the door's lever does not turn 40° while held or back on release; the trigger with the hand next to the handle does not close and then reopen the door, or arriving with the trigger pressed counts; the drawer does not stop at 0.35 m, does not report it or lets go too early, or does not let go by itself (and report it) when the hand moves 40 cm further; the lever does not reach 45° or does not return to 0° in a second; the knob deviates more than 10° from the wrist's 150°; the player moves more than 3 cm over the whole test; with `climb_when_locked`, pulling the locked drawer does not move the player at least 10 cm, or moves the drawer; a handle with a `GXDKGrabPoint`, grabbed with the controller 12 cm behind the point inside a wall (the physical hand held about 5 cm back), is not grabbed on its point or the pickup ends more than 1 cm or 5° from it. At the end, as a control, it reports how much GXDK moves the player when pulling a plain `StaticBody3D`. With a folder (and a window), screenshots of the door and drawer with the hand on the handle. |

By default (`check.py --tests`) each one runs without arguments: modes `-1` where accepted,
`IK_ARMS` in the finger ones.

## Tests with a window and a GPU

Headless, Godot has no RenderingDevice: nothing compiles shaders or uploads textures, so a problem
that needs the GPU passes the whole bench. That is how RC8 shipped a stage load with
`use_sub_threads` that froze the main thread on D3D12 and never finished on Vulkan (fork issue
#91, P47, KIT-54). `tests/gpu/` holds the tests that only mean something in a window:

```powershell
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --gpu
python .claude/skills/gxdk-check/check.py --output "<scratchpad>/check" --tests --gpu
```

- `--gpu` copies the imported host to `<output>/host_gpu/`, adds texture streaming (as games use
  it) and turns the shader and pipeline caches off, so every run compiles its shaders like the
  first launch of a game (with a warm cache the frozen load finished). Then it runs each
  `tests/gpu/test_*.gd` **in a window**, on real time, once per renderer and driver: Forward+ and
  Mobile on Vulkan, and on Windows also on D3D12. One at a time (each opens a 640×480 window);
  about 40 s in all on the desktop. Logs: `<output>/gpu_<test>_<method>_<driver>.log`.
- The tests are `SceneTree` scripts run with `-s`, not scenes, and do not name the kit's classes or
  preload `gxdk_test_bench.gd`: either makes the main thread compile kit scripts before the load,
  and with them compiled the frozen load finished. A watchdog thread prints
  `FAIL … the main thread is frozen` (no frame for 5 s) or `FAIL … the load does not finish` after
  60 s and kills the process, since a frozen main thread cannot fail by itself; `check.py` also
  stops a test after 120 s.
- A load on one thread can still stall, rarely (once in 46 runs on 2026-12-13, Mobile on D3D12,
  main thread alive): if one pair fails once, run `--gpu` again; a pair that fails again is a
  real regression.
- It needs a desktop with a GPU: **CI does not run it**. Run it before every release and after
  any change to how the kit loads, instances or renders a stage.

| Test | Checks |
|---|---|
| `test_gpu_passthrough_fade` | `GXDKEffectFade`'s fade to the real world (P49) in a transparent `SubViewport` over opaque red: the centre pixel is opaque red without fade, transparent (alpha 0) at passthrough fade 1, part red and part transparent at 0.5 (Forward+ 0.74 and alpha 0.50; Mobile 0.54 and alpha 0.33, its buffer keeps 2 bits of alpha), and opaque black with the black fade. |
| `test_gpu_staging_load` | The GXDK staging loads the showroom with its default settings, shows it and renders 30 frames. With `-- sub` it turns on `GXDKStaging.load_with_sub_threads`, to reproduce #91. |

By hand, with sub-threads on, on the host `check.py --gpu` leaves (2026-12-13, RTX 2070 Super,
Godot 4.8: froze 4 of 4 runs on D3D12, did not finish 3 of 4 on Vulkan; off, every run loaded in
3-5 s):

```powershell
& "C:/GODOT/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe" --xr-mode off --rendering-method mobile --rendering-driver d3d12 --path "<output>/host_gpu" -s res://tests/gpu/test_gpu_staging_load.gd -- sub
```

## Editor tests

Each `tests/editor/<name>/` folder is a **test plugin** (`plugin.cfg` + `plugin.gd`).
`check.py --tests` copies it to the host's `res://addons/<name>/`, enables it and opens the
headless editor (`--headless --editor`). The plugin sets up its scene, uses the editor tools,
prints `OK <name>` or `FAIL <name>: …` and closes the editor. Then `check.py` leaves the host as
it was. The log stays in `<output>/editor_<name>.log`. The `ERROR: Parameter "t" is null` of
`texture_2d_get` when saving comes from the scene thumbnail without a window and does not count.
The editor would open again the scenes of its last session (the previous editor test's); Godot 4.8
does it after the plugin has opened its own, whose root then leaves the tree. So `check.py`
deletes the host's `.godot/editor/editor_layout.cfg` before each editor test, and each plugin still
opens its scene with an `_open_scene()` that waits until it is the edited one and stays so.

To see it with a window (for example for a screenshot), copy the folder by hand to
`<output>/host/addons/`, add it to `editor_plugins/enabled` of its `project.godot` and open
`--editor` without `--headless`. `gxdk_test_grab_pose` also takes the dock screenshot with
`GXDK_CAPTURE` ([grab pose tool](../features/grab-pose-tool.md#tests)); `gxdk_test_finger_pose`, the
pictures of its [user manual](../features/finger-pose-manual.md#tests).

## Notes

- **Models:** the Meshy mannequin ([models and licenses](models-and-licenses.md)).
- **`OK`/`FAIL` thresholds:** from the measurements with the mannequin on 2026-11-28.
- **Camera:** `desktop_camera()` is a `GXDKFreeCamera` from the
  [desktop simulator](../features/desktop-simulator.md) without keyboard, current and placed with
  `look_from()`, because without an XR session nobody makes the `XRCamera3D` current. The tests
  that move controllers use fake trackers (`add_controller_tracker()`, or
  `new_controller_tracker()` to give its inputs before registering it) to set each pose by hand,
  `palm_toward()` to turn a controller's palm, and `remove_trackers()` to take them away; the
  whole simulator is tested in `test_desktop_simulator`.
- **Reading bones:** outside the modifiers' pass the skeleton gives the pose without IK; the tests
  read the bones in `skeleton_updated` (`read_bones()`).

## Results (without a headset)

On 2026-12-12 the whole bench passes with **Godot 4.8** (KIT-43): every test scene and the
editor tests. On simulated time (KIT-45, fork issue #81) it passed three runs in a row, in 386, 338
and 329 s with the import (the 55 scene tests in 245, 180 and 181 s), against 969 s (824 s of
scene tests) in real time the same day; the slowest scenes went from 72 to 8 s
(`test_controller_fingers`), 68 to 8 s (`test_avatar_representation`), 54 to 6 s
(`test_grab_behaviour`) and 51 to 7 s (`test_handles`). The measurements below were taken with Godot 4.7.2 and were not taken again.

With the scene tests in a pool (KIT-46, fork issue #82), on 2026-12-13 on the same desktop (12
CPUs, busy with other programs at 70-90 % throughout, so single figures vary by up to 2x): the whole
bench with the default 4 jobs took 186, 231, 201, 202 and 217 s, against 335, 335 and 554 s for the
previous `check.py` in between, and 495 and 605 s with `--jobs 1`. The 55 scene tests took 99-163 s
with 4 jobs (217-375 s one by one); the 7 editor tests, now next to them, are the longest chain
(100-165 s against 74-97 s alone, since they keep real time and share the CPU). A cold import
always needed the second `--import`; with the import cache restored the first one was clean.
Every run gave the same 62 results, all `OK`.

All `OK` as of 2026-12-13 (60 scenes, `test_arm_ik`, `test_full_body_motion`, `test_hand_freed`, `test_hand_bone_tables`, `test_body_caches` and `test_bone_stretch`, `test_idle_work` and `test_ui_on_demand` included, plus the seven editor tests). Measurements with the mannequin:

- **Bone stretch** (`test_bone_stretch`, fork issue #86): the skin scale and the bind poses put
  every vertex within 0.4 µm of the code before the issue (378 µm for a bone 0.5° off its axis,
  inside the 1° allowance). Two arms whose stretch changes every frame, per frame on the desktop,
  legacy → skin scale: the calls 24-29 → 14-16 µs, the skeleton's update after them 15-17 →
  6-7 µs. The arms modifier's whole pass (about 400-440 µs out of reach) does not show it above
  the noise.

- **Idle work** (`test_idle_work`, `test_grab_behaviour` and `bench/bench_idle_work`, fork
  issue #87): a button at rest writes its cap 0 times (5 writes while pushed 8 mm, then 0); a
  still snap zone writes its body 0 times in 30 frames, 15 in 15 frames while it moves (within
  0.1 mm), 0 after. Every other scene test prints what it printed on `main` (timings, object ids
  and line numbers aside), except the showroom's readout: 'awake 8 · sleeping 16' instead of
  'awake 9 · sleeping 15' (the blue key next to the lock that holds the red key now sleeps, P45).
  `bench_idle_work`, desktop editor build, headless, the code before #87 → after, scripts per
  physics frame: the whole idle scene (100 grabbables with behaviour and cues, 20 buttons, 5 hand
  zones, 5 snap zones holding a body; 5 runs each, alternated) 670-780 µs mean (medians 606-635)
  → 175-195 µs (medians 154-159), with 238 → 138 nodes processing physics; with the test player
  as well 745-878 → 284-329 µs (one outlier run of 791). By part (medians of 3 runs, minus the
  empty scene's 4-10 µs): 100 behaviours 300-330 → about 0 µs (103 → 3 nodes); their 100 cues
  about 490-640 → 100-190 µs (an idle cue's tick 2.7-3.4 → 0.8 µs in a loop); 20 buttons 75-83
  → 29-49 µs; 5 hand zones 10-12 → 4-5 µs. The snap zones' process frame does not show the
  write it saves above the noise (7-13 → 9-11 µs): its cost is on the physics side (the body
  pushed to the server and what touches it kept awake).
- **Editor and debug tools** (fork issue #90): `test_bone_visualiser` keeps 7 visuals for 6
  bones where the code before grew to 17 nodes in 20 frames (the origin visual made again every
  other frame), and frees the 4 visuals of the bones a skeleton loses (they stayed in the tree).
  Per frame, 26 bones, desktop editor build: 36-61 µs before, 5-12 µs per skeleton update now,
  nothing while the skeleton is still. The finger pose preview, per editor frame while editing:
  preview 2 µs + evaluation of both sides 379 µs on the mannequin's arms (129 µs on the GXDK
  hands) and a skin update every frame before; now 0 evaluations and 0 skin updates in 20 still
  frames, 2 evaluations per change. The grab pose dock's check four times a second: 40-51 →
  12-16 µs. `test_physics_engine`: Godot 4.8 starts Godot Physics with `DEFAULT` (1 active
  object reported for one awake body; 0 on a host set to Jolt, where the test passes too).
- **Body caches** (`test_body_caches`, fork issue #85): every frame equal to the code before;
  with the shape thresholds at 0 the dump is bit for bit main's. Means per frame on the desktop,
  legacy → current: arms 460-480 → 400-407 µs, full body 106 → 98 µs, controller fingers 86-99 →
  50-53 µs; the hand writes 11-17 of its 32 shape transforms per frame while moving.
- **Modes:** the avatar's palm 1–1.3 cm from the physical one in `IK_ARMS` and 1–2 mm in
  `FULL_BODY`; head 12.5 cm from the camera in the four poses (crouched included).
- **Arms' IK** (`test_arm_ik`, 2026-12-11): elbow at most 0.7 cm into the torso, at most 3.9° of
  swivel per centimetre of hand, the forearm at most 1.5° per 2° of hand roll, 0.7 cm of elbow
  sideways per 5 mm of reach; the shoulder follows from 0.84 of the arm and rises 5.1 cm with
  the hand overhead. Two arms: 288 µs arm only (307 µs without the #76 properties), 503 µs with
  fingers, on the desktop.
- **Full body moving** (`test_full_body_motion`, 2026-12-11): 12 steps walking 2.4 m, planted
  feet slide at most 0.07 cm per frame, knees at most 7° from their foot and 2 cm per frame beyond
  the ankle, feet 0.1 cm under the floor; the arms stretch to about 1.9 times their length
  reaching 0.5 m further (the chest does not follow the hands).
- **Wall:** the physical hand stays 5–12 cm from the face in the three modes.
- **Forearm:** with forearms the right hand stays at y = 1.03 (`IK_ARMS`) and 0.99
  (`FULL_BODY`), on the low wall; without them it goes down to 0.75.
- **Fingers against the wall:** without `avatar_shapes` the fingers stay 1–7 cm in front of the
  wall (the physical hand already brakes them); with them, between 6 mm in front and 1 mm inside.
- **Controller fingers:** index from 7.3 to 4.5 cm from the palm with the trigger; middle from 6.9
  to 2.9 cm with the grip (`IK_ARMS`). The same with `CONTROLLER_HAND=1` in `FULL_BODY`.
- **Grab:** the 12 grabs (6 objects, from the front and from above) are taken and follow the hand
  in both modes. The palm stays 1–1.5 cm from the face, except the book from above (4 mm inside,
  within the threshold) and from the front (on the face). 15 of 15 phalanges touch, except with the
  book.
- **Loading screen** (`test_staging_loading_screen`): by default the cached reload does not show
  the screen; with `always_show_loading_screen` and 1.5 s it shows once, stays in view 2.50 s of
  engine time (1.5 + 1 s of fade-out) and the stage is instanced 61 frames (1.0 s) after, when the
  fade-in ends. Logo and text reach the screen in both cases. About 2 s on simulated time
  (2026-12-12; 19 s in real time). The screen processes each of the 4 times it shows, not once
  hidden (the logo's angle stays put for 5 frames), not while the staging is hidden, and again
  once shown (P47, 2026-12-13); without P47 the three "hidden" checks fail.
- **Mixed reality** (`test_mixed_reality`): passthrough signals `[true, false, true]` with the
  fake interface; room colliders hit the wall at z = −0.5 and the floor at y = 0.000 (origin at
  (2, 0, 1)); 3 planes, 1 anchor and floor at 0.000 m at the end. A few seconds.
- **Desktop simulator** (`test_desktop_simulator`): active on entering the tree, camera at 1.70 m,
  hand at (0, 0, −0.5) with the cursor at the centre, a box grabbed with `G` rising 0.247 m of
  0.25, 2.45 m backwards with `S` in one second. Without the head tracker error.
- **A rolled player** (`test_rolled_player`, 2026-12-18): in the body's frame the `IK_ARMS` shoulders'
  middle stays at (0.002, −0.272, 0.056) m from the eyes at 0°, 90° and 180°, the palms 1.0 and
  1.3 cm from the physical hands and the inventory panel's X 0.000 along the player's up. Without
  P50: (0.226, −0.019, 0.026) m at 90° and the panel's X 0.768 along up.
- **Walking** (`test_walk_movement`): 1.21 m forwards in half a second (of 1.25), 0.97 backwards
  and sideways (of 1.0), 0.60 crouched (of 0.625), 2 mm drift; one −30° step with the arrow held,
  90.0° of smooth turn in one second, a 0.78 m jump (0.28 m at 2.4 m/s; 0.78 m without
  `keep_jump_impulse`, 0.27 m without it and with `compensate_gravity` off) and, against the wall, the body 0.30 m from the
  face and the camera 0.20 m.
- **Handles** (`test_handles`): with both hands, door at 90.0° (the hand at 105°), drawer at
  0.350 m and released by itself when the hand moves away, lever at 45.0° and back to 0.0° in one
  second, knob at 150.0°; palm within 1 mm of its place; the locked drawer neither moves nor moves
  the player (0.000 m) and the player moves 1-1.3 cm over the whole test. The door's lever turns
  while held and the trigger closes and reopens the door; the climbable locked drawer moves the
  player. The control with a plain `StaticBody3D` moves the player 0.2-0.4 m. About 25 s.
- **Grabbing bodies** (`test_pickup_bodies`): with `queue_free()`, no null exception or engine
  warning; with `free()`, no null exception and two engine warnings for one frame. Without P6, a
  `get_rid` `SCRIPT ERROR` every frame. With the controller turned 60°, the box and the
  `PhysicalBone3D` turn 60.0° and rise the hand's 15 cm; without P7, the bone turns 0.1°. Finger
  poses: the point's while held (also after re-adding its override without poses), the
  higher-priority override's while it is there and the hand's own on release. About 20 s.
- **Physics sleep** (`test_physics_sleep`, Godot Physics in the host): the box falls asleep in
  16-49 frames in every case.
- **Grab behaviour** (`test_grab_behaviour`): with Y locked the box moves 0.150 m to the side and
  0.000 m up; with X and Z locked it turns 44.1° around Y and under 0.01° around X and Z; with all
  three, 0.0°. Two hands: 1.40 apart, 0.60 together. The swing leaves at 1.71 m/s and 4.7 rad/s
  plain, 3.32 m/s with ×2, 1.05 m/s with a 1 m/s top and 0.0 rad/s with no spin. At range with Y
  locked: 0.10 m to the side, 0.000 m up. Throw help (4.96 m/s, a target 12° off): the plain throw
  passes 0.382 m from it, the helped one 0.055 m and strength 0.5 0.212 m; a target 30° off turns
  it 0.0°.
- **2D panels on change** (`test_ui_on_demand`, fork issue #88): an idle panel at `target_fps` 30
  renders 30 times a second continuous and 0 on change; 10 panels with the same settings share 1
  shader (10 before). A plain `SubViewport`, the keyboard's before, renders every frame its panel
  is in view.
- **Gaze pointer** (`test_gaze_pointer`, `dwell_time` 0.6 s): halfway the progress is 0.50 and the
  ring shows it 1 cm in front of the gaze point; one click at the end and none while staying; the
  method body, the grouped body and the press button selected once each; the fake eye tracker
  selects the body the eyes look at while the head looks at the wall.

## Findings

- **Simulator when freeing a player** (fixed on 2026-11-28, seen with `test_handles`):
  `GXDKDesktopSimulator._refresh_origin()` filtered its origins with a lambda with a typed
  parameter and assigned the untyped result to an `Array[XROrigin3D]`. Freeing the current
  `XROrigin3D` gave a `SCRIPT ERROR` every frame and the simulated hands stayed referred to the
  freed origin.
- **Core bug** (fixed on 2026-11-29 with patch
  [P6](../changes/core-patches.md#p6--gxdk-collision-exception-of-a-freed-body)): if an object that
  was still a collision exception of the player was freed (GXDK removes it from the released
  object when it stops touching the hand, after a delay), `get_collision_exceptions()` returned a
  null and `GXDKPhysicalMovementHandler` and `GXDKRaycastBody` failed with `get_rid` every frame.
  `test_pickup_bodies` reproduces it. The grab test still waits for GXDK to remove the exception
  before freeing each object (`_free_object()`), although it is no longer needed.
- **Collision exception timer** (fixed on 2026-11-29 with patch P12): it skipped the pair after
  each erased one; `test_collision_exception_timer` fails without the fix.
- **Flattened arm next to the shoulder** in `IK_ARMS` with the mannequin, seen from outside (solved
  on 2026-11-28): it was not the twist. With the skin computed on the pose, the arm section between
  10 % and 40 % of its length measures 6.0 × 4.5 cm against 6.2 × 4.8 cm at rest (under 8 %), and
  `twist_share` only turns the forearm. It was the open, ragged cut of the arms model, between 4 and
  11 cm from the shoulder, which edge-on looked like a plate. `tests/models/cap_arms.py` caps it
  and `test_arm_shoulder` checks it.
- **First value of a fake button** (seen on 2026-11-29 with `test_hand_focus`): the first
  `set_input()` of a `bool` input on an `XRControllerTracker` emits `button_released` even with
  `false`. With a `GXDKTeleport` in Toggle mode that release toggles a teleport on. The test gives
  the tracker its inputs before `XRServer.add_tracker()`, so the hand does not hear it.
- **A removed tracker stays in the hands** (seen on 2026-12-02 with `test_simulated_hands`):
  `XRServer.remove_tracker()` emits `tracker_removed` *before* erasing the tracker, so
  `GXDKCollisionHand._update_trackers()` finds it again and keeps it. The simulator first takes
  the data away from its hand trackers (`has_tracking_data = false`, `invalidate_pose()`), as a
  real hand that stops being tracked.
- **A "cached" stage that was not** (seen on 2026-12-12 when moving the bench to simulated time,
  fork issue #81): nothing kept the test stage's `PackedScene`, so it left the resource cache and
  `reset_scene()` loaded it again in a thread. In real time that load ended during the 1 s fade to
  black and the screen stayed hidden; on simulated time the fade takes a few milliseconds of wall
  clock and the screen showed. The test now holds the `PackedScene`, as a game that preloads its
  stages does.
- **Big hands:** the mannequin has a hand 0.416 times the arm (`measure_hand.gd`), against
  `hand_ratio = 0.30`; in `IK_ARMS` the hands come out at scale 0.79.

## Pending validation on the headset

From the loading screen: the hitch when instancing a big stage with the screen in view, that custom logo and text read well, and, before a game turns `load_with_sub_threads` on, that every stage loads with it on the Quest (P47: about 12 % faster for the showroom headless on the desktop, but it hung with a GPU on the desktop, #91).

The rest: palm alignment with the controller, how the shoulder and the
elbow feel (the elbow direction and the shoulder following the hand, #76), the full body's steps
(their cadence and the hips going down for the feet, #76), how grabs and fingers look with real controllers, and the capped
shoulder stump from above. See [decisions](../changes/decisions.md#pending-validation-on-the-headset).

## Adding a test

1. `tests/test_<thing>.gd` with `extends Node3D` and
   `const Bench := preload("res://tests/gxdk_test_bench.gd")`, and `tests/test_<thing>.tscn` with a
   single node and the script (by path, without `uid`).
2. Always end with `Bench.finish(get_tree(), "<thing>", _failures)`.
3. Wait with `Bench.physics_frames()` / `Bench.seconds_to_frames()`, not with the wall clock
   ([simulated time](#simulated-time)), and use the other `Bench` helpers instead of copying them.
4. MIT header (`python misc/workflow_scripts/copyright_headers.py tests/test_<thing>.gd`), clean
   gdlint and a row in the tables above.
