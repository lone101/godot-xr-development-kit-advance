#-------------------------------------------------------------------------------
# test_hand_bone_tables.gd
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

## Headless test of the hands' bone tables (patch P44, fork issue #84): the hand scripts look
## bones up in tables built when the skeleton or the hand mesh changes instead of matching bone
## names every frame, and that must not change a single bit of what they produce.[br]
## Each [GXDKCollisionHand] (left and right) runs next to a copy of the code as it was before the
## patch ([code]tests/hand_bone_tables/[/code]: the legacy hand and its two legacy modifiers), with
## the same trackers; so does a hand model on an [XRController3D] with a [GXDKHandModifier3D] and a
## [GXDKFingerPosesModifier3D] next to their legacy copies. In every case the ghost skeleton (after
## the modifiers), the hand skeleton, the palm and digit collision shapes,
## [method GXDKCollisionHand.get_bone_transform] of every bone (and of a missing one) and
## [method GXDKCollisionHand.get_tracked_transform] must be exactly equal (==, not approximately).
## Cases: controller trigger and grip without finger poses; with finger poses and open finger poses;
## a fallback offset (changed twice); hand tracking with and without
## [member GXDKCollisionHand.keep_bone_length], and with a joint without tracking data; the hand
## mesh swapped at runtime ([member GXDKCollisionHand.alternative_hand_scene], with the other
## hand's bones) and back; bones renamed at runtime (the tables must be rebuilt).[br]
## It also times the hand scripts, current against legacy, and prints the microseconds per call
## (lines [code]timing ...[/code]); the timings do not fail the test.[br]
## Its log has expected errors: [code]Bone NoSuchBone is not part of the hand skeleton[/code] (a
## missing bone on purpose, once per hand and mesh) and [code]Skin bind ... has no bone by that
## name[/code] (after the bones are renamed).[br]
## Usage: [code]res://tests/test_hand_bone_tables.tscn[/code]; with
## [code]-- <file>[/code] it also writes every snapshot of the current hands to that file (one line
## per case and hand, base64 of [method @GlobalScope.var_to_bytes]), to compare two versions of
## the kit.

const Bench := preload("res://tests/gxdk_test_bench.gd")
const LegacyHand := preload("res://tests/hand_bone_tables/legacy_collision_hand.gd")
const LegacyHandModifier := preload("res://tests/hand_bone_tables/legacy_hand_modifier3d.gd")
const LegacyFingerPosesModifier := \
	preload("res://tests/hand_bone_tables/legacy_finger_poses_modifier3d.gd")
const HAND_SCENES: Array[String] = [
	"res://addons/gxdk_advance/hands/gltf/LeftHandHumanoid.gltf",
	"res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf",
]
const POSES := "res://addons/gxdk_advance/body/poses/"
const SIDES: Array[String] = ["Left", "Right"]
## Calls per timing batch, and batches (the best one counts).
const TIMING_CALLS := 2000
const TIMING_BATCHES := 5

var _origin: XROrigin3D
## [label, current GXDKCollisionHand, legacy hand] per side.
var _hands: Array = []
## [label, current Skeleton3D, legacy Skeleton3D] of the controller models per side.
var _models: Array = []
## Last snapshot of each hand or model skeleton (Object -> Dictionary).
var _snapshots: Dictionary = {}
var _recording := true
var _controllers: Array[XRControllerTracker] = []
var _hand_trackers: Array[XRHandTracker] = []
## Rest pose and parent of each bone, per side.
var _rest: Array = [[], []]
var _parents: Array = [PackedInt32Array(), PackedInt32Array()]
## Finger curls (proximal, intermediate, distal), thumb first.
var _curls: Array[Vector3] = []
var _dump_path := ""
var _dump := PackedStringArray()
var _failures: Array[String] = []


func _ready() -> void:
	_dump_path = Bench.arg_str(0, "")
	_origin = XROrigin3D.new()
	add_child(_origin)
	var cam := XRCamera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	_origin.add_child(cam)
	for side in 2:
		_read_skeleton(side)
		var current := GXDKCollisionHand.new()
		var legacy: GXDKCollisionHand = LegacyHand.new()
		for h: GXDKCollisionHand in [current, legacy]:
			h.hand = side
			# Both hands of a side stand at the same place: they must not push each other.
			h.collision_layer = 0
			h.collision_mask = 0
			_origin.add_child(h)
			h.skeleton_updated.connect(_snapshot_hand.bind(h))
		_hands.append(["%s hand" % SIDES[side], current, legacy])
	for side in 2:
		var pair: Array[Skeleton3D] = []
		for legacy: bool in [false, true]:
			var c := XRController3D.new()
			c.tracker = &"left_hand" if side == 0 else &"right_hand"
			_origin.add_child(c)
			var root := (load(HAND_SCENES[side]) as PackedScene).instantiate() as Node3D
			c.add_child(root)
			var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
			var hand_modifier: GXDKHandModifier3D = LegacyHandModifier.new() if legacy \
				else GXDKHandModifier3D.new()
			skel.add_child(hand_modifier)
			var finger_modifier: GXDKFingerPosesModifier3D = LegacyFingerPosesModifier.new() \
				if legacy else GXDKFingerPosesModifier3D.new()
			skel.add_child(finger_modifier)
			skel.skeleton_updated.connect(_snapshot_model.bind(skel))
			pair.append(skel)
		_models.append(["%s controller model" % SIDES[side], pair[0], pair[1]])
	for side in 2:
		var t := Bench.new_controller_tracker(side)
		t.set_input("trigger", 0.0)
		t.set_input("grip", 0.0)
		var x := -0.2 if side == 0 else 0.2
		t.set_pose(&"palm_pose", Transform3D(Basis(Vector3.UP, 0.3), Vector3(x, 1.2, -0.35)),
			Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		XRServer.add_tracker(t)
		_controllers.append(t)
	await Bench.physics_frames(get_tree(), 5)

	await _test_controller()
	await _test_finger_poses()
	await _test_fallback_offset()
	await _time_scripts("controller")
	await _test_hand_tracking()
	await _time_scripts("hand tracking")
	await _test_missing_joint()
	await _test_mesh_swap()
	await _test_renamed_bones()

	Bench.remove_trackers(_controllers)
	Bench.remove_trackers(_hand_trackers)
	if not _dump_path.is_empty():
		var f := FileAccess.open(_dump_path, FileAccess.WRITE)
		f.store_string("\n".join(_dump) + "\n")
		f.close()
		print("snapshots written to %s" % ProjectSettings.globalize_path(_dump_path))
	Bench.finish(get_tree(), "hand_bone_tables", _failures)


# Controller trigger and grip, without finger poses.
func _test_controller() -> void:
	for input: Vector2 in [Vector2(0, 0), Vector2(0.5, 0.25), Vector2(1, 1)]:
		_set_inputs(input)
		await _sample("controller %s" % input)


# Finger poses and open finger poses on the hands and the models.
func _test_finger_poses() -> void:
	var grab := load(POSES + "gxdk_fingers_grab.tres") as GXDKFingerPoses
	var relaxed := load(POSES + "gxdk_fingers_relaxed.tres") as GXDKFingerPoses
	var thumb_up := load(POSES + "gxdk_fingers_thumb_up.tres") as GXDKFingerPoses
	_set_finger_poses(grab, relaxed)
	for input: Vector2 in [Vector2(0, 0), Vector2(0.6, 0.3), Vector2(1, 1)]:
		_set_inputs(input)
		await _sample("finger poses %s" % input)
	_set_finger_poses(thumb_up, null)
	_set_inputs(Vector2(0.5, 0.5))
	await _sample("thumb up poses")
	_set_finger_poses(grab, relaxed)
	_set_inputs(Vector2(0.6, 0.3))


# The fallback offset of the tracked transform, changed at runtime.
func _test_fallback_offset() -> void:
	for rotation: Vector3 in [Vector3(0.3, -0.2, 0.1), Vector3(-0.5, 0.4, 1.2)]:
		for h: GXDKCollisionHand in _all_hands():
			h.fallback_offset_position = Vector3(0.01, -0.02, 0.03)
			h.fallback_offset_rotation = rotation
		await _sample("fallback offset %s" % rotation)


# Hand tracking, keeping and not keeping the bone length.
func _test_hand_tracking() -> void:
	for side in 2:
		var t := XRHandTracker.new()
		t.name = &"/user/hand_tracker/left" if side == 0 else &"/user/hand_tracker/right"
		t.type = XRServer.TRACKER_HAND
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
			else XRPositionalTracker.TRACKER_HAND_RIGHT
		t.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
		t.has_tracking_data = true
		_hand_trackers.append(t)
	_curls = [Vector3(0.2, 0.3, 0.1), Vector3(0.4, 0.6, 0.3), Vector3(0.9, 1.2, 0.8),
		Vector3(1.3, 1.5, 1.0), Vector3(1.1, 1.4, 0.9)]
	_apply_joints()
	for t in _hand_trackers:
		XRServer.add_tracker(t)
	await _sample("hand tracking")
	_curls = [Vector3(0.5, 0.1, 0.4), Vector3(0.0, 0.1, 0.0), Vector3(1.3, 1.5, 1.0),
		Vector3(0.2, 0.2, 0.2), Vector3(0.7, 0.3, 1.1)]
	_apply_joints()
	await _sample("hand tracking, other curls")
	for h: GXDKCollisionHand in _all_hands():
		h.keep_bone_length = false
	await _sample("hand tracking, bone length not kept")
	for h: GXDKCollisionHand in _all_hands():
		h.keep_bone_length = true


# A joint without tracking data in the middle of the hand.
func _test_missing_joint() -> void:
	for t in _hand_trackers:
		t.set_hand_joint_flags(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL, 0)
	await _sample("hand tracking, a joint without data")
	_apply_joints()


# The hand mesh swapped at runtime for the other hand's (other bone names) and back.
func _test_mesh_swap() -> void:
	for pair: Array in _hands:
		var other := load(HAND_SCENES[1 - (pair[1] as GXDKCollisionHand).hand]) as PackedScene
		for h: GXDKCollisionHand in [pair[1], pair[2]]:
			h.alternative_hand_scene = other
	await _sample("other hand's mesh, hand tracking")
	Bench.remove_trackers(_hand_trackers)
	await _sample("other hand's mesh, controller")
	for h: GXDKCollisionHand in _all_hands():
		h.alternative_hand_scene = null
	await _sample("own mesh again, controller")


# Bones renamed at runtime: one loses its role, one changes it, the wrist loses its palm.
func _test_renamed_bones() -> void:
	for side in 2:
		var p := SIDES[side]
		var skeletons: Array[Skeleton3D] = [_models[side][1], _models[side][2]]
		for h: GXDKCollisionHand in [_hands[side][1], _hands[side][2]]:
			skeletons.append(h.get("_ghost_skeleton"))
			skeletons.append(h.get("_hand_skeleton"))
		for skel in skeletons:
			skel.set_bone_name(skel.find_bone(p + "IndexDistal"), p + "IndexTipBone")
			skel.set_bone_name(skel.find_bone(p + "RingProximal"), p + "RingDistal2")
			skel.set_bone_name(skel.find_bone(p + "Hand"), p + "Wrist")
	await _sample("renamed bones, controller")
	_set_inputs(Vector2(1, 1))
	await _sample("renamed bones, controller closed")


# Times the hand scripts of the left hands, current against legacy (best batch, us per call).
func _time_scripts(mode: String) -> void:
	_recording = false
	var current: GXDKCollisionHand = _hands[0][1]
	var legacy: GXDKCollisionHand = _hands[0][2]
	var lines := PackedStringArray()
	var totals := [0.0, 0.0]
	for what: String in ["hand modifier", "finger poses modifier", "skeleton update",
			"get_bone_transform", "get_tracked_transform"]:
		var us := [0.0, 0.0]
		for k in 2:
			var h: GXDKCollisionHand = current if k == 0 else legacy
			var fn := _timed_call(h, what)
			var best := INF
			for b in TIMING_BATCHES:
				var start := Time.get_ticks_usec()
				for i in TIMING_CALLS:
					fn.call()
				best = minf(best, float(Time.get_ticks_usec() - start) / TIMING_CALLS)
			us[k] = best
			totals[k] += best
		lines.append("timing %s, %s: %.2f us current, %.2f us legacy" % [mode, what, us[0], us[1]])
	for line in lines:
		print(line)
	print("timing %s, all: %.2f us current, %.2f us legacy" % [mode, totals[0], totals[1]])
	_recording = true
	# The calls above wrote poses outside the modifiers' pass: let both hands settle again.
	await Bench.physics_frames(get_tree(), 3)


func _timed_call(h: GXDKCollisionHand, what: String) -> Callable:
	match what:
		"hand modifier":
			return Callable(h.get("_hand_modifier"), "_process_modification")
		"finger poses modifier":
			return Callable(h.get("_finger_pose_modifier"), "_process_modification")
		"skeleton update":
			return Callable(h, "_on_skeleton_updated")
		"get_bone_transform":
			return h.get_bone_transform.bind("LeftMiddleMetacarpal")
	return h.get_tracked_transform


# Waits for the hands to settle, then compares every current snapshot with its legacy one.
func _sample(case_name: String) -> void:
	_snapshots.clear()
	await Bench.physics_frames(get_tree(), 4)
	await Bench.process_frames(get_tree(), 2)
	for pair: Array in _hands + _models:
		var label := "%s, %s" % [case_name, pair[0]]
		if not _snapshots.has(pair[1]) or not _snapshots.has(pair[2]):
			_failures.append("%s: no skeleton update" % label)
			continue
		var diff := _difference(_snapshots[pair[1]], _snapshots[pair[2]], "")
		if not diff.is_empty():
			_failures.append("%s: current and legacy differ at %s" % [label, diff])
		_dump.append("%s|%s" % [label, Marshalls.raw_to_base64(var_to_bytes(_snapshots[pair[1]]))])


# Path of the first difference between two snapshots ("" if they are exactly equal).
func _difference(a: Variant, b: Variant, path: String) -> String:
	var diff := ""
	if typeof(a) != typeof(b):
		diff = "%s (types)" % path
	elif a is Array or a is Dictionary:
		var keys: Array = range(a.size()) if a is Array else a.keys()
		var other_keys: Array = range(b.size()) if b is Array else b.keys()
		if keys != other_keys:
			diff = "%s (keys %s, legacy %s)" % [path, keys, other_keys]
		for k: Variant in keys:
			if not diff.is_empty():
				break
			var sub := "%s[%d]" % [path, k] if a is Array else "%s.%s" % [path, k]
			diff = _difference(a[k], b[k], sub)
	elif a != b:
		# Exact: a single bit of difference fails.
		diff = "%s (%s, legacy %s)" % [path, a, b]
	return diff


func _snapshot_hand(h: GXDKCollisionHand) -> void:
	if not _recording:
		return
	var ghost: Skeleton3D = h.get("_ghost_skeleton")
	var skel: Skeleton3D = h.get("_hand_skeleton")
	var shapes := {}
	for c in h.get_children(true):
		if c is CollisionShape3D and c.is_inside_tree() and not c.is_queued_for_deletion():
			shapes[String(c.name)] = (c as CollisionShape3D).transform
	var names := shapes.keys()
	names.sort()
	var sorted_shapes := []
	for n: String in names:
		sorted_shapes.append([n, shapes[n]])
	var bones := []
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		bones.append([n, h.get_bone_transform(n)])
	bones.append(["NoSuchBone", h.get_bone_transform("NoSuchBone")])
	_snapshots[h] = {
		"ghost": _poses(ghost),
		"skeleton": _poses(skel),
		"shapes": sorted_shapes,
		"bones": bones,
		"tracked": h.get_tracked_transform(),
		"tracked_local": h.get_tracked_transform(false),
	}


func _snapshot_model(skel: Skeleton3D) -> void:
	if _recording:
		_snapshots[skel] = {"skeleton": _poses(skel)}


func _poses(skel: Skeleton3D) -> Array:
	var poses := []
	for i in skel.get_bone_count():
		poses.append([skel.get_bone_name(i), skel.get_bone_pose(i)])
	return poses


func _all_hands() -> Array[GXDKCollisionHand]:
	var all: Array[GXDKCollisionHand] = []
	for pair: Array in _hands:
		all.append(pair[1])
		all.append(pair[2])
	return all


func _set_inputs(input: Vector2) -> void:
	for t in _controllers:
		t.set_input("trigger", input.x)
		t.set_input("grip", input.y)


func _set_finger_poses(poses: GXDKFingerPoses, open_poses: GXDKFingerPoses) -> void:
	for h: GXDKCollisionHand in _all_hands():
		h.finger_poses = poses
		h.open_finger_poses = open_poses
	for pair: Array in _models:
		for skel: Skeleton3D in [pair[1], pair[2]]:
			for m in skel.get_children():
				if m is GXDKFingerPosesModifier3D:
					m.finger_poses = poses
					m.open_finger_poses = open_poses


func _read_skeleton(side: int) -> void:
	var root := (load(HAND_SCENES[side]) as PackedScene).instantiate()
	var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var parents: PackedInt32Array = _parents[side]
	parents.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		_rest[side].append(skel.get_bone_rest(i))
		parents[i] = skel.get_bone_parent(i)
	_parents[side] = parents
	root.free()


# Joints of each hand tracker in the origin's space: the palm at the hand pose, each joint at
# its bone (bone i is joint i + 1), the fingers curled about their local X.
func _apply_joints() -> void:
	for side in _hand_trackers.size():
		var t := _hand_trackers[side]
		var x := -0.2 if side == 0 else 0.2
		var pose := Transform3D(Basis(Vector3.UP, 0.3), Vector3(x, 1.2, -0.35))
		var rest: Array = _rest[side]
		var parents: PackedInt32Array = _parents[side]
		var globals: Array[Transform3D] = []
		for i in rest.size():
			var local: Transform3D = rest[i]
			var segment := (i - 5) % 5
			if i >= 1 and i <= 3:
				local = local * Transform3D(Basis(Vector3.RIGHT, _curls[0][i - 1]), Vector3())
			elif i >= 5 and segment >= 1 and segment <= 3:
				var curl: Vector3 = _curls[(i - 5) / 5 + 1]
				local = local * Transform3D(Basis(Vector3.RIGHT, curl[segment - 1]), Vector3())
			globals.append(local if parents[i] < 0 else globals[parents[i]] * local)
		var joints: Array[Transform3D] = [pose]
		for g in globals:
			joints.append(pose * g)
		for j in joints.size():
			t.set_hand_joint_transform(j, joints[j])
			t.set_hand_joint_flags(j, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID
				| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID
				| XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED
				| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_TRACKED)
		t.set_pose(&"default", pose, Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
