# Brazos con IK: `GXDKArmsModifier3D` y `GXDKTwoBoneIK`

> **Cuándo leer:** codos, hombros, muñecas o dedos del avatar salen mal colocados.
> **Fuentes:** `body/gxdk_arms_modifier3d.gd` (884 líneas), `body/gxdk_two_bone_ik.gd` (120).

`GXDKArmsModifier3D` es un `SkeletonModifier3D` que crea `GXDKPlayerAvatar` como hijo del
esqueleto del avatar. **No sale en el inspector**: se accede con
`avatar.get_skeleton().get_node("GXDKArmsModifier3D")`. En cuerpo completo va detrás de
`GXDKFullBodyModifier3D`, que ya ha colocado los hombros.

## Los 8 pasos por lado y frame

1. **Mano:** el hueso de la mano va a la pose de su `GXDKCollisionHand`, con la palma alineada con
   la de GXDK. Por eso colisión, agarre y puntero siguen valiendo.
2. **Codo:** `GXDKTwoBoneIK`. Si el mando queda fuera de alcance, el hombro se desliza hasta
   `shoulder_slide` (5 cm) y el brazo se estira hasta `arm_stretch` (×1,25); si aun así no llega,
   la mano se queda corta. El antebrazo se lleva `twist_share` (0,6) del giro de la mano, como el
   radio sobre el cúbito, para que la muñeca no se retuerza. El codo apunta a `elbow_direction`.
3. **Dedos:** ver [dedos-y-agarre.md](dedos-y-agarre.md).
4. **Gestos** pedidos con `gesture()`: `recoil` (la palma se abre y retrocede `recoil`) y
   `press` (se abre y avanza `press_advance`).
5. **Formas de colisión:** pasa a la mano la palma y las falanges tal como han quedado
   (`GXDKAvatarCollisionHand.set_avatar_shapes`), con `finger_thickness`, `min_finger_radius`,
   `min_palm_thickness` y `tip_length`. Se activa con `avatar_shapes`.
6. **Mano cubierta:** encoge el hueso de la mano a `covered_hand_scale`.
7. **Guía de antebrazo:** en lugar del paso 2, pone la muñeca en la guía y el antebrazo a lo largo
   de su eje; el brazo llega al codo deslizando el hombro y encogiéndose o estirándose
   (`guided_stretch`, 0,6–1,4).
8. **Grosor:** con `forearm_thickness` < 1, estrecha el antebrazo alrededor de su eje.

Al terminar guarda los marcos de antebrazo, palma y codo (`get_forearm_frame`, `get_hand_frame`,
`get_elbow`, en espacio del esqueleto) y emite `modification_processed`.

## Ajustes

| Propiedad | Por defecto | Nota |
|---|---|---|
| `elbow_direction` | (0,6, −1, −0,4) | x fuera, y arriba, z adelante (se refleja por lado). |
| `shoulder_slide` | 0,05 m | Bájalo si el pecho se deforma. |
| `arm_stretch` | 1,25 | Súbelo si el hombro se desplaza mucho. |
| `twist_share` | 0,6 | 0 = todo el giro en la muñeca. Solo gira el antebrazo: no cambia el brazo junto al hombro (un brazo «aplastado» ahí suele ser el corte abierto del modelo, ver [modelos](modelos-y-huesos.md#requisitos-del-modelo)). |
| `lengthen` | 1,0 | Lo fija `GXDKPlayerAvatar` (DEC-143), antes de `configure()`. |
| `trigger_curl`, `grip_curl`, `thumb_curl`, `rest_curl` | 55°, 75°, 30°, 13° | Solo para el cierre propio (sin mano de GXDK). |
| `trigger_action`, `grip_action` | `trigger`, `grip` | |

## `GXDKTwoBoneIK`

IK analítica de dos huesos (brazo-antebrazo o muslo-pierna) en espacio del esqueleto. **No supone
hacia qué eje local apunta cada hueso**: gira cada uno con la rotación mínima para que su hijo en
reposo quede donde toca. Por eso vale igual para Blender, Mixamo o un retarget de Godot.

- `lengths(skel, root, mid, tip) -> Vector2`.
- `solve(skel, root, mid, tip, length, target, pole, …)`: desliza la raíz, estira y, si no
  llega, deja la punta corta. Devuelve dónde queda la punta. `lengthen` indica que los huesos ya
  van alargados.
- `aim_bone(skel, bone, child, from, to, stretch)`.

## Escala no uniforme y dedos

Con el brazo alargado (escala no uniforme), la pose global de un dedo arrastra un error numérico y
`set_bone_global_pose` falla con «must be normalized» (el dedo salta y el log se llena). Por eso
los dedos se giran con `_rotate_bone_global`, que solo fija la rotación local.
