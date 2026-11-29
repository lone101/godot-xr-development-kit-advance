# Interaction cues (`GXDKCues`)

> **When to read:** you want a haptic pulse, a sound or a highlight when something is pointed at,
> grabbed, used, snapped or a handle is moved.
> **Sources:** `components/cues/gxdk_cues.gd`, `tests/test_cues.gd`. Fork issue #19.

A `GXDKCues` node goes **as a child of what is interacted with** and reacts by itself, without
wiring signals. It watches the `GXDKPickup`s, `GXDKPointer`s, `GXDKHeldAction`s and
`GXDKSnapZone`s of the scene and the target's `GXDKHandleJoint`.

| Parent | Events |
|---|---|
| A grabbable `PhysicsBody3D` (also a `GXDKHandle`) | `POINTED`, `GRABBED`, `RELEASED`, `HELD_ACTION`, `SNAPPED`, `UNSNAPPED` |
| A `GXDKSnapZone` | `SNAPPED`, `UNSNAPPED` of what it captures |
| A `GXDKHandle` or a `GXDKHandleJoint` | `LIMIT` when the piece reaches a limit, `DETENT` every `detent_step` it moves (and, on a handle, the body events) |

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
| **Sound** | | |
| `pointed_sound` … `detent_sound` | null | One `AudioStream` per event, played by an internal `AudioStreamPlayer3D` at the cues' position. |
| `volume_db` / `bus` | 0 dB / `Master` | |
| **Highlight** | | |
| `pointed_highlight` | null | Overlay while a pointer points at the target. |
| `held_highlight` | null | Overlay while a hand holds it; wins over `pointed_highlight`. |
| **Handle** | | |
| `detent_step` | 0 | Degrees (hinge, twist) or metres (slider) between `DETENT` cues. 0 turns them off. |

Enum `Event`: `POINTED`, `GRABBED`, `RELEASED`, `HELD_ACTION`, `SNAPPED`, `UNSNAPPED`, `LIMIT`,
`DETENT`. Signal `cue_played(event: Event, by: Node)`. API: `play(event, by)` (plays a cue as if it
had happened, for example from a game script), `get_target()`, `get_current_highlight()`.

## Notes

- `POINTED` needs a `GXDKPointer` whose ray hits the target: for bodies, turn on its
  `collide_with_bodies` and include the body's layer in its `collision_mask`.
- `HELD_ACTION` needs a [`GXDKHeldAction`](grab-and-snap.md#gxdkheldaction-the-trigger-reaches-what-the-hand-holds)
  serving that hand.
- `GXDKPickup` keeps its own proximity highlight; `held_highlight` replaces it while the object is
  held. If both should never mix, set the grab point's `highlight_mode` to disabled.
- On a hand without haptics, or without XR (desktop simulator, tests), the pulse does nothing; the
  sound, the highlight and the signal still happen.
- Pending validation on the headset: that the default amplitudes feel right on Quest 3 controllers.

## Tested without a headset

`tests/test_cues`: grabbing, the trigger and releasing a box give `GRABBED`, `HELD_ACTION` and
`RELEASED` once each with the right pickup, with the grab sound and the held highlight only while
held; a pointer on the left hand gives `POINTED` once and the pointed highlight; a snap zone gives
`SNAPPED` and `UNSNAPPED` on its cues and on the box's; a 0.35 m drawer with `detent_step` 0.05
gives 7 `DETENT` and one `LIMIT`.
