#-------------------------------------------------------------------------------
# test_simulated_hands.gd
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

## Headless test of the simulated hand tracking of [GXDKDesktopSimulator] (fork issue #32) with the
## GXDK player ([code]prefabs/gxdk_character_body_3d.tscn[/code]): a [GXDKTrackedHandInput] and a
## [GXDKHandPoseSignals] on each hand, and a [GXDKPickup] and a [GXDKFingertipTouch] on the right
## one:[br]
## 1. With [member GXDKDesktopSimulator.hand_tracking] off there are no hand trackers; on, both
## hands are tracked by hand tracking and the controllers lose their poses.[br]
## 2. On each hand the shapes open, fist, point and thumbs up give the poses [code]open_palm[/code],
## [code]fist[/code], [code]point[/code] and [code]fist[/code] (plus [code]thumbs_up[/code] with
## the thumb turned up); the pinch shape pinches with the tips under 5 mm apart.[br]
## 3. [member GXDKDesktopSimulator.pinch_levels] closes the pinch step by step: the tip distance
## goes down and the pinch starts and ends with the input's hysteresis.[br]
## 4. A pinch of the right hand next to a box grabs it and opening it drops it.[br]
## 5. The index tip of the pointing hand presses a [GXDKPressButton] from above.[br]
## 6. Off again, the hand trackers go and the controllers come back.
## Usage: [code]res://tests/test_simulated_hands.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
const LEFT := GXDKDesktopSimulator.LEFT
const RIGHT := GXDKDesktopSimulator.RIGHT
const SHAPE := GXDKSimulatedHand.Shape
## Top of the button (in front of the player, at waist height).
const BUTTON := Vector3(0.15, 0.9, -0.45)

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _hands: Array[GXDKCollisionHand] = []
var _inputs: Array[GXDKTrackedHandInput] = []
var _poses: Array[GXDKHandPoseSignals] = []
var _pickup: GXDKPickup
var _tip: GXDKFingertipTouch
var _presses := [0]
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(10, 0.1, 10), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "simulated_hands", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	for side in 2:
		var hand := _player.get_node("XROrigin3D/LeftCollisionHand" if side == LEFT
			else "XROrigin3D/RightCollisionHand") as GXDKCollisionHand
		_hands.append(hand)
		var input := GXDKTrackedHandInput.new()
		input.aim_smoothing = 0.0
		hand.add_child(input)
		_inputs.append(input)
		var poses := GXDKHandPoseSignals.new()
		hand.add_child(poses)
		_poses.append(poses)
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hands[RIGHT].add_child(_pickup)
	_tip = GXDKFingertipTouch.new()
	_hands[RIGHT].add_child(_tip)
	add_child(_player)
	_sim.reset_hands()
	await _physics(20)
	await _test_switch_on()
	for side in [LEFT, RIGHT]:
		await _test_shapes(side)
	await _test_pinch_levels()
	await _test_grab()
	await _test_button()
	await _test_switch_off()
	Bench.finish(get_tree(), "simulated_hands", _failures)


# 1. Hand tracking on.
func _test_switch_on() -> void:
	var before := [XRServer.get_tracker(&"/user/hand_tracker/left") != null,
		_hands[LEFT].get_is_hand_tracking(), _hands[RIGHT].get_is_hand_tracking()]
	_sim.hand_tracking = true
	await _physics(20)
	var controller := XRServer.get_tracker(&"right_hand") as XRControllerTracker
	var grip := controller.get_pose(&"grip")
	var after := [_hands[LEFT].get_is_hand_tracking(), _hands[RIGHT].get_is_hand_tracking(),
		_inputs[LEFT].is_active(), _inputs[RIGHT].is_active(), grip.has_tracking_data]
	print("switch: off [tracker, left, right] %s; on [left, right, left input, right input, " % [
		before] + "controller pose] %s" % [after])
	if before != [false, false, false]:
		_failures.append("switch: hand tracking before switching it on %s" % [before])
	if after != [true, true, true, true, false]:
		_failures.append("switch: on gives %s" % [after])


# 2. The shapes of one hand.
func _test_shapes(side: int) -> void:
	var label := "left" if side == LEFT else "right"
	var cases := [
		[SHAPE.OPEN, false, [&"open_palm"]],
		[SHAPE.FIST, false, [&"fist"]],
		[SHAPE.POINT, false, [&"point"]],
		[SHAPE.THUMBS_UP, false, [&"fist"]],
		[SHAPE.THUMBS_UP, true, [&"fist", &"thumbs_up"]],
	]
	for c: Array in cases:
		_sim.reset_hands()
		_sim.hand_shapes[side] = c[0]
		if c[1]:
			_thumb_up(side)
		await _physics(20)
		var active := _poses[side].get_active_poses()
		active.sort()
		var wanted: Array = c[2].duplicate()
		wanted.sort()
		var shape_label: String = GXDKSimulatedHand.SHAPE_NAMES[c[0]] + (" turned" if c[1] else "")
		print("%s %s: active %s, curls %s" % [label, shape_label, active, _curls(side)])
		if active != wanted:
			_failures.append("%s %s: poses %s, expected %s" % [label, shape_label, active, wanted])
	_sim.reset_hands()
	_sim.hand_shapes[side] = SHAPE.PINCH
	await _physics(10)
	var tips := _inputs[side].get_tip_distance()
	print("%s pinch: pinching %s, tips %.1f mm" % [label, _inputs[side].is_pinching(), tips * 1000])
	if not _inputs[side].is_pinching() or tips > 0.005:
		_failures.append("%s pinch: pinching %s, tips %.1f mm" % [label,
			_inputs[side].is_pinching(), tips * 1000])
	_sim.hand_shapes[side] = SHAPE.OPEN
	await _physics(10)


# 3. The pinch level.
func _test_pinch_levels() -> void:
	var steps := []
	var monotonic := true
	for level in [0.0, 0.25, 0.5, 0.75, 0.9, 1.0, 0.75, 0.6, 0.4, 0.0]:
		_sim.pinch_levels[RIGHT] = level
		await _physics(3)
		var d := _inputs[RIGHT].get_tip_distance()
		steps.append([level, snappedf(d * 1000.0, 0.1), _inputs[RIGHT].is_pinching()])
	for i in range(1, 6):
		if steps[i][1] >= steps[i - 1][1]:
			monotonic = false
	print("pinch levels [level, tips mm, pinching]: %s" % [steps])
	var pinching := steps.map(func(s: Array) -> bool: return s[2])
	if not monotonic:
		_failures.append("pinch levels: the tips do not come closer as it closes %s" % [steps])
	if pinching.slice(0, 3).has(true) or not pinching[5] or pinching[9]:
		_failures.append("pinch levels: pinching %s" % [pinching])
	# Hysteresis: once pinching, the first opening steps keep the pinch while the tips stay below
	# release_distance.
	for i in range(5, 10):
		var expected: bool = steps[i][1] < _inputs[RIGHT].release_distance * 1000.0
		if steps[i][2] != expected and i > 5:
			_failures.append("pinch levels: at %.2f the tips %.1f mm give pinching %s" % [
				steps[i][0], steps[i][1], steps[i][2]])


# 4. A simulated pinch grabs a box.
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
	box.global_position = _hands[RIGHT].global_transform * Vector3(-0.07, 0.0, -0.06)
	await _physics(10)
	var closest := _pickup.get_closest_body() == box
	_sim.pinch_levels[RIGHT] = 1.0
	await _physics(10)
	var held := _pickup.get_picked_up() == box
	_sim.pinch_levels[RIGHT] = 0.0
	await _physics(10)
	var dropped := not _pickup.has_picked_up()
	print("grab: closest %s, held %s, dropped %s" % [closest, held, dropped])
	if not closest or not held or not dropped:
		_failures.append("grab: closest %s, held %s, dropped %s" % [closest, held, dropped])
	box.queue_free()
	await _physics(5)


# 5. The pointing index presses a button.
func _test_button() -> void:
	var button := GXDKPressButton.new()
	add_child(button)
	button.global_position = BUTTON
	button.pressed.connect(func(_by: Node3D) -> void: _presses[0] += 1)
	_sim.hand_shapes[RIGHT] = SHAPE.POINT
	for i in 30:
		await _move_tip(BUTTON + Vector3(0, 0.04, 0))
	for i in 30:
		await _move_tip(BUTTON + Vector3(0, 0.04 - 0.06 * (i + 1) / 30.0, 0))
	var pressed: int = _presses[0]
	for i in 20:
		await _move_tip(BUTTON + Vector3(0, 0.05, 0))
	print("button: %d presses, offset after %.4f" % [pressed, button.get_offset()])
	if pressed != 1:
		_failures.append("button: the pointing index presses it %d times" % pressed)
	button.queue_free()
	_sim.hand_shapes[RIGHT] = SHAPE.OPEN
	_sim.reset_hands()
	await _physics(10)


# 6. Hand tracking off.
func _test_switch_off() -> void:
	_sim.hand_tracking = false
	await _physics(10)
	var controller := XRServer.get_tracker(&"right_hand") as XRControllerTracker
	var after := [XRServer.get_tracker(&"/user/hand_tracker/right") != null,
		_hands[RIGHT].get_is_hand_tracking(), _inputs[RIGHT].is_active(),
		controller.get_pose(&"grip").has_tracking_data, _hands[RIGHT].aim_transform]
	print("switch off [tracker, tracking, input, controller pose, aim]: %s" % [after])
	if after != [false, false, false, true, null]:
		_failures.append("switch off gives %s" % [after])


# Turns the hand so its thumb points up.
func _thumb_up(side: int) -> void:
	var joints := GXDKSimulatedHand.get_joints(side, SHAPE.THUMBS_UP)
	var thumb := (joints[XRHandTracker.HAND_JOINT_THUMB_TIP].origin
		- joints[XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL].origin).normalized()
	var pose := _sim.get_hand_global_transform(side)
	pose.basis = Basis(Quaternion(thumb, Vector3.UP))
	_sim.set_hand_global_transform(side, pose)


# Moves the right hand, fingers down, so the index tip goes to [param target].
func _move_tip(target: Vector3) -> void:
	var hand := _hands[RIGHT]
	var pose := _sim.get_hand_global_transform(RIGHT)
	pose.basis = Basis.looking_at(Vector3.DOWN, Vector3.FORWARD)
	var in_hand := hand.global_transform.affine_inverse() * _tip.global_position
	var offset := pose.affine_inverse() * (hand.get_tracked_transform() * in_hand)
	pose.origin = target - pose.basis * offset
	_sim.set_hand_global_transform(RIGHT, pose)
	await get_tree().physics_frame


func _curls(side: int) -> Array:
	var c := []
	for f in 5:
		c.append(snappedf(_poses[side].get_finger_curl(f as GXDKHandPoseSignals.Finger), 0.01))
	return c


func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
