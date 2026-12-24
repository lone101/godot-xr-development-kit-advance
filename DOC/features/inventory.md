# Body inventory

> **When to read:** the player keeps items on the body (a hip, the back, the chest, a shoulder) and
> takes them out with the hand; an inventory split into sections, full sections, items that must be
> placed somewhere and cannot be dropped, saving the contents.
> **Sources:** `components/inventory/`, `tests/test_inventory.gd`, `tests/test_inventory_view_3d.gd`,
> `tests/test_rolled_player.gd`, `tests/test_desktop_simulator.gd` (key `B`), the showroom's
> `Inventory` station; fork issue
> [#63](https://github.com/lone101/godot-xr-development-kit-advance/issues/63) (2026-12-05), the 3D
> view in [#62](https://github.com/lone101/godot-xr-development-kit-advance/issues/62);
> decision [KIT-34](../changes/decisions.md#the-forks-own-decisions-kit-n).

## The pieces

| Piece | Type | What it is |
|---|---|---|
| `GXDKItemDefinition` | `Resource` | A kind of item: `id`, `display_name`, `icon`, `miniature_mesh` (the 3D view's), `scene` or `scene_path` (taken out to the hand; the path loads it only then), `stackable` and `max_stack`, `tags`, `default_section`. |
| `GXDKInventorySection` | `Resource` | A section: `id`, `display_name`, `icon`, `capacity` (tiles), `accept_tags`, `accept_groups`, `keep_until_placed`. |
| `GXDKInventory` | `Node` | The contents and the API. Works on its own (a chest, a shop, a test). |
| `GXDKInventoryItem` | `Node` | Child of a grabbable body: which definition it is (`item`, or `item_id` in the item's own scene). Without it, a body is not stored. |
| `GXDKBodySlot` | `GXDKHandZone` | A spot on the body that keeps some sections. |
| `GXDKBodyInventory` | `Node3D` | Child of the `XROrigin3D`: moves its slots with the body, has the inventory and the view, stores and takes out. |
| `GXDKInventoryHand` | `Node3D` | One per `GXDKCollisionHand`: the gesture, as a game function of `GXDKHandFocus` (`CUSTOM`). |
| `GXDKInventoryView` | `Node3D` | The view in VR: a `GXDKUI2Din3D` panel with the sections' tabs and tiles. |
| `GXDKInventoryView3D` | `GXDKInventoryView` | The alternative view: 3D tiles in rings around the hand or in rows, the items in miniature ([3D view](#the-3d-view-gxdkinventoryview3d)). |
| `GXDKInventoryViewUI`, `GXDKInventoryTab`, `GXDKInventoryTile` | `Control`s | The view's 2D interface, its tabs and its tiles (replaceable scenes). |
| `GXDKInventoryViewStyle` | `Resource` | The look of the view: the background of each part, fonts, sizes. |

Scenes, all editable and nothing created at run time:
`components/inventory/gxdk_body_inventory.tscn` (a ready body inventory: left hip, right hip and
back, one section each, with their `GXDKCues`, and the view),
`gxdk_inventory_view.tscn`, `gxdk_inventory_view_ui.tscn`, `gxdk_inventory_tab.tscn`,
`gxdk_inventory_tile.tscn`, the style `gxdk_inventory_view_style_default.tres` and the 3D view
`gxdk_inventory_view_3d.tscn`.

## Setting it up in a game

1. Instance `gxdk_body_inventory.tscn` as a child of the player's `XROrigin3D` (with
   `gxdk_character_body_3d.tscn` or the avatar prefab, as an editable child). Or build your own:
   a `GXDKBodyInventory` with a `GXDKInventory`, `GXDKBodySlot`s and an instance of
   `gxdk_inventory_view.tscn` as children, and its `inventory` and `view` set.
2. On the `GXDKInventory`: the `sections`, and every definition in `item_library` (needed to
   restore a save and for scenes that use `item_id`).
3. On each `GXDKBodySlot`: its `anchor` and the ids of its `sections` (tried in order when
   storing). A `GXDKCues` child gives the haptics and sounds (below).
4. On each hand: a `GXDKInventoryHand` next to its `GXDKPickup`, and a `GXDKHandFocus` (which
   finds it; with a saved `order`, make sure it has `CUSTOM`).
5. Each item: a scene whose root is a grabbable `RigidBody3D` (layer `PICKABLE`, a
   `GXDKGrabPoint` if the hand must hold it in a given way) with a `GXDKInventoryItem` whose
   `item_id` is the definition's id; and a `GXDKItemDefinition` `.tres` with that scene in
   `scene_path` (loaded when a copy is taken out) or `scene` (loaded with the definition). The
   definition points at the scene and the scene names the definition by id: they cannot point at
   each other (Godot cannot load two resources that load each other). A body placed in a level can
   use `item` directly.

## The gesture

| State (`GXDKInventoryHand.State`) | When | Hand focus |
|---|---|---|
| `IDLE` | Nothing. Also while the pickup holds something or has a grabbable **of the world** within reach: the world wins. | — |
| `HOVER` | The hand in a slot whose sections have items. The slot's `GXDKCues` gives `hand_entered` (a soft pulse in the ready scene). | Ready: the pointer of that hand turns off. |
| `PULL` | Grip in the slot. Let go before `pull_distance` (0.15 m) beyond the slot's edge: back to `IDLE`. | Busy: pickup, teleport and pointer off. |
| (pulled out) | One tile in the slot's sections: its item is taken out to the hand. More: the view opens. | |
| `VIEW` | The view is open and this hand keeps the grip. Letting go without choosing closes it. | Busy. |
| `CHOOSE` | The **other** hand near a tile of the open view (`tile_reach`, 0.05 m from the pickup's detection centre); its grip takes it. | Ready. |
| `RECEIVE` | An item on its way to this hand's pickup (it waits until the hand focus turns the pickup on). Letting go of the grip first stores it back. | — |

A tile **pressed** with the fingertip (`GXDKFingertipTouch`) or the laser (`GXDKPointer`) gives
its item to the hand that opened the view, which still grips. A tab pressed shows its section.

**Storing:** let go of a body with a `GXDKInventoryItem` with the hand in a slot. It goes to the
first of the slot's sections that accepts it and has room (for an item taken out of the
inventory, its own section first). If none: `item_rejected` with the reason, the slot's cue
`item_rejected`, the open view flashes the section, and the body stays in the world.

### Placed, returned or dropped

The inventory follows each body it took out until it is stored again or:

- a `GXDKSnapZone` captures it: `item_placed(item, body, snap_zone)` and the inventory forgets it
  (it is the game's to decide what that means: a key opens a door, a part completes a machine);
- it is let go out of a snap zone and its section is `keep_until_placed`: after `settle_time`
  (0.3 s, to give a snap zone time to capture it) it comes back: `item_returned`, the body is freed;
- otherwise it stays in the world: `item_dropped`, and the inventory forgets it.

## `GXDKInventory` (`Node`)

| Property | Default | Note |
|---|---|---|
| `sections` | `[]` | `Array[GXDKInventorySection]`, in order. |
| `item_library` | `[]` | Definitions found by id ([`find_item`](#gxdkinventory-node)). Items added at run time are found too. |
| `spawn_parent` | empty | Where taken out bodies go. Empty: the `GXDKStageBase` above, else the current scene. |
| `settle_time` | 0.3 s | See above. |

API (an `item` is a `GXDKItemDefinition`; a `section` is its id, empty for "any"):

- `add(item, amount = 1, section = &"", state = {}, body = null) -> int`: how many were added.
  Without a section: `default_section`, then the first that accepts it. Stacks fill first; an item
  with `state` takes its own tile.
- `remove(item, amount = 1, section = &"") -> int`, `move(item, from, to, amount = 1) -> int`,
  `clear()`.
- `count(item, section = &"")`, `has(item, amount = 1)`, `get_used(section)`, `is_full(section)`,
  `can_accept(item, section = &"", amount = 1, body = null, state = {}) -> Reject`.
- `get_entries(section) -> Array[Dictionary]` (`{item, count, state}` per tile),
  `get_all_entries(section_ids = []) -> Array[Dictionary]` (`{section, index, item, count}`).
- `get_section(id)`, `get_section_ids()`, `find_item(id)`.
- `take_out(section, index, pickup = null, where = Transform3D()) -> PhysicsBody3D`: instances one
  copy's scene at `where`, gives it its state and, with a pickup, puts it in that hand.
- `store(body, section = &"") -> bool`: stores a body with a `GXDKInventoryItem` (hands let go,
  a snap zone releases it, the body is freed).
- `get_out_item(body)`: `{item, section}` of a body taken out it still follows (empty if not);
  `is_storing(body)`: true while `store()` lets go of it.
- `to_dict() -> Dictionary` and `from_dict(data)`: `{version, sections: {id: [{item: id, count,
  state}]}}`, plain values (fine for `JSON` or `ConfigFile`). Bodies taken out are not included.
  The game decides where to keep it.

Enum `Reject`: `NONE`, `FULL`, `NOT_ACCEPTED`, `STACK_FULL`, `UNKNOWN_ITEM`, `NOT_ENOUGH`.
Signals: `item_added(item, count, section)`, `item_removed(item, count, section)`,
`section_full(section)`, `item_rejected(item, section, reason)`, `item_taken(item, body,
pickup)`, `item_stored(item, body, section)`, `item_placed(item, body, snap_zone)`,
`item_returned(item, body)`, `item_dropped(item, body)` and `changed()` (after any change).

**State of an item:** a body may keep its own state through the inventory with
`_xr_inventory_save() -> Dictionary` (called when stored) and `_xr_inventory_load(state)` (when
taken out). Such an item never stacks.

## Definitions and sections

`GXDKItemDefinition`: `id`, `display_name`, `icon`, `miniature_mesh` (null: the
[3D view](#the-3d-view-gxdkinventoryview3d) uses the meshes of `scene`), `scene`, `scene_path` (`""`), `stackable`
(false), `max_stack` (1; only with `stackable`), `tags`, `default_section`. `get_scene()` (the
`scene`, or `scene_path` loaded now), `has_scene()` (without loading), `get_stack_size()`,
`get_scene_groups()` (the groups of the scene's root, read without instancing it).

**Memory: `scene_path` instead of `scene`.** A `scene` loads the item's scene, its models and
textures together with the definition, so an inventory whose `item_library` lists many items
loads all of them with the player (a game measured 48 MB of textures it never drew).
`scene_path` (a `uid://` or `res://` path, picked in the inspector) loads the scene only when a
copy is taken out. `scene` wins when both are set: to switch a definition, set `scene_path` and
clear `scene`. Loading happens on the calling thread; to avoid a hitch when taking an item out in
VR, request it earlier with `ResourceLoader.load_threaded_request(scene_path)`. A section that
decides by `accept_groups` reads the groups from the scene, so it loads it the first time its
`tags` do not decide: prefer tags for items that should stay unloaded.

`GXDKInventorySection`: `id`, `display_name`, `icon`, `capacity` (6), `accept_tags`,
`accept_groups` (groups of the body, or of the item's scene root), `keep_until_placed` (false).
Both lists empty: it accepts anything. `accepts(item, body = null)`.

`GXDKInventoryItem`: `item`, `item_id`, `enabled`; `get_definition(inventory)`, static
`get_item_node(body)`.

`GXDKInventoryHand`: `grab_action` (empty: the pickup's), `tile_reach` (0.05 m), `enabled` (the
hand focus switches it); `get_state()`, `get_hand()`, `get_slot()`, `is_gripping()`,
`get_grab_point()`, `receive(section, index, slot)`; statics `get_for(hand)`, `get_all()` and
`hand_to_pickup(pickup, body)` (puts a body in a hand, by its `GXDKGrabPoint` for that hand);
signal `state_changed(state)`.

## Body slots and the torso

`GXDKBodySlot` (`extends GXDKHandZone`, group `gxdk_body_slot`): `anchor`, `bone_name` (for
`BONE`), `offset` (in the torso's space: X right, Y up, -Z forward), `sections`, `pull_distance`
(0.15 m); from the hand zone, `radius` (0.1 m here), `exit_margin`, `hold_time` (0 here) and the
hands it reacts to. `get_body_inventory()`, `get_entries()`, `is_pulled_out(point)`.
Enum `Anchor`: `HIP_LEFT`, `HIP_RIGHT`, `BACK`, `CHEST`, `SHOULDER_LEFT`, `SHOULDER_RIGHT`,
`BONE`, `FREE` (left where it is placed).

`GXDKBodyInventory` moves the slots every physics frame (priority −95, before the slots measure
the hands):

- **Full-body avatar** (`GXDKPlayerAvatar` in `FULL_BODY`, `follow_avatar` on): the slot goes to
  its bone (`upper_leg_l`/`_r` for the hips, `upper_chest` for the back, `chest` for the chest,
  `upper_arm_l`/`_r` for the shoulders, `bone_name` for `BONE`) plus a small offset. The bones are
  read in the skeleton's `skeleton_updated`.
- **Otherwise** (GXDK hands, IK arms, no avatar): a torso estimated from the `XRCamera3D`. It turns
  with the head only beyond `torso_dead_zone` (30°) and recentres at `torso_recenter_speed`
  (45°/s), so a glance does not move the hips. Each anchor is a fraction of the standing eye
  height `H` below the head (hips 0.47 H down and 0.17 m to the side, back 0.2 H down and 0.18 m
  behind, chest 0.22 H down and 0.14 m in front, shoulders 0.12 H down and 0.19 m to the side).
  Measured from the head, they go down with it when crouching or seated. `H` is `eye_height`, or
  the avatar's `player_eye_height`, or the `GXDKPhysicalMovementHandler`'s
  `player_target_eye_height`, or the highest the head has been.

| `GXDKBodyInventory` property | Default | Note |
|---|---|---|
| `inventory` | the `GXDKInventory` child | |
| `view` | null | Without a view, a slot with more than one tile gives its first item. |
| `eye_height` | 0 (automatic) | |
| `follow_avatar` | true | |
| `torso_dead_zone` | 30° | |
| `torso_recenter_speed` | 45°/s | |

API: static `get_for(node)` (the one of that player), `get_inventory()`, `get_slots()`,
`get_slot_of(hand)`, `get_torso_transform()`, `get_eye_height()`, `is_following_avatar()`,
`try_store(body, hand) -> bool`, `take(section, index, hand, slot, give = true)`,
`open_view(slot, hand)`, `close_view(cue = true)`, `get_view_slot()`, `get_view_hand()`,
`play_cue(slot, cue_name, by)`. Signals `view_opened(slot, hand)`, `view_closed()`.

## Cues

A `GXDKCues` child of each slot plays, on the hand involved, the hand zone's named cues
(`hand_entered`, `hand_held`, `hand_exited`) and the inventory's, constants of
`GXDKBodyInventory`: `CUE_ITEM_TAKEN` (`item_taken`), `CUE_ITEM_STORED`, `CUE_ITEM_REJECTED`,
`CUE_VIEW_OPENED`, `CUE_VIEW_CLOSED`. A bare `GXDKCues` vibrates with `custom_amplitude` for all of
them; the ready scene sets `custom_cues`: a soft 0.15 pulse on entering, none for `hand_held` and
`hand_exited`, 0.5 taken, 0.6 stored, 0.9 (0.12 s) rejected, 0.3 opened, 0.15 closed. Add a `sound`
to each `GXDKCue` for audio.

## The view

`gxdk_inventory_view.tscn`: a `GXDKFrameLimitedSubViewport` (640 × 480, no 3D, rendered only
when something in it changes, at most 20 times a second: `update_on_change`, KIT-52) with the
`GXDKInventoryViewUI`, shown by a `GXDKUI2Din3D` 0.32 × 0.24 m with the scene's own opaque,
unshaded material (`shaders/unshaded_texture_no_alpha.gdshader` on a `ViewportTexture`). **One
draw call**, no transparency on the 3D side, nothing created at run time: the tabs and tiles are
instanced from their scenes once and reused. While closed it is hidden, its process is off (also
the viewport's) and its panel leaves the physics, so it costs nothing and the laser does not hit
it. The 2D tiles draw their icons with transparency inside the viewport, which is cheap. An
item `icon` that animates by itself (an `AnimatedTexture`, a `ViewportTexture`) is not seen as a
change: set `view.viewport.update_on_change = false` to render it continuously at 20 fps, as
before fork issue #88.

| `GXDKInventoryView` property | Default | Note |
|---|---|---|
| `anchor` | `HAND` | `HAND`: above the hand that opened it, facing the head, following the hand. `CHEST`: in front of the chest where it opened, staying there (it moves with the player). Both close when the opening hand lets go. |
| `hand_offset` | (0, 0.16, 0) | In the frame of the head's yaw around the player's up. |
| `chest_offset` | (0.38, 0.3) | Distance in front of the head and drop along the player's up. |

The view keeps the **player's up**, the `XROrigin3D`'s, not the world's: on a wall, or with the body rolled around the gaze or upside down in zero g, the panel stays straight for the player (P50, checked in `tests/test_rolled_player`).
| `style` | `gxdk_inventory_view_style_default.tres` | |
| `ui`, `panel`, `viewport` | the scene's | |

API: `open(body, ids, hand)`, `close()`, `is_open()`, `flash_section(id)`,
`get_tile_near(point, reach) -> Dictionary` (`{section, index, tile}`), `get_tile_position(tile)`
(a `Node` since RC14), `get_tiles()` (the tiles with an item, while open).
Signal `chosen(section, index, hand)` (a pressed tile; `hand` null means the opener).

**Readability on Quest 3:** with the default panel, 24 px text is about 12 mm tall on a panel
held about 45 cm away; keep `font_size` at 22 px or more. A tile is 96 px (48 mm) at most, and
shrinks so the section's capacity fits; with more than about 16 tiles per section, give the view a
bigger viewport or panel.

### Customising the look

`GXDKInventoryViewStyle` gives a `StyleBox` to **each part of the panel**: `StyleBoxFlat`
(colour, border, rounded corners), `StyleBoxTexture` (an image, nine-patch) or `StyleBoxEmpty`.
Null leaves the theme's default.

| Part | Properties |
|---|---|
| The whole panel | `panel` |
| The bar of tabs | `header` |
| The area of tiles | `grid` |
| Each tab | `tab_normal`, `tab_hover`, `tab_selected`, `tab_full` (full section), `tab_rejected` (flash) |
| The "n / max" counter | `counter` (background), `counter_color`, `full_color` |
| Each tile | `tile_normal`, `tile_hover` (also the tile the other hand would take), `tile_pressed`, `tile_empty`, `tile_rejected` |
| The number of a stack | `count_badge` (background), `count_color`, `count_font_size` |
| Text | `font`, `font_size`, `font_color` |
| Layout | `columns` (4), `tile_size` (96 × 96), `tile_gap` (8), `tab_icon_size` (32), `reject_flash_time` (0.6 s) |

Duplicate `gxdk_inventory_view_style_default.tres`, change it and set it on the view's `style`.
For a different layout, copy `gxdk_inventory_tab.tscn` or `gxdk_inventory_tile.tscn` keeping the
node names their scripts read (`Row/Icon`, `Row/Title`, `Row/Counter/Count`; `Icon`,
`Badge/Count`) and set them on the UI's `tab_scene` / `tile_scene`. Or use the 3D view below.

### The 3D view (`GXDKInventoryView3D`)

`gxdk_inventory_view_3d.tscn` (fork issue #62): instead of a panel, **3D tiles** with the items in
miniature, all the slot's sections at once. Set it on `GXDKBodyInventory.view` (an instance of the
scene, under the body inventory) instead of the 2D one; the 2D view stays the default. `view` can
also change at run time (an open view closes first): the showroom's `Inventory` station has a
button that switches between the two.

It has the same interface as `GXDKInventoryView` (it extends it): `anchor`, `hand_offset`,
`chest_offset`, `style` and the API above, so `GXDKBodyInventory` and `GXDKInventoryHand` work with
either. `get_tile_near()` gives a `GXDKInventoryView3D.Tile` (a `Node3D` at the centre of the
tile's face, with `section`, `index`, `item` and `count`), which `get_tile_position()` takes;
`get_tiles()` lists the tiles with an item.

- **Layout** (`layout`): `RINGS` (default), each section a ring around the view's centre
  (`ring_radius` 0.1 m for the first, at least `ring_spacing` 0.07 m between rings; a ring grows
  if its tiles do not fit), its name above it; `ROWS`, each section a row (`columns` 6 per row)
  with its name on the left. Each name carries the "n / max" counter and turns the style's
  `full_color` when the section is full.
- **Tiles**: `tile_size` 0.05 m, `tile_gap` 0.012 m, `tile_depth` 0.01 m, at most `max_tiles` 12
  per section, the free ones shown with `show_empty`. The miniature fills `miniature_fill` (0.75)
  of the tile and turns at `hover_spin` (90°/s) while a hand is on it. A stack shows its number on
  a badge.
- **Colours** (`tile_color`, `empty_color`, `hover_color`, `full_tile_color`, `rejected_color`
  for `flash_section()`, `plate_color` for the badges and the plates behind the names) and
  `label_pixel_size` (0.0006 m; the font sizes are the style's `font_size` and
  `count_font_size`).
- `hand_offset` (0, 0.04, 0.1): the tiles' plane 10 cm towards the head from the opening hand, so
  that hand's own fingertip does not press them.

**Choosing.** The other hand grips in front of a tile, as in the 2D view. The fingertip
(`GXDKFingertipTouch`) and the laser (`GXDKPointer`) press a tile on a flat `Area3D` in front of
the tiles' faces (`gxdk_inventory_view_3d_area.gd`, which looks like a panel to them): pressed and
released on the same tile, its item goes to the hand that opened the view.

**The miniature.** `GXDKItemDefinition.miniature_mesh` if set (a low-poly mesh made for it), else
the `MeshInstance3D`s of the item's scene with their materials, read once per definition (the
scene is instanced once and freed; with `scene_path` this loads the scene). Give heavy items a
`miniature_mesh`.

**For the Quest.** Nothing is created at run time but nodes: the tiles, the badges and the plates
are instances of one `MultiMesh` of the scene with an unshaded, opaque material that takes each
one's colour (**one draw call** for all of them); each miniature costs its meshes' draw calls,
with the item's own materials; the names and counters are `Label3D`s with an alpha cut (no
blending, one draw call each). Closed, the view is hidden, its processing is off and its area
leaves the physics. A slot with three sections of six single-mesh items costs about 1 (tiles) +
18 (miniatures) + 3 (names) draw calls, plus one per stack counter.

## Without a headset

With the [desktop simulator](desktop-simulator.md), **`B`** sends the active hand to the next body
slot (in tree order, then back to rest); with `G` (locked grip) the whole gesture works from the
keyboard: `B` to a slot, `G`, `B` again to the next slot pulls the item out. It works the same with the 3D view.

## Performance on the Quest

- No `_process` with the view closed. The slots measure the hands in `_physics_process` like any
  `GXDKHandZone` (distances, no physics queries); the torso is worked out once per frame for all of
  them; each `GXDKInventoryHand` reads one input and, near the view, a few distances.
- The inventory's `_physics_process` only runs while it follows bodies taken out.
- No meshes or materials created at run time: bodies taken out are instanced from their scenes,
  the view's material is a sub-resource of its scene, the styles are resources.

## Tested without a headset

`tests/test_inventory` (2026-12-05, Godot 4.7.2, headless), with the GXDK hands moved by fake
controllers and a `GXDKHandFocus` on each: adding, stacking (5 + 2), a full section
(`section_full`) and the rejections (`FULL`, `NOT_ACCEPTED`), `count`, `has` and `move`; a slot
with one item (`HOVER` with the `CUSTOM` focus, `PULL` with the pickup off, the item in the hand,
stored again when let go in the slot, with the cues); a full slot rejecting a body (signal, cue,
the body in the world); the view (opens, closes when let go, the other hand takes a tile, a pressed
tile goes to the opener); a key placed in a `GXDKSnapZone`, another returned, a bolt dropped; a
grabbable of the world within reach winning over the slot; `to_dict()` → `from_dict()` through
JSON; the estimated torso (hips below and to the side, still with a 20° turn, following a 90° one);
and the slots following the full-body avatar's bones. `tests/test_desktop_simulator`: `B` and `G`
take an item out, also with the 3D view. `tests/test_showroom`: the `Inventory` station and its
view button. The view's look was checked in a screenshot on the PC.

`tests/test_inventory_view_3d` (2026-12-24, Godot 4.8, headless): the 3D view opens with the
slot's two sections (5 tiles: a stack of 5 and one of 2, a free one, two keys), no tile over
another, facing the head, with the counters, the item's mesh and material in each miniature, the
colours, a full section's name in `full_color`, the instances of the `MultiMesh` and its opaque
material; it closes when the hand lets go (area off); the other hand's grip, the fingertip and the
laser take a tile; `flash_section()`; the `ROWS` layout.

**Pending validation in VR:** the default positions of the hips and the back on real bodies (and
whether reaching over the shoulder for the back feels natural), the pull distance, the haptic
amplitudes, where the view opens and its readability, choosing a tile with the other hand, and the
estimated torso with the head turning and the player crouching or sitting; for the 3D view,
its size and distance, how readable the names and counters are, the rings with the hand moving,
and the draw calls with real item models.
