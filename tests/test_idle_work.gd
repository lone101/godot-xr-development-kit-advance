#-------------------------------------------------------------------------------
# test_idle_work.gd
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

## Headless test of the idle work of the components (fork issue #87): what does not change is
## not written every frame, and what changes still is.[br]
## 1. A [GXDKPressButton] at rest does not write its cap's transform (enabled or disabled); a tip
## of the [code]gxdk_fingertip[/code] group pushes it down (pressed, the cap moves) and, once the
## tip leaves and the cap is back, the writes stop with the cap at its rest. A cap moved by
## someone else at rest is put back, as before.[br]
## 2. A [GXDKSnapZone] does not write the transform of the body it holds while the zone stays
## still; when the zone moves the body follows it (and stops being written when it stops), and a
## body moved by someone else is put back.
## Usage: [code]res://tests/test_idle_work.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")


## A node that counts how many times its transform is written.
class CountingCap:
	extends Node3D

	var writes := 0

	func _init() -> void:
		set_notify_local_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
			writes += 1


## A body that counts how many times its global transform changes.
class CountingBody:
	extends RigidBody3D

	var writes := 0

	func _init() -> void:
		set_notify_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			writes += 1


var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	await _physics(5)
	await _test_button()
	await _test_snap_zone()
	Bench.finish(get_tree(), "idle_work", _failures)


# 1. The cap of a button at rest is not written.
func _test_button() -> void:
	var button := GXDKPressButton.new()
	button.position = Vector3(0, 1, 0)
	var cap := CountingCap.new()
	cap.name = "Cap"
	cap.position = Vector3(0, -0.002, 0)
	button.add_child(cap)
	button.cap = cap
	var events: Array[String] = []
	button.pressed.connect(func(_by: Node3D) -> void: events.append("pressed"))
	button.released.connect(func(_by: Node3D) -> void: events.append("released"))
	add_child(button)
	var rest := cap.transform
	# Only the button's writes count (not the position set above).
	var set_up := cap.writes
	await _physics(30)
	var at_rest := cap.writes - set_up
	button.enabled = false
	await _physics(30)
	var disabled := cap.writes - set_up - at_rest
	button.enabled = true
	# A tip comes from above and pushes the cap 8 mm down (press at 6 mm).
	var tip := Node3D.new()
	tip.add_to_group(&"gxdk_fingertip")
	add_child(tip)
	tip.global_position = button.global_position + Vector3(0, 0.02, 0)
	await _physics(3)
	for i in 14:
		tip.global_position = button.global_position + Vector3(0, 0.02 - 0.002 * (i + 1), 0)
		await _physics(1)
	var pushed_offset := button.get_offset()
	var pushed_cap := cap.position.y
	var during := cap.writes
	tip.global_position = button.global_position + Vector3(0, 0.05, 0)
	await _physics(20)
	var after := cap.writes
	await _physics(30)
	var still := cap.writes - after
	var back := cap.transform == rest
	# Someone else moves the cap at rest: it is put back.
	cap.position = Vector3(0.01, 0, 0)
	await _physics(2)
	var restored := cap.transform == rest
	print("button: writes at rest %d, disabled %d; pushed %.4f m (cap at %.4f), %d writes; "
		% [at_rest, disabled, pushed_offset, pushed_cap, during] + "after %d frames still %d, "
		% [30, still] + "back %s, restored %s; events %s" % [back, restored, events])
	if at_rest != 0 or disabled != 0:
		_failures.append("button: the cap at rest is written %d times (%d disabled)"
			% [at_rest, disabled])
	if pushed_offset < 0.0075 or absf(pushed_cap - (-0.002 - pushed_offset)) > 0.0001 \
			or during == 0:
		_failures.append("button: pushed %.4f m, cap at %.4f" % [pushed_offset, pushed_cap])
	if events != ["pressed", "released"]:
		_failures.append("button: events %s" % [events])
	if still != 0 or not back:
		_failures.append("button: back at rest, %d writes in 30 frames (at the rest: %s)"
			% [still, back])
	if not restored:
		_failures.append("button: a cap moved by someone else at rest is not put back")
	tip.queue_free()
	button.queue_free()
	await _physics(5)


# 2. The body a still zone holds is not written; a moving zone takes it along.
func _test_snap_zone() -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0.5, 1, 0)
	add_child(holder)
	var zone := GXDKSnapZone.new()
	zone.detection_mask = 0
	holder.add_child(zone)
	var body := CountingBody.new()
	body.mass = 0.2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.1, 0.1, 0.1)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = Vector3(-0.5, 0.5, 0)
	await _physics(5)
	var offset := Transform3D(Basis(Vector3.UP, 0.4), Vector3(0, 0.05, 0))
	zone.capture_node(body, offset)
	await _physics(5)
	var start := body.writes
	await _physics(30)
	var still := body.writes - start
	var placed := _snapped(zone, body, offset)
	# The zone moves 30 cm in 15 frames: the body goes with it.
	var moving_start := body.writes
	var worst := 0.0
	for i in 15:
		holder.position.x = 0.5 + 0.02 * (i + 1)
		await _physics(1)
		worst = maxf(worst, _distance(zone, body, offset))
	var moving := body.writes - moving_start
	await _physics(2)
	var stopped_start := body.writes
	await _physics(30)
	var stopped := body.writes - stopped_start
	# Someone else moves the body: it is put back.
	body.global_position += Vector3(0, 0.3, 0)
	await _physics(2)
	var restored := _snapped(zone, body, offset)
	print("snap zone: %d writes in 30 still frames (placed %s); moving %d writes, worst %.5f m; "
		% [still, placed, moving, worst] + "stopped %d writes; restored %s" % [stopped, restored])
	if still != 0 or not placed:
		_failures.append("snap zone: %d writes while still (placed %s)" % [still, placed])
	if moving < 15 or worst > 0.0001:
		_failures.append("snap zone: moving, %d writes and %.5f m off" % [moving, worst])
	if stopped != 0:
		_failures.append("snap zone: %d writes after the zone stopped" % stopped)
	if not restored:
		_failures.append("snap zone: a body moved by someone else is not put back")
	zone.release_captured_body()
	holder.queue_free()
	body.queue_free()
	await _physics(5)


func _snapped(zone: GXDKSnapZone, body: Node3D, offset: Transform3D) -> bool:
	return _distance(zone, body, offset) < 0.0001


# How far the body is from where the zone puts it.
func _distance(zone: GXDKSnapZone, body: Node3D, offset: Transform3D) -> float:
	var want := zone.global_transform.orthonormalized() * offset
	return body.global_position.distance_to(want.origin) \
		+ (body.global_basis.x - want.basis.x).length()


func _physics(frames: int) -> void:
	await Bench.physics_frames(get_tree(), frames)
