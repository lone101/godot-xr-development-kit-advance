# Dedos y agarre del avatar

> **Cuándo leer:** los dedos o el agarre no se ven naturales, o haces un cogible nuevo.
> **Fuentes:** `body/gxdk_arms_modifier3d.gd` (paso 3), `gxdk_controller_fingers_modifier3d.gd` (194 líneas),
> `gxdk_shape_grab_point.gd` (167), `body/poses/*.tres`. Decisiones: DEC-199, DEC-204, DEC-206.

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

## 2 · Dedos con mandos: `GXDKControllerFingersModifier3D` (DEC-206)

Con mandos, GXDK solo dobla el índice con el gatillo y tres dedos con el agarre; el pulgar nunca se
mueve y, al coger con el agarre, el índice queda apuntando. `GXDKAvatarCollisionHand` pone este modificador
en el esqueleto de su mano de GXDK, **detrás** de los de GXDK, y mezcla cuatro `GXDKFingerPoses`:

| Pose | Cuándo |
|---|---|
| `relaxed_pose` (`gxdk_fingers_relaxed.tres`) | Mano relajada. |
| `controller_pose` (`gxdk_fingers_on_controller.tres`) | El índice va al gatillo al tocarlo (`trigger_touch`), y el pulgar a los botones al tocar el stick, los botones o el reposapulgar (`thumb_touch`). |
| `closed_pose` (`gxdk_fingers_closed.tres`) | Gatillo y agarre a fondo. |
| `grab_pose` (`gxdk_fingers_grab.tres`) | Con algo cogido, todos los dedos (índice y pulgar incluidos) lo rodean. |

- `blend_speed` (18/s) suaviza las transiciones.
- Si el punto agarrado trae sus `finger_poses`, mandan las suyas.
- Con seguimiento de manos real no hace nada.
- Si el mando no da toque capacitivo, las acciones valen 0 (el índice va al gatillo al apretar el agarre).
- **Requiere** las acciones `trigger_touch` y `thumb_touch` en el action map (perfil Touch).
- Los ángulos del pulgar se buscaron con cinemática directa (`tools/godot/poses_dedos_mando.py`
  del juego). En GXDK, `thumb_spread` (X) lleva el pulgar hacia la palma y
  `thumb_metacarpal_curl` (Z) lo cruza.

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
