# Debugging and spectator

> **When to read:** you need to see information inside the headset or record from the PC.
> **Sources:** `debug/`, `spectator/`, `editor/hand_inspector/`, `tests/test_hand_inspector.gd`;
> patch [P23](../changes/core-patches.md).

## Debugging

| Node | Type | Use |
|---|---|---|
| `GXDKLogger` | `Logger` | Collects the engine messages; `get_entries(clear)`, signal `message_changed`. |
| `debug/gxdk_log.tscn` | `Node3D`, no `class_name` | 3D panel that shows the logger's messages in the headset. |
| `GXDKBoneVisualiser` | `Node3D` | Draws a skeleton (hands) to debug poses: under a `Skeleton3D` or a `GXDKCollisionHand`, one visual per bone sized to its first child, and one from the origin to the first bone (`show_origin_bone`). It redraws on `skeleton_updated`, only the bones that moved, so it costs nothing while the skeleton is still (in the editor too), and frees the visuals of bones that go away (P48). |
| `GXDKPhysicsMonitor` | `Node` | Counts awake, sleeping, frozen and unable-to-sleep `RigidBody3D`s, and simulated `PhysicalBone3D`s (ragdolls), awake and sleeping (see below). |
| `GXDKHandInspector` | `Node` | What each hand points at, would grab, holds and snaps, and its target overrides (see below). |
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

**Ragdolls** (#58): the `PhysicalBone3D`s being simulated (their `PhysicalBoneSimulator3D` active
and simulating them) count apart, in `physical_bones_total`, `_awake` and `_sleeping` (keys
`bones_total`, `bones_awake` and `bones_sleeping` of `counts`). `PhysicalBone3D` has no `sleeping`
property: it is read with `PhysicsServer3D.body_get_state(rid, BODY_STATE_SLEEPING)`. Bones that
are not simulated follow the animation and do not count. The rigid body keys and monitors are the
same as before. With several monitors in the tree, the debugger shows the last one that entered
it.

| Property / method | Use |
|---|---|
| `enabled`, `update_interval` (0.5 s) | Walking the scene costs: it counts every half second. |
| `root_path` | Where to count from; empty, the whole tree. |
| `print_to_console` | Prints the numbers when they change. |
| `counts_changed(counts)` | Signal with the count dictionary. |
| `update_counts()`, `count_bodies(root)` (static) | Count now, or count by hand from other code. |
| `is_jolt()`, `get_engine_warning()` (static) | Whether the project uses Jolt; the plugin warns in the editor if not (P13). With `DEFAULT` it is the engine running: Godot Physics on Godot 4.8 (fork issue #90). |
| `get_running_engine()` (static) | The 3D engine running now, `"Jolt Physics"` or `"GodotPhysics3D"` (empty for another one): Godot only registers the class of the server it starts. It is the setting's engine when the game or the editor started. |

If `awake` does not go down when the scene is left still, look for grabbables with
`can_sleep = false` (`GXDKGrabPoint` and `GXDKRigidBodyBehaviour` warn about it in the editor,
P14) or moved from a script every frame. `tests/test_physics_sleep` checks it.

### What the hands do: `GXDKHandInspector`

`debug/gxdk_hand_inspector.gd` (fork issue
[#31](https://github.com/lone101/godot-xr-development-kit-advance/issues/31), 2026-12-01, patch
P23). Add it to the scene or as an autoload. Every `update_interval` seconds it walks the scene and
builds a report: per `GXDKCollisionHand`, what its `GXDKPointer` has in focus, the body its
`GXDKPickup` would grab now (the highlighted one), the body it holds with its `GXDKGrabPoint` and
whether it climbs, and the hand's target overrides with their priority (the active one first); and
every `GXDKSnapZone` with what it holds. It shows it in three places:

- **Debugger, "GXDK Hands" tab** (next to *Monitors*): a tree with a branch per hand and one for
  the snap zones, while the game runs from the editor, also on the Quest with the remote debugger.
  The plugin registers the tab (`editor/hand_inspector/`, patch P23).
- **Debugger, *Monitors* tab, GXDK group** (next to `GXDKPhysicsMonitor`'s): `hands_pointing`,
  `hands_near`, `hands_holding`, `snap_zones_total` and `snap_zones_filled`.
- **In the headset**, with `show_overlay`: a text in front of the camera, one line per hand.

```
Left hand: points at - · near - · holds Box by Handle · overrides Lever [5], Box [1]
Right hand: points at Panel · near - · holds - · overrides -
Snap zones: Slot: Battery, EmptySlot: -
```

| Property / method | Use |
|---|---|
| `enabled`, `update_interval` (0.25 s) | Walking the scene costs: it reports four times a second. |
| `root_path` | Where to inspect from; empty, the whole tree. |
| `send_to_debugger` (true) | Sends the report to the "GXDK Hands" tab while the debugger is attached (only when it changes). |
| Overlay group: `show_overlay` (false), `overlay_offset` ((0, −0.22, −0.6)), `overlay_pixel_size` (0.0007), `overlay_layers` (1) | The text in the headset, under the `XRCamera3D`, always on top. |
| `report_changed(report)` | Signal when the report changes. |
| `get_report()`, `get_text()`, `update_report()` | The last report (dictionary), as text, or inspect now. |
| `inspect(root)`, `report_numbers(report)`, `report_to_text(report)` (static) | The same from other code. |

The report is a dictionary: `hands` (per hand `side`, `hand`, `pointing_at`, `near`, `holding`,
`grab_point`, `climbing` and `overrides`, an array of `{target, priority}`) and `snap_zones`
(`{zone, holding}`); nodes go as their names and an empty string is nothing. It only sees hands
that are `GXDKCollisionHand`s (the prefab's and the avatar's), and the first pointer and pickup of
each one.

Tested with `tests/test_hand_inspector` (2026-12-01, without a headset): the right pointer aims at a
panel, the left hand is next to a box with a `GXDKGrabPoint` and then grabs it, the game adds an
override with priority 5, and a snap zone holds a battery; the report, the numbers, the
`GXDK/hands_holding` monitor, the text, the overlay under the camera and the debugger view fed
with the report give all that. **Pending:** the "GXDK Hands" tab inside the editor with a running
game (it is not tested headless) and the overlay on the Quest.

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

Recommended: always launch Godot from the terminal with `--xr-mode off` and without
`--headless` for visual tests.
