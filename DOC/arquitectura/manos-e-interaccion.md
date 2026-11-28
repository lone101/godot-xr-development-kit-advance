# Manos e interacción

> **Cuándo leer:** tocas manos, dedos, agarre, snap o puntero.
> **Fuentes:** `hands/gxdk_collision_hand.gd` (1.037 líneas), `hands/gxdk_hand_modifier3d.gd`,
> `player/interaction_functions/gxdk_pickup.gd` (1.116 líneas), `components/decorators/`.

## `GXDKCollisionHand` (`RigidBody3D`)

Es la pieza central. Cada paso de física calcula un **objetivo** y se mueve hacia él con fuerzas
(`GXDK.apply_force_to_target` / `apply_torque_to_target`), así que choca con el mundo en vez de
atravesarlo.

- **Seguimiento:** lee el tracker de mano (`XRHandTracker`) o la pose del mando. No necesita
  `XRController3D` en el árbol; sin datos de mano usa `fallback_pose_actions` (`palm_pose`,
  `grip`) con `fallback_offset_*`.
- **Objetivo:** `get_tracked_transform()` da la pose del tracker. `add_target_override(target,
  prioridad, offset, finger_poses, open_finger_poses)` / `remove_target_override(target)` lo
  sustituyen (lo usa el agarre para llevar la mano a un punto). Las poses de dedos del override son
  opcionales (parche [P8](../modificaciones/parches-al-nucleo.md#p8--gxdkcollisionhand-poses-de-dedos-en-los-overrides)): manda el override de más prioridad que las trae y,
  si ninguno, las `finger_poses` de la mano; al volver a añadir el override de un `target` sin
  poses se conservan las que tenía. `get_current_finger_poses()` /
  `get_current_open_finger_poses()` dan las que se aplican. `tween_hand_from_location()` suaviza el
  salto.
- **Modos** (`mode`): `DISABLED` (la mueve otro), `TELEPORT` (salta al objetivo), `COLLIDE` (choca
  según su máscara). Con `teleport_distance` se teletransporta si se aleja demasiado y, con
  `drop_on_teleport`, suelta lo cogido.
- **Malla y dedos:** carga una mano humanoide glTF (`hands/gltf/Left|RightHandHumanoid.gltf`) o
  `alternative_hand_scene`. `GXDKHandModifier3D` aplica el seguimiento de dedos o, sin él, dobla el
  índice con `trigger` (`trigger_curl`) y los tres últimos con `grip` (`grip_curl`). **El pulgar
  nunca se mueve con mandos.** `keep_bone_length` conserva el tamaño de la mano. `finger_poses` y
  `open_finger_poses` (`GXDKFingerPoses`) fijan poses propias de la mano, que un override con poses
  sustituye mientras está activo.
- **Colisión:** palma (`gxdk_hand_palm.shape`) y falanges (`gxdk_hand_digit.shape`) colocadas
  sobre el esqueleto.
- **Entrada:** señales `button_pressed`, `button_released`, `input_float_changed`,
  `input_vector2_changed`; `get_input(accion)`, `trigger_haptic_pulse()`.

## Agarre: `GXDKPickup`

Va como hijo de la mano. Busca cuerpos en `collision_mask` dentro de `detection_radius` y escucha
`grab_action` (`grip`, con `grab_toggle` opcional).

```mermaid
flowchart LR
    D[Detecta cuerpo cercano] --> G{¿GXDKGrabPoint<br/>válido para esta mano?}
    G -- sí --> T["Pose de la mano = grab_point.get_hand_transform()"]
    G -- no --> S[Pose sobre la superficie que toca]
    T --> O[add_target_override en la mano,<br/>con las finger_poses del punto]
    S --> O
    O --> K{Tipo de cuerpo}
    K -- RigidBody3D --> R[Fuerzas y par hacia la mano;<br/>a dos manos, pivot_on_primary]
    K -- StaticBody3D / congelado /<br/>grab_as_static_body --> E[Se mueve el jugador:<br/>trepar, apoyarse]
    K -- con _xr_custom_pickup_handler --> C[El objeto decide cada frame]
```

- Señales `picked_up(by, what)` y `dropped(by, what)`. También llama, si existen, a
  `picked_up()`/`dropped()` del objeto y a `_xr_custom_pickup_handler(pickup, delta,
  controller_target, global_target)`: si devuelve `true`, GXDK no aplica su lógica de cuerpo
  estático. Es el gancho para pomos, puertas y palancas: lo usa `GXDKHandle`
  ([asas y articulaciones](../caracteristicas/asas-y-articulaciones.md)).
- Estáticas útiles: `GXDKPickup.get_pickup(mano)`, `picked_up_by(cuerpo)`, `picked_up_count(cuerpo)`.
- Al coger se añaden excepciones de colisión mano↔objeto (ver [física](fisica-y-utilidades.md)).
- **Cuidado:** GXDK busca el `GXDKPickup` recorriendo los hijos de la mano como `Node3D`. Un hijo
  que no sea `Node3D` (`AnimationPlayer`, `Timer`…) corta la búsqueda.

## Decoradores

- `GXDKGrabPoint`: dónde y cómo se coge (`left_hand`, `right_hand`, `exclusive`,
  `highlight_mode`, `finger_poses`). `get_hand_transform(hand_position)` es el punto de
  extensión (lo sobrescribe `GXDKShapeGrabPoint` de la extensión). Un punto genérico en el centro del
  objeto deja la palma dentro: úsalo solo si está pensado por mano.
- `GXDKRigidBodyBehaviour` (hijo de un `RigidBody3D`): `pivot_on_primary`, `grab_as_static_body`.

## Snap

`GXDKSnapPoint` (marcador en el objeto) + `GXDKSnapZone` (receptor con `radius`, filtros por grupo
del cuerpo y del snap point, efecto imán). La zona llama a `captured(zona)`/`released(zona)` en el
cuerpo si existen y ofrece `get_captured_node()`. Los filtros por grupo de snap point y los
callbacks vienen de GodotVR (`99652f8`, `825288d`, `ea4030c`), fusionados el 2026-11-28.

## Puntero y UI

`GXDKPointer` (sobre `GXDKHandAttachment`): rayo con láser y diana para UI 2D en 3D
(`GXDKUI2Din3D` + `GXDKUI2Din3DArea`) u objetos 3D. Ver [caracteristicas/ui-y-puntero.md](../caracteristicas/ui-y-puntero.md).

## Límites conocidos (de upstream)

- Con mandos, solo índice y tres dedos; el pulgar no se mueve y no hay toque capacitivo.
- Al coger con el botón de agarre, el índice queda estirado.
- Sin punto de agarre la palma queda unos 4 mm dentro del objeto.
- Un `PhysicalBone3D` cogido sigue la posición y, desde el parche
  [P7](../modificaciones/parches-al-nucleo.md#p7--gxdkpickup-giro-de-un-physicalbone3d), también la
  orientación (antes era un TODO en `gxdk_pickup.gd`).
- Desde el parche [P8](../modificaciones/parches-al-nucleo.md#p8--gxdkcollisionhand-poses-de-dedos-en-los-overrides) las `finger_poses` del punto de agarre van en el
  override de destino (antes el agarre pisaba las `finger_poses` de la mano y las dejaba a `null`
  al soltar).

La extensión de cuerpo resuelve las tres primeras; ver
[extension-cuerpo/dedos-y-agarre.md](../extension-cuerpo/dedos-y-agarre.md).
