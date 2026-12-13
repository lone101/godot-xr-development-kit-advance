#-------------------------------------------------------------------------------
# test_collision_exception_timer.gd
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

## Headless test of the collision exception timer of [GXDK] (fork issue #4): three pairs of
## separated bodies, with the exception already released and no pending delay. A single tick of
## the timer has to remove all three. Before, when a pair was erased while iterating over the same
## array, the next one was skipped until the following tick. It also checks
## [method GXDK.update_body_exclude] (it changes the list only when the exceptions change) and that
## [method GXDK.check_body_collision], whose query is reused between calls (P43), still ignores an
## exception and sees the body again once it is removed.
## Usage: [code]res://tests/test_collision_exception_timer.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var pairs: Array = []
	for i in 3:
		var a := _make_body(Vector3(i * 4.0, 0.0, 0.0))
		var b := _make_body(Vector3(i * 4.0, 0.0, 2.0))
		pairs.append([a, b])
	for _i in 3:
		await get_tree().physics_frame

	for p in pairs:
		GXDK.add_collision_exception(p[0], p[1])
		GXDK.remove_collision_exception(p[0], p[1])
		# Without the one second wait: the next tick can already remove it.
		GXDK._find_collision_exception_pair(p[0], p[1], false).delay = 0.0

	GXDK._on_collision_check_timer()

	var left := 0
	for p in pairs:
		if GXDK._find_collision_exception_pair(p[0], p[1], false) != null:
			left += 1
		if not (p[0] as PhysicsBody3D).get_collision_exceptions().is_empty():
			_failures.append("%s still has its collision exception" % (p[0] as Node).name)
	if left > 0:
		_failures.append("after one tick %d of 3 pairs are left" % left)

	await _test_body_exclude()
	Bench.finish(get_tree(), "collision_exception_timer", _failures)


func _test_body_exclude() -> void:
	var a := _make_body(Vector3(0.0, 10.0, 0.0))
	var b := _make_body(Vector3(3.0, 10.0, 0.0))
	for _i in 2:
		await get_tree().physics_frame
	var at_b := Transform3D(Basis(), b.global_position)
	var exclude: Array[RID] = []
	var changes: Array[bool] = [GXDK.update_body_exclude(a, exclude)]
	var only_a := exclude.duplicate()
	changes.append(GXDK.update_body_exclude(a, exclude))
	var hits: Array[bool] = [GXDK.check_body_collision(a, at_b)]
	a.add_collision_exception_with(b)
	changes.append(GXDK.update_body_exclude(a, exclude))
	var with_b := exclude.duplicate()
	changes.append(GXDK.update_body_exclude(a, exclude))
	hits.append(GXDK.check_body_collision(a, at_b))
	a.remove_collision_exception_with(b)
	changes.append(GXDK.update_body_exclude(a, exclude))
	hits.append(GXDK.check_body_collision(a, at_b))
	hits.append(GXDK.check_body_collision(a, Transform3D(Basis(), Vector3(20.0, 10.0, 0.0))))
	print("update_body_exclude: changed %s, lists %s %s %s; check_body_collision at b %s" % [
		changes, only_a.size(), with_b.size(), exclude.size(), hits])
	if changes != [true, false, true, false, true]:
		_failures.append("update_body_exclude changed %s, expected [true, false, true, false, true]"
			% [changes])
	if only_a != [a.get_rid()] or with_b != [a.get_rid(), b.get_rid()] \
			or exclude != [a.get_rid()]:
		_failures.append("update_body_exclude gave the wrong RIDs")
	if hits != [true, false, true, false]:
		_failures.append("check_body_collision gave %s, expected [true, false, true, false]" % [hits])
	a.queue_free()
	b.queue_free()


func _make_body(at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = at
	return body
