# Height and arm calibration

> **When to read:** you want to measure the player (eye height, arm length, arm span) to scale
> the avatar or GXDK's height, or you are making a game's calibration screen.
> **Sources:** `body/gxdk_body_calibration.gd`, `body/gxdk_body_measurements.gd`,
> `tests/test_body_calibration.gd`; decision
> [KIT-11](../changes/decisions.md#the-forks-own-decisions-kit-n). It comes from the game's
> `ConfigManager.medir_cuerpo()` and `config_menu.gd` (DEC-132, DEC-143 and DEC-213), brought on
> 2026-11-28.

## What it does

The kit provides **the measurement**. **Each game provides the UI**: the instructions, the
on-screen countdown, the buttons and where the result is saved.

- `GXDKBodyCalibration` (`Node`): measures with the `XRServer` trackers (`head`, `left_hand`,
  `right_hand`) and reports the steps with signals. It reads in **tracking space**, with the real
  floor at y = 0. That is why `GXDKPhysicalMovementHandler`'s height adjustment does not change
  the measurement, and it works with `GXDKDesktopSimulator`. It needs neither the avatar nor an
  `XRController3D`.
- `GXDKBodyMeasurements` (`Resource`): the result. The game saves it wherever it wants and passes
  it to the avatar or to GXDK with `apply_to()`.

Neither depends on `GXDKPlayerAvatar`, and the avatar knows nothing about them: they are joined
with `apply_targets` (`@export`), with `apply_to()` or with the `finished` signal.

## Steps

| Step | Player's pose | Measures |
|---|---|---|
| `ARMS_FORWARD` | Standing straight, both arms stretched forwards at shoulder height. | Eye height and the length of each arm (shoulder→wrist). |
| `ARMS_OUT` (if `measure_span`) | Arms out in a cross, to the sides at shoulder height. | Wrist-to-wrist arm span. |

In each step, `step_started` → `countdown_time` seconds of countdown (`countdown`, once per
second) → `sample_time` seconds of samples (`sample_taken` every frame) that are averaged. At the
end, `finished(measurements)`. If a sample is not valid, or if the arm or the span vary more than
`max_spread` between samples, `cancelled(reason)` and `measurements` does not change.

### How it measures

The shoulder cannot be seen: it is estimated from the eyes, with the torso turned like the head
(yaw). It is `shoulder_drop` lower, `shoulder_back` further back and `shoulder_half_width` to each
side. They are the same values `GXDKPlayerAvatar` uses to place the arms (0.27, 0.07 and 0.18 m).

- **Arm:** distance from the shoulder to the controller pose minus `palm_to_wrist` (0.07 m: from
  the palm to the wrist). The controller pose is the first of `hand_poses` with data
  (`palm_pose`, `palm`, `grip`, `grip_pose`, `default`). The average length is what the avatar
  uses.
- **Arm span:** distance between both controllers minus two `palm_to_wrist`. The fingertip to
  fingertip one is that plus two hand lengths.
- **Shoulder width:** `arm_span − 2 × arm_length`; 0 if the span was not measured.

A sample is not valid (`BAD_POSE`) if a hand is less than `min_reach` (0.3 m) from its shoulder in
the step's direction, or more than `max_height_offset` (0.3 m) above or below it. It is not valid
either if the arm falls outside `arm_length_range` (0.35-0.9 m), if the two arms differ more than
`max_arm_difference` (0.12 m) or if the span falls outside `span_range` (0.8-2.2 m). They are the
game's tolerances, except for the span ones, which are new.

## `GXDKBodyCalibration`

| Group | Property | Default | Note |
|---|---|---|---|
| | `measurements` | null | Where the measurements are written. If empty, a resource is created at the end. |
| | `measure_span` | true | Also does the `ARMS_OUT` step. |
| | `countdown_time` | 3.0 s | Time to get into position (like the game). |
| | `sample_time` | 1.0 s | Time of samples that are averaged (like the game). |
| | `max_spread` | 0.05 m | How much a step's samples may vary. |
| | `apply_targets` | `[]` | Nodes the measurements are passed to at the end (`GXDKPlayerAvatar`, `GXDKPhysicalMovementHandler`). |
| | `apply_on_ready` | true | On entering the tree, applies them if there are calibrated measurements already. |
| Body model | `shoulder_drop`, `shoulder_back`, `shoulder_half_width` | 0.27, 0.07, 0.18 m | Estimated shoulder. |
| | `palm_to_wrist` | 0.07 m | From the controller pose to the wrist. |
| | `hand_poses` | `palm_pose`, `palm`, `grip`, `grip_pose`, `default` | Tracker poses of each controller that are tried, in that order. |
| Limits | `eye_height_range` | (1.0, 2.1) m | Outside this range: `NOT_STANDING`. |
| | `arm_length_range`, `max_arm_difference` | (0.35, 0.9), 0.12 m | |
| | `span_range` | (0.8, 2.2) m | |
| | `max_height_offset`, `min_reach` | 0.3, 0.3 m | |

| Signal | When |
|---|---|
| `started` | `start()`. |
| `step_started(step: Step)` | A step starts: the moment to show its instructions. |
| `countdown(step: Step, seconds_left: int)` | Once per second of countdown. |
| `sample_taken(step: Step, sample: Dictionary)` | Every good sample (the keys of `evaluate()`). |
| `finished(measurements: GXDKBodyMeasurements)` | All good; `measurements` is up to date and applied. |
| `cancelled(reason: Failure)` | Failure or `cancel()`. |

`enum Step { ARMS_FORWARD, ARMS_OUT }` ·
`enum Failure { NONE, NO_HEADSET, NO_CONTROLLERS, NOT_STANDING, BAD_POSE, MOVED, CANCELLED }`.
The game provides the text of each failure. The game had `CALIBRAR_ERROR_CASCO`, `_MANDOS`,
`_DE_PIE`, `_POSE` and `_QUIETA`.

| Method | What it does |
|---|---|
| `start()` | Starts, or restarts, from the first step. |
| `cancel()` | Cancels (`cancelled(CANCELLED)`). |
| `is_running()`, `get_step()` | State. |
| `apply()` | Passes `measurements` to `apply_targets`. |
| `measure(step) -> Dictionary` | One sample with the current trackers. |
| `evaluate(step, head, left, right) -> Dictionary` | The pure computation, with transforms in tracking space: `{"failure": Failure}` or `eye_height` and `left_arm_length`, `right_arm_length` and `arm_length` (`ARMS_FORWARD`), or `arm_span` (`ARMS_OUT`). |

## `GXDKBodyMeasurements`

| Property | What it is |
|---|---|
| `eye_height` | Standing eye height (m). 0 = not calibrated. |
| `arm_length` | Average arm, shoulder→wrist (m). 0 = not calibrated. |
| `left_arm_length`, `right_arm_length` | Each arm (m). |
| `arm_span` | Wrist to wrist in a cross (m). 0 = not measured. |
| `shoulder_width` | `arm_span − 2 × arm_length` (m). |
| `calibrated_at` | Unix seconds. 0 = never. |

Methods: `is_calibrated()` (it has eyes and arm), `clear()`, `copy_from()`, `to_dictionary()`,
`from_dictionary()` (for a `ConfigFile` or JSON) and `apply_to(target) -> bool`.

`apply_to()` knows two node types:
- a `GXDKPlayerAvatar`: writes `player_arm_length` and `player_eye_height` (with
  `posture = AUTO`, the standing height it uses to decide whether it is seated, KIT-14);
- a `GXDKPhysicalMovementHandler`: writes `player_target_eye_height`, only if calibrated.

Do not pass the `GXDKPhysicalMovementHandler` if the game has a seated mode. Seated, the game
leaves 0 there (the real physical height), as the game did with `aplicar_altura()`.

## Usage

```gdscript
const PATH := "user://body.tres"

@onready var calibration: GXDKBodyCalibration = $GXDKBodyCalibration

func _ready() -> void:
	if ResourceLoader.exists(PATH):
		calibration.measurements = load(PATH)    # apply_on_ready applies it to the avatar
	calibration.step_started.connect(func(step): instructions.text = TEXTS[step])
	calibration.countdown.connect(func(_step, s): count.text = str(s))
	calibration.finished.connect(func(m): ResourceSaver.save(m, PATH))
	calibration.cancelled.connect(func(reason): notice.text = ERRORS[reason])
```

With `apply_targets = [^"../XROrigin3D/GXDKPlayerAvatar"]`, the avatar gets the arm right after
finishing and scales its arms ([arm scale](player-body.md#arm-scale-dec-143-and-dec-213)). With a
stylised arm model, `scale_by_arm_length = false` keeps the calibrated arm from scaling it
(DEC-213).

To know which scale a calibrated arm would give on a specific model, `tests/measure_hand.gd`
accepts a saved `.tres` ([test bench](../testing/test-bench.md#files)). With the sample mannequin
and a 0.60 m arm, it gives `arms_scale` 1.306.

## Differences with the game

| Game | Kit |
|---|---|
| `ConfigManager.medir_cuerpo()` (the game's autoload) | `GXDKBodyCalibration.measure()` / `evaluate()` |
| Countdown and averaging in `config_menu.gd` | Inside `GXDKBodyCalibration`, with signals |
| `altura_ojos_calibrada`, `largo_brazo_calibrado` in `user://config.cfg` | `GXDKBodyMeasurements.eye_height`, `arm_length`; the game decides where to save it |
| `aplicar_altura()` looks for `CuerpoJugadorXR` and `GXDKPhysicalMovementHandler` | `apply_to()` or `apply_targets`; the game decides seated or standing |
| A single step (arms forwards) | Also arms in a cross (span and shoulder width), which can be removed with `measure_span = false` |
| Poses `palm_pose`, `aim_pose`, `default` | `palm_pose`, `palm`, `grip`, `grip_pose`, `default` (GXDK uses `grip`) |
| `CALIBRAR_ERROR_*` (translation keys) | `Failure` (enum) |

To move the game to the kit:
1. Put a `GXDKBodyCalibration` in the settings menu.
2. Replace `medir_cuerpo()` and the `_process` of `config_menu.gd` with its signals.
3. Save `GXDKBodyMeasurements` in `config.cfg` with `to_dictionary()`, or as a separate `.tres`.
4. In `aplicar_altura()`, use `apply_to()` instead of writing the properties by hand.

For the same result as before, set `measure_span = false`, which leaves only the game's step.

## Test and pending

`tests/test_body_calibration` uses the desktop simulator with the head at 1.62 m. It puts the
hands just where the kit expects the shoulders, to give 0.58 and 0.60 m arms and a 1.55 m span. It
checks:
- the measurements, within 5 mm;
- the order of the signals;
- that the avatar changes scale (1.0 → 1.255 with the mannequin) and that
  `GXDKPhysicalMovementHandler` receives the height;
- that the resource is saved and read back the same;
- the failures: arms down (`BAD_POSE`), crouched (`NOT_STANDING`), moving while measuring
  (`MOVED`) and `cancel()`.

**Pending validation in VR:**
- whether the estimated shoulder (0.27/0.07/0.18) gives a real arm for people of different
  heights;
- whether the Quest 3's `palm_pose` or `grip` pose is 0.07 m from the wrist;
- whether the 0.3 m height tolerance lets bad poses through;
- how the cross step feels with the controllers in hand.
