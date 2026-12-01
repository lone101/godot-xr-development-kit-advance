# UI and pointer

> **When to read:** you make menus or screens in the world, hold buttons, or buttons and panels
> pressed with the fingertip.
> **Sources:** `player/interaction_functions/gxdk_pointer.gd`,
> `player/interaction_functions/gxdk_fingertip_touch.gd`, `components/ui/`,
> `components/buttons/`, `components/gxdk_frame_limited_sub_viewport.gd`, `ui/buttons/`.

## `GXDKPointer` (`GXDKHandAttachment`)

`enabled`, `press_action` (`"trigger"`), `color`, `cast_distance` (3 m), `collision_mask`,
`collide_with_areas` (true), `collide_with_bodies` (false), `show_laser`, `show_target`.
As a `GXDKHandAttachment`, it is anchored to a bone of the hand with `bone_name`,
`position_offset` and `rotation_offset`. To show the laser only on UI and keep it off while the
hand grabs or teleports, add a [`GXDKHandFocus`](hand-focus.md) to the hand.

## 2D UI in 3D

- `GXDKUI2Din3D` (`Node3D`): `display_size` (m), `display_viewport`, `display_subrect`,
  `unshaded`, `linear_filtering`, `custom_material`. It creates the surface and its area.
- `gxdk_ui_2d_in_3d_area.gd` (`Area3D`, no `class_name`): turns the pointer hit into viewport
  coordinates.
- `GXDKFrameLimitedSubViewport` (`SubViewport`): `target_fps` (30; −1 without a limit) so the UI is
  not redrawn every frame.
- **Patch P2**: `_set_shader_parameters()` checks `_material != null`. With `custom_material` the
  internal material is not created and it failed every frame. **Patch P11**: with
  `custom_material`, `_process()` does nothing (it used to recompute every frame). See
  [patches](../changes/core-patches.md#p2--gxdkui2din3d-null-material).

## Fingertip touch (fork issue #20)

### `GXDKFingertipTouch` (`GXDKPointer`)

The index fingertip touches 2D UI in 3D and presses `GXDKPressButton`s. As a child of a
`GXDKCollisionHand` it goes to its `LeftIndexTip`/`RightIndexTip` bone, so it follows the hand with
controllers and with hand tracking; as a child of an `XRController3D`, place it at the controller's
tip with `position_offset`. It does not cast a ray or draw a laser.

| Property | Default | Note |
|---|---|---|
| `hover_distance` | 0.03 m | In front of a panel within this distance, the panel gets the focus (moves are mouse motion). |
| `press_distance` | 0.005 m | Closer than this (or behind the surface) it presses. |
| `release_distance` | 0.012 m | Further than this, the press is released. |
| `max_depth` | 0.05 m | How far behind the panel it still counts as touching. |
| `collision_mask` | layer 1 + `UI_POINTER` | The panels' area must be on one of these layers. |

It sends the same events as `GXDKPointer` to the panel's area (`_xr_pointer_input`), so a
`GXDKUI2Din3D` needs nothing else. API: `get_touching()`, `is_touch_pressed()`, static
`get_fingertips()`.

### `GXDKPressButton` (`Node3D`)

A physical button whose top is at the node's origin, pressed along its −Y by any
`GXDKFingertipTouch` (or any `Node3D` in the `gxdk_fingertip` group) that comes from above inside
its footprint.

| Property | Default | Note |
|---|---|---|
| `enabled` | true | |
| `cap` | null | Node moved down with the press (the cap's mesh). |
| `size` | (0.04, 0.04) m | Footprint on local X and Z. |
| `travel` | 0.01 m | How far the cap goes down. |
| `press_ratio` / `release_ratio` | 0.6 / 0.3 | Fractions of the travel for pressed and released (hysteresis). |
| `return_speed` | 0.2 m/s | The cap springs back when nothing pushes it. |
| `toggle_mode` | false | Each press switches `button_pressed`. |
| `button_pressed` | false | Down while pressed, or the toggle state. |
| `stop_collision` | true | A small static pad at the bottom of the travel stops the physical hand. |
| `stop_size` | (0.015, 0.015) m | The pad's footprint: smaller than `size` so the fingers next to the pressing one (and the thumb) pass beside it. |
| `stop_margin` | 0.01 m | Gap under the travel, about the fingertip collision's radius. |
| `stop_layer` | `WORLD` | |

Signals: `pressed(by)`, `released(by)`, `toggled(on)`. API: `get_offset()`, `press(by)` (from
code), `is_armed_by(tip, hover = 0.03)` (the tip came from above inside the footprint and is at
most `hover` above the top, or pushes the cap), `get_pusher()` (the tip that pushes the cap now),
and the static `get_button_under(tip, hover = 0.03)` and `get_button_pushed_by(tip)`. A
[`GXDKHandFocus`](hand-focus.md) uses them: the fingertip is ready over a button and busy while it
pushes one (fork issue #53). A tip only counts while it is enabled. A tip that arrives from the side or from below never presses it: it has to be in the column
above the top first. With a [`GXDKCues`](cues.md#named-cues-fork-issues-50-and-52) child it plays
`button_pressed` and `button_released` on the hand that pressed it.

**On a wall or a ceiling** the button works in its own axes: turn the node so its +Y points out of
the surface, towards the player. For a wall facing +Z, rotate it 90 degrees around X:

```gdscript
var button := GXDKPressButton.new()
button.basis = Basis(Vector3.RIGHT, PI * 0.5)   # +Y now points to +Z, out of the wall
button.position = Vector3(0.0, 1.2, -1.0)       # the top, on the wall's surface
wall.add_child(button)
```

In the editor, the same: rotate the node 90 degrees on X (or Z) until its green axis leaves the
surface. The cap moves along the button's -Y and the stop pad sits behind the travel, inside the
wall.

Tested in `tests/test_fingertip_touch`: pressing from above (the cap goes down its full travel and
the pad stops the tip), release and spring back, toggle, no press from the side, and touching a
`Button` inside a `GXDKUI2Din3D`. `tests/test_hand_zone` presses a button turned to face +Z (on a
wall) from the front and not from behind, with its cues. Pending validation on the headset: the feel of the thresholds and
the pad with real hands.

## `GXDKHoldButton` (`Node3D`)

A button that emits `pressed` after holding `activate_action` (`"trigger"`) for `hold_time`
(2 s). `enabled`, `color`, `size`. The loading screen uses it to continue.
