# Desktop simulator

> **When to read:** you want to play or test a scene of the kit without a headset, with keyboard
> and mouse, or drive the controllers from a script.
> **Sources:** `debug/gxdk_desktop_simulator.gd`, `debug/gxdk_free_camera.gd`,
> `tests/test_desktop_simulator.gd`; decision
> [KIT-07](../changes/decisions.md#the-forks-own-decisions-kit-n). It comes from the game's
> `ModoSinCasco` and `CamaraLibre` (2026-11-28).

## What it does

`GXDKDesktopSimulator` (`Node`) registers in the `XRServer` a head tracker (`head`) and two
controller trackers (`left_hand`, `right_hand`) and moves them with keyboard and mouse. Everything
in GXDK that reads trackers works as with a headset: the `XRCamera3D`, the `XRController3D`s, the
`GXDKCollisionHand`s, `GXDKPickup`, `GXDKPointer`, `GXDKDirectMovement`, `GXDKTeleport`, the
loading screen's hold button and the height of `GXDKPhysicalMovementHandler` (without the
`Couldn't locate head tracker!` error).

Also:
- Every frame it makes the `XRCamera3D` of the current `XROrigin3D` current. Without it, with no XR
  session the window stays black. It follows the staging: on the loading screen it uses the
  staging's origin and, when the stage loads, the stage's.
- It brings a free camera, `GXDKFreeCamera` (`F2`).
- It saves screenshots without the status line (`F12`).
- It shows a status line at the top left and the help with `F1`.

Poses are in the `XROrigin3D`'s space (like a headset's). The head stays still at `head_height`
above the origin and only turns, and the hands are stored **in the head's space**: they go along
with the gaze. The player moves with the simulated sticks, through the scene's movement providers.

## Enabling it

**As an autoload** (recommended: it follows the scene when it changes, and is created before the
player): Project → Project Settings → Autoload, path
`res://addons/godot-xr-development-kit/debug/gxdk_desktop_simulator.gd`, name
`GXDKDesktopSimulator`. **As a node**: add it anywhere in the scene; if it comes after the player,
the player does not find the head tracker in its `_ready()` and warns once.

| `activation` | What it does |
|---|---|
| `AUTO` (default) | It activates on entering the tree if no XR interface is initialised. If one starts later (for example `GXDKStartXR` with OpenXR off in the project and the headset connected), it deactivates by itself. |
| `ALWAYS` | Always. With an XR interface running, it replaces its trackers (giving them back when deactivated) and sets `use_xr = false` on the window. Use it only for debugging: with the headset on, headset and simulator fight. |
| `NEVER` | Never. |

On the command line, `--gxdk-desktop` forces it (`ALWAYS`) and `--gxdk-no-desktop` turns it off;
they win over `activation`. As a script autoload `activation` can't be changed in the inspector:
use the arguments or a `.tscn` with the node configured.

To keep the OpenXR runtime from showing its "headset not connected" warning on every start,
launch Godot with `--xr-mode off` or turn off `xr/openxr/enabled`: they are settings separate
from the simulator (the game explains it in its `Doc/godot/depuracion-sin-casco.md`).

## Controls

### Player view

| Input | What it does |
|---|---|
| Moving the mouse | The **active hand** follows the cursor, 0.5 m from the eyes (`hand_distance_default`), and points at it (the `GXDKPointer` laser goes where the cursor is). |
| Wheel | Brings the active hand closer or further (between 0.15 and 1.2 m, `hand_distance_range`). |
| Right button held + mouse | Look (turns the head). The cursor is captured while held and returns to its place on release. |
| `Ctrl` held + mouse | Rotate the active hand (pitch and yaw). |
| `Ctrl` + wheel | Rotate the wrist (roll). |
| Left click | Trigger of the active hand (`trigger` = 1, `trigger_click`, `trigger_touch`). |
| `G` | **Locked** grip of the active hand (`grip` = 1, `grip_click`); again, it releases. It stays pressed when switching hands or views. |
| `Shift` + wheel · `Alt` + wheel | **Locked** trigger · grip of the active hand, in steps of 0.1 (`analog_levels`): to see the fingers half closed. Click and `G` raise them to 1 while pressed. |
| `T` | Fingers of the active hand on the controller (`finger_rest`): away → **near** (`trigger_proximity`, `thumb_proximity`) → **touching** (also `trigger_touch` and `thumbrest_touch`) → away. |
| `5` | Thumb on the thumb rest (`thumbrest_touch`) while held. |
| Middle button | Grip while held. |
| `1` · `2` · `3` · `4` | `ax_button` (A/X) · `by_button` (B/Y) · `primary_click` (stick click: GXDK teleport) · `menu_button`, of the active hand. |
| `Tab` | Switch the active hand (the cursor jumps to the new hand). |
| `W A S D` | Left stick (`primary` of the left controller): with `GXDKDirectMovement`, walk and turn. |
| Arrows | Right stick (`primary` of the right controller). |
| `C` | Crouch or stand up (`crouch_factor` = 0.6 of the height). |
| `R` | Hands back to rest, without rotations. |

### In any view

| Key | What it does |
|---|---|
| `F1` | On-screen help. |
| `F2` | Free camera ↔ player view. The free camera starts where the head is. |
| `F12` | Screenshot in `screenshot_folder` (`user://screenshots/gxdk_<date>.png`), without the status line. |

### Free camera (`F2`)

`W A S D` move, `Q E` down and up, `Shift` ×4, `Alt` ×0.25, right button held to look, wheel for
the speed (`speed`, 6 m/s). While it is active, the simulated sticks are zero (the player does not
walk) and the hands stay where they were.

The keys are **physical** (position on the keyboard), independent of the layout. The simulator
reads input in `_unhandled_input()`: a desktop UI of the game that consumes the event has
priority.

## Inputs each controller publishes

`trigger`, `trigger_click`, `trigger_touch`, `trigger_proximity`, `grip`, `grip_click`,
`primary` (`Vector2`), `primary_click`, `primary_touch` (stick moved or pressed), `ax_button`,
`ax_touch`, `by_button`, `by_touch`, `menu_button`, `thumbrest_touch`, `thumb_touch` (with any
face button, the stick or the thumb rest) and `thumb_proximity`. `trigger` and `grip` are analog
with `analog_levels`; proximity and touch without pressing come from `finger_rest` (what `T`
does). An input forced with `set_hand_input()` that the simulator does not publish by itself
(`trigger_curl`, for example) returns to its rest value (0, `false`) when removed with
`clear_hand_inputs()`. They are the names of upstream's action map (see
[player rig](../architecture/player-rig.md#input-actions)); if a node uses another name, force it
with `set_hand_input()`. Poses: `default`, `aim` and `grip`, all three equal, with linear velocity
(for throwing). It does not publish `palm_pose` (`GXDKCollisionHand` falls back to `grip`), hand
tracking or haptics.

## Properties

| Property | Default | Note |
|---|---|---|
| `activation` | `AUTO` | See above. |
| `head_height` | 1.7 m | Eyes above the `XROrigin3D`. `GXDKPhysicalMovementHandler` recalibrates it to its `player_target_eye_height` when recentring. |
| `crouch_factor` | 0.6 | |
| `mouse_sensitivity` | 0.004 rad/px | Looking and rotating the hand. |
| `hand_distance_default` | 0.5 m | |
| `hand_distance_range` | (0.15, 1.2) m | |
| `screenshot_folder` | `user://screenshots` | |
| `show_hud` | true | |
| `view` | `PLAYER` | `PLAYER` or `FREE`. |
| `active_hand` | `RIGHT` (1) | Constants `LEFT` (0) and `RIGHT` (1). |
| `crouched` | false | |
| `analog_levels` | `[(0, 0), (0, 0)]` | Locked trigger (`x`) and grip (`y`) of each hand, 0..1 (`Shift`/`Alt` + wheel). Published on the next frame or with `set_hand_input()`. |
| `finger_rest` | `[OFF, OFF]` | Fingers of each hand on the controller (`T`), `FingerRest` enum: `OFF`, `NEAR` (proximity), `TOUCHING` (proximity and touch of the trigger and thumb rest). |

## API for scripts (tests, AI)

| Method | What it does |
|---|---|
| `is_active()`, `activate()`, `deactivate()` | State; `activate()` turns it on right away, even with XR. |
| `get_origin()`, `get_xr_camera()`, `get_free_camera()` | The `XROrigin3D` it follows, its camera and the free camera. |
| `get_head_transform()` | Head pose in the origin's space. |
| `set_head_rotation(yaw_deg, pitch_deg)`, `look_at_point(point)` | Turn the head. |
| `get_hand_transform(hand)`, `set_hand_transform(hand, pose)` | Hand in the head's space. |
| `get_hand_global_transform(hand)`, `set_hand_global_transform(hand, pose)` | Hand in the world. |
| `reset_hands()` | Hands back to rest. |
| `set_grip_locked(hand, bool)`, `is_grip_locked(hand)` | What `G` does. |
| `set_hand_input(hand, name, value)`, `clear_hand_inputs(hand)` | Force an input (it wins over the keyboard) and stop forcing it. |
| `capture_screenshot(path = "")` | Coroutine: saves the screenshot and returns its path, or `""` without a window. |
| `capture_viewport(viewport, path)` | Static coroutine: screenshot of any `Viewport` (the test bench uses it). |

Signals: `activated`, `deactivated`, `screenshot_saved(path)`.

`GXDKFreeCamera` (`Camera3D`): `speed`, `mouse_sensitivity`, `input_enabled`; `place(pos, rot)`,
`look_from(from, to)` (also vertical), `where()` → `"x,y,z | pitch,yaw,roll"`; signal `moved`. It
only reads the keyboard if it is the current camera and `input_enabled`.

Example, with the simulator as an autoload:

```gdscript
var sim := get_node("/root/GXDKDesktopSimulator") as GXDKDesktopSimulator
sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT, Transform3D(Basis(), mug.global_position + Vector3(0, 0.08, 0)))
sim.set_grip_locked(GXDKDesktopSimulator.RIGHT, true)   # grabs
await get_tree().create_timer(0.5).timeout
print(await sim.capture_screenshot())
```

## Differences with the game's `ModoSinCasco`

| In the game | In the kit |
|---|---|
| Only a `CamaraLibre`; the player and its hands do not move. | Head and controller trackers: you play with the GXDK rig. The free camera is the secondary view (`F2`). |
| Project settings `the_game/depuracion/modo_sin_casco` (`auto`/`si`/`no`) and `--sin-casco`. | `activation` (`AUTO`/`ALWAYS`/`NEVER`) and `--gxdk-desktop`/`--gxdk-no-desktop`. No project settings. |
| Decides two frames after starting. | Decides on entering the tree and turns off if XR starts later. |
| Initial position with `camara_inicial` (`"x,y,z\|pitch,yaw,roll"`). | No initial position: the head is the player's. `GXDKFreeCamera.where()` gives the same format. |
| The cursor is never captured. | It is captured only while the right button or `Ctrl` is held. |
| `PausaCombate.GRUPO_ACTIVO` group to keep working with the paused menu. | Nothing game-specific. If the game pauses the tree, set `process_mode = PROCESS_MODE_ALWAYS` on the node. |

**For the game to switch to the kit's:** remove the `ModoSinCasco` autoload and add
`GXDKDesktopSimulator`; replace `--sin-casco` with `--gxdk-desktop`; the `game_eval` calls to
`/root/ModoSinCasco.mirar_a()` become `get_free_camera().look_from()` after `view = FREE`, and
`donde()` becomes `get_free_camera().where()`.

## Checked

`tests/test_desktop_simulator.tscn` (2026-11-28, Godot 4.7.2, without a headset): it activates by
itself without XR, the `XRCamera3D` is current at 1.70 m, the cursor in the centre takes the hand
to (0, 0, −0.5), the click gives the trigger, the right hand grabs a box from a table with `G` and
lifts it 0.247 m of 0.25, `G` drops it, `S` walks back 2.45 m in one second and `F2` goes to the
free camera and back. With the GXDK staging (`prompt_for_continue`), the simulated trigger passes
the loading screen and the simulator switches to the loaded stage's origin (tested by hand in the
host, not in the bench).

`tests/test_controller_fingers.tscn` (2026-11-28) uses `analog_levels`, `finger_rest` and
`set_hand_input()` to move the fingers with trigger and grip in quarters, proximity and each touch
([fingers and grab](../body/fingers-and-grab.md)). `Shift`/`Alt` + wheel and `T` have not been
tested by hand; on some systems `Shift` + wheel arrives as a horizontal wheel.

It has not been tested by hand with a real player at the keyboard: the comfort of the controls and
the sensitivity are to be tuned with use.
