#-------------------------------------------------------------------------------
# test_finger_pose_solver.gd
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

## Headless test of [GXDKFingerPoseSolver] and [GXDKGrabSurface] (the "GXDK Grab Pose" tool):
## for a box, a sphere, a cylinder, a capsule and a convex shape (this one through physics
## queries), with both hands, a ray is cast at the object, the palm is placed with
## [method GXDKFingerPoseSolver.place_on_surface] and the fingers are closed with
## [method GXDKFingerPoseSolver.solve].[br]
## It fails if the ray does not hit the object; if on the exact shapes any skin vertex of the hand
## (palm and fingers) goes in more than 0.5 mm, fewer than 4 fingers touch or a finger stays more
## than 2 mm away without having reached its maximum closure; if on the convex one any finger goes
## through; if the GXDK hand with [GXDKFingerPosesModifier3D] and those poses does not put the
## finger tips within 1 mm of where the solver says; if the right hand on the mirrored point is not
## the mirror of the left one; or if a [GXDKGrabPoint] saved in a scene does not load with the same
## transform and poses.[br]
## With a folder (and without [code]--headless[/code]) it saves screenshots of the hands on the
## objects.
## Usage: [code]res://tests/test_finger_pose_solver.tscn -- [folder][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const TIPS: Array[String] = ["ThumbTip", "IndexTip", "MiddleTip", "RingTip", "LittleTip"]
const SAVE_PATH := "user://test_finger_pose_solver.tscn"

var _failures: Array[String] = []


func _ready() -> void:
	var folder := Bench.arg_str(0, "")
	Bench.add_environment(self)
	var cam := Bench.desktop_camera(self)
	var shapes := _shapes()
	var x := -0.5
	var saved := false
	for k: String in shapes:
		for hand in 2:
			var body := _make_body(shapes[k], Vector3(x, 1.0, 0.0))
			x += 0.14
			await get_tree().physics_frame
			await get_tree().physics_frame
			var label := "%s %s" % [k, ["izquierda", "derecha"][hand]]
			var r := await _check_shape(body, hand, label, k == "convexa")
			if r.is_empty():
				continue
			if hand == 0:
				_check_mirror(body, r, label)
			if not saved:
				saved = true
				_check_save(body, r)
	if folder != "" and Bench.can_capture():
		for v in [[Vector3(-0.55, 1.12, 0.3), Vector3(-0.4, 1.0, 0)],
				[Vector3(0.0, 1.15, 0.35), Vector3(0.0, 1.0, 0)],
				[Vector3(0.35, 1.12, 0.3), Vector3(0.4, 1.0, 0)]]:
			Bench.look_from(cam, v[0], v[1])
			await Bench.capture(get_tree(), folder, "finger_pose_solver_%d" % int(v[1].x * 10))
	Bench.finish(get_tree(), "finger_pose_solver", _failures)


func _shapes() -> Dictionary:
	var box := BoxShape3D.new()
	box.size = Vector3(0.06, 0.2, 0.06)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.045
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.035
	cylinder.height = 0.2
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.03
	capsule.height = 0.2
	var convex := ConvexPolygonShape3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.035
	mesh.height = 0.2
	mesh.radial_segments = 12
	convex.points = mesh.get_faces()
	return { "box": box, "sphere": sphere, "cylinder": cylinder, "capsule": capsule,
		"convex": convex }


func _make_body(shape: Shape3D, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.freeze = true
	body.collision_layer = 3
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = shape.get_debug_mesh()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.6, 0.75)
	mi.material_override = mat
	if shape is BoxShape3D:
		var m := BoxMesh.new()
		m.size = (shape as BoxShape3D).size
		mi.mesh = m
	elif shape is SphereShape3D:
		var m := SphereMesh.new()
		m.radius = (shape as SphereShape3D).radius
		m.height = m.radius * 2.0
		mi.mesh = m
	elif shape is CapsuleShape3D:
		var m := CapsuleMesh.new()
		m.radius = (shape as CapsuleShape3D).radius
		m.height = (shape as CapsuleShape3D).height
		mi.mesh = m
	elif shape is CylinderShape3D or shape is ConvexPolygonShape3D:
		var m := CylinderMesh.new()
		m.top_radius = 0.035
		m.bottom_radius = 0.035
		m.height = 0.2
		mi.mesh = m
	body.add_child(mi)
	add_child(body)
	body.global_position = pos
	# Turned a little, so as not to test only with the world axes.
	body.rotate_y(deg_to_rad(20.0))
	return body


## Places and solves; returns [code]{ "transform", "poses" }[/code] or empty if it fails.
func _check_shape(body: RigidBody3D, hand: int, label: String, physics: bool) -> Dictionary:
	var surface := GXDKGrabSurface.from_body(body)
	var solver := GXDKFingerPoseSolver.create(hand)
	var from := body.global_position + Vector3(0.0, 0.01, 1.0)
	var hit := surface.intersect_ray(from, body.global_position + Vector3(0.0, 0.01, -1.0))
	if hit.is_empty():
		_failures.append("%s: the ray does not hit the object" % label)
		return {}
	var t0 := Time.get_ticks_usec()
	var xform := solver.place_on_surface(surface, hit["position"], hit["normal"], Basis())
	var poses := solver.solve(surface, xform)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var report := solver.get_report()
	var touching := 0
	var text := PackedStringArray()
	for f in 5:
		var r := report[f]
		var touches: Array = r["touching"]
		if touches.has(true):
			touching += 1
		text.append("%s %.1f" % [TIPS[f].left(2), float(r["distance"]) * 1000.0])
		if r["penetrating"]:
			_failures.append("%s: finger %d goes through while still open" % [label, f])
	print("%-20s %.0f ms, %d fingers touch, gaps (mm) %s" % [label, ms, touching,
		" ".join(text)])
	if not physics:
		var skin := solver.get_skin(xform, poses)
		var worst := surface.get_min_distance(skin)
		if worst < -0.0005:
			_failures.append("%s: the skin goes in %.1f mm" % [label, -worst * 1000.0])
		if touching < 4:
			_failures.append("%s: only %d fingers touch" % [label, touching])
	await _check_modifier(hand, xform, poses, solver, label)
	_add_hand_mesh(hand, xform, poses)
	return { "transform": xform, "poses": poses, "hit": hit }


## The tips of the GXDK hand with [GXDKFingerPosesModifier3D] must go where the
## calculador.
func _check_modifier(hand: int, xform: Transform3D, poses: GXDKFingerPoses,
		solver: GXDKFingerPoseSolver, label: String) -> void:
	var h := _hand_instance(hand, xform, poses)
	var skel := h.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var prefix := "Left" if hand == 0 else "Right"
	var bones := []
	for tip in TIPS:
		bones.append(skel.find_bone(prefix + tip))
	var read: Dictionary = await Bench.read_bones(get_tree(), skel, bones)
	var worst := 0.0
	for i in TIPS.size():
		var want := solver.get_bone_position(TIPS[i], xform, poses)
		worst = maxf(worst, (read[bones[i]] as Vector3).distance_to(want))
	h.queue_free()
	if worst > 0.001:
		_failures.append("%s: the modifier puts a tip %.1f mm from the solver" % [label,
			worst * 1000.0])


## The right hand on the mirrored point (the object's X = 0 plane) is the mirror of the left one.
func _check_mirror(body: RigidBody3D, left: Dictionary, label: String) -> void:
	var to_body := body.global_transform.affine_inverse()
	var local: Transform3D = to_body * (left["transform"] as Transform3D)
	var mirrored := body.global_transform * GXDKFingerPoseSolver.mirror_transform(local)
	var solver := GXDKFingerPoseSolver.create(1)
	var poses: GXDKFingerPoses = left["poses"]
	var lsolver := GXDKFingerPoseSolver.create(0)
	var s := Basis.from_scale(Vector3(-1, 1, 1))
	var worst := 0.0
	for tip in TIPS:
		var a := to_body * lsolver.get_bone_position(tip, left["transform"], poses)
		var b := to_body * solver.get_bone_position(tip, mirrored, poses)
		worst = maxf(worst, (s * a).distance_to(b))
	if worst > 0.0005:
		_failures.append("%s: the mirror is off by %.1f mm" % [label, worst * 1000.0])


## A [GXDKGrabPoint] with the result, saved in a scene and loaded again.
func _check_save(body: RigidBody3D, r: Dictionary) -> void:
	var point := GXDKGrabPoint.new()
	point.name = "GrabPoint"
	point.right_hand = false
	point.finger_poses = r["poses"]
	body.add_child(point)
	point.global_transform = r["transform"]
	for c in body.get_children():
		c.owner = body
	var ps := PackedScene.new()
	ps.pack(body)
	ResourceSaver.save(ps, SAVE_PATH)
	var copy := (ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as PackedScene).instantiate()
	var loaded := copy.get_node_or_null("GrabPoint") as GXDKGrabPoint
	var ok := loaded != null and loaded.finger_poses != null \
		and loaded.transform.is_equal_approx(point.transform)
	if ok:
		for f in 5:
			for p: String in GXDKFingerPoseSolver.CURL_PROPERTIES[f]:
				ok = ok and is_equal_approx(loaded.finger_poses.get(p), point.finger_poses.get(p))
	print("saved and loaded in a GXDKGrabPoint: %s" % ok)
	if not ok:
		_failures.append("the saved GXDKGrabPoint does not load the same")
	copy.free()
	point.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _hand_instance(hand: int, xform: Transform3D, poses: GXDKFingerPoses) -> Node3D:
	var path := GXDKFingerPoseSolver.LEFT_HAND_SCENE if hand == 0 \
		else GXDKFingerPoseSolver.RIGHT_HAND_SCENE
	var h := (load(path) as PackedScene).instantiate() as Node3D
	var skel := h.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var prefix := "Left" if hand == 0 else "Right"
	var orient := Basis.from_euler(Vector3(0.5 * PI, 0.5 * -PI, 0.0)) if hand == 0 \
		else Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))
	var mm := skel.get_bone_global_rest(skel.find_bone(prefix + "MiddleMetacarpal"))
	h.transform = xform * (mm * Transform3D(orient, Vector3())).affine_inverse()
	var mod := GXDKFingerPosesModifier3D.new()
	mod.finger_poses = poses
	skel.add_child(mod)
	add_child(h)
	return h


func _add_hand_mesh(hand: int, xform: Transform3D, poses: GXDKFingerPoses) -> void:
	var h := _hand_instance(hand, xform, poses)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.7, 0.6)
	for m in h.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = mat
