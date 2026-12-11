#-------------------------------------------------------------------------------
# test_full_body_motion.gd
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

## Headless test of the full body's legs and torso while the player moves
## ([GXDKFullBodyModifier3D], fork issue #76), with the sample mannequin. The camera walks
## forwards and sideways, turns on the spot, crouches and leans; the controllers stay in front of
## the chest, and at the end reach forwards. Every frame, after the modifiers, it measures:[br]
## - Feet: how far a planted foot slides, frames with both feet in the air, feet under the
##   floor, and how far a foot faces from the torso after a turn.[br]
## - Knees: bending backwards or inwards from the hip-ankle line, turned away from the foot, and
##   jumps from one frame to the next beyond what the ankle moves.[br]
## - Torso: the head bone's distance to the camera and the hips' jumps.[br]
## Usage: [code]res://tests/test_full_body_motion.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const EYES := 1.6
## Most a planted foot may slide in a frame (m).
const MAX_FOOT_SLIDE := 0.01
## Most a knee may bend backwards (m) or inwards (m) from the hip-ankle line.
const MAX_KNEE_BACK := 0.01
const MAX_KNEE_IN := 0.04
## Most a knee may point away from its foot, with the knee bent (degrees).
const MAX_KNEE_TWIST := 45.0
## Most a knee may move relative to its hip in a frame beyond what its ankle moves (m): a knee
## that snaps straight or flips moves much more than the foot.
const MAX_KNEE_JUMP := 0.025
## Most frames with both feet in the air in one stretch of the test.
const MAX_AIRBORNE := 30
## Fewest steps walking 2.4 m forwards.
const MIN_WALK_STEPS := 6
## Most the head bone may be from the camera (m).
const MAX_HEAD_GAP := 0.25
## Most a foot may face away from the torso once the player stands still after a turn (degrees).
const MAX_FOOT_YAW := 40.0

var _failures: Array[String] = []
var _player: Node3D
var _avatar: GXDKPlayerAvatar
var _origin: XROrigin3D
var _xr_camera: XRCamera3D
var _trackers: Array[XRControllerTracker] = []
var _skel: Skeleton3D
var _bones := {}
var _ids: Array[int] = []
# Last pose after the modifiers: bone index -> world Transform3D.
var _pose := {}
var _fresh := false
var _rest_ankle := 0.0
var _yaw := 0.0
var _stats := {}
var _last := {}
var _start := Vector3()
var _stand_hips := 0.0
var _splay := {"_l": 0.0, "_r": 0.0}
var _reach := 0.0


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(30, 0.2, 30), Color(0.4, 0.4, 0.42))
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	_player = Bench.make_player(2)
	add_child(_player)
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_origin = _player.get_node("XROrigin3D")
	_xr_camera = _player.get_node("XROrigin3D/XRCamera3D")
	await _hold(Vector3(0, EYES, 0), 0.0, 1.0)
	_skel = _avatar.get_skeleton()
	_bones = _avatar.get_bones()
	if _skel == null or not _bones.has("hips"):
		_failures.append("no full body")
		Bench.finish(get_tree(), "full_body_motion", _failures)
		return
	for role in ["hips", "head", "upper_leg_l", "lower_leg_l", "foot_l", "toes_l", "upper_leg_r",
			"lower_leg_r", "foot_r", "toes_r"]:
		if _bones.has(role):
			_ids.append(_bones[role])
	_skel.skeleton_updated.connect(_read)
	await _hold(_cam_pos(), _yaw, 0.5)
	_rest_ankle = minf(_bone("foot_l").origin.y, _bone("foot_r").origin.y)
	_stand_hips = _bone("hips").origin.y
	# The model's toes point a little outwards at rest: the foot's direction is measured from
	# there.
	for side in ["_l", "_r"]:
		_splay[side] = _foot_yaw(side)
	print("toes at rest %.0f and %.0f degrees from the torso" % [_splay["_l"], _splay["_r"]])
	print("ankles at rest %.3f m above the floor" % _rest_ankle)

	await _run("walk forwards", 3.0,
		func(t: float) -> Vector3: return _start + Vector3(0, 0, -0.8 * t), 0.0)
	await _run("stop", 1.0, Callable(), 0.0)
	await _run("walk sideways", 2.0,
		func(t: float) -> Vector3: return _start + Vector3(0.5 * t, 0, 0), 0.0)
	await _run("stop", 1.0, Callable(), 0.0)
	await _run("turn on the spot", 2.0, Callable(), 90.0)
	await _run("stand after the turn", 1.5, Callable(), 0.0, true)
	await _run("crouch", 1.0,
		func(t: float) -> Vector3: return _start + Vector3(0, -0.55 * t, 0), 0.0)
	await _run("crouched", 1.0, Callable(), 0.0, false, true)
	await _run("stand up", 1.0,
		func(t: float) -> Vector3: return _start + Vector3(0, 0.55 * t, 0), 0.0)
	var fwd := Basis(Vector3.UP, deg_to_rad(_yaw)) * Vector3.FORWARD
	await _run("lean forwards", 1.0,
		func(t: float) -> Vector3: return _start + fwd * 0.3 * t + Vector3(0, -0.08 * t, 0), 0.0)
	await _run("leaning", 1.0, Callable(), 0.0)
	await _hold(_cam_pos(), _yaw, 0.3)
	await _reach_forwards()
	Bench.finish(get_tree(), "full_body_motion", _failures)


## Moves the camera for [param seconds]: to [param path] (position at seconds since the start)
## and turning [param yaw_speed] degrees per second, and measures every frame.
func _run(label: String, seconds: float, path: Callable, yaw_speed: float,
		check_feet_yaw := false, crouched := false) -> void:
	_start = _cam_pos()
	_stats = {"slide": 0.0, "slide_total": 0.0, "airborne": 0, "under": 0.0, "knee_back": 0.0,
		"knee_in": 0.0, "knee_twist": 0.0, "knee_jump": -INF, "head_gap": 0.0, "hips_jump": 0.0,
		"steps": 0, "knee_forward": INF, "hips_drop": 0.0}
	_last = {}
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	while t < seconds:
		t += dt
		_yaw += yaw_speed * dt
		var pos: Vector3 = path.call(t) if path.is_valid() else _start
		_set_camera(pos, _yaw)
		_fresh = false
		await get_tree().physics_frame
		if _fresh:
			_measure()
	_stats.hips_drop = _stand_hips - _bone("hips").origin.y
	var s := _stats
	print(("%-21s feet: slide up to %.4f m/frame (%.3f m in all), %d frames both in the air, " +
		"%.3f m under the floor, %d steps; knees: back %.3f m, in %.3f m, twist %.0f deg, " +
		"jump %.3f m/frame more than the ankle; head gap up to %.3f m; hips jump %.3f m/frame") \
		% [label, s.slide, s.slide_total, s.airborne, s.under, s.steps, s.knee_back, s.knee_in,
		s.knee_twist, s.knee_jump, s.head_gap, s.hips_jump])
	if s.slide > MAX_FOOT_SLIDE:
		_failures.append("%s: a planted foot slides %.3f m in a frame" % [label, s.slide])
	if s.knee_back > MAX_KNEE_BACK:
		_failures.append("%s: a knee bends %.3f m backwards" % [label, s.knee_back])
	if s.knee_in > MAX_KNEE_IN:
		_failures.append("%s: a knee bends %.3f m inwards" % [label, s.knee_in])
	if s.knee_twist > MAX_KNEE_TWIST:
		_failures.append("%s: a knee points %.0f degrees away from its foot" % [label,
			s.knee_twist])
	if s.knee_jump > MAX_KNEE_JUMP:
		_failures.append("%s: a knee jumps %.3f m more than its ankle in a frame" % [label,
			s.knee_jump])
	if s.head_gap > MAX_HEAD_GAP:
		_failures.append("%s: the head is %.3f m from the camera" % [label, s.head_gap])
	if s.airborne > MAX_AIRBORNE:
		_failures.append("%s: both feet in the air for %d frames" % [label, s.airborne])
	if label == "walk forwards" and s.steps < MIN_WALK_STEPS:
		_failures.append("%s: only %d steps" % [label, s.steps])
	if s.under > 0.02:
		_failures.append("%s: a foot goes %.3f m under the floor" % [label, s.under])
	if check_feet_yaw:
		var most := 0.0
		for side in ["_l", "_r"]:
			most = maxf(most, absf(_foot_yaw(side)))
		print("  feet face up to %.0f degrees from the torso" % most)
		if most > MAX_FOOT_YAW:
			_failures.append("%s: a foot faces %.0f degrees from the torso" % [label, most])
	if crouched:
		print("  hips %.2f m down, knees %.3f m in front of the ankles" % [s.hips_drop,
			s.knee_forward])
		if s.hips_drop < 0.3:
			_failures.append("crouched: the hips only go %.2f m down" % s.hips_drop)
		if s.knee_forward < 0.05:
			_failures.append("crouched: the knees are %.3f m in front of the ankles"
				% s.knee_forward)


func _measure() -> void:
	var s := _stats
	var cam := _xr_camera.global_position
	var torso_fwd := Basis(Vector3.UP, deg_to_rad(_yaw)) * Vector3.FORWARD
	var hips := _bone("hips").origin
	s.head_gap = maxf(s.head_gap, _bone("head").origin.distance_to(cam))
	if _last.has("hips"):
		s.hips_jump = maxf(s.hips_jump, (hips - (_last.hips as Vector3)).length())
	_last.hips = hips
	var up_count := 0
	for side in ["_l", "_r"]:
		var hip := _bone("upper_leg" + side).origin
		var knee := _bone("lower_leg" + side).origin
		var ankle := _bone("foot" + side).origin
		var height := ankle.y - _rest_ankle
		s.under = maxf(s.under, -height)
		# A foot in a step leaves the floor at once (its height follows a sine), so 4 mm only
		# leaves out the first and last moment of a step.
		var planted := height < 0.004
		if not planted:
			up_count += 1
		var key: String = "ankle" + side
		if _last.has(key):
			var was: Array = _last[key]
			if planted and was[1]:
				var slide := Vector2(ankle.x - (was[0] as Vector3).x,
					ankle.z - (was[0] as Vector3).z).length()
				s.slide = maxf(s.slide, slide)
				s.slide_total += slide
			if planted and not was[1]:
				s.steps += 1
		_last[key] = [ankle, planted]
		# The knee off the hip-ankle line, against the foot's direction and the body's side.
		var axis := (ankle - hip).normalized()
		var off := (knee - hip) - axis * axis.dot(knee - hip)
		var foot_fwd := _foot_forward(side, torso_fwd)
		var across := foot_fwd - axis * axis.dot(foot_fwd)
		across = across.normalized() if across.length_squared() > 1e-6 else foot_fwd
		s.knee_back = maxf(s.knee_back, -off.dot(across))
		var outward := hip - hips
		outward = (outward - axis * axis.dot(outward) - across * across.dot(outward)).normalized()
		s.knee_in = maxf(s.knee_in, -off.dot(outward))
		if off.length() > 0.03:
			s.knee_twist = maxf(s.knee_twist, rad_to_deg(off.normalized().angle_to(across)))
		s.knee_forward = minf(s.knee_forward, (knee - ankle).dot(foot_fwd.slide(Vector3.UP)
			.normalized()))
		var rel := knee - hip
		var ankle_rel := ankle - hip
		var kkey: String = "knee" + side
		if _last.has(kkey):
			var was: Array = _last[kkey]
			s.knee_jump = maxf(s.knee_jump, rel.distance_to(was[0] as Vector3)
				- ankle_rel.distance_to(was[1] as Vector3))
		_last[kkey] = [rel, ankle_rel]
	if up_count == 2:
		s.airborne += 1


# Where the foot of [param side] points, flat: from the foot to the toes, or the torso's forward.
func _foot_forward(side: String, fallback: Vector3) -> Vector3:
	if not _bones.has("toes" + side):
		return fallback
	var f := (_bone("toes" + side).origin - _bone("foot" + side).origin).slide(Vector3.UP)
	if f.length_squared() < 1e-8:
		return fallback
	return Basis(Vector3.UP, -deg_to_rad(_splay[side])) * f.normalized()


# Angle (degrees) between the foot of [param side] and the torso's forward, flat.
func _foot_yaw(side: String) -> float:
	var torso := Basis(Vector3.UP, deg_to_rad(_yaw)) * Vector3.FORWARD
	return rad_to_deg(torso.signed_angle_to(_foot_forward(side, torso), Vector3.UP))


func _bone(role: String) -> Transform3D:
	return _pose.get(_bones.get(role, -1), Transform3D())


func _read() -> void:
	var g := _skel.global_transform
	for b in _ids:
		_pose[b] = g * _skel.get_bone_global_pose(b)
	_fresh = true


func _cam_pos() -> Vector3:
	return _xr_camera.global_position


func _set_camera(pos: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	_xr_camera.global_transform = Transform3D(b, pos)
	var cam := _xr_camera.global_transform
	var yaw_b := Basis(Vector3.UP, deg_to_rad(yaw))
	var offsets := [Vector3(-0.22, -0.4, -0.35 - _reach), Vector3(0.24, -0.35, -0.42 - _reach)]
	for side in 2:
		var grip := yaw_b * Basis.from_euler(Vector3(deg_to_rad(-20.0), 0.0, 0.0))
		Bench.set_grip_pose(_trackers[side], _origin,
			Transform3D(grip, cam.origin + yaw_b * (offsets[side] as Vector3)))


## Both controllers go up to half a metre further forwards: prints how much the arms stretch
## and how far the shoulders move (the chest does not follow the hands; for the record).
func _reach_forwards() -> void:
	var ids: Array = []
	for role in ["upper_arm_r", "lower_arm_r", "hand_r", "upper_chest", "chest"]:
		if _bones.has(role):
			ids.append(_bones[role])
	var rest_len := GXDKTwoBoneIK.lengths(_skel, _bones["upper_arm_r"], _bones["lower_arm_r"],
		_bones["hand_r"])
	var arm := (rest_len.x + rest_len.y) * _skel.global_basis.get_scale().x
	for reach in [0.0, 0.2, 0.35, 0.5]:
		_reach = reach
		await _hold(_cam_pos(), _yaw, 0.4)
		var p: Dictionary = await Bench.read_bones(get_tree(), _skel, ids)
		var sh: Vector3 = p[_bones["upper_arm_r"]]
		var el: Vector3 = p[_bones["lower_arm_r"]]
		var wr: Vector3 = p[_bones["hand_r"]]
		print("reach %.2f m further: right arm at %.2f of its length" % [reach,
			(sh.distance_to(el) + el.distance_to(wr)) / arm])
	_reach = 0.0


func _hold(pos: Vector3, yaw: float, seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		_set_camera(pos, yaw)
		await get_tree().physics_frame
