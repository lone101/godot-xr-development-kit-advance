# Lifecycle: XR start-up, staging and stages

> **When to read:** you touch start-up, transitions between scenes or the loading screen.
> **Sources:** `staging/gxdk_staging.gd`, `staging/gxdk_start_xr.gd`,
> `staging/base_stages/gxdk_stage_base.gd`, `staging/loading_screen/`.

## Flow

```mermaid
sequenceDiagram
    participant Main as main.tscn
    participant St as GXDKStaging
    participant X as GXDKStartXR
    participant LS as LoadingScreen + Fade
    participant S as GXDKStageBase (stage)
    Main->>St: instances gxdk_staging.tscn
    St->>X: initialize()
    X-->>St: xr_started (asynchronous on Quest)
    St->>LS: fade and loading screen
    St->>St: loads main_scene in the background
    St->>S: instances it in $Scene
    St->>S: scene_loaded(user_data)
    St->>LS: hides the loading screen and fades to the stage
    St->>S: scene_visible(user_data)
    S-->>St: request_load_scene / request_reset_scene / request_exit_to_main_menu
    St->>S: scene_pre_exiting → scene_exiting
```

## `GXDKStartXR`

- `class_name GXDKStartXR`, a single active instance (`get_singleton()`).
- Signals: `xr_started`, `xr_ended`, `xr_failed_to_start`, `xr_pose_recenter`.
- `xr_started` and `xr_ended` follow the input focus: `xr_ended` also comes when the system menu
  opens. To pause or hide the hands meanwhile, use `GXDKFocusPause`
  ([staging and loading](../features/staging-and-loading.md#gxdkfocuspause-node-the-system-menu-or-the-headset-taken-off-fork-issue-116)).
- Properties: `physics_rate_multiplier`, `target_refresh_rate`, `hmd_viewport`. They belong to
  the `StartXR` node, **not** to `GXDKStaging`.
- On Quest start-up is asynchronous: do not assume XR is ready in the first `_ready()`. Use the
  signal or `is_xr_active()`.

## `GXDKStaging`

- `@tool`. Expected children: `$Fade`, `$Player/XROrigin3D`, `$Player/XROrigin3D/XRCamera3D`,
  `$LoadingScreen`, `$Scene`, `$StartXR`.
- Properties: `main_scene` (first stage) and `prompt_for_continue` (hold the trigger to
  continue). **Loading Screen** group (patches P4 and P5): `always_show_loading_screen`,
  `minimum_loading_screen_time`, `load_with_sub_threads` (P47, off) and the loading screen's
  logo, splash, text and icon
  ([staging and loading](../features/staging-and-loading.md#gxdkstaging-loading-screen-options)).
- Signals: `showing_loading_screen`, `showing_loaded_scene`.
- `load_scene(path, user_data)`: fades to black, unloads the previous stage and loads the new one
  in the background, on one thread unless `load_with_sub_threads` is on (P47; the stage is
  always instanced on the main thread). By default it **only shows the loading screen if the scene has not finished
  loading** when the fade ends (or if it has to ask to "continue"). With cached scenes, the
  `instantiate()` (which can take seconds) happens with a black view. With
  `always_show_loading_screen` (P5) the screen is always shown and the scene is instanced with
  it in view, after `minimum_loading_screen_time`, if set.

## `GXDKStageBase`

Every playable stage extends this class and contains an `XROrigin3D` with an `XRCamera3D` (it
shows configuration warnings if they are missing).

| Hook | When |
|---|---|
| `scene_loaded(user_data)` | Instanced; makes its camera and origin current. |
| `scene_visible(user_data)` | The fade-in finished. |
| `scene_pre_exiting(user_data)` | Leaving starts. |
| `scene_exiting(user_data)` | It is unloaded. |
| `pose_recentered()` | The runtime recentred the pose. |

Requests: `load_scene()`, `reset_scene()`, `exit_to_main_menu()`; the matching signals are
`request_load_scene`, `request_reset_scene` and `request_exit_to_main_menu`. A stage never
handles the `$Scene` container directly. `user_data` passes data between stages without global
state. A stage that does not hang from a `GXDKStaging` (`is_staged()` false: run with F6 or from a
test) and whose signal nobody listens to handles the request itself: `change_scene_to_file()`,
`reload_current_scene()` or the project's main scene, without fade and losing `user_data` (patch
P19).

## Without a headset (desktop)

Without a headset, OpenXR does not start and the only camera (`XRCamera3D`) does not become
`current`: the window stays black. `GXDKDesktopSimulator` (`debug/`, KIT-07) solves it as an
autoload: it simulates the head and the controllers and makes the camera of the current origin
current, also when the stage changes ([desktop simulator](../features/desktop-simulator.md)).
