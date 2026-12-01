# Hand focus

> **When to read:** one hand points, grabs and teleports at the same time, the laser shows when
> it should not, or a menu must keep the hands on the pointer.
> **Sources:** `player/interaction_functions/gxdk_hand_focus.gd`,
> `components/buttons/gxdk_press_button.gd`, patches P17 (`GXDKTeleport`) and P18
> (`GXDKPickup.get_closest_body()`), fork issues #22, #47, #53 and #21 (`LONG_REACH`), KIT-23.

## `GXDKHandFocus` (`Node`, fork issue #22)

`GXDKPointer`, `GXDKPickup` and `GXDKTeleport` work each on their own. `GXDKHandFocus` gives each
hand one of them at a time by switching their `enabled`. Put one as a child of each
`GXDKCollisionHand` (or `XRController3D`). It finds the functions below that hand by type:
`GXDKPickup` (`GRAB`), `GXDKTeleport` (`TELEPORT`), `GXDKFingertipTouch` (`TOUCH`) and
`GXDKPointer` (`POINTER`, any pointer that is not a fingertip) and `GXDKLongReach` (`LONG_REACH`,
fork issue #21). Nothing else to wire. The game's
own hand functions take part too ([`CUSTOM`](#game-functions-custom-fork-issue-47)).

Each frame, every function is in one of three states:

| State | `GRAB` | `TELEPORT` | `TOUCH` | `POINTER` | `LONG_REACH` |
|---|---|---|---|---|---|
| **Busy** | holds something | aims or fades (between `teleport_started` and `teleport_cancelled`/`teleport_done`) | presses a panel, or pushes the cap of a `GXDKPressButton` | its press started on a target and is still held | pulls a body or holds it at range |
| **Ready** | has something within reach (the highlighted body) | (never) | the tip is within its `hover_distance` (3 cm) in front of a panel, or over a `GXDKPressButton` (it came from above inside the footprint) | aims at something pointable | has a candidate |
| Idle | anything else | anything else | anything else | anything else | anything else |

"Pointable" means a collider with `_xr_pointer_input()`, such as a `GXDKUI2Din3D` panel. The node
casts its own ray with the pointer's `cast_distance`, `collision_mask` and `collide_with_*`, so
it works while the pointer is off.

The rules:

- A **busy** function owns the hand: every other function of that hand is off until it finishes.
  So while the hand holds something, the pointer, the fingertip and the teleport are off, and the
  trigger only reaches the held object ([`GXDKHeldAction`](grab-and-snap.md#gxdkheldaction-the-trigger-reaches-what-the-hand-holds)).
- Otherwise the first **ready** function in `order` takes the focus: the functions **after** it
  are off, the ones before it can still take over.
- With nothing busy or ready, every function is on.
- With `laser_on_target_only`, the pointer's laser (`show_laser`) only shows while it is ready or
  busy.
- A pointer that is turned back on waits until its `press_action` is released, so a trigger held
  while holding an object, or pressed on something else, never clicks a panel.
- While `LONG_REACH` pulls a body (`PULL`), `GRAB` stays on: the body ends in the pickup.

With the default `order` (`TELEPORT`, `TOUCH`, `GRAB`, `LONG_REACH`, `CUSTOM`, `POINTER`): a
grabbable nearby does **not** turn the fingertip off; with the fingertip over a panel or a button the pickup is off
(the grip does not grab the door handle next to the light switch being pressed); reaching for a
grabbable hides the laser; aiming at a reachable body from afar turns the pointer off; touching a panel with the finger turns off the ray of that hand; and
starting a teleport turns off the pickup and the pointer. Holding something still turns the
fingertip off, and pressing a button or a panel still blocks the grab (both are busy). The
teleport is first so that a nearby grabbable or a panel under the ray does not block it; it never
takes the focus before it is busy.

`TOUCH` goes before `GRAB` since fork issue #53 (KIT-23). `GXDKPickup`'s detection sphere has a
radius of 0.3 m, so with `GRAB` first any grabbable that close made the pickup ready and turned the
fingertip off; and since `GXDKPressButton` only listens to enabled tips, near a door handle
neither the panels nor the physical buttons worked. The fingertip is only ready a few centimetres
in front of a panel or over a button, so putting it first rarely gets in the way of a grab. Scenes
saved with their own `order` keep it.

| Property | Default | Note |
|---|---|---|
| `enabled` | true | Off: every function goes back to what the game wants, and the laser to its `show_laser`. |
| `order` | `[TELEPORT, TOUCH, GRAB, LONG_REACH, CUSTOM, POINTER]` | Priority, first wins. Functions left out are only touched by a lock. A scene saved with its own `order` keeps it: add `CUSTOM` or `LONG_REACH` to manage them. |
| `laser_on_target_only` | true | The laser only shows on something pointable. |

API:

- `lock_to(function)` keeps the hand on one function: all the others are off (a held object is
  dropped) until `unlock()`. For a menu: `for f in GXDKHandFocus.get_all(): f.lock_to(GXDKHandFocus.Function.POINTER)`.
- `unlock()`, `get_lock()`, `get_focus()` (`Function.NONE` when nothing has it),
  `get_function_node(function)`, `get_focus_node()` (the node with the focus; for `CUSTOM`, which
  game function), `get_custom_functions()`, `refresh()` (finds the functions again; it already
  does when the hand's children change).
- Static `get_all()`: every `GXDKHandFocus` in the tree.
- Signal `focus_changed(function)`.
- Enums `Function` (`NONE`, `GRAB`, `TELEPORT`, `TOUCH`, `POINTER`, `CUSTOM`, `LONG_REACH`) and
  `FocusState`
  (`IDLE`, `READY`, `BUSY`). Constant `CUSTOM_GROUP` (`&"gxdk_hand_function"`).

**The game can still switch `enabled` itself.** The node notices a change it did not write and
keeps it as what the game wants: a function the game turned off stays off, and it is only turned
on again when the game wants it on. The same for the pointer's `show_laser`.

## Game functions (`CUSTOM`, fork issue #47)

A function of the game that lives in the hand (a weapon mode, a tool, a radial hand menu) joins
the focus by being **below the hand** (anywhere under the `GXDKCollisionHand`) **in the group
`gxdk_hand_function`** and having an **`enabled` property**. It tells what it is doing with two
optional methods:

```gdscript
extends Node3D   # under the GXDKCollisionHand

var enabled := true   # GXDKHandFocus switches it

func _ready() -> void:
	add_to_group(GXDKHandFocus.CUSTOM_GROUP)

func _xr_focus_busy() -> bool:   # the menu is open: it owns the hand
	return _menu_open

func _xr_focus_ready() -> bool:  # about to act: it takes the focus from the pointer
	return _thumb_on_stick
```

All the game functions of a hand share the place of `CUSTOM` in `order` and the same rules as the
built-in ones: a busy one turns off every other function of the hand, **the other game functions
included**; a ready one turns off the functions after `CUSTOM` (by default `POINTER`).
With several ready, the first in tree order has the focus (`get_focus_node()`). `lock_to(CUSTOM)`
keeps only the game functions on. A node in the group without `enabled` is skipped with a warning.

## The patches it needs

- **P17** (`GXDKTeleport`): a disabled teleport forgets its button. Before, a click of the teleport
  button while holding something (teleport off) toggled its state anyway, and the teleport started
  by itself as soon as the hand dropped the object. Now presses while disabled do not count, and
  disabling it during a teleport cancels it for good.
- **P18** (`GXDKPickup.get_closest_body()`): what the grab would pick up now, to know when the
  pickup is ready.

See [core patches](../changes/core-patches.md#p17--gxdkteleport-a-disabled-teleport-forgets-its-button).

## Limits

- One node per hand; it only knows the functions below its parent.
- It learns that a teleport is busy from its signals, so a teleport already aiming when the node
  starts managing it counts as idle until it ends.
- The teleport's arc of a busy `GRAB` or `POINTER` is off, not just hidden: its button does
  nothing.

## Tested without a headset

`tests/test_hand_focus` (GXDK right hand with a pickup, a pointer, a teleport and a fingertip):
the laser only on a panel, a click on it once with the pickup and the teleport off while pressing;
reaching a box turns the pointer off although it aims at the panel; holding turns the pointer
and the teleport off, the teleport button does nothing (also after the drop, P17) and dropping with the trigger
pressed does not click until it is released; the teleport owns the hand while it aims;
`lock_to(POINTER)` and `unlock()`; two game functions: a ready one takes the focus from the
pointer, a busy one turns off the pickup, the teleport, the pointer and the other one, and
`lock_to(CUSTOM)` keeps only them; a pointer the game turns off stays off; with a box within
reach the fingertip stays on, over a `GXDKPressButton` next to the box (or 2 cm in front of a
panel) the fingertip has the focus, the pickup is off and the grip does not grab the box, the
button is pressed, and holding the box turns the fingertip off so the button is not pressed
(#53). `LONG_REACH` is checked in `tests/test_long_reach` (ready on a candidate with the pointer
off, busy while pulling with the pickup on). Without P17 the test fails (the teleport starts after the drop). Pending validation in
VR: whether the laser hiding near grabbables feels right on the Quest, and pressing a
switch next to a door handle with real hands.
