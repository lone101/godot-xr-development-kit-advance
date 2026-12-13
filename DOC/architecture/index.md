# Architecture — index

How GXDK is built inside and how it fits with the body extension and a game that uses it. Read
only the file you need.

| File | Contents | Read it if… |
|---|---|---|
| [overview.md](overview.md) | The four layers (core, patches, extension, game), dependency rules and folder map. | It is your first session in the repository or you must decide where a change goes. |
| [lifecycle.md](lifecycle.md) | OpenXR start-up, `GXDKStaging`, loading stages, `GXDKStageBase` hooks. | You touch start-up, transitions or the loading screen. |
| [player-rig.md](player-rig.md) | Tree of the `GXDKCharacterBody3D` prefab, locomotion, physical body, eye height. | You touch the player, its movement or its collision with the world. |
| [hands-and-interaction.md](hands-and-interaction.md) | `GXDKCollisionHand`, hand and controller tracking, fingers, target overrides, grab flow. | You touch hands, grabbing, snapping or the pointer. |
| [physics-and-utilities.md](physics-and-utilities.md) | `GXDK` static utilities, forces and torques towards a target, counted and inferred collision exceptions, allocation-free per-frame queries (KIT-47), layers, the shared highlight overlay (`GXDKHighlight`), Jolt. | You touch hand or object physics, write a query that runs every frame, or see odd collisions. |

For the detailed API of each node, see [features/](../features/index.md). For arms and body,
see [body/](../body/index.md).
