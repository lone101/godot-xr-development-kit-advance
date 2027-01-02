# Grab and snap

> **When to read:** you make grabbables, grab points, finger poses or receivers.
> **Sources:** `player/interaction_functions/gxdk_pickup.gd`,
> `player/interaction_functions/gxdk_long_reach.gd`, `components/decorators/`,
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
| `late_grab_time` | 0.2 s | A hand closed a moment before it gets there still grabs (patch P62); 0 = only on closing. |
| `two_hand_delay` | 0.5 s | Delay of the "snap" when the second hand releases. |
| `let_go_factor` | 0.3 | Smooths when one hand lets go and the other keeps holding. |

API: `has_picked_up()`, `get_picked_up()`, `get_closest_body()` (what the grab would pick up
now, patch P18), `get_picked_up_grab_point()`, `is_primary()`,
`get_grab_offset()`, `get_xr_collision_hand()`, `get_controller_target()`, `pickup_object()`,
`drop_held_object()`, `cancel_late_grab()`. Statics: `get_pickup(parent)` (any node, also one with `Control` children, P33), `picked_up_by(body, mode, exclude)`,
`picked_up_count(body)`. Signals: `picked_up(by, what)`, `dropped(by, what)`.

**Where the hand sits** (patch P66, fork issue #117): with a `GXDKCollisionHand`, the pickup goes
onto its grab point (or the surface point) and stays there until the release, however far the
physical hand was from the controller at the instant of the grab (touching the object, held back
by a wall or the table, a fast hand). `get_grab_offset()` is that place: the hand's pose in the
object. The gap the physical hand had is not kept, and the held object does not jump: it goes
from where it was to where the controller puts it in 0.1 s, in equal steps (at 60 Hz, a sixth of
the way per physics step: 5 mm of a 30 mm gap), and from then on follows the controller by its
grab point. That also covers a grab point a few centimetres from the hand, which GXDK used to pull
to the hand in a single physics step. Before P66 the gap stayed between the hand and its point
until the release, so the fingers sank into the object or floated above it. Without a collision
hand (the pickup under the controller) nothing changes.

**Hooks on the grabbed object** (via `has_method`): `picked_up()`, `dropped()`,
`_xr_custom_pickup_handler(pickup, delta, controller_target, global_target) -> bool` (return
`true` to drive the movement yourself; `false` lets GXDK apply its static body logic, also with a
locomotion handler since patch P15) and `get_highlight_meshes()` (highlight). The proximity
highlight goes through [`GXDKHighlight`](../architecture/physics-and-utilities.md#highlight-overlay)
(patch P30), shared with `GXDKLongReach` and `GXDKCues`.

**Late grab** (patch P62): a hand that closes on nothing keeps trying for `late_grab_time`
seconds while it stays closed, so closing a little before arriving works, on loose bodies and on
[handles](handles-and-joints.md) alike. Opening the hand, `drop_held_object()`, `enabled = false`
(as `GXDKHandFocus` does) and `cancel_late_grab()` end the wait, and what the hand held is never
taken again without closing it anew. A function of your game that uses the grip with the pickup on
calls `cancel_late_grab()` while it has it, as `GXDKLongReach` and the inventory hand do.

**A held object that goes away** (patch P63): the hand lets go on the next physics tick, with
`dropped` and the object's `dropped()` as usual, when the object leaves the tree or the physics
space (`PROCESS_MODE_DISABLED` on it or above it, with the default `disable_mode`), or when being
disabled with `DISABLE_MODE_MAKE_STATIC` turns a dynamic body static. With
`DISABLE_MODE_KEEP_ACTIVE`, or with the tree paused, it stays in the hand.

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

## Long reach: `GXDKLongReach` and `GXDKReachable` (fork issue #21)

Aim at a grabbable with a ray from the hand and take it with the grip from afar.
`player/interaction_functions/gxdk_long_reach.gd` (`GXDKHandAttachment`) goes as a child of the
`GXDKCollisionHand` (or `XRController3D`), next to its `GXDKPickup`; on a collision hand it is
placed like the `GXDKPointer` (middle metacarpal) and its ray points along its −Z.
`components/decorators/gxdk_reachable.gd` (`Node`) is the opt-in: only a `RigidBody3D` with an
enabled `GXDKReachable` child can be taken.

| `GXDKReachable` | Default | Note |
|---|---|---|
| `enabled` | true | |
| `mode` | `PULL` | `PULL`: it flies to the hand and the `GXDKPickup` grabs it (its `GXDKGrabPoint`, finger poses, `picked_up` signals and hooks). `HOLD_AT_RANGE`: it stays at its distance and follows the ray, turning with the hand. |
| `max_distance` | 0.0 | 0 uses the long reach's `max_distance`; otherwise the shorter of both. |

Static `GXDKReachable.get_reachable(body)`.

| `GXDKLongReach` | Default | Note |
|---|---|---|
| `enabled` | true | Off: no candidate, and a body being reached is let go. |
| `collision_mask` | `WORLD \| PICKABLE \| UI_POINTER` | What the ray hits. Walls hide what is behind; a pointable `Area3D` (a `GXDKUI2Din3D`) in front leaves no candidate, so the ray never reaches through a panel. Other areas are looked through. |
| `max_distance` | 5.0 m | |
| `aim_radius` | 0.05 m | Aim help: when the thin ray misses, a sphere of this radius cast along it still finds a small body. 0 turns it off. |
| `grab_action` | `"grip"` | The same as the pickup's. Thresholds 0.8 / 0.6 (`PRESS_ON`, `PRESS_OFF`). |
| `pull_speed` | 6.0 m/s | Speed of a pulled body; it slows down when close. |
| `arrive_distance` | 0.15 m | Distance from the `GXDKPickup` at which the body is handed to it. |
| `pull_timeout` | 2.0 s | A pulled body that does not arrive (blocked) is let go. |
| `range_action` | `""` | Optional `Vector2` action (a thumbstick): its Y brings a body held at range closer or pushes it away. |
| `range_speed` / `min_range` | 2.0 m/s / 0.3 m | |
| `show_ray` / `ray_color` | true / light blue | A thin ray to the candidate or to the body being reached. |
| `highlight_material` | null | Overlay on the candidate's meshes; null uses the kit's highlight (the pickup's). Honours `get_highlight_meshes()` and the `gxdk_no_highlight` group. |

Signals: `candidate_changed(body)` (null when none), `reach_started(body, mode)` and
`reach_ended(body, grabbed)` (`grabbed` is true when the pickup took it). API: `get_candidate()`,
`get_reached()`, `is_reaching()`, `get_mode()`, `get_pickup()`, `release()`; static
`reached_by(body)`.

How it behaves:

- **The pickup goes first:** no candidate while the `GXDKPickup` has something within reach or
  holds something. A body held by any pickup or reached by another hand is no candidate either.
- **Collision exceptions:** while a body is pulled or held at range it has the same exceptions as
  a grab by hand (with the player's body and with the hand); the pickup adds its own on arrival
  before the long reach removes its own. A `GXDKSnapZone` that held the body releases it; one that
  keeps it until a hand pulls it free (`grab_locked`, `pull_release_distance`, P51) makes it no
  candidate.
- **Release:** letting go of the grip during a pull lets the body fall with its speed; at range it
  is a throw. With the pickup's `grab_toggle`, a second press lets go. A
  [`GXDKGrabBehaviour`](#gxdkgrabbehaviour-locks-two-hand-scale-and-throw-fork-issue-27-patch-p24)
  on the body locks its axes at range too and tunes that throw.
- **Hand focus:** with a [`GXDKHandFocus`](hand-focus.md) on the hand it is the function
  `LONG_REACH`, after `GRAB` in the default `order`. Aiming at a reachable body turns the pointer of
  that hand off; while it pulls, the pickup stays on to receive the body.

Tested without a headset in `tests/test_long_reach`. **Pending validation in VR:** how the pull
speed, the aim help and the ray feel on the Quest, and throwing from range.

## What can be grabbed

| Body | Behaviour |
|---|---|
| `RigidBody3D` | Follows the hand with force and torque. Two-handed, according to `pivot_on_primary`. Locks, two-hand scale and throw tuning with a [`GXDKGrabBehaviour`](#gxdkgrabbehaviour-locks-two-hand-scale-and-throw-fork-issue-27-patch-p24). |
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

## `GXDKGrabBehaviour`: locks, two-hand scale and throw (fork issue #27, patch P24)

`components/decorators/gxdk_grab_behaviour.gd` extends `GXDKRigidBodyBehaviour`: put it on the
`RigidBody3D` (or `PhysicalBone3D`) **instead of** that node, and `pivot_on_primary` and
`grab_as_static_body` still apply. It acts while a `GXDKPickup` holds the body, or a
`GXDKLongReach` holds it at range; a body grabbed as static (climbing) is not affected. Without
this node everything behaves as upstream.

| Property | Default | Note |
|---|---|---|
| `lock_position` | none | Flags X, Y, Z (`Axis.X` = 1, `Y` = 2, `Z` = 4): these position axes keep their value from the moment of the grab. |
| `lock_rotation` | none | Flags X, Y, Z: these rotation axes (Euler, YXZ order) do not turn. All three: the object keeps its orientation. |
| `constraint_space` | `GRAB` | `WORLD` (world axes), `PARENT` (the parent `Node3D`'s, moving with it) or `GRAB` (the body's own axes when it was grabbed). |
| `two_hand_scale` | false | Held with two hands, moving them apart or together scales the body. |
| `min_scale` / `max_scale` | 0.5 / 2.0 | Limits, relative to the body as it was made. |
| `tune_throw` | true | When the last hand lets go the body leaves with the tuned velocity below; off, it keeps the velocity it had. |
| `throw_velocity_scale` | 1.0 | Multiplier of the throw velocity. |
| `throw_smoothing_frames` | 5 | Physics frames whose velocity is averaged (1: the last one). |
| `throw_angular_scale` | 1.0 | Multiplier of the spin on release (0: no spin). |
| `max_throw_speed` | 0 m/s | Top throw speed; 0 is no limit. |
| `throw_help_group` | empty | Throw help (fork issue #36): group of the `Node3D` targets a throw is bent towards. Empty: no help. |
| `throw_help_angle` | 15° | Largest angle between the throw and a target, seen along the gravity. |
| `throw_help_strength` | 1.0 | 0 does not bend the throw, 1 puts it on the target. |
| `throw_help_max_distance` | 15 m | Further targets are ignored. |
| `throw_help_min_speed` | 1 m/s | Slower releases are drops: no help. |

- **Locks:** the pickup passes the target it drives the body to through `constrain_target()`
  (patch P24), with each hand; `GXDKLongReach` does the same at range. A tray that stays level
  (`lock_rotation` X and Z), a piece that slides on a table (`lock_position` Y, `WORLD`), a dial
  that only turns. Collisions can still push the body off; the hand brings it back.
- **Two-hand scale:** the scale follows the distance between the hands from the moment the
  second one grabs. The direct children of the body are scaled around its origin (collision
  shapes, meshes, a model's root); `GXDKGrabPoint`, `GXDKSnapPoint` and `Marker3D` children only
  move. The hands keep their grab offsets, so a much bigger or smaller object looks held at the
  old points. Mass does not change. The scale stays after the release.
- **Throw:** the velocity comes from the body itself (the pickup drives it to the hand), sampled
  every physics frame while held. A body that a `GXDKSnapZone` holds or is about to take, or a
  frozen one, is left alone.
- **Cost (fork issue #87, KIT-51):** the node processes physics frames only while a `GXDKPickup`
  or a `GXDKLongReach` has the body, and on the frame after the last one lets go (the throw); a
  body nobody holds costs nothing per frame. They turn it on with `wake()`: the pickup when it
  takes the body (patch P45), the long reach when it starts (with `this_frame`, since it starts at
  priority -90, before the behaviour's -80, so that frame counts as before). It switches itself off
  once nothing has the body, and on entering the tree it runs one tick to decide.
- **Throw help:** the closest target of `throw_help_group` within the angle gets the velocity
  that reaches it **with the same speed** under the body's gravity (any direction), choosing the
  arc (flat or lob) closer to the thrown one; when it is too far for that speed, only the
  direction turns towards it. `throw_help_strength` mixes it with the thrown velocity. It also
  acts with `tune_throw` off (on the plain velocity) and on throws from range.

API: `constrain_target(target) -> Transform3D`, `is_held()`, `wake(this_frame = false)`,
`get_hold_scale()`,
`set_hold_scale(value)`, `reset_scale()`, `get_throw_velocity()` (what it would leave with now,
before the help), `find_throw_target(from, velocity)`, static
`aim_velocity(from, to, velocity, gravity)`. Signals: `scale_changed(scale)`,
`thrown(linear_velocity, angular_velocity)`, `throw_helped(target)`.

Tested without a headset in `tests/test_grab_behaviour` (also that physics processing is off
while nothing holds the box and on while a hand or the long reach does, through a release and a
second grab). **Pending validation in VR:** which
throw multiplier and smoothing feel right on the Quest, how a scaled object looks in the hand, and
whether the throw help feels fair (angle and strength).

## Finger poses

- `GXDKFingerPoses` (`Resource`): per finger, `*_enabled`, `*_spread` and three curls. The thumb
  uses `thumb_spread` (on X, towards the palm), `thumb_metacarpal_curl` (on Z, across it) and two
  curls, plus `thumb_metacarpal_twist` (about the metacarpal itself, positive turning the pad
  towards the fingers; patch P35, default 0). At rest, the tip of the GXDK thumb falls about 8 cm outwards.
- `GXDKFingerPosesModifier3D` applies a pose to a skeleton.
- `GXDKHandPose` (`Node3D`): a pose per action (`pose_action`).

## Snap

- `GXDKSnapPoint`: a marker without properties, child of the object.
- `GXDKSnapZone`: `radius`, `require_group` / `exclude_group` (body group), `detection_mask`,
  magnet effect, `captured` / `released` signals, and an editor gizmo. A hand that grabs the
  captured body takes it out, unless the zone keeps it
  ([pull to release](#pull-to-release-pieces-torn-off-by-hand-fork-issue-95-patch-p51)).
- Snap point group filters (since `99652f8`/`ea4030c`): `require_snap_point_group` /
  `exclude_snap_point_group` (`String`, empty by default). With `require_snap_point_group`, a body
  without a `GXDKSnapPoint` is not accepted.
- `get_captured_node() -> PhysicsBody3D` returns the captured body (since `825288d`).
- When capturing and releasing, the zone calls `captured(zone)` / `released(zone)` on the body if
  it has those methods, before emitting its signals (since `825288d`).

### Snap zone improvements (fork issue #26, patch P21)

| Property | Default | Note |
|---|---|---|
| `initial_body` | null | A body captured when the zone starts (deferred, once everything is in the tree), by its first `GXDKSnapPoint` that passes the snap point group filters, or by its origin. |
| `recapture_delay` | 0.0 s | Seconds during which a body that left the zone (taken out by a hand or `release_captured_body()`) is neither pulled by the magnet nor snapped again, so the player can take it out without fighting it. 0 keeps GXDK's behaviour (snapped again at once); 0.5–1 s is a good start. |
| `show_preview` | false | While a held body is in range (the hand holds it, or a `GXDKLongReach` pulls or holds it), a ghost made of its visible meshes shows where it will snap. |
| `preview_material` | null | The ghost's material; null uses a translucent unshaded blue. |

API: `get_preview()` (the ghost while it shows, else null), `get_recapture_wait(body)` (seconds
left), `is_initial_capture()` (true while it holds the body `initial_body` placed, until it is
released: `GXDKCues` plays no `SNAPPED` for it when the scene loads). A body being moved by a `GXDKLongReach` is treated like a held one: it is not snapped while
it flies past or is held at range, and the preview shows.

**Key and lock pairs** with the snap point group filters: put the key's `GXDKSnapPoint` in a group
(`key_red`) and set `require_snap_point_group = "key_red"` on the lock's zone. Only a body with a
snap point in that group snaps, by that point; a body without snap points is refused too. To keep
one key out of every other lock, give the other zones `exclude_snap_point_group = "key_red"`. The
body groups (`require_group`, `exclude_group`) filter by the whole body instead, for example any
"battery" in a charger. With `captured` on the zone (or `captured(zone)` on the body) the game
opens the door.

**Snap points added by code were not used before this patch:** the zone looked for them with
`find_children("*", "GXDKSnapPoint", false)`, whose `owned` argument defaults to true and skips
nodes without an owner (`find_children()` does match a `class_name`; snap points saved in a scene
have an owner and were found). So a body whose snap points were added by code snapped by its
contact point, and with `require_snap_point_group` it was refused. Since P21 the zone takes its
direct `GXDKSnapPoint` children, owned or not.

Tested without a headset in `tests/test_snap_zone`. **Pending validation in VR:** how the ghost
looks and whether the default delay is comfortable when taking an object out.

### Pull to release: pieces torn off by hand (fork issue #95, patch P51)

For a piece fixed in place that the player grabs and has to tear off (a welded panel, a plank
nailed to a wall, a cartridge stuck in a socket): put it in a `GXDKSnapZone` (usually with
`initial_body`) and tell the zone to keep it when a hand grabs it. By default GXDK releases a
captured body as soon as a `GXDKPickup` grabs it; these properties change that, and their defaults
keep GXDK's behaviour.

| Property | Default | Note |
|---|---|---|
| `grab_locked` | false | A hand can grab the captured body, but it does not leave the zone (still welded): the hand stays on it, the body does not move, nothing reports progress and the player does not climb it (a frozen body is normally a handhold; here it is not). |
| `pull_release_distance` | 0.0 m | Metres the hand has to pull the body it grabbed before the zone lets it go, **into the same hand**, which goes on holding it as a dynamic pickup (no grab again, its grab point and finger poses stay). Letting go earlier leaves it captured. 0 releases it at once, as GXDK does (unless `grab_locked`). |
| `pull_direction` | `(0, 0, 0)` | In the zone's space, the only direction of the pull that counts (for a panel, its outward normal: pushing it into the wall or sliding the hand sideways does nothing). Zero counts the pull in any direction. |
| `pull_follow` | 0.02 m | How far the body gives way towards the pull before it comes free, growing with the pull (`pull_follow × fraction`, at 0.5 m/s); it goes back to its place when the hand lets go. Only for a frozen capture: with a joint (the zone's parent is a physics body) it does not move. |
| `pull_hands_required` | 1 | Hands that have to hold the body for the pull to count: 1 (any hand, as in P51) or 2 (both, for a big piece; fork issue #96, P52). See [both hands](#both-hands-fork-issue-96-patch-p52). |

Signals: `pull_started(body, pickup)` (a hand grabbed it; also while `grab_locked`, for a "stuck"
sound), `pull_progress(body, fraction)` (0 to 1 of `pull_release_distance`, only while not locked;
it goes back to 0 when the hand lets go or the zone is locked again), `pull_stopped(body)` (the hand
let go before it came free) and the usual `released(body)` when it comes free. API:
`keeps_grabbed_body()` (true with `grab_locked`, a `pull_release_distance` or
`pull_hands_required` 2), `get_pull_pickup()` (the first hand that grabbed it),
`get_pull_pickups()` (every hand holding it, in the order they grabbed it) and
`get_pull_fraction()`.

How it behaves:

- **The pull** is how far the hand's controller has moved since it grabbed, measured against where
  it would hold the body in its place: turning the wrist does not count, walking back does.
- **Unlocking while held** (the weld cut with the hand on it): the pull keeps counting from the
  grab, so if the hand is already far enough the body comes free at once. With
  `pull_release_distance` 0 it comes free as soon as `grab_locked` goes off.
- **Two hands on a one-hand zone:** the first hand pulls; the second holds it too. If the first
  lets go, the second pulls from where it is (the fraction goes back to 0). To require both hands,
  see below.
- **Long reach:** `GXDKLongReach` does not take a body from a zone that keeps it: the hand has to be
  on it.
- **After it comes free** it is a normal body: it collides with the world and, once dropped, with
  the player's body (`PICKABLE` is in `PLAYER_BODY_MASK`), so a panel left in a doorway blocks it.
  The zone may snap it back if it is dropped in range: give it a `recapture_delay`, turn the zone's
  `enabled` off on `released`, or filter with `require_group`.
- **Haptics:** a `GXDKCues` on the body or on the zone plays `PULL` every `pull_steps` (8) of the
  pull, stronger as it goes (`pull_amplitude`), and `UNSNAPPED` when it comes free
  ([cues](cues.md)).
- **Desktop simulator:** the same, moving the simulated hand away with the mouse while it grips.

#### Both hands (fork issue #96, patch P52)

For a big piece (a hatch, a door, a large plate), `pull_hands_required = 2` makes the zone wait for
both hands:

- **One hand alone** holds it, but the pull does not count and the body does not give way. The zone
  emits `pull_needs_more_hands(body, held, required)` (1 of 2) when that hand grabs it, when the
  other hand lets go, and again each time the lone hand pulls the whole `pull_release_distance`
  (at least 5 cm) since the last time: the moment for a voice line ("it needs both hands"). A
  `GXDKCues` on the body or the zone plays `PULL_NEEDS_HANDS`, a double pulse
  (`pull_needs_hands_amplitude` 0.8, `pull_needs_hands_gap` 0.15 s), unlike the rising `PULL` ones
  ([cues](cues.md)).
- **With both hands** the pull counts from the moment the second hand grabs, and it is the
  **smaller** of the two hands' pulls along `pull_direction` (without a direction, the smaller of
  their lengths): one hand cannot do the work of both. `pull_progress` reports it and the `PULL`
  pulses reach both hands.
- **Letting go with one hand** puts the progress back to 0 and the body back in its place; the hand
  that stays gets `pull_needs_more_hands` again. When both hands hold it again, the pull counts
  afresh. `pull_stopped` is only emitted when the last hand lets go.
- **When it comes free** both hands go on holding it as a normal two-hand dynamic pickup: the
  first hand that grabbed it is the primary, the other the secondary, with no grab again.
- **`grab_locked` comes first:** while locked nothing progresses and no "more hands" signal or cue
  is given, whatever the number of hands. Unlocked with one hand on it, that hand is told at once.
- With `pull_release_distance` 0 the zone still keeps the body, and lets it go as soon as both
  hands hold it.
- **Desktop simulator:** grab with each hand (`Tab` and `G` for each), press `L` (linked hands: the
  other hand moves with the active one) and pull both with the wheel
  ([desktop simulator](desktop-simulator.md)).

```gdscript
@onready var zone: GXDKSnapZone = $HatchZone  # initial_body = the hatch

func _ready() -> void:
	zone.pull_release_distance = 0.15
	zone.pull_direction = Vector3.BACK
	zone.pull_hands_required = 2
	zone.pull_needs_more_hands.connect(func(_body: PhysicsBody3D, _held: int, _required: int) -> void:
		$Voice.play())  # "I need both hands for this one"
```

A welded panel, unwelded by the game:

```gdscript
@onready var zone: GXDKSnapZone = $PanelZone  # initial_body = the panel

func _ready() -> void:
	zone.grab_locked = true
	zone.pull_release_distance = 0.15
	zone.pull_direction = Vector3.BACK  # the panel's outward normal, in the zone's space
	zone.released.connect(func(_body: Node) -> void: zone.enabled = false)

func on_weld_cut() -> void:
	zone.grab_locked = false
```

Tested without a headset in `tests/test_snap_zone_pull` (one hand, and both hands on a wide panel)
and in the showroom's `PullPanel` station (its wide panel needs both hands).
**Pending validation in VR:** whether 15 cm and the 2 cm give feel right, the pulses, and the double
pulse of a lone hand on a two-hand piece.

### The captured body is written only when it moves (fork issue #87, patch P45)

Without a joint (the zone's parent is not a physics body), the zone puts the captured, frozen body
at its place in `_process()`. It used to write the body's `global_transform` every frame, which
pushes the body to the physics server and wakes what touches it. Since P45 it writes it only when
that place changes (the zone moved) or when the body is no longer where the zone last left it
(something else moved it: it is put back, as before). A still zone costs one comparison per frame,
and bodies resting against a snapped one can fall asleep: in the showroom the blue key next to the
lock that holds the red key now sleeps. Tested in `tests/test_idle_work`.
