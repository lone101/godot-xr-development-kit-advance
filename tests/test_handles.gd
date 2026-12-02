#-------------------------------------------------------------------------------
# test_handles.gd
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

## Headless test of [GXDKHandle] and [GXDKHandleJoint] with [GXDKDesktopSimulator]: a door
## (hinge), a drawer (rail), a spring lever and a rotary knob, made with primitives.
## For each one, the right hand approaches the handle, grabs it, moves the piece to its limit (or
## the knob with the wrist) and releases it. It checks that the piece reaches the limit and does not
## go past it, that the hand stays on the handle while the piece moves, that it lets go by itself
## when moving away ([member GXDKHandle.release_distance]), that the lever springs back and that the
## player does not move: neither when pulling a locked drawer (GXDK would take it as a handhold to
## climb) nor with the rest. It is repeated with the GXDK player (GXDK hands) and with the avatar's
## in [code]IK_ARMS[/code] (fitting with [method GXDKAvatarCollisionHand.attach_palm_to]).
## The door also has a door handle ([member GXDKHandle.turn_node]) that turns when grabbed and
## turns back when released, and it opens and closes with the trigger with the hand next to the
## handle ([member GXDKHandle.press_action]); arriving with the trigger already pressed does not
## count.
## Before that, a slider stepped towards its limits in steps below [code]is_equal_approx()[/code]
## must report each limit once.
## Finally, as a control, it grabs a plain [StaticBody3D] and measures how much GXDK moves the
## player.
## Usage: [code]res://tests/test_handles.tscn -- [mode -1|0|1] [folder][/code]
## (mode 0: GXDK player; 1: avatar with arms; -1: both).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const RIGHT := GXDKDesktopSimulator.RIGHT
## Layers 2 and 19 on the pickup, like a game with handles.
const PICKUP_MASK := GXDKPhysicsLayers.PICKUP_MASK
## From the centre of the handle (4 cm sphere) to where the controller goes to grab it.
const GRAB_GAP := 0.085
## Maximum error of the palm against its place on the handle.
const MAX_PALM_ERROR := 0.02
## The most the player can move when pulling the handles.
const MAX_PLAYER_SHIFT := 0.03

var _sim: GXDKDesktopSimulator
var _player: Node3D
var _pickup: GXDKPickup
var _hand: GXDKCollisionHand
var _label := ""
var _folder := ""
var _door: GXDKHandleJoint
var _drawer: GXDKHandleJoint
var _lever: GXDKHandleJoint
var _knob: GXDKHandleJoint
var _point_handle: GXDKHandle
var _grab_point: GXDKGrabPoint
var _limits: Array = []
var _released: Array = []
var _failures: Array[String] = []


func _ready() -> void:
	var mode := Bench.arg_int(0, -1)
	_folder = Bench.arg_str(1, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	_build_props()
	_check_small_steps_to_limit()
	var modes := [0, 1] if mode < 0 else [mode]
	for m: int in modes:
		await _run_with_player(m)
	await _check_static_control()
	Bench.finish(get_tree(), "handles", _failures)


#region Stage
func _build_props() -> void:
	# 0.8 m door with the hinge on the left; opens 90° outwards (pushing).
	_door = _make_joint("Door", Vector3(-0.6, 0, -0.7), GXDKHandleJoint.Motion.HINGE,
		Vector3.UP, 0.0, 90.0)
	_add_panel(_door, Vector3(0.4, 1.0, 0), Vector3(0.8, 2.0, 0.04), Color(0.75, 0.7, 0.6))
	var door_handle := _add_handle(_door, Vector3(0.72, 1.0, 0.05), Vector3.BACK, Vector3.UP)
	# Door handle: the handle mesh turns 40° about Z when grabbed.
	door_handle.turn_node = door_handle.find_children("*", "MeshInstance3D", false, false)[0]
	door_handle.turn_axis = Vector3.BACK
	door_handle.turn_degrees = -40.0
	door_handle.press_radius = 0.15
	# Drawer that slides 35 cm towards the player, with a horizontal bar pull.
	_drawer = _make_joint("Drawer", Vector3(0.7, 0.8, -0.55), GXDKHandleJoint.Motion.SLIDER,
		Vector3.BACK, 0.0, 0.35)
	_add_panel(_drawer, Vector3(0, 0, -0.2), Vector3(0.4, 0.15, 0.4), Color(0.55, 0.42, 0.3))
	_add_handle(_drawer, Vector3(0, 0, 0.05), Vector3.BACK, Vector3.RIGHT)
	# 30 cm lever that turns ±45° towards the player and springs back to 0.
	_lever = _make_joint("Lever", Vector3(-0.5, 0.9, -0.45), GXDKHandleJoint.Motion.HINGE,
		Vector3.RIGHT, -45.0, 45.0)
	_lever.return_speed = 120.0
	_add_panel(_lever, Vector3(0, 0.15, 0), Vector3(0.03, 0.3, 0.03), Color(0.3, 0.3, 0.32))
	_add_handle(_lever, Vector3(0, 0.3, 0), Vector3.BACK, Vector3.ZERO)
	# Rotary knob on a wall, from 0 to 180° turning the wrist.
	_knob = _make_joint("Knob", Vector3(0.75, 1.3, -0.6), GXDKHandleJoint.Motion.TWIST,
		Vector3.BACK, 0.0, 180.0)
	_add_handle(_knob, Vector3(0, 0, 0.04), Vector3.BACK, Vector3.ZERO)
	# Fixed handhold with a GXDKGrabPoint child (no joint, no palm_normal): the point rules.
	# It sticks out of a wall (layer 1) that holds the physical hand back.
	_point_handle = _add_handle(self, Vector3(0.0, 1.45, -0.45), Vector3.ZERO, Vector3.ZERO)
	_point_handle.name = "PointHandle"
	Bench.add_box(self, Vector3(0.0, 1.45, -0.5), Vector3(0.25, 0.25, 0.06),
		Color(0.5, 0.5, 0.55))
	_grab_point = GXDKGrabPoint.new()
	_grab_point.name = "GrabPoint"
	_grab_point.left_hand = false
	# Pickup pose on the point: palm (-X) towards the handle, 6 cm in front of it, tilted 20°.
	var point_basis := Basis(Vector3.BACK, deg_to_rad(20.0)) \
		* _approach_pose(Vector3.ZERO, Vector3.BACK).basis
	_grab_point.transform = Transform3D(point_basis, Vector3(0.01, 0.0, 0.06))
	_point_handle.add_child(_grab_point)
	for j: GXDKHandleJoint in [_door, _drawer, _lever, _knob]:
		j.limit_reached.connect(func(is_max: bool) -> void: _limits.append([j, is_max]))
		j.released.connect(func(_h: GXDKHandle, _p: GXDKPickup) -> void: _released.append(j))


func _make_joint(joint_name: String, pos: Vector3, motion: GXDKHandleJoint.Motion,
		axis: Vector3, lo: float, hi: float) -> GXDKHandleJoint:
	var j := GXDKHandleJoint.new()
	j.name = joint_name
	j.motion = motion
	j.axis = axis
	j.min_value = lo
	j.max_value = hi
	j.position = pos
	add_child(j)
	return j


# Leaf, box or arm: an AnimatableBody3D on layer 1 (not grabbable) with its mesh.
func _add_panel(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(size, color))
	body.position = pos
	parent.add_child(body)


func _add_handle(parent: Node3D, pos: Vector3, normal: Vector3, bar: Vector3) -> GXDKHandle:
	var h := GXDKHandle.new()
	h.name = "Handle"
	h.palm_normal = normal
	h.bar_axis = bar
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	h.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.025
	mesh.height = 0.05
	mi.mesh = mesh
	h.add_child(mi)
	h.position = pos
	parent.add_child(h)
	return h
#endregion


#region Player
func _run_with_player(mode: int) -> void:
	_label = "gxdk" if mode == 0 else "avatar"
	if mode == 0:
		_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Node3D
	else:
		_player = Bench.make_player(1)
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	_pickup = GXDKPickup.new()
	_pickup.name = "GXDKPickup"
	_pickup.collision_mask = PICKUP_MASK
	_hand.add_child(_pickup)
	add_child(_player)
	_sim.reset_hands()
	await _physics(30)
	print("== %s (%s)" % [_label, _hand.get_script().get_global_name()])
	var start := _player.global_position
	await _check_locked_drawer()
	await _check_door()
	await _check_door_press()
	await _check_drawer()
	await _check_lever()
	await _check_knob()
	await _check_grab_point()
	var shift := _player.global_position.distance_to(start)
	print("%s: the player moved %.3f m in total" % [_label, shift])
	if shift > MAX_PLAYER_SHIFT:
		_fail("the player moves %.3f m when using the handles" % shift)
	await _check_climb_locked()
	for j: GXDKHandleJoint in [_door, _drawer, _lever, _knob]:
		j.value = 0.0
	_player.queue_free()
	await _physics(30)
#endregion


#region Checks
func _check_locked_drawer() -> void:
	_drawer.locked = true
	var handle := _handle_of(_drawer)
	var pose := await _grab(handle)
	if pose == Transform3D():
		_drawer.locked = false
		return
	var p0 := _player.global_position
	await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2)), 25)
	var shift := _player.global_position.distance_to(p0)
	print("%s locked drawer: value %.3f, player moved %.3f m" % [_label, _drawer.value,
		shift])
	if not is_zero_approx(_drawer.value):
		_fail("the locked drawer moves (%.3f)" % _drawer.value)
	if shift > 0.01:
		_fail("pulling the locked drawer moves the player %.3f m (climbs)" % shift)
	# Unlocked with the hand still on the handle: it does not jump to where the hand is.
	_drawer.locked = false
	await _physics(5)
	if not is_zero_approx(_drawer.value):
		_fail("the drawer jumps to %.3f m when unlocked with the hand on the handle" % _drawer.value)
	await _release()
	_drawer.value = 0.0


func _check_door() -> void:
	var handle := _handle_of(_door)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	_limits.clear()
	var lever := absf(handle.turn_node.rotation_degrees.z)
	if absf(lever - 40.0) > 1.0:
		_fail("the door handle does not turn 40° when grabbing the door (%.1f°)" % lever)
	var hinge := _door.global_position
	# Pushes the door in an arc around the hinge up to 105° (15° past the limit).
	var worst := 0.0
	for i in 60:
		var a := deg_to_rad(105.0 * (i + 1) / 60.0)
		var rot := Basis(Vector3.UP, a)
		_sim.set_hand_global_transform(RIGHT,
			Transform3D(rot * pose.basis, hinge + rot * (pose.origin - hinge)))
		await _physics(1)
		worst = maxf(worst, _palm_error(handle))
		if i == 25:
			await _capture("door", handle.global_position)
	await _physics(10)
	print("%s door: %.1f° (max. 90), palm at most %.3f m from its place" % [_label,
		_door.value, worst])
	if not is_equal_approx(_door.value, 90.0):
		_fail("the door does not reach 90° (%.1f)" % _door.value)
	if not _limits.has([_door, true]):
		_fail("the door does not report the limit")
	if worst > MAX_PALM_ERROR:
		_fail("the hand comes off the door handle by %.3f m" % worst)
	await _release()
	await _physics(20)
	if not is_equal_approx(_door.value, 90.0):
		_fail("the door does not stay open when released (%.1f)" % _door.value)


# Locked drawer with climb_when_locked: the handle is a handhold and GXDK moves the player when
# pulling (patch P15). When unlocked with the hand on the handle, the piece moves again, not the
# player.
func _check_climb_locked() -> void:
	var handle := _handle_of(_drawer)
	_drawer.value = 0.0
	_drawer.locked = true
	handle.climb_when_locked = true
	var pose := await _grab(handle)
	if pose != Transform3D():
		var p0 := _player.global_position
		await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2)), 25)
		var shift := _player.global_position.distance_to(p0)
		await _physics(30)
		var drift := _player.global_position.distance_to(p0) - shift
		print("  desplazamiento ", _player.global_position - p0)
		print("%s after stopping the hand, the player keeps going %.3f m" % [_label, drift])
		print("%s drawer locked for climbing: player moved %.3f m, value %.3f" % [_label, shift,
			_drawer.value])
		if shift < 0.1:
			_fail("with climb_when_locked the player does not climb (%.3f m)" % shift)
		if not is_zero_approx(_drawer.value):
			_fail("with climb_when_locked the locked drawer moves (%.3f)" % _drawer.value)
		await _release()
	_drawer.locked = false
	handle.climb_when_locked = false
	_drawer.value = 0.0


# Door handle when grabbing and releasing (see _check_door) and the door with the trigger, without
# grabbing it.
func _check_door_press() -> void:
	var handle := _handle_of(_door)
	if not is_equal_approx(handle.turn_node.rotation_degrees.z, 0.0):
		_fail("the door handle does not turn back on release (%.1f°)"
				% handle.turn_node.rotation_degrees.z)
	handle.press_action = "trigger"
	var pressed: Array = []
	var on_pressed := func(_p: GXDKPickup, opening: bool) -> void: pressed.append(opening)
	handle.pressed.connect(on_pressed)
	# Arrives with the trigger pressed: it does not count.
	_sim.set_hand_input(RIGHT, &"trigger", 1.0)
	var pose := _approach_pose(handle.global_position, handle.global_basis * handle.palm_normal)
	await _approach(pose)
	await _physics(10)
	if not pressed.is_empty():
		_fail("arriving with the trigger pressed counts as a press")
	_sim.set_hand_input(RIGHT, &"trigger", 0.0)
	await _physics(5)
	# Press: the (open) door closes and the door handle turns and turns back.
	_sim.set_hand_input(RIGHT, &"trigger", 1.0)
	await _physics(5)
	var turned := absf(handle.turn_node.rotation_degrees.z)
	await _physics(45)
	_sim.set_hand_input(RIGHT, &"trigger", 0.0)
	await _physics(5)
	print("%s door with the trigger: %s, %.1f° (door handle %.1f°)" % [_label, pressed, _door.value,
		turned])
	if pressed != [false] or not is_zero_approx(_door.value):
		_fail("the trigger does not close the door (%s, %.1f°)" % [pressed, _door.value])
	if turned < 5.0:
		_fail("the door handle does not turn on press (%.1f°)" % turned)
	# Again, with the hand next to the handle in its new place (the door has closed): it opens.
	_sim.reset_hands()
	await _physics(10)
	await _approach(_approach_pose(handle.global_position,
		handle.global_basis * handle.palm_normal))
	_sim.set_hand_input(RIGHT, &"trigger", 1.0)
	await _physics(45)
	_sim.set_hand_input(RIGHT, &"trigger", 0.0)
	await _physics(5)
	if pressed != [false, true] or not is_equal_approx(_door.value, 90.0):
		_fail("the trigger does not open the door again (%s, %.1f°)" % [pressed, _door.value])
	handle.pressed.disconnect(on_pressed)
	handle.press_action = ""
	_sim.clear_hand_inputs(RIGHT)
	_sim.reset_hands()
	await _physics(20)


# The limit is reported even when the last steps towards it are below is_equal_approx() (an eased
# move_to() or a clamped drag): one step into the 1e-5 band, then one onto the limit.
func _check_small_steps_to_limit() -> void:
	var j := _make_joint("Steps", Vector3(0, 0, 3), GXDKHandleJoint.Motion.SLIDER, Vector3.BACK,
		0.0, 0.35)
	var reported: Array = []
	j.limit_reached.connect(func(is_max: bool) -> void: reported.append(is_max))
	for v: float in [0.2, 0.35 - 1.5e-5, 0.35 - 0.8e-5, 0.35, 0.1, 1.5e-5, 0.8e-5, 0.0]:
		j.value = v
	print("small steps to the limits: %s" % [reported])
	if reported != [true, false]:
		_failures.append("small steps to the limits report %s (expected [true, false])"
				% [reported])
	j.queue_free()


func _check_drawer() -> void:
	var handle := _handle_of(_drawer)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	_limits.clear()
	_released.clear()
	await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.45)), 40)
	await _capture("drawer", handle.global_position)
	var held := handle.is_held()
	print("%s drawer: %.3f m (max. 0.35), held %s, palm at %.3f m" % [_label, _drawer.value,
		held, _palm_error(handle)])
	if not is_equal_approx(_drawer.value, 0.35):
		_fail("the drawer does not reach 0.35 m (%.3f)" % _drawer.value)
	if not _limits.has([_drawer, true]):
		_fail("the drawer does not report the limit")
	if not held:
		_fail("the drawer is released too early")
	elif _palm_error(handle) > MAX_PALM_ERROR:
		_fail("the hand comes off the drawer pull by %.3f m" % _palm_error(handle))
	# Keeps pulling: further than release_distance from the handle, the hand lets go by itself.
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.45))
	await _move_hand(far, Transform3D(pose.basis, far.origin + Vector3(0, 0, 0.4)), 20)
	print("%s drawer: after moving the hand away, held %s" % [_label, handle.is_held()])
	if handle.is_held() or GXDKPickup.picked_up_by(handle):
		_fail("the drawer is not released when moving the hand away")
	if not _released.has(_drawer):
		_fail("the drawer does not report that it is released")
	if not is_equal_approx(_drawer.value, 0.35):
		_fail("the drawer moves when released (%.3f)" % _drawer.value)
	await _release()


func _check_lever() -> void:
	var handle := _handle_of(_lever)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	_limits.clear()
	var pivot := _lever.global_position
	for i in 40:
		var rot := Basis(Vector3.RIGHT, deg_to_rad(65.0 * (i + 1) / 40.0))
		_sim.set_hand_global_transform(RIGHT,
			Transform3D(rot * pose.basis, pivot + rot * (pose.origin - pivot)))
		await _physics(1)
	await _physics(5)
	print("%s lever: %.1f° (max. 45)" % [_label, _lever.value])
	if not is_equal_approx(_lever.value, 45.0):
		_fail("the lever does not reach 45° (%.1f)" % _lever.value)
	await _release()
	await _physics(60)
	print("%s lever: %.1f° one second after releasing it" % [_label, _lever.value])
	if absf(_lever.value) > 0.5:
		_fail("the lever does not spring back to 0 (%.1f)" % _lever.value)


func _check_knob() -> void:
	var handle := _handle_of(_knob)
	var pose := await _grab(handle)
	if pose == Transform3D():
		return
	for i in 50:
		var rot := Basis(Vector3.BACK, deg_to_rad(150.0 * (i + 1) / 50.0))
		_sim.set_hand_global_transform(RIGHT, Transform3D(rot * pose.basis, pose.origin))
		await _physics(1)
	await _physics(5)
	print("%s knob: %.1f° when turning the wrist 150°" % [_label, _knob.value])
	if absf(_knob.value - 150.0) > 10.0:
		_fail("the knob does not follow the wrist (%.1f of 150)" % _knob.value)
	await _release()


# Handle with a GXDKGrabPoint child, grabbed with the controller pushed into the wall behind it:
# the physical hand stays a few centimetres away from the controller, and when grabbing it must
# go to the point (the pickup ends on its transform), not keep that gap.
func _check_grab_point() -> void:
	var target := _grab_point.global_transform
	# Controller 12 cm behind the point (inside the wall) and 2 cm up.
	var pose := Transform3D(target.basis,
		target.origin - target.basis.x * 0.12 + Vector3(0, 0.02, 0))
	await _approach(pose)
	var gap := _hand.global_position.distance_to(_hand.get_tracked_transform().origin)
	print("%s grab point: the wall holds the hand %.3f m from the controller" % [_label, gap])
	_sim.set_grip_locked(RIGHT, true)
	await _physics(25)
	if GXDKPickup.picked_up_by(_point_handle) != _pickup:
		_fail("the handle with a grab point is not grabbed")
		await _release()
		return
	if _pickup.get_picked_up_grab_point() != _grab_point:
		_fail("the handle is grabbed without its grab point")
	await _physics(10)
	var at := _pickup.global_transform
	var dist := at.origin.distance_to(target.origin)
	var angle := rad_to_deg(Quaternion(at.basis.orthonormalized()).angle_to(
		Quaternion(target.basis.orthonormalized())))
	print("%s grab point: pickup %.3f m and %.1f° from the point (controller %.3f m away)" % [
		_label, dist, angle, pose.origin.distance_to(target.origin)])
	if dist > 0.01 or angle > 5.0:
		_fail("the hand does not go to the grab point (%.3f m, %.1f°)" % [dist, angle])
	await _release()


# Control: a plain StaticBody3D on layer 19. GXDK grabs it as a static handhold and moves the player
# when pulling, which is what GXDKHandle avoids. It only reports.
func _check_static_control() -> void:
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Node3D
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = PICKUP_MASK
	_hand.add_child(_pickup)
	add_child(_player)
	_label = "control"
	_sim.reset_hands()
	await _physics(30)
	var bar := StaticBody3D.new()
	bar.collision_layer = GXDKHandle.DEFAULT_LAYER
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	bar.add_child(cs)
	bar.position = Vector3(-0.1, 1.55, -0.3)
	add_child(bar)
	var pose := _approach_pose(bar.global_position, Vector3.BACK)
	await _approach(pose)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(25)
	var p0 := _player.global_position
	await _move_hand(pose, Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2)), 25)
	print("  control desplazamiento ", _player.global_position - p0)
	print("control: with a plain StaticBody3D, held %s, GXDK moves the player %.3f m" % [
		GXDKPickup.picked_up_by(bar) != null, _player.global_position.distance_to(p0)])
	await _release()
#endregion


#region Utilities
# Screenshot from the player's eyes looking at [param target] (with a folder and a window).
func _capture(capture_name: String, target: Vector3) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	# The simulator's hands go with the head: they are put back where they were in the world.
	var hand_pose := _sim.get_hand_global_transform(RIGHT)
	_sim.look_at_point(target)
	_sim.set_hand_global_transform(RIGHT, hand_pose)
	await _frames(5)
	var path := await _sim.capture_screenshot(
		_folder.path_join("handles_%s_%s.png" % [_label, capture_name]))
	print("screenshot: ", path)
	_sim.set_head_rotation(0.0, 0.0)
	_sim.set_hand_global_transform(RIGHT, hand_pose)


func _handle_of(joint: GXDKHandleJoint) -> GXDKHandle:
	return joint.find_children("*", "GXDKHandle", true, false)[0] as GXDKHandle


# Controller in front of the handle with the palm (its -X) towards it.
func _approach_pose(center: Vector3, normal: Vector3) -> Transform3D:
	var x := normal.normalized()
	var y := (Vector3.UP - x * x.dot(Vector3.UP)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), center + x * GRAB_GAP)


func _approach(pose: Transform3D) -> void:
	var far := Transform3D(pose.basis, pose.origin + pose.basis.x * 0.15)
	_sim.set_hand_global_transform(RIGHT, far)
	await _physics(15)
	await _move_hand(far, pose, 20)
	await _physics(10)


# Grabs the handle and returns the controller pose; Transform3D() if it does not grab it.
func _grab(handle: GXDKHandle) -> Transform3D:
	var n := handle.global_basis * handle.palm_normal
	var pose := _approach_pose(handle.global_position, n)
	await _approach(pose)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(25)
	if GXDKPickup.picked_up_by(handle) != _pickup or not handle.is_held():
		_fail("the handle of %s is not grabbed" % handle.get_parent().name)
		await _release()
		return Transform3D()
	var err := _palm_error(handle)
	print("%s %s held, palm at %.3f m from its place" % [_label, handle.get_parent().name, err])
	if err > MAX_PALM_ERROR:
		_fail("the palm ends up %.3f m from its place on %s" % [err, handle.get_parent().name])
	return pose


func _release() -> void:
	_sim.set_grip_locked(RIGHT, false)
	await _physics(10)
	_sim.reset_hands()
	await _physics(20)


# Distance from the palm to where it should be on the handle (centre + normal × clearance).
func _palm_error(handle: GXDKHandle) -> float:
	var g := handle.global_transform.orthonormalized()
	var target := g.origin + (g.basis * handle.palm_normal).normalized() * handle.palm_clearance
	var palm: Vector3
	if _hand.has_method("get_palm_frame"):
		palm = Bench.palm(_hand).origin
	else:
		palm = _pickup.global_transform * _pickup.detection_offset
	return palm.distance_to(target)


func _move_hand(from: Transform3D, to: Transform3D, frames: int) -> void:
	for i in frames:
		_sim.set_hand_global_transform(RIGHT, from.interpolate_with(to, (i + 1.0) / frames))
		await _physics(1)


func _fail(reason: String) -> void:
	_failures.append("%s: %s" % [_label, reason])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
#endregion
