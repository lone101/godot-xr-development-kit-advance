# Avatar fingers and grab

> **When to read:** the fingers or the grab do not look natural, or you make a new grabbable.
> **Sources:** `body/gxdk_arms_modifier3d.gd` (step 3), `body/gxdk_finger_copy.gd`,
> `gxdk_controller_fingers_modifier3d.gd`, `gxdk_hand_profile.gd`, `gxdk_shape_grab_point.gd`,
> `body/poses/*.tres`. Decisions: KIT-12, KIT-36, KIT-37.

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

Copying local rotations was discarded, because they depend on each skeleton's axes. A
`GXDKHandProfile` can instead copy a finger **from its rest** (the same turn from rest as the GXDK
one, measured against each palm, see [section 6](#6--a-profile-per-hand-model-gxdkhandprofile)),
which does not depend on the axes either. The copy lives in `GXDKFingerCopy`
(`body/gxdk_finger_copy.gd`, static functions the arms modifier calls).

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

The values of the five poses are read once into a table (fork issue #85,
[KIT-49](../changes/decisions.md)) and again when a pose is assigned (`use_profile()` included) or
emits `changed`. **A pose whose properties are edited while playing** (from code or the remote
inspector) is seen after `emit_changed()` on it or after assigning it again; `pose_fingers()`
always reads the poses afresh. The closures live in fixed arrays, and `compute_closures()` still
returns a dictionary.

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
  whose signals are yes-or-no. 0 = no smoothing. `dt` is the engine's delta
  (`_process_modification_with_delta()`, capped at 0.1 s; the wall clock before fork issue #81),
  so it follows `Engine.time_scale`; the first pose, and the first after hand tracking, jumps to
  the target.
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

| Property | Default | Type | OpenXR paths (Godot 4.8) |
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
  near, before touching. Godot 4.8 has those paths in the `meta/touch_plus_controller` profile
  (the Quest 3's) and, with the `XR_FB_touch_controller_proximity` extension, in
  `oculus/touch_controller` (checked in the strings of the 4.7.2 and 4.8 executables, not in the editor).
- The thumb angles were found with forward kinematics. In GXDK, `thumb_spread` (X) brings the thumb towards the
  palm and `thumb_metacarpal_curl` (Z) crosses it. `thumb_metacarpal_twist` (patch P35, default 0)
  turns the metacarpal about its own axis; positive turns the pad towards the fingers (the twist
  part of opposition: +20° brings the thumb tip of the kit's controller pose from 30 to 17 mm off
  the index's base).
- **Thumb up** (optional): with a `thumb_up_pose` (from a profile, section 6), once the controller's
  thumb proximity sensor has given a signal, the thumb goes to that pose with weight `grip` × (1 −
  any thumb touch or proximity): a thumbs up with the grip pressed and the thumb lifted. Without a
  proximity sensor, or without the pose, the thumb rests on the controller's side as before.
  `compute_closures()` returns that weight as `"thumb_up"`.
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
finger, each an allocation-free `intersect_ray_into()` (KIT-47). `contact_cost_us` gives the last
refresh's microseconds per side: in `test_finger_grab` (PC, headless, 768 refreshes a run, five
runs) 85-102 µs on average and 47-58 µs median, against 114-158 and 63-78 µs with
`intersect_ray()` (2026-12-13; the PC's load moves the averages, interleaved runs gave 15-20 %).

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
(fork issues #67 and #68, KIT-36, KIT-37) gives one model its own poses, roll and copy:

- `relaxed_pose`, `controller_pose`, `closed_pose`, `grab_pose` (`GXDKFingerPoses`; empty = the
  kit's, `get_pose_or_default()`), the poses `GXDKControllerFingersModifier3D` blends;
- `thumb_up_pose` (optional): the thumb lifted with the grip pressed and the thumb away from the
  controller ([section 2](#one-closure-per-finger)). Empty = no thumb up; `use_profile()` never puts
  the kit's (`gxdk_fingers_thumb_up.tres`, the dock's starting point) in its place;
- `thumb_roll`, `index_roll`, `middle_roll`, `ring_roll`, `little_roll` (`Vector3`, radians, one per
  phalanx from the base, right hand; `get_roll(finger, side)` mirrors it on the left).
  `GXDKArmsModifier3D.hand_profile` turns each copied phalanx by it right after aiming it, before
  the next one is aimed: the finger points the same way, only its pad turns;
- `thumb_rest_relative`, `fingers_rest_relative` (0..1, default 0; `get_rest_relative(finger)`):
  how much the thumb, and the other four fingers, are copied **from their rest** instead of by
  direction (below);
- `state_poses` (fork issue #105; `Dictionary[String, GXDKFingerPoses]`, empty by default): the
  fingers set apart in one controller state, keyed by `STATE_NAMES` (`trigger_touch`,
  `trigger_pressed`, `grip_touch`, `grip_pressed`, `thumb_buttons`, `thumb_up`). In each state the
  fingers it does not move take the pose their closure is at (with the thumb up, the index is
  `relaxed_pose`'s); a state pose's **enabled** fingers replace them in that state only (the
  fingers the state moves are not read from it, and `thumb_up` needs a `thumb_up_pose`).
  `get_state_pose()`, `has_state_finger()`. `GXDKControllerFingersModifier3D.state_poses`
  (`use_profile()` sets it) blends them in after the closure poses and the thumb up and before
  the grab, with a weight from the controller's inputs smoothed as the closures: 1 in that state,
  0 at rest and in the other states, linear in between (`STATES`, `FINGER_INPUTS`,
  `INPUT_REACH`), so there are no jumps; the values are read once (KIT-49) and nothing is
  allocated per frame. `get_finger_values(finger, closures, held)` gives a finger's blended values.
  The dock edits them: a finger edited in a final pose that is not its own is set apart there
  ([manual](../features/finger-pose-manual.md#the-fingers-of-another-pose)).

The poses' **thumb twist** (`GXDKFingerPoses.thumb_metacarpal_twist`, patch P35) reaches the avatar
both ways: copied by direction it is added to the metacarpal's roll (a direction does not carry
it); copied from rest it comes inside the GXDK thumb's turn. The roll is the same in every pose;
the twist changes with the pose, as the thumb opposes the fingers when it closes.

### The hooked thumb: copy from rest

Copied by direction, a thumb whose rest is far from the GXDK one must turn a lot to point the same
way, drags the skin of its base and folds into a hook. Copied from its rest, each phalanx turns from
its own rest as the GXDK one turns from its rest, relative to each palm; the GXDK turn is carried
through the turn from the GXDK phalanx's rest direction to the avatar's, so a twist about itself
stays a twist about itself. The test bench's mannequin with its thumb rest turned 38° (44° from the
GXDK one; `test_finger_pose_tool`), in the kit's fist (left hand; the right one, mirrored):

| Copy | Metacarpal's turn from its rest | Its twist |
|---|---|---|
| GXDK hand | 29.1° | 10.5° |
| Avatar, by direction (`thumb_rest_relative` 0) | 71.1° | −11.4° |
| Avatar, from rest (`thumb_rest_relative` 1) | 29.1° | 10.5° |

In between, the two copies are blended (spherically) per phalanx. The cost: a thumb copied from rest
does not land exactly where the GXDK one does, because its rest is elsewhere; the poses, the roll and
the twist are then what aims it. `GXDKArmsModifier3D.get_rest_offset(skel, side, finger, gxdk)`
measures how far a finger's base rests from the GXDK one's, and the dock's proposal sets the copy
from it (thumb: from 10° to 25°; the other fingers: from 20° to 35°).

### Where it goes

`GXDKPlayerAvatar.arms_hand_profile` (`IK_ARMS`) and `body_hand_profile` (`FULL_BODY`) — the avatar
passes the one of its mode to its hands' modifiers and to the arms; in `GXDK_HANDS` nothing changes.
On a hand without an avatar, `GXDKAvatarCollisionHand.finger_profile` (the avatar's, set in
`model_profile`, wins). Without a profile, or with a blank one, everything behaves as before (the
test bench checks that a blank profile copies the fingers bit for bit as none).

It is made with the editor's **"GXDK Finger Poses"** dock, which shows the controller states on the
model with this same code ([user manual](../features/finger-pose-manual.md)). For tools and tests,
`GXDKControllerFingersModifier3D.pose_fingers()` / `use_profile()` / `get_thumb_twist()` and
`GXDKArmsModifier3D.copy_fingers()`, `get_finger_chain()`, `get_palmar_direction()`,
`get_rest_offset()` and `get_hand_shapes()`, and `GXDKAvatarCollisionHand.shapes_from_points()`
(in `GXDKArmsModifier3D` until fork issue #85), pose and measure a hand outside the frame's pass.

### The hand's skin: `GXDKHandSkin`

Optional (KIT-40, fork issue #73): `GXDKHandProfile.hand_skin` holds the skin weights of the
model's hands computed again from its finger bones, for hands that pinch between the fingers or
get thinner where they bend. `body/gxdk_hand_skin.gd`, a `Resource` saved as a file of the game.

| Member | What it does |
|---|---|
| `GXDKHandSkin.compute(model, skel, bones, blend := 0.3, how_much := 1.0)` (static) | Reads the meshes under `model` skinned to `skel` at rest (`bones`: roles from `GXDKBoneProfile`) and returns the vertices that change. Each hand vertex keeps what it had on the hand's own bones and ends on one finger (only the skin between two keeps both); along the finger, on the bone of its phalanx, shared with the next only around the joint. On the kit's GXDK hand it stays within 0.4 mm of the artist's weights in a fist. |
| `joint_blend` (0.05–0.5, 0.3), `amount` (0–1, 1) | What it was computed with. |
| `bone_names`, `surfaces` | The data: per mesh surface, the changed vertices with up to 4 bones (by name) and weights. |
| `apply(skel) -> int` | Gives each of its meshes a copy with the new weights (cached per mesh). A mesh that is missing, has another vertex count or lacks a bone is skipped. |
| `GXDKHandSkin.remove(model) -> int` (static) | Gives the meshes their own mesh back. |
| `GXDKHandSkin.source_mesh(mi)`, `skinned_meshes(model, skel)`, `skinned_vertex(...)` (static) | The mesh a `MeshInstance3D` came with, the meshes of a skeleton, and a vertex skinned by hand (for checks and tests). |
| `is_empty()`, `get_vertex_count()` | Whether, and how many, vertices change. |

`GXDKPlayerAvatar` applies the hand skin of the active model's profile right after instancing the
model (in the editor too), before the head is split or the forearm measured; a profile with
another hand skin rebuilds the model. The imported model and its mesh resource are never changed.
It is made, previewed and saved with the "GXDK Finger Poses" dock; its limits are in the
[manual](../features/finger-pose-manual.md#7-skin-the-hand-meshs-weights).

### Evaluated and not done (KIT-37)

- **Poses per bone as local quaternions keyed by `GXDKBoneProfile` roles** (`thumb_r1`…), blended
  per finger like the controller modifier. It would pose any skeleton directly, but as a second
  pipeline next to the GXDK hand: the grab points' poses, hand tracking and the contacts all reach
  the avatar through the GXDK hand, and they would not reach those poses; the dock would need a
  rotation editor per bone and each model a full set of poses. The copy from rest fixes the hooked
  thumb with three numbers and keeps one pipeline. The thumb up fits the existing one (an optional
  fifth pose).
- **A per-model counterpart of `GXDKGrabPoint.finger_poses`.** A grab point's poses are made for
  the GXDK hand and reach any avatar through the same copy, so the profile's roll, copy from rest
  and the poses' twist (a grab point's `GXDKFingerPoses` can carry one too) already apply to them.
  A per-model table (grab pose → model pose) would have to be kept for every grab point and model;
  it can be added later (a `GXDKHandProfile` map) if a model still needs it.
