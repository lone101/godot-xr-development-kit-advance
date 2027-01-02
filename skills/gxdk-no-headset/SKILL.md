---
name: gxdk-no-headset
description: Test a game made with GXDK Advance without a VR headset — the GXDKDesktopSimulator desktop simulator (autoload; head and controllers with keyboard and mouse, analog trigger and grip, touches and proximity, simulated hand tracking with pinch and hand shapes, free camera, screenshots), launching Godot without OpenXR, and setting up the game's own test bench that runs headless and prints OK or FAIL. Use it to play or debug on the PC without the Quest, automate a grab, locomotion or UI test, take screenshots, or when "Couldn't locate head tracker", "no head tracker and XR is not running" or the headset-not-connected warning shows up.
---

# Testing without a headset

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`).
Read `<kit>/DOC/features/desktop-simulator.md` (full controls and API). What can only be seen on
the headset (comfort, hitches, shadows) has to be checked on the Quest: say so in the result.

## Desktop simulator

To try the kit's components by hand (also on the Quest), run the showroom:
`<kit>/samples/showroom/gxdk_showroom.tscn` with F6 adds a simulator if the project has none
(`<kit>/DOC/features/showroom.md`).

1. **Autoload** (recommended): path
   `res://addons/gxdk_advance/debug/gxdk_desktop_simulator.gd`, name
   `DesktopSimulator` (not `GXDKDesktopSimulator`: Godot refuses an autoload named like the
   script's `class_name`). That way it is created before the player and survives scene changes;
   get it with `get_node("/root/DesktopSimulator") as GXDKDesktopSimulator`.
2. `activation = AUTO` (default): it only activates if no XR interface is initialised, so it does
   not get in the way on the Quest. On the command line, `--gxdk-desktop` forces it and
   `--gxdk-no-desktop` turns it off. To turn it off in one scene (a test that moves the camera or
   the controllers by hand), give the scene's root the metadata `gxdk_no_desktop_simulator` =
   `true`. It leaves a scene's own `Camera3D` current, and its status line only shows with its
   own camera.
3. Launch Godot with `--xr-mode off` (or turn off `xr/openxr/enabled`) so OpenXR does not warn that
   there is no headset.
4. Basic controls: the mouse moves the active hand, right button + mouse to look, left click =
   trigger, `G` = locked grip, `Tab` switches hands, `W A S D` and arrows = sticks, `C` crouch,
   `F2` free camera and `F12` screenshot. `F1` shows the help on screen. `B` sends the active
   hand to the next body slot of the inventory (skill `gxdk-inventory`): `B`, `G`, `B` takes an
   item out. `Q` / `E` held tilt the head left / right around the gaze and `X` levels it
   (`head_roll` from code, in degrees): to test a player rolled or upside down in zero g. `L`
   links the hands (`linked_hands`): the other hand moves with the active one, to pull with both
   a piece that needs them (grab with each, `Tab` and `G`, then `L` and the wheel).
5. **Hand tracking without a headset:** `H` switches both hands to simulated hand tracking (an
   `XRHandTracker` per hand; the controllers lose their poses). Then left click pinches, the middle
   button closes the fist, `P` changes the active hand's shape (open, fist, point, pinch, thumbs
   up), `G` locks the pinch and `Shift` + wheel closes it in steps of 0.1. With
   `GXDKTrackedHandInput` and `GXDKHandPoseSignals` on the hands, the pinch grabs and clicks and the
   poses emit their signals as with real hands.
6. **Seeing what the hands do:** a `GXDKHandInspector` (scene or autoload) shows what each hand
   points at, would grab, holds and snaps, in a "GXDK Hands" debugger tab and as an overlay; a
   `GXDKPhysicsMonitor` counts awake bodies and ragdoll bones in the debugger's monitors. Details:
   `<kit>/DOC/features/debug-and-spectator.md`. To keep the simulator out of one scene, use the
   metadata named by `GXDKDesktopSimulator.DISABLE_MARK` (step 2).

7. **System menu or headset taken off:** no signal comes without a headset. Call
   `notify_focus(false)` and `notify_focus(true)` on the game's `GXDKFocusPause` (skill
   `gxdk-player`).

## The game's test bench

The kit has its own in `<kit>/tests/`, but it is not imported in the game (`.gdignore`). Use it as
a model (`<kit>/DOC/testing/test-bench.md`) and make the game's in its own folder:

1. One scene per test (`test_<thing>.tscn`) with a script that sets up the minimum: light, floor,
   the game's player and `GXDKDesktopSimulator.new()` added **before** the player.
2. Move the hands with the simulator's API:
   `set_hand_global_transform(GXDKDesktopSimulator.RIGHT, pose)`, `set_grip_locked(hand, true)`,
   `set_hand_input(hand, &"trigger", 1.0)`, `look_at_point(p)`, `capture_screenshot(path)`. You can
   also send keys with `Input.parse_input_event()`. If the game's action map uses its own names,
   set `action_aliases` (for example `{&"move": &"primary", &"grab": &"grip"}`) so the simulated
   inputs also reach them. For hand tracking: `hand_tracking = true`,
   `hand_shapes[hand] = GXDKSimulatedHand.Shape.POINT`, `pinch_levels[hand] = 1.0`. Wait for physics frames
   (`await get_tree().physics_frame`) between steps: bring the hand closer slowly instead of
   teleporting it into an object.
3. Check the result (for example, `GXDKPickup.picked_up_by(body)`), print `OK <name>` or
   `FAIL <name>: <reason>` and end with `get_tree().quit(0)` or `quit(1)`.
4. Run it headless:
   ```powershell
   & "<path>\Godot_v4.8-stable_win64_console.exe" --headless --xr-mode off --path . res://tests/test_<thing>.tscn
   ```
   For screenshots, without `--headless`. A test fails if it exits with a code other than 0, does
   not print `OK` or its log has a `SCRIPT ERROR`.

## Usual mistakes

- **"GXDK: no head tracker and XR is not running"** (a single warning per run since RC13): normal
  without a headset if the simulator is created after the player or is off; as an autoload it does
  not happen. With XR running it is still the `Couldn't locate head tracker!` error, and that one
  is a real problem.
- **The simulator turns on in a tool scene or a test** that drives the trackers itself: set
  `disabled_path_prefixes` (for example `["res://tests/"]`) or the static
  `GXDKDesktopSimulator.activation_filter` (a `Callable(path) -> bool`, set before it enters the
  tree). Both decide in `_ready()`, before any tracker is registered; the scene mark
  `gxdk_no_desktop_simulator` still works.
- **With `ALWAYS` and the headset on**, headset and simulator fight. Use it only for debugging.
- **A desktop UI of the game that consumes the event** has priority: the simulator reads in
  `_unhandled_input()`.
- **The physical hand stays outside the object in a grab test:** the controller went into the
  object, or the hand hits something else (the table's edge). Since patch P66 the grab still puts
  the hand on its point and the object eases to the controller in 0.1 s; up to
  `1.0.0-RC18-advance.8` the gap stayed until the release.
