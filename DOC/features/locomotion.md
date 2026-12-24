# Locomotion

> **When to read:** you add or tune the player's movement.
> **Sources:** `player/components/gxdk_locomotion_handler.gd`, `player/movement_providers/`,
> `player/teleport_function/gxdk_teleport.gd`, `player/teleport_function/gxdk_teleport_spot.gd`
> (patch P22), `effects/vignette/`, `tests/test_teleport_targets.gd`, `tests/test_walk_movement.gd`,
> `tests/test_comfort_vignette.gd`, `tests/test_locomotion_control.gd`, `tests/test_mantle.gd`,
> `tests/test_world_pull.gd`, `tests/test_gravity_direction.gd`, `tests/test_body_slope_and_turn.gd`,
> `player/components/gxdk_seat_anchor.gd`, `tests/test_floor_rest.gd`, `tests/test_body_hold.gd`
> (patches P53 to P57),
> `player/components/gxdk_physical_movement_handler.gd`, `effects/fade/` and `tests/test_head_in_wall.gd`
> (patch [P49](../changes/core-patches.md#p49--head-in-a-wall-push-back-or-a-fade-with-an-arrow-to-black-or-to-the-real-world)); patches
> [P20](../changes/core-patches.md#p20--gxdklocomotionhandler-one-movement-at-a-time) and
> [P27](../changes/core-patches.md#p27--gravity-in-any-direction-the-up-direction-turning-over-and-the-raycast-body); decision
> [KIT-08](../changes/decisions.md#the-forks-own-decisions-kit-n). Architecture:
> [player-rig.md](../architecture/player-rig.md).

## `GXDKDirectMovement` (`GXDKMovementProvider`)

| Property | Default | Note |
|---|---|---|
| `movement_action` | `"primary"` | Change it if your action map uses another name (for example `"move"`). |
| `forward_movement_speed` | 5.0 m/s | |
| `strafe_movement_speed` | 0.0 | No sideways movement unless you set it. |
| `movement_acceleration` | 15.0 | |
| `rotation_speed` | 90°/s | Only with `rotation_step_angle = 0`. |
| `rotation_step_angle` | 0 | 0 = smooth turning; > 0 = snap turns of that angle. |

## Custom provider

```gdscript
class_name MyMovement
extends GXDKMovementProvider

func _process_locomotion(delta: float) -> void:   # no super(); it is not virtual yet
	var body := _character_body
	# Only adjust body.velocity (X/Z). Gravity and move_and_slide() are done by
	# GXDKLocomotionHandler.
	if _locomotion_handler.is_on_floor():
		pass
```

- It is enabled and disabled with `enabled`.
- `priority` (0) and `pauses_for_others` (true): it pauses while another node with a higher
  priority has control, and while `locomotion_enabled` is off. `take_control()` /
  `release_control()` to move the player alone (a cutscene, a vehicle, a mantle);
  `has_control()` and `is_paused()` to ask. See
  [one movement at a time](#one-movement-at-a-time-patch-p20).
- `_get_configuration_warnings()` warns if the `CharacterBody3D` ancestor or the handler is
  missing.
- A complete example: [`GXDKWalkMovement`](#gxdkwalkmovement-gxdkmovementprovider), below.

## `GXDKWalkMovement` (`GXDKMovementProvider`)

`player/movement_providers/gxdk_walk_movement.gd`
([KIT-08](../changes/decisions.md#the-forks-own-decisions-kit-n)). Two-stick walking, for scenes
on the ground (2026-11-28). It goes **as a child of the
player's `CharacterBody3D`**, next to the `GXDKLocomotionHandler`. It does not need to hang from a
hand: it reads the controllers from the `XRServer` hand trackers (`left_hand`, `right_hand`), so
it works without `XRController3D` nodes and with the [desktop simulator](desktop-simulator.md)
(`W A S D` the left stick, arrows the right one).

| Stick | What it does |
|---|---|
| Walk stick (`move_hand`, left) | Forwards, backwards and sideways, only with the feet on the ground. Releasing it stops dead; in the air it keeps the velocity. With the stick at rest it only takes away the speed walking gave: a knockback from the game, the momentum of `GXDKWorldPullMovement` (`keep_momentum`) or sliding down a slope steeper than the body's `wall_min_slide_angle` (15°) are left to the handler's floor friction (`drag_factor`). |
| Turn stick (`turn_hand`, right), X axis | Snap turn (one step per push: release below `release_threshold` for the next) or smooth turn, around the body's axis, which in GXDK is under the neck. |
| Turn stick, Y axis | Up jumps (`jump_enabled`), down toggles crouching (`crouch_enabled`). Each once per push. Crouching only lowers the speed: the camera height comes from the headset. |

### Properties

| Group | Property | Default | Note |
|---|---|---|---|
| | `enabled` | true | From `GXDKMovementProvider`. |
| Input | `move_action` / `turn_action` | `"primary"` | `Vector2` action of the action map. They can be the same because they belong to different hands. |
| | `move_hand` / `turn_hand` | `LEFT` / `RIGHT` | `Hand` enum. Swap them for left-handed players. |
| | `move_dead_zone` | 0.15 | Radial; above it, the speed is spread from 0 to 1. |
| | `press_threshold` / `release_threshold` | 0.6 / 0.3 | Thresholds of the turn stick. |
| Movement | `forward_speed` | 2.5 m/s | |
| | `backward_speed` | 2.0 m/s | |
| | `strafe_speed` | 2.0 m/s | |
| | `acceleration` | 0 | 0 = instant start and stop. |
| | `move_direction` | `BODY` | `BODY` (the body, which in GXDK turns with the head: where you look) or `CONTROLLER` (where the walk controller points, `aim` pose, horizontally). |
| Turning | `turn_mode` | `SNAP` | `SNAP`, `SMOOTH` or `NONE`. |
| | `snap_turn_angle` | 30° | Only with `SNAP`. |
| | `smooth_turn_speed` | 90°/s | Only with `SMOOTH`, with the stick fully pushed. |
| Jump and crouch | `jump_enabled` | false | |
| | `jump_velocity` | 4 m/s | Height v² / 2g: about 0.8 m with Earth gravity (0.78 m measured with the prefab); 3.1 m/s ≈ 0.5 m, 2.4 m/s ≈ 0.3 m (0.28 measured). For a height h, v = √(2gh). |
| | `keep_jump_impulse` | true | Keeps the impulse while `GXDKRaycastBody` still reports the floor (see below). Since P53 the raycast body no longer brakes the jump, so off changes nothing (4 m/s rise 0.78 m either way); with the raycast body's `compensate_gravity` off it brakes it again and off gives 0.27 m, as before RC13. |
| | `crouch_enabled` | false | Turning it off stands the player up. |
| | `crouch_speed_factor` | 0.5 | |

Public variables: `crouched` (can be set from the game's code; emits `crouch_changed`) and
`speed_multiplier` (1 = normal; to slow the player with an effect, a zone or a cutscene). Signals: `snap_turned(angle)` (radians, positive to the left), `jumped`,
`crouch_changed(is_crouched)`. Method `get_desired_velocity()`: the horizontal velocity the stick
asks for, in world space, without applying it. Configuration warnings if both sticks are the same
or `release_threshold` is not lower than `press_threshold`.

**Jumping and `GXDKRaycastBody`.** The PID with which `GXDKRaycastBody` holds the body to the floor
brakes the rise while the body is still near the floor (the handler still reports "on floor"):
before P53, with the impulse alone, 4 m/s rose 0.27 m. `GXDKWalkMovement`
keeps the jump velocity without braking (ballistic, subtracting gravity) until the handler stops
reporting floor or there is a ceiling. For that it must go **after** `GXDKRaycastBody` among the
body's children; in the prefab, any added node already is. With `keep_jump_impulse` off it does
not, for a game whose jump was tuned against the braked height (#55).

### Defaults and comfort

- **Speed:** 2.5 m/s forwards and 2 backwards and sideways, a bit above a brisk walk (1.4 m/s). Backwards and sideways cause more sickness, so they are slower.
- **No acceleration:** what makes VR sickening is accelerating (the inner ear does not feel it),
  so it starts and stops dead. With `acceleration` > 0 it is smoother, at the cost of comfort.
  Stopping only brakes walking's own speed (what is left of it along its direction), never a
  speed that comes from elsewhere. Before 2026-12-02 it set the horizontal speed to 0 every frame
  on the floor with the stick at rest, which cancelled knockbacks, a pull's momentum and slope
  sliding: on a 15°–45° slope the idle player now slides down, as with upstream's
  `GXDKDirectMovement` (raise the body's `wall_min_slide_angle` to keep it still).
- **30° snap turn:** it is the most comfortable for most people, so it is the default and smooth
  turning is an option (for example in a settings menu). One step per push, so holding the stick
  does not chain turns.
- **Jump and crouch off:** jumping with the stick makes many people sick and crouching changes
  the meaning of the stick. They are enabled per game.
- **Vignette:** separately, with [`GXDKComfortVignette`](#comfort-vignette-gxdkcomfortvignette) on
  the camera.

### Cost

It reads the sticks from the `XRServer`'s controller trackers, looked up again only when the
server adds, removes or updates a tracker (`XRServer.get_trackers()` builds a `Dictionary` on
every call).

### Checked

`tests/test_walk_movement.tscn` (2026-11-28, Godot 4.7.2, without a headset, with the simulator and
the `gxdk_character_body_3d.tscn` prefab): with the simulator keys, in half a second it walks
1.21 m forwards (1.25 expected), 0.97 backwards and 0.97 sideways (1.0 expected), with no drift
(2 mm) and stops within a couple of frames on release; crouched, 0.60 m (0.625). The held right
arrow gives a single −30° step and the left one undoes it; smooth turning turns 90.0° in one
second. The jump rises 0.78 m only once with the arrow held and comes back to the floor; at
2.4 m/s it rises 0.28 m, and without `keep_jump_impulse` 4 m/s rise 0.78 m too since P53 (0.27 m
with `GXDKRaycastBody.compensate_gravity` off, as before). Walking
three seconds against a wall, the body stays 0.30 m from its face and the camera 0.20 m: they do
not go through. **Pending validation on the headset:** the comfort of the speeds and the turn,
jumping with the GXDK body and how stopping dead feels. On 2026-12-02: a 3 m/s knockback with the
stick at rest keeps 2.43 m/s two frames later and slides 0.45 m until the floor's friction stops
it (before, walking cancelled it on the next frame); the walking figures did not change.

## `GXDKMantleMovement` (`GXDKMovementProvider`)

`player/movement_providers/gxdk_mantle_movement.gd` (fork issue
[#29](https://github.com/lone101/godot-xr-development-kit-advance/issues/29), 2026-12-01). Climbing
up over a ledge. While a hand climbs (a `GXDKPickup` holds a static handhold: a `StaticBody3D`,
or a [`GXDKHandle`](handles-and-joints.md#climbing-when-locked) with `climb_when_locked`) and the
player pulls the body up until the head is `head_above_ledge` above a walkable top surface next to
that hand, it checks that the body fits up there (`GXDK.check_body_collision()`), the hands let go
and it puts the player on top: behind a short fade (`FADE`, the default) or with a smooth move
(`SMOOTH`: up to the ledge's height, then forwards).

It goes as a **child of the `CharacterBody3D`, after `GXDKRaycastBody`** (it warns in the editor
otherwise). It is built on [one movement at a time](#one-movement-at-a-time-patch-p20): it takes
control with `priority` 30 while it moves the player, so climbing (10), a teleport (20) and
walking (0) pause, and it releases it at the end. It only looks for a ledge while climbing has
control. If it pauses anyway in the middle (a node above 30 takes control, or `locomotion_enabled`
or its `enabled` goes off, for a menu or a cutscene), it finishes at once: the player is put on
top, the fade is cleared and `mantle_finished` is emitted, so the screen is never left dark with
the player hanging (before, the fade stayed where it was until locomotion came back). While
climbing it finds the body's pickups and camera once, and again only when a node enters or leaves
the body ([`GXDKSubtreeWatcher`](../architecture/physics-and-utilities.md#watching-a-subtree-gxdksubtreewatcher)).

How it finds the ledge: from the climbing hand, `ledge_depth` further from the body, a ray goes
down from `max_ledge_above_hand` above the hand to `max_ledge_below_hand` below it; it has to hit
a surface no steeper than the body's `floor_max_angle`. If the ray starts inside the wall (the
wall goes on up), there is no ledge. The body lands on that point and then rests on it the way
`GXDKRaycastBody` holds it on any floor (on the surface since P53; 0.2 m below it before RC13).

| Group | Property | Default | Note |
|---|---|---|---|
| | `mode` | `FADE` | `FADE` or `SMOOTH`. |
| | `priority` | 30 | From `GXDKMovementProvider`, set in `_init()`. |
| Ledge | `head_above_ledge` | 0.3 m | How high above the top surface the head (camera) must be pushed. |
| | `max_ledge_above_hand` | 0.5 m | A handhold on the wall below the edge. |
| | `max_ledge_below_hand` | 0.3 m | |
| | `ledge_depth` | 0.4 m | How far past the hand the player lands. |
| | `require_group` | empty | Only handholds in this group mantle (empty: all). |
| | `exclude_group` | `gxdk_no_mantle` | Handholds in this group never mantle: optional per surface. |
| Motion | `fade_duration` | 0.15 s | Fade out and fade in (`FADE`). |
| | `move_duration` | 0.5 s | `SMOOTH`. |
| | `fade_layers` | 2 | Like `GXDKEffectFade`: the spectator does not see it. |

Signals `mantle_started(target)`, `mantle_finished(target)` and `mantle_blocked(target)` (once per
attempt when there is a ledge but the body does not fit; `target` is where the feet would go).
Methods: `is_mantling()`, `find_ledge(pickup)` (the landing point next to that climbing hand, or
null), `mantle_to(target, handhold = null)` (from the game, for example with a button; false if it
does not fit) and `get_last_handhold()` (fork issue #101, patch P57): the node the hand held when
the last mantle started (the climbing pickup's `get_picked_up()`, or the `handhold` given to
`mantle_to()`; null if none), so the game knows which ledge or object the player climbed from. It
is set before `mantle_started` and kept after `mantle_finished`.

Tested with `tests/test_mantle` (2026-12-01, without a headset, with the simulator): the right hand
grabs the top edge of a 1.5 m block and goes down 40 cm, which pushes the body up while climbing.
With `FADE` and with `SMOOTH` the mantle starts once, the body ends on the block 0.4 m past the
edge resting as on the ground (1.500 m since P53; 1.308 m before), `get_last_handhold()` is the block, the hand has let go and
nobody keeps control. With a ceiling 1.2 m above the ledge it reports `mantle_blocked` once and does
not move; a block in `gxdk_no_mantle` does not mantle. Turning `locomotion_enabled` off during the
fade (at 0.11) clears it and puts the player on the block with `started` and `finished`
(2026-12-02; before, the fade stayed at 0.11 and the player fell). **Pending on the headset:** whether pushing
the head 0.3 m above the edge feels natural, the comfort of `SMOOTH`, and the settling of the body
on the ledge at the end of the fade.

## `GXDKWorldPullMovement` (`GXDKMovementProvider`)

`player/movement_providers/gxdk_world_pull_movement.gd` (fork issue
[#34](https://github.com/lone101/godot-xr-development-kit-advance/issues/34), 2026-12-02). Moving
by pulling the world with the hands: holding the grip with an **empty hand** anchors that hand to
the world, and moving the hand moves the player the other way, like pulling a rope. Pulling up or
down lifts or lowers the player, who floats while pulling (zero gravity, swimming, flying games).

- **Two hands:** the player follows the midpoint between them and, with `two_hand_turn`, turns
  around its up axis when the hands turn around each other (around that midpoint). With
  `two_hand_scale`, spreading the hands makes the world bigger (`XROrigin3D.world_scale` goes
  down) and closing them makes it smaller, between `min_world_scale` and `max_world_scale`; the
  distance is measured on the raw tracker poses, so the scale does not feed back on itself.
- **Grabbing wins:** a hand whose `GXDKPickup` holds something (climbing a handhold included), or
  has something to grab when the grip is pressed (`get_closest_body()`), does not pull. The same
  with the hand's
  [`GXDKLongReach`](grab-and-snap.md#long-reach-gxdklongreach-and-gxdkreachable-fork-issue-21): while it reaches a body, or when it has a
  candidate on its ray as the grip is pressed, the grip is the long reach's (both use `grip` by
  default). A pull only starts on a new press of the grip, so a hand that lets go of a handhold
  with the grip still held does not start pulling.
- **Cost:** it finds the hands, their pickups and long reaches and the `XROrigin3D` once, and
  again only when a node enters or leaves the body ([`GXDKSubtreeWatcher`](../architecture/physics-and-utilities.md#watching-a-subtree-gxdksubtreewatcher)),
  not every physics frame.
- **One movement at a time:** it goes as a child of the `CharacterBody3D` and takes control with
  `priority` 5 while it pulls, so walking (0) pauses; climbing (10), a teleport (20) and a mantle
  (30) pause it, and after a pause it anchors again where the hands are (no jump).
- **Comfort:** it moves the `XROrigin3D` like any other provider, so the
  [comfort vignette](#comfort-vignette-gxdkcomfortvignette) reacts to it without wiring. By
  default the player stops dead on letting go (`keep_momentum` off).
- **Gravity:** "up" is the body's up, so it works on walls and planets too
  ([gravity in any direction](#gravity-in-any-direction-fork-issue-35-patch-p27)).

It reads `grip_action` from the player's `GXDKCollisionHand`s (`get_input()`), so it works with
controllers, with tracked hands when the grip is set from code (`set_virtual_input()`), and with
the desktop simulator's locked grip (`G`).

| Group | Property | Default | Note |
|---|---|---|---|
| | `priority` | 5 | From `GXDKMovementProvider`, set in `_init()`. |
| Input | `grip_action` | `"grip"` | `float` or `bool` action of the collision hands. |
| | `grip_threshold` | 0.7 | For a `float` action. |
| | `left_hand`, `right_hand` | true, true | Which hands pull. |
| Movement | `move_vertically` | true | Off: the pull only moves the player across its up axis and gravity keeps acting (pulling along the ground). |
| | `cancel_gravity` | true | With `move_vertically`, the player floats while pulling. |
| | `max_speed` | 10 m/s | |
| | `keep_momentum` | false | On letting go, keep the pull's speed (a throw). |
| Two hands | `two_hand_turn` | true | |
| | `two_hand_scale` | false | |
| | `min_world_scale`, `max_world_scale` | 0.25, 4.0 | Limits of the scale. |

Signals `pull_started(hands)` (when a pull starts and when a hand joins or leaves it, with 1 or 2)
and `pull_ended`. Methods: `is_pulling()`, `get_pulling_hands()` and `stop_pull()` (the hands have
to press the grip again).

Tested with `tests/test_world_pull` (2026-12-02, without a headset, with the simulator): one hand
pulled back 50 cm moves the player 0.50 m forwards with the pull in control, and letting go stops
it dead and gives control back; pulling down 40 cm lifts it 0.400 m and it falls back to the floor
on letting go (with `move_vertically` off it does not rise); both hands turned 30° around their
midpoint turn the player −30.0°; hands spread to 1.5 times their distance give a world scale of
0.667, and to 3 times stop at the 0.6 limit; a hand on a bar climbs and does not pull; a grip
while the hand's long reach has a candidate reaches it and the player does not move (before the
fix the same grip also pulled 0.3 m), and without a candidate the grip pulls. **Pending on
the headset:** the comfort of floating and of the two-hand turn, the right `grip_threshold`, and
how scaling the world feels.

## Comfort vignette: `GXDKComfortVignette`

`effects/vignette/` (new fork class, issue
[#8](https://github.com/lone101/godot-xr-development-kit-advance/issues/8)). It darkens the edge of
the view while the player moves or turns **with artificial locomotion**. It goes **as a child of
the `XRCamera3D`** and is wired to nothing: every physics frame it measures how much the
`XROrigin3D` moves and turns (what `GXDKWalkMovement`, `GXDKDirectMovement` or a custom provider
move), applied to the point of view. Walking for real around the room does not turn it on.

| Property | Default | Use |
|---|---|---|
| `enabled` | `true` | Off, it stays at 0 (for a comfort option in the menu). |
| `max_intensity` | 0.8 | How far it closes. |
| `radius`, `softness` | 0.55, 0.3 | Clear opening at intensity 1 (1 = edge of the view) and gradient width. |
| `color`, `layers` | black, layer 2 | Like `GXDKEffectFade`: the spectator does not see it. |
| `speed_start`, `speed_full` | 0.3 and 2.5 m/s | Speed ramp: nothing below, maximum from there on. |
| `turn_start`, `turn_full` | 20 and 120 °/s | Smooth turn ramp. |
| `snap_angle`, `snap_flash` | 10°, 0.6 | A bigger turn in a single frame (snap turn) gives a flash that fades by itself. |
| `teleport_distance` | 1 m | A bigger jump in one frame is a teleport and does not count. |
| `attack`, `release` | 6 and 2 per second | How fast it rises when starting and falls when stopping. |
| `origin_path` | empty | The `XROrigin3D`; empty, the first one among the parents. |

Methods and signal: `add_impulse(amount)` (a flash from the game, for example when pushed),
`get_last_motion()` (measured speed and turn) and `intensity_changed(intensity)`. It draws a quad
in clip space, like the GXDK fade, that covers each eye; it is only visible with intensity above
0, so at rest it costs nothing. Tested with `tests/test_comfort_vignette` (walking, stopping,
walking for real, snap turn, smooth turn and teleport, with an optional screenshot). Pending on the
Quest: whether the defaults are comfortable.

## `GXDKTeleport` (`GXDKHandAttachment`)

- Input: `teleport_action` = `"primary_click"`, `teleport_action_mode` Toggle/Hold,
  `rotate_action` = `"primary.x"` (sub-axis of a `Vector2` action), `max_rotation_speed`.
- Target: `can_color`, `can_not_color`, `no_target_color`, `max_target_angle` (15°).
- Physics: `collision_mask`, `raycast_angle` (30°), `raycast_max_distance` (4 m), `fade_duration`.
- Signals `teleport_started`, `teleport_cancelled`, `teleport_done`; statics
  `register_on_teleport(callable)` / `unregister_on_teleport(callable)`.
- While it fades (`fade_duration` out and in), a press of `teleport_action` and its release are
  ignored (patch P31): a new aim then would be broken when the fade ends.
- While it aims, it turns off (`enabled = false`) the `GXDKMovementProvider`s under its parent
  (its hand) and turns them back on when the aim ends, including those the game added by code
  (patch P32, fork issue #61). Those elsewhere on the body pause through
  `GXDKLocomotionHandler.teleport_priority` (P20).
- With hand tracking it aims along the hand's aim ray (`follow_hand_aim`, patch P25), and a
  hand pose can press its `teleport_action` ([tracked hands](tracked-hands.md#gxdkhandshape-resource)).
- Spots and areas (patch P22, fork issue #28): `aim_mode`, `spots_only`, `allow_group`,
  `forbid_group`, `forbid_mask`, and `get_aimed_spot()`, `get_last_spot()`,
  `get_target_transform()`, `can_teleport()`. See
  [teleport targets](#teleport-targets-spots-and-no-go-areas-fork-issue-28-patch-p22).
- **Locomotion off (patch P56, fork issue #100):** with `follow_locomotion_enabled` (default false,
  as before) it does not aim while `GXDKLocomotionHandler.locomotion_enabled` is off, and an aim
  in progress is cancelled when it goes off. While the handler holds the body
  ([holding the body](#holding-the-body-patch-p55)) it never aims, whatever that property says.
- **Patch P17:** while `enabled` is false the button does nothing, and disabling it during a
  teleport cancels it for good (before, a click while disabled was remembered and the teleport
  started when it was enabled again). [`GXDKHandFocus`](hand-focus.md) turns it off while the hand
  holds something.

## Teleport targets: spots and no-go areas (fork issue #28, patch P22)

**`GXDKTeleportSpot`** (`Node3D`, `player/teleport_function/gxdk_teleport_spot.gd`): a fixed place
to arrive at. When a teleport aims within `radius` of it, the target jumps to it: the player
arrives on its position facing its −Z, and the rotate input does nothing while `fixed_facing`.
It shows a disc with an arrow on the floor, in `aimed_color` while aimed at.

| Property | Default | Note |
|---|---|---|
| `enabled` | true | |
| `radius` | 0.4 m | Distance from the aimed point at which the target jumps to the spot. |
| `fixed_facing` | true | Arrive facing the spot's −Z; false lets the rotate input turn it. |
| `show_marker` | true | Disc and arrow, also in the editor. |
| `color` / `aimed_color` | translucent blue / green | |

Signals `aimed_changed(aimed)` and `teleported_here(teleport)`. API: `get_arrival_transform(up)`,
`is_aimed()`; statics `get_spots()`, `find_spot(point)`.

**On `GXDKTeleport`** (inspector group "Spots and areas"):

| Property | Default | Note |
|---|---|---|
| `aim_mode` | `ARC` | `ARC`: the ray drops `raycast_angle` below the hand and is drawn as an arc (as before). `LINE`: the ray goes straight along the hand and the ribbon is straight (`arc_height` 0 in `shaders/teleport_arc.gdshader`). |
| `spots_only` | false | Only a `GXDKTeleportSpot` is a valid target. |
| `allow_group` | `""` | If set, only a surface in this group, or a point inside an `Area3D` in this group, is valid. |
| `forbid_group` | `"gxdk_no_teleport"` | A surface in this group, or a point inside an `Area3D` in this group, is not valid. |
| `forbid_mask` | 0 | Surfaces on these layers are not valid (they must be in `collision_mask` too, so the ray stops on them instead of going through). |

A spot is always valid if the player fits there (it skips the groups and layers). The areas are
found with a point query 5 cm above the target, so an `Area3D` needs no monitoring and can be on
any layer. An invalid target is drawn in `can_not_color` and a click cancels.

API: `get_aimed_spot()`, `get_last_spot()` (the spot of the last teleport, or null; read it in
`teleport_done`), `get_target_transform()` and `can_teleport()`. `teleport_done` keeps no
arguments (KIT-24): every callable already connected to it keeps working.

Tested without a headset in `tests/test_teleport_targets`. **Pending validation in VR:** the
marker's look and size, and whether a straight line is easier to aim than the arc.

## Gravity in any direction (fork issue #35, patch P27)

Fork issue [#35](https://github.com/lone101/godot-xr-development-kit-advance/issues/35)
(2026-12-02). The player can stand and move on a wall, a ceiling or a planet: the game only
changes gravity, for example with an `Area3D` whose `gravity_space_override` replaces it (a
`gravity_direction` towards the wall, or `gravity_point` for a planet).
`GXDKLocomotionHandler` already applied the body's gravity (`get_gravity()`) and turns the body
to stand along it (`align_body_with_gravity`, `upright_factor`); with P27 the rest follows the
player's up:

| Piece | With gravity in any direction |
|---|---|
| `GXDKLocomotionHandler` | **P27:** the body's `up_direction` follows gravity (`up_direction_follows_gravity`, on), so `move_and_slide()` finds floors, walls and slopes on a wall too; and gravity exactly upside down (a ceiling) turns the body over around its X axis (there is no cross product between opposite vectors: before, it only turned if something tilted it first). |
| `GXDKRaycastBody` | **P27:** the floor check compares the hit's normal (in the body's space) with the body's local up, not its global up, so a wall under the feet is floor; and the push away from a slope drops the part along gravity instead of world Y and bounces gravity off the hit's global normal (before, off the normal in the body's space: the push turned with the head, so on a slope the player slid sideways or uphill). The ray and the height PID were already along the body's up. |
| `GXDKPhysicalMovementHandler` | **P27:** turning the body to face where the head looks turns it around its own up, not world Y (before, turning the head on a wall tilted the body off it), the same axis it turns the `XROrigin3D` back around: the camera does not move while the body is still turning upright. |
| `GXDKWalkMovement`, `GXDKDirectMovement`, `GXDKMantleMovement`, `GXDKWorldPullMovement` | Already in the body's frame: walking, snap turns, jumps, ledges and pulls follow the body's up. Checked. |
| `GXDKTeleport` | Already in the origin's frame: the ray angles down from the player's up, a target must be within `max_target_angle` of it and the body lands along the surface's normal. Checked. On a small planet, a target further round than `max_target_angle` (15°) is refused: raise it if needed. |
| `GXDKComfortVignette` | Measures the `XROrigin3D` in any frame: still on a wall it stays off, walking on it turns it on. Checked. Turning over when gravity changes also counts as turning. |

With gravity towards −Y nothing changes: `up_direction` stays `Vector3.UP` and the rest gives the
same values as before. Known limit: re-centring the view (`pose_recentered`) puts the body back
to its starting orientation, also on a wall.

| `GXDKLocomotionHandler` | Default | Use |
|---|---|---|
| Physics › `align_body_with_gravity` | true | Turns the body to stand along gravity (upstream). |
| Physics › `upright_factor` | 10 | How fast it turns (upstream). |
| Physics › `up_direction_follows_gravity` | true | **P27.** The body's `up_direction` follows gravity while there is gravity. |

Tested with `tests/test_gravity_direction` (2026-12-02, without a headset, with the simulator and
two `Area3D` with `REPLACE` gravity, towards a wall and upside down towards a ceiling): on the
floor `up_direction` stays `(0, 1, 0)` and the body rests at −0.193 m; dropped 1.5 m from the
wall, after 3 s the body stands on it (0.00° off), rests at −0.192 m like on the floor,
`up_direction` is `(−1, 0, 0)`, the handler reports floor and the vignette is off; turning the
head 40° keeps it on the wall (0.00°); a second of stick walks 2.5 m along the wall (0 along its
up) with the vignette at 0.80; a snap turn turns 30.0° around the wall's up; pulling the hand
30 cm towards the wall lifts the player 0.300 m and it falls back; the teleport aims at the wall
(valid, 0.00°), lands there and refuses a floor target; under the ceiling the body turns over
(0.01°) and rests at −0.192 m. Without P27 the wall fails (it rests 0.396 m deep, no floor, the
head turn tilts it 16°, it barely walks). `tests/test_body_slope_and_turn`: on a 30° ramp the
player slides downhill whether it looks up the ramp or across it (0.0° off; before the fix 89.5°
off across it), and with the body 25° off gravity a 40° head turn turns the origin 0.00° in the
world (before, 16.98°). **Pending on the headset:** how walking on a wall and
turning over feel, and the comfort of the turn when gravity changes.

### A body rolled or upside down in free flight (fork issue #94, patch P50)

A game with free flight in zero g can turn off `GXDKLocomotionHandler` (nothing re-uprights the
body) and roll the whole `CharacterBody3D` around the gaze, or turn it upside down, itself.
`GXDKPhysicalMovementHandler` already turns the body around its own up (P27). Since P50 the rest
of the player follows that up too:

| Piece | With the body rolled |
|---|---|
| `GXDKPlayerAvatar` | **P50:** in `IK_ARMS` the virtual torso and the shoulders are placed in the player's frame, as `FULL_BODY` already was ([player body](../body/player-body.md#modes), KIT-56). |
| `GXDKInventoryView` | **P50:** the panel keeps the player's up (the `XROrigin3D`'s). |
| `GXDKEffectFade` | **P50:** the message under the fade is flattened on the player's up. |
| `GXDKVirtualKeyboard3D`, `GXDKBodyInventory`, `GXDKTrackedHandInput` | Already in the origin's frame or in tracking space, which roll with the body. Checked in the code. |
| `GXDKComfortVignette` | Measures the `XROrigin3D` in any frame: the game's roll counts as turning, like turning over under gravity. Turn it off while rolling if that is not wanted. |

Checked without a headset with `tests/test_rolled_player` (2026-12-18): the `IK_ARMS` player rolled
90° and 180° around the gaze keeps its shoulders and its inventory panel in the body's frame where
they were upright. In the desktop simulator `Q` and `E` held tilt the head
([controls](desktop-simulator.md#player-view)). What still assumes world up is in the
[backlog](../roadmap/backlog.md). **Pending on the headset.**

## Head in a wall (fork issue #92, patch P49)

With physical movement the real head can go where the player's body cannot: into a wall, or far
from a body stopped by an obstacle. `GXDKPhysicalMovementHandler` (child of the `XROrigin3D`)
checks it every physics frame: a sphere of `player_head_collision_radius` cast from above the body
to the camera, and how far the body stopped short of the neck. What happens then is
`player_head_collision_mode` (Player group):

| `HeadCollisionMode` | What the player sees |
|---|---|
| `FADE` (default) | Upstream's behaviour: black, with `fade_message` ("Move back to allowed position."), at once when the head is inside, and over `fade_in` once the body is `fade_distance` behind. **P49** adds an arrow under the message that points where to move: back to above the body. |
| `FADE_TO_PASSTHROUGH` | The same message and arrow over the **real world**: while faded, the fade cuts the frame to transparent and passthrough is turned on if it was off (and off again after). Where passthrough is not supported (the desktop, PCVR, a headset without the extension), black as `FADE`. |
| `PUSH_BACK` | The player cannot go through: the view (the `XROrigin3D`) is pushed back by what the body could not follow and by what the head went into the wall, so the head stays out of it and the body under it. No fade, unless the head starts inside a collider (a low ceiling), where there is nowhere to push it to: then it fades as `FADE`. |

| Export | Default | What it does |
|---|---|---|
| `player_head_collision_mode` | `FADE` | The mode above. Can change at runtime. |
| `fade_show_arrow` | `true` | The arrow under the message (`FADE`, `FADE_TO_PASSTHROUGH`, and `PUSH_BACK`'s fallback). |
| `fade_distance`, `fade_in`, `fade_message`, `fade_layers` | 0.5 m, 0.1 m, the text above, layer 2 | Upstream's, unchanged. |

Things to know:

- **`PUSH_BACK` moves the virtual world against the real one**, as any artificial locomotion
  does: after leaning 30 cm into a wall, the real room's centre is 30 cm away from where it was in
  the stage. What is under the `XROrigin3D` (the hands, a `GXDKRoom` with the real room's planes)
  moves with it and stays aligned with reality; the stage does not. With the guardian or
  `GXDKRoom` colliders that matters less than walking into a real wall, which the headset's
  boundary still shows.
- **The passthrough cut** is a second shader, `effects/fade/gxdk_fade_passthrough.gdshader`
  (`blend_mul`): it multiplies what is drawn, colour and alpha, by `1 - fade`. At fade 1 the frame
  is transparent and the compositor's alpha blend shows the real world; the message and the arrow
  are drawn after it, opaque. It needs a transparent viewport, which `GXDKPassthrough.set_enabled()`
  gives. A game already in passthrough (`GXDKStaging.start_in_passthrough`) keeps it after the
  fade; turning passthrough on mid-fade by the game is not watched (the fade turns off only what it
  turned on). Measured on the desktop's GPU (`tests/gpu/test_gpu_passthrough_fade`): at fade 1
  alpha 0 with Forward+ and Mobile, Vulkan and D3D12; half way, Mobile's 10-10-10-2 buffer keeps
  only 2 bits of alpha (0.33 at fade 0.5), so a partial fade has 4 steps there. Head collisions fade
  at once, so this only shows in the `fade_in` ramp of a stopped body.
- **The arrow** (`GXDKEffectFade.arrow_direction`, world space) lies flat on the message and turns
  with the direction as the message sees it: away from the player is up, behind is down, right is
  right. White with a black outline, over everything, on `fade_layers` (the spectator does not see
  it). It sits under the message's last line.
- `GXDKEffectFade` on its own (used by any game for transitions) gains `passthrough` (export, off)
  and `arrow_direction` (`Vector3.ZERO`, no arrow): nothing changes for a game that does not set
  them.

**Checked without a headset** (`tests/test_head_in_wall`, 2026-12-13): with the head's centre 10 cm and
70 cm past a wall's face, `FADE` is black with the arrow pointing back (turned 180° on the message) and
clears when the head comes out; `PUSH_BACK` keeps the head 0.2 m from the wall's face (its sphere
outside it) and the body under the neck, never faded; `FADE_TO_PASSTHROUGH` is black without a
passthrough interface, and with a fake one turns alpha blend and the transparent viewport on while
faded and off after, keeps the game's own passthrough, and gives it back when the player leaves
the tree; the arrow turns 0, −90° and 90° towards forward, right and left. **Pending on the Quest:**
the passthrough cut through the OpenXR compositor, the arrow's size and readability, and how
`PUSH_BACK` feels.

## `GXDKLocomotionHandler`

Callbacks to avoid polling every frame: `register_on_floor_callback()` (landing, taking off) and
`register_floor_friction_callback()` (surface change). Useful for footsteps or stealth.

`GXDKLocomotionHandler.get_locomotion_handler(node)` (static) finds the handler of the body that
contains `node`: since P56 any node below the `CharacterBody3D` works (a hand, a pickup, the
camera), not only the body itself.

## Resting on the floor (patch P53, fork issue #97)

Before RC13 `GXDKRaycastBody` held the body against gravity with its height PID alone, so the PID
needed a height error to cancel `g · delta` every step: the body rested 0.192 m below the floor at
60 Hz, 0.158 m at 72 Hz, 0.124 m at 90 Hz, 0.090 m at 120 Hz and 0.674 m with
`Engine.time_scale = 4` (measured), and the eyes went down with it. With `compensate_gravity`
(default **true**) the floor holds the body up against gravity itself, and the PID only corrects
the error. The body also counts as on the floor a little above it (2 cm, or what gravity drops it
in one physics step when that is more), where the PID pulls it down instead of letting it fall and
bounce, unless it moves up faster than 0.5 m/s (a jump, a climb); and a body that sinks into the
floor stops there instead of springing back. Its `pid_controller` is duplicated per body (unless it
is already local to the scene), so two players do not share the integral.

**What changes for a game:** the player stands about 16 cm higher at 72 Hz (calculated from the
numbers above), so the eyes are higher too, and feet, footstep checks and anything placed against
the old resting height move with them. `compensate_gravity = false` gives the old behaviour back.

Tested with `tests/test_floor_rest` (2026-12-24, without a headset): dropped from 0.5 m on a flat
floor, the body rests within 1 mm of it at 60, 72, 90 and 120 Hz, and within 2.5 mm with
`Engine.time_scale = 4`.
`test_walk_movement` (steps, slopes, jump, crouch), `test_gravity_direction` (any direction and
zero g), `test_mantle` and the rest of the bench pass. **Pending on the headset:** the eye height
felt at 72, 90 and 120 Hz.

## Holding the body (patch P55)

Fork issue #99. For a seat, a bed, a ladder animation or a cutscene the game sometimes needs the
body to stay exactly where it puts it. With `GXDKLocomotionHandler.body_locked = true`, or while
any node holds it with `hold_body(who)` (until `release_body(who)`; a freed node lets go), the
handler leaves the body alone: no drag, gravity, alignment, providers (not even
`GXDKRaycastBody`) or `move_and_slide()`, its velocity is zero, `GXDKPhysicalMovementHandler`
does not move or turn it under the head and `GXDKTeleport` does not aim. The head still moves
freely around it, and `is_provider_paused()` is true for every provider.
`is_body_held()` tells whether it is held and `body_held_changed(held)` is emitted when that
changes. Defaults: nothing holds it, as before.

## Seating or placing the player: `GXDKSeatAnchor` (patch P54)

Fork issue #98. `player/components/gxdk_seat_anchor.gd`, a `Marker3D`: put it where the player
should be (a seat, a bed, a spawn point, the start of a cutscene), upright, with its −Z where the
player must look.

- `seat(player = null) -> bool` (coroutine): places the `CharacterBody3D` on the marker, waits for
  a valid and steady head pose (with XR: `steady_frames` frames within `steady_distance`, at most
  `max_wait_frames`, then the last valid pose), turns the `XROrigin3D` so the view faces the
  marker's −Z and sets the eyes `eye_height` above the marker. Without XR it does not wait: it uses
  the head as it is (the desktop simulator's or the camera's) and returns at once. False if there
  is no player or another `seat()`/`release()` came meanwhile.
- `hold_body` (true): the handler holds the body there (see above). `stop_locomotion` (true): it
  turns `locomotion_enabled` off. Off both, the player **stands** on the marker: the neck goes over
  it, `GXDKPhysicalMovementHandler` keeps the body under the head and `eye_height` (if above 0)
  becomes its `player_target_eye_height` until the release.
- `release()`: lets the body go, gives `locomotion_enabled` and the eye height back and cancels a
  `seat()` still waiting. Leaving the tree releases too.
- Also `player` (if empty: the first `XROrigin3D` whose parent is a `CharacterBody3D`),
  `seat_on_ready`, `is_seated()`, `get_seated_player()`, signals `seated(player)` and
  `released(player)`.

Tested with `tests/test_body_hold` (2026-12-24, without a headset): seated on a marker at
(2, 0.45, −1) turned 90° with `eye_height` 0.8 the eyes end on the marker's spot at 1.25 m looking
along its −Z, the body stays while held and gravity is on, and the release gives everything back;
standing on a marker the eyes end at the handler's calibrated height. **Pending on the headset:**
waiting for the head pose after the headset is put on or the view recentred.

## One movement at a time (patch P20)

Fork issue [#30](https://github.com/lone101/godot-xr-development-kit-advance/issues/30)
(2026-12-01). The handler calls `_process_locomotion(delta)` on every node under the
`CharacterBody3D` in the same order as before (children first), but **skips the providers that
pause**:

- while **another node with a higher priority has control**: a `GXDKMovementProvider` takes it
  with `take_control()` (its `priority`), any node with `request_control(who, priority)`;
- while **`locomotion_enabled` is off** (a menu is open, a cutscene): every provider with
  `pauses_for_others`, even the one with control.

Climbing and teleporting take control by themselves, so walking stops while a hand holds a
handhold or the teleport arc is aiming. Gravity, drag, `move_and_slide()` and `GXDKRaycastBody`
(`pauses_for_others = false`) always run, so the body stays on the floor, unless the handler
[holds the body](#holding-the-body-patch-p55). A hand holding a
handhold keeps holding the player with `locomotion_enabled` off: opening a menu while climbing does
not drop the player.

| `GXDKLocomotionHandler` | Default | Use |
|---|---|---|
| `locomotion_enabled` | true | Off, no provider moves the player. Emits `locomotion_enabled_changed(enabled)`. |
| `body_locked` | false | On, the handler holds the body (P55, see above). |
| Control › `climb_takes_control` | true | Holding a static handhold with a `GXDKPickup` (`is_climbing()`) takes control. |
| Control › `climb_priority` | 10 | Also pauses climbing under a higher priority (a mantle). |
| Control › `teleport_takes_control` | true | A `GXDKTeleport` takes control from `teleport_started` to `teleport_cancelled` or `teleport_done`. |
| Control › `teleport_priority` | 20 | |

| `GXDKMovementProvider` | Default | Use |
|---|---|---|
| `priority` | 0 | Pauses under a higher priority; used by `take_control()`. |
| `pauses_for_others` | true | False on `GXDKRaycastBody`: it never pauses. |

- **Handler methods:** `request_control(who, priority = 0)`, `release_control(who)`,
  `is_requesting_control(who)`, `get_active_provider()` (the node with control or null; the first
  one on a tie), `get_active_priority()`, `is_provider_paused(provider)`.
- **Signal:** `active_provider_changed(provider)` on every change, with null when nobody has it.
- **Provider methods:** `take_control()`, `release_control()`, `has_control()`, `is_paused()`. A
  provider that leaves the tree releases its control; the handler also forgets the requests of
  freed nodes.
- **Priorities:** walking and the other providers 0,
  [`GXDKWorldPullMovement`](#gxdkworldpullmovement-gxdkmovementprovider) 5, climbing 10, teleport
  20, [`GXDKMantleMovement`](#gxdkmantlemovement-gxdkmovementprovider) 30. A cutscene above 20 pauses
  everything; a provider with a priority equal to or above the active one
  keeps moving.
- **`GXDKPickup.is_climbing()`:** true while the hand holds a static handhold that moves the
  player (not a handle that solves the grab itself).

Tested with `tests/test_locomotion_control` (2026-12-01, without a headset): with a priority 5
provider in control the walk moves 0 m in half a second (1.25 m without it), with a -1 one it walks,
with `locomotion_enabled` off it does not walk and the body stays on the floor (0 mm), aiming a
teleport and holding a `StaticBody3D` bar take control and pause the walk, and a priority 30
provider takes control from climbing. **Pending on the headset:** how stopping the walk when
grabbing a handhold feels.
