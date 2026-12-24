# Staging, loading and fade

> **When to read:** you configure start-up, the loading screen or the transitions.
> **Sources:** `staging/`, `effects/fade/`. Flow and hooks: [lifecycle.md](../architecture/lifecycle.md).
> Checked against the code on 2026-11-28 (patches P4 and P5) and 2026-12-13 (P47, fork issue #91).

## Minimal set-up

1. `main.tscn` instances `staging/gxdk_staging.tscn` and sets the first stage in `main_scene`.
2. Each stage is a scene whose root extends `GXDKStageBase` and contains the player
   (`XROrigin3D` + `XRCamera3D`).
3. To switch scenes, the stage calls `load_scene(path, user_data)`. Run on its own (F6), without
   staging, it changes scene directly (patch P19; `is_staged()` is `false`).

The loading screen is configured on the `gxdk_staging.tscn` instance itself in `main.tscn`
(**Loading Screen** inspector group), without editing the kit's scene or enabling "Editable
Children". For more, inherit from `GXDKStaging` and put the script on that instance.

## `GXDKStaging` loading screen options

The fork's patches P4 and P5 ([patches](../changes/core-patches.md)). By default they change
nothing.

| Property | Default | What it does |
|---|---|---|
| `always_show_loading_screen` | `false` | Shows the screen on **every** scene switch, also with the scene cached, and instances the scene with the screen in view (not with a black view). |
| `minimum_loading_screen_time` | `0.0` s | Once shown, the screen lasts at least this long (counted from before its fade-in; the fade-out is extra). |
| `loading_screen_logo` | empty | Spinning logo (`spinning_logo`). Empty: the scene's, the kit's `icon.png`. |
| `loading_screen_splash` | empty | Background image (`splash_screen`). Empty: none. |
| `loading_screen_continue_text` | empty | "Hold to continue" text. Empty: "Hold trigger to continue". If it is a translation key, the `Label3D` translates it. |
| `loading_screen_button_icon` | empty | Button icon before the text (`button_icon`). Empty: none. |

They are applied in `_ready()` (also in the editor, as a preview) and when changed in game. An
empty value removes nothing: it keeps the scene's. To remove the logo, use a transparent texture
or "Editable Children".

For example, a loading screen on every switch: `always_show_loading_screen = true` and
`minimum_loading_screen_time = 1.5`.

## Passthrough (Mixed Reality group)

`start_in_passthrough` (`false`) starts XR showing the real world behind the scene, and turns it
on or off at runtime; `transparent_environments_in_passthrough` (`true`) gives the loading screen
and the stage transparent environments meanwhile (patch P26). Details, `GXDKStartXR`'s API and
the room's planes and anchors: [mixed reality](mixed-reality.md).

## `GXDKLoadingScreen` (`Node3D`)

`follow_camera_enabled`, `follow_camera`, `follow_speed` (`Curve`), `splash_screen`,
`spinning_logo`, `progress`, `enable_press_to_continue`, `press_to_continue_text`, `button_icon`,
`activate_action`. Signal `continue_pressed`.

The default logo is the kit's `icon.png`. The game changed it by **editing** the
`gxdk_loading_screen.tscn` scene (P3); in this repository it is changed with `GXDKStaging`'s
`loading_screen_logo` (P4). The progress bar (`progress`) is not drawn yet (an upstream `TODO`).

It processes (spins the logo and follows `follow_camera`) only while it is visible in the tree:
hidden, by itself or by a parent, it does no work every frame (P47). The staging hides it once a
stage is shown, so during play it costs nothing. In the editor it follows the same rule; its
logo's turn is still not saved (P37).

`GXDKStaging` loads stages with `ResourceLoader.load_threaded_request()` on one thread, as
upstream. `load_with_sub_threads` (**Loading Screen** group, off) passes `use_sub_threads`, so the
stage's dependencies load on several threads; the progress handed to `progress` works the same
(P47). **Leave it off** unless every stage has been loaded with it on the target device: with
Godot 4.8 and a GPU it froze the main thread on D3D12 and never finished on Vulkan when shaders and
scripts compiled during the load (a game's first launch), while headless it worked (fork issue
#91, KIT-54). The stage is instanced on the main thread, behind the fade or the loading screen.

## `GXDKEffectFade` (`Node3D`)

`fade` (0..1), `message`, `message_distance`, `layers` (render layer 2). Used by the staging and
by `GXDKPhysicalMovementHandler` (head inside an obstacle). It covers the view wherever the node
is (P61, fork issue #111): under the camera the message faces the node's forward; elsewhere (under
a stage's root) it faces the viewport's current camera.

## Environments

`staging/gxdk_staging_environment.tres` and `base_stages/gxdk_default_environment.tres`: default
environments of the staging and of the base stage.
