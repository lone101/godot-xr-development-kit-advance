#-------------------------------------------------------------------------------
# measure_hand.gd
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

extends SceneTree

## Measures on a humanoid model the length of the arm (shoulder→wrist) and of the hand
## (wrist→middle finger tip), by bones and on the mesh (from the game's
## [code]poc/cuerpo_xr/medir_mano[/code]). It helps to choose [member GXDKPlayerAvatar.arms_scale]
## or to decide whether calibrating is worth it. It is slow: it goes through the vertices.
## With a saved [GXDKBodyMeasurements] ([code].tres[/code], from [GXDKBodyCalibration]) among the
## arguments, it also gives the arm scale that calibrated arm would produce.
## Usage: [code]godot --headless --path <host> --script res://tests/measure_hand.gd --
## [model.glb ...] [measurements.tres][/code] (by default, the two of the sample mannequin).

const Bench := preload("res://tests/gxdk_test_bench.gd")


var _player_arm := 0.0


func _init() -> void:
	var models := []
	for arg: String in OS.get_cmdline_user_args():
		if arg.ends_with(".tres"):
			var m := load(arg) as GXDKBodyMeasurements
			if m:
				_player_arm = m.arm_length
				print("%s: calibrated arm %.3f m" % [arg.get_file(), _player_arm])
		else:
			models.append(arg)
	if models.is_empty():
		models = [Bench.ARMS_MODEL, Bench.BODY_MODEL]
	for path: String in models:
		_measure(path)
	quit()


func _measure(path: String) -> void:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bones := GXDKBoneProfile.detect(skel)
	var rel := _relative(model, skel)
	var at := func(role: String) -> Vector3:
		return rel * skel.get_bone_global_rest(bones[role]).origin
	var arm: float = (at.call("upper_arm_l") as Vector3).distance_to(at.call("lower_arm_l")) \
		+ (at.call("lower_arm_l") as Vector3).distance_to(at.call("hand_l"))
	var wrist: Vector3 = at.call("hand_l")
	var m3: Vector3 = at.call("middle_l3")
	var tip := m3 + (m3 - (at.call("middle_l2") as Vector3))
	var hand := wrist.distance_to(tip)
	print("%s arm=%.3f hand=%.3f palm=%.3f ratio=%.3f" % [path.get_file(), arm, hand,
		wrist.distance_to(at.call("middle_l1")), hand / arm])
	if _player_arm > 0.0 and arm > 0.0:
		# The same computation as GXDKPlayerAvatar with player_arm_length.
		print("  with the calibrated arm: arms_scale %.3f" % clampf(_player_arm / arm, 0.5, 2.0))
	# Mesh: vertices whose largest weight is the hand or a left finger, along the
	# wrist→middle axis.
	var hand_bones := {}
	for role: String in bones:
		if role == "hand_l" or (role.contains("_l") and GXDKBoneProfile.FINGERS.any(
				func(f: String) -> bool: return role.begins_with(f))):
			hand_bones[bones[role]] = true
	var axis := (tip - wrist).normalized()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_measure_mesh(mi, skel, _relative(model, mi), hand_bones, wrist, axis)
	model.free()


func _measure_mesh(mi: MeshInstance3D, skel: Skeleton3D, tx: Transform3D, hand_bones: Dictionary,
		wrist: Vector3, axis: Vector3) -> void:
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if verts.is_empty() or vw.is_empty():
		return
	var k := vw.size() / verts.size()
	var hi := -INF
	var lo := INF
	var n := 0
	for i in verts.size():
		var best := 0
		for j in k:
			if vw[i * k + j] > vw[i * k + best]:
				best = j
		var bone := vb[i * k + best]
		if mi.skin:
			var bind := mi.skin.get_bind_name(bone)
			bone = skel.find_bone(bind) if bind != &"" else mi.skin.get_bind_bone(bone)
		if hand_bones.has(bone):
			var d := (tx * verts[i] - wrist).dot(axis)
			hi = maxf(hi, d)
			lo = minf(lo, d)
			n += 1
	if n > 0:
		print("  mesh %s: %d hand vertices, from the wrist %.3f..%.3f" % [mi.name, n, lo, hi])


## Transform of [param node] relative to [param model] (without depending on them being in the
## tree).
func _relative(model: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D()
	var n: Node = node
	while n != null and n != model:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
