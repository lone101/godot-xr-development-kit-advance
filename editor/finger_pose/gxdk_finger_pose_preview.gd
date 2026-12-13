#-------------------------------------------------------------------------------
# gxdk_finger_pose_preview.gd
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
extends SkeletonModifier3D

## Editor only: the live preview of the "GXDK Finger Poses" dock.
##
## The dock adds it as an internal child of the shown skeleton (nothing is saved in the scene,
## and the modifiers' poses are not stored in the skeleton) and it poses the [member sides] of
## that skeleton with the dock's rig, that is, with the game's code
## ([code]gxdk_finger_pose_rig.gd[/code]).[br]
## The rig only evaluates the fingers again when [member revision], [member closures],
## [member held] or the skeleton's bones change (fork issue #90). In between, nothing is written:
## the skin keeps the last pose and the 3D viewport has nothing to redraw. When the skeleton's
## own pose changes ([signal Skeleton3D.pose_updated], before the modifiers run) it writes the
## rotations of the last evaluation again; on a skeleton whose skin other modifiers update
## every frame, it writes them every frame, as it always did. The rig only turns bones, and a
## bone the evaluation left as it found it is not written.


#region Public variables
## The dock's rig ([code]gxdk_finger_pose_rig.gd[/code]).
var rig: RefCounted
## Sides of this skeleton it poses (0 left, 1 right).
var sides: Array[int] = []
## Closure of each finger (finger -> 0..1).
var closures := {}
## Weight of the grab pose.
var held := 0.0
## The dock's edit count: the draft, the final pose or the free preview changed.
var revision := -1
## How many times the rig has evaluated a side (the editor test counts them).
var evaluations := 0
#endregion


#region Private variables
# Per side: {"revision", "closures", "held", "version" (the skeleton's), "bones"
# (PackedInt32Array), "rotations" (Array[Quaternion])}, what the last evaluation wrote.
var _cache := {}
var _before: Array[Quaternion] = []
var _skeleton: Skeleton3D             # the skeleton whose signals it listens to
var _pose_changed := true             # the skeleton's own pose changed: write again
var _live := false                    # other modifiers update the skin every frame
var _wrote := false                   # it wrote in this update
#endregion


#region Private functions
func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		_watch(null)


func _process_modification() -> void:
	_wrote = false
	var skel := get_skeleton()
	if rig == null or skel == null or not rig.is_valid():
		return
	if skel != _skeleton:
		_watch(skel)
	var stale := false
	for s in sides:
		if rig.get_skeleton(s) == skel and _is_stale(s, skel):
			stale = true
	if not stale and not _pose_changed and not _live:
		return
	# Once anything is written the skin is made again from the skeleton's pose: every side.
	_pose_changed = false
	_wrote = true
	for s in sides:
		if rig.get_skeleton(s) != skel:
			continue
		if _is_stale(s, skel):
			_cache[s] = _evaluate(s, skel)
			continue
		var c: Dictionary = _cache[s]
		var bones: PackedInt32Array = c["bones"]
		var rotations: Array[Quaternion] = c["rotations"]
		for i in bones.size():
			skel.set_bone_pose_rotation(bones[i], rotations[i])


func _is_stale(s: int, skel: Skeleton3D) -> bool:
	var c: Dictionary = _cache.get(s, {})
	return c.is_empty() or c["revision"] != revision or c["version"] != skel.get_version() \
		or c["held"] != held or c["closures"] != closures


# Evaluates side [param s] with the rig and keeps the rotations it changed.
func _evaluate(s: int, skel: Skeleton3D) -> Dictionary:
	evaluations += 1
	var count := skel.get_bone_count()
	_before.resize(count)
	for b in count:
		_before[b] = skel.get_bone_pose_rotation(b)
	rig.evaluate(s, closures, held, skel)
	var bones := PackedInt32Array()
	var rotations: Array[Quaternion] = []
	for b in count:
		var r := skel.get_bone_pose_rotation(b)
		if r != _before[b]:
			bones.append(b)
			rotations.append(r)
	return {"revision": revision, "closures": closures, "held": held,
		"version": skel.get_version(), "bones": bones, "rotations": rotations}


func _watch(skel: Skeleton3D) -> void:
	if is_instance_valid(_skeleton):
		_skeleton.pose_updated.disconnect(_on_pose_updated)
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_skeleton = skel
	_pose_changed = true
	if skel:
		skel.pose_updated.connect(_on_pose_updated)
		skel.skeleton_updated.connect(_on_skeleton_updated)


func _on_pose_updated() -> void:
	_pose_changed = true


# The skin was made again without this modifier's rotations: something else updates it, so from
# now on it writes them every frame.
func _on_skeleton_updated() -> void:
	if not _wrote:
		_live = true
		_pose_changed = true
	_wrote = false
#endregion
