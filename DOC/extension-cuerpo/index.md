# Extensión de cuerpo (`body/`) — índice

Módulo que sustituye las manos sueltas de GXDK por **brazos completos con IK** o por **cuerpo
completo** de cualquier humanoide, sin editar GXDK. Conserva la física, el agarre, el puntero y las
señales de las manos de GXDK: el avatar solo cambia lo que se ve, y la mano física se adapta a él.

- **Código:** `body/` de este repositorio, que en un proyecto queda en
  `res://addons/godot-xr-development-kit/body/` (KIT-03): 12 scripts (unas 4.000 líneas con cabeceras),
  `gxdk_avatar_character_body_3d.tscn` y 4 poses de dedos en `body/poses/`. Sin `plugin.cfg`
  propio: viene con el plugin GXDK y no hay que activar nada más.
- **Origen:** `addons/gxdk_cuerpo_xr/` de *the game*, traído el 2026-11-28 con la API en
  inglés (KIT-04). El juego sigue con su copia: los nombres viejos y lo que cambia al migrar están
  en [migracion-del-juego.md](migracion-del-juego.md).
- **Decisiones de origen:** DEC-108 (diseño), DEC-132 (calibración), DEC-143 (escala calibrada), DEC-149 (antebrazo),
  DEC-199, DEC-204 y DEC-206 (dedos y agarre), DEC-208 (piezas sobre el brazo) y DEC-213 (brazos
  sin calibración). Resumen en [decisiones.md](../modificaciones/decisiones.md).

| Fichero | Contenido | Léelo si… |
|---|---|---|
| [arquitectura.md](arquitectura.md) | Clases, árbol de `gxdk_avatar_character_body_3d.tscn`, qué pasa en cada frame y por qué funciona sin tocar GXDK. | Primera vez con la extensión. |
| [cuerpo-jugador.md](cuerpo-jugador.md) | `GXDKPlayerAvatar`: modos, montaje en una stage, escala, calibración, marcos públicos. | Pones el avatar en una escena o lo escalas. |
| [calibracion.md](calibracion.md) | `GXDKBodyCalibration` y `GXDKBodyMeasurements`: medir altura de ojos, brazo y envergadura, señales del paso a paso, guardar y aplicar al avatar (KIT-11). | Haces la pantalla de calibración de un juego o escalas el avatar al jugador real. |
| [mano-colision.md](mano-colision.md) | `GXDKAvatarCollisionHand`: representación externa, marco de palma, formas del avatar, encajes, mano del mando. | Tocas la mano física o un agarre propio. |
| [brazos-ik.md](brazos-ik.md) | `GXDKArmsModifier3D` (los 8 pasos) y `GXDKTwoBoneIK`. | Codos, hombros, muñecas o dedos del avatar salen mal. |
| [cuerpo-completo.md](cuerpo-completo.md) | `GXDKFullBodyModifier3D`: cabeza, tronco, piernas y pasos; cabeza oculta separando su malla (`GXDKHeadMeshSplitter`, KIT-13). | Tocas el modo de cuerpo completo. |
| [colision-antebrazo.md](colision-antebrazo.md) | `GXDKForearmCollision`: la palanca cinemática sobre el codo. | El antebrazo atraviesa cosas o frena raro. |
| [dedos-y-agarre.md](dedos-y-agarre.md) | Dedos copiados de GXDK, `GXDKControllerFingersModifier3D` (cierre de cada dedo con gatillo, agarre, toques y proximidad; acciones de OpenXR), contacto, `GXDKShapeGrabPoint`, asas y pomos. | Los dedos o el agarre no se ven naturales. |
| [modelos-y-huesos.md](modelos-y-huesos.md) | `GXDKBoneProfile`, requisitos de un modelo y cómo añadir uno nuevo. | Añades un avatar o falla la detección de huesos. |
| [piezas-sobre-el-brazo.md](piezas-sobre-el-brazo.md) | Montar armas o herramientas sobre antebrazo y mano: `forearm_guide`, `hand_covered`, grosor. | Haces un brazo-cañón, un guante o un brazal. |
| [pruebas-y-depuracion.md](pruebas-y-depuracion.md) | Pruebas sin casco (las del kit en `tests/` y las del juego), síntomas y causas. | Algo se ve mal y no sabes por qué. |
| [migracion-del-juego.md](migracion-del-juego.md) | Tabla de renombrados (juego → kit), valores por defecto que cambian y pasos para que el juego use `body/`. | Pasas el juego (u otro proyecto con `gxdk_cuerpo_xr`) a la versión del kit. |
