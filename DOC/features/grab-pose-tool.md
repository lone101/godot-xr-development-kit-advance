# Grab pose tool ("GXDK Grab Pose") and finger solver

> **When to read:** you want to decide in the editor how the hand grabs an object (where the palm
> rests and how the fingers end up), or compute from code a finger pose that touches an object.
> **Sources:** `editor/grab_pose/gxdk_grab_pose_dock.gd`, `plugin.gd` (patch P9),
> `hands/poses/gxdk_finger_pose_solver.gd`, `hands/poses/gxdk_grab_surface.gd`; KIT-17, P8.
> Checked against the code on 2026-11-29.

## What it is

An editor dock, **"GXDK Grab Pose"**, that opens as a tab next to the Inspector. It works in the
scene where the object is, on its `GXDKGrabPoint` nodes:

1. you click the point of the surface where the palm rests;
2. the **solver** places the hand aligned with the normal and closes each finger, phalanx by
   phalanx, until it touches the object;
3. you fine-tune the hand (Godot's gizmo or buttons) and each finger (sliders);
4. you save the scene: everything is stored in the `GXDKGrabPoint`, in its transform and its
   `finger_poses`.

The game does not need the tool. `GXDKPickup` takes the hand to the `GXDKGrabPoint` and passes its
`finger_poses` to the hand's target override (patch P8), so the GXDK hand takes that pose. To edit
it again, select the object or the point.

![The "GXDK Grab Pose" dock with a freshly solved left-hand point](images/grab-pose-dock.png)

## Step by step

1. **Open the object's scene.** It can be any `PhysicsBody3D` with collision shapes: a
   `RigidBody3D`, a `StaticBody3D` or a `GXDKHandle`. A `GXDKGrabPoint` child rules over a
   handle's grab (KIT-10).
2. **Select the object** (or one of its `GXDKGrabPoint`s) and open the **GXDK Grab Pose** tab. If
   the object has several points, pick one in the **Point** list. **New** adds another one.
3. **Pick the hand** in **Hand**: *Left* or *Right*. *Both* leaves the point for both hands, but
   the pose is the left one's (GXDK uses the same transform for both). If you switch hands, the
   other hand's palm stays in the same place, facing the same way, and the fingers are solved
   again.
4. **Place the object in the view.** Orbit the view or move and rotate the object with Godot's
   gizmos (W, E). The hand goes with the object because the point is its child.
5. **Press "Pick point" and click the object** in the 3D view. Escape cancels. The click casts a
   ray against the object's **collision shapes**, not against the visible mesh. If there is no
   point, `GrabPoint1` is created. Then:
   - the palm rests on the point, at **Palm gap** (4 mm), facing against the normal;
   - the knuckles run along the longest side of the object in that plane, so the fingers wrap the
     narrow side. If no side is clearly longer, the point's rotation is kept (or the thumb points
     up on the screen if the point is new);
   - if the palm goes into the object, it is moved out along the normal;
   - each finger closes from open until its skin is at **Finger gap** (1 mm). A negative gap sinks
     the fingers, for soft objects.
6. **Fine-tune the hand.** Select the point and move or rotate it with the gizmo, or use the
   buttons: **↺/↻ 15°** (turn around the palm normal, about its centre) and **Closer / Away**
   (1 mm along the normal). Then press **Solve fingers** to close them again from where the hand
   is. That solve keeps the finger spread and the thumb opposition.
7. **Fine-tune each finger** with its sliders, in degrees: spread and the three joints (base,
   middle and tip), or disable the finger so it follows the controller. The **Contacts** section
   shows the gap of each finger and of the palm to the object. In red, the finger goes through the
   object.
8. **Mirror** creates the other hand's point mirrored in the object's X = 0 plane, with the same
   poses. Useful for symmetric objects.
9. **Save the scene** (Ctrl+S). Everything has undo and redo (Ctrl+Z).

**Show hand** turns on the point's `show_hand`, the hand preview `GXDKGrabPoint` already has. If
the poses were a shared `.tres` (for example `body/poses/gxdk_fingers_grab.tres`), the first
adjustment copies them into the scene before changing them, so the shared file is not modified.

## The solver from code

![Poses solved on a box, a sphere, a cylinder and a capsule, with both hands](images/grab-solver.png)

`GXDKFingerPoseSolver` (`RefCounted`, no nodes) works in the editor, in game and headless:

```gdscript
var surface := GXDKGrabSurface.from_body(body)            # collision shapes of body
var solver := GXDKFingerPoseSolver.create(1)              # 0 left, 1 right
var hit := surface.intersect_ray(from, to)                # { position, normal } or empty
var xform := solver.place_on_surface(surface, hit.position, hit.normal, reference_basis)
var poses := solver.solve(surface, xform)                 # GXDKFingerPoses with the 5 fingers
grab_point.global_transform = xform
grab_point.finger_poses = poses
```

**In one call** (#57), for an `EditorScript`, an asset generator or an agent, without the dock:

```gdscript
@tool
extends EditorScript

func _run() -> void:
	var body := get_scene().get_node("Mug") as CollisionObject3D
	var front := body.global_basis * Vector3.BACK
	# Right hand on the front face; the GrabPoint<n> is added to the body, owned by its scene.
	var point := GXDKFingerPoseSolver.solve_grab_point(body,
		body.global_position + front * 0.04, front, 1)
	print(point.name, " ", point.finger_poses)
	# Save the scene (Ctrl+S) to keep it.
```

`solve_grab_point()` places the hand, closes the fingers on the body's collision shapes and leaves
the `GXDKGrabPoint` (transform, `finger_poses`, hand flags) as a child of the body, named
`GrabPoint<n>`, with `owner` = the body's owner (or the body if it is the scene's root), so saving
the scene keeps it. It needs the body inside the tree. The dock's **Pick point** uses the same
computation (`solve_grab_pose()`), with undo and redo.

| `GXDKFingerPoseSolver` | What it does |
|---|---|
| `create(hand)` (static) | Solver for one hand. It reads the GXDK hand's glTF mesh once. |
| `place_on_surface(surface, point, normal, reference) -> Transform3D` | Global transform of the `GXDKGrabPoint`: palm on `point`, at `palm_clearance`. `reference` decides the turn when the object does not. |
| `solve(surface, hand_transform, base = null) -> GXDKFingerPoses` | Closes the fingers. From `base` it keeps the spread and `thumb_metacarpal_curl`. |
| `get_report()` | Per finger: `curl`, `touching` (which phalanges touch), `penetrating` (already went through when open) and `distance`. |
| `get_distances(surface, hand_transform, poses)` | Minimum gap of each finger and of the palm (index 5). |
| `get_skin(...)`, `get_bone_position(bone, ...)` | Hand vertices or a bone's position (`"IndexTip"`) with that pose. |
| `mirror_transform(t)` (static) | The mirrored point for the other hand (the object's X = 0 plane). |
| `solve_grab_point(body, point, normal, hand = 1, reference = Basis(), both_hands = false) -> GXDKGrabPoint` (static) | Places the hand, closes the fingers and adds the `GXDKGrabPoint` to `body` (null if the body has no shapes). |
| `solve_grab_pose(body, point, normal, reference = Basis(), base = null) -> Dictionary` | The same without adding anything: `{ transform, finger_poses, report }`, or empty. What the dock uses. |
| `add_grab_point(body, point, normal, reference, both_hands) -> GXDKGrabPoint` | `solve_grab_point()` with this solver's settings (`palm_clearance`, `contact_margin`…). |

| Property | Default | What it is |
|---|---|---|
| `contact_margin` | 0.001 m | Gap when each phalanx stops. Negative sinks it. |
| `palm_clearance` | 0.004 m | Gap between the palm and the surface. |
| `step` | 2° | Closing step; the contact is refined with 8 bisections. |
| `min_curl`, `max_curl`, `start_curl`, `curl_rate` | see code | Limits, start and rate of each joint (index 0: thumb; 1: the others). |
| `thumb_opposition` | 20° | `thumb_metacarpal_curl` the thumb closes with if `base` has none. |

`GXDKGrabSurface.from_body(body)` takes the body's active `CollisionShape3D`s with their transform
at that moment (if the body moves, create another one). Box, sphere, cylinder and capsule are
measured with their signed distance: it is exact and needs no physics. The other shapes (convex,
triangle, height map) are queried from the physics engine with a 1 mm sphere and a ray, filtered
to the body. They only say whether a point touches, need the body to be in a world and are about
three times slower.

### How it solves

- **Working space:** the `GXDKGrabPoint`'s, which is that of the `MiddleMetacarpal` bone oriented
  to Godot, where `GXDKPickup` puts its node and therefore the hand. There the palm faces +X on the
  left hand and −X on the right one, the fingers go towards −Z and the thumb towards +Y. Both GXDK
  hands are symmetric in X, which is why mirroring works.
- **Touching means touching with the visible mesh:** the solver skins the hand mesh (603 vertices,
  their weights and bones) with the same rotation maths as `GXDKFingerPosesModifier3D`, and each
  vertex counts for the phalanx that weighs most on it.
- **Palm contact:** the point of the palm that rests is on the middle finger's line, 5.5 cm from
  the metacarpal towards the fingers (`GRIP_DEPTH`, near the base of the fingers, like
  `GXDKPickup`'s `detection_offset`). Resting the palm's geometric centre left the fingers beyond
  narrow objects.
- **Closing:** all joints of a finger close at once (the tip at 0.75 of the rate). When a phalanx
  touches, the contact is refined and it and the previous ones stop, and the next ones keep
  closing. A finger that reaches nothing ends at its maximum curl.
- **Thumb:** on the GXDK hands, `thumb_spread` bends the thumb towards the palm and
  `thumb_metacarpal_curl` brings it towards the fingers. The solver opens the thumb fully and
  closes it with `thumb_spread`, `thumb_proximal_curl` and `thumb_distal_curl`. The opposition
  stays fixed.
- **Time:** about 10-15 ms per hand with exact shapes and about 35 ms with physics queries (PC,
  i7-10750H).

## Limits

- It only solves for the **GXDK hands** (`hands/gltf/`). The `body/` avatar applies the same
  `GXDKFingerPoses` to its skeleton, but with other proportions: the fingers may end slightly
  apart or sunk. The `tests/models/` mannequin has the same problem. For the avatar there is
  `GXDKShapeGrabPoint`, which places the hand by itself.
- The hand has no arm: the "IK" is aligning the palm with the normal. It does not check whether
  the player's arm could reach that pose.
- The fingers do not collide with each other or with the palm, and the spread is not solved.
- `open_finger_poses` is not touched. If you want the trigger or the grip to open the fingers, set
  it by hand in the inspector.
- **When grabbing, GXDK keeps the difference between the controller and the physical hand.** If
  the controller goes inside the object before grabbing, the physical hand stays outside and the
  object ends up offset by that distance from the pose. It is `GXDKPickup`'s behaviour (it avoids
  jumps), not the tool's. `test_grab_pose_simulator` saw it with a low box: the hand hit the edge
  of the table and ended 11 cm off.

## Tests

- `tests/test_finger_pose_solver`: box, sphere, cylinder, capsule and convex with both hands, the
  real modifier, mirroring and saving and loading.
- `tests/test_grab_pose_simulator`: grabbing with the simulator; the hand reaches the point and the
  fingers reproduce the pose.
- `tests/test_grab_pose_api`: `solve_grab_point()` on a box and a cylinder with each hand and both;
  the point is added with its owner, the fingers touch and the packed scene keeps it.
- `tests/editor/gxdk_test_grab_pose`: the dock inside the headless editor.

All pass with `check.py --tests` ([test bench](../testing/test-bench.md)).

**Re-taking the dock screenshot** (`images/grab-pose-dock.png`): run
`check.py --tests grab --output <folder>` once. Then open the host project `<folder>/host` with a
window, with the `gxdk_test_grab_pose` plugin copied to `addons/` and enabled in `project.godot`,
and set `GXDK_CAPTURE=<.png path>` first. The test brings the dock's tab to the front, captures it
in pieces while scrolling and stitches them. Without a window it captures nothing.

**Still to test by hand in the editor with a window**, because the real mouse click, the gizmo and
the sliders cannot be automated:

- that the click in the viewport (and not Godot's selection) places the hand;
- that the preview looks right on the object;
- that dragging the point with the gizmo updates the contacts;
- that undo, redo and saving work with mouse and keyboard.

**Pending validation in VR:** that the pose looks right on the Quest, with controllers and with
hand tracking. With hand tracking the metacarpal is not at rest, so the pose may change slightly.
