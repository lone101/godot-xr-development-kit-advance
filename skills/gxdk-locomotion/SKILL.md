---
name: gxdk-locomotion
description: "Move the player in a game with GXDK Advance — two-stick walking (GXDKWalkMovement: speeds, snap or smooth turn, jump, crouch, comfort), one stick (GXDKDirectMovement), teleport (GXDKTeleport), the comfort vignette (GXDKComfortVignette), climbing up over a ledge (GXDKMantleMovement), pulling the world with the hands (GXDKWorldPullMovement), custom movement providers (GXDKMovementProvider), GXDKLocomotionHandler (one movement at a time, stopping all locomotion, holding the body still), seating or placing the player (GXDKSeatAnchor) and the player's resting height on the floor (GXDKRaycastBody.compensate_gravity). Use it when adding or tuning the player's movement, turning, jumping, crouching or mantling, if the player does not move with the stick or moves the wrong way, or to decide comfortable values for the Quest."
---

# Locomotion with GXDK Advance

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`).
Read `<kit>/DOC/features/locomotion.md`; for the player tree,
`<kit>/DOC/architecture/player-rig.md#locomotion`.

## Two-stick walking: `GXDKWalkMovement`

1. Add a `GXDKWalkMovement` node **as a child of the player's `CharacterBody3D`**, next to the
   `GXDKLocomotionHandler` (not on a hand). It reads the sticks from the `left_hand` and
   `right_hand` trackers, so it needs no `XRController3D` nodes and works with the desktop
   simulator.
2. Walk stick: `move_hand` (`LEFT`) with `move_action` (`"primary"`). Turn stick: `turn_hand`
   (`RIGHT`) with `turn_action`.
3. Comfort defaults: `forward_speed` 2.5 m/s, `backward_speed` and `strafe_speed` 2 m/s,
   `acceleration` 0 (starts and stops dead; it only brakes its own speed, so a knockback the game
   adds to `velocity` slides out with the floor's friction), `turn_mode = SNAP` with `snap_turn_angle` 30°, and
   `jump_enabled` and `crouch_enabled` off. `move_direction` (`BODY` by default) decides whether
   "forwards" is where the body or the head faces.
4. Signals: `snap_turned(angle)`, `jumped`, `crouch_changed(is_crouched)`. From code:
   `get_desired_velocity()`.

Before changing the comfort values, read why they are what they are:
`<kit>/DOC/features/locomotion.md#defaults-and-comfort`.

## Other options

- **One stick:** `GXDKDirectMovement`.
- **Teleport:** `GXDKTeleport` on a hand (it is a `GXDKHandAttachment`), with `primary_click`.
  Fixed places: a `GXDKTeleportSpot` (`radius` 0.4 m, arrive facing its −Z) and `spots_only` on
  the teleport to allow nothing else. No-go places: the surface or an `Area3D` in the group
  `gxdk_no_teleport` (`forbid_group`), `forbid_mask` by layer, or `allow_group` to allow only some.
  `aim_mode = LINE` aims in a straight line instead of the arc. In `teleport_done`,
  `get_last_spot()` says where the player arrived. Details: `DOC/features/locomotion.md` of the
  kit.
  While `enabled` is false its button does nothing. A `GXDKHandFocus` on the hand turns it off
  while that hand holds something (skill `gxdk-grab`). With `follow_locomotion_enabled = true` it
  also stops aiming while the handler's `locomotion_enabled` is off (a menu), so the game does not
  have to turn every teleport off by hand; while the body is held it never aims.
- **Comfort vignette:** a `GXDKComfortVignette` as a child of the `XRCamera3D`. No wiring needed:
  it measures how the `XROrigin3D` moves. `enabled` for the menu option; `max_intensity`,
  `speed_full` and `turn_full` to tune it.
- **Custom movement** (vehicle, climbing, swimming): inherit from `GXDKMovementProvider` and
  override `_process_locomotion(delta)`. `GXDKLocomotionHandler` calls the providers, applies
  gravity and does `move_and_slide()`. Example in `<kit>/DOC/features/locomotion.md#custom-provider`.

## One movement at a time

`GXDKLocomotionHandler` pauses the providers with a lower priority while another one has control
(read `<kit>/DOC/features/locomotion.md#one-movement-at-a-time-patch-p20`):

- **Climbing and teleporting** take control by themselves (`climb_priority` 10,
  `teleport_priority` 20): walking stops while a hand holds a handhold or the arc aims. While the
  teleport aims it also turns off the providers on its hand that the game added by code (P32).
- **A cutscene, a vehicle or a mantle:** a provider with `priority` above 20 calls
  `take_control()` and `release_control()` when done; any node can use
  `handler.request_control(self, priority)` / `release_control(self)`.
- **Climbing up over a ledge:** add a `GXDKMantleMovement` to the `CharacterBody3D`, after
  `GXDKRaycastBody`. While a hand climbs and the head is pushed 0.3 m above a walkable top, it puts
  the player on top (`mode` `FADE` or `SMOOTH`). Handholds in the `gxdk_no_mantle` group never
  mantle. Pausing it mid-way (`locomotion_enabled` off for a menu) finishes it at once, fade
  cleared. `get_last_handhold()` says which node the hand held when the last mantle started (in
  `mantle_started`, to know which ledge was climbed); `mantle_to(target, handhold)` from the game. Read `<kit>/DOC/features/locomotion.md#gxdkmantlemovement-gxdkmovementprovider`.
- **Pulling the world with the hands** (zero gravity, swimming, flying): add a
  `GXDKWorldPullMovement` to the `CharacterBody3D`. Holding the grip with an empty hand and moving
  it moves the player the other way; two hands also turn the player (`two_hand_turn`) and, with
  `two_hand_scale`, scale the world. A hand that holds or would grab something does not pull, nor
  one whose `GXDKLongReach` has a body on its ray (the grip takes it). It
  takes control with priority 5 (walking pauses). `move_vertically = false` keeps the player on
  the ground; `keep_momentum = true` lets it fling itself. Read
  `<kit>/DOC/features/locomotion.md#gxdkworldpullmovement-gxdkmovementprovider`.
- **Walls, ceilings and planets:** change gravity (an `Area3D` with `gravity_space_override`
  `REPLACE` and a `gravity_direction`, or `gravity_point` for a planet). The handler turns the body
  to stand along it (`align_body_with_gravity`, `upright_factor`) and sets its `up_direction`;
  walking, turning, teleport, vignette, mantle and pull follow the body's up. Do not rotate the
  body by hand. On a small planet, raise the teleport's `max_target_angle`. Read
  `<kit>/DOC/features/locomotion.md#gravity-in-any-direction-fork-issue-35-patch-p27`.
- **Free flight in zero g, rolling the player:** turn `GXDKLocomotionHandler` off while flying and
  rotate the whole `CharacterBody3D` (around the gaze, or upside down); the physical movement,
  the `IK_ARMS` avatar, the inventory view and the fade follow the body's up (P50).
  The comfort vignette counts the roll as turning. Test it without a headset with the desktop
  simulator's `Q` / `E`. Read
  `<kit>/DOC/features/locomotion.md#a-body-rolled-or-upside-down-in-free-flight-fork-issue-94-patch-p50`.
- **A menu:** `handler.locomotion_enabled = false` pauses every provider at once (not `enabled`
  one by one). Gravity and the body keep working, and a hand on a handhold keeps holding on.
- **The body must stay put** (a seat, a bed, a cutscene) **with the head free:**
  `handler.body_locked = true`, or `handler.hold_body(self)` / `release_body(self)` from each node
  that needs it (a freed node lets go). Nothing moves the body then: no gravity, providers,
  `GXDKRaycastBody`, physical movement or teleport. `body_held_changed(held)` tells when.
  `GXDKLocomotionHandler.get_locomotion_handler(node)` finds the handler from any node below the
  body.
- **Seating or placing the player:** a `GXDKSeatAnchor` (`Marker3D`, −Z where the player looks)
  and `await seat.seat(player)`: it waits for a steady head pose, faces the marker's −Z and puts
  the eyes `eye_height` above it; `hold_body` and `stop_locomotion` (both true) keep the player
  seated until `release()`. With both off the player stands on the marker with that eye height.
  Without XR it returns at once. Read
  `<kit>/DOC/features/locomotion.md#seating-or-placing-the-player-gxdkseatanchor-patch-p54`.
- Signal `active_provider_changed(provider)` (null when nobody has control); on a provider,
  `is_paused()` and `has_control()`.

## Usual mistakes

- **It does not move:** the node is not a child of the `CharacterBody3D`, the action map has no
  `primary`, or there is no hand tracker (without a headset, use the simulator: skill
  `gxdk-no-headset`).
- **It turns two steps with one push:** raise `release_threshold`. The stick has to be released
  below that value for the next step.
- **The jump does not go up:** `jump_enabled` is off by default.
- **The jump is too high or too low:** `jump_velocity` gives the physical height v² / 2g (4 m/s ≈
  0.8 m, 2.4 m/s ≈ 0.3 m; v = √(2gh)). A jump tuned when the raycast body still braked it (about
  0.27 m at 4 m/s) gets that back only with `keep_jump_impulse = false` and
  `GXDKRaycastBody.compensate_gravity = false` (since RC13 the raycast body no longer brakes it).
- **The player stands about 16 cm higher than before RC13** (at 72 Hz): since P53
  `GXDKRaycastBody` rests the body on the floor instead of below it, at any physics rate. Remove a
  game offset that compensated it; `compensate_gravity = false` gives the old height back
  (`<kit>/DOC/features/locomotion.md#resting-on-the-floor-patch-p53-fork-issue-97`).
- **Crouching does not lower the camera:** that is on purpose. The headset gives the camera
  height; crouching only lowers the speed (`crouch_speed_factor`).
- Pending validation on the Quest: whether 2.5 m/s and 30° steps are comfortable
  (`<kit>/DOC/changes/decisions.md#pending-validation-on-the-headset`).
