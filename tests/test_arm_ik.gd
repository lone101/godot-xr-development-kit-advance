#-------------------------------------------------------------------------------
# test_arm_ik.gd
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

## Headless test of the arms' IK ([GXDKArmsModifier3D] and [GXDKTwoBoneIK], fork issue #76) with
## the sample mannequin in [code]IK_ARMS[/code]. The hands are moved by hand (no physics), the
## bones are read after the modifiers and everything is measured against the shoulder and the
## arm's length:[br]
## 1. Where the elbow is in nine poses (arm hanging, chest, reaching forward, overhead, across the
##    chest, behind the back, next to the shoulder, to the side, in front of the face): it bends
##    the way an arm does and stays out of the torso.[br]
## 2. Elbow flips: the hand goes along five paths in 1 cm steps and the elbow must not turn about
##    the shoulder-wrist line more than a few degrees per step.[br]
## 3. Wrist twist: the hand rolls a full turn about the forearm and the forearm must follow
##    without a jump.[br]
## 4. Reach: the hand goes away from the shoulder past the arm's length; the elbow must not snap
##    straight, the shoulder goes with the reach and the wrist stays on the hand.[br]
## 5. Cost of a pass of the modifier.
## Usage: [code]res://tests/test_arm_ik.tscn -- [folder][/code] (with a folder and a window it
## saves a picture of each pose).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const DISABLED := GXDKCollisionHand.CollisionHandMode.DISABLED
## Hand step along the paths (m).
const STEP := 0.01
## Poses: the hand from the shoulder in arm lengths, in the avatar's axes (x out, y up,
## z forwards), and the test the elbow must pass.
const POSES := [
	["hanging", Vector3(0.10, -0.90, 0.10)],
	["chest", Vector3(0.0, -0.25, 0.60)],
	["forward", Vector3(0.0, 0.0, 0.95)],
	["overhead", Vector3(0.10, 0.90, 0.20)],
	["across", Vector3(-0.75, -0.10, 0.45)],
	["behind", Vector3(0.25, -0.60, -0.55)],
	["near_shoulder", Vector3(0.05, 0.05, 0.25)],
	["side", Vector3(0.95, 0.0, 0.05)],
	["face", Vector3(-0.25, 0.30, 0.45)],
]
## Most the elbow may sink into the torso (m).
const MAX_TORSO_DEPTH := 0.02
## Most the elbow may turn about the shoulder-wrist line in a 1 cm hand step (degrees).
const MAX_SWIVEL_STEP := 12.0
## Most the elbow may move in a 1 cm hand step (m).
const MAX_ELBOW_STEP := 0.045
## Most the forearm's roll may change in a 2 degree step of the hand's roll (degrees).
const MAX_ROLL_STEP := 6.0
## Most the wrist may be from the hand within the arm's stretch (m).
const MAX_WRIST_GAP := 0.012

var _failures: Array[String] = []
var _folder := ""
var _camera: GXDKFreeCamera
var _player: Node3D
var _avatar: GXDKPlayerAvatar
var _hands: Array[Node3D] = []
var _skel: Skeleton3D
var _bones := {}
# Last pose read after the modifiers, per side: shoulder, elbow and wrist in the world.
var _shoulder: Array[Vector3] = [Vector3(), Vector3()]
var _elbow: Array[Vector3] = [Vector3(), Vector3()]
var _wrist: Array[Vector3] = [Vector3(), Vector3()]
var _forearm_basis: Array[Basis] = [Basis(), Basis()]
var _hand_basis: Array[Basis] = [Basis(), Basis()]
var _length := 0.5
var _target_wrist := Vector3()
var _wrist_known: Array[bool] = [false, false]
var _wrist_local: Array[Vector3] = [Vector3(), Vector3()]
var _half_width := 0.17


func _ready() -> void:
	_folder = Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(20, 0.2, 20), Color(0.4, 0.4, 0.42))
	_camera = Bench.desktop_camera(self)
	_player = Bench.make_player(1)
	add_child(_player)
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_hands = [_player.get_node("XROrigin3D/LeftCollisionHand"),
		_player.get_node("XROrigin3D/RightCollisionHand")]
	(_player.get_node("XROrigin3D/XRCamera3D") as Node3D).position = Vector3(0, 1.6, 0)
	for h in _hands:
		h.set("mode", DISABLED)
	for i in 6:
		await get_tree().process_frame
	_skel = _avatar.get_skeleton()
	_bones = _avatar.get_bones()
	if _skel == null:
		_failures.append("no arms model")
		Bench.finish(get_tree(), "arm_ik", _failures)
		return
	_skel.skeleton_updated.connect(_read)
	await _measure_arm()
	for side in 2:
		await _test_poses(side)
	await _test_paths()
	await _test_twist()
	await _test_reach()
	await _test_cost()
	Bench.finish(get_tree(), "arm_ik", _failures)


# The arm's length and the shoulders at rest, with both hands close to the chest.
func _measure_arm() -> void:
	for side in 2:
		_hands[side].global_transform = Transform3D(Basis(),
			Vector3(-0.2 if side == 0 else 0.2, 1.1, -0.25))
	await Bench.process_frames(get_tree(), 5)
	_length = _shoulder[1].distance_to(_elbow[1]) + _elbow[1].distance_to(_wrist[1])
	_half_width = absf(_anchor(1).x - _anchor(0).x) * 0.5
	print("arm length %.3f m, shoulders %.3f m apart, at %s" % [_length, _half_width * 2.0,
		_shoulder[1]])


func _test_poses(side: int) -> void:
	var name_of := "left" if side == 0 else "right"
	for p: Array in POSES:
		await _put(side, p[1] as Vector3)
		var n := _to_axes(side, _swivel(side))
		var e := _to_axes(side, _elbow[side] - _shoulder[side]) / _length
		var depth := _torso_depth(side)
		print("%s %-13s elbow dir (out %.2f, up %.2f, fwd %.2f), at (%.2f, %.2f, %.2f) L, "
			% [name_of, p[0], n.x, n.y, n.z, e.x, e.y, e.z] + "%.3f m into the torso" % depth)
		var where := "%s/%s" % [name_of, p[0]]
		if depth > MAX_TORSO_DEPTH:
			_failures.append("%s: the elbow is %.3f m inside the torso" % [where, depth])
		var ok := true
		match p[0]:
			"hanging":
				ok = n.z < -0.3
			"chest", "forward", "face":
				ok = n.y < -0.3 and n.x > -0.2
			"overhead":
				ok = n.x > 0.2
			"across":
				ok = e.z > 0.05 and n.y < 0.2
			"behind":
				ok = n.x > 0.0
			"near_shoulder":
				ok = n.y < -0.3
			"side":
				ok = n.y < 0.0 or n.z < 0.0
		if not ok:
			_failures.append("%s: the elbow bends the wrong way (out %.2f, up %.2f, fwd %.2f)"
				% [where, n.x, n.y, n.z])
		if side == 1 and _folder != "" and Bench.can_capture():
			_camera.fov = 60.0
			Bench.look_from(_camera, Vector3(1.4, 1.9, -1.7), Vector3(0.1, 1.25, 0))
			await Bench.capture(get_tree(), _folder, "arm_ik_" + (p[0] as String))


# The right hand along five paths in 1 cm steps: the elbow must follow without flips.
func _test_paths() -> void:
	var paths := {
		# Around the hanging arm: a circle of 25 degrees about straight down.
		"around_hanging": func(t: float) -> Vector3:
			var a := t * TAU
			return Vector3(sin(a) * 0.42, -0.9, cos(a) * 0.42).normalized() * 0.9,
		# From the hip up over the head, in front of the shoulder.
		"front_arc": func(t: float) -> Vector3:
			var a := lerpf(-80.0, 110.0, t)
			return Vector3(0.05, sin(deg_to_rad(a)), cos(deg_to_rad(a))) * 0.85,
		# At chest height from the side to across the chest.
		"chest_arc": func(t: float) -> Vector3:
			var a := lerpf(90.0, -70.0, t)
			return Vector3(sin(deg_to_rad(a)), -0.15, cos(deg_to_rad(a))).normalized() * 0.8,
		# From the hanging arm to behind the back and out to the side.
		"behind_arc": func(t: float) -> Vector3:
			var a := lerpf(0.0, 200.0, t)
			return Vector3(0.25 + 0.5 * maxf(sin(deg_to_rad(a - 90.0)), 0.0), -0.6,
				-0.55 * sin(deg_to_rad(minf(a, 180.0)))).normalized() * 0.85,
		# From the side straight up and down in front of the face.
		"side_to_top": func(t: float) -> Vector3:
			var a := lerpf(-60.0, 100.0, t)
			return Vector3(cos(deg_to_rad(a)) * 0.8, sin(deg_to_rad(a)), 0.15).normalized() * 0.85,
	}
	for path_name: String in paths:
		var f: Callable = paths[path_name]
		# As many steps as the path needs for the hand to move 1 cm at most.
		var length := 0.0
		var last: Vector3 = f.call(0.0)
		for i in 400:
			var p: Vector3 = f.call((i + 1) / 400.0)
			length += p.distance_to(last) * _length
			last = p
		var steps := int(ceil(length / STEP))
		await _put(1, f.call(0.0))
		await Bench.process_frames(get_tree(), 11)
		var before := _swivel(1)
		var elbow := _elbow[1]
		var most_turn := 0.0
		var most_move := 0.0
		var most_depth := 0.0
		var at := 0.0
		for i in steps:
			await _put(1, f.call((i + 1.0) / steps), 1)
			var now := _swivel(1)
			var turn := rad_to_deg(before.angle_to(now)) if _bend(1) > 0.02 else 0.0
			if turn > most_turn:
				most_turn = turn
				at = (i + 1.0) / steps
			most_move = maxf(most_move, _elbow[1].distance_to(elbow))
			most_depth = maxf(most_depth, _torso_depth(1))
			before = now
			elbow = _elbow[1]
		print("path %-15s %d steps: elbow turns up to %.1f deg/step (at t=%.2f), moves up to "
			% [path_name, steps, most_turn, at] + "%.3f m/step, %.3f m into the torso"
			% [most_move, most_depth])
		if most_turn > MAX_SWIVEL_STEP:
			_failures.append("path %s: the elbow flips (%.1f degrees in a 1 cm step, t=%.2f)"
				% [path_name, most_turn, at])
		if most_move > MAX_ELBOW_STEP:
			_failures.append("path %s: the elbow jumps %.3f m in a 1 cm step" % [path_name,
				most_move])
		if most_depth > MAX_TORSO_DEPTH:
			_failures.append("path %s: the elbow goes %.3f m into the torso" % [path_name,
				most_depth])


# The right hand rolls about the forearm in 2 degree steps, from its start to -210 degrees, to
# +210 and back (with controllers the hand passes half a turn over the forearm: the elbow does not
# follow the shoulder's rotation): the forearm follows part of it, without jumps.
func _test_twist() -> void:
	await _put(1, Vector3(0.0, -0.25, 0.60))
	await Bench.process_frames(get_tree(), 11)
	var base := _hands[1].global_basis
	var axis := (_wrist[1] - _elbow[1]).normalized()
	var most_step := 0.0
	var at := 0.0
	var last_roll := _forearm_roll(axis)
	var start_roll := last_roll
	var reached := Vector2()
	var angles: Array[float] = []
	for i in 105:
		angles.append(-2.0 * (i + 1))
	for i in 210:
		angles.append(-208.0 + 2.0 * i)
	for i in 105:
		angles.append(210.0 - 2.0 * (i + 1))
	for angle in angles:
		_hands[1].global_basis = Basis(axis, deg_to_rad(angle)) * base
		await Bench.process_frames(get_tree(), 2)
		var roll := _forearm_roll(axis)
		var step := absf(rad_to_deg(angle_difference(last_roll, roll)))
		if step > most_step:
			most_step = step
			at = angle
		last_roll = roll
		var turned := rad_to_deg(angle_difference(start_roll, roll))
		reached = Vector2(minf(reached.x, turned), maxf(reached.y, turned))
	_hands[1].global_basis = base
	await Bench.process_frames(get_tree(), 5)
	print("twist: forearm roll changes up to %.1f deg per 2 deg of hand roll (at %.0f deg), "
		% [most_step, at] + "the forearm turns from %.0f to %.0f deg" % [reached.x, reached.y])
	if most_step > MAX_ROLL_STEP:
		_failures.append("twist: the forearm jumps %.0f degrees when the hand rolls past %.0f"
			% [most_step, at])
	if reached.y - reached.x < 120.0:
		_failures.append("twist: the forearm only turns %.0f degrees with the hand"
			% (reached.y - reached.x))


# Roll of the forearm bone about [param axis] (radians), from its basis.
func _forearm_roll(axis: Vector3) -> float:
	var b := _forearm_basis[1]
	var ref := axis.cross(Vector3.UP).normalized()
	var x := (b.x - axis * axis.dot(b.x)).normalized()
	return ref.signed_angle_to(x, axis)


# The right hand goes away from the shoulder, forwards and a little down, from 0.6 to 1.45 arm
# lengths in 5 mm steps.
func _test_reach() -> void:
	var dir := Vector3(0.0, -0.2, 1.0).normalized()
	await _put(1, dir * 0.6)
	await Bench.process_frames(get_tree(), 11)
	var elbow := _elbow[1]
	var bend := _bend(1)
	var most_move := 0.0
	var most_at := 0.0
	var gap_within := 0.0
	var slide_at := {}
	var steps := int((1.45 - 0.6) * _length / 0.005)
	var first_slide := -1.0
	var last_slide := 0.0
	var most_slide_step := 0.0
	for i in steps:
		var r := 0.6 + (i + 1) * 0.005 / _length
		await _put(1, dir * r, 1)
		# The elbow's sideways move: how far it goes from the shoulder-wrist line per step.
		var move := absf(_bend(1) - bend)
		if move > most_move:
			most_move = move
			most_at = r
		bend = _bend(1)
		elbow = _elbow[1]
		var slide := _shoulder[1].distance_to(_anchor(1))
		if slide > 0.002 and first_slide < 0.0:
			first_slide = r
		most_slide_step = maxf(most_slide_step, absf(slide - last_slide))
		last_slide = slide
		var gap := _wrist[1].distance_to(_target_wrist)
		if r <= 1.2:
			gap_within = maxf(gap_within, gap)
		for mark: float in [0.8, 0.95, 1.0, 1.1, 1.3]:
			if not slide_at.has(mark) and r >= mark:
				slide_at[mark] = [slide, _bend(1), gap,
					(_shoulder[1].distance_to(_elbow[1]) + _elbow[1].distance_to(_wrist[1]))
					/ _length]
	for mark: float in slide_at:
		var v: Array = slide_at[mark]
		print("reach %.2f L: shoulder moved %.3f m, elbow %.3f m off the line, wrist %.3f m "
			% [mark, v[0], v[1], v[2]] + "from the hand, arm %.2f of its length" % v[3])
	print("reach: the elbow moves up to %.4f m sideways per 5 mm of hand (at %.2f L); the "
		% [most_move, most_at] + "shoulder starts moving at %.2f L, %.4f m per step at most; "
		% [first_slide, most_slide_step] + "wrist gap up to %.3f m within 1.2 L" % gap_within)
	if most_move > 0.012:
		_failures.append("reach: the elbow snaps %.3f m sideways in a 5 mm step at %.2f L"
			% [most_move, most_at])
	if gap_within > MAX_WRIST_GAP:
		_failures.append("reach: the wrist is %.3f m from the hand within the arm's stretch"
			% gap_within)
	if first_slide < 0.0 or first_slide > 0.97:
		_failures.append("reach: the shoulder does not go with the reach before the arm is "
			+ "straight (it starts at %.2f L)" % first_slide)
	# Overhead: the shoulder goes up with the hand.
	await _put(1, Vector3(0.1, 0.9, 0.2))
	await Bench.process_frames(get_tree(), 11)
	var lift := _shoulder[1].y - _anchor(1).y
	print("overhead: the shoulder goes up %.3f m" % lift)
	if lift < 0.01:
		_failures.append("overhead: the shoulder does not go up with the hand (%.3f m)" % lift)


# Time of a pass of the arms modifier (both arms), averaged: with the fingers, with the arm
# alone, and with the arm alone without this issue's additions (elbow field, shoulder, soft
# reach), to give what they cost.
func _test_cost() -> void:
	var mod := _skel.get_node_or_null("GXDKArmsModifier3D") as GXDKArmsModifier3D
	if mod == null:
		return
	await _put(1, Vector3(0.0, -0.25, 0.60))
	await _put(0, Vector3(0.0, -0.25, 0.60))
	var touch := mod.fingers_touch
	# Through set() and get(): without these properties (the IK before #76) they do nothing.
	var added: Array[StringName] = [&"elbow_follow", &"shoulder_raise", &"shoulder_reach",
		&"reach_softness"]
	var saved := added.map(func(p: StringName) -> Variant: return mod.get(p))
	var cases := [["with fingers", true, true], ["arm only", false, true],
		["arm only, without elbow field, shoulder and soft reach", false, false]]
	for c: Array in cases:
		mod.fingers_touch = c[1] and touch
		mod.copy_gxdk_fingers = c[1]
		if not c[2]:
			for p in added:
				if mod.get(p) != null:
					mod.set(p, 0.0)
		var best := INF
		for round in 5:
			var t0 := Time.get_ticks_usec()
			for i in 200:
				mod._process_modification()
			best = minf(best, (Time.get_ticks_usec() - t0) / 200.0)
		print("cost: %.0f us per pass of GXDKArmsModifier3D (two arms, %s)" % [best, c[0]])
	mod.fingers_touch = touch
	mod.copy_gxdk_fingers = true
	for i in added.size():
		if saved[i] != null:
			mod.set(added[i], saved[i])


# Puts the hand of [param side] so its wrist is at [param offset] (arm lengths from the shoulder
# at rest, in the avatar's axes), reaching in that direction with the palm inwards.
func _put(side: int, offset: Vector3, frames := 4) -> void:
	var mirror := -1.0 if side == 0 else 1.0
	# Avatar axes to the world: x out, y up, z forwards (-Z in the world).
	var world := Vector3(offset.x * mirror, offset.y, -offset.z) * _length
	var target := _anchor(side) + world
	var dir := world.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	var basis := Basis.looking_at(dir, up)
	# The hand node so the avatar's wrist lands on the target.
	var hand := _hands[side]
	hand.global_transform = Transform3D(basis, target - basis * _wrist_local[side])
	_target_wrist = target
	await Bench.process_frames(get_tree(), frames + 1)
	if not _wrist_known[side]:
		# Where the avatar's wrist is in the hand node, which is fixed: measured once.
		_wrist_local[side] = hand.global_transform.affine_inverse() * _wrist[side]
		_wrist_known[side] = true
		await _put(side, offset, frames)


func _read() -> void:
	for side in 2:
		var suffix := "_l" if side == 0 else "_r"
		var g := _skel.global_transform
		_shoulder[side] = g * _skel.get_bone_global_pose(_bones["upper_arm" + suffix]).origin
		var forearm := _skel.get_bone_global_pose(_bones["lower_arm" + suffix])
		_elbow[side] = g * forearm.origin
		_forearm_basis[side] = (g.basis * forearm.basis).orthonormalized()
		var hand := _skel.get_bone_global_pose(_bones["hand" + suffix])
		_wrist[side] = g * hand.origin
		_hand_basis[side] = (g.basis * hand.basis).orthonormalized()


# Where the elbow is about the shoulder-wrist line: a unit vector across it, in the world.
func _swivel(side: int) -> Vector3:
	var axis := (_wrist[side] - _shoulder[side]).normalized()
	var e := _elbow[side] - _shoulder[side]
	var n := e - axis * axis.dot(e)
	return n.normalized() if n.length_squared() > 1e-10 else Vector3.ZERO


# How far the elbow is from the shoulder-wrist line (m).
func _bend(side: int) -> float:
	var axis := (_wrist[side] - _shoulder[side]).normalized()
	var e := _elbow[side] - _shoulder[side]
	return (e - axis * axis.dot(e)).length()


# The shoulder joint of [param side] at rest, where the model is now (the IK does not move it).
func _anchor(side: int) -> Vector3:
	var suffix := "_l" if side == 0 else "_r"
	return _skel.global_transform * _skel.get_bone_global_rest(_bones["upper_arm" + suffix]).origin


# A world vector in the avatar's axes of [param side]: x out, y up, z forwards.
func _to_axes(side: int, v: Vector3) -> Vector3:
	return Vector3(v.x * (-1.0 if side == 0 else 1.0), v.y, -v.z)


# How far the elbow is inside the torso (m): a vertical cylinder under the shoulders, three
# quarters of the half width across, centred between them.
func _torso_depth(side: int) -> float:
	var a := _anchor(side)
	if _elbow[side].y > a.y:
		return 0.0
	var centre := (_anchor(0) + _anchor(1)) * 0.5
	var d := Vector2(_elbow[side].x - centre.x, _elbow[side].z - centre.z).length()
	return maxf(_half_width * 0.75 - d, 0.0)
