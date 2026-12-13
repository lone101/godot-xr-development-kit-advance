#-------------------------------------------------------------------------------
# gxdk_hand_modifier3d.gd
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
class_name GXDKHandModifier3D
extends SkeletonModifier3D

## GXDK Hand modifier Script
##
## This script applies hand/finger positioning
## If hand tracking is available, we'll apply our tracking data.
## If hand tracking is not available we fallback to trigger/grip input.
## Note: you should position your hand mesh using the palm pose.
## Note: do not combine this with the XRHandModifier3D node.

@export_group("Hand tracking")

## If true we don't use hand tracking data directly but attempt
## to keep our hand mesh dimensions and only apply rotations.
##
## This is important if we use the pose system when picking items
## up or if we're using a fixed sized avatar.
@export var keep_bone_length: bool = true

@export_group("Fallback")

## Action to use to animate index finger
@export var trigger_action : String = "trigger"

## Degrees to which to curl our index finger.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var trigger_curl : float = deg_to_rad(45.0)

## Action to use to animate bottom 3 fingers
@export var grip_action : String = "grip"

## Degrees to which to curl our bottom 3 fingers.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var grip_curl : float = deg_to_rad(70.0)


var _bone_names: PackedStringArray = [
	"Palm",
	"Hand",
	"ThumbMetacarpal",
	"ThumbProximal",
	"ThumbDistal",
	"ThumbTip",
	"IndexMetacarpal",
	"IndexProximal",
	"IndexIntermediate",
	"IndexDistal",
	"IndexTip",
	"MiddleMetacarpal",
	"MiddleProximal",
	"MiddleIntermediate",
	"MiddleDistal",
	"MiddleTip",
	"RingMetacarpal",
	"RingProximal",
	"RingIntermediate",
	"RingDistal",
	"RingTip",
	"LittleMetacarpal",
	"LittleProximal",
	"LittleIntermediate",
	"LittleDistal",
	"LittleTip",
]

var _fixed_position_bones: PackedStringArray = [
	"Palm",
	"Hand",
	"IndexMetacarpal",
	"MiddleMetacarpal",
	"RingMetacarpal",
	"LittleMetacarpal",
]

# GXDK Advance (P44): bone indices and roles are found when the skeleton (or the tree) changes,
# not by building and matching bone names every frame (fork issue #84).
enum _FallbackBone { NONE, LEFT_HAND, RIGHT_HAND, INDEX_CURL, INDEX_PROXIMAL, GRIP }

# For each of _bone_names: true if it is one of _fixed_position_bones.
var _fixed_position: Array[bool] = []

# Skeleton bone of each of _bone_names with the "Left" and the "Right" prefix (-1 if missing),
# and of the MiddleMetacarpal bone.
var _left_bones: PackedInt32Array
var _right_bones: PackedInt32Array
var _left_middle_metacarpal: int = -1
var _right_middle_metacarpal: int = -1

# _FallbackBone of each bone of the skeleton.
var _fallback_bones: PackedInt32Array

# Skeleton (and its version) the tables above were built for.
var _tables_skeleton: int = 0
var _tables_version: int = -1

# Our parent controller, found again when we enter or leave the tree.
var _parent_controller: Node
var _parent_found: bool = false

func _update_on_hand_tracker(skeleton: Skeleton3D, hand_tracker: XRHandTracker) -> void:
	# GXDK Advance (P44): bones from the tables, see _update_tables.
	_update_tables(skeleton)
	var is_left : bool = hand_tracker.hand == XRHandTracker.TRACKER_HAND_LEFT
	var bones : PackedInt32Array = _left_bones if is_left else _right_bones

	var joint: int = 0
	var middle_metacarpal_id: int = _left_middle_metacarpal if is_left else _right_middle_metacarpal
	var inv_root_transform: Transform3D = hand_tracker.get_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM).inverse()
	for bone in _bone_names.size():
		var flags = hand_tracker.get_hand_joint_flags(joint)
		if flags == 0:
			# No tracking data for this joint.
			continue

		var bone_idx = bones[bone]
		if bone_idx >= 0:
			var joint_transform: Transform3D
			if keep_bone_length and _fixed_position[bone] and middle_metacarpal_id >= 0:
				# We offset our palm and wrist bones from our MiddleMetacarpal bone
				joint_transform = inv_root_transform * hand_tracker.get_hand_joint_transform(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_METACARPAL).orthonormalized()

				var bone_transform: Transform3D = skeleton.get_bone_global_rest(bone_idx)
				var metacarpal_transform: Transform3D = skeleton.get_bone_global_rest(middle_metacarpal_id)
				var offset_transform = metacarpal_transform.inverse() * bone_transform

				joint_transform = joint_transform * offset_transform
			else:
				joint_transform = inv_root_transform * hand_tracker.get_hand_joint_transform(joint)
				if keep_bone_length:
					# Make sure we remove any scaling info
					joint_transform = joint_transform.orthonormalized()

			var parent_idx = skeleton.get_bone_parent(bone_idx)
			if parent_idx >= 0:
				var parent_transform: Transform3D = skeleton.get_bone_global_pose(parent_idx)
				joint_transform = parent_transform.inverse() * joint_transform

			if keep_bone_length and not _fixed_position[bone]:
				# Keep positioning so we retain bone length
				skeleton.set_bone_pose_rotation(bone_idx, joint_transform.basis.get_rotation_quaternion())
			else:
				skeleton.set_bone_pose(bone_idx, joint_transform)

		joint += 1


func _update_on_fallback(skeleton: Skeleton3D, tracker : XRControllerTracker) -> void:
	var trigger : float = 0.0
	var grip : float = 0.0

	# Check our tracker for trigger and grip values
	if tracker:
		var trigger_value : Variant = tracker.get_input(trigger_action)
		if trigger_value:
			trigger = trigger_value

		var grip_value : Variant = tracker.get_input(grip_action)
		if grip_value:
			grip = grip_value

	# Now position bones
	_update_tables(skeleton)
	var bone_count = skeleton.get_bone_count()
	for i in bone_count:
		var t : Transform3D = skeleton.get_bone_rest(i)

		# We animate based on the bone's role (GXDK Advance, P44: from its name, see _update_tables).
		# For now just hardcoded values but we should
		# replace this with an open/closed pose system.
		var role : int = _fallback_bones[i]
		if role == _FallbackBone.LEFT_HAND:
			# Offset to center our palm
			t.origin += Vector3(-0.015, 0.0, 0.04)
		elif role == _FallbackBone.RIGHT_HAND:
			# Offset to center our palm
			t.origin += Vector3(0.015, 0.0, 0.04)
		elif role == _FallbackBone.INDEX_CURL:
			var r : Transform3D
			t = t * r.rotated(Vector3(1.0, 0.0, 0.0), trigger_curl * trigger)
		elif role == _FallbackBone.INDEX_PROXIMAL:
			var r : Transform3D
			t = t * r.rotated(Vector3(1.0, 0.0, 0.0), deg_to_rad(20.0) * trigger)
		elif role == _FallbackBone.GRIP:
			var r : Transform3D
			t = t * r.rotated(Vector3(1.0, 0.0, 0.0), grip_curl * grip)

		skeleton.set_bone_pose(i, t)


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if !skeleton:
		return

	# Find our parent controller
	var parent = _get_parent_controller()
	if !parent:
		return

	# Check if we have an active hand tracker,
	# if so, we don't need our fallback!
	var tracker: XRControllerTracker
	if parent is XRNode3D:
		var xr_parent: XRNode3D = parent
		if not xr_parent.tracker in [ "left_hand", "right_hand" ]:
			return

		tracker = XRServer.get_tracker(xr_parent.tracker)
	elif parent is GXDKCollisionHand:
		var collision_hand : GXDKCollisionHand = parent

		# See if we're using a hand tracker
		var hand_tracker: XRHandTracker = collision_hand.get_hand_tracker()
		if hand_tracker:
			_update_on_hand_tracker(skeleton, hand_tracker)
			return

		tracker = XRServer.get_tracker("left_hand" if collision_hand.hand == 0 else "right_hand")

	_update_on_fallback(skeleton, tracker)


# GXDK Advance (P44): our parent controller changes only when we are moved in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_EXIT_TREE \
			or what == NOTIFICATION_PARENTED or what == NOTIFICATION_UNPARENTED:
		_parent_found = false


# GXDK Advance (P44): the nearest XRNode3D or GXDKCollisionHand above us (or null).
func _get_parent_controller() -> Node:
	if not _parent_found:
		var parent = get_parent()
		while parent and not parent is XRNode3D and not parent is GXDKCollisionHand:
			parent = parent.get_parent()
		_parent_controller = parent
		_parent_found = true

	return _parent_controller


# GXDK Advance (P44): rebuilds the bone tables when the skeleton or its bones change
# (Skeleton3D.get_version() counts every added or renamed bone).
func _update_tables(skeleton: Skeleton3D) -> void:
	if skeleton.get_instance_id() == _tables_skeleton and skeleton.get_version() == _tables_version:
		return

	_tables_skeleton = skeleton.get_instance_id()
	_tables_version = skeleton.get_version()

	_fixed_position.resize(_bone_names.size())
	_left_bones.resize(_bone_names.size())
	_right_bones.resize(_bone_names.size())
	for bone in _bone_names.size():
		_fixed_position[bone] = _bone_names[bone] in _fixed_position_bones
		_left_bones[bone] = skeleton.find_bone("Left" + _bone_names[bone])
		_right_bones[bone] = skeleton.find_bone("Right" + _bone_names[bone])
	_left_middle_metacarpal = skeleton.find_bone("LeftMiddleMetacarpal")
	_right_middle_metacarpal = skeleton.find_bone("RightMiddleMetacarpal")

	_fallback_bones.resize(skeleton.get_bone_count())
	for i in skeleton.get_bone_count():
		var bone_name : String = skeleton.get_bone_name(i)
		var suffix : String = ""
		if bone_name.begins_with("Left"):
			suffix = bone_name.substr(4)
		elif bone_name.begins_with("Right"):
			suffix = bone_name.substr(5)

		var role : int = _FallbackBone.NONE
		if suffix == "Hand":
			role = _FallbackBone.LEFT_HAND if bone_name.begins_with("Left") else _FallbackBone.RIGHT_HAND
		elif suffix in [ "IndexDistal", "IndexIntermediate" ]:
			role = _FallbackBone.INDEX_CURL
		elif suffix == "IndexProximal":
			role = _FallbackBone.INDEX_PROXIMAL
		elif suffix in [ "MiddleDistal", "MiddleIntermediate", "MiddleProximal",
				"RingDistal", "RingIntermediate", "RingProximal",
				"LittleDistal", "LittleIntermediate", "LittleProximal" ]:
			role = _FallbackBone.GRIP
		_fallback_bones[i] = role
