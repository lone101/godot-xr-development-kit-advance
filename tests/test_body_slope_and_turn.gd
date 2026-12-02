#-------------------------------------------------------------------------------
# test_body_slope_and_turn.gd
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

## Headless test of the body's slope push and turn (patch P27) with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]:[br]
## 1. On a 30 degree ramp (steeper than [member CharacterBody3D.wall_min_slide_angle]) the
## [GXDKRaycastBody] pushes the player downhill, looking up the ramp or across it: the push does
## not turn with the head.[br]
## 2. With the body tilted 25 degrees off gravity and the head turning 40 degrees, the
## [GXDKPhysicalMovementHandler] turns the body with the head and the [XROrigin3D] back by the
## same: with [member GXDKLocomotionHandler.align_body_with_gravity] off the origin does not turn
## in the world (the camera turns only as much as the head), and while the handler turns the body
## back upright the origin's yaw around gravity's up stays.
## Usage: [code]res://tests/test_body_slope_and_turn.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const RAMP_ANGLE := 30.0
## Most the slide can be off downhill (degrees).
const SLIDE_TOLERANCE := 10.0

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _camera: XRCamera3D
var _downhill := Vector3.ZERO
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 30), Vector3(20, 0.1, 20), Color(0.35, 0.35, 0.38))
	var ramp := Bench.add_box(self, Vector3(0, 0, 0), Vector3(20, 0.2, 30), Color(0.5, 0.45, 0.4))
	ramp.basis = Basis(Vector3.RIGHT, deg_to_rad(RAMP_ANGLE))
	_downhill = ramp.basis.y.slide(Vector3.UP).normalized()
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "body_slope_and_turn", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	add_child(_player)
	_handler = _player.get_node("GXDKLocomotionHandler") as GXDKLocomotionHandler
	_camera = _player.get_node("XROrigin3D/XRCamera3D") as XRCamera3D

	await _check_slope(0.0)
	await _check_slope(90.0)
	await _check_turn(false)
	await _check_turn(true)
	Bench.finish(get_tree(), "body_slope_and_turn", _failures)


## The player rests on the ramp's middle looking [param yaw] degrees off up the ramp: it slides
## downhill.
func _check_slope(yaw: float) -> void:
	_sim.set_head_rotation(yaw, 0.0)
	_player.global_transform = Transform3D(Basis(), Vector3(0, 2.5, 0))
	_player.velocity = Vector3.ZERO
	await _physics(20)
	var start := _player.global_position
	await _physics(30)
	var moved := (_player.global_position - start).slide(Vector3.UP)
	var off := rad_to_deg(moved.angle_to(_downhill)) if moved.length() > 0.01 else 180.0
	print("slope, looking %.0f degrees off uphill: slides %.3f m, %.1f degrees off downhill" % [
		yaw, moved.length(), off])
	if moved.length() < 0.02 or off > SLIDE_TOLERANCE:
		_failures.append("slope (%.0f degrees): it slides %s, %.1f degrees off downhill %s" % [
			yaw, moved, off, _downhill])
	_sim.set_head_rotation(0.0, 0.0)


## The body starts tilted 25 degrees off gravity and the head turns 40 degrees, one degree per
## frame. The body follows the head and the origin turns back the same: the tracking space (the
## origin) does not turn in the world, so the camera turns exactly as much as the head. With
## [param align], the handler turns the body upright meanwhile; that tilt is its own, so then only
## the origin's yaw around gravity's up is checked.
func _check_turn(align: bool) -> void:
	_handler.align_body_with_gravity = align
	# Slow, so that the body is still turning upright while the head turns.
	var upright := _handler.upright_factor
	_handler.upright_factor = 1.5
	_sim.set_head_rotation(0.0, 0.0)
	_player.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(25.0)),
		Vector3(0, 1.0, 30))
	_player.velocity = Vector3.ZERO
	await _physics(3)
	var origin := _player.get_node("XROrigin3D") as Node3D
	var start := origin.global_basis
	var start_yaw := _yaw(start)
	var most_turn := 0.0
	var most_yaw := 0.0
	for i in 40:
		_sim.set_head_rotation(i + 1.0, 0.0)
		await _physics(1)
		most_turn = maxf(most_turn, rad_to_deg(
			(start.inverse() * origin.global_basis).get_rotation_quaternion().get_angle()))
		most_yaw = maxf(most_yaw, absf(rad_to_deg(angle_difference(start_yaw,
			_yaw(origin.global_basis)))))
	var tilt_while := rad_to_deg(_player.global_basis.y.angle_to(Vector3.UP))
	await _physics(120)
	var tilt := rad_to_deg(_player.global_basis.y.angle_to(Vector3.UP))
	print("turn (align %s): the origin turns up to %.2f degrees, its yaw up to %.2f; " % [align,
		most_turn, most_yaw] + "the body is %.1f degrees off gravity then and %.1f at the end"
		% [tilt_while, tilt])
	if not align and most_turn > 0.2:
		_failures.append("turn: with the body tilted, turning the head turns the origin %.2f degrees"
			% most_turn)
	if align and most_yaw > 0.2:
		_failures.append("turn: while the body re-aligns, turning the head moves the origin's yaw "
			+ "%.2f degrees" % most_yaw)
	if align and tilt > 1.0:
		_failures.append("turn: the body does not re-align (%.1f degrees off)" % tilt)
	if not align and absf(tilt - 25.0) > 1.0:
		_failures.append("turn: without align_body_with_gravity the body tilts %.1f degrees" % tilt)
	_handler.align_body_with_gravity = true
	_handler.upright_factor = upright
	_sim.set_head_rotation(0.0, 0.0)
	await _physics(3)


# Heading of -Z around world up.
func _yaw(basis: Basis) -> float:
	var forward := -basis.z
	return atan2(forward.x, forward.z)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
