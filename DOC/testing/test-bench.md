# Headless test bench

> **When to read:** you are going to check without a headset a change in `body/`, the GXDK hands,
> `GXDKStaging`'s loading screen, locomotion, handles or the core, or add a new test.
> **Sources:** `tests/` (KIT-05), `.claude/skills/gxdk-check/check.py`,
> `.github/workflows/test_bench.yml` (KIT-27).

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

The first runs them all (about 10 minutes in total with the import); the second, only those
containing `finger`. Each test's log stays in `<output>/<scene>.tscn.log`. To launch one by hand,
with arguments or with screenshots (without `--headless`), on the host `check.py` leaves:

```powershell
& "C:/GODOT/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --xr-mode off --resolution 960x720 --path "<output>/host" res://tests/test_avatar_modes.tscn -- -1 "<screenshots folder>"
```

### In GitHub Actions

The **Test bench** workflow (`.github/workflows/test_bench.yml`, fork issue #11) runs the same
`check.py --tests` on `ubuntu-latest` with Godot 4.7.2's Linux build, pinned in `GODOT_RELEASE`
and cached with `actions/cache` (downloaded from `godotengine/godot-builds` only on a cache miss).
It runs on pushes to `main` and pull requests against it, except when they only touch `DOC/`,
`skills/` or `*.md` files (KIT-27), and by hand from the Actions tab (`workflow_dispatch`, or
`gh workflow run test_bench.yml --repo lone101/godot-xr-development-kit-advance`). It fails when
`check.py` does (any `FAIL`, a `SCRIPT ERROR`, a Godot load error or a missing `.uid`); then the
"Logs of the failing tests" step prints the last 200 lines of each failing test's log, and every
log is uploaded as the `test-bench-logs` artifact. gdlint runs in another workflow,
**Static checks**, and the documentation check (`check_docs.py`, with PyYAML) in **Docs checks**
(`.github/workflows/docs_checks.yml`), on every push and pull request. To move to another Godot version, change `GODOT_VERSION` and `GODOT_RELEASE`.

Without a headset there are two `ERROR: GXDK: Couldn't locate head tracker!` per player, from
`GXDKPhysicalMovementHandler`, and one `ERROR: OpenXR: Failed to initialize` per `GXDKStartXR`
(the staging): they come from the core and do not count as failures. A `SCRIPT ERROR` does.

## Files

| File | What it is |
|---|---|
| `gxdk_test_bench.gd` | Utilities (`preload`, no `class_name`): player with the mannequin (`make_player(mode)`), fake controller trackers, boxes, light, desktop camera (`GXDKFreeCamera` without keyboard), screenshots (`GXDKDesktopSimulator.capture_viewport()`), reading bones after the modifiers (`read_bones`) and `finish()`. |
| `test_avatar_modes` | The three `GXDKPlayerAvatar` modes in four head poses. |
| `test_full_body` | `GXDKPlayerAvatar`'s full body: the head hidden by splitting its mesh and its shadow (KIT-13), the split cache, and seated (KIT-14). |
| `test_arm_shoulder` | `IK_ARMS` arm next to the shoulder with the mannequin in T pose: arm section in the pose against rest, closed stump and `twist_share`. |
| `test_hand_wall` | Physical hand against a wall, in the three modes. |
| `test_forearm_wall` | `GXDKForearmCollision`: the forearm brakes the hand on a low wall. |
| `test_finger_wall` | Avatar fingers against a wall, with and without `avatar_shapes`. |
| `test_controller_fingers` | `GXDKControllerFingersModifier3D` with the simulator: each finger's curve with trigger, grip, proximity and touches, without jumps, with the GXDK hands and with the avatar, with and without a controller model. |
| `test_finger_grab` | `GXDKShapeGrabPoint` and finger contact when grabbing boxes, cylinders and a sphere. |
| `test_pickup_bodies` | `GXDKPickup` with the GXDK hand: freeing an object that is still a collision exception (patch P6) and turning what is held, a rigid box and a `PhysicalBone3D` (patch P7), and the finger poses of the target overrides (patch P8). |
| `test_held_action` | `GXDKHeldAction`: the trigger on what each hand holds, as a child of a pickup and shared by both hands. |
| `test_cues` | `GXDKCues` on a box, a snap zone and a drawer's handle: grab, held action, pointer, snap, a zone's initial body, detents and limit. |
| `test_fingertip_touch` | `GXDKFingertipTouch` and `GXDKPressButton` with the pointing GXDK hand: pressing, toggle, no press from the side, touching a `GXDKUI2Din3D`, `position_offset`; and with the avatar in `IK_ARMS`, following its index tip and pressing. |
| `test_hand_focus` | `GXDKHandFocus` with a pickup, a pointer, a teleport and a fingertip on the GXDK right hand: laser only on a panel, grab wins over the pointer, nothing else while holding (P17), the teleport owns the hand, lock, game functions (`CUSTOM`), the fingertip before the pickup next to a `GXDKPressButton` and a panel (#53) and the game switching a function. |
| `test_highlight` | `GXDKHighlight` alone (stacked requests, original overlay back, freed owners, an overlay changed meanwhile) and through `GXDKPickup`, `GXDKLongReach` and `GXDKCues` interleaved on one body (patch P30). |
| `test_long_reach` | `GXDKLongReach` and `GXDKReachable` with the GXDK right hand and `GXDKHandFocus`: candidates (opt-in, distance, a UI panel in front, aim help), pulling to the pickup and holding at range. |
| `test_grab_behaviour` | `GXDKGrabBehaviour` (P24) with the GXDK hands: a position lock, rotation locks, scaling a long box with both hands, four throws with different settings, the throw help towards a target and a lock at range with `GXDKLongReach`. |
| `test_gaze_pointer` | `GXDKGazePointer` on a head moved by the test: dwelling on a `GXDKUI2Din3D` button, wandering and looking away, a body with `_xr_dwell_selected`, a grouped body, a `GXDKPressButton`, and a fake eye tracker. |
| `test_virtual_keyboard` | `GXDKVirtualKeyboard` and `GXDKVirtualKeyboard3D` with the pointer on the GXDK right hand: opening on focus, a click on a key, shift, accents, backspace, Enter and Cancel in a `LineEdit` and a `TextEdit`, the number pad and following the player. |
| `test_snap_zone` | `GXDKSnapZone`'s improvements (patch P21) with the GXDK right hand: initial body, recapture delay by hand and by code, the ghost preview, and key and lock with the snap point groups. |
| `test_teleport_targets` | `GXDKTeleport`'s targets (patch P22) with the GXDK right hand: a plain teleport, a `GXDKTeleportSpot` with its facing, forbid and allow groups, areas and layers, spots only, the straight line, and a click during the fade (P31). |
| `test_staging_loading_screen` | `GXDKStaging`'s loading screen options (patches P4 and P5), with the GXDK staging. |
| `test_mixed_reality` | Mixed reality (#37): `GXDKPassthrough` with a fake `XRInterface`, the staging's `start_in_passthrough` and transparent environments (P26), and `GXDKRoom` with fake OpenXR plane, anchor and marker trackers. |
| `test_collision_exception_timer` | `GXDK`'s collision exception timer removes every released pair in one tick (P12). |
| `test_ui_custom_material` | `GXDKUI2Din3D` with its own material: no errors (P2) and no work every frame (P11). |
| `test_physics_sleep` | Grabbables fall asleep (released, after a `GXDKSnapZone`, with the hand next to them), the `can_sleep` warning (P14) and `GXDKPhysicsMonitor`, with rigid bodies and a simulated ragdoll. |
| `test_comfort_vignette` | `GXDKComfortVignette`: walking, stopping, walking for real, snap turn, smooth turn and teleport. |
| `test_desktop_simulator` | `GXDKDesktopSimulator` with the GXDK player: mouse, trigger, grabbing with `G`, walking with `S`, action aliases and free camera. |
| `test_simulator_scenes` | `GXDKDesktopSimulator` as an autoload across scene changes (camera, status line, `DISABLE_MARK`) and `GXDKStageBase` without staging (P19). |
| `test_hand_zone` | `GXDKHandZone` with the avatar's hand (enter, hold, rest, leave), `GXDKCues` named cues and a `GXDKPressButton` on a wall. |
| `test_walk_movement` | `GXDKWalkMovement` with the GXDK player, moved with the simulator's keys: speeds, stopping, a knockback with the stick at rest, crouching, turns, jumping and wall. |
| `test_hand_inspector` | `GXDKHandInspector` (P23): pointer focus, grab candidate, held object and grab point, overrides, snap zones, monitors, overlay and the debugger view. |
| `test_wrist_panel` | `GXDKWristPanel` on each GXDK hand with the simulator: palm towards the head, flick, back of the hand, `enabled` and `always_show`. |
| `test_simulated_hands` | `GXDKDesktopSimulator`'s simulated hand tracking with the GXDK player: switching on and off, the shapes and their poses on both hands, the pinch levels, a pinch grab and the pointing index on a `GXDKPressButton`. |
| `test_tracked_hand` | `GXDKTrackedHandInput` and `GXDKHandPoseSignals` on the GXDK right hand with a fake `XRHandTracker` built from the hand's skeleton: aim ray, pinch, pinch press and grab, poses, a pose action, controller-derived and lost tracking, and the world scale. |
| `test_mantle` | `GXDKMantleMovement` with the simulator: climbing a block's edge and pushing up, with fade and smooth move; ceiling and excluded surface; locomotion turned off during the fade. |
| `test_world_pull` | `GXDKWorldPullMovement` with the simulator: one hand, lifting, two-hand turn and scale, and climbing and the long reach winning over pulling. |
| `test_gravity_direction` | Gravity in any direction (P27) with the simulator: a wall and a ceiling with their own gravity; resting, head turn, walking, snap turn, vignette, pull and teleport on the wall. |
| `test_body_slope_and_turn` | The body on a slope and turning with the head (P27) with the simulator: the slope push does not turn with the head, and the origin does not turn while the body is tilted off gravity. |
| `test_path_migration` | The path migration tool (KIT-31) on a fake game in `user://`: the command line in a second Godot process, dry run and real run, and old paths resolved by UID ([installing and migrating](../changes/install-and-migration.md#tests)). |
| `test_locomotion_control` | One movement at a time in `GXDKLocomotionHandler` (P20): priorities, `locomotion_enabled`, teleport and climbing take control; a provider added by code under the teleport's hand is turned off during an aim (P32). |
| `test_handles` | `GXDKHandle` and `GXDKHandleJoint` with the simulator: door, drawer, lever and knob made of primitives, with the GXDK player and with the avatar; lever turn, trigger toggle, climbable locked drawer, a handle with a `GXDKGrabPoint` and limits reached in sub-epsilon steps. |
| `test_finger_pose_solver` | `GXDKFingerPoseSolver` and `GXDKGrabSurface` (grab pose tool): palm and fingers on box, sphere, cylinder, capsule and convex, with both hands; against the real modifier, mirroring and saving and loading the `GXDKGrabPoint`. |
| `test_grab_pose_simulator` | Grabbing with the simulator a box with a `GXDKGrabPoint` made with the solver: the hand reaches the point and the fingers reproduce the pose. |
| `test_grab_pose_api` | `GXDKFingerPoseSolver.solve_grab_point()` (grab pose by script): box and cylinder, each hand and both, saving. |
| `editor/gxdk_test_grab_pose/` | Test plugin of the "GXDK Grab Pose" dock inside the headless editor: click in the viewport, undo, adjusting a finger, switching hands, mirroring, point list and saving and reloading ([editor tests](#editor-tests)). |
| `editor/gxdk_test_path_migration/` | Test plugin of the Project > Tools path migration entry (P29) in the headless editor: the entry, the preview, the rewrite on confirming and the project settings in memory. |
| `test_body_calibration` | `GXDKBodyCalibration` with the simulator and the avatar: measurements with head and controllers at known positions, signals, applying to the avatar and to GXDK, saving the resource and failures. |
| `test_showroom` | The showroom (`samples/showroom/gxdk_showroom.tscn`, fork issue #33): it loads with its own simulator, every station with its sign and spot, the player's functions, and each station's wiring. |
| `showroom/build_showroom.gd` | The `--script` tool that generates the showroom scene; not a test ([showroom](../features/showroom.md#changing-it)). In a folder of its own: loaded first by `check.py`'s `load_all.gd`, it loads the kit's classes in an order that leaks a script cycle at exit. |
| `gxdk_test_stage.tscn` / `.gd` | A minimal stage (`GXDKStageBase` with `XROrigin3D` and `XRCamera3D`) that records when it was instanced. It does not start with `test_`, so it is not run by itself. `gxdk_test_stage_environment.tscn` is the same with a sky `WorldEnvironment`. |
| `measure_hand.gd` | A tool (`--script`): arm and hand length of a model, by bones and mesh; with a saved `GXDKBodyMeasurements` (`.tres`), also the arm scale it would give. |
| `bench/` | Performance measurements, not tests (they do not start with `test_` and `--tests` does not run them): enabling physics by zones, with its launcher `measure_physics_zones.py` ([measurements](physics-zones-measurements.md), KIT-09). |
| `models/` | The sample mannequin and the scripts that generate it ([models and licenses](models-and-licenses.md)). |

### What each test checks

| Test | Arguments (after `--`) | Fails if… |
|---|---|---|
| `test_avatar_modes` | `[mode 0\|1\|2\|-1] [folder]` | There is a model in `GXDK_HANDS` or it is missing in the others; the avatar's palm (`get_hand_frame`) is more than 5 cm from the physical hand's; in `FULL_BODY`, the model's head is more than 25 cm from the camera. |
| `test_full_body` | `[folder]` | A split mesh stays in `GXDKHeadMeshSplitter`'s cache after its source mesh is freed; with `hide_head`: there are no head meshes, one is visible, they have fewer than 500 triangles or a head and neck triangle stays in the body; the head bone is scaled (< 0.5) or more than 25 cm from the camera. With `cast_shadows` the head is not `SHADOWS_ONLY` and visible, or the body casts no shadow; without them, the head is not off or the body casts a shadow. Seated (`AUTO`, 1.6 m standing, eyes at 1.18 m): it sits before `seated_detect_time` or has not sat after 2 s; hips outside 0.35–0.70 m, a thigh more than 35° from horizontal, a knee less than 25 cm in front of the hip or an ankle more than 20 cm above the floor; leaning 25 cm moves the seat more than 1 cm; back at 1.6 m it does not stand up (hips < 0.8 m). With a folder (and a window), screenshots from outside, from the eyes and looking down, crouched, seated and leaning. |
| `test_arm_shoulder` | `[folder]` | The arms model has open edges (uncapped stump); with the controllers in front of the chest, the width or thickness of the arm between 10 % and 40 % of its length (skin computed on the pose) change more than 15 % against rest; changing `twist_share` moves that section more than 2 mm. With a folder (and a window), screenshots of each shoulder from outside and from behind. |
| `test_hand_wall` | `[mode 0\|1\|2\|-1] [wall_layer]` | The origin of a physical hand passes more than 2 cm through the wall's face. |
| `test_forearm_wall` | `[mode 1\|2\|-1]` | With forearms, the right hand does not stay at least 10 cm higher than without them. |
| `test_finger_wall` | `[mode 1\|2] [box\|mesh\|mesh2]` | With `avatar_shapes`, a finger (tip included) goes more than 2 cm into the wall. |
| `test_controller_fingers` | `[mode 0\|1\|2\|-1 = 0 and 1] [folder]`; `TWO_HANDS=1`, `CONTROLLER_HAND=1` | In one of 22 states (trigger 0–1 in quarters, grip in quarters, `trigger_curl`, proximity and each thumb touch, alone and together) the closure of the thumb, index or middle deviates more than 0.02 from the expected curve, or ring and little do not follow the middle; the index tip does not get closer to the wrist at each trigger step or the middle's at each grip step; the thumb does not move 5 mm when touching, near is not between loose and touching, or the grip moves it more; on a sudden input change, index, thumb or middle jump (fewer than two intermediate values or they go down); with the controller model visible, closures or tips change more than 2 mm; with the avatar, its index or middle do not get 1 cm closer to the palm, or the thumb 3 mm. |
| `test_finger_grab` | `[mode 1\|2] [contact\|no_contact\|no_gxdk] [folder]`; `CONTROLLER_HAND=1` | The object is not grabbed, the palm goes more than 5 mm into it, or the object does not rise at least 15 cm when the hand rises 20. |
| `test_pickup_bodies` | none | After grabbing a box, releasing it next to the hand and freeing it (with `queue_free()` and with `free()`), the player or the hand keep a null collision exception, or with `queue_free()` the engine reports a null body (it counts the errors with a `Logger`); the rigid box or the `PhysicalBone3D` (a bone with its `PhysicalBoneSimulator3D`) are not grabbed or, lifted and with the controller turned 60° about the vertical, turn less than 45° or more than 75°; with the hand's own poses, when grabbing a box with a `GXDKGrabPoint` with poses, re-adding its override without poses, with another higher-priority override with other poses, removing it or releasing, `get_current_finger_poses()` or the `GXDKFingerPosesModifier3D` do not give the expected poses, or the hand's own change. |
| `test_held_action` | none | Without holding anything the trigger sends something; holding a box, pressing and releasing do not give exactly one `_xr_held_action(pickup, true)` and one `false` (and the same signals), `_xr_held_action_value` or `get_value()` do not give 0.5 at half trigger, dropping while pressed does not send the release, grabbing with the trigger pressed counts before releasing it, or with one node for both hands a trigger reaches the other hand's box. |
| `test_cues` | none | Grabbing, the trigger and releasing a box do not give `GRABBED`, `HELD_ACTION` and `RELEASED` once each with the right pickup, the grab sound is not played or the held highlight is not on the mesh only while held; the left hand's pointer does not give `POINTED` once or the pointed highlight; a snap zone does not give `SNAPPED` and `UNSNAPPED` on its cues and on the box's, or its cues keep a freed body; a zone with an `initial_body` gives any cue when the scene loads, is not `is_initial_capture()`, or does not give `UNSNAPPED` on release; a 0.35 m drawer with `detent_step` 0.05 does not give 7 `DETENT` and one `LIMIT`. |
| `test_fingertip_touch` | none | Coming down on the button from above does not give one `pressed`, the cap does not go down at least `press_ratio` of its travel or goes past it, or the tip goes through the stop pad; going up does not give one `released` or the cap does not spring back; two presses in `toggle_mode` do not give on and off; a tip from the side, below the top, presses; on a `GXDKUI2Din3D` the tip has focus 10 cm away, has none 2 cm in front, touching does not press, or the `Button` in the viewport is not pressed exactly once; `position_offset` does not move the tip from the bone (1 mm) or one set before entering the tree is lost; with the avatar in `IK_ARMS`, the tip does not follow it or is more than 1 mm from `GXDKPlayerAvatar.get_fingertip()`, or the button press above fails with it. |
| `test_hand_focus` | none | The teleport starts by itself or something is off at the start; the laser shows without a target or not on the panel, a trigger press on it does not click its `Button` once or leaves the pickup or the teleport on while pressed; next to a box the pointer stays on although it aims at the panel; holding, the focus is not `GRAB` or the pointer or the teleport are on, the teleport button starts a teleport (while holding or after the drop, P17), or dropping with the trigger pressed clicks the panel or turns the pointer on before the release; while the teleport aims the pickup or the pointer are on, or they stay off after cancelling it; `lock_to(POINTER)` leaves the pickup or the teleport on or lets the button teleport, or `unlock()` does not give the focus back to the grab; a ready game function does not take the focus from the pointer, a busy one leaves the pickup, the teleport, the pointer or the other game function on, or `lock_to(CUSTOM)` leaves the pointer or the pickup on; next to a box the fingertip is off, over a `GXDKPressButton` (or in front of a panel) the focus is not `TOUCH` or the pickup is on, the grip there grabs the box, the button is not pressed by the tip, or while holding the box the fingertip is on or presses the button; a pointer the game turns off is turned on again, or freeing the node does not give the functions and the laser back. |
| `test_highlight` | none | Two requests on a mesh do not show the last one, withdrawing one does not show the one below, the last one does not give back the original overlay (or the one set by someone else meanwhile), a freed owner's request stays; the long reach dropping its candidate inside grab range leaves no highlight, or one stays after both leave; a `GXDKCues` pointed highlight and the pickup's leave one behind in either order. |
| `test_long_reach` | none | A box without `GXDKReachable` is a candidate, the reachable one 2 m along the ray is not, `candidate_changed` is not given once, it is not highlighted, the focus is not `LONG_REACH` or the pointer stays on; a box beyond its `max_distance` or behind a `GXDKUI2Din3D` is a candidate; with the ray 3 cm to the side the aim help does not find it. Pulling: during the flight it is not reaching, the player or the hand have no collision exception with the box, the pickup is off or the pointer on; it is not held by the pickup with its `GXDKGrabPoint` within 0.3 m of it, the focus is not `GRAB`, the highlight stays, the events are not one `reach_started` and one `reach_ended(grabbed)`, or releasing the grip does not drop it. At range: raising the hand 0.2 m does not raise the box 0.2 ± 0.08 m keeping its 2 m (± 0.15), the pickup holds it or the focus is not `LONG_REACH`, `range_action` does not push it at least 0.5 m away, or the release leaves it reached or held. |
| `test_grab_behaviour` | none | With Y locked in world space, moving the hand 0.15 m to the side and up does not move the box 0.15 ± 0.04 m to the side or it rises more than 2 cm; with X and Z locked, turning the hand 45° around Y and tilting it 30° turns the box more than 5° around X or Z or not 45 ± 6° around Y; with all three locked it turns. Two hands moving apart do not scale the shape to `max_scale` 1.4 (the grab point scaled or not moved), coming together do not leave `min_scale` 0.6 after the release, or `reset_scale()` does not restore it. The same swing with `throw_velocity_scale` 2 does not leave 1.6 to 2.4 times faster than with `tune_throw` off (or `thrown` is not emitted once), with `max_throw_speed` 1 it leaves faster than 1.05 m/s, or with `throw_angular_scale` 0 it spins. Throw help (×3 swing): with a target 12° off the throw, 1.5 m away and 0.3 m lower, the helped throw does not pass within 0.15 m of it or the plain one passes less than 0.1 m further, strength 0.5 does not pass in between, `throw_helped` is not emitted once, or a target 30° off turns the throw more than 2°. Held at range with Y locked, raising the hand 0.2 m raises the box more than 3 cm. |
| `test_gaze_pointer` | none | Halfway through `dwell_time` (0.6 s) the button is clicked, the progress is not between 0.2 and 0.85, or the ring is hidden, shows another progress or is more than 5 cm from the gaze point; after the time it is not clicked exactly once, or staying clicks again. On the wall the ring shows; wandering 1° (within 3°) does not click; looking away early clicks; the events are not `started`/`selected` and `started`/`cancelled`. The method body, the grouped body and the press button are not each selected once (`_xr_dwell_selected` by the pointer, `pressed`). With a fake `/user/eyes_ext` tracker on the method body while the head looks at the wall, it is not selected or `is_using_eye_tracking()` is false; with `use_eye_tracking` off or the tracker removed, the head is not used. |
| `test_virtual_keyboard` | none | With `open_on_start` off it is open or visible; focusing a `LineEdit` does not open it on that field; a trigger click with the pointer on the "h" key does not type `h`, the field loses the focus, a key can take it, or the field does not emit `text_changed`; Shift does not show `Ñ` on the key, does not type `Ñ` once and turn off, `á` is not typed, backspace does not erase one letter, Enter does not emit the `LineEdit`'s and the keyboard's `text_submitted` once with the text, or does not close it (hidden, panel `PROCESS_MODE_DISABLED`); in a `TextEdit` Enter does not insert a new line or closes it, or Cancel does not put back the text, emit `cancelled` and close it; the number pad has other keys than the digits, backspace, cancel and enter, does not type `12` or is not under half the width; following, it is not 0.45 m in front and 0.3 m below the followed node (1 cm) facing it, or after the node turns 90° it is not in front again (3 cm); under an XR origin turned onto a wall (up = world +X) it is not in front and below along that up, or its up is not the player's. |
| `test_snap_zone` | none | The `initial_body` is not captured at the start or is more than 1 cm from its place by its snap point; grabbing it does not release it or start the `recapture_delay`, or holding it 2 cm off its place during the delay pulls it or shows the preview; after the delay, with the box 30 cm away, the preview shows; 2 cm off its place, the ghost does not show or is not pulled, has other than one mesh or is more than 1 cm from the snap place; 40 cm away it still shows; released in range it is not snapped or the ghost stays; released by code and kept in range, it is snapped again within 10 frames or not after the delay; a lock with `require_snap_point_group` snaps a box whose snap point is not in the group, or does not snap the key within 1 cm of its place by its snap point. |
| `test_teleport_targets` | none | A plain teleport is not valid, has a spot, does not give `started` and `done` or lands more than 10 cm from the target; with a spot 20 cm from the aimed point the teleport does not aim at it, the spot is not highlighted, the target is more than 2 cm from it or does not face its −Z, `teleport_done` does not give it in `get_last_spot()`, `teleported_here` is not emitted once, `aimed_changed` does not give on and off, or the body lands more than 10 cm from it or not facing its −Z; the floor in `forbid_group`, an `Area3D` in it, `allow_group` with nothing in it or `forbid_mask` on the floor's layer leave the target valid, or the area or the floor in `allow_group` do not make it valid; a click on a forbidden place does not cancel or moves the player; with `spots_only` a plain floor is valid or a spot is not; in `LINE` a level hand finds a target, or pointing down the target is invalid, more than 10 cm from the hand's straight line, or the ribbon's `arc_height` is not 0; a click during the fade starts another aim (events other than `["started", "done -"]`), leaves the arc showing or leaves a movement provider off. |
| `test_staging_loading_screen` | none | By default the logo is not `icon.png` or the text is not "Hold trigger to continue", or reloading a cached stage shows the screen; the logo and text set (in game or before entering the tree) do not reach the screen or its `Label3D`; with `always_show_loading_screen` and 1.5 s minimum the reload does not show it, it lasts less than 1.5 s plus the fade (1 s), or the stage is not instanced with it in view. It presses "continue" by itself when the staging asks for it. |
| `test_mixed_reality` | none | `GXDKPassthrough` is supported without an interface, with it not initialized or with only `OPAQUE`, does not prefer `ALPHA_BLEND` (nor fall back to `ADDITIVE`), or turning it on and off does not set the blend mode and `transparent_bg`; the transparent environment changes the original, is not `BG_COLOR` with alpha 0 or loses the sky's light. With OpenXR off the staging's `start_in_passthrough` turns something on; with a fake interface `passthrough_changed` is not `[true]` then `[true, false]`, or the loading screen camera's and the stage's environments are not transparent copies while on and the originals after, a stage loaded in passthrough keeps an opaque sky, or `transparent_environments_in_passthrough = false` does not restore them. `GXDKRoom` under an `XROrigin3D` at (2, 0, 1): it does not find the floor and wall registered before it and the table after, with labels `floor`, `wall`, `table`, the wall `VERTICAL` and 4 × 2.5 m, floor height 0 and global positions within 1 mm; moving the table does not give one `plane_updated`; the nearest plane, `distance_to` and `contains_point` are wrong; with `create_colliders` rays do not hit the wall and the floor within 1 mm, or there are not 3 debug meshes; removing the wall tracker does not give `plane_removed` or its collider stays; a marker becomes a plane or an anchor; the game's plane and room mesh do not give `+`, `~` and `mesh` or the mesh does not collide; colliders stay with `create_colliders` off; the tracked anchor has no UUID or is local; a spatial anchor is supported, or the local anchor is not `gxdk_anchor_1` at the asked global transform; leaving and entering the tree do not drop and find the trackers' planes and anchors; no warning outside an `XROrigin3D`. |
| `test_collision_exception_timer` | none | After releasing the exceptions of three pairs of separate bodies, without delay, one tick of `GXDK._on_collision_check_timer()` leaves a pair or an exception. |
| `test_ui_custom_material` | none | With `custom_material`, 30 frames after changing `display_subrect` and the viewport size (with a transparent background), `_set_shader_parameters()` or `_update_material()` are called at all, or the screen does not use that material; without it, the new size is not applied exactly once. |
| `test_physics_sleep` | none | The box with a `GXDKGrabPoint` does not fall asleep within 360 frames after being released, after leaving a `GXDKSnapZone` or with the hand still 2 cm away; `GXDKGrabPoint` or `GXDKRigidBodyBehaviour` warn with `can_sleep` on or do not warn with it off; `GXDKPhysicsMonitor` does not count 3 bodies (1 awake that can't sleep, 1 sleeping, 1 frozen) or its performance monitor does not give 1 awake; with a ragdoll of three `PhysicalBone3D`s (and another of two not simulated), it counts bones before simulating, does not count 3 awake when the simulation starts, 3 sleeping within 360 frames (and the `physical_bones_sleeping` monitor), 0 after stopping, or counts the bones as rigid bodies. |
| `test_comfort_vignette` | `[folder]` | Still, it is not at 0 or hidden; with the `XROrigin3D` at 2.5 m/s it does not reach `max_intensity` or is not visible; when stopping it does not go back to 0; with the head at 2.5 m/s inside the origin it turns on; a 30° turn in one frame does not give `snap_flash` (±0.05) or does not fade; at 120°/s it does not reach the maximum; a 5 m jump turns it on. With a folder (and a window), a screenshot at the maximum. |
| `test_desktop_simulator` | `[folder]` | It does not activate by itself without XR; the `XRCamera3D` is not current or not at `head_height`; the cursor at the centre does not take the right hand to (0, 0, −0.5); the left click does not give the trigger or does not release it; the box is not grabbed with `G`, does not rise 15 cm when the hand rises 25 or is not released with `G`; `S` does not walk back 30 cm in one second; the aliases `move` and `grab` do not carry the left stick and the grip or do not go back to rest; `F2` does not go to the free camera or back. Keys and mouse through `Input.parse_input_event()`. |
| `test_simulator_scenes` | none | Hanging from the root it does not activate; the stage's `XRCamera3D` is not made current; a scene's own `Camera3D` does not stay current, or the status line shows meanwhile; the `XRCamera3D` or the status line do not come back when that camera goes; `is_staged()` is true without staging; `load_scene()` or `reset_scene()` without staging do not change or reload the scene; the simulator stays on in a scene with `DISABLE_MARK`, turns on when it reloads, or does not turn on in the next unmarked scene. Helper scene: `gxdk_test_stage_no_simulator.tscn`. |
| `test_hand_zone` | none | The hand does not settle; entering the zone does not give `entered`, the progress during the hold is not between 0 and 1, `held` is not given once after `hold_time` or `exited` when leaving, or the cues do not play `hand_entered`, `hand_held` and `hand_exited`; with `max_speed` a shaking hand is held or a still one is not; `play_named()` does not emit `CUSTOM` and the names, or a `GXDKCues` with `custom_cues` warns; a button facing +Z is pressed from behind, is not pressed from the front past `press_ratio`, does not release, or its cues do not play `button_pressed` and `button_released`. |
| `test_walk_movement` | `[folder]` | With `W`, `S`, `D` (and `W` crouched) in half a second the distance deviates more than 15 % from the configured speed, drifts more than 5 cm or keeps going more than 10 cm after release; a 3 m/s push to the side with the stick at rest is under 2 m/s two frames later, slides less than 0.3 m or does not slow down to 5 cm/s in a second; the down arrow does not crouch or stand up; the held right arrow does not give a single −30° step or the left one does not undo it; the held up arrow jumps more than once, rises outside 0.6–1.0 m at 4 m/s, 0.22–0.38 m at 2.4 m/s or 0.1–0.45 m at 4 m/s without `keep_jump_impulse`, or does not come back to the floor; in three seconds towards the wall it does not get within 0.6 m of it, or the body or the camera go through; the smooth turn deviates more than 10° from 90° in one second. |
| `test_locomotion_control` | none | With `W` held half a second the walk does not move 0.9 m when it should, or moves more than 0.1 m while a priority 5 provider has control, while `locomotion_enabled` is off, while a teleport aims or while the right hand holds a `StaticBody3D`; a priority -1 provider pauses it; `take_control()` does not give control, `active_provider_changed` does not give `[provider, null]`, or a freed provider keeps it; with locomotion off the body moves more than 2 cm vertically or `locomotion_enabled_changed` does not give `[false, true]`; with `teleport_takes_control` off the teleport takes control; a walk added by code under the teleport's hand stays enabled or walks during an aim, or is not enabled again after it; holding the bar `is_climbing()` is false or climbing does not take control, a priority 30 provider does not take it from climbing, or climbing keeps it after letting go. |
| `test_hand_inspector` | none | With the right pointer aimed at a panel and the left hand next to a box, the report does not give the panel as `pointing_at`, the box as `near` and nothing held, or the snap zones are not `Slot: Battery` and `EmptySlot` empty; the numbers are not 1 pointing, 1 near, 0 holding, 2 zones and 1 filled; after grabbing the box and adding an override with priority 5, `holding` is not the box, `grab_point` its `Handle`, `near` empty, the overrides `Lever [5]` and `Box [1]`, the numbers 1 holding and 0 near, the `GXDK/hands_holding` monitor 1, `report_changed` came fewer than twice, or the text does not say `holds Box by Handle` and `Slot: Battery`; with `show_overlay` there is no visible `Label3D` with the text under the camera, or it stays visible when turned off; the debugger view fed with the report does not show the box, the grab point, `Lever [5]` and the battery. |
| `test_simulated_hands` | none | Before `hand_tracking` there is a hand tracker or a hand is tracked; on, a hand is not tracked by hand tracking, its `GXDKTrackedHandInput` is not active or the controller keeps its pose; on either hand the open, fist, point and thumbs up shapes do not give exactly `open_palm`, `fist`, `point` and `fist` (`fist` + `thumbs_up` turned with the thumb up), or the pinch shape does not pinch with the tips under 5 mm; `pinch_levels` from 0 to 1 do not bring the tips closer step by step, pinch below 0.5 or not at 1, or on the way back the pinch does not follow `release_distance`; a pinch next to a box does not grab it or opening it does not drop it; the pointing index coming down on a `GXDKPressButton` does not press it once; off, the hand tracker stays, the hand is still tracked, the input active, the controller without its pose or the hand with an aim ray. |
| `test_tracked_hand` | none | Without hand tracking there is an aim ray, an input or the node is active; with it the aim ray is more than 0.5° off the line from the shoulder through the pinch point, or the `GXDKPointer` more than 1° or 2 mm off the ray; the tips 3, 1.5, 3 and 5 cm apart do not give not pinching, pinching, pinching, not pinching, `grip` is not 1.0 and `trigger_click` true while pinching (and `null` after), or `pinched`, `released` and the button signals are not emitted once; a pinch with the ray on a `GXDKUI2Din3D` does not click its `Button` once; a pinch next to a box does not grab it, the trigger is pressed while holding, or opening the pinch does not drop it; open, fist, point, thumbs up and an open palm towards the head do not give exactly `open_palm`, `fist`, `point`, `fist` + `thumbs_up` and `open_palm` + `palm_to_head`; a pose with an action does not press it while it lasts and release it after; a hand derived from the controller pinches, aims or has poses; losing the tracking while pinching does not release the pinch, its buttons, the aim ray and the poses; with `XROrigin3D.world_scale` at 2 the aim ray is more than 2 mm off the scaled pinch point or 0.5° off its direction at scale 1, or `get_joint_position()` of the index tip is more than 2 mm off the scaled joint. |
| `test_wrist_panel` | none | At rest a panel is shown, visible or its body is in the physics world, or a signal arrives; a 0.1 s flick of the palm towards the head or the back of the hand shows it; with the palm towards the head it shows before `show_delay`, or after 40 frames it is not shown, complete (amount 1), visible and in the world, or the other hand's panel shows; turned away it does not hide, or the signals are not shown and hidden once; `enabled` off does not hide it; `always_show` does not show it or it does not hide after it. |
| `test_mantle` | `[folder]` | `GXDKMantleMovement` warns after `GXDKRaycastBody`; grabbing the top edge of a 1.5 m block with the right hand it does not climb; lowering the hand 40 cm, with `FADE` or `SMOOTH`, the signals are not `started` and `finished`, the body does not end within 8 cm of its resting height on the top (the ground's plus 1.5 m), it is not 0.2 m past the edge, the hand still holds or someone keeps control; with a ceiling 1.2 m above the ledge it does not give exactly one `blocked`; a block in `gxdk_no_mantle` gives any signal; turning `locomotion_enabled` off 3 frames into the fade, the fade had not started, it does not end at 0 within 5 frames, the mantle is still running, the signals are not `started` and `finished`, the body does not end on the top or the mantle keeps control. With a folder (and a window), a screenshot on top. |
| `test_world_pull` | | Pulling the right hand back 50 cm the player does not move 0.5 m forwards (8 cm tolerance), the pull does not take control, or after letting go the player keeps moving, the pull keeps control or the signals are not `started 1` and `ended`; pulling down 40 cm it does not rise 0.4 m (or rises with `move_vertically` off) or does not fall back on letting go; both hands turned 30° around their midpoint do not turn it −30° (±4°) or give no two-hand pull; with `two_hand_scale` the hands 1.5 times apart do not give a world scale of 0.667 (±0.03) or 3 times apart do not stop at `min_world_scale` 0.6; a hand on a bar does not climb or pulls; with a `GXDKLongReach` on the hand and a reachable body on its ray, the body is no candidate, the grip does not reach it, or the same grip also pulls (a signal or more than 5 cm); without the body, the grip does not pull. |
| `test_gravity_direction` | | On the floor `up_direction` is not `Vector3.UP` or the body tilts; in an `Area3D` with gravity towards a wall the body is more than 2° off the wall's up after 3 s, rests more than 5 cm off its resting distance on the floor, `up_direction` is off or the handler does not report floor, or the vignette is above 0.05 standing still; turning the head 40° tilts it more than 2°; walking a second with the stick moves it 5 cm along the wall's up, less than 1.5 m along the wall or the vignette stays under 0.2; a snap turn is not 30° (±2°) around the wall's up; pulling the hand 30 cm towards the wall does not lift it 0.3 m (±6 cm) or it does not fall back; the teleport does not aim at the wall (on its face, ±2°), the body does not land there or a floor target is valid; with gravity upside down the body is more than 2° off after 4 s or does not rest on the ceiling. |
| `test_body_slope_and_turn` | | On a 30° ramp, looking up it or 90° across, the player does not slide 2 cm in half a second or slides more than 10° off downhill; with the body 25° off gravity and `align_body_with_gravity` off, turning the head 40° turns the `XROrigin3D` more than 0.2° in the world or the body tilt changes; with it on (and `upright_factor` 1.5) the origin's yaw around world up moves more than 0.2° or the body does not end upright. |
| `test_path_migration` | | The dry run does not exit with 1 (the Latin-1 script), does not report 8 paths in 6 files or writes anything; the real run does not exit with 1, does not rewrite exactly the `res://` paths of `project.godot` (autoload and plugin), the scene, the script, the C# script (keeping its byte order mark), the shader and the resource, touches `.godot/`, the old kit folder, a `.txt`, a bare mention, the Latin-1 script or the binary `.scn`, loses CRLF, does not report the Latin-1 script as `NOT MIGRATED` or the `.scn` as `RE-SAVE IN THE EDITOR`, leaves a `.gxdk_migration_tmp` file, does not warn about the old folder, the bare mention or reopening the editor, or a second run changes something; a scene with an old path and its `uid=` does not load the kit's scene from `addons/gxdk_advance/`. |
| `test_finger_pose_solver` | `[folder]` | The ray does not hit the object; on box, sphere, cylinder or capsule a vertex of the hand's skin goes more than 0.5 mm in or fewer than 4 fingers touch; on the convex (physics queries) a finger already goes through when open; the GXDK hand with `GXDKFingerPosesModifier3D` puts a tip more than 1 mm from the solver; the right hand on the mirrored point deviates more than 0.5 mm from the left hand's mirror; the `GXDKGrabPoint` saved in a scene does not load with the same transform and poses. With a folder (and a window), screenshots. |
| `test_grab_pose_simulator` | none | It is not grabbed with `G`; the hand does not apply the point's poses; the tips, in the frame of the hand's metacarpal, are more than 2 mm from the solver's; the metacarpal is more than 1 cm from the point; after release it keeps those poses. |
| `test_grab_pose_api` | none | `solve_grab_point()` on a box (right and left hand) or a cylinder (both hands) gives no point, does not add it to the body with the body as owner and the right hand flags, or without poses; fewer than 4 fingers within 2 mm of the shape or the skin goes in more than 0.5 mm; the scene packed from the body does not keep the point with its poses and transform; a body without shapes gives a point. |
| `test_body_calibration` | none | With the head at 1.62 m and the hands where they give 0.58 and 0.60 m arms and a 1.55 m span, a measurement deviates more than 5 mm; the signals come in another order; the avatar does not receive the arm (its scale does not change) or the height; `GXDKPhysicalMovementHandler` does not receive the height; the saved `.tres` is not read back the same; with the arms down, crouched, moving or with `cancel()` it does not give `BAD_POSE`, `NOT_STANDING`, `MOVED` or `CANCELLED`, or a failure changes the measurements. |
| `test_showroom` | none | The scene does not load or has no uid, or its root is not a `GXDKStageBase`; there is no head tracker right after adding it (the simulator activates after the player), no active simulator, the player's `XRCamera3D` is not current or `is_staged()` is true; one of the 19 stations is missing or has no `Title`, `Sign` or `Spot`; the body, camera, origin or a hand lacks one of its functions, a pickup's mask misses `PICKUP_MASK`, a `GXDKHandFocus` does not find grab, pointer, touch, long reach (and teleport on the right), the mantle warns, the wrist panel has no `GXDKUI2Din3D` or look to select or pulling the world is on at the start; a grabbable moves more than 10 cm in the first 120 physics frames; a grab station object has no grab point with finger poses or no cues; the held action does not switch the torch on and off (another body does nothing); the charger does not hold `Battery1`, the lock takes the blue key, does not take the red one or its light is not green; the lamp button, the name field, the closed keyboard or the hand focus button do not give what they should; a node in `gxdk_hand` on the hand zone does not give the entered, held and exited texts; a ball has no throw help towards a target, the tray, puck or long box lack their lock or scale; a handle joint has another motion or no handle, the door does not open to 90° and close with `move_to()`, or its handle has no `press_action`; the long reach modes, the gaze cube, the no-go area, the ledge's `HANDLE` layer or the wall button's facing are wrong; the vignette, overlay, gaze and world pull switches (wall, wrist and station buttons) do not give `[true, false, true, true, false, true, false, true, false]`, the wrist reset is not wired, passthrough without XR turns on, hides the room or does not say "not supported here"; the physics readout counts no bodies or the pose readout does not show and clear `fist`; the gravity zone does not replace gravity towards its wall, or the player put in it does not end standing on the wall (up more than 15° off its normal, or more than 0.3 m from its face). |
| `test_handles` | `[mode -1\|0\|1] [folder]` | A slider stepped into the `is_equal_approx()` band of a limit and then onto it does not report each limit once; with the GXDK player (0) and with the avatar in `IK_ARMS` (1): a handle is not grabbed; the palm is more than 2 cm from its place when grabbing it or while the door and drawer move; pulling a locked drawer by 20 cm, the drawer moves or the player moves more than 1 cm, or the drawer jumps when unlocked with the hand on the handle; the door, pushed to 105°, does not stop at 90°, does not report the limit or does not stay open when released; the door's lever does not turn 40° while held or back on release; the trigger with the hand next to the handle does not close and then reopen the door, or arriving with the trigger pressed counts; the drawer does not stop at 0.35 m, does not report it or lets go too early, or does not let go by itself (and report it) when the hand moves 40 cm further; the lever does not reach 45° or does not return to 0° in a second; the knob deviates more than 10° from the wrist's 150°; the player moves more than 3 cm over the whole test; with `climb_when_locked`, pulling the locked drawer does not move the player at least 10 cm, or moves the drawer; a handle with a `GXDKGrabPoint`, grabbed with the controller 12 cm behind the point inside a wall (the physical hand held about 5 cm back), is not grabbed on its point or the pickup ends more than 1 cm or 5° from it. At the end, as a control, it reports how much GXDK moves the player when pulling a plain `StaticBody3D`. With a folder (and a window), screenshots of the door and drawer with the hand on the handle. |

By default (`check.py --tests`) each one runs without arguments: modes `-1` where accepted,
`IK_ARMS` in the finger ones.

## Editor tests

Each `tests/editor/<name>/` folder is a **test plugin** (`plugin.cfg` + `plugin.gd`).
`check.py --tests` copies it to the host's `res://addons/<name>/`, enables it and opens the
headless editor (`--headless --editor`). The plugin sets up its scene, uses the editor tools,
prints `OK <name>` or `FAIL <name>: …` and closes the editor. Then `check.py` leaves the host as
it was. The log stays in `<output>/editor_<name>.log`. The `ERROR: Parameter "t" is null` of
`texture_2d_get` when saving comes from the scene thumbnail without a window and does not count.

To see it with a window (for example for a screenshot), copy the folder by hand to
`<output>/host/addons/`, add it to `editor_plugins/enabled` of its `project.godot` and open
`--editor` without `--headless`. `gxdk_test_grab_pose` also takes the dock screenshot with
`GXDK_CAPTURE` ([grab pose tool](../features/grab-pose-tool.md#tests)).

## Notes

- **Models:** the Meshy mannequin ([models and licenses](models-and-licenses.md)).
- **`OK`/`FAIL` thresholds:** from the measurements with the mannequin on 2026-11-28.
- **Camera:** `desktop_camera()` is a `GXDKFreeCamera` from the
  [desktop simulator](../features/desktop-simulator.md) without keyboard, current and placed with
  `look_from()`, because without an XR session nobody makes the `XRCamera3D` current. The tests
  that move controllers use fake trackers (`add_controller_tracker`) to set each pose by hand; the
  whole simulator is tested in `test_desktop_simulator`.
- **Reading bones:** outside the modifiers' pass the skeleton gives the pose without IK; the tests
  read the bones in `skeleton_updated` (`read_bones()`).

## Results (Godot 4.7.2, without a headset)

All `OK` as of 2026-12-02 (45 scenes, `test_body_slope_and_turn`, `test_path_migration`, `test_showroom`, `test_world_pull`, `test_gravity_direction`, `test_mixed_reality`, `test_grab_behaviour`, `test_gaze_pointer`, `test_tracked_hand` and `test_simulated_hands` included, plus the two editor tests). Measurements with the mannequin:

- **Modes:** the avatar's palm 1–1.3 cm from the physical one in `IK_ARMS` and 1–2 mm in
  `FULL_BODY`; head 12.5 cm from the camera in the four poses (crouched included).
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
  the screen; with `always_show_loading_screen` and 1.5 s it shows once, stays in view 2.49 s
  (1.5 + 1 s of fade-out) and the stage is instanced at 1.01 s, when the fade-in ends. Logo and
  text reach the screen in both cases. About 12 s.
- **Mixed reality** (`test_mixed_reality`): passthrough signals `[true, false, true]` with the
  fake interface; room colliders hit the wall at z = −0.5 and the floor at y = 0.000 (origin at
  (2, 0, 1)); 3 planes, 1 anchor and floor at 0.000 m at the end. A few seconds.
- **Desktop simulator** (`test_desktop_simulator`): active on entering the tree, camera at 1.70 m,
  hand at (0, 0, −0.5) with the cursor at the centre, a box grabbed with `G` rising 0.247 m of
  0.25, 2.45 m backwards with `S` in one second. Without the head tracker error.
- **Walking** (`test_walk_movement`): 1.21 m forwards in half a second (of 1.25), 0.97 backwards
  and sideways (of 1.0), 0.60 crouched (of 0.625), 2 mm drift; one −30° step with the arrow held,
  90.0° of smooth turn in one second, a 0.78 m jump (0.28 m at 2.4 m/s, 0.27 m without
  `keep_jump_impulse`) and, against the wall, the body 0.30 m from the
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
- **Big hands:** the mannequin has a hand 0.416 times the arm (`measure_hand.gd`), against
  `hand_ratio = 0.30`; in `IK_ARMS` the hands come out at scale 0.79.

## Pending validation on the headset

From the loading screen: the hitch when instancing a big stage with the screen in view, and that custom logo and text read well.

The rest: palm alignment with the controller, how the shoulder and the
elbow feel, the full body's steps, how grabs and fingers look with real controllers, and the capped
shoulder stump from above. See [decisions](../changes/decisions.md#pending-validation-on-the-headset).

## Adding a test

1. `tests/test_<thing>.gd` with `extends Node3D` and
   `const Bench := preload("res://tests/gxdk_test_bench.gd")`, and `tests/test_<thing>.tscn` with a
   single node and the script (by path, without `uid`).
2. Always end with `Bench.finish(get_tree(), "<thing>", _failures)`.
3. MIT header (`python misc/workflow_scripts/copyright_headers.py tests/test_<thing>.gd`), clean
   gdlint and a row in the tables above.
