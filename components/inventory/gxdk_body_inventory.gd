#-------------------------------------------------------------------------------
# gxdk_body_inventory.gd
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

@tool
class_name GXDKBodyInventory
extends Node3D

## The player's inventory on the body: its [GXDKBodySlot]s, its [GXDKInventory] and its view.
##
## A child of the [XROrigin3D]. Every physics frame it works out a torso frame and moves its
## [GXDKBodySlot] children to their [member GXDKBodySlot.anchor]:[br]
## - with a [GXDKPlayerAvatar] in [code]FULL_BODY[/code] (and [member follow_avatar]), to the
## avatar's bones;[br]
## - otherwise to points of a torso estimated from the [XRCamera3D]: it turns with the head only
## beyond [member torso_dead_zone], and the heights are fractions of the standing eye height
## ([member eye_height], or the calibrated one), measured down from the head, so they go down with
## it when the player crouches or sits.[br][br]
## The hands take part through a [GXDKInventoryHand] on each [GXDKCollisionHand]. This node plays
## the named cues of the inventory ([constant CUE_ITEM_TAKEN] and the rest) on the slot's
## [GXDKCues] child, and opens and closes the [GXDKInventoryView].

## Emitted when the view opens for [param slot], pulled by [param hand].
signal view_opened(slot: GXDKBodySlot, hand: GXDKCollisionHand)
## Emitted when the view closes.
signal view_closed

## Named cue when an item is taken out of a slot (on the hand that takes it).
const CUE_ITEM_TAKEN := &"item_taken"
## Named cue when an item is stored in a slot.
const CUE_ITEM_STORED := &"item_stored"
## Named cue when a slot rejects an item (full, or not accepted).
const CUE_ITEM_REJECTED := &"item_rejected"
## Named cue when the view opens.
const CUE_VIEW_OPENED := &"view_opened"
## Named cue when the view closes without taking anything.
const CUE_VIEW_CLOSED := &"view_closed"

## Torso frame, from the head down, with the standing eye height [code]H[/code]: per anchor,
## [code]Vector3(side, -drop * H, back)[/code] (drop as a fraction of [code]H[/code]).
const ESTIMATED := {
	GXDKBodySlot.Anchor.HIP_LEFT: Vector3(-0.17, -0.47, 0.02),
	GXDKBodySlot.Anchor.HIP_RIGHT: Vector3(0.17, -0.47, 0.02),
	GXDKBodySlot.Anchor.BACK: Vector3(0.0, -0.2, 0.18),
	GXDKBodySlot.Anchor.CHEST: Vector3(0.0, -0.22, -0.14),
	GXDKBodySlot.Anchor.SHOULDER_LEFT: Vector3(-0.19, -0.12, 0.02),
	GXDKBodySlot.Anchor.SHOULDER_RIGHT: Vector3(0.19, -0.12, 0.02),
	GXDKBodySlot.Anchor.BONE: Vector3(0.0, -0.3, 0.0),
}

## Avatar bone role per anchor ([GXDKBoneProfile]) and the offset from it in the torso's space.
const FROM_BONES := {
	GXDKBodySlot.Anchor.HIP_LEFT: ["upper_leg_l", Vector3(-0.07, 0.04, 0.0)],
	GXDKBodySlot.Anchor.HIP_RIGHT: ["upper_leg_r", Vector3(0.07, 0.04, 0.0)],
	GXDKBodySlot.Anchor.BACK: ["upper_chest", Vector3(0.0, 0.05, 0.16)],
	GXDKBodySlot.Anchor.CHEST: ["chest", Vector3(0.0, 0.0, -0.16)],
	GXDKBodySlot.Anchor.SHOULDER_LEFT: ["upper_arm_l", Vector3(0.0, 0.06, 0.0)],
	GXDKBodySlot.Anchor.SHOULDER_RIGHT: ["upper_arm_r", Vector3(0.0, 0.06, 0.0)],
}

# Every body inventory in the tree.
static var _all: Array[GXDKBodyInventory] = []

## The inventory: a [GXDKInventory] (by default the child of that name).
@export var inventory: GXDKInventory:
	set(value):
		inventory = value
		update_configuration_warnings()

## The view opened when a slot holds more than one item (optional; without it, a slot with more
## than one item gives its first one): a [GXDKInventoryView] (the 2D panel, the default scene's) or
## a [GXDKInventoryView3D] (3D tiles). It can change at run time: an open view is closed first.
@export var view: GXDKInventoryView:
	set(value):
		if value == view:
			return
		if is_instance_valid(view):
			close_view(false)
			if view.chosen.is_connected(_on_view_chosen):
				view.chosen.disconnect(_on_view_chosen)
		view = value
		_connect_view()

## Standing eye height (m) used by the estimated torso. 0: the avatar's
## [member GXDKPlayerAvatar.player_eye_height], else the [GXDKPhysicalMovementHandler]'s target,
## else the highest the head has been since the start (1.0 to 2.2 m).
@export_range(0.0, 2.5, 0.01, "suffix:m") var eye_height: float = 0.0

## Follow the avatar's bones when there is a full-body [GXDKPlayerAvatar].
@export var follow_avatar: bool = true

## Angle (degrees) the head can turn before the estimated torso follows it.
@export_range(0.0, 90.0, 1.0, "suffix:°") var torso_dead_zone: float = 30.0

## Speed (degrees per second) at which the estimated torso turns back under the head.
@export_range(0.0, 360.0, 1.0, "suffix:°/s") var torso_recenter_speed: float = 45.0

var _camera: XRCamera3D
var _origin: XROrigin3D
var _avatar: GXDKPlayerAvatar
var _skeleton: Skeleton3D
var _bones: Dictionary = {}
var _bone_positions: Dictionary = {}
var _torso_yaw: float = 0.0
var _torso_yaw_set: bool = false
var _max_head_height: float = 0.0
var _torso := Transform3D()
var _view_slot: GXDKBodySlot
var _view_hand: GXDKCollisionHand
# The GXDKBodySlot children, found again when the children change (not every frame).
var _slots: Array[GXDKBodySlot] = []
var _slots_dirty: bool = true
# Bone name -> its key in _bones ("bone:" + name), so no String is built per slot per frame.
var _bone_keys: Dictionary = {}


## The [GXDKBodyInventory] of the player [param node] belongs to (same [XROrigin3D]), or the first
## one in the tree.
static func get_for(node: Node) -> GXDKBodyInventory:
	var origin: XROrigin3D = GXDK.get_xr_origin(node) if node is Node3D else null
	for b in _all:
		if is_instance_valid(b) and origin and b._origin == origin:
			return b
	for b in _all:
		if is_instance_valid(b):
			return b
	return null


## The inventory ([member inventory]).
func get_inventory() -> GXDKInventory:
	return inventory


## The [GXDKBodySlot] children.
func get_slots() -> Array[GXDKBodySlot]:
	return _slot_list().duplicate()


## The enabled slot [param hand] is in, or null.
func get_slot_of(hand: Node3D) -> GXDKBodySlot:
	for slot in _slot_list():
		if slot.enabled and slot.has_hand(hand):
			return slot
	return null


## Torso frame in the world (origin under the head, -Z forward), as used this frame.
func get_torso_transform() -> Transform3D:
	return (_origin.global_transform if _origin else Transform3D()) * _torso


## Standing eye height used by the estimated torso.
func get_eye_height() -> float:
	if eye_height > 0.0:
		return eye_height
	if _avatar and _avatar.player_eye_height > 0.0:
		return _avatar.player_eye_height
	if _origin:
		for n in _origin.get_children():
			if n is GXDKPhysicalMovementHandler \
					and (n as GXDKPhysicalMovementHandler).player_target_eye_height > 0.0:
				return (n as GXDKPhysicalMovementHandler).player_target_eye_height
	return clampf(_max_head_height, 1.0, 2.2)


## True if the torso follows the avatar's bones now.
func is_following_avatar() -> bool:
	return follow_avatar and _avatar != null and _avatar.mode == GXDKPlayerAvatar.Mode.FULL_BODY \
		and _skeleton != null and not _bone_positions.is_empty()


## Plays [param cue_name] on [param slot]'s [GXDKCues] child (if any), on [param by]'s hand.
func play_cue(slot: GXDKBodySlot, cue_name: StringName, by: Node) -> void:
	if not slot:
		return
	for child in slot.get_children():
		if child is GXDKCues:
			(child as GXDKCues).play_named(cue_name, by)
			return


#region Store and take out
## Stores [param body] let go by [param hand] if the hand is in a slot that accepts it. Returns
## true if it was stored; false if the hand is in no slot or the slot rejected it (cue
## [constant CUE_ITEM_REJECTED], and the open view flashes the section).
func try_store(body: PhysicsBody3D, hand: GXDKCollisionHand) -> bool:
	if not inventory or not is_instance_valid(body):
		return false
	var slot := get_slot_of(hand)
	var node := GXDKInventoryItem.get_item_node(body)
	if not slot or not node:
		return false
	var item := node.get_definition(inventory)
	if not item:
		inventory.item_rejected.emit(null, &"", GXDKInventory.Reject.UNKNOWN_ITEM)
		play_cue(slot, CUE_ITEM_REJECTED, hand)
		return false
	var reason := GXDKInventory.Reject.NOT_ACCEPTED
	var rejected_section: StringName = &""
	for id in slot.sections:
		var r := inventory.can_accept(item, id, 1, body)
		if r == GXDKInventory.Reject.NONE:
			if inventory.store(body, id):
				play_cue(slot, CUE_ITEM_STORED, hand)
				return true
		elif reason == GXDKInventory.Reject.NOT_ACCEPTED or r == GXDKInventory.Reject.FULL:
			reason = r
			rejected_section = id
	inventory.item_rejected.emit(item, rejected_section, reason)
	play_cue(slot, CUE_ITEM_REJECTED, hand)
	if view and view.is_open() and rejected_section != &"":
		view.flash_section(rejected_section)
	return false


## Takes one item out of tile [param index] of [param section] at [param hand]'s position. With
## [param give] the body is put in the hand's [GXDKPickup] now; without it the caller does.
func take(section: StringName, index: int, hand: GXDKCollisionHand, slot: GXDKBodySlot,
		give: bool = true) -> PhysicsBody3D:
	if not inventory:
		return null
	var pickup := GXDKPickup.get_pickup(hand) if hand else null
	var where := hand.global_transform if hand else global_transform
	var body := inventory.take_out(section, index, pickup if give else null, where)
	if body:
		play_cue(slot if slot else _view_slot, CUE_ITEM_TAKEN, hand)
	return body
#endregion


#region View
## Opens the view with [param slot]'s sections, following [param hand].
func open_view(slot: GXDKBodySlot, hand: GXDKCollisionHand) -> bool:
	if not view or not inventory:
		return false
	if view.is_open():
		close_view(false)
	_view_slot = slot
	_view_hand = hand
	view.open(self, slot.sections, hand)
	play_cue(slot, CUE_VIEW_OPENED, hand)
	view_opened.emit(slot, hand)
	return true


## Closes the view; with [param cue], plays [constant CUE_VIEW_CLOSED].
func close_view(cue: bool = true) -> void:
	if not view or not view.is_open():
		return
	if cue:
		play_cue(_view_slot, CUE_VIEW_CLOSED, _view_hand)
	view.close()
	_view_slot = null
	_view_hand = null
	view_closed.emit()


## The slot the view was opened from (null when closed).
func get_view_slot() -> GXDKBodySlot:
	return _view_slot


## The hand that opened the view (null when closed).
func get_view_hand() -> GXDKCollisionHand:
	return _view_hand
#endregion


func _init() -> void:
	child_order_changed.connect(_on_children_changed)


func _enter_tree() -> void:
	if not Engine.is_editor_hint() and not _all.has(self):
		_all.push_back(self)


func _exit_tree() -> void:
	_all.erase(self)
	_set_skeleton(null)


func _ready() -> void:
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	# Before the slots (GXDKHandZone) measure the hands.
	process_physics_priority = -95
	_origin = GXDK.get_xr_origin(self)
	if inventory == null:
		inventory = get_node_or_null(^"GXDKInventory") as GXDKInventory
	if _origin:
		for child in _origin.get_children():
			if child is XRCamera3D and not _camera:
				_camera = child
			elif child is GXDKPlayerAvatar and not _avatar:
				_avatar = child
	_connect_view()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not get_parent() is XROrigin3D:
		warnings.append("GXDKBodyInventory must be a child of the player's XROrigin3D.")
	if not inventory and not get_node_or_null(^"GXDKInventory"):
		warnings.append("Set the inventory (or add a GXDKInventory child).")
	return warnings


func _physics_process(delta: float) -> void:
	if not _camera:
		return
	_watch_avatar()
	var cam := _camera.transform
	_max_head_height = maxf(_max_head_height, cam.origin.y)
	var forward := -cam.basis.z
	if absf(forward.y) > 0.95:
		# Looking straight down the top of the head points forward (up: backwards).
		forward = cam.basis.y * -signf(forward.y)
	var head_yaw := atan2(-forward.x, -forward.z)
	if not _torso_yaw_set:
		_torso_yaw = head_yaw
		_torso_yaw_set = true
	var diff := wrapf(head_yaw - _torso_yaw, -PI, PI)
	var dead := deg_to_rad(torso_dead_zone)
	if absf(diff) > dead:
		_torso_yaw += diff - signf(diff) * dead
		diff = signf(diff) * dead
	_torso_yaw += signf(diff) * minf(deg_to_rad(torso_recenter_speed) * delta, absf(diff))
	var torso_basis := Basis(Vector3.UP, _torso_yaw)
	_torso = Transform3D(torso_basis, cam.origin + torso_basis * Vector3(0.0, 0.0, 0.08))
	var h := get_eye_height()
	var origin_global := _origin.global_transform
	var bones := is_following_avatar()
	for slot in _slot_list():
		if slot.anchor == GXDKBodySlot.Anchor.FREE:
			continue
		var local := _torso * ((ESTIMATED[slot.anchor] as Vector3) * Vector3(1.0, h, 1.0))
		if bones:
			var p: Variant = _bone_point(slot)
			if p != null:
				local = origin_global.affine_inverse() * (p as Vector3)
		slot.global_transform = origin_global * Transform3D(torso_basis, local) * slot.offset


func _bone_point(slot: GXDKBodySlot) -> Variant:
	var role := ""
	var off := Vector3.ZERO
	if slot.anchor == GXDKBodySlot.Anchor.BONE:
		role = _bone_key(slot.bone_name)
	elif FROM_BONES.has(slot.anchor):
		role = FROM_BONES[slot.anchor][0]
		off = FROM_BONES[slot.anchor][1]
	if not _bone_positions.has(role):
		return null
	return (_bone_positions[role] as Vector3) + _origin.global_basis * (Basis(Vector3.UP, _torso_yaw)
		* off * _avatar.get_model_scale())


func _watch_avatar() -> void:
	var skel: Skeleton3D = null
	if follow_avatar and _avatar and _avatar.mode == GXDKPlayerAvatar.Mode.FULL_BODY:
		skel = _avatar.get_skeleton()
	if skel != _skeleton:
		_set_skeleton(skel)


func _set_skeleton(skel: Skeleton3D) -> void:
	if _skeleton and is_instance_valid(_skeleton) \
			and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_skeleton = skel
	_bones.clear()
	_bone_positions.clear()
	if not _skeleton:
		return
	var found := _avatar.bone_profile.resolve(_skeleton) if _avatar.bone_profile \
		else GXDKBoneProfile.detect(_skeleton)
	for role: String in ["upper_leg_l", "upper_leg_r", "chest", "upper_chest", "spine",
			"upper_arm_l", "upper_arm_r"]:
		if found.has(role):
			_bones[role] = found[role]
	if not _bones.has("upper_chest") and _bones.has("chest"):
		_bones["upper_chest"] = _bones["chest"]
	if not _bones.has("chest") and _bones.has("spine"):
		_bones["chest"] = _bones["spine"]
	for slot in _slot_list():
		if slot.anchor == GXDKBodySlot.Anchor.BONE and slot.bone_name != "":
			var i := GXDKBoneProfile.find_bone(_skeleton, slot.bone_name)
			if i >= 0:
				_bones[_bone_key(slot.bone_name)] = i
	_skeleton.skeleton_updated.connect(_on_skeleton_updated)


# The GXDKBodySlot children, in order (do not change the Array).
func _slot_list() -> Array[GXDKBodySlot]:
	if _slots_dirty:
		_slots_dirty = false
		_slots.clear()
		for child in get_children():
			if child is GXDKBodySlot:
				_slots.push_back(child)
	return _slots


func _on_children_changed() -> void:
	_slots_dirty = true


func _bone_key(bone_name: String) -> String:
	var key: Variant = _bone_keys.get(bone_name)
	if key == null:
		key = "bone:" + bone_name
		_bone_keys[bone_name] = key
	return key


# Bones are read here: outside skeleton_updated they give the rest pose (fork issue #54).
func _on_skeleton_updated() -> void:
	var g := _skeleton.global_transform
	for role: String in _bones:
		_bone_positions[role] = g * _skeleton.get_bone_global_pose(_bones[role]).origin


func _connect_view() -> void:
	if Engine.is_editor_hint() or not is_instance_valid(view):
		return
	if not view.chosen.is_connected(_on_view_chosen):
		view.chosen.connect(_on_view_chosen)


func _on_view_chosen(section: StringName, index: int, hand: GXDKCollisionHand) -> void:
	var opener := _view_hand
	var slot := _view_slot
	var target := hand if hand else opener
	if not target:
		return
	var inv_hand := GXDKInventoryHand.get_for(target)
	if inv_hand:
		inv_hand.receive(section, index, slot)
	else:
		take(section, index, target, slot)
	close_view(false)
