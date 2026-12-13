#-------------------------------------------------------------------------------
# gxdk_finger_poses_modifier3d.gd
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
class_name GXDKFingerPosesModifier3D
extends SkeletonModifier3D

## GXDK Finger pose modifier Script
##
## This script applies finger positioning based on an GXDKFingerPoses resource.
## This should be placed behind our XRHandModifier3D and/or GXDKHandModifier3D node.

## Base pose data for our fingers
@export var finger_poses: GXDKFingerPoses:
	set(value):
		finger_poses = value

## Open pose data for our fingers,
## Set these for adjusting finger position
## based on trigger input (index finger only)
## and/or grip input (little, ring and middle fingers)
@export var open_finger_poses: GXDKFingerPoses:
	set(value):
		open_finger_poses = value

## Action to use to animate index finger[br]
## [b]Note[/b]: This requires [member finger_poses] and [member open_finger_poses] to be set with an index finger pose!
@export var trigger_action: String = "trigger"

## Action to use to animate bottom 3 fingers[br]
## [b]Note[/b]: This requires [member finger_poses] and [member open_finger_poses] to be set with little, ring, and/or middle finger poses!
@export var grip_action: String = "grip"

## Editor only, test trigger value
@export_range(0.0, 1.0, 0.01) var test_trigger: float = 1.0

## Editor only, test grip value
@export_range(0.0, 1.0, 0.01) var test_grip: float = 1.0

# GXDK Advance (P44): what each bone is (and our parent controller) is found when the skeleton
# (or the tree) changes, not by matching every bone's name every frame (fork issue #84).
enum _Bone {
	NONE,
	THUMB_METACARPAL,
	THUMB_PROXIMAL,
	THUMB_DISTAL,
	INDEX_PROXIMAL,
	INDEX_INTERMEDIATE,
	INDEX_DISTAL,
	MIDDLE_PROXIMAL,
	MIDDLE_INTERMEDIATE,
	MIDDLE_DISTAL,
	RING_PROXIMAL,
	RING_INTERMEDIATE,
	RING_DISTAL,
	LITTLE_PROXIMAL,
	LITTLE_INTERMEDIATE,
	LITTLE_DISTAL,
}

# Bone name without its "Left" or "Right" prefix -> _Bone.
const _BONE_ROLES := {
	"ThumbMetacarpal": _Bone.THUMB_METACARPAL,
	"ThumbProximal": _Bone.THUMB_PROXIMAL,
	"ThumbDistal": _Bone.THUMB_DISTAL,
	"IndexProximal": _Bone.INDEX_PROXIMAL,
	"IndexIntermediate": _Bone.INDEX_INTERMEDIATE,
	"IndexDistal": _Bone.INDEX_DISTAL,
	"MiddleProximal": _Bone.MIDDLE_PROXIMAL,
	"MiddleIntermediate": _Bone.MIDDLE_INTERMEDIATE,
	"MiddleDistal": _Bone.MIDDLE_DISTAL,
	"RingProximal": _Bone.RING_PROXIMAL,
	"RingIntermediate": _Bone.RING_INTERMEDIATE,
	"RingDistal": _Bone.RING_DISTAL,
	"LittleProximal": _Bone.LITTLE_PROXIMAL,
	"LittleIntermediate": _Bone.LITTLE_INTERMEDIATE,
	"LittleDistal": _Bone.LITTLE_DISTAL,
}

# _Bone of each bone of the skeleton, and the skeleton (and version) it was built for.
var _bone_roles: PackedInt32Array
var _bone_roles_skeleton: int = 0
var _bone_roles_version: int = -1

# Our parent controller, found again when we enter or leave the tree.
var _parent_controller: Node
var _parent_found: bool = false



# Adjust properties as needed
func _validate_property(property):
	if property.name in [ "test_trigger", "test_grip" ]:
		if not finger_poses or not open_finger_poses:
			property.usage = PROPERTY_USAGE_NONE
		else:
			property.usage = PROPERTY_USAGE_EDITOR


# Update our finger poses.
func _process_modification() -> void:
	if not finger_poses:
		return

	var skeleton: Skeleton3D = get_skeleton()
	if not skeleton:
		return

	# Find our parent controller
	var parent = _get_parent_controller()

	# Check if we have an active hand tracker,
	# if so, we don't need our fallback!
	var tracker: XRControllerTracker
	var hand: int = 0
	if not parent:
		# For debugging only
		hand = 0 if (skeleton.find_bone("LeftHand") >= 0) else 1
	elif parent is XRNode3D:
		var xr_parent: XRNode3D = parent
		if not xr_parent.tracker in [ "left_hand", "right_hand" ]:
			return

		hand = 1 if xr_parent.tracker == "right_hand" else 0
		tracker = XRServer.get_tracker(xr_parent.tracker)
	elif parent is GXDKCollisionHand:
		var xr_parent: GXDKCollisionHand = parent
		hand = xr_parent.hand
		tracker = XRServer.get_tracker("left_hand" if xr_parent.hand == 0 else "right_hand")
	elif parent is GXDKGrabPoint:
		## Prioritise left hand
		hand = 0 if parent.left_hand else 1

	var trigger: float = 1.0
	var grip: float = 1.0

	# Check our tracker for trigger and grip values
	if tracker:
		var trigger_value : Variant = tracker.get_input(trigger_action)
		if trigger_value:
			trigger = trigger_value
		else:
			trigger = 0.0

		var grip_value : Variant = tracker.get_input(grip_action)
		if grip_value:
			grip = grip_value
		else:
			grip = 0.0
	elif Engine.is_editor_hint():
		trigger = test_trigger
		grip = test_grip

	# Now position bones
	_update_bone_roles(skeleton)
	var bone_count = skeleton.get_bone_count()
	for i in bone_count:
		# We animate based on the bone's role (GXDK Advance, P44: from its name, see _update_bone_roles).
		var role : int = _bone_roles[i]
		if role == _Bone.NONE:
			# Don't update our pose
			continue

		var t : Transform3D = skeleton.get_bone_rest(i)
		if finger_poses.thumb_enabled and role == _Bone.THUMB_METACARPAL:
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), finger_poses.thumb_spread)
			t.basis = t.basis.rotated(Vector3(0.0, 0.0, 1.0), finger_poses.thumb_metacarpal_curl * (1.0 if hand == 1 else -1.0))
			# GXDK Advance (P35): twist about the metacarpal's own axis (positive: pad to fingers).
			var twist: float = finger_poses.thumb_metacarpal_twist * (1.0 if hand == 1 else -1.0)
			t.basis = t.basis * Basis(Vector3(0.0, -1.0, 0.0), twist)
		elif finger_poses.thumb_enabled and role == _Bone.THUMB_PROXIMAL:
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), finger_poses.thumb_proximal_curl)
		elif finger_poses.thumb_enabled and role == _Bone.THUMB_DISTAL:
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), finger_poses.thumb_distal_curl)

		elif finger_poses.index_enabled and role == _Bone.INDEX_PROXIMAL:
			var spread: float = finger_poses.index_spread
			var curl: float = finger_poses.index_proximal_curl
			if open_finger_poses and open_finger_poses.index_enabled:
				spread = lerp(open_finger_poses.index_spread, spread, trigger)
				curl = lerp(open_finger_poses.index_proximal_curl, curl, trigger)

			t.basis = t.basis.rotated(Vector3(0.0, 0.0, 1.0), spread * (1.0 if hand == 1 else -1.0))
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.index_enabled and role == _Bone.INDEX_INTERMEDIATE:
			var curl: float = finger_poses.index_intermediate_curl
			if open_finger_poses and open_finger_poses.index_enabled:
				curl = lerp(open_finger_poses.index_intermediate_curl, curl, trigger)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.index_enabled and role == _Bone.INDEX_DISTAL:
			var curl: float = finger_poses.index_distal_curl
			if open_finger_poses and finger_poses.index_enabled:
				curl = lerp(open_finger_poses.index_distal_curl, curl, trigger)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)

		elif finger_poses.middle_enabled and role == _Bone.MIDDLE_PROXIMAL:
			var spread: float = finger_poses.middle_spread
			var curl: float = finger_poses.middle_proximal_curl
			if open_finger_poses and finger_poses.middle_enabled:
				spread = lerp(open_finger_poses.middle_spread, spread, grip)
				curl = lerp(open_finger_poses.middle_proximal_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(0.0, 0.0, 1.0), spread * (1.0 if hand == 1 else -1.0))
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.middle_enabled and role == _Bone.MIDDLE_INTERMEDIATE:
			var curl: float = finger_poses.middle_intermediate_curl
			if open_finger_poses and finger_poses.middle_enabled:
				curl = lerp(open_finger_poses.middle_intermediate_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.middle_enabled and role == _Bone.MIDDLE_DISTAL:
			var curl: float = finger_poses.middle_distal_curl
			if open_finger_poses and finger_poses.middle_enabled:
				curl = lerp(open_finger_poses.middle_distal_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)

		elif finger_poses.ring_enabled and role == _Bone.RING_PROXIMAL:
			var spread: float = finger_poses.ring_spread
			var curl: float = finger_poses.ring_proximal_curl
			if open_finger_poses and finger_poses.ring_enabled:
				spread = lerp(open_finger_poses.ring_spread, spread, grip)
				curl = lerp(open_finger_poses.ring_proximal_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(0.0, 0.0, 1.0), spread * (1.0 if hand == 1 else -1.0))
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.ring_enabled and role == _Bone.RING_INTERMEDIATE:
			var curl: float = finger_poses.ring_intermediate_curl
			if open_finger_poses and finger_poses.ring_enabled:
				curl = lerp(open_finger_poses.ring_intermediate_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.ring_enabled and role == _Bone.RING_DISTAL:
			var curl: float = finger_poses.ring_distal_curl
			if open_finger_poses and finger_poses.ring_enabled:
				curl = lerp(open_finger_poses.ring_distal_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)

		elif finger_poses.little_enabled and role == _Bone.LITTLE_PROXIMAL:
			var spread: float = finger_poses.little_spread
			var curl: float = finger_poses.little_proximal_curl
			if open_finger_poses and finger_poses.little_enabled:
				spread = lerp(open_finger_poses.little_spread, spread, grip)
				curl = lerp(open_finger_poses.little_proximal_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(0.0, 0.0, 1.0), spread * (1.0 if hand == 1 else -1.0))
			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.little_enabled and role == _Bone.LITTLE_INTERMEDIATE:
			var curl: float = finger_poses.little_intermediate_curl
			if open_finger_poses and finger_poses.little_enabled:
				curl = lerp(open_finger_poses.little_intermediate_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)
		elif finger_poses.little_enabled and role == _Bone.LITTLE_DISTAL:
			var curl: float = finger_poses.little_distal_curl
			if open_finger_poses and finger_poses.little_enabled:
				curl = lerp(open_finger_poses.little_distal_curl, curl, grip)

			t.basis = t.basis.rotated(Vector3(1.0, 0.0, 0.0), curl)

		else:
			# Don't update our pose
			continue

		skeleton.set_bone_pose(i, t)


# GXDK Advance (P44): our parent controller changes only when we are moved in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_EXIT_TREE \
			or what == NOTIFICATION_PARENTED or what == NOTIFICATION_UNPARENTED:
		_parent_found = false


# GXDK Advance (P44): the nearest XRNode3D, GXDKCollisionHand or GXDKGrabPoint above us (or null).
func _get_parent_controller() -> Node:
	if not _parent_found:
		var parent = get_parent()
		while parent and not parent is XRNode3D and not parent is GXDKCollisionHand and not parent is GXDKGrabPoint:
			parent = parent.get_parent()
		_parent_controller = parent
		_parent_found = true

	return _parent_controller


# GXDK Advance (P44): rebuilds the _Bone of every bone when the skeleton or its bones change
# (Skeleton3D.get_version() counts every added or renamed bone).
func _update_bone_roles(skeleton: Skeleton3D) -> void:
	if skeleton.get_instance_id() == _bone_roles_skeleton \
			and skeleton.get_version() == _bone_roles_version:
		return

	_bone_roles_skeleton = skeleton.get_instance_id()
	_bone_roles_version = skeleton.get_version()
	_bone_roles.resize(skeleton.get_bone_count())
	for i in skeleton.get_bone_count():
		var bone_name : String = skeleton.get_bone_name(i)
		var role : int = _Bone.NONE
		for prefix in [ "Left", "Right" ]:
			if bone_name.begins_with(prefix):
				role = _BONE_ROLES.get(bone_name.substr(prefix.length()), _Bone.NONE)
				break
		_bone_roles[i] = role
