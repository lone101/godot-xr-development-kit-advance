# Desktop simulator

> **When to read:** you want to play or test a scene of the kit without a headset, with keyboard
> and mouse, or drive the controllers from a script.
> **Sources:** `debug/gxdk_desktop_simulator.gd` (its help text in
> `debug/gxdk_desktop_simulator_help.gd`), `debug/gxdk_free_camera.gd`,
> `debug/gxdk_simulated_hand.gd`, `tests/test_desktop_simulator.gd`,
> `tests/test_simulator_scenes.gd`, `tests/test_simulated_hands.gd` (fork issue #32); decision
> [KIT-07](../changes/decisions.md#the-forks-own-decisions-kit-n) (2026-11-28).

## What it does

`GXDKDesktopSimulator` (`Node`) registers in the `XRServer` a head tracker (`head`) and two
controller trackers (`left_hand`, `right_hand`) and moves them with keyboard and mouse. Everything
in GXDK that reads trackers works as with a headset: the `XRCamera3D`, the `XRController3D`s, the
`GXDKCollisionHand`s, `GXDKPickup`, `GXDKPointer`, `GXDKDirectMovement`, `GXDKTeleport`, the
loading screen's hold button and the height of `GXDKPhysicalMovementHandler` (without the
`Couldn't locate head tracker!` error; without the simulator and without XR running it is a
single warning, fork issue #104).

Also:
- Every frame it makes the `XRCamera3D` of the current `XROrigin3D` current. Without it, with no XR
  session the window stays black. It follows the staging: on the loading screen it uses the
  staging's origin and, when the stage loads, the stage's.
- It brings a free camera, `GXDKFreeCamera` (`F2`).
- It saves screenshots without the status line (`F12`).
- It shows a status line at the top left and the help with `F1`.
- It simulates **hand tracking** (`H`): see [simulated hands](#simulated-hand-tracking-fork-issue-32).

Poses are in the `XROrigin3D`'s space (like a headset's). The head stays still at `head_height`
above the origin and only turns, and the hands are stored **in the head's space**: they go along
with the gaze. The player moves with the simulated sticks, through the scene's movement providers.

## Enabling it

**As an autoload** (recommended: it follows the scene when it changes, and is created before the
player): Project → Project Settings → Autoload, path
`res://addons/gxdk_advance/debug/gxdk_desktop_simulator.gd`, name
`DesktopSimulator` (any name except `GXDKDesktopSimulator`: Godot refuses an autoload named like a
`class_name`, "Autoload name conflicts with a script class"). **As a node**: add it anywhere in the scene; if it comes after the player,
the player does not find the head tracker in its `_ready()` and warns once.

| `activation` | What it does |
|---|---|
| `AUTO` (default) | It activates on entering the tree if no XR interface is initialised. If one starts later (for example `GXDKStartXR` with OpenXR off in the project and the headset connected), it deactivates by itself. |
| `ALWAYS` | Always. With an XR interface running, it replaces its trackers (giving them back when deactivated) and sets `use_xr = false` on the window. Use it only for debugging: with the headset on, headset and simulator fight. |
| `NEVER` | Never. |

On the command line, `--gxdk-desktop` forces it (`ALWAYS`) and `--gxdk-no-desktop` turns it off;
they win over `activation`. As a script autoload `activation` can't be changed in the inspector:
use the arguments or a `.tscn` with the node configured.

**Off for one scene:** a scene whose root has the metadata `gxdk_no_desktop_simulator` = `true`
(or is in that group; constant `DISABLE_MARK`) turns the simulator off while it is the current
scene, and the next scene without the mark turns it on again. For tests that move the
`XRCamera3D` or the controllers by hand. `activate()` called inside a scene that keeps it off
stays on until the next scene change, also from that scene's `_ready()`; `deactivate()` from a
scene that does not stays off the same way (fork issue #109). The log line says which rule
matched: the mark, a prefix or `activation_filter`.

**Off by path, decided before it activates** (fork issue #103): `disabled_path_prefixes` (for
example `["res://tests/", "res://tools/"]`) keeps it off in every scene whose path starts with one
of them, and the static `GXDKDesktopSimulator.activation_filter` (a `Callable` that receives the
scene's path and returns `false` to keep it off) decides in code. Both are checked in `_ready()`,
before the trackers are registered, against the scene that is starting: the current scene or, when
the simulator is an autoload and the scene is not loaded yet, the first `.tscn`/`.scn` on the
command line or `application/run/main_scene`. Set `activation_filter` before the simulator enters
the tree (from another autoload above it, for example). Both are empty by default; a scene change
checks them again, like the mark. The helpers live in `debug/gxdk_desktop_simulator_scenes.gd`.

**Projections (Godot 4.8):** while active it registers a tracking-only `XRInterface` named
`GXDKDesktopSimulator` (`debug/gxdk_desktop_simulator_interface.gd`, never the primary interface)
that answers `XRServer.get_camera_projections()` for the `head` tracker with one perspective built
from the current camera's `fov` and `keep_aspect`. Since 4.8 a current `XRCamera3D` asks for its
projections every frame; without that answer it logged `p_projections.is_empty()` every frame and
rendered without its `fov`. The server asks the primary interface first, so with `ALWAYS` and
OpenXR running the camera keeps OpenXR's projections. `XRServer.get_interfaces()` lists it while
the simulator is active: code that looks for "any initialised interface" should look for OpenXR
or the primary one instead (as the simulator's own `AUTO` does).

**Camera:** it makes its camera current (the player's `XRCamera3D`, or the free camera) when it
activates and when the player changes. Afterwards it only takes it back if there is no current
camera, or the current one is another `XRCamera3D` or its free camera: a scene can switch to its
own `Camera3D` (a cutscene, a capture camera) and keep it. The status line only shows while its
camera is the current one.

To keep the OpenXR runtime from showing its "headset not connected" warning on every start,
launch Godot with `--xr-mode off` or turn off `xr/openxr/enabled`: they are settings separate
from the simulator.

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
| `L` | **Linked hands** on or off (`linked_hands`): the mouse and the wheel move the other hand as much as the active one. For a piece that needs both hands ([`pull_hands_required`](grab-and-snap.md#both-hands-fork-issue-96-patch-p52), P52): grab with each hand (`Tab`, `G`, `Tab`, `G`), press `L` and pull with the wheel. |
| `W A S D` | Left stick (`primary` of the left controller): with `GXDKDirectMovement`, walk and turn. |
| Arrows | Right stick (`primary` of the right controller). |
| `C` | Crouch or stand up (`crouch_factor` = 0.6 of the height). |
| `Q` · `E` held | Tilt the head to the left · right around the gaze (roll, `head_roll`), at `head_roll_speed` (90°/s). It stays when the head turns: to test a player rolled or upside down in zero g (P50) without a headset. |
| `X` | Level the head (`head_roll` = 0). |
| `R` | Hands back to rest, without rotations. |
| `B` | The active hand to the next body slot of the [inventory](inventory.md) (`GXDKBodySlot`, in tree order), keeping its rotation; after the last one, back to rest. With `G` the whole inventory gesture works from the keyboard. |
| `H` | Hand tracking on or off (`hand_tracking`). With it on, the mouse buttons, `G`, `P` and `Shift` + wheel change meaning: see below. |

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
with `set_hand_input()`, or publish them under the game's names with `action_aliases`. Poses: `default`, `aim` and `grip`, all three equal, with linear velocity
(for throwing). It does not publish `palm_pose` (`GXDKCollisionHand` falls back to `grip`) or
haptics. Hand tracking, see below.

## Simulated hand tracking (fork issue #32)

With `hand_tracking` on (`H`), the simulator also registers an `XRHandTracker` per hand
(`/user/hand_tracker/left` and `/user/hand_tracker/right`, `HAND_TRACKING_SOURCE_UNOBSTRUCTED`)
at the same pose the controller had, with the 26 joints of a `GXDKSimulatedHand`. The
`GXDKCollisionHand`s switch to hand tracking by themselves: the GXDK hand shows the fingers of the
shape, `GXDKFingertipTouch` follows the real index tip, and `GXDKTrackedHandInput` and
`GXDKHandPoseSignals` ([tracked hands](tracked-hands.md)) work as with real hands. Meanwhile the
controllers lose their poses (`invalidate_pose()`) and publish no `trigger` or `grip`; the sticks
and buttons stay, for convenience. Off again, the hand trackers lose their data and are removed,
and the controllers come back.

| Input (hand tracking on) | What it does |
|---|---|
| Left click | The active hand pinches while held (the pinch at 1.0 over its shape). |
| Middle button | The active hand closes its fist while held. |
| `P` | Next shape of the active hand (`hand_shapes`): open → fist → point → pinch → thumbs up → open. |
| `G` | Locked pinch of the active hand (`pinch_levels` at 1); again, it opens. |
| `Shift` + wheel | Pinch of the active hand in steps of 0.1 (`pinch_levels`): to test the pinch's hysteresis. |

The status line shows the active hand's shape and pinch. The shapes (`GXDKSimulatedHand.Shape`):

| Shape | Fingers | Poses of `GXDKHandPoseSignals` |
|---|---|---|
| `OPEN` | All straight (the GXDK hand at rest). | `open_palm` |
| `FIST` | Closed, the thumb over them. | `fist` |
| `POINT` | The index straight, the rest closed, the thumb over them. | `point` |
| `PINCH` | The thumb and index tips together (0.9 mm), the other fingers relaxed. | (pinches) |
| `THUMBS_UP` | The thumb straight, the rest closed. | `fist`; also `thumbs_up` with the hand turned so the thumb points up (`Ctrl` + mouse) |

`GXDKSimulatedHand` (`RefCounted`, `debug/`) builds the joints from the skeleton of the GXDK hand
(`hands/gltf/`), bending its bones, so the hand looks the same with hand tracking as the skeleton
says: the palm joint is the hand's origin and bone `i` is joint `i + 1`. The pinch blends any
shape towards `PINCH` (tips 97.6 mm apart at 0, 50 mm at 0.5, 0.9 mm at 1 on the right hand). Its
statics also serve a test without the simulator: `make_tracker(hand)`, `get_joints(hand, shape,
pinch)` (in the hand's space), `get_rotations(hand, shape, pinch)` and `publish(tracker, pose,
joints, velocity)`.

## Properties

| Property | Default | Note |
|---|---|---|
| `activation` | `AUTO` | See above. |
| `head_height` | 1.7 m | Eyes above the `XROrigin3D`. `GXDKPhysicalMovementHandler` recalibrates it to its `player_target_eye_height` when recentring. |
| `crouch_factor` | 0.6 | |
| `head_roll_speed` | 90°/s | How fast `Q` and `E` tilt the head. |
| `mouse_sensitivity` | 0.004 rad/px | Looking and rotating the hand. |
| `hand_distance_default` | 0.5 m | |
| `hand_distance_range` | (0.15, 1.2) m | |
| `screenshot_folder` | `user://screenshots` | |
| `action_aliases` | `{}` | `Dictionary[StringName, StringName]`: game action to simulator input, for a game whose action map uses its own names (`{&"move": &"primary", &"grab": &"grip"}`). Each alias is published with its input's value on both controllers; forcing the alias with `set_hand_input()` wins. |
| `show_hud` | true | Status line and help. Only shown while the simulator's camera is current; `capture_screenshot()` hides it. Turn it off to capture the viewport by other means with the player's camera. |
| `view` | `PLAYER` | `PLAYER` or `FREE`. |
| `active_hand` | `RIGHT` (1) | Constants `LEFT` (0) and `RIGHT` (1). |
| `crouched` | false | |
| `linked_hands` | false | The other hand moves with the active one (`L`). |
| `head_roll` | 0.0 | Tilt of the head around the gaze in degrees, positive to the left (`Q`, `E`, `X`); applied on the next frame. |
| `analog_levels` | `[(0, 0), (0, 0)]` | Locked trigger (`x`) and grip (`y`) of each hand, 0..1 (`Shift`/`Alt` + wheel). Published on the next frame or with `set_hand_input()`. |
| `hand_tracking` | false | Hand tracking instead of controllers (`H`). |
| `hand_shapes` | `[OPEN, OPEN]` | Shape of each tracked hand (`P`), `GXDKSimulatedHand.Shape`. |
| `pinch_levels` | `[0.0, 0.0]` | Pinch of each tracked hand, 0..1, over its shape (`Shift` + wheel, `G`). |
| `finger_rest` | `[OFF, OFF]` | Fingers of each hand on the controller (`T`), `FingerRest` enum: `OFF`, `NEAR` (proximity), `TOUCHING` (proximity and touch of the trigger and thumb rest). |

## API for scripts (tests, AI)

| Method | What it does |
|---|---|
| `is_active()`, `activate()`, `deactivate()` | State; `activate()` turns it on right away, even with XR. |
| `get_origin()`, `get_xr_camera()`, `get_free_camera()` | The `XROrigin3D` it follows, its camera and the free camera. |
| `get_head_transform()` | Head pose in the origin's space. |
| `set_head_rotation(yaw_deg, pitch_deg)`, `look_at_point(point)` | Turn the head; both keep `head_roll`. |
| `get_hand_transform(hand)`, `set_hand_transform(hand, pose)` | Hand in the head's space. |
| `get_hand_global_transform(hand)`, `set_hand_global_transform(hand, pose)` | Hand in the world. |
| `reset_hands()` | Hands back to rest. |
| `next_body_slot(hand) -> Node3D` | What `B` does: the hand to the next `GXDKBodySlot` (null back at rest). |
| `set_grip_locked(hand, bool)`, `is_grip_locked(hand)` | What `G` does. |
| `set_hand_input(hand, name, value)`, `clear_hand_inputs(hand)` | Force an input (it wins over the keyboard) and stop forcing it. |
| `capture_screenshot(path = "")` | Coroutine: saves the screenshot and returns its path, or `""` without a window. |
| `is_disabled_in(scene)` | Static: whether a scene's root carries `DISABLE_MARK`. |
| `capture_viewport(viewport, path)` | Static coroutine: screenshot of any `Viewport` (the test bench uses it). |

Signals: `activated`, `deactivated`, `screenshot_saved(path)`.

`GXDKFreeCamera` (`Camera3D`): `speed`, `mouse_sensitivity`, `input_enabled`; `place(pos, rot)`,
`look_from(from, to)` (also vertical), `where()` → `"x,y,z | pitch,yaw,roll"`; signal `moved`. It
only reads the keyboard if it is the current camera and `input_enabled`.

Example, with the simulator as an autoload:

```gdscript
var sim := get_node("/root/DesktopSimulator") as GXDKDesktopSimulator
sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT, Transform3D(Basis(), mug.global_position + Vector3(0, 0.08, 0)))
sim.set_grip_locked(GXDKDesktopSimulator.RIGHT, true)   # grabs
await get_tree().create_timer(0.5).timeout
print(await sim.capture_screenshot())
```

## Checked

`tests/test_desktop_simulator.tscn` (2026-11-28, Godot 4.7.2, without a headset): it activates by
itself without XR, the `XRCamera3D` is current at 1.70 m, the cursor in the centre takes the hand
to (0, 0, −0.5), the click gives the trigger, the right hand grabs a box from a table with `G` and
lifts it 0.247 m of 0.25, `G` drops it, `S` walks back 2.45 m in one second and `F2` goes to the
free camera and back. With the GXDK staging (`prompt_for_continue`), the simulated trigger passes
the loading screen and the simulator switches to the loaded stage's origin (tested by hand in the
host, not in the bench).

`tests/test_simulator_scenes.tscn` (2026-12-01): as an autoload across scene changes, it makes the
stage's `XRCamera3D` current, leaves a scene's own `Camera3D` current (with the status line hidden)
and takes the camera back when that one goes; it turns off in a scene with `DISABLE_MARK`, stays
off when that scene reloads and turns on again in the next unmarked one (fork issues #43-#45).

With Godot 4.8 (2026-12-12): the 17 bench tests that run with the simulator active log no
`p_projections.is_empty()` (the previous simulator logged 107 in 120 frames of a teleport scene).
`tests/test_desktop_simulator` also checks `action_aliases` (#48): `move` carries the left stick
and `grab` the grip, and both go back to rest. It also checks the head's roll (#94, 2026-12-18): `Q` held for
29 frames tilts it 43.5° to the left (the camera's X 0.69 on the origin's up), `X` levels it and
`head_roll = -90` turns the camera's X straight down. And linked hands (#96, 2026-12-19): with
`L` three wheel steps move the right hand 18 cm and the left one exactly as much; with `L` again the
left hand stays put.

`tests/test_simulated_hands.tscn` (2026-12-02): `hand_tracking` switches both GXDK hands to hand
tracking and back (the controllers lose and get back their poses); on each hand the shapes give
`open_palm`, `fist`, `point` and `fist` + `thumbs_up` (turned) and the pinch pinches; the pinch
levels close the tips step by step with the input's hysteresis; a pinch grabs a box and the
pointing index presses a `GXDKPressButton`. The mouse buttons, `H`, `P` and `G` with hands have not
been tested by hand.

`tests/test_controller_fingers.tscn` (2026-11-28) uses `analog_levels`, `finger_rest` and
`set_hand_input()` to move the fingers with trigger and grip in quarters, proximity and each touch
([fingers and grab](../body/fingers-and-grab.md)). `Shift`/`Alt` + wheel and `T` have not been
tested by hand; on some systems `Shift` + wheel arrives as a horizontal wheel.

It has not been tested by hand with a real player at the keyboard: the comfort of the controls and
the sensitivity are to be tuned with use.
