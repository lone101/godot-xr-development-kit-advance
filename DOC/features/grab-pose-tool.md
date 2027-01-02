# Grab pose tool ("GXDK Grab Pose") and finger solver

> **When to read:** you want to decide in the editor how the hand grabs an object (where the palm
> rests and how the fingers end up), or compute from code a finger pose that touches an object.
> **Sources:** `editor/grab_pose/gxdk_grab_pose_dock.gd`, `editor/grab_pose/gxdk_grab_pose_gizmo.gd`,
> `plugin.gd` (patch P9), `hands/poses/gxdk_finger_pose_solver.gd`,
> `hands/poses/gxdk_grab_surface.gd`; KIT-17, KIT-35, P8, fork issue #64. Step by step with
> screenshots: [user manual](grab-pose-manual.md). Checked against the code on 2026-12-08.

## What it is

An editor dock, **"GXDK Grab Pose"**, that opens as a tab next to the Inspector. It works in the
scene where the object is, on its `GXDKGrabPoint` nodes, in an **edit mode** (KIT-35):

1. opening the tab with the object selected enters the edit mode: the object stays still, the
   hand is what is edited, and the solver is fitted to the object's **visible meshes** (the game's
   collision shapes do not change);
2. you click the point of the surface where the palm rests;
3. the **solver** places the hand aligned with the normal and closes each finger, phalanx by
   phalanx, until it touches the object;
4. you fine-tune the hand (the pick point handle, Godot's gizmo or buttons) and each finger (its
   handles or sliders);
5. **Apply** saves the scene and leaves the edit mode: everything is stored in the
   `GXDKGrabPoint`, in its transform and its `finger_poses`. **Reset** goes back to how it was.

The game does not need the tool. `GXDKPickup` takes the hand to the `GXDKGrabPoint` and passes its
`finger_poses` to the hand's target override (patch P8), so the GXDK hand takes that pose. To edit
it again, select the object or the point.

![The "GXDK Grab Pose" dock with a freshly solved left-hand point](images/grab-pose-dock.png)

## How it works

The [user manual](grab-pose-manual.md) has the step by step with screenshots. What matters to
change or extend it:

- **Edit mode.** It is on while the dock's tab is visible with a `PhysicsBody3D` (or one of its
  `GXDKGrabPoint`s) selected, until **Apply**; it ends when the tab is hidden, when another node
  is selected or when the scene changes. `handles()` only answers `true` with the tab visible, so
  with the tab closed the plugin takes nothing (before, it took every `CollisionObject3D` all the
  time). Entering takes a snapshot of every point (transform, hand, `finger_poses`) for **Reset**.
- **The object stays still.** In the edit mode, selecting the object or a node of it that is not a
  grab point (its mesh, for example) selects the edited point again, so Godot's gizmo moves the
  hand.
- **Solver surface.** `GXDKGrabSurface.from_meshes(body)`: the visible `MeshInstance3D`s under the
  body (not inside other bodies or grab points) decomposed into convex pieces once per mesh, and
  measured without physics (see [below](#the-solver-from-code)). Without meshes it is
  `from_body()`. Measured once per edit mode, and again if the body moves.
- **Preview hand.** An internal child of the edited point (`INTERNAL_MODE_BACK`, no owner), the
  same hand and placement as `GXDKGrabPoint.show_hand`, only in the edit mode. It is never saved
  and `show_hand` is not touched (before, picking turned `show_hand` on and it was saved). A point
  with `show_hand` already on keeps its own.
- **Handles** (`gxdk_grab_pose_gizmo.gd`, an `EditorNode3DGizmoPlugin` the dock registers, so
  `plugin.gd` does not change): only on the edited point, in the edit mode. Handle 0, the pick
  point (palm point + `palm_clearance` along the palm's normal): dragging it casts the mouse ray
  against the surface and calls `place_on_surface()` with the point's basis at the start of the
  drag; releasing it solves the fingers, all in one undo step. Handles 1-5, the fingertips:
  `fit_finger()` searches the curl (0-90°, every 2° and then every 0.25°) whose tip is closest to
  the mouse on screen; the finger's three joints close together (the distal at 0.75) and the
  thumb's proximal and distal. Handles 6-10, the middle joints: the same with the spread
  (-20°-20°). Each drag is one undo step on the point.
- **Apply** ends the edit mode and calls `EditorInterface.save_scene()`; the dock then shows
  **Edit**. **Reset** restores the snapshot in one undo step: transform, hands and poses of the
  points that existed (a shared `.tres` is put back as it was, a scene copy is replaced by a
  duplicate of the snapshot) and removes the points created since then.
- **Shared poses.** If a point's poses are a shared `.tres` (for example
  `body/poses/gxdk_fingers_grab.tres`), the first adjustment (slider or handle) copies them into
  the scene, so the shared file is not modified.
- **Refresh.** While editing, four times a second the dock compares the point's transform, hand,
  poses resource and pose values with the last ones (as values; it formatted all of them into a
  string before fork issue #90: 40-51 µs → 12-16 µs per check) and only when they change updates
  the sliders, the distances, the preview and the handles.
- **Mirror** creates the other hand's point mirrored in the object's X = 0 plane, with the same
  poses. Switching **Hand** keeps the palm where it was, facing the same way, and solves the
  fingers again. Everything has undo and redo.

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
computation (`solve_grab_pose()` with the surface of the visible meshes), with undo and redo.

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
| `solve_grab_pose(body, point, normal, reference = Basis(), base = null, surface = null) -> Dictionary` | The same without adding anything: `{ transform, finger_poses, report }`, or empty. `surface` replaces the body's collision shapes (the dock passes `GXDKGrabSurface.from_meshes(body)`). |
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
measured with their signed distance: it is exact and needs no physics. **Convex** shapes too
(since #64): the distance to their farthest face plane, read from the triangles of the shape's
debug mesh; it is exact inside and on the faces, and slightly short near edges and corners, so a
contact is never missed. The other shapes (triangles, height map) are queried from the physics
engine with a 1 mm sphere and a ray, filtered to the body. They only say whether a point touches,
need the body to be in a world and are about three times slower.

`GXDKGrabSurface.from_meshes(body)` measures the **visible meshes** instead (KIT-35): each visible
`MeshInstance3D` under the body, except inside other `CollisionObject3D`s and `GXDKGrabPoint`s, is
decomposed into up to 24 convex pieces with `MeshInstance3D.create_multiple_convex_collisions()`
on a temporary node outside the tree (a single convex hull if that gives nothing), once per mesh
(`clear_mesh_cache()` forgets them), and the pieces are measured like convex shapes. Nothing is
added to the scene or to the physics world, so it works with Jolt, with Godot Physics and
headless. Without visible meshes it is `from_body()`. `get_mesh_count()` says how many meshes it
used. The decomposition takes about a second per mesh the first time.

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
  i7-10750H). On the mug of the [user manual](grab-pose-manual.md) (9 convex pieces) the
  fingers take about 55 ms and measuring the mesh about 1.2 s the first time; the pick point
  handle only places the hand while dragging and closes the fingers when released.

## Limits

- It only solves for the **GXDK hands** (`hands/gltf/`). The `body/` avatar applies the same
  `GXDKFingerPoses` to its skeleton, but with other proportions: the fingers may end slightly
  apart or sunk. The `tests/models/` mannequin has the same problem. For the avatar there is
  `GXDKShapeGrabPoint`, which places the hand by itself.
- The hand has no arm: the "IK" is aligning the palm with the normal. It does not check whether
  the player's arm could reach that pose.
- The fingers do not collide with each other or with the palm, and the spread is not solved.
- **The visible surface is approximated** by up to 24 convex pieces per mesh: very thin or
  concave details (a mug's inside, the hole of a thin handle) may be filled a few millimetres. The
  solver then rests the fingers slightly off; fix them with the handles or sliders. A mesh edited
  after being measured keeps its old pieces until the plugin is reloaded (`clear_mesh_cache()`).
- **The game still grabs with the collision shapes.** The dock fits the pose to what is seen, but
  `GXDKPickup` detects and holds the object by its `CollisionShape3D`s: a collision much bigger
  than the mesh can still keep the hand away when grabbing (see the next point).
- `open_finger_poses` is not touched. If you want the trigger or the grip to open the fingers, set
  it by hand in the inspector.
- **If the controller goes inside the object before grabbing**, the physical hand stays outside.
  Since patch P66 (fork issue #117) the hand still ends on the pose and the object eases in 0.1 s
  to where the controller puts it ([grab and snap](grab-and-snap.md#gxdkpickup-child-of-the-hand)). Up to
  `1.0.0-RC18-advance.8` the object stayed offset from the pose by that gap until the release
  (`test_grab_pose_simulator` saw 11 cm with a low box whose table edge held the hand back).

## Tests

- `tests/test_finger_pose_solver`: box, sphere, cylinder, capsule and convex with both hands, the
  real modifier, mirroring and saving and loading.
- `tests/test_grab_pose_simulator`: grabbing with the simulator; the hand reaches the point and the
  fingers reproduce the pose.
- `tests/test_grab_pose_api`: `solve_grab_point()` on a box and a cylinder with each hand and both;
  the point is added with its owner, the fingers touch and the packed scene keeps it.
- `tests/editor/gxdk_test_grab_pose`: the dock inside the headless editor, on a box whose visible
  mesh is thinner than its collision box: no edit mode with another tab in front, the edit mode
  and the mesh surface when the tab opens, the click, the palm on the mesh and not on the box,
  the object selecting the hand again, the pick handle on the surface, a fingertip handle drag with
  undo, Reset (and its undo), Apply saving, Edit, and leaving the tab.

All pass with `check.py --tests` ([test bench](../testing/test-bench.md)).

**Re-taking the dock screenshot** (`images/grab-pose-dock.png`): run
`check.py --tests grab --output <folder>` once. Then open the host project `<folder>/host` with a
window, with the `gxdk_test_grab_pose` plugin copied to `addons/` and enabled in `project.godot`,
and set `GXDK_CAPTURE=<.png path>` first. The test brings the dock's tab to the front, captures it
in pieces while scrolling and stitches them. Without a window it captures nothing.

**Tested with a window and the mouse** (2026-12-08, Godot 4.7.2, Jolt and Godot Physics), with
real mouse events sent through `Input.parse_input_event()` to the editor's 3D view of a mug scene,
the one in the [user manual](grab-pose-manual.md)'s screenshots: entering and leaving the edit mode
with the tab, the Pick point click on the visible mesh, the preview hand, dragging the pick point
handle, a fingertip and a middle joint, selecting the object and its mesh, Ctrl+Z of a finger drag,
Reset, Apply with the saved scene, Edit, Mirror and leaving the tab. That probe is not in the test
bench: it needs a window.

**Pending validation in VR:** that the pose looks right on the Quest, with controllers and with
hand tracking. With hand tracking the metacarpal is not at rest, so the pose may change slightly.
