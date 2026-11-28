# `GXDKAvatarCollisionHand`

> **Cuándo leer:** tocas la mano física, haces un agarre propio o la palma sale girada.
> **Fuentes:** `body/gxdk_avatar_collision_hand.gd` (564 líneas), `extends GXDKCollisionHand`.

Es una `GXDKCollisionHand` completa (física, agarre, puntero, señales) que puede ceder su aspecto
a un avatar.

## Aspecto

- `external_representation`: oculta la malla y la mano fantasma de GXDK (y lo restaura al
  apagarse). Emite `representation_changed(external)`.
- `preview_external(hide_mesh)`: lo mismo, solo en el editor y sin cambiar propiedades.
- `hand_covered`: una pieza envuelve la mano. Se oculta la malla de GXDK, o el avatar la encoge
  (`GXDKArmsModifier3D.covered_hand_scale`).

## Marcos de palma

Todos usan el mismo marco anatómico: origen en el centro de la palma, Y hacia los dedos y X hacia
el índice (`palm_frame(wrist, middle, index, little)`). Así casan dos esqueletos de mano
distintos.

| Método | Devuelve |
|---|---|
| `get_palm_frame()` | Palma de la mano de GXDK en el espacio de la mano, con el desplazamiento del modo mandos. |
| `get_live_palm_frame()` | La misma, sacada de las articulaciones del `XRHandTracker`; null sin datos. Con seguimiento de manos, los ejes no coinciden con el reposo (unos 90° de giro en la muñeca en el Quest). |
| `palm_frame_from_scene(scene, side)` / `palm_frame_from_skeleton(skel, relative_to, side)` | Para manos que no son `GXDKAvatarCollisionHand`. |

## Objetivo de la mano

- `get_tracked_transform()` (sobrescrito): pose del mando **más el desvío del antebrazo** (si su
  `GXDKForearmCollision` ha chocado). GXDK la usa como objetivo en cada paso de física.
- `get_raw_tracked_transform()`: la del mando, sin desvío. **Quien mueva una pieza agarrada
  debe leer esta (o la del mando), no la de la mano encajada.**
- `has_external_target()`: un agarre de GXDK está colocando la mano.
- `is_holding()`: sujeta algo (`GXDKPickup`) o está encajada.

## La mano que el Quest saca del mando (DEC-206)

Con `hand_tracking_controller_data_source`, el Quest da un `XRHandTracker` **también con los mandos
en la mano**, con una pose fija que no reacciona al toque. GXDK lo tomaba por seguimiento de manos
y la palma no casaba con la del modo mandos. `is_controller_hand()` lo detecta y las sobrescrituras
de `get_is_hand_tracking()`, `get_hand_tracker()`, `get_pose()` y `get_tracked_transform()` lo
ignoran: se juega como con mandos. En las pruebas de agarre pasó de 11 fallos (palma desplazada)
a ninguno.

## Formas de colisión del avatar (DEC-199)

`set_avatar_shapes(palm, palm_size, phalanges)` sustituye las falanges genéricas de GXDK
por cápsulas sobre los dedos del avatar y una caja en su palma (lo llama `GXDKArmsModifier3D`
cada frame). **La palma de GXDK se mantiene como núcleo**: sin ella, una mano a más de unos 10 m/s
atravesaba mallas de una cara. `clear_avatar_shapes()` lo deshace.

## Agarre por la superficie y encajes (DEC-204)

- `palm_clearance` (1,5 cm): al coger sin punto de agarre, separa la palma de la superficie (GXDK la
  dejaba unos 4 mm dentro).
- `attach_palm_to(anchor, center, normal, axis, clearance)` / `detach_palm(anchor)`: deja la palma en un
  asa, pomo o tirador (target override) y la mano sigue a `anchor` si la pieza se mueve. `axis` es
  la barra por la que corre el índice; cero en un pomo.
- `get_palm_pose_on(center, normal, axis, clearance)`: la pose global que usaría.
- `attach_pickup_palm(pickup, body, clearance)` (estática): para cuerpos con
  `_xr_custom_pickup_handler` cuyo `GXDKGrabPoint` no trae giro por mano. `nearest_face_normal(body,
  point)` da la cara más cercana.

## Dedos y entrada

- `controller_fingers` (true): pone `GXDKControllerFingersModifier3D` en el esqueleto de su mano de GXDK
  (`get_controller_fingers_modifier()`).
- `get_hand_skeleton()`: el esqueleto de la mano de GXDK, oculto pero vivo, del que copia el avatar.
- `get_finger_curl()`: gatillo (x) y agarre (y), de 0 a 1.

## Piezas rígidas

`forearm_guide` (Callable → `Transform3D` o null) y `forearm_thickness` (< 1 estrecha el
antebrazo): ver [piezas-sobre-el-brazo.md](piezas-sobre-el-brazo.md).
