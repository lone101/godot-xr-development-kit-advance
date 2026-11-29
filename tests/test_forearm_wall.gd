#-------------------------------------------------------------------------------
# test_forearm_wall.gd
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

## Headless test of [GXDKForearmCollision] (from the game's
## [code]poc/colision_manos/prueba_antebrazo[/code]): a low wall between the elbow and the hand, and
## the controllers going down in front of it. The hand does not touch the wall; only the forearm can
## stop it. It is repeated without the forearms: with them, the right hand has to stay clearly
## higher.
## Usage: [code]res://tests/test_forearm_wall.tscn -- [mode 1|2|-1 both][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Top of the low wall.
const WALL_TOP := 1.03
## How much higher the hand has to stay with forearms than without them.
const MIN_LIFT := 0.1

var _failures: Array[String] = []
var _trackers: Array[XRControllerTracker] = []


func _ready() -> void:
	var only := Bench.arg_int(0, -1)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(10, 0.1, 10))
	# Low wall: z from -0.40 to -0.50, top at WALL_TOP.
	Bench.add_box(self, Vector3(0, WALL_TOP * 0.5, -0.45), Vector3(1.2, WALL_TOP, 0.1))
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	for mode in [1, 2]:
		if only > 0 and only != mode:
			continue
		var with_forearm: float = await _lower_hands(mode, true)
		var without: float = await _lower_hands(mode, false)
		print("%s: right hand at y=%.3f with forearms and y=%.3f without them" % [
			Bench.MODE_NAMES[mode], with_forearm, without])
		if with_forearm < without + MIN_LIFT:
			_failures.append("%s: the forearm does not stop the hand (%.3f with, %.3f without)" % [
				Bench.MODE_NAMES[mode], with_forearm, without])
	Bench.finish(get_tree(), "forearm_wall", _failures)


## Lowers the controllers from y=1.35 to y=0.75 at z=-0.62 and returns the final height of the right
## hand.
func _lower_hands(mode: int, with_forearm: bool) -> float:
	var player := Bench.make_player(mode)
	if not with_forearm:
		for n in ["LeftForearmCollision", "RightForearmCollision"]:
			player.get_node("XROrigin3D/" + n).free()
	add_child(player)
	var origin := player.get_node("XROrigin3D") as Node3D
	var hand := player.get_node("XROrigin3D/RightCollisionHand") as Node3D
	var forearm := player.get_node_or_null("XROrigin3D/RightForearmCollision")
	var palm_down := Basis.from_euler(Vector3(deg_to_rad(-10.0), 0.0, 0.0))
	for i in 150:
		var y := lerpf(1.35, 0.75, clampf((i - 20) / 80.0, 0.0, 1.0))
		for side in 2:
			Bench.set_grip_pose(_trackers[side], origin,
				Transform3D(palm_down, Vector3(-0.2 if side == 0 else 0.2, y, -0.62)))
		await get_tree().physics_frame
		if i % 30 == 29:
			print("  t=%3d controller_y=%.2f right_hand=%s offset=%s" % [i, y, hand.global_position,
				forearm.call("get_offset") if forearm else "-"])
	var final_y := hand.global_position.y
	player.queue_free()
	await get_tree().physics_frame
	return final_y
