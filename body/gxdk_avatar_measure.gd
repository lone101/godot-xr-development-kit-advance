#-------------------------------------------------------------------------------
# gxdk_avatar_measure.gd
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

class_name GXDKAvatarMeasure
extends RefCounted

## GXDK Avatar Measure
##
## Measurements of an avatar model at rest, for [GXDKPlayerAvatar]: arm and hand lengths, the
## forearm's vertices around its axis and where its [Skeleton3D] is; and the player's nodes
## around the avatar ([method player_nodes], [method movement_handler]). Everything is static and
## reads the model as imported (the arms modifier may have stretched its skins).


#region Public functions
## Average shoulder→wrist length of the model's two arms, in skeleton space (0 if it has no
## arms).
static func arm_length(skel: Skeleton3D, bones: Dictionary) -> float:
	var total := 0.0
	var n := 0
	for suffix in ["_l", "_r"]:
		if bones.has("upper_arm" + suffix) and bones.has("lower_arm" + suffix) \
				and bones.has("hand" + suffix):
			var l := GXDKTwoBoneIK.lengths(skel, bones["upper_arm" + suffix],
				bones["lower_arm" + suffix], bones["hand" + suffix])
			total += l.x + l.y
			n += 1
	return total / n if n > 0 else 0.0


## (t, radius) of each forearm vertex [param suffix] at rest: t from the wrist (0) to the elbow
## (1) and radius in model metres ([param meter]: one metre in skeleton units).
static func forearm_points(skel: Skeleton3D, model: Node3D, bones: Dictionary, suffix: String,
		meter: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not bones.has("lower_arm" + suffix) or not bones.has("hand" + suffix):
		return points
	var lower_arm: int = bones["lower_arm" + suffix]
	var hand_bone: int = bones["hand" + suffix]
	var elbow := skel.get_bone_global_rest(lower_arm).origin
	var axis := skel.get_bone_global_rest(hand_bone).origin - elbow
	var length := axis.length()
	if length < 1e-6:
		return points
	axis /= length
	# Forearm bones: it and those hanging from it without going through the hand (forearm twist).
	var of_forearm := {}
	for b in skel.get_bone_count():
		var p := b
		while p >= 0 and p != hand_bone and p != lower_arm:
			p = skel.get_bone_parent(p)
		of_forearm[b] = p == lower_arm
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		# As imported: the arms modifier may have stretched the forearm's bind poses.
		var skin := GXDKBoneStretch.rest_skin((mi as MeshInstance3D).skin)
		if mesh == null:
			continue
		var toskel := skel.global_transform.affine_inverse() \
			* (mi as MeshInstance3D).global_transform if mi.is_inside_tree() \
			else relative(model, skel).affine_inverse() * relative(model, mi as Node3D)
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if arr[Mesh.ARRAY_BONES] == null or vs.is_empty():
				continue
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var k := bo.size() / vs.size()
			for i in vs.size():
				var best := -1
				var weight := 0.0
				for j in k:
					if we[i * k + j] > weight:
						weight = we[i * k + j]
						best = bo[i * k + j]
				if best < 0:
					continue
				var bone := best
				var q: Vector3
				if skin != null and best < skin.get_bind_count():
					bone = skin.get_bind_bone(best)
					if bone < 0:
						bone = skel.find_bone(skin.get_bind_name(best))
					if bone < 0 or not of_forearm.get(bone, false):
						continue
					q = skel.get_bone_global_rest(bone) * skin.get_bind_pose(best) * vs[i]
				else:
					if not of_forearm.get(bone, false):
						continue
					q = toskel * vs[i]
				var t := (q - elbow).dot(axis)
				points.append(Vector2(1.0 - t / length, ((q - elbow) - axis * t).length() / meter))
	return points


## Average wrist→middle fingertip length (the last phalanx is taken like the middle one), in
## skeleton space (0 if bones are missing).
static func hand_length(skel: Skeleton3D, bones: Dictionary) -> float:
	var total := 0.0
	var n := 0
	for suffix in ["_l", "_r"]:
		if bones.has("hand" + suffix) and bones.has("middle" + suffix + "2") \
				and bones.has("middle" + suffix + "3"):
			var m := skel.get_bone_global_rest(bones["hand" + suffix]).origin
			var c2 := skel.get_bone_global_rest(bones["middle" + suffix + "2"]).origin
			var c3 := skel.get_bone_global_rest(bones["middle" + suffix + "3"]).origin
			total += m.distance_to(c3 + (c3 - c2))
			n += 1
	return total / n if n > 0 else 0.0


## Transform of [param node] relative to its ancestor [param ancestor], also outside the tree.
static func relative(ancestor: Node, node: Node3D) -> Transform3D:
	var t := Transform3D()
	var n: Node = node
	while n and n != ancestor:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## First [Skeleton3D] in [param n] or under it (null if there is none).
static func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := find_skeleton(c)
		if s:
			return s
	return null


## The nodes above [param node] a player avatar reads: [code][frame, collision][/code], the
## player's body (the first [CharacterBody3D] or [RigidBody3D] ancestor; if there is none, the
## parent) and the first [CollisionObject3D] ancestor (null if there is none).
static func player_nodes(node: Node) -> Array:
	var frame: Node3D = null
	var collision: CollisionObject3D = null
	var n := node.get_parent()
	while n:
		if not frame and (n is CharacterBody3D or n is RigidBody3D):
			frame = n as Node3D
		if not collision and n is CollisionObject3D:
			collision = n as CollisionObject3D
		n = n.get_parent()
	return [frame if frame else node.get_parent() as Node3D, collision]


## The first [GXDKPhysicalMovementHandler] among the children of [param origin] (null if none):
## it may force the player's eye height.
static func movement_handler(origin: Node) -> GXDKPhysicalMovementHandler:
	for n in origin.get_children():
		if n is GXDKPhysicalMovementHandler:
			return n as GXDKPhysicalMovementHandler
	return null
#endregion
