# UI and pointer

> **When to read:** you make menus or screens in the world, hold buttons, buttons and panels
> pressed with the fingertip, need to type text in VR (virtual keyboard, number pad), a
> panel on the wrist, or selecting by looking (dwell).
> **Sources:** `player/interaction_functions/gxdk_pointer.gd`,
> `player/interaction_functions/gxdk_fingertip_touch.gd`,
> `player/interaction_functions/gxdk_gaze_pointer.gd`, `components/ui/`,
> `components/buttons/`, `components/ui/keyboard/`, `components/gxdk_frame_limited_sub_viewport.gd`,
> `ui/buttons/`, `shaders/laser_on_top.gdshader`, `tests/test_wrist_panel.gd`,
> `tests/test_ui_on_top.gd`, `tests/test_ui_on_demand.gd`; patch P40 and KIT-44 for always on
> top, patch P46 and KIT-52 for rendering on demand and the shared shader.

## `GXDKPointer` (`GXDKHandAttachment`)

`enabled`, `press_action` (`"trigger"`), `color`, `cast_distance` (3 m), `collision_mask`,
`collide_with_areas` (true), `collide_with_bodies` (false), `show_laser`, `show_target`,
`laser_on_top` (false) and `laser_render_priority` (1): see [always on top](#always-on-top-fork-issue-79).
As a `GXDKHandAttachment`, it is anchored to a bone of the hand with `bone_name`,
`position_offset` and `rotation_offset`. To show the laser only on UI and keep it off while the
hand grabs or teleports, add a [`GXDKHandFocus`](hand-focus.md) to the hand. With hand tracking
it follows the hand's aim ray instead of the bone (`follow_hand_aim`, on by default, patch P25):
see [tracked hands](tracked-hands.md).

## Look to select: `GXDKGazePointer` (`GXDKPointer`, fork issue #36)

Selects what the player looks at by keeping the gaze on it (dwell): for players without hands free
and as an accessibility option. A child of the `XRCamera3D`; the ray goes along the head's -Z or,
with `use_eye_tracking` and a device that tracks the eyes, along the eye gaze. While the gaze dwells
on a selectable target a ring at the gaze point fills; after `dwell_time` the target is selected.
The game turns it on and off with `enabled`.

| Property | Default | Note |
|---|---|---|
| `dwell_time` | 1.0 s | Time on a target to select it. |
| `dwell_tolerance` | 3° | How far the gaze may wander from where the dwell started. |
| `use_eye_tracking` | true | The eyes when the tracker has a pose; the head otherwise or when it is lost. |
| `eye_tracker_name` | `/user/eyes_ext` | OpenXR's eye gaze interaction creates this tracker. |
| `eye_pose_name` | `default` | The name of the eye gaze pose action in the game's action map. |
| `show_ring` / `ring_color` / `ring_size` | true / white 0.9 / 0.04 m | The ring's size at 1 m; it grows with the distance, so it looks the same. Drawn on top (`shaders/dwell_ring.gdshader`). |

Its own defaults as a `GXDKPointer`: `show_laser` false, `cast_distance` 10 m, `collision_mask`
`WORLD | UI_POINTER`, areas and bodies (walls hide what is behind them). The player's own
`GXDKCollisionHand`s and body do not block the gaze.

**Selectable** (from the collider the ray hits):

- a `GXDKUI2Din3D` panel (or anything with `_xr_pointer_input`): it gets the pointer's focus, move,
  press and release events, so the click lands where the player looks;
- a `GXDKPressButton` (the collider is its stop pad, or a child of it): `press()`;
- a node with `_xr_dwell_selected(pointer, point)` or in the group `gxdk_dwell_select`
  (`SELECTABLE_GROUP`), the collider or one of its ancestors.

After a selection the gaze has to leave the target, or move beyond the tolerance, to select again.
Signals: `dwell_started(target, point)`, `dwell_cancelled(target)` (left before the time),
`dwell_selected(target, point)`. API: `get_dwell_target()`, `get_dwell_progress()` (0 to 1),
`is_using_eye_tracking()`, static `get_selectable(collider)`.

Tested without a headset in `tests/test_gaze_pointer` (the eye tracker is a fake
`XRPositionalTracker`). **Pending validation in VR:** comfortable dwell time and tolerance, the
ring's look, and eye tracking on a device that has it (the Quest 3 has none: it uses the head).

## 2D UI in 3D

- `GXDKUI2Din3D` (`Node3D`): `display_size` (m), `display_viewport`, `display_subrect`,
  `unshaded`, `linear_filtering`, `custom_material`. It creates the surface and its area.
- `gxdk_ui_2d_in_3d_area.gd` (`Area3D`, no `class_name`): turns the pointer hit into viewport
  coordinates.
- `GXDKFrameLimitedSubViewport` (`SubViewport`): `target_fps` (30; −1 without a limit) so the UI is
  not redrawn every frame; with `update_on_change` it renders only when its content changes (see
  [rendering on demand](#rendering-on-demand-and-the-shared-shader-fork-issue-88)).
- `always_on_top` (false) and `render_priority` (0): see
  [always on top](#always-on-top-fork-issue-79).
- **Patch P2**: `_set_shader_parameters()` checks `_material != null`. With `custom_material` the
  internal material is not created and it failed every frame. **Patch P11**: with
  `custom_material`, `_process()` does nothing (it used to recompute every frame). See
  [patches](../changes/core-patches.md#p2--gxdkui2din3d-null-material).

### Always on top (fork issue #79)

A menu opened next to a wall or a large object (a pause panel about a metre in front of the head)
is hidden by that geometry, and so are the pointer's laser and dot, although the pointer still hits
the panel. Patch P40 adds, off by default:

| Property | Default | Note |
|---|---|---|
| `GXDKUI2Din3D.always_on_top` | false | The display is drawn without a depth test (`depth_test_disabled`) and in the transparent pass (the shader writes `ALPHA`, 1.0 without `transparent_bg`), so after all opaque geometry. Works with `transparent_bg`, `unshaded` and `linear_filtering` on or off. |
| `GXDKUI2Din3D.render_priority` | 0 | The material's render priority: its order among transparent materials (a higher one is drawn later). |
| `GXDKPointer.laser_on_top` | false | The laser and the target dot use their variants without a depth test (`shaders/laser_on_top.gdshader`, `shaders/unshaded_with_alpha_nodepth.gdshader`); off, they get their own shaders back. `GXDKFingertipTouch` and `GXDKGazePointer` inherit it. |
| `GXDKPointer.laser_render_priority` | 1 | Their render priority while `laser_on_top` is on (0 otherwise): keep it above the panel's `render_priority` so the laser is drawn over the panel. |

With `custom_material` the panel's two properties do nothing (and are hidden in the inspector): the
game's material decides, for example with `no_depth_test` and `render_priority` on a
`StandardMaterial3D` (which also has to be transparent to draw after the opaque geometry).

```gdscript
pause_panel.always_on_top = true          # render_priority 0
right_pointer.laser_on_top = true         # laser_render_priority 1, drawn over the panel
```

**Comfort.** Drawn over a wall that is closer than the panel, the stereo depth of the two
disagrees (the eyes converge on the panel, the occlusion says the wall is in front), and that is
uncomfortable to look at for long. Use it for short-lived menus (pause, confirmations), and when
something is in front, place the panel closer than that geometry (for example, nearer the head)
rather than leaving it behind. Other transparent materials with a higher priority (particles,
glass) can still draw over the panel.

The panel's shader is still generated in code (upstream's shader baker TODO stays), but panels
with the same settings share it (P46): turning `always_on_top` on compiles a new variant the first
time any panel uses it, so turn it on before showing the menu, or keep it on, to avoid the hitch
when it opens. The pointer's variants are fixed files.

Tested in `tests/test_ui_on_top` (OK/FAIL): defaults unchanged, every combination of
`transparent_bg`, `unshaded` and `linear_filtering`, the custom material untouched, the pointer's
shaders and priorities (above the panel's) and back. Run with a window (without `--headless`) it
also renders a panel behind a wall and checks that the centre of the screen is the panel's colour
only with the option on: it passed with Godot 4.8 in the Mobile and Forward+ renderers on the PC
(2026-12-12). The laser over the panel is checked through its materials, not on screen.
`tests/test_showroom` checks the `AlwaysOnTop` station's wiring.
**Pending validation on the Quest 3** (and with the desktop simulator by hand).

### Rendering on demand and the shared shader (fork issue #88)

A 2D panel costs one extra render pass of its viewport every time that viewport renders. Upstream's
`GXDKFrameLimitedSubViewport` renders at `target_fps` whether or not anything changed, and a plain
`SubViewport` renders every frame while its panel is in view. Patch P46 adds, off by default
(KIT-52):

| API | Default | Note |
|---|---|---|
| `GXDKFrameLimitedSubViewport.update_on_change` | false | Renders only when its content changes, at most `target_fps` times a second (−1: at most once a frame; 0: never). An idle panel renders nothing and its viewport stops processing. In the editor it renders as if off. |
| `GXDKFrameLimitedSubViewport.request_update()` | | Renders once now, or as soon as `target_fps` allows. Does nothing while `update_on_change` is off. |

What counts as a change: a `CanvasItem` inside the viewport that redraws (`draw`: text, theme,
hover, press, focus, a custom `_draw()` that calls `queue_redraw()`), moves, resizes, turns or
scales (`item_rect_changed`, a `Tween` or `AnimationPlayer` on those included), shows or hides,
enters or leaves; the viewport resized; and a pointer press or release on its `GXDKUI2Din3D`
(the panel's area calls `request_update()`). The first change after a quiet moment renders in the
same frame; later ones wait for the `target_fps` limit, and the last one is always rendered.

**What it does not see**, so the panel keeps showing the old picture: `modulate` and
`self_modulate` (a fade), a `Node2D` that moves (its position has no signal), a shader that uses
`TIME` or whose parameters change, and the frames of an `AnimatedTexture`, a `VideoStreamPlayer`
or another viewport's texture. For such content call `request_update()` after the change, or leave
`update_on_change` off (continuous, as before). That is why it is off by default: an existing
scene keeps working as it did.

```gdscript
@onready var viewport := $MenuViewport as GXDKFrameLimitedSubViewport

func _ready() -> void:
	viewport.update_on_change = true   # target_fps stays the limit (30)

func mark_wrong(label: Label) -> void:
	label.modulate = Color.RED         # a modulate is not seen by itself
	viewport.request_update()

func fade_in(panel: Control) -> void:
	viewport.update_on_change = false  # continuous while the fade runs
	var tween := create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.3)
	tween.tween_callback(func(): viewport.update_on_change = true)   # renders the last frame
```

The kit's own panels render on change: `GXDKVirtualKeyboard3D` (its viewport is now a
`GXDKFrameLimitedSubViewport` with `update_on_change` and `target_fps = -1`, so a key renders in
the frame it changes, as before, and nothing while idle) and the inventory view (at most 20 fps).
A game that animates the keyboard's look with `modulate` turns it off:
`(keyboard.get_panel().display_viewport as GXDKFrameLimitedSubViewport).update_on_change = false`.

The panel side (`GXDKUI2Din3D`), also P46:

- **One `Shader` per variant.** The shader code is still generated from `unshaded`,
  `linear_filtering`, `always_on_top` and the viewport's `transparent_bg`, but a static cache keyed
  by that code gives every panel with the same settings the same `Shader` (each panel keeps its own
  `ShaderMaterial`, with its texture, UVs and `render_priority`). Ten identical panels compiled ten
  shaders, now one; a new variant still compiles the first time.
- **The viewport's size** is followed through its `size_changed` signal instead of being compared
  every frame. `transparent_bg` has no signal, so the panel still checks it each frame; with a
  `custom_material` or without a viewport it does not process at all.

Tested in `tests/test_ui_on_demand` (OK/FAIL): an idle panel at 30 fps renders 30 times a second
continuous and 0 times on change; a text change, a hover and a press forwarded through the panel's
area, a press that changes nothing visible (the area's request), a tween, a resize, a child added,
removed or hidden and `request_update()` each render, never above `target_fps` (10 fps: 8-11 in a
second of changes; −1: one a frame; 0: none); identical panels share one shader, `always_on_top`,
`transparent_bg` and nearest filtering get their own; the size arrives with the signal; the
keyboard renders nothing while idle and renders a key hovered, pressed and released.
**Pending validation on the Quest 3:** that the keyboard and the inventory view look and react as
before (no stale frame after a press or a hover), and the saving in frame time.

## Virtual keyboard and number pad (fork issue #23)

Typing into a `LineEdit` or a `TextEdit` without a physical keyboard. Two classes in
`components/ui/keyboard/`:

- **`GXDKVirtualKeyboard`** (`PanelContainer`): the keys, as `Button`s, so they work with the
  pointer and with the fingertip. Put it in the `SubViewport` of a `GXDKUI2Din3D` (the game's own
  panel, next to its form, or its own panel). The keys never take the focus (`FOCUS_NONE`), so the
  text field keeps it.
- **`GXDKVirtualKeyboard3D`** (`Node3D`): drop it in the scene and it builds its `SubViewport`, the
  `GXDKVirtualKeyboard` and the `GXDKUI2Din3D` panel (also in the editor, as internal children). It
  opens when a text field gains the focus, closes on Enter or Cancel, and stays where it is placed
  or floats in front of the player.

### `GXDKVirtualKeyboard`

| Property | Default | Note |
|---|---|---|
| `mode` | `FULL` | `FULL` or `NUMBER_PAD` (compact, for codes). |
| `full_rows` | 6 rows | Digits and backspace, `q`…`p`, `a`…`ñ`, shift `z`…`-`, `á é í ó ú ü ç ¿ ? ¡ ! @`, and cancel, space and enter. |
| `number_rows` | 5 rows | `1 2 3`, `4 5 6`, `7 8 9`, cancel `0` backspace, enter. |
| `auto_target` | true | Types into the last `LineEdit` or `TextEdit` that gained the focus in any viewport of the tree; another control taking the focus in that field's viewport clears it. |
| `target` | null | The field the keys type into (`set_target()`). |
| `enter_submits_text_edit` | false | Enter inserts a new line in a `TextEdit`; true submits it instead. |
| `restore_on_cancel` | true | Cancel puts back the text the field had when it became the target (or at the last submit). |
| `key_height` / `font_size` | 56 / 26 px | |
| `shift_text`, `backspace_text`, `enter_text`, `cancel_text`, `space_text` | `"Shift"`, `"Del"`, `"Enter"`, `"Cancel"`, `""` | Labels of the special keys. |

A layout is a list of rows; each row is a string of keys separated by spaces. Special keys go
between braces (constants `SHIFT`, `BACKSPACE`, `ENTER`, `CANCEL`, `SPACE`): `{shift}`,
`{backspace}`, `{enter}`, `{cancel}`, `{space}`. Any other key types its text. Shift is one-shot: it
capitalises the next key (`ñ` → `Ñ`, `á` → `Á`) and turns off; the keys show the capitals meanwhile.
Enter on a `LineEdit` also emits its own `text_submitted`. A field that is not `editable` is not
typed into.

Signals: `text_submitted(text)`, `cancelled`, `key_pressed(key)`, `target_changed(field)`. API:
`press_key(key)` (as if its button were pressed), `get_key_button(key)`, `get_keys()`,
`is_shift_on()`, `set_target(field)`.

### `GXDKVirtualKeyboard3D`

| Property | Default | Note |
|---|---|---|
| `mode` | `FULL` | Passed to the keyboard; the panel changes its size. |
| `full_viewport_size` / `number_viewport_size` | 1000×400 / 330×400 px | Size of the viewport for each layout. |
| `metres_per_pixel` | 0.0006 | The full keyboard is 60×24 cm, the number pad 20×24 cm. |
| `open_on_start` | true | Closed at the start when false. |
| `open_on_focus` | true | Opens when the keyboard gets a target. |
| `close_on_submit` / `close_on_cancel` | true / true | |
| `follow_player` | false | Floats in front of `follow_target` and faces it. |
| `follow_target` | null | Null: the current camera (the player's head). |
| `follow_distance` / `follow_drop` | 0.45 m / 0.3 m | In front (horizontally) and below the followed node, along the player's up: the XR origin's, which turns with gravity (P27), or world up without an origin. |
| `follow_speed` | 6.0 | How fast it catches up; 0 at once. |
| `place_on_open` | false | A keyboard that does not follow is placed in front of the player once each time it opens. |

API: `open(field = null)`, `close()`, `is_open()`, `get_keyboard()`, `get_panel()`. Signals
`opened` and `closed`. Closed, it is hidden and its panel is out of the physics
(`process_mode = DISABLED`), so no ray or fingertip hits it.

A keypad by a door: a `GXDKVirtualKeyboard3D` with `mode = NUMBER_PAD`, `close_on_submit = false`,
and `get_keyboard().text_submitted` connected to the game's check. Tested without a headset in
`tests/test_virtual_keyboard`. **Pending validation in VR:** key size and spacing for the
fingertip, readability, and the follow distance on the Quest.

## Fingertip touch (fork issue #20)

### `GXDKFingertipTouch` (`GXDKPointer`)

The index fingertip touches 2D UI in 3D and presses `GXDKPressButton`s. As a child of a
`GXDKCollisionHand` it goes to its `LeftIndexTip`/`RightIndexTip` bone, so it follows the hand with
controllers and with hand tracking; as a child of an `XRController3D`, place it at the controller's
tip with `position_offset`. It does not cast a ray or draw a laser.

- **With an avatar** (`GXDKPlayerAvatar` of `body/` in `IK_ARMS` or `FULL_BODY`, found under the
  hand's `XROrigin3D` when the tip enters the tree), it follows the **avatar's index tip**, the
  finger the player sees, instead of the GXDK bone: they can be about 5 cm apart. It reads
  `GXDKPlayerAvatar.get_fingertip()` in the avatar skeleton's `skeleton_updated`, after the IK, and
  changes skeleton by itself when the avatar's mode changes. In `GXDK_HANDS` it uses the GXDK bone.
  `get_followed_avatar()` says which avatar it follows (null if none). The avatar's finger
  capsules (`avatar_shapes`) are thicker than the GXDK hand's tip (1–1.2 cm of radius on the
  mannequin), so a `GXDKPressButton`'s stop pad holds the visible tip back before it goes down
  enough: with an avatar, raise `stop_margin` to about 0.016 m (the test bench does).
- **`position_offset`** (shown in the inspector, zero by default) moves the touch point from the
  tip, in the tip bone's space: the GXDK bone, or the avatar's last index phalanx (axes of the
  model). Before #51 it was forced to zero under a `GXDKCollisionHand`.

| Property | Default | Note |
|---|---|---|
| `hover_distance` | 0.03 m | In front of a panel within this distance, the panel gets the focus (moves are mouse motion). |
| `press_distance` | 0.005 m | Closer than this (or behind the surface) it presses. |
| `release_distance` | 0.012 m | Further than this, the press is released. |
| `max_depth` | 0.05 m | How far behind the panel it still counts as touching. |
| `collision_mask` | layer 1 + `UI_POINTER` | The panels' area must be on one of these layers. |

It sends the same events as `GXDKPointer` to the panel's area (`_xr_pointer_input`), so a
`GXDKUI2Din3D` needs nothing else. API: `get_touching()`, `is_touch_pressed()`,
`get_followed_avatar()`, static `get_fingertips()`.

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

**Idle cost (fork issue #87, KIT-51):** each physics frame the button visits the tips where they
are listed (no Array or Dictionary per tick; the group is read only when it has nodes), and it
writes the cap's `transform` only when it changes: a button at rest, enabled or not, writes
nothing. A cap moved by something else while the button is at rest is still put back.
`tests/test_idle_work` counts the cap's transform writes at rest, while pushed and after.

## `GXDKWristPanel` (`GXDKHandAttachment`)

`components/ui/gxdk_wrist_panel.gd` (fork issue
[#25](https://github.com/lone101/godot-xr-development-kit-advance/issues/25), 2026-12-01). A panel
on the wrist that shows when the palm faces the head, like looking at a watch. It goes **under a
`GXDKCollisionHand`** (it is a `GXDKHandAttachment`: `bone_name`, `position_offset` and
`rotation_offset` put it on the wrist or the palm), and **its children are the panel**: a
`GXDKUI2Din3D`, `GXDKPressButton`s or any 3D node, used with the other hand's pointer or fingertip.

```
LeftCollisionHand (GXDKCollisionHand)
└── WristPanel (GXDKWristPanel, position_offset on the wrist)
    └── Menu (GXDKUI2Din3D)      ← or GXDKPressButtons, meshes...
```

It shows when the palm faces the head within `show_angle`, the head looks at the hand within
`look_angle` and the hand is closer than `max_distance`, all for `show_delay`; it hides when that
stops for `hide_delay` (with `hide_angle` larger than `show_angle`, so it does not flicker at the
edge). It grows from nothing and shrinks back over `fade_time` (the children's `scale`). While
hidden, its children are invisible and `PROCESS_MODE_DISABLED`: their bodies and areas leave the
physics world, so the other hand's pointer or fingertip cannot press them by accident. It reads
the hand's pose, so it works the same with controllers and hand tracking.

| Property | Default | Use |
|---|---|---|
| `enabled` | true | Off, the panel stays hidden. |
| `always_show` | false | Shows it whatever the hand does (a tutorial, a test). |
| `palm_normal` | zero | Palm direction in the hand's space; zero: +X on the left hand, −X on the right one. |
| Show and hide › `show_angle` / `hide_angle` | 40° / 60° | Palm against the direction to the head. |
| `look_angle` | 60° | Where the head looks against the hand; 0 does not check it. |
| `max_distance` | 0.8 m | Hand to head. |
| `show_delay` / `hide_delay` | 0.25 s / 0.15 s | A quick flick of the wrist does not show it. |
| `fade_time` | 0.15 s | Growing and shrinking. |
| `hide_while_holding` | true | Hidden while this hand's `GXDKPickup` holds something. |

Signals `panel_shown` (when it starts to show) and `panel_hidden` (when it has hidden). Methods
`is_shown()`, `get_amount()` (0 to 1) and `is_palm_facing_head()` (now, without the delays). It
hides its children at `_ready()` and on every show and hide: add the panel's children in the scene
(or while it is shown); one added from code while it is hidden stays visible until the next change.

Tested with `tests/test_wrist_panel` (2026-12-01, without a headset, with the simulator): one panel
per hand with a small body; at rest both are hidden and out of the physics world; turning each palm
towards the head shows only that hand's panel after the delay (complete, visible and in the world),
a 0.1 s flick or the back of the hand does not, and turning it away hides it; `enabled` and
`always_show` work. **Pending on the headset:** the angles and delays with real wrists, with
controllers and with hand tracking (whether the palm axis of the tracked hand is the same), and
how the panel reads at that distance.

## `GXDKHoldButton` (`Node3D`)

A button that emits `pressed` after holding `activate_action` (`"trigger"`) for `hold_time`
(2 s). `enabled`, `color`, `size`. The loading screen uses it to continue.
