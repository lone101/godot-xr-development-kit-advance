# Handles, knobs and pulls

> **When to read:** you want a door, a drawer, a lever or a knob that the player grabs and moves
> with the hand, a handhold that does not make them climb, or one that does when it is locked.
> **Sources:** `components/handles/gxdk_handle.gd`, `components/handles/gxdk_handle_joint.gd`,
> `player/interaction_functions/gxdk_pickup.gd` (P15), `tests/test_handles.gd`; decision
> [KIT-10](../changes/decisions.md#the-forks-own-decisions-kit-n). It comes from the game's
> `TiradorAgarrable`, `PuertaTirador`, `CajonTirador` and `PulsacionMano` and from
> `ManoColisionXR.encajar_en()` (now `GXDKAvatarCollisionHand.attach_palm_to()`), with DEC-87,
> DEC-199 and DEC-204 (2026-11-28; lever turn, press and climbing on 2026-11-29, issues #9 and
> #10).

## What it does

Two classes that go together:

- **`GXDKHandleJoint`** (`Node3D`): the joint. It goes on the piece's axis and the piece hangs
  from it (mesh, collision and handles). While a hand holds a handle, it follows the controller
  within its limits. Three motions:

  | `motion` | Follows | For | `value` in |
  |---|---|---|---|
  | `HINGE` | The hand's position around `axis` | Doors, lids, levers | degrees |
  | `SLIDER` | The hand's position along `axis` | Drawers, sliders | metres |
  | `TWIST` | The wrist's turn around `axis` | Knobs, taps, valves, dials | degrees |

- **`GXDKHandle`** (`StaticBody3D`): the handle `GXDKPickup` grabs. It goes inside the piece, with
  its `CollisionShape3D` on the handle. It places the hand on the handle and passes the controller
  to the joint (the closest `GXDKHandleJoint` among its ancestors, or `joint`). Without a joint it
  is a fixed handhold that only emits signals.

```text
Door (GXDKHandleJoint, on the hinge: motion HINGE, axis UP, 0..90)
├── Leaf (AnimatableBody3D, layer 1)      ← collision of the piece
│   └── CollisionShape3D, MeshInstance3D
└── Pull (GXDKHandle, layer 19)           ← what is grabbed
    ├── CollisionShape3D (4 cm sphere)
    └── MeshInstance3D
```

In the editor, `value` moves the node: use it to see the piece open. The saved `transform`
includes `value`. If you create the joint from code, change `value` after adding it to the tree
(outside the tree only the number is stored).

## It does not throw the player or make them climb

GXDK grabs `StaticBody3D`s, `AnimatableBody3D`s and frozen `RigidBody3D`s **as static handholds**:
it moves the player instead of the object (see
[grabbing](grab-and-snap.md#what-can-be-grabbed) and KIT-09). A handle made with a plain
`StaticBody3D` makes the player climb: in `test_handles`, pulling one by 20 cm moves the player
0.2-0.4 m.

`GXDKHandle` solves the grab itself: its `_xr_custom_pickup_handler()` returns `true`, so GXDK
does not apply its static body logic, neither at a limit nor, by default, with the piece locked
(`locked`). The piece moves kinematically (changing its `transform`), without forces or physics
joints: it cannot push or throw anybody. With `ignore_player_while_held`, its collision bodies do
not collide with the player's body while it is dragged either; GXDK removes that exception once
they stop touching, not before.

## Climbing when locked

With `climb_when_locked` and the piece locked (or no joint), `is_climbable()` is true and the
handle's `_xr_custom_pickup_handler()` returns `false`: GXDK turns the handle into a static
handhold and moves the player when pulling, like a `StaticBody3D` (a locked door used as a grip,
an articulated rung). Meanwhile the piece is not dragged, so the player collides with it again;
if it is unlocked with the hand on the handle, it starts moving from where the hand is.

It needs patch [P15](../changes/core-patches.md#p15--gxdkpickup-honours-the-custom-handlers-result):
before it, with a `GXDKLocomotionHandler`, `GXDKPickup._process_locomotion()` skipped the static
logic of any body with `_xr_custom_pickup_handler`, whatever it returned. In `test_handles`, a
locked drawer with `climb_when_locked` moves the player when pulling and does not move itself.

## Where the hand goes

In order:

1. If the handle has a **`GXDKGrabPoint`** child, it rules, with its `finger_poses`, as on any GXDK
   object.
2. If not, and `palm_normal` is not zero, the palm is placed **on the handle**: facing it, at
   `palm_clearance` from its centre along `palm_normal` and, on a bar, with the knuckles along
   `bar_axis` (on a knob it keeps the turn the hand had).
   - With the avatar's hand (`GXDKAvatarCollisionHand`, from `body/`) it uses its
     `attach_palm_to()`, which knows the model's palm. `GXDKHandle` looks for it with
     `has_method()`: it does not depend on `body/`.
   - With the GXDK hand (`GXDKCollisionHand`), the same computation GXDK does when grabbing by the
     surface (`get_pickup_pose_on_handle()`), but at the handle's centre and with its normal: the
     pickup's palm point (`detection_offset`) ends up in place.
3. With `palm_normal` at zero, the hand stays where GXDK puts it (on the collision shape).

The pose is set as a GXDK *target override* on the handle itself: the hand follows the piece while
it moves and GXDK removes it on release. In `test_handles` the palm stays within 1 mm of its place,
with both hands and over the whole travel.

## Lever turn and press

- **Lever turn:** with `turn_node` (the lever or knob, it need not be the handle body), that piece
  turns `turn_degrees` around `turn_axis` (in its own space, around its origin) in `turn_time`
  when the handle is grabbed, and turns back in `turn_return_time` on release. From the game's
  `PuertaTirador.giro_manilla_grados`.
- **Press:** with `press_action` (for example `"trigger"`), a hand **next to the handle** (within
  `press_radius` of its centre) and **not holding it** toggles the piece between open
  (`max_value`) and closed (`min_value`) in `press_time`; the lever turns and comes back. Analog
  actions use hysteresis (pressed above `PRESS_ON` 0.8, released below `PRESS_OFF` 0.6) and a hand
  that arrives with the action already pressed does not count until it releases it. From the
  game's `PulsacionMano`. It does nothing with the piece locked or held. `toggle(pickup)` does the
  same from code and `pressed(pickup, opening)` is emitted.

## API

### `GXDKHandleJoint` (`components/handles/gxdk_handle_joint.gd`)

| Property | Default | What it does |
|---|---|---|
| `motion` | `HINGE` | `HINGE`, `SLIDER` or `TWIST` (table above). |
| `axis` | `Vector3.UP` | Axis in the node's local space. In `HINGE` and `TWIST`, the angle grows turning counter-clockwise around the axis (right-hand rule); in `SLIDER`, the distance grows towards where it points. |
| `min_value`, `max_value` | 0, 90 | Limits of `value` (degrees or metres). For a drawer, e.g. 0 and 0.35. |
| `value` | 0 | Current position, between the limits. |
| `locked` | `false` | The piece does not move (a locked door). Handles can still be grabbed, without climbing unless `climb_when_locked`. If it is unlocked with the hand on the handle, the piece starts from where the hand is then, without jumping. |
| `return_value` | 0 | Where it goes back to on release. |
| `return_speed` | 0 | Degrees or metres per second at which it returns to `return_value` (0 = it stays where released). Spring levers, self-closing doors. |
| `ignore_player_while_held` | `true` | While held, its bodies do not collide with the player's body. |

Signals: `value_changed(value)`, `limit_reached(is_max)` (on reaching a limit),
`grabbed(handle, pickup)` (the first hand), `released(handle, pickup)` (the last one).

Methods: `is_held()`, `get_ratio()` (0 at `min_value`, 1 at `max_value`),
`move_to(target, duration = 0.3)` (opens or closes with an animation; does nothing while held).
`begin_drag()`, `drag()` and `end_drag()` are called by `GXDKHandle`.

With two hands on the same piece, the first one moves it; if it lets go, the other one takes over.
Against a limit, the hand's reference is renewed: when coming back, the piece follows it at once,
without having to undo what the hand overshot. In `HINGE`, if the hand is closer than 2 cm to the
axis (`MIN_HINGE_RADIUS`), the piece does not move.

### `GXDKHandle` (`components/handles/gxdk_handle.gd`)

| Property | Default | What it does |
|---|---|---|
| `collision_layer` / `collision_mask` | layer 19 (`DEFAULT_LAYER` = `GXDKPhysicsLayers.HANDLE`) / 0 | Outside layers 1-8, which the player's body collides with ([layers](../architecture/physics-and-utilities.md#physics-layers)). **Add 19 to `GXDKPickup.collision_mask`** (`GXDKPhysicsLayers.PICKUP_MASK` = 262146, layers 2 and 19). |
| `joint` | empty | The joint it moves. Empty = the closest `GXDKHandleJoint` ancestor. |
| `palm_normal` | `Vector3.ZERO` | Where the handle comes out of its surface, in the handle's space (the palm faces the other way). |
| `bar_axis` | `Vector3.ZERO` | Axis of the bar in the handle's space (the knuckles run along it); zero on a knob. |
| `palm_clearance` | 0.03 | From the handle's centre to the palm's centre (m). |
| `release_distance` | 0.35 | If the controller gets further than this (m) from the hand on the handle, it lets go (0 = never). It keeps the arm from getting "hooked" when the piece reaches its limit or is locked. |
| `climb_when_locked` | `false` | With the piece locked or no joint, the handle is a static handhold and GXDK moves the player (P15). |
| `turn_node`, `turn_axis`, `turn_degrees` | empty, `FORWARD`, 0 | Lever or knob that turns while held. |
| `turn_time`, `turn_return_time` | 0.15 s, 0.25 s | Time to turn and to turn back. |
| `press_action` | `""` | Controller action that toggles the piece with the hand next to the handle. Empty = off. |
| `press_radius`, `press_time` | 0.08 m, 0.5 s | Distance to press from, and the open/close time. |

Signals: `grabbed(pickup)`, `released(pickup)`, `pressed(pickup, opening)`. Methods:
`get_joint()`, `is_held()`, `is_climbable()`, `toggle(pickup)`, `get_pickup_pose_on_handle(pickup)`
and the static `get_player_body(pickup)` (the player's body for that hand). GXDK hooks:
`picked_up()`, `_xr_custom_pickup_handler()`, `dropped()`.

## Recipes

| Piece | Joint | Handle |
|---|---|---|
| Door you push | On the hinge. `HINGE`, `axis = UP`, 0..90 (or −90..0 if it opens the other way). | On the knob, `palm_normal` out of the leaf, `bar_axis = UP` if it is a vertical bar. One per side if it opens from both. `turn_node` on the lever and `press_action = "trigger"` to open it without grabbing. |
| Drawer | On the front of the closed drawer. `SLIDER`, `axis` outwards, 0..0.35. | On the pull, `bar_axis` along the bar. |
| Spring lever | On the axis. `HINGE`, `axis` perpendicular to the travel, −45..45, `return_speed = 120`. | At the tip. |
| Knob, tap or valve | At the centre. `TWIST`, `axis` out of the wall, 0..180 (or several turns: there is no 360° limit). | At the knob's centre, `palm_normal = axis`. |
| Locked door | `locked = true` until it opens. | The same; `climb_when_locked` if it should be a grip. |
| Handhold that does not make you climb | None. | Only `GXDKHandle`. |
| Articulated rung you climb while locked | `locked = true`. | `climb_when_locked = true`. |

To open from a button or the pointer, call `move_to(max_value)` or `move_to(min_value)`, or
`GXDKHandle.toggle()`.

## Tested without a headset

`tests/test_handles` with `GXDKDesktopSimulator`, with the GXDK player and with the avatar's in
`IK_ARMS` ([test bench](../testing/test-bench.md)): grabbing, moving to the limit and releasing a
door, a drawer, a spring lever and a knob made of primitives. All `OK`: the door stops at 90° even
though the hand goes on to 105°, the drawer at 0.35 m and it lets go by itself when the hand moves
40 cm further, the lever returns to 0° in under a second, the knob follows the wrist's 150°, the
palm stays within 1 mm of its place and the player moves 1-1.3 cm over the whole test (0 with the
locked drawer). Since 2026-11-29 it also checks the door lever (40° while held, back on release),
closing and opening the door with the trigger with the hand next to it (arriving with the trigger
pressed does not count) and the climbable locked drawer.

**Pending validation on the headset:** how dragging feels (the piece follows the controller
without inertia or resistance), whether a 0.35 m `release_distance` is comfortable, how the GXDK
hand looks on a bar (the knuckles along `bar_axis` were reasoned with the axes of the `grip` pose,
not seen with real controllers), the wrist turn with knobs, and the press radius.

## Differences with the game

| Game | Kit |
|---|---|
| `TiradorAgarrable` (`StaticBody3D`, layer 19, sphere created in `_init`) | `GXDKHandle`: the scene sets the shape; layer 19 by default. |
| `normal_hoja`, `eje_tirador`, `holgura` | `palm_normal`, `bar_axis`, `palm_clearance`. |
| Signals `cogido`, `movido`, `soltado`: whoever creates it moves the leaf | `grabbed`, `released`; `GXDKHandleJoint` moves it. |
| Only with `ManoColisionXR.encajar_en()` | `attach_palm_to()` with the avatar; with the GXDK hand, its own fit. |
| `PuertaTirador`: finds the `*_Bisagra*` pivot, the leaf and the pulls by name in the `.glb` and creates the handles, the trigger `Area3D` and the leaf collision | `GXDKHandleJoint` + `GXDKHandle` placed in the scene. Finding nodes by name is the game's job. |
| `CajonTirador`: toggles open or closed with an animation when pressing with the hand on the knob | `SLIDER` that follows the hand; `press_action` or `move_to()` to animate it. |
| The lever turns when grabbed (`giro_manilla_grados`) | `turn_node`, `turn_axis`, `turn_degrees`. |
| The trigger with the hand on the handle toggles (`PulsacionMano`) | `press_action`, `press_radius`, `toggle()`. |
| No distance limit | `release_distance`. |
| No exceptions with the player | `ignore_player_while_held`. |

For the game to switch to the kit's classes: replace `TiradorAgarrable` with `GXDKHandle` and the
turn in `PuertaTirador._on_agarre_movido()` with a `GXDKHandleJoint` on the pivot (with
`min_value` and `max_value` from `_rot_cerrada` and `_rot_abierta`). `PuertaTirador` can keep
creating the nodes from the `.glb`, but with the kit's classes.
