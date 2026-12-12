#-------------------------------------------------------------------------------
# test_hand_freed.gd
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

## Headless test of a [GXDKCollisionHand] freed in game (patch P41, fork issue #77). The hand
## makes itself a collision exception of the player's [CharacterBody3D]; if it is freed and the
## exception stays, the physics server keeps its RID in the player's list and every
## [method PhysicsBody3D.get_collision_exceptions] (the floor ray of [GXDKRaycastBody] and the head
## fade of [GXDKPhysicalMovementHandler], every frame) logs an engine error about a null body.[br]
## The player of [code]body/gxdk_avatar_character_body_3d.tscn[/code] (GXDK hands) stands on the
## floor, with the avatar in each mode (GXDK hands, IK arms and full body, which also exclude the
## hands' RIDs from their floor rays); the right hand is freed with [method Node.queue_free], the
## left one with [method Object.free]. It fails if the player keeps a null exception, if the engine
## logs a null body error in the 30 frames after each one (or when the player is freed), if a
## script error is logged (the avatar used the freed hand) or if the player stops standing on the
## floor. It also takes a hand out of the tree and puts it back (a reparent): the hand must stay
## an exception of the player.
## Usage: [code]res://tests/test_hand_freed.tscn[/code]

## Counts the engine errors that talk about a null body.
class NullBodyLogger extends Logger:
	var count: int = 0

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		var text := "%s %s %s" % [function, code, rationale]
		if "body_get_object_instance_id" in text or "\"body\" is null" in text \
				or "get_rid" in text:
			count += 1


const Bench := preload("res://tests/gxdk_test_bench.gd")

var _player: CharacterBody3D
var _raycast_body: GXDKRaycastBody
var _logger := NullBodyLogger.new()
var _failures: Array[String] = []


func _ready() -> void:
	OS.add_logger(_logger)
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	for mode in 3:
		await _test_mode(mode)
	OS.remove_logger(_logger)
	Bench.finish(get_tree(), "hand_freed", _failures)


## The whole check with the avatar in [param mode] (0 GXDK hands, 1 IK arms, 2 full body); the
## player is freed at the end.
func _test_mode(mode: int) -> void:
	var player := Bench.make_player(mode)
	add_child(player)
	_player = player as CharacterBody3D
	_raycast_body = player.get_node("GXDKRaycastBody") as GXDKRaycastBody
	await Bench.physics_frames(get_tree(), 30)
	var left := player.get_node("XROrigin3D/LeftCollisionHand") as GXDKCollisionHand
	var right := player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	if not _player.get_collision_exceptions().has(left) \
			or not _player.get_collision_exceptions().has(right):
		_failures.append("mode %d: the hands are not collision exceptions of the player" % mode)

	# Out of the tree and back, as a reparent does: the hand stays an exception.
	var origin := left.get_parent()
	origin.remove_child(left)
	await Bench.physics_frames(get_tree(), 2)
	origin.add_child(left)
	await Bench.physics_frames(get_tree(), 5)
	if not _player.get_collision_exceptions().has(left):
		_failures.append("mode %d: the hand is no longer an exception of the player after a "
			% mode + "reparent")

	await _free_hand(mode, right, false)
	await _free_hand(mode, left, true)
	var errors := _logger.count
	player.queue_free()
	await Bench.physics_frames(get_tree(), 5)
	if _logger.count > errors:
		_failures.append("mode %d: %d null body errors freeing the player" % [mode,
			_logger.count - errors])


## Frees [param hand] (with [method Object.free] if [param direct]) and watches the player.
func _free_hand(mode: int, hand: GXDKCollisionHand, direct: bool) -> void:
	var label := "mode %d, %s" % [mode, "free()" if direct else "queue_free()"]
	var errors := _logger.count
	if direct:
		hand.free()
	else:
		hand.queue_free()
	await Bench.physics_frames(get_tree(), 30)
	errors = _logger.count - errors
	var nulls := 0
	for e in _player.get_collision_exceptions():
		if e == null:
			nulls += 1
	# get_collision_exceptions() above logs its own error for each null: not counted.
	print("%-21s null exceptions: %d | null body errors: %d | on floor: %s"
		% [label, nulls, errors, _raycast_body.is_on_floor()])
	if nulls > 0:
		_failures.append("%s: the player keeps %d null exceptions" % [label, nulls])
	if errors > 0:
		_failures.append("%s: %d null body errors in 30 frames" % [label, errors])
	if not _raycast_body.is_on_floor():
		_failures.append("%s: the player is not on the floor" % label)
