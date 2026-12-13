#-------------------------------------------------------------------------------
# test_grab_behaviour.gd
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

## Headless test of [GXDKGrabBehaviour] (fork issue #27) with the GXDK hands, fake controllers and
## a [GXDKPickup] on each hand:[br]
## 1. [member GXDKGrabBehaviour.lock_position] Y (world): moving the hand up and to the side, the
## box slides to the side but does not rise.[br]
## 2. [member GXDKGrabBehaviour.lock_rotation] X and Z: turning the hand 45 degrees around Y and
## tilting it 30 degrees, the box only turns around Y; with the three axes locked it does not turn.
## [br]
## 3. [member GXDKGrabBehaviour.two_hand_scale]: a long box held with both hands grows when they
## move apart and shrinks when they come together, within [member GXDKGrabBehaviour.min_scale] and
## [member GXDKGrabBehaviour.max_scale]; the collision shape and the mesh scale, the grab points
## only move; [method GXDKGrabBehaviour.reset_scale] puts it back.[br]
## 4. Throw: the same swing with [member GXDKGrabBehaviour.tune_throw] off, with
## [member GXDKGrabBehaviour.throw_velocity_scale] 2 (twice as fast, [signal
## GXDKGrabBehaviour.thrown]), with [member GXDKGrabBehaviour.max_throw_speed] 1 m/s and with
## [member GXDKGrabBehaviour.throw_angular_scale] 0 (no spin).[br]
## 5. Throw help (fork issue #36): with [member GXDKGrabBehaviour.throw_help_group], a throw
## 12 degrees off a target in that group passes within 15 cm of it (strength 0.5 in between, the
## plain throw at least 10 cm further, [signal GXDKGrabBehaviour.throw_helped] once); a target 30
## degrees off does not bend it.[br]
## 6. A box held at range by a [GXDKLongReach] with its Y locked does not rise with the hand.[br]
## 7. Idle work (fork issue #87): the behaviour has physics processing off while nothing holds
## the body (from its first frame), on while a hand or the long reach holds it and off again after
## the release, which still throws; grabbing the same box again turns it on again.
## Usage: [code]res://tests/test_grab_behaviour.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

## Centre of the table's top face.
const TABLE := Vector3(0.1, 0.75, -0.45)
const BOX := Vector3(0.1, 0.12, 0.1)
const LONG := Vector3(0.5, 0.1, 0.1)
const IDLE := [Vector3(-0.25, 1.0, -0.1), Vector3(0.35, 1.0, -0.1)]

var _trackers: Array[XRControllerTracker] = []
var _origin: Node3D
var _player: Node3D
var _pickups: Array[GXDKPickup] = []
var _failures: Array[String] = []
# Per side: [pose, grip].
var _input := [[Transform3D(), 0.0], [Transform3D(), 0.0]]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(12, 0.1, 12), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(1.2, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	_player = Bench.make_player(0)
	for side in 2:
		var hand := _player.get_node("XROrigin3D/%sCollisionHand" % ["Left", "Right"][side])
		var pickup := GXDKPickup.new()
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		hand.add_child(pickup)
		_pickups.append(pickup)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
		_input[side][0] = Transform3D(Basis(), IDLE[side])
	await _frames(30)
	await _test_position_lock()
	await _test_rotation_lock()
	await _test_two_hand_scale()
	await _test_throw()
	await _test_throw_help()
	await _test_long_reach()
	await _test_processing()
	Bench.finish(get_tree(), "grab_behaviour", _failures)


# 1. The Y position locked in world space.
func _test_position_lock() -> void:
	var behaviour := GXDKGrabBehaviour.new()
	behaviour.lock_position = GXDKGrabBehaviour.Axis.Y
	behaviour.constraint_space = GXDKGrabBehaviour.ConstraintSpace.WORLD
	var box := _make_box("Slide", BOX, TABLE + Vector3(0.15, BOX.y * 0.5, 0), behaviour)
	await _frames(20)
	await _grab(1, box, Vector3.ZERO)
	var start := box.global_position
	var held := _pickups[1].get_picked_up() == box and behaviour.is_held()
	await _move(1, Vector3(-0.15, 0.15, 0), 20)
	await _frames(30)
	var moved := box.global_position - start
	await _drop(1)
	print("position lock: held %s, moved %v" % [held, moved])
	if not held:
		_failures.append("position lock: the box is not held")
	elif absf(moved.y) > 0.02 or absf(moved.x + 0.15) > 0.04:
		_failures.append("position lock: the box moved %v (expected x -0.15, y 0)" % moved)
	box.queue_free()
	await _frames(5)


# 2. The X and Z rotation locked, then all three.
func _test_rotation_lock() -> void:
	for locks: int in [GXDKGrabBehaviour.Axis.X | GXDKGrabBehaviour.Axis.Z, 7]:
		var behaviour := GXDKGrabBehaviour.new()
		behaviour.lock_rotation = locks
		var box := _make_box("Turn", BOX, TABLE + Vector3(0.15, BOX.y * 0.5, 0), behaviour)
		await _frames(20)
		await _grab(1, box, Vector3.ZERO)
		var start := box.global_basis
		var pose: Transform3D = _input[1][0]
		var turn := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(30.0))
		for i in 20:
			var t := (i + 1) / 20.0
			_input[1][0] = Transform3D(Basis().slerp(turn, t) * pose.basis, pose.origin)
			await _frames(1)
		await _frames(40)
		var euler := (box.global_basis * start.inverse()).get_euler() * 180.0 / PI
		await _drop(1)
		print("rotation lock %d: turned %v degrees" % [locks, euler])
		var yaw := 45.0 if locks != 7 else 0.0
		if absf(euler.x) > 5.0 or absf(euler.z) > 5.0 or absf(euler.y - yaw) > 6.0:
			_failures.append("rotation lock %d: the box turned %v (expected y %.0f)" % [locks,
				euler, yaw])
		box.queue_free()
		await _frames(5)


# 3. Scaling a long box with both hands.
func _test_two_hand_scale() -> void:
	var behaviour := GXDKGrabBehaviour.new()
	behaviour.two_hand_scale = true
	behaviour.min_scale = 0.6
	behaviour.max_scale = 1.4
	var scales: Array[float] = []
	behaviour.scale_changed.connect(func(value: float) -> void: scales.append(value))
	var box := _make_box("Long", LONG, TABLE + Vector3(0.05, LONG.y * 0.5, 0), behaviour)
	await _frames(20)
	await _grab(1, box, Vector3(0.15, 0, 0))
	await _grab(0, box, Vector3(-0.15, 0, 0))
	var both := [_pickups[0].get_picked_up() == box, _pickups[1].get_picked_up() == box]
	# Apart: 0.30 -> 0.45 m (1.5, limited to 1.4).
	await _move_both(0.075, 20)
	await _frames(10)
	var grown := behaviour.get_hold_scale()
	var shape := box.get_node("Shape") as Node3D
	var point := box.get_node("Point1") as Node3D
	var shape_scale := shape.basis.get_scale().x
	var point_scale := point.basis.get_scale().x
	var point_x := point.position.x
	# Together: 0.45 -> 0.15 m (0.5, limited to 0.6).
	await _move_both(-0.15, 30)
	await _frames(10)
	var shrunk := behaviour.get_hold_scale()
	await _drop(0)
	await _drop(1)
	var kept := behaviour.get_hold_scale()
	behaviour.reset_scale()
	var reset := [behaviour.get_hold_scale(), shape.basis.get_scale().x, point.position.x]
	print("two-hand scale: both %s, grown %.2f (shape %.2f, point %.2f at x %.3f), shrunk %.2f, "
		% [both, grown, shape_scale, point_scale, point_x, shrunk] + "kept %.2f, reset %s, "
		% [kept, reset] + "%d signals" % scales.size())
	if both != [true, true]:
		_failures.append("two-hand scale: both hands do not hold the box %s" % [both])
	elif not is_equal_approx(grown, 1.4) or not is_equal_approx(shape_scale, 1.4):
		_failures.append("two-hand scale: apart it is %.2f (shape %.2f), expected 1.40"
			% [grown, shape_scale])
	elif not is_equal_approx(point_scale, 1.0) or absf(point_x - 0.15 * 1.4) > 0.001:
		_failures.append("two-hand scale: the grab point scaled %.2f at x %.3f" % [point_scale,
			point_x])
	elif not is_equal_approx(shrunk, 0.6) or not is_equal_approx(kept, 0.6):
		_failures.append("two-hand scale: together it is %.2f, then %.2f (expected 0.60)"
			% [shrunk, kept])
	elif not is_equal_approx(reset[0], 1.0) or not is_equal_approx(reset[1], 1.0) \
			or absf(reset[2] - 0.15) > 0.001:
		_failures.append("two-hand scale: reset_scale() gives %s" % [reset])
	elif scales.is_empty():
		_failures.append("two-hand scale: no scale_changed")
	box.queue_free()
	await _frames(5)


# 4. The same swing with different throw settings.
func _test_throw() -> void:
	var plain: Array = await _swing(func(b: GXDKGrabBehaviour) -> void: b.tune_throw = false)
	var thrown: Array = []
	var doubled: Array = await _swing(func(b: GXDKGrabBehaviour) -> void:
		b.throw_velocity_scale = 2.0
		b.thrown.connect(func(l: Vector3, a: Vector3) -> void: thrown.append([l, a])))
	var limited: Array = await _swing(func(b: GXDKGrabBehaviour) -> void: b.max_throw_speed = 1.0)
	var no_spin: Array = await _swing(func(b: GXDKGrabBehaviour) -> void: b.throw_angular_scale = 0.0)
	print("throw [speed, spin]: plain %s, x2 %s, max 1 m/s %s, no spin %s; thrown %d"
		% [plain, doubled, limited, no_spin, thrown.size()])
	if plain[0] < 1.0 or plain[1] < 1.0:
		_failures.append("throw: the plain swing leaves at %.2f m/s, %.2f rad/s" % plain)
	var ratio: float = doubled[0] / maxf(plain[0], 0.001)
	if ratio < 1.6 or ratio > 2.4:
		_failures.append("throw: x2 leaves %.2f times faster" % ratio)
	if thrown.size() != 1:
		_failures.append("throw: thrown emitted %d times" % thrown.size())
	if limited[0] > 1.05:
		_failures.append("throw: max_throw_speed 1 leaves at %.2f m/s" % limited[0])
	if no_spin[1] > 0.2:
		_failures.append("throw: throw_angular_scale 0 leaves spinning at %.2f rad/s" % no_spin[1])


# Grabs a box, lifts it, swings it forward while turning the hand and lets it go during the
# swing. Returns [speed, spin, velocity, position] right after the release and the closest the
# box came to [param watch] (if any) in its flight.
func _swing(setup: Callable, watch: Node3D = null) -> Array:
	var behaviour := GXDKGrabBehaviour.new()
	setup.call(behaviour)
	var box := _make_box("Throw", BOX, TABLE + Vector3(0.15, BOX.y * 0.5, 0.1), behaviour)
	await _frames(20)
	await _grab(1, box, Vector3.ZERO)
	await _move(1, Vector3(0, 0.3, 0.1), 20)
	await _frames(10)
	# 2 m/s forward while turning at 4.7 rad/s around Y; the grip opens at frame 20.
	var pose: Transform3D = _input[1][0]
	var result: Array = []
	var closest := INF
	for i in 26 + 50:
		var t := minf(i + 1, 26) / 60.0
		_input[1][0] = Transform3D(Basis(Vector3.UP, t * 4.7) * pose.basis,
			pose.origin + Vector3(0, 0, -2.0 * t))
		if i == 20:
			_input[1][1] = 0.0
		if i == 23:
			result = [box.linear_velocity.length(), box.angular_velocity.length(),
				box.linear_velocity, box.global_position]
		if watch and i >= 20:
			closest = minf(closest, box.global_position.distance_to(watch.global_position))
		await _frames(1)
	result.append(closest)
	_input[1][0] = Transform3D(Basis(), IDLE[1])
	await _frames(20)
	box.queue_free()
	await _frames(5)
	return result


# 5. Throw help (fork issue #36): a target 12 degrees off the throw, then one 30 degrees off.
func _test_throw_help() -> void:
	var target := Node3D.new()
	target.add_to_group(&"gxdk_test_target")
	add_child(target)
	target.global_position = Vector3(0, -50, 0)
	var fast := func(b: GXDKGrabBehaviour) -> void: b.throw_velocity_scale = 3.0
	var plain: Array = await _swing(fast)
	# 1.5 m away along the throw turned 12 degrees around Y, 0.3 m lower.
	var velocity: Vector3 = plain[2]
	var flat := Vector3(velocity.x, 0, velocity.z).normalized()
	var start: Vector3 = plain[3]
	target.global_position = start + flat.rotated(Vector3.UP, deg_to_rad(12.0)) * 1.5 \
		+ Vector3(0, -0.3, 0)
	var missed: Array = await _swing(fast, target)
	var helped_to: Array = []
	var with_help := func(b: GXDKGrabBehaviour) -> void:
		fast.call(b)
		b.throw_help_group = &"gxdk_test_target"
		b.throw_helped.connect(func(t: Node3D) -> void: helped_to.append(t))
	var with_half := func(b: GXDKGrabBehaviour) -> void:
		fast.call(b)
		b.throw_help_group = &"gxdk_test_target"
		b.throw_help_strength = 0.5
	var helped: Array = await _swing(with_help, target)
	var half: Array = await _swing(with_half, target)
	target.global_position = start + flat.rotated(Vector3.UP, deg_to_rad(30.0)) * 1.5
	var outside: Array = await _swing(with_help)
	var turned := rad_to_deg((outside[2] as Vector3).angle_to(velocity))
	print("throw help: %.2f m/s; closest to the target: plain %.3f m, helped %.3f m, half %.3f m; "
		% [plain[0], missed[4], helped[4], half[4]] + "30 degrees off turned %.1f degrees; "
		% turned + "helped %d times" % helped_to.size())
	if helped[4] > 0.15 or missed[4] < helped[4] + 0.1:
		_failures.append("throw help: closest %.3f m helped, %.3f m plain" % [helped[4],
			missed[4]])
	if half[4] <= helped[4] or half[4] >= missed[4]:
		_failures.append("throw help: strength 0.5 passes at %.3f m (helped %.3f, plain %.3f)"
			% [half[4], helped[4], missed[4]])
	if turned > 2.0:
		_failures.append("throw help: a target 30 degrees off turned the throw %.1f degrees" % turned)
	if helped_to != [target]:
		_failures.append("throw help: throw_helped gave %s" % [helped_to])
	target.queue_free()


# 6. A box held at range with its Y locked.
func _test_long_reach() -> void:
	var hand := _pickups[1].get_parent()
	var reach := GXDKLongReach.new()
	hand.add_child(reach)
	var pose := Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), Vector3(0.25, 1.2, -0.1))
	_input[1][0] = pose
	await _frames(20)
	var ray := -reach.global_basis.z.normalized()
	var center := reach.global_position + ray * 2.0
	Bench.add_box(self, Vector3(center.x, (center.y - 0.05) * 0.5, center.z),
		Vector3(0.15, center.y - 0.05, 0.15), Color(0.5, 0.45, 0.4))
	var behaviour := GXDKGrabBehaviour.new()
	behaviour.lock_position = GXDKGrabBehaviour.Axis.Y
	var box := _make_box("Far", Vector3(0.1, 0.1, 0.1), center, behaviour)
	var reachable := GXDKReachable.new()
	reachable.mode = GXDKReachable.Mode.HOLD_AT_RANGE
	box.add_child(reachable)
	await _frames(20)
	var idle_before := behaviour.is_physics_processing()
	var start := box.global_position
	_input[1][1] = 1.0
	await _frames(10)
	var reaching := reach.get_reached() == box and behaviour.is_held()
	var processing_held := behaviour.is_physics_processing()
	for i in 20:
		_input[1][0] = Transform3D(pose.basis, pose.origin + Vector3(0.1, 0.2, 0) * (i + 1) / 20.0)
		await _frames(1)
	await _frames(40)
	var moved := box.global_position - start
	_input[1][1] = 0.0
	await _frames(10)
	var processing_after := behaviour.is_physics_processing()
	print("long reach: reaching %s, moved %v; processing before %s, held %s, after %s"
		% [reaching, moved, idle_before, processing_held, processing_after])
	if idle_before or not processing_held or processing_after:
		_failures.append("long reach: physics processing before %s, held %s, after %s"
			% [idle_before, processing_held, processing_after])
	if not reaching:
		_failures.append("long reach: the box is not held at range")
	elif absf(moved.y) > 0.03 or moved.x < 0.05:
		_failures.append("long reach: the box moved %v (expected some x, y 0)" % moved)
	box.queue_free()
	reach.queue_free()
	_input[1][0] = Transform3D(Basis(), IDLE[1])
	await _frames(10)


# 7. Physics processing only while something has the body; grab, drop, grab and drop again.
func _test_processing() -> void:
	var behaviour := GXDKGrabBehaviour.new()
	var thrown: Array[Vector3] = []
	behaviour.thrown.connect(func(l: Vector3, _a: Vector3) -> void: thrown.append(l))
	var box := _make_box("Idle", BOX, TABLE + Vector3(0.15, BOX.y * 0.5, 0.1), behaviour)
	await _frames(1)
	# The first tick switches it off: nothing holds the box.
	var states: Array[bool] = [behaviour.is_physics_processing()]
	await _frames(20)
	states.append(behaviour.is_physics_processing())
	for _i in 2:
		await _grab(1, box, Vector3.ZERO)
		states.append(behaviour.is_physics_processing() and behaviour.is_held())
		await _move(1, Vector3(0, 0.15, 0), 15)
		await _drop(1)
		states.append(behaviour.is_physics_processing() or behaviour.is_held())
	print("processing: first frame %s, idle %s, held %s, dropped %s, held again %s, dropped %s; "
		% states + "thrown %d" % thrown.size())
	if states != [false, false, true, false, true, false]:
		_failures.append("processing: physics processing (held) %s, expected off, off, on, off, "
			% [states] + "on, off")
	if thrown.size() != 2:
		_failures.append("processing: thrown emitted %d times in two releases" % thrown.size())
	box.queue_free()
	await _frames(5)


# A box of [param size] centred at [param center], with [param behaviour] and a grab point per
# hand on its front face (15 cm to each side of the centre on a long box).
func _make_box(box_name: String, size: Vector3, center: Vector3,
		behaviour: GXDKGrabBehaviour) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = box_name
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mesh := Bench.box_mesh(size, Color(0.3, 0.5, 0.8))
	mesh.name = "Mesh"
	body.add_child(mesh)
	var offset := 0.15 if size.x > 0.3 else 0.0
	for side in 2:
		var point := GXDKGrabPoint.new()
		point.name = "Point%d" % side
		point.left_hand = side == 0
		point.right_hand = side == 1
		point.transform = Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP, side),
			Vector3(offset * (1 if side == 1 else -1), 0, size.z * 0.5 + 0.045))
		body.add_child(point)
	body.add_child(behaviour)
	add_child(body)
	body.global_position = center
	return body


# Takes hand [param side] in front of [param box] at [param local] from its centre (palm towards
# it) and presses the grip.
func _grab(side: int, box: Node3D, local: Vector3) -> void:
	var front := box.global_position + local + Vector3(0, 0, 0.1 * 0.5 + 0.045)
	var pose := Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP, side), front)
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	_input[side][0] = far
	await _frames(20)
	for i in 20:
		_input[side][0] = far.interpolate_with(pose, (i + 1) / 20.0)
		await _frames(1)
	await _frames(10)
	_input[side][1] = 1.0
	await _frames(25)


# Moves hand [param side] by [param offset] in [param frames] frames.
func _move(side: int, offset: Vector3, frames: int) -> void:
	var pose: Transform3D = _input[side][0]
	for i in frames:
		_input[side][0] = Transform3D(pose.basis, pose.origin + offset * (i + 1) / frames)
		await _frames(1)


# Moves both hands apart (or together, negative) by [param each] along X.
func _move_both(each: float, frames: int) -> void:
	var poses: Array[Transform3D] = [_input[0][0], _input[1][0]]
	for i in frames:
		var t := (i + 1) / float(frames)
		_input[0][0] = Transform3D(poses[0].basis, poses[0].origin + Vector3(-each * t, 0, 0))
		_input[1][0] = Transform3D(poses[1].basis, poses[1].origin + Vector3(each * t, 0, 0))
		await _frames(1)


# Releases the grip and moves hand [param side] away.
func _drop(side: int) -> void:
	_input[side][1] = 0.0
	await _frames(5)
	var pose: Transform3D = _input[side][0]
	_input[side][0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.1, 0.25))
	await _frames(30)
	_input[side][0] = Transform3D(Basis(), IDLE[side])
	await _frames(10)


func _frames(frames: int) -> void:
	await Bench.physics_frames(get_tree(), frames, _apply_input)


# Keeps the simulated controllers' poses and inputs.
func _apply_input() -> void:
	for side in 2:
		Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
		_trackers[side].set_input(&"grip", _input[side][1])
		_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)
