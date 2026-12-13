#-------------------------------------------------------------------------------
# test_bone_visualiser.gd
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

## Headless test of [GXDKBoneVisualiser] (fork issue #90, patch P48): one visual per bone plus the
## origin one, sized to the bone's first child; the count stays put while the skeleton does not
## change (before, the origin visual was dropped from the list and made again every other frame,
## leaving one more node each time); a skeleton that loses bones frees their visuals (before, they
## stayed in the tree, still drawn); only the bones whose pose changed are written again; the
## origin visual follows the first bone; and it does not process frames once it has its skeleton.
## Usage: [code]res://tests/test_bone_visualiser.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var skel := Skeleton3D.new()
	add_child(skel)
	_build_bones(skel, 6)
	var vis := GXDKBoneVisualiser.new()
	skel.add_child(vis)
	await Bench.process_frames(get_tree(), 3)

	_expect(_visuals(vis) == 7, "6 bones and the origin: %d visuals" % _visuals(vis))
	_expect(not vis.is_processing(), "it stops processing frames once it has the skeleton")
	_check_sizes(vis, skel, "at start")

	# Still skeleton: the count does not grow (the origin visual is not made again).
	var orphans_before := _orphans()
	await Bench.process_frames(get_tree(), 20)
	_expect(_visuals(vis) == 7, "20 frames later still 7 visuals (%d)" % _visuals(vis))
	_expect(vis.get_child_count(true) == 7, "and 7 children in the tree (%d)"
		% vis.get_child_count(true))

	# A bone that moves is written again; one whose pose (and first child's) did not is not.
	var tip: Node3D = vis.bone_nodes[5]
	var tampered := Transform3D(Basis(), Vector3(9.0, 9.0, 9.0))
	tip.transform = tampered
	# (bone 5 hangs from bone 1: turning bone 3 moves bones 3 and 4 only.)
	skel.set_bone_pose_rotation(3, Quaternion(Vector3.FORWARD, 0.4))
	await Bench.process_frames(get_tree(), 2)
	_expect(tip.transform == tampered, "an unchanged bone is not written again")
	_check_sizes(vis, skel, "after bone 3 turned", [5])

	# The origin visual follows the first bone.
	skel.set_bone_pose_position(0, Vector3(0.0, 0.3, 0.0))
	await Bench.process_frames(get_tree(), 2)
	var origin: Node3D = vis.bone_nodes[6]
	_expect(is_equal_approx(origin.scale.x, 0.3),
		"the origin visual follows bone 0 (scale %.3f, expected 0.300)" % origin.scale.x)

	# Fewer bones: their visuals are freed, nothing is left behind.
	var old: Array[WeakRef] = []
	for n: Node3D in vis.bone_nodes:
		old.append(weakref(n))
	skel.clear_bones()
	_build_bones(skel, 2)
	await Bench.process_frames(get_tree(), 3)
	var alive := 0
	for w in old:
		if w.get_ref() != null:
			alive += 1
	_expect(_visuals(vis) == 3, "2 bones and the origin: %d visuals" % _visuals(vis))
	_expect(vis.get_child_count(true) == 3, "and 3 children in the tree (%d)"
		% vis.get_child_count(true))
	_expect(alive == 3, "the 4 visuals no longer needed were freed (%d of 7 left)" % alive)
	_expect(_orphans() <= orphans_before, "no orphan nodes (%d, %d before)"
		% [_orphans(), orphans_before])
	_check_sizes(vis, skel, "after losing bones")

	# Without the origin visual, and no bones at all.
	vis.show_origin_bone = false
	await Bench.process_frames(get_tree(), 2)
	_expect(vis.get_child_count(true) == 2, "without the origin visual: 2 children (%d)"
		% vis.get_child_count(true))
	skel.clear_bones()
	await Bench.process_frames(get_tree(), 2)
	_expect(vis.get_child_count(true) == 0, "no bones, no visuals (%d)" % vis.get_child_count(true))

	# Moved under another skeleton: it follows that one.
	var other := Skeleton3D.new()
	add_child(other)
	_build_bones(other, 4)
	vis.reparent(other, false)
	await Bench.process_frames(get_tree(), 3)
	_expect(vis.get_child_count(true) == 4, "under a 4-bone skeleton: 4 visuals (%d)"
		% vis.get_child_count(true))
	_expect(not vis.is_processing(), "and it stops processing again")
	_check_sizes(vis, other, "on the other skeleton")
	other.queue_free()
	skel.queue_free()
	await Bench.process_frames(get_tree(), 2)
	_expect(_orphans() <= orphans_before, "no orphan nodes at the end (%d, %d before)"
		% [_orphans(), orphans_before])

	Bench.finish(get_tree(), "bone_visualiser", _failures)


# A chain of [param count] bones 0.1 m apart, with a side branch on bone 1 if there are enough.
func _build_bones(skel: Skeleton3D, count: int) -> void:
	for i in count:
		skel.add_bone("b%d" % i)
		var parent := i - 1
		if count > 4 and i == count - 1:
			parent = 1
		if i > 0:
			skel.set_bone_parent(i, parent)
		skel.set_bone_rest(i, Transform3D(Basis(), Vector3(0.0, 0.1 + 0.01 * i, 0.0)))
	skel.reset_bone_poses()


func _visuals(vis: GXDKBoneVisualiser) -> int:
	return vis.bone_nodes.size()


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


# Each bone's visual is at its pose, scaled to its first child (0.02 without children), as the
# visualiser always drew them. [param skip]: bones not checked.
func _check_sizes(vis: GXDKBoneVisualiser, skel: Skeleton3D, when: String, skip := []) -> void:
	var wrong: Array[int] = []
	for b in skel.get_bone_count():
		if b in skip:
			continue
		var child := -1
		for c in skel.get_bone_count():
			if skel.get_bone_parent(c) == b:
				child = c
				break
		var pose := skel.get_bone_global_pose(b)
		var length := 0.02
		if child >= 0:
			length = pose.origin.distance_to(skel.get_bone_global_pose(child).origin)
		var node: Node3D = vis.bone_nodes[b]
		if not node.position.is_equal_approx(pose.origin) \
				or not node.scale.is_equal_approx(Vector3(length, length, length)) \
				or not node.quaternion.is_equal_approx(pose.basis.get_rotation_quaternion()):
			wrong.append(b)
	_expect(wrong.is_empty(), "%s every visual has its bone's pose and length (wrong: %s)"
		% [when, wrong])


func _expect(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
