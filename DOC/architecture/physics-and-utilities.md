# Physics and `GXDK` utilities

> **When to read:** you touch hand or object physics, or see odd collisions or rotations.
> **Sources:** `gxdk.gd` (`class_name GXDK`, all `static`), `misc/gxdk_linear_pid_controller.gd`,
> `misc/gxdk_physics_layers.gd`, `misc/gxdk_subtree_watcher.gd`, `misc/gxdk_highlight.gd`,
> `debug/gxdk_physics_monitor.gd`.

## Ancestor lookup

`get_xr_controller(n)`, `get_xr_node(n)`, `get_xr_origin(n)`, `get_character_body(n)` and
`get_collision_object(n)` walk up `get_parent()` until they find the type, or return `null`. Use
them instead of fixed paths.

## Moving bodies towards a target

- `apply_force_to_target(delta, body, position, proportion, parent_linear_velocity,
  parent_angular_velocity, parent_position)`: acceleration = (distance − v·t) / (½·t²). It accepts
  `PhysicsBody3D` (since `605459a`): it applies a central force to a `RigidBody3D` and an impulse
  (force × delta) to a `PhysicalBone3D`. With other types it calls `push_error` and does nothing.
- `apply_torque_to_target(...)`: uses the **full inertia tensor** since `41bef8c`; it fixes odd
  rotations when grabbing long objects and the hand's rotation. Since patch
  [P7](../changes/core-patches.md#p7--gxdkpickup-turning-a-physicalbone3d) (2026-11-29) it also
  accepts `PhysicalBone3D`, to which it applies a torque impulse (torque × delta) because it has no
  `apply_torque()`; with other types it calls `push_error` and does nothing.
- Both do nothing with a `delta` of 0 (`Engine.time_scale = 0`, patch
  [P64](../changes/core-patches.md#p64--no-division-by-a-delta-of-0-while-time-is-stopped)) or a body
  out of the physics space (no direct state, P63). The kit's own paths divide by no delta either.
  With GodotPhysics3D, Godot itself turns a moving rigid body NaN at `time_scale` 0; Jolt does not.
- `apply_linear_force` / `apply_torque`: `@deprecated` (old PID). Do not use them.
- `check_body_collision(body, transform)`: would it collide if it were there? (teleport targets,
  the mantle). Since patch [P43](../changes/core-patches.md) its query, exclusions and result are
  reused between calls (the teleport calls it every frame while aiming).
- `update_body_exclude(body, exclude)` (P43): keeps an `Array[RID]` as the body's RID plus those of
  its collision exceptions and returns true when it changed, so a reused query's `exclude` is set
  only then. The floor ray of `GXDKRaycastBody` and the head check of
  `GXDKPhysicalMovementHandler` use it.
- `angle_in_plane()`, `rotation_to_axis_angle()`: geometry helpers.

## Collision exceptions

- `add_collision_exception(a, b)` / `remove_collision_exception(a, b)` keep a **counter**. The
  exception is not removed when it reaches 0: a shared timer (10 Hz,
  `set_collision_check_update_rate()`) waits until the bodies no longer overlap. That way two hands
  releasing at once do not make the object jump.
- **Inferred** (since `751d0d4`): if A ignores B and B ignores C, A and C also ignore each other
  (hand → object → snapped piece). They are marked `inferred` and disappear when the chain breaks.
- **Freed body** (patch [P6](../changes/core-patches.md#p6--gxdk-collision-exception-of-a-freed-body),
  2026-11-29): if a body of a pair is freed, GXDK removes its exception from the other one (when it
  leaves the tree with `queue_free()`, or by RID with a deferred call after `free()`). Without it,
  the physics server left a null in the player's `get_collision_exceptions()`.
- **The hand and its parent body:** `GXDKCollisionHand` makes itself an exception of its parent
  body in `_ready()` directly, outside this manager. Since patch
  [P41](../changes/core-patches.md#p41--gxdkcollisionhand-a-freed-hand-removes-its-exception-from-the-parent-body)
  (2026-12-12) it removes that exception when it is freed; before, a hand freed in game made
  `GXDKRaycastBody` and `GXDKPhysicalMovementHandler` log an engine error every frame.
- The check timer loops over a copy of the pairs (patch
  [P12](../changes/core-patches.md#p12--gxdk-the-exception-timer-loops-over-a-copy)), so erasing a
  pair no longer skips the next one until the next tick.

## Queries every frame

The kit's convention (KIT-47, 2026-12-13, fork issue #83): a physics query that runs every frame
uses Godot 4.8's `*_into()` (`intersect_ray_into`, `intersect_shape_into`, `get_rest_info_into`,
`cast_motion_into`, `collide_shape_into`, `intersect_point_into`) with a result object kept as a
member, so it builds no Dictionary or Array. Its query parameters are members too, with
`exclude` and the shape's radius set only when they change (setting them rebuilds the server's
RID set or the shape). The call returns true on a hit; after a miss the result still holds the
previous hit, so read it only after a true. `cast_motion_into()` returns false on a miss and leaves
1.0, 1.0, like `cast_motion()`'s `[1.0, 1.0]`.

```gdscript
var _ray := PhysicsRayQueryParameters3D.new()
var _hit := PhysicsIntersectRayResult3D.new()

func _physics_process(_delta: float) -> void:
	_ray.from = global_position
	_ray.to = global_position - global_basis.z * 2.0
	if get_world_3d().direct_space_state.intersect_ray_into(_ray, _hit):
		print(_hit.collider, _hit.position)
```

Measured in the headless engine (2026-12-13): a ray that hits, 1.84 µs classic and 0.15 µs with
`_into` (0.24 → 0.08 µs on a miss); `get_rest_info`, 1.83 → 0.18 µs; setting a 2-RID `exclude`,
0.17 µs; a new `PhysicsRayQueryParameters3D`, 0.40 µs.

## Physics layers

The kit's convention (KIT-15, 2026-11-29), with constants in `GXDKPhysicsLayers`
(`misc/gxdk_physics_layers.gd`): named bit masks and `layer(n)` to turn a layer number into a mask.
GXDK does not impose it (the `collision_mask` of `GXDKPickup`, `GXDKPointer`, `GXDKTeleport` and
`GXDKSnapZone` still default to 1, as upstream), but `GXDKHandle`, the test bench and the KIT-09
study use it. Use it instead of loose numbers:
`pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK`.

| Layer | Constant | Use | Who uses it today |
|---|---|---|---|
| 1 | `WORLD` | Static world: floor, walls, furniture. | Godot's default layer: the player's body, the hands (`GXDKCollisionHand`, layer and mask 1) and anything that says nothing else. |
| 2 | `PICKABLE` | What the hand grabs. | Grabbables of a game, and the tests (`collision_layer = 3`: world and pickable). |
| 3-8 | `PROJECT_SOLID` | Free for the game, **collide with the player's body**. | For example a hand shield or debris. |
| 9-18 | (none) | Free for the game, no collision with the player. | |
| 19 | `HANDLE` | Handles and knobs: outside 1-8 so the player does not trip over them in a doorway. | `GXDKHandle` (`DEFAULT_LAYER`), pulls of a game. |
| 20 | `UI_POINTER` | UI panels the pointer touches (only in `GXDKPointer`'s mask). | Game UI panels (any collider with `_xr_pointer_input`). |
| 21 | `ZONE` | Zone activation `Area3D`s, which only look at the player probe. | KIT-09 study (`tests/bench/`). |
| 22 | `PLAYER_PROBE` | Player probe for the zones (small body, mask 0). | KIT-09 study. |
| 23 | `INACTIVE` | Inactive (frozen) pickables, outside `PICKUP_MASK`, so they are not grabbed as static (climbing). | Reserved: the B1s variant of KIT-09, if it is ever implemented. |
| 24-31 | (none) | Free. | |
| 32 | `GXDK_RESERVED` | **Do not use.** `GXDK` sets it on a body for an instant to check whether it still touches another before removing a collision exception. | `gxdk.gd` (`_on_collision_check_timer()`). |

Masks:

| Constant | Value | For |
|---|---|---|
| `PLAYER_BODY_MASK` | 255 (layers 1-8) | The mask of the `CharacterBody3D` of `prefabs/gxdk_character_body_3d.tscn`. |
| `PICKUP_MASK` | 262146 (layers 2 and 19) | `GXDKPickup.collision_mask` of a game with handles. |

Difference with the GXDK demo: it calls layer 2 `Can't pickup`. The kit keeps a convention where 2
is what is grabbed and the `GXDKPickup` nodes only look at 2 (and 19) so as not to grab walls and
furniture as if climbing. The editor names (`layer_names/3d_physics/layer_n` in `project.godot`)
are in `GXDKPhysicsLayers.LAYER_NAMES`; the kit does not write them into the project.

Always document the `collision_mask` of hands, pickups, floor, snap zones and rays of each scene.

## Watching a subtree: `GXDKSubtreeWatcher`

`GXDKSubtreeWatcher` (`RefCounted`, `misc/gxdk_subtree_watcher.gd`) emits `changed(node)` when a
node enters or leaves a subtree. `watch(root)` connects `child_entered_tree` and
`child_exiting_tree` of the root and of every node below it (internal children too), and the
nodes that enter later as they arrive; `unwatch()` disconnects. A node that needs other nodes
below the player (hands, pickups, the camera) keeps them in a cache, marks it dirty on `changed`
and rebuilds it on the next use, instead of calling `find_children()` every physics frame.
`SceneTree.node_added` would also work, but it runs for every node the game adds anywhere
(bullets, particles). Used by `GXDKLocomotionHandler` (P20), `GXDKWorldPullMovement`, `GXDKMantleMovement` and
`GXDKLongReach` (its ray exclusion list).

## Highlight overlay

`GXDKHighlight` (`misc/gxdk_highlight.gd`, all `static`) is the one owner of the highlight
`material_overlay` of meshes. `GXDKPickup` (patch P30), `GXDKLongReach` and `GXDKCues` ask for
their material with `add(owner, mesh, material)` and withdraw it with `remove(owner, mesh)` or
`remove_all(owner)`. Per mesh, the last request still active wins; when the last one goes, the mesh
gets back the overlay it had before (or the one something else set while it was highlighted).
Requests of freed owners are dropped. `get_meshes(node)` gives the meshes a highlight covers:
`get_highlight_meshes()` if the node has it, otherwise its visible `MeshInstance3D`s without going
into other physics bodies or the `gxdk_no_highlight` group. A game's own highlight goes through
it too, so it does not restore or wipe the kit's.

Before (up to `1.0.0-dev3-advance.6`) each one saved and restored the overlay itself: a long-reach
candidate inside grab range showed no highlight, and stayed highlighted after the hand left.
Covered by `tests/test_highlight`.

## PID

`GXDKLinearPIDController` (`Resource`) is used by `GXDKRaycastBody`. Since `b29a1fa`, the default
resource's `integral_saturation` is 0.1 (it was 10).

## Jolt

The kit is meant for Jolt Physics. With Jolt, pushing fingers with collision shapes separates
them late and jitters: that is why the extension rests the fingers with rays, not bodies.

If `project.godot` does not set `physics/3d/physics_engine` (`DEFAULT`), Godot 4.8 (like 4.7) uses
**Godot Physics**, not Jolt (checked at runtime in fork issue #90: the server it starts is
`GodotPhysicsServer3D` and it reports its active bodies; `GXDKPhysicsMonitor.is_jolt()` asks the
running server when the setting is `DEFAULT`, and `tests/test_physics_engine` checks it). The
test bench's host project leaves `DEFAULT`, so its scene tests run on Godot Physics. With Jolt, a sleeping `RigidBody3D` costs almost nothing and an awake
one costs 1.1-1.5 µs per frame on the PC. That is why enabling physics by zones is not worth it:
what matters is that grabbables fall asleep (KIT-09,
[measurements](../testing/physics-zones-measurements.md)). With Jolt, `INFO_ACTIVE_OBJECTS` always
returns 0: `GXDKPhysicsMonitor` counts them instead ([debugging](../features/debug-and-spectator.md)).
The plugin warns in the editor if the project does not set Jolt (P13), and `GXDKGrabPoint` and
`GXDKRigidBodyBehaviour` warn if their `RigidBody3D` has `can_sleep` off (P14).
