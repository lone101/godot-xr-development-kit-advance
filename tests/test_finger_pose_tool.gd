#-------------------------------------------------------------------------------
# test_finger_pose_tool.gd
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

## Headless test of the finger pose tool's rig
## ([code]editor/finger_pose/gxdk_finger_pose_rig.gd[/code]) and of the hand profiles
## ([GXDKHandProfile]):[br]
## - the rig poses the GXDK hand and the sample mannequin's hands (an avatar), and closing moves
##   the fingertips towards the palm;[br]
## - the profile's thumb roll turns the avatar's thumb about its own axis by that angle (mirrored on
##   the left) without changing where it points, and the next phalanx carries the twist;[br]
## - the check passes the kit's poses on the GXDK hand and flags fingers into each other and into
##   the palm;[br]
## - the final poses (hand at rest, fist, index on the trigger, trigger pressed, fingers on the
##   grip, grip pressed, thumb at rest, thumb on the buttons, holding) close the fingers they
##   own as the game does, and a change shows only in the final poses that share it;[br]
## - the proposal for the mannequin passes the check in every pose;[br]
## - a profile saved and loaded keeps its poses and roll;[br]
## - in game ([GXDKDesktopSimulator], IK arms), the avatar's
##   [member GXDKPlayerAvatar.arms_hand_profile] reaches the hands' controller fingers and the
##   arms, the GXDK hand is posed exactly as the rig poses it for the same closures and the
##   avatar's fingertips land where the rig puts them;
##   with the GXDK hands, and without a profile, the kit's poses come back.[br]
## With a folder (and without [code]--headless[/code]) it saves pictures of the rig's hands.
## Usage: [code]res://tests/test_finger_pose_tool.tscn -- [folder][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const Rig := preload("res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_rig.gd")
const RIGHT := GXDKDesktopSimulator.RIGHT
## Allowed difference between the game and the rig: rotations (rad) and fingertips (m). On the
## mannequin the game's base phalanges point up to ~4 degrees away from the rig's (2.7 mm at the
## tips; the GXDK hand, the model and the contacts were ruled out): a known gap, kept small.
const ROTATION_TOLERANCE := 1e-3
const TIP_TOLERANCE := 0.004
## Allowed error of the roll (degrees).
const ROLL_TOLERANCE := 2.0
const ROLL := 30.0
const PROFILE_PATH := "user://gxdk_test_hand_profile.tres"

var _failures: Array[String] = []
var _folder := ""


func _ready() -> void:
	_folder = Bench.arg_str(0, "")
	Bench.add_environment(self)
	_test_gxdk_rig()
	await _test_avatar_rig()
	_test_check()
	_test_final_poses()
	_test_propose()
	_test_save()
	await _test_in_game()
	Bench.finish(get_tree(), "finger_pose_tool", _failures)


func _fail(what: String) -> void:
	_failures.append(what)
	print("  FAIL ", what)


## The GXDK hands: closing brings the index tip towards the palm on both sides.
func _test_gxdk_rig() -> void:
	var roots: Array[Node3D] = []
	var skels: Array[Skeleton3D] = []
	for s in 2:
		var root := (load(GXDKPlayerAvatar.GXDK_HAND_SCENES[s]) as PackedScene).instantiate()
		root.position = Vector3(-0.15 + 0.3 * s, 1.0, 0.0)
		add_child(root)
		roots.append(root)
		skels.append(Rig._find_skeleton(root))
	if Rig.detect(skels[0], 0) != Rig.GXDK or Rig.detect(skels[1], 1) != Rig.GXDK:
		_fail("the GXDK hands are not detected as GXDK hands")
	var rig = Rig.new()
	rig.setup_gxdk(skels[0], skels[1], GXDKHandProfile.new())
	if rig.get_sides() != ([0, 1] as Array[int]):
		_fail("the GXDK rig does not have both sides: %s" % [rig.get_sides()])
	for s in 2:
		var open := _tip_to_palm(rig, s, 1, 0.0)
		var closed := _tip_to_palm(rig, s, 1, 1.0)
		print("gxdk side %d: index tip to palm %.4f open, %.4f closed" % [s, open, closed])
		if closed > open - 0.02:
			_fail("GXDK side %d: closing does not bring the index tip to the palm" % s)
	rig.dispose()
	for r in roots:
		r.queue_free()


## The mannequin's hands: closing, and the thumb roll.
func _test_avatar_rig() -> void:
	var model := (load(Bench.ARMS_MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	var skel := Rig._find_skeleton(model)
	if Rig.detect(skel, 1) != Rig.AVATAR:
		_fail("the mannequin is not detected as an avatar")
		return
	var profile := GXDKHandProfile.new()
	var rig = Rig.new()
	if not rig.setup_avatar(skel, profile) or rig.get_sides() != ([0, 1] as Array[int]):
		_fail("the avatar rig does not have both sides")
		return
	for s in 2:
		var open := _tip_to_palm(rig, s, 1, 0.0)
		var closed := _tip_to_palm(rig, s, 1, 1.0)
		print("avatar side %d: index tip to palm %.4f open, %.4f closed" % [s, open, closed])
		if closed > open - 0.02:
			_fail("avatar side %d: closing does not bring the index tip to the palm" % s)
	# Roll: the thumb's metacarpal turns about its own axis, the left one the other way.
	for s in 2:
		var chain: PackedInt32Array = rig.arms.get_finger_chain(s, 0)
		var c: Array = Rig.pose_closures("controller")
		profile.thumb_roll = Vector3.ZERO
		var sk: Skeleton3D = rig.evaluate(s, c[0], c[1])
		var before := sk.get_bone_global_pose(chain[0])
		var dir := (sk.get_bone_global_pose(chain[1]).origin - before.origin).normalized()
		var tip_before := sk.get_bone_global_pose(chain[2]).origin
		var next_before := sk.get_bone_global_pose(chain[1]).basis.orthonormalized() \
			.get_rotation_quaternion()
		profile.thumb_roll = Vector3(deg_to_rad(ROLL), 0.0, 0.0)
		sk = rig.evaluate(s, c[0], c[1])
		var after := sk.get_bone_global_pose(chain[0])
		var dir_after := (sk.get_bone_global_pose(chain[1]).origin - after.origin).normalized()
		var q := (after.basis.orthonormalized() * before.basis.orthonormalized().inverse()) \
			.get_rotation_quaternion()
		var angle := rad_to_deg(q.get_angle()) * signf(q.get_axis().dot(dir))
		var expected := ROLL if s == 1 else -ROLL
		print("avatar side %d: thumb roll %.2f (expected %.1f), axis moved %.2f deg" % [s, angle,
			expected, rad_to_deg(dir.angle_to(dir_after))])
		if absf(angle - expected) > ROLL_TOLERANCE:
			_fail("side %d: the thumb roll turns it %.1f deg, not %.1f" % [s, angle, expected])
		if rad_to_deg(dir.angle_to(dir_after)) > 0.5:
			_fail("side %d: the thumb roll changes where the thumb points" % s)
		# The next phalanx is aimed again (it points where it did) but carries the twist.
		var next_turn := rad_to_deg(sk.get_bone_global_pose(chain[1]).basis.orthonormalized()
			.get_rotation_quaternion().angle_to(next_before))
		if tip_before.distance_to(sk.get_bone_global_pose(chain[2]).origin) > 0.001:
			_fail("side %d: the thumb roll moves the next joint" % s)
		if next_turn < ROLL * 0.5:
			_fail("side %d: the next phalanx does not carry the roll (%.1f deg)" % [s, next_turn])
	profile.thumb_roll = Vector3.ZERO
	await _photo(rig, "avatar")
	rig.dispose()
	model.queue_free()


## The kit's closed and grab poses pass; fingers pushed into each other or into the palm do not.
func _test_check() -> void:
	var model := (load(Bench.ARMS_MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	var hands: Array[Node] = []
	var gxdk: Array[Skeleton3D] = []
	for s in 2:
		var root := (load(GXDKPlayerAvatar.GXDK_HAND_SCENES[s]) as PackedScene).instantiate()
		add_child(root)
		hands.append(root)
		gxdk.append(Rig._find_skeleton(root))
	var profile := GXDKHandProfile.new()
	var rigs := [Rig.new(), Rig.new()]
	rigs[0].setup_gxdk(gxdk[0], gxdk[1], profile)
	rigs[1].setup_avatar(Rig._find_skeleton(model), profile)
	var names := ["gxdk", "avatar"]
	for i in 2:
		for pose_name: String in ["relaxed", "controller", "closed", "grab"]:
			var problems: Array[Dictionary] = rigs[i].check_pose(pose_name)
			print("%s %s: %s" % [names[i], pose_name, ", ".join(problems.map(Rig.describe))])
			# The kit's poses are made for the GXDK hand: on the mannequin the proposal fits them.
			if i == 0 and not problems.is_empty():
				_fail("%s: the kit's %s pose is flagged: %s" % [names[i], pose_name,
					Rig.describe(problems[0])])
	# Index and middle spread into each other; the ring curled hard into the palm.
	var bad := GXDKHandProfile.get_default_pose("closed").duplicate() as GXDKFingerPoses
	bad.index_spread = deg_to_rad(20.0)
	bad.middle_spread = deg_to_rad(-20.0)
	bad.index_proximal_curl = deg_to_rad(10.0)
	bad.middle_proximal_curl = deg_to_rad(10.0)
	bad.ring_proximal_curl = deg_to_rad(90.0)
	bad.ring_intermediate_curl = deg_to_rad(90.0)
	bad.ring_distal_curl = deg_to_rad(90.0)
	profile.closed_pose = bad
	for i in 2:
		var problems: Array[Dictionary] = rigs[i].check_pose("closed")
		print("%s bad closed: %s" % [names[i], ", ".join(problems.map(Rig.describe))])
		var fingers := false
		var palm := false
		for p in problems:
			fingers = fingers or (p["what"] == "fingers" and 1 in p["fingers"] and 2 in p["fingers"])
			palm = palm or p["what"] == "palm"
		if not fingers:
			_fail("%s: index and middle into each other are not flagged" % names[i])
		if not palm:
			_fail("%s: a finger curled into the palm is not flagged" % names[i])
	for r in rigs:
		r.dispose()
	for h in hands:
		h.queue_free()
	model.queue_free()


## Each final pose closes its fingers as the game does in its controller state; a change in a
## draft shows in the final poses that share that pose and finger, and only in those.
func _test_final_poses() -> void:
	var root := (load(GXDKPlayerAvatar.GXDK_HAND_SCENES[1]) as PackedScene).instantiate()
	add_child(root)
	var rig = Rig.new()
	var draft: GXDKHandProfile = Rig.draft_of(null)
	rig.setup_gxdk(null, Rig._find_skeleton(root), draft)
	# Expected closure of thumb, index and middle in each final pose (held for holding).
	var expected := {
		"rest": [0.0, 0.0, 0.0], "fist": [1.0, 1.0, 1.0], "trigger_touch": [0.0, 0.5, 0.0],
		"trigger_pressed": [0.0, 1.0, 0.0], "grip_touch": [0.125, 0.0, 0.5],
		"grip_pressed": [0.25, 0.0, 1.0], "thumb_rest": [0.0, 0.0, 0.0],
		"thumb_buttons": [0.5, 0.0, 0.0], "holding": [0.0, 0.0, 0.0],
	}
	for fp: Dictionary in Rig.FINAL_POSES:
		var c: Array = rig.final_closures(fp)
		var e: Array = expected[fp["name"]]
		var got := [c[0]["thumb"], c[0]["index"], c[0]["middle"]]
		for i in 3:
			if absf(got[i] - e[i]) > 1e-4:
				_fail("final pose %s: closures %s, expected %s" % [fp["name"], got, e])
				break
		if (c[1] > 0.5) != (fp["name"] == "holding"):
			_fail("final pose %s: grab weight %.2f" % [fp["name"], c[1]])
		# Each finger it owns is at the closure of its pose.
		var pose_closure: float = Rig.pose_closures(fp["pose"])[0]["index"]
		for f: int in fp["fingers"]:
			if fp["pose"] != "grab" and absf(c[0][Rig.FINGERS[f]] - pose_closure) > 1e-4:
				_fail("final pose %s: the %s is not at its pose" % [fp["name"], Rig.FINGERS[f]])
		if Rig.final_differs(fp, draft, GXDKHandProfile.new()):
			_fail("final pose %s: a fresh draft differs from the kit's" % fp["name"])
	draft.controller_pose.index_distal_curl += 0.2
	var changed: Array[String] = []
	for fp: Dictionary in Rig.FINAL_POSES:
		if Rig.final_differs(fp, draft, GXDKHandProfile.new()):
			changed.append(fp["name"])
	if changed != (["trigger_touch"] as Array[String]):
		_fail("changing the controller index changes the final poses %s" % [changed])
	rig.dispose()
	root.queue_free()


## The proposal for the GXDK hand keeps the kit's poses; for the mannequin it passes the check.
func _test_propose() -> void:
	var root := (load(GXDKPlayerAvatar.GXDK_HAND_SCENES[1]) as PackedScene).instantiate()
	add_child(root)
	var rig = Rig.new()
	var draft: GXDKHandProfile = Rig.draft_of(null)
	rig.setup_gxdk(null, Rig._find_skeleton(root), draft)
	var notes: Array[String] = rig.propose()
	print("proposal gxdk: %s" % [notes])
	for fp: Dictionary in Rig.FINAL_POSES:
		if Rig.final_differs(fp, draft, GXDKHandProfile.new()):
			_fail("the proposal for the GXDK hand changes %s" % fp["name"])
	rig.dispose()
	root.queue_free()
	var model := (load(Bench.ARMS_MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	var avatar_rig = Rig.new()
	var avatar_draft: GXDKHandProfile = Rig.draft_of(null)
	avatar_rig.setup_avatar(Rig._find_skeleton(model), avatar_draft)
	var t0 := Time.get_ticks_msec()
	notes = avatar_rig.propose()
	print("proposal avatar (%d ms): %s, thumb roll %s" % [Time.get_ticks_msec() - t0, notes,
		avatar_draft.thumb_roll * 180.0 / PI])
	for pose_name: String in GXDKHandProfile.POSE_NAMES:
		var problems: Array[Dictionary] = avatar_rig.check_pose(pose_name)
		if not problems.is_empty():
			_fail("the proposal's %s pose is flagged: %s" % [pose_name,
				Rig.describe(problems[0])])
	avatar_rig.dispose()
	model.queue_free()


## A profile with its own poses and roll is saved and loaded the same.
func _test_save() -> void:
	var profile := GXDKHandProfile.new()
	var closed := GXDKHandProfile.get_default_pose("closed").duplicate() as GXDKFingerPoses
	closed.thumb_distal_curl = deg_to_rad(33.0)
	profile.closed_pose = closed
	profile.thumb_roll = Vector3(0.1, 0.2, 0.3)
	if ResourceSaver.save(profile, PROFILE_PATH) != OK:
		_fail("the profile is not saved")
		return
	var loaded := ResourceLoader.load(PROFILE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKHandProfile
	if loaded == null or loaded.closed_pose == null \
			or not is_equal_approx(loaded.closed_pose.thumb_distal_curl, deg_to_rad(33.0)) \
			or not loaded.thumb_roll.is_equal_approx(Vector3(0.1, 0.2, 0.3)) \
			or loaded.relaxed_pose != null:
		_fail("the loaded profile is not the saved one")
	elif loaded.get_pose_or_default("relaxed") != GXDKHandProfile.get_default_pose("relaxed"):
		_fail("a profile without a pose does not give the kit's")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE_PATH))


## In game: the profile reaches the hands and the arms, and the rig matches what the game does.
func _test_in_game() -> void:
	var sim := GXDKDesktopSimulator.new()
	add_child(sim)
	if not sim.is_active():
		_fail("the simulator does not activate without XR")
		return
	sim.view = GXDKDesktopSimulator.View.FREE
	sim.show_hud = false
	var profile := GXDKHandProfile.new()
	var closed := GXDKHandProfile.get_default_pose("closed").duplicate() as GXDKFingerPoses
	closed.index_distal_curl = deg_to_rad(20.0)
	profile.closed_pose = closed
	profile.thumb_roll = Vector3(deg_to_rad(20.0), 0.0, 0.0)
	var player := Bench.make_player(1)
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	avatar.arms_hand_profile = profile
	add_child(player)
	var hand := player.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand
	sim.set_hand_global_transform(1, Transform3D(Basis.from_euler(Vector3(-0.4, 0.0, 0.0)),
		Vector3(0.12, 1.05, -0.38)))
	sim.set_hand_global_transform(0, Transform3D(Basis(), Vector3(-0.6, 1.05, -0.38)))
	sim.analog_levels[RIGHT] = Vector2(1.0, 1.0)
	sim.set_hand_input(RIGHT, &"trigger_touch", true)
	sim.set_hand_input(RIGHT, &"thumb_touch", true)
	await get_tree().create_timer(0.8).timeout
	var mod := hand.get_controller_fingers_modifier()
	var arms := avatar.get_skeleton().get_node_or_null("GXDKArmsModifier3D") as GXDKArmsModifier3D
	if mod == null or arms == null:
		_fail("in game: no controller fingers or arms modifier")
		player.queue_free()
		return
	if mod.closed_pose != closed or mod.relaxed_pose != GXDKHandProfile.get_default_pose("relaxed"):
		_fail("in game: the hand does not take the model's profile")
	if arms.hand_profile != profile:
		_fail("in game: the arms do not take the model's profile")
	# Without lengthening the forearm (it skews the hand a little), like the rig's fresh model.
	arms.arm_stretch = 1.0
	arms.guided_stretch = Vector2.ONE
	await get_tree().create_timer(0.3).timeout
	var closures := {}
	for f: String in Rig.FINGERS:
		closures[f] = mod.get_finger_closure(f)
	var held := mod.get_held_weight()
	# What the game did, read inside the modifiers' pass.
	var ghost := hand.get_hand_skeleton()
	var skel := avatar.get_skeleton()
	var game := {}
	var read := func() -> void:
		if game.has("ghost"):
			return
		var g := {}
		for i in ghost.get_bone_count():
			g[i] = ghost.get_bone_pose_rotation(i)
		game["ghost"] = g
	var read_avatar := func() -> void:
		if game.has("avatar"):
			return
		game["avatar"] = _hand_tips(arms, skel, 1)
	ghost.skeleton_updated.connect(read)
	skel.skeleton_updated.connect(read_avatar)
	await get_tree().process_frame
	await get_tree().process_frame
	ghost.skeleton_updated.disconnect(read)
	skel.skeleton_updated.disconnect(read_avatar)
	print("in game closures %s held %.2f" % [closures, held])
	# The rig on copies of the GXDK hand and of the model, with the same closures.
	var copy := Rig._copy_skeleton(ghost)
	var gxdk_rig = Rig.new()
	gxdk_rig.setup_gxdk(null, copy, profile)
	gxdk_rig.evaluate(1, closures, held, copy)
	var worst := 0.0
	for i: int in game.get("ghost", {}):
		var q: Quaternion = game["ghost"][i]
		worst = maxf(worst, q.angle_to(copy.get_bone_pose_rotation(i)))
	print("in game: GXDK hand, largest rotation difference %.6f rad" % worst)
	if not game.has("ghost") or worst > ROTATION_TOLERANCE:
		_fail("in game: the rig does not pose the GXDK hand as the game (%.4f rad)" % worst)
	gxdk_rig.dispose()
	copy.free()
	# A copy of the game's model as it is before the modifiers (its own finger pose).
	var model := Rig._copy_skeleton(skel)
	add_child(model)
	var avatar_rig = Rig.new()
	avatar_rig.setup_avatar(model, profile)
	var rig_tips := _hand_tips(avatar_rig.arms, avatar_rig.evaluate(1, closures, held), 1)
	var tip_error := 0.0
	var errors := []
	for f in rig_tips.size():
		errors.append(snappedf((rig_tips[f] as Vector3).distance_to(game["avatar"][f]), 0.0001))
		tip_error = maxf(tip_error, errors[-1])
	print("in game: avatar, largest fingertip difference %.4f m %s, contact closure %s" % [
		tip_error, errors, arms.get("_finger_closure")])
	if not game.has("avatar") or tip_error > TIP_TOLERANCE:
		_fail("in game: the avatar's fingertips are %.4f m from the rig's" % tip_error)
	avatar_rig.dispose()
	model.queue_free()
	# Back to the GXDK hands: the kit's poses.
	avatar.mode = GXDKPlayerAvatar.Mode.GXDK_HANDS
	await get_tree().process_frame
	await get_tree().process_frame
	if mod.closed_pose != GXDKHandProfile.get_default_pose("closed"):
		_fail("with the GXDK hands the model's profile stays")
	player.queue_free()
	await get_tree().process_frame
	# Without any profile: the kit's poses, as before.
	var plain := Bench.make_player(1)
	add_child(plain)
	await get_tree().create_timer(0.3).timeout
	var plain_mod := (plain.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand) \
		.get_controller_fingers_modifier()
	var arms_plain := (plain.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar) \
		.get_skeleton().get_node_or_null("GXDKArmsModifier3D") as GXDKArmsModifier3D
	for pose_name: String in GXDKHandProfile.POSE_NAMES:
		if plain_mod.get(pose_name + "_pose") != GXDKHandProfile.get_default_pose(pose_name):
			_fail("without a profile the %s pose is not the kit's" % pose_name)
	if arms_plain.hand_profile != null:
		_fail("without a profile the arms have one")
	plain.queue_free()
	sim.queue_free()


## Distance from the tip of [param finger] to the palm's centre after posing the fingers at
## [param closure].
func _tip_to_palm(rig, side: int, finger: int, closure: float) -> float:
	var sk: Skeleton3D = rig.evaluate(side, Rig.uniform(closure))
	var sh: Dictionary = rig.shapes(side, sk)
	var tip := Vector3.INF
	for ph: Array in sh["phalanges"]:
		if ph[3] == finger:
			tip = ph[1]
	return tip.distance_to((sh["palm"] as Transform3D).origin)


## Fingertips of side [param side] in the hand bone's space (per finger chain).
func _hand_tips(arms: GXDKArmsModifier3D, skel: Skeleton3D, side: int) -> Array:
	var sh := arms.get_hand_shapes(skel, side)
	var hand_bone := skel.get_bone_global_pose(GXDKBoneProfile.detect(skel)["hand_r" if side == 1
		else "hand_l"])
	# With its scale: in game the forearm may be lengthened, and the hand with it.
	var to_hand := hand_bone.affine_inverse()
	var tips := []
	var last := {}
	for ph: Array in sh["phalanges"]:
		last[ph[3]] = ph[1]
	for f: int in last:
		tips.append(to_hand * (last[f] as Vector3))
	return tips


## A picture of the rig's right hand (with a folder and a window).
func _photo(rig, file_name: String) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var skel: Skeleton3D = rig.get_skeleton(1)
	var c: Array = Rig.pose_closures("closed")
	rig.evaluate(1, c[0], c[1], skel)
	var shapes: Dictionary = rig.shapes(1, skel)
	var palm: Vector3 = skel.global_transform * (shapes["palm"] as Transform3D).origin
	var cam := Bench.desktop_camera(self)
	Bench.look_from(cam, palm + Vector3(0.0, 0.1, 0.3), palm)
	await Bench.capture(get_tree(), _folder, file_name)
	cam.queue_free()
