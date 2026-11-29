---
name: gxdk-migrar
description: Pasar un juego al kit GXDK Advance desde el Godot XR Development Kit original de GodotVR, desde XR Tools, o desde el módulo de cuerpo gxdk_cuerpo_xr (CuerpoJugadorXR, ManoColisionXR, PuntoAgarreXR, jugador_xr.tscn) — sustituir el addon, renombrar clases, propiedades, señales y nodos con la tabla de migración, revisar escenas con [editable path], y qué cambia de comportamiento (parches P1-P9). Úsala al actualizar o sustituir addons/godot-xr-development-kit, al ver errores de clases o rutas que ya no existen tras actualizar el kit, o al quitar addons/gxdk_cuerpo_xr.
---

# Migrar un juego a GXDK Advance

Rutas desde la raíz del juego: el kit está en `addons/godot-xr-development-kit/` (abajo,
`<kit>`). Haz la migración **en una rama del juego**, nunca en `main`, y pasa sus pruebas sin casco
al acabar (skill `gxdk-sin-casco`).

## Desde el GXDK original (GodotVR)

GXDK Advance es un fork: las rutas `res://addons/godot-xr-development-kit/...` y las clases `GXDK*`
son las mismas. Sustituye la carpeta del addon y revisa lo que cambia de comportamiento:
`<kit>/DOC/modificaciones/parches-al-nucleo.md` (P1-P9). Lo que más se nota:

- **P8:** las poses de dedos del objeto cogido ya no se escriben en `GXDKCollisionHand.finger_poses`.
  Si el juego las leía de ahí, usa `get_current_finger_poses()`. Las poses propias de la mano ya
  no se pierden al soltar.
- **P9:** el editor tiene un panel nuevo, «GXDK Grab Pose». No cambia nada en ejecución.
- **P4/P5:** opciones nuevas de la pantalla de carga en `GXDKStaging`. Por defecto, todo igual.
- Los valores por defecto de upstream no cambian (`collision_mask = 1` incluido). Las capas
  recomendadas están en `GXDKPhysicsLayers` (skill `gxdk-jugador`).

Si el juego viene de **XR Tools**, no hay equivalencia directa: busca restos `res://addons/godot-xr-tools...`
y rehazlo con los nodos de `<kit>/DOC/caracteristicas/index.md`.

## Desde `gxdk_cuerpo_xr` (módulo de cuerpo del juego)

La tabla de renombrados completa (clases, ficheros, nodos, propiedades, métodos, señales, gestos y
papeles de huesos) está en `<kit>/DOC/extension-cuerpo/migracion-del-juego.md`. Léela entera antes
de empezar. Resumen de clases:

| Antes | Ahora |
|---|---|
| `CuerpoJugadorXR` | `GXDKPlayerAvatar` |
| `ManoColisionXR` | `GXDKAvatarCollisionHand` |
| `ModificadorBrazosXR` · `ModificadorCuerpoXR` · `ModificadorMandoXR` | `GXDKArmsModifier3D` · `GXDKFullBodyModifier3D` · `GXDKControllerFingersModifier3D` |
| `AntebrazoColisionXR` · `PuntoAgarreXR` · `PerfilHuesosXR` · `IKDosHuesos` | `GXDKForearmCollision` · `GXDKShapeGrabPoint` · `GXDKBoneProfile` · `GXDKTwoBoneIK` |
| `res://addons/gxdk_cuerpo_xr/jugador_xr.tscn` | `res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn` |

Pasos:

1. Sustituye `addons/godot-xr-development-kit/` por el kit (ya trae `body/`).
2. En todas las stages, cambia la escena del jugador por la del kit y los nodos de los overrides
   (`CuerpoJugadorXR` → `GXDKPlayerAvatar`, `AntebrazoIzquierdo`/`Derecho` →
   `LeftForearmCollision`/`RightForearmCollision`). Mantén `[editable path="Player"]`.
3. Renombra en los scripts según la tabla. Busca también las **cadenas**: `has_method("...")`,
   `get(&"...")`, `call("...")` y los nombres de gestos.
4. `hand_ratio = 0.27` si quieres el mismo aspecto que antes (el kit usa 0,30 por defecto).
5. La calibración (`ConfigManager.medir_cuerpo()`) pasa a `GXDKBodyCalibration`:
   `<kit>/DOC/extension-cuerpo/calibracion.md#diferencias-con-el-juego`.
6. Borra `addons/gxdk_cuerpo_xr/` cuando nada lo use. Busca su ruta en `.tscn`, `.tres` y `.gd`.

## Errores habituales

- **«Could not find type CuerpoJugadorXR» o un `.tscn` que no abre:** quedó una referencia
  antigua. Busca el nombre en todo el proyecto, incluidos los `.tscn`.
- **Tras exportar no hay brazos:** falta `[editable path="Player"]` en la stage.
- **UID inválidos tras copiar el addon:** abre el proyecto una vez en el editor para que Godot
  rehaga la caché. No edites los UID a mano.
