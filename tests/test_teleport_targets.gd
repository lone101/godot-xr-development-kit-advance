#-------------------------------------------------------------------------------
# test_teleport_targets.gd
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

## Headless test of the [GXDKTeleport] targets (fork issue #28, patch P22) with the GXDK right
## hand and a fake controller:[br]
## 1. A plain teleport still lands where it aims, with no spot.[br]
## 2. A [GXDKTeleportSpot] 20 cm from the aimed point takes the target: it is highlighted, the
## player arrives on it facing its -Z, [method GXDKTeleport.get_last_spot] gives it in
## [signal GXDKTeleport.teleport_done] and the spot emits [signal GXDKTeleportSpot.teleported_here].
## [br]
## 3. The forbid group on the surface and on an [Area3D], the allow group and the forbid layers
## turn the target invalid, and a click then cancels without moving the player.[br]
## 4. [member GXDKTeleport.spots_only] only accepts a spot.[br]
## 5. [constant GXDKTeleport.AimMode.LINE]: no downward drop (a level hand finds no floor), the
## target on the hand's straight line, and a straight ribbon.[br]
## 6. A click during the fade of a teleport (patch P31) starts no new aim: the teleport ends with
## no aim left over and gives the movement back.
## Usage: [code]res://tests/test_teleport_targets.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

const HAND := Vector3(0.25, 1.2, -0.1)

var _tracker: XRControllerTracker
var _origin: Node3D
var _body: CharacterBody3D
var _teleport: GXDKTeleport
var _floor: StaticBody3D
var _failures: Array[String] = []
var _events: Array[String] = []
# [pose, teleport button].
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), HAND), false]


func _ready() -> void:
	Bench.add_environment(self)
	_floor = Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(30, 0.1, 30),
		Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	_body = player as CharacterBody3D
	_teleport = GXDKTeleport.new()
	player.get_node("XROrigin3D/RightCollisionHand").add_child(_teleport)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_teleport.teleport_started.connect(func() -> void: _events.append("started"))
	_teleport.teleport_cancelled.connect(func() -> void: _events.append("cancelled"))
	_teleport.teleport_done.connect(func() -> void:
		var spot := _teleport.get_last_spot()
		_events.append("done " + (String(spot.name) if spot else "-")))
	# The first value of a button emits its release: give them before the hand listens.
	_tracker = XRControllerTracker.new()
	_tracker.name = &"right_hand"
	_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	_apply_input()
	XRServer.add_tracker(_tracker)
	await _frames(40)
	await _test_plain()
	await _test_spot()
	await _test_areas()
	await _test_spots_only()
	await _test_line()
	await _test_click_while_fading()
	Bench.finish(get_tree(), "teleport_targets", _failures)


# 1. A plain teleport.
func _test_plain() -> void:
	_events.clear()
	await _click()
	await _frames(20)
	var aim := _teleport.get_target_transform().origin
	var valid := [_teleport.can_teleport(), _teleport.get_aimed_spot()]
	await _click()
	await _frames(60)
	var moved := _flat(_body.global_position).distance_to(_flat(aim))
	print("plain: aimed at %s [valid, spot] %s; events %s; the body %.3f m from it" % [aim, valid,
		_events, moved])
	if valid != [true, null] or _events != ["started", "done -"] or moved > 0.1:
		_failures.append("plain: [valid, spot] %s, events %s, body %.3f m off" % [valid, _events,
			moved])


# 2. A spot near the aimed point.
func _test_spot() -> void:
	_events.clear()
	await _click()
	await _frames(20)
	var aim := _teleport.get_target_transform().origin
	var spot := GXDKTeleportSpot.new()
	spot.name = "Spot"
	add_child(spot)
	var side := _body.global_basis.x
	spot.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), aim + side * 0.2)
	var aimed_signals: Array[bool] = []
	var arrived: Array[GXDKTeleport] = []
	spot.aimed_changed.connect(func(aimed: bool) -> void: aimed_signals.append(aimed))
	spot.teleported_here.connect(func(by: GXDKTeleport) -> void: arrived.append(by))
	await _frames(10)
	var target := _teleport.get_target_transform()
	var aimed := [_teleport.get_aimed_spot() == spot, spot.is_aimed(), _teleport.can_teleport()]
	var target_off := target.origin.distance_to(spot.global_position)
	var target_facing := (-target.basis.z).dot(-spot.global_basis.z)
	await _click()
	await _frames(60)
	var body_off := _flat(_body.global_position).distance_to(_flat(spot.global_position))
	var body_facing := (-_body.global_basis.z).dot(-spot.global_basis.z)
	print("spot: [aimed, highlighted, valid] %s, target %.3f m off facing %.2f; events %s, "
		% [aimed, target_off, target_facing, _events] + "arrived %d, aimed signals %s; body "
		% [arrived.size(), aimed_signals] + "%.3f m off facing %.2f, last spot %s" % [body_off,
		body_facing, _teleport.get_last_spot() == spot])
	if aimed != [true, true, true] or target_off > 0.02 or target_facing < 0.99:
		_failures.append("spot: [aimed, highlighted, valid] %s, target %.3f m off facing %.2f"
			% [aimed, target_off, target_facing])
	if _events != ["started", "done Spot"] or arrived != [_teleport]:
		_failures.append("spot: events %s, teleported_here %d" % [_events, arrived.size()])
	if aimed_signals != [true, false] or spot.is_aimed():
		_failures.append("spot: aimed_changed gives %s" % [aimed_signals])
	if body_off > 0.1 or body_facing < 0.98:
		_failures.append("spot: the body is %.3f m off, facing %.2f" % [body_off, body_facing])
	spot.queue_free()
	await _frames(5)


# 3. Areas that allow or forbid teleporting.
func _test_areas() -> void:
	_events.clear()
	await _click()
	await _frames(20)
	var aim := _teleport.get_target_transform().origin
	var start := _body.global_position
	var results := {}
	results["free"] = _teleport.can_teleport()
	_floor.add_to_group("gxdk_no_teleport")
	await _frames(3)
	results["forbid group"] = _teleport.can_teleport()
	_floor.remove_from_group("gxdk_no_teleport")
	var area := Area3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 1, 1)
	cs.shape = shape
	area.add_child(cs)
	area.add_to_group("gxdk_no_teleport")
	add_child(area)
	area.global_position = aim
	await _frames(3)
	results["forbid area"] = _teleport.can_teleport()
	area.remove_from_group("gxdk_no_teleport")
	_teleport.allow_group = "teleport_ok"
	await _frames(3)
	results["allow group, none"] = _teleport.can_teleport()
	area.add_to_group("teleport_ok")
	await _frames(3)
	results["allow area"] = _teleport.can_teleport()
	area.remove_from_group("teleport_ok")
	_floor.add_to_group("teleport_ok")
	await _frames(3)
	results["allow surface"] = _teleport.can_teleport()
	_floor.remove_from_group("teleport_ok")
	_teleport.allow_group = ""
	_teleport.forbid_mask = 1 << 2
	_floor.collision_layer = 1 | (1 << 2)
	await _frames(3)
	results["forbid layer"] = _teleport.can_teleport()
	await _click()
	await _frames(30)
	var moved := _body.global_position.distance_to(start)
	_floor.collision_layer = 1
	_teleport.forbid_mask = 0
	area.queue_free()
	print("areas: can teleport %s; events %s; the body moved %.3f m" % [results, _events, moved])
	var expected := {"free": true, "forbid group": false, "forbid area": false,
		"allow group, none": false, "allow area": true, "allow surface": true,
		"forbid layer": false}
	if results != expected:
		_failures.append("areas: can teleport %s" % [results])
	if _events != ["started", "cancelled"] or moved > 0.01:
		_failures.append("areas: a click on a forbidden place gives %s and moves %.3f m" % [
			_events, moved])
	await _frames(5)


# 4. Only spots.
func _test_spots_only() -> void:
	_teleport.spots_only = true
	await _click()
	await _frames(20)
	var without := _teleport.can_teleport()
	var spot := GXDKTeleportSpot.new()
	add_child(spot)
	spot.global_position = _teleport.get_target_transform().origin
	await _frames(5)
	var with_spot := [_teleport.can_teleport(), _teleport.get_aimed_spot() == spot]
	spot.queue_free()
	await _frames(5)
	_events.clear()
	await _click()
	await _frames(10)
	_teleport.spots_only = false
	print("spots only: without a spot %s, with one [valid, aimed] %s, then %s" % [without,
		with_spot, _events])
	if without or with_spot != [true, true]:
		_failures.append("spots only: without a spot %s, with one %s" % [without, with_spot])


# 5. A straight line.
func _test_line() -> void:
	_teleport.aim_mode = GXDKTeleport.AimMode.LINE
	await _click()
	await _frames(20)
	var level := _teleport.can_teleport()
	var pose: Transform3D = _input[0]
	_input[0] = Transform3D(pose.basis * Basis(Vector3.RIGHT, deg_to_rad(-35.0)), pose.origin)
	await _frames(30)
	var from := _teleport.global_position
	var dir := -_teleport.global_basis.z
	var expected := from + dir * (-from.y / dir.y)
	var target := _teleport.get_target_transform().origin
	var height: Variant = _teleport._arc_material.get_shader_parameter("arc_height")
	var valid := _teleport.can_teleport()
	await _click()
	await _frames(60)
	_input[0] = pose
	_teleport.aim_mode = GXDKTeleport.AimMode.ARC
	print("line: level hand valid %s; pointing down valid %s, target %.3f m from the hand's line, "
		% [level, valid, _flat(target).distance_to(_flat(expected))] + "arc_height %s" % height)
	if level:
		_failures.append("line: a level hand finds a target")
	if not valid or _flat(target).distance_to(_flat(expected)) > 0.1 or height != 0.0:
		_failures.append("line: valid %s, target %.3f m from the line, arc_height %s" % [valid,
			_flat(target).distance_to(_flat(expected)), height])


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# 6. A click while the teleport fades.
func _test_click_while_fading() -> void:
	await _frames(10)
	_events.clear()
	await _click()
	await _frames(20)
	var valid := _teleport.can_teleport()
	await _click()
	# The fade lasts fade_duration (0.3 s) each way: this click is inside it.
	await _click()
	await _frames(80)
	var aiming: bool = _teleport._arc.visible
	var providers := _body.find_children("*", "GXDKMovementProvider", true, false).filter(
		func(p: GXDKMovementProvider) -> bool: return not p.enabled)
	print("click while fading: valid %s, events %s, aiming %s, providers off %d" % [valid, _events,
		aiming, providers.size()])
	if not valid or _events != ["started", "done -"] or aiming or not providers.is_empty():
		_failures.append("click while fading: valid %s, events %s, aiming %s, providers off %d"
			% [valid, _events, aiming, providers.size()])
	if aiming:
		await _click()
		await _frames(10)


func _click() -> void:
	_input[1] = true
	await _frames(3)
	_input[1] = false
	await _frames(3)


func _frames(frames: int) -> void:
	for i in frames:
		_apply_input()
		await get_tree().physics_frame


func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _input[0])
	_tracker.set_input(&"primary_click", _input[1])
