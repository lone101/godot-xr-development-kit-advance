#-------------------------------------------------------------------------------
# test_walk_movement.gd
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

## Headless test of [GXDKWalkMovement] with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]: the sticks
## are moved with the simulator's keys ([kbd]W A S D[/kbd] and arrows), like a player without a
## headset. It checks that it walks forwards, backwards and sideways at the configured speed and
## without drift, that it stops on release, that with the stick at rest a knockback (a speed the
## game gives the body) is not cancelled but slows down with the floor's friction, that crouched
## it goes slower, that the snap turn turns one step per push and the smooth one at its speed,
## that the jump rises once per push and comes back to the floor (at 4 and 2.4 m/s, and without
## [member GXDKWalkMovement.keep_jump_impulse], unbraked since P53 and braked with
## [member GXDKRaycastBody.compensate_gravity] off), and that walking against a wall does not go
## through it (neither the body nor the camera).
## Usage: [code]res://tests/test_walk_movement.tscn -- [folder][/code] (with a folder and without
## [code]--headless[/code], it saves a screenshot in front of the wall).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
## Face of the wall that looks at the player (z); the player starts at z = 0 looking at -Z.
const WALL_FACE := -4.0
const WALL_THICKNESS := 0.4
## Physics frames of each walking stretch (half a second at 60 Hz).
const WALK_FRAMES := 30
## Margin over the expected distance when walking (fraction).
const SPEED_TOLERANCE := 0.15
## The most the player can drift from the axis it walks along.
const MAX_DRIFT := 0.05
## The most it can keep walking after releasing the stick (the simulated stick takes a couple of
## frames to return to zero).
const MAX_STOP := 0.1
## Margin of the turns.
const TURN_TOLERANCE := deg_to_rad(1.0)
const SMOOTH_TOLERANCE := deg_to_rad(10.0)

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _walk: GXDKWalkMovement
var _camera: XRCamera3D
var _snap_turns := 0
var _jumps := 0
var _failures: Array[String] = []


func _ready() -> void:
	var folder := Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, -2), Vector3(12, 0.1, 14), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, Vector3(0, 1.5, WALL_FACE - WALL_THICKNESS * 0.5),
		Vector3(8, 3, WALL_THICKNESS), Color(0.6, 0.45, 0.35))
	# Before the player, like an autoload: that way the player finds the head tracker.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "walk_movement", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	# As a game would set it up: child of the CharacterBody3D, next to the GXDKLocomotionHandler.
	_walk = GXDKWalkMovement.new()
	_walk.name = "GXDKWalkMovement"
	_walk.jump_enabled = true
	_walk.crouch_enabled = true
	_walk.snap_turned.connect(func(_angle: float) -> void: _snap_turns += 1)
	_walk.jumped.connect(func() -> void: _jumps += 1)
	_player.add_child(_walk)
	add_child(_player)
	_camera = _player.get_node("XROrigin3D/XRCamera3D") as XRCamera3D
	await _physics(60)

	await _check_walk(KEY_W, Vector3.FORWARD, _walk.forward_speed, "forwards")
	await _check_walk(KEY_S, Vector3.BACK, _walk.backward_speed, "backwards")
	await _check_walk(KEY_D, Vector3.RIGHT, _walk.strafe_speed, "to the right")
	await _check_knockback()
	await _check_crouch()
	await _check_snap_turn()
	await _check_jump(4.0, true, 0.6, 1.0)
	# v² / 2g: 2.4 m/s rise about 0.3 m.
	await _check_jump(2.4, true, 0.22, 0.38)
	# GXDK Advance (P53): resting on the floor, the raycast body no longer brakes the jump, with
	# or without keeping the impulse.
	await _check_jump(4.0, false, 0.6, 1.0)
	# With GXDKRaycastBody.compensate_gravity off it rests below the floor as before P53 and brakes
	# the jump without keeping the impulse (about 0.27 m at 4 m/s).
	var raycast := _player.get_node("GXDKRaycastBody") as GXDKRaycastBody
	raycast.compensate_gravity = false
	await _physics(60)
	await _check_jump(4.0, false, 0.1, 0.45)
	raycast.compensate_gravity = true
	await _physics(60)
	_walk.jump_velocity = 4.0
	_walk.keep_jump_impulse = true
	await _check_wall()
	if folder != "" and Bench.can_capture():
		await Bench.process_frames(get_tree(), 10)
		var path := await _sim.capture_screenshot(folder.path_join("walk_movement.png"))
		print("screenshot: ", path)
	await _check_smooth_turn()
	Bench.finish(get_tree(), "walk_movement", _failures)


## Walks [constant WALK_FRAMES] with the key and checks distance, drift and stop.
func _check_walk(key: Key, direction: Vector3, speed: float, label: String,
		factor := 1.0) -> void:
	var start := _player.global_position
	_hold_key(key, true)
	await _physics(WALK_FRAMES)
	_hold_key(key, false)
	var moved := _player.global_position - start
	await _physics(10)
	var after := _player.global_position - start
	var expected := speed * factor * WALK_FRAMES / float(Engine.physics_ticks_per_second)
	var along := moved.dot(direction)
	var drift := (moved - direction * along).length()
	print("%s: %.3f m (expected %.3f), drift %.3f m, after release %.3f m" % [label, along,
		expected, drift, (after - moved).length()])
	if absf(along - expected) > expected * SPEED_TOLERANCE:
		_failures.append("%s walks %.3f m instead of %.3f" % [label, along, expected])
	if drift > MAX_DRIFT:
		_failures.append("%s drifts %.3f m" % [label, drift])
	if (after - moved).length() > MAX_STOP:
		_failures.append("%s does not stop on release (%.3f m)" % [label, (after - moved).length()])


## The game pushes the standing player 3 m/s to the side: walking does not stop it dead, the
## floor's friction does (about 0.5 m with the handler's drag).
func _check_knockback() -> void:
	await _physics(10)
	var start := _player.global_position
	_player.velocity += Vector3(3.0, 0.0, 0.0)
	await _physics(2)
	var early := _player.velocity.x
	await _physics(58)
	var moved := _player.global_position - start
	print("knockback: 3 m/s to the side, %.2f m/s two frames later, slides %.3f m, then %.3f m/s"
		% [early, moved.x, _player.velocity.length()])
	if moved.x < 0.3 or early < 2.0:
		_failures.append("knockback: walking cancels it (%.2f m/s after two frames, %.3f m)" % [
			early, moved.x])
	if _player.velocity.slide(Vector3.UP).length() > 0.05:
		_failures.append("knockback: it does not slow down (%s)" % _player.velocity)
	_player.global_position = start
	await _physics(10)


func _check_crouch() -> void:
	await _tap_key(KEY_DOWN)
	if not _walk.crouched:
		_failures.append("the down arrow does not crouch")
		return
	await _check_walk(KEY_W, Vector3.FORWARD, _walk.forward_speed, "agachado",
		_walk.crouch_speed_factor)
	await _tap_key(KEY_DOWN)
	if _walk.crouched:
		_failures.append("the down arrow does not stand up")


## Holds the right arrow: a single step even if it stays pushed; the left one undoes it.
func _check_snap_turn() -> void:
	var yaw0 := _yaw()
	_hold_key(KEY_RIGHT, true)
	await _physics(30)
	_hold_key(KEY_RIGHT, false)
	await _physics(10)
	var turned := wrapf(_yaw() - yaw0, -PI, PI)
	print("snap turn with the arrow held: %.1f° in %d steps" % [rad_to_deg(turned),
		_snap_turns])
	if _snap_turns != 1 or absf(turned + _walk.snap_turn_angle) > TURN_TOLERANCE:
		_failures.append("the held right arrow turns %.1f° in %d steps (one step of -%.0f°)"
			% [rad_to_deg(turned), _snap_turns, rad_to_deg(_walk.snap_turn_angle)])
	await _tap_key(KEY_LEFT)
	turned = wrapf(_yaw() - yaw0, -PI, PI)
	if absf(turned) > TURN_TOLERANCE:
		_failures.append("the left arrow does not undo the step (%.1f° left)"
			% rad_to_deg(turned))


func _check_jump(velocity: float, keep: bool, lo: float, hi: float) -> void:
	_walk.jump_velocity = velocity
	_walk.keep_jump_impulse = keep
	_jumps = 0
	var label := "jump %.1f m/s%s" % [velocity, "" if keep else " without keep_jump_impulse"]
	var y0 := _player.global_position.y
	var top := y0
	_hold_key(KEY_UP, true)
	for i in 60:
		await _physics(1)
		top = maxf(top, _player.global_position.y)
	_hold_key(KEY_UP, false)
	await _physics(30)
	var rise := top - y0
	var landed := _player.global_position.y - y0
	print("%s: rises %.3f m, %d jumps, comes back to %.3f m" % [label, rise, _jumps, landed])
	if _jumps != 1:
		_failures.append("%s: the held up arrow jumps %d times" % [label, _jumps])
	if rise < lo or rise > hi:
		_failures.append("%s: the jump rises %.3f m (between %.2f and %.2f)" % [label, rise, lo,
			hi])
	if absf(landed) > 0.05:
		_failures.append("%s: after the jump it does not come back to the floor (%.3f m)"
			% [label, landed])


## Walks three seconds towards the wall: it has to reach it and not go through.
func _check_wall() -> void:
	var nearest_body := INF
	var nearest_camera := INF
	_hold_key(KEY_W, true)
	for i in 180:
		await _physics(1)
		nearest_body = minf(nearest_body, _player.global_position.z - WALL_FACE)
		nearest_camera = minf(nearest_camera, _camera.global_position.z - WALL_FACE)
	_hold_key(KEY_W, false)
	await _physics(10)
	print("against the wall: body %.3f m from the face, camera %.3f m" % [nearest_body,
		nearest_camera])
	if nearest_body > 0.6:
		_failures.append("it does not reach the wall (stays %.3f m away)" % nearest_body)
	if nearest_body < 0.0 or nearest_camera < 0.0:
		_failures.append("it goes through the wall (body %.3f m, camera %.3f m)" % [nearest_body,
			nearest_camera])


func _check_smooth_turn() -> void:
	_walk.turn_mode = GXDKWalkMovement.TurnMode.SMOOTH
	var yaw0 := _yaw()
	_hold_key(KEY_LEFT, true)
	await _physics(Engine.physics_ticks_per_second)
	_hold_key(KEY_LEFT, false)
	await _physics(5)
	var turned := wrapf(_yaw() - yaw0, -PI, PI)
	print("smooth turn in one second: %.1f°" % rad_to_deg(turned))
	if absf(turned - _walk.smooth_turn_speed) > SMOOTH_TOLERANCE:
		_failures.append("the smooth turn turns %.1f° in one second, not %.0f°" % [
			rad_to_deg(turned), rad_to_deg(_walk.smooth_turn_speed)])


## Camera yaw in the world (0 = looking at -Z; positive, to the left).
func _yaw() -> float:
	var back := _camera.global_basis.z
	return atan2(back.x, back.z)


func _tap_key(key: Key) -> void:
	_hold_key(key, true)
	await _physics(5)
	_hold_key(key, false)
	await _physics(5)


func _hold_key(key: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = pressed
	Input.parse_input_event(e)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
