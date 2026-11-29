#-------------------------------------------------------------------------------
# test_hand_wall.gd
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

## Headless test of the hands' collision (from the game's [code]poc/colision_manos[/code]): both
## simulated controllers go through a static wall at 1 m/s and the physical hand has to stay in
## front of its face, in the three avatar modes.
## Usage: [code]res://tests/test_hand_wall.tscn -- [mode 0|1|2|-1 all] [wall_layer][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
## z of the wall's face (the wall goes towards -z).
const WALL_FACE := -0.6
## How far the physical hand's origin can go past the wall's face.
const TOLERANCE := 0.02

var _failures: Array[String] = []
var _trackers: Array[XRControllerTracker] = []


func _ready() -> void:
	var only := Bench.arg_int(0, -1)
	var layer := Bench.arg_int(1, 1)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6))
	var wall := Bench.add_box(self, Vector3(0, 1.5, WALL_FACE - 0.1), Vector3(3, 3, 0.2))
	wall.collision_layer = layer
	wall.collision_mask = 0
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	for mode in 3:
		if only < 0 or only == mode:
			await _test_mode(mode)
	Bench.finish(get_tree(), "hand_wall", _failures)


func _test_mode(mode: int) -> void:
	var player := Bench.make_player(mode)
	add_child(player)
	var origin := player.get_node("XROrigin3D") as Node3D
	var hands: Array[Node3D] = [player.get_node("XROrigin3D/LeftCollisionHand"),
		player.get_node("XROrigin3D/RightCollisionHand")]
	# Controllers from z=-0.2 to z=-1.0 in 60 frames, and 60 more pushing.
	for i in 120:
		var z := lerpf(-0.2, -1.0, minf(i / 60.0, 1.0))
		for side in 2:
			var pos := Vector3(-0.2 if side == 0 else 0.2, 1.2, z)
			Bench.set_grip_pose(_trackers[side], origin, Transform3D(Basis(), pos))
		await get_tree().physics_frame
	for side in 2:
		var z := hands[side].global_position.z
		print("%s hand %d: z=%.3f (wall face at %.2f)" % [Bench.MODE_NAMES[mode], side, z,
			WALL_FACE])
		if z < WALL_FACE - TOLERANCE:
			_failures.append("%s: hand %d goes through the wall (z=%.3f)" % [
				Bench.MODE_NAMES[mode], side, z])
	player.queue_free()
	await get_tree().physics_frame
