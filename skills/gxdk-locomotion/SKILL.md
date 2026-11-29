---
name: gxdk-locomotion
description: "Move the player in a game with GXDK Advance — two-stick walking (GXDKWalkMovement: speeds, snap or smooth turn, jump, crouch, comfort), one stick (GXDKDirectMovement), teleport (GXDKTeleport), the comfort vignette (GXDKComfortVignette), custom movement providers (GXDKMovementProvider) and GXDKLocomotionHandler. Use it when adding or tuning the player's movement, turning, jumping or crouching, if the player does not move with the stick or moves the wrong way, or to decide comfortable values for the Quest."
---

# Locomotion with GXDK Advance

Paths from the game's root: the kit is in `addons/godot-xr-development-kit/` (below, `<kit>`).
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
   `acceleration` 0 (starts and stops dead), `turn_mode = SNAP` with `snap_turn_angle` 30°, and
   `jump_enabled` and `crouch_enabled` off. `move_direction` (`BODY` by default) decides whether
   "forwards" is where the body or the head faces.
4. Signals: `snap_turned(angle)`, `jumped`, `crouch_changed(is_crouched)`. From code:
   `get_desired_velocity()`.

Before changing the comfort values, read why they are what they are:
`<kit>/DOC/features/locomotion.md#defaults-and-comfort`.

## Other options

- **One stick:** `GXDKDirectMovement`.
- **Teleport:** `GXDKTeleport` on a hand (it is a `GXDKHandAttachment`), with `primary_click`.
  While `enabled` is false its button does nothing. A `GXDKHandFocus` on the hand turns it off
  while that hand holds something (skill `gxdk-grab`).
- **Comfort vignette:** a `GXDKComfortVignette` as a child of the `XRCamera3D`. No wiring needed:
  it measures how the `XROrigin3D` moves. `enabled` for the menu option; `max_intensity`,
  `speed_full` and `turn_full` to tune it.
- **Custom movement** (vehicle, climbing, swimming): inherit from `GXDKMovementProvider` and
  override `_process_locomotion(delta)`. `GXDKLocomotionHandler` calls the providers, applies
  gravity and does `move_and_slide()`. Example in `<kit>/DOC/features/locomotion.md#custom-provider`.

## Usual mistakes

- **It does not move:** the node is not a child of the `CharacterBody3D`, the action map has no
  `primary`, or there is no hand tracker (without a headset, use the simulator: skill
  `gxdk-no-headset`).
- **It turns two steps with one push:** raise `release_threshold`. The stick has to be released
  below that value for the next step.
- **The jump does not go up:** `jump_enabled` is off by default.
- **Crouching does not lower the camera:** that is on purpose. The headset gives the camera
  height; crouching only lowers the speed (`crouch_speed_factor`).
- Pending validation on the Quest: whether 2.5 m/s and 30° steps are comfortable
  (`<kit>/DOC/changes/decisions.md#pending-validation-on-the-headset`).
