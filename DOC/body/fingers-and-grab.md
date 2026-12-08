# Avatar fingers and grab

> **When to read:** the fingers or the grab do not look natural, or you make a new grabbable.
> **Sources:** `body/gxdk_arms_modifier3d.gd` (step 3), `gxdk_controller_fingers_modifier3d.gd`
> (303 lines), `gxdk_shape_grab_point.gd` (167), `body/poses/*.tres`. Decision: KIT-12.

## 1 · The avatar's fingers copy the GXDK ones

`GXDKArmsModifier3D.copy_gxdk_fingers` (true): each phalanx of the avatar turns the minimum needed
to point, **relative to the avatar's palm**, where the GXDK one points relative to its own. It
works with any skeleton and inherits:

- hand tracking;
- trigger and grip with controllers;
- the `finger_poses` of a `GXDKGrabPoint`.

Without hand tracking, it adds a cascading rest curl towards the little finger and removes it when
closing. If the hand is not a `GXDKAvatarCollisionHand`, or with `copy_gxdk_fingers = false`, it
closes the fingers itself with the trigger (index) and the grip (the other three and some thumb).
If the model lacks fingers (a mitten), the knuckles are filled in.

Copying local rotations was discarded, because they depend on each skeleton's axes.

## 2 · Fingers with controllers: `GXDKControllerFingersModifier3D` (KIT-12)

With controllers, GXDK only curls the index with the trigger and three fingers with the grip; the
thumb never moves and, when grabbing with the grip, the index stays pointing.
`GXDKAvatarCollisionHand` puts this modifier on the ghost skeleton of its GXDK hand, **after** the
GXDK ones. That skeleton is copied to the GXDK hand and to the avatar, so the fingers are the same
in `GXDK_HANDS`, `IK_ARMS` and `FULL_BODY`, and **with or without a controller model** in the
hand: the modifier does not look at it.

### One closure per finger

Each finger has a **closure** from 0 to 1 that goes through three `GXDKFingerPoses`:

| Closure | Pose |
|---|---|
| 0 | `relaxed_pose` (`gxdk_fingers_relaxed.tres`): relaxed hand. |
| 0.5 (`ON_CONTROLLER`) | `controller_pose` (`gxdk_fingers_on_controller.tres`): fingers on the controller. |
| 1 | `closed_pose` (`gxdk_fingers_closed.tres`): trigger and grip fully pressed. |

With something held, all the fingers also go to `grab_pose` (`gxdk_fingers_grab.tres`), with the
same smoothing. If the hand carries finger poses (`GXDKCollisionHand.get_current_finger_poses()`:
the grabbed point's, any target override's or the hand's own, patch
[P8](../changes/core-patches.md#p8--gxdkcollisionhand-finger-poses-in-the-overrides)), those rule
and the modifier does not touch the bones. That way whatever sets poses in an override (a handle,
the grab pose tool) does not need to know anything about this modifier.

Closure of each finger with the defaults (`trigger` and `grip` already passed through their
curves):

| Finger | Closure | Examples |
|---|---|---|
| Thumb | `thumb_closure` × max(touch, 0.5 × proximity, 0.5 × `grip`) | Loose 0 · near 0.25 · touching 0.5 (half) · full grip without touching 0.25 · touching with grip 0.5. **It never goes above `thumb_closure`.** |
| Index | 0.5 × max(touch, `trigger_curl`, 0.5 × proximity, `trigger`) + 0.5 × `trigger` | Loose 0 · near 0.25 · touching 0.5 · trigger at 0.25 / 0.5 / 1 → 0.625 / 0.75 / 1. |
| Middle, ring, little | `grip` | Proportional to the grip: 0.25 → 0.25 (on the way to `controller_pose`), 1 → closed. |

- **No trigger touch** (the controller does not have it or the action is not in the action map):
  as long as no `trigger_touch` ever arrives, the index goes towards the trigger with the grip
  (`grip_index_fallback` = 0.7 → closure 0.35 with the full grip). As soon as a touch arrives, it
  is trusted and the index may stay pointing while grabbing.
- **Smoothing:** each closure approaches the requested one with `1 − e^(−speed·dt)`. `blend_speed`
  (18/s) for index, middle, ring, little and `grab_pose`; `thumb_blend_speed` (10/s) for the thumb,
  whose signals are yes-or-no. 0 = no smoothing.
- **Curves:** `trigger_curve` and `grip_curve` (`Curve`, X input and Y output, 0..1) change the
  response; without a curve, linear.
- `get_finger_closure(finger)`, `get_target_closure(finger)` and `get_held_weight()` return the
  values (for debugging or for another modifier); `compute_closures(trigger, grip, trigger_on,
  thumb_on)` is the formula alone.
- With real hand tracking it does nothing.

| Property | Default | Use |
|---|---|---|
| `thumb_closure` | 0.5 | Thumb closure when touching (0.5 = `controller_pose`; more, towards `closed_pose`). |
| `thumb_proximity_weight` | 0.5 | Fraction with the thumb only near. |
| `thumb_grip_weight` | 0.5 | Fraction with the full grip and the thumb not touching. |
| `trigger_proximity_weight` | 0.5 | Fraction of the index's way to the trigger when only near. |
| `grip_index_fallback` | 0.7 | Index towards the trigger with the grip, without trigger touch. |
| `blend_speed` · `thumb_blend_speed` | 18 · 10 | Smoothing speed (1/s). |
| `trigger_curve` · `grip_curve` | none | Trigger and grip response. |

### Input actions

An action that is not in the action map is 0, so all of them are optional.

| Property | Default | Type | OpenXR paths (Godot 4.7) |
|---|---|---|---|
| `trigger_action` | `trigger` | float | `/input/trigger/value` |
| `grip_action` | `grip` | float | `/input/squeeze/value` |
| `trigger_touch_action` | `trigger_touch` | bool | `/input/trigger/touch` |
| `trigger_proximity_action` | `trigger_proximity` | bool | `/input/trigger/proximity_fb` (Touch with `XR_FB_touch_controller_proximity`), `/input/trigger/proximity` (`meta/touch_plus_controller`) |
| `trigger_curl_action` | `trigger_curl` | float | `/input/trigger_curl/value` (Touch Plus and Touch Pro): the index bent over the trigger without pressing it |
| `thumb_touch_actions` | `thumb_touch`, `thumbrest_touch`, `primary_touch`, `ax_touch`, `by_touch` | bool | `/input/thumbstick/touch`, `/input/x/touch`, `/input/y/touch`, `/input/a/touch`, `/input/b/touch`, `/input/thumbrest/touch`. One is enough. |
| `thumb_proximity_action` | `thumb_proximity` | bool | `/input/thumb_fb/proximity_fb` (Touch with the FB extension), `/input/thumb_resting_surfaces/proximity` (`meta/touch_plus_controller`) |

- **Godot's default** action map already has `trigger_touch`, `primary_touch`, `ax_touch` and
  `by_touch`: with it the index and the thumb work when touching.
- An action map can also join all thumb touches (stick, X/Y/A/B and thumb rest) into a single
  `thumb_touch` action, only in the Touch profile; that works too.
- `trigger_proximity`, `thumb_proximity`, `thumbrest_touch` and `trigger_curl` have to be added to
  the action map if wanted: with proximity, the thumb and the index close a quarter when getting
  near, before touching. Godot 4.7 has those paths in the `meta/touch_plus_controller` profile
  (the Quest 3's) and, with the `XR_FB_touch_controller_proximity` extension, in
  `oculus/touch_controller` (checked in the strings of the 4.7.2 executable, not in the editor).
- The thumb angles were found with forward kinematics. In GXDK, `thumb_spread` (X) brings the thumb towards the
  palm and `thumb_metacarpal_curl` (Z) crosses it.
- **Pending validation on the Quest:** that the proximity and `trigger_curl` paths arrive with
  Meta's runtime, and how the weights and speeds look with a real hand (the
  [test bench](../testing/test-bench.md) only tests it with the simulator).

### A controller model in the hand

If the game shows a controller model (for example with `OpenXRRenderModelManager` or a mesh on an
`XRController3D` with `pose = grip`), nothing else is needed: the fingers are the same. The model
must **not have collision** in the hands' mask, or `fingers_touch` (§3) would stop the avatar's
fingers on it. `controller_pose` is designed for a Quest controller in hand; with the model hidden,
the hand keeps the same posture, as if it held it.

## 3 · Fingers stop when touching

`GXDKArmsModifier3D.fingers_touch` (true): each finger closes **only until it touches** what
collides with the hand (its `collision_mask`). It casts rays along the palm side of each phalanx,
offset by `contact_offset` (0.6 radii), and looks for the closing fraction in `contact_steps` (6)
steps. It repeats every `contact_refresh` (3) frames; it costs up to about 40 rays per touching
finger.

Pushing the fingers with collision shapes was discarded: with Jolt they separate late and jitter.

Contact with a wall with the palm flat:
- if the finger's axis crosses the wall (points at it), the finger stays as it was;
- if it only grazes it with the palm side, it stays stretched on it.

## 4 · Grab by the object's shape: `GXDKShapeGrabPoint`

`extends GXDKGrabPoint`. A plain `GXDKGrabPoint` always puts the palm with the same rotation. This
one **computes the pose for each hand that arrives**, on a simple shape centred on the node:

| Property | Use |
|---|---|
| `grab_shape` | `BOX`, `CYLINDER` (on its Y) or `SPHERE`. |
| `size` | Box: width, height, depth. Cylinder: diameter (x) and height (y). Sphere: diameter (x). |
| `faces` | Faces it can be grabbed by (+X…−Z). On the cylinder, ±Y are the caps. |
| `clearance` | Palm centre to the surface (1.5 cm). |
| `edge_margin` | Minimum distance from the palm to the edges (3 cm). |
| `finger_sink` | For soft objects (plush toys, towels): the collision box is bigger than what is seen. |

It puts the palm on the closest face, with the index along the long side (the fingers wrap the
narrow one) and the rotation the hand came with. GXDK takes the hand there (target override) and
the object stays stuck in that pose, also two-handed. Without a `GXDKAvatarCollisionHand` it
behaves like a plain `GXDKGrabPoint`. The body's `CollisionShape3D`, which must match, gives the
shape's gizmo.

Rules for grabbables:
- **Do not put a generic `GXDKGrabPoint` at the object's centre**: the palm ends up inside.
- Without a point, GXDK grabs by the surface and `GXDKAvatarCollisionHand` separates the palm by
  `palm_clearance`.
- Use a plain `GXDKGrabPoint` only if it is designed per hand or carries `finger_poses` (the
  [grab pose tool](../features/grab-pose-tool.md) makes them).
- Boxes under 3.5 cm (notebooks, lids) are grabbed by the edge.

## 5 · Handles, knobs and pulls

For pieces that do not move like rigid bodies (doors, drawers, levers):

1. The body (`StaticBody3D`) implements `_xr_custom_pickup_handler()` and returns `true`.
2. When grabbed, `hand.attach_palm_to(anchor, center, normal, axis, clearance)`, or
   `GXDKAvatarCollisionHand.attach_pickup_palm(pickup, self)`.
3. The piece moves by reading **the controller** (`get_raw_tracked_transform()`), not the attached
   hand.
4. When released, `detach_palm(anchor)`.

In the kit, the pattern is already a component: `GXDKHandle` with `palm_normal` calls `attach_palm_to()` if the hand is the avatar's,
and `GXDKHandleJoint` moves the piece ([handles and joints](../features/handles-and-joints.md)).

## 6 · A profile per hand model: `GXDKHandProfile`

By default every model closes its fingers with the kit's four poses (`body/poses/`) and only copies
the GXDK hand's phalanx directions, so how each phalanx is turned about itself is left as the model
has it: on some models the thumb ends up twisted or its pad facing away. A `GXDKHandProfile`
(fork issue #67, KIT-36) gives one model its own poses and roll:

- `relaxed_pose`, `controller_pose`, `closed_pose`, `grab_pose` (`GXDKFingerPoses`; empty = the
  kit's, `get_pose_or_default()`), the poses `GXDKControllerFingersModifier3D` blends;
- `thumb_roll`, `index_roll`, `middle_roll`, `ring_roll`, `little_roll` (`Vector3`, radians, one per
  phalanx from the base, right hand; `get_roll(finger, side)` mirrors it on the left).
  `GXDKArmsModifier3D.hand_profile` turns each copied phalanx by it right after aiming it, before
  the next one is aimed: the finger points the same way, only its pad turns.

Where it goes: `GXDKPlayerAvatar.arms_hand_profile` (`IK_ARMS`) and `body_hand_profile`
(`FULL_BODY`) — the avatar passes the one of its mode to its hands' modifiers and to the arms; in
`GXDK_HANDS` nothing changes. On a hand without an avatar, `GXDKAvatarCollisionHand.finger_profile`
(the avatar's, set in `model_profile`, wins). Without a profile everything behaves as before.

It is made with the editor's **"GXDK Finger Poses"** dock, which shows the controller states on the
model with this same code ([user manual](../features/finger-pose-manual.md)). For tools and tests,
`GXDKControllerFingersModifier3D.pose_fingers()` / `use_profile()` and
`GXDKArmsModifier3D.copy_fingers()`, `get_finger_chain()`, `get_palmar_direction()`,
`get_hand_shapes()` and `shapes_from_points()` pose and measure a hand outside the frame's pass.
