#-------------------------------------------------------------------------------
# test_arm_shoulder.gd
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

## Prueba sin casco del brazo de [code]IK_ARMS[/code] junto al hombro con el maniquí en T.[br]
## Con los mandos delante del pecho, el brazo baja casi 90° desde la T. Mide, con la piel calculada
## a mano (como la GPU) sobre la pose tras los modificadores, la sección del brazo entre el 10 % y
## el 40 % de su largo: si el giro o la piel lo aplastaran, su anchura y su grosor cambiarían
## respecto al reposo. Comprueba también que el modelo de brazos no tiene bordes abiertos (el
## corte del hombro va tapado, [code]tests/models/tapar_brazos.py[/code]) y que
## [member GXDKArmsModifier3D.twist_share] no mueve el brazo (solo gira el antebrazo).[br]
## Uso: [code]res://tests/test_arm_shoulder.tscn -- [carpeta][/code] (con carpeta y sin
## [code]--headless[/code] guarda capturas de cada hombro).

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Cambio máximo de anchura o grosor de la sección del brazo respecto al reposo.
const MAX_SECTION_CHANGE := 0.15
## Tramo del brazo medido (fracción del hombro al codo).
const SPAN := Vector2(0.1, 0.4)

var _failures: Array[String] = []
var _folder := ""
var _camera: GXDKFreeCamera
var _avatar: GXDKPlayerAvatar
var _xr_camera: XRCamera3D
var _origin: XROrigin3D
var _trackers: Array[XRControllerTracker] = []


func _ready() -> void:
	_folder = Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.1, 0), Vector3(20, 0.2, 20), Color(0.4, 0.4, 0.42))
	_camera = Bench.desktop_camera(self)
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
	var player := Bench.make_player(1)
	add_child(player)
	_avatar = player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_origin = player.get_node("XROrigin3D")
	_xr_camera = player.get_node("XROrigin3D/XRCamera3D")
	await _hold(70)
	var skel := _avatar.get_skeleton()
	var mi: MeshInstance3D = _avatar.get_model().find_children("*", "MeshInstance3D", true,
		false)[0]
	var open := _open_edges(mi.mesh)
	print("bordes abiertos en el modelo de brazos: %d" % open)
	if open > 0:
		_failures.append("%d bordes abiertos (corte del hombro sin tapar)" % open)
	var bones := GXDKBoneProfile.detect(skel)
	var arms := skel.get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	var first := await _measure(skel, mi, bones)
	arms.twist_share = 1.0 if is_equal_approx(arms.twist_share, 0.0) else 0.0
	await _hold(5)
	var second := await _measure(skel, mi, bones)
	for s in 2:
		var moved: float = absf((first[s] as Vector3).x - (second[s] as Vector3).x) \
			+ absf((first[s] as Vector3).y - (second[s] as Vector3).y)
		if moved > 0.002:
			_failures.append("twist_share cambia la sección del brazo %d (%.4f m)" % [s, moved])
	await _capture()
	Bench.finish(get_tree(), "arm_shoulder", _failures)


## Por lado: Vector3(anchura, grosor, cambio relativo máximo) de la sección del brazo en la pose.
func _measure(skel: Skeleton3D, mi: MeshInstance3D, bones: Dictionary) -> Array:
	var pose := {}
	var grab := func() -> void:
		if pose.is_empty():
			for b in skel.get_bone_count():
				pose[b] = skel.get_bone_global_pose(b)
	skel.skeleton_updated.connect(grab)
	await get_tree().process_frame
	await get_tree().process_frame
	skel.skeleton_updated.disconnect(grab)
	var out := []
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var upper: int = bones["upper_arm" + suffix]
		var lower: int = bones["lower_arm" + suffix]
		var rest := _section(mi, skel, upper, lower, {})
		var posed := _section(mi, skel, upper, lower, pose)
		var change := maxf(absf(posed.x / rest.x - 1.0), absf(posed.y / rest.y - 1.0))
		print("brazo %d: sección en reposo %.1f x %.1f cm, en la pose %.1f x %.1f cm (%.1f %%)"
			% [s, rest.x * 100.0, rest.y * 100.0, posed.x * 100.0, posed.y * 100.0,
			change * 100.0])
		if change > MAX_SECTION_CHANGE:
			_failures.append("brazo %d aplastado junto al hombro (%.0f %%)" % [s, change * 100.0])
		out.append(Vector3(posed.x, posed.y, change))
	return out


## Anchura y grosor (2 desviaciones típicas por eje principal, en m del esqueleto) de los
## vértices del brazo [param upper] entre [constant SPAN] del hombro al codo. Con [param pose]
## vacío, en reposo; si no, con la piel calculada sobre esa pose (hueso -> Transform3D).
func _section(mi: MeshInstance3D, skel: Skeleton3D, upper: int, lower: int,
		pose: Dictionary) -> Vector2:
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var k := bo.size() / vs.size()
	var get_pose := func(b: int) -> Transform3D:
		return pose[b] if not pose.is_empty() else skel.get_bone_global_rest(b)
	var joint: Vector3 = (get_pose.call(upper) as Transform3D).origin
	var elbow: Vector3 = (get_pose.call(lower) as Transform3D).origin
	var axis := (elbow - joint).normalized()
	var length := joint.distance_to(elbow)
	var points: Array[Vector3] = []
	for i in vs.size():
		var p := Vector3()
		var best := -1
		var best_w := 0.0
		for j in k:
			var w := we[i * k + j]
			if w <= 0.0:
				continue
			var bind := bo[i * k + j]
			var bone := mi.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skel.find_bone(mi.skin.get_bind_name(bind))
			p += ((get_pose.call(bone) as Transform3D) * mi.skin.get_bind_pose(bind) * vs[i]) * w
			if w > best_w:
				best_w = w
				best = bone
		var t := (p - joint).dot(axis) / length
		if best == upper and t >= SPAN.x and t <= SPAN.y:
			points.append((p - joint) - axis * (p - joint).dot(axis))
	if points.size() < 10:
		return Vector2(1e-6, 1e-6)
	# Ejes principales de la sección (covarianza 2D en un plano perpendicular al brazo).
	var e1 := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var e2 := axis.cross(e1)
	var mean := Vector2()
	for q in points:
		mean += Vector2(q.dot(e1), q.dot(e2))
	mean /= points.size()
	var cxx := 0.0
	var cyy := 0.0
	var cxy := 0.0
	for q in points:
		var d := Vector2(q.dot(e1), q.dot(e2)) - mean
		cxx += d.x * d.x
		cyy += d.y * d.y
		cxy += d.x * d.y
	cxx /= points.size()
	cyy /= points.size()
	cxy /= points.size()
	var tr := cxx + cyy
	var disc := sqrt(maxf(tr * tr / 4.0 - (cxx * cyy - cxy * cxy), 0.0))
	return Vector2(2.0 * sqrt(tr / 2.0 + disc), 2.0 * sqrt(maxf(tr / 2.0 - disc, 0.0)))


## Aristas de un solo triángulo, con los vértices soldados por posición.
func _open_edges(mesh: Mesh) -> int:
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var weld := {}
	var id := PackedInt32Array()
	for v in vs:
		var key := Vector3i((v * 1e5).round())
		if not weld.has(key):
			weld[key] = weld.size()
		id.append(weld[key])
	var edges := {}
	for t in idx.size() / 3:
		for e in 3:
			var a := id[idx[t * 3 + e]]
			var b := id[idx[t * 3 + (e + 1) % 3]]
			var key := Vector2i(mini(a, b), maxi(a, b))
			edges[key] = edges.get(key, 0) + 1
	var open := 0
	for key: Vector2i in edges:
		if edges[key] == 1:
			open += 1
	return open


## Cabeza a 1,6 m y mandos delante del pecho durante [param frames] frames de física.
func _hold(frames: int) -> void:
	for i in frames:
		_xr_camera.global_transform = Transform3D(
			Basis.from_euler(Vector3(deg_to_rad(-15.0), 0.0, 0.0)), Vector3(0, 1.6, 0))
		var offsets := [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
		for side in 2:
			Bench.set_grip_pose(_trackers[side], _origin, Transform3D(
				Basis.from_euler(Vector3(deg_to_rad(-20.0), 0.0, 0.0)),
				_xr_camera.global_position + (offsets[side] as Vector3)))
		await get_tree().physics_frame


func _capture() -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var p: Dictionary = await Bench.read_bones(get_tree(), skel,
			[bones["upper_arm" + suffix], bones["lower_arm" + suffix]])
		var joint: Vector3 = p[bones["upper_arm" + suffix]]
		var elbow: Vector3 = p[bones["lower_arm" + suffix]]
		var out := Vector3(-1.0 if s == 0 else 1.0, 0.0, 0.0)
		var views := {"out": out * 0.4 + Vector3(0, 0.05, 0.1),
			"back": out * 0.2 + Vector3(0, 0.05, 0.4)}
		for view: String in views:
			_camera.fov = 35.0
			Bench.look_from(_camera, joint + (views[view] as Vector3), joint.lerp(elbow, 0.4))
			await Bench.capture(get_tree(), _folder, "shoulder_%d_%s" % [s, view])
