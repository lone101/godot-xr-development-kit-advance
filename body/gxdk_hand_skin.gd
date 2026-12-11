#-------------------------------------------------------------------------------
# gxdk_hand_skin.gd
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

class_name GXDKHandSkin
extends Resource

## GXDK Hand Skin
##
## The skin weights of a hand model's hands, computed again from its finger bones.
##
## A model's hand often comes weighted for the poses its author tried: a vertex of one finger
## also follows the next finger's bone, or the joints share their weights along the whole
## phalanx. Posed by the kit (controller fingers, grab poses), such a hand pinches between the
## fingers, collapses at the joints or drags the palm.[br]
## [method compute] reads the hand's vertices at rest and gives each one, instead of the weights
## it had on the hand and finger bones, weights on the hand's own bones and on [b]one[/b] finger:
## the finger it was weighted to most (the nearest of two that had it alike). Along that finger
## the weight goes to the bone of the phalanx the vertex is on, shared with the next bone only
## around the joint ([member joint_blend]): half at the joint, falling fast and then slowly, a
## sharp fold that still carries the skin around it. Behind the finger's first joint (the palm)
## the finger's first bone keeps what it had and the rest is the hand's. What the vertex had on
## the hand's own bones (the hand, the metacarpals) stays theirs, as it was shared. Only the skin
## between two fingers (nearer the second than [constant WEB] times as far as its own) keeps what
## the second one had, along that finger's bones. What a vertex had on any other bone (the
## forearm, at the wrist) stays as it was.[br]
## The result holds only the vertices that change, per mesh and surface, with bones by name. It
## is saved in the game (a file of its own, used by the model's [member GXDKHandProfile.hand_skin])
## and never changes the imported model: [method apply] gives each [MeshInstance3D] a copy of its
## mesh with the new weights, and [method remove] gives the original back. [GXDKPlayerAvatar]
## applies it when it builds its model; the editor's "GXDK Finger Poses" dock computes, previews
## and saves it.[br]
## Limits: which finger a vertex belongs to is taken from the model's own weights, so a vertex
## the model gave to the wrong finger stays wrong; where it is along the finger is read at rest,
## so the rest pose needs its fingers fairly straight; it is linear skinning still, and a joint
## bent far loses some volume on its inner side; it knows no creases, nails or knuckles beyond
## the bones; the copy of the mesh has no levels of detail of its own; a mesh whose vertices
## change (a new import with another topology) must be computed again ([method apply] skips it).


#region Constants
## Bone influences kept per vertex.
const INFLUENCES := 4
## A vertex is of a hand from this share of its weights on the hand's bones.
const MIN_HAND_SHARE := 0.05
## Length of the fingertip beyond the last bone, in lengths of the phalanx before it (as
## [member GXDKArmsModifier3D.tip_length]).
const TIP_LENGTH := 0.75
## Share a vertex gives the bone across a joint over most of the joint's blend, past the fold
## itself.
const JOINT_TAIL := 0.175
## A vertex between two fingers keeps what the model gave the second one: all of it up to
## [code]x[/code] times as far from the second finger's bones as from its own finger's, nothing
## from [code]y[/code].
const WEB := Vector2(1.2, 1.8)
#endregion


#region Private static variables
# MeshInstance3D id -> [its own mesh, the copy it shows].
static var _sources := {}
#endregion


#region Export variables
## How much of each phalanx, from the joint, shares its weights with the next bone (0.05 a sharp
## fold … 0.5 the whole phalanx). What [method compute] was called with.
@export_range(0.05, 0.5, 0.01) var joint_blend := 0.3
## How much of the computed weights was taken (0 = the model's own … 1 = only the computed
## ones). What [method compute] was called with.
@export_range(0.0, 1.0, 0.01) var amount := 1.0
## Names of the bones the weights use ([code]bones[/code] of [member surfaces] index it).
@export var bone_names := PackedStringArray()
## Per mesh surface that changes: [code]mesh[/code] (path from the skeleton to its
## [MeshInstance3D]), [code]surface[/code], [code]vertex_count[/code] (of the whole surface, to
## tell the mesh is the same), [code]vertices[/code] (indices of those that change),
## [code]bones[/code] ([constant INFLUENCES] per vertex, indices in [member bone_names], -1 =
## none) and [code]weights[/code] ([constant INFLUENCES] per vertex).
@export var surfaces: Array[Dictionary] = []
#endregion


#region Private variables
# "source mesh id:skin id" -> the copy with these weights.
var _built := {}
#endregion


#region Public functions
## Computes the hand weights of the meshes under [param model] skinned to [param skel], whose
## hands and fingers are the roles of [param bones] ([method GXDKBoneProfile.detect]). The
## skeleton's rest is read, not its pose. Vertices that would not change are left out; a model
## without hand vertices gives an empty result ([method is_empty]).
static func compute(model: Node, skel: Skeleton3D, bones: Dictionary, blend := 0.3,
		how_much := 1.0) -> GXDKHandSkin:
	var out := GXDKHandSkin.new()
	out.joint_blend = clampf(blend, 0.05, 0.5)
	out.amount = clampf(how_much, 0.0, 1.0)
	var hands := _hands(skel, bones)
	if hands.is_empty():
		return out
	var names := {}
	for mi in skinned_meshes(model, skel):
		var mesh := source_mesh(mi) as ArrayMesh
		if mesh == null:
			continue
		var binds := _binds(mi, skel)
		for s in mesh.get_surface_count():
			var entry := out._compute_surface(mesh.surface_get_arrays(s), skel, binds, hands,
				names)
			if not entry.is_empty():
				entry["mesh"] = String(skel.get_path_to(mi))
				entry["surface"] = s
				out.surfaces.append(entry)
	out.bone_names.resize(names.size())
	for bone_name: String in names:
		out.bone_names[names[bone_name]] = bone_name
	return out


## true if it changes no vertex.
func is_empty() -> bool:
	return surfaces.is_empty()


## Vertices it changes, in all its surfaces.
func get_vertex_count() -> int:
	var n := 0
	for e in surfaces:
		n += (e["vertices"] as PackedInt32Array).size()
	return n


## Gives the meshes of [param skel] it has weights for a copy with them (the meshes' own
## resources are not touched). A mesh that is not there, is not the one it was computed on
## (another vertex count) or lacks one of the bones is skipped. Returns how many it changed.
func apply(skel: Skeleton3D) -> int:
	var by_mesh := {}
	for e in surfaces:
		if not by_mesh.has(e["mesh"]):
			by_mesh[e["mesh"]] = []
		(by_mesh[e["mesh"]] as Array).append(e)
	var count := 0
	for path: String in by_mesh:
		var mi := skel.get_node_or_null(path) as MeshInstance3D
		if mi == null:
			continue
		var source := source_mesh(mi) as ArrayMesh
		if source == null:
			continue
		var key := "%d:%d" % [source.get_instance_id(),
			mi.skin.get_instance_id() if mi.skin else 0]
		var copy: ArrayMesh = _built.get(key)
		if copy == null:
			copy = _build(source, by_mesh[path], _binds(mi, skel), skel)
			if copy == null:
				continue
			_built[key] = copy
		_prune_sources()
		_sources[mi.get_instance_id()] = [source, copy]
		mi.mesh = copy
		count += 1
	return count


## Gives back their own mesh to the meshes under [param model] that show a copy made by
## [method apply] (of any [GXDKHandSkin]). Returns how many.
static func remove(model: Node) -> int:
	var count := 0
	var nodes: Array[Node] = [model]
	nodes.append_array(model.find_children("*", "MeshInstance3D", true, false))
	for n in nodes:
		var mi := n as MeshInstance3D
		if mi == null or not _sources.has(mi.get_instance_id()):
			continue
		var pair: Array = _sources[mi.get_instance_id()]
		_sources.erase(mi.get_instance_id())
		if mi.mesh == pair[1]:
			mi.mesh = pair[0]
			count += 1
	return count


## The mesh [param mi] came with: its own, also while it shows a copy made by [method apply].
static func source_mesh(mi: MeshInstance3D) -> Mesh:
	var pair: Variant = _sources.get(mi.get_instance_id())
	if pair != null and mi.mesh == pair[1]:
		return pair[0]
	return mi.mesh


## The [MeshInstance3D]s under [param model] (itself included) skinned to [param skel].
static func skinned_meshes(model: Node, skel: Skeleton3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var nodes: Array[Node] = [model]
	nodes.append_array(model.find_children("*", "MeshInstance3D", true, false))
	for n in nodes:
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null and mi.get_node_or_null(mi.skeleton) == skel:
			out.append(mi)
	return out


## Where vertex [param vertex] of [param arrays] (a surface of [param mi]) is with [param skel]
## as it is posed now, in the skeleton's space: the skin computed by hand, for checks and tests.
## With [param rest], on the skeleton's rest.
static func skinned_vertex(mi: MeshInstance3D, skel: Skeleton3D, arrays: Array, vertex: int,
		rest := false) -> Vector3:
	var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bo.size() / vs.size()
	var binds := _binds(mi, skel)
	var p := Vector3.ZERO
	for k in per:
		var w := we[vertex * per + k]
		if w <= 0.0:
			continue
		var bind: Array = binds[bo[vertex * per + k]]
		var bone: int = bind[0]
		var pose := skel.get_bone_global_rest(bone) if rest else skel.get_bone_global_pose(bone)
		p += (pose * (bind[1] as Transform3D) * vs[vertex]) * w
	return p
#endregion


#region Private functions
# Per hand of [param skel]: "hand" (bone), "set" (the hand bone and what hangs from it -> true)
# and "chains" (per finger: "bones" from the base and "points", its joints and tip at rest).
static func _hands(skel: Skeleton3D, bones: Dictionary) -> Array:
	var out := []
	for suffix: String in ["_l", "_r"]:
		if not bones.has("hand" + suffix):
			continue
		var hand: int = bones["hand" + suffix]
		var hand_set := {hand: true}
		for b in skel.get_bone_count():
			var p := skel.get_bone_parent(b)
			while p >= 0 and p != hand:
				p = skel.get_bone_parent(p)
			if p == hand:
				hand_set[b] = true
		var chains := []
		for finger: String in GXDKBoneProfile.FINGERS:
			var chain := PackedInt32Array()
			var points: Array[Vector3] = [skel.get_bone_global_rest(hand).origin]
			for k in range(1, 4):
				if bones.has(finger + suffix + str(k)):
					chain.append(bones[finger + suffix + str(k)])
					points.append(skel.get_bone_global_rest(chain[-1]).origin)
			if chain.size() < 2:
				continue
			points.append(points[-1] + (points[-1] - points[-2]) * TIP_LENGTH)
			chains.append({"bones": chain, "points": points})
		if not chains.is_empty():
			out.append({"hand": hand, "set": hand_set, "chains": chains})
	return out


# Per bind of [param mi]'s skin (per bone of [param skel] without one): [bone, bind pose].
static func _binds(mi: MeshInstance3D, skel: Skeleton3D) -> Array:
	var out := []
	var skin := GXDKBoneStretch.rest_skin(mi.skin)
	if skin == null:
		for b in skel.get_bone_count():
			out.append([b, skel.get_bone_global_rest(b).affine_inverse()])
		return out
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		var bind_name := String(skin.get_bind_name(i))
		if bind_name != "":
			bone = skel.find_bone(bind_name)
		out.append([bone, skin.get_bind_pose(i)])
	return out


# Where [param p] is along the chain's [param points] (the wrist, the joints, the tip): the
# nearest segment, how far along it (0..1) and the distance to it.
static func _locate(points: Array[Vector3], p: Vector3) -> Array:
	var best := [0, 0.0, INF]
	for i in points.size() - 1:
		var a := points[i]
		var ab := points[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best[2]:
			best = [i, t, d]
	return best


# Weights (bone -> share, summing 1) of a vertex at segment [param i], [param t] along it, of
# the chain [param chain] of the hand bone [param hand].
func _chain_weights(chain: Dictionary, hand: int, i: int, t: float) -> Dictionary:
	var points: Array[Vector3] = chain["points"]
	var chain_bones: PackedInt32Array = chain["bones"]
	# Segment 0 is the palm (the hand bone); segment k, the bone k - 1.
	var owner_of := func(segment: int) -> int:
		return hand if segment == 0 else chain_bones[segment - 1]
	var length := func(segment: int) -> float:
		return points[segment].distance_to(points[segment + 1])
	var out := {owner_of.call(i): 1.0}
	var here: float = length.call(i)
	if i > 0:
		var h: float = joint_blend * minf(here, length.call(i - 1)) if i > 1 \
			else joint_blend * here
		var share := _joint_share(t * here, h)
		if share > 0.0:
			out[owner_of.call(i - 1)] = share
			out[owner_of.call(i)] -= share
	if i < points.size() - 2:
		var next: float = length.call(i + 1)
		var h := joint_blend * (minf(here, next) if i > 0 else next)
		var share := _joint_share((1.0 - t) * here, h)
		if share > 0.0:
			out[owner_of.call(i + 1)] = share + (out.get(owner_of.call(i + 1), 0.0) as float)
			out[owner_of.call(i)] -= share
	return out


# What a vertex [param distance] from a joint gives the bone on the other side, the joint's
# weights being shared up to [param reach] from it: half at the joint, falling fast to
# [constant JOINT_TAIL] and then slowly to nothing, as a hand weighted by hand does (a sharp fold
# that still carries the skin around it).
static func _joint_share(distance: float, reach: float) -> float:
	if reach <= 0.0 or distance >= reach:
		return 0.0
	var u := distance / reach
	return (0.5 - JOINT_TAIL) * (1.0 - smoothstep(0.0, 0.25, u)) \
		+ JOINT_TAIL * (1.0 - smoothstep(0.5, 1.0, u))


# The changes of one surface (see [member surfaces]; without "mesh" and "surface"), or empty.
func _compute_surface(arrays: Array, skel: Skeleton3D, binds: Array, hands: Array,
		names: Dictionary) -> Dictionary:
	if arrays.is_empty() or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_VERTEX] == null:
		return {}
	var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vs.is_empty():
		return {}
	var per := bo.size() / vs.size()
	var bound := {}
	var to_rest: Array[Transform3D] = []
	for bind: Array in binds:
		bound[bind[0]] = true
		to_rest.append((skel.get_bone_global_rest(bind[0]) if bind[0] >= 0 else Transform3D())
			* (bind[1] as Transform3D))
	# Bone -> [hand index, chain index (-1: not of a finger)].
	var place := {}
	for h in hands.size():
		for b: int in hands[h]["set"]:
			place[b] = [h, -1]
		var chains: Array = hands[h]["chains"]
		for c in chains.size():
			var first: int = chains[c]["bones"][0]
			# A finger's bones, and whatever hangs from them.
			for b: int in hands[h]["set"]:
				var p := b
				while p >= 0 and p != first and p != hands[h]["hand"]:
					p = skel.get_bone_parent(p)
				if p == first:
					place[b] = [h, c]
	var vertices := PackedInt32Array()
	var new_bones := PackedInt32Array()
	var new_weights := PackedFloat32Array()
	# Hand vertex -> [new weights (bone -> share), the ones it had].
	var found := {}
	for v in vs.size():
		# What the vertex has: per bone, on each hand, on each finger, and where it rests.
		var old := {}
		var total := 0.0
		var rest := Vector3.ZERO
		var of_hand: Array[float] = [0.0, 0.0]
		for k in per:
			var w := we[v * per + k]
			if w <= 0.0:
				continue
			var bind := bo[v * per + k]
			var bone: int = binds[bind][0]
			old[bone] = (old.get(bone, 0.0) as float) + w
			total += w
			rest += (to_rest[bind] * vs[v]) * w
			if place.has(bone):
				of_hand[place[bone][0]] += w
		if total <= 0.0:
			continue
		var h := 0 if of_hand[0] >= of_hand[1] else 1
		var hand_share := of_hand[h]
		if hand_share / total < MIN_HAND_SHARE:
			continue
		rest /= total
		var hand: Dictionary = hands[h]
		var hand_bone: int = hand["hand"]
		if not bound.has(hand_bone):
			continue
		var chains: Array = hand["chains"]
		var of_chain: Array[float] = []
		of_chain.resize(chains.size())
		of_chain.fill(0.0)
		var of_fingers := 0.0
		for b: int in old:
			if place.has(b) and place[b][0] == h and place[b][1] >= 0:
				of_chain[place[b][1]] += old[b]
				of_fingers += old[b]
		# The hand's part of the vertex: this much stays on the hand bone, the rest goes to one
		# finger, shared along it by where the vertex is.
		var target := {hand_bone: 1.0}
		if of_fingers > 0.0:
			var best := 0
			var second := -1
			for c in range(1, chains.size()):
				if of_chain[c] > of_chain[best]:
					second = best
					best = c
				elif second < 0 or of_chain[c] > of_chain[second]:
					second = c
			# Between two fingers that had it alike, the nearest one.
			if second >= 0 and of_chain[second] > 0.6 * of_chain[best] \
					and _locate(chains[second]["points"], rest)[2] \
					< _locate(chains[best]["points"], rest)[2]:
				var swapped := best
				best = second
				second = swapped
			var at := _locate(chains[best]["points"], rest)
			var along := _chain_weights(chains[best], hand_bone, at[0], at[1])
			var chain_bones: PackedInt32Array = chains[best]["bones"]
			var first := chain_bones[0]
			# How much the vertex is past the finger's first joint (0 = in the palm, behind it).
			var past := 1.0 - (along.get(hand_bone, 0.0) as float)
			# What the model gave the hand's own bones stays theirs (the palm, the knuckles, the
			# skin between a finger and the palm).
			var on_hand := 1.0 - of_fingers / hand_share
			# What the model gave the finger's first bone, its other bones and the other fingers.
			var on_first := (old.get(first, 0.0) as float) / hand_share
			var on_finger := of_chain[best] / hand_share
			var on_others := (of_fingers - of_chain[best]) / hand_share
			# Between two fingers (the web, or the skin that joins them), the second one keeps
			# what the model gave it, along its own bones.
			var web := {}
			if second >= 0 and second != best and of_chain[second] > 0.0:
				var at_second := _locate(chains[second]["points"], rest)
				var kept := of_chain[second] / hand_share * (1.0 - smoothstep(WEB.x, WEB.y,
					(at_second[2] as float) / maxf(at[2], 1e-9)))
				if kept > 0.0:
					on_others -= kept
					web = _chain_weights(chains[second], hand_bone, at_second[0], at_second[1])
					for b: int in web:
						web[b] = (web[b] as float) * kept
			# Past the joint, all of it goes along the finger. Behind it, the first bone keeps its
			# own and the rest is the hand's.
			target = {hand_bone: on_hand + (1.0 - past) * (on_finger - on_first + on_others)}
			var shares := {first: (1.0 - past) * on_first}
			for b: int in along:
				if b != hand_bone:
					shares[b] = (shares.get(b, 0.0) as float) + (along[b] as float) \
						* (on_finger + on_others)
			for from: Array in [[shares, chain_bones], [web, chains[second]["bones"]
					if second >= 0 else chain_bones]]:
				var of_chain_bones: PackedInt32Array = from[1]
				for b: int in from[0]:
					# A bone this mesh is not bound to gives its share to the bone before it.
					var to := b
					var k := of_chain_bones.find(b)
					while not bound.has(to):
						k -= 1
						to = of_chain_bones[k] if k >= 0 else hand_bone
					target[to] = (target.get(to, 0.0) as float) + (from[0][b] as float)
		# The hand's part is shared among the hand's own bones (the hand, the metacarpals) as the
		# model shared it.
		var own_bones := {}
		var own_sum := 0.0
		for b: int in old:
			if place.has(b) and place[b][0] == h and place[b][1] < 0:
				own_bones[b] = old[b]
				own_sum += old[b]
		if own_sum > 0.0 and target.has(hand_bone):
			var on_hand_bone: float = target[hand_bone]
			target.erase(hand_bone)
			for b: int in own_bones:
				target[b] = (target.get(b, 0.0) as float) \
					+ on_hand_bone * (own_bones[b] as float) / own_sum
		var mixed := {}
		for b: int in old:
			var kept := 1.0 if not (place.has(b) and place[b][0] == h) else 1.0 - amount
			mixed[b] = (old[b] as float) / total * kept
		for b: int in target:
			mixed[b] = (mixed.get(b, 0.0) as float) + (target[b] as float) * hand_share / total \
				* amount
		for b: int in old:
			old[b] = (old[b] as float) / total
		found[v] = [mixed, old]
	for v: int in found:
		var mixed: Dictionary = found[v][0]
		var old: Dictionary = found[v][1]
		var order := mixed.keys()
		order.sort_custom(func(a: int, b: int) -> bool: return mixed[a] > mixed[b])
		order = order.slice(0, INFLUENCES).filter(func(b: int) -> bool: return mixed[b] > 1e-4)
		var kept_sum := 0.0
		for b: int in order:
			kept_sum += mixed[b]
		var differs := false
		for b: int in old:
			if not b in order and (old[b] as float) > 1e-3:
				differs = true
		for b: int in order:
			mixed[b] = (mixed[b] as float) / kept_sum
			if absf((mixed[b] as float) - (old.get(b, 0.0) as float)) > 1e-3:
				differs = true
		if not differs:
			continue
		vertices.append(v)
		for k in INFLUENCES:
			if k < order.size():
				var bone_name := skel.get_bone_name(order[k])
				if not names.has(bone_name):
					names[bone_name] = names.size()
				new_bones.append(names[bone_name])
				new_weights.append(mixed[order[k]])
			else:
				new_bones.append(-1)
				new_weights.append(0.0)
	if vertices.is_empty():
		return {}
	return {"vertex_count": vs.size(), "vertices": vertices, "bones": new_bones,
		"weights": new_weights}


# A copy of [param source] with the weights of [param entries] (its surfaces'); null if the mesh
# is not the one they were computed on.
func _build(source: ArrayMesh, entries: Array, binds: Array, skel: Skeleton3D) -> ArrayMesh:
	var bind_of := {}
	for i in binds.size():
		if not bind_of.has(binds[i][0]):
			bind_of[binds[i][0]] = i
	var bind_index := PackedInt32Array()
	for bone_name in bone_names:
		bind_index.append(bind_of.get(skel.find_bone(bone_name), -1))
	var by_surface := {}
	for e: Dictionary in entries:
		by_surface[e["surface"]] = e
	var mesh := ArrayMesh.new()
	mesh.resource_name = source.resource_name
	mesh.blend_shape_mode = source.blend_shape_mode
	for b in source.get_blend_shape_count():
		mesh.add_blend_shape(source.get_blend_shape_name(b))
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		if by_surface.has(s):
			var e: Dictionary = by_surface[s]
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if arrays[Mesh.ARRAY_BONES] == null or vs.size() != e["vertex_count"]:
				return null
			var bo: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bo.size() / vs.size()
			var vertices: PackedInt32Array = e["vertices"]
			var e_bones: PackedInt32Array = e["bones"]
			var e_weights: PackedFloat32Array = e["weights"]
			for j in vertices.size():
				for k in per:
					var name_index := e_bones[j * INFLUENCES + k] if k < INFLUENCES else -1
					if name_index >= 0 and bind_index[name_index] < 0:
						return null
					bo[vertices[j] * per + k] = bind_index[name_index] if name_index >= 0 else 0
					we[vertices[j] * per + k] = e_weights[j * INFLUENCES + k] \
						if name_index >= 0 else 0.0
			arrays[Mesh.ARRAY_BONES] = bo
			arrays[Mesh.ARRAY_WEIGHTS] = we
		var custom := 0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE
		var flags := source.surface_get_format(s) & (custom | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays,
			source.surface_get_blend_shape_arrays(s), {}, flags)
		var n := mesh.get_surface_count() - 1
		mesh.surface_set_material(n, source.surface_get_material(s))
		mesh.surface_set_name(n, source.surface_get_name(s))
	mesh.custom_aabb = source.custom_aabb
	return mesh


# Forgets the meshes that are gone.
static func _prune_sources() -> void:
	for id: int in _sources.keys():
		if not is_instance_id_valid(id):
			_sources.erase(id)
#endregion
