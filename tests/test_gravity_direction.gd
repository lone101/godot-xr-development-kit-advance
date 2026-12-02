#-------------------------------------------------------------------------------
# test_gravity_direction.gd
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

## Headless test of gravity in any direction (fork issue #35, patch P27) with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]. An
## [Area3D] replaces gravity with one towards a wall (+X) and another with one upside down (+Y,
## towards a ceiling). It checks that on the floor nothing changes (the body's
## [member CharacterBody3D.up_direction] stays [constant Vector3.UP]); that in the wall's area the
## body turns to stand on the wall, rests on it as on the floor, follows
## [member CharacterBody3D.up_direction] and stays on it when the head turns
## ([GXDKPhysicalMovementHandler]); that [GXDKWalkMovement] walks along the wall and snap turns
## around its up; that the [GXDKComfortVignette] stays off standing still and reacts to walking;
## that [GXDKWorldPullMovement] lifts the player away from the wall; that the [GXDKTeleport] aims
## and lands on the wall and refuses the floor; and that with gravity upside down the body turns
## over and stands on the ceiling.
## Usage: [code]res://tests/test_gravity_direction.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
const LEFT := GXDKDesktopSimulator.LEFT
const RIGHT := GXDKDesktopSimulator.RIGHT
## The wall's face (x) and the ceiling's face (y).
const WALL_X := 6.0
const CEILING_Y := 8.0
## Most the body can be off its resting distance on a surface.
const REST_TOLERANCE := 0.05

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _walk: GXDKWalkMovement
var _pull: GXDKWorldPullMovement
var _teleport: GXDKTeleport
var _vignette: GXDKComfortVignette
var _rest := NAN
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(40, 0.1, 40), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, Vector3(WALL_X + 0.1, 10, 0), Vector3(0.2, 20, 40), Color(0.5, 0.4, 0.35))
	Bench.add_box(self, Vector3(-10, CEILING_Y + 0.1, 0), Vector3(12, 0.2, 40),
		Color(0.4, 0.45, 0.5))
	_add_gravity_area(Vector3(4.5, 10, 0), Vector3(3, 20, 40), Vector3.RIGHT)
	_add_gravity_area(Vector3(-10, 6, 0), Vector3(12, 4, 40), Vector3.UP)
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "gravity_direction", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_walk = GXDKWalkMovement.new()
	_player.add_child(_walk)
	_pull = GXDKWorldPullMovement.new()
	_player.add_child(_pull)
	_teleport = GXDKTeleport.new()
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(_teleport)
	_vignette = GXDKComfortVignette.new()
	_player.get_node("XROrigin3D/XRCamera3D").add_child(_vignette)
	add_child(_player)
	_handler = _player.get_node("GXDKLocomotionHandler") as GXDKLocomotionHandler

	await _check_floor()
	await _check_wall()
	await _check_walk_on_wall()
	await _check_pull_on_wall()
	await _check_teleport_on_wall()
	await _check_ceiling()
	Bench.finish(get_tree(), "gravity_direction", _failures)


## On the floor (world gravity) nothing changes: up is world Y.
func _check_floor() -> void:
	await _place(Vector3.ZERO, 60)
	_rest = _player.global_position.y
	print("floor: rests at %.3f m, up_direction %s, up %s" % [_rest, _player.up_direction,
		_player.global_basis.y])
	if _player.up_direction != Vector3.UP:
		_failures.append("floor: up_direction is %s, not world Y" % _player.up_direction)
	if _player.global_basis.y.angle_to(Vector3.UP) > 0.001:
		_failures.append("floor: the body tilts %s" % _player.global_basis.y)


## In the wall's area the body turns, lands on the wall and rests on it as on the floor; turning
## the head does not tilt it off the wall.
func _check_wall() -> void:
	await _place(Vector3(WALL_X - 1.5, 3, 0), 180)
	var tilt := rad_to_deg(_player.global_basis.y.angle_to(Vector3.LEFT))
	var rest := WALL_X - _player.global_position.x
	var vignette := _vignette.intensity
	print("wall: up %s (%.2f degrees off), rests %.3f m from the face, up_direction %s, on floor %s"
		% [_player.global_basis.y, tilt, rest, _player.up_direction, _handler.is_on_floor()]
		+ ", vignette %.2f" % vignette)
	if tilt > 2.0:
		_failures.append("wall: the body is %.2f degrees off the wall's up" % tilt)
	if absf(rest - _rest) > REST_TOLERANCE:
		_failures.append("wall: the body rests %.3f m from the face, not %.3f" % [rest, _rest])
	if _player.up_direction.angle_to(Vector3.LEFT) > deg_to_rad(1.0):
		_failures.append("wall: up_direction is %s" % _player.up_direction)
	if not _handler.is_on_floor():
		_failures.append("wall: the handler does not report the wall as floor")
	if vignette > 0.05:
		_failures.append("wall: the vignette is at %.2f standing still" % vignette)

	_sim.set_head_rotation(40.0, 0.0)
	await _physics(5)
	var turned_tilt := rad_to_deg(_player.global_basis.y.angle_to(Vector3.LEFT))
	await _physics(30)
	_sim.set_head_rotation(0.0, 0.0)
	await _physics(30)
	print("wall, head turned: %.2f degrees off right after" % turned_tilt)
	if turned_tilt > 2.0:
		_failures.append("wall: turning the head tilts the body %.2f degrees" % turned_tilt)


## Walking along the wall: it moves across the wall, not into it or off it; a snap turn turns
## around the wall's up.
func _check_walk_on_wall() -> void:
	var start := _player.global_position
	var top := 0.0
	_sim.set_hand_input(LEFT, &"primary", Vector2(0, 1))
	for i in 60:
		await _physics(1)
		top = maxf(top, _vignette.intensity)
	_sim.set_hand_input(LEFT, &"primary", Vector2.ZERO)
	await _physics(10)
	var moved := _player.global_position - start
	print("walk on the wall: moved %s, vignette up to %.2f" % [moved, top])
	if absf(moved.x) > REST_TOLERANCE:
		_failures.append("walk on the wall: it moves %.3f m along the wall's up" % moved.x)
	if Vector2(moved.y, moved.z).length() < 1.5:
		_failures.append("walk on the wall: it moves only %s in a second" % moved)
	if top < 0.2:
		_failures.append("walk on the wall: the vignette only reaches %.2f" % top)

	var forward := -_player.global_basis.z
	_sim.set_hand_input(RIGHT, &"primary", Vector2(1, 0))
	await _physics(5)
	_sim.set_hand_input(RIGHT, &"primary", Vector2.ZERO)
	await _physics(5)
	var turned := rad_to_deg(forward.signed_angle_to(-_player.global_basis.z, Vector3.LEFT))
	var tilt := rad_to_deg(_player.global_basis.y.angle_to(Vector3.LEFT))
	print("snap turn on the wall: %.1f degrees around the wall's up, up %.2f degrees off" % [turned,
		tilt])
	if absf(absf(turned) - 30.0) > 2.0 or tilt > 2.0:
		_failures.append("snap turn on the wall: %.1f degrees, up %.2f degrees off" % [turned, tilt])
	_sim.clear_hand_inputs(LEFT)
	_sim.clear_hand_inputs(RIGHT)
	await _physics(10)


## Pulling the hand down (towards the wall) lifts the player away from it.
func _check_pull_on_wall() -> void:
	var start := WALL_X - _player.global_position.x
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	var hand := _sim.get_hand_transform(RIGHT)
	for i in 20:
		var t := hand
		t.origin.y -= 0.3 * (i + 1) / 20.0
		_sim.set_hand_transform(RIGHT, t)
		await _physics(1)
	await _physics(5)
	var lifted := (WALL_X - _player.global_position.x) - start
	_sim.set_grip_locked(RIGHT, false)
	_sim.reset_hands()
	await _physics(90)
	var back := WALL_X - _player.global_position.x
	print("pull on the wall: lifted %.3f m off it, back at %.3f m" % [lifted, back])
	if absf(lifted - 0.3) > 0.06:
		_failures.append("pull on the wall: lifted %.3f m, not 0.3" % lifted)
	if absf(back - _rest) > REST_TOLERANCE:
		_failures.append("pull on the wall: it does not fall back on the wall (%.3f m)" % back)


## The teleport aims at the wall ahead and lands there standing on it; a floor target is refused.
func _check_teleport_on_wall() -> void:
	await _click()
	await _physics(20)
	var target := _teleport.get_target_transform()
	var valid := _teleport.can_teleport()
	var target_tilt := rad_to_deg(target.basis.y.angle_to(Vector3.LEFT))
	await _click()
	await _physics(60)
	var moved := _player.global_position.distance_to(Vector3(_player.global_position.x,
		target.origin.y, target.origin.z))
	var tilt := rad_to_deg(_player.global_basis.y.angle_to(Vector3.LEFT))
	var on_floor_target := Transform3D(Basis(), Vector3(0, 0, 0))
	var floor_valid := _teleport._check_can_teleport(on_floor_target)
	print("teleport on the wall: target at %s (%.2f degrees off), valid %s" % [target.origin,
		target_tilt, valid])
	print("teleport on the wall: the body %.3f m from it, %.2f degrees off; a floor target valid %s"
		% [moved, tilt, floor_valid])
	if not valid or absf(target.origin.x - WALL_X) > 0.05 or target_tilt > 2.0:
		_failures.append("teleport on the wall: target %s, valid %s" % [target.origin, valid])
	if moved > 0.1 or tilt > 2.0:
		_failures.append("teleport on the wall: the body ends %.3f m off, %.2f degrees" % [moved,
			tilt])
	if floor_valid:
		_failures.append("teleport on the wall: a floor target is valid")


## Gravity upside down: the body turns over and stands on the ceiling.
func _check_ceiling() -> void:
	await _place(Vector3(-10, 5, 0), 240)
	var tilt := rad_to_deg(_player.global_basis.y.angle_to(Vector3.DOWN))
	var rest := CEILING_Y - _player.global_position.y
	print("ceiling: up %s (%.2f degrees off), rests %.3f m from it, up_direction %s"
		% [_player.global_basis.y, tilt, rest, _player.up_direction])
	if tilt > 2.0:
		_failures.append("ceiling: the body is %.2f degrees off the ceiling's up" % tilt)
	if absf(rest - _rest) > REST_TOLERANCE:
		_failures.append("ceiling: the body rests %.3f m from it, not %.3f" % [rest, _rest])
	if _player.up_direction.angle_to(Vector3.DOWN) > deg_to_rad(1.0):
		_failures.append("ceiling: up_direction is %s" % _player.up_direction)


func _add_gravity_area(pos: Vector3, size: Vector3, direction: Vector3) -> void:
	var area := Area3D.new()
	area.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	area.gravity_direction = direction
	area.gravity = 9.8
	area.collision_layer = 0
	area.collision_mask = 0xFFFFF
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	add_child(area)
	area.global_position = pos


## A click of the teleport's button (toggle mode: each release starts or ends the aim).
func _click() -> void:
	_sim.set_hand_input(RIGHT, &"primary_click", true)
	await _physics(3)
	_sim.set_hand_input(RIGHT, &"primary_click", false)
	await _physics(3)


## Puts the player upright at [param pos] and waits [param frames] physics frames.
func _place(pos: Vector3, frames: int) -> void:
	_sim.reset_hands()
	_player.global_transform = Transform3D(Basis(), pos)
	_player.velocity = Vector3.ZERO
	await _physics(frames)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
