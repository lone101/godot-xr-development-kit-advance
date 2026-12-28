#-------------------------------------------------------------------------------
# test_held_body_removed.gd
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

## Headless test of a held body that stops being something a hand can hold (fork issue #113,
## patch P63), with the GXDK hands, two fake controllers and a [GXDKPickup] on each:[br]
## - a [RigidBody3D] under a [Node3D] that gets [constant Node.PROCESS_MODE_DISABLED] (default
##   [member CollisionObject3D.disable_mode], it leaves the physics space): the hand lets go, with
##   one [signal GXDKPickup.dropped], and picks it up again once re-enabled;[br]
## - the same held with both hands: both let go;[br]
## - [constant CollisionObject3D.DISABLE_MODE_MAKE_STATIC]: the hand lets go and does not take it
##   again while it is disabled; [constant CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE]: it stays
##   in the hand;[br]
## - the body removed from the tree while held with both hands;[br]
## - a [StaticBody3D] handhold that is disabled;[br]
## - two bodies, one per hand, and the first one grabbed is disabled: the collision exception timer
##   keeps running without it;[br]
## - a paused tree is not a disabled body: the hand keeps holding it.[br]
## No step may log an engine or script error.
## Usage: [code]res://tests/test_held_body_removed.tscn[/code]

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
const TABLE_TOP := 0.75
const BOX := Vector3(0.1, 0.12, 0.1)
## Wide enough for a hand near each end.
const WIDE := Vector3(0.36, 0.12, 0.1)
const WIDE_GRIP := 0.12
const AT := Vector3(0.2, TABLE_TOP, -0.45)
const AT_LEFT := Vector3(-0.2, TABLE_TOP, -0.45)
const IDLE: Array[Vector3] = [Vector3(-0.25, 1.1, -0.1), Vector3(0.25, 1.1, -0.1)]

var _trackers: Array[XRControllerTracker] = [null, null]
var _pickups: Array[GXDKPickup] = [null, null]
var _player: Node3D
var _origin: Node3D
var _logger := ErrorCounter.new()
var _failures: Array[String] = []
# [pose, grip] of each controller.
var _input: Array = [[Transform3D(), 0.0], [Transform3D(), 0.0]]
# dropped signals per side since the last _reset_counts().
var _drops: Array[int] = [0, 0]
# Errors logged before the step under way.
var _errors_before := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(_logger)
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, Vector3(0, TABLE_TOP * 0.5, -0.45), Vector3(1.2, TABLE_TOP, 0.4),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	_player = Bench.make_player(0)
	for side in 2:
		var pickup := GXDKPickup.new()
		pickup.name = "GXDKPickup"
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		_player.get_node("XROrigin3D/%sCollisionHand" % ["Left", "Right"][side]).add_child(pickup)
		pickup.dropped.connect(func(_by: GXDKPickup, _what: PhysicsBody3D) -> void:
			_drops[side] += 1)
		_pickups[side] = pickup
		_input[side][0] = _idle(side)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	for side in 2:
		_trackers[side] = Bench.add_controller_tracker(side)
	await _frames(30)

	await _test_disabled_parent(false)
	await _test_disabled_parent(true)
	await _test_disable_mode(CollisionObject3D.DISABLE_MODE_MAKE_STATIC, false)
	await _test_disable_mode(CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE, true)
	await _test_removed_from_tree()
	await _test_static_handhold()
	await _test_one_per_hand()
	await _test_paused()

	OS.remove_logger(_logger)
	Bench.finish(get_tree(), "held_body_removed", _failures)


## A box under a room that gets disabled while held, with one hand or with both.
func _test_disabled_parent(both: bool) -> void:
	var label := "two hands" if both else "one hand"
	var room := Node3D.new()
	room.name = "Room"
	add_child(room)
	var box := _make_box(WIDE if both else BOX)
	room.add_child(box)
	box.global_position = AT
	var sides := [0, 1] if both else [1]
	if not await _grab_all(box, sides, label):
		await _release_all(room)
		return
	_start_step()
	room.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(30)
	_expect_free(sides, label)
	_expect_no_errors(label)
	# Back again: it can be grabbed as before.
	_start_step()
	await _hands_away()
	room.process_mode = Node.PROCESS_MODE_INHERIT
	box.global_position = AT
	box.global_basis = Basis()
	box.linear_velocity = Vector3()
	box.angular_velocity = Vector3()
	await _frames(10)
	await _grab_all(box, sides, "%s, again" % label)
	_expect_no_errors("%s, again" % label)
	await _release_all(room)


## A held box disabled with another disable mode: [param kept] says if it stays in the hand.
func _test_disable_mode(mode: CollisionObject3D.DisableMode, kept: bool) -> void:
	var label := "keep active" if kept else "make static"
	var box := _make_box(BOX)
	box.disable_mode = mode
	add_child(box)
	box.global_position = AT
	if not await _grab_all(box, [1], label):
		await _release_all(box)
		return
	_start_step()
	box.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(30)
	if kept:
		if _pickups[1].get_picked_up() != box:
			_failures.append("%s: the hand lets go of a body that is still simulated" % label)
	else:
		_expect_free([1], label)
		# Closing again on it, still disabled, does not take it.
		_input[1][1] = 0.0
		await _frames(10)
		_input[1][1] = 1.0
		await _frames(10)
		if _pickups[1].has_picked_up():
			_failures.append("%s: a disabled body is grabbed again" % label)
	_expect_no_errors(label)
	await _release_all(box)


## The box leaves the tree while both hands hold it.
func _test_removed_from_tree() -> void:
	var label := "removed from the tree"
	var box := _make_box(WIDE)
	add_child(box)
	box.global_position = AT
	if not await _grab_all(box, [0, 1], label):
		await _release_all(box)
		return
	_start_step()
	remove_child(box)
	await _frames(150)
	_expect_free([0, 1], label)
	_expect_no_errors(label)
	await _release_all(box)


## A static handhold (climbing) that gets disabled.
func _test_static_handhold() -> void:
	var label := "static handhold"
	var room := Node3D.new()
	add_child(room)
	var hold := Bench.add_box(room, AT + Vector3(0, BOX.y * 0.5, 0), BOX, Color(0.4, 0.6, 0.4))
	hold.collision_layer = 3
	if not await _grab_all(hold, [1], label):
		await _release_all(room)
		return
	_start_step()
	room.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(30)
	_expect_free([1], label)
	_expect_no_errors(label)
	await _release_all(room)


## A body in each hand; the one grabbed first is disabled and the other one stays.
func _test_one_per_hand() -> void:
	var label := "one body per hand"
	var room := Node3D.new()
	add_child(room)
	var right := _make_box(BOX)
	room.add_child(right)
	right.global_position = AT
	var left := _make_box(BOX)
	add_child(left)
	left.global_position = AT_LEFT
	if not await _grab_all(right, [1], label) or not await _grab_all(left, [0], label):
		await _release_all(room)
		left.queue_free()
		return
	_start_step()
	right.process_mode = Node.PROCESS_MODE_DISABLED
	# Longer than the collision exceptions' delay: their timer checks the body that is gone.
	await _frames(Bench.seconds_to_frames(2.0))
	_expect_free([1], label)
	if _pickups[0].get_picked_up() != left:
		_failures.append("%s: the other hand lets go of its own body" % label)
	_expect_no_errors(label)
	await _release_all(room)
	left.queue_free()
	await _frames(5)


## A paused tree: nothing is disabled, the hand keeps holding.
func _test_paused() -> void:
	var label := "paused tree"
	var box := _make_box(BOX)
	add_child(box)
	box.global_position = AT
	# The player runs while the tree is paused (a game that keeps the hands alive in its menu).
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	if not await _grab_all(box, [1], label):
		await _release_all(box)
		return
	_start_step()
	get_tree().paused = true
	await _frames(30)
	if _pickups[1].get_picked_up() != box:
		_failures.append("%s: the hand lets go" % label)
	get_tree().paused = false
	await _frames(10)
	_expect_no_errors(label)
	await _release_all(box)
	_player.process_mode = Node.PROCESS_MODE_INHERIT


## Brings the hands of [param sides] to [param body] from the front and closes them. False if one
## of them does not take it.
func _grab_all(body: PhysicsBody3D, sides: Array, label: String) -> bool:
	var wide := sides.size() > 1
	var center := body.global_position
	if body is RigidBody3D:
		center += Vector3(0, BOX.y * 0.5, 0)
	var poses: Array[Transform3D] = []
	for side: int in sides:
		var x := (WIDE_GRIP if side == 1 else -WIDE_GRIP) if wide else 0.0
		poses.append(Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP, side),
			center + Vector3(x, 0, BOX.z * 0.5 + 0.045)))
	# Slowly from 15 cm (all at once, the physical hand pushes the box).
	for i in 41:
		var away := Vector3(0, 0, 0.15) * (1.0 - clampf((i - 10) / 20.0, 0.0, 1.0))
		for n in sides.size():
			_input[sides[n]] = [poses[n].translated(away), 0.0]
		await _frames(1)
	for side: int in sides:
		_input[side][1] = 1.0
	await _frames(25)
	for side: int in sides:
		if _pickups[side].get_picked_up() != body:
			_failures.append("%s: hand %d does not grab the body" % [label, side])
			return false
	return true


func _hands_away() -> void:
	for side in 2:
		_input[side] = [_idle(side), 0.0]
	await _frames(30)


## Opens the hands, takes them away and frees [param root].
func _release_all(root: Node) -> void:
	for side in 2:
		_input[side][1] = 0.0
	await _frames(5)
	await _hands_away()
	root.queue_free()
	await _frames(5)


func _start_step() -> void:
	_drops = [0, 0]
	_errors_before = _logger.count
	_logger.first = ""


func _expect_free(sides: Array, label: String) -> void:
	for side: int in sides:
		if _pickups[side].has_picked_up():
			_failures.append("%s: hand %d still holds it" % [label, side])
		if _drops[side] != 1:
			_failures.append("%s: hand %d emits dropped %d times instead of 1"
				% [label, side, _drops[side]])


func _expect_no_errors(label: String) -> void:
	var errors := _logger.count - _errors_before
	print("%-24s errors %d, held %s %s, drops %s" % [label, errors,
		_pickups[0].has_picked_up(), _pickups[1].has_picked_up(), _drops])
	if errors > 0:
		_failures.append("%s: %d errors, the first: %s" % [label, errors, _logger.first])


func _idle(side: int) -> Transform3D:
	return Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP, side), IDLE[side])


## Grabbable rigid box of [param size], resting on its base.
func _make_box(size: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	var mesh := Bench.box_mesh(size, Color(0.3, 0.5, 0.8))
	mesh.position.y = size.y * 0.5
	body.add_child(mesh)
	return body


## Waits [param n] physics frames keeping the controllers' poses and grips.
func _frames(n: int) -> void:
	for i in n:
		for side in 2:
			if _trackers[side]:
				Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
				_trackers[side].set_input(&"grip", _input[side][1])
				_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)
		await get_tree().physics_frame
