#-------------------------------------------------------------------------------
# gxdk_head_mesh_splitter.gd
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

class_name GXDKHeadMeshSplitter
extends RefCounted

## GXDK Head Mesh Splitter
##
## Splits an avatar's head into separate meshes to hide it in first person (KIT-13).
##
## Hiding the head by scaling its bone to almost zero left the head and hair mesh squashed at a
## point stuck to the camera, and on the Quest it gave black blotches in one eye with shadows.
## This splits the triangles of each skinned mesh between the body and the
## head by the weight of the hidden bones ([method head_bones]) and leaves the head in a sibling
## [MeshInstance3D], with the same skin and skeleton: it moves whole, without scaling anything,
## and can be turned off or left only for shadows
## ([constant GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY]).[br]
## Meshes that are all head (hair, eyes, teeth) and whatever hangs from a [BoneAttachment3D] of a
## hidden bone (glasses, hats) are returned as they are, without splitting. The split is done
## once per mesh and cached: rebuilding the avatar does not repeat it.


#region Private variables
# "mesh:skin:bones:threshold" -> [[body mesh or null, head mesh or null,
# source surfaces of the body, source surfaces of the head], weak ref to the source mesh, weak ref
# to its skin or null]. An entry goes when its source mesh or skin is freed (a new level or avatar).
static var _cache := {}
#endregion


#region Public functions
## Bones that are hidden (index -> true): the head, everything hanging from it (eyes, jaw, hair)
## and, with [param include_neck], the neck. [param bones]: role -> index
## ([method GXDKBoneProfile.resolve]).
static func head_bones(skel: Skeleton3D, bones: Dictionary, include_neck: bool) -> Dictionary:
	var out := {}
	if not bones.has("head"):
		return out
	var roots: Array[int] = [bones["head"]]
	if include_neck and bones.has("neck"):
		roots.append(bones["neck"])
	for b in skel.get_bone_count():
		var p := b
		while p >= 0:
			if roots.has(p):
				out[b] = true
				break
			p = skel.get_bone_parent(p)
	return out


## Splits the head off the meshes of [param model] that go with [param skel]. A triangle belongs
## to the head if its vertices weigh on average at least [param threshold] on the bones of
## [param hidden] ([method head_bones]). Each split mesh keeps the body and gains a sibling
## [MeshInstance3D] (same name + [code]Head[/code]) with the head. Returns the head geometries:
## the new ones and those that were all head.
static func split(model: Node, skel: Skeleton3D, hidden: Dictionary,
		threshold := 0.5) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	if hidden.is_empty():
		return out
	for g in model.find_children("*", "GeometryInstance3D", true, false):
		var geometry := g as GeometryInstance3D
		if _attached_to_hidden(geometry, model, hidden):
			out.append(geometry)
			continue
		var mi := geometry as MeshInstance3D
		if mi == null or not (mi.mesh is ArrayMesh) or mi.get_node_or_null(mi.skeleton) != skel:
			continue
		var parts := _parts(mi.mesh as ArrayMesh, mi.skin, skel, hidden, threshold)
		if parts[1] == null:
			continue
		if parts[0] == null:
			out.append(mi)
			continue
		out.append(_detach_head(mi, parts))
	return out
#endregion


#region Private functions
## True if [param g] hangs from a [BoneAttachment3D] of a hidden bone.
static func _attached_to_hidden(g: Node, model: Node, hidden: Dictionary) -> bool:
	var n := g
	while n != null and n != model:
		if n is BoneAttachment3D and hidden.has((n as BoneAttachment3D).bone_idx):
			return true
		n = n.get_parent()
	return false


## Creates the sibling with the head and leaves the body in [param mi]. [param parts]: what
## [method _parts] returns.
static func _detach_head(mi: MeshInstance3D, parts: Array) -> MeshInstance3D:
	var overrides := []
	for s in mi.get_surface_override_material_count():
		overrides.append(mi.get_surface_override_material(s))
	var head := MeshInstance3D.new()
	head.name = String(mi.name) + "Head"
	head.mesh = parts[1]
	head.skin = mi.skin
	head.transform = mi.transform
	head.layers = mi.layers
	head.material_override = mi.material_override
	head.material_overlay = mi.material_overlay
	head.cast_shadow = mi.cast_shadow
	mi.add_sibling(head)
	# Siblings: the path relative to the skeleton is the same.
	head.skeleton = mi.skeleton
	mi.mesh = parts[0]
	for k in 2:
		var target: MeshInstance3D = mi if k == 0 else head
		var source: PackedInt32Array = parts[2 + k]
		for s in source.size():
			if source[s] < overrides.size() and overrides[source[s]] != null:
				target.set_surface_override_material(s, overrides[source[s]])
	return head


## [body mesh, head mesh, source surfaces of each]; null where there are no
## triangles.
static func _parts(mesh: ArrayMesh, skin: Skin, skel: Skeleton3D, hidden: Dictionary,
		threshold: float) -> Array:
	var names := PackedStringArray()
	for b: int in hidden:
		names.append(skel.get_bone_name(b))
	names.sort()
	var key := "%d:%d:%s:%.3f" % [mesh.get_instance_id(),
		skin.get_instance_id() if skin else 0, ",".join(names), threshold]
	if _cache.has(key):
		return _cache[key][0]
	_prune_cache()
	# Index of the mesh's bones (skin binds) -> skeleton bone.
	var bone_of := PackedInt32Array()
	if skin != null:
		for i in skin.get_bind_count():
			var b := skin.get_bind_bone(i)
			bone_of.append(b if b >= 0 else skel.find_bone(skin.get_bind_name(i)))
	var meshes := [ArrayMesh.new(), ArrayMesh.new()]
	var sources := [PackedInt32Array(), PackedInt32Array()]
	for m: ArrayMesh in meshes:
		m.blend_shape_mode = mesh.blend_shape_mode
		for b in mesh.get_blend_shape_count():
			m.add_blend_shape(mesh.get_blend_shape_name(b))
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var tris := _split_surface(mesh, s, arrays, bone_of, hidden, threshold)
		for k in 2:
			if (tris[k] as PackedInt32Array).is_empty():
				continue
			var a := arrays.duplicate()
			a[Mesh.ARRAY_INDEX] = tris[k]
			_add_surface(meshes[k], mesh, s, a)
			# Packed*Arrays are copied when read from an Array: they have to be stored again.
			var list: PackedInt32Array = sources[k]
			list.append(s)
			sources[k] = list
	var result := [null, null, sources[0], sources[1]]
	for k in 2:
		if (sources[k] as PackedInt32Array).size() > 0:
			result[k] = meshes[k]
	_cache[key] = [result, weakref(mesh), weakref(skin) if skin else null]
	return result


# Drops the splits whose source mesh or skin no longer exists.
static func _prune_cache() -> void:
	for key: String in _cache.keys():
		var entry: Array = _cache[key]
		if (entry[1] as WeakRef).get_ref() == null \
				or (entry[2] != null and (entry[2] as WeakRef).get_ref() == null):
			_cache.erase(key)


## Number of splits kept in the cache (for tests and debugging).
static func get_cache_size() -> int:
	_prune_cache()
	return _cache.size()


## Triangle indices of surface [param s]: [body, head]. Whatever is not triangles with bones
## goes whole to the body.
static func _split_surface(mesh: ArrayMesh, s: int, arrays: Array, bone_of: PackedInt32Array,
		hidden: Dictionary, threshold: float) -> Array:
	var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		idx = arrays[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx.resize(vs.size())
		for i in vs.size():
			idx[i] = i
	if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES \
			or arrays[Mesh.ARRAY_BONES] == null or vs.is_empty():
		return [idx, PackedInt32Array()]
	var bo: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var k := bo.size() / vs.size()
	var weight := PackedFloat32Array()
	weight.resize(vs.size())
	for i in vs.size():
		var w := 0.0
		for j in k:
			var b := bo[i * k + j]
			if b < bone_of.size():
				b = bone_of[b]
			if hidden.has(b):
				w += we[i * k + j]
		weight[i] = w
	var body := PackedInt32Array()
	var head := PackedInt32Array()
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if (weight[a] + weight[b] + weight[c]) / 3.0 >= threshold:
			head.append_array([a, b, c])
		else:
			body.append_array([a, b, c])
	return [body, head]


## Adds to [param target] surface [param s] of [param source] with [param arrays], with its blend
## shapes, its material and the formats that can't be deduced from the arrays.
static func _add_surface(target: ArrayMesh, source: ArrayMesh, s: int, arrays: Array) -> void:
	var custom := 0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE
	var flags := source.surface_get_format(s) & (custom | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	target.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays,
		source.surface_get_blend_shape_arrays(s), {}, flags)
	var n := target.get_surface_count() - 1
	target.surface_set_material(n, source.surface_get_material(s))
	target.surface_set_name(n, source.surface_get_name(s))
#endregion
