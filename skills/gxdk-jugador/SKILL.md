---
name: gxdk-jugador
description: Montar el arranque y el jugador XR de un juego con GXDK Advance (addons/godot-xr-development-kit) — main.tscn con GXDKStaging, stages con GXDKStageBase, cambiar de escena con load_scene, pantalla de carga configurable (logo, fondo, texto, siempre visible, tiempo mínimo), el jugador gxdk_character_body_3d.tscn, acciones de entrada, Jolt y las capas de física GXDKPhysicsLayers. Úsala al crear o reorganizar escenas XR, al tocar la pantalla de carga o el cambio de nivel, al configurar project.godot para XR o capas, o si el jugador no aparece, no colisiona o no coge nada por las capas.
---

# Jugador XR y staging con GXDK Advance

Rutas desde la raíz del juego: el kit está en `addons/godot-xr-development-kit/` (abajo,
`<kit>`). Antes de nada, lee `<kit>/DOC/caracteristicas/staging-y-carga.md` y, si vas a tocar el
jugador, `<kit>/DOC/arquitectura/rig-jugador.md`. No edites ficheros de `<kit>/`: lo que cambie
por juego va en la instancia (propiedades del inspector) o en una subclase del juego.

## Montaje

1. **`main.tscn`** instancia `res://addons/godot-xr-development-kit/staging/gxdk_staging.tscn` y
   pone en `main_scene` la primera stage. Ponla como escena principal del proyecto.
2. **Cada nivel (stage)** es una escena cuya raíz extiende `GXDKStageBase`
   (`<kit>/staging/base_stages/gxdk_stage_base.gd`). Ganchos que se pueden sobrescribir:
   `scene_loaded(user_data)`, `scene_visible(user_data)`, `scene_pre_exiting(user_data)`,
   `scene_exiting(user_data)` y `pose_recentered()`. Llama siempre a `super()`.
3. **Cambiar de nivel:** desde la stage, `load_scene("res://...", user_data)` (o la señal
   `request_load_scene`). No uses `get_tree().change_scene_to_file()`: te saltas la pantalla de
   carga y el fundido.
4. **Jugador:** una instancia por stage de
   `res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn` (manos de GXDK), o de
   `res://addons/godot-xr-development-kit/body/gxdk_avatar_character_body_3d.tscn` si quieres brazos
   o cuerpo (skill `gxdk-avatar`).

## Pantalla de carga (propiedades de `GXDKStaging`, en la instancia de `main.tscn`)

Grupo **Loading Screen** del inspector, sin «Editable Children» (parches P4 y P5 del fork):
`loading_screen_logo`, `loading_screen_splash`, `loading_screen_continue_text`,
`loading_screen_button_icon`, `always_show_loading_screen` (también con la escena en caché) y
`minimum_loading_screen_time` (segundos). Vacío o por defecto = como GXDK original. Para que
siempre se vea un mínimo de 1,5 s: `always_show_loading_screen = true` y
`minimum_loading_screen_time = 1.5`. `prompt_for_continue` pide mantener el gatillo.

## project.godot

- **Motor de física:** pon `physics/3d/physics_engine = "Jolt Physics"`. Si no lo fijas, Godot
  4.7 usa Godot Physics. Todo el kit se ha medido con Jolt (`<kit>/DOC/arquitectura/fisica-y-utilidades.md#jolt`),
  y el plugin avisa en el editor si no lo usas.
- **Acciones de entrada:** el kit usa por defecto `grip`, `trigger`, `primary` (stick),
  `primary_click` y las poses `palm_pose`/`grip`. Si tu action map usa otros nombres, añade estas
  acciones o cambia las propiedades de cada nodo. Los dedos con mandos leen también, si existen,
  `trigger_touch`, `primary_touch`, `ax_touch`, `by_touch`, `thumbrest_touch`,
  `trigger_proximity`, `thumb_proximity` y `trigger_curl`.
- **Capas de física:** usa las constantes de `GXDKPhysicsLayers` (`<kit>/misc/gxdk_physics_layers.gd`)
  en vez de números: `WORLD` (1), `PICKABLE` (2), `PROJECT_SOLID` (3-8, chocan con el jugador),
  `HANDLE` (19), `UI_POINTER` (20), `ZONE` (21), `PLAYER_PROBE` (22), `INACTIVE` (23); la 32 es de
  GXDK y no se toca. Máscaras: `PLAYER_BODY_MASK` (1-8) y `PICKUP_MASK` (2 y 19). Los nombres
  para `layer_names/3d_physics/layer_n` están en `GXDKPhysicsLayers.LAYER_NAMES`. Detalle en
  `<kit>/DOC/arquitectura/fisica-y-utilidades.md#capas-de-física`.

## Errores habituales

- **`GXDKPickup` no coge nada:** su `collision_mask` por defecto es 1. Ponle
  `GXDKPhysicsLayers.PICKUP_MASK` y deja los agarrables en la capa 2 (y las asas en la 19).
- **El jugador choca con las asas en una puerta:** las asas van en la 19, fuera de 1-8.
- **Sin casco sale «Couldn't locate head tracker!»:** es normal. Para jugar sin casco, skill
  `gxdk-sin-casco`.
- **`GXDKStaticPlayerRig` está obsoleto** (problemas de recentrado): usa el `CharacterBody3D`.
