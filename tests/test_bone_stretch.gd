#-------------------------------------------------------------------------------
# test_bone_stretch.gd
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

## Headless test of [GXDKBoneStretch] on the bone skin scale of Godot 4.8 (fork issue #86).[br]
## [b]The engine:[/b] on a small skeleton it checks what the kit relies on:
## [method Skeleton3D.set_bone_skin_scale] moves no bone (the children keep their global pose),
## stays until it is written again (also when written inside a [SkeletonModifier3D], whose pose
## changes the skeleton undoes after each update), survives
## [method Skeleton3D.reset_bone_poses] unless asked, and updates the skeleton by itself. With a
## renderer (without [code]--headless[/code]) it also reads what the rendering server skins
## with: the bone's global pose, scaled along the bone's own axes, times the bind pose; the
## children's are untouched. Headless there is no rendering server to read, and the test says
## so.[br]
## [b]The kit:[/b] arms built by hand, each next to a twin stretched by a copy of the class as
## it was before the issue ([code]tests/bone_stretch/[/code], everything in the bind poses of
## duplicated skins). Every vertex must be skinned to the same place by both, with the arm
## stretched and narrowed, back to plain, forced through the bind poses
## ([member GXDKBoneStretch.use_skin_scale]) and after something else reset the skin scales. A
## bone whose next bone is on one of its own axes (also half a degree off) must be in its skin
## scale, without duplicating the skin; one ten degrees off, in the bind poses; a twist bone
## follows its parent, and a bone hanging askew goes through the bind poses alone. The hand and
## its finger keep an orthonormal pose and a skin scale of one.[br]
## [b]The avatar:[/b] with the controllers out of reach the mannequin's arm bones carry the
## stretch in their skin scale (and the sleeve's narrowing), the hand and the fingers carry
## none and no skin is duplicated; back within reach the skin scale is one again.[br]
## It also times (lines [code]timing ...[/code], which do not fail the test) the stretch of two
## arms whose length changes every frame and the skeleton's update after it: skin scale, bind
## poses with the current code and the legacy copy; and the avatar's modifiers with the arms
## out of reach, skin scale against bind poses.[br]
## Usage: [code]res://tests/test_bone_stretch.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const Legacy := preload("res://tests/bone_stretch/legacy_bone_stretch.gd")
## Bones of the arms built by hand.
const UPPER := 1
const LOWER := 2
const HAND := 3
const FINGER := 4
const TWIST := 5
const TWIST_TIP := 6
const SIDE := 7
## Stretch of the upper arm, and stretch and thickness of the forearm.
const UPPER_ALONG := 1.3
const LOWER_ALONG := 1.2
const LOWER_ACROSS := 0.8
## Largest distance (m) between a vertex skinned by the current code and by the legacy copy.
const MAX_ERROR := 2e-5
## Frames and passes of each timing.
const TIMED_FRAMES := 300
const TIMED_PASSES := 6

var _failures: Array[String] = []
var _avatar: GXDKPlayerAvatar
var _xr_camera: XRCamera3D
var _origin: XROrigin3D
var _trackers: Array[XRControllerTracker] = []
var _far: Array[float] = [0.0, 0.0]
var _shoulders: Array[Vector3] = [Vector3(), Vector3()]
var _wave := 0.0


## A skeleton modifier that calls [member on_modification].
class Probe:
	extends SkeletonModifier3D
	var on_modification := Callable()


	func _process_modification() -> void:
		if on_modification.is_valid():
			on_modification.call(get_skeleton())


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(20, 0.2, 20), Color(0.4, 0.4, 0.42))
	Bench.desktop_camera(self)
	await _check_engine()
	await _check_arm("next bone on +Y, twist bones", Vector3.UP, 0.0, false, true)
	await _check_arm("next bone on -X", Vector3.LEFT, 0.0, false, true)
	await _check_arm("next bone 0.5 deg off +Z", Vector3.BACK, 0.5, false, true)
	await _check_arm("next bone 10 deg off +Y", Vector3.UP, 10.0, false, false)
	await _check_arm("next bone on +Y, a bone hanging askew", Vector3.UP, 0.0, true, true)
	await _check_avatar()
	_time_stretch()
	await _time_avatar()
	GXDKBoneStretch.use_skin_scale = true
	Bench.finish(get_tree(), "bone_stretch", _failures)


#region The engine
func _check_engine() -> void:
	var skel := _make_arm(Vector3.UP, 0.0, false)
	add_child(skel)
	var mi := _add_mesh(skel)
	await Bench.process_frames(get_tree(), 3)
	var scale := Vector3(1.5, 2.0, 3.0)
	if skel.get_bone_skin_scale(LOWER) != Vector3.ONE:
		_failures.append("engine: a bone's skin scale does not start at one")
	var before := {}
	var rendered := {}
	for b in skel.get_bone_count():
		before[b] = skel.get_bone_global_pose(b)
		rendered[b] = _rendered(mi, b)
	var updates := [0]
	var count := func() -> void: updates[0] += 1
	skel.skeleton_updated.connect(count)
	skel.set_bone_skin_scale(LOWER, scale)
	await Bench.process_frames(get_tree(), 2)
	skel.skeleton_updated.disconnect(count)
	if updates[0] < 1:
		_failures.append("engine: writing a skin scale does not update the skeleton")
	for b in skel.get_bone_count():
		if skel.get_bone_global_pose(b) != before[b] or skel.get_bone_pose_scale(b) != Vector3.ONE:
			_failures.append("engine: a skin scale moves or scales bone %d" % b)
	# What the renderer skins with (only with a rendering server that keeps it).
	if Bench.can_capture():
		var wanted := (before[LOWER] as Transform3D).scaled_local(scale) \
			* mi.skin.get_bind_pose(LOWER)
		if not _rendered(mi, LOWER).is_equal_approx(wanted):
			_failures.append("engine: the renderer does not skin with pose * skin scale * bind")
		for b in [UPPER, HAND, FINGER, TWIST]:
			if not _rendered(mi, b).is_equal_approx(rendered[b]):
				_failures.append("engine: the skin scale of a bone reaches bone %d's skin" % b)
		print("engine (%s): skinned with pose * skin scale * bind, children untouched"
			% RenderingServer.get_current_rendering_method())
	else:
		print("engine: headless, nothing to read back from the rendering server")
	# It stays, also through reset_bone_poses() unless asked.
	await Bench.process_frames(get_tree(), 3)
	skel.reset_bone_poses()
	if skel.get_bone_skin_scale(LOWER) != scale:
		_failures.append("engine: the skin scale does not stay (or reset_bone_poses() clears it)")
	skel.reset_bone_poses(true)
	if skel.get_bone_skin_scale(LOWER) != Vector3.ONE:
		_failures.append("engine: reset_bone_poses(true) does not clear the skin scale")
	# Written in a modifier, it stays after the update; a pose written there does not.
	var probe := Probe.new()
	var calls := [0]
	var seen: Array[Vector3] = []
	probe.on_modification = func(s: Skeleton3D) -> void:
		calls[0] += 1
		if calls[0] == 1:
			s.set_bone_skin_scale(LOWER, scale)
			s.set_bone_pose_position(LOWER, Vector3(0, 2, 0))
		elif calls[0] == 2:
			seen.append(s.get_bone_skin_scale(LOWER))
			seen.append(s.get_bone_pose_position(LOWER))
	skel.add_child(probe)
	await Bench.process_frames(get_tree(), 4)
	if seen.size() < 2:
		_failures.append("engine: the modifier did not run twice")
	else:
		if seen[0] != scale:
			_failures.append("engine: a skin scale written in a modifier is undone after it")
		if seen[1].is_equal_approx(Vector3(0, 2, 0)):
			_failures.append("engine: a pose written in a modifier is no longer undone after it")
	print("engine: skin scale of one by default, kept until written (also from a modifier), "
		+ "cleared by reset_bone_poses(true) only; %d update(s) after writing it" % updates[0])
	skel.queue_free()
	await Bench.process_frames(get_tree(), 1)


func _rendered(mi: MeshInstance3D, bind: int) -> Transform3D:
	return RenderingServer.skeleton_bone_get_transform(mi.get_skin_reference().get_skeleton(),
		bind)
#endregion


#region The kit, on arms built by hand
## An arm whose bones point at the next one along [param axis] of their own, [param off_deg]
## off it: root, upper arm, forearm, hand and a finger, and hanging from the forearm a twist
## bone with a tip and, with [param askew], a bone turned any way.
func _make_arm(axis: Vector3, off_deg: float, askew: bool) -> Skeleton3D:
	var skel := Skeleton3D.new()
	var names := ["Root", "Upper", "Lower", "Hand", "Finger", "Twist", "TwistTip"]
	if askew:
		names.append("Side")
	for n: String in names:
		skel.add_bone(n)
	var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP).normalized()
	var dir := axis.rotated(side, deg_to_rad(off_deg))
	skel.set_bone_parent(UPPER, 0)
	skel.set_bone_parent(LOWER, UPPER)
	skel.set_bone_parent(HAND, LOWER)
	skel.set_bone_parent(FINGER, HAND)
	skel.set_bone_parent(TWIST, LOWER)
	skel.set_bone_parent(TWIST_TIP, TWIST)
	skel.set_bone_rest(0, Transform3D())
	skel.set_bone_rest(UPPER,
		Transform3D(Basis.from_euler(Vector3(0.3, 0.5, -0.2)), Vector3(0.1, 1.4, 0.0)))
	skel.set_bone_rest(LOWER, Transform3D(Basis(side, 0.2), dir * 0.3))
	skel.set_bone_rest(HAND, Transform3D(Basis.from_euler(Vector3(0.1, -0.2, 0.15)), dir * 0.25))
	skel.set_bone_rest(FINGER, Transform3D(Basis(), dir * 0.08 + side * 0.01))
	# The twist bone is turned about the forearm's direction, as twist bones are.
	skel.set_bone_rest(TWIST, Transform3D(Basis(dir, 0.6), dir * 0.12))
	skel.set_bone_rest(TWIST_TIP, Transform3D(Basis(dir, -0.3), dir * 0.05 + side * 0.01))
	if askew:
		skel.set_bone_parent(SIDE, LOWER)
		skel.set_bone_rest(SIDE,
			Transform3D(Basis.from_euler(Vector3(0.5, 0.2, 0.7)), dir * 0.1 + side * 0.03))
	skel.reset_bone_poses()
	return skel


## A mesh of points around every bone of [param skel], most with one bone and some shared with
## the parent, with a skin that names its binds.
func _add_mesh(skel: Skeleton3D) -> MeshInstance3D:
	var vs := PackedVector3Array()
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	for b in range(1, skel.get_bone_count()):
		var g := skel.get_bone_global_rest(b)
		for i in 12:
			var p := Vector3(0.03 * cos(i * 2.1), 0.02 * (i % 5) - 0.02, 0.03 * sin(i * 2.1)) \
				+ Vector3(0.011, 0.007, -0.005) * (i % 3)
			vs.append(g * p)
			var shared := i % 4 == 3
			bo.append_array(PackedInt32Array([b, skel.get_bone_parent(b) if shared else 0, 0, 0]))
			we.append_array(PackedFloat32Array([0.6 if shared else 1.0, 0.4 if shared else 0.0,
				0.0, 0.0]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_BONES] = bo
	arr[Mesh.ARRAY_WEIGHTS] = we
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var skin := skel.create_skin_from_rest_transforms()
	for i in skin.get_bind_count():
		skin.set_bind_name(i, skel.get_bone_name(skin.get_bind_bone(i)))
	mi.skin = skin
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi


## Elbow and wrist bent, the twist bone twisted, and the forearm and the hand moved to where a
## bone [param upper] and [param lower] times as long leaves them (what
## [method GXDKTwoBoneIK.aim_bone] does).
func _pose_arm(skel: Skeleton3D, upper: float, lower: float) -> void:
	var dir := skel.get_bone_rest(HAND).origin.normalized()
	skel.reset_bone_poses()
	skel.set_bone_pose_rotation(LOWER, skel.get_bone_rest(LOWER).basis.get_rotation_quaternion()
		* Quaternion(Vector3(1, 0, 0), 0.9))
	skel.set_bone_pose_rotation(HAND, skel.get_bone_rest(HAND).basis.get_rotation_quaternion()
		* Quaternion(Vector3(0, 0, 1), 1.0))
	skel.set_bone_pose_rotation(TWIST, skel.get_bone_rest(TWIST).basis.get_rotation_quaternion()
		* Quaternion(dir, 0.4))
	skel.set_bone_pose_position(LOWER, skel.get_bone_rest(LOWER).origin * upper)
	skel.set_bone_pose_position(HAND, skel.get_bone_rest(HAND).origin * lower)


## Stretches [param skel] with [param stretch] (the class or its legacy copy).
func _stretch_arm(skel: Skeleton3D, stretch: Variant, upper: float, lower: float,
		across: float) -> void:
	stretch.set_stretch(skel, UPPER, LOWER, upper)
	stretch.set_stretch(skel, LOWER, HAND, lower)
	stretch.set_thickness(skel, LOWER, HAND, across)


## Every vertex of [param mi] skinned as the renderer does, with the skin it has now.
func _skinned(skel: Skeleton3D, mi: MeshInstance3D) -> PackedVector3Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var k := bo.size() / vs.size()
	var by_bind: Array[Transform3D] = []
	for i in mi.skin.get_bind_count():
		var bone := skel.find_bone(mi.skin.get_bind_name(i))
		by_bind.append(Bench.skinning_pose(skel, bone) * mi.skin.get_bind_pose(i))
	var out := PackedVector3Array()
	for i in vs.size():
		var p := Vector3()
		for j in k:
			if we[i * k + j] > 0.0:
				p += (by_bind[bo[i * k + j]] * vs[i]) * we[i * k + j]
		out.append(p)
	return out


func _distance(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst


## One arm next to its legacy twin through a stretch, back to plain, the bind poses forced and a
## reset from outside. [param in_skin_scale]: the arm bones must be in their skin scale (in the
## bind poses otherwise).
func _check_arm(label: String, axis: Vector3, off_deg: float, askew: bool,
		in_skin_scale: bool) -> void:
	var skel := _make_arm(axis, off_deg, askew)
	var twin := _make_arm(axis, off_deg, askew)
	add_child(skel)
	add_child(twin)
	var mi := _add_mesh(skel)
	var twin_mi := _add_mesh(twin)
	var skin := mi.skin
	var rest := _skinned(skel, mi)
	# Half a degree off an axis the skin scale is not exact: the far end of a bone 0.3 m long
	# and 30 % longer ends up 0.3 * 0.3 * sin(0.5 deg) to the side.
	var allowed := MAX_ERROR + 0.3 * (UPPER_ALONG - 1.0) * sin(deg_to_rad(off_deg)) \
		* (1.5 if in_skin_scale else 0.0)
	GXDKBoneStretch.use_skin_scale = true
	for step in ["stretched", "plain", "bind poses forced", "skin scale again", "after a reset"]:
		var plain: bool = step == "plain"
		GXDKBoneStretch.use_skin_scale = step != "bind poses forced"
		if step == "after a reset":
			skel.reset_bone_poses(true)
		var upper := 1.0 if plain else UPPER_ALONG
		var lower := 1.0 if plain else LOWER_ALONG
		var across := 1.0 if plain else LOWER_ACROSS
		_pose_arm(skel, upper, lower)
		_pose_arm(twin, upper, lower)
		_stretch_arm(skel, GXDKBoneStretch, upper, lower, across)
		_stretch_arm(twin, Legacy, upper, lower, across)
		var error := _distance(_skinned(skel, mi), _skinned(twin, twin_mi))
		var scales := "upper %s forearm %s twist %s" % [skel.get_bone_skin_scale(UPPER),
			skel.get_bone_skin_scale(LOWER), skel.get_bone_skin_scale(TWIST)]
		print("%s, %s: %.2f um from the legacy skin; skin scale %s; skin duplicated %s"
			% [label, step, error * 1e6, scales, mi.skin != skin])
		var where := "%s, %s: " % [label, step]
		if error > allowed:
			_failures.append(where + "skinned %.1f um from the legacy code" % (error * 1e6))
		for b in [TWIST, TWIST_TIP]:
			if not skel.get_bone_pose_position(b).is_equal_approx(twin.get_bone_pose_position(b)):
				_failures.append(where + "bone %d is not where the legacy code puts it" % b)
		if GXDKBoneStretch.get_stretch(skel, LOWER) != Vector2(lower, across):
			_failures.append(where + "get_stretch() gives %s"
				% GXDKBoneStretch.get_stretch(skel, LOWER))
		_check_hand(skel, where)
		if plain:
			_check_plain(skel, mi, rest, where)
		elif in_skin_scale and GXDKBoneStretch.use_skin_scale:
			_check_in_skin_scale(skel, axis, askew, where)
		elif skel.get_bone_skin_scale(UPPER) != Vector3.ONE \
				or skel.get_bone_skin_scale(LOWER) != Vector3.ONE \
				or skel.get_bone_skin_scale(TWIST) != Vector3.ONE:
			_failures.append(where + "a bone scaled through the bind poses keeps a skin scale")
		# The skin is only duplicated for the bind poses.
		if step == "stretched" and (mi.skin != skin) != (askew or not in_skin_scale):
			_failures.append(where + "skin duplicated: %s" % (mi.skin != skin))
		if GXDKBoneStretch.rest_skin(mi.skin) != skin:
			_failures.append(where + "rest_skin() does not give the skin as it came")
	GXDKBoneStretch.use_skin_scale = true
	skel.queue_free()
	twin.queue_free()
	await Bench.process_frames(get_tree(), 1)


## The hand and its finger carry nothing of the arm's stretch.
func _check_hand(skel: Skeleton3D, where: String) -> void:
	for b in [HAND, FINGER]:
		var basis := skel.get_bone_global_pose(b).basis
		if skel.get_bone_skin_scale(b) != Vector3.ONE:
			_failures.append(where + "bone %d under the arm has a skin scale" % b)
		if not basis.orthonormalized().is_equal_approx(basis):
			_failures.append(where + "bone %d under the arm is sheared or scaled" % b)


## Nothing left of the stretch: skin scales of one, bind poses as they came, the mesh at rest.
func _check_plain(skel: Skeleton3D, mi: MeshInstance3D, rest: PackedVector3Array,
		where: String) -> void:
	for b in skel.get_bone_count():
		if skel.get_bone_skin_scale(b) != Vector3.ONE:
			_failures.append(where + "bone %d keeps a skin scale" % b)
	var original := GXDKBoneStretch.rest_skin(mi.skin)
	for i in mi.skin.get_bind_count():
		if not mi.skin.get_bind_pose(i).is_equal_approx(original.get_bind_pose(i)):
			_failures.append(where + "bind %d keeps a scale" % i)
	# The bent elbow and wrist move the mesh: compare with the legacy twin only (done), and
	# with the rest mesh on the unposed skeleton.
	skel.reset_bone_poses()
	var error := _distance(_skinned(skel, mi), rest)
	if error > MAX_ERROR:
		_failures.append(where + "the mesh is %.1f um from where it came" % (error * 1e6))


## The arm bones and the twist bones in their skin scale, along the right axis.
func _check_in_skin_scale(skel: Skeleton3D, axis: Vector3, askew: bool, where: String) -> void:
	var k := axis.abs().max_axis_index()
	var upper := Vector3.ONE
	upper[k] = UPPER_ALONG
	var lower := Vector3(LOWER_ACROSS, LOWER_ACROSS, LOWER_ACROSS)
	lower[k] = LOWER_ALONG
	if skel.get_bone_skin_scale(UPPER) != upper:
		_failures.append(where + "upper arm's skin scale %s" % skel.get_bone_skin_scale(UPPER))
	for b in [LOWER, TWIST, TWIST_TIP]:
		if skel.get_bone_skin_scale(b) != lower:
			_failures.append(where + "bone %d's skin scale %s" % [b, skel.get_bone_skin_scale(b)])
	if askew and skel.get_bone_skin_scale(SIDE) != Vector3.ONE:
		_failures.append(where + "the bone hanging askew has a skin scale")
#endregion


#region The avatar
func _check_avatar() -> void:
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	var player := Bench.make_player(1)
	add_child(player)
	_avatar = player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_origin = player.get_node("XROrigin3D")
	_xr_camera = player.get_node("XROrigin3D/XRCamera3D")
	_avatar.hand_ratio = 0.0
	await _hold(30, false)
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	var arms := skel.get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	var meter := skel.global_basis.get_scale().x
	var skins := {}
	for n in _avatar.get_model().find_children("*", "MeshInstance3D", true, false):
		skins[n] = (n as MeshInstance3D).skin
	var shoulders: Dictionary = await Bench.read_bones(get_tree(), skel,
		[bones["upper_arm_l"], bones["upper_arm_r"]])
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var arm := GXDKTwoBoneIK.lengths(skel, bones["upper_arm" + suffix],
			bones["lower_arm" + suffix], bones["hand" + suffix])
		_far[s] = (arm.x + arm.y) * meter * (arms.arm_stretch + 0.08) + arms.shoulder_slide
		_shoulders[s] = shoulders[bones["upper_arm" + suffix]]
		arms.hands[s].set(&"forearm_thickness", 0.7)
	await _hold(40, true)
	var pose := {}
	var skin_scale := {}
	var grab := func() -> void:
		if pose.is_empty():
			for b in skel.get_bone_count():
				pose[b] = skel.get_bone_global_pose(b)
				skin_scale[b] = skel.get_bone_skin_scale(b)
	skel.skeleton_updated.connect(grab)
	await _hold(2, true)
	skel.skeleton_updated.disconnect(grab)
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var upper: int = bones["upper_arm" + suffix]
		var lower: int = bones["lower_arm" + suffix]
		var hand: int = bones["hand" + suffix]
		var stretch := (pose[lower] as Transform3D).origin.distance_to(
			(pose[upper] as Transform3D).origin) / skel.get_bone_rest(lower).origin.length()
		var upper_scale: Vector3 = skin_scale[upper]
		var lower_scale: Vector3 = skin_scale[lower]
		print("avatar arm %d out of reach: upper arm x%.3f, skin scale upper %s forearm %s"
			% [s, stretch, upper_scale, lower_scale])
		if stretch < 1.1:
			_failures.append("avatar arm %d: the arm is not stretched (x%.3f)" % [s, stretch])
		if absf(upper_scale.y - stretch) > 0.002 or upper_scale.x != 1.0 or upper_scale.z != 1.0:
			_failures.append("avatar arm %d: upper arm's skin scale %s for a stretch of %.3f"
				% [s, upper_scale, stretch])
		if absf(lower_scale.y - stretch) > 0.002 or not is_equal_approx(lower_scale.x, 0.7) \
				or not is_equal_approx(lower_scale.z, 0.7):
			_failures.append("avatar arm %d: forearm's skin scale %s for a stretch of %.3f and "
				% [s, lower_scale, stretch] + "a thickness of 0.7")
		for b in skel.get_bone_count():
			if b == hand or _descends_from(skel, b, hand):
				if skin_scale[b] != Vector3.ONE:
					_failures.append("avatar arm %d: bone %s has a skin scale"
						% [s, skel.get_bone_name(b)])
		arms.hands[s].set(&"forearm_thickness", 1.0)
	for n: MeshInstance3D in skins:
		if n.skin != skins[n] or GXDKBoneStretch.rest_skin(n.skin) != n.skin:
			_failures.append("avatar: the skin of %s was duplicated" % n.name)
	# Back within reach: nothing left.
	await _hold(40, false)
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		for part in ["upper_arm", "lower_arm"]:
			var scale := skel.get_bone_skin_scale(bones[part + suffix])
			if scale != Vector3.ONE:
				_failures.append("avatar arm %d within reach: %s keeps the skin scale %s"
					% [s, part, scale])
	print("avatar within reach again: skin scale upper %s forearm %s"
		% [skel.get_bone_skin_scale(bones["upper_arm_l"]),
		skel.get_bone_skin_scale(bones["lower_arm_l"])])


func _descends_from(skel: Skeleton3D, bone: int, ancestor: int) -> bool:
	var p := skel.get_bone_parent(bone)
	while p >= 0:
		if p == ancestor:
			return true
		p = skel.get_bone_parent(p)
	return false


## Head at 1.6 m and the controllers, with the wrist bent, in front of the chest or (with
## [param far]) out of reach, going in and out a little so the stretch changes every frame, for
## [param frames] physics frames.
func _hold(frames: int, far: bool) -> void:
	for i in frames:
		_wave += 0.21
		_xr_camera.global_transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
		var offsets := [Vector3(-0.22, -0.4, -0.3), Vector3(0.24, -0.35, -0.35)]
		for side in 2:
			var yaw := deg_to_rad(35.0) * (1.0 if side == 0 else -1.0)
			var at := _xr_camera.global_position + (offsets[side] as Vector3)
			if far:
				at = _shoulders[side] + Vector3(0, -0.15, -1).normalized() \
					* (_far[side] - 0.03 + 0.03 * sin(_wave + side))
			Bench.set_grip_pose(_trackers[side], _origin, Transform3D(
				Basis.from_euler(Vector3(deg_to_rad(-40.0), yaw, 0.0)), at))
		await get_tree().physics_frame
#endregion


#region Timings
## Two arms of the mannequin whose stretch changes every frame, and the skeleton's update after
## it: the skin scale, the bind poses with the current code and the legacy copy, each on its own
## instance of the model, in turns.
func _time_stretch() -> void:
	var scene := load(Bench.ARMS_MODEL) as PackedScene
	var names := ["skin scale", "bind poses", "legacy"]
	var skeletons: Array[Skeleton3D] = []
	for i in 3:
		var model := scene.instantiate() as Node3D
		add_child(model)
		skeletons.append(model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	var bones := GXDKBoneProfile.detect(skeletons[0])
	var chain := PackedInt32Array()
	for suffix in ["_l", "_r"]:
		for part in ["upper_arm", "lower_arm", "hand"]:
			chain.append(bones[part + suffix])
	var calls := [INF, INF, INF]
	var update := [INF, INF, INF]
	for pass_index in TIMED_PASSES:
		for turn in 3:
			var which := (turn + pass_index) % 3
			var skel := skeletons[which]
			var stretch: Variant = Legacy if which == 2 else GXDKBoneStretch
			GXDKBoneStretch.use_skin_scale = which == 0
			var in_calls := 0
			var in_update := 0
			for i in TIMED_FRAMES:
				var k := 1.15 + 0.1 * sin(i * 0.21)
				var t0 := Time.get_ticks_usec()
				for a in 2:
					stretch.set_stretch(skel, chain[a * 3], chain[a * 3 + 1], k)
					stretch.set_stretch(skel, chain[a * 3 + 1], chain[a * 3 + 2], k)
					stretch.set_thickness(skel, chain[a * 3 + 1], chain[a * 3 + 2], 0.8)
				var t1 := Time.get_ticks_usec()
				# The pose changes every frame anyway: the skeleton updates with either.
				skel.set_bone_pose_position(chain[1], skel.get_bone_rest(chain[1]).origin * k)
				skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
				in_calls += t1 - t0
				in_update += Time.get_ticks_usec() - t1
			calls[which] = minf(calls[which], float(in_calls) / TIMED_FRAMES)
			update[which] = minf(update[which], float(in_update) / TIMED_FRAMES)
	GXDKBoneStretch.use_skin_scale = true
	for i in 3:
		print("timing two arms, %s: stretch %.1f us, skeleton update %.1f us per frame"
			% [names[i], calls[i], update[i]])
	var duplicated := 0
	for n in skeletons[0].get_parent().find_children("*", "MeshInstance3D", true, false):
		if GXDKBoneStretch.rest_skin((n as MeshInstance3D).skin) != (n as MeshInstance3D).skin:
			duplicated += 1
	if duplicated > 0:
		_failures.append("timing: the skin scale duplicated %d skins" % duplicated)
	for skel in skeletons:
		skel.get_parent().queue_free()


## The avatar's modifiers (the arms, with the stretch) with both arms out of reach and moving,
## in turns with the stretch in the skin scale and in the bind poses: from a modifier placed
## before them to one placed after, the best block of frames of each. The skins' part of the
## update is not in it (see [method _time_stretch]).
func _time_avatar() -> void:
	var skel := _avatar.get_skeleton()
	var first := Probe.new()
	var last := Probe.new()
	var clock := [0, 0, 0]             # start of this update, time added, updates
	first.on_modification = func(_s: Skeleton3D) -> void: clock[0] = Time.get_ticks_usec()
	last.on_modification = func(_s: Skeleton3D) -> void:
		clock[1] += Time.get_ticks_usec() - clock[0]
		clock[2] += 1
	skel.add_child(first)
	skel.move_child(first, 0)
	skel.add_child(last)
	var best := [INF, INF]
	for block in 2 * TIMED_PASSES:
		var which := block % 2
		GXDKBoneStretch.use_skin_scale = which == 0
		await _hold(5, true)
		clock[1] = 0
		clock[2] = 0
		await _hold(60, true)
		if clock[2] > 0:
			best[which] = minf(best[which], float(clock[1]) / clock[2])
	GXDKBoneStretch.use_skin_scale = true
	await _hold(5, true)
	first.queue_free()
	last.queue_free()
	print("timing the avatar's modifiers, arms out of reach: skin scale %.1f us, " % best[0]
		+ "bind poses %.1f us per update" % best[1])
#endregion
