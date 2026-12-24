# `GXDKAvatarCollisionHand`

> **When to read:** you touch the physical hand, make a custom grab or the palm comes out turned.
> **Sources:** `body/gxdk_avatar_collision_hand.gd` (706 lines), `extends GXDKCollisionHand`.

It is a complete `GXDKCollisionHand` (physics, grabbing, pointer, signals) that can give up its
look to an avatar.

## Look

All three hide the GXDK mesh and ghost hand through
`GXDKCollisionHand.set_visuals_hidden_by(hand, true)` (patch
[P36](../changes/core-patches.md#p36--gxdkcollisionhand-a-hand-drawn-by-another-node)): the
exported `show_hand_mesh` and `enable_ghost_hand` are never written, so what the game sets there
is kept and the hand shows again only when nothing hides it.

- `external_representation`: another model draws this hand. `GXDKPlayerAvatar` sets it in game
  with arms or a body ([one representation](player-body.md#one-representation-kit-41)); it also
  lets the hand take the avatar's shapes. Emits `representation_changed(external)`.
- `preview_external(hide_mesh)` / `is_preview_external()`: the same without touching
  `external_representation`, for editor tools (nothing is saved in the scene). The avatar no
  longer needs it: it hides its hands itself, in the editor and in game.
- `hand_covered`: a piece wraps the hand. The GXDK mesh is hidden, or the avatar shrinks it
  (`GXDKArmsModifier3D.covered_hand_scale`).

## Palm frames

All of them use the same anatomical frame: origin at the palm's centre, Y towards the fingers and
X towards the index (`palm_frame(wrist, middle, index, little)`). That way two different hand
skeletons match.

| Method | Returns |
|---|---|
| `get_palm_frame()` | Palm of the GXDK hand in the hand's space, with the controller mode offset. |
| `get_live_palm_frame()` | The same, taken from the `XRHandTracker` joints; null without data. With hand tracking, the axes do not match the rest pose (about 90° of wrist turn on the Quest). |
| `palm_frame_from_scene(scene, side)` / `palm_frame_from_skeleton(skel, relative_to, side)` | For hands that are not `GXDKAvatarCollisionHand`. |

## The hand's target

- `get_tracked_transform()` (overridden): controller pose **plus the forearm offset** (if its
  `GXDKForearmCollision` hit something). GXDK uses it as the target every physics step.
- `get_raw_tracked_transform()`: the controller's, without offset. **Whoever moves a grabbed piece
  must read this one (or the controller's), not that of the attached hand.**
- `has_external_target()`: a GXDK grab is placing the hand.
- `is_holding()`: it holds something (`GXDKPickup`) or is attached.

## The hand the Quest derives from the controller

With `hand_tracking_controller_data_source`, the Quest gives an `XRHandTracker` **also with the
controllers in hand**, with a fixed pose that does not react to touch. GXDK took it for hand
tracking and the palm did not match the controller mode one. `is_controller_hand()` detects it and
the overrides of `get_is_hand_tracking()`, `get_hand_tracker()`, `get_pose()` and
`get_tracked_transform()` ignore it: you play as with controllers. In the grab tests it went from
11 failures (palm offset) to none.

## Avatar collision shapes

`set_avatar_shapes(palm, palm_size, phalanges)` replaces GXDK's generic phalanges with capsules on
the avatar's fingers and a box on its palm (`GXDKArmsModifier3D` calls it every frame). **The
GXDK palm is kept as a core**: without it, a hand at more than about 10 m/s went through
single-sided meshes. `clear_avatar_shapes()` undoes it.

A shape is only moved when it moves more than `SHAPE_MOVE_THRESHOLD` (0.5 mm) or turns more than
`SHAPE_TURN_THRESHOLD` (0.5°) from where it is (fork issue #85,
[KIT-49](../changes/decisions.md)): each transform written rebuilds the body's compound shape in
the physics server, even with the same value, and most frames the fingers barely move. A shape is
therefore never further than that from the avatar's finger; its size already had its own
thresholds (1 mm, and 0.5 mm of radius). The shapes come from points with the static
`shapes_from_points()` (moved here from `GXDKArmsModifier3D` in #85) and `finger_points()`, or
with `phalanges_into()`, which writes the same phalanges into an array the arms reuse every frame.

## Surface grab and attachments

- `palm_clearance` (1.5 cm): when grabbing without a grab point, separates the palm from the
  surface (GXDK left it about 4 mm inside).
- `attach_palm_to(anchor, center, normal, axis, clearance)` / `detach_palm(anchor)`: leaves the
  palm on a handle, knob or pull (target override) and the hand follows `anchor` if the piece
  moves. `axis` is the bar the index runs along; zero on a knob.
- `get_palm_pose_on(center, normal, axis, clearance)`: the global pose it would use.
- `palm_scale` (1): the avatar's hand scale (`GXDKPlayerAvatar.body_hand_scale` or
  `arms_hand_scale`, set by the avatar; fork issue #70). `palm_clearance` and the `clearance` of
  `get_palm_pose_on()` (so of `attach_palm_to()`, `GXDKShapeGrabPoint` and `GXDKHandle`) are
  multiplied by it.
- `attach_pickup_palm(pickup, body, clearance)` (static): for bodies with
  `_xr_custom_pickup_handler` whose `GXDKGrabPoint` has no per-hand rotation.
  `nearest_face_normal(body, point)` gives the closest face.

## Fingers and input

- `controller_fingers` (true): puts a `GXDKControllerFingersModifier3D` on the skeleton of its
  GXDK hand (`get_controller_fingers_modifier()`).
- `get_hand_skeleton()`: the GXDK hand's skeleton, hidden but alive, the avatar copies from.
- `get_finger_curl()`: trigger (x) and grip (y), from 0 to 1.

## Rigid pieces

`forearm_guide` (Callable → `Transform3D` or null) and `forearm_thickness` (< 1 narrows the
forearm): see [arm-attachments.md](arm-attachments.md).
