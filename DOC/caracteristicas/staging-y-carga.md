# Staging, carga y fundido

> **Cuándo leer:** configuras el arranque, la pantalla de carga o las transiciones.
> **Fuentes:** `staging/`, `effects/fade/`. Flujo y hooks: [ciclo-de-vida.md](../arquitectura/ciclo-de-vida.md).
> Comprobado contra el código el 2026-11-28 (parches P4 y P5).

## Montaje mínimo

1. `main.tscn` instancia `staging/gxdk_staging.tscn` y pone en `main_scene` la primera stage.
2. Cada stage es una escena cuya raíz extiende `GXDKStageBase` y contiene el jugador
   (`XROrigin3D` + `XRCamera3D`).
3. Para cambiar de escena, la stage llama a `load_scene(ruta, user_data)`.

La pantalla de carga se configura en la propia instancia de `gxdk_staging.tscn` de `main.tscn`
(grupo **Loading Screen** del inspector), sin editar la escena del kit ni activar «Editable
Children». Para más, hereda de `GXDKStaging` y pon el script en esa instancia.

## Opciones de `GXDKStaging` para la pantalla de carga

Parches del fork P4 y P5 ([parches](../modificaciones/parches-al-nucleo.md)). Por defecto no
cambian nada.

| Propiedad | Por defecto | Qué hace |
|---|---|---|
| `always_show_loading_screen` | `false` | Enseña la pantalla en **todos** los cambios de escena, también con la escena en caché, e instancia la escena con la pantalla a la vista (no con la vista en negro). |
| `minimum_loading_screen_time` | `0.0` s | Una vez enseñada, la pantalla dura al menos esto (contado desde antes de su fundido de entrada; el fundido de salida va aparte). |
| `loading_screen_logo` | vacío | Logo que gira (`spinning_logo`). Vacío: el de la escena, `icon.png` del kit. |
| `loading_screen_splash` | vacío | Imagen de fondo (`splash_screen`). Vacío: ninguna. |
| `loading_screen_continue_text` | vacío | Texto de «mantén para continuar». Vacío: «Hold trigger to continue». Si es una clave de traducción, el `Label3D` la traduce. |
| `loading_screen_button_icon` | vacío | Icono del botón antes del texto (`button_icon`). Vacío: ninguno. |

Se aplican en `_ready()` (también en el editor, como vista previa) y al cambiarlas en juego. Un
valor vacío no quita nada: deja el de la escena. Para quitar el logo, una textura transparente o
«Editable Children».

Equivalente a `StagingJuego` del juego (DEC-193): `always_show_loading_screen = true` y
`minimum_loading_screen_time = 1.5` ([extensiones](../modificaciones/extensiones-del-proyecto.md)).

## `GXDKLoadingScreen` (`Node3D`)

`follow_camera_enabled`, `follow_camera`, `follow_speed` (`Curve`), `splash_screen`,
`spinning_logo`, `progress`, `enable_press_to_continue`, `press_to_continue_text`, `button_icon`,
`activate_action`. Señal `continue_pressed`.

El logo por defecto es `icon.png` del kit. El juego lo cambió **editando** la escena
`gxdk_loading_screen.tscn` (P3); en este repo se cambia con `loading_screen_logo` de
`GXDKStaging` (P4). La barra de progreso (`progress`) aún no se dibuja (`TODO` de upstream).

## `GXDKEffectFade` (`Node3D`)

`fade` (0..1), `message`, `message_distance`, `layers` (capa de render 2). Lo usan el staging y
`GXDKPhysicalMovementHandler` (cabeza dentro de un obstáculo).

## Entornos

`staging/gxdk_staging_environment.tres` y `base_stages/gxdk_default_environment.tres`: entornos
por defecto del staging y de la stage base.
