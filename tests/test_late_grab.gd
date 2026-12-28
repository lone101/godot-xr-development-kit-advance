#-------------------------------------------------------------------------------
# test_late_grab.gd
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

## Headless test of [member GXDKPickup.late_grab_time] (fork issue #112, patch P62), with the GXDK
## right hand and a fake controller: the hand closes 45 cm above the object, waits and only then
## goes to it, still closed.[br]
## - Default (0.2 s), on a [StaticBody3D], a [RigidBody3D] and a [GXDKHandle] of a door: 0.1 s late
##   grabs, 0.4 s late does not (although the object is in reach); opening lets go and it does not
##   grab again;[br]
## - 0.0: 0.1 s late does not grab, closing in reach does;[br]
## - nothing is grabbed again after [method GXDKPickup.drop_held_object] with the hand still
##   closed, after a throw, nor after a handle lets go by [member GXDKHandle.release_distance];
## [br]
## - with a [GXDKHandFocus] locked on the pointer (the pickup off), the window ends;
##   [method GXDKPickup.cancel_late_grab] ends it too;[br]
## - toggled by the keyboard's [member GXDKPickup.grab_action], a late grab and a second press
##   that lets go.[br]
## Usage: [code]res://tests/test_late_grab.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const AT := Vector3(0.2, 1.0, -0.45)
const SIZE := Vector3(0.08, 0.08, 0.08)
## How far above the object the hand closes (out of the pickup's reach).
const FAR := Vector3(0.0, 0.45, 0.0)

var _tracker: XRControllerTracker
var _origin: Node3D
var _hand: GXDKCollisionHand
var _pickup: GXDKPickup
var _focus: GXDKHandFocus
var _failures: Array[String] = []
var _pose := Transform3D()
var _grip := 0.0
var _picks := 0
var _drops := 0


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	_hand = player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	_pickup = GXDKPickup.new()
	_pickup.name = "GXDKPickup"
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(_pickup)
	_focus = GXDKHandFocus.new()
	_hand.add_child(_focus)
	_pickup.picked_up.connect(func(_by: GXDKPickup, _what: PhysicsBody3D) -> void: _picks += 1)
	_pickup.dropped.connect(func(_by: GXDKPickup, _what: PhysicsBody3D) -> void: _drops += 1)
	_pose = Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP),
		AT + Vector3(0, 0, SIZE.z * 0.5 + 0.045))
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_tracker = Bench.add_controller_tracker(1)
	_pose = _near().translated(FAR)
	await _frames(30)

	if not is_equal_approx(_late_time(), 0.2):
		_failures.append("late_grab_time is %s by default instead of 0.2" % _late_time())
	await _test_body(_make_static(), "static body")
	await _test_body(_make_rigid(), "rigid body")
	await _test_body(_make_door(), "door handle")
	await _test_disabled_late_grab()
	await _test_no_regrab()
	await _test_handle_release()
	await _test_other_functions()
	await _test_toggle()
	Bench.finish(get_tree(), "late_grab", _failures)


## Default time on [param body] ([param root] is freed at the end).
func _test_body(root: Node3D, label: String) -> void:
	var body := _body_of(root)
	await _late_approach(0.1)
	_expect(label + ", 0.1 s late", body, true)
	_picks = 0
	await _open_and_leave()
	_expect(label + ", opened", null, false)
	if _picks != 0:
		_failures.append("%s: grabbed again after opening" % label)
	# The hand may have pushed the loose box while leaving: back to where it was.
	if body is RigidBody3D:
		body.global_transform = Transform3D(Basis(), AT)
		(body as RigidBody3D).linear_velocity = Vector3.ZERO
		(body as RigidBody3D).angular_velocity = Vector3.ZERO
		await _frames(5)
	await _late_approach(0.4)
	if _pickup.get_closest_body() != body:
		_failures.append("%s, 0.4 s late: the hand does not reach it" % label)
	_expect(label + ", 0.4 s late", body, false)
	await _open_and_leave()
	await _free(root)


## [code]late_grab_time = 0.0[/code]: as before.
func _test_disabled_late_grab() -> void:
	var body := _make_static()
	_set_late_time(0.0)
	await _late_approach(0.1)
	_expect("0.0, 0.1 s late", body, false)
	await _open_and_leave()
	# In reach when it closes: grabbed as always.
	await _move(_near(), 3)
	await _frames(20)
	_grip = 1.0
	await _frames(10)
	_expect("0.0, closing in reach", body, true)
	await _open_and_leave()
	_set_late_time(0.2)
	await _free(body)


## Dropped from code with the hand closed, or thrown: not grabbed again.
func _test_no_regrab() -> void:
	var body := _make_rigid()
	await _late_approach(0.05)
	_expect("before the drop", body, true)
	_picks = 0
	_pickup.drop_held_object()
	await _frames(40)
	_expect("dropped from code", body, false)
	if _pickup.get_closest_body() != body or _picks != 0:
		_failures.append("dropped from code: in reach %s, grabbed again %d times"
			% [_pickup.get_closest_body() == body, _picks])
	await _open_and_leave()
	# Grabbed late and thrown at once, within what was left of the window.
	await _move(_near().translated(FAR), 3)
	_grip = 1.0
	await _frames(2)
	await _move(_near(), 2)
	await _frames(1)
	_picks = 0
	_grip = 0.0
	await _frames(30)
	_expect("thrown", body, false)
	if _picks > 1:
		_failures.append("thrown: grabbed %d times" % _picks)
	await _open_and_leave()
	await _free(body)


## A handle that lets go because the hand went too far is not taken again while it stays closed.
func _test_handle_release() -> void:
	var door := _make_door()
	var handle := _body_of(door) as GXDKHandle
	await _late_approach(0.1)
	_expect("handle before pulling away", handle, true)
	_drops = 0
	_picks = 0
	await _move(_near().translated(Vector3(0, 0.6, 0.3)), 20)
	await _frames(20)
	_expect("handle pulled away", handle, false)
	await _move(_near(), 20)
	await _frames(20)
	_expect("handle, back with the hand closed", handle, false)
	if _drops != 1 or _picks != 0:
		_failures.append("handle: %d drops and %d grabs after pulling away" % [_drops, _picks])
	await _open_and_leave()
	await _free(door)


## Another function takes the grip: the pickup off by [GXDKHandFocus], or the game's call.
func _test_other_functions() -> void:
	var body := _make_static()
	_focus.lock_to(GXDKHandFocus.Function.POINTER)
	_grip = 1.0
	await _frames(3)
	_focus.unlock()
	await _move(_near(), 3)
	await _frames(20)
	_expect("closed while the focus had the pickup off", body, false)
	await _open_and_leave()

	_grip = 1.0
	await _frames(3)
	if _pickup.has_method("cancel_late_grab"):
		_pickup.call("cancel_late_grab")
	else:
		_failures.append("there is no cancel_late_grab()")
	await _move(_near(), 3)
	await _frames(20)
	_expect("cancel_late_grab()", body, false)
	await _open_and_leave()

	# And the focus gives the pickup its hand as usual afterwards.
	await _late_approach(0.1)
	_expect("after the focus", body, true)
	await _open_and_leave()
	await _free(body)


## Toggle, with the [member GXDKPickup.grab_action] of the keyboard: the late grab holds with
## the key let go and a second press drops.
func _test_toggle() -> void:
	var body := _make_static()
	if not InputMap.has_action(_pickup.grab_action):
		InputMap.add_action(_pickup.grab_action)
	await _press_action()
	await _move(_near(), 3)
	await _frames(10)
	_expect("toggle, late", body, true)
	await _press_action()
	await _frames(20)
	_expect("toggle, second press", body, false)
	await _open_and_leave()
	await _free(body)


func _press_action() -> void:
	Input.action_press(_pickup.grab_action)
	await _frames(2)
	Input.action_release(_pickup.grab_action)
	await _frames(1)


## Closes the hand far away, waits [param seconds] and goes to the object, still closed.
func _late_approach(seconds: float) -> void:
	_grip = 1.0
	await _frames(Bench.seconds_to_frames(seconds))
	await _move(_near(), 3)
	await _frames(20)


func _open_and_leave() -> void:
	_grip = 0.0
	await _frames(5)
	await _move(_near().translated(FAR), 3)
	await _frames(30)


func _near() -> Transform3D:
	return Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP),
		AT + Vector3(0, 0, SIZE.z * 0.5 + 0.045))


func _move(to: Transform3D, frames: int) -> void:
	var from := _pose
	for i in frames:
		_pose = from.interpolate_with(to, (i + 1.0) / frames)
		await _frames(1)


func _expect(label: String, body: PhysicsBody3D, held: bool) -> void:
	var now := _pickup.get_picked_up()
	print("%-42s held %s" % [label + ":", now.name if now else &"nothing"])
	if held and now != body:
		_failures.append("%s: not grabbed" % label)
	elif not held and now != null:
		_failures.append("%s: grabbed" % label)


func _late_time() -> float:
	var value: Variant = _pickup.get(&"late_grab_time")
	return value if value is float else -1.0


func _set_late_time(value: float) -> void:
	_pickup.set(&"late_grab_time", value)


func _body_of(root: Node3D) -> PhysicsBody3D:
	if root is PhysicsBody3D:
		return root
	return root.find_children("*", "GXDKHandle", true, false)[0]


func _free(node: Node) -> void:
	node.queue_free()
	await _frames(5)


func _make_static() -> StaticBody3D:
	var body := Bench.add_box(self, AT, SIZE, Color(0.4, 0.6, 0.4))
	body.name = "Block"
	body.collision_layer = 3
	return body


func _make_rigid() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.gravity_scale = 0.0
	body.linear_damp = 4.0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = SIZE
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(SIZE, Color(0.3, 0.5, 0.8)))
	add_child(body)
	body.global_position = AT
	return body


# A hinged door with its handle where the hand goes.
func _make_door() -> GXDKHandleJoint:
	var door := GXDKHandleJoint.new()
	door.name = "Door"
	door.motion = GXDKHandleJoint.Motion.HINGE
	door.axis = Vector3.UP
	door.min_value = 0.0
	door.max_value = 90.0
	door.position = AT + Vector3(-0.6, 0, 0)
	var handle := GXDKHandle.new()
	handle.name = "Handle"
	handle.palm_normal = Vector3.BACK
	handle.bar_axis = Vector3.UP
	handle.position = Vector3(0.6, 0, 0)
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	handle.add_child(cs)
	door.add_child(handle)
	add_child(door)
	return door


## Waits [param n] physics frames keeping the controller's pose and grip.
func _frames(n: int) -> void:
	for i in n:
		Bench.set_grip_pose(_tracker, _origin, _pose)
		_tracker.set_input(&"grip", _grip)
		_tracker.set_input(&"grip_click", _grip > 0.5)
		await get_tree().physics_frame
