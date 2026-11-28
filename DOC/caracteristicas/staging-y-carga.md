# Staging, carga y fundido

> **Cuándo leer:** configuras el arranque, la pantalla de carga o las transiciones.
> **Fuentes:** `staging/`, `effects/fade/`. Flujo y hooks: [ciclo-de-vida.md](../arquitectura/ciclo-de-vida.md).

## Montaje mínimo

1. `main.tscn` instancia `staging/gxdk_staging.tscn` y pone en `main_scene` la primera stage.
2. Cada stage es una escena cuya raíz extiende `GXDKStageBase` y contiene el jugador
   (`XROrigin3D` + `XRCamera3D`).
3. Para cambiar de escena, la stage llama a `load_scene(ruta, user_data)`.

Para personalizar el comportamiento, hereda de `GXDKStaging` y pon el script en la instancia de
`main.tscn`. Ejemplo del juego: `StagingJuego`, que enseña la carga siempre durante un tiempo
mínimo ([extensiones](../modificaciones/extensiones-del-proyecto.md)).

## `GXDKLoadingScreen` (`Node3D`)

`follow_camera_enabled`, `follow_camera`, `follow_speed` (`Curve`), `splash_screen`,
`spinning_logo`, `progress`, `enable_press_to_continue`, `press_to_continue_text`, `button_icon`,
`activate_action`. Señal `continue_pressed`.

El logo por defecto es `icon.png` del kit. El juego lo cambió **editando** la escena
`gxdk_loading_screen.tscn`, así que es un parche: debería ser una propiedad o una escena heredada
([backlog](../evolucion/backlog.md)).

## `GXDKEffectFade` (`Node3D`)

`fade` (0..1), `message`, `message_distance`, `layers` (capa de render 2). Lo usan el staging y
`GXDKPhysicalMovementHandler` (cabeza dentro de un obstáculo).

## Entornos

`staging/gxdk_staging_environment.tres` y `base_stages/gxdk_default_environment.tres`: entornos
por defecto del staging y de la stage base.
