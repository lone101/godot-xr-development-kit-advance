# Player rig

> **When to read:** you touch the player, its movement, its height or its collision with the
> world.
> **Sources:** `prefabs/gxdk_character_body_3d.tscn`, `player/components/`,
> `player/movement_providers/`.

## Prefab tree

```
GXDKCharacterBody3D           CharacterBody3D (root; the game's script goes here if needed)
├── GXDKLocomotionHandler     coordinates providers, gravity and move_and_slide()
├── GXDKRaycastBody           body provider: a volume that follows head and torso (PID)
└── XROrigin3D
    ├── GXDKPhysicalMovementHandler   eye height, limits, safety fade
    ├── XRCamera3D
    │   └── OpenXRVisibilityMask
    ├── LeftCollisionHand     RigidBody3D + GXDKCollisionHand (hand = 0)
    └── RightCollisionHand    RigidBody3D + GXDKCollisionHand (hand = 1)
```

With the body extension, the player is `gxdk_avatar_character_body_3d.tscn`, a scene inherited
from this prefab that changes the hands' script and adds `GXDKPlayerAvatar` and two
`GXDKForearmCollision` nodes under `XROrigin3D` (see [body/architecture.md](../body/architecture.md)).

`GXDKStaticPlayerRig` (`prefabs/gxdk_static_player_rig.tscn`) is an anchored rig without
collision, for cockpits. It is **deprecated** and has recentring problems in room-scale.

## Locomotion

- `GXDKLocomotionHandler` is a direct child of the `CharacterBody3D`. It calls
  `_process_locomotion(delta)` on each provider, **applies gravity and calls
  `move_and_slide()`**. It exports `collision_push_rigid_bodies`, `collision_push_strength_factor`,
  `drag_factor`, `align_body_with_gravity` and `upright_factor`. It offers `is_on_floor()`,
  `get_floor_friction()` and the callbacks `register_on_floor_callback()` /
  `register_floor_friction_callback()`. Since P20 it skips the providers that pause while
  another node with a higher priority has control (climbing, a teleport, a mantle) or while
  `locomotion_enabled` is off ([one movement at a time](../features/locomotion.md#one-movement-at-a-time-patch-p20)).
  Since P27 the body's `up_direction` follows gravity and the body turns over under gravity upside
  down ([gravity in any direction](../features/locomotion.md#gravity-in-any-direction-fork-issue-35-patch-p27)).
- `GXDKMovementProvider` is the base of the providers. It resolves `_character_body` and
  `_locomotion_handler` in `_enter_tree()`. It is extended by overriding
  `_process_locomotion(delta)` by convention (it is not `virtual` yet), **without** calling
  `move_and_slide()` or applying gravity: it only adjusts `velocity`.
- `GXDKDirectMovement`: one stick to move and turn. Note: `movement_action` defaults to
  `"primary"`, `strafe_movement_speed` is 0 and `rotation_step_angle = 0` means smooth turning.
- `GXDKWalkMovement` (fork, KIT-08): walk with the left stick and snap turn with the right one;
  optional jump and crouch. It goes as a child of the body, after `GXDKRaycastBody`, and reads
  the controllers from the hand trackers
  ([locomotion](../features/locomotion.md#gxdkwalkmovement-gxdkmovementprovider)).
- `GXDKMantleMovement` (fork, #29): while climbing, puts the player on top of a ledge with a fade
  or a smooth move; it takes control with priority 30. After `GXDKRaycastBody`
  ([locomotion](../features/locomotion.md#gxdkmantlemovement-gxdkmovementprovider)).
- `GXDKWorldPullMovement` (fork, #34): holding the grip with an empty hand pulls the world (one
  hand moves, two move and turn, optionally scale); it takes control with priority 5
  ([locomotion](../features/locomotion.md#gxdkworldpullmovement-gxdkmovementprovider)).
- `GXDKTeleport` (on `GXDKHandAttachment`): teleport arc (`primary_click`, turn with `primary.x`).
- `GXDKComfortVignette` (fork) goes under the `XRCamera3D` and darkens the edge of the view while
  the origin moves ([locomotion](../features/locomotion.md#comfort-vignette-gxdkcomfortvignette)).

## Physical body and height

- `GXDKRaycastBody` keeps the body volume with a PID (`default_raycast_pid_controller.tres`) and
  casts rays to the floor. **Patch P1**: the collider can be a `CSGShape3D`, which is not a
  `CollisionObject3D`, so the variable is untyped (see
  [patches](../changes/core-patches.md#p1--gxdkraycastbody-csg-floor)).
- `GXDKPhysicalMovementHandler` recalibrates the eye height to `player_target_eye_height` (1.6 m)
  when recentring, has `player_neck_offset` and `player_head_collision_radius`, and, if the head
  goes into an obstacle, fades the view with a message and an arrow, fades to the real world or
  pushes the player back (`player_head_collision_mode`, P49,
  [head in a wall](../features/locomotion.md#head-in-a-wall-fork-issue-92-patch-p49)). Without a headset, the body sinks about
  19 cm: keep it in mind when placing test cameras.

## Input actions

Since `30dbd14`, the default names follow upstream's action map: `grip` (grab), `trigger`,
`primary` (stick, `Vector2`), `primary_click` (teleport) and `palm_pose`/`grip` (poses). A project
with another action map must **add those actions** or change each node's properties. The
kit's action map also has `trigger_touch` and `thumb_touch` (Touch capacitive sensing), used by
the body extension. Controller fingers also read, if present, `primary_touch`, `ax_touch`,
`by_touch`, `thumbrest_touch`, `trigger_proximity`, `thumb_proximity` and `trigger_curl`
([actions and paths](../body/fingers-and-grab.md#input-actions)).
