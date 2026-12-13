# Hands and interaction

> **When to read:** you touch hands, fingers, grabbing, snapping or the pointer.
> **Sources:** `hands/gxdk_collision_hand.gd` (1,037 lines), `hands/gxdk_hand_modifier3d.gd`,
> `player/interaction_functions/gxdk_pickup.gd` (1,116 lines), `components/decorators/`.

## `GXDKCollisionHand` (`RigidBody3D`)

It is the central piece. Every physics step it computes a **target** and moves towards it with
forces (`GXDK.apply_force_to_target` / `apply_torque_to_target`), so it collides with the world
instead of going through it.

- **Tracking:** it reads the hand tracker (`XRHandTracker`) or the controller pose. It needs no
  `XRController3D` in the tree; without hand data it uses `fallback_pose_actions` (`palm_pose`,
  `grip`) with `fallback_offset_*`.
- **Target:** `get_tracked_transform()` gives the tracker pose. `add_target_override(target,
  priority, offset, finger_poses, open_finger_poses)` / `remove_target_override(target)` replace
  it (grabbing uses it to take the hand to a point). The override's finger poses are optional
  (patch [P8](../changes/core-patches.md#p8--gxdkcollisionhand-finger-poses-in-the-overrides)):
  the highest-priority override that has them wins and, if none, the hand's own `finger_poses`;
  re-adding the override of a `target` without poses keeps the ones it had, unless the last
  argument `p_keep_finger_poses` is false (then they are cleared).
  `get_current_finger_poses()` / `get_current_open_finger_poses()` return the applied ones.
  `tween_hand_from_location()` smooths the jump.
- **Modes** (`mode`): `DISABLED` (something else moves it), `TELEPORT` (jumps to the target),
  `COLLIDE` (collides according to its mask). With `teleport_distance` it teleports if it gets
  too far and, with `drop_on_teleport`, drops what it holds.
- **Mesh and fingers:** it loads a humanoid glTF hand (`hands/gltf/Left|RightHandHumanoid.gltf`)
  or `alternative_hand_scene`. `GXDKHandModifier3D` applies finger tracking or, without it, curls
  the index finger with `trigger` (`trigger_curl`) and the last three with `grip` (`grip_curl`).
  **The thumb never moves with controllers.** `keep_bone_length` keeps the hand's size.
  `finger_poses` and `open_finger_poses` (`GXDKFingerPoses`) set the hand's own poses, which an
  override with poses replaces while it is active.
- **Collision:** palm (`gxdk_hand_palm.shape`) and phalanges (`gxdk_hand_digit.shape`) placed on
  the skeleton.
- **Bone tables:** since patch
  [P44](../changes/core-patches.md#p44--hand-bone-tables-gxdkfingerposesmodifier3d-gxdkhandmodifier3d-gxdkcollisionhand),
  `GXDKHandModifier3D`, `GXDKFingerPosesModifier3D` and the hand's skeleton update find each
  bone's role, joint and collision shape in tables built when the skeleton changes (a new
  skeleton, or `Skeleton3D.get_version()` after a bone is added or renamed, or a hand mesh swap),
  not by name every frame; `get_bone_transform()` uses the cached skeleton and a name table
  (KIT-48). A script that renames a hand's bones at runtime keeps working.
- **Input:** signals `button_pressed`, `button_released`, `input_float_changed`,
  `input_vector2_changed`; `get_input(action)`, `trigger_haptic_pulse()`. Since patch
  [P25](../changes/core-patches.md#p25--gxdkcollisionhand-virtual-inputs-and-an-aim-ray),
  `set_virtual_input(action, value)` adds inputs from code (a hand tracking pinch or pose), combined
  with the controller's, and `aim_transform` holds an aim ray that `GXDKPointer` and `GXDKTeleport`
  follow instead of their bone ([tracked hands](../features/tracked-hands.md)).
- **Look:** `show_hand_mesh`, `enable_ghost_hand`, `material_override`, `alternative_hand_scene`.
  Since patch [P36](../changes/core-patches.md#p36--gxdkcollisionhand-a-hand-drawn-by-another-node),
  `set_visuals_hidden_by(node, hidden)` hides the hand's mesh and ghost hand while another node
  draws the hand (the player avatar's arms or body), without writing those properties:
  `are_visuals_hidden()`, `is_visuals_hidden_by(node)`
  ([one representation](../body/player-body.md#one-representation-kit-41)).

## Grabbing: `GXDKPickup`

It goes as a child of the hand. It looks for bodies in `collision_mask` within
`detection_radius` and listens to `grab_action` (`grip`, with optional `grab_toggle`).

```mermaid
flowchart LR
    D[Detects a nearby body] --> G{Valid GXDKGrabPoint<br/>for this hand?}
    G -- yes --> T["Hand pose = grab_point.get_hand_transform()"]
    G -- no --> S[Pose on the surface it touches]
    T --> O[add_target_override on the hand,<br/>with the point's finger_poses]
    S --> O
    O --> K{Body type}
    K -- RigidBody3D --> R[Forces and torque towards the hand;<br/>two-handed, pivot_on_primary]
    K -- StaticBody3D / frozen /<br/>grab_as_static_body --> E[The player moves:<br/>climbing, leaning]
    K -- with _xr_custom_pickup_handler --> C[The object decides every frame]
```

- Signals `picked_up(by, what)` and `dropped(by, what)`. It also calls, if they exist, the
  object's `picked_up()`/`dropped()` and `_xr_custom_pickup_handler(pickup, delta,
  controller_target, global_target)`: if it returns `true`, GXDK does not apply its static body
  logic; if it returns `false`, GXDK does (patch
  [P15](../changes/core-patches.md#p15--gxdkpickup-honours-the-custom-handlers-result), also
  with a locomotion handler). It is the hook for knobs, doors and levers: `GXDKHandle` uses it
  ([handles and joints](../features/handles-and-joints.md)).
- Useful statics: `GXDKPickup.get_pickup(hand)`, `picked_up_by(body)`, `picked_up_count(body)`.
- Grabbing adds hand↔object collision exceptions (see [physics](physics-and-utilities.md)).
- **Careful:** GXDK finds the `GXDKPickup` by walking the hand's children as `Node3D`. A child that
  is not a `Node3D` (`AnimationPlayer`, `Timer`…) stops the search.

## Decorators

- `GXDKGrabPoint`: where and how the object is grabbed (`left_hand`, `right_hand`, `exclusive`,
  `highlight_mode`, `finger_poses`). `get_hand_transform(hand_position)` is the extension point
  (the extension's `GXDKShapeGrabPoint` overrides it). A generic point at the object's centre
  leaves the palm inside: use it only if it is designed per hand. The "GXDK Grab Pose" dock
  creates and tunes them ([grab pose tool](../features/grab-pose-tool.md)). It warns if its
  `RigidBody3D` has `can_sleep` off (P14).
- `GXDKRigidBodyBehaviour` (child of a `RigidBody3D`): `pivot_on_primary`, `grab_as_static_body`.

## Snap

`GXDKSnapPoint` (marker on the object) + `GXDKSnapZone` (receiver with `radius`, filters by body
group and snap point group, magnet effect). The zone calls `captured(zone)`/`released(zone)` on the
body if they exist and offers `get_captured_node()`. The snap point group filters and the
callbacks come from GodotVR (`99652f8`, `825288d`, `ea4030c`), merged on 2026-11-28.

## Pointer and UI

`GXDKPointer` (on `GXDKHandAttachment`): ray with a laser and a target dot for 2D UI in 3D
(`GXDKUI2Din3D` + `GXDKUI2Din3DArea`) or 3D objects. See
[features/ui-and-pointer.md](../features/ui-and-pointer.md).

## Known limits (from upstream)

- With controllers, only the index and three fingers; the thumb does not move and there is no
  capacitive sensing.
- When grabbing with the grip button, the index finger stays straight.
- Without a grab point the palm ends about 4 mm inside the object.
- A grabbed `PhysicalBone3D` follows the position and, since patch
  [P7](../changes/core-patches.md#p7--gxdkpickup-turning-a-physicalbone3d), also the orientation
  (it used to be a TODO in `gxdk_pickup.gd`).
- Since patch [P8](../changes/core-patches.md#p8--gxdkcollisionhand-finger-poses-in-the-overrides)
  the grab point's `finger_poses` go in the target override (before, grabbing overwrote the hand's
  `finger_poses` and set them to `null` on release).

The body extension solves the first three (see [body/fingers-and-grab.md](../body/fingers-and-grab.md)),
and the grab pose tool solves the fourth for each object.
