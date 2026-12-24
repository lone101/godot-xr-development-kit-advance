---
name: gxdk-inventory
description: "Give the player an inventory on the body in a game with GXDK Advance — sections (GXDKInventory, GXDKInventorySection, GXDKItemDefinition), slots on the hips, back, chest or shoulders that follow the full-body avatar or a torso estimated from the head (GXDKBodySlot, GXDKBodyInventory), the gesture of gripping at a slot and pulling the item out (GXDKInventoryHand with GXDKHandFocus), the view to choose a tile with the other hand, the fingertip or the laser (GXDKInventoryView, or the 3D view GXDKInventoryView3D with the items in miniature) and its look (GXDKInventoryViewStyle: the background of the panel, tabs, counters and tiles), full sections, items placed in a GXDKSnapZone or that cannot be dropped (keep_until_placed), cues, saving with to_dict/from_dict and testing it with the desktop simulator's B key. Use it when adding or changing an inventory, holsters or a backpack, items kept on the body, or when an item is not stored, does not come out, the view does not open or reads badly."
---

# Body inventory with GXDK Advance

Paths from the game's root: the kit is in `addons/gxdk_advance/` (below, `<kit>`).
Read `<kit>/DOC/features/inventory.md`; for the pieces it reuses, `hand-zone.md`,
`hand-focus.md`, `cues.md` and `grab-and-snap.md` in the same folder.

## Setting it up

1. **The body:** instance `<kit>/components/inventory/gxdk_body_inventory.tscn` as a child of the
   player's `XROrigin3D` (make the player instance's children editable). It brings a
   `GXDKInventory`, three `GXDKBodySlot`s (left hip, right hip, back) with their `GXDKCues`, and
   the view. Or build your own `GXDKBodyInventory` with those children and set its `inventory`
   and `view`.
2. **The hands:** a `GXDKInventoryHand` child of each `GXDKCollisionHand`, next to its
   `GXDKPickup`, and a `GXDKHandFocus` on each hand. A hand focus saved with its own `order` must
   include `CUSTOM`.
3. **The sections** (`GXDKInventory.sections`): one `GXDKInventorySection` each, with `id`,
   `display_name`, `icon`, `capacity` (tiles) and what it accepts: `accept_tags` (the
   definition's `tags`) or `accept_groups` (groups of the body or of its scene's root); both empty
   accepts anything. `keep_until_placed` for items that cannot be dropped.
4. **The slots:** `anchor` (`HIP_LEFT`, `HIP_RIGHT`, `BACK`, `CHEST`, `SHOULDER_LEFT`,
   `SHOULDER_RIGHT`, `BONE` with `bone_name`, `FREE`), the ids in `sections` (tried in order when
   storing), `offset` to adjust it, `radius` (0.1 m) and `pull_distance` (0.15 m).
5. **Each item:** a scene whose root is a grabbable `RigidBody3D` on `GXDKPhysicsLayers.PICKABLE`
   (with a `GXDKGrabPoint` for how the hand holds it) and a `GXDKInventoryItem` child whose
   **`item_id`** is the definition's id; and a `GXDKItemDefinition` `.tres` (`id`,
   `display_name`, `icon`, **`scene_path`**, `stackable`/`max_stack`, `tags`, `default_section`).
   Use `scene_path`, not `scene`: `scene` loads every item's models and textures with the player.
   Put every definition in the inventory's **`item_library`**. Never make the scene's `GXDKInventoryItem.item`
   point at the definition that points at that scene: Godot cannot load them.
6. Game state that a body must keep (ammo, charge): `_xr_inventory_save() -> Dictionary` and
   `_xr_inventory_load(state)` on the body. Such an item never stacks.

## How it behaves

- Hand in a slot with items: soft pulse, the hand's pointer turns off. Grip and pull out:
  one tile gives its item to the hand; more open the view. In the view the **other** hand grips a
  tile, or the fingertip or the laser presses it (the item goes to the hand that opened it).
  Letting go without choosing closes it.
- Let go of an item with the hand in a slot: stored in the first of its sections with room. Full
  or not accepted: `item_rejected` (reason `GXDKInventory.Reject`), the `item_rejected` cue, the
  view flashes, the body stays in the world.
- A grabbable of the world within reach wins over the slot.
- An item taken out and captured by a `GXDKSnapZone`: `item_placed(item, body, zone)`, the game
  decides what it means. Let go elsewhere: `item_returned` (a `keep_until_placed` section) or
  `item_dropped`.

## The game's code

```gdscript
@onready var body_inventory := GXDKBodyInventory.get_for($Player/XROrigin3D)
@onready var inventory := body_inventory.get_inventory()

func _ready() -> void:
	inventory.add(preload("res://items/key.tres"))
	inventory.item_placed.connect(func(item, _body, zone) -> void:
		if zone == $Door/Lock:
			$Door.open())
	inventory.from_dict(SaveGame.data.get("inventory", {}))

func _save() -> void:
	SaveGame.data["inventory"] = inventory.to_dict()
```

Also `remove`, `count`, `has`, `is_full`, `get_entries`, `move`, `take_out`, `store`, and the
signals `item_added`, `item_removed`, `section_full`, `item_taken`, `item_stored` and `changed`.
Save before changing stage: the bodies taken out are not in `to_dict()`.

## Look and feel

- **Haptics and sound:** the slot's `GXDKCues.custom_cues` by name: `hand_entered` (and
  `hand_held`, `hand_exited`, silent in the ready scene), and `GXDKBodyInventory.CUE_ITEM_TAKEN`,
  `CUE_ITEM_STORED`, `CUE_ITEM_REJECTED`, `CUE_VIEW_OPENED`, `CUE_VIEW_CLOSED`; a `sound` on each
  `GXDKCue`.
- **The view's look:** duplicate `<kit>/components/inventory/gxdk_inventory_view_style_default.tres`
  and set it on the view's `style`. Each part has its own `StyleBox` (`StyleBoxFlat`,
  `StyleBoxTexture` for an image, `StyleBoxEmpty`): `panel`, `header`, `grid`, `counter`,
  `count_badge`, the tabs (`tab_normal`, `tab_hover`, `tab_selected`, `tab_full`, `tab_rejected`)
  and the tiles (`tile_normal`, `tile_hover`, `tile_pressed`, `tile_empty`, `tile_rejected`); plus
  `font`, sizes, colours, `columns` and `tile_size`. Keep `font_size` at 22 px or more. The panel
  is opaque: a transparent background shows black.
- **The 3D view instead of the panel:** instance `<kit>/components/inventory/gxdk_inventory_view_3d.tscn`
  under the body inventory and set it on `GXDKBodyInventory.view` (it can change at run time; an
  open view closes first). Tiles in rings around the hand (`layout = RINGS`) or in rows (`ROWS`),
  each section's name with "n / max"; the item in miniature from `GXDKItemDefinition.miniature_mesh`
  or, if empty, the meshes of its scene (give heavy items a low-poly `miniature_mesh`). Sizes
  (`tile_size`, `ring_radius`, `columns`, `max_tiles`) and colours are on the view; the font sizes
  are the style's. One draw call for all the tiles, plus each miniature's meshes and one per text;
  no transparency. The other hand, the fingertip, the laser and the `B` key work as with the panel
  (`inventory.md`, "The 3D view").
- **Where it opens:** the view's `anchor` (`HAND` above the hand, or `CHEST`), `hand_offset`,
  `chest_offset`. It keeps the player's up, also on a wall or rolled in zero g (P50).
- **The torso without a full body:** `GXDKBodyInventory.eye_height` (0: the calibrated one),
  `torso_dead_zone` (30°) and `torso_recenter_speed` (45°/s).

## Testing it without a headset

With the desktop simulator (skill `gxdk-no-headset`): **`B`** sends the active hand to the next
body slot, **`G`** locks the grip, `B` again pulls it to the next slot and the item comes out; `G`
again lets go. From a test: `GXDKDesktopSimulator.next_body_slot(hand)`. The kit's own test is
`<kit>/tests/test_inventory.gd` (and `test_inventory_view_3d.gd` for the 3D view), and the
showroom has an `Inventory` station with a button that switches between the two views. The positions of the
slots, the pull and the view's readability are only checked on the headset.

## When something fails

| Symptom | Look at |
|---|---|
| Letting go at the hip does not store | The body has no enabled `GXDKInventoryItem`, its `item_id` is not in `item_library`, or no section of that slot accepts it (`item_rejected` says why). |
| Gripping at the slot grabs something else | A grabbable of the world is within the pickup's reach: the world wins by design. |
| Nothing happens at the slot | The slot's sections are empty (only storing works then), or the hand has no `GXDKInventoryHand`, or the hand focus has a saved `order` without `CUSTOM`. |
| The item falls when it comes out | The grip was let go before the pickup took it (it goes back to the inventory), or the item's scene root is not a `RigidBody3D`. |
| The view does not open | `GXDKBodyInventory.view` is empty: a slot with several tiles then gives its first item. |
| The slots are in the wrong place | Without a full body they follow the estimated torso: set `eye_height` or calibrate; adjust each slot's `offset`. With a full body, the bone roles of the model (`GXDKBoneProfile`). |
