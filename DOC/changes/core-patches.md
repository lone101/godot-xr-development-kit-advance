# Core patches

> **When to read:** before touching any GXDK file or merging upstream.
> **Rule:** every change inside the core is recorded here, with its reason and its state. Nothing
> more is sent upstream (KIT-20); each patch has its issue in the fork.

Base: `git archive 605459a` of GodotVR, ignoring line endings. The merge of `godotvr/main` (2026-11-28, up to `605459a`) touches none of
these files. P1 and P2 are applied in this repository since 2026-11-28; P3 is not applied (P4
replaces it). P4 and P5 are this repository's own (2026-11-28) and open options in `GXDKStaging`.
P6 (2026-11-29) fixes the collision exceptions of a freed body, P7 makes a grabbed
`PhysicalBone3D` turn with the hand and P8 takes the finger poses into the hand's override system.
P9 registers the grab pose dock in the editor and P10 makes CI really run gdlint. P11 and P12
remove repeated work in `GXDKUI2Din3D` and in `GXDK`'s exception timer. P13 and P14 warn in the
editor if the project does not use Jolt or a grabbable can't sleep. P15 lets a custom pickup handler
hand the grab back to GXDK. P16 stops a plain `Node` under the `XROrigin3D` from breaking
`GXDKPickup`'s scan. P17 and P18 open what `GXDKHandFocus` needs: a disabled teleport that forgets
its button, and the body a pickup would grab. P19 lets a stage run on its own (F6, tests) change
scene with `load_scene()`. P20 lets one movement at a time move the player: priorities and
control in `GXDKLocomotionHandler`. P21 gives `GXDKSnapZone` a preview, an initial body and a
recapture delay. P22 gives `GXDKTeleport` spots, no-go areas and a straight line. P23 opens
what the hand inspector reads (the pointer's focus and the hand's target overrides) and
registers its debugger tab. P24 lets a `GXDKGrabBehaviour` lock the axes of what
`GXDKPickup` holds. P27 makes the player follow gravity in any direction (walls, ceilings,
planets). P28 gives the plugin its own identity and install folder, `addons/gxdk_advance/`: a
global, mechanical patch that `rewrite_paths.py` reapplies to every upstream merge. P29 adds the
path migration tool to the editor's Project > Tools menu. P34 registers the finger pose dock and
P35 adds a twist of the thumb's metacarpal to `GXDKFingerPoses`. P37 and P38 keep editor state
out of saved scenes and P39 keeps the teleport's ray a rotation (Godot 4.8, KIT-43). P40 draws a
`GXDKUI2Din3D` panel and the pointer's laser over the geometry (always on top). P41 removes the exception
a freed `GXDKCollisionHand` left in its parent body. P50 lets the player body be rolled or upside
down (zero g): the IK arms, the inventory view and the fade's message follow the body's up. P51
lets a `GXDKSnapZone` keep a grabbed body until the hand pulls it free (pull to release), and P52
makes that pull need both hands for a big piece.

## P1 · `GXDKRaycastBody`: CSG floor

- **File:** `player/movement_providers/gxdk_raycast_body.gd`, in `_process_locomotion`.
- **Change:** `var collision_object : CollisionObject3D = collision.collider` becomes
  `var collision_object = collision.collider` (untyped), with a two-line English comment that
  explains why.
- **Reason:** a `CSGShape3D` with `use_collision` does not inherit from `CollisionObject3D`. The
  assignment gave a `SCRIPT ERROR` on the physics thread and broke the OpenXR frame
  (`XR_ERROR_CALL_ORDER_INVALID`). The `is StaticBody3D` / `is RigidBody3D` checks that follow are
  still safe; a CSG gets the default friction (1.0).
- **Origin:** found with a CSG floor (2026-08-21); applied in this repository on 2026-11-28.
- **Checked (without a headset):** in Godot 4.7.2 `--headless`, a ray against a `CSGBox3D` with
  `use_collision` returns the CSG as `collider`; assigning it to a `CollisionObject3D` variable
  gives `SCRIPT ERROR: Trying to assign value of type 'CSGBox3D'…` and untyped it works. The full
  `GXDKRaycastBody` walking on CSG has not been tested, nor on the headset. gdlint adds no problems
  to the ones the file already has from upstream.
- **State in this repository:** applied (2026-11-28).
- **Upstream:** PR open, [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136)
  (2026-11-29), together with P2 and P6: [draft](upstream-pr-drafts.md#p1--csg-floor).

## P2 · `GXDKUI2Din3D`: null material

- **File:** `components/ui/gxdk_ui_2d_in_3d.gd`, in `_set_shader_parameters()`.
- **Change:** `if display_viewport:` becomes `if display_viewport and _material != null:`, and the
  `else` becomes `elif _material != null:`.
- **Reason:** with `custom_material` the node never creates its internal `ShaderMaterial`
  (`_material` stays `null`), but `_set_shader_parameters()` is still called from the
  `display_subrect` and `display_viewport` setters and from `_process()`. Since `_viewport_size` is
  not updated, `_process()` repeats it every frame: `SCRIPT ERROR: Cannot call method
  'set_shader_parameter' on a null value` in a loop, which froze the start-up.
- **Origin:** found with a `GXDKUI2Din3D` with `custom_material` (2026-08-30); applied in this
  repository on 2026-11-28.
- **Checked (without a headset):** in Godot 4.7.2 `--headless`, a `GXDKUI2Din3D` with a
  `SubViewport` and `custom_material`: before, the error when changing `display_subrect` and in
  every `_process()`; after, none. Without `custom_material`, the parameters (`albedo_texture`,
  `uv_scale`) are still set and the texture becomes `null` when the viewport is removed. Not tested
  on the headset. gdlint adds no problems.
- **State in this repository:** applied (2026-11-28).
- **Upstream:** PR open, [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136)
  (2026-11-29), together with P1 and P6: [draft](upstream-pr-drafts.md#p2--null-material-in-the-ui).

## P3 · Loading screen: a game's own logo

- **File:** `staging/loading_screen/gxdk_loading_screen.tscn`.
- **Change:** texture `2_y53v2` replaced by a game's own logo.
- **Problem:** it is game data inside the core. **It must not come into this repository.**
- **State:** never applied; replaced by [P4](#p4--gxdkstaging-loading-logo-and-texts): a game sets
  `loading_screen_logo` on the `gxdk_staging.tscn` instance in its `main.tscn` and leaves the kit's
  scene untouched.

## P4 · `GXDKStaging`: loading logo and texts

- **File:** `staging/gxdk_staging.gd`: new exports, `_ready()` and a new `_update_loading_screen()`.
- **Change:** `Loading Screen` inspector group with `loading_screen_logo`, `loading_screen_splash`,
  `loading_screen_continue_text` and `loading_screen_button_icon`. Each one, if set, is passed to
  the matching `$LoadingScreen` property (`spinning_logo`, `splash_screen`,
  `press_to_continue_text`, `button_icon`) in `_ready()` (also in the editor, as a preview) and when
  changed. Empty (default), they touch nothing.
- **Reason:** the loading screen is an instance inside `gxdk_staging.tscn`. To change its logo you
  had to edit the kit's scene (P3) or enable "Editable Children" on the instance, which
  saves any touch of the inner nodes in the game's own scene.
- **Origin:** this repository's commit `b4c258d` (2026-11-28). Backlog P2, replaces P3.
- **Checked (without a headset):** `tests/test_staging_loading_screen` (options set before entering
  the tree and in game; by default the kit's icon and "Hold trigger to continue" stay). Not tested
  on the headset.
- **Limit:** an empty value means "the scene's", so the logo can't be removed from here. For that,
  "Editable Children" on the instance or a transparent texture.
- **State in this repository:** applied (2026-11-28).
- **Upstream:** not sent (KIT-20). Draft, as reference:
  [upstream-pr-drafts.md](upstream-pr-drafts.md#p4--loading-screen-logo-and-texts).

## P5 · `GXDKStaging`: always-shown loading screen

- **File:** `staging/gxdk_staging.gd`: new exports and `load_scene()`.
- **Change:** `always_show_loading_screen` (`false`) adds one more condition to the `if` that
  decides whether the loading screen is shown and, with the scene already loaded, instances it with
  the screen in view (before the fade to black) instead of after. `minimum_loading_screen_time`
  (`0.0` s) keeps the screen, once shown, at least that long counted from before its fade-in. With
  the defaults `load_scene()` does the same as before.
- **Reason:** GXDK only shows the screen if the scene has not finished loading when the fade to
  black ends. With cached scenes (going back to a stage, retrying) the `instantiate()`, which can
  take seconds, happens with a black, stuttering view. A subclass of `GXDKStaging` would have to
  **copy** the whole `load_scene()` and review it on every upstream change.
- **Origin:** this repository's commit `26acd20` (2026-11-28). The timers stay like the core's
  (they do not stop with `get_tree().paused`) and, without the option, the instancing still happens
  after the fade.
- **Checked (without a headset):** `tests/test_staging_loading_screen`: by default reloading a
  cached stage does not show the screen; with the option and a 1.5 s minimum it shows it, it lasts
  the minimum plus the fade and the stage is instanced with it in view. Not tested on the headset
  (hitches when instancing with the screen in view and how the minimum time feels).
- **State in this repository:** applied (2026-11-28). The minimum time counts engine time since
  P42 (2026-12-12).
- **Upstream:** not sent (KIT-20). Draft, as reference (it went after P4):
  [upstream-pr-drafts.md](upstream-pr-drafts.md#p5--always-shown-loading-screen).

## P6 · `GXDK`: collision exception of a freed body

- **Files:** `gxdk.gd` (collision exception manager),
  `player/components/gxdk_physical_movement_handler.gd` (`_physics_process()`) and
  `player/movement_providers/gxdk_raycast_body.gd` (`_process_locomotion()`).
- **Change:** `CollisionExceptionPair` stores the RIDs of its two bodies (`rid_a`, `rid_b`) and the
  manager connects to each one's `tree_exiting`. If the body leaves the tree to be freed
  (`queue_free()`), it removes its exceptions with the other body right then; otherwise (`free()` or
  just leaving the tree) it checks with a deferred call and, if it no longer exists, removes the
  remaining body's exception **by RID**. The timer does the same with invalid pairs, which it used
  to just erase from its list. Also, the three loops over `get_collision_exceptions()`
  (`check_body_collision()`, the head fade and the floor ray) skip nulls.
- **Reason:** if an object that is still a collision exception of the player is freed (GXDK removes
  it from the released object when it stops touching the hand, after a 1 s delay), the physics
  server keeps its RID in the `CharacterBody3D`'s list. `get_collision_exceptions()` returns a null
  and, on every call, `ERROR: Parameter "body" is null` (`body_get_object_instance_id`, with Jolt
  and with Godot Physics). `GXDKPhysicalMovementHandler` and `GXDKRaycastBody` failed every frame
  with `SCRIPT ERROR: Cannot call method 'get_rid' on a null value`, forever: the timer erased the
  pair without removing the exception.
- **Origin:** seen in the test bench (`test_finger_grab`, 2026-11-28); fixed on 2026-11-29.
- **Checked (without a headset):** `tests/test_pickup_bodies` grabs a box with the GXDK hand,
  releases it next to the hand and frees it. Without the patch, a `SCRIPT ERROR` every frame; with
  it, no null exception and no engine warning with `queue_free()`. With a direct `free()` there are
  two engine warnings for one frame (until the deferred call) and no `SCRIPT ERROR`. Not tested on
  the headset.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** PR open, [GodotVR#136](https://github.com/GodotVR/godot-xr-development-kit/pull/136)
  (2026-11-29), together with P1 and P2:
  [draft](upstream-pr-drafts.md#p6--collision-exception-of-a-freed-body).

## P7 · `GXDKPickup`: turning a `PhysicalBone3D`

- **Files:** `gxdk.gd`, in `apply_torque_to_target()`, and
  `player/interaction_functions/gxdk_pickup.gd`, in `_handle_picked_up_dynamic()`.
- **Change:** `apply_torque_to_target()` accepts a `PhysicsBody3D` (it was `RigidBody3D`): it still
  applies `apply_torque()` to a `RigidBody3D`, it applies the step's impulse to a `PhysicalBone3D`
  (`PhysicsServer3D.body_apply_torque_impulse(rid, torque × delta)`), as
  `apply_force_to_target()` already does with the force, and with other types it calls
  `push_error`. In `_handle_picked_up_dynamic()`, `if _picked_up is RigidBody3D:` now includes
  `PhysicalBone3D` and the `else` with the TODO is removed.
- **Reason:** a grabbed `PhysicalBone3D` (since `605459a`) followed the hand's position but not its
  rotation: `PhysicalBone3D` has no `apply_torque()` and the code left a TODO.
- **Origin:** an upstream TODO; done in this repository on 2026-11-29.
- **Checked (without a headset):** `tests/test_pickup_bodies` grabs a simulating `PhysicalBone3D`
  (a bone with its `PhysicalBoneSimulator3D`, without a joint) and a rigid box, lifts them and
  turns the controller 60° about the vertical. Before, the bone turned 0.1°; after, 60.0°, like the
  box. Not tested with a ragdoll with joints or on the headset.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20). Draft, as reference:
  [upstream-pr-drafts.md](upstream-pr-drafts.md#p7--turning-a-physicalbone3d).

## P8 · `GXDKCollisionHand`: finger poses in the overrides

- **Files:** `hands/gxdk_collision_hand.gd` (class `TargetOverride`, `add_target_override()`,
  `_update_target()`, the `finger_poses` and `open_finger_poses` setters, new functions
  `get_current_finger_poses()`, `get_current_open_finger_poses()`, `_get_finger_poses_override()`
  and `_update_finger_poses()`) and `player/interaction_functions/gxdk_pickup.gd`
  (`pickup_object()` and `drop_held_object()`).
- **Change:** `TargetOverride` carries optional `finger_poses` and `open_finger_poses`, and
  `add_target_override(target, priority, offset, p_finger_poses = null, p_open_finger_poses = null)`
  receives them. The hand applies to its `GXDKFingerPosesModifier3D` the poses of the
  highest-priority override that has them or, if none, its own `finger_poses` and
  `open_finger_poses`. If the override of a `target` is added again without poses, the ones it had
  are kept (so the offset can be moved without losing them, as `GXDKHandle` and
  `GXDKAvatarCollisionHand` do); since 2026-12-02 (code review) a last argument
  `p_keep_finger_poses = true` set to false clears them instead, without changing existing calls.
  `GXDKPickup` passes the `GXDKGrabPoint`'s poses in the override,
  instead of writing them on the hand, and no longer sets them to `null` on release. With the
  defaults, the previous API works the same.
- **Reason:** an upstream TODO in `pickup_object()`. Grabbing overwrote the hand's own
  `finger_poses` (a game's were lost on release) and another override (a handle, a grab tool) could
  not set poses without fighting the grab.
- **Compatibility:** whoever read `hand.finger_poses` to know the held object's poses must use
  `get_current_finger_poses()`; in this repository, `GXDKControllerFingersModifier3D` (KIT-12) and
  `GXDKArmsModifier3D` already do.
- **Fit with KIT-12 and the grab pose tool:** `GXDKControllerFingersModifier3D` leaves the fingers
  to GXDK when the hand carries poses, whether they come from the grabbed point, another override
  or the hand itself (before, it only looked at the `GXDKGrabPoint`). The grab pose tool gives the
  poses through a `GXDKGrabPoint`, and the controller modifier steps aside by itself.
- **Origin:** an upstream TODO; done in this repository on 2026-11-29.
- **Checked (without a headset):** `tests/test_pickup_bodies` (the hand's own poses, grabbing a box
  with a `GXDKGrabPoint` with poses, updating its override without poses, another higher-priority
  override with other poses, updating it with `p_keep_finger_poses` off, removing it and releasing: at each step, the expected poses in
  `get_current_finger_poses()` and in the modifier, and the hand's own unchanged). The whole bench
  passes (`test_controller_fingers`, `test_finger_grab`, `test_handles`…). Not tested on the
  headset.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20). Draft, as reference:
  [upstream-pr-drafts.md](upstream-pr-drafts.md#p8--finger-poses-in-the-target-overrides).

## P9 · `plugin.gd`: the editor's grab pose tool

- **File:** `plugin.gd`: constant `GRAB_POSE_DOCK`, variable `grab_pose_dock`, in `_enter_tree()`
  and `_exit_tree()`, and new functions `_handles()` and `_forward_3d_gui_input()`.
- **Change:** the plugin creates the "GXDK Grab Pose" dock (`editor/grab_pose/gxdk_grab_pose_dock.gd`,
  new), removes it on exit and passes it `_handles()` (physics bodies and `GXDKGrabPoint`s, only
  while the dock's tab is visible since #64) and `_forward_3d_gui_input()`. The dock only takes the
  viewport click while "Pick point" is active. Its handles come from an `EditorNode3DGizmoPlugin`
  the dock registers itself (`editor/grab_pose/gxdk_grab_pose_gizmo.gd`, KIT-35), so #64 did not
  change `plugin.gd`.
  Before, `plugin.gd` only registered the snap zone gizmo.
- **Reason:** the dock needs the click in the 3D viewport to mark the grab point, and only a
  registered `EditorPlugin` gets it. A `plugin.cfg` of its own does not work: Godot 4.7.2 does not
  list a `plugin.cfg` inside a folder that already has one (KIT-03). An `EditorPlugin` can't
  register another one ([KIT-17](decisions.md#the-forks-own-decisions-kit-n)).
- **Compatibility:** nothing changes at runtime for any project. In the editor one more tab
  appears next to the Inspector, which can be moved or closed.
- **Origin:** backlog P2 (grab tool), done in this repository on 2026-11-29.
- **Checked (without a headset):** `tests/editor/gxdk_test_grab_pose` inside the headless editor
  (click, undo, switching hands, mirroring, saving and reloading; since #64 also the edit mode,
  Apply, Reset and the handles) and, on 2026-12-08, with a window and real mouse events
  ([grab pose tool](../features/grab-pose-tool.md#tests)).
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20). It was proposed in issue
  [GodotVR#137](https://github.com/GodotVR/godot-xr-development-kit/issues/137), closed on
  2026-11-29; it continues in the fork
  ([#1](https://github.com/lone101/godot-xr-development-kit-advance/issues/1), dock in English).
  [Draft](upstream-pr-drafts.md#p9--grab-pose-editor), as reference.

## P10 · CI: real gdlint, only with new warnings

- **File:** `.github/workflows/static_checks.yml`, in the "Lint Godot XR Development Kit" step, and
  the new script `misc/workflow_scripts/gdlint_changed.py`.
- **Change:** upstream's loop (`if [ -f $file]; then`, without a space before `]`) never ran
  gdlint. Now the step fetches GodotVR's `main` (`git fetch --depth=1`) and calls
  `gdlint_changed.py --base FETCH_HEAD` with the changed `.gd` files. A file fails if it has **more**
  warnings than in GodotVR, or any if it is new, or if it can't be parsed and in GodotVR it could.
- **Reason:** the inherited code has about 90 style warnings and two files gdlint can't parse
  (`gxdk_raycast_body.gd`, `gxdk_physical_movement_handler.gd`, because of multi-line strings).
  Cleaning them would dirty every upstream merge. `check.py` uses the same script with
  `godotvr/main`, or `origin/main` if the remote is missing.
- **Origin:** fork issue [#2](https://github.com/lone101/godot-xr-development-kit-advance/issues/2),
  2026-11-29.
- **State in this repository:** applied (2026-11-29). The fork's Actions run (first
  seen on 2026-12-02, together with the test bench workflow, KIT-27).
- **Upstream:** not sent (KIT-20).

## P11 · `GXDKUI2Din3D`: nothing every frame with its own material

- **File:** `components/ui/gxdk_ui_2d_in_3d.gd`, in `_process()`.
- **Change:** `if display_viewport:` becomes `if display_viewport and not custom_material:`, with
  an English comment.
- **Reason:** with `custom_material`, `_material` is null and `_viewport_size` is never updated.
  That is why `_process()` called `_set_shader_parameters()` every frame; since P2 the call did
  nothing, but it repeated. With a transparent-background viewport it also called
  `_update_material()` every frame. With its own material there is nothing to sync.
- **Origin:** a note of P2's draft; fork issue
  [#3](https://github.com/lone101/godot-xr-development-kit-advance/issues/3), 2026-11-29.
- **Checked (without a headset):** `tests/test_ui_custom_material`. With its own material, 30
  frames after changing the subrect and the size: 0 calls. Without it, the new size is applied
  exactly once.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P12 · `GXDK`: the exception timer loops over a copy

- **File:** `gxdk.gd`, in `_on_collision_check_timer()`.
- **Change:** `var pairs = _collision_exception_pairs` becomes
  `_collision_exception_pairs.duplicate()`, as its comment already said ("We loop a copy").
- **Reason:** the loop erased pairs from the same array it was looping over, so it skipped the pair
  after each erased one until the next tick (0.1 s). It gave no errors, it only delayed the cleanup.
  The bug comes from upstream.
- **Origin:** seen while doing P6; fork issue
  [#4](https://github.com/lone101/godot-xr-development-kit-advance/issues/4), 2026-11-29.
- **Checked (without a headset):** `tests/test_collision_exception_timer` (three released pairs, a
  single tick: before, one was left; now, none) and `test_pickup_bodies` still passes.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P13 · `plugin.gd`: warning if the project does not use Jolt

- **File:** `plugin.gd`: constant `PHYSICS_MONITOR` and a few lines at the end of `_enter_tree()`.
- **Change:** when the plugin loads in the editor, if `physics/3d/physics_engine` is not
  `"Jolt Physics"`, a `push_warning()` says how to set it. The text and the check belong to
  `GXDKPhysicsMonitor.get_engine_warning()` / `is_jolt()` (`debug/`, a new class), which also warns
  when the game starts if it is in the scene.
- **Reason:** with `DEFAULT`, Godot 4.7.2 uses Godot Physics: an awake body costs three times as
  much and box stacks never fall asleep (KIT-09). The whole kit has been measured with Jolt.
  Godot 4.8 (checked at runtime in fork issue #90: the server it starts is `GodotPhysicsServer3D`
  and it reports its active bodies, which Jolt never does) still starts Godot Physics with
  `DEFAULT`. Since then `is_jolt()` answers `DEFAULT` with the engine running
  (`get_running_engine()`, the server class Godot registered), and the warning says
  `"DEFAULT" (Godot Physics)`; `plugin.gd` is unchanged. `tests/test_physics_engine` checks it.
- **Origin:** backlog P2 (recommend or set Jolt); fork issue
  [#5](https://github.com/lone101/godot-xr-development-kit-advance/issues/5), 2026-11-29.
- **Checked (without a headset):** the editor of `check.py`'s host project, which does not set
  Jolt, shows the warning once when importing.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P14 · `GXDKGrabPoint` and `GXDKRigidBodyBehaviour`: warning with `can_sleep` off

- **Files:** `components/decorators/gxdk_grab_point.gd` and
  `components/decorators/gxdk_rigid_body_behaviour.gd`, in `_get_configuration_warnings()`.
- **Change:** one more warning if the parent is a `RigidBody3D` with `can_sleep = false` and not
  frozen: it never sleeps and costs physics time every frame.
- **Reason:** KIT-09 relies on grabbables falling asleep; no kit file touched `can_sleep`. The
  warning only shows in the editor (yellow triangle in the scene tree).
- **Origin:** backlog P2; fork issue
  [#6](https://github.com/lone101/godot-xr-development-kit-advance/issues/6), 2026-11-29.
- **Checked (without a headset):** `tests/test_physics_sleep` (no warning with `can_sleep` on, a
  warning with it off) and that the box with a `GXDKGrabPoint` falls asleep after being released,
  after leaving a `GXDKSnapZone` and with the hand still next to it.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P15 · `GXDKPickup`: honours the custom handler's result

- **File:** `player/interaction_functions/gxdk_pickup.gd`: new variable `_custom_handled`, set in
  `pickup_object()`, `_physics_process()` and checked in `_process_locomotion()`.
- **Change:** `_physics_process()` stores what `_xr_custom_pickup_handler()` returns, and
  `_process_locomotion()` only skips the static body logic when the last call returned `true`
  (instead of skipping it for any body that has the method). On pickup it starts at `true`, so the
  first frame never climbs.
- **Reason:** with a `GXDKLocomotionHandler`, a custom handler could never hand the grab back to
  GXDK: whatever it returned, the static logic (moving the player, climbing) was skipped. Needed by
  `GXDKHandle.climb_when_locked` (a locked door or an articulated rung used as a grip).
- **Origin:** backlog P2 ("handles that make you climb when wanted"); fork issue
  [#10](https://github.com/lone101/godot-xr-development-kit-advance/issues/10), 2026-11-29.
- **Checked (without a headset):** `tests/test_handles`: a locked drawer with `climb_when_locked`
  moves the player when pulling and does not move itself; the rest of the handles still never move
  the player.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P16 · `GXDKPickup`: the collision exclusion scan accepts any node

- **File:** `player/interaction_functions/gxdk_pickup.gd`, in `_exclude_collision_children()`.
- **Change:** the parameter is typed `Node` instead of `Node3D`.
- **Reason:** `_enter_tree()` walks the whole `XROrigin3D` to exclude the player's own collision
  objects. A plain `Node` child anywhere below it (a `Timer`, an `AudioStreamPlayer`, a
  `GXDKHeldAction`) stopped the scan with `SCRIPT ERROR: Invalid type in function
  '_exclude_collision_children' ... (Node (...)) is not a subclass of the expected argument
  class`, and the collision objects after it were not excluded.
- **Origin:** fork issue [#38](https://github.com/lone101/godot-xr-development-kit-advance/issues/38),
  found with `GXDKCues` (#19), 2026-11-29.
- **Checked (without a headset):** `tests/test_cues` adds a `GXDKHeldAction` to a pickup before the
  player enters the tree; without the patch it prints the script error twice.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P17 · `GXDKTeleport`: a disabled teleport forgets its button

- **File:** `player/teleport_function/gxdk_teleport.gd`, in the `enabled` setter,
  `_on_button_pressed()` and `_on_button_released()`.
- **Change:** the button handlers return at once while `enabled` is false; disabling it with the
  teleport active clears `_teleport_activate_pressed` before cancelling.
- **Reason:** in Toggle mode, a click while disabled still flipped `_teleport_activate_pressed`,
  and the setter started the teleport as soon as it was enabled again. With `GXDKHandFocus`, a
  click of the teleport button while holding an object (teleport off) made the teleport start by
  itself when the hand dropped it. In Hold mode, re-enabling it with the button still held no
  longer resumes the teleport: it needs a new press.
- **Origin:** fork issue [#22](https://github.com/lone101/godot-xr-development-kit-advance/issues/22)
  (hand focus), 2026-11-29.
- **Checked (without a headset):** `tests/test_hand_focus`; without the patch it fails with
  `teleports ["started"]` after the drop.
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P18 · `GXDKPickup`: `get_closest_body()`

- **File:** `player/interaction_functions/gxdk_pickup.gd`, new public function after
  `get_picked_up()`.
- **Change:** `get_closest_body() -> PhysicsBody3D` returns the body of `_closest_object` (what
  the grab would pick up now, the highlighted one) or null. Nothing else changes.
- **Reason:** `GXDKHandFocus` needs to know when the hand has something within reach, to turn the
  pointer off while the hand reaches for an object, and that state was private.
- **Origin:** fork issue [#22](https://github.com/lone101/godot-xr-development-kit-advance/issues/22),
  2026-11-29.
- **Checked (without a headset):** `tests/test_hand_focus` (reaching a box gives the box and
  focus `GRAB`).
- **State in this repository:** applied (2026-11-29).
- **Upstream:** not sent (KIT-20).

## P19 · `GXDKStageBase`: requests without staging

- **File:** `staging/base_stages/gxdk_stage_base.gd`, in `load_scene()`, `reset_scene()` and
  `exit_to_main_menu()`; new `is_staged()` and private helpers.
- **Change:** before, the three requests only emitted their signal. Now, when the stage does not
  hang from a `GXDKStaging` (`is_staged()` false) and nothing is connected to that signal, they
  handle it themselves: `change_scene_to_file(path)`, `reload_current_scene()` and the project's
  main scene, with a line in the output (and a warning if `user_data` is lost). Under a staging,
  also in the stage's `_ready()` before it connects the signals, nothing changes.
- **Reason:** a stage launched on its own (F6, a test) could not change scene: nobody listened to
  `request_load_scene`, and games repeated `if request_load_scene.get_connections().is_empty():
  get_tree().change_scene_to_file(...)` in every stage.
- **Origin:** fork issue [#46](https://github.com/lone101/godot-xr-development-kit-advance/issues/46),
  2026-12-01.
- **Checked (without a headset):** `tests/test_simulator_scenes` (a stage run on its own changes
  scene with `load_scene()`, reloads with `reset_scene()`, and `is_staged()` is false);
  `tests/test_staging_loading_screen` still passes under the staging.
- **State in this repository:** applied (2026-12-01).
- **Upstream:** not sent (KIT-20).

## P20 · `GXDKLocomotionHandler`: one movement at a time

- **Files:** `player/components/gxdk_locomotion_handler.gd` (signals, `locomotion_enabled`, the
  "Control" group, `request_control()` and the rest of the control API, `_enter_tree()`,
  `_exit_tree()`, private helpers, and `_physics_process()`);
  `player/movement_providers/gxdk_movement_provider.gd` (`priority`, `pauses_for_others`,
  `take_control()`, `release_control()`, `has_control()`, `is_paused()`, and `_exit_tree()`
  releases control); `player/movement_providers/gxdk_raycast_body.gd` (new `_init()`:
  `pauses_for_others = false`); `player/interaction_functions/gxdk_pickup.gd` (new public
  `is_climbing()`).
- **Change:** before, the handler did `_character_body.propagate_call("_process_locomotion")`
  and every provider moved the player at once. Now it keeps the same list in the same order
  (children first, refreshed when a node enters or leaves the body: a `GXDKSubtreeWatcher` on the
  body, not `SceneTree.node_added`, which ran for every node the game added anywhere) and skips
  the providers that
  pause: those with `pauses_for_others` while `locomotion_enabled` is off, or while another node
  with a higher priority has control (`request_control(who, priority)`). Holding a static
  handhold with a `GXDKPickup` (`is_climbing()`) takes control with `climb_priority` (10), and a
  `GXDKTeleport` between `teleport_started` and `teleport_cancelled`/`teleport_done` with
  `teleport_priority` (20); climbing also pauses under a higher priority. New signals
  `active_provider_changed(provider)` and `locomotion_enabled_changed(enabled)`.
  `GXDKRaycastBody` never pauses (it is the body's support). With nobody asking for control and
  `locomotion_enabled` on, everything is called as before.
- **Reason:** while teleporting, climbing or in a cutscene the other providers kept moving the
  player (walking along a wall while climbing), and stopping all locomotion for a menu meant
  setting `enabled` on each provider. `GXDKTeleport` only disabled the providers under its own
  hand, which does not reach the ones on the body.
- **Origin:** fork issue [#30](https://github.com/lone101/godot-xr-development-kit-advance/issues/30),
  2026-12-01.
- **Checked (without a headset):** `tests/test_locomotion_control` (walking with the simulator,
  a priority 5 provider pauses it and a -1 one does not, `locomotion_enabled` off stops it with the
  body on the floor, a teleport and holding a `StaticBody3D` take control, a priority 30 provider
  takes it from climbing); `tests/test_walk_movement` and `tests/test_handles` still pass.
- **State in this repository:** applied (2026-12-01).
- **Upstream:** not sent (KIT-20).

## P21 · `GXDKSnapZone`: preview, initial body and recapture delay

- **File:** `components/snapping/gxdk_snap_zone.gd`: new exports `initial_body`,
  `recapture_delay`, `show_preview` and `preview_material`; new `get_preview()`,
  `get_recapture_wait()` and `is_initial_capture()` (2026-12-02, code review: so `GXDKCues` does
  not play `SNAPPED` for the initial body when the scene loads); small additions in `release_captured_body()`, `_clear_closest_body()`,
  `_ready()`, `_exit_tree()` and `_physics_process()`; new private helpers at the end.
- **Change:** the zone can capture a body at the start; a released body waits `recapture_delay`
  before the zone pulls or snaps it again; while a held body is in range, a ghost of its meshes
  shows where it will snap. A body moved by a `GXDKLongReach` counts as held (not snapped, preview
  shown). With the defaults (no initial body, 0 s, no preview) it behaves as before, except
  that it now finds every `GXDKSnapPoint` of the body: `find_children("*", "GXDKSnapPoint", false)`
  does match a `class_name`, but its `owned` argument defaults to true, which skips nodes without
  an owner, such as snap points added by code (as in the tests): those bodies snapped by their
  contact point and `require_snap_point_group` refused them. Now it walks the direct children with
  `is`. (Corrected on 2026-12-02: this entry used to say `find_children()` does not match a
  `class_name`.)
- **Reason:** a body taken out of a zone was pulled back by the magnet and snapped again as soon
  as it was released near it; placing an object in a zone from the start needed code; the player
  could not see where an object would snap; the snap point group filters (key and lock) did not
  work with snap points added by code.
- **Origin:** fork issue [#26](https://github.com/lone101/godot-xr-development-kit-advance/issues/26),
  2026-12-01.
- **Checked (without a headset):** `tests/test_snap_zone`; `tests/test_cues` and
  `tests/test_physics_sleep` still pass.
- **State in this repository:** applied (2026-12-01).
- **Upstream:** not sent (KIT-20).

## P22 · `GXDKTeleport`: spots, no-go areas and a straight line

- **Files:** `player/teleport_function/gxdk_teleport.gd`: `AimMode` enum, the "Spots and areas"
  exports (`aim_mode`, `spots_only`, `allow_group`, `forbid_group`, `forbid_mask`), public
  `get_aimed_spot()`, `get_last_spot()`, `get_target_transform()` and `can_teleport()`;
  `_check_can_teleport()` checks spots and areas where it had a TODO for exclusion areas;
  `_physics_process()` lets a `GXDKTeleportSpot` take the target; `_update_raycast()`,
  `_update_arc()`, `_teleport_cancel()`, `_do_teleport()`, `_ready()` and `_exit_tree()` get one
  or two lines each. `shaders/teleport_arc.gdshader`: new uniform `arc_height` (0.2, the old
  constant).
- **Change:** the teleport can aim in a straight line, snap its target to fixed spots with their
  facing, refuse surfaces and areas by group or layer, and tells which spot it went to. With the
  defaults (`ARC`, no spots, no group, mask 0) it behaves as before; nothing is in
  `gxdk_no_teleport` unless the game puts it there.
- **Reason:** the teleport aimed at any floor within its angle; games had no way to offer fixed
  places, block areas or know where the player arrived.
- **Origin:** fork issue [#28](https://github.com/lone101/godot-xr-development-kit-advance/issues/28),
  2026-12-01. `teleport_done` keeps no arguments (KIT-24).
- **Checked (without a headset):** `tests/test_teleport_targets`; `tests/test_hand_focus`,
  `tests/test_comfort_vignette` and `tests/test_locomotion_control` still pass.
- **State in this repository:** applied (2026-12-01).
- **Upstream:** not sent (KIT-20).

## P23 · Hand inspector: the pointer's focus, the hand's overrides and a debugger tab

- **Files:** `player/interaction_functions/gxdk_pointer.gd` (new public `get_focused()`, in a new
  "Public functions" region); `hands/gxdk_collision_hand.gd` (new public
  `get_target_overrides()` after `remove_target_override()`); `plugin.gd` (constant
  `HAND_INSPECTOR_DEBUGGER`, variable `hand_inspector_debugger`, `add_debugger_plugin()` in
  `_enter_tree()` and `remove_debugger_plugin()` in `_exit_tree()`).
- **Change:** `get_focused()` returns `_focus_on` (what the pointer's ray has in focus) or null;
  `get_target_overrides()` returns the `_target_overrides` stack as `{target, priority}`
  dictionaries, from the active one down, skipping freed targets. The plugin adds the
  `EditorDebuggerPlugin` of `editor/hand_inspector/`, which shows a "GXDK Hands" tab. Nothing else
  changes.
- **Reason:** `GXDKHandInspector` shows what each hand points at and its target overrides, and
  both were private; a text report needs its own debugger tab (the *Monitors* tab only plots
  numbers).
- **Origin:** fork issue [#31](https://github.com/lone101/godot-xr-development-kit-advance/issues/31),
  2026-12-01.
- **Checked (without a headset):** `tests/test_hand_inspector` (the right pointer's focus, the
  left hand's overrides `Lever [5]` and `Box [1]`, and the debugger view fed with the report). The
  tab inside the editor while a game runs is not tested headless.
- **State in this repository:** applied (2026-12-01).
- **Upstream:** not sent (KIT-20).

## P24 · `GXDKPickup`: axis locks of a `GXDKGrabBehaviour`

- **File:** `player/interaction_functions/gxdk_pickup.gd`: new private variable `_grab_behaviour`;
  set in `pickup_object()` next to `_grab_as_static_body` (the `GXDKRigidBodyBehaviour` cast to
  `GXDKGrabBehaviour`) and cleared in `drop_held_object()`; two calls in
  `_handle_picked_up_dynamic()`.
- **Change:** when the held body has a `GXDKGrabBehaviour`, the primary hand passes its target
  through `constrain_target()` after the two-hand orientation and before the snap zone blend, and
  a secondary hand does the same with its own target (an `elif` of `if _is_primary`). Without that
  node nothing changes.
- **Reason:** locking position or rotation axes while an object is held (fork issue #27) has to
  act on the target the pickup drives the body to; there was no hook between the hand's target and
  the forces. The rest of #27 (two-hand scale, throw tuning) lives in the new
  `components/decorators/gxdk_grab_behaviour.gd`, without patches.
- **Origin:** fork issue [#27](https://github.com/lone101/godot-xr-development-kit-advance/issues/27),
  2026-12-02.
- **Checked (without a headset):** `tests/test_grab_behaviour` (Y locked: the box moves 0.150 m
  to the side and 0.000 m up; X and Z locked: it turns 44° around Y and 0.0° around the others;
  all three locked: 0.0°).
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P25 · `GXDKCollisionHand`: virtual inputs and an aim ray

- **Files:** `hands/gxdk_collision_hand.gd` (`get_input()`, new `set_virtual_input()` and public
  variable `aim_transform`, the four `_on_*` input handlers, a new private region with
  `_is_virtual_pressed()`, `_combine_input()` and `_emit_input_change()`);
  `hands/gxdk_hand_attachment.gd` (new export `follow_hand_aim`, one branch in
  `_on_skeleton_updated()`); `player/interaction_functions/gxdk_pointer.gd` and
  `player/teleport_function/gxdk_teleport.gd` (new `_init()` that turns `follow_hand_aim` on).
- **Change:** `set_virtual_input(action, value)` stores an input set from code (`null` removes
  it); `get_input()` returns it combined with the controller's (either bool, the larger float, the
  longer `Vector2`) and the hand emits `button_pressed` / `button_released` /
  `input_float_changed` / `input_vector2_changed` when the combined value changes; a controller
  press or release of a button a virtual input holds down is not emitted again. `aim_transform`
  (`null` by default) is an aim ray relative to `get_tracked_transform()`; a
  `GXDKHandAttachment` with `follow_hand_aim` takes it as its transform instead of its bone's
  while it is not `null`. Without virtual inputs or an aim ray nothing changes.
- **Reason:** with hand tracking there are no buttons: the pinch and the hand poses must reach
  `GXDKPickup`, `GXDKPointer`, `GXDKTeleport` and everything that reads the hand's input, and the
  pointer and the teleport need a steadier ray than a bone of a hand that pinches. One method and a
  variable, because the class was at gdlint's limit of 20 public methods.
- **Origin:** fork issue [#24](https://github.com/lone101/godot-xr-development-kit-advance/issues/24),
  2026-12-02.
- **Checked (without a headset):** `tests/test_tracked_hand` (`GXDKTrackedHandInput` presses
  grip and trigger with a pinch, the hand's signals once, the pointer on the aim ray within 0.0 mm
  and 0.0°, a pinch click on a panel and a pinch grab).
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P26 · `GXDKStartXR` and `GXDKStaging`: passthrough

- **Files:** `staging/gxdk_start_xr.gd` (new signal `passthrough_changed`, export
  `enable_passthrough`, `is_passthrough_supported()`, `is_passthrough_active()`, the private
  `_passthrough_active` and `_update_passthrough()`, called in `_setup_for_openxr()` where the
  upstream `TODO: Re-implement passthrough logic` was); `staging/gxdk_staging.gd` (new
  **Mixed Reality** group with `start_in_passthrough` and
  `transparent_environments_in_passthrough`, `is_passthrough_active()`, the private
  `_passthrough_environments`, `_update_passthrough_environments()` and
  `_on_passthrough_changed()`; two lines in `_ready()` and one in `load_scene()`).
- **Change:** before, GXDK had no passthrough. Now `enable_passthrough` sets the interface's
  `ALPHA_BLEND` (or `ADDITIVE`) blend mode and the viewport's `transparent_bg` through
  `GXDKPassthrough` when it is supported, and emits `passthrough_changed`; the staging forwards
  `start_in_passthrough` and, while passthrough is on, gives the loading screen camera and the
  stage's `WorldEnvironment` and `Camera3D` nodes transparent copies of their environments. With
  the defaults (`false`) nothing changes.
- **Reason:** mixed reality from the staging, with no vendor plugin dependency (KIT-26).
- **Origin:** fork issue [#37](https://github.com/lone101/godot-xr-development-kit-advance/issues/37),
  2026-12-02.
- **Checked (without a headset):** `tests/test_mixed_reality` (a fake `XRInterface`: on and off
  with its signal, blend mode, `transparent_bg`, environments swapped and restored, also on a
  stage loaded in passthrough; with OpenXR off, nothing changes).
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P27 · Gravity in any direction: the up direction, turning over and the raycast body

- **Files:** `player/components/gxdk_locomotion_handler.gd` (new export
  `up_direction_follows_gravity` and four lines in `_physics_process()`);
  `player/movement_providers/gxdk_raycast_body.gd`, in `_process_locomotion()` (the floor angle
  and the slope push);
  `player/components/gxdk_physical_movement_handler.gd`, in `_physics_process()` (the body's turn).
- **Change:** the handler sets the body's `up_direction` to gravity's up while there is gravity,
  and when gravity is exactly upside down against the body (no cross product) it turns the body
  over around its X axis. `GXDKRaycastBody` compared the hit's normal, in the body's space, with
  the body's global up (`global_basis.y`); now with its local up (`Vector3.UP`), the same while the
  body stands upright. It pushed away from a slope with
  `gravity.bounce(normal) * Vector3(delta, 0, delta)`, with the normal in the body's space; now it
  is `(gravity.bounce(collision.normal) * delta).slide(-gravity.normalized())`, with the global
  normal like the global gravity (before, on a slope the push turned with the body's yaw, so the
  player slid sideways or uphill depending on where it looked). `GXDKPhysicalMovementHandler`
  turned the body with `basis.rotated(Vector3.UP, angle)` (around the parent's Y); now it turns it
  around its own up, `basis * Basis(Vector3.UP, angle)`, the same axis it turns the `XROrigin3D`
  back around, so the camera does not move while the body is tilted off gravity (the
  `GXDKLocomotionHandler` turns it upright). With gravity towards −Y and the body upright,
  all of them give the same values as before (`up_direction` stays `Vector3.UP`, the slide
  removes Y, the axis is Y).
- **Reason:** the handler already followed gravity, but `move_and_slide()` kept world Y as the
  floor's up, the raycast body did not see a wall under the feet as floor (the player rested 0.4 m
  deep and could not walk), turning the head on a wall tilted the body 16° off it, and a body
  exactly upside down against gravity had no axis to turn over. Found while checking fork issue #35.
  The first version turned the body around gravity's up but the origin around the body's up: while
  the body was tilted off gravity (turning upright, or `align_body_with_gravity` off) every head
  turn turned the tracking space 17° in the world; and it kept upstream's slope push off the
  body-space normal. Both fixed after the kit's code review (2026-12-02).
- **Origin:** fork issue [#35](https://github.com/lone101/godot-xr-development-kit-advance/issues/35),
  2026-12-02.
- **Checked (without a headset):** `tests/test_gravity_direction` (a wall and a ceiling with their
  own gravity: resting, head turn, walking, snap turn, vignette, pull and teleport on the wall,
  turning over onto the ceiling; on the floor nothing changes; without P27 the wall checks fail),
  `tests/test_body_slope_and_turn` (on a 30° ramp the player slides downhill looking up the ramp
  or across it, before 89.5° off; with the body 25° off gravity a 40° head turn turns the origin
  0.00°, before 16.98°, and while the body turns upright the origin's yaw stays, before 0.57°)
  and the rest of the bench.
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P28 · Plugin identity: `plugin.cfg` and the `addons/gxdk_advance/` folder

- **Files:** `plugin.cfg`, and every file that names the install folder: `plugin.gd`, the `.gd`
  `preload()`/`load()` paths, the `ext_resource` paths of the `.tscn` and `.tres`, the
  `source_file` (and the imported file names) of the `.import` files, plus the fork's own tests,
  scripts and docs.
- **Change:** `plugin.cfg` goes from `name="GXDK"`, `description="Godot XR Development Kit"`,
  `author="Bastiaan Olij"`, `version="1.0.0"` to `name="GXDK Advance"`, a description that says it
  is a fork of the Godot XR Development Kit, `author="Bastiaan Olij, Malcolm Nixon and
  contributors"` and the release's version (`1.0.0-dev3-advance.7`, bumped by every release,
  [releases](releases.md#how-to-publish-one)). Every `res://addons/godot-xr-development-kit/`
  becomes `res://addons/gxdk_advance/` (91 files on 2026-12-02; 31 of them come from upstream). In
  the `.import` files the imported file names (`<file>-<md5 of the res:// path>`) are recomputed
  for the new path, as Godot does, so the editor does not re-import them. UIDs and binary
  resources do not change (none embeds the path).
- **Reason:** a game must be able to tell GXDK Advance from the original GXDK in Project Settings
  > Plugins, see which release it has, and not mix both in the same folder (KIT-29).
- **How it survives upstream merges:** it is **global and mechanical**, so it is not resolved by
  hand. The [gxdk-sync-upstream](../../.claude/skills/gxdk-sync-upstream/SKILL.md) skill turns
  `godotvr/main` into a rewritten commit (its tree after
  `.claude/skills/gxdk-sync-upstream/rewrite_paths.py`, with the previous rewritten commit and
  `godotvr/main` as parents) and merges that, so the merge base is the previous rewritten
  upstream and only real changes conflict. The first rewritten commit, `605459a` rewritten, is
  merged into `main` with `-s ours` together with P28 (`main` already has its content). Checked
  on 2026-12-02: rewritten, `godotvr/main` (`605459a`) differs from this repository only in the
  23 upstream files the fork already patched, and none of those differences is a path; a
  simulated upstream commit (a changed line, a changed file and a new file with the old path)
  merges cleanly with exactly its changes, the new file already rewritten. Merging the plain
  rewrite of `godotvr/main` without that base left a false conflict in `gxdk_teleport.gd`.
  `README.md` and the fork's own folders (`DOC/`, `skills/`, `.claude/`) are left out, so
  `rewrite_paths.py --check` lists nothing on this repository. `plugin.cfg` conflicts only if
  upstream changes it: keep the fork's values and note upstream's version in the history.
- **Origin:** fork issue [#15](https://github.com/lone101/godot-xr-development-kit-advance/issues/15),
  2026-12-02.
- **Checked (without a headset):** `check.py --copy-uid --tests` imports the kit from
  `addons/gxdk_advance/` in the host project with the plugin enabled, and the whole bench passes;
  a release zip with the `addons/gxdk_advance/` prefix opens in a new project without errors.
- **State in this repository:** applied (2026-12-02), first released in `1.0.0-dev3-advance.7`.
- **Upstream:** not sent (KIT-20).

## P29 · `plugin.gd`: path migration entry in Project > Tools

- **File:** `plugin.gd`, in `_enter_tree()` and `_exit_tree()`, and the constant `PATH_MIGRATION`.
- **Change:** `add_tool_menu_item()` with "GXDK Advance: Migrate Paths from GXDK..." that calls
  `open_editor_dialog()` of `tools/gxdk_path_migration.gd` (new, not core), and
  `remove_tool_menu_item()` on exit. Five lines.
- **Reason:** a game moving from `addons/godot-xr-development-kit/` to `addons/gxdk_advance/`
  (KIT-29) has to rewrite its own `res://` paths; the tool also runs from the command line
  (`tools/gxdk_migrate_paths.gd`), and the menu entry gives the same thing to whoever has the
  editor open (KIT-31, [installing and migrating](install-and-migration.md)).
- **Origin:** fork issues [#15](https://github.com/lone101/godot-xr-development-kit-advance/issues/15)
  and [#16](https://github.com/lone101/godot-xr-development-kit-advance/issues/16), 2026-12-02.
- **Checked (without a headset):** `tests/editor/gxdk_test_path_migration/` (the entry is in
  Project > Tools, the preview lists the file, confirming rewrites it and the project settings in
  memory) and `tests/test_path_migration` (the command line on a fake game).
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P30 · `GXDKPickup`: the highlight goes through `GXDKHighlight`

- **File:** `player/interaction_functions/gxdk_pickup.gd`, in `_highlight_meshes()` and
  `_remove_highlight()`.
- **Change:** `mesh_instance.material_overlay = _highlight_material` →
  `GXDKHighlight.add(&"GXDKPickup", mesh_instance, _highlight_material)`, and the restore of the
  saved overlay → `GXDKHighlight.remove(&"GXDKPickup", mesh_instance)`. Three lines;
  `misc/gxdk_highlight.gd` is new (not core).
- **Reason:** `GXDKPickup`, `GXDKLongReach` and `GXDKCues` each saved `material_overlay` as the
  original and wrote it back later, so interleaved they restored each other's material: a
  long-reach candidate inside grab range lost its highlight, and stayed highlighted after the hand
  left. `GXDKHighlight` keeps one stack of requests per mesh
  ([highlight overlay](../architecture/physics-and-utilities.md#highlight-overlay)).
- **Origin:** whole-kit code review, 2026-12-02.
- **Checked (without a headset):** `tests/test_highlight` (fails before the change: no highlight
  when the long reach drops the candidate, and a highlight left behind), `test_long_reach`,
  `test_cues`.
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P31 · `GXDKTeleport`: a press during the fade does not count

- **File:** `player/teleport_function/gxdk_teleport.gd`: new private variables `_fading` and
  `_ignore_release`; set and cleared in `_do_teleport()`; checked at the start of
  `_on_button_pressed()` and `_on_button_released()`.
- **Change:** while `_do_teleport()` awaits its fade out and fade in, a press of `teleport_action`
  is ignored, and so is its release (even if it comes after the fade).
- **Reason:** a press during the fade started a second aim; the first teleport's coroutine then
  re-enabled the movement providers the second aim had turned off and emitted `teleport_done`, so
  `GXDKLocomotionHandler` gave the teleport's control back (P20) and `GXDKHandFocus` cleared its
  teleporting state while the second aim was still on: walking moved during the aim and the hand's
  other functions came back.
- **Origin:** whole-kit code review, 2026-12-02.
- **Checked (without a headset):** `tests/test_teleport_targets` (case 6; without the patch it
  gives `["started", "started", "done -"]` and the arc stays on), `test_hand_focus`,
  `test_locomotion_control`.
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P32 · `GXDKTeleport`: providers added by code are turned off during an aim

- **File:** `player/teleport_function/gxdk_teleport.gd`, one line in `_teleport_start()`.
- **Change:** `get_parent().find_children("*", "GXDKMovementProvider")` becomes
  `find_children("*", "GXDKMovementProvider", true, false)`: the `owned` argument, true by
  default, skipped nodes without an owner. The scope (the teleport's parent) and the rest of the
  logic do not change.
- **Reason:** a `GXDKMovementProvider` that a game adds by code under the teleport's hand (it has
  no owner) was not turned off while the teleport aimed, unlike the same provider placed in the
  scene. `GXDKLocomotionHandler`'s `teleport_priority` (P20) paused most of them anyway, but not
  with `teleport_takes_control` off, with `pauses_for_others` off or with a `priority` at or above
  `teleport_priority`.
- **Origin:** fork issue [#61](https://github.com/lone101/godot-xr-development-kit-advance/issues/61),
  whole-kit code review, 2026-12-02.
- **Checked (without a headset):** `tests/test_locomotion_control` (a walk added with `add_child`
  under the teleport's hand after `_ready`, `teleport_takes_control` off: without the patch it
  stays enabled and walks 1.25 m during the aim); `test_teleport_targets` and `test_hand_focus`
  still pass.
- **State in this repository:** applied (2026-12-02).
- **Upstream:** not sent (KIT-20).

## P33 · `GXDKPickup`: `get_pickup()` accepts any node

- **File:** `player/interaction_functions/gxdk_pickup.gd`, in the static `get_pickup()`.
- **Change:** the parameter is typed `Node` instead of `Node3D` (same as P16 in
  `_exclude_collision_children()`), with a short comment on the line.
- **Reason:** `get_pickup()` walks the hand's children recursively. A child that is not a
  `Node3D` before the `GXDKPickup` (a `Control` of a screen that hangs from the hand, a `Timer`
  inside a `Node3D`) stopped the walk with `SCRIPT ERROR: Invalid type in function 'get_pickup'
  in base 'GDScript'. The Object-derived class of argument 1 (Control) is not a subclass of the
  expected argument class.` and it returned `null`. `GXDKCollisionHand._ready()` keeps that
  result, so the hand was left without its pickup (no grab, no finger poses of the grab) with no
  crash on the desktop. The `Node3D` children `GXDKTrackedHandInput` and `GXDKHandPoseSignals`
  were only a workaround for this.
- **Origin:** fork issue #65, found in a game that hangs a screen from a hand, 2026-12-08.
- **Checked (without a headset):** `tests/test_pickup_bodies` puts a `Control` and a `Node3D` with
  a `Timer` before the hand's `GXDKPickup`; without the patch `get_pickup()` gives `null` and
  prints the script error above.
- **State in this repository:** applied (2026-12-08).
- **Upstream:** not sent (KIT-20).

## P34 · `plugin.gd`: the editor's finger pose tool

- **File:** `plugin.gd`: constant `FINGER_POSE_DOCK`, variable `finger_pose_dock`, in
  `_enter_tree()` and `_exit_tree()`.
- **Change:** the plugin creates the "GXDK Finger Poses" dock
  (`editor/finger_pose/gxdk_finger_pose_dock.gd`, new) after the grab pose dock (P9) and removes it
  on exit. The dock registers its own `EditorNode3DGizmoPlugin` for its handles, so the plugin
  does not forward any input to it.
- **Reason:** an `EditorPlugin` must add the dock, and a `plugin.cfg` of its own does not work
  inside the kit's folder (KIT-03, KIT-17).
- **Compatibility:** nothing changes at runtime for any project. In the editor one more tab
  appears next to the Inspector, which can be moved or closed; with it hidden the dock does
  nothing.
- **Origin:** fork issue [#67](https://github.com/lone101/godot-xr-development-kit-advance/issues/67),
  2026-12-08 (KIT-36).
- **Checked (without a headset):** `tests/editor/gxdk_test_finger_pose` inside the headless editor
  and, for the screenshots of the [user manual](../features/finger-pose-manual.md), with a window.
- **State in this repository:** applied (2026-12-08).
- **Upstream:** not sent (KIT-20).

## P35 · `GXDKFingerPoses`: a twist of the thumb's metacarpal

- **Files:** `hands/poses/gxdk_finger_poses.gd` (the export `thumb_metacarpal_twist` after
  `thumb_distal_curl`, and the thumb's list in `_validate_property()`) and
  `hands/poses/gxdk_finger_poses_modifier3d.gd`, in `_process_modification()` (the thumb's
  metacarpal branch).
- **Change:** `GXDKFingerPoses` gets `thumb_metacarpal_twist` (−45° to 45°, default 0, hidden with
  the thumb off); `GXDKFingerPosesModifier3D` turns the thumb's metacarpal about its own −Y by it,
  after the spread and the curl, with each hand's sign (three lines). Positive turns the pad
  towards the fingers.
- **Reason:** a spread and three curls cannot turn the thumb about itself, the twist part of
  opposition, so a pose could not ask for it; on avatars whose thumb rests far from the GXDK one
  the thumb folded into a hook (fork issue #68). `GXDKControllerFingersModifier3D` (fork code)
  applies it the same way and `GXDKArmsModifier3D` carries it to the avatar's thumb.
- **Compatibility:** a pose saved without the property loads with 0, and 0 changes nothing. A pose
  saved with a twist keeps one more property that upstream's GXDK does not know.
- **Origin:** fork issue [#68](https://github.com/lone101/godot-xr-development-kit-advance/issues/68),
  2026-12-08 (KIT-37).
- **Checked (without a headset):** `tests/test_finger_pose_tool` (`_test_twist`): the metacarpal
  turns ±20° about itself (mirrored) without moving its axis, the thumb tip of the controller pose
  goes from 30 to 17 mm off the index's base, and `GXDKFingerPosesModifier3D` gives exactly the
  rotation of `GXDKControllerFingersModifier3D` (0.000000 rad apart).
- **State in this repository:** applied (2026-12-08).
- **Upstream:** not sent (KIT-20).

## P36 · `GXDKCollisionHand`: a hand drawn by another node

- **File:** `hands/gxdk_collision_hand.gd`: the `show_hand_mesh` setter, `_process()` (the ghost
  hand), `_update_hand_meshes()` (the new mesh's `visible`), the private `_visual_hiders` and a new
  region at the end with `set_visuals_hidden_by()`, `is_visuals_hidden_by()`,
  `are_visuals_hidden()` and `_update_visuals_hidden()`.
- **Change:** `set_visuals_hidden_by(by, hidden)` keeps a list of the nodes that draw the hand in
  its place; while it is not empty the hand's mesh is not visible and the ghost hand does not
  show, whatever `show_hand_mesh` and `enable_ghost_hand` say (three one-line conditions). Those
  two exported properties are never written. A freed node leaves the list by itself. Without
  callers nothing changes.
- **Reason:** the player is drawn as the GXDK hands, IK arms or a full body, one of them
  (KIT-41). The avatar hid the hands by writing `show_hand_mesh` and `enable_ghost_hand` and
  restoring them later, which only worked in game, lost what anything else wrote meanwhile and
  let the mesh come back when GXDK built it again; a plain `GXDKCollisionHand` could not be
  hidden in the editor at all (fork issues #74 and #75). The mesh's visibility is written in
  three places of the core, so the gap had to be opened there.
- **Origin:** fork issue [#75](https://github.com/lone101/godot-xr-development-kit-advance/issues/75),
  2026-12-11 (KIT-41).
- **Checked (without a headset):** `tests/test_avatar_representation` (both kinds of hand, in
  game) and `tests/editor/gxdk_test_avatar_representation` (in the editor).
- **State in this repository:** applied (2026-12-11).
- **Upstream:** not sent (KIT-20).

## P37 · `GXDKLoadingScreen`: the spinning logo's turn is not saved

- **File:** `staging/loading_screen/gxdk_loading_screen.gd`, new `_notification()`; and
  `staging/loading_screen/gxdk_loading_screen.tscn`, the `SpinningLogo` transform without its turn
  (upstream had saved one).
- **Change:** on `NOTIFICATION_EDITOR_PRE_SAVE` the logo's `rotation.y` goes to 0 and on
  `NOTIFICATION_EDITOR_POST_SAVE` it goes back to `spinning_logo_angle`.
- **Reason:** the script is `@tool` and spins the logo in the editor, so every save wrote the turn
  of that moment, in the kit's scene and in a game's scene that instances it with editable
  children (Godot 4.8 re-saved both in a game).
- **Origin:** the migration of a game to Godot 4.8, 2026-12-12 (KIT-43, fork issue
  [#80](https://github.com/lone101/godot-xr-development-kit-advance/issues/80)).
- **Checked (without a headset):** `tests/editor/gxdk_test_loading_screen_save` saves the kit's
  scene and a scene that instances it with editable children while the logo spins; without the
  patch both keep the turn.
- **State in this repository:** applied (2026-12-12).
- **Upstream:** not sent (KIT-20).

## P38 · `GXDKFrameLimitedSubViewport`: `render_target_update_mode` is not saved

- **File:** `components/gxdk_frame_limited_sub_viewport.gd`, in `_validate_property()`.
- **Change:** `render_target_update_mode` gets `PROPERTY_USAGE_NONE` (it had
  `PROPERTY_USAGE_NO_EDITOR`, which still saves it).
- **Reason:** the script writes it on `_ready()` and every frame (`UPDATE_ONCE`, which the
  renderer turns into `DISABLED`), so Godot 4.8 saved whichever value it found
  (`gxdk_inventory_view.tscn`). A value already saved in a scene still loads.
- **Origin:** the 4.8 re-save of the kit, 2026-12-12 (KIT-43, fork issue
  [#80](https://github.com/lone101/godot-xr-development-kit-advance/issues/80)).
- **Checked (without a headset):** re-saving the kit's scenes with the 4.8 editor writes no
  `render_target_update_mode`; `test_ui_custom_material` and `test_inventory` pass.
- **State in this repository:** applied (2026-12-12).
- **Upstream:** not sent (KIT-20).

## P39 · `GXDKTeleport`: the aiming ray is a rotation

- **File:** `player/teleport_function/gxdk_teleport.gd`, in `_physics_process()`.
- **Change:** `_raycast.basis.slerp(...)` → `_raycast.basis.orthonormalized().slerp(...)`.
- **Reason:** the raycast becomes `top_level` in `_ready()` and keeps the hand's global transform
  of that moment, scale included. With a scaled hand or player, `Basis.slerp()` logged
  `Basis ... must be normalized in order to be casted to a Quaternion` every physics frame until
  the scale faded, and the ray's length was scaled too. Seen in a game with the desktop simulator
  in Godot 4.8; the same code does it in 4.7.
- **Origin:** the migration of a game to Godot 4.8, 2026-12-12 (KIT-43, fork issue
  [#80](https://github.com/lone101/godot-xr-development-kit-advance/issues/80)).
- **Checked (without a headset):** a teleport under a node scaled ×1.25 and ×0.5 with the
  simulator, 120 physics frames: 5+ errors before, none after; `test_teleport_targets` passes.
- **State in this repository:** applied (2026-12-12).
- **Upstream:** not sent (KIT-20).

## P40 · `GXDKUI2Din3D` and `GXDKPointer`: always on top

- **Files:** `components/ui/gxdk_ui_2d_in_3d.gd` (two exports, `_update_material()` and
  `_validate_property()`) and `player/interaction_functions/gxdk_pointer.gd` (two exports,
  `_update_on_top()`, `_ready()`); new `shaders/laser_on_top.gdshader`.
- **Change:** `GXDKUI2Din3D.always_on_top` (false) adds `depth_test_disabled` to the generated
  shader and writes `ALPHA` (1.0 without `transparent_bg`) so it is drawn in the transparent pass;
  `render_priority` (0) goes to the material. `GXDKPointer.laser_on_top` (false) swaps the laser's
  and the target's shaders for their variants without a depth test (`laser_on_top.gdshader`,
  upstream's `unshaded_with_alpha_nodepth.gdshader`) with `laser_render_priority` (1), and gives
  them back when turned off. `custom_material` is untouched.
- **Reason:** a world-space menu opened next to a wall or a large object was hidden by it, and so
  were the laser and its dot, although the pointer still hit the panel. The panel's shader and the
  pointer's meshes are built in code, so a game could not change them cleanly.
- **Origin:** fork issue [#79](https://github.com/lone101/godot-xr-development-kit-advance/issues/79),
  2026-12-12.
- **Checked (without a headset):** `tests/test_ui_on_top` (defaults unchanged, every combination of
  `transparent_bg`, `unshaded` and `linear_filtering`, the custom material, the pointer's shaders
  and priorities; with a window, a panel behind a wall in the Mobile and Forward+ renderers) and
  `test_ui_custom_material`, `test_gaze_pointer`, `test_fingertip_touch`, `test_showroom`.
- **State in this repository:** applied (2026-12-12).
- **Upstream:** not sent (KIT-20).

## P41 · `GXDKCollisionHand`: a freed hand removes its exception from the parent body

- **File:** `hands/gxdk_collision_hand.gd`, a new `_notification()` after `_exit_tree()`.
- **Change:** on `NOTIFICATION_PREDELETE` the hand calls
  `_parent_body.remove_collision_exception_with(self)` if the parent body is still valid and a
  `PhysicsBody3D`. Before, the exception added in `_ready()` was never removed. A hand that only
  leaves the tree and comes back (a reparent) keeps it, as before.
- **Reason:** the hand makes itself a collision exception of its parent body directly, not through
  `GXDK.add_collision_exception()`, so P6 does not cover it. Freed in game (`queue_free()` or
  `free()`), the physics server kept its RID in the player's `CharacterBody3D` list and every
  `get_collision_exceptions()` on it logged `ERROR: Parameter "body" is null`
  (`body_get_object_instance_id`): `GXDKRaycastBody` (`_process_locomotion()`) and
  `GXDKPhysicalMovementHandler` (`_physics_process()`) call it every frame, about two errors per
  frame for good. Both already skip the null (P6), but only removing the RID from the list stops
  the engine error.
- **Origin:** fork issue [#77](https://github.com/lone101/godot-xr-development-kit-advance/issues/77),
  2026-12-12.
- **Checked (without a headset):** `tests/test_hand_freed` frees one hand with `queue_free()` and
  the other with `free()`, with the avatar in each mode, then the whole player. Without the patch,
  58 and 120 null body errors in 30 frames and a null exception left in the player; with it, none,
  and the player stays on the floor. Not tested on the headset.
- **State in this repository:** applied (2026-12-12).
- **Upstream:** not sent (KIT-20).

## P42 · `GXDKStaging`: the minimum loading screen time counts engine time

- **File:** `staging/gxdk_staging.gd`, in `load_scene()` (the code of P5).
- **Change:** `Time.get_ticks_msec()` when the screen starts showing and a `create_timer()` for
  what is left → one `SceneTreeTimer` of `minimum_loading_screen_time` created at that same point,
  whose `timeout` is awaited if `time_left > 0` once the scene is instanced.
- **Reason:** P5 measured the elapsed part with the wall clock and waited the rest with a timer,
  which runs on engine time like the fades. On simulated time (the test bench with
  `--fixed-fps 60`, KIT-45) the two clocks drift apart and the screen could last less than the
  minimum. With `Engine.time_scale = 1` and no fixed FPS, engine time is the wall clock, so a game
  sees the same.
- **Origin:** fork issue [#81](https://github.com/lone101/godot-xr-development-kit-advance/issues/81),
  2026-12-12.
- **Checked (without a headset):** `tests/test_staging_loading_screen` measures the screen in
  engine time (the sum of the process deltas) and passes on simulated time: 1.5 s minimum plus the
  1 s fade.
- **State in this repository:** applied (2026-12-12).
- **Upstream:** not sent (KIT-20). It is folded into the P5 draft
  ([upstream-pr-drafts.md](upstream-pr-drafts.md#p5--always-shown-loading-screen)).

## P43 · Allocation-free per-frame physics queries (`GXDKPickup`, `GXDKSnapZone`, `GXDKRaycastBody`, `GXDKPhysicalMovementHandler`, `GXDKTeleport`, `GXDK`)

- **Files:** `player/interaction_functions/gxdk_pickup.gd` (`detection_radius`'s setter,
  `_enter_tree()`, `_ready()`, `_get_closest()`), `components/snapping/gxdk_snap_zone.gd`
  (`radius`'s new setter, `_enter_tree()`, `_ready()`, `_physics_process()`),
  `player/movement_providers/gxdk_raycast_body.gd` (`_process_locomotion()`),
  `player/components/gxdk_physical_movement_handler.gd` (`_enter_tree()` and the head check of
  `_process_locomotion()`), `player/teleport_function/gxdk_teleport.gd` (`rotate_action`'s new
  setter, `_check_can_teleport()`'s area query, `_get_rotate_input()`) and `gxdk.gd`
  (`check_body_collision()`, `_on_collision_check_timer()`, new `update_body_exclude()`).
- **Change:** `get_rest_info()`, `intersect_ray()`, `cast_motion()`, `intersect_point()` and
  `collide_shape()` → Godot 4.8's `*_into()` with a result kept as a member (static in `GXDK`),
  so no Dictionary or Array per call. The query parameters are members too: the pickup's and the
  snap zone's sphere radius is set in the property's setter and their `exclude` in `_enter_tree()`
  (the only place their lists change), instead of every frame. The floor ray, the head check and
  `check_body_collision()` keep the body plus its collision exceptions in a member list that
  `GXDK.update_body_exclude()` refreshes without allocating and that goes to `exclude` only when it
  changes. The snap zone calls `_recapture_wait.keys()` only when something is waiting; the
  teleport splits `rotate_action` in its setter. The exception timer passes the shape by RID, so
  its reused query keeps no shape alive. Same masks, exclusions, result counts (1 for
  `collide_shape`, 16 for the teleport's areas) and fallbacks: a `*_into()` that misses returns
  false (`cast_motion_into()` then leaves 1.0, 1.0, like `cast_motion()`'s `[1.0, 1.0]`), and its
  result keeps the previous hit, so it is read only after a true.
- **Reason:** setting `exclude` rebuilds the physics server's RID set and setting a radius
  rebuilds the shape; every classic query builds a Dictionary or Array. In the headless engine, a
  ray that hits costs 1.84 µs with `intersect_ray()` and 0.15 µs with `intersect_ray_into()`
  (0.24 → 0.08 µs on a miss), `get_rest_info()` 1.83 → 0.18 µs. The kit's own per-frame queries
  (the arms' finger contact, the long reach, the hand focus, the full body and the avatar's floor
  rays, the forearm collision, the mantle's ledge ray) were converted in the same change, outside
  the core.
- **Origin:** fork issue [#83](https://github.com/lone101/godot-xr-development-kit-advance/issues/83),
  2026-12-13. The pattern is KIT-47's.
- **Checked (without a headset):** the whole test bench (`check.py --tests`), three times; every
  scene test prints the same as before the change (timings and line numbers aside), the finger
  grab's phalanges, depths and palm included. `tests/test_collision_exception_timer` checks
  `update_body_exclude()` and that the reused query of `check_body_collision()` ignores an
  exception and sees the body again once it is removed.
- **State in this repository:** applied (2026-12-13).
- **Upstream:** not sent (KIT-20).

## P44 · Hand bone tables (`GXDKFingerPosesModifier3D`, `GXDKHandModifier3D`, `GXDKCollisionHand`)

- **Files:** `hands/poses/gxdk_finger_poses_modifier3d.gd` (`_process_modification()`, new
  `_notification()`, `_get_parent_controller()` and `_update_bone_roles()`),
  `hands/gxdk_hand_modifier3d.gd` (`_update_on_hand_tracker()`, `_update_on_fallback()`,
  `_process_modification()`, new `_notification()`, `_get_parent_controller()` and
  `_update_tables()`) and `hands/gxdk_collision_hand.gd` (`get_tracked_transform()`,
  `get_bone_transform()`, `_clear_digit_collisions()`, `_on_skeleton_updated()` and the new region
  "GXDK Advance (P44): bone tables" with `_find_hand_bone()` and `_update_ghost_bones()`).
- **Change:** every frame, per bone, `get_bone_name()` and up to 30 string comparisons (the
  finger poses and the controller fallback), `find_bone(prefix + suffix)` and two linear searches
  of `_fixed_position_bones` (hand tracking), and a name comparison plus three `contains()` (the
  collision shapes) → integer lookups in tables built when the skeleton changes: the role of each
  bone, the skeleton bone of each tracked joint for both prefixes, the fixed-position flag, and the
  palm flag or digit `CollisionShape3D` of each ghost bone (digit shapes are still created on the
  first skeleton update, with the same names). A table is rebuilt when the skeleton instance or
  `Skeleton3D.get_version()` changes (a bone added or renamed), when the hand changes and when
  `_clear_digit_collisions()` frees the shapes (a hand mesh swap). The modifiers find their parent
  controller again only on `NOTIFICATION_ENTER_TREE`, `EXIT_TREE`, `PARENTED` and `UNPARENTED`
  instead of walking up the tree every frame. `get_bone_transform()` uses the cached
  `_hand_skeleton` and a name → index table instead of searching the mesh's tree and calling
  `find_bone()` on every call, and its two orientation bases are built once per hand.
  `get_tracked_transform()` builds `Basis.from_euler(fallback_offset_rotation)` again only when the
  rotation changes (the check is inline: a helper call costs more than `from_euler()`, 0.17 µs). The
  ghost bones without a collision shape no longer read their global pose. Same expressions in the
  same order, quirks included (the index distal and the middle, ring and little fingers lerp
  towards `open_finger_poses` without checking its `*_enabled`; a joint without tracking data stops
  the joint counter).
- **Reason:** the hand scripts ran once per hand and per frame with ~25 bones, and
  `get_bone_transform()` ran on every `skeleton_updated` for every `GXDKHandAttachment` (pointer,
  teleport, long reach, wrist panel) and `GXDKPickup`: 5-6 tree searches per hand per frame. In
  the headless engine, per call on the left hand (best of 5 × 2000 calls, current against the
  code before): controller fallback modifier 10.8 against 24.4 µs, finger poses 18.7-19.8 against
  37-42 µs, skeleton update 14.4-16.0 against 26.4-27.8 µs, `get_bone_transform()` 0.85-1.05
  against 1.95-2.08 µs; with hand tracking the modifier is 20.6-24.2 against 28.1-34.2 µs (the
  transform maths dominate). The five calls together: 46-48 µs against 92-96 µs with controllers,
  57-60 against 99-103 µs with hand tracking. `get_tracked_transform()` is not cached for the
  physics frame: the parent's transform can move inside the frame (the player's body moves after
  the hand, priority -90), so a later call may differ (KIT-48).
- **Origin:** fork issue [#84](https://github.com/lone101/godot-xr-development-kit-advance/issues/84),
  2026-12-13. Decision KIT-48.
- **Checked (without a headset):** `tests/test_hand_bone_tables` runs each hand (both sides) and a
  hand model on an `XRController3D` next to a copy of the code before the patch
  (`tests/hand_bone_tables/`) and requires exactly equal ghost and hand skeletons, palm and digit
  shapes, `get_bone_transform()` of every bone and `get_tracked_transform()`: controller inputs,
  finger poses, a fallback offset changed at runtime, hand tracking with and without
  `keep_bone_length` and with a joint without data, a hand mesh swap and back, and bones renamed at
  runtime. Its 72 snapshots of the current hands were also written on `main` before the change and
  after it: byte-identical. A stale table after a rename, a palm offset of 0.0000001 and a changed
  joint counter each make it fail. The whole bench (`check.py --tests`) passes.
- **State in this repository:** applied (2026-12-13).
- **Upstream:** not sent (KIT-20).

## P45 · Idle work: `GXDKPickup` wakes the grab behaviour, `GXDKSnapZone` writes its body only when it moves

- **Files:** `player/interaction_functions/gxdk_pickup.gd` (`pickup_object()`, where it takes the
  body's `GXDKGrabBehaviour`) and `components/snapping/gxdk_snap_zone.gd` (`capture_node()`,
  `_process()` and three members).
- **Change:** the pickup calls `GXDKGrabBehaviour.wake()` when it takes a body that has one (the
  behaviour now processes physics frames only while something has the body, KIT-51). The snap zone
  wrote the captured body's `global_transform` every frame → it writes it only when the place the
  zone gives it changes or the body is no longer where it left it (it compares with the target it
  wrote and the transform it read back; a capture writes it again on the next frame, as before).
- **Reason:** fork issue #87. Every grabbable with a `GXDKGrabBehaviour` ran `_physics_process()`
  every tick, asking `GXDKPickup.picked_up_by()` and `GXDKLongReach.reached_by()` while nothing
  held it, and every snapped body was pushed to the physics server each frame even with the zone
  still, which also kept the bodies touching it awake (the showroom's blue key next to the lock).
  Idle scene with 100 grabbables (behaviour and cues each), 20 buttons, 5 hand zones and 5 snap
  zones holding a body, desktop editor build, headless: the scripts of a physics frame took
  670-780 µs (medians 606-635) before fork issue #87 and 175-195 µs (medians 154-159) after, with
  238 → 138 nodes processing physics; the process frame (the snap zones) 9.5-11 → 7.3-8.2 µs
  ([test bench](../testing/test-bench.md#results-without-a-headset)). The rest of #87 is in the
  fork's own components (press button, hand zone, cues, hand focus, held action, body inventory,
  tracked hands).
- **Origin:** fork issue [#87](https://github.com/lone101/godot-xr-development-kit-advance/issues/87),
  2026-12-13. Decision KIT-51.
- **Checked (without a headset):** `tests/test_grab_behaviour` checks that the behaviour's physics
  processing is off while nothing holds the box (from its first frame), on while a hand holds it
  and after a second grab, off after each release (which still throws), and the same at range
  with `GXDKLongReach`. `tests/test_idle_work` counts the captured body's transform changes: none
  in 30 frames with the zone still, one per frame while the zone moves (the body follows within
  0.1 mm), none once it stops, and a body moved by someone else is put back. The whole bench
  (`check.py --tests`) passes and every scene test prints what it printed before (timings, object
  ids and line numbers aside), except the showroom's awake count: one body more asleep.
- **State in this repository:** applied (2026-12-13).
- **Upstream:** not sent (KIT-20).

## P46 · 2D-in-3D panels: render on change and share the generated shader (`GXDKFrameLimitedSubViewport`, `GXDKUI2Din3D`)

- **Files:** `components/gxdk_frame_limited_sub_viewport.gd` (a new export, `request_update()`,
  `_ready()`, `_process()` and private functions that watch the viewport's content),
  `components/ui/gxdk_ui_2d_in_3d.gd` (a static shader cache, the `display_viewport` and
  `custom_material` setters, `_update_material()`, `_ready()`, `_process()` and two private
  functions) and `components/ui/gxdk_ui_2d_in_3d_area.gd` (`_xr_pointer_input()` and
  `_request_update()`).
- **Change:** `GXDKFrameLimitedSubViewport.update_on_change` (false) renders only when a
  `CanvasItem` inside redraws, moves, resizes, shows, hides, enters or leaves (its `draw`,
  `item_rect_changed` and `visibility_changed` signals, and `child_entered_tree` /
  `child_exiting_tree` down the tree), when the viewport is resized or on the new
  `request_update()`, at most `target_fps` times a second, and stops processing while idle; off, it
  renders as upstream. The panel's area calls `request_update()` on a pointer press and release.
  `GXDKUI2Din3D` takes its `Shader` from a static cache keyed by the generated code (one per
  variant instead of one per panel), follows the viewport's size with `size_changed` instead of
  comparing it every frame, and processes only with a viewport and no `custom_material` (it still
  checks `transparent_bg`, which has no signal). P40's options are part of the code, so they still
  pick their own variant.
- **Reason:** fork issue #88. Every panel's viewport rendered at `target_fps` (30) or, as a plain
  `SubViewport`, every frame while in view, whether or not anything changed: one extra render pass
  per panel on the Quest. Every panel created its own `Shader` from the same generated code, so
  each one compiled separately (a hitch when a panel appears). Measured headless (simulated time,
  60 fps): an idle panel at `target_fps` 30 renders 30 times a second continuous and 0 on change;
  the virtual keyboard, a plain `SubViewport` before, rendered every frame (60 a second here, 72-90
  on the Quest) and renders 0 times while idle; 10 panels with the same settings had 10 shaders and
  now share 1 (10 materials either way).
- **Origin:** fork issue [#88](https://github.com/lone101/godot-xr-development-kit-advance/issues/88),
  2026-12-13. Decision KIT-52 (on change is opt-in). The fork's own `GXDKVirtualKeyboard3D` and
  `gxdk_inventory_view.tscn` turn it on.
- **Checked (without a headset):** `tests/test_ui_on_demand`: an idle panel renders nothing on
  change and stops processing, and at 30 fps continuous; a text change, a hover and a press
  through the panel's area, a press that changes nothing visible (only the area's request), a
  tween, a resize, a child added, removed or hidden and `request_update()` each render, within the
  limit (10 fps, −1, 0); identical panels share one shader and `always_on_top`, `transparent_bg`
  and nearest filtering do not; the size arrives through the signal and the panel does not
  process with a custom material; the keyboard renders nothing while idle and renders a key. It
  fails with the change detection removed, with upstream's `gxdk_ui_2d_in_3d.gd` and with
  upstream's area. `test_ui_on_top`, `test_ui_custom_material`, `test_virtual_keyboard`,
  `test_inventory`, `test_wrist_panel` and the whole bench (`check.py --tests`) pass.

## P47 · `GXDKStaging` can load with sub-threads (off by default), `GXDKLoadingScreen` processes only while visible

- **Files:** `staging/gxdk_staging.gd`, new export `load_with_sub_threads` (in the
  **Loading Screen** group) and `load_scene()`; and
  `staging/loading_screen/gxdk_loading_screen.gd`, new `_update_processing()`, called from
  `_ready()` and from `_notification()` (the code of P37).
- **Change:** `ResourceLoader.load_threaded_request(p_scene_path)` →
  `load_threaded_request(p_scene_path, "", load_with_sub_threads)`. Off by default, the stage
  loads on one thread, as upstream; on, its dependencies load on several threads. Either way it
  is instanced on the main thread, behind the fade or the loading screen. The loading screen
  processed every frame for the whole game → `set_process(is_visible_in_tree())` after
  `_ready()`, on `NOTIFICATION_VISIBILITY_CHANGED` (also sent when a parent shows or hides) and on
  entering the tree again. Same in the editor: a hidden screen does not spin its logo; P37's save
  rules are unchanged.
- **Reason:** fork issue #89. The threaded load used a single thread for the whole stage, and the
  loading screen spun its logo (and ran its follow-camera check) every frame after the staging had
  hidden it. RC8 (`1.0.0-RC8-advance.8`) always loaded with sub-threads (showroom, headless,
  22 runs each: median 2.22 s without, 1.96 s with, about 12 % less). **Fork issue #91:** with
  Godot 4.8 and a GPU that load does not finish when shaders and scripts compile during it (the
  first launch of a game): on D3D12 (Forward+ and Mobile) the main thread freezes, on Vulkan
  (Forward+ and Mobile, the headset's renderer and driver) the load stops at about 11 % while
  frames keep running; headless it works. A game froze loading its hub from its
  `GXDKStaging`. The verbose log stops right after a shader cache miss on a worker thread while
  other workers compile GDScripts; with a warm shader cache, or with the kit's scripts already
  compiled on the main thread, the same load finished. No upstream issue has this exact case
  (related: godotengine/godot#85255, #103674, #118185, #120482). So sub-threads are opt-in (KIT-54):
  a game turns them on only after loading every stage with them on the target device.
- **Origin:** fork issues [#89](https://github.com/lone101/godot-xr-development-kit-advance/issues/89)
  and [#91](https://github.com/lone101/godot-xr-development-kit-advance/issues/91), 2026-12-13.
- **Checked (without a headset):** `tests/test_staging_loading_screen` (part 5) checks that the
  screen processes each time it shows, does not once the staging hides it (the logo's angle stays
  put for 5 frames) or while the staging is hidden, and processes again once shown; without the
  loading screen change the three "hidden" checks fail. `tests/gpu/test_gpu_staging_load`
  (`check.py --gpu`, in a window, texture streaming on, shader caches off) loads the showroom
  through the staging with Forward+ and Mobile on Vulkan and D3D12: by default it loads in
  3-6 s; with `-- sub` (sub-threads on) it froze 4 of 4 runs on D3D12 and did not
  finish 3 of 4 on Vulkan. On one thread it loaded in 45 of 46 runs across the four
  renderer and driver pairs; once (Mobile on D3D12, right after a full bench run) the load
  stopped at 33 % with the main thread alive, and 8 runs of that pair just after all loaded. So
  one thread makes the hang rare, not impossible: still an engine problem, watched by
  `check.py --gpu` and pending on the headset. The whole bench (`check.py --tests --gpu`) passes.

## P48 · `GXDKBoneVisualiser`: frees removed visuals, follows the skeleton's updates; `GXDKMovementProvider`'s TODO

- **Files:** `debug/gxdk_bone_visualiser.gd` (`_process()` split into `_process()`,
  `_set_skeleton()` and `_update_bones()`, a setter on `show_origin_bone`, `_enter_tree()`,
  `_exit_tree()` and five private members) and
  `player/movement_providers/gxdk_movement_provider.gd` (the comment in `_process_locomotion()`).
- **Change:** the visualiser looked for its skeleton and rewrote every bone visual every frame,
  also in the editor, finding each bone's first child by scanning every bone (quadratic), and
  dropped the visuals of removed bones from its list with `remove_at()` only → it looks for the
  skeleton only until it finds it (and again when that skeleton leaves the tree or the visualiser
  moves), then redraws on `Skeleton3D.skeleton_updated`, with the first children in a table
  rebuilt when `get_version()` or the bone count changes, writes only the visuals whose bone (or
  first child) moved, frees the visuals it no longer needs and keeps the origin visual's length
  up to date. The provider's "TODO: mark as virtual once supported in Godot (4.6 I think)" is
  now the reason it stays a plain virtual method (KIT-53).
- **Reason:** fork issue #90. Visuals of removed bones stayed in the tree, still drawn. With
  `show_origin_bone` on (the default), the origin visual was dropped from the list on every
  other frame and made again on the next, so a visualiser added one node to the tree every two
  frames for as long as it ran. Per frame, 26 bones on the desktop: 36-61 µs before, 5-12 µs
  per skeleton update now and nothing while the skeleton does not update (in the editor, a
  skeleton without modifiers). `@abstract` (Godot 4.5+) does not fit `_process_locomotion()`:
  on 4.8 an extended class that does not implement an `@abstract` method is a parse error
  (checked), so a game's provider that only uses `_physics_process()` would no longer load; there
  is no `@virtual`.
- **Origin:** fork issue [#90](https://github.com/lone101/godot-xr-development-kit-advance/issues/90),
  2026-12-13. Decision KIT-53.
- **Checked (without a headset):** `tests/test_bone_visualiser` (one visual per bone plus the
  origin's, each at its bone's pose and length; still 7 after 20 frames, where the code before
  had 17 nodes; an unchanged visual is not written again; the origin visual follows bone 0;
  after the skeleton goes from 6 bones to 2, the 4 visuals no longer needed are freed and there
  are no orphan nodes; without the origin visual; no bones; moved under another skeleton; it
  stops processing frames once it has its skeleton). The whole bench (`check.py --tests`) passes.
- **State in this repository:** applied (2026-12-13).
- **Upstream:** not sent (KIT-20).

## P49 · Head in a wall: push back, or a fade with an arrow, to black or to the real world

- **Files:** `player/components/gxdk_physical_movement_handler.gd` (enum `HeadCollisionMode`,
  exports `player_head_collision_mode` and `fade_show_arrow`, `_ready()`, the end of
  `_physics_process()` and `_set_fade_arrow()`) and `effects/fade/gxdk_fade.gd` (export
  `passthrough`, member `arrow_direction`, `_update_fade()`, `_update_message()`,
  `_update_layers()`, `_ready()`, `_process()`, `_exit_tree()` and five private functions); new
  shader `effects/fade/gxdk_fade_passthrough.gdshader`.
- **Change:** the head in a collider (or the body left `fade_distance` behind) always faded to
  black with a message → `player_head_collision_mode` chooses `FADE` (as before, the default),
  `FADE_TO_PASSTHROUGH` (the fade shows the real world, turning passthrough on while faded if it
  was off) or `PUSH_BACK` (the `XROrigin3D` moves back so the head stays out of the collider and
  above the body; it fades only if the head starts inside one). While faded an arrow under the
  message points back to above the body (`fade_show_arrow`, on). The fade's distance check uses
  how far the body stopped short of the neck, which is zero once pushed back (the same value
  otherwise).
- **Reason:** fork issue #92: on a headset with passthrough the player who leans into a wall saw a
  black screen with no hint of where to go, and lost sight of the real room right then.
- **Origin:** fork issue [#92](https://github.com/lone101/godot-xr-development-kit-advance/issues/92),
  2026-12-13. Decision KIT-55.
- **Checked (without a headset):** `tests/test_head_in_wall` (the three modes, the arrow, a fake
  passthrough interface) and `tests/gpu/test_gpu_passthrough_fade` (the frame's alpha at fade 0, 0.5
  and 1, and the black fade, with Forward+ and Mobile on Vulkan and D3D12). The whole bench
  (`check.py --tests --gpu`) passes.
- **State in this repository:** applied (2026-12-13).
- **Upstream:** not sent (KIT-20).

## P50 · A rolled or upside-down player: IK arms, inventory view and fade message follow the body's up

- **Files:** `body/gxdk_player_avatar.gd` (`_place()`, member `_arms_torso`),
  `components/inventory/gxdk_inventory_view.gd` (`_place()`, new `_player_up()`),
  `effects/fade/gxdk_fade.gd` (`_process()`) and `debug/gxdk_desktop_simulator.gd` (export
  `head_roll_speed`, property `head_roll`, keys `Q`, `E` and `X`). Only the fade is upstream's;
  the other three are the fork's own.
- **Change:** `GXDKPlayerAvatar` in `IK_ARMS` took the head's yaw around world `Vector3.UP` and
  built the virtual torso upright in the world → it works in the player's frame
  (`_player_frame()`, the `CharacterBody3D`), as `FULL_BODY` already did: the head's yaw around
  the body's up, the shoulders `shoulder_drop` below the eyes along the body's up. The smoothing
  (`yaw_follow_speed`) starts from the last torso kept in the world (KIT-56), so the body turning
  under the head every physics frame does not swing the arms. `GXDKInventoryView` and the fade's
  message flattened and oriented themselves with world up → they use the player's up, the
  `XROrigin3D`'s. The desktop simulator can roll the head (`Q`/`E` held, `X` levels it,
  `head_roll`).
- **Reason:** fork issue #94: a game with free flight in zero g rolls the whole player body around
  the gaze, or turns it upside down, with `GXDKLocomotionHandler` off so nothing re-uprights it.
  With the body rolled 90° the `IK_ARMS` shoulders ended up 23 cm beside the head and the
  inventory panel lay on its side; at 180° the shoulders were above the head.
- **Origin:** fork issue [#94](https://github.com/lone101/godot-xr-development-kit-advance/issues/94),
  2026-12-18. Decision KIT-56.
- **Checked (without a headset):** `tests/test_rolled_player` rolls the `IK_ARMS` player 90° and
  180° around the gaze with no gravity and the locomotion handler off: in the body's frame the
  shoulders' middle stays at (0.002, −0.272, 0.056) m from the eyes at 0°, 90° and 180°, the
  shoulder line leans 0.013 along the body's up, the palms stay 1.0 and 1.3 cm from the physical
  hands and the inventory panel keeps the player's up (its X 0.000 along it) and its upright pose.
  Without the patch it fails (shoulders at (0.226, −0.019, 0.026) m at 90°, panel X 0.768 along
  up), and its upright values are the same with and without it. `tests/test_desktop_simulator`
  checks `Q`, `X` and `head_roll`. The whole bench (`check.py --tests`) passes. The fade's message
  is not covered by a test.
- **State in this repository:** applied (2026-12-18).
- **Upstream:** not sent (KIT-20).

## P51 · `GXDKSnapZone` keeps a grabbed body until the hand pulls it free (pull to release)

- **Files:** `components/snapping/gxdk_snap_zone.gd` (exports `grab_locked`,
  `pull_release_distance`, `pull_direction`, `pull_follow`; signals `pull_started`,
  `pull_progress`, `pull_stopped`; `keeps_grabbed_body()`, `get_pull_pickup()`,
  `get_pull_fraction()`; `release_captured_body()`, `_physics_process()` and `_process()`, new
  `_pull_begin()`, `_pull_end()`, `_process_pull()`) and
  `player/interaction_functions/gxdk_pickup.gd` (`pickup_object()`, `drop_held_object()`,
  `_physics_process()`, member `_holding_zone`). The fork's own `GXDKLongReach`
  (`_reachable_body()`) and `GXDKCues` (`Event.PULL`, `pull_amplitude`, `pull_sound`,
  `pull_steps`, `play()`'s `strength`) follow it.
- **Change:** `GXDKPickup.pickup_object()` always called `release_captured_body()` on the zone that
  held the body → if the zone `keeps_grabbed_body()` it is not released: the pickup remembers the
  zone, does not treat the (frozen) body as a handhold, tells the zone (`_pull_begin()`) and skips
  its own forces while the zone has it; once the zone no longer captures it, it holds it as a
  dynamic body from the next physics frame. The zone measures the pull (the controller against
  where it would hold the body in its place, along `pull_direction` if set), emits its progress,
  lets the body give way by `pull_follow × fraction` and releases it at `pull_release_distance`.
  With the defaults (`grab_locked` off, distance 0) nothing changes.
- **Reason:** fork issue #95: pieces fixed in place that the player has to tear off by hand (a
  welded panel, a nailed plank, a stuck cartridge) came out as soon as they were grabbed; nothing
  kept them in place while held or asked for a pull, and a `GXDKHandle` slider never becomes a
  free body in the hand. A frozen captured body grabbed with a lock would also have been a
  handhold: the player would have climbed it.
- **Origin:** fork issue [#95](https://github.com/lone101/godot-xr-development-kit-advance/issues/95),
  2026-12-19. Decision KIT-57.
- **Checked (without a headset):** `tests/test_snap_zone_pull` with the GXDK right hand on a panel
  0.3 × 0.3 × 0.04 m in front of a wall: locked, a 25 cm pull moves neither the panel (0 mm) nor
  the player and does not climb, no progress, a `GXDKLongReach` does not reach it (it does with a
  zone that keeps nothing), letting go leaves it captured with one `pull_stopped`; unlocked, a
  20 cm sideways pull counts 0, a 9 cm outward pull gives 0.60 of 0.15 m and the panel gives way
  12 mm (`pull_follow` 0.02), letting go puts it back within 1 mm; a 25 cm pull releases it once
  into the same hand without a new grab, unfrozen, 23.5 cm out with the hand, with 7 `PULL` cues
  and one `UNSNAPPED`. `tests/test_snap_zone`, `tests/test_cues`, `tests/test_long_reach` and the
  showroom's `PullPanel` station pass; the whole bench (`check.py --tests`) passes.
- **State in this repository:** applied (2026-12-19).
- **Upstream:** not sent (KIT-20).

## P52 · `GXDKSnapZone`: pull to release with both hands (`pull_hands_required`)

- **Files:** `components/snapping/gxdk_snap_zone.gd` (export `pull_hands_required`, signal
  `pull_needs_more_hands`, `get_pull_pickups()`; `keeps_grabbed_body()`, `get_pull_pickup()`,
  `_physics_process()` and P51's `_pull_begin()`, `_pull_end()`, `_process_pull()` and
  `_clear_pull()`, new `_pull_remove()` and `_pull_restart()`; members `_pull_pickups`,
  `_pull_starts`, `_pull_short`, `_pull_tugged`, `_pull_needs_count` instead of `_pull_pickup` and
  `_pull_start`). The fork's own `GXDKCues` (`Event.PULL_NEEDS_HANDS`,
  `pull_needs_hands_amplitude`, `pull_needs_hands_gap`, `pull_needs_hands_sound`, `PULL` pulses on
  every pulling hand) and `GXDKDesktopSimulator` (`linked_hands`, key `L`; its help text moved to
  `debug/gxdk_desktop_simulator_help.gd` to stay under gdlint's 1000 lines) follow it.
  `GXDKPickup` does not change: P51 already holds a body the zone keeps with each hand, and both
  hold it as a two-hand dynamic body once it is free.
- **Change:** the zone remembered one pulling hand (the first; a second one held it too but did not
  count) → it remembers every hand in the order they grabbed, and the first `pull_hands_required`
  of them pull. With 2, the pull counts from the moment the second hand grabs and is the smaller
  of the two hands' pulls along `pull_direction`; with one hand it does not progress and the zone
  emits `pull_needs_more_hands(body, held, required)` (when it grabs, when the other lets go, and
  each time the lone hand pulls the whole distance again); letting go with one hand restarts the
  pull (progress 0, the body back in its place). `grab_locked` still wins: nothing progresses and
  no signal. `keeps_grabbed_body()` is also true with `pull_hands_required` 2. With the default 1
  the behaviour is P51's (the first hand pulls, the second takes over from where it is if the first
  lets go).
- **Reason:** fork issue #96: big pieces (a hatch, a door, a large plate) should only come off
  pulled with both hands, and the kit could not require it nor tell a lone hand why nothing moves.
- **Origin:** fork issue [#96](https://github.com/lone101/godot-xr-development-kit-advance/issues/96),
  2026-12-19. Decision KIT-58.
- **Checked (without a headset):** `tests/test_snap_zone_pull`, part 4, with both GXDK hands on a
  0.5 × 0.3 m panel whose zone needs 2: welded, one hand gets no signal or cue; unwelded, one hand
  alone gets `pull_needs_more_hands` (1 of 2) and one `PULL_NEEDS_HANDS` when it grabs, and another
  of each after pulling 25 cm, while the panel moves 0 mm and the fraction stays 0; with both hands
  the order is right then left, a 10 cm pull of the right hand alone gives 0.00 and both at 9 cm
  give 0.60 with 12 mm of give; letting go with the left one puts the fraction back to 0 and the
  panel back within 1 mm, with a second signal and cue; both pulling 25 cm release it once, held by
  the right hand as primary and the left one as secondary, without a new grab, unfrozen, 22 cm out,
  with 7 `PULL` cues. Parts 1 to 3 (one hand, P51) give the same numbers as before.
  `tests/test_desktop_simulator` checks `L` (three wheel steps move both hands the same 18 cm) and
  `tests/test_showroom` the station's wide panel. The whole bench (`check.py --tests`) passes.
- **State in this repository:** applied (2026-12-19).
- **Upstream:** not sent (KIT-20).

## P53 · `GXDKRaycastBody`: the player rests on the floor, not 0.19 m below it

- **File:** `player/movement_providers/gxdk_raycast_body.gd` (export `compensate_gravity`, constants
  `REST_BAND` and `RISING_SPEED`, new `_ready()`; `_process_locomotion()`).
- **Change:** the PID's output alone held the body up against gravity → while the floor ray holds
  the body (from `REST_BAND`, 2 cm, above the floor down, or from what gravity drops the body
  in one physics step when that is more: 4.4 cm at 60 Hz with `Engine.time_scale` 4), the body
  cancels the gravity the
  `GXDKLocomotionHandler` adds after it (feed-forward along the body's up), the floor stops a body
  that sinks into it (its velocity into the floor is dropped), and the PID only corrects the
  height error, two-sided in that band; a body rising faster than `RISING_SPEED` (0.5 m/s: a jump,
  a climb) is left alone in the band. Each raycast body gets its own copy of the PID resource (the
  default one is preloaded and was shared with its stored integral and last error by every
  player). `compensate_gravity` off gives the old behaviour exactly.
- **Reason:** fork issue #97: at rest the PID's output must cancel `g · delta`; with
  `default_raycast_pid_controller.tres` (proportional 0.8, integral 0.1 saturated at 0.1, so the
  integral gives at most 0.01) the rest comes from a height error of `(g · delta − 0.01) / 0.8`:
  the body, the origin and the camera rested **0.192 m below the floor at 60 Hz, 0.158 m at 72 Hz,
  0.124 m at 90 Hz and 0.090 m at 120 Hz** (`GXDKStartXR` sets the physics rate from the headset's
  refresh rate), and 0.674 m (the end of the ray) with `Engine.time_scale` 4. The integral's
  saturation has been 0.1 since upstream added the raycast body (`3273e9f`): it was not lowered
  in this repository, and raising it would only move the error into a slower wind-up. A first
  version with the feed-forward alone rested within 1 cm but jittered 6 mm (the body fell freely
  as soon as it was above the floor) and kept a woken box awake next to the hand
  (`tests/test_physics_sleep`); the band and the stop into the floor settle it within 1 mm. With
  a fixed 2 cm band a long step (`Engine.time_scale` 4) still bounced between −8 and +2 cm: one
  step of free fall from the band's top went past the floor, so the band grows with the step.
- **Visible change:** the player's eyes are higher than before by that error: about **16 cm on a
  Quest 3 at 72 Hz** (19 cm at 60 Hz, 12 cm at 90 Hz; calculated, not measured on the headset).
  Jumps are no longer braked by the PID, so `GXDKWalkMovement.keep_jump_impulse` only matters with
  `compensate_gravity` off. A landing no longer sinks into the floor and springs back.
- **Origin:** fork issue [#97](https://github.com/lone101/godot-xr-development-kit-advance/issues/97),
  2026-12-23.
- **Checked (without a headset):** new `tests/test_floor_rest`: dropped from 0.5 m on a flat floor,
  the body rests between +0.2 mm and +0.9 mm above it at 60, 72, 90 and 120 Hz and between
  +1.9 mm and +2.5 mm with `Engine.time_scale` 4 (it failed before the fix with the numbers above). `tests/test_walk_movement`
  (4 m/s jump: 0.78 m with and without `keep_jump_impulse`; braked to 0.27 m without it and
  with `compensate_gravity` off, as before), `test_gravity_direction`, `test_body_slope_and_turn`, `test_mantle`,
  `test_world_pull`, `test_finger_grab` and `test_physics_sleep` pass, and the whole bench.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P54 · `GXDKSeatAnchor`: seat or place the player at a marker (new node)

- **Files:** new `player/components/gxdk_seat_anchor.gd`; it uses P55's body hold.
- **Change:** none in existing code. A `Marker3D` with `seat(player)` (a coroutine), `release()`,
  `is_seated()`, `get_seated_player()`, signals `seated(player)` and `released(player)`, and
  exports `eye_height` (1.2 m), `hold_body` (true), `stop_locomotion` (true), `player`,
  `seat_on_ready` (false), `max_wait_frames` (120), `steady_frames` (8) and `steady_distance`
  (0.01 m). `seat()` puts the body on the marker, waits for a valid and steady head pose (with XR),
  turns the `XROrigin3D` so the view faces the marker's −Z and puts the eyes `eye_height` above
  it; held, the eyes are above the marker; standing (`hold_body` off), the neck, and `eye_height`
  becomes the `GXDKPhysicalMovementHandler`'s `player_target_eye_height` until `release()`.
  Without XR it does not wait (the simulator's head or the camera's pose).
- **Reason:** fork issue #98: games repeated the same recentring code in every stage that seats
  the player or starts it at a spawn point.
- **Origin:** fork issue [#98](https://github.com/lone101/godot-xr-development-kit-advance/issues/98),
  2026-12-23.
- **Checked (without a headset):** `tests/test_body_hold`, part 6: with the simulator's head
  turned 40°, `seat()` on a marker turned 90° returns at once (0 frames), the body is on the marker
  (0 mm), the eyes 0.8 m above it (within 1 cm) and the view faces its −Z (0.0°); locomotion off
  and the body held; `release()` gives both back; `seated` and `released` once. Standing, on a
  marker turned −30° with the head turned −70°: the view faces its −Z, the body stays on it and
  the eyes keep the calibrated height. **Pending on the headset:** the wait for a steady pose and
  how the recentre feels.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P55 · `GXDKLocomotionHandler` can hold the body (`body_locked`, `hold_body()`)

- **Files:** `player/components/gxdk_locomotion_handler.gd` (export `body_locked`, signal
  `body_held_changed`, `hold_body()`, `release_body()`, `is_body_held()`, `is_provider_paused()`,
  `_physics_process()`, new `_notify_body_held()`) and
  `player/components/gxdk_physical_movement_handler.gd` (`_ready()`, `_physics_process()`).
- **Change:** with `locomotion_enabled` off the handler still applied drag, gravity, alignment,
  `GXDKRaycastBody` and `move_and_slide()`, and `GXDKPhysicalMovementHandler` moved the body under
  the head and reset the origin's height (confirmed by reading the code: it was documented as the
  purpose of `locomotion_enabled`) → while the body is held (`body_locked`, or any node that called
  `hold_body(who)` until `release_body(who)` or until it leaves the tree) the handler zeroes the
  velocity and does nothing else, every provider pauses (also `GXDKRaycastBody`, whose
  `pauses_for_others` is false), and the physical movement handler leaves the body and the origin
  where the game put them. The head still moves freely. Off by default.
- **Reason:** fork issue #99: a seated player inside a bed's collider was lifted onto it (0.37 m in
  3 s), and games disabled `GXDKLocomotionHandler`, `GXDKRaycastBody` and
  `GXDKPhysicalMovementHandler` by node path to keep the body still.
- **Origin:** fork issue [#99](https://github.com/lone101/godot-xr-development-kit-advance/issues/99),
  2026-12-23.
- **Checked (without a headset):** `tests/test_body_hold`, part 5: inside a 0.4 m box the body is
  lifted on top of it without holding; with `body_locked` it stays in place (0 mm) for 2 s, turning
  the head 60° does not turn it, it stays in the air at 1 m, and the teleport does not aim;
  `hold_body()` holds it the same until `release_body()`, after which it falls to the floor;
  `body_held_changed` gives `[true, false, true, false]`.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P56 · `GXDKTeleport` can follow `locomotion_enabled`; `get_locomotion_handler()` from any node

- **Files:** `player/teleport_function/gxdk_teleport.gd` (export `follow_locomotion_enabled`,
  `_physics_process()`, `_on_button_pressed()`, `_on_button_released()`, `_exit_tree()`, new
  `_is_locomotion_blocked()`) and `player/components/gxdk_locomotion_handler.gd`
  (`get_locomotion_handler()`).
- **Change:** the teleport aimed and teleported with `locomotion_enabled` off → with
  `follow_locomotion_enabled` (off by default, so nothing changes) it ignores its button while
  locomotion is off and cancels an aim in progress; while the handler holds the body (P55) it
  never aims. `get_locomotion_handler(node)` returned null unless given the `CharacterBody3D` →
  any node below the body finds its handler (its parameter is now a `Node`).
- **Reason:** fork issue #100: a game that turns locomotion off for a menu or a seat had to disable
  the teleport by name too.
- **Origin:** fork issue [#100](https://github.com/lone101/godot-xr-development-kit-advance/issues/100),
  2026-12-23.
- **Checked (without a headset):** `tests/test_body_hold`, parts 3 and 4: the handler is found from
  the camera, the teleport and the body, and null from a node outside; with locomotion off the
  teleport aims by default (`started`), does not with `follow_locomotion_enabled`, and an aim in
  progress is cancelled when locomotion goes off (`started`, `cancelled`).
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P57 · `GXDKMantleMovement.get_last_handhold()`

- **File:** `player/movement_providers/gxdk_mantle_movement.gd` (the fork's own: `mantle_to()`
  gains an optional `handhold`, `_check_climbing()`, new `get_last_handhold()`).
- **Change:** the signals said where the player landed but not which handhold it climbed from,
  and the hands have let go by then → `get_last_handhold()` returns the body the climbing hand
  held when the mantle started (kept until the next one). The signals keep their arguments, so
  existing connections still work.
- **Reason:** fork issue #101 (a game that reacts to the ledge climbed: a window, a roof).
- **Origin:** fork issue [#101](https://github.com/lone101/godot-xr-development-kit-advance/issues/101),
  2026-12-23.
- **Checked (without a headset):** `tests/test_mantle`: after a `FADE` and a `SMOOTH` mantle,
  `get_last_handhold()` is the block.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P58 · `GXDKHandZone.min_speed` for stroking and rubbing gestures

- **File:** `components/hand_zone/gxdk_hand_zone.gd` (the fork's own: export `min_speed`, new
  `get_hand_speed()`, `_check_hand()`, `_physics_process()`, `_clear()`).
- **Change:** only `max_speed` (the hand must rest) → with `min_speed` above 0 only the time the
  hand moves at least that fast counts towards `hold_time`; a slower hand pauses the hold, it does
  not start it again. `get_hand_speed(hand)` gives the hand's speed inside the zone. 0 by default.
- **Reason:** fork issue #102: stroking an animal, rubbing or polishing a surface.
- **Origin:** fork issue [#102](https://github.com/lone101/godot-xr-development-kit-advance/issues/102),
  2026-12-23.
- **Checked (without a headset):** `tests/test_hand_zone`, part 2b: with `min_speed` 0.3 m/s and
  `hold_time` 0.4 s, a resting hand adds nothing in 30 frames; stroking 12 frames gives a partial
  progress and a speed above 0.3 m/s; resting again keeps that progress; stroking 30 more frames
  emits `hand_held` once.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P59 · `GXDKDesktopSimulator`: decide before it activates (`disabled_path_prefixes`, `activation_filter`)

- **Files:** `debug/gxdk_desktop_simulator.gd` (the fork's own: export `disabled_path_prefixes`,
  static `activation_filter`, `_ready()`, `_check_scene()`, new `_scene_disables()`) and new
  `debug/gxdk_desktop_simulator_scenes.gd` (the starting scene's path, the prefix and filter check,
  and `_xr_running()` moved there to keep the simulator under gdlint's 1000 lines; it does not
  name the simulator's class, since a preload cycle stalled the editor's threaded load).
- **Change:** the scene mark `gxdk_no_desktop_simulator` is read on the current scene, which an
  autoload does not have yet: it activated and turned off only once the scene was current → a
  scene whose path starts with one of `disabled_path_prefixes`, or for which
  `GXDKDesktopSimulator.activation_filter` (a static `Callable` set by an earlier autoload) returns
  false, keeps it off, checked with the starting scene's path (the command line's scene or the
  project's main scene) before it activates and with each new scene. Empty by default.
- **Reason:** fork issue #103: test scenes that move the camera or the trackers by hand were
  trampled before the mark was read, and games added a child node that sets `activation = NEVER`.
- **Origin:** fork issue [#103](https://github.com/lone101/godot-xr-development-kit-advance/issues/103),
  2026-12-23.
- **Checked (without a headset):** `tests/test_body_hold`, part 2: a filter that refuses
  `res://tests/` gets `res://tests/test_body_hold.tscn` and keeps it off, so does the prefix
  `res://tests/test_body_hold`, neither emits `activated`; a default one activates.
  `tests/test_desktop_simulator` and `tests/test_simulator_scenes` pass.
- **Follow-up (fork issue #109, 2026-12-25):** `activate()` from the `_ready()` of a scene that
  keeps it off was undone by the next `_process()` (`_check_scene()` saw a new scene) →
  `activate()` and `deactivate()` record the current scene, so an explicit call stays until the
  next scene change; the log says which rule matched (`Scenes.off_reason()`: the mark, the prefix
  or `activation_filter`). `tests/test_simulator_scenes` checks both calls and the next change.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P60 · `GXDKPhysicalMovementHandler`: no head tracker without XR is one warning, not an error

- **File:** `player/components/gxdk_physical_movement_handler.gd` (`_calibrate_height()`,
  `_process()`, `_on_pose_recentered()`, new `_report_no_head_tracker()`).
- **Change:** `push_error("GXDK: Couldn't locate head tracker!")` on every player and recentre →
  the same error while an XR interface is initialised; without XR (no headset and no desktop
  simulator) a single `push_warning` per run (an `Engine` metadata flag).
- **Reason:** fork issue #104: games' test logs counted the error on every headless run.
- **Origin:** fork issue [#104](https://github.com/lone101/godot-xr-development-kit-advance/issues/104),
  2026-12-23.
- **Checked (without a headset):** `tests/test_body_hold`, part 1: two players without the
  simulator log no error and one warning (a `Logger` captures them). With XR running it is not
  tested here.
- **State in this repository:** applied (2026-12-23).
- **Upstream:** not sent (KIT-20).

## P61 · `GXDKEffectFade` covers the view wherever its node is

- **File:** `effects/fade/gxdk_fade.gd` (`_ready()`, `_process()`, new `_view_node()` and
  `_message_was_hidden`).
- **Change:** the full-screen quad (2 x 2 m, drawn over the whole screen by its shader) had no
  `extra_cull_margin`, so Godot culled it by where it sat in the world: with the effect under a
  stage's root (not under the camera) and that spot out of the camera's view, nothing was faded →
  `extra_cull_margin = 16384.0`, as `GXDKComfortVignette`'s quad. The message (and the P49 arrow
  on it) followed the node's forward → under a `Camera3D` as before; elsewhere in front of the
  viewport's current camera, placed at once when it shows (then followed as before).
- **Reason:** fork issue #111, found by a game whose fade hangs from the stage's root.
- **Origin:** fork issue [#111](https://github.com/lone101/godot-xr-development-kit-advance/issues/111),
  2026-12-25.
- **Checked (without a headset):** `tests/gpu/test_gpu_fade_off_camera.gd` (window and GPU, the
  four renderer and driver pairs): the effect 3 m behind the camera, fade 1 is black looking away
  from it and towards it, and the message is 1 m in front of the camera. Without the margin it
  fails on all four (red: nothing faded). `test_gpu_passthrough_fade` passes.
- **State in this repository:** applied (2026-12-25).
- **Upstream:** not sent (KIT-20).

## P62 · `GXDKPickup.late_grab_time`: a hand that closes a moment early still grabs

- **File:** `player/interaction_functions/gxdk_pickup.gd` (`late_grab_time`, `cancel_late_grab()`,
  `_process()`, `pickup_object()`, `drop_held_object()`),
  `player/interaction_functions/gxdk_long_reach.gd` (`_physics_process()`),
  `components/inventory/gxdk_inventory_hand.gd` (`_physics_process()`).
- **Change:** the pickup grabbed only on the frame the hand closed and only what was already in
  reach → a hand that closes on nothing keeps trying for `late_grab_time` seconds (0.2 by default,
  0 = as before) while it stays closed, with the same choice of body and the same signals. The wait
  ends on grabbing, on opening the hand (with `grab_toggle` by key, a second press), on
  `drop_held_object()`, when `enabled` turns false (`GXDKHandFocus` giving the hand to another
  function) and on the new `cancel_late_grab()`, which the long reach calls while the grip is its
  own and the inventory hand while it pulls, shows the view or hands an item over. What was held
  is never taken again by the same closing of the hand.
- **Reason:** closing the hand 0.1-0.4 s before arriving, on a loose object or on a
  `GXDKHandle`, grabbed nothing and said nothing: the player had to open and close again.
- **Origin:** fork issue [#112](https://github.com/lone101/godot-xr-development-kit-advance/issues/112),
  2026-12-28.
- **Checked (without a headset):** `tests/test_late_grab.tscn`: a static body, a rigid body and a
  door's handle, 0.1 s late and 0.4 s late; 0.0; no new grab after opening, dropping, throwing or a
  handle's `release_distance`; the hand focus, `cancel_late_grab()` and the toggle. It passes with
  GodotPhysics3D and with Jolt, and fails on `1.0.0-RC16-advance.8`.
- **State in this repository:** applied (2026-12-28).
- **Upstream:** not sent (KIT-20).

## P63 · A held body that leaves the physics space is dropped

- **File:** `gxdk.gd` (`apply_force_to_target()`, `apply_torque_to_target()`,
  `_on_collision_check_timer()`), `player/interaction_functions/gxdk_pickup.gd` (`_can_hold()`,
  `_drop_if_unholdable()`, `_physics_process()`, `_process_locomotion()`, `_get_closest()`,
  `drop_held_object()`).
- **Change:** with a held body out of the physics space (`PROCESS_MODE_DISABLED` on it or above
  it, with the default `disable_mode`), `PhysicsServer3D.body_get_direct_state()` is null and both
  force functions read it → they return early. The hand kept the body → `GXDKPickup` drops it on
  the next physics tick, with `dropped` as usual, when it is out of the tree or of the physics
  space, or when it is a dynamic body that being disabled with `DISABLE_MODE_MAKE_STATIC` turned
  static; it does not offer to grab it either. A paused tree does not count, and
  `DISABLE_MODE_KEEP_ACTIVE` bodies stay in the hand. The collision exception timer no longer
  reads the state of a body that is out of the space (it removes that pair), and the other hand is
  not measured against a body out of the tree.
- **Reason:** `Invalid access to property or key 'inverse_inertia_tensor' (and 'linear_velocity')
  on a base object of type 'null instance'`, two script errors every physics tick until something
  dropped the object, and the hand stayed busy.
- **Origin:** fork issue [#113](https://github.com/lone101/godot-xr-development-kit-advance/issues/113),
  2026-12-28.
- **Checked (without a headset):** `tests/test_held_body_removed.tscn`: one and two hands, the
  three disable modes, a body removed from the tree, a static handhold, a body per hand and a
  paused tree, with no error logged. On `1.0.0-RC16-advance.8` it fails with hundreds of errors.
- **State in this repository:** applied (2026-12-28).
- **Upstream:** not sent (KIT-20).

## P64 · No division by a delta of 0 while time is stopped

- **File:** `gxdk.gd` (`apply_force_to_target()`, `apply_torque_to_target()`,
  `apply_linear_force()`), `hands/gxdk_collision_hand.gd`, `player/interaction_functions/gxdk_pickup.gd`
  (`_handle_picked_up_dynamic()`, `_handle_picked_up_static()`),
  `player/components/gxdk_locomotion_handler.gd`,
  `player/movement_providers/gxdk_mantle_movement.gd`, `misc/gxdk_linear_pid_controller.gd`,
  `body/gxdk_arms_modifier3d.gd`.
- **Change:** with `Engine.time_scale = 0` the physics tick still runs, with `delta == 0` → the
  force and torque functions do nothing (they divided by `0.5 * delta²`, the first cause), the hand
  and the pickup compute no angular or linear velocity, the locomotion handler returns before its
  providers and `move_and_slide()`, a running mantle waits, and the PID gives no correction. A hand
  whose transform is not finite never reaches the skeleton: `GXDKArmsModifier3D` skips that side.
- **Reason:** the hands, the player, the held body and every arm bone turned NaN and did not come
  back with `time_scale` 1; each frame then logged errors (`Condition "!v.is_finite()" is true`,
  `The vectors must not be zero`…).
- **Origin:** fork issue [#114](https://github.com/lone101/godot-xr-development-kit-advance/issues/114),
  2026-12-28.
- **Checked (without a headset):** `tests/test_time_stopped.tscn`, in `IK_ARMS` and `FULL_BODY`
  with the desktop simulator: holding a box, climbing a handhold and mid-mantle with time stopped,
  the PID and the force functions with a delta of 0 and a hand with a transform that is not finite.
  It passes with GodotPhysics3D (the bench's) and with Jolt, and fails on `1.0.0-RC16-advance.8`.
- **Not covered:** with **GodotPhysics3D**, Godot 4.8 itself turns a rigid body that is moving NaN
  when `time_scale` is 0, without the kit (measured: 292 of 800 tumbling boxes); with **Jolt**, 0
  of 800. The kit expects Jolt (P13).
- **State in this repository:** applied (2026-12-28).
- **Upstream:** not sent (KIT-20).

## P65 · `GXDKStaging.is_loading()`: whether a stage switch is under way

- **File:** `staging/gxdk_staging.gd`, a new public function next to `is_passthrough_active()`.
- **Change:** `is_loading()` returns the private `_is_loading`, `true` from `load_scene()` until the
  new stage has faded in. Nothing else changes.
- **Reason:** a game that pauses the tree (its pause menu, `GXDKFocusPause`) has to wait for the
  end of the switch: the fades are tweens of the staging, so pausing during one leaves the view
  black over the menu. No signal says when the last fade ends outside the stage itself
  (`scene_visible()`).
- **Origin:** fork issue [#116](https://github.com/lone101/godot-xr-development-kit-advance/issues/116),
  2026-12-29.
- **Checked (without a headset):** `tests/test_staging_loading_screen.tscn`: false with the stage
  visible, true with the old one fading out and with the new one fading in.
- **State in this repository:** applied (2026-12-29).
- **Upstream:** not sent (KIT-20).

## P66 · `GXDKPickup` keeps the hand on its grab point while held

- **File:** `player/interaction_functions/gxdk_pickup.gd` (`pickup_object()`, `drop_held_object()`,
  `_physics_process()`, `_process_locomotion()`, `_handle_picked_up_dynamic()`, new
  `_get_held_offset()`); a comment in `components/handles/gxdk_handle.gd` (`_fit_hand()`).
- **Change:** with a `GXDKCollisionHand`, `pickup_object()` measures the grab offset from the
  collision hand the pickup hangs from, and no longer from the controller (`target`). The held object
  then follows the controller with the hand on its grab point. So the object does not jump to its new
  place in one physics step: its target goes from where the object was when grabbed to where the
  controller puts it in 0.1 s (`_grab_settle`, an interpolation in equal steps, a sixth per step at
  60 Hz). The two-hand code uses the same eased offsets, and `get_grab_offset()` still returns the
  final one. Without a collision hand nothing changes.
- **Reason:** the physical hand is seldom on the controller (least of all when it touches what it
  grabs). That gap stayed in `_grab_offset` until the release, so the hand was held away from its grab
  point the whole time, or with the fingers into the object. Measured in a game with the desktop
  simulator: about 2.7 mm on most objects, 13.3 mm on a large box.
- **Origin:** fork issue [#117](https://github.com/lone101/godot-xr-development-kit-advance/issues/117),
  2027-01-02.
- **Checked (without a headset):** `tests/test_grab_offset.tscn`. Gaps of 0, 5, 15 and 30 mm and
  15 mm turned 10°, with the physical hand pushed away from a controller on the point and with the
  hand on the point and the controller held back; two hands and a `StaticBody3D`. With the fix the
  pickup is at 0.00-0.01 mm and 0.00° from its point in every case. The largest per-step movement
  of the object is 5.94 mm and 1.17° out of the 34.14 mm and 6.99° it has to travel; with the
  controller held back 10° it is 5.49 mm and 2.71° out of 28.68 mm and 16.23°. On
  `1.0.0-RC18-advance.8` the test fails: the hand stays the gap from its point (5.00, 15.00,
  30.00 mm; 17.91 mm and 10° for the turned one), and the object jumps 33.68 mm and 7.00° in one step.
  The whole headless bench passes.
- **Changed behaviour:** a grab point a few centimetres from the hand, which upstream pulls onto
  the hand in one physics step, now glides there in 0.1 s.
- **State in this repository:** applied (2027-01-02).
- **Upstream:** not sent (KIT-20).

## Re-saved by Godot 4.8 (KIT-43)

Since `1.0.0-RC7-advance.8` the kit's scenes and resources are in the format the Godot 4.8 editor
writes, so a game on 4.8 that opens them does not change them: `unique_id` in every node,
`load_steps` gone, properties equal to their default dropped, default values that 4.8 writes
(`finger_profile = null`, `pauses_for_others = false` where `_init()` sets it, `null` shader
parameters, `anchors_preset`), sub-resources reordered, and the values that `@tool` hand
attachments derive in the editor (`bone_name`, `position_offset` and the transform at the hand's
rest pose: the same on every save) in the showroom. The `.import` files carry the keys 4.8 adds
(`compress/high_quality_mode`, `mipmaps/preserve_alpha_test_coverage`,
`mipmaps/alpha_test_threshold`, `mesh_library/create_categories_from_hierarchy`) with their
defaults, and keep their ETC2/ASTC lines. What changed on each save (the logo's turn, the
sub-viewport's update mode, the inventory view's style) no longer reaches the file (P37, P38 and
`GXDKInventoryViewUI`'s own `_notification()`). The binary resources (`.shape`, `.material`) stay
as upstream saved them.
