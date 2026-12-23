#-------------------------------------------------------------------------------
# test_body_hold.gd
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

## Headless test of holding and seating the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) with the [GXDKDesktopSimulator]:[br]
## 1. Without XR and without the simulator, [GXDKPhysicalMovementHandler] reports the missing head
## tracker as a single warning, not as an error (fork issue #104, P60).[br]
## 2. [member GXDKDesktopSimulator.activation_filter] and
## [member GXDKDesktopSimulator.disabled_path_prefixes] keep it off before it activates, with this
## scene's path; without them it activates (fork issue #103, P59).[br]
## 3. [method GXDKLocomotionHandler.get_locomotion_handler] finds the handler from a node below the
## body (fork issue #100, P56).[br]
## 4. [GXDKTeleport] aims with locomotion off by default; with
## [member GXDKTeleport.follow_locomotion_enabled] it does not, and an aim in progress is
## cancelled (P56).[br]
## 5. Inside a box, the body is lifted on top of it; with
## [member GXDKLocomotionHandler.body_locked] it stays put, in the air too, turning the head does
## not turn it and the teleport does not aim; [method GXDKLocomotionHandler.hold_body] does the same
## until [method GXDKLocomotionHandler.release_body] (fork issue #99, P55).[br]
## 6. [GXDKSeatAnchor] seats the player at once without XR: the body on the marker, the view facing
## its -Z with the eyes at [member GXDKSeatAnchor.eye_height], locomotion off; [method
## GXDKSeatAnchor.release] gives it back; standing, the neck goes above the marker and the view
## faces its -Z (fork issue #98, P54).[br]
## Usage: [code]res://tests/test_body_hold.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const RIGHT := GXDKDesktopSimulator.RIGHT
## Most a held body can move (m).
const HOLD_TOLERANCE := 0.001

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _camera: XRCamera3D
var _teleport: GXDKTeleport
var _teleport_events: Array[String] = []
var _failures: Array[String] = []


## Records the errors and warnings Godot logs.
class LogCapture extends Logger:
	var errors: Array[String] = []
	var warnings: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var text := "%s %s" % [code, rationale]
		if error_type == ERROR_TYPE_WARNING:
			warnings.append(text)
		else:
			errors.append(text)

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(30, 0.1, 30), Color(0.35, 0.35, 0.38))
	await _check_no_head_tracker()
	if not await _check_simulator_gate():
		Bench.finish(get_tree(), "body_hold", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_teleport = GXDKTeleport.new()
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(_teleport)
	_player.add_child(GXDKWalkMovement.new())
	add_child(_player)
	_handler = _player.get_node("GXDKLocomotionHandler") as GXDKLocomotionHandler
	_camera = _player.get_node("XROrigin3D/XRCamera3D") as XRCamera3D
	_teleport.teleport_started.connect(func() -> void: _teleport_events.append("started"))
	_teleport.teleport_cancelled.connect(func() -> void: _teleport_events.append("cancelled"))
	await _physics(30)

	_check_handler_lookup()
	await _check_teleport_follow()
	await _check_hold()
	await _check_seat()
	await _check_stand()
	Bench.finish(get_tree(), "body_hold", _failures)


## 1. No head tracker and no XR: one warning for two players, no error.
func _check_no_head_tracker() -> void:
	var capture := LogCapture.new()
	OS.add_logger(capture)
	var players: Array[Node] = []
	for i in 2:
		var p := (load(PLAYER_SCENE) as PackedScene).instantiate()
		p.position = Vector3(10 + i * 2, 0, 10)
		add_child(p)
		players.append(p)
	await _physics(5)
	OS.remove_logger(capture)
	for p in players:
		p.queue_free()
	await _physics(2)
	var errors := capture.errors.filter(func(t: String) -> bool: return "head tracker" in t)
	var warnings := capture.warnings.filter(func(t: String) -> bool: return "head tracker" in t)
	print("no head tracker: %d errors, %d warnings" % [errors.size(), warnings.size()])
	if not errors.is_empty() or warnings.size() != 1:
		_failures.append("no head tracker: %d errors and %d warnings, not 0 and 1" % [errors.size(),
			warnings.size()])


## 2. The filter and the prefixes keep it off before it activates; without them it activates.
func _check_simulator_gate() -> bool:
	var seen: Array[String] = []
	GXDKDesktopSimulator.activation_filter = func(path: String) -> bool:
		seen.append(path)
		return not path.begins_with("res://tests/")
	var filtered := GXDKDesktopSimulator.new()
	var activations := [0]
	filtered.activated.connect(func() -> void: activations[0] += 1)
	add_child(filtered)
	var filtered_active := filtered.is_active()
	filtered.queue_free()
	GXDKDesktopSimulator.activation_filter = Callable()
	var prefixed := GXDKDesktopSimulator.new()
	prefixed.disabled_path_prefixes = PackedStringArray(["res://tests/test_body_hold"])
	prefixed.activated.connect(func() -> void: activations[0] += 1)
	add_child(prefixed)
	var prefixed_active := prefixed.is_active()
	prefixed.queue_free()
	await _physics(2)
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	print("simulator gate: filtered %s (paths %s), prefixed %s, %d activations, default %s" % [
		filtered_active, seen, prefixed_active, activations[0], _sim.is_active()])
	if filtered_active or prefixed_active or activations[0] != 0:
		_failures.append("simulator gate: filtered %s, prefixed %s, %d activations" % [
			filtered_active, prefixed_active, activations[0]])
	if seen.is_empty() or seen[0] != "res://tests/test_body_hold.tscn":
		_failures.append("simulator gate: the filter got %s" % [seen])
	if not _sim.is_active():
		_failures.append("simulator gate: the default simulator does not activate")
		return false
	return true


## 3. The handler is found from any node below the body.
func _check_handler_lookup() -> void:
	var outside := Node3D.new()
	add_child(outside)
	var from_camera := GXDKLocomotionHandler.get_locomotion_handler(_camera)
	var from_teleport := GXDKLocomotionHandler.get_locomotion_handler(_teleport)
	var from_body := GXDKLocomotionHandler.get_locomotion_handler(_player)
	var from_outside := GXDKLocomotionHandler.get_locomotion_handler(outside)
	outside.queue_free()
	print("handler lookup: camera %s, teleport %s, body %s, outside %s" % [from_camera == _handler,
		from_teleport == _handler, from_body == _handler, from_outside])
	if from_camera != _handler or from_teleport != _handler or from_body != _handler \
			or from_outside != null:
		_failures.append("handler lookup: camera %s, teleport %s, body %s, outside %s" % [
			from_camera, from_teleport, from_body, from_outside])


## 4. The teleport and locomotion_enabled.
func _check_teleport_follow() -> void:
	_handler.locomotion_enabled = false
	_teleport_events.clear()
	await _click()
	var default_aims := _teleport_events.duplicate()
	await _stop_aim()
	_teleport.follow_locomotion_enabled = true
	_teleport_events.clear()
	await _click()
	var following := _teleport_events.duplicate()
	await _stop_aim()
	_handler.locomotion_enabled = true
	_teleport_events.clear()
	await _click()
	_handler.locomotion_enabled = false
	await _physics(3)
	var cancelled := _teleport_events.duplicate()
	await _stop_aim()
	_handler.locomotion_enabled = true
	_teleport.follow_locomotion_enabled = false
	print("teleport: locomotion off %s; following it %s; turned off while aiming %s" % [
		default_aims, following, cancelled])
	if default_aims != ["started"]:
		_failures.append("teleport: by default, locomotion off gives %s" % [default_aims])
	if not following.is_empty():
		_failures.append("teleport: following locomotion_enabled, off gives %s" % [following])
	if cancelled != ["started", "cancelled"]:
		_failures.append("teleport: locomotion off while aiming gives %s" % [cancelled])


## 5. A held body stays where it is put.
func _check_hold() -> void:
	var bed := Bench.add_box(self, Vector3(0, 0.2, -4), Vector3(2, 0.4, 1.5),
		Color(0.5, 0.4, 0.35))
	await _place(Vector3(0, 0, -4))
	await _physics(120)
	var lifted := _player.global_position.y
	var changes: Array[bool] = []
	_handler.body_held_changed.connect(func(held: bool) -> void: changes.append(held))
	_handler.body_locked = true
	await _place(Vector3(0, 0, -4))
	var yaw := _player.global_basis.z
	_sim.set_head_rotation(60.0, 0.0)
	await _physics(120)
	var in_bed := _player.global_position
	var turned := rad_to_deg(yaw.angle_to(_player.global_basis.z))
	_sim.set_head_rotation(0.0, 0.0)
	await _place(Vector3(3, 1, 0))
	await _physics(60)
	var in_air := _player.global_position
	_teleport_events.clear()
	await _click()
	var teleport_held := _teleport_events.duplicate()
	await _stop_aim()
	_handler.body_locked = false
	var who := Node.new()
	add_child(who)
	_handler.hold_body(who)
	var held_by_node := _handler.is_body_held()
	await _physics(30)
	var still := _player.global_position
	_handler.release_body(who)
	who.queue_free()
	await _physics(60)
	var fallen := _player.global_position.y
	bed.queue_free()
	print("hold: lifted to %.3f m without it; held in the bed at %s, turned %.1f degrees; in the air"
		% [lifted, in_bed, turned] + " %s; teleport %s; by a node %s at %s; released at %.3f m; %s"
		% [in_air, teleport_held, held_by_node, still, fallen, changes])
	if lifted < 0.3:
		_failures.append("hold: without holding, the bed only lifts the body to %.3f m" % lifted)
	if in_bed.distance_to(Vector3(0, 0, -4)) > HOLD_TOLERANCE or turned > 0.5:
		_failures.append("hold: the held body moves to %s and turns %.1f degrees" % [in_bed,
			turned])
	if in_air.distance_to(Vector3(3, 1, 0)) > HOLD_TOLERANCE:
		_failures.append("hold: the held body in the air moves to %s" % in_air)
	if not teleport_held.is_empty():
		_failures.append("hold: the teleport aims while the body is held (%s)" % [teleport_held])
	if not held_by_node or still.distance_to(Vector3(3, 1, 0)) > HOLD_TOLERANCE:
		_failures.append("hold: hold_body() holds %s, the body at %s" % [held_by_node, still])
	if fallen > 0.05:
		_failures.append("hold: released, the body does not fall (%.3f m)" % fallen)
	if changes != [true, false, true, false]:
		_failures.append("hold: body_held_changed gives %s" % [changes])


## 6. Seated on a marker, without XR.
func _check_seat() -> void:
	await _place(Vector3.ZERO)
	await _physics(20)
	_sim.set_head_rotation(40.0, 0.0)
	await _physics(5)
	var seat := GXDKSeatAnchor.new()
	seat.eye_height = 0.8
	add_child(seat)
	seat.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(2, 0.45, -1))
	var signals: Array[String] = []
	seat.seated.connect(func(_p: CharacterBody3D) -> void: signals.append("seated"))
	seat.released.connect(func(_p: CharacterBody3D) -> void: signals.append("released"))
	var frame := Engine.get_physics_frames()
	var ok: bool = await seat.seat(_player)
	var waited := Engine.get_physics_frames() - frame
	await _physics(30)
	var eyes := seat.global_transform.affine_inverse() * _camera.global_position
	var facing := rad_to_deg((-_camera.global_basis.z).slide(Vector3.UP).angle_to(
		-seat.global_basis.z))
	var body := _player.global_position.distance_to(seat.global_position)
	var locomotion := _handler.locomotion_enabled
	var held := _handler.is_body_held()
	seat.release()
	await _physics(5)
	print("seat: %s after %d frames; eyes at %s from the marker, facing %.1f degrees off, body %.3f m"
		% [ok, waited, eyes, facing, body] + " off; locomotion %s, held %s; released: %s, %s; %s"
		% [locomotion, held, _handler.locomotion_enabled, _handler.is_body_held(), signals])
	if not ok or waited > 0:
		_failures.append("seat: seat() gives %s after %d frames without XR" % [ok, waited])
	if eyes.distance_to(Vector3(0, 0.8, 0)) > 0.01:
		_failures.append("seat: the eyes are at %s from the marker, not 0.8 above it" % eyes)
	if facing > 2.0 or body > HOLD_TOLERANCE:
		_failures.append("seat: the view is %.1f degrees off the marker's -Z, the body %.3f m off"
			% [facing, body])
	if locomotion or not held:
		_failures.append("seat: seated, locomotion %s and held %s" % [locomotion, held])
	if not _handler.locomotion_enabled or _handler.is_body_held() or seat.is_seated():
		_failures.append("seat: release() leaves locomotion %s, held %s, seated %s" % [
			_handler.locomotion_enabled, _handler.is_body_held(), seat.is_seated()])
	if signals != ["seated", "released"]:
		_failures.append("seat: signals %s" % [signals])
	seat.queue_free()
	_sim.set_head_rotation(0.0, 0.0)
	await _physics(30)


## 6b. Standing on a marker: the view faces its -Z, the body stays near it.
func _check_stand() -> void:
	_sim.set_head_rotation(-70.0, 0.0)
	await _physics(10)
	var spot := GXDKSeatAnchor.new()
	spot.hold_body = false
	spot.stop_locomotion = false
	spot.eye_height = 0.0
	add_child(spot)
	spot.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(-30.0)), Vector3(-2, 0, 1))
	await spot.seat(_player)
	await _physics(60)
	var facing := rad_to_deg((-_camera.global_basis.z).slide(Vector3.UP).angle_to(
		-spot.global_basis.z))
	var off := Vector2(_player.global_position.x - spot.global_position.x,
		_player.global_position.z - spot.global_position.z).length()
	var eyes := _camera.global_position.y - _player.global_position.y
	spot.release()
	spot.queue_free()
	print("stand: facing %.1f degrees off, body %.3f m off the marker, eyes %.3f m up" % [facing,
		off, eyes])
	if facing > 2.0 or off > 0.02:
		_failures.append("stand: facing %.1f degrees off, the body %.3f m off" % [facing, off])
	var calibrated: float = (_player.get_node("XROrigin3D/GXDKPhysicalMovementHandler")
		as GXDKPhysicalMovementHandler).player_target_eye_height
	if absf(eyes - calibrated) > 0.02:
		_failures.append("stand: the eyes are %.3f m above the body, not the calibrated %.2f" % [
			eyes, calibrated])


func _click() -> void:
	_sim.set_hand_input(RIGHT, &"primary_click", true)
	await _physics(3)
	_sim.set_hand_input(RIGHT, &"primary_click", false)
	await _physics(3)


## Ends an aim without teleporting (a disabled teleport forgets its button, P17).
func _stop_aim() -> void:
	_teleport.enabled = false
	await _physics(2)
	_teleport.enabled = true
	await _physics(2)


func _place(pos: Vector3) -> void:
	_player.global_transform = Transform3D(Basis(), pos)
	_player.velocity = Vector3.ZERO
	await _physics(1)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
