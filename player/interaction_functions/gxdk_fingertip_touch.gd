#-------------------------------------------------------------------------------
# gxdk_fingertip_touch.gd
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
class_name GXDKFingertipTouch
extends GXDKPointer

## The index fingertip touches 2D UI in 3D and presses [GXDKPressButton]s.
##
## A child of a [GXDKCollisionHand] (it goes to its [code]LeftIndexTip[/code] or
## [code]RightIndexTip[/code] bone, so it follows the hand with controllers and with hand
## tracking) or of an [XRController3D] (place it with [member GXDKHandAttachment.position_offset]
## at the tip of the controller).[br][br]
## [b]With an avatar.[/b] When the player has a [GXDKPlayerAvatar] (from [code]body/[/code]) that
## draws this hand (arms or full body), the tip follows the [b]avatar's[/b] index tip, the finger
## the player sees, which can be a few centimetres from the GXDK hand's bone
## ([method GXDKPlayerAvatar.get_fingertip], read after the IK in the avatar skeleton's
## [signal Skeleton3D.skeleton_updated]). In [code]GXDK_HANDS[/code] mode, or without an avatar,
## it uses the GXDK bone.[br][br]
## [member GXDKHandAttachment.position_offset] (in the inspector) moves the touch point from the
## tip, in the tip bone's space (the GXDK bone, or the avatar's last index phalanx, whose axes
## depend on the model). Zero by default.[br][br]
## On a [GXDKUI2Din3D] it acts like a [GXDKPointer] without a ray: the panel gets focus while the
## tip is within [member hover_distance] in front of it, the press when the tip comes closer than
## [member press_distance] (or goes behind the surface) and the release when it moves back beyond
## [member release_distance]; the moves in between are mouse drags in the viewport. The
## [GXDKPressButton]s read where the tips are by themselves.[br][br]
## The panels must be on a layer of [member GXDKPointer.collision_mask] (by default layer 1 and
## [constant GXDKPhysicsLayers.UI_POINTER]). It does not draw a laser.

## Every fingertip in the tree.
static var _instances: Array[GXDKFingertipTouch] = []

## How far in front of a panel the tip gets its focus (m).
@export_range(0.0, 0.2, 0.001, "suffix:m") var hover_distance: float = 0.03
## Distance to the panel below which the tip presses (m); behind the surface it also presses.
@export_range(0.0, 0.05, 0.001, "suffix:m") var press_distance: float = 0.005
## Distance to the panel above which a press is released (m).
@export_range(0.0, 0.05, 0.001, "suffix:m") var release_distance: float = 0.012
## How far behind a panel the tip still counts as touching it (m).
@export_range(0.0, 0.2, 0.001, "suffix:m") var max_depth: float = 0.05

var _query := PhysicsShapeQueryParameters3D.new()
var _sphere := SphereShape3D.new()
# Reused result of the per-frame query (Godot 4.8, no Array or Dictionary per frame).
var _hits := _make_hits()
# Avatar whose index tip this tip follows, and the skeleton it listens to.
var _avatar: GXDKPlayerAvatar
var _avatar_skeleton: Skeleton3D


## Every [GXDKFingertipTouch] in the tree (what [GXDKPressButton] reads).
static func get_fingertips() -> Array[GXDKFingertipTouch]:
	return _instances


static func _make_hits() -> PhysicsIntersectShapeResult3D:
	var hits := PhysicsIntersectShapeResult3D.new()
	hits.max_intersections = 8
	return hits


## The panel ([GXDKUI2Din3D]'s area) the tip has its focus on, or null.
func get_touching() -> CollisionObject3D:
	return _focus_on


## True while the tip presses a panel.
func is_touch_pressed() -> bool:
	return _interacting_pressed


## The [GXDKPlayerAvatar] whose index tip this tip follows right now, or null (no avatar, its
## [code]GXDK_HANDS[/code] mode or not under a [GXDKCollisionHand]).
func get_followed_avatar() -> GXDKPlayerAvatar:
	if _avatar and is_instance_valid(_avatar) and _avatar_tip() != null:
		return _avatar
	return null


func _init() -> void:
	# The tip stays on its bone, also with hand tracking.
	follow_hand_aim = false
	show_laser = false
	collision_mask = GXDKPhysicsLayers.WORLD | GXDKPhysicsLayers.UI_POINTER
	collide_with_areas = true
	collide_with_bodies = false


func _enter_tree() -> void:
	# GXDKPointer puts its own offset (the laser's); the tip keeps the user's.
	var user_offset := position_offset
	super()
	if _xr_collision_hand:
		bone_name = "LeftIndexTip" if _xr_collision_hand.hand == 0 else "RightIndexTip"
	position_offset = user_offset
	if not Engine.is_editor_hint():
		if not _instances.has(self):
			_instances.push_back(self)
		_find_avatar()


func _exit_tree() -> void:
	_instances.erase(self)
	_listen_to(null)
	_avatar = null
	super()


func _validate_property(property) -> void:
	super(property)
	# GXDKPointer hides it: on the tip it is the user's adjustment.
	if property.name == "position_offset":
		property.usage = PROPERTY_USAGE_DEFAULT


func _ready() -> void:
	super()
	if _raycast:
		_raycast.enabled = false


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# The avatar changes its skeleton when its mode or model changes.
	var skel: Skeleton3D = _avatar.get_skeleton() \
		if _avatar and is_instance_valid(_avatar) else null
	if skel != _avatar_skeleton:
		_listen_to(skel)
	if not enabled:
		_released()
		_loose_focus()
		return
	var tip := global_position
	var best: Area3D
	var best_point := Vector3()
	var best_z := INF
	_sphere.radius = maxf(hover_distance, max_depth)
	_query.shape = _sphere
	_query.transform = Transform3D(Basis(), tip)
	_query.collision_mask = collision_mask
	_query.collide_with_areas = true
	_query.collide_with_bodies = false
	# The closest panel wins, so a repeated area (one result per shape) changes nothing.
	get_world_3d().direct_space_state.intersect_shape_into(_query, _hits)
	for i in _hits.get_intersection_count():
		var area := _hits.get_collider(i) as Area3D
		if not area or not area.has_method("_xr_pointer_input") or not "display_size" in area:
			continue
		var size: Vector2 = area.display_size
		var local := area.global_transform.affine_inverse() * tip
		if absf(local.x) > size.x * 0.5 or absf(local.y) > size.y * 0.5:
			continue
		if local.z > hover_distance or local.z < -max_depth:
			continue
		if absf(local.z) < absf(best_z):
			best = area
			best_z = local.z
			best_point = area.global_transform * Vector3(local.x, local.y, 0.0)
	if not best:
		_released()
		_loose_focus()
		return
	if best != _focus_on:
		_released()
	_focus(best, best_point)
	if _interacting_point != best_point:
		_moved(best_point)
	if not _interacting_pressed and best_z <= press_distance:
		_pressed()
	elif _interacting_pressed and best_z > release_distance:
		_released()


# Places the tip on the avatar's index tip if there is one, otherwise on the GXDK bone.
func _on_skeleton_updated() -> void:
	var tip: Variant = _avatar_tip()
	if tip == null:
		super()
		return
	global_transform = (tip as Transform3D) \
		* Transform3D(Basis.from_euler(rotation_offset), position_offset)


# Index tip of the avatar that draws this hand (world), or null.
func _avatar_tip() -> Variant:
	if not _avatar or not is_instance_valid(_avatar) or not _xr_collision_hand:
		return null
	var side := _xr_collision_hand.hand
	if _avatar.get_node_or_null(_avatar.left_hand_path if side == 0 else _avatar.right_hand_path) \
			!= _xr_collision_hand:
		return null
	return _avatar.get_fingertip(side, 1)


# The player's GXDKPlayerAvatar: under the hand's parent (the XROrigin3D).
func _find_avatar() -> void:
	_avatar = null
	if not _xr_collision_hand or not _xr_collision_hand.get_parent():
		return
	for n in _xr_collision_hand.get_parent().find_children("*", "GXDKPlayerAvatar", true, false):
		_avatar = n as GXDKPlayerAvatar
		return


func _listen_to(skel: Skeleton3D) -> void:
	if _avatar_skeleton and is_instance_valid(_avatar_skeleton) \
			and _avatar_skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_avatar_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_avatar_skeleton = skel
	if skel:
		skel.skeleton_updated.connect(_on_skeleton_updated)
