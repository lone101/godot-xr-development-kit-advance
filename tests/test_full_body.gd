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

## Headless test of the full body of [GXDKPlayerAvatar] with the sample mannequin.[br]
## - Hidden head (KIT-13): the head and the neck move to separate meshes that no camera draws, no
##   head triangle is left in the body and the bone is not scaled.[br]
## - Seated ([member GXDKPlayerAvatar.posture]): in [code]AUTO[/code], with the standing height
##   calibrated, it sits down when the head drops to seated height (hips on the seat, thighs almost
##   horizontal, knees forwards and feet on the floor), leaning does not move the seat and it stands
##   up when standing again.[br]
## - Shadow with head ([member GXDKPlayerAvatar.cast_shadows], KIT-13): the head is kept only for
##   shadows (the camera does not draw it) and the body casts a shadow; when they are turned off it
##   is hidden again.[br]
## - Split cache: a split mesh leaves [GXDKHeadMeshSplitter]'s cache when its source mesh is
##   freed (a new level or avatar does not pile up copies).[br]
## Usage: [code]res://tests/test_full_body.tscn -- [folder][/code] (with a folder and without
## [code]--headless[/code] it saves screenshots from outside and from the eyes).

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Maximum distance between the model's head and the camera.
const MAX_HEAD_GAP := 0.25
## Minimum triangles the mannequin's head must have.
const MIN_HEAD_TRIANGLES := 500
## Calibrated standing and seated eye height (m).
const STANDING_EYES := 1.6
const SEATED_EYES := 1.18
## Seated hip height (m) and maximum angle of the thigh with the horizontal (degrees).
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


func _check_split_cache() -> void:
	var skel := Skeleton3D.new()
	skel.add_bone("Head")
	var before := GXDKHeadMeshSplitter.get_cache_size()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	GXDKHeadMeshSplitter._parts(mesh, null, skel, {0: true}, 0.5)
	var kept := GXDKHeadMeshSplitter.get_cache_size()
	mesh = null
	var after := GXDKHeadMeshSplitter.get_cache_size()
	skel.free()
	print("split cache: %d before, %d with the mesh, %d after freeing it" % [before, kept, after])
	if kept != before + 1 or after != before:
		_failures.append("split cache: %d before, %d with the mesh, %d after freeing it"
				% [before, kept, after])


func _ready() -> void:
	_folder = Bench.arg_str(0, "")
	_check_split_cache()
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


## Head and neck in separate meshes, turned off; the body, without head triangles; the head bone,
## not scaled and at the camera.
func _check_hidden_head() -> void:
	var skel := _avatar.get_skeleton()
	if skel == null:
		_failures.append("no skeleton")
		return
	var bones := GXDKBoneProfile.detect(skel)
	var hidden := GXDKHeadMeshSplitter.head_bones(skel, bones, _avatar.hide_neck)
	var heads := _avatar.get_head_meshes()
	if heads.is_empty():
		_failures.append("no head meshes")
		return
	var head_tris := 0
	for g in heads:
		if g.is_visible_in_tree():
			_failures.append("head %s is visible" % g.name)
		if g is MeshInstance3D:
			head_tris += _triangles((g as MeshInstance3D).mesh)
	print("head: %d meshes, %d triangles" % [heads.size(), head_tris])
	if head_tris < MIN_HEAD_TRIANGLES:
		_failures.append("head with %d triangles" % head_tris)
	for g in _avatar.get_model().find_children("*", "MeshInstance3D", true, false):
		if heads.has(g):
			continue
		var left := _head_triangles(g as MeshInstance3D, skel, hidden)
		print("body %s: %d head triangles" % [g.name, left])
		if left > 0:
			_failures.append("%s keeps %d head triangles" % [g.name, left])
	await _check_head_gap(skel, bones, "standing")
	var scale := skel.get_bone_global_pose(bones["head"]).basis.get_scale()
	print("head bone with scale %s" % scale)
	if scale.x < 0.5:
		_failures.append("head bone scaled (%s)" % scale)


## With [member GXDKPlayerAvatar.cast_shadows], the head only for shadows and the body with a
## shadow; without them, the head turned off and the body without a shadow.
func _check_shadows() -> void:
	for on in [true, false]:
		_avatar.cast_shadows = on
		await get_tree().process_frame
		var heads := _avatar.get_head_meshes()
		for g in heads:
			var want := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if g.cast_shadow != want or g.is_visible_in_tree() != on:
				_failures.append("shadows %s: head %s with cast_shadow %d and visible %s"
					% [on, g.name, g.cast_shadow, g.is_visible_in_tree()])
		for g in _avatar.get_model().find_children("*", "GeometryInstance3D", true, false):
			if heads.has(g):
				continue
			var body := g as GeometryInstance3D
			var casts := body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if casts != on or not body.is_visible_in_tree():
				_failures.append("shadows %s: body %s with cast_shadow %d"
					% [on, body.name, body.cast_shadow])
		print("shadows %s: head %s, body %s" % [on,
			heads.map(func(h: GeometryInstance3D) -> int: return h.cast_shadow),
			_avatar.get_model().find_children("*", "GeometryInstance3D", true, false).map(
				func(h: GeometryInstance3D) -> int: return h.cast_shadow)])
		if on:
			await _capture_shadow()


## Screenshot from outside with the shadow on the floor, and from the eyes (the head is not seen).
func _capture_shadow() -> void:
	if _folder == "" or not Bench.can_capture():
		return
	var c := _xr_camera.global_position
	var feet := Vector3(c.x, 0.0, c.z)
	# From above: the shadow on the floor, with the head at the end.
	_camera.fov = 70.0
	Bench.look_from(_camera, feet + Vector3(0.0, 4.0, 0.3), feet)
	await Bench.capture(get_tree(), _folder, "shadow_outside")
	_camera.fov = 90.0
	_camera.global_transform = _xr_camera.global_transform
	await Bench.capture(get_tree(), _folder, "shadow_eyes")


## Seated in AUTO with the standing height calibrated; standing again when the head rises.
func _check_seated() -> void:
	var skel := _avatar.get_skeleton()
	var bones := GXDKBoneProfile.detect(skel)
	# Before: standing at the same head height, the body comes out crouched.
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
		_failures.append("AUTO sits down before %.1f s" % _avatar.seated_detect_time)
	await _hold(1.4)
	if not _avatar.is_seated() or changes != [true]:
		_failures.append("AUTO does not sit down (signals %s)" % [changes])
		return
	var legs := await _report_legs(skel, bones, "sentado (AUTO)")
	var hips: float = legs[0]
	if hips < SEAT_RANGE.x or hips > SEAT_RANGE.y:
		_failures.append("caderas sentado a %.2f m" % hips)
	for s in 2:
		var side: Dictionary = legs[1 + s]
		if side.thigh > MAX_THIGH_ANGLE:
			_failures.append("thigh %d at %.0f° from the horizontal" % [s, side.thigh])
		if side.knee_forward < 0.25:
			_failures.append("knee %d %.2f m in front of the hip" % [s, side.knee_forward])
		if side.ankle > 0.2:
			_failures.append("ankle %d %.2f m above the floor" % [s, side.ankle])
	await _check_head_gap(skel, bones, "sentado")
	await _capture("seated")
	# Leaning forwards does not move the seat.
	var root := _avatar.get_model().global_position
	await _pose(Vector3(0, SEATED_EYES - 0.08, -0.25), -30.0)
	var moved := Vector2(_avatar.get_model().global_position.x - root.x,
		_avatar.get_model().global_position.z - root.z).length()
	print("leaning: the seat moves %.3f m, seated %s" % [moved, _avatar.is_seated()])
	if moved > 0.01 or not _avatar.is_seated():
		_failures.append("leaning moves the seat %.3f m or stands up" % moved)
	await _capture("seated_leaning")
	# Standing again.
	await _pose(Vector3(0, STANDING_EYES, 0), -15.0)
	legs = await _report_legs(skel, bones, "standing again")
	if _avatar.is_seated() or changes != [true, false] or legs[0] < 0.8:
		_failures.append("it does not stand up (signals %s, hips at %.2f m)" % [changes, legs[0]])


## Prints and returns [hip height, {thigh, knee_forward, ankle} per leg].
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
	print(("%s: hips at %.2f m; thighs %.0f° and %.0f°, knees %.2f and %.2f m forwards, "
		+ "ankles at %.2f and %.2f m") % [label, out[0], out[1].thigh, out[2].thigh,
		out[1].knee_forward, out[2].knee_forward, out[1].ankle, out[2].ankle])
	return out


func _check_head_gap(skel: Skeleton3D, bones: Dictionary, label: String) -> void:
	var head: int = bones["head"]
	var poses: Dictionary = await Bench.read_bones(get_tree(), skel, [head])
	var gap := (poses[head] as Vector3).distance_to(_xr_camera.global_position)
	print("%s: head %.3f m from the camera" % [label, gap])
	if gap > MAX_HEAD_GAP:
		_failures.append("%s: head %.3f m from the camera" % [label, gap])


## Keeps the head and the controllers where they are for [param seconds] seconds.
func _hold(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		_place_controllers()
		await get_tree().physics_frame


## Triangles of [param mi] with an average weight >= [member GXDKPlayerAvatar.head_cut_weight] in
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


## Controllers in front of the chest, palm inwards and tip forwards.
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
