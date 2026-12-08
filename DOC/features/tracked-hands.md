# Tracked hands

> **When to read:** the game is played with hand tracking (no controllers): pinching to grab or
> press, an aim ray for the pointer and the teleport, or reacting to hand poses (fist, point,
> thumbs up, palm towards the head).
> **Sources:** `hands/gxdk_tracked_hand_input.gd`, `hands/gxdk_hand_pose_signals.gd`,
> `hands/gxdk_hand_shape.gd`, `hands/shapes/`, patch
> [P25](../changes/core-patches.md#p25--gxdkcollisionhand-virtual-inputs-and-an-aim-ray) (virtual
> inputs and the aim ray of `GXDKCollisionHand`), fork issue #24.

With hand tracking, `GXDKCollisionHand` already follows the tracked hand and its fingers (its
`XRHandTracker` wins over the controller), and `GXDKFingertipTouch` presses panels and
`GXDKPressButton`s with the real index tip. What was missing is a way to **press** without
touching: the two nodes below turn the tracked hand into input, so `GXDKPickup`, `GXDKPointer`,
`GXDKTeleport`, `GXDKHeldAction`, `GXDKHandle`, `GXDKHandFocus` and the game's own code read it
like a controller, without changes.

Both are children of the `GXDKCollisionHand`, next to the other functions, and only act while
that hand is tracked by hand tracking: its `XRHandTracker` has data and its
`hand_tracking_source` is not `HAND_TRACKING_SOURCE_CONTROLLER` (the hand the Meta Quest derives
from a held controller). With controllers they do nothing, so the same player works with both.

```
XROrigin3D
└── RightCollisionHand (GXDKCollisionHand)
    ├── GXDKPickup
    ├── GXDKPointer           ← follows the aim ray with hand tracking
    ├── GXDKFingertipTouch    ← stays on the index tip
    ├── GXDKTrackedHandInput  ← pinch → grip/trigger, aim ray
    ├── GXDKHandPoseSignals   ← fist, point, thumbs up...
    └── GXDKHandFocus         ← the pinch reaches one function
```

Both are `Node3D` because `GXDKPickup.get_pickup()` used to walk the hand's children as `Node3D`
(a plain `Node` there broke it until patch P33); their transform is not used.

## `GXDKTrackedHandInput` (`Node3D`)

### The pinch

It measures the distance between the thumb tip and the index tip (`get_tip_distance()`). Below
`pinch_distance` the hand **pinches**; it stops above `release_distance`. The gap between both
keeps a pinch that hovers around one value from flickering. While it pinches, the hand reports
`pinch_actions` at 1.0 and `pinch_button_actions` pressed, with
`GXDKCollisionHand.set_virtual_input()`: the hand's `get_input()` and its `button_pressed`,
`button_released` and `input_float_changed` signals see them like a controller's.

| Property | Default | What for |
|---|---|---|
| `enabled` | `true` | Off, no input and no aim ray from here (a pinch in progress is released). |
| `pinch_distance` | `0.02` m | The tips closer than this pinch. |
| `release_distance` | `0.035` m | The tips further than this release the pinch. Keep it above `pinch_distance`. |
| `open_distance` | `0.08` m | From here `get_pinch_strength()` is 0 (for an analog use of the pinch). |
| `pinch_actions` | `["grip", "trigger"]` | Float actions at 1.0 while pinching: `grip` grabs (`GXDKPickup.grab_action`), `trigger` presses (`GXDKPointer.press_action`). |
| `pinch_button_actions` | `["grip_click", "trigger_click"]` | Button actions pressed while pinching (the hand emits `button_pressed` once and `button_released` once). |
| `skip_while_holding` | `["trigger", "trigger_click"]` | Not pressed while the hand's `GXDKPickup` holds something, so pinching to hold a tool does not also fire its `GXDKHeldAction`. |

The pinch press and the controller press are combined: `get_input()` gives the larger float or
either button, so a runtime that also maps the pinch to the trigger (Meta's hand interaction
profile in the action map) does not press twice.

### The aim ray

A tracked hand has no controller to aim with, and the hand's bones shake and turn while the
fingers pinch. The node gives the hand an **aim ray** (`GXDKCollisionHand.aim_transform`) that
starts at the pinch point, between the thumb and index knuckles (which stay still while
pinching), and goes from an estimated shoulder through it: the head tracker's position plus
`shoulder_offset` (mirrored for the left hand) turned with the head's yaw. `GXDKPointer` and
`GXDKTeleport` follow it instead of their bone (`follow_hand_aim`, P25); `GXDKFingertipTouch`
stays on the index tip.

The `XRHandTracker`'s joints come in real metres, while the trackers' poses
(`XRPose.get_adjusted_transform()`, the hand's tracked transform) include
`XROrigin3D.world_scale`. The joint positions of the ray, of the estimated shoulder and of
`get_joint_position()` are multiplied by the world scale too, so the ray stays on the hand when a
game or [`GXDKWorldPullMovement`](locomotion.md#gxdkworldpullmovement-gxdkmovementprovider)
(`two_hand_scale`) scales the world; before 2026-12-02, at scale 2 it started 1.3 m off the hand
and pointed 56° off. The pinch distances stay in real metres.

| Property | Default | What for |
|---|---|---|
| `aim_enabled` | `true` | Gives the hand the aim ray. |
| `aim_pose_action` | `""` | A pose of the hand's controller tracker used as the ray while it has tracking data, for example `aim` if the game's action map binds the runtime's hand aim. Empty, or without data, the ray is computed from the joints. |
| `shoulder_offset` | `(0.17, -0.2, 0.05)` m | Shoulder from the head: X towards the hand's side, Y up, Z back. |
| `aim_smoothing` | `0.05` s | Time for the ray to follow the hand (about two thirds of the way); 0 does not smooth. |

Without a head tracker the ray goes from 0.4 m behind the wrist through the pinch point.

### Signals and methods

| Member | What it does |
|---|---|
| `pinched` / `pinch_released` | The pinch starts / ends (also when hand tracking is lost). |
| `tracking_changed(active)` | Hand tracking starts or stops driving the hand. |
| `is_active()` | True while hand tracking drives the hand. |
| `is_pinching()` | True while the hand pinches. |
| `get_tip_distance()` | Thumb tip to index tip (m), `INF` without hand tracking. |
| `get_pinch_strength()` | 0 at `open_distance` or more, 1 at `pinch_distance` or less. |
| `get_aim_transform()` / `has_aim()` | The aim ray in the world (-Z forward), while there is one. |
| `get_hand_tracker()` | The `XRHandTracker` while it drives the hand, or null. |
| `get_joint_position(joint)` | World position of a joint (`XRHandTracker.HandJoint`). |

## `GXDKHandPoseSignals` (`Node3D`)

It measures each finger's **curl** (0 straight, 1 closed) and where the palm and the thumb point,
and compares them with each `GXDKHandShape` in `poses`. A pose **starts** when the hand holds it
for its `hold_time` (`pose_started(pose_name)`) and **ends** when the hand leaves it for its
`release_time` or tracking is lost (`pose_ended(pose_name)`). Several poses can be active at once:
an open palm towards the head is `open_palm` and `palm_to_head`.

- A finger's curl adds the bends of its three joints, from the knuckle to the tip, over 180°
  (`FULL_BEND`). The thumb's comes from how close its tip is to the index and middle fingers'
  middle joints, over the hand's size (wrist to middle knuckle): 0 at 0.7 (`THUMB_OPEN`), 1 at
  0.25 (`THUMB_CLOSED`).
- The palm normal comes from the knuckles and the wrist (positions only, so it does not depend on
  how the runtime orients the joints); the thumb direction goes from its first joint to its tip.

| Member | Default | What it does |
|---|---|---|
| `enabled` | `true` | Off, the active poses end. |
| `poses` | `[]` | The poses to detect; empty, the kit's five (`DEFAULT_POSES`). |
| `extended_below` | `0.35` | A finger with less curl counts as extended. |
| `curled_above` | `0.55` | A finger with more curl counts as curled. |
| `pose_started(pose_name)` / `pose_ended(pose_name)` | | A pose starts / ends. |
| `get_active_poses()` / `is_pose_active(pose_name)` | | The active poses. |
| `get_finger_curl(finger)` / `get_finger_state(finger)` | | One finger (`Finger.THUMB` … `Finger.LITTLE`). |
| `get_palm_normal()` / `get_thumb_direction()` | | In the world; zero without hand tracking. |
| `matches(shape)` | | True if the hand matches a shape now, without its times. |
| `is_active()` | | True while hand tracking drives the hand. |

## `GXDKHandShape` (`Resource`)

A pose: `pose_name`; `thumb`, `index`, `middle`, `ring`, `little` (`FingerState`: `ANY`,
`EXTENDED`, `CURLED`); `palm` and `thumb_direction` (`Direction`: `ANY`, `TOWARD_HEAD`,
`AWAY_FROM_HEAD`, `UP`, `DOWN`, within `max_angle`, 45°); `hold_time` and `release_time` (0.1 s);
and `action`: an action the hand reports pressed while the pose lasts, so a pose can drive
anything that reads the hand's input. The kit brings five in `hands/shapes/`:

| File | `pose_name` | Fingers | Directions |
|---|---|---|---|
| `gxdk_open_palm.tres` | `open_palm` | all extended | — |
| `gxdk_fist.tres` | `fist` | index to little curled, thumb any | — |
| `gxdk_point.tres` | `point` | index extended, the other three curled, thumb any | — |
| `gxdk_thumbs_up.tres` | `thumbs_up` | thumb extended, the other four curled | thumb `UP` |
| `gxdk_palm_to_head.tres` | `palm_to_head` | any | palm `TOWARD_HEAD` |

Duplicate one to make your own. For example, to teleport by pointing: a copy of `gxdk_point.tres`
with `action = "teleport"`, and the `GXDKTeleport` with `teleport_action = "teleport"` and
`teleport_action_mode` Hold; the arc follows the aim ray and opening the hand teleports.

## Pinch and fingertip: the same press

- On a `GXDKUI2Din3D` panel, a pinch along the aim ray and a touch with the index tip reach the
  panel as the same pointer events (`GXDKFingertipTouch` is a `GXDKPointer`): focus, press at a
  point, drags and release.
- `GXDKPressButton`s are only pressed with the fingertip: they are physical, the hand has to
  push them.
- With `GXDKHandFocus`, one pinch reaches one function: the fingertip in front of a panel or over
  a button has the hand (the pinch does not grab or click elsewhere), a grabbable within reach
  takes it from the pointer, and while holding only the grab goes on (`skip_while_holding` keeps
  the trigger up). Without `GXDKHandFocus`, a pinch next to a grabbable while the ray is on a panel
  grabs and clicks at once.

## Testing without a headset

The desktop simulator simulates hand tracking (`H`; left click pinches, the middle button closes
the fist, `P` changes the shape): see
[simulated hand tracking](desktop-simulator.md#simulated-hand-tracking-fork-issue-32).
`tests/test_simulated_hands` checks the poses, the pinch, a pinch grab and the fingertip on a
button with it. `tests/test_tracked_hand` drives a fake `XRHandTracker` with joints made from the GXDK hand's
skeleton and checks the aim ray, the pinch's hysteresis and signals, a pinch press on a panel, a
pinch grab, the five poses, a pose action, losing tracking and the ray with the world scale at 2
([test bench](../testing/test-bench.md)).

**Pending validation in VR:** the distances and curl thresholds with real hands on the Quest 3,
how steady the computed aim ray feels, and whether the runtime's `aim` pose is better
(`aim_pose_action`).
