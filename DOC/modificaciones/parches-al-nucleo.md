# Parches al núcleo

> **Cuándo leer:** antes de tocar cualquier fichero de GXDK o de fusionar upstream.
> **Regla:** todo cambio dentro del núcleo se apunta aquí, con su motivo, su estado y si se puede
> enviar upstream.

Comparación hecha el 2026-11-28 entre la copia del juego y `git archive 605459a` de GodotVR,
sin tener en cuenta los finales de línea. La fusión de `godotvr/main` (2026-11-28, hasta
`605459a`) no toca ninguno de estos ficheros. P1 y P2 están aplicados en este repo desde el
2026-11-28; P3 no se trae.

## P1 · `GXDKRaycastBody`: suelo CSG

- **Fichero:** `player/movement_providers/gxdk_raycast_body.gd`, en `_process_locomotion`.
- **Cambio:** `var collision_object : CollisionObject3D = collision.collider` pasa a
  `var collision_object = collision.collider` (sin tipo), con un comentario en inglés de dos líneas
  que explica por qué.
- **Motivo:** un `CSGShape3D` con `use_collision` no hereda de `CollisionObject3D`. La asignación
  daba `SCRIPT ERROR` en el hilo de física y rompía el frame de OpenXR
  (`XR_ERROR_CALL_ORDER_INVALID`). Las comprobaciones `is StaticBody3D` / `is RigidBody3D` que vienen
  después siguen siendo seguras; un CSG se trata con fricción por defecto (1,0).
- **Origen:** commit `cd5e0b47` del juego (2026-08-21).
- **Comprobado (sin casco):** en Godot 4.7.2 `--headless`, un rayo contra un `CSGBox3D` con
  `use_collision` devuelve el CSG como `collider`; asignarlo a una variable `CollisionObject3D` da
  `SCRIPT ERROR: Trying to assign value of type 'CSGBox3D'…` y sin tipo funciona. No se ha probado
  el `GXDKRaycastBody` completo andando sobre CSG ni en el casco.
  gdlint no añade problemas a los que el fichero ya trae de upstream
  ([detalle](borradores-pr-upstream.md#cómo-enviarlo)).
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** candidato a PR (genérico y mínimo). Borrador listo, sin abrir:
  [borradores-pr-upstream.md](borradores-pr-upstream.md#p1--suelo-csg).

## P2 · `GXDKUI2Din3D`: material nulo

- **Fichero:** `components/ui/gxdk_ui_2d_in_3d.gd`, en `_set_shader_parameters()`.
- **Cambio:** `if display_viewport:` pasa a `if display_viewport and _material != null:`, y el
  `else` a `elif _material != null:`.
- **Motivo:** con `custom_material` el nodo nunca crea su `ShaderMaterial` interno (`_material`
  sigue `null`), pero `_set_shader_parameters()` se sigue llamando desde los setters de
  `display_subrect` y `display_viewport` y desde `_process()`. Como `_viewport_size` no se actualiza,
  `_process()` lo repite en cada frame: `SCRIPT ERROR: Cannot call method 'set_shader_parameter' on
  a null value` en bucle, que en el juego congelaba el arranque.
- **Origen:** commit `45654838` del juego (2026-08-30), con un `GXDKUI2Din3D` con `custom_material`
  en `scenes/hub/entorno_casa.tscn`.
- **Comprobado (sin casco):** en Godot 4.7.2 `--headless`, un `GXDKUI2Din3D` con `SubViewport` y
  `custom_material`: antes, el error al cambiar `display_subrect` y en cada `_process()`; después,
  ninguno. Sin `custom_material`, los parámetros (`albedo_texture`, `uv_scale`) se siguen poniendo y
  la textura pasa a `null` al quitar el viewport. No se ha probado en el casco.
  gdlint no añade problemas a los que el fichero ya trae de upstream
  ([detalle](borradores-pr-upstream.md#cómo-enviarlo)).
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** candidato a PR. Borrador listo, sin abrir:
  [borradores-pr-upstream.md](borradores-pr-upstream.md#p2--material-nulo-en-la-ui).

## P3 · Pantalla de carga: logo del juego

- **Fichero:** `staging/loading_screen/gxdk_loading_screen.tscn`.
- **Cambio:** la textura `2_y53v2` pasa de `icon.png` del kit a `res://assets/logo/logoV3_256.png`.
- **Motivo:** marca del juego.
- **Problema:** es un dato del juego dentro del núcleo. **No debe pasar a este repo.** La solución
  es configurarlo desde fuera (propiedad en `GXDKStaging` o escena heredada; ver
  [backlog](../evolucion/backlog.md)).

## Re-guardados sin cambio funcional

Godot 4.7 volvió a guardar `hands/gxdk_hand_palm.shape`, `hands/gxdk_hand_digit.shape`,
`shaders/highlight_by_vertex.material` (binarios) y `hands/gltf/ghost_material.tres` (quita
`load_steps`). Son ruido: no hay que llevarlos a este repo. Si el kit sube a 4.7, se regenerarán
solos.

## Cambios en el proyecto, no en el núcleo

- **Action map** (`openxr_action_map.tres` del juego): añade `grip` (float), `primary_click` (bool) y
  `primary` (Vector2) con las mismas asociaciones que las antiguas `grab`/`teleport`/`move`
  (DEC-63), y `trigger_touch`/`thumb_touch` solo en el perfil Touch (DEC-206).
- **`.gxdk-source-commit`**: fichero del juego con el SHA de upstream de su copia.
