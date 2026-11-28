# Parches al núcleo

> **Cuándo leer:** antes de tocar cualquier fichero de GXDK o de fusionar upstream.
> **Regla:** todo cambio dentro del núcleo se apunta aquí, con su motivo, su estado y si se puede
> enviar upstream.

Comparación hecha el 2026-11-28 entre la copia del juego y `git archive 605459a` de GodotVR,
sin tener en cuenta los finales de línea. La fusión de `godotvr/main` (2026-11-28, hasta
`605459a`) no toca ninguno de estos ficheros: P1 y P2 siguen igual.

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
- **Estado en este repo:** aplicado (2026-11-28).
- **Upstream:** candidato a PR (genérico y mínimo). Borrador listo, sin abrir:
  [borradores-pr-upstream.md](borradores-pr-upstream.md#p1--suelo-csg).

## P2 · `GXDKUI2Din3D`: material nulo

- **Fichero:** `components/ui/gxdk_ui_2d_in_3d.gd`, en `_set_shader_parameters()`.
- **Cambio:** `if display_viewport:` pasa a `if display_viewport and _material != null:`, y el
  `else` a `elif _material != null:`.
- **Motivo:** el setter se llama antes de que exista el material (al cargar la escena o en el editor)
  y fallaba con `null`.
- **Estado en este repo:** **no aplicado**.
- **Upstream:** candidato a PR.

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
