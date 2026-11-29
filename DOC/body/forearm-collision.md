# Forearm collision: `GXDKForearmCollision`

> **When to read:** the avatar's forearm goes through things or the hand brakes oddly.
> **Sources:** `body/gxdk_forearm_collision.gd` (305 lines). Decision: DEC-149.

## Problem

GXDK only gives collision to the hand (palm and phalanges). The avatar's forearm comes from the IK
and went through tables and walls.

## Options tried

| Option | Result |
|---|---|
| Fork GXDK to give its hand an arm | Discarded: not needed. |
| Forearm as a `RigidBody3D` with forces | **Does not work.** When translating, the elbow also moved and the visible arm still crossed; turning on the elbow it slid sideways, and the elbow→hand→IK loop amplified it until it jumped to the other side. |
| **Kinematic lever** on the elbow | **Chosen.** Deterministic and stable when the controller stops. |

## How it works

It is a `ShapeCast3D` with `enabled = false`: it only uses its shape (capsule), its mask and its
gizmo.

1. Every physics step it turns the capsule **on the IK elbow** towards the wrist the controller
   would set, in steps of `sweep_step` (2.5 cm) from the last free direction, and queries the
   physics space.
2. It stops at the first hit and **slides once** along the surface.
3. If the elbow puts it inside something, it pulls out along the normal; if it can't, it does not
   brake.
4. What the wrist is left behind (`get_offset()`) is added by `GXDKAvatarCollisionHand` to its
   target. The IK follows that hand, so the visible forearm goes from the elbow to a wrist that has
   not crossed anything.

## Rules

- Only **static bodies and frozen rigid bodies** in `collision_mask` brake it. Loose rigid bodies
  (which the hand pushes) and `CharacterBody3D`s do not.
- **It is not a body**: it pushes nothing and no `Area3D`, ray or projectile sees it.
- Hits in the `hand_zone` (20 %) next to the wrist belong to the hand and do not brake. If they
  did, a hand against a wall would drag the arm along it.
- The upper arm (shoulder→elbow) is left out.
- Without the avatar's arms (`GXDK_HANDS`) it does nothing.

## Settings

| Property | Default | |
|---|---|---|
| `side` | 0 | 0 left, 1 right. |
| `hand_path`, `avatar_path` | — / `../GXDKPlayerAvatar` | |
| `coverage` | 0.85 | Part of the forearm, from the wrist, that collides (leaves the elbow out). |
| `wrist_margin` | 0.02 m | Gap up to the hand zone. |
| `hand_zone` | 0.2 | |
| `sweep_step` | 0.025 m | Less = finer and more expensive. |
| `jump_distance` | 0.6 m | If the wrist is left further behind, it stops braking (teleports). |
| `dead_zone` | 0.003 m | Avoids jitter. |
| `shape` | capsule r 0.035, h 0.2 | `resource_local_to_scene`. |

Headless tests with simulated controllers: `tests/test_forearm_wall` in this repository, and the
consumer project's `poc/colision_manos/prueba_antebrazo.tscn` and `prueba_manos_stage.tscn`.
