# Interaction cues (`GXDKCues`)

> **When to read:** you want a haptic pulse, a sound or a highlight when something is pointed at,
> grabbed, used, snapped or a handle is moved.
> **Sources:** `components/cues/gxdk_cues.gd`, `components/cues/gxdk_cue.gd`, `tests/test_cues.gd`,
> `tests/test_hand_zone.gd`. Fork issues #19, #50 and #52.

A `GXDKCues` node goes **as a child of what is interacted with** and reacts by itself, without
wiring signals. It watches the `GXDKPickup`s, `GXDKPointer`s, `GXDKHeldAction`s and
`GXDKSnapZone`s of the scene and the target's `GXDKHandleJoint`.

| Parent | Events |
|---|---|
| A grabbable `PhysicsBody3D` (also a `GXDKHandle`) | `POINTED`, `GRABBED`, `RELEASED`, `HELD_ACTION`, `SNAPPED`, `UNSNAPPED`, `PULL` while a hand pulls it out of a zone that keeps it, and `PULL_NEEDS_HANDS` when one hand holds it but the zone needs both |
| A `GXDKSnapZone` | `SNAPPED`, `UNSNAPPED`, `PULL` and `PULL_NEEDS_HANDS` of what it captures |
| A `GXDKHandle` or a `GXDKHandleJoint` | `LIMIT` when the piece reaches a limit, `DETENT` every `detent_step` it moves (and, on a handle, the body events) |
| A [`GXDKPressButton`](ui-and-pointer.md#fingertip-touch-fork-issue-20) | Named cues `button_pressed` and `button_released`, on the hand of the tip that pressed it |
| A [`GXDKHandZone`](hand-zone.md) | Named cues `hand_entered`, `hand_held` and `hand_exited`, on that hand |
| Anything else | Only what the game plays with `play()` or `play_named()` (no configuration warning if it has `custom_cues`) |

For each event it sends a **haptic pulse** to the hand that caused it (the `GXDKPickup` or the
`GXDKPointer`; for a snap or a handle limit, the last hand that held it), plays its **sound** if it
has one and emits `cue_played(event, by)`. While pointed at or held, the target's meshes can carry
a **highlight** as their `material_overlay` (the same meshes as `GXDKPickup`'s highlight:
`get_highlight_meshes()` if the body has it, otherwise its visible `MeshInstance3D`s without going
into other bodies, skipping the `gxdk_no_highlight` group).

## Properties

| Property | Default | Note |
|---|---|---|
| `enabled` | true | |
| **Haptics** | | |
| `haptics` | true | |
| `haptic_action` | `"haptic"` | Haptic output action of the OpenXR action map. |
| `haptic_duration` | 0.04 s | `POINTED` and `DETENT` use half. |
| `pointed_amplitude` … `detent_amplitude` | 0.1, grabbed 0.5, released 0.2, held action 0.4, snapped 0.6, unsnapped 0.3, limit 0.7, detent 0.15 | Tuned for Quest controllers; 0 turns that pulse off. |
| `pull_amplitude` | 0.6 | The last `PULL` pulse, just before the body comes free; the first is 30 % of it, growing with the pull. With two hands pulling (`GXDKSnapZone.pull_hands_required` 2), both get the pulse. |
| `pull_needs_hands_amplitude` | 0.8 | The two pulses of `PULL_NEEDS_HANDS`, each twice `haptic_duration` long (P52). |
| `pull_needs_hands_gap` | 0.15 s | From the first pulse of `PULL_NEEDS_HANDS` to the second (a timer: OpenXR has no pulse delay). |
| **Sound** | | |
| `pointed_sound` … `detent_sound`, `pull_sound`, `pull_needs_hands_sound` | null | One `AudioStream` per event, played by an internal `AudioStreamPlayer3D` at the cues' position. |
| `volume_db` / `bus` | 0 dB / `Master` | |
| **Highlight** | | |
| `pointed_highlight` | null | Overlay while a pointer points at the target. |
| `held_highlight` | null | Overlay while a hand holds it; wins over `pointed_highlight`. |
| **Handle** | | |
| `detent_step` | 0 | Degrees (hinge, twist) or metres (slider) between `DETENT` cues. 0 turns them off. |
| **Pull** | | |
| `pull_steps` | 8 | `PULL` cues over a pull out of a `GXDKSnapZone` that keeps the body ([pull to release](grab-and-snap.md#pull-to-release-pieces-torn-off-by-hand-fork-issue-95-patch-p51), P51), from the grab to it coming free (then `UNSNAPPED`). 0 turns them off. |

Enum `Event`: `POINTED`, `GRABBED`, `RELEASED`, `HELD_ACTION`, `SNAPPED`, `UNSNAPPED`, `LIMIT`,
`DETENT`, `CUSTOM`, `PULL`, `PULL_NEEDS_HANDS` (added last, so the values of the others do not
change). `PULL_NEEDS_HANDS` plays on the hand that holds the body when its zone emits
`pull_needs_more_hands` ([both hands](grab-and-snap.md#both-hands-fork-issue-96-patch-p52), P52). Signals
`cue_played(event: Event, by: Node)` and `custom_cue_played(cue_name: StringName, by: Node)`. API:
`play(event, by, strength = 1.0)` (plays a cue as if it had happened, for example from a game
script; `strength` scales the haptic amplitude), `play_named(cue_name, by)`, `get_target()`,
`get_current_highlight()`.

## Named cues (fork issues #50 and #52)

For the game's own moments ("leaning", "charging", "connecting") and for the cues the kit sends
from buttons and hand zones, a cue has a **name** instead of an `Event`:

| Property | Default | Note |
|---|---|---|
| `custom_cues` | `{}` | `Dictionary[StringName, GXDKCue]`: the haptic and sound of each name. |
| `custom_amplitude` | 0.4 | Pulse of a name without an entry (0, none). So a button or a hand zone vibrates with a bare `GXDKCues` child. |

`GXDKCue` (`Resource`): `amplitude` (0.4), `duration` (0 uses the cues' `haptic_duration`) and
`sound`. `play_named(cue_name, by)` pulses the hand of `by` (a `GXDKPickup`, a `GXDKPointer`, a
`GXDKCollisionHand` or any node below a hand, like a `GXDKFingertipTouch`), plays the sound and
emits `cue_played(CUSTOM, by)` and `custom_cue_played(cue_name, by)`. `play(CUSTOM, by)` plays the
name `&""`.

The names the kit sends are constants of `GXDKCues`: `BUTTON_PRESSED`, `BUTTON_RELEASED`,
`HAND_ENTERED`, `HAND_HELD` and `HAND_EXITED`.

```gdscript
var cue := GXDKCue.new()
cue.amplitude = 0.8
cue.sound = preload("res://sounds/click.ogg")
$Button/GXDKCues.custom_cues[GXDKCues.BUTTON_PRESSED] = cue
$Lamp/GXDKCues.play_named(&"charging", pickup)   # a game moment
```

## Notes

- `POINTED` needs a `GXDKPointer` whose ray hits the target: for bodies, turn on its
  `collide_with_bodies` and include the body's layer in its `collision_mask`.
- `HELD_ACTION` needs a [`GXDKHeldAction`](grab-and-snap.md#gxdkheldaction-the-trigger-reaches-what-the-hand-holds)
  serving that hand.
- `GXDKPickup` keeps its own proximity highlight; `held_highlight` replaces it while the object is
  held. If both should never mix, set the grab point's `highlight_mode` to disabled. Every
  highlight goes through [`GXDKHighlight`](../architecture/physics-and-utilities.md#highlight-overlay):
  the latest one shows, and none restores or wipes another's.
- A snap zone's `initial_body`, captured when the scene loads, plays no `SNAPPED` (neither on the
  zone's cues nor on the body's); taking it out plays `UNSNAPPED` as usual.
- On a zone, the cues remember the last hand that held each body until the body is freed or a zone
  captures it.
- On a hand without haptics, or without XR (desktop simulator, tests), the pulse does nothing; the
  sound, the highlight and the signal still happen.
- Pending validation on the headset: that the default amplitudes feel right on Quest 3 controllers.
- **Idle cost (fork issue #87, KIT-51):** on a body, a tick where nothing holds it, points at it or
  has it snapped, and that held, pointed, snapped and highlighted nothing before, returns after an
  inline check (about 0.8 µs instead of 2.7-3.4 µs per cue in the desktop editor build); the
  checks for grabs, pointers and snaps run as before otherwise. A zone's cues read their list of
  holders only when it has any.

## Tested without a headset

`tests/test_cues`: grabbing, the trigger and releasing a box give `GRABBED`, `HELD_ACTION` and
`RELEASED` once each with the right pickup, with the grab sound and the held highlight only while
held; a pointer on the left hand gives `POINTED` once and the pointed highlight; a snap zone gives
`SNAPPED` and `UNSNAPPED` on its cues and on the box's; a 0.35 m drawer with `detent_step` 0.05
gives 7 `DETENT` and one `LIMIT`.

`tests/test_snap_zone_pull`: tearing a panel out of a zone with `pull_release_distance` 0.15 and
the default `pull_steps` gives 7 `PULL` and one `UNSNAPPED` on the panel's cues; on a wide panel
that needs both hands, one hand alone gets one `PULL_NEEDS_HANDS` when it grabs and another after
pulling 25 cm, none while welded, and both hands tearing it off give 7 `PULL`.

`tests/test_hand_zone`: a hand zone's cues play `hand_entered`, `hand_held` and `hand_exited`; a
button on a wall plays `button_pressed` and `button_released`; `play_named()` with and without a
`GXDKCue` emits `CUSTOM` and the name, and a `GXDKCues` with `custom_cues` under a plain `Node3D`
does not warn.
