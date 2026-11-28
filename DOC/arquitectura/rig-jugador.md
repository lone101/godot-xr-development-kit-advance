# Rig del jugador

> **Cuándo leer:** tocas el jugador, su movimiento, su altura o su colisión con el mundo.
> **Fuentes:** `prefabs/gxdk_character_body_3d.tscn`, `player/components/`,
> `player/movement_providers/`.

## Árbol del prefab

```
GXDKCharacterBody3D           CharacterBody3D (raíz; aquí va el script del juego si hace falta)
├── GXDKLocomotionHandler     coordina proveedores, gravedad y move_and_slide()
├── GXDKRaycastBody           proveedor de cuerpo: volumen que sigue a cabeza y torso (PID)
└── XROrigin3D
    ├── GXDKPhysicalMovementHandler   altura de ojos, límites, fundido de seguridad
    ├── XRCamera3D
    │   └── OpenXRVisibilityMask
    ├── LeftCollisionHand     RigidBody3D + GXDKCollisionHand (hand = 0)
    └── RightCollisionHand    RigidBody3D + GXDKCollisionHand (hand = 1)
```

Con la extensión de cuerpo, el jugador es `gxdk_avatar_character_body_3d.tscn`, una escena heredada de este prefab
que cambia el script de las manos y añade `GXDKPlayerAvatar` y dos `GXDKForearmCollision` en
`XROrigin3D` (ver [extension-cuerpo/arquitectura.md](../extension-cuerpo/arquitectura.md)).

`GXDKStaticPlayerRig` (`prefabs/gxdk_static_player_rig.tscn`) es un rig anclado, sin colisión,
para cabinas. Está **obsoleto** y tiene problemas de recentrado en room-scale.

## Locomoción

- `GXDKLocomotionHandler` es hijo directo del `CharacterBody3D`. Llama a `_process_locomotion(delta)`
  de cada proveedor, **aplica la gravedad y hace `move_and_slide()`**. Exporta
  `collision_push_rigid_bodies`, `collision_push_strength_factor`, `drag_factor`,
  `align_body_with_gravity` y `upright_factor`. Ofrece `is_on_floor()`, `get_floor_friction()` y
  callbacks `register_on_floor_callback()` / `register_floor_friction_callback()`.
- `GXDKMovementProvider` es la base de los proveedores. Resuelve `_character_body` y
  `_locomotion_handler` en `_enter_tree()`. Se extiende sobrescribiendo `_process_locomotion(delta)`
  por convención (aún no es `virtual`), **sin** llamar a `move_and_slide()` ni aplicar gravedad:
  solo ajusta `velocity`.
- `GXDKDirectMovement`: stick para avanzar y girar. Ojo: `movement_action` vale `"primary"` por
  defecto, `strafe_movement_speed` vale 0 y `rotation_step_angle = 0` significa giro suave.
- `GXDKWalkMovement` (propio del fork, KIT-08): andar con el stick izquierdo y girar a pasos con el
  derecho; salto y agache opcionales. Va como hijo del cuerpo, después de `GXDKRaycastBody`, y lee
  los mandos de los trackers por mano ([locomoción](../caracteristicas/locomocion.md#gxdkwalkmovement-gxdkmovementprovider)).
- `GXDKTeleport` (sobre `GXDKHandAttachment`): arco de teletransporte (`primary_click`, giro con `primary.x`).

## Cuerpo físico y altura

- `GXDKRaycastBody` mantiene el volumen del cuerpo con un PID (`default_raycast_pid_controller.tres`)
  y lanza rayos al suelo. **Parche P1** (aplicado en este repo): el collider puede ser un
  `CSGShape3D`, que no es `CollisionObject3D`, así que la variable va sin tipo (ver
  [parches](../modificaciones/parches-al-nucleo.md#p1--gxdkraycastbody-suelo-csg)).
- `GXDKPhysicalMovementHandler` recalibra la altura de ojos a `player_target_eye_height` (1,6 m)
  al recentrar, tiene `player_neck_offset` y `player_head_collision_radius`, y funde la vista con
  un mensaje si la cabeza entra en un obstáculo. Sin casco, el cuerpo se hunde unos 19 cm: tenlo
  en cuenta al colocar cámaras de prueba.

## Acciones de entrada

Desde `30dbd14`, los nombres por defecto siguen el action map de upstream: `grip` (agarre),
`trigger`, `primary` (stick, `Vector2`), `primary_click` (teletransporte) y `palm_pose`/`grip`
(poses). Un proyecto con otro action map debe **añadir esas acciones** o cambiar las propiedades
de cada nodo. El proyecto consumidor añadió además `trigger_touch` y `thumb_touch` (toque
capacitivo del Touch), que usa la extensión de cuerpo. Los dedos con mandos leen también, si
están, `primary_touch`, `ax_touch`, `by_touch`, `thumbrest_touch`, `trigger_proximity`,
`thumb_proximity` y `trigger_curl` ([acciones y rutas](../extension-cuerpo/dedos-y-agarre.md#acciones-de-entrada)).
