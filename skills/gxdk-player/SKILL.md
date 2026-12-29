---
name: gxdk-player
description: Set up the start-up and the XR player of a game with GXDK Advance (addons/gxdk_advance) — main.tscn with GXDKStaging, stages with GXDKStageBase, switching scenes with load_scene, a configurable loading screen (logo, splash, text, always shown, minimum time), the gxdk_character_body_3d.tscn player, a virtual keyboard and number pad for text fields (GXDKVirtualKeyboard3D), selecting by looking (GXDKGazePointer), fingertip touch on buttons and panels (GXDKFingertipTouch, GXDKPressButton), hand tracking with pinch, aim ray and pose signals (GXDKTrackedHandInput, GXDKHandPoseSignals), pausing when the system menu opens or the headset comes off (GXDKFocusPause), mixed reality with passthrough and the real room's planes and anchors (start_in_passthrough, GXDKRoom), input actions, Jolt and the GXDKPhysicsLayers physics layers. Use it when creating or reorganising XR scenes, touching the loading screen or level switching, configuring project.godot for XR or layers, or if the player does not appear, does not collide or grabs nothing because of the layers.
---

# XR player and staging with GXDK Advance

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`).
First read `<kit>/DOC/features/staging-and-loading.md` and, if you are going to touch the player,
`<kit>/DOC/architecture/player-rig.md`. Do not edit files in `<kit>/`: whatever changes per game
goes on the instance (inspector properties) or in a game subclass.

## Set-up

To see every component wired in one scene before building your own, open
`<kit>/samples/showroom/gxdk_showroom.tscn` (F6) and read its root script and
`<kit>/DOC/features/showroom.md`. Copy the wiring, not the scene: it is regenerated with the kit.

1. **`main.tscn`** instances `res://addons/gxdk_advance/staging/gxdk_staging.tscn` and
   sets the first stage in `main_scene`. Make it the project's main scene.
2. **Each level (stage)** is a scene whose root extends `GXDKStageBase`
   (`<kit>/staging/base_stages/gxdk_stage_base.gd`). Hooks you can override:
   `scene_loaded(user_data)`, `scene_visible(user_data)`, `scene_pre_exiting(user_data)`,
   `scene_exiting(user_data)` and `pose_recentered()`. Always call `super()`.
3. **Switching levels:** from the stage, `load_scene("res://...", user_data)` (or the
   `request_load_scene` signal). Do not use `get_tree().change_scene_to_file()`: you skip the
   loading screen and the fade. A stage run on its own (F6, a test) has no staging: then
   `load_scene()`, `reset_scene()` and `exit_to_main_menu()` change scene directly (patch P19), and
   `is_staged()` is `false`.
4. **Player:** one instance per stage of
   `res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn` (GXDK hands), or of
   `res://addons/gxdk_advance/body/gxdk_avatar_character_body_3d.tscn` if you want arms
   or a body (skill `gxdk-avatar`). To start a stage with the player on a spot, a seat or a bed,
   facing a direction with a given eye height, use a `GXDKSeatAnchor` (`await seat.seat(player)`,
   skill `gxdk-locomotion`) instead of moving the origin by hand. Since RC13 the body rests on the
   floor (about 16 cm higher at 72 Hz than before).
5. **Touching with the finger** (optional): a `GXDKFingertipTouch` child of each
   `GXDKCollisionHand` lets the index tip press `GXDKPressButton`s (physical buttons, signals
   `pressed`, `released`, `toggled`) and touch `GXDKUI2Din3D` panels like a mouse. The panels' area
   must be on layer 1 or `UI_POINTER` (20). A button on a wall: rotate it so its +Y points out of
   the wall (it works in its own axes). With a `GXDKHandFocus` on the hand, the fingertip goes
   before the pickup: over a button or a panel the grip does not grab what is nearby. With a
   `body/` avatar it touches with the avatar's visible index tip by itself (raise the buttons'
   `stop_margin` to about 0.016, its finger is thicker); `position_offset` (inspector) moves the
   touch point. Details: `DOC/features/ui-and-pointer.md` of the kit.
6. **Typing text** (optional): a `GXDKVirtualKeyboard3D` in the stage opens by itself when a
   `LineEdit` or `TextEdit` of a `GXDKUI2Din3D` panel gains the focus, types with the pointer or the
   fingertip (shift, accented letters and ñ, backspace, Enter, Cancel) and closes on Enter or
   Cancel. `mode = NUMBER_PAD` for codes; `follow_player` to float it in front of the player, or
   leave it fixed where it is placed. Signals on `get_keyboard()`: `text_submitted(text)`,
   `cancelled`. To put the keys inside your own panel, use `GXDKVirtualKeyboard` (a `Control`).
   Details: `DOC/features/ui-and-pointer.md` of the kit.
7. **Menu on the wrist** (optional): a `GXDKWristPanel` under a `GXDKCollisionHand` (its
   `position_offset` on the wrist) with the panel as its children (a `GXDKUI2Din3D` or
   `GXDKPressButton`s). It shows when the palm faces the head and hides otherwise; while hidden its
   children cannot be pressed. Signals `panel_shown` and `panel_hidden`; `enabled` to turn it off.
   Details: `DOC/features/ui-and-pointer.md#gxdkwristpanel-gxdkhandattachment` of the kit.
8. **Selecting by looking** (optional, accessibility or hands busy): a `GXDKGazePointer` child of
   the `XRCamera3D`. Keeping the gaze on a `GXDKUI2Din3D` panel clicks where the player looks after
   `dwell_time` (1 s), with a filling ring; it also presses `GXDKPressButton`s and selects objects
   with `_xr_dwell_selected(pointer, point)` or in the group `gxdk_dwell_select`. It uses the eyes
   when the device tracks them (`use_eye_tracking`, tracker `/user/eyes_ext`, `eye_pose_name` =
   the eye gaze pose action of the action map) and the head otherwise. Signal
   `dwell_selected(target, point)`; turn it on and off with `enabled`. Details:
   `DOC/features/ui-and-pointer.md` of the kit.
9. **A menu that walls do not hide** (optional, a pause or confirmation panel): on the
   `GXDKUI2Din3D`, `always_on_top = true` (drawn without a depth test, after the geometry;
   `render_priority` orders it among transparents), and on each `GXDKPointer` (also
   `GXDKFingertipTouch` and `GXDKGazePointer`) `laser_on_top = true`, whose
   `laser_render_priority` (1) must stay above the panel's (0). Turn them on before showing the
   menu (the panel compiles its variant the first time) and off when it closes. It breaks the
   stereo depth when a wall is in front: only for short-lived menus, and place the panel closer
   than the geometry when you can. A `custom_material` ignores both. Details:
   `DOC/features/ui-and-pointer.md#always-on-top-fork-issue-79` of the kit.
   **Panels that rarely change** (menus, forms): make their viewport a
   `GXDKFrameLimitedSubViewport` with `update_on_change = true`, so it renders only when something
   in it changes (at most `target_fps` times a second) instead of every frame. It does not see
   `modulate` fades, a moving `Node2D`, shader `TIME` or animated textures: call
   `request_update()` after such a change or leave it off. The kit's keyboard and inventory view
   already render this way. Details:
   `DOC/features/ui-and-pointer.md#rendering-on-demand-and-the-shared-shader-fork-issue-88`.

10. **Hand tracking** (optional): a `GXDKTrackedHandInput` child of each `GXDKCollisionHand` makes
   a thumb–index pinch press `grip` and `trigger` on the hand (so `GXDKPickup` grabs and
   `GXDKPointer` clicks) and gives the hand an aim ray that the pointer and the teleport follow. A
   `GXDKHandPoseSignals` next to it emits `pose_started(pose_name)` / `pose_ended(pose_name)` for
   `open_palm`, `fist`, `point`, `thumbs_up` and `palm_to_head` (or your own `GXDKHandShape`
   resources; one with `action` presses that action while the pose lasts). With controllers both do
   nothing. Put a `GXDKHandFocus` on the hand so one pinch does not grab and click at once. To read a
   pinch or a pose like a button from code, use the hand's `get_input(action)` and its
   `button_pressed` signal. Details: `DOC/features/tracked-hands.md` of the kit.

## Loading screen (`GXDKStaging` properties, on the `main.tscn` instance)

**Loading Screen** inspector group, without "Editable Children" (the fork's patches P4 and P5):
`loading_screen_logo`, `loading_screen_splash`, `loading_screen_continue_text`,
`loading_screen_button_icon`, `always_show_loading_screen` (also with the scene cached) and
`minimum_loading_screen_time` (seconds). Empty or default = like the original GXDK. To always show
it for at least 1.5 s: `always_show_loading_screen = true` and `minimum_loading_screen_time = 1.5`.
Leave `load_with_sub_threads` (same group) **off**: with Godot 4.8 and a GPU, loading a stage with
sub-threads froze the game on D3D12 and never finished on Vulkan, while headless tests passed
(fork issue #91). Turn it on only after loading every stage with it on the headset.
`prompt_for_continue` asks to hold the trigger.

## Pausing without input focus (system menu, headset off)

Meta's store asks a single-player game to pause then. Add **one** `GXDKFocusPause` in an autoload
or next to the staging (never one per stage):

- **The game has a pause menu:** leave `pause_tree` off and open the menu on `focus_lost`. Keep it
  open on `focus_regained`: the player closes it. Do not open it in the main menu or while a stage
  loads: remember the loss and open it once `GXDKStaging.is_loading()` is false (pausing during a
  fade leaves the view black). Open it from the signal, not by
  polling `is_focus_lost()`: the loss and the return can come in the same frame.
- **It has none:** `pause_tree = true` (it goes on by itself; `resume_on_focus = false` waits for
  `resume()`).
- The GXDK hands and the `GXDKPlayerAvatar` hide by themselves (`hide_hands`). Put anything else
  to hide in the group `gxdk_hidden_without_focus`.
- Test it without a headset with `notify_focus(false)` and `notify_focus(true)`; on the Quest,
  press the Meta button and take the headset off. Details:
  `<kit>/DOC/features/staging-and-loading.md`.

## Mixed reality (passthrough, the real room)

- **Passthrough:** `start_in_passthrough = true` on the staging instance (**Mixed Reality**
  group); at runtime set it again to turn it off or on. While it is on, the loading screen and the
  stage's `WorldEnvironment`/`Camera3D` environments get transparent copies
  (`transparent_environments_in_passthrough`). On the Quest, enable the vendors plugin's Meta
  passthrough setting or the blend mode is not offered. Without support (desktop, OpenXR off) it
  prints `XR: Passthrough is not supported by the XR interface` and changes nothing. Something
  opaque of your own (a sky dome) has to be hidden with `GXDKStartXR.passthrough_changed`.
- **Head in a wall:** `player_head_collision_mode` on the player's
  `XROrigin3D/GXDKPhysicalMovementHandler`: `FADE` (default, black with the message and an arrow
  back), `FADE_TO_PASSTHROUGH` (the same over the real world while faded; black where passthrough
  is not supported) or `PUSH_BACK` (the player cannot go through; it shifts the stage against the
  real room). `fade_show_arrow = false` hides the arrow; `fade_message` sets the text.
- **The real room:** a `GXDKRoom` child of the `XROrigin3D`, at its origin. Enable
  `xr/openxr/extensions/spatial_entity/enabled` and the plane tracking / spatial anchor settings
  with their built-in detection; then `plane_added(plane)` gives `GXDKRoomPlane`s (`label`
  `floor`, `wall`, `ceiling`, `table`, `other`; the plane is the X-Y of `transform`, normal +Z),
  `create_colliders = true` makes them solid and `show_planes` draws them. `create_anchor(global
  transform)` fixes a point to the room (persisted if supported; a local anchor on the desktop).
  If your room comes from a vendor plugin, feed it with `add_plane()` / `set_room_mesh()`.
  Details: `DOC/features/mixed-reality.md` of the kit. Nothing of this is validated on the Quest.

## project.godot

- **Physics engine:** set `physics/3d/physics_engine = "Jolt Physics"`. If you do not, Godot 4.8
  uses Godot Physics. The whole kit has been measured with Jolt
  (`<kit>/DOC/architecture/physics-and-utilities.md#jolt`), and the plugin warns in the editor if
  you do not use it.
- **Input actions:** the kit uses `grip`, `trigger`, `primary` (stick), `primary_click` and the
  `palm_pose`/`grip` poses by default. If your action map uses other names, add these actions or
  change each node's properties. Controller fingers also read, if present, `trigger_touch`,
  `primary_touch`, `ax_touch`, `by_touch`, `thumbrest_touch`, `trigger_proximity`,
  `thumb_proximity` and `trigger_curl`.
- **Physics layers:** use the `GXDKPhysicsLayers` constants (`<kit>/misc/gxdk_physics_layers.gd`)
  instead of numbers: `WORLD` (1), `PICKABLE` (2), `PROJECT_SOLID` (3-8, they collide with the
  player), `HANDLE` (19), `UI_POINTER` (20), `ZONE` (21), `PLAYER_PROBE` (22), `INACTIVE` (23); 32
  belongs to GXDK and is not touched. Masks: `PLAYER_BODY_MASK` (1-8) and `PICKUP_MASK` (2 and 19).
  The names for `layer_names/3d_physics/layer_n` are in `GXDKPhysicsLayers.LAYER_NAMES`. Details in
  `<kit>/DOC/architecture/physics-and-utilities.md#physics-layers`.

## Usual mistakes

- **`GXDKPickup` grabs nothing:** its default `collision_mask` is 1. Give it
  `GXDKPhysicsLayers.PICKUP_MASK` and leave the grabbables on layer 2 (and the handles on 19).
- **The player bumps into the handles in a doorway:** handles go on 19, outside 1-8.
- **Without a headset "GXDK: no head tracker and XR is not running" shows up once:** it is normal.
  To play without a headset, skill `gxdk-no-headset`. The `Couldn't locate head tracker!` error
  only shows with XR running, and then it is real.
- **`GXDKStaticPlayerRig` is deprecated** (recentring problems): use the `CharacterBody3D`.
