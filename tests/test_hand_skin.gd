#-------------------------------------------------------------------------------
# test_hand_skin.gd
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

## Headless test of [GXDKHandSkin] (fork issue #73) with the sample mannequin's arms:[br]
## - computing gives every hand vertex weights on one finger only (the model's own weights mix
##   fingers), leaves what is not hand as it was and keeps what each vertex had on the forearm;[br]
## - with the fist the tool's rig poses, the middle of each phalanx keeps its thickness and
##   moves as one piece with its bone;[br]
## - applying shows a copy of each mesh and never changes the model's own mesh; removing gives it
##   back; a mesh with another vertex count is skipped;[br]
## - an amount of 0 and a model without hands change nothing;[br]
## - saved and loaded, it applies the same;[br]
## - in game, [GXDKPlayerAvatar] applies the hand skin of its model's profile when it builds the
##   model, and builds it again when the profile brings another.
## With a folder (and without [code]--headless[/code]) it saves pictures of the right hand
## holding and in a fist, with the model's weights and with the computed ones.
## Usage: [code]res://tests/test_hand_skin.tscn -- [folder][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const Rig := preload("res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_rig.gd")
const SKIN_PATH := "user://gxdk_test_hand_skin.tres"
## A phalanx's middle keeps its thickness within this share with the computed weights.
const THICKNESS_TOLERANCE := 0.01

var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	_test_compute()
	if Bench.arg_str(0, "") != "" and Bench.can_capture():
		await _capture(Bench.arg_str(0, ""))
	await _test_avatar()
	Bench.finish(get_tree(), "hand_skin", _failures)


func _fail(what: String) -> void:
	_failures.append(what)
	print("  FAIL ", what)


func _test_compute() -> void:
	var model := (load(Bench.ARMS_MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	var skel := Rig._find_skeleton(model)
	var bones := GXDKBoneProfile.detect(skel)
	var meshes := GXDKHandSkin.skinned_meshes(model, skel)
	if meshes.is_empty():
		_fail("the mannequin has no skinned mesh")
		return
	var skin := GXDKHandSkin.compute(model, skel, bones)
	print("hand skin: %d surfaces, %d vertices, bones %s" % [skin.surfaces.size(),
		skin.get_vertex_count(), skin.bone_names])
	if skin.is_empty() or skin.get_vertex_count() < 100:
		_fail("computing changes too few vertices (%d)" % skin.get_vertex_count())
		return
	if not GXDKHandSkin.compute(model, skel, bones, 0.3, 0.0).is_empty():
		_fail("an amount of 0 changes vertices")
	if not GXDKHandSkin.compute(model, skel, {}).is_empty():
		_fail("a model without hand bones changes vertices")

	# The rig's fist, to measure the skin on it.
	var rig = Rig.new()
	if not rig.setup_avatar(skel, GXDKHandProfile.new(), bones):
		_fail("no avatar rig on the mannequin")
		return
	var fist: Array = rig.final_closures(Rig.find_final_pose("fist"))

	# Applying: a copy on show, the model's mesh untouched.
	var own: Array[Mesh] = []
	var own_arrays := []
	for mi in meshes:
		own.append(mi.mesh)
		own_arrays.append(mi.mesh.surface_get_arrays(0))
	var applied := skin.apply(skel)
	if applied != skin.surfaces.map(func(e: Dictionary) -> String: return e["mesh"]) \
			.reduce(func(seen: Array, m: String) -> Array:
				return seen if m in seen else seen + [m], []).size():
		_fail("apply() changed %d meshes" % applied)
	for i in meshes.size():
		var mi := meshes[i]
		if GXDKHandSkin.source_mesh(mi) != own[i]:
			_fail("%s: source_mesh() is not the model's mesh" % mi.name)
		if own[i].surface_get_arrays(0) != own_arrays[i]:
			_fail("%s: the model's own mesh changed" % mi.name)
	var changed := meshes.filter(func(mi: MeshInstance3D) -> bool:
		return mi.mesh != GXDKHandSkin.source_mesh(mi))
	if changed.size() != applied or applied == 0:
		_fail("%d meshes show a copy, apply() said %d" % [changed.size(), applied])
	for mi: MeshInstance3D in changed:
		var source := GXDKHandSkin.source_mesh(mi)
		if mi.mesh.get_surface_count() != source.get_surface_count() \
				or mi.mesh.surface_get_material(0) != source.surface_get_material(0) \
				or mi.mesh.get_aabb().size.distance_to(source.get_aabb().size) > 1e-4:
			_fail("%s: the copy lost surfaces, materials or size" % mi.name)
	var copy: Mesh = changed[0].mesh if not changed.is_empty() else null
	skin.apply(skel)
	if not changed.is_empty() and changed[0].mesh != copy:
		_fail("applying again builds another copy")

	for mi: MeshInstance3D in changed:
		_check_weights(mi, skel, bones, skin)
		for s in 2:
			_check_fist(mi, skel, bones, rig.evaluate(s, fist[0], fist[1]), s)

	# Removing gives the model's meshes back.
	var removed := GXDKHandSkin.remove(model)
	var back := true
	for i in meshes.size():
		back = back and meshes[i].mesh == own[i]
	if removed != applied or not back:
		_fail("remove() gave %d meshes back, not the %d applied" % [removed, applied])

	# Saved and loaded.
	var err := ResourceSaver.save(skin, SKIN_PATH)
	var loaded := ResourceLoader.load(SKIN_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKHandSkin
	if err != OK or loaded == null or loaded.get_vertex_count() != skin.get_vertex_count() \
			or loaded.bone_names != skin.bone_names:
		_fail("the hand skin is not saved and loaded as it was (error %d)" % err)
	elif loaded.apply(skel) != applied:
		_fail("the loaded hand skin does not apply")
	elif not changed.is_empty() and changed[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS] \
			!= copy.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]:
		_fail("the loaded hand skin gives other weights")
	GXDKHandSkin.remove(model)

	# Another mesh (another vertex count): skipped.
	var other := skin.duplicate(true) as GXDKHandSkin
	other.surfaces[0]["vertex_count"] = 3
	var skipped := other.apply(skel)
	var first := skel.get_node(skin.surfaces[0]["mesh"]) as MeshInstance3D
	if skipped >= applied or first.mesh != GXDKHandSkin.source_mesh(first):
		_fail("a mesh with another vertex count is not skipped")
	GXDKHandSkin.remove(model)
	rig.dispose()
	model.queue_free()


# Per hand vertex: weights that sum 1, on one finger only, and what it had outside the hand.
func _check_weights(mi: MeshInstance3D, skel: Skeleton3D, bones: Dictionary,
		skin: GXDKHandSkin) -> void:
	var before := GXDKHandSkin.source_mesh(mi).surface_get_arrays(0)
	var after := mi.mesh.surface_get_arrays(0)
	var entry: Dictionary = skin.surfaces.filter(func(e: Dictionary) -> bool:
		return skel.get_node(e["mesh"]) == mi and e["surface"] == 0)[0]
	var vs: PackedVector3Array = before[Mesh.ARRAY_VERTEX]
	var per := (before[Mesh.ARRAY_BONES] as PackedInt32Array).size() / vs.size()
	var binds: Array = GXDKHandSkin._binds(mi, skel)
	var finger_of := {}
	var hand_bones := {}
	for suffix: String in ["_l", "_r"]:
		hand_bones[bones["hand" + suffix]] = true
		for f in GXDKBoneProfile.FINGERS.size():
			for k in range(1, 4):
				var role: String = GXDKBoneProfile.FINGERS[f] + suffix + str(k)
				if bones.has(role):
					finger_of[bones[role]] = suffix + str(f)
					hand_bones[bones[role]] = true
	var is_changed := {}
	for v: int in entry["vertices"]:
		is_changed[v] = true
	var mixed := [0, 0]
	var untouched_differs := 0
	var bad_sum := 0
	var outside_lost := 0
	for v in vs.size():
		var fingers := [{}, {}]
		var sums := [0.0, 0.0]
		var outside := [0.0, 0.0]
		for side in 2:
			var arrays: Array = before if side == 0 else after
			for k in per:
				var w: float = arrays[Mesh.ARRAY_WEIGHTS][v * per + k]
				var bone: int = binds[arrays[Mesh.ARRAY_BONES][v * per + k]][0]
				sums[side] += w
				if w > 0.05 and finger_of.has(bone):
					fingers[side][finger_of[bone]] = true
				if not hand_bones.has(bone):
					outside[side] += w
			if (fingers[side] as Dictionary).size() > 1:
				mixed[side] += 1
		if not is_changed.has(v):
			for k in per:
				if before[Mesh.ARRAY_BONES][v * per + k] != after[Mesh.ARRAY_BONES][v * per + k] \
						or before[Mesh.ARRAY_WEIGHTS][v * per + k] \
						!= after[Mesh.ARRAY_WEIGHTS][v * per + k]:
					untouched_differs += 1
					break
			continue
		if absf(sums[1] - 1.0) > 2e-3:
			bad_sum += 1
		if absf(outside[1] - outside[0] / maxf(sums[0], 1e-6)) > 0.02:
			outside_lost += 1
	print("%s: %d of %d vertices changed; on two fingers at once: %d before, %d after" % [
		mi.name, is_changed.size(), vs.size(), mixed[0], mixed[1]])
	if mixed[1] > 0:
		_fail("%s: %d vertices still follow two fingers" % [mi.name, mixed[1]])
	if untouched_differs > 0:
		_fail("%s: %d vertices outside the result changed" % [mi.name, untouched_differs])
	if bad_sum > 0:
		_fail("%s: the weights of %d vertices do not sum 1" % [mi.name, bad_sum])
	if outside_lost > 0:
		_fail("%s: %d vertices lost what they had outside the hand" % [mi.name, outside_lost])


# With the fist: the middle of each middle and tip phalanx keeps its thickness and follows its
# bone as one piece, with the computed weights; the model's own are printed to compare.
func _check_fist(mi: MeshInstance3D, skel: Skeleton3D, bones: Dictionary, posed: Skeleton3D,
		side: int) -> void:
	var suffix := "_l" if side == 0 else "_r"
	var arrays := [GXDKHandSkin.source_mesh(mi).surface_get_arrays(0), mi.mesh.surface_get_arrays(0)]
	var vs: PackedVector3Array = arrays[0][Mesh.ARRAY_VERTEX]
	var worst := [0.0, 0.0]
	var measured := 0
	for finger: String in GXDKBoneProfile.FINGERS:
		for k in [2, 3]:
			if not bones.has(finger + suffix + str(k)) or not bones.has(finger + suffix + str(k - 1)):
				continue
			var bone: int = bones[finger + suffix + str(k)]
			var a := skel.get_bone_global_rest(bone).origin
			var b: Vector3 = skel.get_bone_global_rest(bones[finger + suffix + str(k + 1)]).origin \
				if bones.has(finger + suffix + str(k + 1)) \
				else a + (a - skel.get_bone_global_rest(bones[finger + suffix + str(k - 1)]).origin) \
					* GXDKHandSkin.TIP_LENGTH
			var length := a.distance_to(b)
			var axis := (b - a) / length
			var to_bone := skel.get_bone_global_rest(bone).affine_inverse()
			var sums := [0.0, 0.0, 0.0]
			var moved := [0.0, 0.0]
			var count := 0
			for v in vs.size():
				var rest := GXDKHandSkin.skinned_vertex(mi, skel, arrays[0], v, true)
				var t := (rest - a).dot(axis) / length
				var away := (rest - a - axis * (t * length)).length()
				# The finger's own skin: the next finger's is further than this.
				if t < 0.34 or t > 0.66 or away > length * 0.4:
					continue
				count += 1
				sums[2] += away
				# Where the vertex would be if it moved as one piece with the bone.
				var rigid := posed.get_bone_global_pose(bone) * (to_bone * rest)
				var pa := posed.get_bone_global_pose(bone).origin
				var paxis := (posed.get_bone_global_pose(bone).basis.orthonormalized()
					* (skel.get_bone_global_rest(bone).basis.orthonormalized().inverse() * axis))
				for i in 2:
					var p := GXDKHandSkin.skinned_vertex(mi, posed, arrays[i], v)
					sums[i] += (p - pa - paxis * (p - pa).dot(paxis)).length()
					moved[i] = maxf(moved[i], p.distance_to(rigid))
			if count < 3:
				continue
			measured += 1
			for i in 2:
				worst[i] = maxf(worst[i], absf(sums[i] / sums[2] - 1.0))
			if absf(sums[1] / sums[2] - 1.0) > THICKNESS_TOLERANCE or moved[1] > 0.001:
				_fail("%s %s%d: with the fist its middle is %.1f %% of its thickness and up to "
					% [mi.name, finger + suffix, k, sums[1] / sums[2] * 100.0]
					+ "%.1f mm off its bone" % (moved[1] * 1000.0))
	print("%s side %d: %d phalanges; thickness off by up to %.1f %% with the model's weights, "
		% [mi.name, side, measured, worst[0] * 100.0] + "%.1f %% computed" % (worst[1] * 100.0))
	if measured < 6:
		_fail("%s side %d: only %d phalanges could be measured" % [mi.name, side, measured])


# Pictures of the right hand's fist, from the palm and from the back, with the model's weights
# and with the computed ones.
func _capture(folder: String) -> void:
	var model := (load(Bench.ARMS_MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	var skel := Rig._find_skeleton(model)
	var bones := GXDKBoneProfile.detect(skel)
	var rig = Rig.new()
	rig.setup_avatar(skel, Rig.draft_of(null), bones)
	rig.propose()
	var cam := Bench.desktop_camera(self)
	cam.fov = 30.0
	var hand := skel.global_transform * skel.get_bone_global_pose(bones["hand_r"])
	var knuckles: Vector3 = skel.global_transform \
		* skel.get_bone_global_pose(bones["middle_r1"]).origin
	var along := (knuckles - hand.origin).normalized()
	var skin := GXDKHandSkin.compute(model, skel, bones)
	for final_name: String in ["holding", "fist"]:
		var closures: Array = rig.final_closures(Rig.find_final_pose(final_name))
		var posed: Skeleton3D = rig.evaluate(1, closures[0], closures[1])
		for b in skel.get_bone_count():
			skel.set_bone_pose(b, posed.get_bone_pose(b))
		for weights: String in ["model", "computed"]:
			GXDKHandSkin.remove(model)
			if weights == "computed":
				skin.apply(skel)
			for view: Array in [["palm", Vector3(0.0, -0.6, 0.8)], ["back", Vector3(0.0, 0.8, 0.6)],
					["side", Vector3(0.0, 0.3, -1.0)], ["front", Vector3(0.0, 0.25, 0.0)]]:
				var offset: Vector3 = (view[1] as Vector3).normalized()
				Bench.look_from(cam, knuckles + offset * 0.3 + along * 0.2, knuckles)
				await Bench.capture(get_tree(), folder, "hand_skin_%s_%s_%s" % [final_name,
					weights, view[0]])
	rig.dispose()
	model.queue_free()
	cam.queue_free()


# In game: the avatar applies its profile's hand skin when it builds its model.
func _test_avatar() -> void:
	var skin := ResourceLoader.load(SKIN_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as GXDKHandSkin
	if skin == null:
		_fail("no saved hand skin for the avatar")
		return
	var profile := GXDKHandProfile.new()
	profile.hand_skin = skin
	var player := Bench.make_player(GXDKPlayerAvatar.Mode.IK_ARMS)
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	avatar.arms_hand_profile = profile
	add_child(player)
	for i in 5:
		await get_tree().process_frame
	var copies := func() -> int:
		return GXDKHandSkin.skinned_meshes(avatar.get_model(), avatar.get_skeleton()).filter(
			func(mi: MeshInstance3D) -> bool: return mi.mesh != GXDKHandSkin.source_mesh(mi)).size()
	if avatar.get_skeleton() == null or copies.call() == 0:
		_fail("the avatar does not apply its profile's hand skin")
	# A profile without one: the model is built again with its own weights.
	var model := avatar.get_model()
	avatar.arms_hand_profile = GXDKHandProfile.new()
	for i in 5:
		await get_tree().process_frame
	if avatar.get_model() == model or copies.call() != 0:
		_fail("a profile without a hand skin does not bring the model's own weights back")
	model = avatar.get_model()
	avatar.arms_hand_profile = GXDKHandProfile.new()
	for i in 5:
		await get_tree().process_frame
	if avatar.get_model() != model:
		_fail("a profile with the same hand skin builds the model again")
	avatar.arms_hand_profile = profile
	for i in 5:
		await get_tree().process_frame
	if copies.call() == 0:
		_fail("the avatar does not apply a hand skin that comes later")
	player.queue_free()
