# Ciclo de vida: arranque XR, staging y stages

> **Cuándo leer:** tocas el arranque, las transiciones entre escenas o la pantalla de carga.
> **Fuentes:** `staging/gxdk_staging.gd`, `staging/gxdk_start_xr.gd`,
> `staging/base_stages/gxdk_stage_base.gd`, `staging/loading_screen/`.

## Flujo

```mermaid
sequenceDiagram
    participant Main as main.tscn
    participant St as GXDKStaging
    participant X as GXDKStartXR
    participant LS as LoadingScreen + Fade
    participant S as GXDKStageBase (stage)
    Main->>St: instancia gxdk_staging.tscn
    St->>X: initialize()
    X-->>St: xr_started (asíncrono en Quest)
    St->>LS: fundido y pantalla de carga
    St->>St: carga main_scene en segundo plano
    St->>S: instancia en $Scene
    St->>S: scene_loaded(user_data)
    St->>LS: oculta la carga y funde a la stage
    St->>S: scene_visible(user_data)
    S-->>St: request_load_scene / request_reset_scene / request_exit_to_main_menu
    St->>S: scene_pre_exiting → scene_exiting
```

## `GXDKStartXR`

- `class_name GXDKStartXR`, una sola instancia activa (`get_singleton()`).
- Señales: `xr_started`, `xr_ended`, `xr_failed_to_start`, `xr_pose_recenter`.
- Propiedades: `physics_rate_multiplier`, `target_refresh_rate`, `hmd_viewport`. Son del nodo
  `StartXR`, **no** de `GXDKStaging`.
- En Quest el inicio es asíncrono: no supongas XR listo en el primer `_ready()`. Usa la señal o
  `is_xr_active()`.

## `GXDKStaging`

- `@tool`. Hijos esperados: `$Fade`, `$Player/XROrigin3D`, `$Player/XROrigin3D/XRCamera3D`,
  `$LoadingScreen`, `$Scene`, `$StartXR`.
- Propiedades: `main_scene` (primera stage) y `prompt_for_continue` (mantener el gatillo para
  continuar). Grupo **Loading Screen** (parches P4 y P5): `always_show_loading_screen`,
  `minimum_loading_screen_time` y el logo, fondo, texto e icono de la pantalla de carga
  ([staging y carga](../caracteristicas/staging-y-carga.md#opciones-de-gxdkstaging-para-la-pantalla-de-carga)).
- Señales: `showing_loading_screen`, `showing_loaded_scene`.
- `load_scene(path, user_data)`: funde a negro, descarga la stage anterior y carga la nueva en
  segundo plano. Por defecto **solo enseña la pantalla de carga si la escena aún no ha terminado
  de cargar** al acabar el fundido (o si hay que pedir «continuar»). Con escenas en caché, el
  `instantiate()` (que puede tardar segundos) ocurre con la vista en negro. Con
  `always_show_loading_screen` (P5) la pantalla sale siempre y la escena se instancia con ella a la
  vista, tras `minimum_loading_screen_time`, si lo hay. Es lo que el juego hacía con `StagingJuego`
  ([extensiones del proyecto](../modificaciones/extensiones-del-proyecto.md)).

## `GXDKStageBase`

Toda stage jugable extiende esta clase y contiene un `XROrigin3D` con `XRCamera3D` (si faltan,
da avisos de configuración).

| Hook | Momento |
|---|---|
| `scene_loaded(user_data)` | Instanciada; hace actuales su cámara y su origen. |
| `scene_visible(user_data)` | Terminó el fundido de entrada. |
| `scene_pre_exiting(user_data)` | Empieza la salida. |
| `scene_exiting(user_data)` | Se descarga. |
| `pose_recentered()` | El runtime recentró la pose. |

Peticiones: `load_scene()`, `reset_scene()`, `exit_to_main_menu()`; las señales equivalentes son
`request_load_scene`, `request_reset_scene` y `request_exit_to_main_menu`. Una stage nunca manipula
el contenedor `$Scene` directamente. `user_data` pasa datos entre stages sin estado global.

## Sin casco (escritorio)

Sin visor, OpenXR no arranca y la única cámara (`XRCamera3D`) no pasa a ser `current`: la
ventana queda en negro. Lo resuelve `GXDKDesktopSimulator` (`debug/`, KIT-07), como autoload:
simula la cabeza y los mandos y hace actual la cámara del origen actual, también al cambiar de
stage ([simulador de escritorio](../caracteristicas/simulador-de-escritorio.md)).
