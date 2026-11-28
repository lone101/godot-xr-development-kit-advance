# Dedos y agarre del avatar

> **Cuándo leer:** los dedos o el agarre no se ven naturales, o haces un cogible nuevo.
> **Fuentes:** `body/gxdk_arms_modifier3d.gd` (paso 3), `gxdk_controller_fingers_modifier3d.gd` (303 líneas),
> `gxdk_shape_grab_point.gd` (167), `body/poses/*.tres`. Decisiones: DEC-199, DEC-204, DEC-206, KIT-12.

## 1 · Los dedos del avatar copian los de GXDK (DEC-204)

`GXDKArmsModifier3D.copy_gxdk_fingers` (true): cada falange del avatar gira lo mínimo para apuntar,
**respecto a la palma del avatar**, hacia donde apunta la de GXDK respecto a la suya. Funciona con
cualquier esqueleto y hereda:

- el seguimiento de manos;
- gatillo y agarre con mandos;
- las `finger_poses` de un `GXDKGrabPoint`.

Sin seguimiento de manos, añade una curva de reposo en cascada hacia el meñique y la quita al
cerrar. Si la mano no es `GXDKAvatarCollisionHand`, o con `copy_gxdk_fingers = false`, cierra los dedos él mismo
con gatillo (índice) y agarre (los otros tres y algo de pulgar). Si al modelo le faltan dedos (una
manopla), se suplen los nudillos.

Se descartó copiar rotaciones locales, porque dependen de los ejes de cada esqueleto.

## 2 · Dedos con mandos: `GXDKControllerFingersModifier3D` (DEC-206, KIT-12)

Con mandos, GXDK solo dobla el índice con el gatillo y tres dedos con el agarre; el pulgar nunca se
mueve y, al coger con el agarre, el índice queda apuntando. `GXDKAvatarCollisionHand` pone este
modificador en el esqueleto fantasma de su mano de GXDK, **detrás** de los de GXDK. Ese esqueleto
se copia a la mano de GXDK y al avatar, así que los dedos son los mismos en `GXDK_HANDS`, `IK_ARMS`
y `FULL_BODY`, y **con o sin un modelo del mando** en la mano: el modificador no lo mira.

### Un cierre por dedo

Cada dedo tiene un **cierre** de 0 a 1 que recorre tres `GXDKFingerPoses`:

| Cierre | Pose |
|---|---|
| 0 | `relaxed_pose` (`gxdk_fingers_relaxed.tres`): mano relajada. |
| 0,5 (`ON_CONTROLLER`) | `controller_pose` (`gxdk_fingers_on_controller.tres`): dedos sobre el mando. |
| 1 | `closed_pose` (`gxdk_fingers_closed.tres`): gatillo y agarre a fondo. |

Con algo cogido, todos los dedos van además a `grab_pose` (`gxdk_fingers_grab.tres`), con el
mismo suavizado. Si la mano lleva poses de dedos (`get_current_finger_poses()` de
`GXDKCollisionHand`: las del punto agarrado, las de cualquier override de destino o las propias de
la mano, parche [P8](../modificaciones/parches-al-nucleo.md#p8--gxdkcollisionhand-poses-de-dedos-en-los-overrides)), mandan esas y el modificador no toca los huesos. Así, lo
que ponga poses en un override (un asa, la futura herramienta de agarre del editor) no necesita
saber nada de este modificador.

Cierre de cada dedo con los valores por defecto (`trigger` y `grip` ya pasados por sus curvas):

| Dedo | Cierre | Ejemplos |
|---|---|---|
| Pulgar | `thumb_closure` × máx(toque, 0,5 × proximidad, 0,5 × `grip`) | Suelto 0 · cerca 0,25 · tocando 0,5 (a medias) · agarre a fondo sin tocar 0,25 · tocando con agarre 0,5. **Nunca pasa de `thumb_closure`.** |
| Índice | 0,5 × máx(toque, `trigger_curl`, 0,5 × proximidad, `trigger`) + 0,5 × `trigger` | Suelto 0 · cerca 0,25 · tocando 0,5 · gatillo a 0,25 / 0,5 / 1 → 0,625 / 0,75 / 1. |
| Corazón, anular, meñique | `grip` | Proporcional al agarre: 0,25 → 0,25 (camino de `controller_pose`), 1 → cerrado. |

- **Sin toque del gatillo** (el mando no lo tiene o la acción no está en el action map): mientras
  no llegue nunca un `trigger_touch`, el índice va hacia el gatillo con el agarre
  (`grip_index_fallback` = 0,7 → cierre 0,35 con el agarre a fondo). En cuanto llega un toque, se
  confía en él y el índice puede quedar apuntando al agarrar.
- **Suavizado:** cada cierre se acerca al pedido con `1 − e^(−rapidez·dt)`. `blend_speed` (18/s)
  para índice, corazón, anular, meñique y `grab_pose`; `thumb_blend_speed` (10/s) para el pulgar,
  cuyas señales son de sí o no. 0 = sin suavizar.
- **Curvas:** `trigger_curve` y `grip_curve` (`Curve`, X entrada e Y salida, 0..1) cambian la
  respuesta; sin curva, lineal.
- `get_finger_closure(dedo)`, `get_target_closure(dedo)` y `get_held_weight()` dan los valores
  (para depurar o para otro modificador); `compute_closures(trigger, grip, trigger_on, thumb_on)`
  es la fórmula sola.
- Con seguimiento de manos real no hace nada.

| Propiedad | Por defecto | Uso |
|---|---|---|
| `thumb_closure` | 0,5 | Cierre del pulgar al tocar (0,5 = `controller_pose`; más, hacia `closed_pose`). |
| `thumb_proximity_weight` | 0,5 | Fracción con el pulgar solo cerca. |
| `thumb_grip_weight` | 0,5 | Fracción con el agarre a fondo y el pulgar sin tocar. |
| `trigger_proximity_weight` | 0,5 | Fracción del camino al gatillo del índice solo cerca. |
| `grip_index_fallback` | 0,7 | Índice hacia el gatillo con el agarre, sin toque del gatillo. |
| `blend_speed` · `thumb_blend_speed` | 18 · 10 | Rapidez del suavizado (1/s). |
| `trigger_curve` · `grip_curve` | ninguna | Respuesta del gatillo y del agarre. |

### Acciones de entrada

Una acción que no está en el action map vale 0, así que todas son opcionales.

| Propiedad | Por defecto | Tipo | Rutas de OpenXR (Godot 4.7) |
|---|---|---|---|
| `trigger_action` | `trigger` | float | `/input/trigger/value` |
| `grip_action` | `grip` | float | `/input/squeeze/value` |
| `trigger_touch_action` | `trigger_touch` | bool | `/input/trigger/touch` |
| `trigger_proximity_action` | `trigger_proximity` | bool | `/input/trigger/proximity_fb` (Touch con `XR_FB_touch_controller_proximity`), `/input/trigger/proximity` (`meta/touch_plus_controller`) |
| `trigger_curl_action` | `trigger_curl` | float | `/input/trigger_curl/value` (Touch Plus y Touch Pro): el índice doblado sobre el gatillo sin apretarlo |
| `thumb_touch_actions` | `thumb_touch`, `thumbrest_touch`, `primary_touch`, `ax_touch`, `by_touch` | bool | `/input/thumbstick/touch`, `/input/x/touch`, `/input/y/touch`, `/input/a/touch`, `/input/b/touch`, `/input/thumbrest/touch`. Basta uno. |
| `thumb_proximity_action` | `thumb_proximity` | bool | `/input/thumb_fb/proximity_fb` (Touch con la extensión FB), `/input/thumb_resting_surfaces/proximity` (`meta/touch_plus_controller`) |

- El action map **por defecto de Godot** ya trae `trigger_touch`, `primary_touch`, `ax_touch` y
  `by_touch`: con él funcionan el índice y el pulgar al tocar.
- El del juego junta todos los toques del pulgar (stick, X/Y/A/B y reposapulgar) en una sola
  acción `thumb_touch`, solo en el perfil Touch (DEC-206); también vale.
- `trigger_proximity`, `thumb_proximity`, `thumbrest_touch` y `trigger_curl` hay que añadirlas al
  action map si se quieren: con la proximidad, el pulgar y el índice se cierran un cuarto al
  acercarse, antes de tocar. Godot 4.7 trae esas rutas en el perfil `meta/touch_plus_controller`
  (el del Quest 3) y, con la extensión `XR_FB_touch_controller_proximity`, en
  `oculus/touch_controller` (comprobado en las cadenas del ejecutable de 4.7.2, no en el editor).
- Los ángulos del pulgar se buscaron con cinemática directa (`tools/godot/poses_dedos_mando.py`
  del juego). En GXDK, `thumb_spread` (X) lleva el pulgar hacia la palma y
  `thumb_metacarpal_curl` (Z) lo cruza.
- **Pendiente de validar en el Quest:** que las rutas de proximidad y `trigger_curl` lleguen con
  el runtime de Meta, y cómo se ven los pesos y las rapideces con la mano de verdad (el
  [banco de pruebas](../pruebas/banco-de-pruebas.md) solo lo prueba con el simulador).

### Modelo del mando en la mano

Si el juego enseña un modelo del mando (por ejemplo, con `OpenXRRenderModelManager` o una malla
en un `XRController3D` con `pose = grip`), no hace falta nada más: los dedos son los mismos. Que
el modelo **no tenga colisión** en la máscara de las manos, o `fingers_touch` (§3) pararía los
dedos del avatar sobre él. `controller_pose` está pensada para un mando de Quest en la mano; con el
modelo oculto, la mano queda en la misma postura, como si lo sujetara.

## 3 · Los dedos se paran al tocar

`GXDKArmsModifier3D.fingers_touch` (true): cada dedo se cierra **solo hasta tocar** lo que choca con
la mano (su `collision_mask`). Lanza rayos por el lado de la palma de cada falange, desplazados
`contact_offset` (0,6 radios), y busca la fracción de cierre en `contact_steps` (6) pasos. Se
repite cada `contact_refresh` (3) frames; cuesta hasta unos 40 rayos por dedo que toca.

Se descartó empujar los dedos con formas de colisión: con Jolt se separan tarde y tiemblan.

Contacto con una pared con la palma plana:
- si el eje del dedo cruza la pared (apunta a ella), el dedo se queda como venía;
- si solo la roza por la palma, se queda estirado sobre ella.

## 4 · Agarre según la forma del objeto: `GXDKShapeGrabPoint` (DEC-206)

`extends GXDKGrabPoint`. Un `GXDKGrabPoint` normal pone la palma siempre con el mismo giro. Este
**calcula la pose para cada mano que llega**, sobre una forma sencilla centrada en el nodo:

| Propiedad | Uso |
|---|---|
| `grab_shape` | `BOX`, `CYLINDER` (sobre su Y) o `SPHERE`. |
| `size` | Caja: ancho, alto, fondo. Cilindro: diámetro (x) y alto (y). Esfera: diámetro (x). |
| `faces` | Caras por las que se coge (+X…−Z). En el cilindro, ±Y son las tapas. |
| `clearance` | Centro de la palma a la superficie (1,5 cm). |
| `edge_margin` | Distancia mínima de la palma a los bordes (3 cm). |
| `finger_sink` | Para blandos (peluches, toallas): la caja de colisión es mayor que lo que se ve. |

Pone la palma en la cara más cercana, con el índice a lo largo de lo largo (los dedos rodean lo
estrecho) y el giro con el que venía la mano. GXDK lleva la mano ahí (target override) y el objeto
queda pegado en esa pose, también a dos manos. Sin `GXDKAvatarCollisionHand` se comporta como un
`GXDKGrabPoint` normal. El gizmo de la forma lo da la `CollisionShape3D` del cuerpo, que debe coincidir.

Reglas que salieron del inventario de 56 cogibles del juego:
- **No pongas un `GXDKGrabPoint` genérico en el centro del objeto**: la palma queda dentro.
- Sin punto, GXDK coge por la superficie y `GXDKAvatarCollisionHand` separa la palma a `palm_clearance`.
- Usa un `GXDKGrabPoint` normal solo si está pensado por mano o lleva `finger_poses`.
- Cajas de menos de 3,5 cm (cuadernos, tapas) se cogen por el canto.

## 5 · Asas, pomos y tiradores

Para piezas que no se mueven como rígidos (puertas, cajones, palancas):

1. El cuerpo (`StaticBody3D`) implementa `_xr_custom_pickup_handler()` y devuelve `true`.
2. Al cogerlo, `hand.attach_palm_to(anchor, center, normal, axis, clearance)`, o
   `GXDKAvatarCollisionHand.attach_pickup_palm(pickup, self)`.
3. La pieza se mueve leyendo **el mando** (`get_raw_tracked_transform()`), no la mano encajada.
4. Al soltarlo, `detach_palm(anchor)`.

Ejemplos del juego: `TiradorAgarrable` (28 puertas y muebles, capa 19), `ManijaPuerta`,
`TrampillaPuerta`, `CapsulaMuestras`. En el kit, el patrón ya es un componente: `GXDKHandle` con
`palm_normal` llama a `attach_palm_to()` si la mano es del avatar, y `GXDKHandleJoint` mueve la
pieza ([asas y articulaciones](../caracteristicas/asas-y-articulaciones.md)).
