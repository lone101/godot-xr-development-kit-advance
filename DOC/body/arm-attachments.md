# Pieces on the forearm and the hand

> **When to read:** you mount a weapon, tool, glove or bracer on the avatar.
> **Sources:** `body/gxdk_player_avatar.gd`, `body/gxdk_avatar_collision_hand.gd`,
> `body/gxdk_arms_modifier3d.gd`; example: the game's `scripts/traje/montaje_mano.gd`. Decision:
> DEC-208 (and DEC-144, DEC-219).

## Tools

| Need | API |
|---|---|
| Place something on the forearm | `GXDKPlayerAvatar.get_forearm_frame(side)` after `forearms_placed`. |
| Place something that wraps the hand | `GXDKPlayerAvatar.get_hand_frame(side)` (includes gestures). Without an avatar, `GXDKAvatarCollisionHand.get_palm_frame()`. |
| Hide the hand inside the piece | `GXDKAvatarCollisionHand.hand_covered = true` → the avatar shrinks the hand to `covered_hand_scale`; without an avatar the GXDK mesh is hidden. |
| A rigid piece that carries hand **and** forearm | `GXDKAvatarCollisionHand.forearm_guide = func(): return Transform3D` (wrist, +Z towards the elbow) or null to release it. |
| Keep the skin from going through a sleeve | `GXDKAvatarCollisionHand.forearm_thickness` < 1 (narrows it around its axis). `GXDKPlayerAvatar.get_forearm_radius()` measures the real one. |
| Recoil when shooting | `GXDKPlayerAvatar.gesture(side, &"recoil", strength)`, or move the piece. |

## The arm cannon pattern (game)

- The whole cannon **aims like the controller**, with its origin at the centre of the GXDK palm,
  and scales with the avatar.
- While it is on, it provides `forearm_guide`. `GXDKArmsModifier3D` puts the wrist inside and the
  forearm along the cannon (the shoulder slides and the arm stretches or shrinks to reach the
  elbow), and the hand goes with `hand_covered`.
- If the hand grabs something or is attached (`is_holding()`), the guide is released, the cannon's
  head retracts and the hand comes back.
- Splitting the cannon at the wrist was discarded: turning it showed the stump.

## Rules

- **Never use `BoneAttachment3D`**: the model is created in game and has no owner.
- **Do not hang non-`Node3D` nodes from the hand** (`AnimationPlayer`, `Timer`…): GXDK looks for
  its `GXDKPickup` by walking those children as `Node3D` and the search stops. Animate the pieces
  with scripts on each piece, not with an `AnimationPlayer` hanging from the hand.
- Retract the piece when the hand grabs something, so the grabbing hand is seen.
