#-------------------------------------------------------------------------------
# test_mantle.gd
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

## Headless test of [GXDKMantleMovement] with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]. A 1.5 m
## block stands in front of the player; the right hand grabs its top edge (a static handhold, so
## GXDK climbs) and goes down, which pushes the body up. It checks that the mantle starts when
## the head is high enough, that the player ends up standing on top of the block past the edge, that
## the hand lets go and the handler gets control back, with [constant GXDKMantleMovement.FADE] and
## [constant GXDKMantleMovement.SMOOTH]; that a low ceiling over the ledge blocks it
## ([signal GXDKMantleMovement.mantle_blocked]) and that a handhold in the
## [code]gxdk_no_mantle[/code] group never mantles; and that turning
## [member GXDKLocomotionHandler.locomotion_enabled] off in the middle of the fade finishes the
## mantle at once (on top, the fade cleared) instead of leaving the screen half dark; and that
## [method GXDKMantleMovement.get_last_handhold] gives the block (fork issue #101).
## Usage: [code]res://tests/test_mantle.tscn -- [folder][/code] (with a folder and without
## [code]--headless[/code], it saves a screenshot on top of the block).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const RIGHT := GXDKDesktopSimulator.RIGHT
## Top of the block and its face towards the player (the player starts at z = 0 looking at -Z).
const LEDGE_TOP := 1.5
const LEDGE_FACE := -0.6
const LEDGE_DEPTH := 2.0
## Grabbable and walkable: layer 1 (the player stands on it) and the handle layer (the pickup grabs
## it).
const LEDGE_LAYERS := 1 | GXDKHandle.DEFAULT_LAYER
## Most the body can end off its resting height on the top surface.
const FEET_TOLERANCE := 0.08

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _mantle: GXDKMantleMovement
var _pickup: GXDKPickup
var _ledge: StaticBody3D
var _ceiling: StaticBody3D
var _events: Array = []
var _folder := ""
var _rest_y := NAN
var _failures: Array[String] = []


func _ready() -> void:
	_folder = Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(20, 0.1, 20), Color(0.35, 0.35, 0.38))
	_ledge = Bench.add_box(self, Vector3(0, LEDGE_TOP * 0.5, LEDGE_FACE - LEDGE_DEPTH * 0.5),
		Vector3(3, LEDGE_TOP, LEDGE_DEPTH), Color(0.6, 0.45, 0.35))
	_ledge.collision_layer = LEDGE_LAYERS
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "mantle", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_mantle = GXDKMantleMovement.new()
	_mantle.name = "GXDKMantleMovement"
	_mantle.mantle_started.connect(func(_t: Vector3) -> void: _events.append("started"))
	_mantle.mantle_finished.connect(func(_t: Vector3) -> void: _events.append("finished"))
	_mantle.mantle_blocked.connect(func(_t: Vector3) -> void: _events.append("blocked"))
	_player.add_child(_mantle)
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(_pickup)
	add_child(_player)
	_handler = _player.get_node("GXDKLocomotionHandler") as GXDKLocomotionHandler
	if not _mantle._get_configuration_warnings().is_empty():
		_failures.append("warnings after GXDKRaycastBody: %s" % [_mantle._get_configuration_warnings()])
	await _physics(60)

	await _check_mantle(GXDKMantleMovement.Mode.FADE, "fade")
	if _folder != "" and Bench.can_capture():
		_sim.set_head_rotation(0.0, -20.0)
		await Bench.process_frames(get_tree(), 10)
		print("screenshot: ", await _sim.capture_screenshot(_folder.path_join("mantle.png")))
		_sim.set_head_rotation(0.0, 0.0)
	await _check_mantle(GXDKMantleMovement.Mode.SMOOTH, "smooth")
	await _check_blocked()
	await _check_excluded()
	await _check_paused()
	Bench.finish(get_tree(), "mantle", _failures)


## Climbs and pushes up: it has to end on top of the block.
func _check_mantle(mode: GXDKMantleMovement.Mode, label: String) -> void:
	await _reset_player()
	_mantle.mode = mode
	_events.clear()
	var top := 0.0
	await _climb_and_push(func() -> void: top = maxf(top, _player.global_position.y))
	for i in 90:
		await _physics(1)
		top = maxf(top, _player.global_position.y)
		if _events.has("finished"):
			break
	await _physics(60)
	var pos := _player.global_position
	print("%s: events %s, feet at y %.3f z %.3f, hand holds %s, control %s" % [label, _events,
		pos.y, pos.z, _pickup.has_picked_up(), _handler.get_active_provider()])
	if _events != ["started", "finished"]:
		_failures.append("%s: the mantle gives %s, not started and finished" % [label, _events])
	# GXDKRaycastBody holds the body a bit below any floor: compare with how it rests on the ground.
	if absf(pos.y - (LEDGE_TOP + _rest_y)) > FEET_TOLERANCE:
		_failures.append("%s: the body ends at %.3f m, not resting on the top (%.3f)" % [label,
			pos.y, LEDGE_TOP + _rest_y])
	if pos.z > LEDGE_FACE - 0.2:
		_failures.append("%s: the player ends at z %.3f, not past the edge" % [label, pos.z])
	if _pickup.has_picked_up():
		_failures.append("%s: the hand still holds the ledge" % label)
	if _handler.get_active_provider() != null or _mantle.is_mantling():
		_failures.append("%s: the mantle keeps control" % label)
	# Fork issue #101: it tells which handhold it climbed from.
	if _mantle.get_last_handhold() != _ledge:
		_failures.append("%s: get_last_handhold() gives %s, not the ledge" % [label,
			_mantle.get_last_handhold()])


## A ceiling 1.2 m over the ledge: there is no room, it does not mantle and reports it once.
func _check_blocked() -> void:
	await _reset_player()
	_mantle.mode = GXDKMantleMovement.Mode.FADE
	_ceiling = Bench.add_box(self, Vector3(0, LEDGE_TOP + 1.2 + 0.1, LEDGE_FACE - 1.0),
		Vector3(3, 0.2, 1.6), Color(0.5, 0.5, 0.55))
	_events.clear()
	await _climb_and_push()
	await _physics(40)
	print("blocked: events %s, feet at y %.3f" % [_events, _player.global_position.y])
	if _events != ["blocked"]:
		_failures.append("with a low ceiling the mantle gives %s, not one blocked" % [_events])
	_ceiling.queue_free()


## A handhold in the gxdk_no_mantle group never mantles.
func _check_excluded() -> void:
	await _reset_player()
	_ledge.add_to_group(&"gxdk_no_mantle")
	_events.clear()
	await _climb_and_push()
	await _physics(40)
	print("excluded: events %s" % [_events])
	if not _events.is_empty():
		_failures.append("a handhold in gxdk_no_mantle gives %s" % [_events])
	_ledge.remove_from_group(&"gxdk_no_mantle")


## Locomotion goes off during the fade out: the mantle finishes now, the screen is not left dark.
func _check_paused() -> void:
	await _reset_player()
	_mantle.mode = GXDKMantleMovement.Mode.FADE
	_events.clear()
	await _climb_and_push()
	await _physics(3)
	var fade_before: float = _mantle._fade.fade if _mantle._fade else 0.0
	_handler.locomotion_enabled = false
	await _physics(5)
	var fade_after: float = _mantle._fade.fade if _mantle._fade else 0.0
	# The raycast body never pauses: it settles the body on the top.
	await _physics(60)
	var pos := _player.global_position
	print("paused: fade %.2f when locomotion goes off, %.2f after; events %s, mantling %s, " % [
		fade_before, fade_after, _events, _mantle.is_mantling()]
		+ "feet at y %.3f, control %s" % [pos.y, _handler.get_active_provider()])
	if fade_before <= 0.0:
		_failures.append("paused: the fade had not started (%.2f)" % fade_before)
	if fade_after > 0.0 or _mantle.is_mantling() or _events != ["started", "finished"]:
		_failures.append("paused: the fade stays at %.2f, mantling %s, events %s" % [fade_after,
			_mantle.is_mantling(), _events])
	if absf(pos.y - (LEDGE_TOP + _rest_y)) > FEET_TOLERANCE:
		_failures.append("paused: the body is at %.3f m, not on the top (%.3f)" % [pos.y,
			LEDGE_TOP + _rest_y])
	if _handler.get_active_provider() != null:
		_failures.append("paused: the mantle keeps control")
	_handler.locomotion_enabled = true
	await _physics(30)


## Grabs the top edge with the right hand and lowers the hand 40 cm (in the origin), which pushes
## the body up while climbing.
func _climb_and_push(each_frame := Callable()) -> void:
	_sim.reset_hands()
	await _physics(10)
	var grab := Transform3D(Basis(), Vector3(0.0, LEDGE_TOP - 0.03, LEDGE_FACE + 0.08))
	_sim.set_hand_global_transform(RIGHT, grab)
	await _physics(15)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(10)
	if not _pickup.is_climbing():
		_failures.append("the hand does not climb the ledge (holds %s)" % _pickup.get_picked_up())
		return
	var local := _sim.get_hand_transform(RIGHT)
	for i in 40:
		var t := local
		t.origin.y -= 0.01 * (i + 1)
		_sim.set_hand_transform(RIGHT, t)
		await _physics(1)
		print("DEBUG push %d: body %s head %.3f active %s climbing %s mantling %s ledge %s" % [i,
			_player.global_position, _mantle._head_position().y, _handler.get_active_provider(),
			_pickup.is_climbing(), _mantle.is_mantling(), _mantle.find_ledge(_pickup)])
		if each_frame.is_valid():
			each_frame.call()
		if _mantle.is_mantling():
			break


func _reset_player() -> void:
	_sim.set_grip_locked(RIGHT, false)
	await _physics(5)
	if _pickup.has_picked_up():
		_pickup.drop_held_object()
	_player.global_position = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	_sim.reset_hands()
	await _physics(40)
	if is_nan(_rest_y):
		_rest_y = _player.global_position.y
		print("the body rests at %.3f m from the floor" % _rest_y)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
