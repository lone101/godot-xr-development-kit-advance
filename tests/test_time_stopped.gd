#-------------------------------------------------------------------------------
# test_time_stopped.gd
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

## Headless test of the kit with [member Engine.time_scale] at 0, when the physics tick still runs
## with a delta of 0 (fork issue #114, patch P64), with [GXDKDesktopSimulator] and the avatar
## player in [code]IK_ARMS[/code] and in [code]FULL_BODY[/code]:[br]
## - holding a box, with the head turned and the hands and the player's body moved while time is
##   stopped: nothing is infinite or NaN, the box does not move, and afterwards the hand is at its
##   controller with the box, and every bone is finite;[br]
## - hanging from a static handhold (climbing) while the hand moves;[br]
## - in the middle of a smooth mantle, which then finishes;[br]
## - [GXDKLinearPIDController] and [method GXDK.apply_linear_force] with a delta of 0;[br]
## - a hand with a transform that is not finite never reaches the skeleton.[br]
## No step may log an engine or script error. The bench's physics engine is GodotPhysics3D, which
## on its own turns a moving rigid body NaN when time stops; the box is at rest when it does here.
## Usage: [code]res://tests/test_time_stopped.tscn[/code]

## Counts engine and script errors, and keeps the first one.
class ErrorCounter extends Logger:
	var count: int = 0
	var first: String = ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING or "head tracker" in rationale + code:
			return
		if first.is_empty():
			first = "%s:%d %s %s %s" % [file, line, function, code, rationale]
		count += 1


const Bench := preload("res://tests/gxdk_test_bench.gd")
const RIGHT := GXDKDesktopSimulator.RIGHT
const LEFT := GXDKDesktopSimulator.LEFT
const TABLE := Vector3(0.15, 0.75, -0.55)
const BOX_SIZE := 0.08
const HOLD := Vector3(-0.25, 1.1, -0.45)

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _mantle: GXDKMantleMovement
var _box: RigidBody3D
var _label := ""
var _logger := ErrorCounter.new()
var _failures: Array[String] = []


func _ready() -> void:
	OS.add_logger(_logger)
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.6, 0.75, 0.4),
		Color(0.55, 0.42, 0.3))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	for mode in [1, 2]:
		await _run(mode)
	await _check_helpers()
	Engine.time_scale = 1.0
	OS.remove_logger(_logger)
	Bench.finish(get_tree(), "time_stopped", _failures)


func _run(mode: int) -> void:
	_label = Bench.MODE_NAMES[mode]
	_box = _make_box()
	add_child(_box)
	_box.global_position = TABLE + Vector3(0, BOX_SIZE * 0.5, 0)
	var hold := Bench.add_box(self, HOLD, Vector3(0.1, 0.05, 0.1), Color(0.4, 0.6, 0.4))
	hold.collision_layer = 3
	_player = Bench.make_player(mode) as CharacterBody3D
	for side in ["Left", "Right"]:
		var pickup := GXDKPickup.new()
		pickup.name = "GXDKPickup"
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		_player.get_node("XROrigin3D/%sCollisionHand" % side).add_child(pickup)
	_mantle = GXDKMantleMovement.new()
	_mantle.mode = GXDKMantleMovement.Mode.SMOOTH
	_mantle.move_duration = 0.5
	_player.add_child(_mantle)
	add_child(_player)
	await _frames(60)
	await _check_holding()
	await _check_climbing()
	await _check_mantle()
	await _check_bad_hand()
	_player.queue_free()
	hold.queue_free()
	await _frames(5)


func _check_holding() -> void:
	var step := "%s holding a box" % _label
	var hand := _hand(RIGHT)
	var pickup := GXDKPickup.get_pickup(hand)
	if not await _grab(RIGHT, _box.global_position + Vector3(0, BOX_SIZE * 0.5, 0)):
		_failures.append("%s: the box is not grabbed" % step)
		return
	var pose := _sim.get_hand_global_transform(RIGHT)
	_move_hand(RIGHT, pose.origin + Vector3(0, 0.2, 0))
	await _frames(45)
	var errors := _logger.count
	_logger.first = ""
	Engine.time_scale = 0.0
	# The tick under way still runs with its delta: the next ones are the stopped ones.
	await _frames(2)
	var box_at := _box.global_position
	_sim.set_head_rotation(25.0, -10.0)
	_move_hand(RIGHT, pose.origin + Vector3(0.2, 0.3, -0.1))
	_move_hand(LEFT, _sim.get_hand_global_transform(LEFT).origin + Vector3(0.1, 0.15, -0.2))
	_player.global_position += Vector3(0.05, 0, 0.02)
	_player.rotate_y(deg_to_rad(10.0))
	await _frames(10)
	await _expect_finite("%s, stopped" % step)
	var moved := _box.global_position.distance_to(box_at)
	if moved > 0.001:
		_failures.append("%s: the box moves %.3f m with time stopped" % [step, moved])
	Engine.time_scale = 1.0
	await _frames(150)
	await _expect_finite("%s, running again" % step)
	var off := hand.global_position.distance_to(pickup.get_controller_target().origin)
	if pickup.get_picked_up() != _box:
		_failures.append("%s: the box is no longer held" % step)
	elif _box.global_position.distance_to(hand.global_position) > 0.25:
		_failures.append("%s: the box is left %.2f m from the hand"
			% [step, _box.global_position.distance_to(hand.global_position)])
	print("%-32s hand %.3f m from its controller, errors %d" % [step, off,
		_logger.count - errors])
	_expect_no_errors(step, errors)
	_sim.set_hand_input(RIGHT, &"grip", 0.0)
	_sim.reset_hands()
	_sim.set_head_rotation(0.0, 0.0)
	await _frames(60)
	# No loose body from here on: GodotPhysics3D (the host's) turns a body that is moving NaN on
	# its own when time stops, without the kit; Jolt does not.
	_box.queue_free()
	_box = null


func _check_climbing() -> void:
	var step := "%s on a handhold" % _label
	var pickup := GXDKPickup.get_pickup(_hand(LEFT))
	if not await _grab(LEFT, HOLD + Vector3(0, 0.025, 0)):
		_failures.append("%s: the handhold is not grabbed" % step)
		return
	var errors := _logger.count
	_logger.first = ""
	Engine.time_scale = 0.0
	_move_hand(LEFT, _sim.get_hand_global_transform(LEFT).origin + Vector3(0, -0.1, 0.05))
	await _frames(10)
	await _expect_finite("%s, stopped" % step)
	Engine.time_scale = 1.0
	await _frames(20)
	await _expect_finite("%s, running again" % step)
	_sim.set_hand_input(LEFT, &"grip", 0.0)
	await _frames(5)
	if pickup.has_picked_up():
		_failures.append("%s: the hand does not let go" % step)
	_sim.reset_hands()
	_player.velocity = Vector3()
	_player.global_position = Vector3()
	_player.global_basis = Basis()
	await _frames(60)
	_expect_no_errors(step, errors)


func _check_mantle() -> void:
	var step := "%s mantling" % _label
	var errors := _logger.count
	_logger.first = ""
	var target := _player.global_position + Vector3(0, 0.3, 0.2)
	if not _mantle.mantle_to(target):
		_failures.append("%s: the mantle does not start" % step)
		return
	await _frames(5)
	Engine.time_scale = 0.0
	await _frames(10)
	await _expect_finite("%s, stopped" % step)
	Engine.time_scale = 1.0
	await _frames(45)
	await _expect_finite("%s, running again" % step)
	if _mantle.is_mantling():
		_failures.append("%s: it does not finish" % step)
	_expect_no_errors(step, errors)
	_player.velocity = Vector3()
	_player.global_position = Vector3()
	await _frames(30)


## A hand transform that is not finite never reaches the skeleton.
func _check_bad_hand() -> void:
	var step := "%s with a bad hand transform" % _label
	var modifiers := _player.find_children("*", "SkeletonModifier3D", true, false).filter(
		func(n: Node) -> bool: return n is GXDKArmsModifier3D)
	if modifiers.is_empty():
		_failures.append("%s: no GXDKArmsModifier3D" % step)
		return
	var arms := modifiers[0] as GXDKArmsModifier3D
	var errors := _logger.count
	_logger.first = ""
	var good := arms.hands[1]
	var bad := Node3D.new()
	_player.add_child(bad)
	bad.position = Vector3(NAN, INF, 0.0)
	arms.hands[1] = bad
	await Bench.process_frames(get_tree(), 5)
	await _expect_finite(step)
	arms.hands[1] = good
	bad.queue_free()
	await Bench.process_frames(get_tree(), 5)
	await _expect_finite("%s, good again" % step)
	_expect_no_errors(step, errors)


func _check_helpers() -> void:
	var errors := _logger.count
	_logger.first = ""
	var pid := GXDKLinearPIDController.new()
	pid.derivative_gain = 0.5
	for i in 3:
		var one := pid.calculate(0.0, 0.0, 0.0)
		var three := pid.calculate_vec3(0.0, Vector3(), Vector3.ONE)
		if not is_finite(one) or not three.is_finite():
			_failures.append("PID with a delta of 0: %s, %s" % [one, three])
			break
	var body := _make_box()
	body.gravity_scale = 0.0
	add_child(body)
	body.global_position = Vector3(2, 1, 0)
	await _frames(2)
	GXDK.apply_linear_force(0.0, body, body.global_position, 1.0, 1.0, Vector3(), Vector3(),
		Vector3.UP, Vector3())
	GXDK.apply_force_to_target(0.0, body, body.global_position + Vector3.ONE)
	GXDK.apply_torque_to_target(0.0, body, Basis(Vector3.UP, 0.5))
	await _frames(5)
	if not body.global_transform.is_finite() or not body.linear_velocity.is_finite() \
			or not body.angular_velocity.is_finite():
		_failures.append("forces with a delta of 0 leave the body at %s" % body.global_position)
	elif body.linear_velocity.length() > 0.01 or body.angular_velocity.length() > 0.01:
		_failures.append("forces with a delta of 0 push the body")
	_expect_no_errors("helpers with a delta of 0", errors)
	body.queue_free()


func _hand(side: int) -> GXDKCollisionHand:
	return _player.get_node("XROrigin3D/%sCollisionHand"
		% ("Left" if side == LEFT else "Right")) as GXDKCollisionHand


func _move_hand(side: int, at: Vector3) -> void:
	var pose := _sim.get_hand_global_transform(side)
	_sim.set_hand_global_transform(side, Transform3D(pose.basis, at))


## Takes the hand down on [param top] with the palm downwards and closes it.
func _grab(side: int, top: Vector3) -> bool:
	# The palm (-X on the right hand, +X on the left) downwards, the fingers inwards.
	var fingers := Vector3.LEFT if side == RIGHT else Vector3.RIGHT
	var palm_down := Bench.palm_toward(Vector3.DOWN, fingers, side)
	var near := Transform3D(palm_down, top + Vector3(0, 0.06, 0))
	var far := Transform3D(palm_down, near.origin + Vector3(0, 0.2, 0))
	_sim.set_hand_global_transform(side, far)
	await _frames(20)
	for i in 20:
		_sim.set_hand_global_transform(side, far.interpolate_with(near, (i + 1) / 20.0))
		await _frames(1)
	await _frames(10)
	_sim.set_hand_input(side, &"grip", 1.0)
	await _frames(25)
	return GXDKPickup.get_pickup(_hand(side)).has_picked_up()


## Every body, hand and bone is finite.
func _expect_finite(step: String) -> void:
	var bad: Array[String] = []
	if not _player.global_transform.is_finite() or not _player.velocity.is_finite():
		bad.append("the player")
	for side in 2:
		var hand := _hand(side)
		if not hand.global_transform.is_finite() or not hand.linear_velocity.is_finite() \
				or not hand.angular_velocity.is_finite():
			bad.append("hand %d" % side)
	if _box and (not _box.global_transform.is_finite() or not _box.linear_velocity.is_finite()):
		bad.append("the box")
	for skel: Skeleton3D in _player.find_children("*", "Skeleton3D", true, false):
		var bones := await _bad_bones(skel)
		if bones > 0:
			bad.append("%d bones of %s" % [bones, skel.name])
	if not bad.is_empty():
		_failures.append("%s: not finite: %s" % [step, ", ".join(bad)])


## Bones of [param skel] that are not finite once the modifiers are done.
func _bad_bones(skel: Skeleton3D) -> int:
	var found := [-1]
	var read := func() -> void:
		var n := 0
		for b in skel.get_bone_count():
			if not skel.get_bone_global_pose(b).is_finite():
				n += 1
		found[0] = maxi(found[0], n)
	skel.skeleton_updated.connect(read)
	await Bench.process_frames(get_tree(), 2)
	skel.skeleton_updated.disconnect(read)
	if found[0] < 0:
		read.call()
	return found[0]


func _expect_no_errors(step: String, errors_before: int) -> void:
	var errors := _logger.count - errors_before
	if errors > 0:
		_failures.append("%s: %d errors, the first: %s" % [step, errors, _logger.first])


## Grabbable box with a [GXDKGrabPoint].
func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.3
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * BOX_SIZE
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(shape.size, Color(0.3, 0.5, 0.8)))
	var grab := GXDKGrabPoint.new()
	body.add_child(grab)
	return body


## Waits [param n] physics frames.
func _frames(n: int) -> void:
	await Bench.physics_frames(get_tree(), n)
