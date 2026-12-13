#-------------------------------------------------------------------------------
# legacy_collision_hand.gd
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


extends GXDKCollisionHand

## Copy of the parts of [GXDKCollisionHand] that patch P44 (fork issue #84) changed, as they were
## before it: bone names matched every frame, the skeleton found again on every
## [method get_bone_transform] and the fallback rotation rebuilt on every
## [method get_tracked_transform]. It also uses the legacy copies of the two modifiers.
## [code]test_hand_bone_tables[/code] runs it next to the current class and checks that both give
## bit for bit the same skeletons, collision shapes and transforms.

const LegacyHandModifier := preload("res://tests/hand_bone_tables/legacy_hand_modifier3d.gd")
const LegacyFingerPosesModifier := \
	preload("res://tests/hand_bone_tables/legacy_finger_poses_modifier3d.gd")


## Get our (adjusted) transform from our tracking system.
func get_tracked_transform(as_global : bool = true) -> Transform3D:
	var parent_transform : Transform3D = Transform3D()
	if as_global:
		var parent : Node3D = get_parent()
		if parent:
			parent_transform = parent.global_transform

	# Give priority to our hand tracker.
	if _hand_tracker:
		var pose : XRPose = _hand_tracker.get_pose("default")
		if pose and pose.has_tracking_data:
			return parent_transform * pose.get_adjusted_transform()

	# Check our controller tracker.
	if _controller_tracker:
		for fallback_pose_action in fallback_pose_actions:
			var pose : XRPose = _controller_tracker.get_pose(fallback_pose_action)
			if pose and pose.has_tracking_data:
				# TODO: if fallback_pose_action == "grip_pose" must adjust angle!!

				var target : Transform3D
				target.basis = Basis.from_euler(fallback_offset_rotation)
				target.origin = fallback_offset_position
				return parent_transform * pose.get_adjusted_transform() * target

	return Transform3D()


## Get the transform of the given bone local to our collision hand
func get_bone_transform(bone_name : String) -> Transform3D:
	if not _hand_mesh:
		return Transform3D()

	var skeleton : Skeleton3D = _get_skeleton_node(_hand_mesh)
	if not skeleton:
		return Transform3D()

	var bone_idx = skeleton.find_bone(bone_name)
	if bone_idx == -1:
		if not _missing_bones.has(bone_name):
			_missing_bones.push_back(bone_name)
			push_error("Bone %s is not part of the hand skeleton." % [ bone_name ])
		return Transform3D()

	var bone_transform : Transform3D = _hand_skeleton.get_bone_global_pose(bone_idx)

	var orient_to_godot : Basis = Basis.from_euler(Vector3(0.5 * PI, 0.5 * -PI, 0.0)) if hand==0 \
		else Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))
	var bone_offset : Transform3D = Transform3D(orient_to_godot, Vector3())

	return bone_transform * bone_offset


# Add modifier nodes to our hand meshes
func _add_hand_modifiers(p_hand_mesh : Node3D) -> void:
	var skeleton_node = _get_skeleton_node(p_hand_mesh)
	if not skeleton_node:
		push_error("Couldn't locate skeleton node for " + name)
		return

	# Add GXDK hand modifier
	_hand_modifier = LegacyHandModifier.new()
	_hand_modifier.keep_bone_length = keep_bone_length
	_hand_modifier.trigger_action = trigger_action
	_hand_modifier.trigger_curl = trigger_curl
	_hand_modifier.grip_action = grip_action
	_hand_modifier.grip_curl = grip_curl
	skeleton_node.add_child(_hand_modifier)

	# Add finger poses modifier
	_finger_pose_modifier = LegacyFingerPosesModifier.new()
	_update_finger_poses()
	skeleton_node.add_child(_finger_pose_modifier)


# Update our skeleton including creating missing digit collisions
func _on_skeleton_updated() -> void:
	var bone_count = _ghost_skeleton.get_bone_count()
	for i in bone_count:
		var bone_transform : Transform3D = _ghost_skeleton.get_bone_global_pose(i)
		var collision_node : CollisionShape3D
		var offset : Transform3D
		offset.origin = Vector3(0.0, 0.015, 0.0) # move to side of object

		var bone_name = _ghost_skeleton.get_bone_name(i)
		if bone_name == ("LeftHand" if hand == 0 else "RightHand"):
			offset.origin = Vector3(0.0, 0.025, 0.0) # move to side of object
			collision_node = _palm_collision_shape
		elif bone_name.contains("Proximal") or bone_name.contains("Intermediate") or \
			bone_name.contains("Distal"):
			if _digit_collision_shapes.has(bone_name):
				collision_node = _digit_collision_shapes[bone_name]
			else:
				collision_node = CollisionShape3D.new()
				collision_node.name = bone_name + "Col"
				collision_node.shape = \
					preload("res://addons/gxdk_advance/hands/gxdk_hand_digit.shape")
				collision_node.debug_color = debug_color
				add_child(collision_node, false, Node.INTERNAL_MODE_BACK)
				_digit_collision_shapes[bone_name] = collision_node

		if collision_node:
			# TODO it would require a far more complex approach,
			# but being able to check if our collision shapes
			# can move to their new locations would be interesting.

			# For now just copy our transform to our collision shape
			collision_node.transform = bone_transform * offset

		# And copy our bone transform to our hand skeleton.
		var bone_pose : Transform3D = _ghost_skeleton.get_bone_pose(i)
		_hand_skeleton.set_bone_pose(i, bone_pose)

	skeleton_updated.emit()
