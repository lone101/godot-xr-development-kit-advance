#-------------------------------------------------------------------------------
# bench_idle_work.gd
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

## Measurement (not a test): the idle cost of the components (fork issue #87). A scene with
## [code]n[/code] grabbables on the floor, each with a [GXDKGrabBehaviour] and a [GXDKCues] (no
## cues with [code]cues=0[/code]), [code]buttons[/code] [GXDKPressButton]s with a cap,
## [code]zones[/code] [GXDKHandZone]s, [code]snaps[/code] [GXDKSnapZone]s holding a body each and
## a [GXDKHeldAction], with two [GXDKPickup]s on controllers without trackers, holding nothing;
## with [code]player=1[/code] the test player (GXDK hands) and its fake controllers instead.
## Nothing is touched: it measures what the scene costs per frame while idle. It times the scripts
## of each physics frame and of each process frame (between a node that runs first and one that
## runs last, so the physics step and the rendering are left out) and counts the nodes that
## process. It only uses the public API, so the same file measures two commits.
## Usage: [code]--headless --fixed-fps 60 res://tests/bench/bench_idle_work.tscn -- n=100
## buttons=20 zones=5 snaps=5 player=0 cues=1 frames=600 label=new out=idle.jsonl[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var n := 100
var buttons := 20
var zones := 5
var snaps := 5
var player := 0
var cues := 1
var frames := 600
var label := ""
var out_path := ""

var _physics_us := PackedFloat64Array()
var _process_us := PackedFloat64Array()
var _physics_start := 0
var _process_start := 0
var _measuring := false


## Runs first and last in each frame: the time between is the scripts' time.
class Stamp:
	extends Node

	var bench: Node
	var last := false

	func _physics_process(_delta: float) -> void:
		bench.on_physics(last)

	func _process(_delta: float) -> void:
		bench.on_process(last)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		if kv.size() != 2:
			continue
		match kv[0]:
			"n": n = int(kv[1])
			"buttons": buttons = int(kv[1])
			"zones": zones = int(kv[1])
			"snaps": snaps = int(kv[1])
			"player": player = int(kv[1])
			"cues": cues = int(kv[1])
			"frames": frames = int(kv[1])
			"label": label = kv[1]
			"out": out_path = kv[1]
	for last in [false, true]:
		var stamp := Stamp.new()
		stamp.bench = self
		stamp.last = last
		stamp.process_physics_priority = 100000 if last else -100000
		stamp.process_priority = 100000 if last else -100000
		add_child(stamp)
	_build()
	_run.call_deferred()


func on_physics(last: bool) -> void:
	if not last:
		_physics_start = Time.get_ticks_usec()
	elif _measuring:
		_physics_us.append(Time.get_ticks_usec() - _physics_start)


func on_process(last: bool) -> void:
	if not last:
		_process_start = Time.get_ticks_usec()
	elif _measuring:
		_process_us.append(Time.get_ticks_usec() - _process_start)


func _build() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(40, 0.1, 40)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.05, 0)
	add_child(floor_body)
	if player:
		add_child(Bench.make_player(0))
		for side in 2:
			var t := XRControllerTracker.new()
			t.name = &"left_hand" if side == 0 else &"right_hand"
			t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 \
				else XRPositionalTracker.TRACKER_HAND_RIGHT
			t.set_pose(&"grip", Transform3D(Basis(), Vector3(-0.25 + 0.5 * side, 1.0, -0.2)),
				Vector3(), Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
			XRServer.add_tracker(t)
	else:
		# Two pickups on controllers without trackers: registered, holding nothing.
		var origin := XROrigin3D.new()
		for side in 2:
			var controller := XRController3D.new()
			controller.tracker = &"left_hand" if side == 0 else &"right_hand"
			controller.add_child(GXDKPickup.new())
			origin.add_child(controller)
		add_child(origin)
	var side_count := int(ceil(sqrt(float(maxi(n, 1)))))
	for i in n:
		var body := _make_body(Vector3((i % side_count) * 0.4 - 4.0, 0.05,
			(i / side_count) * 0.4 + 2.0))
		body.add_child(GXDKGrabBehaviour.new())
		if cues:
			body.add_child(GXDKCues.new())
	for i in buttons:
		var button := GXDKPressButton.new()
		button.position = Vector3(i * 0.1 - 1.0, 0.9, -1.5)
		var cap := Node3D.new()
		cap.name = "Cap"
		button.add_child(cap)
		button.cap = cap
		add_child(button)
	for i in zones:
		var zone := GXDKHandZone.new()
		zone.position = Vector3(i * 0.4 - 1.0, 1.2, -2.0)
		add_child(zone)
	for i in snaps:
		var zone := GXDKSnapZone.new()
		zone.position = Vector3(i * 0.4 - 1.0, 1.0, -3.0)
		add_child(zone)
		var body := _make_body(zone.position + Vector3(0, 0, -0.5))
		body.add_child(GXDKCues.new())
		zone.capture_node.call_deferred(body)
	add_child(GXDKHeldAction.new())


func _make_body(where: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.mass = 0.3
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.1, 0.1, 0.1)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.position = where
	return body


func _run() -> void:
	for i in 120:
		await get_tree().physics_frame
	var counts := _count_processing(get_tree().root)
	_measuring = true
	for i in frames:
		await get_tree().physics_frame
	_measuring = false
	var result := {
		"label": label, "n": n, "buttons": buttons, "zones": zones, "snaps": snaps,
		"player": player, "cues": cues, "frames": frames,
		"physics_nodes": counts[0], "process_nodes": counts[1],
		"physics_mean_us": _mean(_physics_us), "physics_median_us": _median(_physics_us),
		"process_mean_us": _mean(_process_us), "process_median_us": _median(_process_us),
	}
	print(JSON.stringify(result))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.READ_WRITE if FileAccess.file_exists(out_path)
			else FileAccess.WRITE)
		f.seek_end()
		f.store_line(JSON.stringify(result))
	get_tree().quit()


# [nodes with physics processing on, nodes with processing on], the two stamps left out.
func _count_processing(node: Node) -> Array[int]:
	var counts: Array[int] = [0, 0]
	for child in node.get_children(true):
		var below := _count_processing(child)
		counts[0] += below[0]
		counts[1] += below[1]
		if child is Stamp:
			continue
		if child.is_physics_processing():
			counts[0] += 1
		if child.is_processing():
			counts[1] += 1
	return counts


static func _mean(values: PackedFloat64Array) -> float:
	var sum := 0.0
	for v in values:
		sum += v
	return sum / maxi(values.size(), 1)


static func _median(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
