# Debugging and spectator

> **When to read:** you need to see information inside the headset or record from the PC.
> **Sources:** `debug/`, `spectator/`.

## Debugging

| Node | Type | Use |
|---|---|---|
| `GXDKLogger` | `Logger` | Collects the engine messages; `get_entries(clear)`, signal `message_changed`. |
| `debug/gxdk_log.tscn` | `Node3D`, no `class_name` | 3D panel that shows the logger's messages in the headset. |
| `GXDKBoneVisualiser` | `Node3D` | Draws a skeleton (hands) to debug poses. |
| `GXDKPhysicsMonitor` | `Node` | Counts awake, sleeping, frozen and unable-to-sleep `RigidBody3D`s (see below). |
| `debug/gxdk_axis.tscn` | no `class_name` | Axes of a transform. |
| `debug/gxdk_vector.tscn` | no `class_name` | A vector (`place_vector`; fixed in `b29a1fa`). |
| `debug/gxdk_bone.tscn` | scene | Piece used by the bone visualiser. |

`GXDKPhysicalMovementHandler.debug_show_info` shows body information in the headset.

### Awake bodies: `GXDKPhysicsMonitor`

With Jolt, `PhysicsServer3D.get_process_info(INFO_ACTIVE_OBJECTS)` always returns 0, and what
costs physics time are the **awake** bodies (KIT-09). Add a `GXDKPhysicsMonitor` to the scene (or
as an autoload) and look at Godot's debugger, *Monitors* tab, **GXDK** group:
`rigid_bodies_total`, `_awake`, `_sleeping`, `_frozen` and `_cannot_sleep`. It also works with the
game on the Quest and the remote debugger.

| Property / method | Use |
|---|---|
| `enabled`, `update_interval` (0.5 s) | Walking the scene costs: it counts every half second. |
| `root_path` | Where to count from; empty, the whole tree. |
| `print_to_console` | Prints the numbers when they change. |
| `counts_changed(counts)` | Signal with the count dictionary. |
| `update_counts()`, `count_bodies(root)` (static) | Count now, or count by hand from other code. |
| `is_jolt()`, `get_engine_warning()` (static) | Whether the project uses Jolt; the plugin warns in the editor if not (P13). |

If `awake` does not go down when the scene is left still, look for grabbables with
`can_sleep = false` (`GXDKGrabPoint` and `GXDKRigidBodyBehaviour` warn about it in the editor,
P14) or moved from a script every frame. `tests/test_physics_sleep` checks it.

## Spectator

- `GXDKStabilizedCamera` (`Node3D`): follows the head with interpolation (`weight` 0.08) for a
  stable desktop video; `cull_mask`, `make_current()`.
- `spectator/gxdk_spectator_camera.tscn` (no `class_name`): free spectator camera;
  `show_camera_in_hmd`, `cull_mask`, `make_current()`.

## Testing without a headset

- `GXDKDesktopSimulator` (`debug/`, KIT-07): head and controllers simulated with keyboard and
  mouse, free camera (`GXDKFreeCamera`) and screenshots. Controls and API in
  [desktop simulator](desktop-simulator.md).
- Automatic headless test bench in `tests/` ([testing](../testing/index.md)).

The game's rule: always launch Godot from the terminal with `--xr-mode off` and without
`--headless` for visual tests.
