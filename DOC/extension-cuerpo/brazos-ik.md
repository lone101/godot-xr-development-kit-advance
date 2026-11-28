# Brazos con IK: `ModificadorBrazosXR` e `IKDosHuesos`

> **Cuándo leer:** codos, hombros, muñecas o dedos del avatar salen mal colocados.
> **Fuentes:** `addons/gxdk_cuerpo_xr/modificador_brazos_xr.gd` (784 líneas), `ik_dos_huesos.gd` (83).

`ModificadorBrazosXR` es un `SkeletonModifier3D` que crea `CuerpoJugadorXR` como hijo del
esqueleto del avatar. **No sale en el inspector**: se accede con
`cuerpo.get_esqueleto().get_node("ModificadorBrazosXR")`. En cuerpo completo va detrás de
`ModificadorCuerpoXR`, que ya ha colocado los hombros.

## Los 8 pasos por lado y frame

1. **Mano:** el hueso de la mano va a la pose de su `GXDKCollisionHand`, con la palma alineada con
   la de GXDK. Por eso colisión, agarre y puntero siguen valiendo.
2. **Codo:** `IKDosHuesos`. Si el mando queda fuera de alcance, el hombro se desliza hasta
   `desliz_hombro` (5 cm) y el brazo se estira hasta `estirar_brazo` (×1,25); si aun así no llega,
   la mano se queda corta. El antebrazo se lleva `reparto_giro` (0,6) del giro de la mano, como el
   radio sobre el cúbito, para que la muñeca no se retuerza. El codo apunta a `direccion_codo`.
3. **Dedos:** ver [dedos-y-agarre.md](dedos-y-agarre.md).
4. **Gestos** pedidos con `gesto()`: `impulso` (la palma se abre y retrocede `retroceso`) y
   `apoyo` (se abre y avanza `avance_apoyo`).
5. **Formas de colisión:** pasa a la mano la palma y las falanges tal como han quedado
   (`ManoColisionXR.fijar_formas_avatar`), con `grosor_dedo`, `radio_dedo_min`,
   `grosor_palma_min` y `largo_punta`. Se activa con `formas_avatar`.
6. **Mano cubierta:** encoge el hueso de la mano a `escala_mano_cubierta`.
7. **Guía de antebrazo:** en lugar del paso 2, pone la muñeca en la guía y el antebrazo a lo largo
   de su eje; el brazo llega al codo deslizando el hombro y encogiéndose o estirándose
   (`estirar_guiado`, 0,6–1,4).
8. **Grosor:** con `grosor_antebrazo` < 1, estrecha el antebrazo alrededor de su eje.

Al terminar guarda los marcos de antebrazo, palma y codo (`get_marco_antebrazo`, `get_marco_mano`,
`get_codo`, en espacio del esqueleto) y emite `modification_processed`.

## Ajustes

| Propiedad | Por defecto | Nota |
|---|---|---|
| `direccion_codo` | (0,6, −1, −0,4) | x fuera, y arriba, z adelante (se refleja por lado). |
| `desliz_hombro` | 0,05 m | Bájalo si el pecho se deforma. |
| `estirar_brazo` | 1,25 | Súbelo si el hombro se desplaza mucho. |
| `reparto_giro` | 0,6 | 0 = todo el giro en la muñeca. |
| `alargar` | 1,0 | Lo fija `CuerpoJugadorXR` (DEC-143), antes de `configurar()`. |
| `curva_gatillo`, `curva_agarre`, `curva_pulgar`, `curva_reposo` | 55°, 75°, 30°, 13° | Solo para el cierre propio (sin mano de GXDK). |
| `accion_gatillo`, `accion_agarre` | `trigger`, `grip` | |

## `IKDosHuesos`

IK analítica de dos huesos (brazo-antebrazo o muslo-pierna) en espacio del esqueleto. **No supone
hacia qué eje local apunta cada hueso**: gira cada uno con la rotación mínima para que su hijo en
reposo quede donde toca. Por eso vale igual para Blender, Mixamo o un retarget de Godot.

- `largos(skel, raíz, medio, punta) -> Vector2`.
- `resolver(skel, raíz, medio, punta, largo, objetivo, polo, …)`: desliza la raíz, estira y, si no
  llega, deja la punta corta. Devuelve dónde queda la punta. `alargar` indica que los huesos ya
  van alargados.
- `apuntar(skel, hueso, hijo, desde, hacia, estirar)`.

## Escala no uniforme y dedos

Con el brazo alargado (escala no uniforme), la pose global de un dedo arrastra un error numérico y
`set_bone_global_pose` falla con «must be normalized» (el dedo salta y el log se llena). Por eso
los dedos se giran con `_girar_hueso_global`, que solo fija la rotación local.
