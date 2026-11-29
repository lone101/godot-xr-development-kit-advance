# Hand focus

> **When to read:** one hand points, grabs and teleports at the same time, the laser shows when
> it should not, or a menu must keep the hands on the pointer.
> **Sources:** `player/interaction_functions/gxdk_hand_focus.gd`, patches P17 (`GXDKTeleport`)
> and P18 (`GXDKPickup.get_closest_body()`), fork issue #22.

## `GXDKHandFocus` (`Node`, fork issue #22)

`GXDKPointer`, `GXDKPickup` and `GXDKTeleport` work each on their own. `GXDKHandFocus` gives each
hand one of them at a time by switching their `enabled`. Put one as a child of each
`GXDKCollisionHand` (or `XRController3D`). It finds the functions below that hand by type:
`GXDKPickup` (`GRAB`), `GXDKTeleport` (`TELEPORT`), `GXDKFingertipTouch` (`TOUCH`) and
`GXDKPointer` (`POINTER`, any pointer that is not a fingertip). Nothing else to wire.

Each frame, every function is in one of three states:

| State | `GRAB` | `TELEPORT` | `TOUCH` | `POINTER` |
|---|---|---|---|---|
| **Busy** | holds something | aims or fades (between `teleport_started` and `teleport_cancelled`/`teleport_done`) | presses a panel | its press started on a target and is still held |
| **Ready** | has something within reach (the highlighted body) | (never) | the tip is in front of a panel | aims at something pointable |
| Idle | anything else | anything else | anything else | anything else |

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

With the default `order` (`TELEPORT`, `GRAB`, `TOUCH`, `POINTER`): reaching for a grabbable
hides the laser, touching a panel with the finger turns off the ray of that hand, and starting a
teleport turns off the pickup and the pointer. The teleport is first so that a nearby grabbable or
a panel under the ray does not block it; it never takes the focus before it is busy.

| Property | Default | Note |
|---|---|---|
| `enabled` | true | Off: every function goes back to what the game wants, and the laser to its `show_laser`. |
| `order` | `[TELEPORT, GRAB, TOUCH, POINTER]` | Priority, first wins. Functions left out are only touched by a lock. |
| `laser_on_target_only` | true | The laser only shows on something pointable. |

API:

- `lock_to(function)` keeps the hand on one function: all the others are off (a held object is
  dropped) until `unlock()`. For a menu: `for f in GXDKHandFocus.get_all(): f.lock_to(GXDKHandFocus.Function.POINTER)`.
- `unlock()`, `get_lock()`, `get_focus()` (`Function.NONE` when nothing has it),
  `get_function_node(function)`, `refresh()` (finds the functions again; it already does when the
  hand's children change).
- Static `get_all()`: every `GXDKHandFocus` in the tree.
- Signal `focus_changed(function)`.
- Enums `Function` (`NONE`, `GRAB`, `TELEPORT`, `TOUCH`, `POINTER`) and `FocusState` (`IDLE`,
  `READY`, `BUSY`).

**The game can still switch `enabled` itself.** The node notices a change it did not write and
keeps it as what the game wants: a function the game turned off stays off, and it is only turned
on again when the game wants it on. The same for the pointer's `show_laser`.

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

`tests/test_hand_focus` (GXDK right hand with a pickup, a pointer and a teleport): the laser only
on a panel, a click on it once with the pickup and the teleport off while pressing; reaching a box
turns the pointer off although it aims at the panel; holding turns the pointer and the teleport
off, the teleport button does nothing (also after the drop, P17) and dropping with the trigger
pressed does not click until it is released; the teleport owns the hand while it aims;
`lock_to(POINTER)` and `unlock()`; a pointer the game turns off stays off. Without P17 the test
fails (the teleport starts after the drop). Pending validation in VR: whether the laser hiding
near grabbables feels right on the Quest.
