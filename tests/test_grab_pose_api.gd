#-------------------------------------------------------------------------------
# test_grab_pose_api.gd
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

## Headless test of the grab pose scripting API (fork issue #57):
## [method GXDKFingerPoseSolver.solve_grab_point] on a box and a cylinder (bodies turned 20°),
## with the right hand, the left hand and both hands. The point must be added to the body with
## its hand flags and an owner, the palm must not go into the shape, at least 4 fingers must touch
## it, and the scene packed from the body must keep the point and its poses. A body without shapes
## gives null.
## Usage: [code]res://tests/test_grab_pose_api.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []


func _ready() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(0.12, 0.2, 0.08)
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.035
	cylinder.height = 0.2
	var box_body := _make_body(box, Vector3(-0.3, 1.0, 0.0))
	var cylinder_body := _make_body(cylinder, Vector3(0.3, 1.0, 0.0))
	await get_tree().physics_frame
	# Front face of the box, side of the cylinder, both facing +Z (before the body's turn).
	var front := box_body.global_basis * Vector3.BACK
	_check(box_body, box_body.global_position + front * 0.04, front, 1, false, "box right")
	_check(box_body, box_body.global_position + front * 0.04, front, 0, false, "box left")
	var side := cylinder_body.global_basis * Vector3.BACK
	_check(cylinder_body, cylinder_body.global_position + side * 0.035, side, 1, true,
		"cylinder both")
	var empty := StaticBody3D.new()
	add_child(empty)
	if GXDKFingerPoseSolver.solve_grab_point(empty, Vector3.ZERO, Vector3.UP) != null:
		_failures.append("a body without shapes gives a grab point")
	Bench.finish(get_tree(), "grab_pose_api", _failures)


func _check(body: CollisionObject3D, point: Vector3, normal: Vector3, hand: int,
		both: bool, label: String) -> void:
	var before := body.get_child_count()
	var gp := GXDKFingerPoseSolver.solve_grab_point(body, point, normal, hand, Basis(), both)
	if not gp:
		_failures.append("%s: no grab point" % label)
		return
	if gp.get_parent() != body or body.get_child_count() != before + 1:
		_failures.append("%s: the grab point is not added to the body" % label)
	if gp.owner != body:
		_failures.append("%s: the grab point's owner is %s" % [label, gp.owner])
	if gp.left_hand != (both or hand == 0) or gp.right_hand != (both or hand == 1):
		_failures.append("%s: hands left %s right %s" % [label, gp.left_hand, gp.right_hand])
	if not gp.finger_poses:
		_failures.append("%s: no finger poses" % label)
		return
	var solver := GXDKFingerPoseSolver.create(hand)
	var surface := GXDKGrabSurface.from_body(body)
	var gaps := solver.get_distances(surface, gp.global_transform, gp.finger_poses)
	var touching := 0
	for f in 5:
		if gaps[f] < 0.002:
			touching += 1
	var skin := surface.get_min_distance(solver.get_skin(gp.global_transform, gp.finger_poses))
	print("%s: %s, %d fingers within 2 mm, palm gap %.1f mm, skin min %.1f mm" % [label,
		gp.name, touching, gaps[5] * 1000.0, skin * 1000.0])
	if touching < 4:
		_failures.append("%s: only %d fingers touch" % [label, touching])
	if skin < -0.0005:
		_failures.append("%s: the skin goes in %.1f mm" % [label, -skin * 1000.0])
	# Saved with the body as the scene's root.
	var scene := PackedScene.new()
	if scene.pack(body) != OK:
		_failures.append("%s: the body cannot be packed" % label)
		return
	var copy := scene.instantiate()
	var loaded := copy.get_node_or_null(NodePath(gp.name)) as GXDKGrabPoint
	if not loaded or not loaded.finger_poses \
			or not loaded.transform.is_equal_approx(gp.transform):
		_failures.append("%s: the packed scene does not keep the grab point" % label)
	copy.free()


func _make_body(shape: Shape3D, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.freeze = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	cs.owner = body
	add_child(body)
	body.global_position = pos
	body.rotate_y(deg_to_rad(20.0))
	return body
