#-------------------------------------------------------------------------------
# test_inventory.gd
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

## Headless test of the body inventory (fork issue #63): [GXDKInventory], [GXDKBodyInventory],
## [GXDKBodySlot], [GXDKInventoryHand] and [GXDKInventoryView], with the GXDK hands moved by fake
## controllers and a [GXDKHandFocus] on each hand:[br]
## 1. Data: add, stack, fill (section_full), reject (FULL, NOT_ACCEPTED), count, has, move.[br]
## 2. A slot with one item: the hand enters (cue, CUSTOM focus), grips, pulls out: the item is in
## the hand; let go in the slot, it is stored again.[br]
## 3. A full slot rejects a body let go in it (signal and cue) and the body stays in the world.[br]
## 4. A slot with several items opens the view; letting go without choosing closes it; the other
## hand grips a tile and gets the item; a pressed tile (fingertip or laser) gives it to the
## opener.[br]
## 5. A key ([member GXDKInventorySection.keep_until_placed]) placed in a [GXDKSnapZone]: placed;
## another let go in the open comes back (returned); a bolt let go in the open stays (dropped).
## [br]
## 6. A grabbable of the world within reach wins over the slot.[br]
## 7. to_dict() / from_dict() give back the same contents.[br]
## 8. The estimated torso: hips below and to the sides, it does not turn with a small head turn and
## follows a big one.[br]
## 9. With the avatar in [code]FULL_BODY[/code] the slots follow its bones (hips at the thighs,
## the back behind the chest).
## Usage: [code]res://tests/test_inventory.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const INVENTORY_SCENE := "res://addons/gxdk_advance/components/inventory/gxdk_body_inventory.tscn"
const HEAD := Vector3(0.0, 1.6, 0.0)
const AWAY := [Vector3(-0.25, 1.15, -0.4), Vector3(0.25, 1.15, -0.4)]

var _trackers: Array[XRControllerTracker] = []
var _origin: XROrigin3D
var _camera: XRCamera3D
var _hands: Array[GXDKCollisionHand] = []
var _pickups: Array[GXDKPickup] = []
var _focus: Array[GXDKHandFocus] = []
var _inv_hands: Array[GXDKInventoryHand] = []
var _body: GXDKBodyInventory
var _inv: GXDKInventory
var _slots := {}
var _failures: Array[String] = []
var _events: Array[String] = []
var _cues: Array[String] = []
# Per hand: [pose, grip].
var _input := [[Transform3D(Basis(), AWAY[0]), 0.0], [Transform3D(Basis(), AWAY[1]), 0.0]]
var _head := Transform3D(Basis(), HEAD)

var _wrench: GXDKItemDefinition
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
		var focus := GXDKHandFocus.new()
		hand.add_child(focus)
		var inv_hand := GXDKInventoryHand.new()
		hand.add_child(inv_hand)
		_hands.push_back(hand)
		_pickups.push_back(pickup)
		_focus.push_back(focus)
		_inv_hands.push_back(inv_hand)
	_make_items()
	_body = (load(INVENTORY_SCENE) as PackedScene).instantiate()
	_inv = _body.get_node("GXDKInventory")
	_inv.sections = _make_sections()
	_origin.add_child(_body)
	for slot in _body.get_slots():
		_slots[slot.name] = slot
		for child in slot.get_children():
			if child is GXDKCues:
				(child as GXDKCues).custom_cue_played.connect(
					func(n: StringName, _by: Node) -> void: _cues.append("%s:%s" % [slot.name, n]))
	(_slots["HipRight"] as GXDKBodySlot).sections = [&"tools"] as Array[StringName]
	(_slots["HipLeft"] as GXDKBodySlot).sections = [&"parts"] as Array[StringName]
	(_slots["Back"] as GXDKBodySlot).sections = [&"parts", &"keys"] as Array[StringName]
	_connect_signals()
	add_child(player)
	for side in 2:
		_trackers.push_back(_make_tracker(side))
	await _frames(30)
	_test_data()
	await _test_single()
	await _test_full()
	await _test_view()
	await _test_snap_and_return()
	await _test_world_wins()
	_test_save()
	_test_scene_path()
	await _test_torso()
	await _test_avatar()
	Bench.finish(get_tree(), "inventory", _failures)


# 1. add, stack, fill, reject, count, has, move.
func _test_data() -> void:
	_events.clear()
	var a := _inv.add(_wrench, 1)
	var b := _inv.add(_bolt, 7)
	var c := _inv.add(_key, 1, &"tools")
	var d := _inv.add(_key, 2)
	var tiles := [_inv.get_used(&"tools"), _inv.get_used(&"parts"), _inv.get_used(&"keys")]
	var moved := _inv.move(_bolt, &"parts", &"keys", 1)
	print("data: added %s; tiles %s; moved %d; events %s" % [[a, b, c, d], tiles, moved, _events])
	if [a, b, c, d] != [1, 7, 0, 2]:
		_failures.append("data: added %s" % [[a, b, c, d]])
	if tiles != [1, 2, 2]:
		_failures.append("data: tiles in use %s (a stack of 5 bolts and one of 2)" % [tiles])
	if not _events.has("rejected:key:tools:NOT_ACCEPTED"):
		_failures.append("data: a key in tools is not rejected as NOT_ACCEPTED")
	if not _events.has("full:keys"):
		_failures.append("data: keys (2 tiles) does not say it is full")
	if moved != 0 or not _events.has("rejected:bolt:keys:NOT_ACCEPTED"):
		_failures.append("data: a bolt moved to keys gives %d" % moved)
	if _inv.count(_bolt) != 7 or not _inv.has(_key, 2) or _inv.has(_key, 3):
		_failures.append("data: count %d bolts, has keys" % _inv.count(_bolt))
	var extra := _inv.add(_key, 1)
	if extra != 0 or not _events.has("rejected:key:keys:FULL"):
		_failures.append("data: a third key gives %d and %s" % [extra, _events])


# 2. Take out of a slot with one item, then store it again.
func _test_single() -> void:
	var slot: GXDKBodySlot = _slots["HipRight"]
	_events.clear()
	_cues.clear()
	await _hand_to(1, slot.global_position)
	await _frames(5)
	var hover := [_inv_hands[1].get_state(), _focus[1].get_focus()]
	_input[1][1] = 1.0
	await _frames(5)
	var pull := [_inv_hands[1].get_state(), _pickups[1].enabled]
	await _hand_to(1, slot.global_position + _body.get_torso_transform().basis * Vector3(0.1, 0.2,
		-0.3))
	await _frames(10)
	var held := _pickups[1].get_picked_up()
	var taken := [_item_of(held), _inv.count(_wrench, &"tools")]
	await _hand_to(1, slot.global_position)
	_input[1][1] = 0.0
	await _frames(10)
	var stored := [_inv.count(_wrench, &"tools"), is_instance_valid(held) \
		and not held.is_queued_for_deletion()]
	# Stored by code while the hand holds it in the slot: once, not twice (letting go of it emits
	# the pickup's dropped, with the hand in the slot).
	await _hand_to(1, AWAY[1])
	_input[1][1] = 1.0
	await _frames(3)
	var held2 := _inv.take_out(&"tools", 0, _pickups[1], _hands[1].global_transform)
	await _hand_to(1, slot.global_position)
	var once := [_pickups[1].get_picked_up() == held2, _inv.store(held2)]
	_input[1][1] = 0.0
	await _frames(5)
	once.append(_inv.count(_wrench, &"tools"))
	print("single: hover %s, pull %s, taken %s, stored %s, stored by code %s; events %s; cues %s"
		% [hover, pull, taken, stored, once, _events, _cues])
	if once != [true, true, 1]:
		_failures.append("single: stored by code while held in the slot [held, stored, count] %s"
			% [once])
	if hover != [GXDKInventoryHand.State.HOVER, GXDKHandFocus.Function.CUSTOM]:
		_failures.append("single: in the slot [state, focus] %s" % [hover])
	if pull != [GXDKInventoryHand.State.PULL, false]:
		_failures.append("single: gripping [state, pickup on] %s" % [pull])
	if taken != ["wrench", 0]:
		_failures.append("single: pulled out [held, left] %s" % [taken])
	if stored != [1, false]:
		_failures.append("single: let go in the slot [count, body alive] %s" % [stored])
	for cue in ["HipRight:hand_entered", "HipRight:item_taken", "HipRight:item_stored"]:
		if not _cues.has(cue):
			_failures.append("single: no cue %s" % cue)
	await _hand_to(1, AWAY[1])


# 3. A full slot rejects; the body stays in the world.
func _test_full() -> void:
	_inv.add(_wrench, 1, &"tools")
	var slot: GXDKBodySlot = _slots["HipRight"]
	var loose := _wrench.scene.instantiate() as RigidBody3D
	add_child(loose)
	loose.global_position = Vector3(0.6, 1.0, -0.4)
	# The right palm faces -X: the hand goes to the body's +X side.
	await _hand_to(1, loose.global_position + Vector3(0.06, 0.0, 0.0))
	_input[1][1] = 1.0
	await _frames(5)
	var grabbed := _pickups[1].get_picked_up() == loose
	_events.clear()
	_cues.clear()
	await _hand_to(1, slot.global_position)
	_input[1][1] = 0.0
	await _frames(10)
	var alive := is_instance_valid(loose) and not loose.is_queued_for_deletion()
	print("full: grabbed %s, alive %s, count %d; events %s; cues %s"
		% [grabbed, alive, _inv.count(_wrench), _events, _cues])
	if not grabbed:
		_failures.append("full: the loose wrench was not grabbed")
	if not alive or _inv.count(_wrench) != 2:
		_failures.append("full: the rejected wrench [alive, count] %s" % [[alive,
			_inv.count(_wrench)]])
	if not _events.has("rejected:wrench:tools:FULL") or not _cues.has("HipRight:item_rejected"):
		_failures.append("full: no rejection (signal or cue)")
	if alive:
		loose.queue_free()
	await _hand_to(1, AWAY[1])


# 4. The view: close without choosing, the other hand takes a tile, a pressed tile.
func _test_view() -> void:
	var slot: GXDKBodySlot = _slots["Back"]
	var view := _body.view
	# Open and let go.
	await _open_view(slot)
	var opened := [view.is_open(), _inv_hands[1].get_state(), view.visible]
	_input[1][1] = 0.0
	await _frames(5)
	var closed := [view.is_open(), view.visible, _inv.count(_bolt), _inv.count(_key)]
	# Open again; the left hand takes the first tile of the section shown.
	await _open_view(slot)
	var tiles := view.ui.get_item_tiles()
	var picked := []
	if tiles.is_empty():
		_failures.append("view: no tiles shown")
	else:
		var tile := tiles[0]
		var section := tile.section
		var before := _inv.count(_bolt) + _inv.count(_key)
		await _grab_point_to(0, view.get_tile_position(tile))
		var choose := _inv_hands[0].get_state()
		_input[0][1] = 1.0
		await _frames(8)
		picked = [choose, _item_of(_pickups[0].get_picked_up()), section,
			before - _inv.count(_bolt) - _inv.count(_key), view.is_open()]
	var in_left := _pickups[0].get_picked_up()
	_input[0][1] = 0.0
	_input[1][1] = 0.0
	await _frames(5)
	if is_instance_valid(in_left):
		in_left.queue_free()
	await _hand_to(0, AWAY[0])
	# Open again; a pressed tile goes to the opener.
	await _open_view(slot)
	var pressed := []
	tiles = view.ui.get_item_tiles()
	if not tiles.is_empty():
		tiles[0].pressed.emit()
		await _frames(8)
		pressed = [_item_of(_pickups[1].get_picked_up()), view.is_open()]
	var in_right := _pickups[1].get_picked_up()
	_input[1][1] = 0.0
	await _frames(5)
	if is_instance_valid(in_right):
		in_right.queue_free()
	print("view: opened %s, closed %s, picked %s, pressed %s"
		% [opened, closed, picked, pressed])
	if opened != [true, GXDKInventoryHand.State.VIEW, true]:
		_failures.append("view: pulling from a slot with several tiles gives %s" % [opened])
	if closed != [false, false, 7, 2]:
		_failures.append("view: letting go without choosing [open, visible, bolts, keys] %s"
			% [closed])
	if picked.size() != 5 or picked[0] != GXDKInventoryHand.State.CHOOSE or picked[1] == "" \
			or picked[3] != 1 or picked[4]:
		_failures.append("view: the other hand takes a tile [state, held, section, taken, open] %s"
			% [picked])
	if pressed.size() != 2 or pressed[0] == "" or pressed[1]:
		_failures.append("view: a pressed tile [opener holds, open] %s" % [pressed])
	await _hand_to(1, AWAY[1])
	await _frames(int(_inv.settle_time * 60) + 10)


# 5. Placed in a snap zone, returned, dropped.
func _test_snap_and_return() -> void:
	var zone := GXDKSnapZone.new()
	zone.radius = 0.15
	zone.require_group = "test_key"
	zone.detection_mask = GXDKPhysicsLayers.PICKABLE
	add_child(zone)
	zone.global_position = Vector3(0.5, 1.0, -0.6)
	await _frames(5)
	_events.clear()
	var keys_before := _inv.count(_key)
	var key_body := await _take_from_back(&"keys")
	var key_name := _item_of(key_body)
	await _hand_to(1, zone.global_position)
	_input[1][1] = 0.0
	await _frames(15)
	var placed := [key_name, zone.get_captured_node() == key_body,
		_events.has("placed:key"), _inv.count(_key)]
	# Another key let go in the open comes back.
	var key2 := await _take_from_back(&"keys")
	var key2_name := _item_of(key2)
	await _hand_to(1, Vector3(-0.1, 1.2, -0.6))
	_input[1][1] = 0.0
	await _frames(int(_inv.settle_time * 60) + 15)
	var returned := [key2_name, _events.has("returned:key"), _inv.count(_key),
		is_instance_valid(key2) and not key2.is_queued_for_deletion()]
	# A bolt let go in the open stays.
	var bolt := await _take_from_back(&"parts")
	var bolt_name := _item_of(bolt)
	var bolts := _inv.count(_bolt)
	await _hand_to(1, Vector3(-0.1, 1.2, -0.6))
	_input[1][1] = 0.0
	await _frames(int(_inv.settle_time * 60) + 15)
	var dropped := [bolt_name, _events.has("dropped:bolt"), _inv.count(_bolt) == bolts,
		is_instance_valid(bolt) and not bolt.is_queued_for_deletion()]
	print("snap: before %d keys; placed %s; returned %s; dropped %s; events %s"
		% [keys_before, placed, returned, dropped, _events])
	if placed != ["key", true, true, keys_before - 1]:
		_failures.append("snap: placed [item, captured, signal, keys] %s" % [placed])
	if returned != ["key", true, keys_before - 1, false]:
		_failures.append("snap: returned [item, signal, keys, body alive] %s" % [returned])
	if dropped != ["bolt", true, true, true]:
		_failures.append("snap: dropped [item, signal, count kept, body alive] %s" % [dropped])
	if is_instance_valid(bolt):
		bolt.queue_free()
	await _hand_to(1, AWAY[1])


# 6. A grabbable of the world within reach wins over the slot.
func _test_world_wins() -> void:
	var slot: GXDKBodySlot = _slots["HipRight"]
	var box := RigidBody3D.new()
	box.collision_layer = GXDKPhysicsLayers.PICKABLE
	box.gravity_scale = 0.0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.06, 0.06, 0.06)
	cs.shape = shape
	box.add_child(cs)
	add_child(box)
	box.global_position = Vector3(0.0, -5.0, 0.0)
	# The hand first; then the box beside it, on the palm's side (-X for the right hand), so the
	# hand does not push it away.
	await _hand_to(1, slot.global_position)
	box.global_position = _hands[1].global_position + Vector3(-0.08, 0.0, -0.04)
	await _frames(5)
	var state := [_inv_hands[1].get_state(), _focus[1].get_focus()]
	_input[1][1] = 1.0
	await _frames(5)
	var held := _pickups[1].get_picked_up() == box
	var count := _inv.count(_wrench)
	_input[1][1] = 0.0
	await _frames(5)
	box.queue_free()
	print("world wins: [state, focus] %s, holds the box %s, wrenches %d" % [state, held, count])
	if state[0] != GXDKInventoryHand.State.IDLE or state[1] == GXDKHandFocus.Function.CUSTOM:
		_failures.append("world wins: near a box the slot has [state, focus] %s" % [state])
	if not held or count != 2:
		_failures.append("world wins: the grip took [box %s, wrenches %d]" % [held, count])
	await _hand_to(1, AWAY[1])


# 7. Save and restore.
func _test_save() -> void:
	var data := _inv.to_dict()
	var text := JSON.stringify(data)
	_inv.clear()
	var empty := _inv.count(_bolt) + _inv.count(_key) + _inv.count(_wrench)
	_inv.from_dict(JSON.parse_string(text))
	var again := JSON.stringify(_inv.to_dict())
	print("save: %s; empty %d; again equal %s" % [text, empty, again == text])
	if empty != 0 or again != text:
		_failures.append("save: restored %s from %s" % [again, text])


# 8. The estimated torso.
func _test_torso() -> void:
	_body.torso_recenter_speed = 0.0
	_head = Transform3D(Basis(), HEAD)
	await _frames(10)
	var hip: Vector3 = (_slots["HipRight"] as Node3D).global_position
	var back: Vector3 = (_slots["Back"] as Node3D).global_position
	var head := _origin.global_transform * HEAD
	_head = Transform3D(Basis(Vector3.UP, deg_to_rad(20.0)), HEAD)
	await _frames(5)
	var small := (_slots["HipRight"] as Node3D).global_position.distance_to(hip)
	_head = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), HEAD)
	await _frames(5)
	var big := (_slots["HipRight"] as Node3D).global_position.distance_to(hip)
	print("torso: head %s, right hip %s, back %s; moved %.3f m with 20°, %.3f m with 90°"
		% [head, hip, back, small, big])
	if hip.x < head.x + 0.1 or hip.y > head.y - 0.6 or hip.y < head.y - 0.9:
		_failures.append("torso: the right hip is at %s with the head at %s" % [hip, head])
	if back.z < head.z + 0.1:
		_failures.append("torso: the back is at %s, not behind the head %s" % [back, head])
	if small > 0.01 or big < 0.1:
		_failures.append("torso: the hip moved %.3f m (20°) and %.3f m (90°)" % [small, big])
	_head = Transform3D(Basis(), HEAD)


# 9. The slots follow the avatar's bones.
func _test_avatar() -> void:
	var avatar: GXDKPlayerAvatar = _origin.get_node("GXDKPlayerAvatar")
	avatar.mode = GXDKPlayerAvatar.Mode.FULL_BODY
	await _frames(40)
	var skel := avatar.get_skeleton()
	var following := _body.is_following_avatar()
	var bones := {}
	if skel:
		var found := GXDKBoneProfile.detect(skel)
		bones = await Bench.read_bones(get_tree(), skel, [found.get("upper_leg_l", -1),
			found.get("upper_leg_r", -1), found.get("upper_chest", found.get("chest", -1))])
	var left: Vector3 = (_slots["HipLeft"] as Node3D).global_position
	var right: Vector3 = (_slots["HipRight"] as Node3D).global_position
	var back: Vector3 = (_slots["Back"] as Node3D).global_position
	var torso := _body.get_torso_transform()
	var l := torso.affine_inverse() * left
	var r := torso.affine_inverse() * right
	var b := torso.affine_inverse() * back
	var thigh_l: Vector3 = bones.values()[0] if bones.size() > 0 else Vector3.INF
	print("avatar: following %s; in the torso's frame left hip %s, right hip %s, back %s; left "
		% [following, l, r, b] + "thigh %s, left slot %s" % [thigh_l, left])
	if not following:
		_failures.append("avatar: the slots do not follow the full-body avatar")
	if l.x > -0.05 or r.x < 0.05 or b.z < 0.05 or l.y > b.y:
		_failures.append("avatar: slots in the torso's frame left %s, right %s, back %s" % [l, r,
			b])
	if thigh_l != Vector3.INF and left.distance_to(thigh_l) > 0.2:
		_failures.append("avatar: the left hip slot is %.2f m from the thigh" % left.distance_to(
			thigh_l))
	avatar.mode = GXDKPlayerAvatar.Mode.GXDK_HANDS


#region Helpers
func _open_view(slot: GXDKBodySlot) -> void:
	await _hand_to(1, slot.global_position)
	await _frames(3)
	_input[1][1] = 1.0
	await _frames(3)
	await _hand_to(1, slot.global_position + _body.get_torso_transform().basis
		* Vector3(0.2, 0.25, -0.35))
	await _frames(5)


# Takes the first tile of [param section] out of the back slot into the right hand (pressed tile).
func _take_from_back(section: StringName) -> PhysicsBody3D:
	await _open_view(_slots["Back"])
	_body.view.ui.select(section)
	await _frames(2)
	var tiles := _body.view.ui.get_item_tiles()
	if tiles.is_empty():
		_failures.append("take: no tile in %s" % section)
		return null
	tiles[0].pressed.emit()
	await _frames(8)
	return _pickups[1].get_picked_up()


func _item_of(body: Variant) -> String:
	if not is_instance_valid(body):
		return ""
	var node := GXDKInventoryItem.get_item_node(body)
	var item := node.get_definition(_inv) if node else null
	return String(item.id) if item else ""


# Moves the right (1) or left (0) hand until the collision hand is at [param point].
func _hand_to(side: int, point: Vector3) -> void:
	_input[side][0] = Transform3D(Basis(), point)
	await _frames(6)
	for i in 3:
		var delta := point - _hands[side].global_position
		(_input[side][0] as Transform3D).origin += delta
		_input[side][0] = Transform3D(Basis(), (_input[side][0] as Transform3D).origin)
		await _frames(4)


# Moves a hand until its grab point (the pickup's detection centre) is at [param point].
func _grab_point_to(side: int, point: Vector3) -> void:
	for i in 4:
		var delta := point - _inv_hands[side].get_grab_point()
		_input[side][0] = Transform3D(Basis(), (_input[side][0] as Transform3D).origin + delta)
		await _frames(4)


func _frames(n: int) -> void:
	for i in n:
		_apply_input()
		await get_tree().physics_frame


func _apply_input() -> void:
	_camera.transform = _head
	for side in _trackers.size():
		Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
		_trackers[side].set_input(&"grip", _input[side][1])
		_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)


func _make_tracker(side: int) -> XRControllerTracker:
	var t := XRControllerTracker.new()
	t.name = &"left_hand" if side == 0 else &"right_hand"
	t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
		else XRPositionalTracker.TRACKER_HAND_RIGHT
	Bench.set_grip_pose(t, _origin, _input[side][0])
	t.set_input(&"grip", 0.0)
	XRServer.add_tracker(t)
	return t


# 7b. A definition with scene_path: saved and loaded without loading the scene, which loads when
# a copy is taken out.
func _test_scene_path() -> void:
	const SCENE_PATH := "res://addons/gxdk_advance/samples/showroom/inventory/bolt.tscn"
	const DEF_PATH := "user://gxdk_test_lazy_item.tres"
	var def := GXDKItemDefinition.new()
	def.id = &"lazy_bolt"
	def.tags = [&"part"] as Array[StringName]
	def.scene_path = SCENE_PATH
	ResourceSaver.save(def, DEF_PATH)
	def = null
	var text := FileAccess.get_file_as_string(DEF_PATH)
	if text.contains("PackedScene"):
		_failures.append("scene_path: the saved definition references the scene as a resource")
	var loaded := ResourceLoader.load(DEF_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKItemDefinition
	if not loaded or not loaded.has_scene() or loaded.scene != null:
		_failures.append("scene_path: the loaded definition has no scene_path or a loaded scene")
	elif ResourceLoader.has_cached(SCENE_PATH):
		_failures.append("scene_path: loading the definition loaded the scene")
	elif not _parts_accept(loaded):
		_failures.append("scene_path: a section by tags does not accept it")
	elif ResourceLoader.has_cached(SCENE_PATH):
		_failures.append("scene_path: a section by tags loaded the scene")
	else:
		var packed := loaded.get_scene()
		var body := packed.instantiate() if packed else null
		if not body is RigidBody3D:
			_failures.append("scene_path: get_scene() does not give the bolt's scene")
		if body:
			body.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DEF_PATH))


func _parts_accept(item: GXDKItemDefinition) -> bool:
	for section in _inv.sections:
		if section.id == &"parts":
			return section.accepts(item)
	return false


func _make_items() -> void:
	_wrench = _item(&"wrench", [&"tool"], false, 1, Color(0.8, 0.3, 0.2), [])
	_bolt = _item(&"bolt", [&"part"], true, 5, Color(0.6, 0.6, 0.7), [])
	_key = _item(&"key", [&"key"], false, 1, Color(0.9, 0.8, 0.2), [&"test_key"])


func _item(id: StringName, tags: Array[StringName], stackable: bool, stack: int, color: Color,
		groups: Array[StringName]) -> GXDKItemDefinition:
	var def := GXDKItemDefinition.new()
	def.id = id
	def.display_name = String(id).capitalize()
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
	var tools := GXDKInventorySection.new()
	tools.id = &"tools"
	tools.capacity = 2
	tools.accept_tags = [&"tool"] as Array[StringName]
	var parts := GXDKInventorySection.new()
	parts.id = &"parts"
	parts.capacity = 3
	parts.accept_tags = [&"part"] as Array[StringName]
	var keys := GXDKInventorySection.new()
	keys.id = &"keys"
	keys.capacity = 2
	keys.accept_groups = [&"test_key"] as Array[StringName]
	keys.keep_until_placed = true
	return [tools, parts, keys] as Array[GXDKInventorySection]


func _connect_signals() -> void:
	var reasons := GXDKInventory.Reject.keys()
	_inv.item_rejected.connect(func(item: GXDKItemDefinition, section: StringName,
			reason: GXDKInventory.Reject) -> void:
		_events.append("rejected:%s:%s:%s" % [item.id if item else &"", section, reasons[reason]]))
	_inv.section_full.connect(func(section: StringName) -> void: _events.append("full:%s" % section))
	_inv.item_placed.connect(func(item: GXDKItemDefinition, _b: Node, _z: Node) -> void:
		_events.append("placed:%s" % item.id))
	_inv.item_returned.connect(func(item: GXDKItemDefinition, _b: Node) -> void:
		_events.append("returned:%s" % item.id))
	_inv.item_dropped.connect(func(item: GXDKItemDefinition, _b: Node) -> void:
		_events.append("dropped:%s" % item.id))
#endregion
