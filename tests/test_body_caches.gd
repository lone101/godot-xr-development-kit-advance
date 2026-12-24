#-------------------------------------------------------------------------------
# test_body_caches.gd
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

## Headless test of the body's per-frame caches (fork issue #85): the arms, the full body, the
## finger copy and the controller fingers keep rest data, bone indices and pose tables instead of
## computing them every frame, and that must not change a single bit of what they produce.[br]
## A player with the sample mannequin (full body, then IK arms) runs a recorded motion: hands
## moving with trigger, grip, touches and the thumb up, a hand pressed on a box (finger contact),
## gestures, a covered hand and a sleeve, a forearm guide, the hand profile (roll and copy from
## rest) on and off, walking, turning, crouching, seated and hand tracking. Every frame, right
## after the avatar's modifiers, a copy of the code as it was before the issue
## ([code]tests/body_caches/[/code]) poses a second instance of the model from the same hands and
## camera; every bone's pose, the fingertips, forearm, hand and elbow frames and the hand's shapes
## ([method GXDKArmsModifier3D.get_hand_shapes]) must be exactly equal (==). Two GXDK hand
## skeletons per side, one with [GXDKControllerFingersModifier3D] and one with its legacy copy,
## follow the same hands and must match too, also after a pose is edited and emits
## [signal Resource.changed]; so must [method GXDKControllerFingersModifier3D.pose_fingers],
## [method GXDKControllerFingersModifier3D.compute_closures] and
## [method GXDKAvatarCollisionHand.get_live_palm_frame].[br]
## The avatar's collision shapes are the one output that changes by design: the hand only moves a
## shape further than [constant GXDKAvatarCollisionHand.SHAPE_MOVE_THRESHOLD] or turns it more
## than [constant GXDKAvatarCollisionHand.SHAPE_TURN_THRESHOLD] from where it last put it. Every
## frame each shape must be within those of where the legacy code puts it, and the test prints
## how many transforms the hand wrote. [GXDKPlayerAvatar]'s cached player frame and eye height
## must equal walking the tree, also after the movement handler is moved among its siblings and
## the avatar is moved under another node.[br]
## It also times, current against legacy (lines [code]timing ...[/code], which do not fail the
## test): each modifier during the motion, on two more instances of the model posed outside the
## avatar (current and legacy code, without passing shapes to the hands, in alternating order so
## neither runs with warmer caches); [method GXDKAvatarCollisionHand.set_avatar_shapes] replaying
## the shapes the arms gave the right hand; and the whole frame while those shapes are replayed one
## per frame (the legacy hand writes every transform, which makes the physics engine rebuild the
## hand's shape).[br]
## Usage: [code]res://tests/test_body_caches.tscn[/code]; with [code]-- <file>[/code] it also
## writes an MD5 of every frame's current snapshot to that file, to compare two versions of the
## kit on one machine.

const Bench := preload("res://tests/gxdk_test_bench.gd")
const LegacyArms := preload("res://tests/body_caches/legacy_arms_modifier3d.gd")
const LegacyFullBody := preload("res://tests/body_caches/legacy_full_body_modifier3d.gd")
const LegacyControllerFingers := \
	preload("res://tests/body_caches/legacy_controller_fingers_modifier3d.gd")
const LegacyHand := preload("res://tests/body_caches/legacy_avatar_hand.gd")
const HAND_SCENES: Array[String] = [
	"res://addons/gxdk_advance/hands/gltf/LeftHandHumanoid.gltf",
	"res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf",
]
const POSES := "res://addons/gxdk_advance/body/poses/"
const FINGER_NAMES: Array[String] = ["thumb", "index", "middle", "ring", "little", "thumb_up"]
const IK_ARMS := 1
const FULL_BODY := 2
const EYES := 1.6
## Most failures reported (the first difference of each case).
const MAX_FAILURES := 12
## Passes over the replayed shapes when timing set_avatar_shapes() (the best one counts).
const REPLAY_PASSES := 5

var _failures: Array[String] = []
var _profile: GXDKHandProfile
var _trackers: Array[XRControllerTracker] = []
var _hand_trackers: Array[XRHandTracker] = []
var _player: Node3D
var _avatar: GXDKPlayerAvatar
var _origin: XROrigin3D
var _xr_camera: XRCamera3D
var _hands: Array[GXDKAvatarCollisionHand] = []
var _skel: Skeleton3D
var _arms: GXDKArmsModifier3D
var _body: GXDKFullBodyModifier3D
# More instances of the model, posed by hand right after the avatar's: the legacy modifiers (the
# comparison), and for the timing the current and the legacy ones without avatar shapes (the
# current twin is also compared with the avatar, a check of the harness).
var _legacy: Copy
var _twin: Copy
var _legacy_timed: Copy
# Per side: [current skeleton, current modifier, legacy skeleton, legacy modifier].
var _finger_pairs: Array = []
# Skeleton -> [process frame, snapshot] of its last update.
var _finger_snaps := {}
var _comparing := false
var _mode_name := ""
var _case := ""
var _failed_cases := {}
var _frames := 0
var _finger_frames := 0
# Avatar shapes: the largest distance and angle from where the legacy code puts them, transforms
# written by the hand and shape-frames seen.
var _shape_gap := Vector2()
var _shape_writes := 0
var _shape_count := 0
var _last_shapes := {}
var _contact_us := [0, 0, 0]       # current, legacy, samples
# Camera and controllers: position, yaw (degrees) and each hand's offset and palm direction.
var _cam_pos := Vector3(0, EYES, 0)
var _yaw := 0.0
var _offsets: Array[Vector3] = [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
var _palm_dirs: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT]
var _hand_rest: Array = [[], []]
var _hand_parents: Array = [PackedInt32Array(), PackedInt32Array()]
var _edited_pose: GXDKFingerPoses
var _dump_path := ""
var _dump := PackedStringArray()
# Timing: microseconds per frame of each script (name -> Array of int), the probe at the start
# of the avatar's modifiers and when the full body ended, and the right hand's shapes per frame.
var _costs := {}
var _replay: Array = []


## Marks when its skeleton starts running its modifiers (it goes first).
class Probe:
	extends SkeletonModifier3D
	var start := 0

	func _process_modification() -> void:
		start = Time.get_ticks_usec()


## An instance of the avatar's model whose modifiers (inactive) are run by hand.
class Copy:
	var model: Node3D
	var skel: Skeleton3D
	var arms: SkeletonModifier3D
	var body: SkeletonModifier3D
	var unmodified: Array = []   # per bone: [position, rotation, scale] before the modifiers

	## Poses the skeleton from its unmodified pose like [param avatar]'s modifiers did this frame.
	## Returns the microseconds of the full body and of the arms.
	func run(avatar: GXDKPlayerAvatar, avatar_body: GXDKFullBodyModifier3D,
			avatar_arms: GXDKArmsModifier3D, delta: float) -> Vector2i:
		# Both models hang from the avatar: the local transform gives both the same global one.
		model.transform = avatar.get_model().transform
		for i in unmodified.size():
			skel.set_bone_pose_position(i, unmodified[i][0])
			skel.set_bone_pose_rotation(i, unmodified[i][1])
			skel.set_bone_pose_scale(i, unmodified[i][2])
		var t0 := Time.get_ticks_usec()
		if body:
			body.set("seated", avatar_body.seated)
			body.call("_process_modification_with_delta", delta)
		var t1 := Time.get_ticks_usec()
		arms.set("hand_profile", avatar_arms.hand_profile)
		arms.call("_process_modification")
		return Vector2i(t1 - t0, Time.get_ticks_usec() - t1)


func _ready() -> void:
	_dump_path = Bench.arg_str(0, "")
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(30, 0.2, 30))
	# A box under the right hand's way, for the finger contact.
	Bench.add_box(self, Vector3(0.3, 0.95, -0.5), Vector3(0.25, 0.1, 0.25))
	for side in 2:
		var t := Bench.new_controller_tracker(side)
		for a in ["trigger", "grip", "trigger_curl"]:
			t.set_input(a, 0.0)
		for a in ["trigger_touch", "trigger_proximity", "thumb_touch", "thumb_proximity"]:
			t.set_input(a, false)
		XRServer.add_tracker(t)
		_trackers.append(t)
		_read_hand_rest(side)
	_profile = GXDKHandProfile.new()
	_profile.thumb_rest_relative = 0.6
	_profile.fingers_rest_relative = 0.3
	_profile.thumb_roll = Vector3(0.1, -0.05, 0.0)
	_profile.index_roll = Vector3(0.05, 0.08, -0.04)
	_profile.thumb_up_pose = load(POSES + "gxdk_fingers_thumb_up.tres")
	_test_pose_fingers()

	for mode in [FULL_BODY, IK_ARMS]:
		await _run_mode(mode)

	Bench.remove_trackers(_trackers)
	Bench.remove_trackers(_hand_trackers)
	if not _dump_path.is_empty():
		var f := FileAccess.open(_dump_path, FileAccess.WRITE)
		f.store_string("\n".join(_dump) + "\n")
		f.close()
		print("snapshots written to %s" % ProjectSettings.globalize_path(_dump_path))
	Bench.finish(get_tree(), "body_caches", _failures)


func _run_mode(mode: int) -> void:
	_mode_name = "full body" if mode == FULL_BODY else "IK arms"
	_player = Bench.make_player(mode)
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar")
	if mode == FULL_BODY:
		_avatar.body_hand_profile = _profile
	else:
		_avatar.arms_hand_profile = _profile
		_avatar.arms_scale = 1.15
	_origin = _player.get_node("XROrigin3D")
	_xr_camera = _player.get_node("XROrigin3D/XRCamera3D")
	_hands = [_player.get_node("XROrigin3D/LeftCollisionHand"),
		_player.get_node("XROrigin3D/RightCollisionHand")]
	_cam_pos = Vector3(0, EYES, 0)
	_yaw = 0.0
	_offsets = [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
	_palm_dirs = [Vector3.RIGHT, Vector3.LEFT]
	_skel = null
	_frames = 0
	_finger_frames = 0
	_shape_gap = Vector2()
	_shape_writes = 0
	_shape_count = 0
	_last_shapes.clear()
	_contact_us = [0, 0, 0]
	_costs.clear()
	_replay.clear()
	# The legacy copies start with the current modifiers, before their first frame.
	_avatar.mode_changed.connect(_on_avatar_built.bind(mode), CONNECT_ONE_SHOT)
	add_child(_player)
	await _phase("settling", 1.0, Callable())
	if _skel == null:
		_failures.append("%s: the avatar was not built" % _mode_name)
		_player.queue_free()
		await Bench.process_frames(get_tree(), 3)
		return

	await _phase("idle", 0.5, Callable())
	await _phase("controllers moving", 2.0, _drive_moving)
	await _phase("thumb up", 1.0, _drive_thumb_up)
	await _phase("hand on the box", 1.5, _drive_box)
	_set_inputs(0.0, 0.0)
	_offsets = [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
	for arms: SkeletonModifier3D in [_arms, _legacy.arms, _twin.arms, _legacy_timed.arms]:
		arms.call("gesture", 0, &"recoil", 0.7)
		arms.call("gesture", 1, &"press")
	await _phase("gestures", 1.0, Callable())
	_hands[0].hand_covered = true
	_hands[0].forearm_thickness = 0.6
	_hands[1].forearm_guide = _forearm_guide
	await _phase("covered hand, sleeve and forearm guide", 1.0, _drive_moving)
	_hands[0].hand_covered = false
	_hands[0].forearm_thickness = 1.0
	_hands[1].forearm_guide = Callable()
	_set_profile(null)
	await _phase("no hand profile", 1.0, _drive_moving)
	_set_profile(_profile)
	await _phase("pose edited", 1.0, _drive_pose_edit)
	if mode == FULL_BODY:
		await _phase("walking and turning", 3.0, _drive_walk)
		await _phase("crouching", 1.5, _drive_crouch)
		_avatar.posture = GXDKPlayerAvatar.Posture.SEATED
		await _phase("seated", 2.0, _drive_seated)
		_avatar.posture = GXDKPlayerAvatar.Posture.STANDING
		_cam_pos = Vector3(_cam_pos.x, EYES, _cam_pos.z)
		await _phase("standing again", 1.0, Callable())
	_add_hand_trackers()
	await _phase("hand tracking", 1.5, _drive_hand_tracking)
	Bench.remove_trackers(_hand_trackers)
	await _phase("controllers again", 0.5, Callable())
	_comparing = false
	_skel.skeleton_updated.disconnect(_compare_avatar)
	if _avatar.get_skeleton() != _skel:
		_failures.append("%s: the avatar was built again during the test" % _mode_name)

	print("%s: %d frames of the avatar and %d of the controller fingers compared" % [
		_mode_name, _frames, _finger_frames])
	if _shape_count > 0:
		print("%s: avatar shapes up to %.2f mm and %.3f deg from the legacy ones; %.1f of %.1f "
			% [_mode_name, _shape_gap.x * 1000.0, rad_to_deg(_shape_gap.y),
			float(_shape_writes) / _frames, float(_shape_count) / _frames]
			+ "transforms written per frame")
	if _contact_us[2] > 0:
		print("%s: contact_cost_us mean %.1f current, %.1f legacy" % [_mode_name,
			float(_contact_us[0]) / _contact_us[2], float(_contact_us[1]) / _contact_us[2]])
	_print_costs()
	await _time_shapes()
	if mode == FULL_BODY:
		_test_player_frame()
	for pair: Array in _finger_pairs:
		(pair[0] as Node).get_parent().queue_free()
		(pair[2] as Node).get_parent().queue_free()
	_finger_pairs.clear()
	_finger_snaps.clear()
	_player.queue_free()
	await Bench.process_frames(get_tree(), 3)


func _on_avatar_built(_active: int, mode: int) -> void:
	_skel = _avatar.get_skeleton()
	_arms = _avatar.get("_arms_mod")
	_body = _avatar.get("_body_mod")
	if _skel == null or _arms == null or (mode == FULL_BODY) != (_body != null):
		_skel = null
		return
	_legacy = _build_copy(mode, LegacyArms, LegacyFullBody, true)
	_twin = _build_copy(mode, GXDKArmsModifier3D, GXDKFullBodyModifier3D, false)
	_legacy_timed = _build_copy(mode, LegacyArms, LegacyFullBody, false)
	_build_finger_pairs()
	_skel.skeleton_updated.connect(_compare_avatar)
	_comparing = true


# Another instance of the avatar's model with inactive modifiers of [param arms_script] and
# [param body_script], configured as GXDKPlayerAvatar._rebuild() configures the avatar's, with
# or without the avatar's shapes for the hands ([param shapes]).
func _build_copy(mode: int, arms_script: Script, body_script: Script, shapes: bool) -> Copy:
	var c := Copy.new()
	var scene: PackedScene = _avatar.body_scene if mode == FULL_BODY else _avatar.arms_scene
	c.model = scene.instantiate() as Node3D
	_avatar.add_child(c.model)
	for g in c.model.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visible = false
	c.skel = GXDKAvatarMeasure.find_skeleton(c.model)
	for i in c.skel.get_bone_count():
		c.unmodified.append([c.skel.get_bone_pose_position(i), c.skel.get_bone_pose_rotation(i),
			c.skel.get_bone_pose_scale(i)])
		if c.skel.get_bone_rest(i) != _skel.get_bone_rest(i):
			_failures.append("%s: the models' rests differ at bone %d" % [_mode_name, i])
	var bones: Dictionary = _avatar.get_bones()
	# As GXDKPlayerAvatar._rebuild().
	var rel := GXDKAvatarMeasure.relative(c.model, c.skel)
	var meter := 1.0 / maxf(rel.basis.get_scale().x, 1e-6)
	var forward := Vector3.BACK
	if bones.has("foot_l") and bones.has("toes_l"):
		var f: Vector3 = rel * c.skel.get_bone_global_rest(bones["toes_l"]).origin \
			- rel * c.skel.get_bone_global_rest(bones["foot_l"]).origin
		f.y = 0.0
		if f.length_squared() > 1e-6:
			forward = f
	forward.y = 0.0
	forward = forward.normalized()
	var to_skeleton := rel.basis.inverse()
	var forward_s := (to_skeleton * forward).normalized()
	var up_s := (to_skeleton * Vector3.UP).normalized()
	if mode == FULL_BODY:
		c.body = body_script.new()
		c.body.active = false
		c.body.set("floor_mask", _body.floor_mask)
		c.body.set("camera", _body.camera)
		c.body.set("seated", _body.seated)
		c.body.set("exclude", _body.exclude.duplicate())
		c.body.call("configure", c.skel, bones, forward_s, up_s, meter)
		c.skel.add_child(c.body)
	var references: Array[Transform3D] = [_hands[0].get_palm_frame(), _hands[1].get_palm_frame()]
	c.arms = arms_script.new()
	c.arms.active = false
	c.arms.set("avatar_shapes", shapes)
	c.arms.set("hands", _arms.hands)
	c.arms.set("lengthen", _arms.lengthen)
	var arms_meter := meter / _avatar.get_hands_scale() if mode == IK_ARMS else meter
	c.arms.call("configure", c.skel, bones, references, forward_s, up_s, arms_meter)
	c.skel.add_child(c.arms)
	return c


# Per side, a GXDK hand skeleton with the current controller fingers and one with the legacy
# copy, both on the avatar's hand.
func _build_finger_pairs() -> void:
	_finger_pairs.clear()
	for side in 2:
		var pair := []
		# The left side's current skeleton updates first, the right side's legacy one: the
		# timing adds both sides, so neither code is always second (warm caches).
		var order := [false, true] if side == 0 else [true, false]
		for legacy: bool in order:
			var root := (load(HAND_SCENES[side]) as PackedScene).instantiate() as Node3D
			add_child(root)
			for g in root.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).visible = false
			var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
			var mod: SkeletonModifier3D = LegacyControllerFingers.new() if legacy \
				else GXDKControllerFingersModifier3D.new()
			mod.set("hand", _hands[side])
			mod.call("use_profile", _profile)
			var probe := Probe.new()
			skel.add_child(probe)
			skel.add_child(mod)
			mod.modification_processed.connect(func() -> void:
				if _comparing:
					_cost("controller fingers modifier, %s" % ("legacy" if legacy else "current"),
						Time.get_ticks_usec() - probe.start))
			skel.skeleton_updated.connect(_snapshot_fingers.bind(skel, mod))
			pair.append_array([skel, mod])
		if side == 1:
			pair = [pair[2], pair[3], pair[0], pair[1]]
		_finger_pairs.append(pair)


func _set_profile(profile: GXDKHandProfile) -> void:
	_avatar.set("body_hand_profile" if _body else "arms_hand_profile", profile)
	for pair: Array in _finger_pairs:
		pair[1].call("use_profile", profile)
		pair[3].call("use_profile", profile)


#region Motion
func _phase(label: String, seconds: float, drive: Callable) -> void:
	_case = label
	var n := Bench.seconds_to_frames(seconds)
	for i in n:
		if drive.is_valid():
			drive.call(float(i) / n)
		_place_rig()
		await get_tree().physics_frame


func _place_rig() -> void:
	var yaw_b := Basis(Vector3.UP, deg_to_rad(_yaw))
	_xr_camera.global_transform = Transform3D(yaw_b * Basis(Vector3.RIGHT, deg_to_rad(-10.0)),
		_cam_pos)
	for side in 2:
		var grip := yaw_b * Bench.palm_toward(_palm_dirs[side], Vector3.FORWARD, side)
		var pose := Transform3D(grip, _cam_pos + yaw_b * _offsets[side])
		Bench.set_grip_pose(_trackers[side], _origin, pose)
		if _hand_trackers.size() == 2:
			_apply_joints(side, _origin.global_transform.affine_inverse() * pose)


func _set_inputs(trigger: float, grip: float) -> void:
	for t in _trackers:
		t.set_input("trigger", trigger)
		t.set_input("grip", grip)


func _drive_moving(t: float) -> void:
	var a := TAU * t
	_offsets = [Vector3(-0.22 - 0.1 * sin(a), -0.4 + 0.25 * sin(2.0 * a), -0.35 - 0.15 * cos(a)),
		Vector3(0.24 + 0.12 * sin(a), -0.35 + 0.3 * cos(a), -0.42 + 0.2 * sin(a))]
	_palm_dirs = [Vector3(1.0, -sin(a), 0.4 * cos(a)), Vector3(-1.0, 0.5 * sin(2.0 * a), -0.3)]
	_set_inputs(0.5 + 0.5 * sin(3.0 * a), 0.5 - 0.5 * cos(2.0 * a))
	for tr in _trackers:
		tr.set_input("trigger_touch", sin(5.0 * a) > 0.0)
		tr.set_input("trigger_curl", 0.5 + 0.5 * sin(4.0 * a))
		tr.set_input("thumb_touch", cos(3.0 * a) > 0.3)


func _drive_thumb_up(t: float) -> void:
	_palm_dirs = [Vector3.RIGHT, Vector3.LEFT]
	_set_inputs(0.0, minf(t * 3.0, 1.0))
	for tr in _trackers:
		tr.set_input("thumb_proximity", t < 0.2)
		tr.set_input("thumb_touch", false)
		tr.set_input("trigger_touch", t > 0.6)


func _drive_box(t: float) -> void:
	# The right palm down over the box, pressing into it while the grip closes.
	_palm_dirs[1] = Vector3.DOWN
	_offsets[1] = Vector3(0.3, -0.5 - 0.15 * minf(t * 2.0, 1.0), -0.5)
	_set_inputs(0.3, minf(t * 1.5, 1.0))


func _drive_pose_edit(t: float) -> void:
	_drive_moving(t)
	if t == 0.0:
		# The same pose on both copies, edited halfway: the current one must notice it changed.
		_edited_pose = (load(POSES + "gxdk_fingers_on_controller.tres") as GXDKFingerPoses) \
			.duplicate()
		for pair: Array in _finger_pairs:
			pair[1].set("controller_pose", _edited_pose)
			pair[3].set("controller_pose", _edited_pose)
	elif _edited_pose and t >= 0.5:
		_edited_pose.index_proximal_curl += 0.3
		_edited_pose.thumb_metacarpal_twist = 0.2
		_edited_pose.emit_changed()
		_edited_pose = null


func _drive_walk(t: float) -> void:
	_cam_pos = Vector3(0.6 * sin(PI * t), EYES, 1.2 * t)
	_yaw = 120.0 * t


func _drive_crouch(t: float) -> void:
	_cam_pos.y = EYES - 0.5 * sin(PI * t)


func _drive_seated(t: float) -> void:
	_cam_pos.y = lerpf(EYES, 1.2, minf(t * 4.0, 1.0))
	_cam_pos.x = 0.1 * sin(TAU * t)


func _drive_hand_tracking(t: float) -> void:
	_offsets = [Vector3(-0.2, -0.35 + 0.1 * sin(TAU * t), -0.4),
		Vector3(0.22, -0.3, -0.45 + 0.1 * cos(TAU * t))]


func _forearm_guide() -> Variant:
	var hand := _hands[1]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(_yaw)), hand.global_position)
#endregion


#region Comparison
# Right after the avatar's modifiers: snapshot, the legacy modifiers on the second model from the
# same state, their snapshot, and the comparison.
func _compare_avatar() -> void:
	if not _comparing:
		return
	_frames += 1
	var current := _snapshot(_skel, _arms)
	var delta := get_process_delta_time()
	_legacy.run(_avatar, _body, _arms, delta)
	# One first, then the other, so the timing does not favour the second (warm caches).
	var us_twin: Vector2i
	var us_legacy: Vector2i
	if _frames % 2 == 0:
		us_twin = _twin.run(_avatar, _body, _arms, delta)
		us_legacy = _legacy_timed.run(_avatar, _body, _arms, delta)
	else:
		us_legacy = _legacy_timed.run(_avatar, _body, _arms, delta)
		us_twin = _twin.run(_avatar, _body, _arms, delta)
	if _body:
		_cost("full body modifier, current", us_twin.x)
		_cost("full body modifier, legacy", us_legacy.x)
	_cost("arms modifier, current", us_twin.y)
	_cost("arms modifier, legacy", us_legacy.y)
	var twin := _snapshot(_twin.skel, _twin.arms)
	_check("avatar twin", current, twin)
	_check("timed copies", twin, _snapshot(_legacy_timed.skel, _legacy_timed.arms))
	var legacy := _snapshot(_legacy.skel, _legacy.arms)
	if not (_legacy.arms.get("shapes_given")[1] as Array).is_empty():
		_replay.append(_legacy.arms.get("shapes_given")[1])
	_check("avatar", current, legacy)
	_check_shapes()
	for s in 2:
		if _hands[s].get_hand_tracker():
			_check("live palm %d" % s, _hands[s].get_live_palm_frame(),
				LegacyHand.get_live_palm_frame(_hands[s]))
	for s in 2:
		if _arms.contact_cost_us[s] > 0:
			_contact_us[0] += _arms.contact_cost_us[s]
			_contact_us[1] += _legacy.arms.get("contact_cost_us")[s]
			_contact_us[2] += 1
	if not _dump_path.is_empty():
		_dump.append("%s|%s|%d|%s" % [_mode_name, _case, _frames,
			Marshalls.raw_to_base64(var_to_bytes(current)).md5_text()])


func _snapshot(skel: Skeleton3D, arms: SkeletonModifier3D) -> Dictionary:
	var out := {"poses": _poses(skel)}
	for s in 2:
		var tips := []
		for f in 5:
			tips.append(arms.call("get_fingertip", s, f))
		out["side %d" % s] = {
			"forearm": arms.call("get_forearm_frame", s),
			"hand": arms.call("get_hand_frame", s),
			"elbow": arms.call("get_elbow", s),
			"tips": tips,
			"shapes": arms.call("get_hand_shapes", skel, s),
		}
	return out


func _poses(skel: Skeleton3D) -> Array:
	var poses := []
	for i in skel.get_bone_count():
		poses.append([skel.get_bone_pose_position(i), skel.get_bone_pose_rotation(i),
			skel.get_bone_pose_scale(i)])
	return poses


# The hand's avatar shapes against where the legacy code puts them (what it passed to the hand,
# as set_avatar_shapes() turns it into transforms): within the hand's write thresholds.
func _check_shapes() -> void:
	for s in 2:
		var given: Array = _legacy.arms.get("shapes_given")[s]
		var shapes: Array = _hands[s].get("_avatar_shapes")
		if given.is_empty() or shapes.is_empty():
			continue
		var exact: Array[Transform3D] = [given[0]]
		for ph: Array in given[2]:
			var a: Vector3 = ph[0]
			var b: Vector3 = ph[1]
			var axis := b - a
			var length := axis.length()
			if length < 1e-4:
				exact.append(Transform3D())
				continue
			var y := axis / length
			var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
			exact.append(Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))
		for i in exact.size():
			var cs := shapes[i] as CollisionShape3D
			if cs.disabled:
				continue
			var t := cs.transform
			var gap := Vector2(t.origin.distance_to(exact[i].origin), _turn(t.basis, exact[i].basis))
			_shape_gap = _shape_gap.max(gap)
			_shape_count += 1
			if _last_shapes.get(cs) != t:
				_shape_writes += 1
			_last_shapes[cs] = t
			# The thresholds and the float rounding of comparing them.
			if gap.x > GXDKAvatarCollisionHand.SHAPE_MOVE_THRESHOLD + 1e-6 \
					or gap.y > GXDKAvatarCollisionHand.SHAPE_TURN_THRESHOLD + 1e-5:
				_fail("shapes", "%s shape %d of hand %d is %.2f mm and %.3f deg from the legacy one"
					% [_mode_name, i, s, gap.x * 1000.0, rad_to_deg(gap.y)])


# Angle between two orthonormal bases: their columns move 8 sin²(angle / 2) in all, which stays
# precise near zero (Quaternion.angle_to() gives ~0.05° between two equal ones).
static func _turn(a: Basis, b: Basis) -> float:
	var d := (a.x - b.x).length_squared() + (a.y - b.y).length_squared() \
		+ (a.z - b.z).length_squared()
	return 2.0 * asin(minf(sqrt(d / 8.0), 1.0))


func _snapshot_fingers(skel: Skeleton3D, mod: SkeletonModifier3D) -> void:
	if not _comparing:
		return
	var closures := []
	for f in FINGER_NAMES:
		closures.append([mod.call("get_finger_closure", f), mod.call("get_target_closure", f)])
	_finger_snaps[skel] = [Engine.get_process_frames(), {"poses": _poses(skel),
		"twist": mod.call("get_thumb_twist"), "held": mod.call("get_held_weight"),
		"closures": closures}]
	for pair: Array in _finger_pairs:
		var a: Variant = _finger_snaps.get(pair[0])
		var b: Variant = _finger_snaps.get(pair[2])
		if a == null or b == null or a[0] != b[0]:
			continue
		_finger_frames += 1
		_check("controller fingers %d" % _finger_pairs.find(pair), a[1], b[1])
		_finger_snaps.erase(pair[0])
		_finger_snaps.erase(pair[2])


# pose_fingers() and compute_closures(), outside the game loop (the finger poses dock).
func _test_pose_fingers() -> void:
	var current := GXDKControllerFingersModifier3D.new()
	var legacy: SkeletonModifier3D = LegacyControllerFingers.new()
	for m: SkeletonModifier3D in [current, legacy]:
		m.call("use_profile", _profile)
	for side in 2:
		var skels: Array[Skeleton3D] = []
		var roots: Array[Node] = []
		for k in 2:
			var root := (load(HAND_SCENES[side]) as PackedScene).instantiate()
			roots.append(root)
			skels.append(root.find_children("*", "Skeleton3D", true, false)[0])
		for c: Array in [[0.0, 0.0, 0.0, 0.0, 0.0], [0.4, 0.7, 0.2, 0.9, 0.0],
				[1.0, 1.0, 1.0, 0.0, 1.0], [0.2, 0.9, 0.6, 0.3, 0.5]]:
			var a: Dictionary = current.compute_closures(c[0], c[1], c[2], c[3], c[4])
			var b: Dictionary = legacy.call("compute_closures", c[0], c[1], c[2], c[3], c[4])
			# "inputs" is new (fork issue #105, the states of state_poses): the rest must match.
			var same := a.duplicate()
			same.erase("inputs")
			_check("compute_closures %s" % [c], same, b)
			for held in [0.0, 0.6]:
				current.pose_fingers(skels[0], side, a, held)
				legacy.call("pose_fingers", skels[1], side, b, held)
				_check("pose_fingers %s held %.1f" % [c, held],
					[_poses(skels[0]), current.get_thumb_twist()],
					[_poses(skels[1]), legacy.call("get_thumb_twist")])
		for root in roots:
			root.free()
	current.free()
	legacy.free()


func _check(what: String, current: Variant, legacy: Variant) -> void:
	var diff := _difference(current, legacy, "")
	if not diff.is_empty():
		_fail(what, "%s, %s, %s: current and legacy differ at %s" % [_mode_name, _case, what,
			diff])


func _fail(what: String, message: String) -> void:
	var key := "%s|%s|%s" % [_mode_name, _case, what]
	if _failed_cases.has(key) or _failures.size() >= MAX_FAILURES:
		return
	_failed_cases[key] = true
	_failures.append(message)


# Path of the first difference between two values ("" if they are exactly equal).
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
			var sub := "%s[%s]" % [path, k]
			diff = _difference(a[k], b[k], sub)
	elif a != b:
		# Exact: a single bit of difference fails.
		diff = "%s (%s, legacy %s)" % [path, a, b]
	return diff
#endregion


#region Player frame and eye height
# GXDKPlayerAvatar's cached player frame and eye height against walking the tree, as it did.
func _test_player_frame() -> void:
	_case = "player frame"
	_check_player_frame("standing")
	var handler := _origin.get_node("GXDKPhysicalMovementHandler") as GXDKPhysicalMovementHandler
	handler.player_target_eye_height = 1.72
	_check_player_frame("forced eye height")
	_origin.move_child(handler, -1)
	_check_player_frame("movement handler moved")
	var holder := Node3D.new()
	holder.position = Vector3(0.5, 0.0, -0.3)
	holder.rotation = Vector3(0.0, 0.4, 0.0)
	add_child(holder)
	_avatar.reparent(holder)
	_check_player_frame("avatar outside the player, without a movement handler")
	_avatar.reparent(_origin)
	_check_player_frame("avatar back in the player")
	holder.queue_free()


func _check_player_frame(label: String) -> void:
	var frame: Transform3D = _avatar.call("_player_frame")
	var legacy := Transform3D()
	var n := _avatar.get_parent()
	while n:
		if n is CharacterBody3D or n is RigidBody3D:
			legacy = (n as Node3D).global_transform.orthonormalized()
			break
		n = n.get_parent()
	if n == null:
		var p := _avatar.get_parent() as Node3D
		legacy = p.global_transform.orthonormalized() if p else Transform3D()
	var eye: float = _avatar.call("_gxdk_eye_height")
	var legacy_eye := 0.0
	for c in _avatar.get_parent().get_children():
		if c is GXDKPhysicalMovementHandler:
			legacy_eye = maxf((c as GXDKPhysicalMovementHandler).player_target_eye_height, 0.0)
			break
	_check("player frame, " + label, frame, legacy)
	_check("eye height, " + label, eye, legacy_eye)
#endregion


#region Timing
func _cost(what: String, us: int) -> void:
	if not _costs.has(what):
		_costs[what] = []
	(_costs[what] as Array).append(us)


# Mean and median per frame of each script during the motion, current against legacy: the arms
# and the full body on the copies run by hand, without the avatar's shapes (see the
# set_avatar_shapes() lines); the controller fingers in their skeletons' update.
func _print_costs() -> void:
	for what: String in ["full body modifier", "arms modifier", "controller fingers modifier"]:
		if not _costs.has(what + ", current"):
			continue
		var line := "timing %s, %s%s in game:" % [_mode_name, what,
			" (without the avatar shapes)" if what == "arms modifier" else ""]
		for k: String in ["current", "legacy"]:
			var v: Array = _costs.get("%s, %s" % [what, k], [])
			var sorted := v.duplicate()
			sorted.sort()
			var total := 0
			for x: int in v:
				total += x
			line += " %s mean %.1f us, median %d us;" % [k, float(total) / maxi(v.size(), 1),
				sorted[sorted.size() >> 1] if not sorted.is_empty() else 0]
		print(line.trim_suffix(";"))


# set_avatar_shapes() replaying the right hand's shapes of the motion: microseconds per call
# (best pass), then the physics frame with one replayed frame per physics frame.
func _time_shapes() -> void:
	if _replay.is_empty():
		return
	# Only the replay writes the hand's shapes now.
	_arms.avatar_shapes = false
	var hand := _hands[1]
	var us := [INF, INF]
	for p in REPLAY_PASSES:
		for k in 2:
			var start := Time.get_ticks_usec()
			for given: Array in _replay:
				if k == 0:
					hand.set_avatar_shapes(given[0], given[1], given[2])
				else:
					LegacyHand.set_avatar_shapes(hand, given[0], given[1], given[2])
			us[k] = minf(us[k], float(Time.get_ticks_usec() - start) / _replay.size())
	print("timing %s, set_avatar_shapes over %d frames of motion: %.2f us current, %.2f us legacy"
		% [_mode_name, _replay.size(), us[0], us[1]])
	# The whole frame's wall time: the rest of the scene costs the same in both.
	var frames := mini(_replay.size(), 240)
	var wall := [0, 0]
	for p in 3:
		for k in 2:
			await get_tree().physics_frame
			var start := Time.get_ticks_usec()
			for i in frames:
				var given: Array = _replay[i]
				if k == 0:
					hand.set_avatar_shapes(given[0], given[1], given[2])
				else:
					LegacyHand.set_avatar_shapes(hand, given[0], given[1], given[2])
				await get_tree().physics_frame
			wall[k] += Time.get_ticks_usec() - start
	print("timing %s, whole frame replaying the shapes: %.1f us current, %.1f us legacy" % [
		_mode_name, float(wall[0]) / (3 * frames), float(wall[1]) / (3 * frames)])
	# The legacy replay wrote the shapes behind the hand's back: it builds them again.
	hand.clear_avatar_shapes()
#endregion


#region Hand tracking
func _add_hand_trackers() -> void:
	for side in 2:
		var t := XRHandTracker.new()
		t.name = &"/user/hand_tracker/left" if side == 0 else &"/user/hand_tracker/right"
		t.type = XRServer.TRACKER_HAND
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
			else XRPositionalTracker.TRACKER_HAND_RIGHT
		t.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
		t.has_tracking_data = true
		_hand_trackers.append(t)
	_place_rig()
	for t in _hand_trackers:
		XRServer.add_tracker(t)


func _read_hand_rest(side: int) -> void:
	var root := (load(HAND_SCENES[side]) as PackedScene).instantiate()
	var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var parents := PackedInt32Array()
	parents.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		_hand_rest[side].append(skel.get_bone_rest(i))
		parents[i] = skel.get_bone_parent(i)
	_hand_parents[side] = parents
	root.free()


# Joints of a hand tracker in the origin's space: the palm at [param pose], each joint at its
# bone (bone i is joint i + 1), the fingers somewhat curled about their local X.
func _apply_joints(side: int, pose: Transform3D) -> void:
	var t := _hand_trackers[side]
	var rest: Array = _hand_rest[side]
	var parents: PackedInt32Array = _hand_parents[side]
	var globals: Array[Transform3D] = []
	for i in rest.size():
		var local: Transform3D = rest[i]
		if i >= 1 and i % 5 != 0 and i % 5 != 4:
			local = local * Transform3D(Basis(Vector3.RIGHT, 0.3 + 0.05 * (i % 5)), Vector3())
		globals.append(local if parents[i] < 0 else globals[parents[i]] * local)
	t.set_hand_joint_transform(0, pose)
	for i in globals.size():
		t.set_hand_joint_transform(i + 1, pose * globals[i])
	for j in globals.size() + 1:
		t.set_hand_joint_flags(j, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID
			| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID
			| XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED
			| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_TRACKED)
	t.set_pose(&"default", pose, Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
#endregion
