#-------------------------------------------------------------------------------
# test_hand_shear.gd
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

## Headless test of the shear the [code]IK_ARMS[/code] hand and fingers would inherit from a
## lengthened arm.[br]
## Two cases, with the wrist and the elbow bent: the arm calibrated to 0.59 m with
## [member GXDKPlayerAvatar.scale_by_arm_length] (upper arm and forearm lengthened,
## [member GXDKArmsModifier3D.lengthen] > 1), and the controllers out of reach with
## [member GXDKArmsModifier3D.arm_stretch] at full extension. On the pose after the modifiers it
## measures the shear of the global basis of the hand and of every finger bone (the largest
## |cos| between two of its normalised axes; 0 = orthogonal) and checks that the hand keeps its
## size and that the arm keeps its visual length: with the skin computed by hand (like the GPU:
## each bone's pose with its skin scale, times the bind pose the skin has now), the mesh of the
## upper arm and of the forearm reach the next joint as far as at rest.[br]
## Usage: [code]res://tests/test_hand_shear.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Largest shear allowed in the hand or a finger (|cos| between two axes, about 0.3°).
const MAX_SHEAR := 0.005
## Largest change of the hand's scale against rest (it must not grow with the arm).
const MAX_HAND_SCALE_CHANGE := 0.01
## Largest change of how far the mesh of the upper arm or the forearm reaches towards the next
## joint (as a fraction of the bone's length) against rest.
const MAX_REACH_CHANGE := 0.02
## Calibrated arm (shoulder to wrist) of the first case (m).
const CALIBRATED_ARM := 0.59

var _failures: Array[String] = []
var _avatar: GXDKPlayerAvatar
var _xr_camera: XRCamera3D
var _origin: XROrigin3D
var _trackers: Array[XRControllerTracker] = []
var _far: Array[float] = []        # per side, distance of the controller out of reach (m)
var _shoulders: Array[Vector3] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(20, 0.2, 20), Color(0.4, 0.4, 0.42))
	Bench.desktop_camera(self)
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	var player := Bench.make_player(1)
	add_child(player)
	_avatar = player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_origin = player.get_node("XROrigin3D")
	_xr_camera = player.get_node("XROrigin3D/XRCamera3D")
	await _hold(10, false)
	# Case 1: calibrated arm, the upper arm and the forearm lengthened (without stretching).
	_avatar.scale_by_arm_length = true
	_avatar.player_arm_length = CALIBRATED_ARM
	await _hold(60, false)
	var arms := _avatar.get_skeleton().get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	print("calibrated arm %.2f m: lengthen %.3f" % [CALIBRATED_ARM, arms.lengthen])
	if arms.lengthen < 1.05:
		_failures.append("the calibrated case does not lengthen the arm (%.3f)" % arms.lengthen)
	await _measure("calibrated")
	# Case 2: no calibration nor lengthening, the controllers out of reach: arm_stretch at full
	# extension.
	_avatar.player_arm_length = 0.0
	_avatar.hand_ratio = 0.0
	await _hold(30, false)
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	var meter := skel.global_basis.get_scale().x
	var arms_mod := skel.get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	var shoulders: Dictionary = await Bench.read_bones(get_tree(), skel,
		[bones["upper_arm_l"], bones["upper_arm_r"]])
	_far.clear()
	_shoulders.clear()
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var arm := GXDKTwoBoneIK.lengths(skel, bones["upper_arm" + suffix],
			bones["lower_arm" + suffix], bones["hand" + suffix])
		# Past what the shoulder slides, close to the full stretch (the palm offset over the grip
		# keeps the wrist within reach, on the forearm).
		_far.append((arm.x + arm.y) * meter * (arms_mod.arm_stretch + 0.08)
			+ arms_mod.shoulder_slide)
		_shoulders.append(shoulders[bones["upper_arm" + suffix]])
	await _hold(60, true)
	arms = skel.get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	print("out of reach: lengthen %.3f, arm_stretch %.2f" % [arms.lengthen, arms.arm_stretch])
	if not is_equal_approx(arms.lengthen, 1.0):
		_failures.append("the stretched case lengthens the arm (%.3f)" % arms.lengthen)
	await _measure("stretched")
	Bench.finish(get_tree(), "hand_shear", _failures)


## Measures, on the pose after the modifiers, the shear of the hands and fingers, the hand's
## scale and the joints of each arm.
func _measure(label: String) -> void:
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	var pose := {}
	var skinning := {}
	var grab := func() -> void:
		if pose.is_empty():
			for b in skel.get_bone_count():
				pose[b] = skel.get_bone_global_pose(b)
				skinning[b] = Bench.skinning_pose(skel, b)
	skel.skeleton_updated.connect(grab)
	await get_tree().process_frame
	await get_tree().process_frame
	skel.skeleton_updated.disconnect(grab)
	if pose.is_empty():
		_failures.append("%s: the skeleton was not updated" % label)
		return
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var upper: int = bones["upper_arm" + suffix]
		var lower: int = bones["lower_arm" + suffix]
		var hand: int = bones["hand" + suffix]
		var hand_basis := (pose[hand] as Transform3D).basis
		var hand_shear := shear(hand_basis)
		var finger_shear := 0.0
		for b in skel.get_bone_count():
			if b != hand and _descends_from(skel, b, hand):
				finger_shear = maxf(finger_shear, shear((pose[b] as Transform3D).basis))
		var rest_scale := skel.get_bone_global_rest(hand).basis.get_scale()
		var scale := hand_basis.get_scale()
		var scale_change := maxf(maxf(absf(scale.x / rest_scale.x - 1.0),
			absf(scale.y / rest_scale.y - 1.0)), absf(scale.z / rest_scale.z - 1.0))
		var stretch := (pose[lower] as Transform3D).origin.distance_to(
			(pose[upper] as Transform3D).origin) / skel.get_bone_rest(lower).origin.length()
		var upper_reach := _mesh_reach(skel, skinning, upper, lower)
		var lower_reach := _mesh_reach(skel, skinning, lower, hand)
		var bend := rad_to_deg(_wrist_bend(skel, pose, lower, hand))
		print(("%s arm %d: upper arm x%.3f, wrist bent %.0f deg, hand shear %.4f, finger shear "
			+ "%.4f, hand scale change %.4f, mesh reach change upper %.4f forearm %.4f")
			% [label, s, stretch, bend, hand_shear, finger_shear, scale_change, upper_reach,
			lower_reach])
		if label == "stretched" and stretch < 1.1:
			_failures.append("%s arm %d: the arm is not stretched (x%.3f)" % [label, s, stretch])
		if bend < 10.0:
			_failures.append("%s arm %d: the wrist is not bent (%.0f deg)" % [label, s, bend])
		if hand_shear > MAX_SHEAR:
			_failures.append("%s arm %d: hand sheared (%.3f)" % [label, s, hand_shear])
		if finger_shear > MAX_SHEAR:
			_failures.append("%s arm %d: fingers sheared (%.3f)" % [label, s, finger_shear])
		if scale_change > MAX_HAND_SCALE_CHANGE:
			_failures.append("%s arm %d: the hand changes size (%.1f %%)"
				% [label, s, scale_change * 100.0])
		if absf(upper_reach) > MAX_REACH_CHANGE or absf(lower_reach) > MAX_REACH_CHANGE:
			_failures.append("%s arm %d: the arm's mesh does not keep its length (upper %.3f, "
				% [label, s, upper_reach] + "forearm %.3f)" % lower_reach)


## How much further (+) or shorter (-) than at rest the mesh of [param bone] reaches towards
## [param child], as a fraction of the distance between both: the furthest point along the bone
## of the vertices weighted mostly to it, with the skin computed by hand on [param skinning]
## (per bone, [method Bench.skinning_pose]: the pose with the bone's skin scale) and the bind
## poses the skin has now, so it holds wherever [GXDKBoneStretch] puts the stretch.
func _mesh_reach(skel: Skeleton3D, skinning: Dictionary, bone: int, child: int) -> float:
	var posed := _furthest(skel, bone, child,
		func(b: int) -> Transform3D: return skinning[b], false)
	var rest := _furthest(skel, bone, child,
		func(b: int) -> Transform3D: return skel.get_bone_global_rest(b), true)
	return posed - rest


func _furthest(skel: Skeleton3D, bone: int, child: int, get_pose: Callable, rest: bool) -> float:
	var from: Vector3 = (get_pose.call(bone) as Transform3D).origin
	var to: Vector3 = (get_pose.call(child) as Transform3D).origin
	var axis := to - from
	var length := axis.length()
	axis /= length
	var best := -INF
	for n in _avatar.get_model().find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.get_node_or_null(mi.skeleton) != skel or mi.mesh == null:
			continue
		var skin := GXDKBoneStretch.rest_skin(mi.skin) if rest else mi.skin
		for surface in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(surface)
			if arr[Mesh.ARRAY_BONES] == null:
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var k := bo.size() / vs.size()
			for i in vs.size():
				var p := Vector3()
				var main := 0.0
				for j in k:
					var w := we[i * k + j]
					if w <= 0.0:
						continue
					var bind := bo[i * k + j]
					var b := bind
					var bind_pose := skel.get_bone_global_rest(b).affine_inverse()
					if skin:
						b = skin.get_bind_bone(bind)
						if skin.get_bind_name(bind) != &"":
							b = skel.find_bone(skin.get_bind_name(bind))
						bind_pose = skin.get_bind_pose(bind)
					p += ((get_pose.call(b) as Transform3D) * bind_pose * vs[i]) * w
					if b == bone:
						main += w
				if main > 0.99:
					best = maxf(best, (p - from).dot(axis) / length)
	return best


## Shear of [param b]: the largest |cos| between two of its normalised axes (0 = orthogonal).
static func shear(b: Basis) -> float:
	var x := b.x.normalized()
	var y := b.y.normalized()
	var z := b.z.normalized()
	return maxf(maxf(absf(x.dot(y)), absf(y.dot(z))), absf(z.dot(x)))


# Angle between the forearm's direction and the hand's rest direction over it.
func _wrist_bend(skel: Skeleton3D, pose: Dictionary, lower: int, hand: int) -> float:
	var forearm := ((pose[hand] as Transform3D).origin - (pose[lower] as Transform3D).origin) \
		.normalized()
	var finger := -1
	for b in skel.get_bone_count():
		if skel.get_bone_parent(b) == hand:
			finger = b
			break
	if finger < 0:
		return 0.0
	var h := pose[hand] as Transform3D
	var pointing := (h.basis * skel.get_bone_rest(finger).origin).normalized()
	var rest_pointing := (skel.get_bone_global_rest(hand).basis * skel.get_bone_rest(finger).origin) \
		.normalized()
	var rest_forearm := (skel.get_bone_global_rest(hand).origin
		- skel.get_bone_global_rest(lower).origin).normalized()
	return absf(forearm.angle_to(pointing) - rest_forearm.angle_to(rest_pointing))


func _descends_from(skel: Skeleton3D, bone: int, ancestor: int) -> bool:
	var p := skel.get_bone_parent(bone)
	while p >= 0:
		if p == ancestor:
			return true
		p = skel.get_bone_parent(p)
	return false


## Head at 1.6 m and the controllers, with the wrist bent, in front of the chest or (with
## [param far]) out of reach, for [param frames] physics frames.
func _hold(frames: int, far: bool) -> void:
	for i in frames:
		_xr_camera.global_transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
		var offsets := [Vector3(-0.22, -0.4, -0.3), Vector3(0.24, -0.35, -0.35)]
		for side in 2:
			var yaw := deg_to_rad(35.0) * (1.0 if side == 0 else -1.0)
			var at := _xr_camera.global_position + (offsets[side] as Vector3)
			if far:
				# Straight ahead of the shoulder, further than the arm reaches.
				at = _shoulders[side] + Vector3(0, -0.15, -1).normalized() * _far[side]
			Bench.set_grip_pose(_trackers[side], _origin, Transform3D(
				Basis.from_euler(Vector3(deg_to_rad(-40.0), yaw, 0.0)), at))
		await get_tree().physics_frame
