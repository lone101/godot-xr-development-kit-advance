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
## Separa la cabeza de un avatar en mallas aparte para ocultarla en primera persona (KIT-13).
##
## Ocultar la cabeza escalando su hueso a casi cero dejaba la malla de cabeza y pelo aplastada en
## un punto pegado a la cámara, y en el Quest daba manchas negras en un ojo con sombras (DEC-213
## del juego). Esto reparte los triángulos de cada malla con piel entre el cuerpo y la cabeza
## según el peso de los huesos ocultos ([method head_bones]) y deja la cabeza en un
## [MeshInstance3D] hermano, con la misma piel y el mismo esqueleto: se mueve entera, sin escalar
## nada, y se puede apagar o dejar solo para sombras
## ([constant GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY]).[br]
## Las mallas que son todo cabeza (pelo, ojos, dientes) y lo que cuelga de un [BoneAttachment3D]
## de un hueso oculto (gafas, gorros) se devuelven tal cual, sin partir. El reparto se hace una
## vez por malla y se guarda: reconstruir el avatar no lo repite.


#region Private variables
# "malla:piel:huesos:umbral" -> [malla del cuerpo o null, malla de la cabeza o null,
# superficies de origen del cuerpo, superficies de origen de la cabeza]
static var _cache := {}
#endregion


#region Public functions
## Huesos que se ocultan (índice -> true): la cabeza, todo lo que cuelga de ella (ojos,
## mandíbula, pelo) y, con [param include_neck], el cuello. [param bones]: papel -> índice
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


## Separa la cabeza de las mallas de [param model] que van con [param skel]. Un triángulo es de la
## cabeza si sus vértices pesan de media al menos [param threshold] en los huesos de
## [param hidden] ([method head_bones]). Cada malla partida conserva el cuerpo y gana un
## [MeshInstance3D] hermano (mismo nombre + [code]Head[/code]) con la cabeza. Devuelve las
## geometrías de la cabeza: las nuevas y las que eran todo cabeza.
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
## True si [param g] cuelga de un [BoneAttachment3D] de un hueso oculto.
static func _attached_to_hidden(g: Node, model: Node, hidden: Dictionary) -> bool:
	var n := g
	while n != null and n != model:
		if n is BoneAttachment3D and hidden.has((n as BoneAttachment3D).bone_idx):
			return true
		n = n.get_parent()
	return false


## Crea el hermano con la cabeza y deja el cuerpo en [param mi]. [param parts]: lo de
## [method _parts].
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
	# Hermanos: la ruta relativa al esqueleto es la misma.
	head.skeleton = mi.skeleton
	mi.mesh = parts[0]
	for k in 2:
		var target: MeshInstance3D = mi if k == 0 else head
		var source: PackedInt32Array = parts[2 + k]
		for s in source.size():
			if source[s] < overrides.size() and overrides[source[s]] != null:
				target.set_surface_override_material(s, overrides[source[s]])
	return head


## [malla del cuerpo, malla de la cabeza, superficies de origen de cada una]; null donde no hay
## triángulos.
static func _parts(mesh: ArrayMesh, skin: Skin, skel: Skeleton3D, hidden: Dictionary,
		threshold: float) -> Array:
	var names := PackedStringArray()
	for b: int in hidden:
		names.append(skel.get_bone_name(b))
	names.sort()
	var key := "%d:%d:%s:%.3f" % [mesh.get_instance_id(),
		skin.get_instance_id() if skin else 0, ",".join(names), threshold]
	if _cache.has(key):
		return _cache[key]
	# Índice de los huesos de la malla (binds de la piel) -> hueso del esqueleto.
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
			# Los Packed*Array se copian al leerlos de un Array: hay que volver a guardarlos.
			var list: PackedInt32Array = sources[k]
			list.append(s)
			sources[k] = list
	var result := [null, null, sources[0], sources[1]]
	for k in 2:
		if (sources[k] as PackedInt32Array).size() > 0:
			result[k] = meshes[k]
	_cache[key] = result
	return result


## Índices de los triángulos de la superficie [param s]: [cuerpo, cabeza]. Lo que no son
## triángulos con huesos va entero al cuerpo.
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


## Añade a [param target] la superficie [param s] de [param source] con [param arrays], con sus
## formas, su material y los formatos que no se deducen de los arrays.
static func _add_surface(target: ArrayMesh, source: ArrayMesh, s: int, arrays: Array) -> void:
	var custom := 0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE
	var flags := source.surface_get_format(s) & (custom | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	target.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays,
		source.surface_get_blend_shape_arrays(s), {}, flags)
	var n := target.get_surface_count() - 1
	target.surface_set_material(n, source.surface_get_material(s))
	target.surface_set_name(n, source.surface_get_name(s))
#endregion
