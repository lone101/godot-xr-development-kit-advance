#-------------------------------------------------------------------------------
# bench_zone_detection.gd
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

## Medida (no prueba): coste de detectar zonas (KIT-09). [code]m[/code] esferas de 4 m con un
## [Area3D] cada una (capa y máscara solo del jugador), o la misma comprobación por distancia en
## GDScript, mientras el jugador recorre la cuadrícula a 10 m/s durante 900 frames.
## Uso: [code]--headless --fixed-fps 90 res://tests/bench/bench_zone_detection.tscn -- m=100
## mode=area|distance|none out=areas.jsonl[/code]

const ZONE_SPACING := 12.0
const ZONE_RADIUS := 4.0
const SPEED := 10.0

var m := 10
var mode := "area"
var out_path := "areas.jsonl"

var _player: CharacterBody3D
var _centres := PackedVector3Array()
var _inside := PackedByteArray()
var _t_prev := 0
var _frame_us := PackedFloat64Array()
var _code_us := PackedFloat64Array()
var _entries := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		match kv[0]:
			"m": m = int(kv[1])
			"mode": mode = kv[1]
			"out": out_path = kv[1]
	process_physics_priority = -1000
	_player = CharacterBody3D.new()
	_player.collision_layer = GXDKPhysicsLayers.PLAYER_PROBE
	_player.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	shape.shape = capsule
	_player.add_child(shape)
	add_child(_player)
	var side := int(ceil(sqrt(float(m))))
	for z in range(m):
		var centre := Vector3((z % side) * ZONE_SPACING, 0, (z / side) * ZONE_SPACING)
		_centres.append(centre)
		_inside.append(0)
		if mode == "area":
			var area := Area3D.new()
			area.collision_layer = GXDKPhysicsLayers.ZONE
			area.collision_mask = GXDKPhysicsLayers.PLAYER_PROBE
			area.monitorable = false
			var area_shape := CollisionShape3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = ZONE_RADIUS
			area_shape.shape = sphere
			area.add_child(area_shape)
			area.position = centre
			area.body_entered.connect(_on_entered)
			add_child(area)
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	var t := Time.get_ticks_usec()
	if _t_prev != 0:
		_frame_us.append(t - _t_prev)
	_t_prev = t
	var side := int(ceil(sqrt(float(m))))
	var width := maxf(ZONE_SPACING, side * ZONE_SPACING)
	_player.global_position = Vector3(fmod(_frame_us.size() * SPEED / 90.0, width), 0, 0)
	if mode != "distance":
		return
	var t0 := Time.get_ticks_usec()
	var p := _player.global_position
	for z in range(_centres.size()):
		var now_inside := 1 if _centres[z].distance_squared_to(p) < ZONE_RADIUS * ZONE_RADIUS else 0
		if now_inside != _inside[z]:
			_inside[z] = now_inside
			_entries += now_inside
	_code_us.append(Time.get_ticks_usec() - t0)


func _on_entered(_body: Node3D) -> void:
	_entries += 1


func _run() -> void:
	for i in range(60):
		await get_tree().physics_frame
	_frame_us.clear()
	_code_us.clear()
	for i in range(900):
		await get_tree().physics_frame
	var sorted := _frame_us.duplicate()
	sorted.sort()
	var total := 0.0
	for v in sorted:
		total += v
	var code_total := 0.0
	for v in _code_us:
		code_total += v
	var r := {
		"engine": "jolt" if ClassDB.class_exists("JoltPhysicsServer3D") else "godot",
		"m": m,
		"mode": mode,
		"mean": total / sorted.size(),
		"p50": sorted[sorted.size() / 2],
		"p95": sorted[int(sorted.size() * 0.95)],
		"max": sorted[sorted.size() - 1],
		"code_mean": code_total / maxi(1, _code_us.size()),
		"entries": _entries,
	}
	var file := FileAccess.open(out_path,
			FileAccess.READ_WRITE if FileAccess.file_exists(out_path) else FileAccess.WRITE)
	file.seek_end()
	file.store_line(JSON.stringify(r))
	file.close()
	print("DONE zones ", JSON.stringify(r))
	get_tree().quit()
