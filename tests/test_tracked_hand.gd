#-------------------------------------------------------------------------------
# test_tracked_hand.gd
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

## Headless test of tracked hands (fork issue #24): [GXDKTrackedHandInput] and
## [GXDKHandPoseSignals] on the GXDK right hand, driven by a fake [XRHandTracker] whose joints come
## from the GXDK hand's skeleton with curled fingers, and a fake head tracker:[br]
## 1. Without hand tracking nothing happens (no aim ray, no input); with it, the hand gets an aim
## ray from the shoulder through the pinch point and the [GXDKPointer] follows it.[br]
## 2. The pinch has hysteresis: 3 cm apart does not pinch, 1.5 cm pinches (grip and trigger at
## 1.0, their buttons pressed once), 3 cm keeps it, 5 cm releases it.[br]
## 3. A pinch on a [GXDKUI2Din3D] along the aim ray clicks its [Button] once.[br]
## 4. A pinch next to a box grabs it ([GXDKPickup]); while it holds, the trigger is not pressed;
## opening the pinch drops it.[br]
## 5. Poses: open palm, fist, point, thumbs up and palm towards the head start and end with their
## signals; a pose with an action presses it on the hand while it lasts.[br]
## 6. A hand derived from the controller, and losing the tracking while pinching, release
## everything.[br]
## 7. With [member XROrigin3D.world_scale] at 2 the aim ray still starts at the pinch point of the
## scaled hand and points the same way, and the joints are placed with the scale.
## Usage: [code]res://tests/test_tracked_hand.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const HEAD := Vector3(0, 1.6, 0)
## Hand pose in the origin's space: fingers forward, thumb up, palm (-X) inwards.
const HAND := Vector3(0.2, 1.2, -0.35)
## Curls (proximal, intermediate, distal) of a closed finger.
const CLOSED := Vector3(1.3, 1.5, 1.0)

var _origin: XROrigin3D
var _hand: GXDKCollisionHand
var _input: GXDKTrackedHandInput
var _poses: GXDKHandPoseSignals
var _action_poses: GXDKHandPoseSignals
var _pickup: GXDKPickup
var _pointer: GXDKPointer
var _tracker: XRHandTracker
var _head: XRPositionalTracker
var _panel: GXDKUI2Din3D
var _rest: Array[Transform3D] = []
var _parents: PackedInt32Array
var _events: Array[String] = []
var _clicks := [0]
var _failures: Array[String] = []
# Hand pose, finger curls (index 0 thumb unused) and a thumb tip override (or null).
var _pose := Transform3D(Basis(), HAND)
var _curls: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _thumb_tip: Variant = null


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	_read_skeleton()
	var player := Bench.make_player(0)
	_hand = player.get_node("XROrigin3D/RightCollisionHand")
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(_pickup)
	_pointer = GXDKPointer.new()
	_hand.add_child(_pointer)
	_input = GXDKTrackedHandInput.new()
	_input.aim_smoothing = 0.0
	_hand.add_child(_input)
	_poses = GXDKHandPoseSignals.new()
	_hand.add_child(_poses)
	_action_poses = GXDKHandPoseSignals.new()
	var shape := GXDKHandShape.new()
	shape.pose_name = &"pointing_action"
	shape.index = GXDKHandShape.FingerState.EXTENDED
	shape.middle = GXDKHandShape.FingerState.CURLED
	shape.ring = GXDKHandShape.FingerState.CURLED
	shape.little = GXDKHandShape.FingerState.CURLED
	shape.action = "by_button"
	_action_poses.poses = [shape]
	_hand.add_child(_action_poses)
	_hand.add_child(GXDKHandFocus.new())
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_input.pinched.connect(func() -> void: _events.append("pinched"))
	_input.pinch_released.connect(func() -> void: _events.append("released"))
	_poses.pose_started.connect(func(n: StringName) -> void: _events.append("+" + n))
	_poses.pose_ended.connect(func(n: StringName) -> void: _events.append("-" + n))
	_hand.button_pressed.connect(func(a: String) -> void: _events.append("press " + a))
	_hand.button_released.connect(func(a: String) -> void: _events.append("release " + a))
	_head = XRPositionalTracker.new()
	_head.name = &"head"
	_head.type = XRServer.TRACKER_HEAD
	_head.set_pose(&"default", Transform3D(Basis(), HEAD), Vector3(), Vector3(),
		XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	XRServer.add_tracker(_head)
	_make_panel()
	await _frames(10)
	await _test_aim()
	await _test_pinch()
	await _test_press()
	await _test_grab()
	await _test_poses()
	await _test_lost()
	await _test_world_scale()
	Bench.finish(get_tree(), "tracked_hand", _failures)


# 1. No input without hand tracking; with it, an aim ray the pointer follows.
func _test_aim() -> void:
	var before := [_input.is_active(), _hand.aim_transform, _hand.get_input("grip")]
	_tracker = XRHandTracker.new()
	_tracker.name = &"/user/hand_tracker/right"
	_tracker.type = XRServer.TRACKER_HAND
	_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	_tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	_tracker.has_tracking_data = true
	_apply()
	XRServer.add_tracker(_tracker)
	await _frames(30)
	var joints := _joints()
	var thumb := joints[XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL].origin
	var index := joints[XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL].origin
	var origin := _origin.global_transform * ((thumb + index) * 0.5)
	var shoulder := _origin.global_transform * (HEAD + _input.shoulder_offset)
	var expected := (origin - shoulder).normalized()
	var aim := _input.get_aim_transform()
	var pointer_dir := -_pointer.global_basis.z
	var angles := [rad_to_deg((-aim.basis.z).angle_to(expected)),
		rad_to_deg(pointer_dir.angle_to(expected))]
	var gap := _pointer.global_position.distance_to(
		_hand.global_transform * (_hand.get_tracked_transform().affine_inverse() * aim.origin))
	print("aim: before tracking [active, aim, grip] %s; tracked: active %s, ray %.2f deg, pointer "
		% [before, _input.is_active(), angles[0]]
		+ "%.2f deg and %.1f mm from it" % [angles[1], gap * 1000.0])
	if before != [false, null, null]:
		_failures.append("aim: without hand tracking %s" % [before])
	if not _input.is_active() or _hand.aim_transform == null:
		_failures.append("aim: hand tracking does not activate the input")
	if angles[0] > 0.5 or angles[1] > 1.0 or gap > 0.002:
		_failures.append("aim: ray %.2f deg, pointer %.2f deg and %.1f mm off" % [angles[0],
			angles[1], gap * 1000.0])


# 2. Hysteresis of the pinch.
func _test_pinch() -> void:
	_events.clear()
	var states := []
	for d in [0.03, 0.015, 0.03, 0.05]:
		_pinch(d)
		await _frames(5)
		states.append([d, _input.is_pinching(), _hand.get_input("grip"),
			_hand.get_input("trigger_click")])
	print("pinch [distance, pinching, grip, trigger_click]: %s; events %s" % [states, _events])
	var pinching := states.map(func(s: Array) -> bool: return s[1])
	if pinching != [false, true, true, false]:
		_failures.append("pinch: pinching at 3, 1.5, 3, 5 cm gives %s" % [pinching])
	if states[1][2] != 1.0 or states[1][3] != true or states[3][2] != null:
		_failures.append("pinch: grip and trigger_click %s while pinching, grip %s after" % [
			[states[1][2], states[1][3]], states[3][2]])
	for e in ["pinched", "released", "press grip_click", "press trigger_click",
			"release trigger_click"]:
		if _events.count(e) != 1:
			_failures.append("pinch: '%s' %d times" % [e, _events.count(e)])
	_thumb_tip = null


# 3. A pinch along the aim ray clicks a panel.
func _test_press() -> void:
	_clicks[0] = 0
	await _frames(5)
	var dir := -_pointer.global_basis.z
	_panel.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP),
		_pointer.global_position + dir)
	await _frames(10)
	var focus := _pointer.get_focused() != null
	_pinch(0.01)
	await _frames(10)
	_pinch(0.06)
	await _frames(10)
	_thumb_tip = null
	print("press: pointer on the panel %s, %d clicks" % [focus, _clicks[0]])
	if not focus or _clicks[0] != 1:
		_failures.append("press: focus %s, %d clicks (expected 1)" % [focus, _clicks[0]])
	_panel.global_position = Vector3(0, -10, 0)
	await _frames(5)


# 4. A pinch grabs a box; the trigger stays up while holding.
func _test_grab() -> void:
	var box := RigidBody3D.new()
	box.collision_layer = 3
	box.collision_mask = 3
	box.gravity_scale = 0.0
	box.mass = 0.3
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.05, 0.05, 0.05)
	cs.shape = shape
	box.add_child(cs)
	add_child(box)
	box.global_position = _hand.global_transform * Vector3(-0.07, 0.0, -0.06)
	await _frames(10)
	var closest := _pickup.get_closest_body() == box
	_pinch(0.01)
	await _frames(10)
	var held := [_pickup.get_picked_up() == box, _hand.get_input("grip"),
		_hand.get_input("trigger")]
	_pinch(0.06)
	await _frames(10)
	var dropped := _pickup.has_picked_up()
	_thumb_tip = null
	print("grab: closest %s; pinching [held, grip, trigger] %s; dropped %s" % [closest, held,
		not dropped])
	if not closest or held != [true, 1.0, null] or dropped:
		_failures.append("grab: closest %s, pinching %s, still held %s" % [closest, held, dropped])
	box.queue_free()
	await _frames(10)


# 5. Poses and a pose action.
func _test_poses() -> void:
	var closed: Array[Vector3] = [Vector3.ZERO, CLOSED, CLOSED, CLOSED, CLOSED]
	var point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, CLOSED, CLOSED, CLOSED]
	var cases := [
		["open", _curls.duplicate(), Basis(), [&"open_palm"]],
		["fist", closed, Basis(), [&"fist"]],
		["point", point, Basis(), [&"point"]],
		["thumbs up", closed, _thumb_up_basis(), [&"fist", &"thumbs_up"]],
		["palm to head", [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
			_palm_to_head_basis(), [&"open_palm", &"palm_to_head"]],
	]
	var action_seen := false
	for c: Array in cases:
		_events.clear()
		_curls.assign(c[1])
		_pose = Transform3D(c[2], HAND)
		await _frames(20)
		var curls := []
		for f in 5:
			curls.append(snappedf(_poses.get_finger_curl(f as GXDKHandPoseSignals.Finger), 0.01))
		var active := _poses.get_active_poses()
		active.sort()
		var wanted: Array = c[3].duplicate()
		wanted.sort()
		print("pose %s: curls %s, active %s, events %s" % [c[0], curls, active, _events])
		if active != wanted:
			_failures.append("pose %s: active %s, expected %s" % [c[0], active, wanted])
		if c[0] == "point":
			action_seen = _hand.get_input("by_button") == true and _events.has("press by_button")
	var after_point: Variant = _hand.get_input("by_button")
	print("pose action: pressed while pointing %s, after %s" % [action_seen, after_point])
	if not action_seen or after_point != null:
		_failures.append("pose action: pressed %s, after %s" % [action_seen, after_point])
	_curls.assign([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	_pose = Transform3D(Basis(), HAND)
	await _frames(10)


# 6. A controller-derived hand and lost tracking release everything.
func _test_lost() -> void:
	_tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
	_pinch(0.01)
	await _frames(10)
	var controller := [_input.is_active(), _input.is_pinching(), _hand.aim_transform,
		_poses.get_active_poses()]
	_tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	await _frames(10)
	var pinching := _input.is_pinching()
	_events.clear()
	_tracker.has_tracking_data = false
	await _frames(10)
	var lost := [_input.is_active(), _input.is_pinching(), _hand.get_input("grip"),
		_hand.aim_transform, _poses.get_active_poses()]
	print("lost: from the controller [active, pinching, aim, poses] %s; unobstructed pinching %s; "
		% [controller, pinching] + "lost [active, pinching, grip, aim, poses] %s, events %s"
		% [lost, _events])
	if controller != [false, false, null, []]:
		_failures.append("lost: a controller-derived hand gives %s" % [controller])
	if not pinching:
		_failures.append("lost: the unobstructed hand does not pinch")
	if lost != [false, false, null, null, []] or not _events.has("released") \
			or not _events.has("release grip_click"):
		_failures.append("lost: %s, events %s" % [lost, _events])


# 7. World scale 2: the tracker's poses double, its joints come in real metres.
func _test_world_scale() -> void:
	_tracker.has_tracking_data = true
	_pinch(0.06)
	await _frames(5)
	var aim1 := _input.get_aim_transform()
	_origin.world_scale = 2.0
	await _frames(5)
	var scale := XRServer.world_scale
	var joints := _joints()
	var thumb := joints[XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL].origin
	var index := joints[XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL].origin
	var expected := _origin.global_transform * ((thumb + index) * 0.5 * scale)
	var aim := _input.get_aim_transform()
	var gap := aim.origin.distance_to(expected)
	var turn := rad_to_deg((-aim.basis.z).angle_to(-aim1.basis.z))
	var tip := _input.get_joint_position(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP)
	var tip_expected := _origin.global_transform \
		* (joints[XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP].origin * scale)
	print("world scale %.1f: aim %.1f mm from the scaled pinch point, %.2f deg off the ray at 1; "
		% [scale, gap * 1000.0, turn] + "index tip %.1f mm off" % [
		tip.distance_to(tip_expected) * 1000.0])
	if absf(scale - 2.0) > 0.001:
		_failures.append("world scale: the origin does not set it (%.2f)" % scale)
	if gap > 0.002 or turn > 0.5:
		_failures.append("world scale: the aim is %.1f mm and %.2f deg off" % [gap * 1000.0, turn])
	if tip.distance_to(tip_expected) > 0.002:
		_failures.append("world scale: get_joint_position() is %.1f mm off" % [
			tip.distance_to(tip_expected) * 1000.0])
	_origin.world_scale = 1.0
	await _frames(3)


func _make_panel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(300, 300)
	add_child(viewport)
	var button := Button.new()
	button.text = "Pinch me"
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(button)
	button.pressed.connect(func() -> void: _clicks[0] += 1)
	_panel = GXDKUI2Din3D.new()
	_panel.display_viewport = viewport
	_panel.display_size = Vector2(0.6, 0.6)
	add_child(_panel)
	_panel.global_position = Vector3(0, -10, 0)


# The thumb tip [param distance] from the index tip (towards the thumb's side).
func _pinch(distance: float) -> void:
	var joints := _joints_without_override()
	_thumb_tip = joints[XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP].origin + Vector3(0, distance, 0)


# Basis that turns the hand so the thumb (first joint to tip) points up.
func _thumb_up_basis() -> Basis:
	var joints := _joints_without_override(Basis())
	var thumb := (joints[XRHandTracker.HAND_JOINT_THUMB_TIP].origin
		- joints[XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL].origin).normalized()
	return Basis(Quaternion(thumb, Vector3.UP))


# Basis that turns the right palm (-X) towards the head.
func _palm_to_head_basis() -> Basis:
	var to_head := (HEAD - HAND).normalized()
	var x := -to_head
	var y := Vector3.UP - x * x.dot(Vector3.UP)
	y = y.normalized()
	return Basis(x, y, x.cross(y))


# Rest of the GXDK right hand's skeleton, read once.
func _read_skeleton() -> void:
	var scene := load("res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf")
	var root := (scene as PackedScene).instantiate()
	var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	_parents.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		_rest.append(skel.get_bone_rest(i))
		_parents[i] = skel.get_bone_parent(i)
	root.free()


func _joints_without_override(basis: Variant = null) -> Array[Transform3D]:
	var tip: Variant = _thumb_tip
	_thumb_tip = null
	var pose := _pose
	if basis != null:
		_pose = Transform3D(basis, _pose.origin)
	var joints := _joints()
	_thumb_tip = tip
	_pose = pose
	return joints


# Joints in the origin's space: the palm at the hand pose, each joint at its bone (bone i is
# joint i + 1), the fingers curled about their local X.
func _joints() -> Array[Transform3D]:
	var globals: Array[Transform3D] = []
	for i in _rest.size():
		var local := _rest[i]
		# Bones: 0 wrist, 1-4 thumb, then five per finger (metacarpal, proximal, intermediate,
		# distal, tip); the proximal, intermediate and distal bones bend.
		var segment := (i - 5) % 5
		if i >= 5 and segment >= 1 and segment <= 3:
			var curl: Vector3 = _curls[(i - 5) / 5 + 1]
			local = local * Transform3D(Basis(Vector3.RIGHT, curl[segment - 1]), Vector3())
		globals.append(local if _parents[i] < 0 else globals[_parents[i]] * local)
	var joints: Array[Transform3D] = [_pose]
	for g in globals:
		joints.append(_pose * g)
	if _thumb_tip != null:
		joints[XRHandTracker.HAND_JOINT_THUMB_TIP].origin = _thumb_tip
	return joints


func _apply() -> void:
	var joints := _joints()
	for j in joints.size():
		_tracker.set_hand_joint_transform(j, joints[j])
		_tracker.set_hand_joint_flags(j, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID
			| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID
			| XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED
			| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_TRACKED)
	_tracker.set_pose(&"default", _pose, Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func _frames(frames: int) -> void:
	await Bench.physics_frames(get_tree(), frames, _apply_if_tracking)


func _apply_if_tracking() -> void:
	if _tracker and _tracker.has_tracking_data:
		_apply()
