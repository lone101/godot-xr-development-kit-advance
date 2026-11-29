#-------------------------------------------------------------------------------
# test_held_action.gd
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

## Headless test of [GXDKHeldAction] (fork issue #18) with the GXDK hands and fake controllers.[br]
## 1. As a child of the right [GXDKPickup]: the trigger without holding anything sends nothing;
## holding a box, pressing and releasing the trigger calls [code]_xr_held_action[/code] and emits
## [signal GXDKHeldAction.pressed] and [signal GXDKHeldAction.released] once each, and
## [code]_xr_held_action_value[/code] gets the analog value; dropping the box with the trigger
## pressed sends the release; grabbing with the trigger already pressed does not count until it is
## released and pressed again.[br]
## 2. One node outside the hands serves both: each hand holds its own box and the trigger of each
## reaches only its box, with its own pickup.
## Usage: [code]res://tests/test_held_action.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

## Centre of the table's top face.
const TABLE := Vector3(0.1, 0.75, -0.45)
const BOX := Vector3(0.1, 0.12, 0.1)
const IDLE := [Vector3(-0.15, 1.0, -0.1), Vector3(0.25, 1.0, -0.1)]


## Box that records what [GXDKHeldAction] sends it.
class HeldBox:
	extends RigidBody3D

	var events: Array = []
	var last_value := -1.0
	var value_pickup: GXDKPickup

	func _xr_held_action(pickup: GXDKPickup, is_pressed: bool) -> void:
		events.append([pickup, is_pressed])

	func _xr_held_action_value(pickup: GXDKPickup, value: float) -> void:
		last_value = value
		value_pickup = pickup


var _trackers: Array[XRControllerTracker] = []
var _origin: Node3D
var _pickups: Array[GXDKPickup] = []
var _signals: Array = []
var _failures: Array[String] = []
# Per side: [pose, grip, trigger].
var _input := [[Transform3D(), 0.0, 0.0], [Transform3D(), 0.0, 0.0]]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(1.0, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	for side in 2:
		var hand := player.get_node("XROrigin3D/%sCollisionHand" % ["Left", "Right"][side])
		var pickup := GXDKPickup.new()
		pickup.name = "GXDKPickup"
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		hand.add_child(pickup)
		_pickups.append(pickup)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
		_input[side][0] = Transform3D(Basis(), IDLE[side])
	await _frames(30)
	await _test_child()
	await _test_shared()
	Bench.finish(get_tree(), "held_action", _failures)


# 1. A GXDKHeldAction child of the right pickup.
func _test_child() -> void:
	var held := GXDKHeldAction.new()
	_pickups[1].add_child(held)
	_listen(held)
	var box := _make_box(TABLE + Vector3(0.15, 0, 0), 1)
	# Trigger without holding anything.
	await _trigger(1, 1.0, 10)
	await _trigger(1, 0.0, 10)
	_expect(box, [], "trigger without holding")
	await _grab(1, box)
	if _pickups[1].get_picked_up() != box:
		_failures.append("child: the right hand does not grab the box")
		return
	# Half pressed: only the value.
	await _trigger(1, 0.5, 5)
	if not is_equal_approx(box.last_value, 0.5) or box.value_pickup != _pickups[1]:
		_failures.append("child: the analog value is %.2f (expected 0.50)" % box.last_value)
	if not is_equal_approx(held.get_value(_pickups[1]), 0.5):
		_failures.append("child: get_value() gives %.2f" % held.get_value(_pickups[1]))
	_expect(box, [], "half pressed")
	await _trigger(1, 1.0, 5)
	if not held.is_pressed(_pickups[1]):
		_failures.append("child: is_pressed() is false with the trigger pressed")
	await _trigger(1, 0.0, 5)
	_expect(box, [[_pickups[1], true], [_pickups[1], false]], "press and release")
	# Drop the box with the trigger pressed: the release arrives.
	await _trigger(1, 1.0, 5)
	await _drop(1)
	_expect(box, [[_pickups[1], true], [_pickups[1], false]], "drop while pressed")
	await _trigger(1, 0.0, 5)
	# Grab with the trigger already pressed: nothing until it is released and pressed again.
	_input[1][2] = 1.0
	await _grab(1, box)
	_expect(box, [], "grab with the trigger pressed")
	await _trigger(1, 0.0, 5)
	await _trigger(1, 1.0, 5)
	_expect(box, [[_pickups[1], true]], "grab pressed, release and press again")
	await _trigger(1, 0.0, 5)
	await _drop(1)
	print("child: %d signals" % _signals.size())
	held.queue_free()
	box.queue_free()
	await _frames(5)


# 2. One GXDKHeldAction outside the hands, for both.
func _test_shared() -> void:
	var held := GXDKHeldAction.new()
	add_child(held)
	_listen(held)
	var boxes: Array[HeldBox] = [_make_box(TABLE + Vector3(-0.2, 0, 0), 0),
		_make_box(TABLE + Vector3(0.2, 0, 0), 1)]
	for side in 2:
		await _grab(side, boxes[side])
		if _pickups[side].get_picked_up() != boxes[side]:
			_failures.append("shared: hand %d does not grab its box" % side)
			return
	boxes[0].events.clear()
	boxes[1].events.clear()
	await _trigger(0, 1.0, 5)
	await _trigger(0, 0.0, 5)
	_expect(boxes[0], [[_pickups[0], true], [_pickups[0], false]], "shared, left trigger")
	_expect(boxes[1], [], "shared, right box with the left trigger")
	await _trigger(1, 1.0, 5)
	_expect(boxes[1], [[_pickups[1], true]], "shared, right trigger")
	_expect(boxes[0], [], "shared, left box with the right trigger")
	await _trigger(1, 0.0, 5)
	boxes[1].events.clear()
	print("shared: %d signals" % _signals.size())
	# Dropped before quitting: GXDKPickup._exit_tree() drops what it holds outside the tree.
	await _drop(0)
	await _drop(1)


func _listen(held: GXDKHeldAction) -> void:
	_signals.clear()
	held.pressed.connect(func(p: GXDKPickup, w: PhysicsBody3D) -> void:
		_signals.append([p, w, true]))
	held.released.connect(func(p: GXDKPickup, w: PhysicsBody3D) -> void:
		_signals.append([p, w, false]))


# Compares the events the box got with [param expected] (and the same in the signals), and clears
# them.
func _expect(box: HeldBox, expected: Array, label: String) -> void:
	var got := box.events.duplicate()
	var from_signals := _signals.filter(func(s: Array) -> bool: return s[1] == box) \
		.map(func(s: Array) -> Array: return [s[0], s[2]])
	print("%s: %s" % [label, _describe(got)])
	if got != expected:
		_failures.append("%s: the box got %s, expected %s" % [label, _describe(got),
			_describe(expected)])
	if from_signals != expected:
		_failures.append("%s: the signals are %s, expected %s" % [label, _describe(from_signals),
			_describe(expected)])
	box.events.clear()
	_signals = _signals.filter(func(s: Array) -> bool: return s[1] != box)


func _describe(events: Array) -> String:
	var out: Array[String] = []
	for e: Array in events:
		out.append("%s %s" % ["L" if e[0] == _pickups[0] else "R",
			"press" if e[1] else "release"])
	return "[%s]" % ", ".join(out)


func _make_box(center: Vector3, side: int) -> HeldBox:
	var body := HeldBox.new()
	body.name = "Box%d" % side
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BOX
	cs.shape = shape
	cs.position.y = BOX.y * 0.5
	body.add_child(cs)
	var mesh := Bench.box_mesh(BOX, Color(0.3, 0.5, 0.8))
	mesh.position.y = BOX.y * 0.5
	body.add_child(mesh)
	var point := GXDKGrabPoint.new()
	point.name = "GrabPoint"
	point.left_hand = side == 0
	point.right_hand = side == 1
	point.transform = Transform3D(_palm_toward(side, Vector3.FORWARD, Vector3.UP),
		Vector3(0, BOX.y * 0.5, BOX.z * 0.5 + 0.045))
	body.add_child(point)
	add_child(body)
	body.global_position = center
	return body


# Takes hand [param side] in front of [param box] (palm towards it) and presses the grip; then it
# lifts it 5 cm.
func _grab(side: int, box: Node3D) -> void:
	var center := box.global_position + Vector3(0, BOX.y * 0.5, 0)
	var pose := Transform3D(_palm_toward(side, Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX.z * 0.5 + 0.045))
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	_input[side][0] = far
	await _frames(20)
	for i in 20:
		_input[side][0] = far.interpolate_with(pose, (i + 1) / 20.0)
		await _frames(1)
	await _frames(10)
	_input[side][1] = 1.0
	await _frames(25)
	_input[side][0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.05, 0))
	await _frames(15)


# Releases the grip and moves hand [param side] away.
func _drop(side: int) -> void:
	_input[side][1] = 0.0
	await _frames(5)
	var pose: Transform3D = _input[side][0]
	_input[side][0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.1, 0.25))
	await _frames(30)


func _trigger(side: int, value: float, frames: int) -> void:
	_input[side][2] = value
	await _frames(frames)


# Palm (-X on the right hand, +X on the left) towards [param dir].
func _palm_toward(side: int, dir: Vector3, up: Vector3) -> Basis:
	var x := -dir.normalized() if side == 1 else dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


func _frames(frames: int) -> void:
	for i in frames:
		for side in 2:
			Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
			_trackers[side].set_input(&"grip", _input[side][1])
			_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)
			_trackers[side].set_input(&"trigger", _input[side][2])
			_trackers[side].set_input(&"trigger_click", _input[side][2] > 0.5)
		await get_tree().physics_frame
