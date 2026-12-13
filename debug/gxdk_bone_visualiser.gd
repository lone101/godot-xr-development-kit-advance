#-------------------------------------------------------------------------------
# gxdk_bone_visualiser.gd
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
class_name GXDKBoneVisualiser
extends Node3D

## Debug class for helping us validate our hand bones

@export var show_origin_bone: bool = true:
	set(value):
		show_origin_bone = value
		_update_bones(true)

var bone_nodes: Array[Node3D]
var bone_scene: PackedScene = load("res://addons/gxdk_advance/debug/gxdk_bone.tscn")

# GXDK Advance (P48): the visuals follow the skeleton's skeleton_updated signal instead of
# polling it every frame (in the editor too); _process only runs while looking for the skeleton.
var _skeleton: Skeleton3D
var _bones_version: int = -1
var _first_child: PackedInt32Array
var _bone_poses: Array[Transform3D] = []
var _moved: PackedByteArray

func _get_skeleton() -> Skeleton3D:
	var parent = get_parent()
	while parent:
		if parent is Skeleton3D:
			return parent
		if parent is GXDKCollisionHand:
			# Debug node, let's just grab the skeleton
			return parent._hand_skeleton
		parent = parent.get_parent()

	# Didn't find anything...
	return null


func _clear_nodes():
	for bone in bone_nodes:
		remove_child(bone)
		bone.queue_free()
	bone_nodes.clear()
	_bone_poses.clear()
	_bones_version = -1


func _enter_tree():
	set_process(true)


func _exit_tree():
	# Let go of the skeleton; the visuals stay until the next one is found.
	_set_skeleton(null)


func _process(_delta):
	var skeleton: Skeleton3D = _get_skeleton()
	if not skeleton:
		_clear_nodes()
		return

	# Found: from now on the skeleton's updates drive the visuals.
	_set_skeleton(skeleton)
	set_process(false)


func _set_skeleton(skeleton: Skeleton3D) -> void:
	if skeleton == _skeleton:
		return
	if is_instance_valid(_skeleton):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
		_skeleton.tree_exiting.disconnect(_on_skeleton_exiting)
	_skeleton = skeleton
	_bones_version = -1
	if _skeleton:
		_skeleton.skeleton_updated.connect(_on_skeleton_updated)
		_skeleton.tree_exiting.connect(_on_skeleton_exiting)
		_update_bones(true)


func _on_skeleton_updated() -> void:
	_update_bones(false)


# The skeleton goes away (a hand that changes its model): look for the new one.
func _on_skeleton_exiting() -> void:
	_set_skeleton(null)
	_clear_nodes()
	if is_inside_tree():
		set_process(true)


func _update_bones(force: bool) -> void:
	var skeleton: Skeleton3D = _skeleton
	if not is_instance_valid(skeleton):
		return

	var bone_count:int = skeleton.get_bone_count()
	if bone_count == 0:
		_clear_nodes()
		return

	# The first child of each bone, found once per skeleton version instead of once per bone and
	# frame.
	if force or _bones_version != skeleton.get_version() or _first_child.size() != bone_count:
		_bones_version = skeleton.get_version()
		_first_child.resize(bone_count)
		_first_child.fill(-1)
		for bone_idx in bone_count:
			var parent_idx: int = skeleton.get_bone_parent(bone_idx)
			if parent_idx >= 0 and _first_child[parent_idx] < 0:
				_first_child[parent_idx] = bone_idx
		force = true

	# Removed bones free their visuals (they used to stay in the tree, still drawn).
	var node_count: int = bone_count + (1 if show_origin_bone else 0)
	while bone_nodes.size() > node_count:
		var extra: Node3D = bone_nodes.pop_back()
		remove_child(extra)
		extra.queue_free()
	while bone_nodes.size() < node_count:
		var bone_node: Node3D = bone_scene.instantiate()
		add_child(bone_node, false, Node.INTERNAL_MODE_BACK)
		bone_nodes.push_back(bone_node)
		force = true

	# Only the bones whose pose (or whose first child's pose) changed are written again.
	_bone_poses.resize(bone_count)
	_moved.resize(bone_count)
	for bone_idx in bone_count:
		var pose: Transform3D = skeleton.get_bone_global_pose(bone_idx)
		_moved[bone_idx] = 1 if force or pose != _bone_poses[bone_idx] else 0
		_bone_poses[bone_idx] = pose

	for bone_idx in bone_count:
		var first_child: int = _first_child[bone_idx]
		if not _moved[bone_idx] and (first_child < 0 or not _moved[first_child]):
			continue
		var bone_node: Node3D = bone_nodes[bone_idx]
		bone_node.transform = _bone_poses[bone_idx]
		if first_child >= 0:
			var bone_length = (_bone_poses[bone_idx].origin - _bone_poses[first_child].origin).length()
			bone_node.scale = Vector3(bone_length, bone_length, bone_length)
		else:
			bone_node.scale = Vector3(0.02, 0.02, 0.02)

	if show_origin_bone and (force or _moved[0]):
		# From the origin to the first bone, kept up to date as that bone moves.
		var bone_node: Node3D = bone_nodes[bone_count]
		var bone_length = _bone_poses[0].origin.length()
		bone_node.transform = Transform3D()
		bone_node.scale = Vector3(bone_length, bone_length, bone_length)
