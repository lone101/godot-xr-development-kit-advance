#-------------------------------------------------------------------------------
# test_inventory_view_3d.gd
#-------------------------------------------------------------------------------
# MIT License
#
# Copyright (c) 2026-present Bastiaan Olij, Malcolm A Nixon and contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#-------------------------------------------------------------------------------

extends Node3D

## Headless test of the 3D inventory view (fork issue #62), [GXDKInventoryView3D], with the GXDK
## hands moved by fake controllers, chosen at run time on a [GXDKBodyInventory] whose scene brings
## the 2D view:[br]
## 1. Pulling from a slot with several items opens the 3D view (not the 2D one): every section of
## the slot at once, the free tiles included, no two tiles overlapping, the tiles facing the head,
## the full section's name in the style's full colour and its tiles in [member
## GXDKInventoryView3D.full_tile_color], the stack counters ("5", "2"), and each miniature made of
## the item's own mesh and material (nothing created at run time: one [MultiMesh] of the scene for
## the tiles, opaque labels with an alpha cut). Letting go closes it, hides it and turns its area
## off.[br]
## 2. The other hand grips in front of a tile and gets its item.[br]
## 3. The fingertip ([GXDKFingertipTouch]) of the other hand pushes a tile in and back out: the
## item goes to the opener.[br]
## 4. The laser: a ray from the head hits the area on a tile's face, and pressed and released
## events there (as [GXDKPointer] sends them) give the tile's item to the opener.[br]
## 5. [method GXDKInventoryView3D.flash_section] (an item rejected by a full section) lights its
## tiles and goes back after the style's flash time.[br]
## 6. The ROWS layout: same tiles, no overlap.
## Usage: [code]res://tests/test_inventory_view_3d.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const INVENTORY_SCENE := "res://addons/gxdk_advance/components/inventory/gxdk_body_inventory.tscn"
const VIEW_3D_SCENE := "res://addons/gxdk_advance/components/inventory/gxdk_inventory_view_3d.tscn"
const HEAD := Vector3(0.0, 1.6, 0.0)
const AWAY := [Vector3(-0.25, 1.15, -0.4), Vector3(0.25, 1.15, -0.4)]

var _trackers: Array[XRControllerTracker] = []
var _origin: XROrigin3D
var _camera: XRCamera3D
var _hands: Array[GXDKCollisionHand] = []
var _pickups: Array[GXDKPickup] = []
var _inv_hands: Array[GXDKInventoryHand] = []
var _tip: GXDKFingertipTouch
var _body: GXDKBodyInventory
var _inv: GXDKInventory
var _view: GXDKInventoryView3D
var _back: GXDKBodySlot
var _failures: Array[String] = []
# Per hand: [pose, grip].
var _input := [[Transform3D(Basis(), AWAY[0]), 0.0], [Transform3D(Basis(), AWAY[1]), 0.0]]
var _bolt: GXDKItemDefinition
var _key: GXDKItemDefinition


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(8, 0.1, 8), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	_origin = player.get_node("XROrigin3D")
	_camera = _origin.get_node("XRCamera3D")
	for side in 2:
		var hand: GXDKCollisionHand = _origin.get_node(
			"LeftCollisionHand" if side == 0 else "RightCollisionHand")
		var pickup := GXDKPickup.new()
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		hand.add_child(pickup)
		hand.add_child(GXDKHandFocus.new())
		var inv_hand := GXDKInventoryHand.new()
		hand.add_child(inv_hand)
		_hands.push_back(hand)
		_pickups.push_back(pickup)
		_inv_hands.push_back(inv_hand)
	_tip = GXDKFingertipTouch.new()
	_hands[0].add_child(_tip)
	_bolt = _item(&"bolt", [&"part"], true, 5, Color(0.6, 0.6, 0.7), [])
	_key = _item(&"key", [&"key"], false, 1, Color(0.9, 0.8, 0.2), [&"test_key"])
	_body = (load(INVENTORY_SCENE) as PackedScene).instantiate()
	_inv = _body.get_node("GXDKInventory")
	_inv.sections = _make_sections()
	_origin.add_child(_body)
	_back = _body.get_node("Back")
	_back.sections = [&"parts", &"keys"] as Array[StringName]
	(_body.get_node("HipLeft") as GXDKBodySlot).sections = [&"parts"] as Array[StringName]
	(_body.get_node("HipRight") as GXDKBodySlot).sections = [&"keys"] as Array[StringName]
	add_child(player)
	# The 3D view, chosen on the body inventory at run time (the scene's 2D view stays unused).
	_view = (load(VIEW_3D_SCENE) as PackedScene).instantiate() as GXDKInventoryView3D
	_body.add_child(_view)
	_body.view = _view
	for side in 2:
		_trackers.push_back(_make_tracker(side))
	await _frames(30)
	_fill()
	await _test_open()
	_fill()
	await _test_other_hand()
	_fill()
	await _test_fingertip()
	_fill()
	await _test_laser()
	_fill()
	await _test_flash()
	_view.layout = GXDKInventoryView3D.Layout.ROWS
	_fill()
	await _test_rows()
	Bench.finish(get_tree(), "inventory_view_3d", _failures)


# 7 bolts (a stack of 5 and one of 2) in "parts" (capacity 3) and 2 keys in "keys" (full).
func _fill() -> void:
	_inv.clear()
	_inv.add(_bolt, 7, &"parts")
	_inv.add(_key, 2, &"keys")


# 1. Opens, shows every section, closes.
func _test_open() -> void:
	await _open_view()
	var tiles := _view.get_all_tiles()
	var items := _view.get_tiles()
	var opened := [_view.is_open(), _inv_hands[1].get_state(), _view.visible,
		(_body.get_node("GXDKInventoryView") as GXDKInventoryView).is_open(),
		not _view.area_shape.disabled]
	if opened != [true, GXDKInventoryHand.State.VIEW, true, false, true]:
		_failures.append("open: [3D open, state, visible, 2D open, area on] %s" % [opened])
	# Parts: 2 stacks and a free tile; keys: 2 keys (full).
	var layout := []
	for t: Node in tiles:
		var tile := t as GXDKInventoryView3D.Tile
		layout.append("%s:%s:%d" % [tile.section, tile.item.id if tile.item else &"-", tile.count])
	print("open: tiles %s" % [layout])
	if layout != ["parts:bolt:5", "parts:bolt:2", "parts:-:0", "keys:key:1", "keys:key:1"]:
		_failures.append("open: tiles %s" % [layout])
	if items.size() != 4:
		_failures.append("open: %d tiles with an item (expected 4)" % items.size())
	_check_tiles(tiles, "open")
	# Facing the head.
	var to_head := (_camera.global_position - _view.global_position).normalized()
	if _view.global_basis.z.normalized().dot(to_head) < 0.95:
		_failures.append("open: the tiles do not face the head")
	# Counters, full section, miniatures from the item's own resources.
	for t: Node in tiles:
		var tile := t as GXDKInventoryView3D.Tile
		var shows: bool = tile.counter.visible
		if shows != (tile.count > 1) or (shows and tile.counter.text != str(tile.count)):
			_failures.append("open: counter of %s:%d shows %s '%s'" % [tile.section, tile.count,
				shows, tile.counter.text])
		if tile.counter.visible and tile.counter.alpha_cut != Label3D.ALPHA_CUT_DISCARD:
			_failures.append("open: a counter is blended")
		if tile.item:
			var source := _item_mesh(tile.item)
			var mi := tile.meshes[0] if not tile.meshes.is_empty() else null
			if not tile.holder.visible or not mi or mi.mesh != source[0] \
					or mi.material_override != source[1]:
				_failures.append("open: the miniature of %s is not the item's mesh" % tile.item.id)
		var expected := _view.empty_color if tile.index < 0 else (_view.full_tile_color \
			if tile.section == &"keys" else _view.tile_color)
		var c := _view.tiles.multimesh.get_instance_color(tile.instance)
		if not c.is_equal_approx(expected):
			_failures.append("open: tile %s:%d colour %s, expected %s" % [tile.section, tile.index,
				c, expected])
	var names := _view.content.find_children("Section*", "Label3D", false, false)
	var full_name := names.filter(func(n: Node) -> bool:
		return (n as Label3D).visible and (n as Label3D).text.begins_with("keys"))
	if full_name.size() != 1 or not (full_name[0] as Label3D).modulate.is_equal_approx(
			_view.style.full_color):
		_failures.append("open: the full section's name is not in the full colour")
	# Nothing made at run time: one MultiMesh of the scene for tiles, badges and plates, its mesh
	# and material the scene's, opaque.
	var mm := _view.tiles.multimesh
	var box := mm.mesh as BoxMesh
	var mat := box.material as StandardMaterial3D if box else null
	print("open: %d MultiMesh instances (5 tiles, 2 badges, 2 plates)" % mm.visible_instance_count)
	if mm.visible_instance_count != 9:
		_failures.append("open: %d MultiMesh instances (expected 9)" % mm.visible_instance_count)
	if not mat or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or not mat.vertex_color_use_as_albedo:
		_failures.append("open: the tiles' material is not opaque with instance colours")
	_input[1][1] = 0.0
	await _frames(5)
	var closed := [_view.is_open(), _view.visible, _view.area_shape.disabled, _inv.count(_bolt),
		_inv.count(_key)]
	if closed != [false, false, true, 7, 2]:
		_failures.append("open: letting go [open, visible, area off, bolts, keys] %s" % [closed])
	await _hand_to(1, AWAY[1])


# 2. The other hand grips a tile.
func _test_other_hand() -> void:
	await _open_view()
	var items := _view.get_tiles()
	if items.is_empty():
		_failures.append("other hand: no tiles")
		return
	var tile := items[3] as GXDKInventoryView3D.Tile
	await _grab_point_to(0, _view.get_tile_position(tile))
	var hovered := _view.tiles.multimesh.get_instance_color(tile.instance) \
		.is_equal_approx(_view.hover_color)
	var choose := _inv_hands[0].get_state()
	_input[0][1] = 1.0
	await _frames(8)
	var got := [choose, hovered, _item_of(_pickups[0].get_picked_up()), _inv.count(_key),
		_view.is_open()]
	print("other hand: [state, lit, holds, keys left, open] %s" % [got])
	if got != [GXDKInventoryHand.State.CHOOSE, true, "key", 1, false]:
		_failures.append("other hand: [state, lit, holds, keys left, open] %s" % [got])
	await _let_go_both()


# 3. The fingertip of the other hand presses a tile.
func _test_fingertip() -> void:
	await _open_view()
	var items := _view.get_tiles()
	if items.is_empty():
		_failures.append("fingertip: no tiles")
		return
	var tile := items[1] as GXDKInventoryView3D.Tile
	var face := _view.get_tile_position(tile)
	var normal := _view.global_basis.z.normalized()
	# In front, then 1 cm into the tile, then out again.
	for d: float in [0.04, 0.02, -0.01, -0.01, 0.03]:
		await _tip_to(face + normal * d)
	await _frames(8)
	var got := [_item_of(_pickups[1].get_picked_up()), _inv.count(_bolt), _view.is_open()]
	print("fingertip: [opener holds, bolts left, open] %s" % [got])
	if got != ["bolt", 6, false]:
		_failures.append("fingertip: [opener holds, bolts left, open] %s" % [got])
	await _let_go_both()


# 4. The laser: the ray hits the area on the tile's face; its events give the item.
func _test_laser() -> void:
	await _open_view()
	var items := _view.get_tiles()
	if items.is_empty():
		_failures.append("laser: no tiles")
		return
	var tile := items[2] as GXDKInventoryView3D.Tile
	var face := _view.get_tile_position(tile)
	var query := PhysicsRayQueryParameters3D.create(_camera.global_position,
		_camera.global_position + (face - _camera.global_position) * 1.5)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = _view.area.collision_layer
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var at: Vector3 = hit.get("position", Vector3.INF)
	var on_face: bool = hit.get("collider") == _view.area and at.distance_to(face) < 0.02
	var pointer := GXDKPointer.new()
	for event: GXDKPointer.PointerEvent in [GXDKPointer.GainedFocusEvent.new(),
			GXDKPointer.PressedEvent.new(), GXDKPointer.ReleasedEvent.new()]:
		event.pointer = pointer
		event.pointing_at = at if on_face else face
		event.pressed = event is GXDKPointer.PressedEvent
		_view.area.call(&"_xr_pointer_input", event)
	pointer.free()
	await _frames(8)
	var got := [on_face, _item_of(_pickups[1].get_picked_up()), _inv.count(_key), _view.is_open()]
	print("laser: [hits the face, opener holds, keys left, open] %s (hit %s)" % [got,
		hit.get("collider")])
	if got != [true, "key", 1, false]:
		_failures.append("laser: [hits the face, opener holds, keys left, open] %s" % [got])
	await _let_go_both()


# 5. A flash on the full section.
func _test_flash() -> void:
	await _open_view()
	_view.flash_section(&"keys")
	var keys: Array[GXDKInventoryView3D.Tile] = []
	for t: Node in _view.get_all_tiles():
		if (t as GXDKInventoryView3D.Tile).section == &"keys":
			keys.append(t)
	var lit := keys.all(func(t: GXDKInventoryView3D.Tile) -> bool:
		return _view.tiles.multimesh.get_instance_color(t.instance).is_equal_approx(
			_view.rejected_color))
	await _frames(Bench.seconds_to_frames(_view.style.reject_flash_time) + 5)
	var back := keys.all(func(t: GXDKInventoryView3D.Tile) -> bool:
		return _view.tiles.multimesh.get_instance_color(t.instance).is_equal_approx(
			_view.full_tile_color))
	print("flash: lit %s, back %s" % [lit, back])
	if keys.size() != 2 or not lit or not back:
		_failures.append("flash: [key tiles, lit, back] %s" % [[keys.size(), lit, back]])
	await _let_go_both()


# 6. Rows.
func _test_rows() -> void:
	await _open_view()
	var tiles := _view.get_all_tiles()
	print("rows: %d tiles" % tiles.size())
	if tiles.size() != 5:
		_failures.append("rows: %d tiles (expected 5)" % tiles.size())
	_check_tiles(tiles, "rows")
	await _let_go_both()


# No two tiles overlap, and the area covers every tile.
func _check_tiles(tiles: Array[Node], label: String) -> void:
	var closest := INF
	for i in tiles.size():
		for j in range(i + 1, tiles.size()):
			closest = minf(closest, (tiles[i] as Node3D).global_position.distance_to(
				(tiles[j] as Node3D).global_position))
	if closest < _view.tile_size:
		_failures.append("%s: two tiles %.3f m apart (tile %.3f m)" % [label, closest,
			_view.tile_size])
	var size: Vector2 = _view.area.get(&"display_size")
	for t: Node in tiles:
		var local := _view.area.global_transform.affine_inverse() * (t as Node3D).global_position
		if absf(local.x) > size.x * 0.5 or absf(local.y) > size.y * 0.5 or absf(local.z) > 0.001:
			_failures.append("%s: a tile is out of the area" % label)
			return


func _let_go_both() -> void:
	for side in 2:
		_input[side][1] = 0.0
	await _frames(5)
	for p in _pickups:
		var held := p.get_picked_up()
		if is_instance_valid(held):
			held.queue_free()
	await _hand_to(0, AWAY[0])
	await _hand_to(1, AWAY[1])
	await _frames(int(_inv.settle_time * 60) + 10)


func _open_view() -> void:
	await _hand_to(1, _back.global_position)
	await _frames(3)
	_input[1][1] = 1.0
	await _frames(3)
	await _hand_to(1, _back.global_position + _body.get_torso_transform().basis
		* Vector3(0.2, 0.25, -0.35))
	await _frames(5)


# Moves the left hand until its fingertip is at [param point].
func _tip_to(point: Vector3) -> void:
	for i in 3:
		var delta := point - _tip.global_position
		_input[0][0] = Transform3D(Basis(), (_input[0][0] as Transform3D).origin + delta)
		await _frames(3)


func _item_mesh(item: GXDKItemDefinition) -> Array:
	var root := item.scene.instantiate()
	var mi := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var out := [mi.mesh, mi.material_override]
	root.free()
	return out


func _item_of(body: Variant) -> String:
	if not is_instance_valid(body):
		return ""
	var node := GXDKInventoryItem.get_item_node(body)
	var item := node.get_definition(_inv) if node else null
	return String(item.id) if item else ""


func _hand_to(side: int, point: Vector3) -> void:
	_input[side][0] = Transform3D(Basis(), point)
	await _frames(6)
	for i in 3:
		var delta := point - _hands[side].global_position
		_input[side][0] = Transform3D(Basis(), (_input[side][0] as Transform3D).origin + delta)
		await _frames(4)


func _grab_point_to(side: int, point: Vector3) -> void:
	for i in 4:
		var delta := point - _inv_hands[side].get_grab_point()
		_input[side][0] = Transform3D(Basis(), (_input[side][0] as Transform3D).origin + delta)
		await _frames(4)


func _frames(n: int) -> void:
	await Bench.physics_frames(get_tree(), n, _apply_input)


func _apply_input() -> void:
	_camera.transform = Transform3D(Basis(), HEAD)
	for side in _trackers.size():
		Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
		_trackers[side].set_input(&"grip", _input[side][1])
		_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)


func _make_tracker(side: int) -> XRControllerTracker:
	var t := Bench.new_controller_tracker(side)
	Bench.set_grip_pose(t, _origin, _input[side][0])
	t.set_input(&"grip", 0.0)
	XRServer.add_tracker(t)
	return t


func _item(id: StringName, tags: Array[StringName], stackable: bool, stack: int, color: Color,
		groups: Array[StringName]) -> GXDKItemDefinition:
	var def := GXDKItemDefinition.new()
	def.id = id
	def.display_name = String(id)
	def.tags = tags
	def.stackable = stackable
	def.max_stack = stack
	var body := RigidBody3D.new()
	body.name = String(id).capitalize()
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.gravity_scale = 0.0
	for g in groups:
		body.add_to_group(g, true)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.05, 0.05, 0.12)
	cs.shape = shape
	body.add_child(cs)
	cs.owner = body
	var mesh := Bench.box_mesh(shape.size, color)
	body.add_child(mesh)
	mesh.owner = body
	var node := GXDKInventoryItem.new()
	node.item = def
	body.add_child(node)
	node.owner = body
	var packed := PackedScene.new()
	packed.pack(body)
	body.free()
	def.scene = packed
	return def


func _make_sections() -> Array[GXDKInventorySection]:
	var parts := GXDKInventorySection.new()
	parts.id = &"parts"
	parts.capacity = 3
	parts.accept_tags = [&"part"] as Array[StringName]
	var keys := GXDKInventorySection.new()
	keys.id = &"keys"
	keys.capacity = 2
	keys.accept_groups = [&"test_key"] as Array[StringName]
	return [parts, keys] as Array[GXDKInventorySection]
