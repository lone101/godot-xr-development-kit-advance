#-------------------------------------------------------------------------------
# test_finger_state_poses.gd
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

## Headless test of the fingers set apart in one controller state
## ([member GXDKHandProfile.state_poses], fork issue #105):[br]
## - in the final pose "Thumb up" an index set apart curled shows exactly its values, on both
##   hands, as the same values in the relaxed pose would (mirrored the same way);[br]
## - in every other final pose, and at rest, the index is the same as without it;[br]
## - from the grip released to the thumb up, and back with the thumb on the controller or the
##   index on the trigger, it changes without jumps;[br]
## - a state cannot set the fingers it moves (the index of "trigger_touch"), and the thumb up's
##   is not used without a thumb up pose;[br]
## - a profile without states saves no new property (existing files look the same), and one with
##   them keeps them;[br]
## - when another state moves a finger set apart, that finger's own input wins: the thumb up's
##   index goes to the trigger when it is touched or pressed, and to the fist with the grip;[br]
## - "Grip fully pressed" with the index straight (pointing) and its own thumb shows them with the
##   grip pressed and the trigger untouched, and the hand at rest's when the grip is released;[br]
## - with something held the grab pose is the same as without states;[br]
## - in game ([GXDKDesktopSimulator]) the index curls with the thumb up and goes to the trigger
##   when it touches it, and the thumb up's index is not used before the thumb proximity sensor
##   has given a signal.

const Bench := preload("res://tests/gxdk_test_bench.gd")
const Rig := preload("res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_rig.gd")
const RIGHT := GXDKDesktopSimulator.RIGHT
const CURL := 80.0
## Largest change (rad) of a value per 1 % step of an input.
const MAX_STEP := 0.05
const PROFILE_PATH := "user://gxdk_test_state_profile.tres"

var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	_test_exact()
	_test_smooth()
	_test_ignored()
	_test_who_wins()
	_test_save()
	await _test_in_game()
	Bench.finish(get_tree(), "finger_state_poses", _failures)


func _fail(what: String) -> void:
	_failures.append(what)
	print("  FAIL ", what)


# A profile with the thumb up and, in it, the index curled.
static func _profile() -> GXDKHandProfile:
	var p := GXDKHandProfile.new()
	p.thumb_up_pose = GXDKHandProfile.get_default_pose("thumb_up")
	var up := GXDKFingerPoses.new()
	up.index_enabled = true
	up.index_spread = deg_to_rad(-5.0)
	up.index_proximal_curl = deg_to_rad(CURL)
	up.index_intermediate_curl = deg_to_rad(CURL)
	up.index_distal_curl = deg_to_rad(60.0)
	p.state_poses["thumb_up"] = up
	return p


# "Grip fully pressed" with the index straight (pointing) and its own thumb.
static func _point() -> GXDKFingerPoses:
	var point := GXDKFingerPoses.new()
	point.index_enabled = true
	point.index_spread = 0.0
	point.index_proximal_curl = 0.0
	point.index_intermediate_curl = 0.0
	point.index_distal_curl = 0.0
	point.thumb_enabled = true
	point.thumb_proximal_curl = deg_to_rad(5.0)
	point.thumb_distal_curl = deg_to_rad(5.0)
	return point


static func _values(mod: GXDKControllerFingersModifier3D, f: int, c: Array) -> PackedFloat32Array:
	return mod.get_finger_values(f, c[0], c[1])


# Difference of two rotations, without the noise of acos near 1 (Quaternion.angle_to).
static func _quat_gap(a: Quaternion, b: Quaternion) -> float:
	return minf((a - b).length(), (a + b).length())


static func _differ(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var d := 0.0
	for i in a.size():
		d = maxf(d, absf(a[i] - b[i]))
	return d


## Exact in "Thumb up", unchanged elsewhere; both sides as the relaxed pose's values.
func _test_exact() -> void:
	var profile := _profile()
	var plain := GXDKHandProfile.new()
	plain.thumb_up_pose = profile.thumb_up_pose
	var mod := GXDKControllerFingersModifier3D.new()
	var ref := GXDKControllerFingersModifier3D.new()
	mod.use_profile(profile)
	ref.use_profile(plain)
	var roots: Array[Node3D] = []
	var skels: Array[Skeleton3D] = []
	for s in 2:
		var root := (load(GXDKPlayerAvatar.GXDK_HAND_SCENES[s]) as PackedScene).instantiate()
		add_child(root)
		roots.append(root)
		skels.append(Rig._find_skeleton(root))
	var rig = Rig.new()
	rig.setup_gxdk(skels[0], skels[1], profile)
	var up: GXDKFingerPoses = profile.state_poses["thumb_up"]
	var want := PackedFloat32Array([up.index_spread, up.index_proximal_curl,
		up.index_intermediate_curl, up.index_distal_curl, 0.0])
	for fp: Dictionary in Rig.FINAL_POSES:
		var c: Array = rig.final_closures(fp)
		var got := _values(mod, 1, c)
		var d := _differ(got, want if fp["name"] == "thumb_up" else _values(ref, 1, c))
		if d > 1e-5:
			_fail("%s: the index is %.5f rad off" % [fp["name"], d])
		for f in [0, 2, 3, 4]:
			if _differ(_values(mod, f, c), _values(ref, f, c)) > 1e-6:
				_fail("%s: finger %d changes with the thumb up's index" % [fp["name"], f])
	# Both hands as with the same values in the relaxed pose (the index's closure is 0 there).
	var same := GXDKHandProfile.new()
	same.thumb_up_pose = profile.thumb_up_pose
	var relaxed := GXDKHandProfile.get_default_pose("relaxed").duplicate() as GXDKFingerPoses
	for p: String in ["index_spread", "index_proximal_curl", "index_intermediate_curl",
			"index_distal_curl"]:
		relaxed.set(p, up.get(p))
	same.relaxed_pose = relaxed
	var c: Array = rig.final_closures(Rig.find_final_pose("thumb_up"))
	var worst := 0.0
	for s in 2:
		rig.profile = profile
		var a: Skeleton3D = rig.evaluate(s, c[0], c[1])
		var rot_a := {}
		for b: String in GXDKControllerFingersModifier3D.BONES["index"]:
			var i := a.find_bone(GXDKControllerFingersModifier3D.PREFIXES[s] + b)
			rot_a[i] = a.get_bone_pose_rotation(i)
		rig.profile = same
		var bsk: Skeleton3D = rig.evaluate(s, c[0], c[1])
		for i: int in rot_a:
			worst = maxf(worst, _quat_gap(rot_a[i], bsk.get_bone_pose_rotation(i)))
	print("thumb up index vs the same values at rest: %.6f rad" % worst)
	if worst > 1e-5:
		_fail("the index set apart is not posed (or mirrored) as a pose's (%.6f rad)" % worst)
	rig.dispose()
	mod.free()
	ref.free()
	for r in roots:
		r.queue_free()


## No jumps: grip, thumb away, thumb on and index on the trigger swept in 1 % steps.
func _test_smooth() -> void:
	var mod := GXDKControllerFingersModifier3D.new()
	var profile := _profile()
	profile.state_poses["grip_pressed"] = _point()
	mod.use_profile(profile)
	# [trigger, grip, index on, thumb on, away] from -> to.
	var sweeps: Array = [
		[[0.0, 0.0, 0.0, 0.0, 1.0], [0.0, 1.0, 0.0, 0.0, 1.0]],
		[[0.0, 1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0, 1.0]],
		[[0.0, 1.0, 0.0, 0.0, 1.0], [0.0, 1.0, 1.0, 0.0, 1.0]],
		[[0.0, 1.0, 1.0, 0.0, 1.0], [1.0, 1.0, 1.0, 0.0, 1.0]],
		[[0.0, 1.0, 0.0, 0.0, 1.0], [0.0, 1.0, 0.0, 1.0, 0.0]],
		# "Grip fully pressed" pointing: grip pressed and released, the trigger pressed into a
		# fist, the thumb put on the controller and lifted into a thumb up.
		[[0.0, 0.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0, 0.0]],
		[[0.0, 1.0, 0.0, 0.0, 0.0], [1.0, 1.0, 1.0, 0.0, 0.0]],
		[[0.0, 1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 1.0, 0.0]],
		[[0.0, 1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0, 1.0]],
	]
	var worst := 0.0
	for sw: Array in sweeps:
		var last := PackedFloat32Array()
		for k in 101:
			var t := k / 100.0
			var i: Array = []
			for n in 5:
				i.append(lerpf(sw[0][n], sw[1][n], t))
			var c := mod.compute_closures(i[0], i[1], i[2], i[3], i[4])
			for f in 5:
				var v := mod.get_finger_values(f, c, 0.0)
				if not last.is_empty():
					var prev := last.slice(5 * f, 5 * f + 5)
					worst = maxf(worst, _differ(v, prev))
			last = PackedFloat32Array()
			for f in 5:
				last.append_array(mod.get_finger_values(f, c, 0.0))
	print("largest change per 1 %% step: %.4f rad" % worst)
	if worst > MAX_STEP:
		_fail("a finger jumps %.4f rad in a 1 %% step of an input" % worst)
	mod.free()


## What a state cannot set is not used.
func _test_ignored() -> void:
	var mod := GXDKControllerFingersModifier3D.new()
	var ref := GXDKControllerFingersModifier3D.new()
	var p := GXDKHandProfile.new()
	var touch := GXDKFingerPoses.new()
	touch.index_enabled = true
	touch.index_proximal_curl = deg_to_rad(CURL)
	p.state_poses["trigger_touch"] = touch
	var up := _profile()
	up.thumb_up_pose = null
	p.state_poses["thumb_up"] = up.state_poses["thumb_up"]
	mod.use_profile(p)
	ref.use_profile(GXDKHandProfile.new())
	for inputs: Array in [[0.0, 0.0, 1.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0, 1.0]]:
		var c := mod.compute_closures(inputs[0], inputs[1], inputs[2], inputs[3], inputs[4])
		if _differ(mod.get_finger_values(1, c, 0.0), ref.get_finger_values(1, c, 0.0)) > 1e-6:
			_fail("a state sets a finger it moves, or the thumb up's without a thumb up: %s"
				% [inputs])
	mod.free()
	ref.free()


## The finger's own input wins over the state that set it apart; held, the grab pose rules.
func _test_who_wins() -> void:
	var profile := _profile()
	var point := _point()
	profile.state_poses["grip_pressed"] = point
	var plain := GXDKHandProfile.new()
	plain.thumb_up_pose = profile.thumb_up_pose
	var mod := GXDKControllerFingersModifier3D.new()
	var ref := GXDKControllerFingersModifier3D.new()
	mod.use_profile(profile)
	ref.use_profile(plain)
	var straight := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	# [what, inputs [trigger, grip, index on, thumb on, away], finger, expected (empty: as
	# without states)].
	var cases: Array = [
		["thumb up, trigger touched", [0.0, 1.0, 1.0, 0.0, 1.0], 1, []],
		["thumb up, trigger pressed", [1.0, 1.0, 1.0, 0.0, 1.0], 1, []],
		["fist (grip and trigger)", [1.0, 1.0, 1.0, 0.0, 0.0], 1, []],
		["fist, its thumb on the controller", [1.0, 1.0, 1.0, 1.0, 0.0], 0, []],
		["grip pressed, trigger untouched", [0.0, 1.0, 0.0, 0.0, 0.0], 1, straight],
		["grip released", [0.0, 0.0, 0.0, 0.0, 0.0], 1, []],
		["grip released, its thumb", [0.0, 0.0, 0.0, 0.0, 0.0], 0, []],
		["grip pressed, thumb on the buttons", [0.0, 1.0, 0.0, 1.0, 0.0], 0, []],
	]
	for k: Array in cases:
		var i: Array = k[1]
		var c := mod.compute_closures(i[0], i[1], i[2], i[3], i[4])
		var got := mod.get_finger_values(k[2], c, 0.0)
		var want: PackedFloat32Array = ref.get_finger_values(k[2], c, 0.0) \
			if (k[3] as Array).is_empty() else PackedFloat32Array(k[3])
		var d := _differ(got.slice(0, 4), want.slice(0, 4))
		if d > 1e-5:
			_fail("%s: finger %d is %.5f rad off" % [k[0], k[2], d])
	# The thumb set apart in "Grip fully pressed".
	var c := mod.compute_closures(0.0, 1.0, 0.0, 0.0, 0.0)
	var thumb := mod.get_finger_values(0, c, 0.0)
	if absf(thumb[2] - point.thumb_proximal_curl) > 1e-5:
		_fail("grip pressed: the thumb set apart is not shown (%.4f)" % thumb[2])
	# Held: the grab pose, whatever the state.
	for i: Array in [[0.0, 1.0, 0.0, 0.0, 1.0], [0.0, 1.0, 0.0, 0.0, 0.0]]:
		c = mod.compute_closures(i[0], i[1], i[2], i[3], i[4])
		for f in 5:
			if _differ(mod.get_finger_values(f, c, 1.0), ref.get_finger_values(f, c, 1.0)) \
					> 1e-5:
				_fail("held: finger %d is not the grab pose's with %s" % [f, i])
	mod.free()
	ref.free()


## A profile without states saves nothing new; one with them keeps them.
func _test_save() -> void:
	var plain := GXDKHandProfile.new()
	plain.thumb_roll = Vector3(0.1, 0.0, 0.0)
	ResourceSaver.save(plain, PROFILE_PATH)
	if FileAccess.get_file_as_string(PROFILE_PATH).contains("state_poses"):
		_fail("a profile without states saves state_poses")
	ResourceSaver.save(_profile(), PROFILE_PATH)
	var loaded := ResourceLoader.load(PROFILE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKHandProfile
	if loaded == null or not loaded.has_state_finger("thumb_up", 1) \
			or loaded.has_state_finger("thumb_up", 2) \
			or not is_equal_approx(loaded.get_state_pose("thumb_up").index_proximal_curl,
				deg_to_rad(CURL)):
		_fail("the thumb up's index is not kept in the file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE_PATH))


## In game: with the thumb up the index curls; on the trigger it goes to it.
func _test_in_game() -> void:
	var sim := GXDKDesktopSimulator.new()
	add_child(sim)
	if not sim.is_active():
		_fail("the simulator does not activate without XR")
		return
	sim.view = GXDKDesktopSimulator.View.FREE
	sim.show_hud = false
	var profile := _profile()
	var player := Bench.make_player(1)
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	avatar.arms_hand_profile = profile
	add_child(player)
	var hand := player.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand
	sim.set_hand_global_transform(1, Transform3D(Basis(), Vector3(0.12, 1.05, -0.38)))
	sim.set_hand_global_transform(0, Transform3D(Basis(), Vector3(-0.6, 1.05, -0.38)))
	sim.analog_levels[RIGHT] = Vector2(0.0, 1.0)
	sim.set_hand_input(RIGHT, &"trigger_touch", true)
	await get_tree().create_timer(0.2).timeout
	sim.set_hand_input(RIGHT, &"trigger_touch", false)
	await get_tree().create_timer(1.0).timeout
	var skel := hand.get_hand_skeleton()
	var mod := hand.get_controller_fingers_modifier()
	var i := skel.find_bone("RightIndexIntermediate")
	var rest := skel.get_bone_rest(i).basis
	var want := rest.rotated(Vector3(1.0, 0.0, 0.0), deg_to_rad(CURL)).get_rotation_quaternion()
	# Before the thumb sensor's first signal there is no thumb up, nor its index.
	var gap := _quat_gap(skel.get_bone_pose_rotation(i), want)
	print("in game, before the thumb sensor: index middle %.4f from the thumb up's" % gap)
	if gap < 0.3:
		_fail("in game: the thumb up's index is used before the thumb sensor (%.4f)" % gap)
	sim.set_hand_input(RIGHT, &"thumb_proximity", true)
	await get_tree().create_timer(0.2).timeout
	sim.set_hand_input(RIGHT, &"thumb_proximity", false)
	await get_tree().create_timer(1.0).timeout
	gap = _quat_gap(skel.get_bone_pose_rotation(i), want)
	print("in game, thumb up: index middle %.4f from the one set (closures and inputs %s)"
		% [gap, mod.get("_closure")])
	if gap > 0.01:
		_fail("in game: the thumb up does not curl the index (%.4f)" % gap)
	sim.set_hand_input(RIGHT, &"trigger_touch", true)
	await get_tree().create_timer(1.0).timeout
	var controller := GXDKHandProfile.get_default_pose("controller").index_intermediate_curl
	want = rest.rotated(Vector3(1.0, 0.0, 0.0), controller).get_rotation_quaternion()
	gap = _quat_gap(skel.get_bone_pose_rotation(i), want)
	print("in game, index on the trigger: %.4f from the controller pose" % gap)
	if gap > 0.01:
		_fail("in game: the index does not go to the trigger from the thumb up (%.4f)" % gap)
	player.queue_free()
	sim.queue_free()
