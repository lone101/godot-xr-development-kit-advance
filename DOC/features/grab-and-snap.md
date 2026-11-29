# Grab and snap

> **When to read:** you make grabbables, grab points, finger poses or receivers.
> **Sources:** `player/interaction_functions/gxdk_pickup.gd`, `components/decorators/`,
> `components/snapping/`, `hands/poses/`. Full flow:
> [hands-and-interaction.md](../architecture/hands-and-interaction.md).

## `GXDKPickup` (child of the hand)

| Property | Default | Note |
|---|---|---|
| `enabled` | true | |
| `collision_mask` | 1 | Layers of what can be grabbed. |
| `detection_radius` / `detection_offset` | 0.3 m / (0, 0, −0.06) | Detection sphere. |
| `grab_action` | `"grip"` | |
| `grab_toggle` | false | With the keyboard it is always a toggle. |
| `two_hand_delay` | 0.5 s | Delay of the "snap" when the second hand releases. |
| `let_go_factor` | 0.3 | Smooths when one hand lets go and the other keeps holding. |

API: `has_picked_up()`, `get_picked_up()`, `get_closest_body()` (what the grab would pick up
now, patch P18), `get_picked_up_grab_point()`, `is_primary()`,
`get_grab_offset()`, `get_xr_collision_hand()`, `get_controller_target()`, `pickup_object()`,
`drop_held_object()`. Statics: `get_pickup(parent)`, `picked_up_by(body, mode, exclude)`,
`picked_up_count(body)`. Signals: `picked_up(by, what)`, `dropped(by, what)`.

**Hooks on the grabbed object** (via `has_method`): `picked_up()`, `dropped()`,
`_xr_custom_pickup_handler(pickup, delta, controller_target, global_target) -> bool` (return
`true` to drive the movement yourself; `false` lets GXDK apply its static body logic, also with a
locomotion handler since patch P15) and `get_highlight_meshes()` (highlight).

## `GXDKHeldAction` (the trigger reaches what the hand holds)

`player/interaction_functions/gxdk_held_action.gd`, fork issue #18. While a `GXDKPickup` holds an
object, pressing `action` fires a gun, switches a torch on or uses a spray, without the game
looking for the held object. As a child of a `GXDKPickup` it serves only that hand; anywhere else
(under the player or in the scene) it serves every `GXDKPickup`.

| Property | Default | Note |
|---|---|---|
| `enabled` | true | Disabling it releases a press in progress. |
| `action` | `"trigger"` | Action of the OpenXR action map, `float` or `bool`. Read from the `GXDKCollisionHand` or, without one, from the `XRController3D`. |

Constants `PRESS_ON` 0.8 and `PRESS_OFF` 0.6 (hysteresis, the same as `GXDKPickup`'s grip).
Signals: `pressed(pickup, what)` and `released(pickup, what)`. API: `get_value(pickup)` (0 to 1
while it holds something), `is_pressed(pickup)`, `get_pickups()`.

**Hooks on the held body** (via `has_method`): `_xr_held_action(pickup, pressed: bool)` on each
press and release, and `_xr_held_action_value(pickup, value: float)` every physics frame while
held (for analog uses). With two hands, each acts on its own and `pickup` says which. Grabbing with
the action already pressed does not count until it is released; dropping while pressed sends the
release. Test: `tests/test_held_action`.

## What can be grabbed

| Body | Behaviour |
|---|---|
| `RigidBody3D` | Follows the hand with force and torque. Two-handed, according to `pivot_on_primary`. |
| Frozen `RigidBody3D`, or with `grab_as_static_body` | As static: the player moves. |
| `StaticBody3D` / `AnimatableBody3D` | Climbing or leaning. Two hands allowed. |
| With `_xr_custom_pickup_handler` | The object decides. For knobs, doors, drawers and levers it is already done: [handles and joints](handles-and-joints.md). |
| `PhysicalBone3D` (since `605459a`) | Follows the position and, since patch P7 (2026-11-29), the orientation, with impulses. |

Grabbables should be able to **sleep** (KIT-09): `GXDKGrabPoint` and `GXDKRigidBodyBehaviour` warn
in the editor if their `RigidBody3D` has `can_sleep` off (P14).

## `GXDKGrabPoint`

`enabled`, `left_hand`, `right_hand`, `exclusive`, `highlight_mode` (Highlight, Only if not
picked up, Disabled), `finger_poses`, `open_finger_poses`. For the editor: `show_hand`,
`test_trigger`, `test_grip`. Extension point: `get_hand_transform(hand_position) -> Transform3D`.

To decide the point and the finger pose in the editor, with the fingers closed on the object by
themselves, use the "GXDK Grab Pose" dock ([grab pose tool](grab-pose-tool.md)).

For grabs that adapt to the object's shape, use the extension's `GXDKShapeGrabPoint`
([fingers-and-grab.md](../body/fingers-and-grab.md)).

## `GXDKRigidBodyBehaviour` (child of the `RigidBody3D`)

`pivot_on_primary`, `grab_as_static_body`. Found with `get_behaviour_node(body)`.

## Finger poses

- `GXDKFingerPoses` (`Resource`): per finger, `*_enabled`, `*_spread` and three curls. The thumb
  uses `thumb_spread` (on X, towards the palm), `thumb_metacarpal_curl` (on Z, across it) and two
  curls. At rest, the tip of the GXDK thumb falls about 8 cm outwards.
- `GXDKFingerPosesModifier3D` applies a pose to a skeleton.
- `GXDKHandPose` (`Node3D`): a pose per action (`pose_action`).

## Snap

- `GXDKSnapPoint`: a marker without properties, child of the object.
- `GXDKSnapZone`: `radius`, `require_group` / `exclude_group` (body group), `detection_mask`,
  magnet effect, `captured` / `released` signals, and an editor gizmo.
- Snap point group filters (since `99652f8`/`ea4030c`): `require_snap_point_group` /
  `exclude_snap_point_group` (`String`, empty by default). With `require_snap_point_group`, a body
  without a `GXDKSnapPoint` is not accepted.
- `get_captured_node() -> PhysicsBody3D` returns the captured body (since `825288d`).
- When capturing and releasing, the zone calls `captured(zone)` / `released(zone)` on the body if
  it has those methods, before emitting its signals (since `825288d`).
