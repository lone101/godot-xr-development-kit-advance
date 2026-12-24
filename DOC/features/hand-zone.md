# Hand zone

> **When to read:** something has to react when a hand comes close, rests or stays there for a
> while (a palm reader, a scanner, a spot to lean on, a fire to warm the hands).
> **Sources:** `components/hand_zone/gxdk_hand_zone.gd`, `tests/test_hand_zone.gd`. Fork issue #49.

## `GXDKHandZone` (`Node3D`)

Place it where the hand has to go. It does not need physics: each physics frame it measures the
distance from its origin to each hand's point (the `GXDKCollisionHand` origin plus `hand_offset` in
the hand's space).

- A hand within `radius` emits `hand_entered(hand)`.
- After `hold_time` inside it emits `hand_held(hand)` once (at once if `hold_time` is 0). With
  `max_speed` above 0, a hand that moves faster than it starts the hold again: it has to rest.
  With `min_speed` above 0 the hold only counts while the hand moves at least that fast (a
  stroke, a rub, wiping a window): a still hand keeps its progress but does not add to it
  (fork issue #102).
- When it goes beyond `radius + exit_margin` it emits `hand_exited(hand)`.

It follows every `GXDKCollisionHand` in the tree (the GXDK hands and the `body/` avatar's
`GXDKAvatarCollisionHand`) and any `Node3D` in the group `gxdk_hand` (constant `HAND_GROUP`, for
tests or custom hands). With a [`GXDKCues`](cues.md) child it plays the named cues
`hand_entered`, `hand_held` and `hand_exited` on that hand: a bare `GXDKCues` already vibrates
(`custom_amplitude`), and `custom_cues` gives each its own pulse and sound.

| Property | Default | Note |
|---|---|---|
| `enabled` | true | Off: the hands inside leave (with `hand_exited`). |
| `radius` | 0.12 m | |
| `exit_margin` | 0.02 m | So a hand on the edge does not flicker. |
| `hold_time` | 1.0 s | |
| `max_speed` | 0 m/s | 0 = moving inside does not matter. |
| `min_speed` | 0 m/s | 0 = a still hand counts too. Above 0, only time spent moving at least this fast counts. |
| `hand_offset` | (0, 0, 0) | Point of the hand that counts, in the hand's space. |
| `left_hand` / `right_hand` | true / true | Which hands it reacts to (nodes in `gxdk_hand` always count). |

API: `get_hands()`, `has_hand(hand = null)`, `get_progress(hand = null)` (0 to 1 while the hold
lasts; for a progress ring, for example), `get_hand_speed(hand = null)` (m/s in the last frame).

```gdscript
# A palm reader that opens a door after one second with the hand still on it.
@onready var reader: GXDKHandZone = $PalmReader

func _ready() -> void:
	reader.hold_time = 1.0
	reader.max_speed = 0.05
	reader.hand_held.connect(func(_hand: Node3D) -> void: $Door.open())
```

The hand's origin is near the controller's grip, not on the palm surface: for "the palm on a
panel", put the zone a few centimetres in front of the panel or use `hand_offset`.

Each physics frame the zone visits the hands where they are listed, without building an Array or
a Dictionary (the `gxdk_hand` group is read only when it has nodes); a hand inside carries the
frame it was last seen in (fork issue #87, KIT-51).

## Tested without a headset

`tests/test_hand_zone`, with the avatar's right hand moved by a fake controller: it enters, the
progress is between 0 and 1 during the hold, it is held once after `hold_time` and exits when the
hand goes back; with `max_speed` 0.05 m/s a hand shaking ±2 cm inside is not held and, once
still, it is; with `min_speed` 0.3 m/s a stroking hand makes progress and a still one keeps it
without adding; its `GXDKCues` plays the three named cues. Pending validation on the headset: the
default radius and hold time with real hands.
