---
name: gxdk-avatar
description: Poner brazos o cuerpo al jugador en un juego con GXDK Advance (carpeta body/ del kit) — GXDKPlayerAvatar con modos GXDK_HANDS, IK_ARMS y FULL_BODY, cuerpo completo de pie, sentado o automático, cabeza oculta y sombra, escala de los brazos, dedos con los mandos (GXDKControllerFingersModifier3D), agarre por forma (GXDKShapeGrabPoint), colisión del antebrazo y calibración de altura y brazos (GXDKBodyCalibration, GXDKBodyMeasurements). Úsala al montar el jugador con avatar, cambiar el modelo de brazos o de cuerpo, hacer la pantalla de calibración, o si codos, hombros, dedos, la cabeza o la escala del avatar se ven mal.
---

# Avatar y cuerpo del jugador (`body/`)

Rutas desde la raíz del juego: el kit está en `addons/godot-xr-development-kit/` (abajo,
`<kit>`). La extensión de cuerpo está en `<kit>/body/` y va con el plugin de GXDK, sin plugin
propio. Empieza por `<kit>/DOC/extension-cuerpo/index.md`; de ahí, solo la página que toque.

## Montaje en una stage

1. Instancia `res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn`
   (una por stage, llamada `Player`) en lugar de `gxdk_character_body_3d.tscn`.
2. En `Player/XROrigin3D/GXDKPlayerAvatar`, pon `mode` (`GXDK_HANDS`, `IK_ARMS` o `FULL_BODY`) y
   `arms_scene` y/o `body_scene`. Si falta el modelo del modo pedido, vuelve a `GXDK_HANDS` y avisa.
3. **Imprescindible:** si cambias propiedades dentro de la instancia, el `.tscn` de la stage debe
   acabar en `[editable path="Player"]`. Sin esa línea el editor funciona, pero **la exportación
   descarta los cambios** y en el casco no hay brazos.
4. El código del juego que busca manos debe comprobar `is GXDKCollisionHand`: eso ya incluye
   `GXDKAvatarCollisionHand`.

Propiedades, escala y API: `<kit>/DOC/extension-cuerpo/cuerpo-jugador.md`. Requisitos de un modelo
(humanoide en metros, frente a +Z, corte del hombro cerrado):
`<kit>/DOC/extension-cuerpo/modelos-y-huesos.md`.

## Lo más pedido

| Quiero… | Cómo | Dónde leer |
|---|---|---|
| Cuerpo sentado | `posture = SEATED` si lo sabe el juego, o `AUTO` (ojos entre 0,55 y 0,85 de la altura de pie durante 1,5 s); señal `seated_changed` | `cuerpo-completo.md#sentado-kit-14` |
| Que no se vea la cabeza propia | `hide_head` / `hide_neck` (por defecto activos); con `cast_shadows` la sombra conserva la cabeza | `cuerpo-completo.md#cabeza-oculta-kit-13` |
| Brazos a la medida del jugador | `player_arm_length` o calibración; con modelos estilizados, `scale_by_arm_length = false` | `cuerpo-jugador.md` |
| Medir altura y brazos | Nodo `GXDKBodyCalibration`: `start()`, señales `step_started`, `countdown`, `finished(measurements)`, `cancelled(reason)`; guarda el `GXDKBodyMeasurements` con `ResourceSaver` y aplícalo con `apply_to()` o `apply_targets` | `calibracion.md` |
| Dedos que siguen al mando | Lo hace solo `GXDKControllerFingersModifier3D` con gatillo, agarre, toques y proximidad | `dedos-y-agarre.md` |
| Que la mano encaje en la forma de un objeto | `GXDKShapeGrabPoint` (caja, cilindro o esfera) en vez de `GXDKGrabPoint` | `dedos-y-agarre.md` |
| Que el antebrazo no atraviese mesas | `GXDKForearmCollision` (ya viene en la escena) | `colision-antebrazo.md` |
| Un arma o herramienta sobre el brazo | `forearm_guide`, `hand_covered` | `piezas-sobre-el-brazo.md` |

Todas las páginas de la tabla están en `<kit>/DOC/extension-cuerpo/`.

## Errores habituales

- **En el casco no hay brazos y en el editor sí:** falta `[editable path="Player"]`.
- **Brazo «aplastado» junto al hombro:** es el corte abierto del modelo, no la IK. Ciérralo.
- **Manchas negras en un ojo con sombras:** el kit ya no escala el hueso de la cabeza (KIT-13); si
  lo hace el juego, quítalo.
- **Las poses de dedos de `GXDKFingerPoses` se hicieron para la mano de GXDK:** en el avatar pueden
  quedar algo separadas o hundidas. Para el avatar, `GXDKShapeGrabPoint`.
- Síntomas y causas: `<kit>/DOC/extension-cuerpo/pruebas-y-depuracion.md`. Lo que solo se ha
  probado sin casco está en `<kit>/DOC/modificaciones/decisiones.md#pendiente-de-validar-en-el-casco`.
