#-------------------------------------------------------------------------------
# test_floor_rest.gd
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

## Headless test of where the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) rests on a flat floor (fork issue #97, patch
## P53): with the [GXDKDesktopSimulator]'s head, the body must rest within [constant TOLERANCE]
## of the floor at 60, 72, 90 and 120 physics ticks per second and at 60 Hz with
## [member Engine.time_scale] 4. Before P53 the [GXDKRaycastBody]'s PID had to hold gravity with
## a height error, and the body rested 0.192 m below the floor at 60 Hz.
## Usage: [code]res://tests/test_floor_rest.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
## Most the body can be off the floor once at rest (m).
const TOLERANCE := 0.01
## Height the player is dropped from (m).
const DROP := 0.5
## Physics ticks per second to check.
const RATES := [60, 72, 90, 120]

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(20, 0.1, 20), Color(0.35, 0.35, 0.38))
	# Before the player, like an autoload: that way the player finds the head tracker.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "floor_rest", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	add_child(_player)

	for rate in RATES:
		await _check_rest(rate, 1.0)
	await _check_rest(60, 4.0)
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	Bench.finish(get_tree(), "floor_rest", _failures)


## Drops the player from [constant DROP] above the floor, lets it settle for two seconds and checks
## the body's height over half a second more.
func _check_rest(rate: int, time_scale: float) -> void:
	Engine.physics_ticks_per_second = rate
	Engine.time_scale = time_scale
	_player.global_transform = Transform3D(Basis(), Vector3(0, DROP, 0))
	_player.velocity = Vector3.ZERO
	await Bench.physics_frames(get_tree(), rate * 2)
	var low := INF
	var high := -INF
	for i in rate / 2:
		await get_tree().physics_frame
		low = minf(low, _player.global_position.y)
		high = maxf(high, _player.global_position.y)
	var label := "%d Hz, time scale %.0f" % [rate, time_scale]
	print("%s: the body rests between %.4f and %.4f m" % [label, low, high])
	if absf(low) > TOLERANCE or absf(high) > TOLERANCE:
		_failures.append("%s: the body rests between %.3f and %.3f m, not at the floor" % [label,
			low, high])
