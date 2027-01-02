# Backlog

> **When to read:** when planning or starting a task. Update it when closing each one.
> State: `[ ]` pending · `[~]` in progress · `[x]` done · `[?]` to be decided. Open items have
> their issue in the [fork](https://github.com/lone101/godot-xr-development-kit-advance/issues).

## P0 · Fork base

- [x] 2026-11-28 · **Merge `godotvr/main`** (4 commits: snap group filters, capture callbacks,
  physical bones). No conflicts; fork base at GodotVR `605459a`
  ([origin](../changes/origin-and-remotes.md#history)).
- [x] 2026-11-28 · **Apply P1 and P2** ([patches](../changes/core-patches.md)): CSG floor and
  `null` in the UI. Reproduced and checked without a headset; testing them on the headset is
  pending.
- [x] 2026-11-29 · **Send the P1 and P2 PRs to GodotVR**: opened
  [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136) with P1, P2 and P6.
  Nothing else is sent to the original (KIT-20).
- [x] 2026-12-02 · **Plugin identity**
  ([#15](https://github.com/lone101/godot-xr-development-kit-advance/issues/15),
  [KIT-29](../changes/decisions.md#the-forks-own-decisions-kit-n)): `plugin.cfg` says "GXDK
  Advance" with the release's version, and the kit installs in `addons/gxdk_advance/` instead of
  upstream's `addons/godot-xr-development-kit/` (patch P28). `rewrite_paths.py` rewrites upstream
  before each merge (skill `gxdk-sync-upstream`).
- [x] 2026-12-02 · **How games consume it**
  ([#16](https://github.com/lone101/godot-xr-development-kit-advance/issues/16),
  [KIT-30](../changes/decisions.md#the-forks-own-decisions-kit-n)): the release zip unzipped into
  the game's root and committed; a git submodule pinned to a tag is the documented alternative.
- [x] 2026-12-02 · **Path migration tool** ([KIT-31](../changes/decisions.md#the-forks-own-decisions-kit-n)):
  `tools/gxdk_migrate_paths.gd` on the command line and Project > Tools in the editor (P29)
  rewrite a game's `res://` paths to `addons/gxdk_advance/`
  ([installing and migrating](../changes/install-and-migration.md)).

## P1 · Body extension

- [x] 2026-11-28 · **Body module in this repository**, without depending on any game: the sibling
  folder `body/`
  ([KIT-03](../changes/decisions.md#the-forks-own-decisions-kit-n)). Godot 4.7.2 does not detect a
  `plugin.cfg` inside the kit's folder, so it goes without one, with the GXDK plugin.
- [x] 2026-11-28 · **API language:** English with the `GXDK` prefix, without aliases
  ([KIT-04](../changes/decisions.md#the-forks-own-decisions-kit-n)).
- [x] 2026-11-28 · Finger poses `body/poses/gxdk_fingers_*.tres` and the player
  `body/gxdk_avatar_character_body_3d.tscn`.
- [x] 2026-11-28 · **Test bench** in `tests/` (KIT-05), with `OK`/`FAIL` and `measure_hand.gd`, with a mannequin generated with
  Meshy (20 credits). Run with `check.py --tests`; all `OK` without a headset
  ([test bench](../testing/test-bench.md)). Seeing them on the headset is pending.

- [x] 2026-12-08 · **Finger poses per hand model** ([#67](https://github.com/lone101/godot-xr-development-kit-advance/issues/67), [#68](https://github.com/lone101/godot-xr-development-kit-advance/issues/68)): the "GXDK Finger
  Poses" dock and `GXDKHandProfile` (poses, per-phalanx roll, copy from rest, thumb twist P35 and
  thumb up; KIT-36, KIT-37, [manual](../features/finger-pose-manual.md)). Pending on the Quest.
- [x] 2026-12-08 · **No hand shear with lengthened arms** ([#69](https://github.com/lone101/godot-xr-development-kit-advance/issues/69)): the arm is lengthened
  through the skin (`GXDKBoneStretch`, KIT-38, [IK arms](../body/ik-arms.md)). Pending on the Quest.
- [x] 2026-12-09 · **Every finger editable in every final pose** ([#71](https://github.com/lone101/godot-xr-development-kit-advance/issues/71)): a finger that is
  not of the final pose edits the pose it shows there ([manual](../features/finger-pose-manual.md#4-edit-the-fingers)).
- [x] 2026-12-11 · **Joint gizmos in the Finger Poses tool** ([#72](https://github.com/lone101/godot-xr-development-kit-advance/issues/72), KIT-39): a
  handle per phalanx (its curl; the base one, curl and spread) and, on an avatar, one for each
  phalanx's roll, on every finger of every final pose, with undo and the sliders' limits; a
  **Handles** option chooses how many show. **Focus view** centres the 3D view on the hand shown
  ([manual](../features/finger-pose-manual.md#handles)). Pending: with the mouse in a window.
- [x] 2026-12-11 · **Recompute the hand's deformation from the bones** ([#73](https://github.com/lone101/godot-xr-development-kit-advance/issues/73), KIT-40):
  `GXDKHandSkin` (skin weights of the hand from its finger bones), computed, previewed and saved
  from the dock's Skin section as a file of the game that `GXDKHandProfile.hand_skin` uses and
  `GXDKPlayerAvatar` applies. Tuned against the kit's GXDK hand (separate fingers, weighted by
  hand): 0.38 mm from the artist's in a fist, and spoiled weights brought from 3.7 mm to 0.9 mm;
  the skin between two fingers keeps both. Tests `test_hand_skin` and the editor one
  ([manual](../features/finger-pose-manual.md#7-skin-the-hand-meshs-weights)). Pending: VR.
- [x] 2026-12-11 · **GXDK hands visible in the editor with IK arms** ([#74](https://github.com/lone101/godot-xr-development-kit-advance/issues/74)): the
  hands hid when the scene opened, but GXDK shows its mesh again whenever it builds it (a hand
  property that changes, the hand's script reloading) or `show_hand_mesh` is set. Now
  `GXDKAvatarCollisionHand` remembers `preview_external()` and `GXDKPlayerAvatar` checks it every
  editor frame ([player body](../body/player-body.md#modes)); editor test
  `tests/editor/gxdk_test_avatar_preview`.
- [x] 2026-12-11 · **One representation: GXDK hands, IK arms or full body** ([#75](https://github.com/lone101/godot-xr-development-kit-advance/issues/75), KIT-41,
  patch P36): `GXDKPlayerAvatar.mode` is the only choice of what is drawn and the hands obey it
  through `GXDKCollisionHand.set_visuals_hidden_by()`, in the editor and in game, for
  `GXDKAvatarCollisionHand` and plain `GXDKCollisionHand`, without writing `show_hand_mesh` or
  `enable_ghost_hand`; the hands come back without a usable model or when the avatar leaves the
  tree; one avatar per pair of hands; configuration warnings
  ([player body](../body/player-body.md#one-representation-kit-41)). Tests
  `test_avatar_representation` and `tests/editor/gxdk_test_avatar_representation`. Pending on the
  Quest. Not covered: freeing a hand node in game leaves its RID in the exclusion lists of
  `GXDKRaycastBody` and `GXDKPhysicalMovementHandler` (core), which log an error every frame.
- [x] 2026-12-11 · **IK arms and full body without jumps** ([#76](https://github.com/lone101/godot-xr-development-kit-advance/issues/76), KIT-42):
  the elbow points from where the hand is and no longer flips or goes into the torso, the
  shoulder follows a raised or long reach, the arm and the leg straighten softly at full reach,
  the forearm's twist does not jump past half a turn; in `FULL_BODY` the hips go down for the
  feet to reach the floor, the knees point over their feet and the steps keep up with the body
  ([IK arms](../body/ik-arms.md#elbow-shoulder-and-forearm-twist-kit-42),
  [full body](../body/full-body.md#every-frame)). Tests `test_arm_ik` and
  `test_full_body_motion`. Pending on the Quest. Not done: the chest following the hands when
  reaching far.
- [x] 2026-12-12 · **Menus and lasers always on top** ([#79](https://github.com/lone101/godot-xr-development-kit-advance/issues/79), P40, KIT-44):
  `GXDKUI2Din3D.always_on_top` / `render_priority` and `GXDKPointer.laser_on_top` /
  `laser_render_priority`, off by default, so a menu opened next to a wall and its laser show
  ([UI](../features/ui-and-pointer.md#always-on-top-fork-issue-79)); the showroom's
  `AlwaysOnTop` station. Test `test_ui_on_top`. Pending on the Quest.
- [x] 2026-12-12 · **A hand freed in game leaves no RID behind** ([#77](https://github.com/lone101/godot-xr-development-kit-advance/issues/77), patch P41):
  `GXDKCollisionHand` removes its exception from the player's body when it is freed, so
  `GXDKRaycastBody` and `GXDKPhysicalMovementHandler` no longer log an engine error every frame,
  and `GXDKPlayerAvatar` forgets the freed hand before its rebuild. Test `test_hand_freed`.
  Pending on the Quest.
- [x] 2026-12-12 · **No orphaned avatar model after a script reload** ([#78](https://github.com/lone101/godot-xr-development-kit-advance/issues/78)):
  `GXDKPlayerAvatar` marks the model it builds (`MODEL_META`) and each rebuild frees every marked
  child, so reloading its script in the editor no longer leaves the old model behind
  ([player body](../body/player-body.md#one-representation-kit-41)). Editor test
  `gxdk_test_avatar_reload`.
- [ ] **Hand size in `FULL_BODY`** ([#70](https://github.com/lone101/godot-xr-development-kit-advance/issues/70)): an option to scale only the hands of a
  full-body model, without shear and keeping grab and fingertip consistent.

## P2 · Improvements found

- [x] 2026-11-28 · **Configurable loading screen logo and texts** from outside (replaces P3): patch
  P4, `GXDKStaging`'s `Loading Screen` group (`loading_screen_logo`, `_splash`, `_continue_text`,
  `_button_icon`) ([KIT-06](../changes/decisions.md#the-forks-own-decisions-kit-n)). Tested
  without a headset (`test_staging_loading_screen`); the headset is pending.
- [x] 2026-11-28 · **Always-shown loading screen** as a `GXDKStaging` option: patch P5,
  `always_show_loading_screen` and `minimum_loading_screen_time`. Tested without a headset; the
  headset is pending.
- [x] 2026-11-29 · ~~Send the P4 and P5 PRs to GodotVR~~: discarded, nothing else is sent to the
  original (KIT-20).
- [x] 2026-11-28 · **Desktop simulator**: `GXDKDesktopSimulator` and
  `GXDKFreeCamera` in `debug/` ([KIT-07](../changes/decisions.md#the-forks-own-decisions-kit-n)),
  with head and controllers simulated as trackers, a free camera and screenshots
  ([controls](../features/desktop-simulator.md)). Tested with `test_desktop_simulator` and with
  the staging; using it by hand for a while to tune controls and sensitivity is pending.
- [x] 2026-11-28 · Generic **walking**: `GXDKWalkMovement` in
  `player/movement_providers/` ([KIT-08](../changes/decisions.md#the-forks-own-decisions-kit-n)),
  with walking, snap or smooth turn, optional jump and crouch and comfort values
  ([locomotion](../features/locomotion.md#gxdkwalkmovement-gxdkmovementprovider)). Tested with
  `test_walk_movement` and the simulator; the headset is pending.
- [x] 2026-11-29 · Generic **comfort vignette**
  ([#8](https://github.com/lone101/godot-xr-development-kit-advance/issues/8)):
  `GXDKComfortVignette` in `effects/vignette/`, child of the `XRCamera3D`. It measures the
  `XROrigin3D`'s movement, so it works with any provider without wiring
  ([locomotion](../features/locomotion.md#comfort-vignette-gxdkcomfortvignette)). The headset is
  pending.
- [x] 2026-12-13 · **Head in a wall**
  ([#92](https://github.com/lone101/godot-xr-development-kit-advance/issues/92), P49, KIT-55):
  push back, or a fade with an arrow to where to move, to black or to the real world
  ([locomotion](../features/locomotion.md#head-in-a-wall-fork-issue-92-patch-p49)). Tested
  without a headset and on the desktop's GPU; the Quest is pending.
- [x] 2026-12-18 · **A player rolled or upside down in zero g**
  ([#94](https://github.com/lone101/godot-xr-development-kit-advance/issues/94), P50, KIT-56):
  `GXDKPlayerAvatar`'s `IK_ARMS` torso, `GXDKInventoryView` and the fade's message follow the
  body's up; the desktop simulator rolls the head with `Q` / `E`
  ([locomotion](../features/locomotion.md#a-body-rolled-or-upside-down-in-free-flight-fork-issue-94-patch-p50)).
  Tested without a headset (`test_rolled_player`); the Quest is pending.
- [ ] **What still assumes world up with a rolled player** (left from #94's sweep, 2026-12-18):
  `GXDKLoadingScreen` turns to follow the camera around world Y (a loading screen shown while the
  player is rolled); `FULL_BODY` with the body rolled is not covered by a test (it was already in
  the body's frame, but its floor ray finds no floor in zero g and puts the feet at the body's
  origin); the fade's message has no test; the desktop simulator's mouse look turns around the
  origin's up, not the tilted head's axes; and `GXDKComfortVignette` counts a game's roll as
  turning, with no option to ignore it. The debug free camera and vector gizmo use world up on
  purpose.
- [x] 2026-11-28 · **Handle, knob or pull component**:
  `GXDKHandle` and `GXDKHandleJoint` in `components/handles/`
  ([KIT-10](../changes/decisions.md#the-forks-own-decisions-kit-n)), with hinge, slider and wrist
  twist, limits, spring return, lock and release by distance; the hand fits with the avatar and
  with the GXDK hands, and the handle never makes the player climb
  ([handles and joints](../features/handles-and-joints.md)). Tested with `test_handles` and the
  simulator; the headset is pending.
- [x] 2026-11-29 · **Handles: lever turn and press**
  ([#9](https://github.com/lone101/godot-xr-development-kit-advance/issues/9)): the lever that turns
  when grabbed (`turn_node`) and toggling open/closed with the trigger with the hand next to the handle
  (`press_action`). Tested
  in `test_handles`.
- [x] 2026-11-29 · **Handles that make you climb when wanted**
  ([#10](https://github.com/lone101/godot-xr-development-kit-advance/issues/10)): patch P15 makes
  `GXDKPickup` honour the custom handler's result, and `GXDKHandle.climb_when_locked` turns a locked
  piece into a handhold. Tested in `test_handles`.
- [x] 2026-11-28 · Reusable **arm and height calibration**: `GXDKBodyCalibration` and
  `GXDKBodyMeasurements` in `body/` (KIT-11, [calibration](../body/calibration.md)). Each game
  provides the UI. Pending validation on the Quest: the estimated shoulder and the tolerance.
- [x] 2026-11-28 · **Hide the head** in full body without scaling the bone (blotches on the Quest): `GXDKHeadMeshSplitter` splits head and neck into a separate mesh that is not drawn
  (KIT-13, [full body](../body/full-body.md#hidden-head-kit-13)). Pending validation on the Quest:
  that the blotches go away.
- [x] 2026-11-28 · Full body **in seated mode** (it came out crouched): `GXDKPlayerAvatar.posture`
  (`STANDING`, `SEATED` or `AUTO` with the calibrated height) and seated hips and legs in
  `GXDKFullBodyModifier3D` (KIT-14, [seated](../body/full-body.md#seated-kit-14)). Pending
  validation on the Quest with real chairs.
- [x] 2026-11-28 · **Avatar shadow** with a head: with `cast_shadows`, KIT-13's split head stays
  `SHADOWS_ONLY` (not seen, casts a shadow); `cast_shadows` can be changed in game
  ([full body](../body/full-body.md#hidden-head-kit-13)). Pending validation on the Quest with
  shadows (blotches).
- [x] 2026-11-29 · Orientation of a grabbed `PhysicalBone3D` (an upstream TODO in
  `gxdk_pickup.gd`): patch [P7](../changes/core-patches.md#p7--gxdkpickup-turning-a-physicalbone3d),
  `GXDK.apply_torque_to_target()` applies a torque impulse to it. Tested with `test_pickup_bodies`
  (60° with the controller at 60°; before, 0.1°). Seeing it on the headset with a real ragdoll
  (with joints) is pending.
- [x] 2026-11-29 · `finger_poses` in the override system (an upstream TODO): patch
  [P8](../changes/core-patches.md#p8--gxdkcollisionhand-finger-poses-in-the-overrides).
  `add_target_override()` accepts optional finger poses, the highest-priority override that has
  them wins and the hand no longer loses its own on release. `GXDKControllerFingersModifier3D`
  (KIT-12) and `GXDKArmsModifier3D` look at `get_current_finger_poses()`. Tested with
  `test_pickup_bodies`.
- [x] 2026-11-29 · Documented **physics layer** convention with constants (KIT-15):
  `GXDKPhysicsLayers` in `misc/` (1 world, 2 pickables, 19 handles, 20 UI, 21-23 zones and inactive
  from KIT-09, 32 reserved by `GXDK`), used by `GXDKHandle`, the tests and the KIT-09 study
  ([physics layers](../architecture/physics-and-utilities.md#physics-layers)).
- [x] 2026-11-29 · **Null collision exception** (a core bug, seen in the test bench on 2026-11-28):
  if an object that was still a collision exception of the player was freed,
  `GXDKPhysicalMovementHandler` and `GXDKRaycastBody` called `get_rid()` on a null every frame.
  Patch [P6](../changes/core-patches.md#p6--gxdk-collision-exception-of-a-freed-body): GXDK
  removes the exception when the body is freed (by RID) and the loops skip nulls. Tested with
  `test_pickup_bodies`; PR to GodotVR open, #136.
- [x] 2026-11-29 · **Collision exception timer** skipped a pair
  ([#4](https://github.com/lone101/godot-xr-development-kit-advance/issues/4)): patch P12, tested
  with `test_collision_exception_timer`.
- [x] 2026-11-29 · **`GXDKUI2Din3D` recomputed every frame** with a custom material
  ([#3](https://github.com/lone101/godot-xr-development-kit-advance/issues/3)): patch P11, tested
  with `test_ui_custom_material`.
- [x] 2026-11-28 · **Fingers driven by the controller, with and without the controller model in the
  hand** (asked by the user on 2026-11-28). `GXDKControllerFingersModifier3D` gives one closure per
  finger (KIT-12): the thumb half closed with the stick, button or thumb rest touches (a quarter
  with proximity), the index proportional to the trigger and the other three to the grip, smoothed.
  The same with the controller model visible or hidden, with the GXDK hand and with the avatar. The
  desktop simulator gives proximity, touches and analog trigger and grip;
  `test_controller_fingers` measures the curves ([fingers and grab](../body/fingers-and-grab.md)).
  Pending validation on the Quest: that proximity and `trigger_curl` arrive, and the weights and
  speeds.
- [x] 2026-11-29 · **Claude Code skills for the games that use the kit** (asked by the user). Six
  `gxdk-*` skills in `skills/` (with `.gdignore`, they travel with the addon): player and staging,
  grab and handles, avatar, locomotion, no headset and migration. They are imported into the
  game's `.claude/skills/` with a junction or a copy; `check_docs.py` checks their paths (KIT-18,
  [skills for games](game-skills.md)). Seeing them listed in a Claude Code session inside a real
  game is pending.
- [x] 2026-11-29 · **Finger position solver for grabbing and an editor tool to decide how each
  object is grabbed** (asked by the user on 2026-11-28, with this design: move and rotate the
  object, mark a point, the hand places itself and then the hand and each finger are tuned by hand).
  The "GXDK Grab Pose" dock in the object's scene, on its `GXDKGrabPoint`s (KIT-17, patch P9), in
  English since #1. `GXDKFingerPoseSolver` closes the fingers with the mesh's skin until they touch
  the collision shapes, and it is stored in the point's transform and `finger_poses`, which P8
  carries to the hand when grabbing ([grab pose tool](../features/grab-pose-tool.md)). Tested
  without a headset: `test_finger_pose_solver`, `test_grab_pose_simulator` and the dock inside the
  editor (`tests/editor/`). On 2026-12-08 (#64, KIT-35): edit mode with Apply and Reset, the
  solver on the visible mesh, handles for the pick point and the fingers, a user manual, and a
  test with real mouse events. The pose on the Quest is pending. Separate pending items: solving for the `body/` avatar and fingers not colliding with
  each other.
- [x] 2026-11-28 · `IK_ARMS` arm **flattened next to the shoulder** with a model in T pose (sample
  mannequin, seen from outside). It reproduces, but **it is not the twist**: the arm's section next
  to the shoulder changes less than 8 % and `twist_share` only turns the forearm. It was the **open,
  ragged cut** of the arms model (4–11 cm from the shoulder), which edge-on looked like a plate. The
  mannequin now has the stump capped (`tests/models/cap_arms.py`) and `test_arm_shoulder` measures
  it; arm models must come with the cut closed
  ([models](../body/models-and-bones.md#model-requirements)).
- [x] 2026-11-28 · **Study: enabling the physics of grabbables by zones.** Not done (KIT-09): with
  Jolt, sleeping bodies cost almost nothing and each activation adds a spike
  ([measurements](../testing/physics-zones-measurements.md), bench in `tests/bench/`). The next
  three tasks and the measurement on the Quest (P3) came out of it.
- [x] 2026-11-29 · **Recommend or set Jolt**
  ([#5](https://github.com/lone101/godot-xr-development-kit-advance/issues/5)): the plugin warns in
  the editor if the project does not use Jolt (patch P13) and the `gxdk-player` skill says how to
  set it. It is not set automatically: it is a setting of the game's project.
- [x] 2026-11-29 · **Check that GXDK grabbables can sleep**
  ([#6](https://github.com/lone101/godot-xr-development-kit-advance/issues/6)):
  `tests/test_physics_sleep` (a box with a `GXDKGrabPoint` falls asleep after being released,
  after leaving a `GXDKSnapZone` and with the hand still next to it; with Godot Physics, in 16-49
  frames) and a configuration warning with `can_sleep` off (patch P14).
- [x] 2026-11-29 · **Count awake bodies in the debugger**
  ([#7](https://github.com/lone101/godot-xr-development-kit-advance/issues/7)):
  `GXDKPhysicsMonitor` in `debug/`, with its own monitors in the debugger's *Monitors* tab
  ([debugging](../features/debug-and-spectator.md)).

**Found while installing advance.3 in a game (2026-11-30)**, in this order: bugs first, then the
gaps that make games repeat code.

- [x] 2026-12-01 · **Simulator autoload name** ([#42](https://github.com/lone101/godot-xr-development-kit-advance/issues/42)):
  the suggested name `GXDKDesktopSimulator` clashes with the `class_name`; docs and skill only.
- [x] 2026-12-01 · **Simulator takes the camera** ([#43](https://github.com/lone101/godot-xr-development-kit-advance/issues/43))
  from any other camera every frame.
- [x] 2026-12-01 · **Simulator status line in captures** ([#44](https://github.com/lone101/godot-xr-development-kit-advance/issues/44)).
- [x] 2026-12-01 · **Simulator off for one scene** ([#45](https://github.com/lone101/godot-xr-development-kit-advance/issues/45)):
  a marker on the scene root, for tests that move the camera or the controllers by hand.
- [x] 2026-12-01 · **`load_scene()` without staging** ([#46](https://github.com/lone101/godot-xr-development-kit-advance/issues/46)):
  a stage run on its own (F6, tests) changes scene by itself; `is_staged()`. Core patch.
- [x] 2026-12-01 · **Simulator action aliases** ([#48](https://github.com/lone101/godot-xr-development-kit-advance/issues/48))
  for a game's own action map.
- [x] 2026-12-01 · **Custom cue events** ([#50](https://github.com/lone101/godot-xr-development-kit-advance/issues/50)):
  `GXDKCues` plays a game's named events.
- [x] 2026-12-01 · **Game functions in the hand focus** ([#47](https://github.com/lone101/godot-xr-development-kit-advance/issues/47)):
  a weapon, tool or hand menu asks for and gives up the focus.
- [x] 2026-12-01 · **`GXDKHandZone`** ([#49](https://github.com/lone101/godot-xr-development-kit-advance/issues/49)):
  hand within a radius, rest or hold, with cues; plus a wall press button example.

Then, found with the fingertip and walking on 2026-12-01:

- [x] 2026-12-01 · **Fingertip on the avatar's finger** ([#51](https://github.com/lone101/godot-xr-development-kit-advance/issues/51)):
  with `body/`, `GXDKFingertipTouch` touches with the visible index tip
  (`GXDKPlayerAvatar.get_fingertip()`) and respects `position_offset`.
- [x] 2026-12-01 · **Cues on press buttons** ([#52](https://github.com/lone101/godot-xr-development-kit-advance/issues/52)):
  `PRESSED` / `RELEASED` for `GXDKPressButton`, without the warning.
- [x] 2026-12-01 · **TOUCH before GRAB by default** ([#53](https://github.com/lone101/godot-xr-development-kit-advance/issues/53))
  in `GXDKHandFocus.order`: a handle next to a switch turned the fingertip off. Default
  `[TELEPORT, TOUCH, GRAB, CUSTOM, POINTER]`, and the fingertip is also ready over a
  `GXDKPressButton` ([KIT-23](../changes/decisions.md#the-forks-own-decisions-kit-n)).
- [x] 2026-12-01 · **Avatar bones after the IK** ([#54](https://github.com/lone101/godot-xr-development-kit-advance/issues/54)):
  `player-body.md` (with an example), the symptoms table and the `gxdk-avatar` skill say to read
  them in `skeleton_updated`.
- [x] 2026-12-01 · **Jump height** ([#55](https://github.com/lone101/godot-xr-development-kit-advance/issues/55)):
  v²/2g documented next to `jump_velocity` and `keep_jump_impulse` (default true) to turn the jump
  keeper off; `test_walk_movement` checks 4 m/s, 2.4 m/s and the keeper off.
- [x] 2026-12-01 · **Handle with a grab point** ([#56](https://github.com/lone101/godot-xr-development-kit-advance/issues/56)):
  the hand goes to the `GXDKGrabPoint` instead of staying in the air when the physical hand was
  held back from the controller; `test_handles` grabs one through a wall.
- [x] 2026-12-01 · **Grab pose by script** ([#57](https://github.com/lone101/godot-xr-development-kit-advance/issues/57)):
  `GXDKFingerPoseSolver.solve_grab_point()` solves and adds a grab point at a point and normal
  without the dock (`EditorScript`, headless); the dock uses the same `solve_grab_pose()`;
  `test_grab_pose_api`.
- [x] 2026-12-01 · **Ragdolls in the physics monitor** ([#58](https://github.com/lone101/godot-xr-development-kit-advance/issues/58)):
  `GXDKPhysicsMonitor` also counts simulated `PhysicalBone3D`s, awake and sleeping
  (`physical_bones_*` monitors); `test_physics_sleep` checks a ragdoll falling asleep.

## P3 · Quality and maintenance

- [x] 2026-12-02 · Own CI: upstream's checks (`static_checks.yml`, headers, gdlint) and the
  headless test bench (`test_bench.yml`, KIT-27). Locally, the same with
  `.claude/skills/gxdk-check/check.py`.
- [x] 2026-11-29 · **gdlint red because of inherited code**
  ([#2](https://github.com/lone101/godot-xr-development-kit-advance/issues/2)): CI now runs gdlint
  (patch [P10](../changes/core-patches.md#p10--ci-real-gdlint-only-with-new-warnings)) and, like
  `check.py`, only fails with warnings that are **new** against GodotVR
  (`misc/workflow_scripts/gdlint_changed.py`). The inherited warnings stay as upstream's.
- [x] 2026-11-29 · **Everything in English** (KIT-21): documentation, comments, test output, file
  and skill names, commits, issues and releases.
- [x] 2026-12-02 · Run `check.py --tests` (the [test bench](../testing/test-bench.md#in-github-actions))
  in the own CI ([#11](https://github.com/lone101/godot-xr-development-kit-advance/issues/11)):
  Godot 4.7.2 pinned and cached on the runner, about 10 minutes, not for documentation-only
  changes (KIT-27).
- [x] 2026-12-02 · **Whole-kit code review, interaction fixes:** a handle joint's limit reached in
  sub-epsilon steps (the old `test_cues` flake), one owner for the highlight overlay
  (`GXDKHighlight`, patch P30), no `SNAPPED` for a zone's `initial_body`, a teleport press during
  the fade (P31), no per-frame rig scans in the long reach, the head mesh split cache, the virtual
  keyboard on a wall, `add_target_override(..., p_keep_finger_poses)` and the `find_children()`
  wording. The locomotion and tools findings went to a separate change.
- [x] 2026-12-12 · **Test bench on simulated time**
  ([#81](https://github.com/lone101/godot-xr-development-kit-advance/issues/81), KIT-45):
  `check.py` runs the scene tests with `--fixed-fps 60`; the full body and controller fingers
  modifiers take the engine's delta, `GXDKStaging`'s minimum loading screen time counts engine time
  (P42), and the tests wait frames with the shared `Bench` helpers.
- [x] 2026-12-13 · **Test bench throughput**
  ([#82](https://github.com/lone101/godot-xr-development-kit-advance/issues/82), KIT-46):
  `check.py --jobs N` runs the scene tests in a pool of Godot processes (4 by default) with the
  editor tests alongside in a copy of the host, a second `--import` only when the first left
  something pending, and `--import-cache` for the host's import in the Test bench workflow.
- [x] 2026-12-13 · **Arm stretch in the bones' skin scale**
  ([#86](https://github.com/lone101/godot-xr-development-kit-advance/issues/86), KIT-50):
  `GXDKBoneStretch` writes Godot 4.8's `Skeleton3D.set_bone_skin_scale()` instead of the bind
  poses of duplicated skins when the bone points along one of its axes
  ([IK arms](../body/ik-arms.md#lengthening-without-shear-gxdkbonestretch)). Pending on the Quest.
- [x] 2026-12-13 · **No idle per-tick work in the components**
  ([#87](https://github.com/lone101/godot-xr-development-kit-advance/issues/87), P45, KIT-51):
  `GXDKGrabBehaviour` processes only while something has the body, a snap zone writes its body
  and a button its cap only when they move, and the buttons, hand zones, cues, hand focus, held
  action, body inventory and tracked hands build no Array or Dictionary per tick. Pending on the
  Quest.
- [x] 2026-12-13 · **Sub-threaded stage loading and a loading screen that stops when hidden**
  ([#89](https://github.com/lone101/godot-xr-development-kit-advance/issues/89), P47):
  `GXDKStaging` loads stages with `use_sub_threads` (the showroom about 12 % faster headless) and
  `GXDKLoadingScreen` processes only while visible
  ([staging](../features/staging-and-loading.md#gxdkloadingscreen-node3d)). The load time on the
  Quest is pending.
- [x] 2026-12-13 · **Sub-threaded stage loading hangs with a GPU**
  ([#91](https://github.com/lone101/godot-xr-development-kit-advance/issues/91), P47, KIT-54):
  RC8's `use_sub_threads` froze the main thread on D3D12 and never finished on Vulkan with Godot
  4.8 when shaders compiled during the load; it is now `GXDKStaging.load_with_sub_threads`, off,
  and `check.py --gpu` loads the showroom in a window with each renderer and driver
  ([test bench](../testing/test-bench.md#tests-with-a-window-and-a-gpu)). The headset is pending.
- [ ] **A stage load on one thread that stalls, rarely** (#91): once in 46 windowed runs (Mobile on
  D3D12, cold shader cache) the load stopped at 33 % with the main thread alive. Find whether it
  happens on the Quest and whether Godot has an issue for it before working around it (a
  synchronous load would freeze the headset's frames).
- [ ] Periodic review of GodotVR adapted to the fork (weekly).
- [ ] Validate on the Quest what has only been tested without a headset
  ([decisions](../changes/decisions.md#pending-validation-on-the-headset)).
- [ ] **Measure physics on the Quest** with Godot's profiler or OVR Metrics: rest with many
  grabbables, the cost of awake bodies and the spike when activating many at once. KIT-09's ×3-4
  scale from the PC to the Quest is an estimate taken from Geekbench
  ([measurements](../testing/physics-zones-measurements.md#scale-to-the-quest-3)).
- [x] 2026-11-29 · License note: the kit's MIT and the mannequin's origin, prompt and license in
  [models and licenses](../testing/models-and-licenses.md). The Meshy account is paid: the
  mannequin belongs to the author and is under MIT.

## P4 · Interaction and locomotion features

Proposed on 2026-11-29 to cover what XR projects usually need and the kit does not have yet. Each
one has its issue in the fork, with the proposal and what "done" means.

**High priority**

- [x] 2026-11-29 · **Held-object action** ([#18](https://github.com/lone101/godot-xr-development-kit-advance/issues/18)):
  the trigger reaches what the hand holds: `GXDKHeldAction`, `_xr_held_action(pickup, pressed)`
  and `_xr_held_action_value(pickup, value)`, no core patch.
- [x] 2026-11-29 · **`GXDKCues`** ([#19](https://github.com/lone101/godot-xr-development-kit-advance/issues/19)):
  haptics, sound and highlight on grab, snap and handle events, set up in the inspector.
- [x] 2026-11-29 · **Fingertip touch** ([#20](https://github.com/lone101/godot-xr-development-kit-advance/issues/20)):
  `GXDKPressButton` and touching a `GXDKUI2Din3D` with the index tip (`GXDKFingertipTouch`).
- [x] 2026-12-01 · **Long reach** ([#21](https://github.com/lone101/godot-xr-development-kit-advance/issues/21)):
  bring an object to the hand with a ray, or hold it at range: `GXDKLongReach` on the hand and
  `GXDKReachable` on the object, function `LONG_REACH` of `GXDKHandFocus`, no core patch.
- [x] 2026-11-29 · **Hand focus** ([#22](https://github.com/lone101/godot-xr-development-kit-advance/issues/22)):
  grab, pointer and teleport don't act at once on the same hand: `GXDKHandFocus`, with patches
  P17 (`GXDKTeleport`) and P18 (`GXDKPickup.get_closest_body()`).
- [x] 2026-12-01 · **Virtual keyboard and number pad** ([#23](https://github.com/lone101/godot-xr-development-kit-advance/issues/23))
  for UI in 3D: `GXDKVirtualKeyboard` (the keys, in any panel) and `GXDKVirtualKeyboard3D` (ready
  to drop, opens on focus, fixed or following the player), no core patch.

**Medium priority**

- [x] 2026-12-02 · **Tracked hands** ([#24](https://github.com/lone101/godot-xr-development-kit-advance/issues/24)):
  pinch to grab or press with hysteresis, an aim ray for the pointer and the teleport, and pose
  signals (`GXDKTrackedHandInput`, `GXDKHandPoseSignals`, `GXDKHandShape`; patch P25).
- [x] 2026-12-01 · **`GXDKWristPanel`** ([#25](https://github.com/lone101/godot-xr-development-kit-advance/issues/25)):
  a panel on the wrist that shows when the palm faces the head, with delays and growing, its
  children out of the physics world while hidden; no core patch.
- [x] 2026-12-01 · **Snap zone improvements** ([#26](https://github.com/lone101/godot-xr-development-kit-advance/issues/26)):
  preview, initial object and recapture delay (patch P21), and key and lock pairs documented; the zone now finds the snap points
  (`find_children()` skipped those without an owner, such as snap points added by code).
- [x] 2026-12-02 · **Grab constraints and throw tuning** ([#27](https://github.com/lone101/godot-xr-development-kit-advance/issues/27)):
  `GXDKGrabBehaviour` (a `GXDKRigidBodyBehaviour`) locks position and rotation axes while held
  (patch P24, also at range with `GXDKLongReach`), scales with two hands and tunes the throw
  (multiplier, smoothing, angular scale, top speed).
- [x] 2026-12-01 · **Teleport targets** ([#28](https://github.com/lone101/godot-xr-development-kit-advance/issues/28)):
  `GXDKTeleportSpot` and no-go areas, arc or line, and the spot of the last teleport
  (patch P22, KIT-24).
- [x] 2026-12-01 · **Mantle** ([#29](https://github.com/lone101/godot-xr-development-kit-advance/issues/29)):
  climb up over a ledge: `GXDKMantleMovement`, with a fade or a smooth move, on top of one
  movement at a time (P20), optional per surface (`gxdk_no_mantle`).
- [x] 2026-12-01 · **One movement at a time** ([#30](https://github.com/lone101/godot-xr-development-kit-advance/issues/30)):
  movement providers that yield to each other: priorities and `request_control()` in
  `GXDKLocomotionHandler`, climbing and teleport take control, `locomotion_enabled` (patch P20).
- [x] 2026-12-01 · **Hand inspector** ([#31](https://github.com/lone101/godot-xr-development-kit-advance/issues/31)):
  what each hand points at, holds and snaps, in the debugger and the headset: `GXDKHandInspector`,
  a "GXDK Hands" debugger tab and monitors (patch P23).
- [x] 2026-12-02 · **Simulated hand tracking** in the desktop simulator ([#32](https://github.com/lone101/godot-xr-development-kit-advance/issues/32)):
  `H` publishes an `XRHandTracker` per hand with open, fist, point, pinch and thumbs up shapes and a
  pinch level (`GXDKSimulatedHand`), so the bench tests tracked hands, poses and the fingertip.
- [x] 2026-12-02 · **Showroom scene** with every component wired ([#33](https://github.com/lone101/godot-xr-development-kit-advance/issues/33)):
  `samples/showroom/gxdk_showroom.tscn`, a station per component made of primitives with its sign
  and teleport spot, generated by `tests/showroom/build_showroom.gd` (KIT-28) and checked by
  `tests/test_showroom` ([showroom](../features/showroom.md)).

**Low priority**

- [x] 2026-12-02 · **Move by pulling the world** with the hands ([#34](https://github.com/lone101/godot-xr-development-kit-advance/issues/34)):
  `GXDKWorldPullMovement`, a movement provider with priority 5: one hand moves, two move and turn,
  with an optional world scale; grabbing and climbing win, no core patch.
- [x] 2026-12-02 · **Gravity in any direction** ([#35](https://github.com/lone101/godot-xr-development-kit-advance/issues/35)):
  walls, ceilings and planets: the body's `up_direction` follows gravity, it turns over under
  gravity upside down, and the raycast body and the physical movement use gravity's up (patch
  P27); walking, teleport, vignette, mantle and pull checked on a wall.
- [x] 2026-12-02 · **Look to select** (dwell) and throw help ([#36](https://github.com/lone101/godot-xr-development-kit-advance/issues/36)):
  `GXDKGazePointer` under the camera (eyes or head, a progress ring, UI panels, press buttons and
  marked objects) and `GXDKGrabBehaviour`'s `throw_help_group`, no core patch.
- [x] 2026-12-02 · **Mixed reality** from the staging ([#37](https://github.com/lone101/godot-xr-development-kit-advance/issues/37)):
  `GXDKStaging.start_in_passthrough` and `GXDKStartXR.enable_passthrough` (patch P26), and
  `GXDKRoom` with the room's planes, mesh and anchors from Godot's OpenXR spatial entities
  (KIT-26, [mixed reality](../features/mixed-reality.md)). Pending on the Quest.

- [x] 2026-12-05 · **Body inventory** ([#63](https://github.com/lone101/godot-xr-development-kit-advance/issues/63)):
  sections (`GXDKInventory`), slots on the body (`GXDKBodySlot`, `GXDKBodyInventory`), the pull
  gesture (`GXDKInventoryHand`), a 2D view with a customisable style (`GXDKInventoryView`), snap
  zones and `keep_until_placed`, key `B` in the simulator, a showroom station
  ([KIT-34](../changes/decisions.md#the-forks-own-decisions-kit-n), [inventory](../features/inventory.md)).
  Pending on the Quest.
- [x] 2026-12-29 · **Pause and hidden hands without input focus** ([#116](https://github.com/lone101/godot-xr-development-kit-advance/issues/116)):
  `GXDKFocusPause`, opt-in, and `GXDKStaging.is_loading()` (patch P65)
  ([KIT-60](../changes/decisions.md#the-forks-own-decisions-kit-n),
  [staging](../features/staging-and-loading.md#gxdkfocuspause-node-the-system-menu-or-the-headset-taken-off-fork-issue-116)).
  Pending on the Quest.
- [x] 2027-01-02 · **The hand on its grab point while held** ([#117](https://github.com/lone101/godot-xr-development-kit-advance/issues/117)):
  `GXDKPickup` no longer keeps the gap between the physical hand and the controller at grab time,
  and the object goes to the hand in 0.1 s instead of jumping (patch P66,
  [grab and snap](../features/grab-and-snap.md#gxdkpickup-child-of-the-hand)). Pending on the Quest.
- [ ] **A 3D view for the body inventory** ([#62](https://github.com/lone101/godot-xr-development-kit-advance/issues/62)):
  tiles or rings as 3D objects instead of the 2D panel, same API.

## Done

- [x] 2026-11-28 · Fork created, cloned and with remotes `origin`, `upstream` and `godotvr`.
- [x] 2026-11-28 · First documentation in `DOC/` (architecture, features, body extension, changes,
  roadmap).
- [x] 2026-11-28 · Skills to change the kit in `.claude/skills/` (KIT-02): core change, new
  component, sync upstream, check and document.
