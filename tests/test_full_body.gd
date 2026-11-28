#-------------------------------------------------------------------------------
# test_full_body.gd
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

## Prueba sin casco del cuerpo completo de [GXDKPlayerAvatar] con el maniquí de ejemplo.[br]
## - Cabeza oculta (KIT-13): la cabeza y el cuello pasan a mallas aparte que ninguna cámara
##   dibuja, en el cuerpo no queda ningún triángulo de la cabeza y el hueso no se escala.[br]
## - Sentado ([member GXDKPlayerAvatar.posture]): en [code]AUTO[/code], con la altura de pie
##   calibrada, se sienta al bajar la cabeza a altura de sentado (caderas en el asiento, muslos
##   casi horizontales, rodillas delante y pies en el suelo), inclinarse no mueve el asiento y se
##   levanta al volver a ponerse de pie.[br]
## - Sombra con cabeza ([member GXDKPlayerAvatar.cast_shadows], KIT-13): la cabeza queda solo
##   para sombras (la cámara no la dibuja) y el cuerpo proyecta sombra; al apagarlas se oculta
##   otra vez.[br]
## Uso: [code]res://tests/test_full_body.tscn -- [carpeta][/code] (con carpeta y sin
## [code]--headless[/code] guarda capturas desde fuera y desde los ojos).

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Distancia máxima entre la cabeza del modelo y la cámara.
const MAX_HEAD_GAP := 0.25
## Triángulos mínimos que debe tener la cabeza del maniquí.
const MIN_HEAD_TRIANGLES := 500
## Altura de ojos de pie calibrada y sentado (m).
const STANDING_EYES := 1.6
const SEATED_EYES := 1.18
## Altura de las caderas sentado (m) y ángulo máximo del muslo con la horizontal (grados).
const SEAT_RANGE := Vector2(0.35, 0.7)
const MAX_THIGH_ANGLE := 35.0

var _failures: Array[String] = []
var _folder := ""
var _camera: GXDKFreeCamera
var _player: Node3D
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
	_player = Bench.make_player(2)
	add_child(_player)
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar")
	_origin = _player.get_node("XROrigin3D")
	_xr_camera = _player.get_node("XROrigin3D/XRCamera3D")
	await _pose(Vector3(0, 1.6, 0), -15.0)
	await _check_hidden_head()
	await _capture("head_hidden")
	await _check_shadows()
	await _check_seated()
	Bench.finish(get_tree(), "full_body", _failures)


## Cabeza y cuello en mallas aparte, apagadas; el cuerpo, sin triángulos de la cabeza; el hueso
## de la cabeza, sin escalar y en la cámara.
func _check_hidden_head() -> void:
	var skel := _avatar.get_skeleton()
	if skel == null:
		_failures.append("sin esqueleto")
		return
	var bones := GXDKBoneProfile.detect(skel)
	var hidden := GXDKHeadMeshSplitter.head_bones(skel, bones, _avatar.hide_neck)
	var heads := _avatar.get_head_meshes()
	if heads.is_empty():
		_failures.append("sin mallas de cabeza")
		return
	var head_tris := 0
	for g in heads:
		if g.is_visible_in_tree():
			_failures.append("la cabeza %s se ve" % g.name)
		if g is MeshInstance3D:
			head_tris += _triangles((g as MeshInstance3D).mesh)
	print("cabeza: %d mallas, %d triángulos" % [heads.size(), head_tris])
	if head_tris < MIN_HEAD_TRIANGLES:
		_failures.append("cabeza con %d triángulos" % head_tris)
	for g in _avatar.get_model().find_children("*", "MeshInstance3D", true, false):
		if heads.has(g):
			continue
		var left := _head_triangles(g as MeshInstance3D, skel, hidden)
		print("cuerpo %s: %d triángulos de cabeza" % [g.name, left])
		if left > 0:
			_failures.append("%s conserva %d triángulos de cabeza" % [g.name, left])
	await _check_head_gap(skel, bones, "de pie")
	var scale := skel.get_bone_global_pose(bones["head"]).basis.get_scale()
	print("hueso de la cabeza con escala %s" % scale)
	if scale.x < 0.5:
		_failures.append("hueso de la cabeza escalado (%s)" % scale)


## Con [member GXDKPlayerAvatar.cast_shadows], la cabeza solo para sombras y el cuerpo con
## sombra; sin ellas, la cabeza apagada y el cuerpo sin sombra.
func _check_shadows() -> void:
	for on in [true, false]:
		_avatar.cast_shadows = on
		await get_tree().process_frame
		var heads := _avatar.get_head_meshes()
		for g in heads:
			var want := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if g.cast_shadow != want or g.is_visible_in_tree() != on:
				_failures.append("sombras %s: cabeza %s con cast_shadow %d y visible %s"
					% [on, g.name, g.cast_shadow, g.is_visible_in_tree()])
		for g in _avatar.get_model().find_children("*", "GeometryInstance3D", true, false):
			if heads.has(g):
				continue
			var body := g as GeometryInstance3D
			var casts := body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if casts != on or not body.is_visible_in_tree():
				_failures.append("sombras %s: cuerpo %s con cast_shadow %d"
					% [on, body.name, body.cast_shadow])
		print("sombras %s: cabeza %s, cuerpo %s" % [on,
			heads.map(func(h: GeometryInstance3D) -> int: return h.cast_shadow),
			_avatar.get_model().find_children("*", "GeometryInstance3D", true, false).map(
				func(h: GeometryInstance3D) -> int: return h.cast_shadow)])
		if on:
			await _capture_shadow()


## Captura desde fuera con la sombra en el suelo, y desde los ojos (la cabeza no se ve).
func _capture_shadow() -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var c := _xr_camera.global_position
	var feet := Vector3(c.x, 0.0, c.z)
	# Desde arriba: la sombra en el suelo, con la cabeza al final.
	_camera.fov = 70.0
	Bench.look_from(_camera, feet + Vector3(0.0, 4.0, 0.3), feet)
	await Bench.capture(get_tree(), _folder, "shadow_outside")
	_camera.fov = 90.0
	_camera.global_transform = _xr_camera.global_transform
	await Bench.capture(get_tree(), _folder, "shadow_eyes")


## Sentado en AUTO con la altura de pie calibrada; de pie otra vez al subir la cabeza.
func _check_seated() -> void:
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	# Antes: de pie a la misma altura de cabeza, el cuerpo sale agachado.
	_avatar.posture = GXDKPlayerAvatar.Posture.STANDING
	await _pose(Vector3(0, SEATED_EYES, 0), -10.0)
	await _report_legs(skel, bones, "agachado (STANDING)")
	await _capture("crouched")
	_avatar.player_eye_height = STANDING_EYES
	_avatar.posture = GXDKPlayerAvatar.Posture.AUTO
	var changes: Array[bool] = []
	_avatar.seated_changed.connect(func(s: bool) -> void: changes.append(s))
	await _hold(0.6)
	if _avatar.is_seated():
		_failures.append("AUTO se sienta antes de %.1f s" % _avatar.seated_detect_time)
	await _hold(1.4)
	if not _avatar.is_seated() or changes != [true]:
		_failures.append("AUTO no se sienta (señales %s)" % [changes])
		return
	var legs := await _report_legs(skel, bones, "sentado (AUTO)")
	var hips: float = legs[0]
	if hips < SEAT_RANGE.x or hips > SEAT_RANGE.y:
		_failures.append("caderas sentado a %.2f m" % hips)
	for s in 2:
		var side: Dictionary = legs[1 + s]
		if side.thigh > MAX_THIGH_ANGLE:
			_failures.append("muslo %d a %.0f° de la horizontal" % [s, side.thigh])
		if side.knee_forward < 0.25:
			_failures.append("rodilla %d a %.2f m delante de la cadera" % [s, side.knee_forward])
		if side.ankle > 0.2:
			_failures.append("tobillo %d a %.2f m del suelo" % [s, side.ankle])
	await _check_head_gap(skel, bones, "sentado")
	await _capture("seated")
	# Inclinarse hacia delante no mueve el asiento.
	var root := _avatar.get_model().global_position
	await _pose(Vector3(0, SEATED_EYES - 0.08, -0.25), -30.0)
	var moved := Vector2(_avatar.get_model().global_position.x - root.x,
		_avatar.get_model().global_position.z - root.z).length()
	print("inclinado: el asiento se mueve %.3f m, sentado %s" % [moved, _avatar.is_seated()])
	if moved > 0.01 or not _avatar.is_seated():
		_failures.append("inclinarse mueve el asiento %.3f m o levanta" % moved)
	await _capture("seated_leaning")
	# De pie otra vez.
	await _pose(Vector3(0, STANDING_EYES, 0), -15.0)
	legs = await _report_legs(skel, bones, "de pie otra vez")
	if _avatar.is_seated() or changes != [true, false] or legs[0] < 0.8:
		_failures.append("no se levanta (señales %s, caderas a %.2f m)" % [changes, legs[0]])


## Imprime y devuelve [altura de las caderas, {thigh, knee_forward, ankle} por pierna].
func _report_legs(skel: Skeleton3D, bones: Dictionary, label: String) -> Array:
	var ids: Array = [bones["hips"]]
	for suffix in ["_l", "_r"]:
		ids.append_array([bones["upper_leg" + suffix], bones["lower_leg" + suffix],
			bones["foot" + suffix]])
	var p: Dictionary = await Bench.read_bones(get_tree(), skel, ids)
	var forward := -_xr_camera.global_basis.z.slide(Vector3.UP).normalized()
	var out: Array = [(p[bones["hips"]] as Vector3).y]
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		var hip: Vector3 = p[bones["upper_leg" + suffix]]
		var knee: Vector3 = p[bones["lower_leg" + suffix]]
		var ankle: Vector3 = p[bones["foot" + suffix]]
		var thigh := knee - hip
		out.append({"thigh": rad_to_deg(asin(clampf(absf(thigh.y) / thigh.length(), 0.0, 1.0))),
			"knee_forward": thigh.dot(forward), "ankle": ankle.y})
	print(("%s: caderas a %.2f m; muslos %.0f° y %.0f°, rodillas %.2f y %.2f m delante, "
		+ "tobillos a %.2f y %.2f m") % [label, out[0], out[1].thigh, out[2].thigh,
		out[1].knee_forward, out[2].knee_forward, out[1].ankle, out[2].ankle])
	return out


func _check_head_gap(skel: Skeleton3D, bones: Dictionary, label: String) -> void:
	var head: int = bones["head"]
	var poses: Dictionary = await Bench.read_bones(get_tree(), skel, [head])
	var gap := (poses[head] as Vector3).distance_to(_xr_camera.global_position)
	print("%s: cabeza a %.3f m de la cámara" % [label, gap])
	if gap > MAX_HEAD_GAP:
		_failures.append("%s: cabeza a %.3f m de la cámara" % [label, gap])


## Mantiene la cabeza y los mandos donde están [param seconds] segundos.
func _hold(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		_place_controllers()
		await get_tree().physics_frame


## Triángulos de [param mi] con peso medio >= [member GXDKPlayerAvatar.head_cut_weight] en
## [param hidden].
func _head_triangles(mi: MeshInstance3D, skel: Skeleton3D, hidden: Dictionary) -> int:
	var count := 0
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		if arr[Mesh.ARRAY_BONES] == null:
			continue
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var k := bo.size() / vs.size()
		var w := func(i: int) -> float:
			var total := 0.0
			for j in k:
				var b := bo[i * k + j]
				if mi.skin != null:
					b = mi.skin.get_bind_bone(b) if mi.skin.get_bind_bone(b) >= 0 \
						else skel.find_bone(mi.skin.get_bind_name(b))
				if hidden.has(b):
					total += we[i * k + j]
			return total
		for t in idx.size() / 3:
			var m: float = (w.call(idx[t * 3]) + w.call(idx[t * 3 + 1]) + w.call(idx[t * 3 + 2])) / 3.0
			if m >= _avatar.head_cut_weight:
				count += 1
	return count


func _triangles(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func _pose(head: Vector3, pitch: float) -> void:
	var start := _xr_camera.global_position
	var rot := Basis.from_euler(Vector3(deg_to_rad(pitch), 0.0, 0.0))
	for i in 70:
		var t := minf(float(i + 1) / 40.0, 1.0)
		_xr_camera.global_transform = Transform3D(rot, start.lerp(head, t))
		_place_controllers()
		await get_tree().physics_frame


## Mandos delante del pecho, con la palma hacia dentro y la punta hacia delante.
func _place_controllers() -> void:
	var cam := _xr_camera.global_transform
	var offsets := [Vector3(-0.22, -0.4, -0.35), Vector3(0.24, -0.35, -0.42)]
	for side in 2:
		var b := Basis.from_euler(Vector3(deg_to_rad(-20.0), 0.0, 0.0))
		Bench.set_grip_pose(_trackers[side], _origin,
			Transform3D(b, cam.origin + (offsets[side] as Vector3)))


func _capture(file_name: String) -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var c := _xr_camera.global_position
	var feet := Vector3(c.x, 0.0, c.z)
	_camera.fov = 50.0
	Bench.look_from(_camera, feet + Vector3(1.3, 1.3, -1.9), feet + Vector3(0, 0.85, 0))
	await Bench.capture(get_tree(), _folder, file_name + "_outside")
	_camera.fov = 90.0
	_camera.global_transform = _xr_camera.global_transform
	await Bench.capture(get_tree(), _folder, file_name + "_eyes")
	_camera.global_transform = _xr_camera.global_transform \
		* Transform3D(Basis.from_euler(Vector3(deg_to_rad(-55.0), 0.0, 0.0)), Vector3())
	await Bench.capture(get_tree(), _folder, file_name + "_eyes_down")
